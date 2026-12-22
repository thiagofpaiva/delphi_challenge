/// <summary>
///   Strict Indy TCP-based HTTP/1.1 host for the task service.
///
///   The transport deliberately does not use TIdHTTPServer's buffered
///   PostStream: that implementation allocates memory from untrusted
///   Content-Length/chunk sizes before any application or authentication
///   check. This host parses requests incrementally with:
///   - a wall-clock receive deadline (TASK_HTTP_READ_TIMEOUT_SECONDS),
///   - bounded request line/header counts, line length and total headers,
///   - early authentication before any body is read,
///   - early 413 rejection for Content-Length above the API limit,
///   - bounded chunked decoding that rejects a chunk before allocating or
///     reading when cumulative size would exceed the API limit,
///   - one request per connection, always responding with Connection: close.
///
///   The HTTP/JSON contract (routes, status codes and error bodies) remains
///   owned by TTaskApiController and TaskManager.Api.Json.
/// </summary>
unit TaskManager.Infrastructure.HttpServer;

interface

uses
  System.SysUtils,
  System.Classes,
  IdContext,
  IdCustomTCPServer,
  IdIOHandler,
  IdTCPServer,
  IdSocketHandle,
  TaskManager.Api.Types,
  TaskManager.Api.Controller;

type
  TWaitOutcome = (woData, woTimeout, woClosed);
  TReadOutcome = (roOk, roTimeout, roClosed);

  TIdLimitedHTTPServer = class(TIdTCPServer)
  private
    FWriteTimeoutMs: Integer;
    FOnLimitExceeded: TNotifyEvent;
  protected
    procedure DoMaxConnectionsExceeded(AIOHandler: TIdIOHandler); override;
  public
    property WriteTimeoutMs: Integer read FWriteTimeoutMs write FWriteTimeoutMs;
    property OnLimitExceeded: TNotifyEvent read FOnLimitExceeded
      write FOnLimitExceeded;
  end;

  TTaskHttpServer = class
  private
    FController: TTaskApiController;
    FServer: TIdLimitedHTTPServer;
    FHost: string;
    FPort: Integer;
    FReadTimeoutMs: Integer;
    FWriteTimeoutMs: Integer;
    FMaxConnections: Integer;
    FOnLog: TLogProc;
    procedure DoExecute(AContext: TIdContext);
    procedure DoException(AContext: TIdContext; AException: Exception);
    procedure DoLimitExceeded(Sender: TObject);
    procedure DoLog(const ALevel, AMessage: string);
    function WaitForData(AContext: TIdContext;
      const ADeadline: Int64): TWaitOutcome;
    function ReadLineLimited(AContext: TIdContext;
      const ADeadline: Int64; const AMaxBytes: Integer;
      out ALine: string): TReadOutcome;
    function ReadExactBytes(AContext: TIdContext;
      const ADeadline: Int64; var ABuffer: TBytes;
      const AOffset, ACount: Integer): TReadOutcome;
    function ParseRequest(AContext: TIdContext;
      out ARequest: THttpRequest): Boolean;
    procedure SendResponse(AContext: TIdContext;
      const AResponse: THttpResponse);
  public
    constructor Create(const AController: TTaskApiController;
      const AHost: string; const APort: Integer;
      const AReadTimeoutSeconds: Integer = 10;
      const AWriteTimeoutSeconds: Integer = 10;
      const AMaxConnections: Integer = 64);
    destructor Destroy; override;
    procedure Start;
    procedure Stop;
    property OnLog: TLogProc read FOnLog write FOnLog;
  end;

implementation

uses
  System.Diagnostics,
  System.Math,
  IdGlobal,
  IdException,
  IdIOHandlerSocket,
  IdBuffer,
  IdStackConsts,
  IdURI,
  TaskManager.Api.Json;

const
  HTTP_MAX_REQUEST_LINE_BYTES = 8192;
  HTTP_MAX_HEADER_LINE_BYTES = 8192;
  HTTP_MAX_HEADER_COUNT = 100;
  HTTP_MAX_TOTAL_HEADER_BYTES = 32768;
  HTTP_MAX_CHUNK_LINE_BYTES = 1024;
  HTTP_MAX_TRAILER_COUNT = 32;
  HTTP_MAX_TRAILER_BYTES = 8192;
  HTTP_LISTEN_QUEUE = 128;
  EXCESS_DRAIN_MAX_BYTES = 16384;
  EXCESS_DRAIN_FIRST_WAIT_MS = 50;
  EXCESS_DRAIN_STEP_MS = 2;
  EXCESS_DRAIN_TOTAL_MS = 100;

