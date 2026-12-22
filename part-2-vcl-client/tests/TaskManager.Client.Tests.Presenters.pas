unit TaskManager.Client.Tests.Presenters;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  TaskManager.Client.Types,
  TaskManager.Client.Ports,
  TaskManager.Client.Views,
  TaskManager.Client.TaskListPresenter,
  TaskManager.Client.TaskEntryPresenter,
  TaskManager.Client.Tests.Support;

type
  [TestFixture]
  TTaskListPresenterTests = class
  private
    FExecutor: TFakeAsyncExecutor;
    FApi: TFakeTaskApi;
    FView: TFakeTaskListView;
    FPresenter: TTaskListPresenter;
    procedure SetSingleListTask(const ATask: TTaskItem);
    procedure LoadTwoTasksForActions;
  public
    [Setup]
    procedure SetUp;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure ActivateShowsLoadingThenTasks;
    [Test]
    procedure EmptyListShowsEmptyState;
    [Test]
    procedure CanOpenStatisticsReflectsListState;
    [Test]
    procedure LoadFailureShowsRecoverableErrorAndRetryWorks;
    [Test]
    procedure RefreshFailureReplacesReadyStateWithError;
    [Test]
    procedure DuplicateRefreshIsIgnoredWhileBusy;
    [Test]
    procedure DeactivateWhilePendingIgnoresLateCompletion;
    [Test]
    procedure HandleTaskCreatedRefreshesAndShowsNotice;
    [Test]
    procedure HandleTaskCreatedWithRefreshFailureDistinguishesSuccess;
    [Test]
    procedure ExecutorSchedulingFailureRestoresErrorState;
    [Test]
    procedure UnexpectedFailureUsesGenericMessage;
    [Test]
    procedure ChangeSelectedStatusCallsApiRefreshesAndPreservesSelection;
    [Test]
    procedure ReopenSelectedStatusCallsPendingAndRefreshes;
    [Test]
    procedure ChangeSelectedStatusWithoutSelectionShowsStatus;
    [Test]
    procedure DeleteSelectedTaskRequiresConfirmationAndRefreshes;
    [Test]
    procedure DeleteSelectedTaskCanceledMakesNoCall;
    [Test]
    procedure ActionFailureShowsBannerAndRetryPreservesIdentityAndAction;
    [Test]
    procedure ChangeStatusNotFoundShowsMissingErrorAndRefreshRecovers;
    [Test]
    procedure DeleteMissingTaskShowsMissingErrorAndRetryDoesNotClaimSuccess;
    [Test]
    procedure ActionRefreshFailureDistinguishesActionSuccess;
    [Test]
    procedure ActionUnexpectedFailureUsesGenericMessage;
    [Test]
    procedure RefreshPreservesSelection;
    [Test]
    procedure DeactivateDuringActionIgnoresLateCompletion;
  end;

  [TestFixture]
  TTaskEntryPresenterTests = class
  private
    FExecutor: TFakeAsyncExecutor;
    FApi: TFakeTaskApi;
    FView: TFakeTaskEntryView;
    FPresenter: TTaskEntryPresenter;
  public
    [Setup]
    procedure SetUp;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure InitializeClearsErrorsAndFocusesTitle;
    [Test]
    procedure ValidSaveCallsServiceAndClosesOnSuccess;
    [Test]
    procedure InvalidEmptyTitleShowsErrorWithoutCallingService;
    [Test]
    procedure InvalidPriorityShowsErrorWithoutCallingService;
    [Test]
    procedure BothInvalidFieldsAreReported;
    [Test]
    procedure ServiceFailurePreservesInputAndAllowsRetry;
    [Test]
    procedure ServiceValidationErrorMapsDetailsToFields;
    [Test]
    procedure ServiceValidationErrorForUnknownFieldShowsGeneralError;
    [Test]
    procedure ExecutorSchedulingFailureRestoresFormForRetry;
    [Test]
    procedure DuplicateSaveIsIgnoredWhileBusy;
    [Test]
    procedure CancelWhenIdleClosesWithCancel;
    [Test]
    procedure CancelWhileBusyIsIgnored;
    [Test]
    procedure DeactivateWhileSavePendingIgnoresCompletion;
  end;

implementation

{ TTaskListPresenterTests }

procedure TTaskListPresenterTests.SetUp;
begin
  FExecutor := TFakeAsyncExecutor.Create;
  FApi := TFakeTaskApi.Create;
  FView := TFakeTaskListView.Create;
  FPresenter := TTaskListPresenter.Create(FView, FApi, FExecutor);
end;

procedure TTaskListPresenterTests.TearDown;
begin
  FreeAndNil(FPresenter);
  FApi.Free;
  FExecutor.Free;
  FView.Free;
end;

procedure TTaskListPresenterTests.SetSingleListTask(const ATask: TTaskItem);
begin
  SetLength(FApi.ListResult, 1);
  FApi.ListResult[0] := ATask;
end;

procedure TTaskListPresenterTests.LoadTwoTasksForActions;
begin
  SetLength(FApi.ListResult, 2);
  FApi.ListResult[0] := MakeTask(1, 'Alpha', 2, ctsPending);
  FApi.ListResult[1] := MakeTask(2, 'Beta', 5, ctsCompleted, True,
    EncodeDate(2026, 12, 22));
  FPresenter.Activate;
  FExecutor.ExecuteNext;
  FView.ResetCalls;
end;

