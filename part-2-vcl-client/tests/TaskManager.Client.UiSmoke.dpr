/// <summary>
///   In-process VCL smoke test for F02. Loads the real forms/DFM resources,
///   wires them to fake API/executor doubles and checks the visible states,
///   event wiring, validation feedback, input preservation and retry flow.
///   It complements presenter unit tests with actual VCL component behavior;
///   it is not a substitute for visual/manual UI inspection.
/// </summary>
program TaskManager.Client.UiSmoke;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Vcl.Forms,
  Vcl.Controls,
  Vcl.StdCtrls,
  Vcl.ComCtrls,
  Vcl.ExtCtrls,
  TaskManager.Client.Types,
  TaskManager.Client.Ports,
  TaskManager.Client.Tests.Support,
  TaskManager.Client.MainForm,
  TaskManager.Client.TaskEntryForm,
  TaskManager.Client.TaskStatisticsForm;

type
  TSyncExecutor = class(TTestInterfacedObject, IAsyncExecutor)
  public
    procedure Run(const AWork, AOnComplete: TAsyncProc);
  end;

  TModalAction = (maSave, maCancel);

  TModalDriver = class
  public
    Form: TTaskEntryForm;
    Action: TModalAction;
    procedure OnTimer(Sender: TObject);
  end;

  TStatisticsModalDriver = class
  public
    procedure OnTimer(Sender: TObject);
  end;

procedure TSyncExecutor.Run(const AWork, AOnComplete: TAsyncProc);
begin
  AWork();
  AOnComplete();
end;

procedure TModalDriver.OnTimer(Sender: TObject);
begin
  TTimer(Sender).Enabled := False;
  if Action = maSave then
  begin
    Form.edtTitle.Text := 'Modal';
    Form.edtPriority.Text := '4';
    Form.btnSave.Click;
  end
  else
    Form.btnCancel.Click;
end;

var
  GConfirmResult: Boolean = True;
  GConfirmCalls: Integer = 0;
  GLastConfirmTaskId: Integer = 0;
  GLastConfirmTitle: string = '';

function SmokeConfirmTaskDeletion(const ATaskId: Integer;
  const ATitle: string): Boolean;
begin
  Inc(GConfirmCalls);
  GLastConfirmTaskId := ATaskId;
  GLastConfirmTitle := ATitle;
  Result := GConfirmResult;
end;

procedure TStatisticsModalDriver.OnTimer(Sender: TObject);
begin
  if Screen.ActiveForm is TTaskStatisticsForm then
  begin
    TTimer(Sender).Enabled := False;
    TTaskStatisticsForm(Screen.ActiveForm).btnClose.Click;
  end;
end;

