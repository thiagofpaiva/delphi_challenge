/// <summary>
///   HTTP/JSON controller for F01 under /api/v1. It validates transport
///   concerns, routes requests to the application service and maps domain and
///   persistence failures to explicit HTTP error responses.
/// </summary>
unit TaskManager.Api.Controller;

interface

uses
  System.SysUtils,
  TaskManager.Domain.Task,
  TaskManager.Application.Ports,
  TaskManager.Api.Types;

type
  TTaskApiController = class
  private
    FService: ITaskService;
    FApiKey: string;
    FOnLog: TLogProc;
    procedure Log(const ALevel, AMessage: string);
    function RouteRequest(const ARequest: THttpRequest): THttpResponse;
    function HandleListTasks: THttpResponse;
    function HandleCreateTask(const ARequest: THttpRequest): THttpResponse;
    function HandleGetTask(const AId: Integer): THttpResponse;
    function HandleChangeStatus(const ARequest: THttpRequest;
      const AId: Integer): THttpResponse;
    function HandleDeleteTask(const AId: Integer): THttpResponse;
    function HandleStatistics: THttpResponse;
    function PrepareJsonBody(const ARequest: THttpRequest;
      out AResponse: THttpResponse): Boolean;
  public
    constructor Create(const AService: ITaskService; const AApiKey: string = '');
    /// <summary>
    ///   Transport-level authorization check used by the HTTP adapter's
    ///   middleware. On the Horse/Indy host the provider buffers the request
    ///   body before middleware executes, so this check runs after transport
    ///   buffering and before routing/JSON parsing; Handle() repeats the check
    ///   as defense in depth.
    /// </summary>
    function IsAuthorized(const ARequest: THttpRequest): Boolean;
    function Handle(const ARequest: THttpRequest): THttpResponse;
    property OnLog: TLogProc read FOnLog write FOnLog;
  end;

implementation

uses
  TaskManager.Api.Json;

const
  API_PREFIX = '/api/v1';
  TASKS_PATH = '/api/v1/tasks';
  STATISTICS_PATH = '/api/v1/statistics';

function SecureEquals(const AProvided, AExpected: string): Boolean;
var
  LProvidedBytes, LExpectedBytes: TBytes;
  I: Integer;
  LDiff: Byte;
begin
  LProvidedBytes := Utf8Bytes(AProvided);
  LExpectedBytes := Utf8Bytes(AExpected);
  if Length(LProvidedBytes) <> Length(LExpectedBytes) then
    Exit(False);
  LDiff := 0;
  for I := 0 to High(LProvidedBytes) do
    LDiff := LDiff or (LProvidedBytes[I] xor LExpectedBytes[I]);
  Result := LDiff = 0;
end;

function TryParseTaskId(const AText: string; out AId: Integer): Boolean;
var
  I: Integer;
  LValue: Int64;
begin
  Result := False;
  AId := 0;
  if AText = '' then
    Exit;
  if AText[1] = '0' then
    Exit;
  for I := 1 to Length(AText) do
    if (AText[I] < '0') or (AText[I] > '9') then
      Exit;
  if not TryStrToInt64(AText, LValue) then
    Exit;
  if (LValue < 1) or (LValue > High(Integer)) then
    Exit;
  AId := Integer(LValue);
  Result := True;
end;

function NormalizeRequestPath(const APath: string): string;
var
  LQueryPos: Integer;
begin
  Result := APath;
  LQueryPos := Pos('?', Result);
  if LQueryPos > 0 then
    Result := Copy(Result, 1, LQueryPos - 1);
  while (Length(Result) > 1) and (Result[Length(Result)] = '/') do
    Result := Copy(Result, 1, Length(Result) - 1);
end;

function JsonError(const AStatusCode: Integer; const ACode, AMessage: string): THttpResponse;
begin
  Result := JsonResponse(AStatusCode, ErrorResponseJson(ACode, AMessage));
end;

function JsonValidationError(const AStatusCode: Integer; const ACode,
  AMessage: string; const AIssues: TValidationIssues): THttpResponse;
begin
  Result := JsonResponse(AStatusCode,
    ErrorResponseJsonWithDetails(ACode, AMessage, AIssues));
end;

function InvalidIdResponse: THttpResponse;
var
  LIssues: TValidationIssues;