procedure TTaskListPresenterTests.ActivateShowsLoadingThenTasks;
begin
  FApi.ListResult := nil;
  SetLength(FApi.ListResult, 2);
  FApi.ListResult[0] := MakeTask(1, 'Alpha', 2);
  FApi.ListResult[1] := MakeTask(2, 'Beta', 5, ctsCompleted, True,
    EncodeDate(2026, 12, 22));

  FPresenter.Activate;
  Assert.AreEqual(1, FView.ShowLoadingCount);
  Assert.AreEqual(1, FExecutor.PendingCount);
  Assert.AreEqual(0, FApi.ListCallCount);
  Assert.IsTrue(FPresenter.IsBusy);
  Assert.IsTrue(FView.LastBusy);
  Assert.AreEqual('Carregando tarefas...', FView.LastStatus);
  Assert.IsFalse(FPresenter.CanAddTask);

  FExecutor.ExecuteNext;
  Assert.AreEqual(1, FApi.ListCallCount);
  Assert.AreEqual(1, FView.ShowTasksCount);
  Assert.AreEqual(2, Length(FView.LastTasks));
  Assert.AreEqual(1, FView.LastTasks[0].Id);
  Assert.AreEqual('Alpha', FView.LastTasks[0].Title);
  Assert.AreEqual(2, FView.LastTasks[0].Priority);
  Assert.AreEqual(Ord(ctsCompleted), Ord(FView.LastTasks[1].Status));
  Assert.IsFalse(FPresenter.IsBusy);
  Assert.IsFalse(FView.LastBusy);
  Assert.IsTrue(FPresenter.CanAddTask);
  Assert.AreEqual(Ord(tlsReady), Ord(FPresenter.State));
  Assert.IsTrue(Pos('2 tarefa(s) exibida(s)', FView.LastStatus) > 0);
end;

procedure TTaskListPresenterTests.EmptyListShowsEmptyState;
begin
  FApi.ListResult := nil;
  FPresenter.Activate;
  FExecutor.ExecuteNext;
  Assert.AreEqual(1, FView.ShowEmptyCount);
  Assert.AreEqual(0, FView.ShowTasksCount);
  Assert.AreEqual(Ord(tlsEmpty), Ord(FPresenter.State));
  Assert.AreEqual('Nenhuma tarefa cadastrada.', FView.LastStatus);
  Assert.IsTrue(FPresenter.CanAddTask);
  Assert.IsFalse(FPresenter.IsBusy);
end;

procedure TTaskListPresenterTests.CanOpenStatisticsReflectsListState;
begin
  Assert.IsFalse(FPresenter.CanOpenStatistics);
  FPresenter.Activate;
  Assert.IsFalse(FPresenter.CanOpenStatistics,
    'statistics disabled while list is loading');
  FExecutor.ExecuteNext;
  Assert.IsTrue(FPresenter.CanOpenStatistics,
    'statistics available in empty state');

  SetSingleListTask(MakeTask(1, 'Alpha', 2));
  FPresenter.RefreshTasks;
  FExecutor.ExecuteNext;
  Assert.IsTrue(FPresenter.CanOpenStatistics,
    'statistics available with tasks');

  FApi.ListError := FakeTransportError('Serviço indisponível.');
  FPresenter.RefreshTasks;
  FExecutor.ExecuteNext;
  Assert.IsFalse(FPresenter.CanOpenStatistics,
    'statistics disabled when list service is unavailable');
end;

procedure TTaskListPresenterTests.LoadFailureShowsRecoverableErrorAndRetryWorks;
begin
  FApi.ListError := FakeTransportError(
    'Serviço indisponível: não foi possível comunicar com o serviço.');
  FPresenter.Activate;
  FExecutor.ExecuteNext;
  Assert.AreEqual(1, FView.ShowLoadErrorCount);
  Assert.AreEqual(0, FView.ShowTasksCount);
  Assert.AreEqual(Ord(tlsError), Ord(FPresenter.State));
  Assert.IsTrue(FView.LastErrorTitle <> '');
  Assert.IsTrue(Pos('Serviço indisponível', FView.LastErrorMessage) > 0);
  Assert.IsFalse(FPresenter.IsBusy);
  Assert.IsFalse(FPresenter.CanAddTask);

  FApi.ListError := NoFakeError;
  SetSingleListTask(MakeTask(9, 'Recuperada', 1));
  FPresenter.RefreshTasks;
  Assert.AreEqual(2, FView.ShowLoadingCount);
  FExecutor.ExecuteNext;
  Assert.AreEqual(2, FApi.ListCallCount);
  Assert.AreEqual(1, FView.ShowTasksCount);
  Assert.AreEqual(1, Length(FView.LastTasks));
  Assert.AreEqual('Recuperada', FView.LastTasks[0].Title);
  Assert.AreEqual(Ord(tlsReady), Ord(FPresenter.State));
  Assert.IsTrue(FPresenter.CanAddTask);
end;

procedure TTaskListPresenterTests.RefreshFailureReplacesReadyStateWithError;
begin
  SetSingleListTask(MakeTask(1, 'Alpha', 2));
  FPresenter.Activate;
  FExecutor.ExecuteNext;
  Assert.AreEqual(1, FView.ShowTasksCount);

  FApi.ListError := FakeTransportError('Serviço indisponível.');
  FPresenter.RefreshTasks;
  FExecutor.ExecuteNext;
  Assert.AreEqual(2, FView.ShowLoadingCount);
  Assert.AreEqual(1, FView.ShowTasksCount,
    'Failed refresh must not present stale tasks as current success.');
  Assert.AreEqual(1, FView.ShowLoadErrorCount);
  Assert.AreEqual(Ord(tlsError), Ord(FPresenter.State));
  Assert.IsFalse(FPresenter.CanAddTask);
