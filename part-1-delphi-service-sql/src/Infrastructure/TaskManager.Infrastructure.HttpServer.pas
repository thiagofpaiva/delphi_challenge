/// <summary>
///   HTTP transport adapter for the task service backed by the vendored
///   HashLoad Horse framework (Console/Indy provider).
///
///   Horse owns socket listening, request parsing, route dispatch and the
///   middleware pipeline. This unit only adapts Horse request/response objects
///   to the transport-neutral THttpRequest/THttpResponse used by
///   TTaskApiController and enforces cross-cutting API concerns as Horse
///   middleware (security headers, API key, body-size limit, centralized error
///   mapping and JSON normalization of framework 404/405 responses).
///
///   The business/JSON contract remains owned by TTaskApiController and
///   TaskManager.Api.Json.
/// </summary>
unit TaskManager.Infrastructure.HttpServer;

interface

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  Horse,
  TaskManager.Api.Types,
  TaskManager.Api.Controller;

type
  TTaskHttpServer = class
  private
    FController: TTaskApiController;
    FHost: string;
    FPort: Integer;
    FReadTimeoutMs: Integer;
    FWriteTimeoutMs: Integer;
    FMaxConnections: Integer;
    FOnLog: TLogProc;
    FListenThread: TThread;
    FListenEvent: TEvent;
    FStartFailed: Boolean;
    FStartError: string;
    procedure DoLog(const ALevel, AMessage: string);
    procedure ConfigureHorse;
    procedure RegisterRoutes;
    function BuildTransportRequest(AReq: THorseRequest): THttpRequest;
    procedure ApplyTransportResponse(const AResponse: THttpResponse;
      ARes: THorseResponse);
    procedure HandleApiRequest(AReq: THorseRequest; ARes: THorseResponse);
    procedure MiddlewareError(AReq: THorseRequest; ARes: THorseResponse;
      Next: TProc);
    procedure MiddlewareResponseHeaders(AReq: THorseRequest;
      ARes: THorseResponse; Next: TProc);
    procedure MiddlewareAuthenticate(AReq: THorseRequest;
      ARes: THorseResponse; Next: TProc);
    procedure MiddlewareBodyLimit(AReq: THorseRequest;
      ARes: THorseResponse; Next: TProc);
    procedure MiddlewareFrameworkErrors(AReq: THorseRequest;
      ARes: THorseResponse; Next: TProc);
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
  Winapi.Windows,
  System.StrUtils,
  Web.HTTPApp,
  TaskManager.Domain.Task,
  TaskManager.Application.Ports,
  TaskManager.Api.Json;

const
  HORSE_START_TIMEOUT_MS = 15000;
  HORSE_LISTEN_QUEUE = 128;

type
  TStartupError = class(Exception);

function ResponseUsesApiJson(const ARes: THorseResponse): Boolean;
var
  LRaw: TWebResponse;
begin
  Result := False;
  if ARes = nil then
    Exit;
  LRaw := ARes.RawWebResponse;
  if LRaw = nil then
    Exit;
  Result := StartsText('application/json', LRaw.ContentType);
end;

{ TTaskHttpServer }

constructor TTaskHttpServer.Create(const AController: TTaskApiController;
  const AHost: string; const APort, AReadTimeoutSeconds,
  AWriteTimeoutSeconds, AMaxConnections: Integer);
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
  FListenEvent := TEvent.Create(nil, True, False, '');
end;

destructor TTaskHttpServer.Destroy;
begin
  Stop;
  FreeAndNil(FListenEvent);
  inherited Destroy;
end;

procedure TTaskHttpServer.DoLog(const ALevel, AMessage: string);
begin
  if Assigned(FOnLog) then
    FOnLog(ALevel, AMessage);
end;

