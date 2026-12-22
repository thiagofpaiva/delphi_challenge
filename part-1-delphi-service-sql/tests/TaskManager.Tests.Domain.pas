unit TaskManager.Tests.Domain;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  TaskManager.Domain.Task;

type
  [TestFixture]
  TTaskDomainTests = class
  private
    procedure ExpectValidationIssue(const ATitle: string;
      const APriority: Int64; const AExpectedField: string);
  public
    [Test]
    procedure TitleIsTrimmed;
    [Test]
    procedure EmptyOrWhitespaceTitleIsRejected;
    [Test]
    procedure TitleLengthBoundaryIsEnforced;
    [Test]
    procedure ControlCharactersInTitleAreRejected;
    [Test]
    procedure PriorityBoundsAreEnforced;
    [Test]
    procedure MultipleValidationIssuesAreReported;
    [Test]
    procedure StatusConversionIsExactAndCaseSensitive;
  end;

implementation

{ TTaskDomainTests }

procedure TTaskDomainTests.ExpectValidationIssue(const ATitle: string;
  const APriority: Int64; const AExpectedField: string);
var
  LNormalized: string;
  LRaised: Boolean;
  LFieldFound: Boolean;
  I: Integer;
begin
  LRaised := False;
  try
    ValidateNewTask(ATitle, APriority, LNormalized);
  except
    on E: ETaskValidationException do
    begin
      LRaised := True;
      LFieldFound := False;
      for I := 0 to High(E.Issues) do
        if E.Issues[I].FieldName = AExpectedField then
          LFieldFound := True;
      Assert.IsTrue(LFieldFound,
        'Expected a validation issue for field ' + AExpectedField);
    end;
  end;
  Assert.IsTrue(LRaised,
    'Expected ValidateNewTask to raise ETaskValidationException');
end;

procedure TTaskDomainTests.TitleIsTrimmed;
var
  LTitle: string;
begin
  ValidateNewTask('   Buy milk   ', 3, LTitle);
  Assert.AreEqual('Buy milk', LTitle);
end;

procedure TTaskDomainTests.EmptyOrWhitespaceTitleIsRejected;
begin
  ExpectValidationIssue('', 1, 'title');
  ExpectValidationIssue('     ', 1, 'title');
end;

procedure TTaskDomainTests.TitleLengthBoundaryIsEnforced;
var
  LResult: string;
begin
  ValidateNewTask(StringOfChar('a', TASK_TITLE_MAX_LENGTH), 1, LResult);
  Assert.AreEqual(TASK_TITLE_MAX_LENGTH, Length(LResult));
  ExpectValidationIssue(StringOfChar('a', TASK_TITLE_MAX_LENGTH + 1), 1, 'title');
end;

procedure TTaskDomainTests.ControlCharactersInTitleAreRejected;
begin
  ExpectValidationIssue('Line' + #10 + 'break', 1, 'title');
  ExpectValidationIssue('Tab' + #9 + 'name', 1, 'title');
end;

procedure TTaskDomainTests.PriorityBoundsAreEnforced;
var
  LTitle: string;
begin
  ValidateNewTask('Minimum priority', TASK_PRIORITY_MIN, LTitle);
  ValidateNewTask('Maximum priority', TASK_PRIORITY_MAX, LTitle);
  ExpectValidationIssue('Negative priority', -1, 'priority');
  ExpectValidationIssue('Overflow priority', Int64(TASK_PRIORITY_MAX) + 1,
    'priority');
end;

procedure TTaskDomainTests.MultipleValidationIssuesAreReported;
var
  LTitle: string;
  LRaised: Boolean;
begin
  LRaised := False;
  try
    ValidateNewTask('   ', -5, LTitle);
  except
    on E: ETaskValidationException do
    begin
      LRaised := True;
      Assert.AreEqual(2, Length(E.Issues));
      Assert.AreEqual('title', E.Issues[0].FieldName);
      Assert.AreEqual('priority', E.Issues[1].FieldName);
    end;
  end;
  Assert.IsTrue(LRaised);
end;

procedure TTaskDomainTests.StatusConversionIsExactAndCaseSensitive;
var
  LStatus: TTaskStatus;
begin
  Assert.AreEqual('PENDING', TaskStatusToString(tsPending));
  Assert.AreEqual('COMPLETED', TaskStatusToString(tsCompleted));

  Assert.IsTrue(TryParseTaskStatus('PENDING', LStatus));
  Assert.AreEqual(tsPending, LStatus);
  Assert.IsTrue(TryParseTaskStatus('COMPLETED', LStatus));
  Assert.AreEqual(tsCompleted, LStatus);

  Assert.IsFalse(TryParseTaskStatus('pending', LStatus));
  Assert.IsFalse(TryParseTaskStatus('Completed', LStatus));
  Assert.IsFalse(TryParseTaskStatus('DONE', LStatus));
  Assert.IsFalse(TryParseTaskStatus('', LStatus));
end;

initialization
  TDUnitX.RegisterTestFixture(TTaskDomainTests);

end.
