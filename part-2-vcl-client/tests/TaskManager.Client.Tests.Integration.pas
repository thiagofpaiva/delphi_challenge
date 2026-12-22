/// <summary>
///   Real client-to-service integration tests for F02. They use the same
///   THttpTransport/TTaskApiClient adapters as the VCL application and require
///   a running Part 1 service configured with an isolated test database.
///   Configuration comes from TASK_CLIENT_TEST_* environment variables set by
///   tests/e2e/verify-f02.ps1; no tasks are stored locally by the client.
/// </summary>
unit TaskManager.Client.Tests.Integration;

interface

uses
  Winapi.Windows,
  System.SysUtils,
  System.DateUtils,
  DUnitX.TestFramework,
  TaskManager.Client.Types,
  TaskManager.Client.Ports,
  TaskManager.Client.Config,
  TaskManager.Client.HttpTransport,
  TaskManager.Client.TaskApiClient,
  TaskManager.Client.Tests.Support;

type
  [TestFixture]
  TClientEmptyListIntegrationTests = class
  public
    [Test]
    procedure EmptyListIsReturnedFromFreshDatabase;
  end;

  [TestFixture]
  TClientOpenAuthIntegrationTests = class
  public
    [Test]
    procedure MissingApiKeyIsIgnoredWhenServiceHasNoAuth;
  end;

  [TestFixture]
  TClientKeyedAuthIntegrationTests = class
  public
    [Test]
    procedure WrongAndMissingKeysFailWith401AndCorrectKeyWorks;
  end;

  [TestFixture]
  TClientF03IntegrationTests = class
  public
    [Test]
    procedure ChangeStatusCyclesBetweenCompletedAndPending;
    [Test]
    procedure DeleteTaskRemovesItAndSubsequentActionsReportNotFound;
    [Test]
    procedure MissingServiceReportsTransportErrorForActions;
  end;

  [TestFixture]
  TClientF04EmptyDbStatisticsIntegrationTests = class
  public
    /// <summary>
    ///   Requires a fresh/empty test database (run right after truncation,
    ///   before other fixtures). Leaves the database empty again.
    /// </summary>
    [Test]
    procedure FreshDatabaseStatisticsReflectCreateCompleteReopenDelete;
  end;

  [TestFixture]
  TClientF04StatisticsIntegrationTests = class
  public
    [Test]
    procedure StatisticsMatchPersistedTasksAcrossMutations;
    [Test]
    procedure MissingServiceReportsTransportErrorForStatistics;
  end;

  [TestFixture]
  TClientApiIntegrationTests = class
  private
    function CreateApiFromEnvironment: ITaskApi;
    function MakeSettingsFromEnvironment: TClientSettings;
  public
    [Test]
    procedure CreatesAndListsPendingTaskThroughRealService;
    [Test]
    procedure TrimsTitleAndPreservesUnicodeRoundTrip;
    [Test]
    procedure ServerValidationErrorIsMapped;
    [Test]
    procedure ListAfterRestartContainsPersistedTask;
    [Test]
    procedure MissingServiceProducesFriendlyTransportError;
  end;

implementation

function TestBaseUrl: string;
begin
  Result := Trim(GetEnvironmentVariable('TASK_CLIENT_TEST_BASE_URL'));
  if Result = '' then
    raise Exception.Create(
      'TASK_CLIENT_TEST_BASE_URL is required for integration tests.');
end;

function TestApiKey: string;
begin
  Result := GetEnvironmentVariable('TASK_CLIENT_TEST_API_KEY');
end;

function UniqueSuffix: string;
begin
  Result := FormatDateTime('yyyymmddhhnnsszzz', Now) + '-' +
    IntToStr(GetCurrentThreadId) + '-' + IntToStr(Random(MaxInt));
end;

function MakeClient(const ABaseUrl, AApiKey: string): ITaskApi;
var
  LSettings: TClientSettings;
begin
  LSettings := ParseClientSettings(ABaseUrl, AApiKey, '2000', '5000');
  Result := TTaskApiClient.Create(THttpTransport.Create(LSettings));
end;

