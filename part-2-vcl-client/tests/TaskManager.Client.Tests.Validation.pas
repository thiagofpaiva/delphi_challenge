unit TaskManager.Client.Tests.Validation;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  TaskManager.Client.Validation;

type
  [TestFixture]
  TTaskInputValidationTests = class
  private
    procedure AssertInvalidPriority(const APriorityText: string);
  public
    [Test]
    procedure AcceptsValidInputAndTrimsTitle;
    [Test]
    procedure AcceptsBoundaryTitleLengthAndPriorities;
    [Test]
    procedure RejectsEmptyOrWhitespaceTitle;
    [Test]
    procedure RejectsTooLongTitle;
    [Test]
    procedure RejectsControlCharactersInTitle;
    [Test]
    procedure AcceptsUnicodeTitle;
    [Test]
    procedure RejectsInvalidPriorities;
    [Test]
    procedure ReportsBothFieldErrors;
  end;

implementation

procedure TTaskInputValidationTests.AssertInvalidPriority(
  const APriorityText: string);
var
  LResult: TTaskInputValidation;
begin
  LResult := ValidateTaskInput('Tarefa válida', APriorityText);
  Assert.IsFalse(LResult.IsValid,
    'Priority "' + APriorityText + '" must be rejected.');
  Assert.IsTrue(LResult.PriorityError <> '',
    'Priority error message must be present.');
  Assert.AreEqual('', LResult.TitleError);
end;

procedure TTaskInputValidationTests.AcceptsValidInputAndTrimsTitle;
var
  LResult: TTaskInputValidation;
begin
  LResult := ValidateTaskInput('  Revisar contrato  ', ' 2 ');
  Assert.IsTrue(LResult.IsValid);
  Assert.AreEqual('Revisar contrato', LResult.NormalizedTitle);
  Assert.AreEqual(2, LResult.Priority);
  Assert.AreEqual('', LResult.TitleError);
  Assert.AreEqual('', LResult.PriorityError);
end;

procedure TTaskInputValidationTests.AcceptsBoundaryTitleLengthAndPriorities;
var
  LResult: TTaskInputValidation;
  LTitle: string;
begin
  LTitle := StringOfChar('a', 200);
  LResult := ValidateTaskInput(LTitle, '0');
  Assert.IsTrue(LResult.IsValid, '200 characters and priority 0 are valid.');
  Assert.AreEqual(200, Length(LResult.NormalizedTitle));
  Assert.AreEqual(0, LResult.Priority);

  LResult := ValidateTaskInput('x', '2147483647');
  Assert.IsTrue(LResult.IsValid, 'Max 32-bit priority is valid.');
  Assert.AreEqual(2147483647, LResult.Priority);
end;

procedure TTaskInputValidationTests.RejectsEmptyOrWhitespaceTitle;
var
  LResult: TTaskInputValidation;
begin
  LResult := ValidateTaskInput('', '1');
  Assert.IsFalse(LResult.IsValid);
  Assert.AreEqual('Informe o título.', LResult.TitleError);

  LResult := ValidateTaskInput('   '#9'  ', '1');
  Assert.IsFalse(LResult.IsValid);
  Assert.AreEqual('Informe o título.', LResult.TitleError);
end;

procedure TTaskInputValidationTests.RejectsTooLongTitle;
var
  LResult: TTaskInputValidation;
begin
  LResult := ValidateTaskInput(StringOfChar('a', 201), '1');
  Assert.IsFalse(LResult.IsValid);
  Assert.IsTrue(Pos('200', LResult.TitleError) > 0);
end;

procedure TTaskInputValidationTests.RejectsControlCharactersInTitle;
var
  LResult: TTaskInputValidation;
begin
  LResult := ValidateTaskInput('Tarefa'#1'quebrada', '1');
  Assert.IsFalse(LResult.IsValid);
  Assert.IsTrue(Pos('controle', LResult.TitleError) > 0);
end;

procedure TTaskInputValidationTests.AcceptsUnicodeTitle;
var
  LResult: TTaskInputValidation;
begin
  LResult := ValidateTaskInput('  Revisão çãé 漢字  ', '10');
  Assert.IsTrue(LResult.IsValid);
  Assert.AreEqual('Revisão çãé 漢字', LResult.NormalizedTitle);
  Assert.IsTrue((LResult.NormalizedTitle[9] = Chr(231)) and
    (Ord(LResult.NormalizedTitle[9]) = 231),
    'Source files must be decoded as UTF-8 (ç = U+00E7).');
end;

procedure TTaskInputValidationTests.RejectsInvalidPriorities;
begin
  AssertInvalidPriority('');
  AssertInvalidPriority('   ');
  AssertInvalidPriority('abc');
  AssertInvalidPriority('1.5');
  AssertInvalidPriority('1e3');
  AssertInvalidPriority('-1');
  AssertInvalidPriority('+1');
  AssertInvalidPriority('2147483648');
  AssertInvalidPriority('999999999999999999999');
  AssertInvalidPriority('1 2');
end;

procedure TTaskInputValidationTests.ReportsBothFieldErrors;
var
  LResult: TTaskInputValidation;
begin
  LResult := ValidateTaskInput('', '');
  Assert.IsFalse(LResult.IsValid);
  Assert.AreEqual('Informe o título.', LResult.TitleError);
  Assert.AreEqual('Informe a prioridade.', LResult.PriorityError);
end;

initialization
  TDUnitX.RegisterTestFixture(TTaskInputValidationTests);

end.
