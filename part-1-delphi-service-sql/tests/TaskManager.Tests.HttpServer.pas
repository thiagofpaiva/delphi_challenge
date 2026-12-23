/// <summary>
///   Focused adapter/middleware tests for the Horse-based HTTP host. These
///   exercise the real Horse router/Indy provider on a loopback ephemeral port
///   with the in-memory repository, so no SQL Server is required.
/// </summary>
unit TaskManager.Tests.HttpServer;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  TaskManager.Tests.Support;

type
  [TestFixture]
  THorseHttpServerTests = class
  public
    [Test]
    procedure HorseAdapterMapsRoutesMiddlewareAndHeaders;
  end;

implementation

uses
  System.Classes,
  System.StrUtils,
  System.Net.HttpClient,
  System.Net.URLClient,
  Winapi.Winsock2,
  TaskManager.Domain.Task,
  TaskManager.Application.Ports,
  TaskManager.Application.TaskService,
  TaskManager.Api.Types,
  TaskManager.Api.Controller,
  TaskManager.Infrastructure.HttpServer;

function GetFreeLoopbackPort: Integer;
var
  LSocket: TSocket;
  LAddress: sockaddr_in;
  LLength: Integer;
  LWsaData: TWSAData;
begin
  Result := 0;
  if WSAStartup($0202, LWsaData) <> 0 then
    raise Exception.Create('WSAStartup failed');
  try
    LSocket := socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
    if LSocket = INVALID_SOCKET then
      raise Exception.Create('socket() failed');
    try
      FillChar(LAddress, SizeOf(LAddress), 0);
      LAddress.sin_family := AF_INET;
      LAddress.sin_addr.S_addr := inet_addr('127.0.0.1');
      LAddress.sin_port := 0;
      if bind(LSocket, TSockAddr(LAddress), SizeOf(LAddress)) <> 0 then
        raise Exception.Create('bind() failed');
      LLength := SizeOf(LAddress);
      if getsockname(LSocket, TSockAddr(LAddress), LLength) <> 0 then
        raise Exception.Create('getsockname() failed');
      Result := ntohs(LAddress.sin_port);
    finally
      closesocket(LSocket);
    end;
  finally
    WSACleanup;
  end;
end;

function SendRequest(const ABaseUrl, AMethod, APath: string;
  const ABody: string = '';
  const AContentType: string = 'application/json';
  const AApiKey: string = ''): IHTTPResponse;
var
  LClient: THTTPClient;
  LHeaders: TNetHeaders;
  LSource: TMemoryStream;
  LBytes: TBytes;
  LUrl: string;
  LCount: Integer;

  procedure AddHeader(const AName, AValue: string);
  begin
    SetLength(LHeaders, LCount + 1);
    LHeaders[LCount].Name := AName;
    LHeaders[LCount].Value := AValue;
    Inc(LCount);
  end;

begin
  LHeaders := nil;
  LCount := 0;
  AddHeader('Accept', 'application/json');
  if AContentType <> '' then
    AddHeader('Content-Type', AContentType);
  if AApiKey <> '' then
    AddHeader('X-API-Key', AApiKey);

  LUrl := ABaseUrl + APath;
  LClient := THTTPClient.Create;
  LSource := nil;
  try
    LClient.ConnectionTimeout := 3000;
    LClient.ResponseTimeout := 10000;
    LClient.HandleRedirects := False;
    if (AMethod = 'GET') or (AMethod = 'DELETE') then
    begin
      if AMethod = 'GET' then
        Result := LClient.Get(LUrl, nil, LHeaders)
      else
        Result := LClient.Delete(LUrl, nil, LHeaders);
    end
    else
    begin
      LSource := TMemoryStream.Create;
      if ABody <> '' then
      begin
        LBytes := TEncoding.UTF8.GetBytes(ABody);
        if Length(LBytes) > 0 then
          LSource.WriteBuffer(LBytes[0], Length(LBytes));
        LSource.Position := 0;
      end;
      if AMethod = 'POST' then
        Result := LClient.Post(LUrl, LSource, nil, LHeaders)
      else if AMethod = 'PATCH' then
        Result := LClient.Patch(LUrl, LSource, nil, LHeaders)
      else if AMethod = 'PUT' then
        Result := LClient.Put(LUrl, LSource, nil, LHeaders)
      else
        raise Exception.Create('Unsupported test method: ' + AMethod);
    end;
  finally
    LSource.Free;
    LClient.Free;
  end;
