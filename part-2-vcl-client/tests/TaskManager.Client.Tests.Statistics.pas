unit TaskManager.Client.Tests.Statistics;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  TaskManager.Client.Types,
  TaskManager.Client.StatisticsDisplay,
  TaskManager.Client.TaskStatisticsPresenter,
  TaskManager.Client.Tests.Support;

type
  [TestFixture]
  TStatisticsDisplayTests = class
  public
    [Test]
    procedure FormatsNumbersAndNullAverageClearly;
  end;

  [TestFixture]
  TTaskStatisticsPresenterTests = class
  private
    FExecutor: TFakeAsyncExecutor;
    FApi: TFakeTaskApi;
    FView: TFakeTaskStatisticsView;
    FPresenter: TTaskStatisticsPresenter;
  public
    [Setup]
    procedure SetUp;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure LoadShowsLoadingThenStatistics;
    [Test]
    procedure NullAverageIsDisplayedAsUnavailable;
    [Test]
    procedure ServiceErrorAllowsRetryWithFreshData;
    [Test]
    procedure DuplicateLoadIsIgnoredWhileBusy;
    [Test]
    procedure RetryWhileBusySupersedesPendingRequest;
    [Test]
    procedure CloseAndDeactivateIgnoreLateCompletion;
    [Test]
    procedure ExecutorFailureRestoresErrorState;
    [Test]
    procedure UnexpectedErrorUsesGenericMessage;
  end;

implementation

{ TStatisticsDisplayTests }

procedure TStatisticsDisplayTests.FormatsNumbersAndNullAverageClearly;
var
  LDisplay: TStatisticsDisplay;
begin
  LDisplay := BuildStatisticsDisplay(MakeStatistics(3, True, 2.5, 1));
  Assert.AreEqual('3', LDisplay.TotalTasksText);
  Assert.AreEqual('2,5', LDisplay.AveragePendingPriorityText);
  Assert.AreEqual('1', LDisplay.RecentlyCompletedLast7DaysText);

  LDisplay := BuildStatisticsDisplay(MakeStatistics(2, True, 7, 0));
  Assert.AreEqual('2', LDisplay.TotalTasksText);
  Assert.AreEqual('7', LDisplay.AveragePendingPriorityText);
  Assert.AreEqual('0', LDisplay.RecentlyCompletedLast7DaysText);

  LDisplay := BuildStatisticsDisplay(MakeStatistics(4, True, 2.333333, 2));
  Assert.AreEqual('2,3333', LDisplay.AveragePendingPriorityText);

  LDisplay := BuildStatisticsDisplay(MakeStatistics(1, True, 0, 1));
  Assert.AreEqual('0', LDisplay.AveragePendingPriorityText,
    'A real zero average is displayed as zero.');

  LDisplay := BuildStatisticsDisplay(MakeStatistics(0, False, 0, 0));
  Assert.AreEqual('0', LDisplay.TotalTasksText);
  Assert.AreEqual(AVERAGE_PENDING_PRIORITY_UNAVAILABLE_TEXT,
    LDisplay.AveragePendingPriorityText);
  Assert.IsTrue(Pos('Indisponível',
    LDisplay.AveragePendingPriorityText) > 0,
    'Null average must be clearly unavailable, not zero.');
  Assert.AreEqual('0', LDisplay.RecentlyCompletedLast7DaysText);
end;

{ TTaskStatisticsPresenterTests }

procedure TTaskStatisticsPresenterTests.SetUp;
begin
  FExecutor := TFakeAsyncExecutor.Create;
  FApi := TFakeTaskApi.Create;
  FView := TFakeTaskStatisticsView.Create;
  FPresenter := TTaskStatisticsPresenter.Create(FView, FApi, FExecutor);
end;

procedure TTaskStatisticsPresenterTests.TearDown;
begin
  FreeAndNil(FPresenter);
  FApi.Free;
  FExecutor.Free;
  FView.Free;
end;

