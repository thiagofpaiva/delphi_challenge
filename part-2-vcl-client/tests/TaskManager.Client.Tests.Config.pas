unit TaskManager.Client.Tests.Config;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  TaskManager.Client.Config;

type
  [TestFixture]
  TClientConfigTests = class
  private
    procedure ExpectConfigError(const ABaseUrl, AApiKey, AConnectTimeout,
      AResponseTimeout: string);
    procedure ExpectConfigErrorBaseUrl(const ABaseUrl: string);
    procedure SetEnv(const AName, AValue: string);
  public
    [Test]
    procedure DefaultsAreApplied;
    [Test]
    procedure CustomValuesAreAccepted;
    [Test]
    procedure TrailingSlashesAreNormalized;
    [Test]
    procedure ProxySubpathEndingInApiV1IsAccepted;
    [Test]
    procedure LoopbackHttpHostsAreAccepted;
    [Test]
    procedure RemoteHttpIsRejected;
    [Test]
    procedure RemoteHttpsIsAccepted;
    [Test]
    procedure InvalidUrlsAreRejected;
    [Test]
    procedure InvalidTimeoutsAreRejected;
    [Test]
    procedure ApiKeyWithControlCharactersIsRejected;
    [Test]
    procedure DescribeSafeNeverContainsApiKey;
    [Test]
    procedure LoadFromEnvironmentReadsAndValidates;
  end;

implementation

uses
  Winapi.Windows;

procedure TClientConfigTests.SetEnv(const AName, AValue: string);
begin
  if AValue = '' then
    SetEnvironmentVariable(PChar(AName), nil)
  else
    SetEnvironmentVariable(PChar(AName), PChar(AValue));
end;

procedure TClientConfigTests.ExpectConfigError(const ABaseUrl, AApiKey,
  AConnectTimeout, AResponseTimeout: string);
var
  LRaised: Boolean;
begin
  LRaised := False;
  try
    ParseClientSettings(ABaseUrl, AApiKey, AConnectTimeout,
      AResponseTimeout);
  except
    on E: EClientConfigurationException do
      LRaised := True;
  end;
  Assert.IsTrue(LRaised, 'Expected EClientConfigurationException for ' +
    ABaseUrl);
end;

procedure TClientConfigTests.ExpectConfigErrorBaseUrl(const ABaseUrl: string);
begin
  ExpectConfigError(ABaseUrl, '', '', '');
end;

procedure TClientConfigTests.DefaultsAreApplied;
var
  LSettings: TClientSettings;
begin
  LSettings := ParseClientSettings('', '', '', '');
  Assert.AreEqual(DEFAULT_CLIENT_BASE_URL, LSettings.BaseUrl);
  Assert.AreEqual(DEFAULT_CLIENT_CONNECT_TIMEOUT_MS,
    LSettings.ConnectTimeoutMs);
  Assert.AreEqual(DEFAULT_CLIENT_RESPONSE_TIMEOUT_MS,
    LSettings.ResponseTimeoutMs);
  Assert.AreEqual('', LSettings.ApiKey);
  Assert.IsFalse(LSettings.IsApiKeyConfigured);
end;

procedure TClientConfigTests.CustomValuesAreAccepted;
var
  LSettings: TClientSettings;
begin
  LSettings := ParseClientSettings('https://tasks.example.com/api/v1',
    'chave-de-teste', '1500', '2500');
  Assert.AreEqual('https://tasks.example.com/api/v1', LSettings.BaseUrl);
  Assert.AreEqual('chave-de-teste', LSettings.ApiKey);
  Assert.AreEqual(1500, LSettings.ConnectTimeoutMs);
  Assert.AreEqual(2500, LSettings.ResponseTimeoutMs);
  Assert.IsTrue(LSettings.IsApiKeyConfigured);
end;

procedure TClientConfigTests.TrailingSlashesAreNormalized;
var
  LSettings: TClientSettings;
