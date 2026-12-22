/// <summary>
///   Shared test doubles and helpers for unit/contract tests. The in-memory
///   repository mirrors the documented status/completion-time semantics so
///   API tests can run without SQL Server; real SQL behavior is covered by
///   TaskManager.IntegrationTests.
/// </summary>
unit TaskManager.Tests.Support;

interface

uses
  System.SysUtils,
  System.JSON,
  DUnitX.TestFramework,
  TaskManager.Domain.Task,
  TaskManager.Application.Ports,
  TaskManager.Api.Types;

type
  TInMemoryTaskRepository = class(TInterfacedObject, ITaskRepository)
  private
    FItems: TArray<TTask>;
    FNextId: Integer;
    FCompletionTicks: Integer;
    function IndexOfTask(const AId: Integer): Integer;
    procedure RaiseIf(const AFail: Boolean);
  public
    FailOnList: Boolean;
    FailOnFind: Boolean;
    FailOnInsert: Boolean;
    FailOnUpdate: Boolean;
    FailOnDelete: Boolean;
    FailOnStatistics: Boolean;
    RaiseUnexpectedOnList: Boolean;
    StatisticsNowUtc: TDateTime;

    constructor Create;
    function ListTasks: TArray<TTask>;
    function FindTaskById(const AId: Integer; out ATask: TTask): Boolean;
    function InsertTask(const ATitle: string; const APriority: Integer): TTask;
    function UpdateStatus(const AId: Integer; const ANewStatus: TTaskStatus;
      out ATask: TTask): Boolean;
    function DeleteTask(const AId: Integer): Boolean;
    function GetStatistics: TTaskStatistics;

    function Seed(const ATitle: string; const APriority: Integer;
      const AStatus: TTaskStatus = tsPending;
      const AHasCompletedAt: Boolean = False;
      const ACompletedAtUtc: TDateTime = 0): TTask;
  end;

function MakeRequest(const AMethod, APath: string;
  const ABody: string = ''; const AContentType: string = 'application/json';
  const AApiKey: string = ''): THttpRequest;

procedure AssertErrorResponse(const AResponse: THttpResponse;
  const AExpectedStatus: Integer; const AExpectedCode: string;
  const AExpectedMessagePart: string = '');

function ResponseBodyValue(const AResponse: THttpResponse;
  const AName: string): TJSONValue;

implementation

uses
  System.Classes,
  System.DateUtils,
  TaskManager.Api.Json;

{ TInMemoryTaskRepository }

procedure TInMemoryTaskRepository.RaiseIf(const AFail: Boolean);
begin
  if AFail then
    raise ETaskStorageException.Create('Simulated storage failure.');
end;

constructor TInMemoryTaskRepository.Create;
begin
  inherited Create;
  StatisticsNowUtc := EncodeDate(2026, 1, 1) + EncodeTime(12, 0, 30, 0);
end;

