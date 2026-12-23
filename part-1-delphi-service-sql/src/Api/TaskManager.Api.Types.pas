/// <summary>
///   Transport-neutral HTTP request/response types used between the Horse
///   adapter and the API controller. Keeping them independent from Horse/Indy
///   makes the API contract testable without opening network sockets.
/// </summary>
unit TaskManager.Api.Types;

interface

uses
  System.SysUtils;

const
  API_JSON_CONTENT_TYPE = 'application/json; charset=utf-8';
  API_MAX_REQUEST_BODY_BYTES = 65536;

type
  TLogProc = procedure(const ALevel, AMessage: string);

  THttpHeader = record
    Name: string;
    Value: string;
  end;

  THttpHeaders = TArray<THttpHeader>;

  THttpRequest = record
    Method: string;
    Path: string;
    Headers: THttpHeaders;
    Body: TBytes;
  end;

  THttpResponse = record
    StatusCode: Integer;
    ContentType: string;
    Body: string;
    Headers: THttpHeaders;
  end;

function MakeHeader(const AName, AValue: string): THttpHeader;
function HeaderValue(const AHeaders: THttpHeaders; const AName: string): string;
function JsonResponse(const AStatusCode: Integer; const ABody: string): THttpResponse;
function EmptyResponse(const AStatusCode: Integer): THttpResponse;
procedure AddResponseHeader(var AResponse: THttpResponse;
  const AName, AValue: string);
function ResponseHeaderValue(const AResponse: THttpResponse;
  const AName: string): string;

function Utf8Bytes(const AValue: string): TBytes;
function StringOfUtf8(const AValue: TBytes): string;

implementation

function MakeHeader(const AName, AValue: string): THttpHeader;
begin
  Result.Name := AName;
  Result.Value := AValue;
end;

function HeaderValue(const AHeaders: THttpHeaders; const AName: string): string;
var
  I: Integer;
begin
  for I := 0 to High(AHeaders) do
    if SameText(AHeaders[I].Name, AName) then
      Exit(AHeaders[I].Value);
  Result := '';
end;

function JsonResponse(const AStatusCode: Integer; const ABody: string): THttpResponse;
begin
  Result.StatusCode := AStatusCode;
  Result.ContentType := API_JSON_CONTENT_TYPE;
  Result.Body := ABody;
  Result.Headers := nil;
end;

function EmptyResponse(const AStatusCode: Integer): THttpResponse;
begin
  Result.StatusCode := AStatusCode;
  Result.ContentType := '';
  Result.Body := '';
  Result.Headers := nil;
end;

procedure AddResponseHeader(var AResponse: THttpResponse;
  const AName, AValue: string);
var
  LCount: Integer;
begin
  LCount := Length(AResponse.Headers);
  SetLength(AResponse.Headers, LCount + 1);
  AResponse.Headers[LCount] := MakeHeader(AName, AValue);
end;

function ResponseHeaderValue(const AResponse: THttpResponse;
  const AName: string): string;
begin
  Result := HeaderValue(AResponse.Headers, AName);
end;

function Utf8Bytes(const AValue: string): TBytes;
begin
  Result := TEncoding.UTF8.GetBytes(AValue);
end;

function StringOfUtf8(const AValue: TBytes): string;
begin
  Result := TEncoding.UTF8.GetString(AValue);
end;

end.
