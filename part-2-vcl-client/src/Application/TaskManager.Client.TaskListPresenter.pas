/// <summary>
///   Presenter for the task list (F02 + F03). Owns list loading state, status
///   transition/removal actions, selected-task identity preservation, retry
///   state and lifetime-safe completion callbacks. After every confirmed
///   mutation the list is reloaded from the service; no tasks are cached on
///   disk and a failed action is never presented as success.
/// </summary>
unit TaskManager.Client.TaskListPresenter;

interface

uses
  System.SysUtils,
  TaskManager.Client.Types,
  TaskManager.Client.Ports,
  TaskManager.Client.Views;

type
  TTaskListState = (tlsIdle, tlsLoading, tlsReady, tlsEmpty, tlsError);

  TTaskActionKind = (takNone, takChangeStatus, takDelete);

  TTaskActionRequest = record
    Kind: TTaskActionKind;
    TaskId: Integer;
    NewStatus: TClientTaskStatus;
  end;

  TTaskListRefreshNotify = procedure of object;

  TTaskListPresenter = class
  private
    FView: TTaskListView;
    FTaskApi: ITaskApi;
    FExecutor: IAsyncExecutor;
    FToken: ILifetimeToken;
    FState: TTaskListState;
    FBusy: Boolean;
    FOperationSeed: Integer;
    FLastTasks: TTaskItems;
    FFailedAction: TTaskActionRequest;
    FOnRefreshStarted: TTaskListRefreshNotify;
    procedure StartRefresh(const ANotice, AFailureTitle,
      AFailureStatus: string);
    procedure ApplyRefreshFailure(const ANotice, AFailureTitle,
      AFailureStatus, AMessage: string);
    procedure StartAction(const AAction: TTaskActionRequest);
    function FindDisplayedTask(const ATaskId: Integer;
      out ATask: TTaskItem): Boolean;
    function SelectedTaskForAction(out ATask: TTaskItem): Boolean;
  public
    /// <summary>
    ///     AView is borrowed and must outlive the presenter until Deactivate is
    ///     called; the form stops callbacks before freeing the view adapter.
    /// </summary>
    constructor Create(const AView: TTaskListView; const ATaskApi: ITaskApi;
      const AExecutor: IAsyncExecutor);
    destructor Destroy; override;
    procedure Activate;
    procedure RefreshTasks;
    procedure HandleTaskCreated(const ATaskId: Integer);
    procedure ChangeSelectedTaskStatus(const ANewStatus: TClientTaskStatus);
    procedure DeleteSelectedTask;
    procedure RetryLastAction;
    function CanAddTask: Boolean;
    function CanOpenStatistics: Boolean;
    procedure Deactivate;
    /// <summary>
    ///   Optional notification fired when a fresh list request starts (initial
    ///   load, manual refresh or post-mutation refresh) so the form can also
    ///   request current statistics for the dashboard cards.
    /// </summary>
    property OnRefreshStarted: TTaskListRefreshNotify read FOnRefreshStarted
      write FOnRefreshStarted;
    property IsBusy: Boolean read FBusy;
    property State: TTaskListState read FState;
  end;

implementation

uses
  TaskManager.Client.ErrorMessages;

constructor TTaskListPresenter.Create(const AView: TTaskListView;
  const ATaskApi: ITaskApi; const AExecutor: IAsyncExecutor);
begin
  inherited Create;
  if AView = nil then
    raise EArgumentNilException.Create('AView');
  if ATaskApi = nil then
    raise EArgumentNilException.Create('ATaskApi');
  if AExecutor = nil then
    raise EArgumentNilException.Create('AExecutor');
  FView := AView;
  FTaskApi := ATaskApi;
  FExecutor := AExecutor;
  FToken := NewLifetimeToken;
  FState := tlsIdle;
  FBusy := False;
  FOperationSeed := 0;
  FLastTasks := nil;
  FFailedAction.Kind := takNone;
  FFailedAction.TaskId := 0;
  FFailedAction.NewStatus := ctsPending;
end;

destructor TTaskListPresenter.Destroy;
begin
  Deactivate;
  inherited Destroy;