end;

procedure TTaskListPresenterTests.DuplicateRefreshIsIgnoredWhileBusy;
begin
  FPresenter.Activate;
  FPresenter.RefreshTasks;
  FPresenter.HandleTaskCreated(5);
  FPresenter.Activate;
  Assert.AreEqual(1, FExecutor.PendingCount);
  Assert.AreEqual(1, FView.ShowLoadingCount);
  Assert.AreEqual(0, FApi.ListCallCount);
  FExecutor.ExecuteNext;
  Assert.AreEqual(1, FApi.ListCallCount);
end;

procedure TTaskListPresenterTests.DeactivateWhilePendingIgnoresLateCompletion;
var
  LCallsBefore: Integer;
begin
  FPresenter.Activate;
  LCallsBefore := FView.TotalCalls;
  FPresenter.Deactivate;
  FExecutor.ExecuteNext;
  Assert.AreEqual(LCallsBefore, FView.TotalCalls,
    'Late completion must not touch the detached view.');
  Assert.AreEqual(0, FView.ShowTasksCount);
  Assert.AreEqual(0, FView.ShowLoadErrorCount);
end;

procedure TTaskListPresenterTests.HandleTaskCreatedRefreshesAndShowsNotice;
begin
  SetSingleListTask(MakeTask(3, 'Criada', 4));
  FPresenter.Activate;
  FExecutor.ExecuteNext;
  FPresenter.HandleTaskCreated(3);
  Assert.AreEqual(1, FExecutor.PendingCount);
  Assert.AreEqual(2, FView.ShowLoadingCount);
  FExecutor.ExecuteNext;
  Assert.AreEqual(2, FApi.ListCallCount);
  Assert.AreEqual(2, FView.ShowTasksCount);
  Assert.IsTrue(Pos('Tarefa #3 criada', FView.LastStatus) > 0);
  Assert.AreEqual(Ord(tlsReady), Ord(FPresenter.State));
end;

procedure TTaskListPresenterTests.HandleTaskCreatedWithRefreshFailureDistinguishesSuccess;
begin
  SetSingleListTask(MakeTask(1, 'Alpha', 2));
  FPresenter.Activate;
  FExecutor.ExecuteNext;

  FApi.ListError := FakeTransportError('Serviço indisponível.');
  FPresenter.HandleTaskCreated(4);
  FExecutor.ExecuteNext;
  Assert.AreEqual(1, FView.ShowLoadErrorCount);
  Assert.IsTrue(Pos('Tarefa criada', FView.LastErrorTitle) > 0);
  Assert.IsTrue(Pos('Tarefa #4 criada', FView.LastErrorMessage) > 0);
  Assert.IsTrue(Pos('Não foi possível atualizar', FView.LastErrorMessage) > 0);
  Assert.IsTrue(Pos('Tarefa criada', FView.LastStatus) > 0);
  Assert.AreEqual(Ord(tlsError), Ord(FPresenter.State));
  Assert.IsFalse(FPresenter.CanAddTask);
end;

procedure TTaskListPresenterTests.ExecutorSchedulingFailureRestoresErrorState;
begin
  FExecutor.RaiseOnRun := True;
  FPresenter.Activate;
  Assert.IsFalse(FPresenter.IsBusy);
  Assert.AreEqual(Ord(tlsError), Ord(FPresenter.State));
  Assert.AreEqual(1, FView.ShowLoadErrorCount);
  Assert.AreEqual(1, FView.ShowLoadingCount);
  Assert.IsFalse(FView.LastBusy);
  Assert.IsFalse(FPresenter.CanAddTask);
end;

procedure TTaskListPresenterTests.UnexpectedFailureUsesGenericMessage;
begin
  FApi.ListError := FakeUnexpectedError('Internal secret stack trace');
  FPresenter.Activate;
  FExecutor.ExecuteNext;
  Assert.AreEqual(1, FView.ShowLoadErrorCount);
  Assert.IsFalse(Pos('Internal secret', FView.LastErrorMessage) > 0);
  Assert.IsTrue(Pos('falha inesperada', FView.LastErrorMessage) > 0);
end;

