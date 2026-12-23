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
  Winapi.Windows,
  Winapi.Messages,
  Winapi.oleacc,
  System.SysUtils,
  System.Classes,
  System.Math,
  System.UITypes,
  System.Variants,
  Vcl.Forms,
  Vcl.Controls,
  Vcl.Graphics,
  Vcl.StdCtrls,
  Vcl.ComCtrls,
  Vcl.ExtCtrls,
  TaskManager.Client.Types,
  TaskManager.Client.Ports,
  TaskManager.Client.Tests.Support,
  TaskManager.Client.Ui.Controls,
  TaskManager.Client.MainForm,
  TaskManager.Client.TaskEntryForm,
  TaskManager.Client.TaskStatisticsForm,
  TaskManager.Client.ConfirmForm;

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

  TClickProbe = class
  public
    Count: Integer;
    procedure OnClick(Sender: TObject);
  end;

  TConfirmDriver = class
  public
    Confirm: Boolean;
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

procedure TClickProbe.OnClick(Sender: TObject);
begin
  Inc(Count);
end;

procedure TConfirmDriver.OnTimer(Sender: TObject);
begin
  TTimer(Sender).Enabled := False;
  if Screen.ActiveForm is TTaskConfirmForm then
  begin
    if Confirm then
      TTaskConfirmForm(Screen.ActiveForm).btnConfirm.Click
    else
      TTaskConfirmForm(Screen.ActiveForm).btnCancel.Click;
  end;
end;

function ColorLuminance(const AColor: TColor): Double;
var
  LRGB: LongInt;
  R, G, B: Byte;

  function Channel(C: Byte): Double;
  begin
    if C <= 10 then
      Result := C / 3294.0
    else
      Result := Power((C / 255.0 + 0.055) / 1.055, 2.4);
  end;

begin
  LRGB := ColorToRGB(AColor);
  R := LRGB and $FF;
  G := (LRGB shr 8) and $FF;
  B := (LRGB shr 16) and $FF;
  Result := 0.2126 * Channel(R) + 0.7152 * Channel(G) + 0.0722 * Channel(B);
end;

function ContrastRatio(const AForeground, ABackground: TColor): Double;
var
  L1, L2: Double;
begin
  L1 := ColorLuminance(AForeground);
  L2 := ColorLuminance(ABackground);
  if L1 < L2 then
  begin
    L1 := L1 + L2;
    L2 := L1 - L2;
    L1 := L1 - L2;
  end;
  Result := (L1 + 0.05) / (L2 + 0.05);
end;

function GetAccessible(AControl: TWinControl): IAccessible;
begin
  Result := nil;
  if AccessibleObjectFromWindow(AControl.Handle, OBJID_CLIENT,
    IID_IAccessible, Result) <> S_OK then
    raise Exception.Create('AccessibleObjectFromWindow failed for ' +
      AControl.ClassName);
end;

function AccessibleNameOf(const AAccessible: IAccessible): string;
var
  LName: WideString;
  LChild: OleVariant;
begin
  LChild := CHILDID_SELF;
  if AAccessible.Get_accName(LChild, LName) <> S_OK then
    Result := ''
  else
    Result := LName;
end;

function AccessibleRoleOf(const AAccessible: IAccessible): Integer;
var
  LRole: OleVariant;
  LChild: OleVariant;
begin
  LChild := CHILDID_SELF;
  if AAccessible.Get_accRole(LChild, LRole) <> S_OK then
    Result := 0
  else
    Result := Integer(LRole);
end;

function AccessibleStateOf(const AAccessible: IAccessible): Integer;
var
  LState: OleVariant;
  LChild: OleVariant;
begin
  LChild := CHILDID_SELF;
  if AAccessible.Get_accState(LChild, LState) <> S_OK then
    Result := 0
  else
    Result := Integer(LState);
end;

procedure CheckAccessibleText(AControl: TWinControl; const AExpected,
  AContext: string);
var
  LAccessible: IAccessible;
begin
  LAccessible := GetAccessible(AControl);
  Check(AccessibleRoleOf(LAccessible) = ROLE_SYSTEM_STATICTEXT,
    AContext + ': static text role');
  Check(AccessibleStateOf(LAccessible) and STATE_SYSTEM_FOCUSABLE = 0,
    AContext + ': static text is not focusable');
  Check(AccessibleNameOf(LAccessible) = AExpected,
    AContext + ': accessible name matches Caption');
end;

procedure CheckNativeButtonsAccessible(AOwner: TComponent;
  const AContext: string);
var
  I: Integer;
  LComponent: TComponent;
  LButton: TButton;
  LAccessible: IAccessible;
begin
  for I := 0 to AOwner.ComponentCount - 1 do
  begin
    LComponent := AOwner.Components[I];
    if (LComponent is TButton) and TButton(LComponent).Visible then
    begin
      LButton := TButton(LComponent);
      if not LButton.HandleAllocated then
        LButton.HandleNeeded;
      LAccessible := GetAccessible(LButton);
      Check(AccessibleRoleOf(LAccessible) = ROLE_SYSTEM_PUSHBUTTON,
        AContext + ' ' + LButton.Name + ': push button role');
      Check(AccessibleNameOf(LAccessible) <> '',
        AContext + '.' + LButton.Name + ': non-empty accessible name');
    end;
  end;
end;

procedure RunButtonAccessibilityAndKeyboardScenario;
var
  LHost: TForm;
  LButton: TFlatButton;
  LAccessible: IAccessible;
  LProbe: TClickProbe;
  LChild: OleVariant;
  LDefaultAction: WideString;
  LState: Integer;
  LFills: array[0..7] of TColor;
  I: Integer;