type
  EHttpRequestRejected = class(Exception)
  private
    FStatusCode: Integer;
    FErrorCode: string;
    FPublicMessage: string;
  public
    constructor CreateRejected(const AStatusCode: Integer;
      const AErrorCode, APublicMessage: string);
    property StatusCode: Integer read FStatusCode;
    property ErrorCode: string read FErrorCode;
    property PublicMessage: string read FPublicMessage;
  end;

function MinInt(const ALeft, ARight: Integer): Integer;
begin
  if ALeft < ARight then
    Result := ALeft
  else
    Result := ARight;
end;

var
  GMonotonicClock: TStopwatch;

function MonotonicMilliseconds: Int64;
begin
  Result := GMonotonicClock.ElapsedMilliseconds;
end;

function ReasonPhrase(const AStatusCode: Integer): string;
begin
  case AStatusCode of
    200: Result := 'OK';
    201: Result := 'Created';
    204: Result := 'No Content';
    400: Result := 'Bad Request';
    401: Result := 'Unauthorized';
    404: Result := 'Not Found';
    405: Result := 'Method Not Allowed';
    408: Result := 'Request Timeout';
    413: Result := 'Payload Too Large';
    415: Result := 'Unsupported Media Type';
    417: Result := 'Expectation Failed';
    431: Result := 'Request Header Fields Too Large';
    500: Result := 'Internal Server Error';
    503: Result := 'Service Unavailable';
  else
    Result := 'Unknown';
  end;
end;

procedure AppendHeader(var AHeaders: THttpHeaders; const AName, AValue: string);
var
  LCount: Integer;
begin
  LCount := Length(AHeaders);
  SetLength(AHeaders, LCount + 1);
  AHeaders[LCount] := MakeHeader(AName, AValue);
end;

function TryParseContentLength(const AValue: string; out ALength: Int64): Boolean;
var
  I: Integer;
  LDigit: Int64;
begin
  Result := False;
  ALength := 0;
  if AValue = '' then
    Exit;
  for I := 1 to Length(AValue) do
  begin
    if (AValue[I] < '0') or (AValue[I] > '9') then
      Exit;
    LDigit := Ord(AValue[I]) - Ord('0');
    if ALength > (High(Int64) - LDigit) div 10 then
      Exit;
    ALength := ALength * 10 + LDigit;
  end;
  Result := True;
end;

function TryParseHexSize(const AValue: string; out ASize: Int64): Boolean;
var
  I, LDigit: Integer;
begin
  Result := False;
  ASize := 0;
  if AValue = '' then
    Exit;
  for I := 1 to Length(AValue) do
  begin
    if (AValue[I] >= '0') and (AValue[I] <= '9') then
      LDigit := Ord(AValue[I]) - Ord('0')
    else if (AValue[I] >= 'a') and (AValue[I] <= 'f') then
      LDigit := Ord(AValue[I]) - Ord('a') + 10
    else if (AValue[I] >= 'A') and (AValue[I] <= 'F') then
      LDigit := Ord(AValue[I]) - Ord('A') + 10
    else
      Exit;
    if ASize > (High(Int64) - LDigit) div 16 then
      Exit;
    ASize := ASize * 16 + LDigit;
  end;
  Result := True;
end;

