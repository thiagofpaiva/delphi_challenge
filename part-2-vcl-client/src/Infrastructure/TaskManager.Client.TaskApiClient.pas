/// <summary>
///   Task API adapter for the documented /api/v1 contract (F01 public contract
///   in part-1-delphi-service-sql/docs/API_CONTRACT.md). F02 exposes list and
///   create; F03/F04 operations plug into the same transport and error mapper.
/// </summary>
unit TaskManager.Client.TaskApiClient;

interface

uses
  System.SysUtils,
  TaskManager.Client.Types,
  TaskManager.Client.Ports,
  TaskManager.Client.HttpTransport;

type
  TTaskApiClient = class(TInterfacedObject, ITaskApi)
  private
    FTransport: IHttpTransport;
  public
    constructor Create(const ATransport: IHttpTransport);
    function ListTasks: TTaskItems;
    function CreateTask(const ATitle: string;
      const APriority: Integer): TTaskItem;
    function ChangeTaskStatus(const AId: Integer;
      const AStatus: TClientTaskStatus): TTaskItem;
    procedure DeleteTask(const AId: Integer);
    function GetStatistics: TTaskStatistics;
  end;

implementation

uses
  System.JSON,
  System.DateUtils;

function ProtocolError(const AHttpStatus: Integer;
  const ADetail: string): ETaskApiProtocolException;
begin
  Result := ETaskApiProtocolException.Create(
    Format('O serviço retornou uma resposta inválida (HTTP %d). %s',
      [AHttpStatus, ADetail]), 'PROTOCOL_ERROR', AHttpStatus);
end;

function IsJsonString(const AValue: TJSONValue): Boolean;
begin
  Result := (AValue <> nil) and (AValue is TJSONString) and
    (not (AValue is TJSONNumber));
end;

function TryReadJsonString(const AValue: TJSONValue;
  out AText: string): Boolean;
begin
  AText := '';
  Result := IsJsonString(AValue);
  if Result then
    AText := TJSONString(AValue).Value;
end;

/// <summary>
///   Reads a JSON number and accepts only a non-negative decimal integer
///   token (no sign, fraction or exponent), as required by the contract for
///   id and priority.
/// </summary>
function TryParseJsonNonNegativeInteger(const AValue: TJSONValue;
  out AInteger: Integer): Boolean;
var
  LText: string;
  LNumber: Int64;
  I: Integer;
begin
  Result := False;
  AInteger := 0;
  if (AValue = nil) or (not (AValue is TJSONNumber)) then
    Exit;
  LText := TJSONNumber(AValue).ToString;
  if LText = '' then
    Exit;
  if LText[1] = '0' then
  begin
    if Length(LText) <> 1 then
      Exit;
  end
  else
  begin
    if (LText[1] < '1') or (LText[1] > '9') then
      Exit;
    for I := 2 to Length(LText) do
      if (LText[I] < '0') or (LText[I] > '9') then
        Exit;
  end;
  if not TryStrToInt64(LText, LNumber) then
    Exit;
  if (LNumber < 0) or (LNumber > High(Integer)) then
    Exit;
  AInteger := Integer(LNumber);
  Result := True;
end;

function ParseTaskObject(const AObject: TJSONObject;
  const AHttpStatus: Integer): TTaskItem;
var
  LValue: TJSONValue;
  LText: string;
  LStatus: TClientTaskStatus;
  LDateTime: TDateTime;
begin
  Result.Id := 0;
  Result.Title := '';
  Result.Priority := 0;
  Result.Status := ctsPending;
  Result.CompletedAtUtc := 0;
  Result.HasCompletedAt := False;

  LValue := AObject.GetValue('id');
  if LValue = nil then
    raise ProtocolError(AHttpStatus, 'Campo "id" ausente.');
  if (not TryParseJsonNonNegativeInteger(LValue, Result.Id)) or
    (Result.Id <= 0) then
    raise ProtocolError(AHttpStatus, 'Campo "id" inválido.');

  LValue := AObject.GetValue('title');
  if LValue = nil then
    raise ProtocolError(AHttpStatus, 'Campo "title" ausente.');
  if not TryReadJsonString(LValue, Result.Title) then
    raise ProtocolError(AHttpStatus, 'Campo "title" inválido.');

  LValue := AObject.GetValue('priority');
  if LValue = nil then
    raise ProtocolError(AHttpStatus, 'Campo "priority" ausente.');
  if not TryParseJsonNonNegativeInteger(LValue, Result.Priority) then
    raise ProtocolError(AHttpStatus, 'Campo "priority" inválido.');

  LValue := AObject.GetValue('status');
  if LValue = nil then
    raise ProtocolError(AHttpStatus, 'Campo "status" ausente.');
  if (not TryReadJsonString(LValue, LText)) or
    (not TryParseTaskStatus(LText, LStatus)) then
    raise ProtocolError(AHttpStatus, 'Campo "status" inválido.');
  Result.Status := LStatus;

  LValue := AObject.GetValue('completedAt');
  if LValue = nil then
    raise ProtocolError(AHttpStatus, 'Campo "completedAt" ausente.');
  if LValue is TJSONNull then
  begin
    Result.HasCompletedAt := False;
    Result.CompletedAtUtc := 0;
  end
  else
  begin
    if not TryReadJsonString(LValue, LText) then
      raise ProtocolError(AHttpStatus, 'Campo "completedAt" inválido.');
    if (Length(LText) < 20) or (LText[Length(LText)] <> 'Z') or
      (not TryISO8601ToDate(LText, LDateTime, True)) then
      raise ProtocolError(AHttpStatus, 'Campo "completedAt" inválido.');
    Result.HasCompletedAt := True;
    Result.CompletedAtUtc := LDateTime;
  end;
