/// <summary>
///   SQL Server implementation of ITaskRepository using FireDAC's ODBC
///   driver. Every operation opens and closes its own connection, making the
///   adapter safe to share between Horse/Indy worker threads. All values are sent
///   as bound parameters.
/// </summary>
unit TaskManager.Infrastructure.SQLServerTaskRepository;

interface

uses
  System.SysUtils,
  Data.DB,
  FireDAC.Stan.Intf,
  FireDAC.Stan.Option,
  FireDAC.Stan.Error,
  FireDAC.Stan.Def,
  FireDAC.Stan.Pool,
  FireDAC.Stan.Async,
  FireDAC.Stan.Param,
  FireDAC.Phys,
  FireDAC.Phys.Intf,
  FireDAC.Phys.ODBC,
  FireDAC.Phys.ODBCDef,
  FireDAC.DApt,
  FireDAC.Comp.Client,
  FireDAC.Comp.DataSet,
  TaskManager.Domain.Task,
  TaskManager.Application.Ports,
  TaskManager.Infrastructure.Config;

type
  TSQLServerTaskRepository = class(TInterfacedObject, ITaskRepository)
  private
    FConfig: TServiceConfig;
    function CreateConnection: TFDConnection;
    function ReadTask(const AQuery: TFDQuery): TTask;
    procedure AppendTask(var ATasks: TArray<TTask>; const ATask: TTask);
    function GetStatisticsWithSql(const ASql, ANowUtcText: string): TTaskStatistics;
  public
    constructor Create(const AConfig: TServiceConfig);
    function ListTasks: TArray<TTask>;
    function FindTaskById(const AId: Integer; out ATask: TTask): Boolean;
    function InsertTask(const ATitle: string; const APriority: Integer): TTask;
    function UpdateStatus(const AId: Integer; const ANewStatus: TTaskStatus;
      out ATask: TTask): Boolean;
    function DeleteTask(const AId: Integer): Boolean;
    function GetStatistics: TTaskStatistics;
    /// <summary>
    ///   Runs the same statistics query with an explicit UTC instant. Exposed
    ///   for deterministic boundary tests; production calls GetStatistics,
    ///   which captures SYSUTCDATETIME() once inside SQL Server.
    /// </summary>
    function GetStatisticsAtUtc(const ANowUtc: TDateTime): TTaskStatistics;
  end;

/// <summary>
///   Applies connection parameters, integrated/SQL authentication, TLS
///   options and command timeout to a FireDAC ODBC connection. Exposed so
///   integration tests can verify the same configuration used by the
///   repository.
/// </summary>
procedure ConfigureTaskConnection(const AConnection: TFDConnection;
  const AConfig: TServiceConfig);

implementation

const
  SQL_SELECT_TASK_FIELDS =
    'SELECT Id, Title, Priority, Status, CompletedAt FROM dbo.Tasks ';

  SQL_LIST_TASKS =
    SQL_SELECT_TASK_FIELDS + 'ORDER BY Id ASC;';

  SQL_FIND_TASK =
    SQL_SELECT_TASK_FIELDS + 'WHERE Id = :Id;';

  SQL_INSERT_TASK =
    'INSERT INTO dbo.Tasks (Title, Priority, Status, CompletedAt) ' +
    'OUTPUT INSERTED.Id, INSERTED.Title, INSERTED.Priority, ' +
    'INSERTED.Status, INSERTED.CompletedAt ' +
    'VALUES (:Title, :Priority, ''PENDING'', NULL);';

  {
    Completion timestamp rule (atomic in SQL Server):
    - PENDING -> COMPLETED stamps SYSUTCDATETIME() (UTC).
    - COMPLETED -> PENDING clears CompletedAt.
    - PENDING -> PENDING clears CompletedAt (defensive).
    - COMPLETED -> COMPLETED keeps the existing CompletedAt, so repeating
      the same request is idempotent and does not reset the completion time.
    Both status occurrences use separate parameters because ODBC binds
    positional markers.
  }
  SQL_UPDATE_TASK_STATUS =
    'UPDATE dbo.Tasks ' +
    'SET Status = :NewStatus, ' +
    '    CompletedAt = CASE ' +
    '      WHEN :CheckStatus = ''COMPLETED'' AND Status = ''PENDING'' THEN SYSUTCDATETIME() ' +
    '      WHEN :CheckStatus = ''PENDING'' THEN NULL ' +
    '      ELSE CompletedAt ' +
    '    END ' +
    'OUTPUT INSERTED.Id, INSERTED.Title, INSERTED.Priority, ' +
    'INSERTED.Status, INSERTED.CompletedAt ' +
    'WHERE Id = :Id;';

  SQL_DELETE_TASK =
    'DELETE FROM dbo.Tasks OUTPUT DELETED.Id WHERE Id = :Id;';

  SQL_STATISTICS_AGGREGATE =
    'SELECT ' +
    '  COUNT_BIG(*) AS TotalTasks, ' +
    '  AVG(CASE WHEN Status = ''PENDING'' ' +
    '      THEN CAST(Priority AS DECIMAL(19, 4)) END) AS AveragePendingPriority, ' +
    '  COUNT_BIG(CASE WHEN Status = ''COMPLETED'' ' +
    '      AND CompletedAt >= DATEADD(day, -7, @NowUtc) ' +
    '      AND CompletedAt <= @NowUtc THEN 1 END) AS RecentlyCompletedLast7Days ' +
    'FROM dbo.Tasks;';

  SQL_STATISTICS =
    'DECLARE @NowUtc DATETIME2(7) = SYSUTCDATETIME(); ' +
    SQL_STATISTICS_AGGREGATE;

  SQL_STATISTICS_AT =
    'DECLARE @NowUtc DATETIME2(7) = ' +
    'CONVERT(DATETIME2(7), :NowUtcText, 126); ' +
    SQL_STATISTICS_AGGREGATE;

