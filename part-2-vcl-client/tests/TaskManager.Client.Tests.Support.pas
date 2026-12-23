/// <summary>
///   Deterministic test doubles for client unit tests: queued async executor,
///   fake API, fake HTTP transport and fake MVP views. No network, timer or
///   VCL message loop is required.
/// </summary>
unit TaskManager.Client.Tests.Support;

interface

uses
  System.SysUtils,
  TaskManager.Client.Types,
  TaskManager.Client.Ports,
  TaskManager.Client.Views,
  TaskManager.Client.StatisticsDisplay,
  TaskManager.Client.HttpTransport;

type
  /// <summary>
  ///   Non-owning IInterface implementation for test doubles whose lifetime is
  ///   managed explicitly by the fixture. This avoids refcount-driven auto-free
  ///   racing with the fixture's Free calls while still allowing interface use.
  /// </summary>
  TTestInterfacedObject = class(TObject, IInterface)
  protected
    function QueryInterface(const IID: TGUID; out Obj): HResult; stdcall;
    function _AddRef: Integer; stdcall;
    function _Release: Integer; stdcall;
  end;

  TQueuedOperation = record
    Work: TAsyncProc;
    Completion: TAsyncProc;
  end;

  TFakeAsyncExecutor = class(TTestInterfacedObject, IAsyncExecutor)
  private
    FOperations: TArray<TQueuedOperation>;
  public
    RaiseOnRun: Boolean;
    procedure Run(const AWork, AOnComplete: TAsyncProc);
    function PendingCount: Integer;
    procedure ExecuteNext;
    procedure ExecuteAll;
    procedure ExecuteWorkAt(const AIndex: Integer);
    procedure ExecuteCompletionAt(const AIndex: Integer);
  end;

  TFakeErrorKind = (fekNone, fekTransport, fekGeneric, fekValidation,
    fekProtocol, fekNotFound, fekUnexpected);

  TFakeErrorConfig = record
    Kind: TFakeErrorKind;
    MessageText: string;
    Issues: TValidationIssues;
  end;

  TFakeTaskApi = class(TTestInterfacedObject, ITaskApi)
  public
    ListResult: TTaskItems;
    CreateResult: TTaskItem;
    ChangeStatusResult: TTaskItem;
    ListError: TFakeErrorConfig;
    CreateError: TFakeErrorConfig;
    ChangeStatusError: TFakeErrorConfig;
    DeleteError: TFakeErrorConfig;
    StatisticsError: TFakeErrorConfig;
    StatisticsResult: TTaskStatistics;
    ListCallCount: Integer;
    CreateCallCount: Integer;
    ChangeStatusCallCount: Integer;
    DeleteCallCount: Integer;
    GetStatisticsCallCount: Integer;
    LastTitle: string;
    LastPriority: Integer;
    LastChangedId: Integer;
    LastChangedStatus: TClientTaskStatus;
    LastDeletedId: Integer;
    constructor Create;
    function ListTasks: TTaskItems;
    function CreateTask(const ATitle: string;
      const APriority: Integer): TTaskItem;
    function ChangeTaskStatus(const AId: Integer;
      const AStatus: TClientTaskStatus): TTaskItem;
    procedure DeleteTask(const AId: Integer);
    function GetStatistics: TTaskStatistics;
  end;

  TFakeHttpTransport = class(TTestInterfacedObject, IHttpTransport)
  public
    StatusCode: Integer;
    ResponseBody: string;
    ErrorKind: TFakeErrorKind;
    ErrorMessage: string;
    CallCount: Integer;
    LastMethod: string;
    LastPath: string;
    LastBody: string;
    constructor Create;
    function Send(const AMethod, APath,
      AJsonBody: string): THttpTransportResponse;
  end;

  TFakeTaskListView = class(TTaskListView)
  private
    FCalls: string;
  public
    SelectedId: Integer;
    SelectTaskCount: Integer;
    LastSelectTaskId: Integer;
    ShowLoadingCount: Integer;
    ShowTasksCount: Integer;
    ShowEmptyCount: Integer;
    ShowLoadErrorCount: Integer;
    SetBusyCount: Integer;
    BusyTrueCount: Integer;
    BusyFalseCount: Integer;
    SetStatusCount: Integer;
    ActionErrorCount: Integer;
    ClearActionErrorCount: Integer;
    ConfirmDeletionCount: Integer;
    LastConfirmTaskId: Integer;
    LastConfirmTitle: string;
    DeletionConfirmed: Boolean;
    ActionErrorVisible: Boolean;
    ActionErrorCanRetry: Boolean;
    ActionErrorTitle: string;
    ActionErrorMessage: string;
    LastTasks: TTaskItems;
    LastErrorTitle: string;
    LastErrorMessage: string;
    LastStatus: string;
    LastBusy: Boolean;
    constructor Create;
    procedure ResetCalls;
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
    function CallLog: string;
    function TotalCalls: Integer;
  end;

  TFakeTaskEntryView = class(TTaskEntryView)
  private
    FCalls: string;
  public
    Saving: Boolean;
    SavingCalls: Integer;
    ClearErrorsCount: Integer;
    FieldErrorCalls: Integer;
    GeneralErrorCalls: Integer;
    FocusCalls: Integer;
    LastTitleError: string;
    LastPriorityError: string;
    LastGeneralError: string;
    LastFocus: TTaskEntryFocus;
    ClosedSuccessCount: Integer;
    ClosedCancelCount: Integer;
    procedure SetSaving(const ASaving: Boolean); override;
    procedure ClearErrors; override;
    procedure ShowFieldErrors(const ATitleError,
      APriorityError: string); override;
    procedure ShowGeneralError(const AMessage: string); override;
    procedure FocusField(const AField: TTaskEntryFocus); override;
    procedure CloseWithSuccess; override;
    procedure CloseWithCancel; override;
    function CallLog: string;
    function TotalCalls: Integer;
  end;

  TFakeTaskStatisticsView = class(TTaskStatisticsView)
  private
    FCalls: string;
  public
    ShowLoadingCount: Integer;
    ShowStatisticsCount: Integer;
    ShowErrorCount: Integer;
    SetBusyCount: Integer;
    BusyTrueCount: Integer;
    BusyFalseCount: Integer;
    CloseViewCount: Integer;
    LastDisplay: TStatisticsDisplay;
    LastErrorMessage: string;
    LastBusy: Boolean;
    procedure ShowLoading; override;
    procedure ShowStatistics(const ADisplay: TStatisticsDisplay); override;
    procedure ShowError(const AMessage: string); override;
    procedure SetBusy(const ABusy: Boolean); override;
    procedure CloseView; override;
    function CallLog: string;
    function TotalCalls: Integer;
  end;

  TErrorCapture = record
    Raised: Boolean;
    ClassName: string;
    MessageText: string;
    ErrorCode: string;
    HttpStatus: Integer;
    Issues: TValidationIssues;
  end;