begin
  LHost := TForm.Create(nil);
  LProbe := TClickProbe.Create;
  try
    LHost.ClientWidth := 320;
    LHost.ClientHeight := 160;
    LHost.Show;
    LButton := TFlatButton.Create(LHost);
    LButton.Parent := LHost;
    LButton.SetBounds(24, 24, 180, 38);
    LButton.Caption := 'Ação acessível';
    LButton.ButtonStyle := fbsPrimary;
    LButton.OnClick := LProbe.OnClick;
    Application.ProcessMessages;

    Check(LButton.HandleAllocated, 'flat button has a window handle');
    LAccessible := GetAccessible(LButton);
    Check(AccessibleNameOf(LAccessible) = 'Ação acessível',
      'flat button exposes accessible name');
    Check(AccessibleRoleOf(LAccessible) = ROLE_SYSTEM_PUSHBUTTON,
      'flat button exposes push button role');
    LChild := CHILDID_SELF;
    Check(LAccessible.Get_accDefaultAction(LChild, LDefaultAction) = S_OK,
      'flat button exposes default action');
    Check(LDefaultAction <> '', 'flat button default action is non-empty');
    LState := AccessibleStateOf(LAccessible);
    Check((LState and STATE_SYSTEM_FOCUSABLE) <> 0,
      'flat button is accessible focusable');
    Check((LState and STATE_SYSTEM_UNAVAILABLE) = 0,
      'enabled flat button is not unavailable');

    LButton.SetFocus;
    Application.ProcessMessages;
    Check(LButton.Focused, 'flat button receives keyboard focus');
    LState := AccessibleStateOf(LAccessible);
    Check((LState and STATE_SYSTEM_FOCUSED) <> 0,
      'accessible state follows keyboard focus');
    Check(LAccessible.Get_accFocus(LChild) = S_OK,
      'accessible focus reports the focused button');

    LProbe.Count := 0;
    LButton.Perform(WM_KEYDOWN, VK_SPACE, 0);
    Check(LProbe.Count = 1, 'Space activates the flat button');
    LButton.Perform(WM_KEYDOWN, VK_RETURN, 0);
    Check(LProbe.Count = 2, 'Enter activates the flat button');

    LButton.Enabled := False;
    Application.ProcessMessages;
    LState := AccessibleStateOf(LAccessible);
    Check((LState and STATE_SYSTEM_UNAVAILABLE) <> 0,
      'disabled flat button is exposed as unavailable');
    LButton.Perform(WM_KEYDOWN, VK_SPACE, 0);
    Check(LProbe.Count = 2, 'disabled flat button ignores keyboard activation');
    Check(LAccessible.accDoDefaultAction(LChild) <> S_OK,
      'disabled flat button rejects accessible default action');

    LButton.Enabled := True;
    Check(LAccessible.accDoDefaultAction(LChild) = S_OK,
      'accessible default action works on enabled button');
    Check(LProbe.Count = 3, 'accessible default action invokes click');
    LButton.Caption := 'Outro nome';
    Check(AccessibleNameOf(LAccessible) = 'Outro nome',
      'accessible name follows caption changes');
    LButton.AccessibleName := 'Nome explícito';
    Check(AccessibleNameOf(LAccessible) = 'Nome explícito',
      'explicit AccessibleName overrides caption');
    LButton.AccessibleName := '';
    LButton.Caption := '';
    LButton.Hint := 'Fechar (Esc)';
    Check(AccessibleNameOf(LAccessible) = 'Fechar (Esc)',
      'icon-only button falls back to Hint when caption is empty');

    LFills[0] := clWhite;
    LFills[1] := UI_COLOR_SOFT_SLATE;
    LFills[2] := UI_COLOR_PRIMARY_SOFT;
    LFills[3] := UI_COLOR_PRIMARY_SOFT_HOVER;
    LFills[4] := UI_COLOR_PRIMARY_SOFT_PRESSED;
    LFills[5] := UI_COLOR_RED_BG;
    LFills[6] := UI_COLOR_RED_BORDER;
    LFills[7] := UI_COLOR_TABLE_HEADER;
    for I := 0 to High(LFills) do
      Check(ContrastRatio(UiFocusRingColor(fbsSoft), LFills[I]) >= 3.0,
        'light button focus ring contrast >= 3:1');
    Check(ContrastRatio(UiFocusRingColor(fbsPrimary), UI_COLOR_PRIMARY) >= 3.0,
      'primary focus ring contrast >= 3:1 (normal)');
    Check(ContrastRatio(UiFocusRingColor(fbsPrimary),
      UI_COLOR_PRIMARY_HOVER) >= 3.0,
      'primary focus ring contrast >= 3:1 (hover)');
    Check(ContrastRatio(UiFocusRingColor(fbsPrimary),
      UI_COLOR_PRIMARY_PRESSED) >= 3.0,
      'primary focus ring contrast >= 3:1 (pressed)');
  finally
    LHost.Free;
    LProbe.Free;
  end;
end;

procedure RunEditAccessibilityScenario;
var
  LApi: TFakeTaskApi;
  LExecutor: TSyncExecutor;
  LForm: TTaskEntryForm;
  LAccessible: IAccessible;
  LChild: OleVariant;
  LValue: WideString;
begin
  LApi := TFakeTaskApi.Create;
  LExecutor := TSyncExecutor.Create;
  LForm := TTaskEntryForm.Create(nil);
  try
    LForm.Initialize(LApi, LExecutor);
    LForm.Show;
    Application.ProcessMessages;

    Check(LForm.edtTitle is TEdit, 'title field uses native TEdit');
    Check(LForm.edtPriority is TEdit, 'priority field uses native TEdit');
    Check(ContrastRatio(LForm.lblTitleHint.Font.Color, clWhite) >= 4.5,
      'title hint contrast >= 4.5:1');
    Check(ContrastRatio(LForm.lblPriorityHint.Font.Color, clWhite) >= 4.5,
      'priority hint contrast >= 4.5:1');

    LAccessible := GetAccessible(LForm.edtTitle);
    Check(AccessibleNameOf(LAccessible) = 'Título',
      'title edit exposes accessible name when empty');
    Check(AccessibleRoleOf(LAccessible) = ROLE_SYSTEM_TEXT,
      'title edit exposes text role');
    LChild := CHILDID_SELF;
    Check(LAccessible.Get_accValue(LChild, LValue) = S_OK,
      'title edit exposes value');
    Check(LValue = '', 'empty title value is exposed');
    LForm.edtTitle.Text := 'Texto teste';
    Check(LAccessible.Get_accValue(LChild, LValue) = S_OK,
      'title edit value query after typing');
    Check(LValue = 'Texto teste', 'title edit value follows text');
    Check(LAccessible.Set_accValue(LChild, 'Valor UIA') = S_OK,
      'title edit accepts accessible value');
    Check(LForm.edtTitle.Text = 'Valor UIA',
      'accessible value updates title edit');

    LAccessible := GetAccessible(LForm.edtPriority);
    Check(AccessibleNameOf(LAccessible) = 'Prioridade',
      'priority edit exposes accessible name when empty');
    Check(AccessibleRoleOf(LAccessible) = ROLE_SYSTEM_TEXT,
      'priority edit exposes text role');
  finally
    LForm.Free;
    LExecutor.Free;
    LApi.Free;
  end;
