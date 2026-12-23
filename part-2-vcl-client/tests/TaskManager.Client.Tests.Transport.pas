unit TaskManager.Client.Tests.Transport;

interface

uses
  System.SysUtils,
  System.Classes,
  DUnitX.TestFramework,
  TaskManager.Client.Config,
  TaskManager.Client.HttpTransport,
  TaskManager.Client.Ports,
  TaskManager.Client.Tests.Support,
  IdHTTPServer,
  IdCustomHTTPServer,
  IdContext;

type
  [TestFixture]
  TClientHttpTransportTests = class
  private
    FServer: TObject;
    FPort: Integer;
    FSettings: TClientSettings;
    FTransport: IHttpTransport;
    FNextStatus: Integer;
    FNextBody: string;
    FNextLocation: string;
    FNextSetCookie: string;
    FRequestCount: Integer;
    FLastCommand: string;
    FLastURI: string;
    FLastApiKey: string;
    FLastAccept: string;
    FLastAcceptEncoding: string;
    FLastUserAgent: string;
    FLastCookie: string;
    FLastContentType: string;
    FLastBody: string;
    procedure HandleRequest(AContext: TIdContext;
      ARequestInfo: TIdHTTPRequestInfo;
      AResponseInfo: TIdHTTPResponseInfo);
    procedure ConfigureResponse(const AStatus: Integer; const ABody: string;
      const ALocation: string = '');
    function NewSettings(const AApiKey: string;
      const AResponseTimeoutMs: Integer = 5000): TClientSettings;
  public
    [Setup]
    procedure SetUp;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure GetSendsAcceptAndApiKeyHeadersAndMapsStatusAndBody;
    [Test]
    procedure OmitsApiKeyHeaderWhenNotConfigured;
    [Test]
    procedure PostAndPatchSendUtf8JsonWithContentType;
    [Test]
    procedure DeleteReturns204WithEmptyBody;
    [Test]
    procedure Non2xxStatusAndBodyAreReturnedToApiLayer;
    [Test]
    procedure RedirectResponseIsNotFollowed;
    [Test]
    procedure AllowCookiesFalseDoesNotStoreOrReplayServerCookie;
    [Test]
    procedure MissingServiceRaisesSafeTransportException;
    [Test]
    procedure UnsupportedMethodRaisesApiException;
  end;

implementation

uses
  Winapi.Windows,
  Winapi.Winsock2;

function FindFreeLoopbackPort: Integer;
var
  LData: TWSAData;
  LSocket: TSocket;
  LAddress: TSockAddrIn;
  LLength: Integer;
begin
  Result := 0;
  if WSAStartup(MAKEWORD(2, 2), LData) <> 0 then
    Exit;
  try
    LSocket := socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
    if LSocket = INVALID_SOCKET then
      Exit;
    try
      FillChar(LAddress, SizeOf(LAddress), 0);
      LAddress.sin_family := AF_INET;
      LAddress.sin_addr.S_addr := inet_addr('127.0.0.1');
      LAddress.sin_port := 0;
      if bind(LSocket, PSockAddr(@LAddress)^, SizeOf(LAddress)) = 0 then
      begin
        LLength := SizeOf(LAddress);
        if getsockname(LSocket, PSockAddr(@LAddress)^, LLength) = 0 then
          Result := ntohs(LAddress.sin_port);
      end;
    finally
      closesocket(LSocket);
    end;
  finally
    WSACleanup;
  end;
end;

{ TClientHttpTransportTests }

procedure TClientHttpTransportTests.SetUp;
var
  LServer: TIdHTTPServer;
begin
  FillChar(FNextStatus, SizeOf(FNextStatus), 0);
  FSettings := Default(TClientSettings);
  FTransport := nil;
  FPort := FindFreeLoopbackPort;
  if FPort = 0 then
    raise Exception.Create('Could not allocate a free loopback port.');

  FServer := nil;
  FRequestCount := 0;
  FLastCommand := '';
  FLastURI := '';
  FLastApiKey := '';
  FLastAccept := '';
  FLastAcceptEncoding := '';
  FLastUserAgent := '';
  FLastCookie := '';
  FLastContentType := '';
  FLastBody := '';
  FNextStatus := 200;
  FNextBody := '{}';
  FNextLocation := '';
  FNextSetCookie := '';

  LServer := TIdHTTPServer.Create(nil);
  LServer.DefaultPort := FPort;
  LServer.OnCommandGet := HandleRequest;
  LServer.OnCommandOther := HandleRequest;
  LServer.Active := True;
  FServer := LServer;

  FSettings := NewSettings('test-api-key');
  FTransport := THttpTransport.Create(FSettings);
end;

procedure TClientHttpTransportTests.TearDown;
var
  LServer: TIdHTTPServer;
begin
  FTransport := nil;
  if FServer <> nil then
  begin
    LServer := TIdHTTPServer(FServer);
    LServer.Active := False;
    LServer.Free;
    FServer := nil;
  end;
end;