function MakeTask(const AId: Integer; const ATitle: string;
  const APriority: Integer;
  const AStatus: TClientTaskStatus = ctsPending;
  const AHasCompletedAt: Boolean = False;
  const ACompletedAtUtc: TDateTime = 0): TTaskItem;

function MakeStatistics(const ATotalTasks: Integer;
  const AHasAveragePendingPriority: Boolean;
  const AAveragePendingPriority: Double;
  const ARecentlyCompletedLast7Days: Integer): TTaskStatistics;

function NoFakeError: TFakeErrorConfig;
function FakeTransportError(const AMessage: string): TFakeErrorConfig;
function FakeGenericError(const AMessage: string): TFakeErrorConfig;
function FakeValidationError(const AMessage: string;
  const AIssues: TValidationIssues): TFakeErrorConfig;
function FakeProtocolError(const AMessage: string): TFakeErrorConfig;
function FakeNotFoundError(const AMessage: string): TFakeErrorConfig;
function FakeUnexpectedError(const AMessage: string): TFakeErrorConfig;
function MakeIssues(const AField, AMessage: string): TValidationIssues;

function CaptureError(const AAction: TProc): TErrorCapture;

implementation

uses
  Winapi.Windows;

{ TTestInterfacedObject }

function TTestInterfacedObject.QueryInterface(const IID: TGUID;
  out Obj): HResult;
begin
  if GetInterface(IID, Obj) then
    Result := S_OK
  else
    Result := E_NOINTERFACE;
