/// <summary>
///   Presenter for task entry (F02, J01). Validates input locally, submits it
///   asynchronously, preserves the operator's values on any failure (the view
///   is never asked to clear edits) and only reports success when the service
///   confirms creation. The view closes with success only after confirmation.
/// </summary>
unit TaskManager.Client.TaskEntryPresenter;

interface

uses
  System.SysUtils,
  TaskManager.Client.Types,
  TaskManager.Client.Ports,
  TaskManager.Client.Views;

type
  TTaskEntryPresenter = class
  private
    FView: TTaskEntryView;
    FTaskApi: ITaskApi;
    FExecutor: IAsyncExecutor;
    FToken: ILifetimeToken;
    FBusy: Boolean;
    FSaved: Boolean;
    FCreatedTask: TTaskItem;
    FOperationSeed: Integer;
    procedure StartSave(const ATitle: string; const APriority: Integer);
    procedure ApplySaveFailure(const AMessage: string);
  public
    /// <summary>
    ///     AView is borrowed and must outlive the presenter until Deactivate is
    ///     called; the form stops callbacks before freeing the view adapter.
    /// </summary>
    constructor Create(const AView: TTaskEntryView; const ATaskApi: ITaskApi;
      const AExecutor: IAsyncExecutor);
    destructor Destroy; override;
    procedure Initialize;
    procedure Save(const ATitle, APriorityText: string);
    procedure Cancel;
    procedure Deactivate;
    property IsBusy: Boolean read FBusy;
    property Saved: Boolean read FSaved;
    property CreatedTask: TTaskItem read FCreatedTask;
  end;

implementation

uses
  TaskManager.Client.Validation,
  TaskManager.Client.ErrorMessages;