procedure TTaskHttpServer.ConfigureHorse;
begin
  // Horse Console/Indy provider limits and socket options that are publicly
  // configurable by the provider. TASK_HTTP_WRITE_TIMEOUT_SECONDS is validated
  // in TServiceConfig but Horse 3.3.17 does not expose an Indy write-timeout
  // hook on this provider; see docs/SECURITY_AND_CONFIGURATION.md.
  THorseProvider.Host := FHost;
  THorseProvider.Port := FPort;
  THorseProvider.MaxConnections := FMaxConnections;
  THorseProvider.ListenQueue := HORSE_LISTEN_QUEUE;
  THorseProvider.ReadTimeout := FReadTimeoutMs;
  THorseProvider.KeepConnectionAlive := False;
end;

procedure TTaskHttpServer.RegisterRoutes;
begin
  // The radix router resolves the registered API routes and applies global
  // middleware and its 404/405 finalizers in a single pass per request.
  THorse.UseRadixRouter;

  // Registration order matters in Horse: the first global middleware is the
  // outermost wrapper. Error handling wraps headers so even mapped failures
  // receive the security headers.
  THorse.Use(
    procedure(AReq: THorseRequest; ARes: THorseResponse; Next: TProc)
    begin
      MiddlewareError(AReq, ARes, Next);
    end);
  THorse.Use(
    procedure(AReq: THorseRequest; ARes: THorseResponse; Next: TProc)
    begin
      MiddlewareResponseHeaders(AReq, ARes, Next);
    end);
  THorse.Use(
    procedure(AReq: THorseRequest; ARes: THorseResponse; Next: TProc)
    begin
      MiddlewareAuthenticate(AReq, ARes, Next);
    end);
  THorse.Use(
    procedure(AReq: THorseRequest; ARes: THorseResponse; Next: TProc)
    begin
      MiddlewareBodyLimit(AReq, ARes, Next);
    end);
  THorse.Use(
    procedure(AReq: THorseRequest; ARes: THorseResponse; Next: TProc)
    begin
      MiddlewareFrameworkErrors(AReq, ARes, Next);
    end);

  THorse.Get('/api/v1/tasks',
    procedure(AReq: THorseRequest; ARes: THorseResponse)
    begin
      HandleApiRequest(AReq, ARes);
    end);
  THorse.Post('/api/v1/tasks',
    procedure(AReq: THorseRequest; ARes: THorseResponse)
    begin
      HandleApiRequest(AReq, ARes);
    end);
  THorse.Get('/api/v1/tasks/:id',
    procedure(AReq: THorseRequest; ARes: THorseResponse)
    begin
      HandleApiRequest(AReq, ARes);
    end);
  THorse.Delete('/api/v1/tasks/:id',
    procedure(AReq: THorseRequest; ARes: THorseResponse)
    begin
      HandleApiRequest(AReq, ARes);
    end);
  THorse.Patch('/api/v1/tasks/:id/status',
    procedure(AReq: THorseRequest; ARes: THorseResponse)
    begin
      HandleApiRequest(AReq, ARes);
    end);
  THorse.Get('/api/v1/statistics',
    procedure(AReq: THorseRequest; ARes: THorseResponse)
    begin
      HandleApiRequest(AReq, ARes);
    end);

  // Unknown paths, invalid ids and wrong methods are delegated to the
  // transport-neutral controller through Horse's wildcard route so the
  // documented JSON 404/405 responses stay in one place.
  THorse.All('/*',
    procedure(AReq: THorseRequest; ARes: THorseResponse)
    begin
      HandleApiRequest(AReq, ARes);
    end);
end;

function TTaskHttpServer.BuildTransportRequest(AReq: THorseRequest): THttpRequest;
var
  LPair: TPair<string, string>;
  LCount: Integer;
  LPath: string;
  LBody: TBytes;
begin
  Result.Method := UpperCase(AReq.Method);
  LPath := AReq.RawPathInfo;
  if LPath = '' then
    LPath := '/';
  Result.Path := LPath;

  Result.Headers := nil;
  LCount := 0;
  for LPair in AReq.Headers.Dictionary do
  begin
    SetLength(Result.Headers, LCount + 1);
    Result.Headers[LCount] := MakeHeader(LPair.Key, LPair.Value);
    Inc(LCount);
  end;

  LBody := nil;
  if (AReq.RawWebRequest <> nil) and (AReq.RawWebRequest.ContentLength > 0) then
    LBody := AReq.RawWebRequest.RawContent;
  Result.Body := LBody;
