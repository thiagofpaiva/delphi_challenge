/// <summary>
///   Main VCL form (task list, entry surface and task actions for F02/F03).
///   The form only renders state and forwards user actions to
///   TTaskListPresenter; URLs, JSON and business rules stay outside the view.
/// </summary>
unit TaskManager.Client.MainForm;

interface

uses
  Winapi.Windows,
  Winapi.Messages,
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Dialogs,
  Vcl.ExtCtrls,
  Vcl.StdCtrls,
  Vcl.ComCtrls,
  TaskManager.Client.Types,
  TaskManager.Client.Ports,
  TaskManager.Client.Views,
  TaskManager.Client.TaskListPresenter;

type
  TTaskListForm = class;

  TConfirmTaskDeletionFunc = function(const ATaskId: Integer;
    const ATitle: string): Boolean;

  TTaskListViewAdapter = class(TTaskListView)
  private
    FForm: TTaskListForm;
  public
    constructor Create(AForm: TTaskListForm);
    procedure ShowLoading; override;
    procedure ShowTasks(const ATasks: TTaskItems); override;
    procedure ShowEmpty; override;
    procedure ShowLoadError(const ATitle, AMessage: string); override;
    procedure SetStatus(const AText: string); override;
    procedure SetBusy(const ABusy: Boolean); override;
    function SelectedTaskId: Integer; override;
    procedure SelectTask(const ATaskId: Integer); override;
    procedure ShowActionError(const ATitle, AMessage: string;
      const ACanRetry: Boolean); override;
    procedure ClearActionError; override;
    function ConfirmTaskDeletion(const ATaskId: Integer;
      const ATitle: string): Boolean; override;
  end;

  TTaskListAction = (tlaNone, tlaRetry, tlaNewTask);

  TTaskListForm = class(TForm)
    pnlHeader: TPanel;
    lblTitle: TLabel;
    lblSubtitle: TLabel;
    lblConnection: TLabel;
    btnNewTask: TButton;
    btnRefresh: TButton;
    pnlDivider: TPanel;
    sbStatus: TStatusBar;
    pnlContent: TPanel;
    pnlActions: TPanel;
    btnComplete: TButton;
    btnReopen: TButton;
    btnDelete: TButton;
    btnStatistics: TButton;
    pnlFeedback: TPanel;
    lblFeedbackTitle: TLabel;
    lblFeedbackMessage: TLabel;
    btnFeedbackRetry: TButton;
    btnFeedbackRefresh: TButton;
    lvTasks: TListView;
    pnlState: TPanel;
    pnlStateBox: TPanel;
    lblStateTitle: TLabel;
    lblStateMessage: TLabel;
    btnStateAction: TButton;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word;
      Shift: TShiftState);
    procedure btnRefreshClick(Sender: TObject);
    procedure btnNewTaskClick(Sender: TObject);
    procedure btnCompleteClick(Sender: TObject);
    procedure btnReopenClick(Sender: TObject);
    procedure btnDeleteClick(Sender: TObject);
    procedure btnStatisticsClick(Sender: TObject);
    procedure btnFeedbackRetryClick(Sender: TObject);
    procedure btnFeedbackRefreshClick(Sender: TObject);
    procedure btnStateActionClick(Sender: TObject);
    procedure lvTasksSelectItem(Sender: TObject; Item: TListItem;
      Selected: Boolean);
    procedure pnlStateResize(Sender: TObject);
    procedure lvTasksResize(Sender: TObject);
  private
    FPresenter: TTaskListPresenter;
    FViewAdapter: TTaskListViewAdapter;
    FTaskApi: ITaskApi;
    FExecutor: IAsyncExecutor;
    FConfirmTaskDeletion: TConfirmTaskDeletionFunc;
    FActivated: Boolean;
    FBusy: Boolean;
    FVisualState: TTaskListState;
    FStateAction: TTaskListAction;
    FDisplayedTasks: TTaskItems;
    FFeedbackCanRetry: Boolean;
    FUpdatingList: Boolean;
    procedure ConfigureState(const ATitle, AMessage: string;
      const AAction: TTaskListAction; const AShowAction: Boolean);
    procedure PositionStateBox;
    procedure AdjustListColumns;
    procedure UpdateActionButtons;
    procedure OpenTaskEntry;
    procedure OpenStatistics;
    procedure ApplyActionError(const ATitle, AMessage: string;
      const ACanRetry: Boolean);
    procedure ApplyClearActionError;
    function ConfirmTaskDelete(const ATaskId: Integer;
      const ATitle: string): Boolean;
  public
    procedure Initialize(const ATaskApi: ITaskApi; const AExecutor: IAsyncExecutor;
      const AServiceBaseUrl: string; const AApiKeyConfigured: Boolean;
      const AConfirmTaskDeletion: TConfirmTaskDeletionFunc = nil);
    procedure ApplyLoading;
    procedure ApplyTasks(const ATasks: TTaskItems);
    procedure ApplyEmpty;
    procedure ApplyLoadError(const ATitle, AMessage: string);
    procedure ApplyStatus(const AText: string);
    procedure ApplyBusy(const ABusy: Boolean);
    function GetSelectedTaskId: Integer;
    procedure SelectTaskRow(const ATaskId: Integer);
  end;

