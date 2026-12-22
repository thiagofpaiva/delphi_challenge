/// <summary>
///   Integration tests that exercise the real SQL Server repository and
///   schema. They require a dedicated test database (default:
///   delphi_challenge_test) with 001_create_tasks_schema.sql applied. The
///   fixture deletes all rows from dbo.Tasks before and after every test.
/// </summary>
unit TaskManager.Tests.Integration;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  TaskManager.Domain.Task,
  TaskManager.Application.Ports,
  TaskManager.Infrastructure.Config,
  TaskManager.Infrastructure.SQLServerTaskRepository;

type
  [TestFixture]
  TTaskSqlServerIntegrationTests = class
  private
    FConfig: TServiceConfig;
    FRepository: ITaskRepository;
    FConcreteRepository: TSQLServerTaskRepository;
    procedure CleanTable;
    procedure SeedRawTask(const ATitle: string; const APriority: Integer;
      const AStatus: string; const ACompletedAtUtc: TDateTime;
      const AHasCompletedAt: Boolean);
    function NewRepository: ITaskRepository;
  public
    [Setup]
    procedure SetUp;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure CreateListFindAndRestartPersistence;
    [Test]
    procedure UpdateStatusAppliesCompletionTimestampRules;
    [Test]
    procedure DeleteRemovesTaskAndMissingOperationsReturnFalse;
    [Test]
    procedure ValidationConstraintsExistInSchema;
    [Test]
    procedure CommandTimeoutIsConfiguredAndEnforced;
    [Test]
    procedure StatisticsEmptyTableUsesNullAverageAndZeroCounts;
    [Test]
    procedure StatisticsAggregatesPendingAndInclusiveUtcWindow;
    [Test]
    procedure StatisticsTransitionsAndDeletesUpdateAggregates;
    [Test]
    procedure StatisticsStorageFailureRaisesStorageException;
  end;

implementation

uses
  Winapi.Windows,
  Data.DB,
  FireDAC.Stan.Intf,
  FireDAC.Stan.Option,
  FireDAC.Stan.Param,
  FireDAC.Stan.Def,
  FireDAC.Phys,
  FireDAC.Phys.ODBC,
  FireDAC.Phys.ODBCDef,
  FireDAC.DApt,
  FireDAC.Comp.Client;

function EnvOrDefault(const AName, ADefault: string): string;
var
  LValue: string;
begin
  LValue := Trim(GetEnvironmentVariable(AName));
  if LValue = '' then
    Result := ADefault
  else
    Result := LValue;
end;

{ TTaskSqlServerIntegrationTests }

procedure TTaskSqlServerIntegrationTests.SetUp;
begin
  FConfig := TServiceConfig.Create(
    '127.0.0.1', 8080,
    EnvOrDefault('TASK_TEST_DB_SERVER', 'localhost'),
    EnvOrDefault('TASK_TEST_DB_DATABASE', 'delphi_challenge_test'),
    '', '', 'ODBC Driver 17 for SQL Server',
    True, True, 10, '');
  FConcreteRepository := TSQLServerTaskRepository.Create(FConfig);
  FRepository := FConcreteRepository;
  CleanTable;
end;

procedure TTaskSqlServerIntegrationTests.TearDown;
begin
  try
    CleanTable;
  finally
    FRepository := nil;
    FConcreteRepository := nil;
    FConfig.Free;
  end;
end;

procedure TTaskSqlServerIntegrationTests.CleanTable;
var
  LTasks: TArray<TTask>;
  I: Integer;
begin
  LTasks := FRepository.ListTasks;
  for I := 0 to High(LTasks) do
    FRepository.DeleteTask(LTasks[I].Id);
end;

function TTaskSqlServerIntegrationTests.NewRepository: ITaskRepository;
begin
  // A separate repository instance simulates a service restart while using
  // the same persisted SQL Server database.
  Result := TSQLServerTaskRepository.Create(FConfig);
end;

procedure TTaskSqlServerIntegrationTests.SeedRawTask(const ATitle: string;
  const APriority: Integer; const AStatus: string;
  const ACompletedAtUtc: TDateTime; const AHasCompletedAt: Boolean);
var
  LConnection: TFDConnection;
  LQuery: TFDQuery;
  LCompletedAtText: string;