procedure TTaskListPresenterTests.ChangeSelectedStatusCallsApiRefreshesAndPreservesSelection;
begin
  LoadTwoTasksForActions;
  FView.SelectedId := 1;
  FApi.ChangeStatusResult := MakeTask(1, 'Alpha', 2, ctsCompleted, True,
    EncodeDate(2026, 12, 22));
  SetLength(FApi.ListResult, 2);
  FApi.ListResult[0] := FApi.ChangeStatusResult;
  FApi.ListResult[1] := MakeTask(2, 'Beta', 5, ctsCompleted, True,
    EncodeDate(2026, 12, 22));

  FPresenter.ChangeSelectedTaskStatus(ctsCompleted);
  Assert.IsTrue(FPresenter.IsBusy);
  Assert.AreEqual(1, FExecutor.PendingCount);
  Assert.AreEqual(0, FApi.ChangeStatusCallCount);
  Assert.IsTrue(FView.ClearActionErrorCount > 0);
  Assert.IsTrue(Pos('Atualizando o status da tarefa #1',
    FView.LastStatus) > 0);
  Assert.IsTrue(FView.LastBusy);

  FExecutor.ExecuteNext;
  Assert.AreEqual(1, FApi.ChangeStatusCallCount);
  Assert.AreEqual(1, FApi.LastChangedId);
  Assert.AreEqual(Ord(ctsCompleted), Ord(FApi.LastChangedStatus));
  Assert.AreEqual(1, FExecutor.PendingCount,
    'Success must queue a service refresh.');
  Assert.AreEqual(1, FApi.ListCallCount);
  Assert.IsTrue(FPresenter.IsBusy);
  Assert.AreEqual(1, FView.ShowLoadingCount);

  FExecutor.ExecuteNext;
  Assert.AreEqual(2, FApi.ListCallCount);
  Assert.AreEqual(1, FView.ShowTasksCount);
  Assert.AreEqual(Ord(ctsCompleted), Ord(FView.LastTasks[0].Status));
  Assert.IsFalse(FPresenter.IsBusy);
  Assert.AreEqual(Ord(tlsReady), Ord(FPresenter.State));
  Assert.AreEqual(1, FView.LastSelectTaskId,
    'Selection must be restored by identity after refresh.');
  Assert.AreEqual(1, FView.SelectedId);
  Assert.IsTrue(Pos('Tarefa #1 concluída', FView.LastStatus) > 0);
  Assert.IsTrue(Pos('2 tarefa(s) exibida(s)', FView.LastStatus) > 0);
  Assert.IsFalse(FView.ActionErrorVisible);
end;

procedure TTaskListPresenterTests.ReopenSelectedStatusCallsPendingAndRefreshes;
begin
  LoadTwoTasksForActions;
  FView.SelectedId := 2;
  FApi.ChangeStatusResult := MakeTask(2, 'Beta', 5, ctsPending);
  SetLength(FApi.ListResult, 2);
  FApi.ListResult[0] := MakeTask(1, 'Alpha', 2, ctsPending);
  FApi.ListResult[1] := FApi.ChangeStatusResult;

  FPresenter.ChangeSelectedTaskStatus(ctsPending);
  FExecutor.ExecuteNext;
  Assert.AreEqual(1, FApi.ChangeStatusCallCount);
  Assert.AreEqual(2, FApi.LastChangedId);
  Assert.AreEqual(Ord(ctsPending), Ord(FApi.LastChangedStatus));
  FExecutor.ExecuteNext;
  Assert.AreEqual(2, FApi.ListCallCount);
  Assert.AreEqual(Ord(ctsPending), Ord(FView.LastTasks[1].Status));
  Assert.IsTrue(Pos('Tarefa #2 reaberta como pendente',
    FView.LastStatus) > 0);
  Assert.AreEqual(2, FView.LastSelectTaskId);
end;

procedure TTaskListPresenterTests.ChangeSelectedStatusWithoutSelectionShowsStatus;
begin
  LoadTwoTasksForActions;
  FView.SelectedId := 0;
  FPresenter.ChangeSelectedTaskStatus(ctsCompleted);
  Assert.AreEqual(0, FExecutor.PendingCount);
  Assert.AreEqual(0, FApi.ChangeStatusCallCount);
  Assert.IsFalse(FPresenter.IsBusy);
  Assert.IsTrue(Pos('Selecione uma tarefa', FView.LastStatus) > 0);
end;

procedure TTaskListPresenterTests.DeleteSelectedTaskRequiresConfirmationAndRefreshes;
begin
  LoadTwoTasksForActions;
  FView.SelectedId := 2;
  FView.DeletionConfirmed := True;
  SetLength(FApi.ListResult, 1);
  FApi.ListResult[0] := MakeTask(1, 'Alpha', 2, ctsPending);

  FPresenter.DeleteSelectedTask;
  Assert.AreEqual(1, FView.ConfirmDeletionCount);
  Assert.AreEqual(2, FView.LastConfirmTaskId);
  Assert.AreEqual('Beta', FView.LastConfirmTitle);
  Assert.AreEqual(1, FExecutor.PendingCount);
  Assert.IsTrue(Pos('Excluindo a tarefa #2', FView.LastStatus) > 0);

  FExecutor.ExecuteNext;
  Assert.AreEqual(1, FApi.DeleteCallCount);
  Assert.AreEqual(2, FApi.LastDeletedId);
  Assert.AreEqual(1, FExecutor.PendingCount);
  Assert.AreEqual(1, FApi.ListCallCount);

  FExecutor.ExecuteNext;
  Assert.AreEqual(2, FApi.ListCallCount);
  Assert.AreEqual(1, FView.ShowTasksCount);
  Assert.AreEqual(1, Length(FView.LastTasks));
  Assert.AreEqual(1, FView.LastTasks[0].Id);
  Assert.AreEqual(2, FView.LastSelectTaskId);
  Assert.AreEqual(0, FView.SelectedId,
    'Deleted task must no longer be selected.');
  Assert.IsTrue(Pos('Tarefa #2 excluída', FView.LastStatus) > 0);
  Assert.AreEqual(Ord(tlsReady), Ord(FPresenter.State));
end;