var
  TaskListForm: TTaskListForm;

implementation

{$R *.dfm}

uses
  TaskManager.Client.TaskEntryForm,
  TaskManager.Client.TaskStatisticsForm;

{ TTaskListViewAdapter }

constructor TTaskListViewAdapter.Create(AForm: TTaskListForm);
begin
  inherited Create;
  FForm := AForm;
end;

procedure TTaskListViewAdapter.ShowLoading;
begin
  FForm.ApplyLoading;
end;

procedure TTaskListViewAdapter.ShowTasks(const ATasks: TTaskItems);
begin
  FForm.ApplyTasks(ATasks);
end;

procedure TTaskListViewAdapter.ShowEmpty;
begin
  FForm.ApplyEmpty;
end;

procedure TTaskListViewAdapter.ShowLoadError(const ATitle, AMessage: string);
begin
  FForm.ApplyLoadError(ATitle, AMessage);
end;

procedure TTaskListViewAdapter.SetStatus(const AText: string);
begin
  FForm.ApplyStatus(AText);
end;

procedure TTaskListViewAdapter.SetBusy(const ABusy: Boolean);
begin
  FForm.ApplyBusy(ABusy);
end;

function TTaskListViewAdapter.SelectedTaskId: Integer;
begin
  Result := FForm.GetSelectedTaskId;
end;

procedure TTaskListViewAdapter.SelectTask(const ATaskId: Integer);
begin
  FForm.SelectTaskRow(ATaskId);
end;

procedure TTaskListViewAdapter.ShowActionError(const ATitle, AMessage: string;
  const ACanRetry: Boolean);
begin
  FForm.ApplyActionError(ATitle, AMessage, ACanRetry);
end;

procedure TTaskListViewAdapter.ClearActionError;
begin
  FForm.ApplyClearActionError;
end;

function TTaskListViewAdapter.ConfirmTaskDeletion(const ATaskId: Integer;
  const ATitle: string): Boolean;
begin
  Result := FForm.ConfirmTaskDelete(ATaskId, ATitle);
end;

{ TTaskListForm }

procedure TTaskListForm.FormCreate(Sender: TObject);
begin
  FPresenter := nil;
  FViewAdapter := nil;
  FTaskApi := nil;
  FExecutor := nil;
  FConfirmTaskDeletion := nil;
  FActivated := False;
  FBusy := False;
  FVisualState := tlsIdle;
  FStateAction := tlaNone;
  FDisplayedTasks := nil;
  FFeedbackCanRetry := False;
  FUpdatingList := False;
end;

procedure TTaskListForm.Initialize(const ATaskApi: ITaskApi;
  const AExecutor: IAsyncExecutor; const AServiceBaseUrl: string;
  const AApiKeyConfigured: Boolean;
  const AConfirmTaskDeletion: TConfirmTaskDeletionFunc);
var
  LKeyMode: string;
begin
  if FPresenter <> nil then
    Exit;
  FTaskApi := ATaskApi;
  FExecutor := AExecutor;
  FConfirmTaskDeletion := AConfirmTaskDeletion;

  lblSubtitle.Caption := 'Lista de tarefas do serviço';
  if AApiKeyConfigured then
    LKeyMode := 'chave de API configurada'
  else
    LKeyMode := 'sem chave de API (modo local)';
  lblConnection.Caption := 'Serviço: ' + AServiceBaseUrl + '  |  ' + LKeyMode;

  FViewAdapter := TTaskListViewAdapter.Create(Self);
  FPresenter := TTaskListPresenter.Create(FViewAdapter, FTaskApi, FExecutor);
end;