begin
  LConnection := TFDConnection.Create(nil);
  try
    ConfigureTaskConnection(LConnection, FConfig);
    LConnection.Connected := True;
    LQuery := TFDQuery.Create(nil);
    try
      LQuery.Connection := LConnection;
      LQuery.SQL.Text :=
        'INSERT INTO dbo.Tasks (Title, Priority, Status, CompletedAt) ' +
        'VALUES (:Title, :Priority, :Status, ' +
        'CASE WHEN :HasCompleted = 1 THEN ' +
        'CONVERT(DATETIME2(7), :CompletedAtText, 126) ELSE NULL END);';
      LQuery.ParamByName('Title').AsString := ATitle;
      LQuery.ParamByName('Priority').AsInteger := APriority;
      LQuery.ParamByName('Status').AsString := AStatus;
      if AHasCompletedAt then
      begin
        LCompletedAtText := FormatDateTime(
          'yyyy"-"mm"-"dd"T"hh":"nn":"ss"."zzz', ACompletedAtUtc);
        LQuery.ParamByName('HasCompleted').AsInteger := 1;
      end
      else
      begin
        LCompletedAtText := '1900-01-01T00:00:00.000';
        LQuery.ParamByName('HasCompleted').AsInteger := 0;
      end;
      LQuery.ParamByName('CompletedAtText').AsString := LCompletedAtText;
      LQuery.ExecSQL;
    finally
      LQuery.Free;
    end;
  finally
    LConnection.Free;
  end;
end;

procedure TTaskSqlServerIntegrationTests.CreateListFindAndRestartPersistence;
var
  LFirst, LSecond, LLoaded: TTask;
  LRestarted: ITaskRepository;
  LTasks: TArray<TTask>;
begin
  LFirst := FRepository.InsertTask('Persist me', 4);
  Assert.IsTrue(LFirst.Id > 0);
  Assert.AreEqual('Persist me', LFirst.Title);
  Assert.AreEqual(4, LFirst.Priority);
  Assert.AreEqual(tsPending, LFirst.Status);
  Assert.IsFalse(LFirst.HasCompletedAt);

  LSecond := FRepository.InsertTask('Second task', 9);
  Assert.IsTrue(LSecond.Id > LFirst.Id);

  Assert.IsTrue(FRepository.FindTaskById(LFirst.Id, LLoaded));
  Assert.AreEqual('Persist me', LLoaded.Title);

  LRestarted := NewRepository;
  LTasks := LRestarted.ListTasks;
  Assert.AreEqual(2, Length(LTasks));
  Assert.AreEqual(LFirst.Id, LTasks[0].Id);
  Assert.AreEqual('Persist me', LTasks[0].Title);
  Assert.AreEqual(4, LTasks[0].Priority);
  Assert.AreEqual(tsPending, LTasks[0].Status);
  Assert.IsFalse(LTasks[0].HasCompletedAt);
  Assert.AreEqual(LSecond.Id, LTasks[1].Id);
  Assert.AreEqual('Second task', LTasks[1].Title);
  LRestarted := nil;
end;

procedure TTaskSqlServerIntegrationTests.UpdateStatusAppliesCompletionTimestampRules;
var
  LTask, LUpdated, LLoaded: TTask;
  LFirstCompletedAt, LSecondCompletedAt: TDateTime;
  LRestarted: ITaskRepository;