end;

procedure TTaskListPresenter.Deactivate;
begin
  if FToken <> nil then
    FToken.Invalidate;
  FView := nil;
  Inc(FOperationSeed);
  FBusy := False;
  FLastTasks := nil;
  FFailedAction.Kind := takNone;
end;

procedure TTaskListPresenter.Activate;
begin
  if FView = nil then
    Exit;
  RefreshTasks;
end;

function TTaskListPresenter.CanAddTask: Boolean;
begin
  Result := (FView <> nil) and (not FBusy) and
    (FState in [tlsReady, tlsEmpty]);
end;

function TTaskListPresenter.CanOpenStatistics: Boolean;
begin
  Result := (FView <> nil) and (not FBusy) and
    (FState in [tlsReady, tlsEmpty]);
end;

procedure TTaskListPresenter.RefreshTasks;
begin
  StartRefresh('', '', '');
end;

procedure TTaskListPresenter.HandleTaskCreated(const ATaskId: Integer);
begin
  if ATaskId <= 0 then
    Exit;
  StartRefresh(Format('Tarefa #%d criada.', [ATaskId]),
    'Tarefa criada, mas lista não atualizada',
    'Tarefa criada; falha ao atualizar a lista.');
end;

function TTaskListPresenter.FindDisplayedTask(const ATaskId: Integer;
  out ATask: TTaskItem): Boolean;
var
  I: Integer;
begin
  ATask.Id := 0;
  ATask.Title := '';
  ATask.Priority := 0;
  ATask.Status := ctsPending;
  ATask.CompletedAtUtc := 0;
  ATask.HasCompletedAt := False;
  Result := False;
  if ATaskId <= 0 then
    Exit;
  for I := 0 to High(FLastTasks) do
    if FLastTasks[I].Id = ATaskId then
    begin
      ATask := FLastTasks[I];
      Exit(True);
    end;
end;

function TTaskListPresenter.SelectedTaskForAction(
  out ATask: TTaskItem): Boolean;
var
  LTaskId: Integer;
begin
  Result := False;
  ATask.Id := 0;
  ATask.Title := '';
  ATask.Priority := 0;
  ATask.Status := ctsPending;
  ATask.CompletedAtUtc := 0;
  ATask.HasCompletedAt := False;
  if FView = nil then
    Exit;
  LTaskId := FView.SelectedTaskId;
  if LTaskId <= 0 then
    Exit;
  Result := FindDisplayedTask(LTaskId, ATask);
end;

procedure TTaskListPresenter.ChangeSelectedTaskStatus(
  const ANewStatus: TClientTaskStatus);
var
  LTask: TTaskItem;
  LAction: TTaskActionRequest;
begin
  if (FView = nil) or FBusy then
    Exit;
  if FState <> tlsReady then
    Exit;
  if not SelectedTaskForAction(LTask) then
  begin
    FView.SetStatus('Selecione uma tarefa na lista para continuar.');
    Exit;
  end;
  LAction.Kind := takChangeStatus;
  LAction.TaskId := LTask.Id;
  LAction.NewStatus := ANewStatus;
  StartAction(LAction);
end;

procedure TTaskListPresenter.DeleteSelectedTask;
var
  LTask: TTaskItem;
  LAction: TTaskActionRequest;
begin
  if (FView = nil) or FBusy then
    Exit;
  if FState <> tlsReady then
    Exit;
  if not SelectedTaskForAction(LTask) then
  begin
    FView.SetStatus('Selecione uma tarefa na lista para continuar.');
    Exit;
  end;
  if not FView.ConfirmTaskDeletion(LTask.Id, LTask.Title) then
    Exit;
  LAction.Kind := takDelete;
  LAction.TaskId := LTask.Id;
  LAction.NewStatus := LTask.Status;
  StartAction(LAction);
end;

procedure TTaskListPresenter.RetryLastAction;
var
  LAction: TTaskActionRequest;
begin
  if (FView = nil) or FBusy then
    Exit;
  if (FState <> tlsReady) or (FFailedAction.Kind = takNone) or
    (FFailedAction.TaskId <= 0) then
    Exit;
  LAction := FFailedAction;
  StartAction(LAction);
