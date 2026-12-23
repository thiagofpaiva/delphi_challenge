/// <summary>
///   JSON serialization and strict request parsing for the /api/v1 contract.
///   Responses are built deterministically and errors use a single JSON shape.
/// </summary>
unit TaskManager.Api.Json;

interface

uses
  System.SysUtils,
  TaskManager.Domain.Task;

const
  JSON_MAX_NESTING_DEPTH = 32;

type
  TJsonParseOutcome = (jpoSuccess, jpoInvalidJson, jpoValidationError);

  TCreateTaskInput = record
    Title: string;
    Priority: Int64;
  end;

function JsonQuote(const AValue: string): string;
function FormatUtcDateTime(const AValue: TDateTime): string;
function TaskToJson(const ATask: TTask): string;
function TasksToJson(const ATasks: TArray<TTask>): string;
function StatisticsToJson(const AStatistics: TTaskStatistics): string;
function ErrorResponseJson(const ACode, AMessage: string): string;
function ErrorResponseJsonWithDetails(const ACode, AMessage: string;
  const ADetails: TValidationIssues): string;

function ParseCreateTaskInput(const ABody: TBytes; out AInput: TCreateTaskInput;
  out AIssues: TValidationIssues): TJsonParseOutcome;
function ParseChangeStatusInput(const ABody: TBytes;
  out AStatus: TTaskStatus; out AIssues: TValidationIssues): TJsonParseOutcome;

implementation

uses
  System.Classes,
  System.JSON;

procedure AddIssue(var AIssues: TValidationIssues;
  const AFieldName, AMessage: string);
var
  LCount: Integer;
begin
  LCount := Length(AIssues);
  SetLength(AIssues, LCount + 1);
  AIssues[LCount].FieldName := AFieldName;
  AIssues[LCount].Message := AMessage;
end;

function JsonQuote(const AValue: string): string;
var
  LValue: TJSONString;
begin
  LValue := TJSONString.Create(AValue);
  try
    Result := LValue.ToJSON;
  finally
    LValue.Free;
  end;
end;

function FormatUtcDateTime(const AValue: TDateTime): string;
begin
  // The database stores UTC in DATETIME2; format the value as ISO-8601 UTC
  // without applying any local timezone conversion.
  Result := FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss"."zzz"Z"', AValue);
end;

// The caller owns the returned object; adding it to a JSON array transfers ownership.
function CreateTaskJsonObject(const ATask: TTask): TJSONObject;
begin
  Result := TJSONObject.Create;
  try
    Result.AddPair('id', TJSONNumber.Create(ATask.Id));
    Result.AddPair('title', TJSONString.Create(ATask.Title));
    Result.AddPair('priority', TJSONNumber.Create(ATask.Priority));
    Result.AddPair('status', TJSONString.Create(TaskStatusToString(ATask.Status)));
    if ATask.HasCompletedAt then
      Result.AddPair('completedAt', TJSONString.Create(FormatUtcDateTime(ATask.CompletedAtUtc)))
    else
      Result.AddPair('completedAt', TJSONNull.Create);
  except
    Result.Free;
    raise;
  end;
end;

function TaskToJson(const ATask: TTask): string;
var
  LObject: TJSONObject;
begin
  LObject := CreateTaskJsonObject(ATask);
  try
    Result := LObject.ToJSON;
  finally
    LObject.Free;
  end;
end;

function TasksToJson(const ATasks: TArray<TTask>): string;
var
  I: Integer;
  LArray: TJSONArray;
begin
  LArray := TJSONArray.Create;
  try
    for I := 0 to High(ATasks) do
      LArray.AddElement(CreateTaskJsonObject(ATasks[I]));
    Result := LArray.ToJSON;
  finally
    LArray.Free;
  end;
end;

function StatisticsToJson(const AStatistics: TTaskStatistics): string;
var
  LObject: TJSONObject;
begin
  LObject := TJSONObject.Create;
  try
    LObject.AddPair('totalTasks', TJSONNumber.Create(AStatistics.TotalTasks));
    if AStatistics.HasAveragePendingPriority then
      LObject.AddPair('averagePendingPriority',
        TJSONNumber.Create(AStatistics.AveragePendingPriority))
    else
      LObject.AddPair('averagePendingPriority', TJSONNull.Create);
    LObject.AddPair('recentlyCompletedLast7Days',
      TJSONNumber.Create(AStatistics.RecentlyCompletedLast7Days));
    Result := LObject.ToJSON;
  finally
    LObject.Free;
  end;
end;