begin
  LTask := FRepository.InsertTask('Status rules', 5);

  Assert.IsTrue(FRepository.UpdateStatus(LTask.Id, tsCompleted, LUpdated));
  Assert.AreEqual(tsCompleted, LUpdated.Status);
  Assert.IsTrue(LUpdated.HasCompletedAt);
  Assert.IsTrue(LUpdated.CompletedAtUtc > 0);
  LFirstCompletedAt := LUpdated.CompletedAtUtc;

  Sleep(150);
  Assert.IsTrue(FRepository.UpdateStatus(LTask.Id, tsCompleted, LUpdated));
  Assert.AreEqual(tsCompleted, LUpdated.Status);
  Assert.IsTrue(LUpdated.HasCompletedAt);
  Assert.AreEqual(LFirstCompletedAt, LUpdated.CompletedAtUtc,
    'COMPLETED -> COMPLETED must preserve CompletedAt');

  Assert.IsTrue(FRepository.UpdateStatus(LTask.Id, tsPending, LUpdated));
  Assert.AreEqual(tsPending, LUpdated.Status);
  Assert.IsFalse(LUpdated.HasCompletedAt);
  Assert.IsTrue(LUpdated.CompletedAtUtc = 0);

  // Confirm the cleared timestamp and PENDING status were persisted.
  LRestarted := NewRepository;
  Assert.IsTrue(LRestarted.FindTaskById(LTask.Id, LUpdated));
  Assert.AreEqual(tsPending, LUpdated.Status);
  Assert.IsFalse(LUpdated.HasCompletedAt);
  LRestarted := nil;

  Sleep(150);
  Assert.IsTrue(FRepository.UpdateStatus(LTask.Id, tsCompleted, LUpdated));
  Assert.AreEqual(tsCompleted, LUpdated.Status);
  Assert.IsTrue(LUpdated.HasCompletedAt);
  LSecondCompletedAt := LUpdated.CompletedAtUtc;
  Assert.IsTrue(LSecondCompletedAt > LFirstCompletedAt,
    'Completing again after PENDING must establish a newer CompletedAt');

  LRestarted := NewRepository;
  Assert.IsTrue(LRestarted.FindTaskById(LTask.Id, LLoaded));
  Assert.AreEqual(tsCompleted, LLoaded.Status);
  Assert.IsTrue(LLoaded.HasCompletedAt);
  Assert.AreEqual(LSecondCompletedAt, LLoaded.CompletedAtUtc);
  LRestarted := nil;

  Assert.IsFalse(FRepository.UpdateStatus(2147483647, tsCompleted, LUpdated));
end;

procedure TTaskSqlServerIntegrationTests.DeleteRemovesTaskAndMissingOperationsReturnFalse;
var
  LKeep, LRemove, LLoaded: TTask;
  LTasks: TArray<TTask>;
begin
  LKeep := FRepository.InsertTask('Keep', 1);
  LRemove := FRepository.InsertTask('Remove', 2);

  Assert.IsTrue(FRepository.DeleteTask(LRemove.Id));
  Assert.IsFalse(FRepository.DeleteTask(LRemove.Id));
  Assert.IsFalse(FRepository.FindTaskById(LRemove.Id, LLoaded));

  LTasks := FRepository.ListTasks;
  Assert.AreEqual(1, Length(LTasks));
  Assert.AreEqual(LKeep.Id, LTasks[0].Id);

  Assert.IsFalse(FRepository.FindTaskById(2147483647, LLoaded));
  Assert.IsFalse(FRepository.UpdateStatus(2147483647, tsPending, LLoaded));
  Assert.IsFalse(FRepository.DeleteTask(2147483647));
end;

procedure TTaskSqlServerIntegrationTests.ValidationConstraintsExistInSchema;
var
  LConnection: TFDConnection;

  function TryExecuteRawSql(const ASQL: string): Boolean;
  begin
    try
      LConnection.ExecSQL(ASQL);
      Result := True;
    except
      on E: Exception do
        Result := False;
    end;
  end;

begin
  LConnection := TFDConnection.Create(nil);
  try
    LConnection.LoginPrompt := False;
    LConnection.DriverName := 'ODBC';
    LConnection.Params.Clear;
    LConnection.Params.Add('DriverID=ODBC');
    LConnection.Params.Add('ODBCDriver=' + FConfig.DbOdbcDriver);
    LConnection.Params.Add('ODBCAdvanced=Server=' + FConfig.DbServer +
      ';Database=' + FConfig.DbDatabase +
      ';Encrypt=yes;TrustServerCertificate=yes;Trusted_Connection=Yes');
    LConnection.Connected := True;

    Assert.IsFalse(TryExecuteRawSql(
      'INSERT INTO dbo.Tasks (Title, Priority, Status, CompletedAt) ' +
      'VALUES (N''   '', 1, ''PENDING'', NULL);'),
      'Blank title must be rejected by the schema');
    Assert.IsFalse(TryExecuteRawSql(
      'INSERT INTO dbo.Tasks (Title, Priority, Status, CompletedAt) ' +
      'VALUES (N''Invalid status'', 1, ''DONE'', NULL);'),
      'Unknown status must be rejected by the schema');
    Assert.IsFalse(TryExecuteRawSql(
      'INSERT INTO dbo.Tasks (Title, Priority, Status, CompletedAt) ' +
      'VALUES (N''Missing completion'', 1, ''COMPLETED'', NULL);'),
      'COMPLETED without CompletedAt must be rejected by the schema');
    Assert.IsFalse(TryExecuteRawSql(
      'INSERT INTO dbo.Tasks (Title, Priority, Status, CompletedAt) ' +
      'VALUES (N''Pending with completion'', 1, ''PENDING'', SYSUTCDATETIME());'),
      'PENDING with CompletedAt must be rejected by the schema');
    Assert.IsFalse(TryExecuteRawSql(
      'INSERT INTO dbo.Tasks (Title, Priority, Status, CompletedAt) ' +
      'VALUES (N''Negative priority'', -1, ''PENDING'', NULL);'),
      'Negative priority must be rejected by the schema');
    Assert.IsTrue(TryExecuteRawSql(
      'INSERT INTO dbo.Tasks (Title, Priority, Status, CompletedAt) ' +
      'VALUES (N''Valid row'', 0, ''PENDING'', NULL);'),
      'Valid row must be accepted by the schema');
  finally
    LConnection.Free;
  end;