constructor TTaskEntryPresenter.Create(const AView: TTaskEntryView;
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
  FBusy := False;
  FSaved := False;
  FCreatedTask.Id := 0;
  FCreatedTask.Title := '';
  FCreatedTask.Priority := 0;
  FCreatedTask.Status := ctsPending;
  FCreatedTask.CompletedAtUtc := 0;
  FCreatedTask.HasCompletedAt := False;
  FOperationSeed := 0;
end;

destructor TTaskEntryPresenter.Destroy;
begin
  Deactivate;
  inherited Destroy;
end;

procedure TTaskEntryPresenter.Deactivate;
begin
  if FToken <> nil then
    FToken.Invalidate;
  FView := nil;
  Inc(FOperationSeed);
  FBusy := False;
end;

procedure TTaskEntryPresenter.Initialize;
begin
  if FView = nil then
    Exit;
  FSaved := False;
  FView.ClearErrors;
  FView.FocusField(tefTitle);
end;

procedure TTaskEntryPresenter.Save(const ATitle, APriorityText: string);
var
  LValidation: TTaskInputValidation;
begin
  if (FView = nil) or FBusy then
    Exit;

  LValidation := ValidateTaskInput(ATitle, APriorityText);
  if not LValidation.IsValid then
  begin
    FView.ClearErrors;
    FView.ShowFieldErrors(LValidation.TitleError,
      LValidation.PriorityError);
    if LValidation.TitleError <> '' then
      FView.FocusField(tefTitle)
    else
      FView.FocusField(tefPriority);
    Exit;
  end;

  FView.ClearErrors;
  StartSave(ATitle, LValidation.Priority);
end;

procedure TTaskEntryPresenter.StartSave(const ATitle: string;
  const APriority: Integer);
var
  LOperationId: Integer;
  LToken: ILifetimeToken;
  LTaskApi: ITaskApi;
  LTitle: string;
  LPriority: Integer;
  LSuccess: Boolean;
  LCreated: TTaskItem;
  LErrorMessage: string;
  LIsValidationError: Boolean;
  LValidationMessage: string;
  LValidationIssues: TValidationIssues;
begin
  FBusy := True;
  Inc(FOperationSeed);
  LOperationId := FOperationSeed;
  LToken := FToken;
  LTaskApi := FTaskApi;
  LTitle := ATitle;
  LPriority := APriority;
  FView.SetSaving(True);

  try
    FExecutor.Run(
      procedure
      begin
        LSuccess := False;
        LIsValidationError := False;
        LErrorMessage := '';
        LValidationMessage := '';
        LValidationIssues := nil;
        LCreated.Id := 0;
        LCreated.Title := '';
        LCreated.Priority := 0;
        LCreated.Status := ctsPending;
        LCreated.CompletedAtUtc := 0;
        LCreated.HasCompletedAt := False;
        try
          LCreated := LTaskApi.CreateTask(LTitle, LPriority);
          LSuccess := True;
        except
          on E: ETaskApiValidationException do
          begin
            LIsValidationError := True;
            LValidationMessage := E.Message;
            LValidationIssues := E.Issues;
          end;
          on E: Exception do
            LErrorMessage := SafeOperationErrorMessage(E);
        end;
      end,
      procedure
      var
        LTitleError, LPriorityError, LOtherMessage: string;
        LIssue: TValidationIssue;
        LIndex: Integer;
      begin
        if (not LToken.IsAlive) or (LOperationId <> FOperationSeed) or
          (FView = nil) then
          Exit;

        FBusy := False;
        if LSuccess then
        begin
          FSaved := True;
          FCreatedTask := LCreated;
          FView.SetSaving(False);
          FView.CloseWithSuccess;
          Exit;
        end;

        if not LIsValidationError then
        begin
          ApplySaveFailure(LErrorMessage);
          Exit;
        end;

        FView.SetSaving(False);
        LTitleError := '';
        LPriorityError := '';
        LOtherMessage := '';
        for LIndex := 0 to High(LValidationIssues) do
        begin
          LIssue := LValidationIssues[LIndex];
          if SameText(LIssue.FieldName, 'title') then
          begin
            if LTitleError = '' then
              LTitleError := LIssue.Message;
          end
          else if SameText(LIssue.FieldName, 'priority') then
          begin
            if LPriorityError = '' then
              LPriorityError := LIssue.Message;
          end
          else
          begin
            if LOtherMessage <> '' then
              LOtherMessage := LOtherMessage + ' ';
            LOtherMessage := LOtherMessage + LIssue.FieldName + ': ' +
              LIssue.Message;
          end;
        end;
        FView.ShowFieldErrors(LTitleError, LPriorityError);
        if LOtherMessage <> '' then
          FView.ShowGeneralError(
            'O serviço rejeitou os dados informados. ' + LOtherMessage)
        else if (LTitleError = '') and (LPriorityError = '') then
        begin
          if LValidationMessage <> '' then
            FView.ShowGeneralError('O serviço rejeitou os dados informados. ' +
              LValidationMessage)
          else
            FView.ShowGeneralError('O serviço rejeitou os dados informados.');
        end
        else
          FView.ShowGeneralError('');

        if LTitleError <> '' then
          FView.FocusField(tefTitle)
        else if LPriorityError <> '' then
          FView.FocusField(tefPriority)
        else
          FView.FocusField(tefSave);
      end);
  except
    on E: Exception do
    begin
      if (LToken.IsAlive) and (LOperationId = FOperationSeed) and
        (FView <> nil) then
      begin
        FBusy := False;
        ApplySaveFailure(SafeOperationErrorMessage(E));
      end;
    end;
  end;
end;

procedure TTaskEntryPresenter.ApplySaveFailure(const AMessage: string);
begin
  if FView = nil then
    Exit;
  FView.SetSaving(False);
  FView.ShowFieldErrors('', '');
  FView.ShowGeneralError('Não foi possível salvar a tarefa. ' + AMessage);
  FView.FocusField(tefSave);
end;

procedure TTaskEntryPresenter.Cancel;
begin
  if (FView = nil) or FBusy then
    Exit;
  FView.CloseWithCancel;
end;

end.
