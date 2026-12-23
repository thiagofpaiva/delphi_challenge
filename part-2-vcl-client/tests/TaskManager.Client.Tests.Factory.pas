unit TaskManager.Client.Tests.Factory;

interface

uses
  System.SysUtils,
  System.Classes,
  DUnitX.TestFramework,
  IdHTTPServer,
  IdCustomHTTPServer,
  IdContext,
  TaskManager.Client.Config,
  TaskManager.Client.Types,
  TaskManager.Client.HttpTransport,
  TaskManager.Client.Ports,
  TaskManager.Client.ApiFactory,
  TaskManager.Client.TaskApiClient,
  TaskManager.Client.TaskListPresenter,
  TaskManager.Client.Tests.Support;

type
  TTestTaskApiFactory = class(TTaskApiFactory)
  private
    FFakeTransport: TFakeHttpTransport;
    FTransportCalls: Integer;
    FCapturedSettings: TClientSettings;
  protected
    function NewTransport(const ASettings: TClientSettings): IHttpTransport; override;
  public
    constructor Create;
    destructor Destroy; override;
    property TransportCalls: Integer read FTransportCalls;
    property CapturedSettings: TClientSettings read FCapturedSettings;
    property FakeTransport: TFakeHttpTransport read FFakeTransport;
  end;

  TNilTransportFactory = class(TTaskApiFactory)
  protected
    function NewTransport(const ASettings: TClientSettings): IHttpTransport; override;
  end;

  TNilTaskApiFactory = class(TTaskApiFactory)
  protected
    function NewTaskApi(const ATransport: IHttpTransport): ITaskApi; override;
  end;

  TValidProductTaskApiFactory = class(TTaskApiFactory)
  private
    FApi: TFakeTaskApi;
  protected
    function NewTaskApi(const ATransport: IHttpTransport): ITaskApi; override;
  public
    constructor Create(const AApi: TFakeTaskApi);
  end;

  TFakeTaskApiFactory = class(TTestInterfacedObject, ITaskApiFactory)
  private
    FApi: TFakeTaskApi;
  public
    constructor Create(const AApi: TFakeTaskApi);
    function CreateTransport(const ASettings: TClientSettings): IHttpTransport;
    function CreateTaskApi(const ATransport: IHttpTransport): ITaskApi;
    function CreateTaskApiFromSettings(
      const ASettings: TClientSettings): ITaskApi;
  end;

  [TestFixture]
  TTaskApiFactoryTests = class
  private
    FServer: TIdHTTPServer;
    FPort: Integer;
    FRequestCount: Integer;
    FLastCommand: string;
    FLastURI: string;
    FLastApiKey: string;
    FLastAccept: string;
    FResponseBody: string;
    procedure HandleRequest(AContext: TIdContext;
      ARequestInfo: TIdHTTPRequestInfo;
      AResponseInfo: TIdHTTPResponseInfo);
    function SettingsWithKey(const AApiKey: string): TClientSettings;
  public
    [Setup]
    procedure SetUp;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure CreateTransportCreatesRealTransportFromSettings;
    [Test]
    procedure CreateTransportRejectsNilProductFromFactoryMethodOverride;
    [Test]
    procedure CreateTaskApiFromSettingsPropagatesConfigurationToRealRequest;
    [Test]
    procedure CreateTaskApiRejectsNilTransport;
    [Test]
    procedure CreateTaskApiRejectsNilProductFromFactoryMethodOverride;
    [Test]
    procedure CreateTaskApiUsesValidProductFromFactoryMethodOverride;
    [Test]
    procedure CreateTaskApiFromSettingsRejectsEmptyBaseUrl;
    [Test]
    procedure CreateTaskApiFromSettingsRejectsInvalidTimeouts;
    [Test]
    procedure SubclassFactoryMethodOverrideIsUsedByPublicFactory;
    [Test]
    procedure FakeFactorySubstitutesRealFactoryInPresenterComposition;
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

{ TTestTaskApiFactory }

constructor TTestTaskApiFactory.Create;
begin
  inherited Create;
  FFakeTransport := TFakeHttpTransport.Create;
  FTransportCalls := 0;
  FCapturedSettings := Default(TClientSettings);
end;

destructor TTestTaskApiFactory.Destroy;
begin
  FFakeTransport.Free;
  inherited Destroy;
end;

function TTestTaskApiFactory.NewTransport(
  const ASettings: TClientSettings): IHttpTransport;