function FindTaskById(const ATasks: TTaskItems;
  const AId: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to High(ATasks) do
    if ATasks[I].Id = AId then
      Exit(I);
  Result := -1;
end;

function FindTaskByTitle(const ATasks: TTaskItems;
  const ATitle: string): Integer;
var
  I: Integer;
begin
  for I := 0 to High(ATasks) do
    if ATasks[I].Title = ATitle then
      Exit(I);
  Result := -1;
end;

{ TClientEmptyListIntegrationTests }

procedure TClientEmptyListIntegrationTests.EmptyListIsReturnedFromFreshDatabase;
var
  LApi: ITaskApi;
  LTasks: TTaskItems;
begin
  LApi := MakeClient(TestBaseUrl, TestApiKey);
  LTasks := LApi.ListTasks;
  Assert.AreEqual(0, Length(LTasks),
    'Fresh test database must produce an empty list from the real service.');
end;

{ TClientOpenAuthIntegrationTests }

procedure TClientOpenAuthIntegrationTests.MissingApiKeyIsIgnoredWhenServiceHasNoAuth;
var
  LApi: ITaskApi;
  LTitle: string;
  LCreated: TTaskItem;
  LTasks: TTaskItems;
begin
  LApi := MakeClient(TestBaseUrl, '');
  LTitle := 'F02-E2E-open-' + UniqueSuffix;
  LCreated := LApi.CreateTask(LTitle, 3);
  Assert.IsTrue(LCreated.Id > 0);
  LTasks := LApi.ListTasks;
  Assert.IsTrue(FindTaskById(LTasks, LCreated.Id) >= 0,
    'Created task must be listed when service auth is disabled.');
end;

{ TClientKeyedAuthIntegrationTests }

procedure TClientKeyedAuthIntegrationTests.WrongAndMissingKeysFailWith401AndCorrectKeyWorks;
var
  LWrongApi, LMissingApi, LGoodApi: ITaskApi;
  LCapture: TErrorCapture;
  LTitle: string;
  LTask: TTaskItem;
  LTasks: TTaskItems;
begin
  LWrongApi := MakeClient(TestBaseUrl, 'definitely-wrong-e2e-key');
  LCapture := CaptureError(
    procedure
    begin
      LWrongApi.ListTasks;
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual('ETaskApiException', LCapture.ClassName);
  Assert.AreEqual(401, LCapture.HttpStatus);
  Assert.AreEqual('UNAUTHORIZED', LCapture.ErrorCode);
  Assert.IsTrue(Pos('chave de API', LCapture.MessageText) > 0);
  Assert.IsFalse(Pos('definitely-wrong-e2e-key', LCapture.MessageText) > 0);

  LMissingApi := MakeClient(TestBaseUrl, '');
  LCapture := CaptureError(
    procedure
    begin
      LMissingApi.ListTasks;
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual(401, LCapture.HttpStatus);
  Assert.AreEqual('UNAUTHORIZED', LCapture.ErrorCode);

  LGoodApi := MakeClient(TestBaseUrl, TestApiKey);
  LTitle := 'F02-E2E-keyed-' + UniqueSuffix;
  LTask := LGoodApi.CreateTask(LTitle, 11);
  Assert.IsTrue(LTask.Id > 0);
  LTasks := LGoodApi.ListTasks;
  Assert.IsTrue(FindTaskById(LTasks, LTask.Id) >= 0,
    'Correct API key must allow create and list.');
end;

{ TClientF03IntegrationTests }

procedure TClientF03IntegrationTests.ChangeStatusCyclesBetweenCompletedAndPending;
var
  LApi: ITaskApi;
  LCreated, LCompleted, LPending: TTaskItem;
  LTasks: TTaskItems;
  LIndex: Integer;
begin
  LApi := MakeClient(TestBaseUrl, TestApiKey);
  LCreated := LApi.CreateTask('F03-E2E-cycle-' + UniqueSuffix, 6);
  Assert.AreEqual(Ord(ctsPending), Ord(LCreated.Status));

  LCompleted := LApi.ChangeTaskStatus(LCreated.Id, ctsCompleted);
  Assert.AreEqual(LCreated.Id, LCompleted.Id,
    'Status change must affect the selected identity.');
  Assert.AreEqual(Ord(ctsCompleted), Ord(LCompleted.Status));
  Assert.IsTrue(LCompleted.HasCompletedAt);
  LTasks := LApi.ListTasks;
  LIndex := FindTaskById(LTasks, LCreated.Id);
  Assert.IsTrue(LIndex >= 0);
  Assert.AreEqual(Ord(ctsCompleted), Ord(LTasks[LIndex].Status));
  Assert.IsTrue(LTasks[LIndex].HasCompletedAt);

  LPending := LApi.ChangeTaskStatus(LCreated.Id, ctsPending);
  Assert.AreEqual(LCreated.Id, LPending.Id);
  Assert.AreEqual(Ord(ctsPending), Ord(LPending.Status));
  Assert.IsFalse(LPending.HasCompletedAt);
  LTasks := LApi.ListTasks;
  LIndex := FindTaskById(LTasks, LCreated.Id);
  Assert.IsTrue(LIndex >= 0);
  Assert.AreEqual(Ord(ctsPending), Ord(LTasks[LIndex].Status));
  Assert.IsFalse(LTasks[LIndex].HasCompletedAt);
end;

procedure TClientF03IntegrationTests.DeleteTaskRemovesItAndSubsequentActionsReportNotFound;
var
  LApi: ITaskApi;
  LCreated: TTaskItem;
  LTasks: TTaskItems;
  LCapture: TErrorCapture;
begin
  LApi := MakeClient(TestBaseUrl, TestApiKey);
  LCreated := LApi.CreateTask('F03-E2E-delete-' + UniqueSuffix, 4);
  LApi.DeleteTask(LCreated.Id);
  LTasks := LApi.ListTasks;
  Assert.IsTrue(FindTaskById(LTasks, LCreated.Id) < 0,
    'Deleted task must no longer be listed.');

  LCapture := CaptureError(
    procedure
    begin
      LApi.DeleteTask(LCreated.Id);
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual('ETaskApiException', LCapture.ClassName);
  Assert.AreEqual(404, LCapture.HttpStatus);
  Assert.AreEqual('NOT_FOUND', LCapture.ErrorCode);

  LCapture := CaptureError(
    procedure
    begin
      LApi.ChangeTaskStatus(LCreated.Id, ctsCompleted);
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual(404, LCapture.HttpStatus);
  Assert.AreEqual('NOT_FOUND', LCapture.ErrorCode);
end;

procedure TClientF03IntegrationTests.MissingServiceReportsTransportErrorForActions;
var
  LSettings: TClientSettings;
  LApi: ITaskApi;
  LCapture: TErrorCapture;
begin
  LSettings := ParseClientSettings('http://127.0.0.1:1/api/v1',
    'secret-f03-not-in-message', '500', '1000');
  LApi := TTaskApiClient.Create(THttpTransport.Create(LSettings));

  LCapture := CaptureError(
    procedure
    begin
      LApi.ChangeTaskStatus(1, ctsCompleted);
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual('ETaskApiTransportException', LCapture.ClassName);
  Assert.AreEqual('TRANSPORT_ERROR', LCapture.ErrorCode);
  Assert.IsTrue(Pos('Serviço indisponível', LCapture.MessageText) > 0);
  Assert.IsFalse(Pos('secret-f03-not-in-message',
    LCapture.MessageText) > 0);

  LCapture := CaptureError(
    procedure
    begin
      LApi.DeleteTask(1);
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual('ETaskApiTransportException', LCapture.ClassName);
  Assert.IsFalse(Pos('secret-f03-not-in-message',
    LCapture.MessageText) > 0);
end;

procedure AssertStatisticsMatchList(const AStats: TTaskStatistics;
  const ATasks: TTaskItems);
var
  I, LPendingCount, LExpectedRecent, LExpectedTotal: Integer;
  LSum: Int64;
  LNowUtc, LCutoff: TDateTime;
  LTask: TTaskItem;
  LHasAverage: Boolean;
  LExpectedAverage: Double;
begin
  LNowUtc := TTimeZone.Local.ToUniversalTime(Now);
  LCutoff := LNowUtc - 7.0;
  LPendingCount := 0;
  LSum := 0;
  LExpectedRecent := 0;
  for I := 0 to High(ATasks) do
  begin
    LTask := ATasks[I];
    if LTask.Status = ctsPending then
    begin
      Inc(LPendingCount);
      Inc(LSum, LTask.Priority);
    end;
    if (LTask.Status = ctsCompleted) and LTask.HasCompletedAt and
      (LTask.CompletedAtUtc >= LCutoff) and (LTask.CompletedAtUtc <= LNowUtc) then
      Inc(LExpectedRecent);
  end;
  LExpectedTotal := Length(ATasks);
  LHasAverage := LPendingCount > 0;
  if LHasAverage then
    LExpectedAverage := LSum / LPendingCount
  else
    LExpectedAverage := 0;

  Assert.AreEqual(LExpectedTotal, AStats.TotalTasks, 'totalTasks vs list');
  Assert.AreEqual(LHasAverage, AStats.HasAveragePendingPriority,
    'average availability vs pending tasks');
  if LHasAverage then
    Assert.IsTrue(Abs(AStats.AveragePendingPriority - LExpectedAverage) <
      0.001, 'averagePendingPriority vs list average');
  Assert.AreEqual(LExpectedRecent, AStats.RecentlyCompletedLast7Days,
    'recentlyCompletedLast7Days vs list window');
end;

{ TClientF04EmptyDbStatisticsIntegrationTests }

procedure TClientF04EmptyDbStatisticsIntegrationTests.FreshDatabaseStatisticsReflectCreateCompleteReopenDelete;
var
  LApi: ITaskApi;
  LStats: TTaskStatistics;
  LCreated: TTaskItem;
begin
  LApi := MakeClient(TestBaseUrl, TestApiKey);

  LStats := LApi.GetStatistics;
  Assert.AreEqual(0, LStats.TotalTasks, 'empty database totalTasks');
  Assert.IsFalse(LStats.HasAveragePendingPriority,
    'empty database average must be unavailable (null), not zero');
  Assert.AreEqual(0, LStats.RecentlyCompletedLast7Days,
    'empty database recent completions');

  LCreated := LApi.CreateTask('F04-E2E-stats-' + UniqueSuffix, 8);
  try
    LStats := LApi.GetStatistics;
    Assert.AreEqual(1, LStats.TotalTasks, 'total after create');
    Assert.IsTrue(LStats.HasAveragePendingPriority,
      'pending task yields an available average');
    Assert.IsTrue(Abs(LStats.AveragePendingPriority - 8.0) < 0.001,
      'average pending priority after create');
    Assert.AreEqual(0, LStats.RecentlyCompletedLast7Days,
      'pending task is not recently completed');

    LApi.ChangeTaskStatus(LCreated.Id, ctsCompleted);
    LStats := LApi.GetStatistics;
    Assert.AreEqual(1, LStats.TotalTasks, 'total after complete');
    Assert.IsFalse(LStats.HasAveragePendingPriority,
      'no pending tasks means unavailable average, not zero');
    Assert.AreEqual(1, LStats.RecentlyCompletedLast7Days,
      'completing now counts in last 7 days');

    LApi.ChangeTaskStatus(LCreated.Id, ctsPending);
    LStats := LApi.GetStatistics;
    Assert.AreEqual(1, LStats.TotalTasks, 'total after reopen');
    Assert.IsTrue(LStats.HasAveragePendingPriority,
      'reopened task is pending again');
    Assert.IsTrue(Abs(LStats.AveragePendingPriority - 8.0) < 0.001);
    Assert.AreEqual(0, LStats.RecentlyCompletedLast7Days,
      'returning to pending removes it from recently completed count');

    LApi.ChangeTaskStatus(LCreated.Id, ctsCompleted);
    LStats := LApi.GetStatistics;
    Assert.AreEqual(1, LStats.RecentlyCompletedLast7Days,
      'completing again establishes a new recent completion');
  finally
    LApi.DeleteTask(LCreated.Id);
  end;

  LStats := LApi.GetStatistics;
  Assert.AreEqual(0, LStats.TotalTasks, 'total after deleting test task');
  Assert.IsFalse(LStats.HasAveragePendingPriority,
    'no pending tasks after delete');
  Assert.AreEqual(0, LStats.RecentlyCompletedLast7Days,
    'deleted task is excluded from recent completions');
end;

{ TClientF04StatisticsIntegrationTests }

procedure TClientF04StatisticsIntegrationTests.StatisticsMatchPersistedTasksAcrossMutations;
var
  LApi: ITaskApi;
  LFirst, LSecond: TTaskItem;
  LTasks: TTaskItems;
  LStats: TTaskStatistics;
begin
  LApi := MakeClient(TestBaseUrl, TestApiKey);
  LFirst := LApi.CreateTask('F04-E2E-consistency-a-' + UniqueSuffix, 10);
  LSecond := LApi.CreateTask('F04-E2E-consistency-b-' + UniqueSuffix, 20);
  try
    LTasks := LApi.ListTasks;
    LStats := LApi.GetStatistics;
    AssertStatisticsMatchList(LStats, LTasks);

    LApi.ChangeTaskStatus(LFirst.Id, ctsCompleted);
    LTasks := LApi.ListTasks;
    LStats := LApi.GetStatistics;
    AssertStatisticsMatchList(LStats, LTasks);

    LApi.ChangeTaskStatus(LFirst.Id, ctsPending);
    LTasks := LApi.ListTasks;
    LStats := LApi.GetStatistics;
    AssertStatisticsMatchList(LStats, LTasks);

    LApi.DeleteTask(LSecond.Id);
    LTasks := LApi.ListTasks;
    LStats := LApi.GetStatistics;
    AssertStatisticsMatchList(LStats, LTasks);
  finally
    try
      LApi.DeleteTask(LFirst.Id);
    except
      // Already gone is fine during cleanup.
    end;
    try
      LApi.DeleteTask(LSecond.Id);
    except
      // Already gone is fine during cleanup.
    end;
  end;

  LTasks := LApi.ListTasks;
  LStats := LApi.GetStatistics;
  AssertStatisticsMatchList(LStats, LTasks);
end;

procedure TClientF04StatisticsIntegrationTests.MissingServiceReportsTransportErrorForStatistics;
var
  LSettings: TClientSettings;
  LApi: ITaskApi;
  LCapture: TErrorCapture;
begin
  LSettings := ParseClientSettings('http://127.0.0.1:1/api/v1',
    'secret-f04-not-in-message', '500', '1000');
  LApi := TTaskApiClient.Create(THttpTransport.Create(LSettings));
  LCapture := CaptureError(
    procedure
    begin
      LApi.GetStatistics;
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual('ETaskApiTransportException', LCapture.ClassName);
  Assert.AreEqual('TRANSPORT_ERROR', LCapture.ErrorCode);
  Assert.IsTrue(Pos('Serviço indisponível', LCapture.MessageText) > 0);
  Assert.IsFalse(Pos('secret-f04-not-in-message',
    LCapture.MessageText) > 0);
end;

{ TClientApiIntegrationTests }

function TClientApiIntegrationTests.MakeSettingsFromEnvironment: TClientSettings;
begin
  Result := ParseClientSettings(TestBaseUrl, TestApiKey, '2000', '5000');
end;

function TClientApiIntegrationTests.CreateApiFromEnvironment: ITaskApi;
begin
  Result := TTaskApiClient.Create(
    THttpTransport.Create(MakeSettingsFromEnvironment));
end;

procedure TClientApiIntegrationTests.CreatesAndListsPendingTaskThroughRealService;
var
  LApi: ITaskApi;
  LTitle: string;
  LCreated: TTaskItem;
  LTasks: TTaskItems;
  LIndex: Integer;
begin
  LApi := CreateApiFromEnvironment;
  LTitle := Trim(GetEnvironmentVariable('TASK_CLIENT_TEST_TASK_TITLE'));
  if LTitle = '' then
    LTitle := 'F02-E2E-' + UniqueSuffix;

  LCreated := LApi.CreateTask(LTitle, 7);
  Assert.IsTrue(LCreated.Id > 0, 'Service must generate a positive id.');
  Assert.AreEqual(LTitle, LCreated.Title);
  Assert.AreEqual(7, LCreated.Priority);
  Assert.AreEqual(Ord(ctsPending), Ord(LCreated.Status),
    'New tasks must start PENDING.');
  Assert.IsFalse(LCreated.HasCompletedAt);

  LTasks := LApi.ListTasks;
  LIndex := FindTaskById(LTasks, LCreated.Id);
  Assert.IsTrue(LIndex >= 0,
    'Task created through the client must appear in GET /api/v1/tasks.');
  Assert.AreEqual(LTitle, LTasks[LIndex].Title);
  Assert.AreEqual(7, LTasks[LIndex].Priority);
  Assert.AreEqual(Ord(ctsPending), Ord(LTasks[LIndex].Status));
end;

procedure TClientApiIntegrationTests.TrimsTitleAndPreservesUnicodeRoundTrip;
var
  LApi: ITaskApi;
  LRawTitle, LExpectedTitle: string;
  LCreated: TTaskItem;
  LTasks: TTaskItems;
  LIndex: Integer;
begin
  LApi := CreateApiFromEnvironment;
  LRawTitle := '  Revisão çãé 漢字 ' + UniqueSuffix + '  ';
  LExpectedTitle := Trim(LRawTitle);
  LCreated := LApi.CreateTask(LRawTitle, 0);
  Assert.AreEqual(LExpectedTitle, LCreated.Title,
    'Service trims outer spaces and client preserves Unicode.');
  Assert.AreEqual(0, LCreated.Priority);
  Assert.AreEqual(Ord(ctsPending), Ord(LCreated.Status));

  LTasks := LApi.ListTasks;
  LIndex := FindTaskById(LTasks, LCreated.Id);
  Assert.IsTrue(LIndex >= 0);
  Assert.AreEqual(LExpectedTitle, LTasks[LIndex].Title);
end;

procedure TClientApiIntegrationTests.ServerValidationErrorIsMapped;
var
  LApi: ITaskApi;
  LCapture: TErrorCapture;
  LHasTitleIssue, LHasPriorityIssue: Boolean;
  I: Integer;
  LLongTitle: string;
begin
  LApi := CreateApiFromEnvironment;

  LCapture := CaptureError(
    procedure
    begin
      LApi.CreateTask('', 1);
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual('ETaskApiValidationException', LCapture.ClassName);
  Assert.AreEqual(400, LCapture.HttpStatus);
  Assert.AreEqual('VALIDATION_ERROR', LCapture.ErrorCode);
  LHasTitleIssue := False;
  for I := 0 to High(LCapture.Issues) do
    if LCapture.Issues[I].FieldName = 'title' then
      LHasTitleIssue := True;
  Assert.IsTrue(LHasTitleIssue, 'Server must report the title field issue.');

  LCapture := CaptureError(
    procedure
    begin
      LApi.CreateTask('Tarefa', -1);
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual('ETaskApiValidationException', LCapture.ClassName);
  Assert.AreEqual(400, LCapture.HttpStatus);
  LHasPriorityIssue := False;
  for I := 0 to High(LCapture.Issues) do
    if LCapture.Issues[I].FieldName = 'priority' then
      LHasPriorityIssue := True;
  Assert.IsTrue(LHasPriorityIssue,
    'Server must report the priority field issue.');

  LLongTitle := StringOfChar('a', 201);
  LCapture := CaptureError(
    procedure
    begin
      LApi.CreateTask(LLongTitle, 1);
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual('ETaskApiValidationException', LCapture.ClassName);
  Assert.AreEqual(400, LCapture.HttpStatus);
end;

procedure TClientApiIntegrationTests.ListAfterRestartContainsPersistedTask;
var
  LApi: ITaskApi;
  LExpectedTitle: string;
  LTasks: TTaskItems;
  LIndex: Integer;
begin
  LExpectedTitle := Trim(GetEnvironmentVariable('TASK_CLIENT_TEST_EXPECT_TITLE'));
  LApi := CreateApiFromEnvironment;
  LTasks := LApi.ListTasks;
  if LExpectedTitle = '' then
  begin
    Assert.IsTrue(TestBaseUrl <> '',
      'No restart expectation configured; service responded to list.');
    Exit;
  end;

  LIndex := FindTaskByTitle(LTasks, LExpectedTitle);
  Assert.IsTrue(LIndex >= 0,
    'Task created before restart must be returned after service restart.');
  Assert.AreEqual(7, LTasks[LIndex].Priority);
  Assert.AreEqual(Ord(ctsPending), Ord(LTasks[LIndex].Status));
end;

procedure TClientApiIntegrationTests.MissingServiceProducesFriendlyTransportError;
var
  LApi: ITaskApi;
  LCapture: TErrorCapture;
  LSettings: TClientSettings;
begin
  LSettings := ParseClientSettings('http://127.0.0.1:1/api/v1',
    'secret-not-in-message', '500', '1000');
  LApi := TTaskApiClient.Create(THttpTransport.Create(LSettings));
  LCapture := CaptureError(
    procedure
    begin
      LApi.ListTasks;
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual('ETaskApiTransportException', LCapture.ClassName);
  Assert.AreEqual('TRANSPORT_ERROR', LCapture.ErrorCode);
  Assert.IsTrue(Pos('127.0.0.1:1', LCapture.MessageText) > 0);
  Assert.IsTrue(Pos('Serviço indisponível', LCapture.MessageText) > 0);
  Assert.IsFalse(Pos('secret-not-in-message', LCapture.MessageText) > 0,
    'Transport errors must never expose the configured API key.');
end;

initialization
  Randomize;
  TDUnitX.RegisterTestFixture(TClientEmptyListIntegrationTests);
  TDUnitX.RegisterTestFixture(TClientOpenAuthIntegrationTests);
  TDUnitX.RegisterTestFixture(TClientKeyedAuthIntegrationTests);
  TDUnitX.RegisterTestFixture(TClientF03IntegrationTests);
  TDUnitX.RegisterTestFixture(TClientF04EmptyDbStatisticsIntegrationTests);
  TDUnitX.RegisterTestFixture(TClientF04StatisticsIntegrationTests);
  TDUnitX.RegisterTestFixture(TClientApiIntegrationTests);

end.