procedure TTaskListPresenterTests.DeleteSelectedTaskCanceledMakesNoCall;
begin
  LoadTwoTasksForActions;
  FView.SelectedId := 1;
  FView.DeletionConfirmed := False;
  FPresenter.DeleteSelectedTask;
  Assert.AreEqual(1, FView.ConfirmDeletionCount);
  Assert.AreEqual(0, FExecutor.PendingCount);
  Assert.AreEqual(0, FApi.DeleteCallCount);
  Assert.IsFalse(FPresenter.IsBusy);
end;

procedure TTaskListPresenterTests.ActionFailureShowsBannerAndRetryPreservesIdentityAndAction;
begin
  LoadTwoTasksForActions;
  FView.SelectedId := 2;
  FApi.ChangeStatusError := FakeTransportError(
    'Serviço indisponível: não foi possível comunicar com o serviço.');

  FPresenter.ChangeSelectedTaskStatus(ctsCompleted);
  FExecutor.ExecuteNext;
  Assert.AreEqual(0, FExecutor.PendingCount,
    'Failed action must not queue a success refresh.');
  Assert.AreEqual(1, FApi.ChangeStatusCallCount);
  Assert.AreEqual(2, FApi.LastChangedId);
  Assert.AreEqual(Ord(ctsCompleted), Ord(FApi.LastChangedStatus));
  Assert.AreEqual(1, FApi.ListCallCount,
    'Failed action must not reload the list as success.');
  Assert.IsFalse(FPresenter.IsBusy);
  Assert.AreEqual(Ord(tlsReady), Ord(FPresenter.State));
  Assert.AreEqual(0, FView.ShowTasksCount);
  Assert.AreEqual(0, FView.ShowLoadErrorCount);
  Assert.AreEqual(1, FView.ActionErrorCount);
  Assert.IsTrue(FView.ActionErrorVisible);
  Assert.IsTrue(FView.ActionErrorCanRetry);
  Assert.IsTrue(Pos('Não foi possível', FView.ActionErrorTitle) > 0);
  Assert.IsTrue(Pos('#2', FView.ActionErrorMessage) > 0);
  Assert.IsTrue(Pos('Serviço indisponível', FView.ActionErrorMessage) > 0);
  Assert.IsTrue(Pos('Falha ao atualizar a tarefa #2',
    FView.LastStatus) > 0);

  // Operator changes the selection before retrying: the failed task identity
  // and requested action must still be preserved.
  FView.SelectedId := 1;
  FApi.ChangeStatusError := NoFakeError;
  FApi.ChangeStatusResult := MakeTask(2, 'Beta', 5, ctsCompleted, True,
    EncodeDate(2026, 12, 22));
  SetLength(FApi.ListResult, 2);
  FApi.ListResult[0] := MakeTask(1, 'Alpha', 2, ctsPending);
  FApi.ListResult[1] := FApi.ChangeStatusResult;

  FPresenter.RetryLastAction;
  Assert.IsTrue(FPresenter.IsBusy);
  Assert.AreEqual(1, FExecutor.PendingCount);
  FExecutor.ExecuteNext;
  Assert.AreEqual(2, FApi.ChangeStatusCallCount);
  Assert.AreEqual(2, FApi.LastChangedId,
    'Retry must target the originally selected task.');
  Assert.AreEqual(Ord(ctsCompleted), Ord(FApi.LastChangedStatus),
    'Retry must keep the originally requested status.');
  Assert.AreEqual(1, FExecutor.PendingCount);
  FExecutor.ExecuteNext;
  Assert.AreEqual(2, FApi.ListCallCount);
  Assert.IsTrue(Pos('Tarefa #2 concluída', FView.LastStatus) > 0);
  Assert.IsFalse(FView.ActionErrorVisible);
  Assert.AreEqual(Ord(tlsReady), Ord(FPresenter.State));
end;

procedure TTaskListPresenterTests.ChangeStatusNotFoundShowsMissingErrorAndRefreshRecovers;
begin
  LoadTwoTasksForActions;
  FView.SelectedId := 1;
  FApi.ChangeStatusError := FakeNotFoundError(
    'Recurso não encontrado no serviço (HTTP 404).');

  FPresenter.ChangeSelectedTaskStatus(ctsCompleted);
  FExecutor.ExecuteNext;
  Assert.AreEqual(0, FExecutor.PendingCount);
  Assert.AreEqual(1, FView.ActionErrorCount);
  Assert.IsTrue(FView.ActionErrorVisible);
  Assert.AreEqual('Tarefa não encontrada', FView.ActionErrorTitle);
  Assert.IsFalse(FView.ActionErrorCanRetry,
    'Missing task requires refresh rather than blind retry.');
  Assert.IsTrue(Pos('#1', FView.ActionErrorMessage) > 0);
  Assert.IsTrue(Pos('não existe mais', FView.ActionErrorMessage) > 0);
  Assert.IsFalse(FPresenter.IsBusy);
  Assert.AreEqual(Ord(tlsReady), Ord(FPresenter.State));
  Assert.AreEqual(0, FView.ShowTasksCount);

  FApi.ChangeStatusError := NoFakeError;
  SetSingleListTask(MakeTask(2, 'Beta', 5, ctsCompleted, True,
    EncodeDate(2026, 12, 22)));
  FPresenter.RefreshTasks;
  Assert.AreEqual(1, FExecutor.PendingCount);
  FExecutor.ExecuteNext;
  Assert.AreEqual(2, FApi.ListCallCount);
  Assert.AreEqual(1, FView.ShowTasksCount);
  Assert.AreEqual(Ord(tlsReady), Ord(FPresenter.State));
  Assert.IsFalse(FView.ActionErrorVisible);