procedure ResetTask(out ATask: TTask);
begin
  ATask.Id := 0;
  ATask.Title := '';
  ATask.Priority := 0;
  ATask.Status := tsPending;
  ATask.CompletedAtUtc := 0;
  ATask.HasCompletedAt := False;
end;

function BoolYesNo(const AValue: Boolean): string;
begin
  if AValue then
    Result := 'yes'
  else
    Result := 'no';
end;

function OdbcValue(const AValue: string): string;
begin
  if (Pos(';', AValue) > 0) or (Pos('{', AValue) > 0) or
     (Pos('}', AValue) > 0) or (AValue <> Trim(AValue)) then
  begin
    Result := '{' + StringReplace(AValue, '}', '}}', [rfReplaceAll]) + '}';
  end
  else
    Result := AValue;
end;

procedure ConfigureTaskConnection(const AConnection: TFDConnection;
  const AConfig: TServiceConfig);
var
  LAdvanced: string;
begin
  if AConnection = nil then
    raise EArgumentNilException.Create('AConnection');
  if AConfig = nil then
    raise EArgumentNilException.Create('AConfig');

  AConnection.LoginPrompt := False;
  AConnection.DriverName := 'ODBC';
  AConnection.Params.Clear;
  AConnection.Params.Add('DriverID=ODBC');
  AConnection.Params.Add('ODBCDriver=' + AConfig.DbOdbcDriver);
  AConnection.Params.Add('LoginTimeout=' +
    IntToStr(AConfig.DbLoginTimeoutSeconds));

  LAdvanced :=
    'Server=' + OdbcValue(AConfig.DbServer) + ';' +
    'Database=' + OdbcValue(AConfig.DbDatabase) + ';' +
    'Encrypt=' + BoolYesNo(AConfig.DbEncrypt) + ';' +
    'TrustServerCertificate=' +
      BoolYesNo(AConfig.DbTrustServerCertificate);

  if AConfig.DbUserName = '' then
    LAdvanced := LAdvanced + ';Trusted_Connection=Yes'
  else
    LAdvanced := LAdvanced +
      ';UID=' + OdbcValue(AConfig.DbUserName) +
      ';PWD=' + OdbcValue(AConfig.DbPassword);

  AConnection.Params.Add('ODBCAdvanced=' + LAdvanced);
  // FireDAC default is $FFFFFFFF (effectively infinite). Bound every SQL
  // command to the configured number of seconds.
  AConnection.ResourceOptions.CmdExecTimeout :=
    Cardinal(AConfig.DbCommandTimeoutSeconds) * 1000;
end;

{ TSQLServerTaskRepository }

constructor TSQLServerTaskRepository.Create(const AConfig: TServiceConfig);
begin
  inherited Create;
  if AConfig = nil then
    raise EArgumentNilException.Create('AConfig');
  FConfig := AConfig;