end;

function TTestInterfacedObject._AddRef: Integer;
begin
  Result := -1;
end;

function TTestInterfacedObject._Release: Integer;
begin
  Result := -1;
end;

procedure RaiseConfiguredError(const AConfig: TFakeErrorConfig);
begin
  case AConfig.Kind of
    fekNone:
      Exit;
    fekTransport:
      raise ETaskApiTransportException.Create(AConfig.MessageText);
    fekGeneric:
      raise ETaskApiException.Create(AConfig.MessageText, 'TEST_ERROR', 500);
    fekValidation:
      raise ETaskApiValidationException.Create(AConfig.MessageText,
        AConfig.Issues);
    fekProtocol:
      raise ETaskApiProtocolException.Create(AConfig.MessageText,
        'PROTOCOL_ERROR', 200);
    fekNotFound:
      raise ETaskApiException.Create(AConfig.MessageText, 'NOT_FOUND', 404);
    fekUnexpected:
      raise Exception.Create(AConfig.MessageText);
  end;
end;

{ TFakeAsyncExecutor }

procedure TFakeAsyncExecutor.Run(const AWork, AOnComplete: TAsyncProc);
var
  LCount: Integer;
begin
  if RaiseOnRun then
    raise Exception.Create('Simulated executor scheduling failure.');
  LCount := Length(FOperations);
  SetLength(FOperations, LCount + 1);
  FOperations[LCount].Work := AWork;
  FOperations[LCount].Completion := AOnComplete;
end;

function TFakeAsyncExecutor.PendingCount: Integer;
begin
  Result := Length(FOperations);
end;

procedure TFakeAsyncExecutor.ExecuteNext;
var
  LOperation: TQueuedOperation;
begin
  if Length(FOperations) = 0 then
    raise Exception.Create('No queued async operation.');
  LOperation := FOperations[0];
  FOperations := Copy(FOperations, 1, Length(FOperations) - 1);
  LOperation.Work();
  LOperation.Completion();
end;

procedure TFakeAsyncExecutor.ExecuteAll;
begin
  while Length(FOperations) > 0 do
    ExecuteNext;
end;

procedure TFakeAsyncExecutor.ExecuteWorkAt(const AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= Length(FOperations)) then
    raise Exception.Create('No queued async operation at index.');
  FOperations[AIndex].Work();
end;

procedure TFakeAsyncExecutor.ExecuteCompletionAt(const AIndex: Integer);
var
  LOperation: TQueuedOperation;
begin
  if (AIndex < 0) or (AIndex >= Length(FOperations)) then
    raise Exception.Create('No queued async operation at index.');
  LOperation := FOperations[AIndex];
  Delete(FOperations, AIndex, 1);
  LOperation.Completion();
end;

{ TFakeTaskApi }

constructor TFakeTaskApi.Create;
begin
  inherited Create;
  ListError := NoFakeError;
  CreateError := NoFakeError;
  ChangeStatusError := NoFakeError;
  DeleteError := NoFakeError;
  StatisticsError := NoFakeError;
  ListCallCount := 0;
  CreateCallCount := 0;
  ChangeStatusCallCount := 0;
  DeleteCallCount := 0;
  GetStatisticsCallCount := 0;
  CreateResult := MakeTask(1, '', 0);
  ChangeStatusResult := MakeTask(1, '', 0);
  StatisticsResult := MakeStatistics(0, False, 0, 0);
end;

function TFakeTaskApi.ListTasks: TTaskItems;
begin
  Inc(ListCallCount);
  RaiseConfiguredError(ListError);
  Result := ListResult;
end;

function TFakeTaskApi.CreateTask(const ATitle: string;
  const APriority: Integer): TTaskItem;
begin
  Inc(CreateCallCount);
  LastTitle := ATitle;
  LastPriority := APriority;
  RaiseConfiguredError(CreateError);
  Result := CreateResult;
end;

function TFakeTaskApi.ChangeTaskStatus(const AId: Integer;
  const AStatus: TClientTaskStatus): TTaskItem;
begin
  Inc(ChangeStatusCallCount);
  LastChangedId := AId;
  LastChangedStatus := AStatus;
  RaiseConfiguredError(ChangeStatusError);
  Result := ChangeStatusResult;
