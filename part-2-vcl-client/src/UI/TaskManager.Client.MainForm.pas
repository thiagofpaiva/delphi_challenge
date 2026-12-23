/// <summary>
///   Main VCL form (task dashboard, entry surface, task actions and
///   statistics cards for F02/F03/F04). The form renders state and forwards
///   user actions to the presenters; URLs, JSON and business rules stay
///   outside the view.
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
  Vcl.ExtCtrls,
  Vcl.StdCtrls,
  Vcl.ComCtrls,
  Vcl.ImgList,
  TaskManager.Client.Types,
  TaskManager.Client.Ports,
  TaskManager.Client.Views,
  TaskManager.Client.StatisticsDisplay,
  TaskManager.Client.TaskListPresenter,
  TaskManager.Client.TaskStatisticsPresenter,
  TaskManager.Client.Ui.Controls;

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

  TTaskStatisticsCardsView = class(TTaskStatisticsView)
  private
    FForm: TTaskListForm;
  public
    constructor Create(AForm: TTaskListForm);
    procedure ShowLoading; override;
    procedure ShowStatistics(const ADisplay: TStatisticsDisplay); override;
    procedure ShowError(const AMessage: string); override;
    procedure SetBusy(const ABusy: Boolean); override;
    procedure CloseView; override;
  end;

  TTaskListAction = (tlaNone, tlaRetry, tlaNewTask);

  TTaskListForm = class(TForm)
    pnlHeader: TPanel;
    iconApp: TImage;
    lblTitle: TLabel;
    lblSubtitle: TLabel;
    lblConnectionStatus: TStaticText;
    iconConnection: TImage;
    lblConnection: TStaticText;
    pnlStatsArea: TPanel;
    cardTotal: TPanel;
    iconTotal: TImage;
    lblCardTotalValue: TStaticText;
    lblCardTotalCaption: TLabel;
    cardAverage: TPanel;
    iconAverage: TImage;
    lblCardAverageValue: TStaticText;
    lblCardAverageCaption: TLabel;
    cardRecent: TPanel;
    iconRecent: TImage;
    lblCardRecentValue: TStaticText;
    lblCardRecentCaption: TLabel;
    pnlStatsError: TPanel;
    cardStatsError: TPanel;
    lblStatsError: TStaticText;
    btnStatsRetry: TButton;
    sbStatus: TStatusBar;
    pnlBodyHost: TPanel;
    pnlContent: TPanel;
    pnlToolbar: TPanel;
    lblSectionTitle: TLabel;
    btnStatistics: TButton;
    btnRefresh: TButton;
    btnNewTask: TButton;
    pnlActions: TPanel;
    btnComplete: TButton;
    btnReopen: TButton;
    btnDelete: TButton;
    pnlFeedback: TPanel;
    cardFeedback: TPanel;
    lblFeedbackTitle: TStaticText;
    lblFeedbackMessage: TStaticText;
    btnFeedbackRetry: TButton;
    btnFeedbackRefresh: TButton;
    pnlTableArea: TPanel;
    pnlTableHeader: TPanel;
    lblColId: TLabel;
    lblColTitle: TLabel;
    lblColPriority: TLabel;
    lblColStatus: TLabel;
    pnlTableBody: TPanel;
    lvTasks: TListView;
    pnlState: TPanel;
    pnlStateBox: TPanel;
    iconState: TImage;
    lblStateTitle: TStaticText;
    lblStateMessage: TStaticText;
    btnStateAction: TButton;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormResize(Sender: TObject);
    procedure FormAfterMonitorDpiChanged(Sender: TObject; OldDPI,
      NewDPI: Integer);
    procedure FormKeyDown(Sender: TObject; var Key: Word;
      Shift: TShiftState);
    procedure btnRefreshClick(Sender: TObject);
    procedure btnNewTaskClick(Sender: TObject);
    procedure btnCompleteClick(Sender: TObject);
    procedure btnReopenClick(Sender: TObject);
    procedure btnDeleteClick(Sender: TObject);
    procedure btnStatisticsClick(Sender: TObject);
    procedure btnStatsRetryClick(Sender: TObject);
    procedure btnFeedbackRetryClick(Sender: TObject);
    procedure btnFeedbackRefreshClick(Sender: TObject);
    procedure btnStateActionClick(Sender: TObject);
    procedure lvTasksSelectItem(Sender: TObject; Item: TListItem;
      Selected: Boolean);
    procedure lvTasksCustomDrawItem(Sender: TCustomListView;
      Item: TListItem; State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure lvTasksCustomDrawSubItem(Sender: TCustomListView;
      Item: TListItem; SubItem: Integer; State: TCustomDrawState;
      var DefaultDraw: Boolean);
    procedure pnlStateResize(Sender: TObject);
    procedure lvTasksResize(Sender: TObject);
  private
    FPresenter: TTaskListPresenter;
    FViewAdapter: TTaskListViewAdapter;
    FStatsPresenter: TTaskStatisticsPresenter;
    FStatsCardsView: TTaskStatisticsCardsView;
    FTaskApi: ITaskApi;
    FExecutor: IAsyncExecutor;
    FConfirmTaskDeletion: TConfirmTaskDeletionFunc;
    FActivated: Boolean;
    FBusy: Boolean;
    FStatsBusy: Boolean;
    FVisualState: TTaskListState;
    FStateAction: TTaskListAction;
    FDisplayedTasks: TTaskItems;
    FFeedbackCanRetry: Boolean;
    FUpdatingList: Boolean;
    FListImages: TImageList;
    FButtonImages: TImageList;
    FStatusBarAccessibility: TObject;
    procedure SetupNativeButtons;
    procedure AssignNativeButton(AButton: TButton;
      const AIcon: TUiIconKind; const AStyle: TFlatButtonStyle);
    procedure ConfigureState(const ATitle, AMessage: string;
      const AAction: TTaskListAction; const AShowAction: Boolean);
    procedure PositionStateBox;
    procedure LayoutDashboard;
    procedure LayoutInner;
    procedure ApplyDpiMetrics;
    procedure AdjustListColumns;
    procedure UpdateActionButtons;
    procedure ApplyConnectionStatus(const AText: string;
      const AColor: TColor);
    procedure HandleListRefreshStarted;
    procedure OpenTaskEntry;
    procedure OpenStatistics;
    procedure ApplyActionError(const ATitle, AMessage: string;
      const ACanRetry: Boolean);
    procedure ApplyClearActionError;
    procedure ApplyStatsLoading;
    procedure ApplyStatisticsDisplay(const ADisplay: TStatisticsDisplay);
    procedure ApplyStatsError(const AMessage: string);
    procedure ApplyStatsBusy(const ABusy: Boolean);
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
  Winapi.CommCtrl,
  System.Math,
  TaskManager.Client.TaskEntryForm,
  TaskManager.Client.TaskStatisticsForm,
  TaskManager.Client.ConfirmForm;

const
  LIST_ROW_HEIGHT = 48;
  STATS_PLACEHOLDER = #$2014; // em dash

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

{ TTaskStatisticsCardsView }

constructor TTaskStatisticsCardsView.Create(AForm: TTaskListForm);
begin
  inherited Create;
  FForm := AForm;
end;

procedure TTaskStatisticsCardsView.ShowLoading;
begin
  FForm.ApplyStatsLoading;
end;

procedure TTaskStatisticsCardsView.ShowStatistics(
  const ADisplay: TStatisticsDisplay);
begin
  FForm.ApplyStatisticsDisplay(ADisplay);
end;

procedure TTaskStatisticsCardsView.ShowError(const AMessage: string);
begin
  FForm.ApplyStatsError(AMessage);
end;

procedure TTaskStatisticsCardsView.SetBusy(const ABusy: Boolean);
begin
  FForm.ApplyStatsBusy(ABusy);
end;

procedure TTaskStatisticsCardsView.CloseView;
begin
  // Dashboard cards are not a modal view; nothing to close.
end;

{ TTaskListForm }

procedure TTaskListForm.FormCreate(Sender: TObject);
var
  LBitmap: TBitmap;
begin
  FPresenter := nil;
  FViewAdapter := nil;
  FStatsPresenter := nil;
  FStatsCardsView := nil;
  FTaskApi := nil;
  FExecutor := nil;
  FConfirmTaskDeletion := nil;
  FActivated := False;
  FBusy := False;
  FStatsBusy := False;
  FVisualState := tlsIdle;
  FStateAction := tlaNone;
  FDisplayedTasks := nil;
  FFeedbackCanRetry := False;
  FUpdatingList := False;

  FListImages := TImageList.Create(Self);
  FListImages.Width := 1;
  FListImages.Height := UiScaleFor(Self, LIST_ROW_HEIGHT);
  LBitmap := TBitmap.Create;
  try
    LBitmap.Width := 1;
    LBitmap.Height := UiScaleFor(Self, LIST_ROW_HEIGHT);
    FListImages.AddMasked(LBitmap, clWhite);
  finally
    LBitmap.Free;
  end;
  lvTasks.SmallImages := FListImages;
  SetupNativeButtons;
  FStatusBarAccessibility := UiAttachStatusBarAccessibility(sbStatus);
  OnAfterMonitorDpiChanged := FormAfterMonitorDpiChanged;

  UiSetIconImage(iconApp, ikApp, UI_COLOR_PRIMARY, UI_COLOR_PRIMARY_SOFT, 12);
  UiSetIconImage(iconConnection, ikRefresh, UI_COLOR_SECONDARY, clNone, 4);
  UiSetIconImage(iconTotal, ikTotal, UI_COLOR_PRIMARY, clNone, 4);
  UiSetIconImage(iconAverage, ikAverage, UI_COLOR_AMBER, clNone, 4);
  UiSetIconImage(iconRecent, ikRecent, UI_COLOR_GREEN, clNone, 4);
  UiSetIconImage(iconState, ikTotal, UI_COLOR_PRIMARY,
    UI_COLOR_PRIMARY_SOFT, 10);

  LayoutDashboard;
  ApplyStatsLoading;
  ApplyConnectionStatus('Carregando...', UI_COLOR_SECONDARY);
end;

procedure TTaskListForm.AssignNativeButton(AButton: TButton;
  const AIcon: TUiIconKind; const AStyle: TFlatButtonStyle);
begin
  AButton.Images := FButtonImages;
  AButton.ImageIndex := UiIconImageIndex(AIcon);
  case AStyle of
    fbsPrimary:
      begin
        AButton.Font.Style := [fsBold];
        AButton.Font.Color := UI_COLOR_TEXT;
      end;
    fbsSoft, fbsGhost:
      AButton.Font.Color := UI_COLOR_PRIMARY_TEXT;
    fbsDanger:
      AButton.Font.Color := UI_COLOR_RED_TEXT;
  else
    AButton.Font.Color := UI_COLOR_SLATE;
  end;
end;

procedure TTaskListForm.SetupNativeButtons;
begin
  FButtonImages := TImageList.Create(Self);
  UiInitIconImageList(FButtonImages, 16, UI_COLOR_TEXT);
  AssignNativeButton(btnStatsRetry, ikRefresh, fbsSecondary);
  AssignNativeButton(btnNewTask, ikPlus, fbsPrimary);
  AssignNativeButton(btnRefresh, ikRefresh, fbsSoft);
  AssignNativeButton(btnStatistics, ikAverage, fbsGhost);
  AssignNativeButton(btnComplete, ikCheck, fbsSoft);
  AssignNativeButton(btnReopen, ikReopen, fbsSoft);
  AssignNativeButton(btnDelete, ikTrash, fbsDanger);
  AssignNativeButton(btnFeedbackRetry, ikRefresh, fbsSecondary);
  AssignNativeButton(btnFeedbackRefresh, ikRefresh, fbsSecondary);
  AssignNativeButton(btnStateAction, ikRefresh, fbsPrimary);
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

  if AApiKeyConfigured then
    LKeyMode := 'chave de API configurada'
  else
    LKeyMode := 'sem chave de API (modo local)';
  lblConnection.Caption := 'Serviço: ' + AServiceBaseUrl + '  |  ' + LKeyMode;

  FStatsCardsView := TTaskStatisticsCardsView.Create(Self);
  FStatsPresenter := TTaskStatisticsPresenter.Create(FStatsCardsView,
    FTaskApi, FExecutor);
  FViewAdapter := TTaskListViewAdapter.Create(Self);
  FPresenter := TTaskListPresenter.Create(FViewAdapter, FTaskApi, FExecutor);
  FPresenter.OnRefreshStarted := HandleListRefreshStarted;
end;

procedure TTaskListForm.FormDestroy(Sender: TObject);
begin
  Screen.Cursor := crDefault;
  FreeAndNil(FStatusBarAccessibility);
  if FPresenter <> nil then
    FPresenter.Deactivate;
  if FStatsPresenter <> nil then
    FStatsPresenter.Deactivate;
  FreeAndNil(FPresenter);
  FreeAndNil(FStatsPresenter);
  FreeAndNil(FViewAdapter);
  FreeAndNil(FStatsCardsView);
  FTaskApi := nil;
  FExecutor := nil;
end;

procedure TTaskListForm.FormShow(Sender: TObject);
begin
  if (not FActivated) and (FPresenter <> nil) then
  begin
    FActivated := True;
    ApplyDpiMetrics;
    FPresenter.Activate;
  end;
end;

procedure TTaskListForm.FormResize(Sender: TObject);
begin
  LayoutDashboard;
  AdjustListColumns;
  PositionStateBox;
end;

procedure TTaskListForm.FormAfterMonitorDpiChanged(Sender: TObject;
  OldDPI, NewDPI: Integer);
begin
  ApplyDpiMetrics;
end;

procedure TTaskListForm.ApplyDpiMetrics;
var
  LRowHeight: Integer;
begin
  LRowHeight := UiScaleFor(Self, LIST_ROW_HEIGHT);
  if (FListImages <> nil) and (FListImages.Height <> LRowHeight) then
    FListImages.Height := LRowHeight;
  LayoutDashboard;
  AdjustListColumns;
  PositionStateBox;
  if lvTasks <> nil then
    lvTasks.Invalidate;
  if pnlStatsArea <> nil then
    pnlStatsArea.Invalidate;
  if pnlFeedback <> nil then
    pnlFeedback.Invalidate;
  if sbStatus <> nil then
    sbStatus.Invalidate;
end;

procedure TTaskListForm.LayoutDashboard;
var
  LDPI, LCardsWidth, LCardWidth, LLeft, LTop, LHeight, LGap: Integer;
begin
  if (pnlStatsArea = nil) or (cardTotal = nil) or (cardAverage = nil) or
    (cardRecent = nil) then
    Exit;
  LDPI := UiGetDPI(Self);
  LLeft := UiScalePx(24, LDPI);
  LTop := UiScalePx(6, LDPI);
  LHeight := UiScalePx(116, LDPI);
  LGap := UiScalePx(14, LDPI);
  LCardsWidth := pnlStatsArea.ClientWidth - UiScalePx(48, LDPI);
  if LCardsWidth < UiScalePx(300, LDPI) then
    Exit;
  LCardWidth := (LCardsWidth - 2 * LGap) div 3;
  if LCardWidth < UiScalePx(120, LDPI) then
    LCardWidth := UiScalePx(120, LDPI);
  cardTotal.SetBounds(LLeft, LTop, LCardWidth, LHeight);
  cardAverage.SetBounds(LLeft + LCardWidth + LGap, LTop, LCardWidth, LHeight);
  cardRecent.SetBounds(LLeft + 2 * (LCardWidth + LGap), LTop, LCardWidth,
    LHeight);
  lblCardTotalValue.Width := LCardWidth - UiScalePx(36, LDPI);
  lblCardAverageValue.Width := LCardWidth - UiScalePx(36, LDPI);
  lblCardRecentValue.Width := LCardWidth - UiScalePx(36, LDPI);

  if (pnlBodyHost <> nil) and (pnlContent <> nil) then
    pnlContent.SetBounds(LLeft, LTop,
      Max(UiScalePx(320, LDPI), pnlBodyHost.ClientWidth -
        UiScalePx(48, LDPI)),
      Max(UiScalePx(200, LDPI), pnlBodyHost.ClientHeight -
        UiScalePx(12, LDPI)));
  LayoutInner;
end;

procedure TTaskListForm.LayoutInner;
var
  LDPI, LPad, LInnerWidth, LTop, LMessageRight, LMinWidth, LButtonMargin: Integer;
begin
  if (pnlContent = nil) or (pnlToolbar = nil) or (pnlActions = nil) or
    (pnlFeedback = nil) or (pnlTableArea = nil) then
    Exit;
  LDPI := UiGetDPI(Self);
  LPad := UiScalePx(8, LDPI);
  LMinWidth := UiScalePx(200, LDPI);
  LInnerWidth := Max(LMinWidth, pnlContent.ClientWidth - UiScalePx(16, LDPI));
  pnlToolbar.SetBounds(LPad, UiScalePx(8, LDPI), LInnerWidth,
    UiScalePx(50, LDPI));
  pnlActions.SetBounds(LPad, UiScalePx(58, LDPI), LInnerWidth,
    UiScalePx(44, LDPI));
  pnlFeedback.SetBounds(LPad, UiScalePx(102, LDPI), LInnerWidth,
    UiScalePx(110, LDPI));
  LTop := UiScalePx(102, LDPI);
  if pnlFeedback.Visible then
    LTop := LTop + pnlFeedback.Height;
  pnlTableArea.SetBounds(LPad, LTop, LInnerWidth,
    Max(UiScalePx(80, LDPI), pnlContent.ClientHeight - LTop -
      UiScalePx(6, LDPI)));
  if pnlTableHeader <> nil then
    pnlTableHeader.SetBounds(UiScalePx(14, LDPI), 0,
      Max(UiScalePx(120, LDPI), pnlTableArea.ClientWidth -
        UiScalePx(28, LDPI)), UiScalePx(38, LDPI));
  if pnlTableBody <> nil then
    pnlTableBody.SetBounds(UiScalePx(14, LDPI), UiScalePx(38, LDPI),
      Max(UiScalePx(120, LDPI), pnlTableArea.ClientWidth -
        UiScalePx(28, LDPI)),
      Max(UiScalePx(60, LDPI), pnlTableArea.ClientHeight -
        UiScalePx(44, LDPI)));
  if cardFeedback <> nil then
  begin
    cardFeedback.SetBounds(LPad, UiScalePx(4, LDPI),
      Max(UiScalePx(100, LDPI), pnlFeedback.ClientWidth -
        UiScalePx(16, LDPI)),
      Max(UiScalePx(40, LDPI), pnlFeedback.ClientHeight -
        UiScalePx(8, LDPI)));
    if (btnFeedbackRefresh <> nil) and (btnFeedbackRetry <> nil) then
    begin
      LButtonMargin := UiScalePx(18, LDPI);
      btnFeedbackRefresh.Left := cardFeedback.ClientWidth - LButtonMargin -
        btnFeedbackRefresh.Width;
      btnFeedbackRetry.Left := btnFeedbackRefresh.Left - UiScalePx(10, LDPI) -
        btnFeedbackRetry.Width;
      btnFeedbackRefresh.Top := (cardFeedback.ClientHeight -
        btnFeedbackRefresh.Height) div 2;
      btnFeedbackRetry.Top := btnFeedbackRefresh.Top;
      LMessageRight := btnFeedbackRefresh.Left - UiScalePx(12, LDPI);
      if btnFeedbackRetry.Visible then
        LMessageRight := btnFeedbackRetry.Left - UiScalePx(12, LDPI);
      if lblFeedbackTitle <> nil then
        lblFeedbackTitle.Width := Max(LMinWidth, LMessageRight -
          lblFeedbackTitle.Left);
      if lblFeedbackMessage <> nil then
        lblFeedbackMessage.Width := Max(LMinWidth, LMessageRight -
          lblFeedbackMessage.Left);
    end;
  end;
  AdjustListColumns;
  PositionStateBox;
end;

procedure TTaskListForm.HandleListRefreshStarted;
begin
  if FStatsPresenter <> nil then
    FStatsPresenter.Retry;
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

procedure TTaskListForm.btnStatsRetryClick(Sender: TObject);
begin
  if FStatsPresenter <> nil then
    FStatsPresenter.Retry;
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
  begin
    UpdateActionButtons;
    lvTasks.Invalidate;
  end;
end;

procedure TTaskListForm.lvTasksCustomDrawItem(Sender: TCustomListView;
  Item: TListItem; State: TCustomDrawState; var DefaultDraw: Boolean);
var
  LCanvas: TCanvas;
  LRowRect, LTextRect, LPillRect: TRect;
  LDPI, LX, LWidth, LPillHeight, LPillWidth, LPadX: Integer;
  LSelected: Boolean;
  LText: string;
  LFillColor, LPillColor, LPillTextColor: TColor;
begin
  DefaultDraw := False;
  if (Sender = nil) or (Item = nil) then
    Exit;
  if not ListView_GetItemRect(Sender.Handle, Item.Index, LRowRect,
    LVIR_BOUNDS) then
    Exit;

  LDPI := UiGetDPI(Self);
  LCanvas := Sender.Canvas;
  LRowRect.Left := 0;
  LRowRect.Right := Sender.ClientWidth;
  LSelected := Item.Selected or (cdsSelected in State);

  LCanvas.Brush.Style := bsSolid;
  if LSelected then
    LFillColor := UI_COLOR_PRIMARY_SOFT
  else if cdsHot in State then
    LFillColor := UI_COLOR_SOFT_SLATE
  else
    LFillColor := clWhite;
  LCanvas.Brush.Color := LFillColor;
  LCanvas.FillRect(LRowRect);
  if LSelected then
  begin
    LCanvas.Brush.Color := UI_COLOR_PRIMARY;
    LCanvas.FillRect(Rect(LRowRect.Left, LRowRect.Top,
      LRowRect.Left + Max(1, UiScalePx(3, LDPI)), LRowRect.Bottom));
  end;

  LCanvas.Pen.Style := psSolid;
  LCanvas.Pen.Color := UI_COLOR_BORDER;
  LCanvas.Pen.Width := Max(1, UiScalePx(1, LDPI));
  LCanvas.MoveTo(UiScalePx(14, LDPI), LRowRect.Bottom - 1);
  LCanvas.LineTo(Sender.ClientWidth - UiScalePx(14, LDPI),
    LRowRect.Bottom - 1);
  LCanvas.Brush.Style := bsClear;

  LX := 0;

  // ID column (identity)
  LWidth := lvTasks.Columns[0].Width;
  LCanvas.Font.Name := 'Segoe UI';
  LCanvas.Font.Height := -UiScalePx(12, LDPI);
  LCanvas.Font.Style := [];
  LCanvas.Font.Color := UI_COLOR_SECONDARY;
  LText := Item.Caption;
  LTextRect := Rect(LX + UiScalePx(14, LDPI), LRowRect.Top,
    LX + LWidth - UiScalePx(6, LDPI), LRowRect.Bottom);
  LCanvas.TextRect(LTextRect, LText,
    [tfLeft, tfVerticalCenter, tfSingleLine, tfEndEllipsis]);

  // Title column
  LX := LX + LWidth;
  LWidth := lvTasks.Columns[1].Width;
  LCanvas.Font.Height := -UiScalePx(13, LDPI);
  LCanvas.Font.Color := UI_COLOR_TEXT;
  if Item.SubItems.Count > 0 then
    LText := Item.SubItems[0]
  else
    LText := '';
  LTextRect := Rect(LX + UiScalePx(12, LDPI), LRowRect.Top,
    LX + LWidth - UiScalePx(10, LDPI), LRowRect.Bottom);
  LCanvas.TextRect(LTextRect, LText,
    [tfLeft, tfVerticalCenter, tfSingleLine, tfEndEllipsis]);

  // Priority column (raw integer, no artificial 1..5 scale)
  LX := LX + LWidth;
  LWidth := lvTasks.Columns[2].Width;
  LCanvas.Font.Height := -UiScalePx(12, LDPI);
  LCanvas.Font.Color := UI_COLOR_TEXT;
  if Item.SubItems.Count > 1 then
    LText := Item.SubItems[1]
  else
    LText := '';
  LTextRect := Rect(LX + UiScalePx(12, LDPI), LRowRect.Top,
    LX + LWidth - UiScalePx(8, LDPI), LRowRect.Bottom);
  LCanvas.TextRect(LTextRect, LText,
    [tfLeft, tfVerticalCenter, tfSingleLine, tfEndEllipsis]);

  // Status pill: draw with VCL Canvas objects and keep the text background
  // transparent so no white box appears behind the label on any row state.
  LX := LX + LWidth;
  if Item.SubItems.Count > 2 then
    LText := Item.SubItems[2]
  else
    LText := '';
  if LText = 'Concluída' then
  begin
    LPillColor := UI_COLOR_GREEN_BG;
    LPillTextColor := UI_COLOR_GREEN_TEXT;
  end
  else
  begin
    LPillColor := UI_COLOR_AMBER_BG;
    LPillTextColor := UI_COLOR_AMBER_TEXT;
  end;
  LPillHeight := Max(1, UiScalePx(26, LDPI));
  LPillWidth := Max(1, UiScalePx(110, LDPI));
  LPadX := UiScalePx(12, LDPI);
  LPillRect := Rect(LX + LPadX,
    LRowRect.Top + (LRowRect.Height - LPillHeight) div 2,
    LX + LPadX + LPillWidth,
    LRowRect.Top + (LRowRect.Height - LPillHeight) div 2 + LPillHeight);
  if LPillRect.Right > Sender.ClientWidth - UiScalePx(8, LDPI) then
    LPillRect.Right := Sender.ClientWidth - UiScalePx(8, LDPI);
  if LPillRect.Right <= LPillRect.Left then
    Exit;

  LCanvas.Refresh;
  LCanvas.Brush.Style := bsSolid;
  LCanvas.Brush.Color := LPillColor;
  LCanvas.Pen.Style := psSolid;
  LCanvas.Pen.Color := LPillColor;
  LCanvas.Pen.Width := Max(1, UiScalePx(1, LDPI));
  LCanvas.RoundRect(LPillRect.Left, LPillRect.Top, LPillRect.Right,
    LPillRect.Bottom, LPillHeight, LPillHeight);

  LCanvas.Refresh;
  LCanvas.Brush.Style := bsClear;
  LCanvas.Font.Name := 'Segoe UI';
  LCanvas.Font.Height := -UiScalePx(11, LDPI);
  LCanvas.Font.Style := [fsBold];
  LCanvas.Font.Color := LPillTextColor;
  Winapi.Windows.SetBkMode(LCanvas.Handle, TRANSPARENT);
  LCanvas.TextRect(LPillRect, LText,
    [tfCenter, tfVerticalCenter, tfSingleLine, tfEndEllipsis]);
  LCanvas.Refresh;
  LCanvas.Brush.Style := bsClear;
end;

procedure TTaskListForm.lvTasksCustomDrawSubItem(Sender: TCustomListView;
  Item: TListItem; SubItem: Integer; State: TCustomDrawState;
  var DefaultDraw: Boolean);
begin
  // The whole row, including subitems, is painted by OnCustomDrawItem.
  DefaultDraw := False;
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
  LDPI, LWidth, LColId, LColPriority, LColStatus, LGap: Integer;
begin
  if (lvTasks = nil) or (lvTasks.Columns.Count < 4) then
    Exit;
  LDPI := UiGetDPI(Self);
  // Leave a small right margin so a vertical scrollbar never forces a
  // horizontal scrollbar on the task table.
  LColId := UiScalePx(64, LDPI);
  LColPriority := UiScalePx(130, LDPI);
  LColStatus := UiScalePx(130, LDPI);
  LGap := UiScalePx(20, LDPI);
  LWidth := lvTasks.ClientWidth - LColId - LColPriority - LColStatus - LGap;
  if LWidth < UiScalePx(180, LDPI) then
    LWidth := UiScalePx(180, LDPI);
  lvTasks.Columns[0].Width := LColId;
  lvTasks.Columns[1].Width := LWidth;
  lvTasks.Columns[2].Width := LColPriority;
  lvTasks.Columns[3].Width := LColStatus;
  if pnlTableHeader <> nil then
  begin
    lblColId.Left := UiScalePx(14, LDPI);
    lblColTitle.Left := LColId + UiScalePx(12, LDPI);
    lblColPriority.Left := LColId + LWidth + UiScalePx(12, LDPI);
    lblColStatus.Left := LColId + LWidth + LColPriority +
      UiScalePx(12, LDPI);
  end;
end;

procedure TTaskListForm.lvTasksResize(Sender: TObject);
begin
  AdjustListColumns;
end;

procedure TTaskListForm.ApplyConnectionStatus(const AText: string;
  const AColor: TColor);
begin
  lblConnectionStatus.Caption := AText;
  lblConnectionStatus.Font.Color := AColor;
  if AColor = UI_COLOR_GREEN then
    UiSetIconImage(iconConnection, ikCheck, UI_COLOR_GREEN, clNone, 4)
  else if AColor = UI_COLOR_RED then
    UiSetIconImage(iconConnection, ikError, UI_COLOR_RED, clNone, 4)
  else
    UiSetIconImage(iconConnection, ikRefresh, UI_COLOR_SECONDARY, clNone, 4);
end;

procedure TTaskListForm.ConfigureState(const ATitle, AMessage: string;
  const AAction: TTaskListAction; const AShowAction: Boolean);
begin
  FStateAction := AAction;
  lblStateTitle.Caption := ATitle;
  lblStateMessage.Caption := AMessage;
  case AAction of
    tlaRetry:
      begin
        btnStateAction.Caption := 'Tentar novamente';
        btnStateAction.ImageIndex := UiIconImageIndex(ikRefresh);
        UiSetIconImage(iconState, ikError, UI_COLOR_RED,
          UI_COLOR_RED_BG, 10);
      end;
    tlaNewTask:
      begin
        btnStateAction.Caption := 'Nova tarefa';
        btnStateAction.ImageIndex := UiIconImageIndex(ikPlus);
        UiSetIconImage(iconState, ikEmpty, UI_COLOR_SECONDARY,
          UI_COLOR_TABLE_HEADER, 10);
      end;
  else
    begin
      btnStateAction.Caption := '';
      btnStateAction.ImageIndex := -1;
      UiSetIconImage(iconState, ikTotal, UI_COLOR_PRIMARY,
        UI_COLOR_PRIMARY_SOFT, 10);
    end;
  end;
  btnStateAction.Visible := AShowAction;
  btnStateAction.Enabled := AShowAction and (not FBusy);
  if pnlTableHeader <> nil then
    pnlTableHeader.Visible := False;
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
  ApplyConnectionStatus('Carregando...', UI_COLOR_SECONDARY);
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
  if pnlTableHeader <> nil then
    pnlTableHeader.Visible := True;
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
  lvTasks.Invalidate;
  ApplyConnectionStatus('Conectado', UI_COLOR_GREEN);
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
  ApplyConnectionStatus('Conectado', UI_COLOR_GREEN);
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
  ApplyConnectionStatus('Serviço indisponível', UI_COLOR_RED);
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
  LayoutInner;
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
  LayoutInner;
  UpdateActionButtons;
end;

procedure TTaskListForm.ApplyStatsLoading;
begin
  pnlStatsError.Visible := False;
  lblCardTotalValue.Caption := STATS_PLACEHOLDER;
  lblCardAverageValue.Caption := STATS_PLACEHOLDER;
  lblCardAverageValue.Font.Size := 20;
  lblCardRecentValue.Caption := STATS_PLACEHOLDER;
  LayoutDashboard;
end;

procedure TTaskListForm.ApplyStatisticsDisplay(
  const ADisplay: TStatisticsDisplay);
begin
  pnlStatsError.Visible := False;
  lblCardTotalValue.Caption := ADisplay.TotalTasksText;
  lblCardAverageValue.Caption := ADisplay.AveragePendingPriorityText;
  if Pos('Indisponível', ADisplay.AveragePendingPriorityText) > 0 then
    lblCardAverageValue.Font.Size := 12
  else
    lblCardAverageValue.Font.Size := 20;
  lblCardRecentValue.Caption := ADisplay.RecentlyCompletedLast7DaysText;
  btnStatsRetry.Enabled := False;
  LayoutDashboard;
end;

procedure TTaskListForm.ApplyStatsError(const AMessage: string);
begin
  lblCardTotalValue.Caption := STATS_PLACEHOLDER;
  lblCardAverageValue.Caption := STATS_PLACEHOLDER;
  lblCardAverageValue.Font.Size := 20;
  lblCardRecentValue.Caption := STATS_PLACEHOLDER;
  lblStatsError.Caption := 'Não foi possível carregar as estatísticas. ' +
    AMessage;
  pnlStatsError.Visible := True;
  btnStatsRetry.Enabled := not FStatsBusy;
  LayoutDashboard;
end;

procedure TTaskListForm.ApplyStatsBusy(const ABusy: Boolean);
begin
  FStatsBusy := ABusy;
  btnStatsRetry.Enabled := (not ABusy) and pnlStatsError.Visible;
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
  lvTasks.Invalidate;
  UpdateActionButtons;
end;

function TTaskListForm.ConfirmTaskDelete(const ATaskId: Integer;
  const ATitle: string): Boolean;
var
  LConfirmForm: TTaskConfirmForm;
begin
  if Assigned(FConfirmTaskDeletion) then
    Exit(FConfirmTaskDeletion(ATaskId, ATitle));
  LConfirmForm := TTaskConfirmForm.Create(Self);
  try
    Result := LConfirmForm.ConfirmDelete(ATaskId, ATitle);
  finally
    LConfirmForm.Free;
  end;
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