end;

procedure TTaskHttpServer.ApplyTransportResponse(const AResponse: THttpResponse;
  ARes: THorseResponse);
var
  I: Integer;
begin
  if AResponse.StatusCode = 204 then
  begin
    ARes.Status(204);
    // Force an explicit empty body; otherwise Indy may synthesize an HTML body.
    ARes.Send('');
  end
  else
  begin
    if AResponse.ContentType <> '' then
      ARes.ContentType(AResponse.ContentType);
    ARes.Status(AResponse.StatusCode);
    ARes.Send(AResponse.Body);
  end;
  for I := 0 to High(AResponse.Headers) do
    ARes.AddHeader(AResponse.Headers[I].Name, AResponse.Headers[I].Value);
end;

procedure TTaskHttpServer.HandleApiRequest(AReq: THorseRequest;
  ARes: THorseResponse);
var
  LRequest: THttpRequest;
  LResponse: THttpResponse;
begin
  LRequest := BuildTransportRequest(AReq);
  LResponse := FController.Handle(LRequest);
  ApplyTransportResponse(LResponse, ARes);
end;

procedure TTaskHttpServer.MiddlewareError(AReq: THorseRequest;
  ARes: THorseResponse; Next: TProc);
var
  LResponse: THttpResponse;
begin
  try
    Next;
  except
    on E: ETaskValidationException do
    begin
      LResponse := JsonResponse(400,
        ErrorResponseJsonWithDetails('VALIDATION_ERROR',
          'The request contains invalid values.', E.Issues));
      ApplyTransportResponse(LResponse, ARes);
    end;
    on E: ETaskNotFoundException do
    begin
      LResponse := JsonResponse(404, ErrorResponseJson('NOT_FOUND', E.Message));
      ApplyTransportResponse(LResponse, ARes);
    end;
    on E: ETaskStorageException do
    begin
      DoLog('ERROR', 'Task storage failure: ' + E.Message);
      LResponse := JsonResponse(503,
        ErrorResponseJson('DATABASE_UNAVAILABLE',
          'Task storage is unavailable. Please try again later.'));
      ApplyTransportResponse(LResponse, ARes);
    end;
    on E: Exception do
    begin
      DoLog('ERROR', 'Unhandled API error: ' + E.ClassName + ': ' + E.Message);
      LResponse := JsonResponse(500,
        ErrorResponseJson('INTERNAL_ERROR',
          'An unexpected error occurred.'));
      ApplyTransportResponse(LResponse, ARes);
    end;
  end;
end;

procedure TTaskHttpServer.MiddlewareResponseHeaders(AReq: THorseRequest;
  ARes: THorseResponse; Next: TProc);
begin
  try
    Next;
  finally
    ARes.AddHeader('Cache-Control', 'no-store');
    ARes.AddHeader('X-Content-Type-Options', 'nosniff');
  end;
end;

procedure TTaskHttpServer.MiddlewareAuthenticate(AReq: THorseRequest;
  ARes: THorseResponse; Next: TProc);
var
  LRequest: THttpRequest;
  LResponse: THttpResponse;
  LPair: TPair<string, string>;
  LCount: Integer;
begin
  // Build only the headers needed by the controller's constant-time check.
  LRequest.Method := UpperCase(AReq.Method);
  LRequest.Path := AReq.RawPathInfo;
  LRequest.Body := nil;
  LRequest.Headers := nil;
  LCount := 0;
  for LPair in AReq.Headers.Dictionary do
  begin
    SetLength(LRequest.Headers, LCount + 1);
    LRequest.Headers[LCount] := MakeHeader(LPair.Key, LPair.Value);
    Inc(LCount);
  end;

  if not FController.IsAuthorized(LRequest) then
  begin
    DoLog('WARN', 'Rejected request due to missing or invalid API key for path ' +
      LRequest.Path);
    LResponse := JsonResponse(401,
      ErrorResponseJson('UNAUTHORIZED',
        'A valid X-API-Key header is required.'));
    ApplyTransportResponse(LResponse, ARes);
    Exit;
  end;
  Next;