end;

procedure TFakeTaskApi.DeleteTask(const AId: Integer);
begin
  Inc(DeleteCallCount);
  LastDeletedId := AId;
  RaiseConfiguredError(DeleteError);
end;

function TFakeTaskApi.GetStatistics: TTaskStatistics;
begin
  Inc(GetStatisticsCallCount);
  RaiseConfiguredError(StatisticsError);
  Result := StatisticsResult;
end;

{ TFakeHttpTransport }

constructor TFakeHttpTransport.Create;
begin
  inherited Create;
  StatusCode := 200;
  ResponseBody := '';
  ErrorKind := fekNone;
  ErrorMessage := '';
  CallCount := 0;
end;

function TFakeHttpTransport.Send(const AMethod, APath,
  AJsonBody: string): THttpTransportResponse;
begin
  Inc(CallCount);
  LastMethod := AMethod;
  LastPath := APath;
  LastBody := AJsonBody;
  if ErrorKind = fekTransport then
    raise ETaskApiTransportException.Create(ErrorMessage);
  if ErrorKind = fekUnexpected then
    raise Exception.Create(ErrorMessage);
  Result.StatusCode := StatusCode;
  Result.Body := ResponseBody;
end;

{ TFakeTaskListView }

constructor TFakeTaskListView.Create;
begin
  inherited Create;
  SelectedId := 0;
  DeletionConfirmed := True;
end;

procedure TFakeTaskListView.ResetCalls;
begin
  FCalls := '';
  SelectTaskCount := 0;
  LastSelectTaskId := 0;
  ShowLoadingCount := 0;
  ShowTasksCount := 0;
  ShowEmptyCount := 0;
  ShowLoadErrorCount := 0;
  SetBusyCount := 0;
  BusyTrueCount := 0;
  BusyFalseCount := 0;
  SetStatusCount := 0;
  ActionErrorCount := 0;
  ClearActionErrorCount := 0;
  ConfirmDeletionCount := 0;
  ActionErrorVisible := False;
  ActionErrorCanRetry := False;
  ActionErrorTitle := '';
  ActionErrorMessage := '';
end;

procedure TFakeTaskListView.ShowLoading;
begin
  FCalls := FCalls + 'ShowLoading;';
  Inc(ShowLoadingCount);
end;

procedure TFakeTaskListView.ShowTasks(const ATasks: TTaskItems);
begin
  FCalls := FCalls + 'ShowTasks;';
  Inc(ShowTasksCount);
  LastTasks := ATasks;
end;

procedure TFakeTaskListView.ShowEmpty;
begin
  FCalls := FCalls + 'ShowEmpty;';
  Inc(ShowEmptyCount);
  LastTasks := nil;
end;

procedure TFakeTaskListView.ShowLoadError(const ATitle, AMessage: string);
begin
  FCalls := FCalls + 'ShowLoadError;';
  Inc(ShowLoadErrorCount);
  LastErrorTitle := ATitle;
  LastErrorMessage := AMessage;
end;

procedure TFakeTaskListView.SetStatus(const AText: string);
begin
  FCalls := FCalls + 'SetStatus;';
  Inc(SetStatusCount);
  LastStatus := AText;
end;

procedure TFakeTaskListView.SetBusy(const ABusy: Boolean);
begin
  FCalls := FCalls + 'SetBusy;';
  Inc(SetBusyCount);
  if ABusy then
    Inc(BusyTrueCount)
  else
    Inc(BusyFalseCount);
  LastBusy := ABusy;
end;

function TFakeTaskListView.SelectedTaskId: Integer;
begin
  Result := SelectedId;
end;

procedure TFakeTaskListView.SelectTask(const ATaskId: Integer);
var
  I: Integer;
begin
  FCalls := FCalls + 'SelectTask;';
  Inc(SelectTaskCount);
  LastSelectTaskId := ATaskId;
  SelectedId := 0;
  for I := 0 to High(LastTasks) do
    if LastTasks[I].Id = ATaskId then
    begin
      SelectedId := ATaskId;
      Break;
    end;
end;

procedure TFakeTaskListView.ShowActionError(const ATitle, AMessage: string;
  const ACanRetry: Boolean);