end;

function TSQLServerTaskRepository.CreateConnection: TFDConnection;
begin
  Result := TFDConnection.Create(nil);
  try
    ConfigureTaskConnection(Result, FConfig);
  except
    Result.Free;
    raise;
  end;
end;

function TSQLServerTaskRepository.ReadTask(const AQuery: TFDQuery): TTask;
var
  LCompletedAt: TField;
  LStatusText: string;
begin
  Result.Id := AQuery.FieldByName('Id').AsInteger;
  Result.Title := AQuery.FieldByName('Title').AsString;
  Result.Priority := AQuery.FieldByName('Priority').AsInteger;
  LStatusText := AQuery.FieldByName('Status').AsString;
  if not TryParseTaskStatus(LStatusText, Result.Status) then
    raise Exception.Create('Unexpected task status stored in the database.');

  LCompletedAt := AQuery.FieldByName('CompletedAt');
  Result.HasCompletedAt := not LCompletedAt.IsNull;
  if Result.HasCompletedAt then
    Result.CompletedAtUtc := LCompletedAt.AsDateTime
  else
    Result.CompletedAtUtc := 0;
end;

procedure TSQLServerTaskRepository.AppendTask(var ATasks: TArray<TTask>;
  const ATask: TTask);
var
  LCount: Integer;
begin
  LCount := Length(ATasks);
  SetLength(ATasks, LCount + 1);
  ATasks[LCount] := ATask;
end;

function TSQLServerTaskRepository.ListTasks: TArray<TTask>;
var
  LConnection: TFDConnection;
  LQuery: TFDQuery;
begin
  Result := nil;
  LConnection := nil;
  LQuery := nil;
  try
    try
      LConnection := CreateConnection;
      LConnection.Connected := True;

      LQuery := TFDQuery.Create(nil);
      LQuery.Connection := LConnection;
      LQuery.SQL.Text := SQL_LIST_TASKS;
      LQuery.Open;
      while not LQuery.Eof do
      begin
        AppendTask(Result, ReadTask(LQuery));
        LQuery.Next;
      end;
    except
      on E: Exception do
        raise ETaskStorageException.Create('Database operation failed: ' + E.Message);
    end;
  finally
    LQuery.Free;
    LConnection.Free;
  end;
end;

function TSQLServerTaskRepository.FindTaskById(const AId: Integer;
  out ATask: TTask): Boolean;
var
  LConnection: TFDConnection;
  LQuery: TFDQuery;
begin
  Result := False;
  ResetTask(ATask);
  LConnection := nil;
  LQuery := nil;
  try
    try
      LConnection := CreateConnection;
      LConnection.Connected := True;

      LQuery := TFDQuery.Create(nil);
      LQuery.Connection := LConnection;
      LQuery.SQL.Text := SQL_FIND_TASK;
      LQuery.ParamByName('Id').AsInteger := AId;
      LQuery.Open;
      if not LQuery.IsEmpty then
      begin
        ATask := ReadTask(LQuery);
        Result := True;
      end;
    except
      on E: Exception do
        raise ETaskStorageException.Create('Database operation failed: ' + E.Message);
    end;
  finally
    LQuery.Free;
    LConnection.Free;
  end;
end;

function TSQLServerTaskRepository.InsertTask(const ATitle: string;
  const APriority: Integer): TTask;
var
  LConnection: TFDConnection;
  LQuery: TFDQuery;
begin
  ResetTask(Result);
  LConnection := nil;
  LQuery := nil;
  try
    try
      LConnection := CreateConnection;
      LConnection.Connected := True;

      LQuery := TFDQuery.Create(nil);
      LQuery.Connection := LConnection;
      LQuery.SQL.Text := SQL_INSERT_TASK;
      LQuery.ParamByName('Title').AsString := ATitle;
      LQuery.ParamByName('Priority').AsInteger := APriority;
      LQuery.Open;
      if LQuery.IsEmpty then
        raise Exception.Create('INSERT did not return the created task.');
      Result := ReadTask(LQuery);
    except
      on E: Exception do
        raise ETaskStorageException.Create('Database operation failed: ' + E.Message);
    end;
  finally
    LQuery.Free;
    LConnection.Free;
  end;
end;

function TSQLServerTaskRepository.UpdateStatus(const AId: Integer;
  const ANewStatus: TTaskStatus; out ATask: TTask): Boolean;