procedure TTaskListForm.FormDestroy(Sender: TObject);
begin
  Screen.Cursor := crDefault;
  if FPresenter <> nil then
    FPresenter.Deactivate;
  FreeAndNil(FPresenter);
  FreeAndNil(FViewAdapter);
  FTaskApi := nil;
  FExecutor := nil;
end;

procedure TTaskListForm.FormShow(Sender: TObject);
begin
  if (not FActivated) and (FPresenter <> nil) then
  begin
    FActivated := True;
    FPresenter.Activate;
  end;
end;

procedure TTaskListForm.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if Key = VK_F5 then
  begin
    if FPresenter <> nil then
      FPresenter.RefreshTasks;
    Key := 0;
  end
  else if (Key = Ord('N')) and (ssCtrl in Shift) then
  begin
    OpenTaskEntry;
    Key := 0;
  end
  else if (Key = VK_DELETE) and btnDelete.Enabled then
  begin
    if FPresenter <> nil then
      FPresenter.DeleteSelectedTask;
    Key := 0;
  end;
end;

procedure TTaskListForm.btnRefreshClick(Sender: TObject);
begin
  if FPresenter <> nil then
    FPresenter.RefreshTasks;
end;

procedure TTaskListForm.btnNewTaskClick(Sender: TObject);
begin
  OpenTaskEntry;
end;

procedure TTaskListForm.btnCompleteClick(Sender: TObject);
begin
  if FPresenter <> nil then
    FPresenter.ChangeSelectedTaskStatus(ctsCompleted);
end;

procedure TTaskListForm.btnReopenClick(Sender: TObject);
begin
  if FPresenter <> nil then
    FPresenter.ChangeSelectedTaskStatus(ctsPending);
end;

procedure TTaskListForm.btnDeleteClick(Sender: TObject);
begin
  if FPresenter <> nil then
    FPresenter.DeleteSelectedTask;
end;

procedure TTaskListForm.btnStatisticsClick(Sender: TObject);
begin
  OpenStatistics;
end;

procedure TTaskListForm.OpenStatistics;
var
  LStatisticsForm: TTaskStatisticsForm;
begin
  if (FPresenter = nil) or (not FPresenter.CanOpenStatistics) then
    Exit;
  LStatisticsForm := TTaskStatisticsForm.Create(Self);
  try
    LStatisticsForm.Initialize(FTaskApi, FExecutor);
    LStatisticsForm.ShowModal;
  finally
    LStatisticsForm.Free;
  end;
end;

procedure TTaskListForm.btnFeedbackRetryClick(Sender: TObject);
begin
  if FPresenter <> nil then
    FPresenter.RetryLastAction;
end;

procedure TTaskListForm.btnFeedbackRefreshClick(Sender: TObject);
begin
  if FPresenter <> nil then
    FPresenter.RefreshTasks;
end;

procedure TTaskListForm.btnStateActionClick(Sender: TObject);
begin
  case FStateAction of
    tlaRetry:
      if FPresenter <> nil then
        FPresenter.RefreshTasks;
    tlaNewTask:
      OpenTaskEntry;
  end;
end;

procedure TTaskListForm.lvTasksSelectItem(Sender: TObject; Item: TListItem;
  Selected: Boolean);
begin
  if not FUpdatingList then
    UpdateActionButtons;
end;

procedure TTaskListForm.OpenTaskEntry;
var
  LEntryForm: TTaskEntryForm;
  LCreatedTaskId: Integer;
begin
  if (FPresenter = nil) or (not FPresenter.CanAddTask) then
    Exit;
  LEntryForm := TTaskEntryForm.Create(Self);
  try
    LEntryForm.Initialize(FTaskApi, FExecutor);
    if LEntryForm.ShowModal = mrOk then
    begin
      LCreatedTaskId := LEntryForm.CreatedTaskId;
      if LCreatedTaskId > 0 then
        FPresenter.HandleTaskCreated(LCreatedTaskId);
    end;
  finally
    LEntryForm.Free;
  end;
end;

procedure TTaskListForm.pnlStateResize(Sender: TObject);
begin
  PositionStateBox;
end;

procedure TTaskListForm.PositionStateBox;
var
  LLeft, LTop: Integer;
begin
  if (pnlState = nil) or (pnlStateBox = nil) then
    Exit;
  LLeft := (pnlState.ClientWidth - pnlStateBox.Width) div 2;
  LTop := (pnlState.ClientHeight - pnlStateBox.Height) div 2;
  if LLeft < 0 then
    LLeft := 0;
  if LTop < 0 then
    LTop := 0;
  pnlStateBox.Left := LLeft;
  pnlStateBox.Top := LTop;