begin
  LSettings := ParseClientSettings('http://localhost:8080/api/v1///',
    '', '', '');
  Assert.AreEqual('http://localhost:8080/api/v1', LSettings.BaseUrl);
end;

procedure TClientConfigTests.ProxySubpathEndingInApiV1IsAccepted;
var
  LSettings: TClientSettings;
begin
  LSettings := ParseClientSettings('https://example.com/taskmanager/api/v1',
    '', '', '');
  Assert.AreEqual('https://example.com/taskmanager/api/v1', LSettings.BaseUrl);
end;

procedure TClientConfigTests.LoopbackHttpHostsAreAccepted;
begin
  Assert.AreEqual('http://localhost:8080/api/v1',
    ParseClientSettings('http://localhost:8080/api/v1', '', '', '').BaseUrl);
  Assert.AreEqual('http://127.0.0.1:8080/api/v1',
    ParseClientSettings('http://127.0.0.1:8080/api/v1', '', '', '').BaseUrl);
  Assert.AreEqual('http://127.5.6.7:8080/api/v1',
    ParseClientSettings('http://127.5.6.7:8080/api/v1', '', '', '').BaseUrl);
  Assert.AreEqual('http://[::1]:8080/api/v1',
    ParseClientSettings('http://[::1]:8080/api/v1', '', '', '').BaseUrl);
  Assert.AreEqual('http://127.0.0.1:8080/api/v1',
    ParseClientSettings('http://127.0.0.1:8080/api/v1', '', '', '').BaseUrl);
end;

procedure TClientConfigTests.RemoteHttpIsRejected;
var
  LRaised: Boolean;
  LMessageText: string;
begin
  LRaised := False;
  LMessageText := '';
  try
    ParseClientSettings('http://tasks.example.com/api/v1', 'secret-key',
      '', '');
  except
    on E: EClientConfigurationException do
    begin
      LRaised := True;
      LMessageText := E.Message;
    end;
  end;
  Assert.IsTrue(LRaised, 'Remote plain HTTP must be rejected.');
  Assert.IsTrue(Pos('https://', LMessageText) > 0);
  Assert.IsFalse(Pos('secret-key', LMessageText) > 0,
    'Configuration errors must not echo the API key.');
end;

procedure TClientConfigTests.RemoteHttpsIsAccepted;
var
  LSettings: TClientSettings;
begin
  LSettings := ParseClientSettings('https://tasks.example.com/api/v1',
    'segredo-local', '', '');
  Assert.AreEqual('https://tasks.example.com/api/v1', LSettings.BaseUrl);
  Assert.IsTrue(LSettings.IsApiKeyConfigured);
end;

procedure TClientConfigTests.InvalidUrlsAreRejected;
begin
  ExpectConfigErrorBaseUrl('ftp://localhost/api/v1');
  ExpectConfigErrorBaseUrl('localhost:8080/api/v1');
  ExpectConfigErrorBaseUrl('http:///api/v1');
  ExpectConfigErrorBaseUrl('http://127.evil.com/api/v1');
  ExpectConfigErrorBaseUrl('http://127.0.0.1.evil.com/api/v1');
  ExpectConfigErrorBaseUrl('http://127.0.0.256/api/v1');
  ExpectConfigErrorBaseUrl('http://localhost:8080');
  ExpectConfigErrorBaseUrl('http://localhost:8080/api/v2');
  ExpectConfigErrorBaseUrl('http://localhost:8080/api/v1x');
  ExpectConfigErrorBaseUrl('https://user:supersecret@example.com/api/v1');
  ExpectConfigErrorBaseUrl('https://example.com/api/v1?x=1');
  ExpectConfigErrorBaseUrl('https://example.com/api/v1#frag');
end;