end;

procedure TTaskHttpServer.MiddlewareBodyLimit(AReq: THorseRequest;
  ARes: THorseResponse; Next: TProc);
var
  LBodySize: Int64;
  LResponse: THttpResponse;
begin
  LBodySize := 0;
  if AReq.RawWebRequest <> nil then
    LBodySize := AReq.RawWebRequest.ContentLength;
  if LBodySize > API_MAX_REQUEST_BODY_BYTES then
  begin
    LResponse := JsonResponse(413,
      ErrorResponseJson('PAYLOAD_TOO_LARGE',
        'Request body exceeds the maximum allowed size.'));
    ApplyTransportResponse(LResponse, ARes);
    Exit;
  end;
  Next;
end;

procedure TTaskHttpServer.MiddlewareFrameworkErrors(AReq: THorseRequest;
  ARes: THorseResponse; Next: TProc);
var
  LStatus: Integer;
  LResponse: THttpResponse;
begin
  Next;
  LStatus := ARes.Status;
  if ResponseUsesApiJson(ARes) then
    Exit;
  if LStatus = 404 then
  begin
    LResponse := JsonResponse(404,
      ErrorResponseJson('NOT_FOUND', 'Resource not found.'));
    ApplyTransportResponse(LResponse, ARes);
  end
  else if LStatus = 405 then
  begin
    // Horse already added the Allow header for the matched path. Keep that
    // custom response header intact while replacing the placeholder body.
    LResponse := JsonResponse(405,
      ErrorResponseJson('METHOD_NOT_ALLOWED',
        'The HTTP method is not allowed for this resource.'));
    ApplyTransportResponse(LResponse, ARes);
  end;
end;

procedure TTaskHttpServer.Start;
var
  LLocalSelf: TTaskHttpServer;
  LWaitResult: TWaitResult;
begin
  if FListenThread <> nil then
    raise Exception.Create('HTTP server is already running.');

  ConfigureHorse;
  RegisterRoutes;

  // Horse's Console provider prints and waits for Enter on startup errors when
  // interactive; prevent a hidden/service process from blocking forever.
  SetEnvironmentVariable('HORSE_TEST_SILENCE', '1');

  FStartFailed := False;
  FStartError := '';
  FListenEvent.ResetEvent;
  LLocalSelf := Self;
  FListenThread := TThread.CreateAnonymousThread(
    procedure
    begin
      try
        THorseProvider.Listen(FPort, FHost,
          procedure
          begin
            FListenEvent.SetEvent;
          end,
          procedure
          begin
            // Stop logging is emitted by the composition root.
          end);
      except
        on E: Exception do
        begin
          LLocalSelf.FStartFailed := True;
          LLocalSelf.FStartError := E.ClassName + ': ' + E.Message;
          LLocalSelf.FListenEvent.SetEvent;
        end;
      end;
    end);
  FListenThread.FreeOnTerminate := False;
  FListenThread.Start;

  LWaitResult := FListenEvent.WaitFor(HORSE_START_TIMEOUT_MS);
  if LWaitResult <> wrSignaled then
  begin
    try
      THorseProvider.StopListen;
    except
    end;
    FListenThread.WaitFor;
    FreeAndNil(FListenThread);
    raise TStartupError.Create('Timed out starting the Horse HTTP server.');
  end;
  if FStartFailed then
  begin
    FListenThread.WaitFor;
    FreeAndNil(FListenThread);
    raise TStartupError.Create(FStartError);
  end;
end;

procedure TTaskHttpServer.Stop;
begin
  if FListenThread = nil then
    Exit;
  try
    THorseProvider.StopListen;
  except
    // Listener may already be stopped after a startup failure.
  end;
  FListenThread.WaitFor;
  FreeAndNil(FListenThread);
end;

end.