function ErrorResponseJson(const ACode, AMessage: string): string;
var
  LRoot, LError: TJSONObject;
begin
  LRoot := TJSONObject.Create;
  try
    LError := TJSONObject.Create;
    LRoot.AddPair('error', LError); // LRoot owns LError.
    LError.AddPair('code', TJSONString.Create(ACode));
    LError.AddPair('message', TJSONString.Create(AMessage));
    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

function ErrorResponseJsonWithDetails(const ACode, AMessage: string;
  const ADetails: TValidationIssues): string;
var
  I: Integer;
  LRoot, LError, LDetail: TJSONObject;
  LDetails: TJSONArray;
begin
  LRoot := TJSONObject.Create;
  try
    LError := TJSONObject.Create;
    LRoot.AddPair('error', LError); // LRoot owns LError and its children.
    LError.AddPair('code', TJSONString.Create(ACode));
    LError.AddPair('message', TJSONString.Create(AMessage));
    LDetails := TJSONArray.Create;
    LError.AddPair('details', LDetails);
    for I := 0 to High(ADetails) do
    begin
      LDetail := TJSONObject.Create;
      LDetails.AddElement(LDetail);
      LDetail.AddPair('field', TJSONString.Create(ADetails[I].FieldName));
      LDetail.AddPair('message', TJSONString.Create(ADetails[I].Message));
    end;
    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

function IsValidIntegerLiteral(const AValue: string): Boolean;
var
  I, LStart: Integer;
begin
  if AValue = '' then
    Exit(False);
  LStart := 1;
  if AValue[1] = '-' then
  begin
    if Length(AValue) = 1 then
      Exit(False);
    LStart := 2;
  end;
  for I := LStart to Length(AValue) do
    if (AValue[I] < '0') or (AValue[I] > '9') then
      Exit(False);
  Result := True;
end;

type
  TJsonObjectParseResult = (jopOk, jopInvalidJson, jopNotObject,
    jopDepthExceeded);

function JsonExceedsDepth(const ABody: TBytes;
  const AMaxDepth: Integer): Boolean;
var
  I, LDepth: Integer;
  LByte: Byte;
  LInString, LEscape: Boolean;