begin
  SetLength(LIssues, 1);
  LIssues[0].FieldName := 'id';
  LIssues[0].Message := 'Task id must be a positive integer.';
  Result := JsonValidationError(400, 'VALIDATION_ERROR',
    'The request contains invalid values.', LIssues);
end;

function MethodNotAllowed(const AAllow: string): THttpResponse;
begin
  Result := JsonError(405, 'METHOD_NOT_ALLOWED',
    'The HTTP method is not allowed for this resource.');
  AddResponseHeader(Result, 'Allow', AAllow);
end;

{ TTaskApiController }

constructor TTaskApiController.Create(const AService: ITaskService;
  const AApiKey: string);
begin
  inherited Create;
  if AService = nil then
    raise EArgumentNilException.Create('AService');
  FService := AService;
  FApiKey := AApiKey;
end;

procedure TTaskApiController.Log(const ALevel, AMessage: string);
begin
  if Assigned(FOnLog) then
    FOnLog(ALevel, AMessage);
end;

function TTaskApiController.IsAuthorized(const ARequest: THttpRequest): Boolean;
begin
  if FApiKey = '' then
    Exit(True);
  Result := SecureEquals(HeaderValue(ARequest.Headers, 'X-API-Key'), FApiKey);
end;

function TTaskApiController.PrepareJsonBody(const ARequest: THttpRequest;
  out AResponse: THttpResponse): Boolean;
var
  LContentType, LMediaType: string;
  LSemicolonPos: Integer;
begin
  Result := False;
  AResponse.StatusCode := 0;
  AResponse.ContentType := '';
  AResponse.Body := '';
  AResponse.Headers := nil;

  if Length(ARequest.Body) > API_MAX_REQUEST_BODY_BYTES then
  begin
    AResponse := JsonError(413, 'PAYLOAD_TOO_LARGE',
      'Request body exceeds the maximum allowed size.');
    Exit;
  end;

  LContentType := HeaderValue(ARequest.Headers, 'Content-Type');
  LSemicolonPos := Pos(';', LContentType);
  if LSemicolonPos > 0 then
    LMediaType := Copy(LContentType, 1, LSemicolonPos - 1)
  else
    LMediaType := LContentType;
  LMediaType := Trim(LMediaType);

  if not SameText(LMediaType, 'application/json') then
  begin
    AResponse := JsonError(415, 'UNSUPPORTED_MEDIA_TYPE',
      'Content-Type must be application/json.');
    Exit;
  end;

  Result := True;
end;

function TTaskApiController.Handle(const ARequest: THttpRequest): THttpResponse;
begin
  try
    if not IsAuthorized(ARequest) then
    begin
      Log('WARN', 'Rejected request due to missing or invalid API key for path ' +
        NormalizeRequestPath(ARequest.Path));
      Exit(JsonError(401, 'UNAUTHORIZED',
        'A valid X-API-Key header is required.'));
    end;
    Result := RouteRequest(ARequest);
  except
    on E: ETaskValidationException do
      Result := JsonValidationError(400, 'VALIDATION_ERROR',
        E.Message, E.Issues);
    on E: ETaskNotFoundException do
      Result := JsonError(404, 'NOT_FOUND', E.Message);
    on E: ETaskStorageException do
    begin
      Log('ERROR', 'Task storage failure: ' + E.Message);
      Result := JsonError(503, 'DATABASE_UNAVAILABLE',
        'Task storage is unavailable. Please try again later.');
    end;
    on E: Exception do
    begin
      Log('ERROR', 'Unhandled API error: ' + E.ClassName + ': ' + E.Message);
      Result := JsonError(500, 'INTERNAL_ERROR',
        'An unexpected error occurred.');
    end;
  end;
end;

function TTaskApiController.RouteRequest(const ARequest: THttpRequest): THttpResponse;
var
  LPath, LMethod, LRest, LSubPath, LIdText: string;
  LSlashPos: Integer;
  LId: Integer;