end;

procedure TTaskListForm.AdjustListColumns;
var
  LWidth: Integer;
begin
  if (lvTasks = nil) or (lvTasks.Columns.Count < 4) then
    Exit;
  LWidth := lvTasks.ClientWidth - lvTasks.Columns[0].Width -
    lvTasks.Columns[2].Width - lvTasks.Columns[3].Width - 4;
  if LWidth < 160 then
    LWidth := 160;
  lvTasks.Columns[1].Width := LWidth;
end;

procedure TTaskListForm.lvTasksResize(Sender: TObject);
begin
  AdjustListColumns;
end;

procedure TTaskListForm.ConfigureState(const ATitle, AMessage: string;
  const AAction: TTaskListAction; const AShowAction: Boolean);
begin
  FStateAction := AAction;
  lblStateTitle.Caption := ATitle;
  lblStateMessage.Caption := AMessage;
  case AAction of
    tlaRetry: btnStateAction.Caption := 'Tentar novamente';
    tlaNewTask: btnStateAction.Caption := '&Nova tarefa';
  else
    btnStateAction.Caption := '';
  end;
  btnStateAction.Visible := AShowAction;
  pnlState.Visible := True;
  lvTasks.Visible := False;
  PositionStateBox;
end;

procedure TTaskListForm.ApplyLoading;
begin
  FVisualState := tlsLoading;
  FDisplayedTasks := nil;
  FUpdatingList := True;
  try
    lvTasks.Items.Clear;
  finally
    FUpdatingList := False;
  end;
  ConfigureState('Carregando tarefas...', 'Aguarde a resposta do serviço.',
    tlaNone, False);
  UpdateActionButtons;
end;

procedure TTaskListForm.ApplyTasks(const ATasks: TTaskItems);
var
  LItem: TListItem;
  LIndex: Integer;
begin
  FVisualState := tlsReady;
  FDisplayedTasks := ATasks;
  pnlState.Visible := False;
  lvTasks.Visible := True;
  FUpdatingList := True;
  try
    lvTasks.Items.BeginUpdate;
    try
      lvTasks.Items.Clear;
      for LIndex := 0 to High(ATasks) do
      begin
        LItem := lvTasks.Items.Add;
        LItem.Caption := IntToStr(ATasks[LIndex].Id);
        LItem.SubItems.Add(ATasks[LIndex].Title);
        LItem.SubItems.Add(IntToStr(ATasks[LIndex].Priority));
        LItem.SubItems.Add(TaskStatusDisplayName(ATasks[LIndex].Status));
      end;
    finally
      lvTasks.Items.EndUpdate;
    end;
  finally
    FUpdatingList := False;
  end;
  AdjustListColumns;
  UpdateActionButtons;
end;

procedure TTaskListForm.ApplyEmpty;
begin
  FVisualState := tlsEmpty;
  FDisplayedTasks := nil;
  FUpdatingList := True;
  try
    lvTasks.Items.Clear;
  finally
    FUpdatingList := False;
  end;
  ConfigureState('Nenhuma tarefa cadastrada',
    'Use "Nova tarefa" para criar a primeira tarefa.', tlaNewTask, True);
  UpdateActionButtons;
end;

procedure TTaskListForm.ApplyLoadError(const ATitle, AMessage: string);
begin
  FVisualState := tlsError;
  FDisplayedTasks := nil;
  FUpdatingList := True;
  try
    lvTasks.Items.Clear;
  finally
    FUpdatingList := False;
  end;
  ConfigureState(ATitle, AMessage, tlaRetry, True);
  UpdateActionButtons;
end;

procedure TTaskListForm.ApplyStatus(const AText: string);
begin
  sbStatus.SimpleText := AText;
end;

procedure TTaskListForm.ApplyBusy(const ABusy: Boolean);
begin
  FBusy := ABusy;
  if ABusy then
    Screen.Cursor := crHourGlass
  else
    Screen.Cursor := crDefault;
  btnRefresh.Enabled := (not ABusy) and
    (FVisualState in [tlsReady, tlsEmpty, tlsError]);
  btnNewTask.Enabled := (not ABusy) and
    (FVisualState in [tlsReady, tlsEmpty]);
  btnStateAction.Enabled := (not ABusy) and btnStateAction.Visible;
  btnStatistics.Enabled := (not ABusy) and
    (FVisualState in [tlsReady, tlsEmpty]);
  UpdateActionButtons;