procedure Check(const ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
    raise Exception.Create('UI smoke assertion failed: ' + AMessage);
end;

procedure RunSmoke;
var
  LExecutor: TSyncExecutor;
  FApi: TFakeTaskApi;
  LListForm: TTaskListForm;
  LEntryForm: TTaskEntryForm;
  LStatsForm: TTaskStatisticsForm;
  LModalResult: TModalResult;
  LModalTaskId: Integer;
  LTimer: TTimer;
  LDriver: TModalDriver;
  LStatsDriver: TStatisticsModalDriver;
  LBeforeStatsCalls: Integer;
begin
  LExecutor := TSyncExecutor.Create;
  FApi := TFakeTaskApi.Create;
  try
    // 1. Empty state on first load.
    LListForm := TTaskListForm.Create(nil);
    try
      LListForm.Initialize(FApi, LExecutor,
        'http://127.0.0.1:18083/api/v1', False);
      LListForm.Show;
      Application.ProcessMessages;
      Check(LListForm.pnlState.Visible, 'empty state panel visible');
      Check(not LListForm.lvTasks.Visible, 'list hidden in empty state');
      Check(LListForm.lblStateTitle.Caption = 'Nenhuma tarefa cadastrada',
        'empty state title');
      Check(Pos('Nova tarefa', LListForm.lblStateMessage.Caption) > 0,
        'empty state explains how to add a task');
      Check(LListForm.btnNewTask.Enabled, 'new task enabled in empty state');
      Check(LListForm.btnRefresh.Enabled, 'refresh enabled in empty state');
      Check(LListForm.btnStatistics.Enabled,
        'statistics enabled in empty state');
      Check(LListForm.sbStatus.SimpleText = 'Nenhuma tarefa cadastrada.',
        'empty state status');
      Check(Pos('http://127.0.0.1:18083/api/v1',
        LListForm.lblConnection.Caption) > 0,
        'safe service URL shown in header');
      Check(Pos('sem chave', LListForm.lblConnection.Caption) > 0,
        'local auth mode shown in header');

      // 2. Tasks display with identity, title, priority and status.
      SetLength(FApi.ListResult, 2);
      FApi.ListResult[0] := MakeTask(1, 'Primeira tarefa', 2);
      FApi.ListResult[1] := MakeTask(2, 'Concluída çãé', 5, ctsCompleted,
        True, EncodeDate(2026, 12, 22));
      LListForm.btnRefresh.Click;
      Application.ProcessMessages;
      Check(LListForm.lvTasks.Visible, 'list visible with tasks');
      Check(not LListForm.pnlState.Visible, 'state panel hidden with tasks');
      Check(LListForm.lvTasks.Items.Count = 2, 'two rows rendered');
      Check(LListForm.lvTasks.Items[0].Caption = '1', 'ID column');
      Check(LListForm.lvTasks.Items[0].SubItems[0] = 'Primeira tarefa',
        'title column');
      Check(LListForm.lvTasks.Items[0].SubItems[1] = '2',
        'priority column');
      Check(LListForm.lvTasks.Items[0].SubItems[2] = 'Pendente',
        'pending status display');
      Check(LListForm.lvTasks.Items[1].SubItems[2] = 'Concluída',
        'completed status display');
      Check(Pos('2 tarefa(s) exibida(s)',
        LListForm.sbStatus.SimpleText) > 0, 'status count');
      Check(not LListForm.btnComplete.Enabled,
        'complete disabled without selection');
      Check(not LListForm.btnReopen.Enabled,
        'reopen disabled without selection');
      Check(not LListForm.btnDelete.Enabled,
        'delete disabled without selection');
      Check(not LListForm.pnlFeedback.Visible,
        'action feedback hidden after normal load');

      // 3. Unavailable service state and retry.
      FApi.ListError := FakeTransportError(
        'Serviço indisponível: não foi possível comunicar com o serviço.');
      LListForm.btnRefresh.Click;
      Application.ProcessMessages;
      Check(LListForm.pnlState.Visible, 'error panel visible');
      Check(not LListForm.lvTasks.Visible, 'list hidden on load error');
      Check(LListForm.lblStateTitle.Caption =
        'Não foi possível carregar as tarefas', 'error state title');
      Check(Pos('Serviço indisponível',
        LListForm.lblStateMessage.Caption) > 0,
        'error state explains unavailable service');
      Check(LListForm.btnStateAction.Visible, 'retry button visible');
      Check(LListForm.btnStateAction.Caption = 'Tentar novamente',
        'retry button caption');
      Check(not LListForm.btnNewTask.Enabled,
        'new task disabled while service is unavailable');
      Check(LListForm.btnRefresh.Enabled,
        'refresh/retry toolbar enabled on error');
      Check(not LListForm.btnStatistics.Enabled,
        'statistics disabled while service is unavailable');

      FApi.ListError := NoFakeError;
      LListForm.btnStateAction.Click;
      Application.ProcessMessages;
      Check(LListForm.lvTasks.Visible, 'retry recovers to task list');
      Check(not LListForm.pnlState.Visible, 'error panel hidden after retry');
      Check(LListForm.btnStatistics.Enabled,
        'statistics enabled after list recovery');
    finally
      LListForm.Free;
    end;

    // 4. Entry validation, preserved input, service failure and retry.
    FApi.CreateError := NoFakeError;
    FApi.CreateResult := MakeTask(33, 'Minha tarefa', 7);
    LEntryForm := TTaskEntryForm.Create(nil);
    try
      LEntryForm.Initialize(FApi, LExecutor);
      LEntryForm.Show;
      Application.ProcessMessages;
      Check(LEntryForm.ActiveControl = LEntryForm.edtTitle,
        'entry form focuses title');
      Check(LEntryForm.lblStatusValue.Caption =
        'Pendente (definido pelo serviço)', 'initial pending status shown');

      LEntryForm.edtTitle.Text := '   ';
      LEntryForm.edtPriority.Text := '7';
      LEntryForm.btnSave.Click;
      Application.ProcessMessages;
      Check(LEntryForm.lblTitleError.Visible, 'title error visible');
      Check(Pos('título', LowerCase(LEntryForm.lblTitleError.Caption)) > 0,
        'title error message');
      Check(LEntryForm.edtTitle.Text = '   ',
        'invalid title input preserved');
      Check(LEntryForm.ModalResult = mrNone,
        'form not closed on validation error');
      Check(LEntryForm.Visible, 'form stays open after validation error');

      LEntryForm.edtTitle.Text := 'Minha tarefa';
      LEntryForm.edtPriority.Text := '7';
      FApi.CreateError := FakeTransportError(
        'Serviço indisponível: não foi possível comunicar com o serviço.');
      LEntryForm.btnSave.Click;
      Application.ProcessMessages;
      Check(LEntryForm.lblGeneralError.Visible,
        'general error label visible');
      Check(Pos('Não foi possível salvar a tarefa',
        LEntryForm.lblGeneralError.Caption) > 0, 'save failure message');
      Check(Pos('Serviço indisponível',
        LEntryForm.lblGeneralError.Caption) > 0, 'transport failure detail');
      Check(LEntryForm.edtTitle.Text = 'Minha tarefa',
        'title preserved after service failure');
      Check(LEntryForm.edtPriority.Text = '7',
        'priority preserved after service failure');
      Check(LEntryForm.Visible, 'form stays open after service failure');
      Check(not LEntryForm.lblTitleError.Visible,
        'field error hidden on service failure');
      Check(LEntryForm.btnSave.Enabled, 'save re-enabled for retry');
      Check(LEntryForm.lblSaving.Caption = '',
        'saving indicator cleared after failure');
      Check(LEntryForm.lblSaving.Visible, 'saving label still present');

      FApi.CreateError := NoFakeError;
      LEntryForm.btnSave.Click;
      Application.ProcessMessages;
      Check(LEntryForm.ModalResult = mrOk,
        'confirmed save sets mrOk');
      Check(LEntryForm.CreatedTaskId = 33, 'created task id exposed');
    finally
      LEntryForm.Free;
    end;

    // 5. Cancel (non-modal) sets mrCancel without saving.
    FApi.CreateResult := MakeTask(1, 'Nao criar', 1);
    LEntryForm := TTaskEntryForm.Create(nil);
    try
      LEntryForm.Initialize(FApi, LExecutor);
      LEntryForm.Show;
      Application.ProcessMessages;
      LEntryForm.btnCancel.Click;
      Application.ProcessMessages;
      Check(LEntryForm.ModalResult = mrCancel, 'cancel sets mrCancel');
    finally
      LEntryForm.Free;
    end;

    // 6. Modal entry save returns mrOk (the flow used by the main form).
    FApi.CreateError := NoFakeError;
    FApi.CreateResult := MakeTask(44, 'Modal', 4);
    LEntryForm := TTaskEntryForm.Create(nil);
    LTimer := TTimer.Create(nil);
    LDriver := TModalDriver.Create;
    try
      LDriver.Form := LEntryForm;
      LDriver.Action := maSave;
      LTimer.Enabled := False;
      LTimer.Interval := 50;
      LTimer.OnTimer := LDriver.OnTimer;
      LEntryForm.Initialize(FApi, LExecutor);
      LTimer.Enabled := True;
      LModalResult := LEntryForm.ShowModal;
      LModalTaskId := LEntryForm.CreatedTaskId;
      Check(LModalResult = mrOk, 'modal save returns mrOk');
      Check(LModalTaskId = 44, 'modal created id exposed');
    finally
      LTimer.OnTimer := nil;
      LTimer.Free;
      LDriver.Free;
      LEntryForm.Free;
    end;

    // 7. Modal cancel returns mrCancel without calling the service.
    LEntryForm := TTaskEntryForm.Create(nil);
    LTimer := TTimer.Create(nil);
    LDriver := TModalDriver.Create;
    try
      LDriver.Form := LEntryForm;
      LDriver.Action := maCancel;
      LTimer.Enabled := False;
      LTimer.Interval := 50;
      LTimer.OnTimer := LDriver.OnTimer;
      LEntryForm.Initialize(FApi, LExecutor);
      LTimer.Enabled := True;
      LModalResult := LEntryForm.ShowModal;
      Check(LModalResult = mrCancel, 'modal cancel returns mrCancel');
    finally
      LTimer.OnTimer := nil;
      LTimer.Free;
      LDriver.Free;
      LEntryForm.Free;
    end;

    // 8. F03: selection actions, status transitions and refresh by identity.
    FApi.ListError := NoFakeError;
    FApi.CreateError := NoFakeError;
    FApi.ChangeStatusError := NoFakeError;
    FApi.DeleteError := NoFakeError;
    FApi.ChangeStatusCallCount := 0;
    FApi.DeleteCallCount := 0;
    FApi.ListCallCount := 0;
    SetLength(FApi.ListResult, 2);
    FApi.ListResult[0] := MakeTask(1, 'Alpha', 2, ctsPending);
    FApi.ListResult[1] := MakeTask(2, 'Beta', 5, ctsCompleted, True,
      EncodeDate(2026, 12, 22));
    GConfirmResult := True;
    GConfirmCalls := 0;
    GLastConfirmTaskId := 0;
    GLastConfirmTitle := '';

    LListForm := TTaskListForm.Create(nil);
    try
      LListForm.Initialize(FApi, LExecutor,
        'http://127.0.0.1:18083/api/v1', False, SmokeConfirmTaskDeletion);
      LListForm.Show;
      Application.ProcessMessages;
      Check(LListForm.lvTasks.Items.Count = 2, 'F03 list loaded');
      Check(LListForm.pnlActions.Top = 0, 'actions toolbar at top');
      Check(LListForm.lvTasks.Top = LListForm.pnlActions.Height,
        'list starts below actions when feedback is hidden');

      LListForm.SelectTaskRow(1);
      Check(LListForm.btnComplete.Enabled,
        'pending task enables complete');
      Check(not LListForm.btnReopen.Enabled,
        'pending task disables reopen');
      Check(LListForm.btnDelete.Enabled,
        'selected task enables delete');
      LListForm.SelectTaskRow(2);
      Check(not LListForm.btnComplete.Enabled,
        'completed task disables complete');
      Check(LListForm.btnReopen.Enabled,
        'completed task enables reopen');
      Check(LListForm.btnDelete.Enabled,
        'completed selection enables delete');

      // Complete selected pending task.
      LListForm.SelectTaskRow(1);
      FApi.ChangeStatusResult := MakeTask(1, 'Alpha', 2, ctsCompleted, True,
        EncodeDate(2026, 12, 22));
      FApi.ListResult[0] := FApi.ChangeStatusResult;
      LListForm.btnComplete.Click;
      Application.ProcessMessages;
      Check(FApi.ChangeStatusCallCount = 1, 'complete calls API once');
      Check(FApi.LastChangedId = 1, 'complete targets selected id');
      Check(FApi.LastChangedStatus = ctsCompleted,
        'complete requests COMPLETED');
      Check(LListForm.lvTasks.Items[0].SubItems[2] = 'Concluída',
        'list refreshed with completed status');
      Check((LListForm.lvTasks.Selected <> nil) and
        (LListForm.lvTasks.Selected.Caption = '1'),
        'selection preserved after status refresh');
      Check((not LListForm.btnComplete.Enabled) and
        LListForm.btnReopen.Enabled, 'buttons follow refreshed status');
      Check(Pos('Tarefa #1 concluída',
        LListForm.sbStatus.SimpleText) > 0, 'complete success notice');
      Check(not LListForm.pnlFeedback.Visible,
        'no feedback banner after success');

      // Reopen the same task.
      FApi.ChangeStatusResult := MakeTask(1, 'Alpha', 2, ctsPending);
      FApi.ListResult[0] := FApi.ChangeStatusResult;
      LListForm.btnReopen.Click;
      Application.ProcessMessages;
      Check(FApi.ChangeStatusCallCount = 2, 'reopen calls API');
      Check(FApi.LastChangedId = 1, 'reopen targets selected id');
      Check(FApi.LastChangedStatus = ctsPending,
        'reopen requests PENDING');
      Check(LListForm.lvTasks.Items[0].SubItems[2] = 'Pendente',
        'list refreshed with pending status');
      Check(Pos('reaberta como pendente',
        LListForm.sbStatus.SimpleText) > 0, 'reopen success notice');

      // 9. F03: service failure keeps list, shows banner and retries the
      // originally requested identity/action even after selection changes.
      FApi.ChangeStatusError := FakeTransportError(
        'Serviço indisponível: não foi possível comunicar com o serviço.');
      LListForm.SelectTaskRow(1);
      LListForm.btnComplete.Click;
      Application.ProcessMessages;
      Check(LListForm.pnlFeedback.Visible,
        'action failure shows feedback banner');
      Check(LListForm.pnlFeedback.Top = LListForm.pnlActions.Height,
        'feedback banner below actions');
      Check(LListForm.lvTasks.Top = LListForm.pnlActions.Height +
        LListForm.pnlFeedback.Height,
        'list shifts below visible feedback banner');
      Check(Pos('Não foi possível',
        LListForm.lblFeedbackTitle.Caption) > 0, 'failure title');
      Check(Pos('#1', LListForm.lblFeedbackMessage.Caption) > 0,
        'failure message keeps task identity');
      Check(Pos('Serviço indisponível',
        LListForm.lblFeedbackMessage.Caption) > 0,
        'failure message explains service unavailable');
      Check(LListForm.btnFeedbackRetry.Visible and
        LListForm.btnFeedbackRetry.Enabled, 'retry button available');
      Check(LListForm.btnFeedbackRefresh.Visible and
        LListForm.btnFeedbackRefresh.Enabled, 'refresh button available');
      Check(LListForm.lvTasks.Visible and
        (LListForm.lvTasks.Items.Count = 2), 'list remains visible on failure');
      Check(LListForm.lvTasks.Items[0].SubItems[2] = 'Pendente',
        'failed action does not claim success in the list');
      Check(LListForm.btnComplete.Enabled,
        'action buttons restored after failure');
      Check(FApi.ChangeStatusCallCount = 3,
        'failed action called API once without success retry');

      LListForm.SelectTaskRow(2);
      FApi.ChangeStatusError := NoFakeError;
      FApi.ChangeStatusResult := MakeTask(1, 'Alpha', 2, ctsCompleted, True,
        EncodeDate(2026, 12, 22));
      FApi.ListResult[0] := FApi.ChangeStatusResult;
      LListForm.btnFeedbackRetry.Click;
      Application.ProcessMessages;
      Check(FApi.ChangeStatusCallCount = 4, 'retry calls API again');
      Check(FApi.LastChangedId = 1,
        'retry preserves original task identity despite selection change');
      Check(FApi.LastChangedStatus = ctsCompleted,
        'retry preserves original requested status');
      Check(LListForm.lvTasks.Items[0].SubItems[2] = 'Concluída',
        'list refreshed after retry success');
      Check(not LListForm.pnlFeedback.Visible,
        'feedback banner cleared after retry success');
      Check(Pos('Tarefa #1 concluída',
        LListForm.sbStatus.SimpleText) > 0, 'retry success notice');

      // 10. F03: missing task (404) offers refresh, not blind retry.
      FApi.ChangeStatusError := FakeNotFoundError(
        'Recurso não encontrado no serviço (HTTP 404).');
      LListForm.SelectTaskRow(1);
      LListForm.btnReopen.Click;
      Application.ProcessMessages;
      Check(LListForm.pnlFeedback.Visible, '404 shows feedback banner');
      Check(LListForm.lblFeedbackTitle.Caption = 'Tarefa não encontrada',
        '404 title');
      Check(Pos('não existe mais',
        LListForm.lblFeedbackMessage.Caption) > 0, '404 explanation');
      Check(not LListForm.btnFeedbackRetry.Visible,
        '404 does not offer blind retry');
      Check(LListForm.btnFeedbackRefresh.Visible and
        LListForm.btnFeedbackRefresh.Enabled, '404 offers refresh');
      Check(LListForm.lvTasks.Items.Count = 2,
        'list stays visible until refresh');
      SetLength(FApi.ListResult, 1);
      FApi.ListResult[0] := MakeTask(2, 'Beta', 5, ctsCompleted, True,
        EncodeDate(2026, 12, 22));
      LListForm.btnFeedbackRefresh.Click;
      Application.ProcessMessages;
      Check(LListForm.lvTasks.Items.Count = 1,
        'refresh removes missing task');
      Check(LListForm.lvTasks.Items[0].Caption = '2',
        'remaining task is correct');
      Check(not LListForm.pnlFeedback.Visible,
        'feedback cleared after refresh');
      Check(LListForm.lvTasks.Selected = nil,
        'missing task is no longer selected');
      Check(not LListForm.btnDelete.Enabled,
        'actions disabled without selection');

      // 11. F03: delete confirmation, success and cancellation.
      GConfirmCalls := 0;
      GConfirmResult := True;
      LListForm.SelectTaskRow(2);
      SetLength(FApi.ListResult, 0);
      LListForm.btnDelete.Click;
      Application.ProcessMessages;
      Check(GConfirmCalls = 1, 'delete asks confirmation once');
      Check(GLastConfirmTaskId = 2, 'confirmation has selected id');
      Check(GLastConfirmTitle = 'Beta', 'confirmation has selected title');
      Check(FApi.DeleteCallCount = 1, 'confirmed delete calls API');
      Check(FApi.LastDeletedId = 2, 'delete targets selected id');
      Check(LListForm.pnlState.Visible, 'empty state after deleting last task');
      Check(LListForm.lblStateTitle.Caption = 'Nenhuma tarefa cadastrada',
        'empty state title after delete');
      Check(Pos('Tarefa #2 excluída',
        LListForm.sbStatus.SimpleText) > 0, 'delete success notice');
      Check(not LListForm.btnComplete.Enabled,
        'complete disabled after delete');
      Check(not LListForm.btnReopen.Enabled,
        'reopen disabled after delete');
      Check(not LListForm.btnDelete.Enabled,
        'delete disabled after delete');

      // Cancelled deletion does not call the API.
      SetLength(FApi.ListResult, 1);
      FApi.ListResult[0] := MakeTask(3, 'Gamma', 3, ctsPending);
      LListForm.btnRefresh.Click;
      Application.ProcessMessages;
      LListForm.SelectTaskRow(3);
      GConfirmCalls := 0;
      GConfirmResult := False;
      LListForm.btnDelete.Click;
      Application.ProcessMessages;
      Check(GConfirmCalls = 1, 'cancel path asks confirmation');
      Check(FApi.DeleteCallCount = 1,
        'cancelled delete does not call API');
      Check(LListForm.lvTasks.Items.Count = 1,
        'cancelled delete keeps task in list');
      Check(LListForm.lvTasks.Items[0].Caption = '3',
        'cancelled delete keeps selected task');
      Check(not LListForm.pnlFeedback.Visible,
        'cancelled delete shows no error');

      // 12. F04: main list opens statistics modal, requests fresh data and
      // returns to the same list state.
      FApi.StatisticsError := NoFakeError;
      FApi.StatisticsResult := MakeStatistics(1, True, 3, 0);
      LBeforeStatsCalls := FApi.GetStatisticsCallCount;
      LStatsDriver := TStatisticsModalDriver.Create;
      LTimer := TTimer.Create(nil);
      try
        LTimer.Enabled := False;
        LTimer.Interval := 50;
        LTimer.OnTimer := LStatsDriver.OnTimer;
        LTimer.Enabled := True;
        LListForm.btnStatistics.Click;
        Application.ProcessMessages;
        Check(FApi.GetStatisticsCallCount = LBeforeStatsCalls + 1,
          'opening statistics requests current data from the service');
        Check(LListForm.lvTasks.Items.Count = 1,
          'returning from statistics keeps the task list available');
        Check(LListForm.lvTasks.Items[0].Caption = '3',
          'returning from statistics preserves listed task');
      finally
        LTimer.OnTimer := nil;
        LTimer.Free;
        LStatsDriver.Free;
      end;
    finally
      LListForm.Free;
    end;

    // 13. F04: direct statistics view with numeric average.
    FApi.StatisticsError := NoFakeError;
    FApi.StatisticsResult := MakeStatistics(3, True, 2.5, 1);
    FApi.GetStatisticsCallCount := 0;
    LStatsForm := TTaskStatisticsForm.Create(nil);
    try
      LStatsForm.Initialize(FApi, LExecutor);
      LStatsForm.Show;
      Application.ProcessMessages;
      Check(FApi.GetStatisticsCallCount = 1,
        'statistics form loads current data on open');
      Check(LStatsForm.pnlStats.Visible, 'statistics panel visible');
      Check(not LStatsForm.pnlState.Visible,
        'statistics state panel hidden on success');
      Check(LStatsForm.lblTotalValue.Caption = '3', 'totalTasks displayed');
      Check(LStatsForm.lblAverageValue.Caption = '2,5',
        'numeric average displayed');
      Check(LStatsForm.lblRecentValue.Caption = '1',
        'recentlyCompletedLast7Days displayed');
      Check(LStatsForm.btnClose.Enabled, 'return button enabled');
      LStatsForm.btnClose.Click;
      Application.ProcessMessages;
      Check(LStatsForm.ModalResult = mrCancel,
        'return closes statistics view');
    finally
      LStatsForm.Free;
    end;

    // 14. F04: null average is clearly unavailable and zero counts are shown.
    FApi.StatisticsResult := MakeStatistics(0, False, 0, 0);
    LStatsForm := TTaskStatisticsForm.Create(nil);
    try
      LStatsForm.Initialize(FApi, LExecutor);
      LStatsForm.Show;
      Application.ProcessMessages;
      Check(LStatsForm.pnlStats.Visible,
        'zero statistics still use data panel');
      Check(LStatsForm.lblTotalValue.Caption = '0', 'zero total shown');
      Check(LStatsForm.lblAverageValue.Caption =
        'Indisponível (não há tarefas pendentes)',
        'null average is clearly unavailable, not zero');
      Check(LStatsForm.lblRecentValue.Caption = '0',
        'zero recent completions shown');
    finally
      LStatsForm.Free;
    end;

    // 15. F04: service error shows recoverable state and retry fetches fresh
    // data; return is available in both states.
    FApi.StatisticsError := FakeTransportError(
      'Serviço indisponível: não foi possível comunicar com o serviço.');
    LStatsForm := TTaskStatisticsForm.Create(nil);
    try
      LStatsForm.Initialize(FApi, LExecutor);
      LStatsForm.Show;
      Application.ProcessMessages;
      Check(LStatsForm.pnlState.Visible, 'statistics error state visible');
      Check(not LStatsForm.pnlStats.Visible,
        'statistics data hidden on error');
      Check(LStatsForm.lblStateTitle.Caption =
        'Não foi possível carregar as estatísticas',
        'statistics error title');
      Check(Pos('Serviço indisponível',
        LStatsForm.lblStateMessage.Caption) > 0,
        'statistics error explains service unavailable');
      Check(LStatsForm.btnStateAction.Visible and
        LStatsForm.btnStateAction.Enabled,
        'statistics retry button available');
      Check(LStatsForm.btnClose.Enabled,
        'return available on statistics error');

      FApi.StatisticsError := NoFakeError;
      FApi.StatisticsResult := MakeStatistics(4, True, 3.25, 2);
      LBeforeStatsCalls := FApi.GetStatisticsCallCount;
      LStatsForm.btnStateAction.Click;
      Application.ProcessMessages;
      Check(FApi.GetStatisticsCallCount = LBeforeStatsCalls + 1,
        'statistics retry requests fresh data');
      Check(LStatsForm.pnlStats.Visible,
        'statistics data visible after retry');
      Check(not LStatsForm.pnlState.Visible,
        'statistics error state hidden after retry');
      Check(LStatsForm.lblTotalValue.Caption = '4',
        'retry updated total');
      Check(LStatsForm.lblAverageValue.Caption = '3,25',
        'retry updated average');
      Check(LStatsForm.lblRecentValue.Caption = '2',
        'retry updated recent count');
      LStatsForm.btnClose.Click;
      Application.ProcessMessages;
      Check(LStatsForm.ModalResult = mrCancel,
        'return closes statistics after retry');
    finally
      LStatsForm.Free;
    end;
  finally
    FApi.Free;
    LExecutor.Free;
  end;
end;

begin
  Application.Initialize;
  try
    RunSmoke;
    Writeln('UI smoke passed: 15 scenarios covering F02, F03 and F04 (statistics modal, numeric/null average, error+retry, return to list).');
  except
    on E: Exception do
    begin
      Writeln('UI smoke FAILED: ', E.ClassName, ': ', E.Message);
      ExitCode := 1;
    end;
  end;
end.
