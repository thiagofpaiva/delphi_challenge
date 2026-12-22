/// <summary>
///   Modal statistics form (F04). Loads current aggregates from the service on
///   open, presents total tasks, the pending-priority average (or an explicit
///   unavailable message when the service returns null) and the number of
///   tasks completed in the last seven days. Closing returns to the task list
///   without changing or persisting task data locally.
/// </summary>
unit TaskManager.Client.TaskStatisticsForm;

interface

uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.ExtCtrls,
  Vcl.StdCtrls,
  TaskManager.Client.Types,
  TaskManager.Client.Ports,
  TaskManager.Client.StatisticsDisplay,
  TaskManager.Client.Views,
  TaskManager.Client.TaskStatisticsPresenter;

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
    pnlDivider: TPanel;
    pnlButtons: TPanel;
    btnClose: TButton;
    pnlBody: TPanel;
    pnlStats: TPanel;
    lblTotalCaption: TLabel;
    lblTotalValue: TLabel;
    lblAverageCaption: TLabel;
    lblAverageValue: TLabel;
    lblRecentCaption: TLabel;
    lblRecentValue: TLabel;
    lblFootnote: TLabel;
    pnlState: TPanel;
    pnlStateBox: TPanel;
    lblStateTitle: TLabel;
    lblStateMessage: TLabel;
    btnStateAction: TButton;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure btnCloseClick(Sender: TObject);
    procedure btnStateActionClick(Sender: TObject);
  private
    FPresenter: TTaskStatisticsPresenter;
    FViewAdapter: TTaskStatisticsViewAdapter;
    FTaskApi: ITaskApi;
    FExecutor: IAsyncExecutor;
    FInitialized: Boolean;
    FBusy: Boolean;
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
  end;
end;

procedure TTaskStatisticsForm.btnCloseClick(Sender: TObject);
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
  btnStateAction.Caption := 'Tentar novamente';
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
  // Closing a read-only view is always allowed, even while loading.
  btnClose.Enabled := True;
  btnStateAction.Enabled := (not ABusy) and btnStateAction.Visible;
end;

procedure TTaskStatisticsForm.ApplyClose;
begin
  ModalResult := mrCancel;
end;

end.