end;

procedure TTaskListPresenterTests.DeleteMissingTaskShowsMissingErrorAndRetryDoesNotClaimSuccess;
begin
  LoadTwoTasksForActions;
  FView.SelectedId := 2;
  FApi.DeleteError := FakeNotFoundError(
    'Recurso não encontrado no serviço (HTTP 404).');

  FPresenter.DeleteSelectedTask;
  FExecutor.ExecuteNext;
  Assert.AreEqual(1, FApi.DeleteCallCount);
  Assert.AreEqual(0, FExecutor.PendingCount);
  Assert.AreEqual(1, FView.ActionErrorCount);
  Assert.AreEqual('Tarefa não encontrada', FView.ActionErrorTitle);
  Assert.IsFalse(FView.ActionErrorCanRetry);
  Assert.IsTrue(Pos('#2', FView.ActionErrorMessage) > 0);
  Assert.AreEqual(1, FApi.ListCallCount);
  Assert.IsFalse(FPresenter.IsBusy);

  FApi.DeleteError := NoFakeError;
  SetSingleListTask(MakeTask(1, 'Alpha', 2, ctsPending));
  FPresenter.RetryLastAction;
  Assert.AreEqual(1, FExecutor.PendingCount);
  FExecutor.ExecuteNext;
  Assert.AreEqual(2, FApi.DeleteCallCount);
  Assert.AreEqual(2, FApi.LastDeletedId);
  Assert.AreEqual(1, FExecutor.PendingCount);
  FExecutor.ExecuteNext;
  Assert.AreEqual(2, FApi.ListCallCount);
  Assert.AreEqual(1, FView.ShowTasksCount);
  Assert.IsTrue(Pos('Tarefa #2 excluída', FView.LastStatus) > 0);
  Assert.AreEqual(Ord(tlsReady), Ord(FPresenter.State));
end;

procedure TTaskListPresenterTests.ActionRefreshFailureDistinguishesActionSuccess;
begin
  LoadTwoTasksForActions;
  FView.SelectedId := 1;
  FApi.ChangeStatusResult := MakeTask(1, 'Alpha', 2, ctsCompleted, True,
    EncodeDate(2026, 12, 22));
  FApi.ListError := FakeTransportError('Serviço indisponível.');

  FPresenter.ChangeSelectedTaskStatus(ctsCompleted);
  FExecutor.ExecuteNext;
  Assert.AreEqual(1, FApi.ChangeStatusCallCount);
  Assert.AreEqual(1, FExecutor.PendingCount);
  FExecutor.ExecuteNext;

  Assert.AreEqual(2, FApi.ListCallCount);
  Assert.AreEqual(1, FView.ShowLoadErrorCount);
  Assert.AreEqual(0, FView.ShowTasksCount,
    'Failed refresh must not present stale data as current success.');
  Assert.IsTrue(Pos('Ação concluída', FView.LastErrorTitle) > 0);
  Assert.IsTrue(Pos('Tarefa #1 concluída', FView.LastErrorMessage) > 0);
  Assert.IsTrue(Pos('Não foi possível atualizar',
    FView.LastErrorMessage) > 0);
  Assert.IsTrue(Pos('Ação concluída', FView.LastStatus) > 0);
  Assert.AreEqual(Ord(tlsError), Ord(FPresenter.State));
  Assert.IsFalse(FPresenter.IsBusy);
end;

procedure TTaskListPresenterTests.ActionUnexpectedFailureUsesGenericMessage;
begin
  LoadTwoTasksForActions;
  FView.SelectedId := 1;
  FApi.ChangeStatusError := FakeUnexpectedError('Internal secret stack trace');
  FPresenter.ChangeSelectedTaskStatus(ctsCompleted);
  FExecutor.ExecuteNext;
  Assert.AreEqual(1, FView.ActionErrorCount);
  Assert.IsFalse(Pos('Internal secret', FView.ActionErrorMessage) > 0);
  Assert.IsTrue(Pos('falha inesperada', FView.ActionErrorMessage) > 0);
  Assert.IsTrue(FView.ActionErrorCanRetry);
end;

procedure TTaskListPresenterTests.RefreshPreservesSelection;
begin
  LoadTwoTasksForActions;
  FView.SelectedId := 2;
  FPresenter.RefreshTasks;
  FExecutor.ExecuteNext;
  Assert.AreEqual(2, FView.LastSelectTaskId);
  Assert.AreEqual(2, FView.SelectedId);
  Assert.IsTrue(Pos('2 tarefa(s) exibida(s)', FView.LastStatus) > 0);
end;

procedure TTaskListPresenterTests.DeactivateDuringActionIgnoresLateCompletion;
var
  LCallsBefore: Integer;
begin
  LoadTwoTasksForActions;
  FView.SelectedId := 1;
  FPresenter.ChangeSelectedTaskStatus(ctsCompleted);
  LCallsBefore := FView.TotalCalls;
  FPresenter.Deactivate;
  FExecutor.ExecuteNext;
  Assert.AreEqual(LCallsBefore, FView.TotalCalls,
    'Late action completion must not touch the detached view.');
  Assert.AreEqual(0, FExecutor.PendingCount);
  Assert.AreEqual(0, FView.ActionErrorCount);
  Assert.AreEqual(0, FView.ShowTasksCount);