begin
  FCalls := FCalls + 'ShowActionError;';
  Inc(ActionErrorCount);
  ActionErrorVisible := True;
  ActionErrorTitle := ATitle;
  ActionErrorMessage := AMessage;
  ActionErrorCanRetry := ACanRetry;
end;

procedure TFakeTaskListView.ClearActionError;
begin
  FCalls := FCalls + 'ClearActionError;';
  Inc(ClearActionErrorCount);
  ActionErrorVisible := False;
  ActionErrorTitle := '';
  ActionErrorMessage := '';
  ActionErrorCanRetry := False;
end;

function TFakeTaskListView.ConfirmTaskDeletion(const ATaskId: Integer;
  const ATitle: string): Boolean;
begin
  FCalls := FCalls + 'ConfirmTaskDeletion;';
  Inc(ConfirmDeletionCount);
  LastConfirmTaskId := ATaskId;
  LastConfirmTitle := ATitle;
  Result := DeletionConfirmed;
end;

function TFakeTaskListView.CallLog: string;
begin
  Result := FCalls;
end;

function TFakeTaskListView.TotalCalls: Integer;
begin
  Result := ShowLoadingCount + ShowTasksCount + ShowEmptyCount +
    ShowLoadErrorCount + SetBusyCount + SetStatusCount + SelectTaskCount +
    ActionErrorCount + ClearActionErrorCount + ConfirmDeletionCount;
end;

{ TFakeTaskEntryView }

procedure TFakeTaskEntryView.SetSaving(const ASaving: Boolean);
begin
  FCalls := FCalls + 'SetSaving;';
  Saving := ASaving;
  Inc(SavingCalls);
end;

procedure TFakeTaskEntryView.ClearErrors;
begin
  FCalls := FCalls + 'ClearErrors;';
  Inc(ClearErrorsCount);
end;

procedure TFakeTaskEntryView.ShowFieldErrors(const ATitleError,
  APriorityError: string);
begin
  FCalls := FCalls + 'ShowFieldErrors;';
  Inc(FieldErrorCalls);
  LastTitleError := ATitleError;
  LastPriorityError := APriorityError;
end;

procedure TFakeTaskEntryView.ShowGeneralError(const AMessage: string);
begin
  FCalls := FCalls + 'ShowGeneralError;';
  Inc(GeneralErrorCalls);
  LastGeneralError := AMessage;
end;

procedure TFakeTaskEntryView.FocusField(const AField: TTaskEntryFocus);
begin
  FCalls := FCalls + 'FocusField;';
  Inc(FocusCalls);
  LastFocus := AField;
end;

procedure TFakeTaskEntryView.CloseWithSuccess;
begin
  FCalls := FCalls + 'CloseWithSuccess;';
  Inc(ClosedSuccessCount);
end;

procedure TFakeTaskEntryView.CloseWithCancel;
begin
  FCalls := FCalls + 'CloseWithCancel;';
  Inc(ClosedCancelCount);
end;

function TFakeTaskEntryView.CallLog: string;
begin
  Result := FCalls;
end;

function TFakeTaskEntryView.TotalCalls: Integer;
begin
  Result := SavingCalls + ClearErrorsCount + FieldErrorCalls +
    GeneralErrorCalls + FocusCalls + ClosedSuccessCount + ClosedCancelCount;
end;

{ TFakeTaskStatisticsView }

procedure TFakeTaskStatisticsView.ShowLoading;
begin
  FCalls := FCalls + 'ShowLoading;';
  Inc(ShowLoadingCount);
end;

procedure TFakeTaskStatisticsView.ShowStatistics(
  const ADisplay: TStatisticsDisplay);
begin
  FCalls := FCalls + 'ShowStatistics;';
  Inc(ShowStatisticsCount);
  LastDisplay := ADisplay;
end;

procedure TFakeTaskStatisticsView.ShowError(const AMessage: string);
begin
  FCalls := FCalls + 'ShowError;';
  Inc(ShowErrorCount);
  LastErrorMessage := AMessage;
end;

procedure TFakeTaskStatisticsView.SetBusy(const ABusy: Boolean);
begin
  FCalls := FCalls + 'SetBusy;';
  Inc(SetBusyCount);
  if ABusy then
    Inc(BusyTrueCount)
  else
    Inc(BusyFalseCount);
  LastBusy := ABusy;