begin
  Inc(FTransportCalls);
  FCapturedSettings := ASettings;
  Result := FFakeTransport;
end;

{ TNilTransportFactory }

function TNilTransportFactory.NewTransport(
  const ASettings: TClientSettings): IHttpTransport;
begin
  Result := nil;
end;

{ TNilTaskApiFactory }

function TNilTaskApiFactory.NewTaskApi(
  const ATransport: IHttpTransport): ITaskApi;
begin
  Result := nil;
end;

{ TValidProductTaskApiFactory }

constructor TValidProductTaskApiFactory.Create(const AApi: TFakeTaskApi);
begin
  inherited Create;
  FApi := AApi;
end;

function TValidProductTaskApiFactory.NewTaskApi(
  const ATransport: IHttpTransport): ITaskApi;
begin
  Result := FApi;
end;

{ TFakeTaskApiFactory }

constructor TFakeTaskApiFactory.Create(const AApi: TFakeTaskApi);
begin
  inherited Create;
  FApi := AApi;
end;

function TFakeTaskApiFactory.CreateTransport(
  const ASettings: TClientSettings): IHttpTransport;
begin
  Result := nil;
end;

function TFakeTaskApiFactory.CreateTaskApi(
  const ATransport: IHttpTransport): ITaskApi;
begin
  Result := FApi;
end;

function TFakeTaskApiFactory.CreateTaskApiFromSettings(
  const ASettings: TClientSettings): ITaskApi;
begin
  Result := FApi;
end;

{ TTaskApiFactoryTests }

procedure TTaskApiFactoryTests.SetUp;
begin
  FPort := FindFreeLoopbackPort;
  if FPort = 0 then
    raise Exception.Create('Could not allocate a free loopback port.');
  FRequestCount := 0;
  FLastCommand := '';
  FLastURI := '';
  FLastApiKey := '';
  FLastAccept := '';
  FResponseBody := '[]';
  FServer := TIdHTTPServer.Create(nil);
  FServer.DefaultPort := FPort;
  FServer.OnCommandGet := HandleRequest;
  FServer.OnCommandOther := HandleRequest;
  FServer.Active := True;
end;

procedure TTaskApiFactoryTests.TearDown;
begin
  if FServer <> nil then
  begin
    FServer.Active := False;
    FreeAndNil(FServer);
  end;
end;

function TTaskApiFactoryTests.SettingsWithKey(
  const AApiKey: string): TClientSettings;
begin
  Result := ParseClientSettings(
    'http://127.0.0.1:' + IntToStr(FPort) + '/api/v1',
    AApiKey, '2000', '5000');
end;

procedure TTaskApiFactoryTests.HandleRequest(AContext: TIdContext;
  ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo);
begin
  Inc(FRequestCount);
  FLastCommand := ARequestInfo.Command;
  FLastURI := ARequestInfo.URI;
  FLastApiKey := ARequestInfo.RawHeaders.Values['X-API-Key'];
  FLastAccept := ARequestInfo.RawHeaders.Values['Accept'];
  AResponseInfo.ResponseNo := 200;
  AResponseInfo.ContentType := 'application/json; charset=utf-8';
  AResponseInfo.ContentText := FResponseBody;
end;

procedure TTaskApiFactoryTests.CreateTransportCreatesRealTransportFromSettings;
var
  LFactory: TTaskApiFactory;
  LTransport: IHttpTransport;
begin
  LFactory := TTaskApiFactory.Create;
  try
    LTransport := LFactory.CreateTransport(SettingsWithKey('factory-key'));
    Assert.IsNotNull(LTransport, 'factory must create a transport');
    Assert.IsTrue(LTransport is THttpTransport,
      'production factory must create the real RESTRequest4Delphi transport');
  finally
    LFactory.Free;
  end;
end;

procedure TTaskApiFactoryTests.CreateTransportRejectsNilProductFromFactoryMethodOverride;
var
  LFactory: TNilTransportFactory;
  LCapture: TErrorCapture;
begin
  LFactory := TNilTransportFactory.Create;
  try
    LCapture := CaptureError(
      procedure
      begin
        LFactory.CreateTransport(SettingsWithKey('key'));
      end);
    Assert.IsTrue(LCapture.Raised,
      'nil product from NewTransport override must be rejected');
    Assert.AreEqual('EClientConfigurationException', LCapture.ClassName);
    Assert.IsTrue(Pos('transporte HTTP', LCapture.MessageText) > 0,
      'composition error must identify the missing transport product');
    Assert.AreEqual(0, FRequestCount);
  finally
    LFactory.Free;
  end;
