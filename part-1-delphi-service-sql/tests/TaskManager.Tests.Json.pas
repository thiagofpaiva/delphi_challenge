unit TaskManager.Tests.Json;

interface

uses
  System.SysUtils,
  System.JSON,
  DUnitX.TestFramework,
  TaskManager.Domain.Task,
  TaskManager.Api.Json;

type
  [TestFixture]
  TTaskJsonParsingTests = class
  private
    function HasBodyDepthIssue(const AIssues: TValidationIssues): Boolean;
  public
    [Test]
    procedure BracketsInStringsAndEscapesDoNotCountAsNesting;
    [Test]
    procedure NestingAtLimitIsAcceptedButAboveLimitIsRejected;
    [Test]
    procedure DeeplyNestedCreateAndStatusInputsAreRejected;
    [Test]
    procedure MalformedInputsDoNotEscapeAsParserFailure;
    [Test]
    procedure StatisticsSerializationUsesNullAndInvariantDecimal;
    [Test]
    procedure ErrorSerializationPreservesEmptyAndSpecialStrings;
  end;

implementation

procedure TTaskJsonParsingTests.ErrorSerializationPreservesEmptyAndSpecialStrings;
var
  LIssues: TValidationIssues;
  LValue: TJSONValue;
  LError, LDetail: TJSONObject;
  LDetails: TJSONArray;
  LSpecial: string;
begin
  LSpecial := 'aspas " barra \ linha' + #10 + 'ação';
  SetLength(LIssues, 1);
  LIssues[0].FieldName := '';
  LIssues[0].Message := LSpecial;
  LValue := TJSONObject.ParseJSONValue(ErrorResponseJsonWithDetails('', '', LIssues));
  try
    Assert.IsTrue(LValue is TJSONObject);
    LError := TJSONObject(TJSONObject(LValue).GetValue('error'));
    Assert.IsNotNull(LError.GetValue('code'));
    Assert.AreEqual('', LError.GetValue('code').Value);
    Assert.IsNotNull(LError.GetValue('message'));
    Assert.AreEqual('', LError.GetValue('message').Value);
    LDetails := TJSONArray(LError.GetValue('details'));
    Assert.AreEqual(1, LDetails.Count);
    LDetail := TJSONObject(LDetails.Items[0]);
    Assert.IsNotNull(LDetail.GetValue('field'));
    Assert.AreEqual('', LDetail.GetValue('field').Value);
    Assert.AreEqual(LSpecial, LDetail.GetValue('message').Value);
  finally
    LValue.Free;
  end;
  LValue := TJSONObject.ParseJSONValue(ErrorResponseJson('', LSpecial));
  try
    LError := TJSONObject(TJSONObject(LValue).GetValue('error'));
    Assert.IsNotNull(LError.GetValue('code'));
    Assert.AreEqual('', LError.GetValue('code').Value);
    Assert.AreEqual(LSpecial, LError.GetValue('message').Value);
  finally
    LValue.Free;
  end;
end;

function TTaskJsonParsingTests.HasBodyDepthIssue(
  const AIssues: TValidationIssues): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to High(AIssues) do
    if (AIssues[I].FieldName = 'body') and
       (Pos('nesting depth', AIssues[I].Message) > 0) then
      Result := True;
end;

procedure TTaskJsonParsingTests.BracketsInStringsAndEscapesDoNotCountAsNesting;
var
  LInput: TCreateTaskInput;
  LIssues: TValidationIssues;
  LTitle, LBody: string;
  LStatus: TTaskStatus;
begin
  LTitle := StringOfChar('[', TASK_TITLE_MAX_LENGTH);
  LBody := '{"title":' + JsonQuote(LTitle) + ',"priority":1}';
  Assert.AreEqual(jpoSuccess, ParseCreateTaskInput(
    TEncoding.UTF8.GetBytes(LBody), LInput, LIssues));
  Assert.AreEqual(LTitle, LInput.Title);

  // Escaped quote inside the string must not terminate it early: the
  // following brackets/braces remain inside the same title string.
  LBody := '{"title":"a\"[[[{{","priority":1}';
  Assert.AreEqual(jpoSuccess, ParseCreateTaskInput(
    TEncoding.UTF8.GetBytes(LBody), LInput, LIssues));
  Assert.AreEqual('a"[[[{{', LInput.Title);

  // Escaped backslash followed by brackets/braces also stays inside string.
  LBody := '{"title":"a\\[[[{{","priority":1}';
  Assert.AreEqual(jpoSuccess, ParseCreateTaskInput(
    TEncoding.UTF8.GetBytes(LBody), LInput, LIssues));
  Assert.AreEqual('a\[[[{{', LInput.Title);

  LBody := '{"status":"PENDING"}';
  Assert.AreEqual(jpoSuccess, ParseChangeStatusInput(
    TEncoding.UTF8.GetBytes(LBody), LStatus, LIssues));
  Assert.AreEqual(tsPending, LStatus);
end;

procedure TTaskJsonParsingTests.NestingAtLimitIsAcceptedButAboveLimitIsRejected;
var
  I: Integer;
  LNested: string;
  LBody: string;
  LInput: TCreateTaskInput;
  LIssues: TValidationIssues;
