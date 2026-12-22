/// <summary>
///   UI- and transport-independent types shared by the VCL client (F02).
///   The client treats the service as the single source of truth and keeps
///   tasks only in memory for display.
/// </summary>
unit TaskManager.Client.Types;

interface

uses
  System.SysUtils;

type
  TClientTaskStatus = (ctsPending, ctsCompleted);

  /// <summary>Task representation as returned by GET/POST /api/v1/tasks.</summary>
  TTaskItem = record
    Id: Integer;
    Title: string;
    Priority: Integer;
    Status: TClientTaskStatus;
    /// <summary>UTC timestamp of the latest COMPLETED transition.</summary>
    CompletedAtUtc: TDateTime;
    HasCompletedAt: Boolean;
  end;

  TTaskItems = TArray<TTaskItem>;

  /// <summary>Aggregate task statistics returned by GET /api/v1/statistics.</summary>
  TTaskStatistics = record
    TotalTasks: Integer;
    /// <summary>Valid only when HasAveragePendingPriority is True.</summary>
    AveragePendingPriority: Double;
    HasAveragePendingPriority: Boolean;
    RecentlyCompletedLast7Days: Integer;
  end;

  TValidationIssue = record
    FieldName: string;
    Message: string;
  end;

  TValidationIssues = TArray<TValidationIssue>;

  /// <summary>Focus target requested by the entry presenter.</summary>
  TTaskEntryFocus = (tefTitle, tefPriority, tefSave);

function TaskStatusToApiString(const AStatus: TClientTaskStatus): string;
function TryParseTaskStatus(const AValue: string;
  out AStatus: TClientTaskStatus): Boolean;
function TaskStatusDisplayName(const AStatus: TClientTaskStatus): string;
procedure AppendValidationIssue(var AIssues: TValidationIssues;
  const AFieldName, AMessage: string);

implementation

function TaskStatusToApiString(const AStatus: TClientTaskStatus): string;
begin
  case AStatus of
    ctsPending: Result := 'PENDING';
    ctsCompleted: Result := 'COMPLETED';
  else
    raise EArgumentException.Create('Unknown client task status.');
  end;
end;

function TryParseTaskStatus(const AValue: string;
  out AStatus: TClientTaskStatus): Boolean;
begin
  if AValue = 'PENDING' then
  begin
    AStatus := ctsPending;
    Exit(True);
  end;
  if AValue = 'COMPLETED' then
  begin
    AStatus := ctsCompleted;
    Exit(True);
  end;
  AStatus := ctsPending;
  Result := False;
end;

function TaskStatusDisplayName(const AStatus: TClientTaskStatus): string;
begin
  case AStatus of
    ctsPending: Result := 'Pendente';
    ctsCompleted: Result := 'Concluída';
  else
    raise EArgumentException.Create('Unknown client task status.');
  end;
end;

procedure AppendValidationIssue(var AIssues: TValidationIssues;
  const AFieldName, AMessage: string);
var
  LCount: Integer;
begin
  LCount := Length(AIssues);
  SetLength(AIssues, LCount + 1);
  AIssues[LCount].FieldName := AFieldName;
  AIssues[LCount].Message := AMessage;
end;

end.