end;

{ TTaskEntryPresenterTests }

procedure TTaskEntryPresenterTests.SetUp;
begin
  FExecutor := TFakeAsyncExecutor.Create;
  FApi := TFakeTaskApi.Create;
  FApi.CreateResult := MakeTask(10, 'Nova tarefa', 7);
  FView := TFakeTaskEntryView.Create;
  FPresenter := TTaskEntryPresenter.Create(FView, FApi, FExecutor);
end;

procedure TTaskEntryPresenterTests.TearDown;
begin
  FreeAndNil(FPresenter);
  FApi.Free;
  FExecutor.Free;
  FView.Free;
end;

procedure TTaskEntryPresenterTests.InitializeClearsErrorsAndFocusesTitle;
begin
  FPresenter.Initialize;
  Assert.AreEqual(1, FView.ClearErrorsCount);
  Assert.AreEqual(1, FView.FocusCalls);
  Assert.AreEqual(Ord(tefTitle), Ord(FView.LastFocus));
  Assert.IsFalse(FPresenter.IsBusy);
end;

procedure TTaskEntryPresenterTests.ValidSaveCallsServiceAndClosesOnSuccess;
begin
  FPresenter.Save('  Tarefa nova  ', ' 7 ');
  Assert.AreEqual(0, FApi.CreateCallCount,
    'Service call must run asynchronously through the executor.');
  Assert.AreEqual(1, FExecutor.PendingCount);
  Assert.IsTrue(FPresenter.IsBusy);
  Assert.IsTrue(FView.Saving);
  Assert.AreEqual(0, FView.ClosedSuccessCount);

  FExecutor.ExecuteNext;
  Assert.AreEqual(1, FApi.CreateCallCount);
  Assert.AreEqual('  Tarefa nova  ', FApi.LastTitle);
  Assert.AreEqual(7, FApi.LastPriority);
  Assert.IsFalse(FPresenter.IsBusy);
  Assert.IsFalse(FView.Saving);
  Assert.IsTrue(FPresenter.Saved);
  Assert.AreEqual(10, FPresenter.CreatedTask.Id);
  Assert.AreEqual('Nova tarefa', FPresenter.CreatedTask.Title);
  Assert.AreEqual(Ord(ctsPending), Ord(FPresenter.CreatedTask.Status));
  Assert.AreEqual(1, FView.ClosedSuccessCount);
  Assert.AreEqual(0, FView.ClosedCancelCount);
end;

procedure TTaskEntryPresenterTests.InvalidEmptyTitleShowsErrorWithoutCallingService;
begin
  FPresenter.Save('   ', '5');
  Assert.AreEqual(0, FApi.CreateCallCount);
  Assert.AreEqual(0, FExecutor.PendingCount);
  Assert.IsFalse(FPresenter.IsBusy);
  Assert.IsFalse(FPresenter.Saved);
  Assert.IsTrue(Pos('título', LowerCase(FView.LastTitleError)) > 0);
  Assert.AreEqual('', FView.LastPriorityError);
  Assert.AreEqual(Ord(tefTitle), Ord(FView.LastFocus));
  Assert.AreEqual(0, FView.ClosedSuccessCount);
end;

procedure TTaskEntryPresenterTests.InvalidPriorityShowsErrorWithoutCallingService;
begin
  FPresenter.Save('Tarefa válida', '1.5');
  Assert.AreEqual(0, FApi.CreateCallCount);
  Assert.AreEqual(0, FExecutor.PendingCount);
  Assert.IsTrue(Pos('prioridade', LowerCase(FView.LastPriorityError)) > 0);
  Assert.AreEqual('', FView.LastTitleError);
  Assert.AreEqual(Ord(tefPriority), Ord(FView.LastFocus));
  Assert.AreEqual(0, FView.ClosedSuccessCount);
end;

procedure TTaskEntryPresenterTests.BothInvalidFieldsAreReported;
begin
  FPresenter.Save('', 'abc');
  Assert.AreEqual(0, FApi.CreateCallCount);
  Assert.IsTrue(FView.LastTitleError <> '');
  Assert.IsTrue(FView.LastPriorityError <> '');
  Assert.AreEqual(Ord(tefTitle), Ord(FView.LastFocus));
end;

procedure TTaskEntryPresenterTests.ServiceFailurePreservesInputAndAllowsRetry;
var
  LTitle, LPriorityText: string;
begin
  LTitle := 'Minha tarefa';
  LPriorityText := '9';
  FApi.CreateError := FakeTransportError(
    'Serviço indisponível: não foi possível comunicar com o serviço.');

  FPresenter.Save(LTitle, LPriorityText);
  FExecutor.ExecuteNext;

  Assert.AreEqual(1, FApi.CreateCallCount);
  Assert.IsFalse(FPresenter.IsBusy);
  Assert.IsFalse(FView.Saving);
  Assert.IsFalse(FPresenter.Saved);
  Assert.AreEqual(0, FView.ClosedSuccessCount);
  Assert.IsTrue(Pos('Não foi possível salvar a tarefa',
    FView.LastGeneralError) > 0);
  Assert.IsTrue(Pos('Serviço indisponível', FView.LastGeneralError) > 0);
  Assert.AreEqual(Ord(tefSave), Ord(FView.LastFocus));
  Assert.AreEqual('Minha tarefa', LTitle,
    'Entered input stays available for correction or retry.');

  FApi.CreateError := NoFakeError;
  FApi.CreateResult := MakeTask(11, 'Minha tarefa', 9);
  FPresenter.Save(LTitle, LPriorityText);
  FExecutor.ExecuteNext;

  Assert.AreEqual(2, FApi.CreateCallCount);
  Assert.IsTrue(FPresenter.Saved);
  Assert.AreEqual(11, FPresenter.CreatedTask.Id);
  Assert.AreEqual(1, FView.ClosedSuccessCount);
  Assert.IsFalse(FPresenter.IsBusy);