function TClientHttpTransportTests.NewSettings(const AApiKey: string;
  const AResponseTimeoutMs: Integer): TClientSettings;
begin
  Result := ParseClientSettings(
    'http://127.0.0.1:' + IntToStr(FPort) + '/api/v1',
    AApiKey, '2000', IntToStr(AResponseTimeoutMs));
end;

procedure TClientHttpTransportTests.ConfigureResponse(const AStatus: Integer;
  const ABody, ALocation: string);
begin
  FNextStatus := AStatus;
  FNextBody := ABody;
  FNextLocation := ALocation;
end;

procedure TClientHttpTransportTests.HandleRequest(AContext: TIdContext;
  ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo);
var
  LStream: TStringStream;
begin
  Inc(FRequestCount);
  FLastCommand := ARequestInfo.Command;
  FLastURI := ARequestInfo.URI;
  FLastApiKey := ARequestInfo.RawHeaders.Values['X-API-Key'];
  FLastAccept := ARequestInfo.RawHeaders.Values['Accept'];
  FLastAcceptEncoding := ARequestInfo.RawHeaders.Values['Accept-Encoding'];
  FLastUserAgent := ARequestInfo.RawHeaders.Values['User-Agent'];
  FLastCookie := ARequestInfo.RawHeaders.Values['Cookie'];
  FLastContentType := ARequestInfo.RawHeaders.Values['Content-Type'];
  FLastBody := '';
  if ARequestInfo.PostStream <> nil then
  begin
    ARequestInfo.PostStream.Position := 0;
    LStream := TStringStream.Create('', TEncoding.UTF8);
    try
      LStream.CopyFrom(ARequestInfo.PostStream, 0);
      FLastBody := LStream.DataString;
    finally
      LStream.Free;
    end;
  end;

  AResponseInfo.ResponseNo := FNextStatus;
  AResponseInfo.ContentType := 'application/json; charset=utf-8';
  if FNextLocation <> '' then
    AResponseInfo.RawHeaders.Values['Location'] := FNextLocation;
  if FNextSetCookie <> '' then
    AResponseInfo.RawHeaders.Values['Set-Cookie'] := FNextSetCookie;
  AResponseInfo.ContentText := FNextBody;
end;

procedure TClientHttpTransportTests.GetSendsAcceptAndApiKeyHeadersAndMapsStatusAndBody;
var
  LResponse: THttpTransportResponse;
begin
  ConfigureResponse(200, '{"ok":true,"title":"Ação"}');
  LResponse := FTransport.Send('GET', '/tasks', '');
  Assert.AreEqual(200, LResponse.StatusCode);
  Assert.AreEqual('{"ok":true,"title":"Ação"}', LResponse.Body);
  Assert.AreEqual('GET', FLastCommand);
  Assert.AreEqual('/api/v1/tasks', FLastURI);
  Assert.AreEqual('application/json', FLastAccept);
  Assert.AreEqual('', FLastAcceptEncoding,
    'invalid Accept-Encoding: utf-8 must not be sent');
  Assert.AreEqual('Mozilla/5.0 (Windows NT 10.0; Win64; x64) ' +
    'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/58.0.3029.96 Safari/537.36',
    FLastUserAgent, 'User-Agent value must not duplicate its header prefix');
  Assert.AreEqual('test-api-key', FLastApiKey);
  Assert.AreEqual('', FLastContentType);
  Assert.AreEqual('', FLastBody);
end;

procedure TClientHttpTransportTests.OmitsApiKeyHeaderWhenNotConfigured;
var
  LResponse: THttpTransportResponse;
begin
  ConfigureResponse(200, '[]');
  FTransport := THttpTransport.Create(NewSettings(''));
  LResponse := FTransport.Send('GET', '/tasks', '');
  Assert.AreEqual(200, LResponse.StatusCode);
  Assert.AreEqual('', FLastApiKey);
  Assert.AreEqual('/api/v1/tasks', FLastURI);
end;

procedure TClientHttpTransportTests.PostAndPatchSendUtf8JsonWithContentType;
var
  LResponse: THttpTransportResponse;
  LBody: string;
begin
  LBody := '{"title":"Ação prioritária","priority":3}';
  ConfigureResponse(201, '{"id":1,"title":"Ação prioritária","priority":3,"status":"PENDING","completedAt":null}');
  LResponse := FTransport.Send('POST', '/tasks', LBody);
  Assert.AreEqual(201, LResponse.StatusCode);
  Assert.AreEqual('POST', FLastCommand);
  Assert.AreEqual('/api/v1/tasks', FLastURI);
  Assert.AreEqual('application/json', FLastAccept);
  Assert.AreEqual('test-api-key', FLastApiKey);
  Assert.AreEqual('application/json; charset=utf-8', FLastContentType);
  Assert.AreEqual(LBody, FLastBody);

  LBody := '{"status":"COMPLETED"}';
  ConfigureResponse(200, '{"id":1,"title":"Ação prioritária","priority":3,"status":"COMPLETED","completedAt":"2026-12-23T12:00:00Z"}');
  LResponse := FTransport.Send('PATCH', '/tasks/1/status', LBody);
  Assert.AreEqual(200, LResponse.StatusCode);
  Assert.AreEqual('PATCH', FLastCommand);
  Assert.AreEqual('/api/v1/tasks/1/status', FLastURI);
  Assert.AreEqual('application/json; charset=utf-8', FLastContentType);
  Assert.AreEqual(LBody, FLastBody);