end;

procedure TTaskSqlServerIntegrationTests.CommandTimeoutIsConfiguredAndEnforced;
var
  LConfig: TServiceConfig;
  LConnection: TFDConnection;
  LStart, LElapsed: Cardinal;
  LTimedOut: Boolean;
begin
  LConfig := TServiceConfig.Create('127.0.0.1', 8080,
    FConfig.DbServer, FConfig.DbDatabase, '', '', FConfig.DbOdbcDriver,
    FConfig.DbEncrypt, FConfig.DbTrustServerCertificate,
    FConfig.DbLoginTimeoutSeconds, '', FConfig.HttpReadTimeoutSeconds, 1);
  LConnection := TFDConnection.Create(nil);
  try
    ConfigureTaskConnection(LConnection, LConfig);
    Assert.AreEqual(Cardinal(1000), LConnection.ResourceOptions.CmdExecTimeout);
    LConnection.Connected := True;

    LTimedOut := False;
    LStart := GetTickCount;
    try
      LConnection.ExecSQL('WAITFOR DELAY ''00:00:02'';');
    except
      on E: Exception do
        LTimedOut := True;
    end;
    LElapsed := GetTickCount - LStart;

    Assert.IsTrue(LTimedOut,
      'WAITFOR DELAY 2s must be interrupted by the 1s command timeout');
    Assert.IsTrue(LElapsed < 1900,
      Format('Command timeout should trigger near 1s; elapsed=%dms', [LElapsed]));
  finally
    LConnection.Free;
    LConfig.Free;
  end;
end;

procedure TTaskSqlServerIntegrationTests.StatisticsEmptyTableUsesNullAverageAndZeroCounts;
var
  LStatistics: TTaskStatistics;
begin
  LStatistics := FRepository.GetStatistics;
  Assert.AreEqual(Int64(0), LStatistics.TotalTasks);
  Assert.IsFalse(LStatistics.HasAveragePendingPriority,
    'No pending tasks must report the average as unavailable');
  Assert.IsTrue(LStatistics.AveragePendingPriority = 0);
  Assert.AreEqual(Int64(0), LStatistics.RecentlyCompletedLast7Days);
end;

procedure TTaskSqlServerIntegrationTests.StatisticsAggregatesPendingAndInclusiveUtcWindow;
var
  LNow: TDateTime;
  LStatistics: TTaskStatistics;
begin
  LNow := EncodeDate(2026, 6, 15) + EncodeTime(12, 0, 0, 0);
  SeedRawTask('Pending low', 2, 'PENDING', 0, False);
  SeedRawTask('Pending high', 5, 'PENDING', 0, False);
  SeedRawTask('Exactly lower boundary', 0, 'COMPLETED', LNow - 7, True);
  SeedRawTask('Before lower boundary', 0, 'COMPLETED',
    LNow - 7 - 1 / MSecsPerDay, True);
  SeedRawTask('Exactly now', 0, 'COMPLETED', LNow, True);
  SeedRawTask('After now', 0, 'COMPLETED',
    LNow + 1 / MSecsPerDay, True);

  LStatistics := FConcreteRepository.GetStatisticsAtUtc(LNow);
  Assert.AreEqual(Int64(6), LStatistics.TotalTasks);
  Assert.IsTrue(LStatistics.HasAveragePendingPriority);
  Assert.IsTrue(Abs(LStatistics.AveragePendingPriority - 3.5) < 0.0001,
    Format('Pending average expected 3.5, got %.6f',
      [LStatistics.AveragePendingPriority]));
  Assert.AreEqual(Int64(2), LStatistics.RecentlyCompletedLast7Days,
    'Inclusive window must count exactly now-7d and exactly now');
end;

