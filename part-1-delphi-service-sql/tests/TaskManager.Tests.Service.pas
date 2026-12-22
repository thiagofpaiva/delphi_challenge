unit TaskManager.Tests.Service;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  TaskManager.Domain.Task,
  TaskManager.Application.Ports,
  TaskManager.Application.TaskService,
  TaskManager.Tests.Support;

type
  [TestFixture]
  TTaskServiceTests = class
  private
    FRepository: TInMemoryTaskRepository;
    FService: ITaskService;
    procedure ExpectValidationField(const ATitle: string; const APriority: Int64;
      const AExpectedField: string);
  public
    [Setup]
    procedure SetUp;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure CreateTaskNormalizesTitleAndStartsPending;
    [Test]
    procedure CreateTaskRejectsInvalidInputWithoutPersisting;
    [Test]
    procedure ChangeStatusFollowsCompletionTimestampRules;
    [Test]
    procedure GetAndDeleteExistingTask;
    [Test]
    procedure MissingTaskOperationsRaiseNotFound;
    [Test]
    procedure StorageFailurePropagatesAsStorageException;
    [Test]
    procedure ListTasksReturnsRepositoryTasks;
    [Test]
    procedure GetStatisticsReflectsPendingAverageAndUtcWindow;
    [Test]
    procedure GetStatisticsEmptyAndStorageFailure;
  end;

implementation

{ TTaskServiceTests }

procedure TTaskServiceTests.SetUp;
begin
  FRepository := TInMemoryTaskRepository.Create;
  FService := TTaskService.Create(FRepository);
end;

procedure TTaskServiceTests.TearDown;
begin
  FService := nil;
  FRepository := nil;
end;

procedure TTaskServiceTests.ExpectValidationField(const ATitle: string;
  const APriority: Int64; const AExpectedField: string);
var
  LRaised, LFound: Boolean;
  I: Integer;
begin
  LRaised := False;
  try
    FService.CreateTask(ATitle, APriority);
  except
    on E: ETaskValidationException do
    begin
      LRaised := True;
      LFound := False;
      for I := 0 to High(E.Issues) do
        if E.Issues[I].FieldName = AExpectedField then
          LFound := True;
      Assert.IsTrue(LFound, 'Expected issue for ' + AExpectedField);
    end;
  end;
  Assert.IsTrue(LRaised, 'Expected validation exception');
end;

procedure TTaskServiceTests.CreateTaskNormalizesTitleAndStartsPending;
var
  LTask: TTask;
  LTasks: TArray<TTask>;
begin
  LTask := FService.CreateTask('   Prepare report   ', 7);
  Assert.AreEqual(1, LTask.Id);
  Assert.AreEqual('Prepare report', LTask.Title);
  Assert.AreEqual(7, LTask.Priority);
  Assert.AreEqual(tsPending, LTask.Status);
  Assert.IsFalse(LTask.HasCompletedAt);

  LTasks := FService.ListTasks;
  Assert.AreEqual(1, Length(LTasks));
  Assert.AreEqual('Prepare report', LTasks[0].Title);
end;

procedure TTaskServiceTests.CreateTaskRejectsInvalidInputWithoutPersisting;
begin
  ExpectValidationField('', 1, 'title');
  ExpectValidationField('   ', 1, 'title');
  ExpectValidationField('Valid', -1, 'priority');
  ExpectValidationField('Valid', Int64(High(Integer)) + 1, 'priority');
  Assert.AreEqual(0, Length(FService.ListTasks));
end;

procedure TTaskServiceTests.ChangeStatusFollowsCompletionTimestampRules;
var
  LTask: TTask;
  LFirstCompletedAt, LSecondCompletedAt: TDateTime;
begin
  LTask := FService.CreateTask('Status lifecycle', 2);
  Assert.IsFalse(LTask.HasCompletedAt);

  LTask := FService.ChangeStatus(LTask.Id, tsCompleted);
  Assert.AreEqual(tsCompleted, LTask.Status);
  Assert.IsTrue(LTask.HasCompletedAt);
  LFirstCompletedAt := LTask.CompletedAtUtc;

  LTask := FService.ChangeStatus(LTask.Id, tsCompleted);
  Assert.AreEqual(tsCompleted, LTask.Status);
  Assert.IsTrue(LTask.HasCompletedAt);
  Assert.AreEqual(LFirstCompletedAt, LTask.CompletedAtUtc,
    'Repeating COMPLETED must preserve the completion time');

  LTask := FService.ChangeStatus(LTask.Id, tsPending);
  Assert.AreEqual(tsPending, LTask.Status);
  Assert.IsFalse(LTask.HasCompletedAt);

  LTask := FService.ChangeStatus(LTask.Id, tsCompleted);
  Assert.AreEqual(tsCompleted, LTask.Status);
  Assert.IsTrue(LTask.HasCompletedAt);
  LSecondCompletedAt := LTask.CompletedAtUtc;
  Assert.IsTrue(LSecondCompletedAt > LFirstCompletedAt,
    'Completing again after pending must establish a new completion time');