procedure TTaskStatisticsPresenterTests.LoadShowsLoadingThenStatistics;
begin
  FApi.StatisticsResult := MakeStatistics(3, True, 2.5, 1);
  FPresenter.LoadStatistics;
  Assert.AreEqual(1, FView.ShowLoadingCount);
  Assert.AreEqual(1, FExecutor.PendingCount);
  Assert.AreEqual(0, FApi.GetStatisticsCallCount);
  Assert.IsTrue(FPresenter.IsBusy);
  Assert.IsTrue(FView.LastBusy);

  FExecutor.ExecuteNext;
  Assert.AreEqual(1, FApi.GetStatisticsCallCount);
  Assert.AreEqual(1, FView.ShowStatisticsCount);
  Assert.AreEqual(0, FView.ShowErrorCount);
  Assert.AreEqual('3', FView.LastDisplay.TotalTasksText);
  Assert.AreEqual('2,5', FView.LastDisplay.AveragePendingPriorityText);
  Assert.AreEqual('1', FView.LastDisplay.RecentlyCompletedLast7DaysText);
  Assert.IsFalse(FPresenter.IsBusy);
  Assert.IsFalse(FView.LastBusy);
  Assert.AreEqual(2, FView.SetBusyCount);
end;

procedure TTaskStatisticsPresenterTests.NullAverageIsDisplayedAsUnavailable;
begin
  FApi.StatisticsResult := MakeStatistics(0, False, 0, 0);
  FPresenter.LoadStatistics;
  FExecutor.ExecuteNext;
  Assert.AreEqual(1, FView.ShowStatisticsCount);
  Assert.AreEqual(0, FView.ShowErrorCount);
  Assert.AreEqual('0', FView.LastDisplay.TotalTasksText);
  Assert.AreEqual(AVERAGE_PENDING_PRIORITY_UNAVAILABLE_TEXT,
    FView.LastDisplay.AveragePendingPriorityText);
  Assert.AreEqual('0', FView.LastDisplay.RecentlyCompletedLast7DaysText);
  Assert.IsFalse(FPresenter.IsBusy);
end;

procedure TTaskStatisticsPresenterTests.ServiceErrorAllowsRetryWithFreshData;
begin
  FApi.StatisticsError := FakeTransportError(
    'Serviço indisponível: não foi possível comunicar com o serviço.');
  FPresenter.LoadStatistics;
  FExecutor.ExecuteNext;
  Assert.AreEqual(1, FView.ShowErrorCount);
  Assert.AreEqual(0, FView.ShowStatisticsCount);
  Assert.IsTrue(Pos('Serviço indisponível', FView.LastErrorMessage) > 0);
  Assert.IsFalse(FPresenter.IsBusy);
  Assert.IsFalse(FView.LastBusy);

  FApi.StatisticsError := NoFakeError;
  FApi.StatisticsResult := MakeStatistics(5, True, 4.25, 2);
  FPresenter.Retry;
  Assert.AreEqual(2, FView.ShowLoadingCount);
  Assert.AreEqual(1, FExecutor.PendingCount);
  Assert.IsTrue(FPresenter.IsBusy);
  FExecutor.ExecuteNext;
  Assert.AreEqual(2, FApi.GetStatisticsCallCount,
    'Retry must request fresh data from the service.');
  Assert.AreEqual(1, FView.ShowStatisticsCount);
  Assert.AreEqual('5', FView.LastDisplay.TotalTasksText);
  Assert.AreEqual('4,25', FView.LastDisplay.AveragePendingPriorityText);
  Assert.AreEqual('2', FView.LastDisplay.RecentlyCompletedLast7DaysText);
  Assert.IsFalse(FPresenter.IsBusy);
end;

procedure TTaskStatisticsPresenterTests.DuplicateLoadIsIgnoredWhileBusy;
begin
  FApi.StatisticsResult := MakeStatistics(1, True, 1, 0);
  FPresenter.LoadStatistics;
  FPresenter.LoadStatistics;
  Assert.AreEqual(1, FExecutor.PendingCount);
  Assert.AreEqual(1, FView.ShowLoadingCount);
  Assert.AreEqual(0, FApi.GetStatisticsCallCount);
  FExecutor.ExecuteNext;
  Assert.AreEqual(1, FApi.GetStatisticsCallCount);
end;

