/// <summary>
///   Maps exceptions crossing the API boundary to safe, user-facing text.
///   Only messages produced by the API adapter are shown; unexpected
///   exceptions use a generic message so internal details are not exposed.
/// </summary>
unit TaskManager.Client.ErrorMessages;

interface

uses
  System.SysUtils;

function SafeOperationErrorMessage(const AError: Exception): string;
function IsNotFoundApiError(const AError: Exception): Boolean;

implementation

uses
  TaskManager.Client.Ports;

function SafeOperationErrorMessage(const AError: Exception): string;
begin
  if AError = nil then
    Exit('Ocorreu uma falha inesperada.');
  if AError is ETaskApiException then
  begin
    Result := Trim(AError.Message);
    if Result <> '' then
      Exit;
  end;
  Result := 'Ocorreu uma falha inesperada ao comunicar com o serviço.';
end;

function IsNotFoundApiError(const AError: Exception): Boolean;
var
  LApiError: ETaskApiException;
begin
  Result := False;
  if AError is ETaskApiException then
  begin
    LApiError := ETaskApiException(AError);
    Result := (LApiError.HttpStatus = 404) or
      SameText(LApiError.ErrorCode, 'NOT_FOUND');
  end;
end;

end.