end;

procedure TFakeTaskStatisticsView.CloseView;
begin
  FCalls := FCalls + 'CloseView;';
  Inc(CloseViewCount);
end;

function TFakeTaskStatisticsView.CallLog: string;
begin
  Result := FCalls;
end;

function TFakeTaskStatisticsView.TotalCalls: Integer;
begin
  Result := ShowLoadingCount + ShowStatisticsCount + ShowErrorCount +
    SetBusyCount + CloseViewCount;
end;

{ helpers }

function MakeStatistics(const ATotalTasks: Integer;
  const AHasAveragePendingPriority: Boolean;
  const AAveragePendingPriority: Double;
  const ARecentlyCompletedLast7Days: Integer): TTaskStatistics;
begin
  Result.TotalTasks := ATotalTasks;
  Result.HasAveragePendingPriority := AHasAveragePendingPriority;
  if AHasAveragePendingPriority then
    Result.AveragePendingPriority := AAveragePendingPriority
  else
    Result.AveragePendingPriority := 0;
  Result.RecentlyCompletedLast7Days := ARecentlyCompletedLast7Days;
end;

function MakeTask(const AId: Integer; const ATitle: string;
  const APriority: Integer; const AStatus: TClientTaskStatus;
  const AHasCompletedAt: Boolean; const ACompletedAtUtc: TDateTime): TTaskItem;
begin
  Result.Id := AId;
  Result.Title := ATitle;
  Result.Priority := APriority;
  Result.Status := AStatus;
  Result.HasCompletedAt := AHasCompletedAt;
  if AHasCompletedAt then
    Result.CompletedAtUtc := ACompletedAtUtc
  else
    Result.CompletedAtUtc := 0;
end;

function NoFakeError: TFakeErrorConfig;
begin
  Result.Kind := fekNone;
  Result.MessageText := '';
  Result.Issues := nil;
end;

function FakeTransportError(const AMessage: string): TFakeErrorConfig;
begin
  Result := NoFakeError;
  Result.Kind := fekTransport;
  Result.MessageText := AMessage;
end;

function FakeGenericError(const AMessage: string): TFakeErrorConfig;
begin
  Result := NoFakeError;
  Result.Kind := fekGeneric;
  Result.MessageText := AMessage;
end;

function FakeValidationError(const AMessage: string;
  const AIssues: TValidationIssues): TFakeErrorConfig;
begin
  Result := NoFakeError;
  Result.Kind := fekValidation;
  Result.MessageText := AMessage;
  Result.Issues := AIssues;
end;

function FakeProtocolError(const AMessage: string): TFakeErrorConfig;
begin
  Result := NoFakeError;
  Result.Kind := fekProtocol;
  Result.MessageText := AMessage;
end;

function FakeNotFoundError(const AMessage: string): TFakeErrorConfig;
begin
  Result := NoFakeError;
  Result.Kind := fekNotFound;
  Result.MessageText := AMessage;
end;

function FakeUnexpectedError(const AMessage: string): TFakeErrorConfig;
begin
  Result := NoFakeError;
  Result.Kind := fekUnexpected;
  Result.MessageText := AMessage;
end;

function MakeIssues(const AField, AMessage: string): TValidationIssues;
begin
  Result := nil;
  AppendValidationIssue(Result, AField, AMessage);
end;

function CaptureError(const AAction: TProc): TErrorCapture;
begin
  Result.Raised := False;
  Result.ClassName := '';
  Result.MessageText := '';
  Result.ErrorCode := '';
  Result.HttpStatus := 0;
  Result.Issues := nil;
  try
    AAction();
  except
    on E: ETaskApiException do
    begin
      Result.Raised := True;
      Result.ClassName := E.ClassName;
      Result.MessageText := E.Message;
      Result.ErrorCode := E.ErrorCode;
      Result.HttpStatus := E.HttpStatus;
      if E is ETaskApiValidationException then
        Result.Issues := ETaskApiValidationException(E).Issues;
    end;
    on E: Exception do
    begin
      Result.Raised := True;
      Result.ClassName := E.ClassName;
      Result.MessageText := E.Message;
    end;
  end;
end;

end.