begin
  // Iterative structural scan before System.JSON. Braces/brackets inside
  // strings (including quotes/backslashes escaped with backslashes) do not
  // count; escaped quotes do not terminate the string.
  Result := False;
  LDepth := 0;
  LInString := False;
  LEscape := False;
  for I := 0 to High(ABody) do
  begin
    LByte := ABody[I];
    if LInString then
    begin
      if LEscape then
        LEscape := False
      else if LByte = Ord('\') then
        LEscape := True
      else if LByte = Ord('"') then
        LInString := False;
    end
    else
    begin
      case LByte of
        Ord('"'): LInString := True;
        Ord('{'), Ord('['):
          begin
            Inc(LDepth);
            if LDepth > AMaxDepth then
              Exit(True);
          end;
        Ord('}'), Ord(']'):
          if LDepth > 0 then
            Dec(LDepth);
      end;
    end;
  end;
end;

function TryParseJsonObject(const ABody: TBytes;
  out AObject: TJSONObject): TJsonObjectParseResult;
var
  LValue: TJSONValue;
begin
  AObject := nil;

  if Length(ABody) = 0 then
    Exit(jopInvalidJson);

  // Reject excessive nesting before invoking System.JSON's recursive parser.
  if JsonExceedsDepth(ABody, JSON_MAX_NESTING_DEPTH) then
    Exit(jopDepthExceeded);

  try
    LValue := TJSONObject.ParseJSONValue(ABody, 0, Length(ABody), True);
  except
    LValue := nil;
  end;

  if LValue = nil then
    Exit(jopInvalidJson);

  if not (LValue is TJSONObject) then
  begin
    LValue.Free;
    Exit(jopNotObject);
  end;

  AObject := TJSONObject(LValue);
  Result := jopOk;
end;

procedure ParseCreateTaskFields(const AObject: TJSONObject;
  out AInput: TCreateTaskInput; out AIssues: TValidationIssues);
var
  I: Integer;
  LKey, LRawNumber: string;
  LValue: TJSONValue;
  LPriority: Int64;
  LSeen: TStringList;
begin
  AInput.Title := '';
  AInput.Priority := 0;

  LSeen := TStringList.Create;
  try
    LSeen.CaseSensitive := True;
    for I := 0 to AObject.Count - 1 do
    begin
      LKey := AObject.Pairs[I].JsonString.Value;
      if LSeen.IndexOf(LKey) >= 0 then
        AddIssue(AIssues, LKey, 'Duplicate field is not allowed.')
      else
        LSeen.Add(LKey);
      if (LKey <> 'title') and (LKey <> 'priority') then
        AddIssue(AIssues, LKey, 'Unknown field.');
    end;
  finally
    LSeen.Free;
  end;

  LValue := AObject.GetValue('title');
  if LValue = nil then
    AddIssue(AIssues, 'title', 'Title is required.')
  else if (LValue is TJSONNumber) or (not (LValue is TJSONString)) then
    AddIssue(AIssues, 'title', 'Title must be a string.')
  else
    AInput.Title := LValue.Value;

  LValue := AObject.GetValue('priority');
  if LValue = nil then
    AddIssue(AIssues, 'priority', 'Priority is required.')
  else if not (LValue is TJSONNumber) then
    AddIssue(AIssues, 'priority', 'Priority must be an integer.')
  else
  begin
    LRawNumber := TJSONNumber(LValue).ToString;
    if not IsValidIntegerLiteral(LRawNumber) then
      AddIssue(AIssues, 'priority', 'Priority must be an integer.')
    else if not TryStrToInt64(LRawNumber, LPriority) then
      AddIssue(AIssues, 'priority', 'Priority is outside the supported range.')
    else
      AInput.Priority := LPriority;
  end;
end;

function ParseCreateTaskInput(const ABody: TBytes; out AInput: TCreateTaskInput;
  out AIssues: TValidationIssues): TJsonParseOutcome;
var
  LObject: TJSONObject;
begin
  AInput.Title := '';
  AInput.Priority := 0;
  AIssues := nil;

  case TryParseJsonObject(ABody, LObject) of
    jopInvalidJson:
      Exit(jpoInvalidJson);
    jopNotObject:
      begin
        AddIssue(AIssues, 'body', 'Request body must be a JSON object.');
        Exit(jpoValidationError);
      end;
    jopDepthExceeded:
      begin
        AddIssue(AIssues, 'body',
          Format('JSON nesting depth must not exceed %d.',
            [JSON_MAX_NESTING_DEPTH]));
        Exit(jpoValidationError);
      end;
  end;

  try
    ParseCreateTaskFields(LObject, AInput, AIssues);
  finally
    LObject.Free;
  end;

  if Length(AIssues) > 0 then
    Result := jpoValidationError
  else
    Result := jpoSuccess;
end;

function ParseChangeStatusInput(const ABody: TBytes;
  out AStatus: TTaskStatus; out AIssues: TValidationIssues): TJsonParseOutcome;
var
  LObject: TJSONObject;
  I: Integer;
  LKey: string;
  LValue: TJSONValue;
  LParsedStatus: TTaskStatus;
  LSeen: TStringList;
begin
  AStatus := tsPending;
  AIssues := nil;

  case TryParseJsonObject(ABody, LObject) of
    jopInvalidJson:
      Exit(jpoInvalidJson);
    jopNotObject:
      begin
        AddIssue(AIssues, 'body', 'Request body must be a JSON object.');
        Exit(jpoValidationError);
      end;
    jopDepthExceeded:
      begin
        AddIssue(AIssues, 'body',
          Format('JSON nesting depth must not exceed %d.',
            [JSON_MAX_NESTING_DEPTH]));
        Exit(jpoValidationError);
      end;
  end;

  try
    LSeen := TStringList.Create;
    try
      LSeen.CaseSensitive := True;
      for I := 0 to LObject.Count - 1 do
      begin
        LKey := LObject.Pairs[I].JsonString.Value;
        if LSeen.IndexOf(LKey) >= 0 then
          AddIssue(AIssues, LKey, 'Duplicate field is not allowed.')
        else
          LSeen.Add(LKey);
        if LKey <> 'status' then
          AddIssue(AIssues, LKey, 'Unknown field.');
      end;
    finally
      LSeen.Free;
    end;

    LValue := LObject.GetValue('status');
    if LValue = nil then
      AddIssue(AIssues, 'status', 'Status is required.')
    else if (LValue is TJSONNumber) or (not (LValue is TJSONString)) then
      AddIssue(AIssues, 'status', 'Status must be a string.')
    else if not TryParseTaskStatus(LValue.Value, LParsedStatus) then
      AddIssue(AIssues, 'status', 'Status must be PENDING or COMPLETED.')
    else
      AStatus := LParsedStatus;
  finally
    LObject.Free;
  end;

  if Length(AIssues) > 0 then
    Result := jpoValidationError
  else
    Result := jpoSuccess;
end;

end.