begin
  LNested := '';
  for I := 1 to JSON_MAX_NESTING_DEPTH - 1 do
    LNested := LNested + '[';
  LNested := LNested + '1';
  for I := 1 to JSON_MAX_NESTING_DEPTH - 1 do
    LNested := LNested + ']';
  // Top object + (MAX-1) arrays = MAX, accepted by the depth guard.
  LBody := '{"title":"ok","priority":1,"extra":' + LNested + '}';
  Assert.AreEqual(jpoValidationError, ParseCreateTaskInput(
    TEncoding.UTF8.GetBytes(LBody), LInput, LIssues));
  Assert.IsFalse(HasBodyDepthIssue(LIssues),
    'Depth equal to the limit must reach normal field validation');

  LNested := '[' + LNested + ']'; // top object + MAX arrays = MAX+1
  LBody := '{"title":"ok","priority":1,"extra":' + LNested + '}';
  Assert.AreEqual(jpoValidationError, ParseCreateTaskInput(
    TEncoding.UTF8.GetBytes(LBody), LInput, LIssues));
  Assert.IsTrue(HasBodyDepthIssue(LIssues),
    'Depth above the limit must be rejected before System.JSON');
end;

procedure TTaskJsonParsingTests.DeeplyNestedCreateAndStatusInputsAreRejected;
var
  LDeepOpenClose, LDeepOpenOnly: TBytes;
  LInput: TCreateTaskInput;
  LIssues: TValidationIssues;
  LStatus: TTaskStatus;
  LBody: string;
begin
  // 65536 bytes: 32768 nested arrays opened and closed. Must be rejected by
  // the iterative depth scanner before the recursive System.JSON parser.
  LDeepOpenClose := TEncoding.UTF8.GetBytes(
    StringOfChar('[', 32768) + StringOfChar(']', 32768));
  Assert.AreEqual(jpoValidationError, ParseCreateTaskInput(
    LDeepOpenClose, LInput, LIssues));
  Assert.IsTrue(HasBodyDepthIssue(LIssues));

  LIssues := nil;
  Assert.AreEqual(jpoValidationError, ParseChangeStatusInput(
    LDeepOpenClose, LStatus, LIssues));
  Assert.IsTrue(HasBodyDepthIssue(LIssues));

  // Malformed but deeply nested input is also stopped by the depth guard
  // without ever reaching the recursive parser.
  LDeepOpenOnly := TEncoding.UTF8.GetBytes(StringOfChar('[', 65536));
  LIssues := nil;
  Assert.AreEqual(jpoValidationError, ParseCreateTaskInput(
    LDeepOpenOnly, LInput, LIssues));
  Assert.IsTrue(HasBodyDepthIssue(LIssues));

  // Nested value in a known field is rejected for depth before type checks.
  LBody := '{"title":' + StringOfChar('[', 100) +
    StringOfChar(']', 100) + ',"priority":1}';
  LIssues := nil;
  Assert.AreEqual(jpoValidationError, ParseCreateTaskInput(
    TEncoding.UTF8.GetBytes(LBody), LInput, LIssues));
  Assert.IsTrue(HasBodyDepthIssue(LIssues));
end;

procedure TTaskJsonParsingTests.MalformedInputsDoNotEscapeAsParserFailure;
var
  LInput: TCreateTaskInput;
  LIssues: TValidationIssues;
  LStatus: TTaskStatus;
begin
  Assert.AreEqual(jpoInvalidJson, ParseCreateTaskInput(
    TEncoding.UTF8.GetBytes('{"title":'), LInput, LIssues));
  Assert.AreEqual(jpoInvalidJson, ParseCreateTaskInput(
    TEncoding.UTF8.GetBytes('{bad'), LInput, LIssues));
  Assert.AreEqual(jpoInvalidJson, ParseCreateTaskInput(
    TEncoding.UTF8.GetBytes(''), LInput, LIssues));
  Assert.AreEqual(jpoInvalidJson, ParseCreateTaskInput(
    TEncoding.UTF8.GetBytes('{"title":"ok","priority":1} trailing'),
    LInput, LIssues));
  Assert.AreEqual(jpoInvalidJson, ParseChangeStatusInput(
    TEncoding.UTF8.GetBytes('{"status":'), LStatus, LIssues));

  LIssues := nil;
  Assert.AreEqual(jpoValidationError, ParseCreateTaskInput(
    TEncoding.UTF8.GetBytes('[]'), LInput, LIssues));
  Assert.IsTrue(Length(LIssues) > 0);
end;

procedure TTaskJsonParsingTests.StatisticsSerializationUsesNullAndInvariantDecimal;
var
  LStatistics: TTaskStatistics;
  LOriginalDecimalSeparator: Char;
begin
  LStatistics.TotalTasks := 0;
  LStatistics.HasAveragePendingPriority := False;
  LStatistics.AveragePendingPriority := 0;
  LStatistics.RecentlyCompletedLast7Days := 0;
  Assert.AreEqual(
    '{"totalTasks":0,"averagePendingPriority":null,' +
    '"recentlyCompletedLast7Days":0}',
    StatisticsToJson(LStatistics));

  LStatistics.TotalTasks := 6;
  LStatistics.HasAveragePendingPriority := True;
  LStatistics.AveragePendingPriority := 3.5;
  LStatistics.RecentlyCompletedLast7Days := 2;
  LOriginalDecimalSeparator := FormatSettings.DecimalSeparator;
  try
    FormatSettings.DecimalSeparator := ',';
    Assert.AreEqual(
      '{"totalTasks":6,"averagePendingPriority":3.5,' +
      '"recentlyCompletedLast7Days":2}',
      StatisticsToJson(LStatistics));
  finally
    FormatSettings.DecimalSeparator := LOriginalDecimalSeparator;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTaskJsonParsingTests);

end.
