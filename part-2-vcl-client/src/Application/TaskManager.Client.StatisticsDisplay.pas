/// <summary>
///   Formats the statistics returned by the service for display. The service
///   remains the single source of truth: the client never recomputes totals,
///   averages or recent-completion counts locally. A null average is rendered
///   with an explicit unavailable text, never as zero.
/// </summary>
unit TaskManager.Client.StatisticsDisplay;

interface

uses
  System.SysUtils,
  TaskManager.Client.Types;

type
  TStatisticsDisplay = record
    TotalTasksText: string;
    AveragePendingPriorityText: string;
    RecentlyCompletedLast7DaysText: string;
  end;

const
  AVERAGE_PENDING_PRIORITY_UNAVAILABLE_TEXT =
    'Indisponível (não há tarefas pendentes)';

function BuildStatisticsDisplay(const AStatistics: TTaskStatistics): TStatisticsDisplay;

implementation

function BuildStatisticsDisplay(const AStatistics: TTaskStatistics): TStatisticsDisplay;
var
  LFormat: TFormatSettings;
begin
  LFormat := TFormatSettings.Create;
  LFormat.DecimalSeparator := ',';
  LFormat.ThousandSeparator := #0;

  Result.TotalTasksText := IntToStr(AStatistics.TotalTasks);
  if AStatistics.HasAveragePendingPriority then
    Result.AveragePendingPriorityText := FormatFloat('0.####',
      AStatistics.AveragePendingPriority, LFormat)
  else
    Result.AveragePendingPriorityText :=
      AVERAGE_PENDING_PRIORITY_UNAVAILABLE_TEXT;
  Result.RecentlyCompletedLast7DaysText :=
    IntToStr(AStatistics.RecentlyCompletedLast7Days);
end;

end.
