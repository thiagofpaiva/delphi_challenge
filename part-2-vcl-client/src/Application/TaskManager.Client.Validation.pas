/// <summary>
///   Client-side validation for task entry. Rules mirror the documented API
///   contract for POST /api/v1/tasks so invalid input is identified before a
///   request is sent and the operator can correct it. The service remains
///   authoritative and its validation errors are still mapped by the presenter.
/// </summary>
unit TaskManager.Client.Validation;

interface

uses
  System.SysUtils,
  TaskManager.Client.Types;

const
  CLIENT_TASK_TITLE_MAX_LENGTH = 200;
  CLIENT_TASK_PRIORITY_MIN = 0;
  CLIENT_TASK_PRIORITY_MAX = High(Integer);

type
  TTaskInputValidation = record
    NormalizedTitle: string;
    Priority: Integer;
    TitleError: string;
    PriorityError: string;
    function IsValid: Boolean;
  end;

function ValidateTaskInput(const ATitle,
  APriorityText: string): TTaskInputValidation;

implementation

function ContainsControlCharacters(const AValue: string): Boolean;
var
  I: Integer;
begin
  for I := 1 to Length(AValue) do
    if Ord(AValue[I]) < 32 then
      Exit(True);
  Result := False;
end;

function ValidateTaskInput(const ATitle,
  APriorityText: string): TTaskInputValidation;
var
  LPriorityText: string;
  I: Integer;
  LPriority: Int64;
  LPriorityIsInteger: Boolean;
begin
  Result.NormalizedTitle := Trim(ATitle);
  Result.Priority := 0;
  Result.TitleError := '';
  Result.PriorityError := '';

  if Result.NormalizedTitle = '' then
    Result.TitleError := 'Informe o título.'
  else if Length(Result.NormalizedTitle) > CLIENT_TASK_TITLE_MAX_LENGTH then
    Result.TitleError := Format('O título deve ter no máximo %d caracteres.',
      [CLIENT_TASK_TITLE_MAX_LENGTH])
  else if ContainsControlCharacters(Result.NormalizedTitle) then
    Result.TitleError := 'O título não pode conter caracteres de controle.';

  LPriorityText := Trim(APriorityText);
  if LPriorityText = '' then
    Result.PriorityError := 'Informe a prioridade.'
  else
  begin
    LPriorityIsInteger := True;
    for I := 1 to Length(LPriorityText) do
      if (LPriorityText[I] < '0') or (LPriorityText[I] > '9') then
      begin
        LPriorityIsInteger := False;
        Break;
      end;
    if (not LPriorityIsInteger) or (not TryStrToInt64(LPriorityText, LPriority)) or
      (LPriority < CLIENT_TASK_PRIORITY_MIN) or
      (LPriority > CLIENT_TASK_PRIORITY_MAX) then
      Result.PriorityError := Format(
        'A prioridade deve ser um número inteiro entre %d e %d.',
        [CLIENT_TASK_PRIORITY_MIN, CLIENT_TASK_PRIORITY_MAX])
    else
      Result.Priority := Integer(LPriority);
  end;
end;

{ TTaskInputValidation }

function TTaskInputValidation.IsValid: Boolean;
begin
  Result := (TitleError = '') and (PriorityError = '');
end;

end.