end;

procedure TTaskListPresenter.StartRefresh(const ANotice, AFailureTitle,
  AFailureStatus: string);
var
  LOperationId: Integer;
  LSelectedTaskId: Integer;
  LToken: ILifetimeToken;
  LTaskApi: ITaskApi;
  LNotice, LFailureTitle, LFailureStatus: string;
  LSuccess: Boolean;
  LTasks: TTaskItems;
  LErrorMessage: string;
begin
  if (FView = nil) or FBusy then
    Exit;

  LSelectedTaskId := FView.SelectedTaskId;
  FBusy := True;
  FState := tlsLoading;
  Inc(FOperationSeed);
  LOperationId := FOperationSeed;
  LToken := FToken;
  LTaskApi := FTaskApi;
  LNotice := ANotice;
  LFailureTitle := AFailureTitle;
  LFailureStatus := AFailureStatus;
  FLastTasks := nil;
  FFailedAction.Kind := takNone;

  FView.ClearActionError;
  FView.SetBusy(True);
  FView.ShowLoading;
  FView.SetStatus('Carregando tarefas...');
  if Assigned(FOnRefreshStarted) then
    FOnRefreshStarted();

  try
    FExecutor.Run(
      procedure
      begin
        LSuccess := False;
        LTasks := nil;
        LErrorMessage := '';
        try
          LTasks := LTaskApi.ListTasks;
          LSuccess := True;
        except
          on E: Exception do
            LErrorMessage := SafeOperationErrorMessage(E);
        end;
      end,
      procedure
      begin
        if (not LToken.IsAlive) or (LOperationId <> FOperationSeed) or
          (FView = nil) then
          Exit;

        FBusy := False;
        if LSuccess then
        begin
          if Length(LTasks) = 0 then
          begin
            FState := tlsEmpty;
            FLastTasks := nil;
            FView.ShowEmpty;
            if LNotice <> '' then
              FView.SetStatus(LNotice + ' Nenhuma tarefa cadastrada.')
            else
              FView.SetStatus('Nenhuma tarefa cadastrada.');
          end
          else
          begin
            FState := tlsReady;
            FLastTasks := LTasks;
            FView.ShowTasks(LTasks);
            if LSelectedTaskId > 0 then
              FView.SelectTask(LSelectedTaskId);
            if LNotice <> '' then
              FView.SetStatus(Format('%s %d tarefa(s) exibida(s).',
                [LNotice, Length(LTasks)]))
            else
              FView.SetStatus(Format('%d tarefa(s) exibida(s).',
                [Length(LTasks)]));
          end;
          FView.SetBusy(False);
        end
        else
          ApplyRefreshFailure(LNotice, LFailureTitle, LFailureStatus,
            LErrorMessage);
      end);
  except
    on E: Exception do
    begin
      if (LToken.IsAlive) and (LOperationId = FOperationSeed) and
        (FView <> nil) then
      begin
        FBusy := False;
        ApplyRefreshFailure(LNotice, LFailureTitle, LFailureStatus,
          SafeOperationErrorMessage(E));
      end;
    end;
  end;
end;

procedure TTaskListPresenter.ApplyRefreshFailure(const ANotice,
  AFailureTitle, AFailureStatus, AMessage: string);
var
  LTitle: string;
begin
  if FView = nil then
    Exit;
  FState := tlsError;
  FLastTasks := nil;
  if ANotice <> '' then
  begin
    LTitle := AFailureTitle;
    if LTitle = '' then
      LTitle := 'Ação concluída, mas lista não atualizada';
    FView.ShowLoadError(LTitle,
      ANotice + ' Não foi possível atualizar a lista: ' + AMessage);
    if AFailureStatus <> '' then
      FView.SetStatus(AFailureStatus)
    else
      FView.SetStatus('Falha ao atualizar a lista.');
  end
  else
  begin
    FView.ShowLoadError('Não foi possível carregar as tarefas',
      'Não foi possível carregar as tarefas. ' + AMessage);
    FView.SetStatus('Falha ao carregar as tarefas.');
  end;
  FView.SetBusy(False);