end;

procedure RunConcurrentStatsScenario;
var
  LApi: TFakeTaskApi;
  LExecutor: TFakeAsyncExecutor;
  LForm: TTaskListForm;
begin
  LApi := TFakeTaskApi.Create;
  LExecutor := TFakeAsyncExecutor.Create;
  LForm := TTaskListForm.Create(nil);
  try
    LApi.ListError := NoFakeError;
    LApi.StatisticsError := NoFakeError;
    LApi.ChangeStatusError := NoFakeError;
    SetLength(LApi.ListResult, 1);
    LApi.ListResult[0] := MakeTask(7, 'Mutacao', 5, ctsPending);
    LApi.StatisticsResult := MakeStatistics(99, True, 77, 55);

    LForm.Initialize(LApi, LExecutor,
      'http://127.0.0.1:18083/api/v1', False);
    LForm.Show;
    Application.ProcessMessages;
    Check(LExecutor.PendingCount = 2,
      'concurrent scenario queues list + statistics');

    // Queue order from StartRefresh is [statistics, list]. Complete the list
    // first so a mutation can start while the old statistics call is pending.
    LExecutor.ExecuteWorkAt(1);
    LExecutor.ExecuteCompletionAt(1);
    Application.ProcessMessages;
    Check(LForm.lvTasks.Items.Count = 1,
      'list loaded while old statistics request is still pending');
    Check(LExecutor.PendingCount = 1, 'old statistics request remains pending');

    // Old request reads the stale response and suspends before completion.
    LExecutor.ExecuteWorkAt(0);

    LApi.ChangeStatusResult := MakeTask(7, 'Mutacao', 5, ctsCompleted, True,
      EncodeDate(2026, 12, 22));
    Check(LForm.btnNewTask.Enabled, 'form not busy after deferred list load');
    Check(LForm.btnRefresh.Enabled, 'refresh enabled after deferred list load');
    LForm.SelectTaskRow(7);
    Check(LForm.GetSelectedTaskId = 7, 'selected pending task for mutation');
    Check(LForm.lvTasks.Items[0].SubItems[2] = 'Pendente',
      'mutation task displayed as pending');
    Check(LForm.btnDelete.Enabled, 'delete enabled for selected mutation task');
    Check(LForm.btnComplete.Enabled, 'complete enabled for pending mutation task');
    LForm.btnComplete.Click;
    Application.ProcessMessages;
    Check(LExecutor.PendingCount = 2,
      'mutation action is queued while old statistics request is pending');

    LExecutor.ExecuteWorkAt(1);
    LExecutor.ExecuteCompletionAt(1);
    Application.ProcessMessages;
    Check(LExecutor.PendingCount = 3,
      'post-mutation refresh queues fresh statistics + list without dropping refresh');
    Check(LForm.lblCardTotalValue.Caption = #$2014,
      'dashboard shows loading placeholder while fresh statistics are pending');

    // Fresh response is available; stale completion arrives first and must be
    // discarded without touching the cards or clearing the fresh busy state.
    LApi.StatisticsResult := MakeStatistics(1, False, 0, 1);
    LExecutor.ExecuteCompletionAt(0);
    Application.ProcessMessages;
    Check(LForm.lblCardTotalValue.Caption = #$2014,
      'stale statistics completion does not paint total');
    Check(LForm.lblCardAverageValue.Caption = #$2014,
      'stale statistics completion does not paint average');
    Check(LForm.lblCardRecentValue.Caption = #$2014,
      'stale statistics completion does not paint recent');
    Check(not LForm.pnlStatsError.Visible,
      'stale completion does not show statistics error');

    LExecutor.ExecuteWorkAt(0);
    LExecutor.ExecuteCompletionAt(0);
    Application.ProcessMessages;
    Check(LApi.GetStatisticsCallCount = 2,
      'both old and refreshed statistics calls reached the API');
    Check(LForm.lblCardTotalValue.Caption = '1',
      'fresh total painted after superseding request');
    Check(LForm.lblCardAverageValue.Caption =
      'Indisponível (não há tarefas pendentes)',
      'fresh null average painted after superseding request');
    Check(LForm.lblCardRecentValue.Caption = '1',
      'fresh recent count painted after superseding request');
    Check(not LForm.pnlStatsError.Visible,
      'fresh statistics clear dashboard error');

    // The service now returns the mutated task to the queued list refresh.
    LApi.ListResult[0] := LApi.ChangeStatusResult;
    LExecutor.ExecuteWorkAt(0);
    LExecutor.ExecuteCompletionAt(0);
    Application.ProcessMessages;
    Check(LForm.lvTasks.Items[0].SubItems[2] = 'Concluída',
      'list refresh applies the completed status after concurrent refresh');
  finally
    LForm.Free;
    LExecutor.Free;
    LApi.Free;
  end;
end;

procedure RunDpiAndLayoutScenario;
var
  LApi: TFakeTaskApi;
  LExecutor: TSyncExecutor;
  LForm: TTaskListForm;