begin
  LPath := NormalizeRequestPath(ARequest.Path);
  LMethod := UpperCase(ARequest.Method);

  if LPath = TASKS_PATH then
  begin
    if LMethod = 'GET' then
      Exit(HandleListTasks);
    if LMethod = 'POST' then
      Exit(HandleCreateTask(ARequest));
    Exit(MethodNotAllowed('GET, POST'));
  end;

  if Copy(LPath, 1, Length(TASKS_PATH) + 1) = TASKS_PATH + '/' then
  begin
    LRest := Copy(LPath, Length(TASKS_PATH) + 2, MaxInt);
    if LRest = '' then
      Exit(JsonError(404, 'NOT_FOUND', 'Resource not found.'));

    LSlashPos := Pos('/', LRest);
    if LSlashPos > 0 then
    begin
      LIdText := Copy(LRest, 1, LSlashPos - 1);
      LSubPath := Copy(LRest, LSlashPos + 1, MaxInt);
      if LSubPath <> 'status' then
        Exit(JsonError(404, 'NOT_FOUND', 'Resource not found.'));
      if not TryParseTaskId(LIdText, LId) then
        Exit(InvalidIdResponse);
      if LMethod = 'PATCH' then
        Exit(HandleChangeStatus(ARequest, LId));
      Exit(MethodNotAllowed('PATCH'));
    end;

    if not TryParseTaskId(LRest, LId) then
      Exit(InvalidIdResponse);
    if LMethod = 'GET' then
      Exit(HandleGetTask(LId));
    if LMethod = 'DELETE' then
      Exit(HandleDeleteTask(LId));
    Exit(MethodNotAllowed('GET, DELETE'));
  end;

  if LPath = STATISTICS_PATH then
  begin
    if LMethod = 'GET' then
      Exit(HandleStatistics);
    Exit(MethodNotAllowed('GET'));
  end;

  if LPath = API_PREFIX then
    Exit(JsonError(404, 'NOT_FOUND',
      'Resource not found. Task capabilities are under ' + TASKS_PATH + '.'));

  Result := JsonError(404, 'NOT_FOUND', 'Resource not found.');
end;

function TTaskApiController.HandleListTasks: THttpResponse;
begin
  Result := JsonResponse(200, TasksToJson(FService.ListTasks));
end;

function TTaskApiController.HandleCreateTask(const ARequest: THttpRequest): THttpResponse;
var
  LResponse: THttpResponse;
  LInput: TCreateTaskInput;
  LIssues: TValidationIssues;
  LTask: TTask;
  LOutcome: TJsonParseOutcome;
begin
  if not PrepareJsonBody(ARequest, LResponse) then
    Exit(LResponse);

  LOutcome := ParseCreateTaskInput(ARequest.Body, LInput, LIssues);
  case LOutcome of
    jpoInvalidJson:
      Exit(JsonError(400, 'INVALID_JSON',
        'Request body must contain valid JSON.'));
    jpoValidationError:
      Exit(JsonValidationError(400, 'VALIDATION_ERROR',
        'The request contains invalid values.', LIssues));
  end;

  LTask := FService.CreateTask(LInput.Title, LInput.Priority);
  Result := JsonResponse(201, TaskToJson(LTask));
  AddResponseHeader(Result, 'Location',
    TASKS_PATH + '/' + IntToStr(LTask.Id));
end;

function TTaskApiController.HandleGetTask(const AId: Integer): THttpResponse;
begin
  Result := JsonResponse(200, TaskToJson(FService.GetTask(AId)));
end;

function TTaskApiController.HandleChangeStatus(const ARequest: THttpRequest;
  const AId: Integer): THttpResponse;
var
  LResponse: THttpResponse;
  LIssues: TValidationIssues;
  LStatus: TTaskStatus;
  LTask: TTask;
  LOutcome: TJsonParseOutcome;
begin
  if not PrepareJsonBody(ARequest, LResponse) then
    Exit(LResponse);

  LOutcome := ParseChangeStatusInput(ARequest.Body, LStatus, LIssues);
  case LOutcome of
    jpoInvalidJson:
      Exit(JsonError(400, 'INVALID_JSON',
        'Request body must contain valid JSON.'));
    jpoValidationError:
      Exit(JsonValidationError(400, 'VALIDATION_ERROR',
        'The request contains invalid values.', LIssues));
  end;

  LTask := FService.ChangeStatus(AId, LStatus);
  Result := JsonResponse(200, TaskToJson(LTask));
end;

function TTaskApiController.HandleDeleteTask(const AId: Integer): THttpResponse;
begin
  FService.DeleteTask(AId);
  Result := EmptyResponse(204);
end;

function TTaskApiController.HandleStatistics: THttpResponse;
begin
  Result := JsonResponse(200, StatisticsToJson(FService.GetStatistics));
end;

end.
