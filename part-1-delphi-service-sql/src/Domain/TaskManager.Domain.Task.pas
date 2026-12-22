/// <summary>
///   Domain model for a task and the business rules that are independent of
///   HTTP, SQL Server and Delphi UI concerns.
/// </summary>
unit TaskManager.Domain.Task;

interface

uses
  System.SysUtils;

type
  TTaskStatus = (tsPending, tsCompleted);

  TTask = record
    Id: Integer;
    Title: string;
    Priority: Integer;
    Status: TTaskStatus;
    /// <summary>UTC timestamp of the most recent transition to COMPLETED.</summary>
    CompletedAtUtc: TDateTime;
    HasCompletedAt: Boolean;
  end;

  /// <summary>
  ///   Current aggregate statistics over persisted tasks. The average is
  ///   flagged unavailable when no PENDING task exists (serialized as null).
  /// </summary>
  TTaskStatistics = record
    TotalTasks: Int64;
    HasAveragePendingPriority: Boolean;
    AveragePendingPriority: Double;
    RecentlyCompletedLast7Days: Int64;
  end;

  TValidationIssue = record
    FieldName: string;
    Message: string;
  end;

  TValidationIssues = TArray<TValidationIssue>;

  ETaskValidationException = class(Exception)
  private
    FIssues: TValidationIssues;
  public
    constructor Create(const AIssues: TValidationIssues);
    property Issues: TValidationIssues read FIssues;
  end;

  ETaskNotFoundException = class(Exception)
  public
    constructor CreateTaskNotFound(const AId: Integer);
  end;

const
  TASK_TITLE_MAX_LENGTH = 200;
  TASK_PRIORITY_MIN = 0;
  TASK_PRIORITY_MAX = High(Integer);

function TaskStatusToString(const AStatus: TTaskStatus): string;
function TryParseTaskStatus(const AValue: string; out AStatus: TTaskStatus): Boolean;
function NormalizeTaskTitle(const ATitle: string): string;
function ContainsControlCharacters(const AValue: string): Boolean;

/// <summary>
///   Validates the input for a new task and returns the normalized title
///   (outer whitespace removed). Raises ETaskValidationException when invalid.
/// </summary>
procedure ValidateNewTask(const ATitle: string; const APriority: Int64;
  out ANormalizedTitle: string);

implementation

uses
  System.Math;

function TaskStatusToString(const AStatus: TTaskStatus): string;
begin
  case AStatus of
    tsPending: Result := 'PENDING';
    tsCompleted: Result := 'COMPLETED';
  else
    raise EArgumentException.Create('Unknown task status.');
  end;
end;

function TryParseTaskStatus(const AValue: string; out AStatus: TTaskStatus): Boolean;
begin
  if AValue = 'PENDING' then
  begin
    AStatus := tsPending;
    Exit(True);
  end;
  if AValue = 'COMPLETED' then
  begin
    AStatus := tsCompleted;
    Exit(True);
  end;
  AStatus := tsPending;
  Result := False;
end;

function NormalizeTaskTitle(const ATitle: string): string;
begin
  Result := Trim(ATitle);
end;

function ContainsControlCharacters(const AValue: string): Boolean;
var
  I: Integer;
begin
  for I := 1 to Length(AValue) do
    if Ord(AValue[I]) < 32 then
      Exit(True);
  Result := False;
end;

procedure ValidateNewTask(const ATitle: string; const APriority: Int64;
  out ANormalizedTitle: string);
var
  LIssues: TValidationIssues;

  procedure AddIssue(const AFieldName, AMessage: string);
  begin
    SetLength(LIssues, Length(LIssues) + 1);
    LIssues[High(LIssues)].FieldName := AFieldName;
    LIssues[High(LIssues)].Message := AMessage;
  end;

begin
  ANormalizedTitle := NormalizeTaskTitle(ATitle);

  if ANormalizedTitle = '' then
    AddIssue('title', 'Title is required.')
  else
  begin
    if Length(ANormalizedTitle) > TASK_TITLE_MAX_LENGTH then
      AddIssue('title', Format('Title must be at most %d characters.',
        [TASK_TITLE_MAX_LENGTH]));
    if ContainsControlCharacters(ANormalizedTitle) then
      AddIssue('title', 'Title must not contain control characters.');
  end;

  if (APriority < TASK_PRIORITY_MIN) or (APriority > TASK_PRIORITY_MAX) then
    AddIssue('priority', Format('Priority must be an integer between %d and %d.',
      [TASK_PRIORITY_MIN, TASK_PRIORITY_MAX]));

  if Length(LIssues) > 0 then
    raise ETaskValidationException.Create(LIssues);
end;

{ ETaskValidationException }

constructor ETaskValidationException.Create(const AIssues: TValidationIssues);
begin
  inherited Create('The request contains invalid values.');
  FIssues := AIssues;
end;

{ ETaskNotFoundException }

constructor ETaskNotFoundException.CreateTaskNotFound(const AId: Integer);
begin
  inherited Create(Format('Task %d was not found.', [AId]));
end;

end.