begin
  LApi := TFakeTaskApi.Create;
  LExecutor := TSyncExecutor.Create;
  LForm := TTaskListForm.Create(nil);
  try
    SetLength(LApi.ListResult, 2);
    LApi.ListResult[0] := MakeTask(1, 'DPI 125', 3, ctsPending);
    LApi.ListResult[1] := MakeTask(2, 'DPI 150', 4, ctsCompleted, True,
      EncodeDate(2026, 12, 22));
    LApi.StatisticsResult := MakeStatistics(2, True, 3.5, 1);
    LForm.Initialize(LApi, LExecutor,
      'http://127.0.0.1:18083/api/v1', False);
    LForm.Show;
    Application.ProcessMessages;

    Check(LForm.sbStatus is TStatusBar, 'status bar uses native TStatusBar');
    Check(LForm.sbStatus.Color = UI_COLOR_TABLE_HEADER,
      'status bar uses theme surface color');
    Check(ContrastRatio(LForm.lblConnection.Font.Color, UI_COLOR_BG) >= 4.5,
      'connection label contrast >= 4.5:1');
    Check(UiGetDPI(LForm) = 96, 'baseline control DPI is 96');
    Check(UiScalePx(100, 120) = 125, 'scale helper maps 96 -> 120 DPI');
    Check(UiScalePx(100, 144) = 150, 'scale helper maps 96 -> 144 DPI');
    Check(LForm.cardTotal.Height = 116, 'baseline card height is 116');
    Check(LForm.lvTasks.Columns[0].Width = 64, 'baseline ID column is 64');

    LForm.ScaleForPPI(120);
    if Assigned(LForm.OnAfterMonitorDpiChanged) then
      LForm.OnAfterMonitorDpiChanged(LForm, 96, 120);
    Application.ProcessMessages;
    Check(UiGetDPI(LForm) = 120, '125% DPI is tracked by controls');
    Check(LForm.cardTotal.Height = 145, 'card height scales at 125%');
    Check(LForm.lvTasks.Columns[0].Width = 80, 'ID column scales at 125%');
    Check(ContrastRatio(UiFocusRingColor(fbsPrimary), UI_COLOR_PRIMARY) >= 3.0,
      'focus contrast remains valid after scaling');
    Check(LForm.cardTotal.Left + LForm.cardTotal.Width <=
      LForm.cardAverage.Left, '125% cards do not overlap');
    Check(LForm.cardAverage.Left + LForm.cardAverage.Width <=
      LForm.cardRecent.Left, '125% cards stay in order');

    LForm.ScaleForPPI(144);
    if Assigned(LForm.OnAfterMonitorDpiChanged) then
      LForm.OnAfterMonitorDpiChanged(LForm, 120, 144);
    Application.ProcessMessages;
    Check(UiGetDPI(LForm) = 144, '150% DPI is tracked by controls');
    Check(LForm.cardTotal.Height = 174, 'card height scales at 150%');
    Check(LForm.lvTasks.Columns[0].Width = 96, 'ID column scales at 150%');
    Check(LForm.cardTotal.Left + LForm.cardTotal.Width <=
      LForm.cardAverage.Left, '150% cards do not overlap');
  finally
    LForm.Free;
    LExecutor.Free;
    LApi.Free;
  end;
end;

procedure RunFeedbackLayoutScenario;
var
  LApi: TFakeTaskApi;
  LExecutor: TSyncExecutor;
  LForm: TTaskListForm;
  LBitmap: TBitmap;
  LTextWidth: Integer;
begin
  LApi := TFakeTaskApi.Create;
  LExecutor := TSyncExecutor.Create;
  LForm := TTaskListForm.Create(nil);
  try
    SetLength(LApi.ListResult, 1);
    LApi.ListResult[0] := MakeTask(1, 'Feedback', 2, ctsPending);
    LApi.StatisticsResult := MakeStatistics(1, True, 2, 0);
    LForm.Initialize(LApi, LExecutor,
      'http://127.0.0.1:18083/api/v1', False);
    LForm.Show;
    Application.ProcessMessages;
    LForm.SelectTaskRow(1);
    LApi.ChangeStatusError := FakeTransportError(
      'Serviço indisponível: não foi possível comunicar com o serviço.');
    LForm.btnComplete.Click;
    Application.ProcessMessages;

    Check(LForm.pnlFeedback.Visible, 'feedback banner visible for layout check');
    Check(LForm.btnFeedbackRetry.Width = 160,
      'feedback retry button has room for its caption');
    LBitmap := TBitmap.Create;
    try
      LBitmap.Canvas.Font.Assign(LForm.btnFeedbackRetry.Font);
      LTextWidth := LBitmap.Canvas.TextWidth(
        LForm.btnFeedbackRetry.Caption);
    finally
      LBitmap.Free;
    end;
    Check(16 + 7 + LTextWidth + 16 <= LForm.btnFeedbackRetry.Width,
      'Tentar novamente caption fits without ellipsis');
    Check(LForm.lblFeedbackMessage.Left + LForm.lblFeedbackMessage.Width <=
      LForm.btnFeedbackRetry.Left - 6,
      'feedback message does not overlap retry button at 1040x720');
    Check(LForm.btnFeedbackRetry.Left + LForm.btnFeedbackRetry.Width <=
      LForm.btnFeedbackRefresh.Left - 6,
      'feedback retry and refresh buttons do not overlap at 1040x720');
    Check(LForm.btnFeedbackRefresh.Left + LForm.btnFeedbackRefresh.Width <=
      LForm.cardFeedback.ClientWidth,
      'feedback refresh button fits card at 1040x720');

    LForm.ClientWidth := 900;
    LForm.ClientHeight := 700;
    Application.ProcessMessages;
    Check(LForm.btnFeedbackRetry.Width = 160,
      'feedback retry button keeps width at 900x700');
    Check(LForm.lblFeedbackMessage.Left + LForm.lblFeedbackMessage.Width <=
      LForm.btnFeedbackRetry.Left - 6,
      'feedback message does not overlap retry button at 900x700');
    Check(LForm.btnFeedbackRetry.Left + LForm.btnFeedbackRetry.Width <=
      LForm.btnFeedbackRefresh.Left - 6,
      'feedback retry and refresh buttons do not overlap at 900x700');
    Check(LForm.btnFeedbackRefresh.Left + LForm.btnFeedbackRefresh.Width <=
      LForm.cardFeedback.ClientWidth,
      'feedback refresh button fits card at 900x700');
    Check(LForm.lblFeedbackMessage.Width >= 200,
      'feedback message keeps readable width at 900x700');
  finally
    LForm.Free;
    LExecutor.Free;
    LApi.Free;
  end;