end;

procedure TTaskEntryPresenterTests.ServiceValidationErrorMapsDetailsToFields;
var
  LIssues: TValidationIssues;
begin
  LIssues := nil;
  AppendValidationIssue(LIssues, 'title', 'Title is required.');
  AppendValidationIssue(LIssues, 'priority', 'Priority is invalid.');
  FApi.CreateError := FakeValidationError(
    'Os dados enviados são inválidos.', LIssues);

  // Client validation passes; the fake service rejects with field details.
  FPresenter.Save('Tarefa', '1');
  FExecutor.ExecuteNext;

  Assert.AreEqual(1, FApi.CreateCallCount);
  Assert.IsFalse(FPresenter.IsBusy);
  Assert.IsFalse(FPresenter.Saved);
  Assert.AreEqual(0, FView.ClosedSuccessCount);
  Assert.AreEqual('Title is required.', FView.LastTitleError);
  Assert.AreEqual('Priority is invalid.', FView.LastPriorityError);
  Assert.AreEqual('', FView.LastGeneralError);
  Assert.AreEqual(Ord(tefTitle), Ord(FView.LastFocus));
end;

procedure TTaskEntryPresenterTests.ServiceValidationErrorForUnknownFieldShowsGeneralError;
var
  LIssues: TValidationIssues;
begin
  LIssues := nil;
  AppendValidationIssue(LIssues, 'body', 'Unexpected field.');
  FApi.CreateError := FakeValidationError(
    'Os dados enviados são inválidos.', LIssues);

  FPresenter.Save('Tarefa', '1');
  FExecutor.ExecuteNext;

  Assert.AreEqual('', FView.LastTitleError);
  Assert.AreEqual('', FView.LastPriorityError);
  Assert.IsTrue(Pos('body', FView.LastGeneralError) > 0);
  Assert.IsTrue(Pos('Unexpected field', FView.LastGeneralError) > 0);
  Assert.AreEqual(Ord(tefSave), Ord(FView.LastFocus));
  Assert.AreEqual(0, FView.ClosedSuccessCount);
end;

procedure TTaskEntryPresenterTests.ExecutorSchedulingFailureRestoresFormForRetry;
begin
  FExecutor.RaiseOnRun := True;
  FPresenter.Save('Tarefa', '3');
  Assert.IsFalse(FPresenter.IsBusy);
  Assert.IsFalse(FView.Saving);
  Assert.AreEqual(0, FView.ClosedSuccessCount);
  Assert.IsTrue(Pos('Não foi possível salvar a tarefa',
    FView.LastGeneralError) > 0);
  Assert.AreEqual(Ord(tefSave), Ord(FView.LastFocus));

  FExecutor.RaiseOnRun := False;
  FPresenter.Save('Tarefa', '3');
  FExecutor.ExecuteNext;
  Assert.IsTrue(FPresenter.Saved);
  Assert.AreEqual(1, FView.ClosedSuccessCount);
end;

procedure TTaskEntryPresenterTests.DuplicateSaveIsIgnoredWhileBusy;
begin
  FPresenter.Save('Tarefa', '3');
  FPresenter.Save('Tarefa', '3');
  Assert.AreEqual(1, FExecutor.PendingCount);
  Assert.AreEqual(0, FApi.CreateCallCount);
  FExecutor.ExecuteNext;
  Assert.AreEqual(1, FApi.CreateCallCount);
  Assert.AreEqual(1, FView.ClosedSuccessCount);
end;

procedure TTaskEntryPresenterTests.CancelWhenIdleClosesWithCancel;
begin
  FPresenter.Cancel;
  Assert.AreEqual(1, FView.ClosedCancelCount);
  Assert.AreEqual(0, FView.ClosedSuccessCount);
end;

procedure TTaskEntryPresenterTests.CancelWhileBusyIsIgnored;
begin
  FPresenter.Save('Tarefa', '3');
  FPresenter.Cancel;
  Assert.AreEqual(0, FView.ClosedCancelCount);
  FExecutor.ExecuteNext;
  Assert.AreEqual(1, FView.ClosedSuccessCount);
  Assert.AreEqual(0, FView.ClosedCancelCount);
end;

procedure TTaskEntryPresenterTests.DeactivateWhileSavePendingIgnoresCompletion;
var
  LCallsBefore: Integer;
begin
  FPresenter.Save('Tarefa', '3');
  LCallsBefore := FView.TotalCalls;
  FPresenter.Deactivate;
  FExecutor.ExecuteNext;
  Assert.AreEqual(LCallsBefore, FView.TotalCalls,
    'Late completion must not touch the detached view.');
  Assert.AreEqual(0, FView.ClosedSuccessCount);
  Assert.IsFalse(FPresenter.Saved);
end;

initialization
  TDUnitX.RegisterTestFixture(TTaskListPresenterTests);
  TDUnitX.RegisterTestFixture(TTaskEntryPresenterTests);

end.