function TInMemoryTaskRepository.IndexOfTask(const AId: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to High(FItems) do
    if FItems[I].Id = AId then
      Exit(I);
  Result := -1;
end;

function TInMemoryTaskRepository.ListTasks: TArray<TTask>;
begin
  if RaiseUnexpectedOnList then
    raise Exception.Create('Simulated unexpected failure.');
  RaiseIf(FailOnList);
  Result := FItems;
end;

function TInMemoryTaskRepository.FindTaskById(const AId: Integer;
  out ATask: TTask): Boolean;
var
  LIndex: Integer;
begin
  RaiseIf(FailOnFind);
  LIndex := IndexOfTask(AId);
  Result := LIndex >= 0;
  if Result then
    ATask := FItems[LIndex]
  else
  begin
    ATask.Id := 0;
    ATask.Title := '';
    ATask.Priority := 0;
    ATask.Status := tsPending;
    ATask.CompletedAtUtc := 0;
    ATask.HasCompletedAt := False;
  end;
end;

function TInMemoryTaskRepository.InsertTask(const ATitle: string;
  const APriority: Integer): TTask;
var
  LCount: Integer;
begin
  RaiseIf(FailOnInsert);
  Inc(FNextId);
  Result.Id := FNextId;
  Result.Title := ATitle;
  Result.Priority := APriority;
  Result.Status := tsPending;
  Result.CompletedAtUtc := 0;
  Result.HasCompletedAt := False;
  LCount := Length(FItems);
  SetLength(FItems, LCount + 1);
  FItems[LCount] := Result;
end;

function TInMemoryTaskRepository.UpdateStatus(const AId: Integer;
  const ANewStatus: TTaskStatus; out ATask: TTask): Boolean;
var
  LIndex: Integer;
  LTask: TTask;
begin
  RaiseIf(FailOnUpdate);
  LIndex := IndexOfTask(AId);
  if LIndex < 0 then
  begin
    ATask.Id := 0;
    ATask.Title := '';
    ATask.Priority := 0;
    ATask.Status := tsPending;
    ATask.CompletedAtUtc := 0;
    ATask.HasCompletedAt := False;
    Exit(False);
  end;

  LTask := FItems[LIndex];
  if (ANewStatus = tsCompleted) and (LTask.Status = tsPending) then
  begin
    Inc(FCompletionTicks);
    LTask.CompletedAtUtc := EncodeDate(2026, 1, 1) +
      EncodeTime(12, 0, 0, 0) + (FCompletionTicks * 1000) / MSecsPerDay;
    LTask.HasCompletedAt := True;
  end
  else if ANewStatus = tsPending then
  begin
    LTask.CompletedAtUtc := 0;
    LTask.HasCompletedAt := False;
  end;
  LTask.Status := ANewStatus;
  FItems[LIndex] := LTask;
  ATask := LTask;
  Result := True;
end;

function TInMemoryTaskRepository.DeleteTask(const AId: Integer): Boolean;
var
  LIndex, I: Integer;
begin
  RaiseIf(FailOnDelete);
  LIndex := IndexOfTask(AId);
  if LIndex < 0 then
    Exit(False);
  for I := LIndex to High(FItems) - 1 do
    FItems[I] := FItems[I + 1];
  SetLength(FItems, Length(FItems) - 1);
  Result := True;
end;

function TInMemoryTaskRepository.GetStatistics: TTaskStatistics;
var
  I: Integer;
  LPendingCount, LRecentCount: Integer;
  LPendingSum: Int64;
  LNow: TDateTime;
  LTask: TTask;
begin
  RaiseIf(FailOnStatistics);
  LNow := StatisticsNowUtc;
  if LNow = 0 then
    LNow := Now;

  Result.TotalTasks := Length(FItems);
  Result.HasAveragePendingPriority := False;
  Result.AveragePendingPriority := 0;
  LPendingCount := 0;
  LPendingSum := 0;
  LRecentCount := 0;

  for I := 0 to High(FItems) do
  begin
    LTask := FItems[I];
    if LTask.Status = tsPending then
    begin
      Inc(LPendingCount);
      Inc(LPendingSum, LTask.Priority);
    end
    else if (LTask.Status = tsCompleted) and LTask.HasCompletedAt and
            (LTask.CompletedAtUtc >= LNow - 7) and
            (LTask.CompletedAtUtc <= LNow) then
      Inc(LRecentCount);
  end;

  if LPendingCount > 0 then
  begin
    Result.HasAveragePendingPriority := True;
    Result.AveragePendingPriority := LPendingSum / LPendingCount;
  end;
  Result.RecentlyCompletedLast7Days := LRecentCount;
end;

function TInMemoryTaskRepository.Seed(const ATitle: string;
  const APriority: Integer; const AStatus: TTaskStatus;
  const AHasCompletedAt: Boolean; const ACompletedAtUtc: TDateTime): TTask;
var
  LCount: Integer;
begin
  Inc(FNextId);
  Result.Id := FNextId;
  Result.Title := ATitle;
  Result.Priority := APriority;
  Result.Status := AStatus;
  Result.HasCompletedAt := AHasCompletedAt;
  if AHasCompletedAt then
    Result.CompletedAtUtc := ACompletedAtUtc
  else
    Result.CompletedAtUtc := 0;
  LCount := Length(FItems);
  SetLength(FItems, LCount + 1);
  FItems[LCount] := Result;
end;

function MakeRequest(const AMethod, APath: string;
  const ABody: string; const AContentType: string;
  const AApiKey: string): THttpRequest;
var
  LCount: Integer;

  procedure AppendHeader(const AName, AValue: string);
  begin
    if AValue = '' then
      Exit;
    SetLength(Result.Headers, LCount + 1);
    Result.Headers[LCount] := MakeHeader(AName, AValue);
    Inc(LCount);
  end;

begin
  Result.Method := AMethod;
  Result.Path := APath;
  Result.Headers := nil;
  LCount := 0;
  AppendHeader('Content-Type', AContentType);
  AppendHeader('X-API-Key', AApiKey);
  if ABody = '' then
    Result.Body := nil
  else
    Result.Body := Utf8Bytes(ABody);
end;

procedure AssertErrorResponse(const AResponse: THttpResponse;
  const AExpectedStatus: Integer; const AExpectedCode: string;
  const AExpectedMessagePart: string);
var
  LValue: TJSONValue;
  LObject, LError: TJSONObject;
begin
  Assert.AreEqual(AExpectedStatus, AResponse.StatusCode, 'HTTP status code');
  Assert.AreEqual(API_JSON_CONTENT_TYPE, AResponse.ContentType,
    'Error content type');
  LValue := TJSONObject.ParseJSONValue(AResponse.Body);
  Assert.IsNotNull(LValue, 'Error response must be valid JSON');
  try
    Assert.IsTrue(LValue is TJSONObject, 'Error response must be a JSON object');
    LObject := TJSONObject(LValue);
    Assert.IsNotNull(LObject.GetValue('error'), 'Error response must have error');
    Assert.IsTrue(LObject.GetValue('error') is TJSONObject);
    LError := TJSONObject(LObject.GetValue('error'));
    Assert.AreEqual(AExpectedCode, LError.GetValue('code').Value,
      'Error code');
    if AExpectedMessagePart <> '' then
      Assert.Contains(LError.GetValue('message').Value, AExpectedMessagePart,
        True, 'Error message');
  finally
    LValue.Free;
  end;
end;

function ResponseBodyValue(const AResponse: THttpResponse;
  const AName: string): TJSONValue;
var
  LValue: TJSONValue;
begin
  Result := nil;
  LValue := TJSONObject.ParseJSONValue(AResponse.Body);
  if LValue = nil then
    Exit;
  try
    if LValue is TJSONObject then
    begin
      Result := TJSONObject(LValue).GetValue(AName);
      if Result <> nil then
        Result := TJSONValue(Result.Clone);
    end;
  finally
    LValue.Free;
  end;
end;

end.