procedure TClientConfigTests.InvalidTimeoutsAreRejected;
begin
  ExpectConfigError('http://localhost:8080/api/v1', '', '99', '');
  ExpectConfigError('http://localhost:8080/api/v1', '', '120001', '');
  ExpectConfigError('http://localhost:8080/api/v1', '', 'abc', '');
  ExpectConfigError('http://localhost:8080/api/v1', '', '', '0');
  ExpectConfigError('http://localhost:8080/api/v1', '', '', '-10');
  ExpectConfigError('http://localhost:8080/api/v1', '', '', '120001');
end;

procedure TClientConfigTests.ApiKeyWithControlCharactersIsRejected;
var
  LRaised: Boolean;
  LMessageText: string;
begin
  LRaised := False;
  LMessageText := '';
  try
    ParseClientSettings('https://example.com/api/v1', 'chave'#13#10'X-Evil: 1',
      '', '');
  except
    on E: EClientConfigurationException do
    begin
      LRaised := True;
      LMessageText := E.Message;
    end;
  end;
  Assert.IsTrue(LRaised, 'Header control characters in API key must be rejected.');
  Assert.IsFalse(Pos('chave', LMessageText) > 0,
    'Configuration errors must not echo the API key.');
end;

procedure TClientConfigTests.DescribeSafeNeverContainsApiKey;
var
  LSettings: TClientSettings;
  LDescription: string;
begin
  LSettings := ParseClientSettings('https://example.com/api/v1',
    'super-secret-value-123', '2000', '3000');
  LDescription := LSettings.DescribeSafe;
  Assert.IsTrue(Pos('https://example.com/api/v1', LDescription) > 0);
  Assert.IsTrue(Pos('configurada', LDescription) > 0);
  Assert.IsFalse(Pos('super-secret-value-123', LDescription) > 0,
    'DescribeSafe must never expose the API key.');
end;

procedure TClientConfigTests.LoadFromEnvironmentReadsAndValidates;
var
  LOldUrl, LOldKey, LOldConnect, LOldResponse: string;
  LSettings: TClientSettings;
  LRaised: Boolean;
begin
  LOldUrl := GetEnvironmentVariable('TASK_CLIENT_BASE_URL');
  LOldKey := GetEnvironmentVariable('TASK_CLIENT_API_KEY');
  LOldConnect := GetEnvironmentVariable('TASK_CLIENT_CONNECT_TIMEOUT_MS');
  LOldResponse := GetEnvironmentVariable('TASK_CLIENT_RESPONSE_TIMEOUT_MS');
  try
    SetEnv('TASK_CLIENT_BASE_URL', 'https://tasks.example.com/api/v1');
    SetEnv('TASK_CLIENT_API_KEY', 'env-secret');
    SetEnv('TASK_CLIENT_CONNECT_TIMEOUT_MS', '1800');
    SetEnv('TASK_CLIENT_RESPONSE_TIMEOUT_MS', '4200');
    LSettings := LoadClientSettingsFromEnvironment;
    Assert.AreEqual('https://tasks.example.com/api/v1', LSettings.BaseUrl);
    Assert.AreEqual('env-secret', LSettings.ApiKey);
    Assert.AreEqual(1800, LSettings.ConnectTimeoutMs);
    Assert.AreEqual(4200, LSettings.ResponseTimeoutMs);

    SetEnv('TASK_CLIENT_BASE_URL', 'http://remote.example.com/api/v1');
    LRaised := False;
    try
      LoadClientSettingsFromEnvironment;
    except
      on E: EClientConfigurationException do
        LRaised := True;
    end;
    Assert.IsTrue(LRaised, 'Invalid environment config must be rejected.');
  finally
    SetEnv('TASK_CLIENT_BASE_URL', LOldUrl);
    SetEnv('TASK_CLIENT_API_KEY', LOldKey);
    SetEnv('TASK_CLIENT_CONNECT_TIMEOUT_MS', LOldConnect);
    SetEnv('TASK_CLIENT_RESPONSE_TIMEOUT_MS', LOldResponse);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TClientConfigTests);

end.