end;

procedure TTaskApiFactoryTests.CreateTaskApiFromSettingsPropagatesConfigurationToRealRequest;
var
  LFactory: TTaskApiFactory;
  LApi: ITaskApi;
  LTasks: TTaskItems;
begin
  FResponseBody := '[]';
  LFactory := TTaskApiFactory.Create;
  try
    LApi := LFactory.CreateTaskApiFromSettings(
      SettingsWithKey('factory-api-key'));
    Assert.IsNotNull(LApi, 'factory must create a task API');
    Assert.IsTrue(LApi is TTaskApiClient,
      'production factory must create TTaskApiClient');
    LTasks := LApi.ListTasks;
    Assert.AreEqual(0, Length(LTasks));
    Assert.AreEqual(1, FRequestCount);
    Assert.AreEqual('GET', FLastCommand);
    Assert.AreEqual('/api/v1/tasks', FLastURI);
    Assert.AreEqual('application/json', FLastAccept);
    Assert.AreEqual('factory-api-key', FLastApiKey,
      'settings API key must propagate to the real transport');
  finally
    LFactory.Free;
  end;
end;

procedure TTaskApiFactoryTests.CreateTaskApiRejectsNilTransport;
var
  LFactory: TTaskApiFactory;
  LCapture: TErrorCapture;
begin
  LFactory := TTaskApiFactory.Create;
  try
    LCapture := CaptureError(
      procedure
      begin
        LFactory.CreateTaskApi(nil);
      end);
    Assert.IsTrue(LCapture.Raised, 'nil transport must be rejected');
    Assert.AreEqual('EArgumentNilException', LCapture.ClassName);
  finally
    LFactory.Free;
  end;
end;

procedure TTaskApiFactoryTests.CreateTaskApiRejectsNilProductFromFactoryMethodOverride;
var
  LFactory: TNilTaskApiFactory;
  LTransport: IHttpTransport;
  LCapture: TErrorCapture;
begin
  LFactory := TNilTaskApiFactory.Create;
  try
    LTransport := LFactory.CreateTransport(SettingsWithKey('key'));
    LCapture := CaptureError(
      procedure
      begin
        LFactory.CreateTaskApi(LTransport);
      end);
    Assert.IsTrue(LCapture.Raised,
      'nil product from NewTaskApi override must be rejected');
    Assert.AreEqual('EClientConfigurationException', LCapture.ClassName);
    Assert.IsTrue(Pos('API de tarefas', LCapture.MessageText) > 0,
      'composition error must identify the missing task API product');
    Assert.AreEqual(0, FRequestCount);
  finally
    LFactory.Free;
  end;
end;

procedure TTaskApiFactoryTests.CreateTaskApiUsesValidProductFromFactoryMethodOverride;
var
  LFactory: TValidProductTaskApiFactory;
  FApi: TFakeTaskApi;
  LTransport: IHttpTransport;
  LApi: ITaskApi;
begin
  FApi := TFakeTaskApi.Create;
  LFactory := TValidProductTaskApiFactory.Create(FApi);
  try
    SetLength(FApi.ListResult, 1);
    FApi.ListResult[0] := MakeTask(11, 'Fake Override', 2);
    LTransport := LFactory.CreateTransport(SettingsWithKey('key'));
    LApi := LFactory.CreateTaskApi(LTransport);
    Assert.IsNotNull(LApi);
    Assert.AreEqual(1, Length(LApi.ListTasks));
    Assert.AreEqual(1, FApi.ListCallCount,
      'valid product from NewTaskApi override must be returned');
  finally
    LApi := nil;
    LTransport := nil;
    LFactory.Free;
    FApi.Free;
  end;
end;

procedure TTaskApiFactoryTests.CreateTaskApiFromSettingsRejectsEmptyBaseUrl;
var
  LFactory: TTaskApiFactory;
  LSettings: TClientSettings;
  LCapture: TErrorCapture;
begin
  LFactory := TTaskApiFactory.Create;
  try
    LSettings := SettingsWithKey('key');
    LSettings.BaseUrl := '';
    LCapture := CaptureError(
      procedure
      begin
        LFactory.CreateTaskApiFromSettings(LSettings);
      end);
    Assert.IsTrue(LCapture.Raised, 'empty base URL must be rejected');
    Assert.AreEqual('EClientConfigurationException', LCapture.ClassName);
    Assert.AreEqual(0, FRequestCount,
      'invalid settings must fail before any network request');
  finally
    LFactory.Free;
  end;