end;

procedure RunConfirmDialogScenario;
var
  LForm: TTaskConfirmForm;
  LDriver: TConfirmDriver;
  LTimer: TTimer;
begin
  LForm := TTaskConfirmForm.Create(nil);
  LDriver := TConfirmDriver.Create;
  LTimer := TTimer.Create(nil);
  try
    LDriver.Confirm := True;
    LTimer.Enabled := False;
    LTimer.Interval := 30;
    LTimer.OnTimer := LDriver.OnTimer;
    Check(LForm.btnConfirm.Caption = 'Excluir tarefa',
      'confirm dialog uses themed destructive action caption');
    Check(LForm.btnCancel.Caption = 'Cancelar',
      'confirm dialog uses themed cancel caption');
    LTimer.Enabled := True;
    Check(LForm.ConfirmDelete(7, 'Documentar'),
      'confirm dialog returns true on confirm');
    Check(Pos('Documentar', LForm.lblMessage.Caption) > 0,
      'confirm dialog shows task title');
    Check(Pos('Excluir a tarefa #7', LForm.lblMessage.Caption) > 0,
      'confirm dialog shows task identity');
    Check(LForm.lblMessage.Caption =
      'Excluir a tarefa #7 "Documentar"? Esta ação não pode ser desfeita.',
      'confirm dialog accented message is intact (no mojibake)');
    CheckAccessibleText(LForm.lblTitle, 'Excluir tarefa',
      'confirm dialog title');
    CheckAccessibleText(LForm.lblMessage, LForm.lblMessage.Caption,
      'confirm dialog message');
    CheckNativeButtonsAccessible(LForm, 'TaskConfirmForm');
  finally
    LTimer.OnTimer := nil;
    LTimer.Free;
    LDriver.Free;
    LForm.Free;
  end;

  LForm := TTaskConfirmForm.Create(nil);
  LDriver := TConfirmDriver.Create;
  LTimer := TTimer.Create(nil);
  try
    LDriver.Confirm := False;
    LTimer.Enabled := False;
    LTimer.Interval := 30;
    LTimer.OnTimer := LDriver.OnTimer;
    LTimer.Enabled := True;
    Check(not LForm.ConfirmDelete(8, 'Cancelar'),
      'confirm dialog returns false on cancel');
  finally
    LTimer.OnTimer := nil;
    LTimer.Free;
    LDriver.Free;
    LForm.Free;
  end;
end;

procedure RunPillRenderingScenario;
var
  LApi: TFakeTaskApi;
  LExecutor: TSyncExecutor;
  LForm: TTaskListForm;
  LBitmap: TBitmap;

  procedure CheckPillBitmap(const AContext: string);
  var
    X, Y, LMinX, LMaxX, LMinY, LMaxY, LWhitePixels: Integer;
    LFound: Boolean;
    LColor: TColor;
  begin
    LBitmap.Canvas.Brush.Color := clWhite;
    LBitmap.Canvas.FillRect(Rect(0, 0, LBitmap.Width, LBitmap.Height));
    LForm.lvTasks.PaintTo(LBitmap.Canvas, 0, 0);

    LFound := False;
    LMinX := MaxInt;
    LMaxX := -1;
    LMinY := MaxInt;
    LMaxY := -1;
    for Y := 0 to LBitmap.Height - 1 do
      for X := 0 to LBitmap.Width - 1 do
      begin
        LColor := LBitmap.Canvas.Pixels[X, Y];
        if ColorToRGB(LColor) = ColorToRGB(UI_COLOR_GREEN_BG) then
        begin
          LFound := True;
          if X < LMinX then LMinX := X;
          if X > LMaxX then LMaxX := X;
          if Y < LMinY then LMinY := Y;
          if Y > LMaxY then LMaxY := Y;
        end;
      end;
    Check(LFound, AContext + ': completed status pill is painted');
    Check(LMaxX - LMinX >= 80,
      AContext + ': completed status pill has expected width');

    LWhitePixels := 0;
    for Y := LMinY + 6 to LMaxY - 6 do
      for X := LMinX + 8 to LMaxX - 8 do
        if ColorToRGB(LBitmap.Canvas.Pixels[X, Y]) = ColorToRGB(clWhite) then
          Inc(LWhitePixels);
    Check(LWhitePixels = 0,
      AContext + ': status pill text has transparent background');
  end;

begin
  LApi := TFakeTaskApi.Create;
  LExecutor := TSyncExecutor.Create;
  LForm := TTaskListForm.Create(nil);
  try
    SetLength(LApi.ListResult, 2);
    LApi.ListResult[0] := MakeTask(1, 'Pendente', 2, ctsPending);
    LApi.ListResult[1] := MakeTask(2, 'Concluída', 5, ctsCompleted, True,
      EncodeDate(2026, 12, 22));
    LApi.StatisticsResult := MakeStatistics(2, True, 3.5, 1);
    LForm.Initialize(LApi, LExecutor,
      'http://127.0.0.1:18083/api/v1', False);
    LForm.Show;
    Application.ProcessMessages;
    LForm.lvTasks.Repaint;
    Application.ProcessMessages;

    LBitmap := TBitmap.Create;
    try
      LBitmap.Width := LForm.lvTasks.ClientWidth;
      LBitmap.Height := LForm.lvTasks.ClientHeight;
      CheckPillBitmap('normal row');

      LForm.SelectTaskRow(2);
      Application.ProcessMessages;
      Check(LForm.lvTasks.Selected <> nil,
        'completed task selected for pill selected-state check');
      LForm.lvTasks.Repaint;
      Application.ProcessMessages;
      CheckPillBitmap('selected row');
    finally
      LBitmap.Free;
    end;
  finally
    LForm.Free;
    LExecutor.Free;
    LApi.Free;
  end;