end;

function ParseSingleTask(const ABody: string;
  const AHttpStatus: Integer): TTaskItem;
var
  LValue: TJSONValue;
begin
  LValue := nil;
  try
    try
      LValue := TJSONObject.ParseJSONValue(ABody);
    except
      raise ProtocolError(AHttpStatus, 'JSON malformado.');
    end;
    if LValue = nil then
      raise ProtocolError(AHttpStatus, 'Corpo vazio ou JSON malformado.');
    if not (LValue is TJSONObject) then
      raise ProtocolError(AHttpStatus, 'Era esperado um objeto de tarefa.');
    Result := ParseTaskObject(TJSONObject(LValue), AHttpStatus);
  finally
    LValue.Free;
  end;
end;

function ParseTaskArray(const ABody: string;
  const AHttpStatus: Integer): TTaskItems;
var
  LValue: TJSONValue;
  LArray: TJSONArray;
  LItemValue: TJSONValue;
  I: Integer;
begin
  Result := nil;
  LValue := nil;
  try
    try
      LValue := TJSONObject.ParseJSONValue(ABody);
    except
      raise ProtocolError(AHttpStatus, 'JSON malformado.');
    end;
    if LValue = nil then
      raise ProtocolError(AHttpStatus, 'Corpo vazio ou JSON malformado.');
    if not (LValue is TJSONArray) then
      raise ProtocolError(AHttpStatus, 'Era esperado um array de tarefas.');
    LArray := TJSONArray(LValue);
    SetLength(Result, LArray.Count);
    for I := 0 to LArray.Count - 1 do
    begin
      LItemValue := LArray.Items[I];
      if not (LItemValue is TJSONObject) then
        raise ProtocolError(AHttpStatus, 'Item da lista não é um objeto.');
      Result[I] := ParseTaskObject(TJSONObject(LItemValue), AHttpStatus);
    end;
  finally
    LValue.Free;
  end;
end;

function BuildCreateTaskJson(const ATitle: string;
  const APriority: Integer): string;
var
  LObject: TJSONObject;
begin
  LObject := TJSONObject.Create;
  try
    LObject.AddPair('title', TJSONString.Create(ATitle));
    LObject.AddPair('priority', TJSONNumber.Create(APriority));
    Result := LObject.ToJSON;
  finally
    LObject.Free;
  end;
end;

function ParseStatisticsBody(const ABody: string;
  const AHttpStatus: Integer): TTaskStatistics;
var
  LValue, LField: TJSONValue;
  LObject: TJSONObject;
  LTotalTasks, LRecentCount: Integer;
  LAverage: Double;