end;

procedure AssertJsonError(const AResponse: IHTTPResponse;
  const AExpectedStatus: Integer; const AExpectedCode: string);
var
  LBody: string;
begin
  Assert.AreEqual(AExpectedStatus, AResponse.StatusCode);
  Assert.IsTrue(StartsText('application/json', AResponse.HeaderValue['Content-Type']));
  Assert.AreEqual('no-store', AResponse.HeaderValue['Cache-Control']);
  Assert.AreEqual('nosniff', AResponse.HeaderValue['X-Content-Type-Options']);
  Assert.AreEqual('close', LowerCase(AResponse.HeaderValue['Connection']));
  LBody := AResponse.ContentAsString(TEncoding.UTF8);
  Assert.Contains(LBody, '"error"');
  Assert.Contains(LBody, '"' + AExpectedCode + '"');
end;

procedure THorseHttpServerTests.HorseAdapterMapsRoutesMiddlewareAndHeaders;
const
  TEST_KEY = 'unit-test-secret';
var
  LRepository: TInMemoryTaskRepository;
  LService: ITaskService;
  LController: TTaskApiController;
  LServer: TTaskHttpServer;
  LPort: Integer;
  LBaseUrl: string;
  LResponse: IHTTPResponse;
  LBody: string;
  LTaskId: Integer;