end;

procedure TClientHttpTransportTests.DeleteReturns204WithEmptyBody;
var
  LResponse: THttpTransportResponse;
begin
  ConfigureResponse(204, '');
  LResponse := FTransport.Send('DELETE', '/tasks/42', '');
  Assert.AreEqual(204, LResponse.StatusCode);
  Assert.AreEqual('', LResponse.Body);
  Assert.AreEqual('DELETE', FLastCommand);
  Assert.AreEqual('/api/v1/tasks/42', FLastURI);
  Assert.AreEqual('application/json', FLastAccept);
  Assert.AreEqual('test-api-key', FLastApiKey);
  Assert.AreEqual('', FLastContentType);
  Assert.AreEqual('', FLastBody);
end;

procedure TClientHttpTransportTests.Non2xxStatusAndBodyAreReturnedToApiLayer;
var
  LResponse: THttpTransportResponse;
begin
  ConfigureResponse(401, '{"error":{"code":"UNAUTHORIZED","message":"denied"}}');
  LResponse := FTransport.Send('GET', '/tasks', '');
  Assert.AreEqual(401, LResponse.StatusCode);
  Assert.AreEqual('{"error":{"code":"UNAUTHORIZED","message":"denied"}}',
    LResponse.Body);
  Assert.AreEqual(1, FRequestCount);
end;

procedure TClientHttpTransportTests.RedirectResponseIsNotFollowed;
var
  LResponse: THttpTransportResponse;
begin
  ConfigureResponse(302, '', 'http://127.0.0.1:' + IntToStr(FPort) + '/redirected');
  LResponse := FTransport.Send('GET', '/redirect', '');
  Assert.AreEqual(302, LResponse.StatusCode);
  Assert.AreEqual(1, FRequestCount, 'redirect must not be followed');
  Assert.AreEqual('/api/v1/redirect', FLastURI);
end;

procedure TClientHttpTransportTests.AllowCookiesFalseDoesNotStoreOrReplayServerCookie;
var
  LResponse: THttpTransportResponse;
begin
  FNextSetCookie := 'session=transport-secret; Path=/; HttpOnly';
  ConfigureResponse(200, '{"ok":true}');
  LResponse := FTransport.Send('GET', '/tasks', '');
  Assert.AreEqual(200, LResponse.StatusCode);
  Assert.AreEqual('', FLastCookie, 'first request must not carry a cookie');

  FNextSetCookie := '';
  ConfigureResponse(200, '{"ok":true}');
  LResponse := FTransport.Send('GET', '/tasks', '');
  Assert.AreEqual(200, LResponse.StatusCode);
  Assert.AreEqual('', FLastCookie,
    'Set-Cookie from the first response must not be stored or replayed');
  Assert.AreEqual(2, FRequestCount);
end;

procedure TClientHttpTransportTests.MissingServiceRaisesSafeTransportException;
var
  LClosedPort: Integer;
  LCapture: TErrorCapture;
  LSettings: TClientSettings;
  LTransport: IHttpTransport;
begin
  LClosedPort := FindFreeLoopbackPort;
  Assert.IsTrue(LClosedPort > 0);
  LSettings := ParseClientSettings(
    'http://127.0.0.1:' + IntToStr(LClosedPort) + '/api/v1',
    'super-secret-api-key', '1000', '1000');
  LTransport := THttpTransport.Create(LSettings);
  LCapture := CaptureError(
    procedure
    begin
      LTransport.Send('GET', '/tasks', '');
    end);
  Assert.IsTrue(LCapture.Raised, 'transport failure must be raised');
  Assert.AreEqual('ETaskApiTransportException', LCapture.ClassName);
  Assert.IsTrue(Pos('Serviço indisponível', LCapture.MessageText) > 0,
    'transport error must have a safe friendly message');
  Assert.AreEqual(0, Pos('super-secret-api-key', LCapture.MessageText),
    'API key must never appear in an error message');
end;

procedure TClientHttpTransportTests.UnsupportedMethodRaisesApiException;
var
  LCapture: TErrorCapture;
begin
  LCapture := CaptureError(
    procedure
    begin
      FTransport.Send('PUT', '/tasks', '');
    end);
  Assert.IsTrue(LCapture.Raised, 'unsupported method must raise');
  Assert.AreEqual('ETaskApiException', LCapture.ClassName);
  Assert.AreEqual('UNSUPPORTED_HTTP_METHOD', LCapture.ErrorCode);
  Assert.AreEqual(0, FRequestCount,
    'unsupported method must not reach the server');
end;

initialization
  TDUnitX.RegisterTestFixture(TClientHttpTransportTests);

end.