procedure TTaskStatisticsPresenterTests.RetryWhileBusySupersedesPendingRequest;
begin
  // Simulates a list mutation/refresh that starts while an older statistics
  // request is still in flight. The old completion must be discarded and the
  // fresh request must be the one that updates the cards.
  FApi.StatisticsResult := MakeStatistics(99, True, 77, 55);
  FPresenter.LoadStatistics;
  Assert.AreEqual(1, FExecutor.PendingCount);
  Assert.AreEqual(1, FView.ShowLoadingCount);

  // Let the old work read the stale response before the mutation happens.
  FExecutor.ExecuteWorkAt(0);

  FApi.StatisticsResult := MakeStatistics(4, True, 3.25, 2);
  FPresenter.Retry;
  Assert.AreEqual(2, FExecutor.PendingCount,
    'Retry while busy must schedule a fresh statistics request.');
  Assert.AreEqual(2, FView.ShowLoadingCount);
  Assert.IsTrue(FPresenter.IsBusy);

  // The stale completion arrives first and must be ignored.
  FExecutor.ExecuteCompletionAt(0);
  Assert.AreEqual(0, FView.ShowStatisticsCount,
    'Superseded response must not paint stale cards.');
  Assert.IsTrue(FPresenter.IsBusy,
    'Stale completion must not clear the busy state of the fresh request.');

  FExecutor.ExecuteNext;
  Assert.AreEqual(2, FApi.GetStatisticsCallCount);
  Assert.AreEqual(1, FView.ShowStatisticsCount);
  Assert.AreEqual('4', FView.LastDisplay.TotalTasksText);
  Assert.AreEqual('3,25', FView.LastDisplay.AveragePendingPriorityText);
  Assert.AreEqual('2', FView.LastDisplay.RecentlyCompletedLast7DaysText);
  Assert.IsFalse(FPresenter.IsBusy);
  Assert.IsFalse(FView.LastBusy);
end;

procedure TTaskStatisticsPresenterTests.CloseAndDeactivateIgnoreLateCompletion;
var
  LCallsAfterDeactivate: Integer;
begin
  FPresenter.LoadStatistics;
  FPresenter.Close;
  Assert.AreEqual(1, FView.CloseViewCount,
    'Closing is allowed while statistics are loading.');

  FPresenter.Deactivate;
  LCallsAfterDeactivate := FView.TotalCalls;
  FExecutor.ExecuteNext;
  Assert.AreEqual(LCallsAfterDeactivate, FView.TotalCalls,
    'Late completion must not touch the detached statistics view.');
  Assert.AreEqual(0, FView.ShowStatisticsCount);
  Assert.AreEqual(0, FView.ShowErrorCount);
end;

procedure TTaskStatisticsPresenterTests.ExecutorFailureRestoresErrorState;
begin
  FExecutor.RaiseOnRun := True;
  FPresenter.LoadStatistics;
  Assert.IsFalse(FPresenter.IsBusy);
  Assert.AreEqual(1, FView.ShowErrorCount);
  Assert.IsFalse(FView.LastBusy);
  Assert.IsTrue(Pos('falha inesperada', FView.LastErrorMessage) > 0);

  FExecutor.RaiseOnRun := False;
  FApi.StatisticsResult := MakeStatistics(2, True, 3.5, 1);
  FPresenter.Retry;
  FExecutor.ExecuteNext;
  Assert.AreEqual(1, FView.ShowStatisticsCount);
  Assert.AreEqual('2', FView.LastDisplay.TotalTasksText);
  Assert.IsFalse(FPresenter.IsBusy);
end;

procedure TTaskStatisticsPresenterTests.UnexpectedErrorUsesGenericMessage;
begin
  FApi.StatisticsError := FakeUnexpectedError('Internal secret stack trace');
  FPresenter.LoadStatistics;
  FExecutor.ExecuteNext;
  Assert.AreEqual(1, FView.ShowErrorCount);
  Assert.IsFalse(Pos('Internal secret', FView.LastErrorMessage) > 0);
  Assert.IsTrue(Pos('falha inesperada', FView.LastErrorMessage) > 0);
end;

initialization
  TDUnitX.RegisterTestFixture(TStatisticsDisplayTests);
  TDUnitX.RegisterTestFixture(TTaskStatisticsPresenterTests);

end.