end;

procedure RunRealFormsAccessibilityScenario;
var
  LApi: TFakeTaskApi;
  LExecutor: TSyncExecutor;
  LListForm: TTaskListForm;
  LEntryForm: TTaskEntryForm;
  LStatsForm: TTaskStatisticsForm;
  LConfirmForm: TTaskConfirmForm;
  LAccessible: IAccessible;
  LCloseAccessible: IAccessible;
begin
  LApi := TFakeTaskApi.Create;
  LExecutor := TSyncExecutor.Create;

  // Main dashboard: real DFM buttons, status bar and dynamic texts.
  SetLength(LApi.ListResult, 1);
  LApi.ListResult[0] := MakeTask(1, 'Acessível', 2, ctsPending);
  LApi.StatisticsResult := MakeStatistics(1, True, 2, 0);
  LListForm := TTaskListForm.Create(nil);
  try
    LListForm.Initialize(LApi, LExecutor,
      'http://127.0.0.1:18083/api/v1', False);
    LListForm.Show;
    Application.ProcessMessages;

    CheckNativeButtonsAccessible(LListForm, 'TaskListForm');
    Check(ContrastRatio(LListForm.lblSubtitle.Font.Color,
      LListForm.pnlHeader.Color) >= 4.5,
      'TaskListForm subtitle contrast >= 4.5:1 on real header background');

    LAccessible := GetAccessible(LListForm.sbStatus);
    Check(AccessibleRoleOf(LAccessible) = ROLE_SYSTEM_STATUSBAR,
      'themed status bar exposes status bar role');
    Check(LListForm.sbStatus.SimpleText <> '',
      'themed status bar has non-empty SimpleText');
    Check(AccessibleNameOf(LAccessible) = LListForm.sbStatus.SimpleText,
      'themed status bar accessible name follows SimpleText');
    LListForm.ApplyStatus('Status atualizado acessível');
    Check(AccessibleNameOf(LAccessible) = 'Status atualizado acessível',
      'themed status bar accessible name updates on SimpleText change');

    CheckAccessibleText(LListForm.lblCardTotalValue,
      LListForm.lblCardTotalValue.Caption, 'dashboard total value');
    CheckAccessibleText(LListForm.lblCardAverageValue,
      LListForm.lblCardAverageValue.Caption, 'dashboard average value');
    CheckAccessibleText(LListForm.lblCardRecentValue,
      LListForm.lblCardRecentValue.Caption, 'dashboard recent value');

    LApi.StatisticsError := FakeTransportError(
      'Serviço indisponível: não foi possível comunicar com o serviço.');
    LListForm.btnRefresh.Click;
    Application.ProcessMessages;
    Check(LListForm.pnlStatsError.Visible,
      'dashboard stats error visible in real form');
    CheckAccessibleText(LListForm.lblStatsError,
      LListForm.lblStatsError.Caption, 'dashboard stats error');
    Check(Pos('Não foi possível carregar as estatísticas',
      AccessibleNameOf(GetAccessible(LListForm.lblStatsError))) > 0,
      'dashboard stats error accessible text explains failure');

    LApi.StatisticsError := NoFakeError;
    LApi.StatisticsResult := MakeStatistics(1, True, 2, 0);
    LApi.ListError := FakeTransportError(
      'Serviço indisponível: não foi possível comunicar com o serviço.');
    LListForm.btnRefresh.Click;
    Application.ProcessMessages;
    CheckAccessibleText(LListForm.lblStateTitle,
      LListForm.lblStateTitle.Caption, 'dashboard state title');
    CheckAccessibleText(LListForm.lblStateMessage,
      LListForm.lblStateMessage.Caption, 'dashboard state message');
    Check(Pos('Não foi possível carregar as tarefas',
      AccessibleNameOf(GetAccessible(LListForm.lblStateTitle))) > 0,
      'dashboard state title accessible text explains load error');

    LApi.ListError := NoFakeError;
    SetLength(LApi.ListResult, 1);
    LApi.ListResult[0] := MakeTask(1, 'Acessível', 2, ctsPending);
    LListForm.btnRefresh.Click;
    Application.ProcessMessages;
    LListForm.SelectTaskRow(1);
    LApi.ChangeStatusError := FakeTransportError(
      'Serviço indisponível: não foi possível comunicar com o serviço.');
    LListForm.btnComplete.Click;
    Application.ProcessMessages;
    Check(LListForm.pnlFeedback.Visible,
      'action error feedback visible in real form');
    CheckAccessibleText(LListForm.lblFeedbackTitle,
      LListForm.lblFeedbackTitle.Caption, 'feedback error title');
    CheckAccessibleText(LListForm.lblFeedbackMessage,
      LListForm.lblFeedbackMessage.Caption, 'feedback error message');
  finally
    LListForm.Free;
  end;

  // Entry form: real icon-only close button and validation/general errors.
  LApi.ChangeStatusError := NoFakeError;
  LApi.CreateError := NoFakeError;
  LApi.StatisticsError := NoFakeError;
  LEntryForm := TTaskEntryForm.Create(nil);
  try
    LEntryForm.Initialize(LApi, LExecutor);
    LEntryForm.Show;
    Application.ProcessMessages;

    CheckNativeButtonsAccessible(LEntryForm, 'TaskEntryForm');
    LCloseAccessible := GetAccessible(LEntryForm.btnClose);
    Check(AccessibleRoleOf(LCloseAccessible) = ROLE_SYSTEM_PUSHBUTTON,
      'TaskEntryForm close button role');
    Check(LEntryForm.btnClose.Caption = 'Fechar',
      'TaskEntryForm close button uses native visible accessible caption');
    Check(AccessibleNameOf(LCloseAccessible) = 'Fechar',
      'TaskEntryForm close button accessible name');
    Check(ContrastRatio(LEntryForm.lblSubtitle.Font.Color,
      LEntryForm.pnlHeader.Color) >= 4.5,
      'TaskEntryForm subtitle contrast >= 4.5:1');

    LEntryForm.edtTitle.Text := '   ';
    LEntryForm.edtPriority.Text := 'abc';
    LEntryForm.btnSave.Click;
    Application.ProcessMessages;
    Check(LEntryForm.lblTitleError.Visible and
      LEntryForm.lblPriorityError.Visible,
      'entry validation errors visible in real form');
    CheckAccessibleText(LEntryForm.lblTitleError,
      LEntryForm.lblTitleError.Caption, 'title validation error');
    CheckAccessibleText(LEntryForm.lblPriorityError,
      LEntryForm.lblPriorityError.Caption, 'priority validation error');
    Check(Pos('título',
      LowerCase(AccessibleNameOf(GetAccessible(LEntryForm.lblTitleError)))) > 0,
      'title validation error text is accessible');

    LEntryForm.edtTitle.Text := 'Tarefa acessível';
    LEntryForm.edtPriority.Text := '5';
    LApi.CreateError := FakeTransportError(
      'Serviço indisponível: não foi possível comunicar com o serviço.');
    LEntryForm.btnSave.Click;
    Application.ProcessMessages;
    Check(LEntryForm.lblGeneralError.Visible,
      'general error visible in real entry form');
    CheckAccessibleText(LEntryForm.lblGeneralError,
      LEntryForm.lblGeneralError.Caption, 'entry general error');
  finally
    LEntryForm.Free;
  end;

  // Statistics modal: real close button, error state and values.
  LApi.CreateError := NoFakeError;
  LApi.StatisticsError := FakeTransportError(
    'Serviço indisponível: não foi possível comunicar com o serviço.');
  LStatsForm := TTaskStatisticsForm.Create(nil);
  try
    LStatsForm.Initialize(LApi, LExecutor);
    LStatsForm.Show;
    Application.ProcessMessages;

    CheckNativeButtonsAccessible(LStatsForm, 'TaskStatisticsForm');
    LCloseAccessible := GetAccessible(LStatsForm.btnModalClose);
    Check(AccessibleRoleOf(LCloseAccessible) = ROLE_SYSTEM_PUSHBUTTON,
      'TaskStatisticsForm close button role');
    Check(LStatsForm.btnModalClose.Caption = 'Fechar',
      'TaskStatisticsForm close button uses native visible accessible caption');
    Check(AccessibleNameOf(LCloseAccessible) = 'Fechar',
      'TaskStatisticsForm close button accessible name');
    Check(ContrastRatio(LStatsForm.lblSubtitle.Font.Color,
      LStatsForm.pnlHeader.Color) >= 4.5,
      'TaskStatisticsForm subtitle contrast >= 4.5:1');

    CheckAccessibleText(LStatsForm.lblStateTitle,
      LStatsForm.lblStateTitle.Caption, 'statistics state title');
    CheckAccessibleText(LStatsForm.lblStateMessage,
      LStatsForm.lblStateMessage.Caption, 'statistics state message');
    Check(Pos('Não foi possível carregar as estatísticas',
      AccessibleNameOf(GetAccessible(LStatsForm.lblStateTitle))) > 0,
      'statistics state title accessible text explains error');

    LApi.StatisticsError := NoFakeError;
    LApi.StatisticsResult := MakeStatistics(3, True, 2.5, 1);
    LStatsForm.btnStateAction.Click;
    Application.ProcessMessages;
    CheckAccessibleText(LStatsForm.lblTotalValue, '3',
      'statistics total value');
    CheckAccessibleText(LStatsForm.lblAverageValue, '2,5',
      'statistics average value');
    CheckAccessibleText(LStatsForm.lblRecentValue, '1',
      'statistics recent value');
  finally
    LStatsForm.Free;
  end;

  // Confirmation modal: real accessible labels and buttons.
  LConfirmForm := TTaskConfirmForm.Create(nil);
  try
    LConfirmForm.Show;
    Application.ProcessMessages;
    CheckNativeButtonsAccessible(LConfirmForm, 'TaskConfirmForm');
    LConfirmForm.lblTitle.Caption := 'Excluir tarefa';
    LConfirmForm.lblMessage.Caption :=
      'Excluir a tarefa #7 "Documentar"? Esta ação não pode ser desfeita.';
    CheckAccessibleText(LConfirmForm.lblTitle, 'Excluir tarefa',
      'confirmation dialog title');
    CheckAccessibleText(LConfirmForm.lblMessage,
      LConfirmForm.lblMessage.Caption, 'confirmation dialog message');
  finally
    LConfirmForm.Free;
  end;

  LExecutor.Free;
  LApi.Free;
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
  LQueuedExecutor: TFakeAsyncExecutor;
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
      Check(LListForm.btnNewTask.Caption = 'Nova tarefa',
        'new task button caption has no duplicated plus sign');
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
      Check(LListForm.lblConnectionStatus.Caption = 'Conectado',
        'connected status after list load');
      Check(LListForm.lblCardTotalValue.Caption = '0',
        'dashboard card total from API');
      Check(LListForm.lblCardAverageValue.Caption =
        'Indisponível (não há tarefas pendentes)',
        'dashboard null average is clearly unavailable');
      Check(LListForm.lblCardRecentValue.Caption = '0',
        'dashboard recent card from API');
      Check(not LListForm.pnlStatsError.Visible,
        'dashboard stats error hidden on success');

      // 2. Tasks display with identity, title, priority and status.
      SetLength(FApi.ListResult, 2);
      FApi.ListResult[0] := MakeTask(1, 'Primeira tarefa', 2);
      FApi.ListResult[1] := MakeTask(2, 'Concluída çãé', 5, ctsCompleted,
        True, EncodeDate(2026, 12, 22));
      FApi.StatisticsResult := MakeStatistics(2, True, 2.5, 1);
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
      Check(LListForm.lblCardTotalValue.Caption = '2',
        'dashboard total refreshed from API');
      Check(LListForm.lblCardAverageValue.Caption = '2,5',
        'dashboard average refreshed from API');
      Check(LListForm.lblCardRecentValue.Caption = '1',
        'dashboard recent refreshed from API');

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
      Check(LListForm.pnlToolbar.Top = 8, 'toolbar inside task card');
      Check(LListForm.pnlActions.Top =
        LListForm.pnlToolbar.Top + LListForm.pnlToolbar.Height,
        'actions below toolbar');
      Check(LListForm.pnlTableArea.Top =
        LListForm.pnlActions.Top + LListForm.pnlActions.Height,
        'table starts below actions when feedback is hidden');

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
      Check(LListForm.pnlFeedback.Top =
        LListForm.pnlActions.Top + LListForm.pnlActions.Height,
        'feedback banner below actions');
      Check(LListForm.pnlTableArea.Top = LListForm.pnlActions.Top +
        LListForm.pnlActions.Height + LListForm.pnlFeedback.Height,
        'table shifts below visible feedback banner');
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

      // 11b. F04: dashboard cards show real API values, error/retry and null
      // average behavior.
      FApi.ListError := NoFakeError;
      FApi.StatisticsError := FakeTransportError(
        'Serviço indisponível: não foi possível comunicar com o serviço.');
      LListForm.btnRefresh.Click;
      Application.ProcessMessages;
      Check(LListForm.pnlStatsError.Visible,
        'dashboard stats error visible');
      Check(Pos('Não foi possível carregar as estatísticas',
        LListForm.lblStatsError.Caption) > 0, 'dashboard stats error title');
      Check(Pos('Serviço indisponível',
        LListForm.lblStatsError.Caption) > 0,
        'dashboard stats error detail');
      Check(LListForm.lblCardTotalValue.Caption = '—',
        'dashboard cards clear on stats error');
      Check(LListForm.btnStatsRetry.Enabled,
        'dashboard stats retry available');
      Check(LListForm.lvTasks.Visible and
        (LListForm.lvTasks.Items.Count = 1),
        'task list remains visible when only stats fail');

      FApi.StatisticsError := NoFakeError;
      FApi.StatisticsResult := MakeStatistics(4, True, 3.25, 2);
      LListForm.btnStatsRetry.Click;
      Application.ProcessMessages;
      Check(not LListForm.pnlStatsError.Visible,
        'dashboard stats error cleared after retry');
      Check(LListForm.lblCardTotalValue.Caption = '4',
        'dashboard stats retry total');
      Check(LListForm.lblCardAverageValue.Caption = '3,25',
        'dashboard stats retry average');
      Check(LListForm.lblCardRecentValue.Caption = '2',
        'dashboard stats retry recent');

      FApi.StatisticsResult := MakeStatistics(0, False, 0, 0);
      LListForm.btnRefresh.Click;
      Application.ProcessMessages;
      Check(LListForm.lblCardTotalValue.Caption = '0',
        'dashboard zero total');
      Check(LListForm.lblCardAverageValue.Caption =
        'Indisponível (não há tarefas pendentes)',
        'dashboard null average unavailable after refresh');
      Check(LListForm.lblCardRecentValue.Caption = '0',
        'dashboard zero recent after refresh');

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

    // 16. Dashboard loading state: list and stats requests are scheduled
    // together, cards show placeholders instead of stale numbers, and both
    // surfaces update when the responses arrive.
    LQueuedExecutor := TFakeAsyncExecutor.Create;
    FApi.ListError := NoFakeError;
    FApi.StatisticsError := NoFakeError;
    SetLength(FApi.ListResult, 1);
    FApi.ListResult[0] := MakeTask(7, 'Carregando', 5);
    FApi.StatisticsResult := MakeStatistics(1, True, 5, 0);
    LListForm := TTaskListForm.Create(nil);
    try
      LListForm.Initialize(FApi, LQueuedExecutor,
        'http://127.0.0.1:18083/api/v1', False);
      LListForm.Show;
      Application.ProcessMessages;
      Check(LQueuedExecutor.PendingCount = 2,
        'initial load schedules list and dashboard statistics requests');
      Check(LListForm.pnlState.Visible and
        (LListForm.lblStateTitle.Caption = 'Carregando tarefas...'),
        'task list shows loading state while request is pending');
      Check(LListForm.lblCardTotalValue.Caption = #$2014,
        'dashboard total placeholder while statistics load');
      Check(LListForm.lblCardAverageValue.Caption = #$2014,
        'dashboard average placeholder while statistics load');
      Check(LListForm.lblCardRecentValue.Caption = #$2014,
        'dashboard recent placeholder while statistics load');
      Check(not LListForm.pnlStatsError.Visible,
        'dashboard stats error hidden while loading');
      LQueuedExecutor.ExecuteAll;
      Application.ProcessMessages;
      Check(LListForm.lvTasks.Visible and
        (LListForm.lvTasks.Items.Count = 1),
        'task list populated after deferred response');
      Check(LListForm.lblCardTotalValue.Caption = '1',
        'dashboard total updates after deferred statistics response');
      Check(LListForm.lblCardAverageValue.Caption = '5',
        'dashboard average updates after deferred statistics response');
      Check(LListForm.lblCardRecentValue.Caption = '0',
        'dashboard recent updates after deferred statistics response');
    finally
      LListForm.Free;
      LQueuedExecutor.Free;
    end;
  finally
    FApi.Free;
    LExecutor.Free;
  end;

  RunButtonAccessibilityAndKeyboardScenario;
  RunEditAccessibilityScenario;
  RunConcurrentStatsScenario;
  RunPillRenderingScenario;
  RunDpiAndLayoutScenario;
  RunFeedbackLayoutScenario;
  RunConfirmDialogScenario;
  RunRealFormsAccessibilityScenario;
end;

begin
  Application.Initialize;
  try
    RunSmoke;
    Writeln('UI smoke passed: 24 scenarios covering F02-F04, accessibility/keyboard, concurrent statistics, pill rendering, DPI scaling, feedback layout, themed confirmation and real-form accessibility.');
  except
    on E: Exception do
    begin
      Writeln('UI smoke FAILED: ', E.ClassName, ': ', E.Message);
      ExitCode := 1;
    end;
  end;
end.