end;

procedure TTaskListForm.ApplyActionError(const ATitle, AMessage: string;
  const ACanRetry: Boolean);
begin
  FFeedbackCanRetry := ACanRetry;
  lblFeedbackTitle.Caption := ATitle;
  lblFeedbackMessage.Caption := AMessage;
  btnFeedbackRetry.Visible := ACanRetry;
  btnFeedbackRefresh.Visible := True;
  pnlFeedback.Visible := True;
  UpdateActionButtons;
end;

procedure TTaskListForm.ApplyClearActionError;
begin
  FFeedbackCanRetry := False;
  lblFeedbackTitle.Caption := '';
  lblFeedbackMessage.Caption := '';
  btnFeedbackRetry.Visible := False;
  btnFeedbackRefresh.Visible := True;
  pnlFeedback.Visible := False;
  UpdateActionButtons;
end;

function TTaskListForm.GetSelectedTaskId: Integer;
begin
  Result := 0;
  if (lvTasks = nil) or (not lvTasks.Visible) or (lvTasks.Selected = nil) then
    Exit;
  TryStrToInt(lvTasks.Selected.Caption, Result);
  if Result < 0 then
    Result := 0;
end;

procedure TTaskListForm.SelectTaskRow(const ATaskId: Integer);
var
  I, LItemId: Integer;
begin
  if (lvTasks = nil) or (not lvTasks.Visible) or (ATaskId <= 0) then
  begin
    UpdateActionButtons;
    Exit;
  end;
  FUpdatingList := True;
  try
    lvTasks.Items.BeginUpdate;
    try
      for I := 0 to lvTasks.Items.Count - 1 do
      begin
        LItemId := 0;
        TryStrToInt(lvTasks.Items[I].Caption, LItemId);
        if LItemId = ATaskId then
        begin
          lvTasks.Items[I].Selected := True;
          lvTasks.Items[I].Focused := True;
          Break;
        end;
      end;
    finally
      lvTasks.Items.EndUpdate;
    end;
  finally
    FUpdatingList := False;
  end;
  UpdateActionButtons;
end;

function TTaskListForm.ConfirmTaskDelete(const ATaskId: Integer;
  const ATitle: string): Boolean;
begin
  if Assigned(FConfirmTaskDeletion) then
    Exit(FConfirmTaskDeletion(ATaskId, ATitle));
  Result := MessageDlg(
    Format('Excluir a tarefa #%d "%s"? Esta ação não pode ser desfeita.',
      [ATaskId, ATitle]), mtConfirmation, [mbYes, mbNo], 0) = mrYes;
end;

procedure TTaskListForm.UpdateActionButtons;
var
  LSelectedId: Integer;
  LIndex: Integer;
  LHasTask: Boolean;
  LTask: TTaskItem;
begin
  if (btnComplete = nil) or (btnReopen = nil) or (btnDelete = nil) then
    Exit;

  LHasTask := False;
  LTask.Id := 0;
  LTask.Title := '';
  LTask.Priority := 0;
  LTask.Status := ctsPending;
  LTask.CompletedAtUtc := 0;
  LTask.HasCompletedAt := False;

  if (not FBusy) and (FVisualState = tlsReady) then
  begin
    LSelectedId := GetSelectedTaskId;
    if LSelectedId > 0 then
      for LIndex := 0 to High(FDisplayedTasks) do
        if FDisplayedTasks[LIndex].Id = LSelectedId then
        begin
          LTask := FDisplayedTasks[LIndex];
          LHasTask := True;
          Break;
        end;
  end;

  btnComplete.Enabled := (not FBusy) and (FVisualState = tlsReady) and
    LHasTask and (LTask.Status = ctsPending);
  btnReopen.Enabled := (not FBusy) and (FVisualState = tlsReady) and
    LHasTask and (LTask.Status = ctsCompleted);
  btnDelete.Enabled := (not FBusy) and (FVisualState = tlsReady) and LHasTask;

  if btnFeedbackRetry <> nil then
    btnFeedbackRetry.Enabled := (not FBusy) and pnlFeedback.Visible and
      FFeedbackCanRetry;
  if btnFeedbackRefresh <> nil then
    btnFeedbackRefresh.Enabled := (not FBusy) and pnlFeedback.Visible;
end;

end.