var
  LConnection: TFDConnection;
  LQuery: TFDQuery;
  LStatusText: string;
begin
  Result := False;
  ResetTask(ATask);
  LStatusText := TaskStatusToString(ANewStatus);
  LConnection := nil;
  LQuery := nil;
  try
    try
      LConnection := CreateConnection;
      LConnection.Connected := True;

      LQuery := TFDQuery.Create(nil);
      LQuery.Connection := LConnection;
      LQuery.SQL.Text := SQL_UPDATE_TASK_STATUS;
      LQuery.ParamByName('NewStatus').AsString := LStatusText;
      LQuery.ParamByName('CheckStatus').AsString := LStatusText;
      LQuery.ParamByName('Id').AsInteger := AId;
      LQuery.Open;
      if not LQuery.IsEmpty then
      begin
        ATask := ReadTask(LQuery);
        Result := True;
      end;
    except
      on E: Exception do
        raise ETaskStorageException.Create('Database operation failed: ' + E.Message);
    end;
  finally
    LQuery.Free;
    LConnection.Free;
  end;
end;

function TSQLServerTaskRepository.DeleteTask(const AId: Integer): Boolean;
var
  LConnection: TFDConnection;
  LQuery: TFDQuery;
begin
  Result := False;
  LConnection := nil;
  LQuery := nil;
  try
    try
      LConnection := CreateConnection;
      LConnection.Connected := True;

      LQuery := TFDQuery.Create(nil);
      LQuery.Connection := LConnection;
      LQuery.SQL.Text := SQL_DELETE_TASK;
      LQuery.ParamByName('Id').AsInteger := AId;
      LQuery.Open;
      Result := not LQuery.IsEmpty;
    except
      on E: Exception do
        raise ETaskStorageException.Create('Database operation failed: ' + E.Message);
    end;
  finally
    LQuery.Free;
    LConnection.Free;
  end;
end;

function FormatUtcParameter(const AValue: TDateTime): string;
begin
  // Explicit ISO-8601 text keeps ODBC binding deterministic and avoids any
  // local-time conversion for DATETIME2 UTC values.
  Result := FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss"."zzz', AValue);
end;

function TSQLServerTaskRepository.GetStatisticsWithSql(const ASql,
  ANowUtcText: string): TTaskStatistics;
var
  LConnection: TFDConnection;
  LQuery: TFDQuery;
  LAverageField: TField;
begin
  Result.TotalTasks := 0;
  Result.HasAveragePendingPriority := False;
  Result.AveragePendingPriority := 0;
  Result.RecentlyCompletedLast7Days := 0;
  LConnection := nil;
  LQuery := nil;
  try
    try
      LConnection := CreateConnection;
      LConnection.Connected := True;

      LQuery := TFDQuery.Create(nil);
      LQuery.Connection := LConnection;
      LQuery.SQL.Text := ASql;
      if ANowUtcText <> '' then
        LQuery.ParamByName('NowUtcText').AsString := ANowUtcText;
      LQuery.Open;
      if LQuery.IsEmpty then
        raise Exception.Create('Statistics query did not return a row.');

      Result.TotalTasks := LQuery.FieldByName('TotalTasks').AsLargeInt;
      LAverageField := LQuery.FieldByName('AveragePendingPriority');
      Result.HasAveragePendingPriority := not LAverageField.IsNull;
      if Result.HasAveragePendingPriority then
        Result.AveragePendingPriority := LAverageField.AsFloat
      else
        Result.AveragePendingPriority := 0;
      Result.RecentlyCompletedLast7Days :=
        LQuery.FieldByName('RecentlyCompletedLast7Days').AsLargeInt;
    except
      on E: Exception do
        raise ETaskStorageException.Create('Database operation failed: ' + E.Message);
    end;
  finally
    LQuery.Free;
    LConnection.Free;
  end;
end;

function TSQLServerTaskRepository.GetStatistics: TTaskStatistics;
begin
  Result := GetStatisticsWithSql(SQL_STATISTICS, '');
end;

function TSQLServerTaskRepository.GetStatisticsAtUtc(
  const ANowUtc: TDateTime): TTaskStatistics;
begin
  Result := GetStatisticsWithSql(SQL_STATISTICS_AT, FormatUtcParameter(ANowUtc));
end;

end.