end;

procedure TTaskApiFactoryTests.CreateTaskApiFromSettingsRejectsInvalidTimeouts;
var
  LFactory: TTaskApiFactory;
  LSettings: TClientSettings;
  LCapture: TErrorCapture;
begin
  LFactory := TTaskApiFactory.Create;
  try
    LSettings := SettingsWithKey('key');
    LSettings.ConnectTimeoutMs := 0;
    LCapture := CaptureError(
      procedure
      begin
        LFactory.CreateTaskApiFromSettings(LSettings);
      end);
    Assert.IsTrue(LCapture.Raised, 'zero connect timeout must be rejected');
    Assert.AreEqual('EClientConfigurationException', LCapture.ClassName);

    LSettings := SettingsWithKey('key');
    LSettings.ResponseTimeoutMs := 0;
    LCapture := CaptureError(
      procedure
      begin
        LFactory.CreateTaskApiFromSettings(LSettings);
      end);
    Assert.IsTrue(LCapture.Raised, 'zero response timeout must be rejected');
    Assert.AreEqual('EClientConfigurationException', LCapture.ClassName);
    Assert.AreEqual(0, FRequestCount,
      'invalid settings must fail before any network request');
  finally
    LFactory.Free;
  end;
end;

procedure TTaskApiFactoryTests.SubclassFactoryMethodOverrideIsUsedByPublicFactory;
var
  LFactory: TTestTaskApiFactory;
  LSettings: TClientSettings;
  LApi: ITaskApi;
begin
  LFactory := TTestTaskApiFactory.Create;
  try
    LSettings := ParseClientSettings(
      'http://127.0.0.1:8080/api/v1', 'custom-key', '2222', '4444');
    LApi := LFactory.CreateTaskApiFromSettings(LSettings);
    Assert.IsNotNull(LApi);
    Assert.AreEqual(1, LFactory.TransportCalls,
      'overridden Factory Method NewTransport must be called');
    Assert.AreEqual('http://127.0.0.1:8080/api/v1',
      LFactory.CapturedSettings.BaseUrl);
    Assert.AreEqual('custom-key', LFactory.CapturedSettings.ApiKey);
    Assert.AreEqual(2222, LFactory.CapturedSettings.ConnectTimeoutMs);
    Assert.AreEqual(4444, LFactory.CapturedSettings.ResponseTimeoutMs);

    LFactory.FakeTransport.StatusCode := 200;
    LFactory.FakeTransport.ResponseBody := '[]';
    Assert.AreEqual(0, Length(LApi.ListTasks));
    Assert.AreEqual(1, LFactory.FakeTransport.CallCount,
      'real TTaskApiClient must use the transport supplied by the override');
  finally
    LApi := nil;
    LFactory.Free;
  end;
end;

procedure TTaskApiFactoryTests.FakeFactorySubstitutesRealFactoryInPresenterComposition;
var
  LFactoryObj: TFakeTaskApiFactory;
  LFactory: ITaskApiFactory;
  LApi: ITaskApi;
  FApi: TFakeTaskApi;
  LExecutor: TFakeAsyncExecutor;
  LView: TFakeTaskListView;
  LPresenter: TTaskListPresenter;
begin
  FApi := TFakeTaskApi.Create;
  LExecutor := TFakeAsyncExecutor.Create;
  LView := TFakeTaskListView.Create;
  LFactoryObj := TFakeTaskApiFactory.Create(FApi);
  try
    LFactory := LFactoryObj;
    SetLength(FApi.ListResult, 1);
    FApi.ListResult[0] := MakeTask(9, 'Via Factory', 4);
    LApi := LFactory.CreateTaskApiFromSettings(Default(TClientSettings));
    LPresenter := TTaskListPresenter.Create(LView, LApi, LExecutor);
    try
      LPresenter.Activate;
      Assert.AreEqual(1, LExecutor.PendingCount);
      LExecutor.ExecuteNext;
      Assert.AreEqual(1, FApi.ListCallCount);
      Assert.AreEqual(1, LView.ShowTasksCount);
      Assert.AreEqual('Via Factory', LView.LastTasks[0].Title);
    finally
      LPresenter.Free;
    end;
  finally
    LApi := nil;
    LFactory := nil;
    LFactoryObj.Free;
    LExecutor.Free;
    LView.Free;
    FApi.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTaskApiFactoryTests);

end.
