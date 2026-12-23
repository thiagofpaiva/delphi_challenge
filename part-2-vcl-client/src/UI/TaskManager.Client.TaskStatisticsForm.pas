/// <summary>
///   Modal statistics view (F04), restyled with the same card language as the
///   dashboard. Loads fresh aggregates from the service on open/retry,
///   presents total tasks, pending-priority average (number or explicit
///   unavailable text) and recently completed count, with error/retry and
///   return to the list. No local persistence or metric recomputation.
/// </summary>
unit TaskManager.Client.TaskStatisticsForm;

interface

uses
  Winapi.Windows,
  Winapi.Messages,
  System.SysUtils,
  System.Classes,
  System.Math,
  System.UITypes,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.ExtCtrls,
  Vcl.StdCtrls,
  Vcl.ImgList,
  TaskManager.Client.Types,
  TaskManager.Client.Ports,
  TaskManager.Client.StatisticsDisplay,
  TaskManager.Client.Views,
  TaskManager.Client.TaskStatisticsPresenter,
  TaskManager.Client.Ui.Controls;

type
  TTaskStatisticsForm = class;

  TTaskStatisticsViewAdapter = class(TTaskStatisticsView)
  private
    FForm: TTaskStatisticsForm;
  public
    constructor Create(AForm: TTaskStatisticsForm);
    procedure ShowLoading; override;
    procedure ShowStatistics(const ADisplay: TStatisticsDisplay); override;
    procedure ShowError(const AMessage: string); override;
    procedure SetBusy(const ABusy: Boolean); override;
    procedure CloseView; override;
  end;

  TTaskStatisticsForm = class(TForm)
    pnlHeader: TPanel;
    lblTitle: TLabel;
    lblSubtitle: TLabel;
    btnModalClose: TButton;
    pnlBody: TPanel;
    pnlStats: TPanel;
    cardTotalStats: TPanel;
    iconTotalStats: TImage;
    lblTotalCaption: TLabel;
    lblTotalValue: TStaticText;
    cardAverageStats: TPanel;
    iconAverageStats: TImage;
    lblAverageCaption: TLabel;
    lblAverageValue: TStaticText;
    cardRecentStats: TPanel;
    iconRecentStats: TImage;
    lblRecentCaption: TLabel;
    lblRecentValue: TStaticText;
    lblFootnote: TLabel;
    pnlState: TPanel;
    pnlStateBox: TPanel;
    iconStateStats: TImage;
    lblStateTitle: TStaticText;
    lblStateMessage: TStaticText;
    btnStateAction: TButton;
    pnlButtons: TPanel;
    pnlDivider: TPanel;
    btnClose: TButton;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word;
      Shift: TShiftState);
    procedure FormPaint(Sender: TObject);
    procedure btnCloseClick(Sender: TObject);
    procedure btnModalCloseClick(Sender: TObject);
    procedure btnStateActionClick(Sender: TObject);
  private
    FPresenter: TTaskStatisticsPresenter;
    FViewAdapter: TTaskStatisticsViewAdapter;
    FTaskApi: ITaskApi;
    FExecutor: IAsyncExecutor;
    FInitialized: Boolean;
    FBusy: Boolean;
    FButtonImages: TImageList;
    procedure ApplyLoading;
    procedure ApplyStatistics(const ADisplay: TStatisticsDisplay);
    procedure ApplyError(const AMessage: string);
    procedure ApplyBusy(const ABusy: Boolean);
    procedure ApplyClose;
  public
    procedure Initialize(const ATaskApi: ITaskApi;
      const AExecutor: IAsyncExecutor);
  end;

implementation

{$R *.dfm}

{ TTaskStatisticsViewAdapter }

constructor TTaskStatisticsViewAdapter.Create(AForm: TTaskStatisticsForm);
begin
  inherited Create;
  FForm := AForm;
end;

procedure TTaskStatisticsViewAdapter.ShowLoading;
begin
  FForm.ApplyLoading;
end;

procedure TTaskStatisticsViewAdapter.ShowStatistics(
  const ADisplay: TStatisticsDisplay);
begin
  FForm.ApplyStatistics(ADisplay);
end;

procedure TTaskStatisticsViewAdapter.ShowError(const AMessage: string);
begin
  FForm.ApplyError(AMessage);
end;

procedure TTaskStatisticsViewAdapter.SetBusy(const ABusy: Boolean);
begin
  FForm.ApplyBusy(ABusy);
end;

procedure TTaskStatisticsViewAdapter.CloseView;
begin
  FForm.ApplyClose;
end;

{ TTaskStatisticsForm }

procedure TTaskStatisticsForm.FormCreate(Sender: TObject);
begin
  FPresenter := nil;
  FViewAdapter := nil;
  FTaskApi := nil;
  FExecutor := nil;
  FInitialized := False;
  FBusy := False;
  FButtonImages := TImageList.Create(Self);
  UiInitIconImageList(FButtonImages, 16, UI_COLOR_TEXT);
  btnModalClose.Font.Color := UI_COLOR_TEXT;
  btnClose.Font.Color := UI_COLOR_TEXT;
  btnStateAction.Font.Style := [fsBold];
  btnStateAction.Font.Color := UI_COLOR_TEXT;
  btnStateAction.Images := FButtonImages;
  btnStateAction.ImageIndex := UiIconImageIndex(ikRefresh);
  UiSetIconImage(iconTotalStats, ikTotal, UI_COLOR_PRIMARY, clNone, 4);
  UiSetIconImage(iconAverageStats, ikAverage, UI_COLOR_AMBER, clNone, 4);
  UiSetIconImage(iconRecentStats, ikRecent, UI_COLOR_GREEN, clNone, 4);
  UiSetIconImage(iconStateStats, ikTotal, UI_COLOR_PRIMARY,
    UI_COLOR_PRIMARY_SOFT, 16);