function IsHttpTokenChar(const AChar: Char): Boolean;
begin
  Result := CharInSet(AChar,
    ['0'..'9', 'A'..'Z', 'a'..'z', '!', '#', '$', '%', '&', '''', '*',
     '+', '-', '.', '^', '_', '`', '|', '~']);
end;

function HasDisallowedHttpCtl(const AValue: string): Boolean;
var
  I, LCode: Integer;
begin
  Result := False;
  for I := 1 to Length(AValue) do
  begin
    LCode := Ord(AValue[I]);
    if ((LCode < 32) and (LCode <> 9)) or (LCode = 127) then
      Exit(True);
  end;
end;

function TrimHttpOws(const AValue: string): string;
var
  LStart, LEnd: Integer;
begin
  LStart := 1;
  LEnd := Length(AValue);
  // Only SP and HTAB are valid optional whitespace around a field value.
  while (LStart <= LEnd) and ((AValue[LStart] = ' ') or (AValue[LStart] = #9)) do
    Inc(LStart);
  while (LEnd >= LStart) and ((AValue[LEnd] = ' ') or (AValue[LEnd] = #9)) do
    Dec(LEnd);
  Result := Copy(AValue, LStart, LEnd - LStart + 1);
end;

function ParseHeaderField(const ALine: string;
  out AName, AValue: string): Boolean;
var
  LPos, I: Integer;
  LName, LRawValue: string;
begin
  Result := False;
  AName := '';
  AValue := '';
  if ALine = '' then
    Exit;
  // Obsolete line folding and whitespace before the field-name are rejected.
  if (ALine[1] = ' ') or (ALine[1] = #9) then
    Exit;
  LPos := Pos(':', ALine);
  if LPos <= 1 then
    Exit;

  // Field-name is a token: no whitespace is allowed before the colon.
  LName := Copy(ALine, 1, LPos - 1);
  for I := 1 to Length(LName) do
    if not IsHttpTokenChar(LName[I]) then
      Exit;

  // Validate the raw value before trimming OWS; otherwise VT/FF/CR at the
  // edges would be silently removed and malformed framing accepted.
  LRawValue := Copy(ALine, LPos + 1, MaxInt);
  if HasDisallowedHttpCtl(LRawValue) then
    Exit;
  AValue := TrimHttpOws(LRawValue);

  AName := LName;
  Result := True;
end;

function ExtractRequestPath(const ATarget: string): string;
var
  LURI: TIdURI;
  LPos: Integer;
begin
  if (Copy(ATarget, 1, 7) = 'http://') or
     (Copy(ATarget, 1, 8) = 'https://') then
  begin
    LURI := TIdURI.Create(ATarget);
    try
      // Keep percent-encoding intact for routing: %3F must never become a
      // query separator and let a different route match.
      Result := LURI.Path + LURI.Document;
    finally
      LURI.Free;
    end;
  end
  else
  begin
    Result := ATarget;
    LPos := Pos('?', Result);
    if LPos > 0 then
      Result := Copy(Result, 1, LPos - 1);
    LPos := Pos('#', Result);
    if LPos > 0 then
      Result := Copy(Result, 1, LPos - 1);
  end;
  if Result = '' then
    Result := '/';
end;

function BytesToIdBytes(const ABytes: TBytes): TIdBytes;
begin
  SetLength(Result, Length(ABytes));
  if Length(ABytes) > 0 then
    Move(ABytes[0], Result[0], Length(ABytes));
end;

{ EHttpRequestRejected }

constructor EHttpRequestRejected.CreateRejected(const AStatusCode: Integer;
  const AErrorCode, APublicMessage: string);
begin
  inherited Create(APublicMessage);
  FStatusCode := AStatusCode;
  FErrorCode := AErrorCode;
  FPublicMessage := APublicMessage;
end;

{ TTaskHttpServer }

constructor TTaskHttpServer.Create(const AController: TTaskApiController;
  const AHost: string; const APort, AReadTimeoutSeconds,
  AWriteTimeoutSeconds, AMaxConnections: Integer);
var
  LBinding: TIdSocketHandle;
begin
  inherited Create;
  if AController = nil then
    raise EArgumentNilException.Create('AController');
  if (APort < 1) or (APort > 65535) then
    raise EArgumentException.Create('Invalid HTTP port.');
  if Trim(AHost) = '' then
    raise EArgumentException.Create('Invalid listen host.');
  if (AReadTimeoutSeconds < 1) or (AReadTimeoutSeconds > 120) then
    raise EArgumentException.Create('HTTP read timeout must be between 1 and 120 seconds.');
  if (AWriteTimeoutSeconds < 1) or (AWriteTimeoutSeconds > 120) then
    raise EArgumentException.Create('HTTP write timeout must be between 1 and 120 seconds.');
  if (AMaxConnections < 1) or (AMaxConnections > 1024) then
    raise EArgumentException.Create('HTTP max connections must be between 1 and 1024.');

  FController := AController;
  FHost := Trim(AHost);
  FPort := APort;
  FReadTimeoutMs := AReadTimeoutSeconds * 1000;
  FWriteTimeoutMs := AWriteTimeoutSeconds * 1000;
  FMaxConnections := AMaxConnections;

  FServer := TIdLimitedHTTPServer.Create(nil);
  try
    FServer.DefaultPort := FPort;
    FServer.MaxConnections := FMaxConnections;
    FServer.ListenQueue := HTTP_LISTEN_QUEUE;
    FServer.WriteTimeoutMs := FWriteTimeoutMs;
    FServer.OnLimitExceeded := DoLimitExceeded;
    FServer.Bindings.Clear;
    LBinding := FServer.Bindings.Add;
    LBinding.IP := FHost;
    LBinding.Port := FPort;
    FServer.OnExecute := DoExecute;
    FServer.OnException := DoException;
  except
    FServer.Free;
    raise;
  end;
end;

destructor TTaskHttpServer.Destroy;
begin
  if FServer <> nil then
  begin
    try
      if FServer.Active then
        FServer.Active := False;
    except
      // Destructor must not raise while releasing the listener.
    end;
    FServer.Free;
  end;
  inherited Destroy;
end;

procedure TTaskHttpServer.Start;
begin
  if not FServer.Active then
    FServer.Active := True;
end;

procedure TTaskHttpServer.Stop;
begin
  if (FServer <> nil) and FServer.Active then
    FServer.Active := False;
end;

procedure TTaskHttpServer.DoLog(const ALevel, AMessage: string);
begin
  if Assigned(FOnLog) then
    FOnLog(ALevel, AMessage);
end;

procedure TTaskHttpServer.DoException(AContext: TIdContext;
  AException: Exception);
begin
  // OnExecute handles protocol/application failures; unexpected exceptions
  // are logged without secrets and the connection is closed by the transport.
  DoLog('ERROR', 'HTTP connection failure: ' + AException.ClassName + ': ' +
    AException.Message);
end;

procedure TTaskHttpServer.DoLimitExceeded(Sender: TObject);
begin
  DoLog('WARN', 'HTTP connection limit reached; rejecting excess connection.');
end;

function TTaskHttpServer.WaitForData(AContext: TIdContext;
  const ADeadline: Int64): TWaitOutcome;
var
  LRemaining: Int64;
  LWait: Integer;
begin
  repeat
    if AContext.Connection = nil then
      Exit(woClosed);
    if AContext.Connection.IOHandler.InputBuffer.Size > 0 then
      Exit(woData);
    if not AContext.Connection.Connected then
      Exit(woClosed);
    // Connected() probes the socket and may have already moved the request
    // bytes into Indy's InputBuffer. Recheck it before entering
    // CheckForDataOnSource(), otherwise its socket wait can sleep for a full
    // slice even though buffered data is ready.
    if AContext.Connection.IOHandler.InputBuffer.Size > 0 then
      Exit(woData);

    LRemaining := ADeadline - MonotonicMilliseconds;
    if LRemaining <= 0 then
      Exit(woTimeout);
    if LRemaining > 500 then
      LWait := 500
    else
      LWait := Integer(LRemaining);

    try
      AContext.Connection.IOHandler.CheckForDataOnSource(LWait);
    except
      on E: Exception do
      begin
        if AContext.Connection.IOHandler.InputBuffer.Size > 0 then
          Exit(woData);
        Exit(woClosed);
      end;
    end;

    if AContext.Connection.IOHandler.InputBuffer.Size > 0 then
      Exit(woData);
  until False;
end;

function TTaskHttpServer.ReadLineLimited(AContext: TIdContext;
  const ADeadline: Int64; const AMaxBytes: Integer;
  out ALine: string): TReadOutcome;
var
  LRaw: TBytes;
  LLength, LCapacity: Integer;
  LByte: Byte;
  LWait: TWaitOutcome;
begin
  ALine := '';
  SetLength(LRaw, 0);
  LLength := 0;
  LCapacity := 0;
  repeat
    if AContext.Connection.IOHandler.InputBuffer.Size = 0 then
    begin
      LWait := WaitForData(AContext, ADeadline);
      if LWait = woTimeout then
        Exit(roTimeout);
      if LWait = woClosed then
        Exit(roClosed);
    end;

    try
      LByte := AContext.Connection.IOHandler.InputBuffer.ExtractToUInt8(-1);
    except
      Exit(roClosed);
    end;

    if LByte = 10 then // LF
      Break;

    if LLength >= AMaxBytes then
      raise EHttpRequestRejected.CreateRejected(431, 'HEADERS_TOO_LARGE',
        'Request headers exceed the allowed size or count.');

    if LLength >= LCapacity then
    begin
      if LCapacity = 0 then
        LCapacity := 128
      else
        LCapacity := LCapacity * 2;
      if LCapacity > AMaxBytes then
        LCapacity := AMaxBytes;
      SetLength(LRaw, LCapacity);
    end;
    LRaw[LLength] := LByte;
    Inc(LLength);
  until False;

  if (LLength > 0) and (LRaw[LLength - 1] = 13) then // CRLF
    Dec(LLength);
  SetLength(LRaw, LLength);

  ALine := TEncoding.UTF8.GetString(LRaw);
  Result := roOk;
end;

function TTaskHttpServer.ReadExactBytes(AContext: TIdContext;
  const ADeadline: Int64; var ABuffer: TBytes;
  const AOffset, ACount: Integer): TReadOutcome;
var
  LOffset, LRemaining, LChunk: Integer;
  LPiece: TIdBytes;
  LWait: TWaitOutcome;
begin
  LOffset := AOffset;
  LRemaining := ACount;
  while LRemaining > 0 do
  begin
    if AContext.Connection.IOHandler.InputBuffer.Size = 0 then
    begin
      LWait := WaitForData(AContext, ADeadline);
      if LWait = woTimeout then
        Exit(roTimeout);
      if LWait = woClosed then
        Exit(roClosed);
    end;

    LChunk := MinInt(LRemaining,
      AContext.Connection.IOHandler.InputBuffer.Size);
    if LChunk <= 0 then
      Continue;

    if Length(LPiece) < LChunk then
      SetLength(LPiece, LChunk);
    try
      AContext.Connection.IOHandler.InputBuffer.ExtractToBytes(
        LPiece, LChunk, False);
    except
      Exit(roClosed);
    end;
    Move(LPiece[0], ABuffer[LOffset], LChunk);
    Inc(LOffset, LChunk);
    Dec(LRemaining, LChunk);
  end;
  Result := roOk;
end;

function TTaskHttpServer.ParseRequest(AContext: TIdContext;
  out ARequest: THttpRequest): Boolean;
var
  LDeadline: Int64;
  LLine, LMethod, LTarget, LVersion, LName, LValue, LPath: string;
  LContentLengthText, LTransferEncodingText, LExpect: string;
  LHeaders: THttpHeaders;
  LHeaderCount, LTotalHeaderBytes: Integer;
  LContentLengthCount, LTransferEncodingCount: Integer;
  LPos, LTrailerCount, LTrailerBytes: Integer;
  LContentLength, LChunkSize, LTotal: Int64;
  LHasContentLength, LIsChunked: Boolean;
  LOutcome: TReadOutcome;
  LBody: TBytes;
  LTerminator: string;

  procedure Reject(const AStatusCode: Integer; const ACode, AMessage: string);
  begin
    raise EHttpRequestRejected.CreateRejected(AStatusCode, ACode, AMessage);
  end;

  procedure CheckOutcome(const AOutcome: TReadOutcome);
  begin
    if AOutcome = roTimeout then
      Reject(408, 'REQUEST_TIMEOUT',
        'Request was not received within the allowed time.')
    else if AOutcome = roClosed then
      raise EHttpRequestRejected.CreateRejected(0, '', '');
  end;

begin
  LDeadline := MonotonicMilliseconds + Int64(FReadTimeoutMs);

  LOutcome := ReadLineLimited(AContext, LDeadline,
    HTTP_MAX_REQUEST_LINE_BYTES, LLine);
  if LOutcome = roClosed then
    Exit(False);
  if LOutcome = roTimeout then
    Reject(408, 'REQUEST_TIMEOUT',
      'Request was not received within the allowed time.');
  if LLine = '' then
    Reject(400, 'BAD_REQUEST', 'The HTTP request is malformed.');

  // Request line: METHOD SP request-target SP HTTP/1.x
  LPos := Pos(' ', LLine);
  if LPos <= 0 then
    Reject(400, 'BAD_REQUEST', 'The HTTP request is malformed.');
  LMethod := UpperCase(Trim(Copy(LLine, 1, LPos - 1)));
  LTarget := Trim(Copy(LLine, LPos + 1, MaxInt));
  LPos := Pos(' ', LTarget);
  if LPos <= 0 then
    Reject(400, 'BAD_REQUEST', 'The HTTP request is malformed.');
  LVersion := Trim(Copy(LTarget, LPos + 1, MaxInt));
  LTarget := Trim(Copy(LTarget, 1, LPos - 1));
  if (LMethod = '') or (LTarget = '') or (Pos(' ', LVersion) > 0) then
    Reject(400, 'BAD_REQUEST', 'The HTTP request is malformed.');
  if (LVersion <> 'HTTP/1.1') and (LVersion <> 'HTTP/1.0') then
    Reject(400, 'BAD_REQUEST', 'Unsupported HTTP version.');

  LHeaders := nil;
  LHeaderCount := 0;
  LTotalHeaderBytes := 0;
  LContentLengthCount := 0;
  LTransferEncodingCount := 0;
  LContentLengthText := '';
  LTransferEncodingText := '';

  repeat
    LOutcome := ReadLineLimited(AContext, LDeadline,
      HTTP_MAX_HEADER_LINE_BYTES, LLine);
    if LOutcome = roTimeout then
      Reject(408, 'REQUEST_TIMEOUT',
        'Request was not received within the allowed time.');
    if LOutcome = roClosed then
      Exit(False);

    Inc(LTotalHeaderBytes, Length(LLine) + 2);
    if LTotalHeaderBytes > HTTP_MAX_TOTAL_HEADER_BYTES then
      Reject(431, 'HEADERS_TOO_LARGE',
        'Request headers exceed the allowed size or count.');
    if LLine = '' then
      Break;

    Inc(LHeaderCount);
    if LHeaderCount > HTTP_MAX_HEADER_COUNT then
      Reject(431, 'HEADERS_TOO_LARGE',
        'Request headers exceed the allowed size or count.');
    if not ParseHeaderField(LLine, LName, LValue) then
      Reject(400, 'BAD_REQUEST', 'The HTTP request is malformed.');

    AppendHeader(LHeaders, LName, LValue);
    if SameText(LName, 'Content-Length') then
    begin
      Inc(LContentLengthCount);
      if LContentLengthCount = 1 then
        LContentLengthText := LValue;
    end;
    if SameText(LName, 'Transfer-Encoding') then
    begin
      Inc(LTransferEncodingCount);
      if LTransferEncodingCount = 1 then
        LTransferEncodingText := LValue;
    end;
  until False;

  if LContentLengthCount > 1 then
    Reject(400, 'BAD_REQUEST', 'Duplicate Content-Length header.');
  if LTransferEncodingCount > 1 then
    Reject(400, 'BAD_REQUEST', 'Duplicate Transfer-Encoding header.');

  LHasContentLength := LContentLengthCount = 1;
  LIsChunked := LTransferEncodingCount = 1;
  if LIsChunked then
  begin
    if not SameText(LowerCase(TrimHttpOws(LTransferEncodingText)), 'chunked') then
      Reject(400, 'BAD_REQUEST', 'Unsupported Transfer-Encoding.');
  end;
  if LIsChunked and LHasContentLength then
    Reject(400, 'BAD_REQUEST',
      'Content-Length cannot be combined with Transfer-Encoding.');

  LContentLength := 0;
  if LHasContentLength then
  begin
    if not TryParseContentLength(LContentLengthText, LContentLength) then
      Reject(400, 'BAD_REQUEST', 'Invalid Content-Length header.');
  end;

  LPath := ExtractRequestPath(LTarget);
  ARequest.Method := LMethod;
  ARequest.Path := LPath;
  ARequest.Headers := LHeaders;
  ARequest.Body := nil;

  // Authenticate before rejecting by size or reading/allocating any body.
  if not FController.IsAuthorized(ARequest) then
    Reject(401, 'UNAUTHORIZED',
      'A valid X-API-Key header is required.');

  if LHasContentLength and (LContentLength > API_MAX_REQUEST_BODY_BYTES) then
    Reject(413, 'PAYLOAD_TOO_LARGE',
      'Request body exceeds the maximum allowed size.');

  LExpect := LowerCase(TrimHttpOws(HeaderValue(LHeaders, 'Expect')));
  if LExpect <> '' then
  begin
    if LExpect <> '100-continue' then
      Reject(417, 'EXPECTATION_FAILED', 'Unsupported Expect header.');
    if LIsChunked or (LHasContentLength and (LContentLength > 0)) then
      AContext.Connection.IOHandler.Write(
        'HTTP/1.1 100 Continue'#13#10#13#10);
  end;

  LBody := nil;
  if LIsChunked then
  begin
    LTotal := 0;
    repeat
      LOutcome := ReadLineLimited(AContext, LDeadline,
        HTTP_MAX_CHUNK_LINE_BYTES, LLine);
      CheckOutcome(LOutcome);

      if HasDisallowedHttpCtl(LLine) then
        Reject(400, 'BAD_REQUEST', 'Invalid chunked request body.');
      LPos := Pos(';', LLine);
      if LPos > 0 then
        LLine := Copy(LLine, 1, LPos - 1);
      LLine := TrimHttpOws(LLine);
      if not TryParseHexSize(LLine, LChunkSize) then
        Reject(400, 'BAD_REQUEST', 'Invalid chunked request body.');

      if LChunkSize = 0 then
      begin
        LTrailerCount := 0;
        LTrailerBytes := 0;
        repeat
          LOutcome := ReadLineLimited(AContext, LDeadline,
            HTTP_MAX_HEADER_LINE_BYTES, LLine);
          CheckOutcome(LOutcome);
          if LLine = '' then
            Break;
          Inc(LTrailerCount);
          Inc(LTrailerBytes, Length(LLine) + 2);
          if (LTrailerCount > HTTP_MAX_TRAILER_COUNT) or
             (LTrailerBytes > HTTP_MAX_TRAILER_BYTES) then
            Reject(431, 'HEADERS_TOO_LARGE',
              'Request headers exceed the allowed size or count.');
          if not ParseHeaderField(LLine, LName, LValue) then
            Reject(400, 'BAD_REQUEST', 'Invalid chunked request body.');
          // Trailers must never redefine framing, routing or authentication
          // metadata; unknown valid trailers are parsed and ignored.
          if SameText(LName, 'Content-Length') or
             SameText(LName, 'Transfer-Encoding') or
             SameText(LName, 'Host') or
             SameText(LName, 'Connection') or
             SameText(LName, 'Expect') or
             SameText(LName, 'X-API-Key') or
             SameText(LName, 'Trailer') then
            Reject(400, 'BAD_REQUEST',
              'Forbidden field in chunked trailer.');
        until False;
        Break;
      end;

      if LChunkSize > Int64(API_MAX_REQUEST_BODY_BYTES) - LTotal then
        Reject(413, 'PAYLOAD_TOO_LARGE',
          'Request body exceeds the maximum allowed size.');

      // Bounded allocation: total never exceeds API_MAX_REQUEST_BODY_BYTES.
      SetLength(LBody, Integer(LTotal + LChunkSize));
      LOutcome := ReadExactBytes(AContext, LDeadline, LBody,
        Integer(LTotal), Integer(LChunkSize));
      CheckOutcome(LOutcome);
      Inc(LTotal, LChunkSize);

      LOutcome := ReadLineLimited(AContext, LDeadline, 16, LTerminator);
      CheckOutcome(LOutcome);
      if LTerminator <> '' then
        Reject(400, 'BAD_REQUEST', 'Invalid chunked request body.');
    until False;
  end
  else if LHasContentLength and (LContentLength > 0) then
  begin
    if LContentLength > API_MAX_REQUEST_BODY_BYTES then
      Reject(413, 'PAYLOAD_TOO_LARGE',
        'Request body exceeds the maximum allowed size.');
    SetLength(LBody, Integer(LContentLength));
    LOutcome := ReadExactBytes(AContext, LDeadline, LBody, 0,
      Integer(LContentLength));
    CheckOutcome(LOutcome);
  end;

  ARequest.Body := LBody;
  Result := True;
end;

function BuildRawResponse(const AResponse: THttpResponse): TBytes;
var
  LHead: string;
  LBodyBytes, LHeadBytes: TBytes;
  I: Integer;
begin
  SetLength(LBodyBytes, 0);
  if AResponse.StatusCode <> 204 then
    LBodyBytes := Utf8Bytes(AResponse.Body);

  LHead := 'HTTP/1.1 ' + IntToStr(AResponse.StatusCode) + ' ' +
    ReasonPhrase(AResponse.StatusCode) + #13#10;
  if (AResponse.StatusCode <> 204) and (AResponse.ContentType <> '') then
    LHead := LHead + 'Content-Type: ' + AResponse.ContentType + #13#10;
  LHead := LHead + 'Content-Length: ' + IntToStr(Length(LBodyBytes)) + #13#10 +
    'Cache-Control: no-store'#13#10 +
    'X-Content-Type-Options: nosniff'#13#10 +
    'Connection: close'#13#10;
  for I := 0 to High(AResponse.Headers) do
    LHead := LHead + AResponse.Headers[I].Name + ': ' +
      AResponse.Headers[I].Value + #13#10;
  LHead := LHead + #13#10;

  LHeadBytes := Utf8Bytes(LHead);
  SetLength(Result, Length(LHeadBytes) + Length(LBodyBytes));
  if Length(LHeadBytes) > 0 then
    Move(LHeadBytes[0], Result[0], Length(LHeadBytes));
  if Length(LBodyBytes) > 0 then
    Move(LBodyBytes[0], Result[Length(LHeadBytes)], Length(LBodyBytes));
end;

procedure TIdLimitedHTTPServer.DoMaxConnectionsExceeded(AIOHandler: TIdIOHandler);
var
  LResponse: THttpResponse;
  LBytes: TIdBytes;
  LDeadline, LRemaining: Int64;
  LDrained, LWait: Integer;
  LFirstWait: Boolean;
begin
  if Assigned(FOnLimitExceeded) then
  begin
    try
      FOnLimitExceeded(Self);
    except
      // Logging must never interfere with closing the excess connection.
    end;
  end;

  if AIOHandler = nil then
    Exit;

  try
    if AIOHandler is TIdIOHandlerSocket then
    begin
      try
        TIdIOHandlerSocket(AIOHandler).Binding.SetSockOpt(
          Id_SOL_SOCKET, Id_SO_SNDTIMEO, FWriteTimeoutMs);
      except
        // Best effort; the connection is closed by Indy if writing fails.
      end;
    end;
    LResponse := JsonResponse(503, ErrorResponseJson('SERVICE_UNAVAILABLE',
      'The server is at its connection limit. Please retry later.'));
    LBytes := BytesToIdBytes(BuildRawResponse(LResponse));
    if Length(LBytes) > 0 then
      AIOHandler.Write(LBytes, Length(LBytes), 0);
  except
    // The overload response is best effort; Indy still disconnects the peer.
  end;

  // Drain the already-sent/received request bytes before Indy closes the
  // socket. Closing a Windows socket with unread data sends RST, which can
  // discard the 503 response in transit. This is strictly bounded so a flood
  // of idle excess connections cannot hold the listener for long.
  try
    LDeadline := MonotonicMilliseconds + EXCESS_DRAIN_TOTAL_MS;
    LDrained := 0;
    LFirstWait := True;
    repeat
      if AIOHandler.InputBuffer.Size > 0 then
      begin
        Inc(LDrained, AIOHandler.InputBuffer.Size);
        AIOHandler.InputBuffer.Clear;
        LFirstWait := False;
      end;
      if LDrained >= EXCESS_DRAIN_MAX_BYTES then
        Break;
      LRemaining := LDeadline - MonotonicMilliseconds;
      if LRemaining <= 0 then
        Break;
      if LFirstWait then
      begin
        if LRemaining > EXCESS_DRAIN_FIRST_WAIT_MS then
          LWait := EXCESS_DRAIN_FIRST_WAIT_MS
        else
          LWait := Integer(LRemaining);
      end
      else
      begin
        if LRemaining > EXCESS_DRAIN_STEP_MS then
          LWait := EXCESS_DRAIN_STEP_MS
        else
          LWait := Integer(LRemaining);
      end;
      try
        if not AIOHandler.CheckForDataOnSource(LWait) then
          Break;
      except
        Break;
      end;
      LFirstWait := False;
    until False;
  except
    // Draining is best effort before the rejected connection is closed.
  end;
end;

procedure TTaskHttpServer.SendResponse(AContext: TIdContext;
  const AResponse: THttpResponse);
var
  LIdBytes: TIdBytes;
begin
  LIdBytes := BytesToIdBytes(BuildRawResponse(AResponse));
  if Length(LIdBytes) > 0 then
    AContext.Connection.IOHandler.Write(LIdBytes, Length(LIdBytes), 0);
end;

procedure TTaskHttpServer.DoExecute(AContext: TIdContext);
var
  LRequest: THttpRequest;
  LResponse: THttpResponse;
  LHasResponse: Boolean;
  LAppliedTimeout: Integer;
  LIOHandler: TIdIOHandler;
  LSocket: TIdIOHandlerSocket;
begin
  LHasResponse := False;
  try
    if (AContext = nil) or (AContext.Connection = nil) then
      Exit;
    LIOHandler := AContext.Connection.IOHandler;
    if (LIOHandler = nil) or (not LIOHandler.Opened) then
      Exit;

    // A context must never run request handling against an already closed
    // socket (for example after a previous invocation disconnected it).
    if AContext.Connection.Socket <> nil then
    begin
      LSocket := AContext.Connection.Socket;
      if (LSocket.Binding = nil) or (not LSocket.Binding.HandleAllocated) then
        Exit;
    end;

    try
      LIOHandler.ReadTimeout := FReadTimeoutMs;
      if AContext.Connection.Socket <> nil then
      begin
        try
          LSocket := AContext.Connection.Socket;
          LSocket.Binding.SetSockOpt(
            Id_SOL_SOCKET, Id_SO_SNDTIMEO, FWriteTimeoutMs);
          LAppliedTimeout := 0;
          LSocket.Binding.GetSockOpt(
            Id_SOL_SOCKET, Id_SO_SNDTIMEO, LAppliedTimeout);
          if LAppliedTimeout <> FWriteTimeoutMs then
            DoLog('WARN', Format(
              'HTTP send timeout mismatch (requested=%dms actual=%dms).',
              [FWriteTimeoutMs, LAppliedTimeout]));
        except
          on E: Exception do
            DoLog('WARN', 'Could not apply HTTP send timeout: ' +
              E.ClassName + ': ' + E.Message);
        end;
      end;
      if ParseRequest(AContext, LRequest) then
      begin
        LResponse := FController.Handle(LRequest);
        LHasResponse := True;
      end;
    except
      on E: EHttpRequestRejected do
      begin
        if E.StatusCode > 0 then
        begin
          LResponse := JsonResponse(E.StatusCode,
            ErrorResponseJson(E.ErrorCode, E.PublicMessage));
          LHasResponse := True;
        end;
      end;
      on E: Exception do
      begin
        DoLog('ERROR', 'HTTP transport error: ' + E.ClassName + ': ' +
          E.Message);
        LResponse := JsonResponse(500,
          ErrorResponseJson('INTERNAL_ERROR', 'An unexpected error occurred.'));
        LHasResponse := True;
      end;
    end;

    if LHasResponse then
      SendResponse(AContext, LResponse);
  except
    on E: EIdConnClosedGracefully do
    begin
      // Peer closed before/while reading the response; nothing to log as a
      // server error for a one-request connection that is being closed.
    end;
    on E: Exception do
      DoLog('ERROR', 'Failed to send HTTP response: ' + E.ClassName + ': ' +
        E.Message);
  end;

  // Discard any unread request bytes buffered by Indy. TIdIOHandlerSocket.
  // Connected returns True while its InputBuffer is non-empty even after the
  // socket was closed, which would make TIdTCPServer run OnExecute again on
  // this same context. Clearing first guarantees one execution per connection.
  try
    if (AContext.Connection <> nil) and
       (AContext.Connection.IOHandler <> nil) then
      AContext.Connection.IOHandler.InputBuffer.Clear;
  except
    // Ignore cleanup errors while closing the client connection.
  end;
  try
    if AContext.Connection <> nil then
      AContext.Connection.Disconnect(False);
  except
    // Ignore errors while closing the client connection.
  end;
end;

initialization
  GMonotonicClock := TStopwatch.StartNew;

end.
