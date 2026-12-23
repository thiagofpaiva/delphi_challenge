/// <summary>
///   Presenter for the statistics view (F04). Requests fresh aggregate data
///   from the service every time the view opens or the operator retries,
///   formats the numeric/null average without local recomputation and never
///   touches a detached view after the form closes.
/// </summary>
unit TaskManager.Client.TaskStatisticsPresenter;

interface

uses
  System.SysUtils,
  TaskManager.Client.Types,
  TaskManager.Client.Ports,
  TaskManager.Client.Views;

type
  TTaskStatisticsPresenter = class
  private
    FView: TTaskStatisticsView;
    FTaskApi: ITaskApi;
    FExecutor: IAsyncExecutor;
    FToken: ILifetimeToken;
    FBusy: Boolean;
    FOperationSeed: Integer;
    procedure StartLoad;
  public
    /// <summary>
    ///     AView is borrowed and must outlive the presenter until Deactivate is
    ///     called; the form stops callbacks before freeing the view adapter.
    /// </summary>
    constructor Create(const AView: TTaskStatisticsView; const ATaskApi: ITaskApi;
      const AExecutor: IAsyncExecutor);
    destructor Destroy; override;
    procedure LoadStatistics;
    procedure Retry;
    /// <summary>Closes the view; a pending request is ignored after detach.</summary>
    procedure Close;
    procedure Deactivate;
    property IsBusy: Boolean read FBusy;
  end;

implementation

uses
  TaskManager.Client.ErrorMessages,
  TaskManager.Client.StatisticsDisplay;

constructor TTaskStatisticsPresenter.Create(const AView: TTaskStatisticsView;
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
  FOperationSeed := 0;
end;

destructor TTaskStatisticsPresenter.Destroy;
begin
  Deactivate;
  inherited Destroy;
end;

procedure TTaskStatisticsPresenter.Deactivate;
begin
  if FToken <> nil then
    FToken.Invalidate;
  FView := nil;
  Inc(FOperationSeed);
  FBusy := False;
end;

procedure TTaskStatisticsPresenter.LoadStatistics;
begin
  if (FView = nil) or FBusy then
    Exit;
  StartLoad;
end;

procedure TTaskStatisticsPresenter.Retry;
begin
  // A refresh (manual or after a mutation) must never be discarded just
  // because an older statistics request is still in flight: start a new
  // operation seed so the stale completion is ignored when it arrives.
  if FView = nil then
    Exit;
  StartLoad;
end;

procedure TTaskStatisticsPresenter.Close;
begin
  if FView <> nil then
    FView.CloseView;
end;

procedure TTaskStatisticsPresenter.StartLoad;
var
  LOperationId: Integer;
  LToken: ILifetimeToken;
  LTaskApi: ITaskApi;
  LSuccess: Boolean;
  LStatistics: TTaskStatistics;
  LErrorMessage: string;
begin
  FBusy := True;
  Inc(FOperationSeed);
  LOperationId := FOperationSeed;
  LToken := FToken;
  LTaskApi := FTaskApi;

  FView.SetBusy(True);
  FView.ShowLoading;

  try
    FExecutor.Run(
      procedure
      begin
        LSuccess := False;
        LStatistics.TotalTasks := 0;
        LStatistics.AveragePendingPriority := 0;
        LStatistics.HasAveragePendingPriority := False;
        LStatistics.RecentlyCompletedLast7Days := 0;
        LErrorMessage := '';
        try
          LStatistics := LTaskApi.GetStatistics;
          LSuccess := True;
        except
          on E: Exception do
            LErrorMessage := SafeOperationErrorMessage(E);
        end;
      end,
      procedure
      var
        LDisplay: TStatisticsDisplay;
      begin
        if (not LToken.IsAlive) or (LOperationId <> FOperationSeed) or
          (FView = nil) then
          Exit;
        FBusy := False;
        if LSuccess then
        begin
          LDisplay := BuildStatisticsDisplay(LStatistics);
          FView.ShowStatistics(LDisplay);
        end
        else
          FView.ShowError(LErrorMessage);
        FView.SetBusy(False);
      end);
  except
    on E: Exception do
    begin
      if (LToken.IsAlive) and (LOperationId = FOperationSeed) and
        (FView <> nil) then
      begin
        FBusy := False;
        FView.ShowError(SafeOperationErrorMessage(E));
        FView.SetBusy(False);
      end;
    end;
  end;
end;

end.