begin
  Result.TotalTasks := 0;
  Result.AveragePendingPriority := 0;
  Result.HasAveragePendingPriority := False;
  Result.RecentlyCompletedLast7Days := 0;
  LValue := nil;
  try
    try
      LValue := TJSONObject.ParseJSONValue(ABody);
    except
      raise ProtocolError(AHttpStatus, 'JSON malformado.');
    end;
    if LValue = nil then
      raise ProtocolError(AHttpStatus, 'Corpo vazio ou JSON malformado.');
    if not (LValue is TJSONObject) then
      raise ProtocolError(AHttpStatus,
        'Era esperado um objeto de estatísticas.');
    LObject := TJSONObject(LValue);

    LField := LObject.GetValue('totalTasks');
    if LField = nil then
      raise ProtocolError(AHttpStatus, 'Campo "totalTasks" ausente.');
    if not TryParseJsonNonNegativeInteger(LField, LTotalTasks) then
      raise ProtocolError(AHttpStatus, 'Campo "totalTasks" inválido.');
    Result.TotalTasks := LTotalTasks;

    LField := LObject.GetValue('recentlyCompletedLast7Days');
    if LField = nil then
      raise ProtocolError(AHttpStatus,
        'Campo "recentlyCompletedLast7Days" ausente.');
    if not TryParseJsonNonNegativeInteger(LField, LRecentCount) then
      raise ProtocolError(AHttpStatus,
        'Campo "recentlyCompletedLast7Days" inválido.');
    Result.RecentlyCompletedLast7Days := LRecentCount;

    LField := LObject.GetValue('averagePendingPriority');
    if LField = nil then
      raise ProtocolError(AHttpStatus,
        'Campo "averagePendingPriority" ausente.');
    if LField is TJSONNull then
    begin
      Result.AveragePendingPriority := 0;
      Result.HasAveragePendingPriority := False;
    end
    else if LField is TJSONNumber then
    begin
      try
        LAverage := TJSONNumber(LField).AsDouble;
      except
        raise ProtocolError(AHttpStatus,
          'Campo "averagePendingPriority" inválido.');
      end;
      if (LAverage < 0) or (LAverage <> LAverage) then
        raise ProtocolError(AHttpStatus,
          'Campo "averagePendingPriority" inválido.');
      Result.AveragePendingPriority := LAverage;
      Result.HasAveragePendingPriority := True;
    end
    else
      raise ProtocolError(AHttpStatus,
        'Campo "averagePendingPriority" inválido.');
  finally
    LValue.Free;
  end;
end;

function BuildChangeStatusJson(const AStatus: TClientTaskStatus): string;
var
  LObject: TJSONObject;
begin
  LObject := TJSONObject.Create;
  try
    LObject.AddPair('status', TJSONString.Create(
      TaskStatusToApiString(AStatus)));
    Result := LObject.ToJSON;
  finally
    LObject.Free;
  end;
end;

/// <summary>
///   Converts a documented API error response into a typed, user-safe
///   exception. Technical details stay in Issues/message; no request headers
///   (such as X-API-Key) are included.
/// </summary>
function BuildApiError(const AStatus: Integer;
  const ABody: string): ETaskApiException;
var
  LValue: TJSONValue;
  LRoot, LErrorObject, LDetailObject: TJSONObject;
  LErrorValue, LDetailsValue: TJSONValue;
  LDetails: TJSONArray;
  LCode, LMessage, LFieldName, LDetailMessage: string;
  LIssues: TValidationIssues;
  I: Integer;
  LFriendly: string;
begin
  LCode := '';
  LMessage := '';
  LIssues := nil;
  LValue := nil;
  try
    try
      LValue := TJSONObject.ParseJSONValue(ABody);
      if LValue is TJSONObject then
      begin
        LRoot := TJSONObject(LValue);
        LErrorValue := LRoot.GetValue('error');
        if LErrorValue is TJSONObject then
        begin
          LErrorObject := TJSONObject(LErrorValue);
          if not TryReadJsonString(LErrorObject.GetValue('code'), LCode) then
            LCode := '';
          if not TryReadJsonString(LErrorObject.GetValue('message'), LMessage) then
            LMessage := '';
          LDetailsValue := LErrorObject.GetValue('details');
          if LDetailsValue is TJSONArray then
          begin
            LDetails := TJSONArray(LDetailsValue);
            for I := 0 to LDetails.Count - 1 do
            begin
              if LDetails.Items[I] is TJSONObject then
              begin
                LDetailObject := TJSONObject(LDetails.Items[I]);
                LFieldName := '';
                LDetailMessage := '';
                TryReadJsonString(LDetailObject.GetValue('field'), LFieldName);
                TryReadJsonString(LDetailObject.GetValue('message'), LDetailMessage);
                if LFieldName <> '' then
                  AppendValidationIssue(LIssues, LFieldName, LDetailMessage);
              end;
            end;
          end;
        end;
      end;
    except
      // Malformed error bodies fall back to status-based messages below.
      LCode := '';
      LMessage := '';
      LIssues := nil;
    end;
  finally
    LValue.Free;
  end;

  if SameText(LCode, 'VALIDATION_ERROR') or
    ((AStatus = 400) and (Length(LIssues) > 0)) then
  begin
    if LCode = '' then
      LCode := 'VALIDATION_ERROR';
    Exit(ETaskApiValidationException.Create(
      'Os dados enviados são inválidos. Corrija os campos e tente novamente.',
      LIssues, AStatus, LCode));
  end;

  if SameText(LCode, 'UNAUTHORIZED') or (AStatus = 401) then
    LFriendly := 'Acesso não autorizado (HTTP 401). Verifique se a chave ' +
      'de API configurada em TASK_CLIENT_API_KEY está correta.'
  else if SameText(LCode, 'DATABASE_UNAVAILABLE') then
    LFriendly := 'O serviço está temporariamente indisponível: não foi ' +
      'possível acessar o banco de dados (HTTP 503). Tente novamente.'
  else if SameText(LCode, 'SERVICE_UNAVAILABLE') then
    LFriendly := 'O serviço está temporariamente indisponível (HTTP 503). ' +
      'Tente novamente em instantes.'
  else if SameText(LCode, 'NOT_FOUND') or (AStatus = 404) then
    LFriendly := 'Recurso não encontrado no serviço (HTTP 404). Verifique ' +
      'se TASK_CLIENT_BASE_URL aponta para /api/v1 do serviço correto ou ' +
      'se o recurso/tarefa ainda existe.'
  else if SameText(LCode, 'INTERNAL_ERROR') or (AStatus >= 500) then
    LFriendly := Format(
      'O serviço não conseguiu concluir a operação (HTTP %d). Tente novamente.',
      [AStatus])
  else if LCode <> '' then
    LFriendly := Format('O serviço rejeitou a requisição (HTTP %d, %s).',
      [AStatus, LCode])
  else
    LFriendly := Format(
      'O serviço respondeu com erro inesperado (HTTP %d).', [AStatus]);

  if LMessage <> '' then
    LFriendly := LFriendly + ' Detalhe: ' + LMessage;
  Result := ETaskApiException.Create(LFriendly, LCode, AStatus);