end;

procedure TTaskStatisticsForm.Initialize(const ATaskApi: ITaskApi;
  const AExecutor: IAsyncExecutor);
begin
  if FPresenter <> nil then
    Exit;
  FTaskApi := ATaskApi;
  FExecutor := AExecutor;
  FViewAdapter := TTaskStatisticsViewAdapter.Create(Self);
  FPresenter := TTaskStatisticsPresenter.Create(FViewAdapter, FTaskApi,
    FExecutor);
end;

procedure TTaskStatisticsForm.FormDestroy(Sender: TObject);
begin
  Screen.Cursor := crDefault;
  if FPresenter <> nil then
    FPresenter.Deactivate;
  FreeAndNil(FPresenter);
  FreeAndNil(FViewAdapter);
  FTaskApi := nil;
  FExecutor := nil;
end;

procedure TTaskStatisticsForm.FormShow(Sender: TObject);
begin
  if not FInitialized then
  begin
    FInitialized := True;
    if FPresenter <> nil then
      FPresenter.LoadStatistics;
    if btnClose.CanFocus then
      btnClose.SetFocus;
  end;
end;

procedure TTaskStatisticsForm.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if Key = VK_ESCAPE then
  begin
    if FPresenter <> nil then
      FPresenter.Close;
    Key := 0;
  end;
end;

procedure TTaskStatisticsForm.FormPaint(Sender: TObject);
begin
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Color := UI_COLOR_CARD_BORDER;
  Canvas.Pen.Width := Max(1, UiScaleFor(Self, 1));
  Canvas.Brush.Style := bsClear;
  Canvas.Rectangle(0, 0, ClientWidth, ClientHeight);
end;

procedure TTaskStatisticsForm.btnCloseClick(Sender: TObject);
begin
  if FPresenter <> nil then
    FPresenter.Close
  else
    ModalResult := mrCancel;
end;

procedure TTaskStatisticsForm.btnModalCloseClick(Sender: TObject);
begin
  if FPresenter <> nil then
    FPresenter.Close
  else
    ModalResult := mrCancel;
end;

procedure TTaskStatisticsForm.btnStateActionClick(Sender: TObject);
begin
  if FPresenter <> nil then
    FPresenter.Retry;
end;

procedure TTaskStatisticsForm.ApplyLoading;
begin
  pnlStats.Visible := False;
  pnlState.Visible := True;
  lblStateTitle.Caption := 'Carregando estatísticas...';
  lblStateMessage.Caption := 'Aguarde a resposta do serviço.';
  UiSetIconImage(iconStateStats, ikTotal, UI_COLOR_PRIMARY,
    UI_COLOR_PRIMARY_SOFT, 16);
  btnStateAction.Visible := False;
  btnStateAction.Enabled := False;
end;

procedure TTaskStatisticsForm.ApplyStatistics(
  const ADisplay: TStatisticsDisplay);
begin
  pnlState.Visible := False;
  pnlStats.Visible := True;
  lblTotalValue.Caption := ADisplay.TotalTasksText;
  lblAverageValue.Caption := ADisplay.AveragePendingPriorityText;
  if Pos('Indisponível', ADisplay.AveragePendingPriorityText) > 0 then
    lblAverageValue.Font.Size := 12
  else
    lblAverageValue.Font.Size := 20;
  lblRecentValue.Caption := ADisplay.RecentlyCompletedLast7DaysText;
  btnStateAction.Visible := False;
end;

procedure TTaskStatisticsForm.ApplyError(const AMessage: string);
begin
  pnlStats.Visible := False;
  pnlState.Visible := True;
  lblStateTitle.Caption := 'Não foi possível carregar as estatísticas';
  lblStateMessage.Caption := 'Não foi possível obter as estatísticas. ' +
    AMessage;
  UiSetIconImage(iconStateStats, ikError, UI_COLOR_RED, UI_COLOR_RED_BG, 16);
  btnStateAction.Caption := 'Tentar novamente';
  btnStateAction.ImageIndex := UiIconImageIndex(ikRefresh);
  btnStateAction.Visible := True;
  btnStateAction.Enabled := not FBusy;
end;

procedure TTaskStatisticsForm.ApplyBusy(const ABusy: Boolean);
begin
  FBusy := ABusy;
  if ABusy then
    Screen.Cursor := crHourGlass
  else
    Screen.Cursor := crDefault;
  btnClose.Enabled := True;
  btnModalClose.Enabled := True;
  btnStateAction.Enabled := (not ABusy) and btnStateAction.Visible;
end;

procedure TTaskStatisticsForm.ApplyClose;
begin
  ModalResult := mrCancel;
end;

end.