procedure TTaskSqlServerIntegrationTests.StatisticsTransitionsAndDeletesUpdateAggregates;
var
  LTask1, LTask2, LUpdated: TTask;
  LStatistics: TTaskStatistics;
  LFirstCompletedAt: TDateTime;
begin
  LTask1 := FRepository.InsertTask('Pending A', 1);
  LTask2 := FRepository.InsertTask('Pending B', 4);

  LStatistics := FRepository.GetStatistics;
  Assert.AreEqual(Int64(2), LStatistics.TotalTasks);
  Assert.IsTrue(LStatistics.HasAveragePendingPriority);
  Assert.IsTrue(Abs(LStatistics.AveragePendingPriority - 2.5) < 0.0001);
  Assert.AreEqual(Int64(0), LStatistics.RecentlyCompletedLast7Days);

  Assert.IsTrue(FRepository.UpdateStatus(LTask1.Id, tsCompleted, LUpdated));
  LFirstCompletedAt := LUpdated.CompletedAtUtc;
  LStatistics := FRepository.GetStatistics;
  Assert.AreEqual(Int64(2), LStatistics.TotalTasks);
  Assert.IsTrue(Abs(LStatistics.AveragePendingPriority - 4.0) < 0.0001,
    'Completed tasks leave the pending average');
  Assert.AreEqual(Int64(1), LStatistics.RecentlyCompletedLast7Days);

  Assert.IsTrue(FRepository.UpdateStatus(LTask1.Id, tsCompleted, LUpdated));
  Assert.AreEqual(LFirstCompletedAt, LUpdated.CompletedAtUtc);
  LStatistics := FRepository.GetStatistics;
  Assert.AreEqual(Int64(1), LStatistics.RecentlyCompletedLast7Days,
    'COMPLETED -> COMPLETED preserves the single counted completion');

  Assert.IsTrue(FRepository.UpdateStatus(LTask1.Id, tsPending, LUpdated));
  LStatistics := FRepository.GetStatistics;
  Assert.IsTrue(LStatistics.HasAveragePendingPriority);
  Assert.IsTrue(Abs(LStatistics.AveragePendingPriority - 2.5) < 0.0001);
  Assert.AreEqual(Int64(0), LStatistics.RecentlyCompletedLast7Days,
    'Returning to PENDING removes it from recently completed');

  Assert.IsTrue(FRepository.UpdateStatus(LTask1.Id, tsCompleted, LUpdated));
  Assert.IsTrue(LUpdated.CompletedAtUtc >= LFirstCompletedAt);
  LStatistics := FRepository.GetStatistics;
  Assert.IsTrue(Abs(LStatistics.AveragePendingPriority - 4.0) < 0.0001);
  Assert.AreEqual(Int64(1), LStatistics.RecentlyCompletedLast7Days);

  Assert.IsTrue(FRepository.DeleteTask(LTask2.Id));
  LStatistics := FRepository.GetStatistics;
  Assert.AreEqual(Int64(1), LStatistics.TotalTasks);
  Assert.IsFalse(LStatistics.HasAveragePendingPriority,
    'Deleting the last pending task makes the average unavailable');
  Assert.AreEqual(Int64(1), LStatistics.RecentlyCompletedLast7Days);

  Assert.IsTrue(FRepository.DeleteTask(LTask1.Id));
  LStatistics := FRepository.GetStatistics;
  Assert.AreEqual(Int64(0), LStatistics.TotalTasks);
  Assert.IsFalse(LStatistics.HasAveragePendingPriority);
  Assert.AreEqual(Int64(0), LStatistics.RecentlyCompletedLast7Days);
end;

procedure TTaskSqlServerIntegrationTests.StatisticsStorageFailureRaisesStorageException;
var
  LConfig: TServiceConfig;
  LBadRepository: ITaskRepository;
begin
  LConfig := TServiceConfig.Create('127.0.0.1', 8080, FConfig.DbServer,
    'delphi_challenge_missing_db_xyz', '', '', FConfig.DbOdbcDriver,
    FConfig.DbEncrypt, FConfig.DbTrustServerCertificate, 2, '', 10, 5);
  LBadRepository := TSQLServerTaskRepository.Create(LConfig);
  try
    Assert.WillRaise(
      procedure
      begin
        LBadRepository.GetStatistics;
      end, ETaskStorageException);
  finally
    LBadRepository := nil;
    LConfig.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTaskSqlServerIntegrationTests);

end.