begin
  LRepository := TInMemoryTaskRepository.Create;
  LService := TTaskService.Create(LRepository);
  LController := TTaskApiController.Create(LService, TEST_KEY);
  LPort := GetFreeLoopbackPort;
  LBaseUrl := 'http://127.0.0.1:' + IntToStr(LPort);
  LServer := TTaskHttpServer.Create(LController, '127.0.0.1', LPort, 5, 5, 16);
  try
    LServer.Start;
    try
      // Auth middleware: rejects before controller and never echoes the key.
      LResponse := SendRequest(LBaseUrl, 'GET', '/api/v1/tasks');
      AssertJsonError(LResponse, 401, 'UNAUTHORIZED');
      Assert.IsFalse(Pos(TEST_KEY, LResponse.ContentAsString(TEncoding.UTF8)) > 0);

      LResponse := SendRequest(LBaseUrl, 'GET', '/api/v1/tasks', '',
        'application/json', 'wrong-key');
      AssertJsonError(LResponse, 401, 'UNAUTHORIZED');

      LResponse := SendRequest(LBaseUrl, 'GET', '/api/v1/tasks', '',
        'application/json', TEST_KEY);
      Assert.AreEqual(200, LResponse.StatusCode);
      Assert.IsTrue(StartsText('application/json', LResponse.HeaderValue['Content-Type']));
      Assert.AreEqual('no-store', LResponse.HeaderValue['Cache-Control']);
      Assert.AreEqual('nosniff', LResponse.HeaderValue['X-Content-Type-Options']);
      Assert.AreEqual('close', LowerCase(LResponse.HeaderValue['Connection']));
      Assert.AreEqual('[]', LResponse.ContentAsString(TEncoding.UTF8));

      // Trailing slash stays accepted by the router/controller normalization.
      LResponse := SendRequest(LBaseUrl, 'GET', '/api/v1/tasks/', '',
        'application/json', TEST_KEY);
      Assert.AreEqual(200, LResponse.StatusCode);

      // POST route, JSON contract and Location header.
      LResponse := SendRequest(LBaseUrl, 'POST', '/api/v1/tasks',
        '{"title":"  From Horse  ","priority":3}',
        'application/json', TEST_KEY);
      Assert.AreEqual(201, LResponse.StatusCode);
      LBody := LResponse.ContentAsString(TEncoding.UTF8);
      Assert.Contains(LBody, '"title":"From Horse"');
      Assert.AreEqual('/api/v1/tasks/1',
        LResponse.HeaderValue['Location']);
      LTaskId := LRepository.ListTasks[0].Id;

      // Body limit middleware returns 413 before controller JSON parsing.
      LResponse := SendRequest(LBaseUrl, 'POST', '/api/v1/tasks',
        StringOfChar('x', API_MAX_REQUEST_BODY_BYTES + 1),
        'application/json', TEST_KEY);
      AssertJsonError(LResponse, 413, 'PAYLOAD_TOO_LARGE');

      // Controller media-type validation still applies after middleware.
      LResponse := SendRequest(LBaseUrl, 'POST', '/api/v1/tasks', '{}',
        'text/plain', TEST_KEY);
      AssertJsonError(LResponse, 415, 'UNSUPPORTED_MEDIA_TYPE');

      // Unknown route and method mismatch produce standard JSON errors from
      // Horse wildcard routing/controller (or framework fallback normalization).
      LResponse := SendRequest(LBaseUrl, 'GET', '/api/v1/missing', '',
        'application/json', TEST_KEY);
      AssertJsonError(LResponse, 404, 'NOT_FOUND');

      LResponse := SendRequest(LBaseUrl, 'PUT', '/api/v1/tasks', '{}',
        'application/json', TEST_KEY);
      AssertJsonError(LResponse, 405, 'METHOD_NOT_ALLOWED');
      Assert.AreEqual('GET, POST', LResponse.HeaderValue['Allow']);

      LResponse := SendRequest(LBaseUrl, 'GET', '/api/v1/tasks/abc', '',
        'application/json', TEST_KEY);
      AssertJsonError(LResponse, 400, 'VALIDATION_ERROR');
      Assert.Contains(LResponse.ContentAsString(TEncoding.UTF8), '"id"');

      LResponse := SendRequest(LBaseUrl, 'GET',
        '/api/v1/tasks%3Fignored=1', '', 'application/json', TEST_KEY);
      AssertJsonError(LResponse, 404, 'NOT_FOUND');

      // PATCH and DELETE real routes.
      LResponse := SendRequest(LBaseUrl, 'PATCH',
        '/api/v1/tasks/' + IntToStr(LTaskId) + '/status',
        '{"status":"COMPLETED"}', 'application/json', TEST_KEY);
      Assert.AreEqual(200, LResponse.StatusCode);
      Assert.Contains(LResponse.ContentAsString(TEncoding.UTF8),
        '"status":"COMPLETED"');

      LResponse := SendRequest(LBaseUrl, 'DELETE',
        '/api/v1/tasks/' + IntToStr(LTaskId), '',
        'application/json', TEST_KEY);
      Assert.AreEqual(204, LResponse.StatusCode);
      Assert.AreEqual('', LResponse.ContentAsString(TEncoding.UTF8));

      // Storage and unexpected failures map to safe JSON error envelopes.
      LRepository.FailOnList := True;
      LResponse := SendRequest(LBaseUrl, 'GET', '/api/v1/tasks', '',
        'application/json', TEST_KEY);
      AssertJsonError(LResponse, 503, 'DATABASE_UNAVAILABLE');
      LRepository.FailOnList := False;

      LRepository.RaiseUnexpectedOnList := True;
      LResponse := SendRequest(LBaseUrl, 'GET', '/api/v1/tasks', '',
        'application/json', TEST_KEY);
      AssertJsonError(LResponse, 500, 'INTERNAL_ERROR');
      Assert.IsFalse(Pos('Simulated unexpected failure',
        LResponse.ContentAsString(TEncoding.UTF8)) > 0);
      LRepository.RaiseUnexpectedOnList := False;

      // Statistics route remains available through Horse.
      LRepository.Seed('Stats row', 4);
      LResponse := SendRequest(LBaseUrl, 'GET', '/api/v1/statistics', '',
        'application/json', TEST_KEY);
      Assert.AreEqual(200, LResponse.StatusCode);
      Assert.IsTrue(ContainsText(
        LResponse.ContentAsString(TEncoding.UTF8), '"totalTasks":1'));
    finally
      LServer.Stop;
    end;
  finally
    LServer.Free;
    LController.Free;
    LService := nil;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(THorseHttpServerTests);

end.