end;

procedure TTaskServiceTests.GetAndDeleteExistingTask;
var
  LTask, LLoaded: TTask;
begin
  LTask := FService.CreateTask('Delete me', 1);
  LLoaded := FService.GetTask(LTask.Id);
  Assert.AreEqual(LTask.Id, LLoaded.Id);
  Assert.AreEqual('Delete me', LLoaded.Title);

  FService.DeleteTask(LTask.Id);
  Assert.AreEqual(0, Length(FService.ListTasks));
end;

procedure TTaskServiceTests.MissingTaskOperationsRaiseNotFound;
begin
  Assert.WillRaise(
    procedure
    begin
      FService.GetTask(999);
    end, ETaskNotFoundException);
  Assert.WillRaise(
    procedure
    begin
      FService.ChangeStatus(999, tsCompleted);
    end, ETaskNotFoundException);
  Assert.WillRaise(
    procedure
    begin
      FService.DeleteTask(999);
    end, ETaskNotFoundException);
end;

procedure TTaskServiceTests.StorageFailurePropagatesAsStorageException;
begin
  FRepository.FailOnInsert := True;
  Assert.WillRaise(
    procedure
    begin
      FService.CreateTask('Will fail', 1);
    end, ETaskStorageException);
  Assert.AreEqual(0, Length(FService.ListTasks));
end;

procedure TTaskServiceTests.ListTasksReturnsRepositoryTasks;
var
  LTasks: TArray<TTask>;
begin
  FRepository.Seed('First', 1);
  FRepository.Seed('Second', 2, tsCompleted, True,
    EncodeDate(2026, 2, 3) + EncodeTime(4, 5, 6, 0));
  LTasks := FService.ListTasks;
  Assert.AreEqual(2, Length(LTasks));
  Assert.AreEqual('First', LTasks[0].Title);
  Assert.AreEqual('Second', LTasks[1].Title);
  Assert.AreEqual(tsCompleted, LTasks[1].Status);
  Assert.IsTrue(LTasks[1].HasCompletedAt);
end;

procedure TTaskServiceTests.GetStatisticsReflectsPendingAverageAndUtcWindow;
var
  LNow: TDateTime;
  LStatistics: TTaskStatistics;
begin
  LNow := EncodeDate(2026, 6, 15) + EncodeTime(12, 0, 0, 0);
  FRepository.StatisticsNowUtc := LNow;
  FRepository.Seed('Pending low', 2);
  FRepository.Seed('Pending high', 5);
  FRepository.Seed('Completed at lower boundary', 0, tsCompleted, True,
    LNow - 7);
  FRepository.Seed('Completed just before window', 0, tsCompleted, True,
    LNow - 7 - 1 / MSecsPerDay);
  FRepository.Seed('Completed at now', 0, tsCompleted, True, LNow);
  FRepository.Seed('Completed in future', 0, tsCompleted, True,
    LNow + 1 / MSecsPerDay);

  LStatistics := FService.GetStatistics;
  Assert.AreEqual(Int64(6), LStatistics.TotalTasks);
  Assert.IsTrue(LStatistics.HasAveragePendingPriority);
  Assert.IsTrue(Abs(LStatistics.AveragePendingPriority - 3.5) < 0.0001,
    'Average of pending priorities 2 and 5');
  Assert.AreEqual(Int64(2), LStatistics.RecentlyCompletedLast7Days);
end;

procedure TTaskServiceTests.GetStatisticsEmptyAndStorageFailure;
var
  LStatistics: TTaskStatistics;
begin
  FRepository.StatisticsNowUtc :=
    EncodeDate(2026, 6, 15) + EncodeTime(12, 0, 0, 0);
  LStatistics := FService.GetStatistics;
  Assert.AreEqual(Int64(0), LStatistics.TotalTasks);
  Assert.IsFalse(LStatistics.HasAveragePendingPriority);
  Assert.IsTrue(LStatistics.AveragePendingPriority = 0);
  Assert.AreEqual(Int64(0), LStatistics.RecentlyCompletedLast7Days);

  FRepository.FailOnStatistics := True;
  Assert.WillRaise(
    procedure
    begin
      LStatistics := FService.GetStatistics;
    end, ETaskStorageException);
end;

initialization
  TDUnitX.RegisterTestFixture(TTaskServiceTests);

end.