end;

procedure TTaskListPresenter.StartAction(
  const AAction: TTaskActionRequest);
var
  LOperationId: Integer;
  LToken: ILifetimeToken;
  LTaskApi: ITaskApi;
  LAction: TTaskActionRequest;
  LSuccess, LIsNotFound: Boolean;
  LErrorMessage: string;
begin
  if (FView = nil) or FBusy then
    Exit;
  FBusy := True;
  Inc(FOperationSeed);
  LOperationId := FOperationSeed;
  LToken := FToken;
  LTaskApi := FTaskApi;
  LAction := AAction;

  FView.ClearActionError;
  FView.SetBusy(True);
  if LAction.Kind = takChangeStatus then
    FView.SetStatus(Format('Atualizando o status da tarefa #%d...',
      [LAction.TaskId]))
  else
    FView.SetStatus(Format('Excluindo a tarefa #%d...', [LAction.TaskId]));

  try
    FExecutor.Run(
      procedure
      begin
        LSuccess := False;
        LIsNotFound := False;
        LErrorMessage := '';
        try
          case LAction.Kind of
            takChangeStatus:
              LTaskApi.ChangeTaskStatus(LAction.TaskId, LAction.NewStatus);
            takDelete:
              LTaskApi.DeleteTask(LAction.TaskId);
          else
            raise ETaskApiException.Create('Ação de tarefa inválida.',
              'INVALID_ACTION', 0);
          end;
          LSuccess := True;
        except
          on E: Exception do
          begin
            LErrorMessage := SafeOperationErrorMessage(E);
            LIsNotFound := IsNotFoundApiError(E);
          end;
        end;
      end,
      procedure
      var
        LNotice: string;
      begin
        if (not LToken.IsAlive) or (LOperationId <> FOperationSeed) or
          (FView = nil) then
          Exit;

        FBusy := False;
        if LSuccess then
        begin
          FFailedAction.Kind := takNone;
          case LAction.Kind of
            takChangeStatus:
              if LAction.NewStatus = ctsCompleted then
                LNotice := Format('Tarefa #%d concluída.',
                  [LAction.TaskId])
              else
                LNotice := Format('Tarefa #%d reaberta como pendente.',
                  [LAction.TaskId]);
            takDelete:
              LNotice := Format('Tarefa #%d excluída.', [LAction.TaskId]);
          else
            LNotice := '';
          end;
          StartRefresh(LNotice, 'Ação concluída, mas lista não atualizada',
            'Ação concluída; falha ao atualizar a lista.');
          Exit;
        end;

        // Failed action: keep identity/action for an explicit retry and never
        // refresh as if the mutation had succeeded.
        FFailedAction := LAction;
        if LIsNotFound then
        begin
          FView.ShowActionError('Tarefa não encontrada',
            Format('A tarefa #%d não existe mais no serviço. Atualize a ' +
            'lista para continuar.', [LAction.TaskId]), False);
          FView.SetStatus(Format('Tarefa #%d não encontrada; atualize a lista.',
            [LAction.TaskId]));
        end
        else
        begin
          FView.ShowActionError('Não foi possível concluir a ação',
            Format('Não foi possível aplicar a ação solicitada à tarefa #%d. ' +
            '%s', [LAction.TaskId, LErrorMessage]), True);
          FView.SetStatus(Format('Falha ao atualizar a tarefa #%d.',
            [LAction.TaskId]));
        end;
        FView.SetBusy(False);
      end);
  except
    on E: Exception do
    begin
      if (LToken.IsAlive) and (LOperationId = FOperationSeed) and
        (FView <> nil) then
      begin
        FBusy := False;
        FFailedAction := LAction;
        FView.ShowActionError('Não foi possível concluir a ação',
          Format('Não foi possível aplicar a ação solicitada à tarefa #%d. ' +
          '%s', [LAction.TaskId, SafeOperationErrorMessage(E)]), True);
        FView.SetStatus(Format('Falha ao atualizar a tarefa #%d.',
          [LAction.TaskId]));
        FView.SetBusy(False);
      end;
    end;
  end;
end;

end.