end;

{ TTaskApiClient }

constructor TTaskApiClient.Create(const ATransport: IHttpTransport);
begin
  inherited Create;
  if ATransport = nil then
    raise EArgumentNilException.Create('ATransport');
  FTransport := ATransport;
end;

function TTaskApiClient.ListTasks: TTaskItems;
var
  LResponse: THttpTransportResponse;
begin
  LResponse := FTransport.Send('GET', '/tasks', '');
  if LResponse.StatusCode <> 200 then
    raise BuildApiError(LResponse.StatusCode, LResponse.Body);
  Result := ParseTaskArray(LResponse.Body, LResponse.StatusCode);
end;

function TTaskApiClient.CreateTask(const ATitle: string;
  const APriority: Integer): TTaskItem;
var
  LResponse: THttpTransportResponse;
  LBody: string;
begin
  LBody := BuildCreateTaskJson(ATitle, APriority);
  LResponse := FTransport.Send('POST', '/tasks', LBody);
  if (LResponse.StatusCode < 200) or (LResponse.StatusCode >= 300) then
    raise BuildApiError(LResponse.StatusCode, LResponse.Body);
  Result := ParseSingleTask(LResponse.Body, LResponse.StatusCode);
end;

function TTaskApiClient.ChangeTaskStatus(const AId: Integer;
  const AStatus: TClientTaskStatus): TTaskItem;
var
  LResponse: THttpTransportResponse;
  LPath: string;
begin
  LPath := '/tasks/' + IntToStr(AId) + '/status';
  LResponse := FTransport.Send('PATCH', LPath,
    BuildChangeStatusJson(AStatus));
  if LResponse.StatusCode <> 200 then
    raise BuildApiError(LResponse.StatusCode, LResponse.Body);
  Result := ParseSingleTask(LResponse.Body, LResponse.StatusCode);
  if Result.Id <> AId then
    raise ProtocolError(LResponse.StatusCode,
      'A tarefa retornada não corresponde ao id solicitado.');
  if Result.Status <> AStatus then
    raise ProtocolError(LResponse.StatusCode,
      'O status retornado não corresponde ao status solicitado.');
end;

procedure TTaskApiClient.DeleteTask(const AId: Integer);
var
  LResponse: THttpTransportResponse;
begin
  LResponse := FTransport.Send('DELETE', '/tasks/' + IntToStr(AId), '');
  if (LResponse.StatusCode < 200) or (LResponse.StatusCode >= 300) then
    raise BuildApiError(LResponse.StatusCode, LResponse.Body);
end;

function TTaskApiClient.GetStatistics: TTaskStatistics;
var
  LResponse: THttpTransportResponse;
begin
  LResponse := FTransport.Send('GET', '/statistics', '');
  if LResponse.StatusCode <> 200 then
    raise BuildApiError(LResponse.StatusCode, LResponse.Body);
  Result := ParseStatisticsBody(LResponse.Body, LResponse.StatusCode);
end;

end.
