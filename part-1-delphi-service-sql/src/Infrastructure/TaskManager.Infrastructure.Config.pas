/// <summary>
///   Runtime configuration loaded from environment variables. Secrets are
///   accepted only from the environment and are never written to files or
///   included in DescribeSafe output.
/// </summary>
unit TaskManager.Infrastructure.Config;

interface

uses
  System.SysUtils;

type
  TServiceConfig = class
  private
    FListenHost: string;
    FListenPort: Integer;
    FHttpReadTimeoutSeconds: Integer;
    FHttpWriteTimeoutSeconds: Integer;
    FHttpMaxConnections: Integer;
    FDbServer: string;
    FDbDatabase: string;
    FDbUserName: string;
    FDbPassword: string;
    FDbOdbcDriver: string;
    FDbEncrypt: Boolean;
    FDbTrustServerCertificate: Boolean;
    FDbLoginTimeoutSeconds: Integer;
    FDbCommandTimeoutSeconds: Integer;
    FApiKey: string;
  public
    constructor Create(const AListenHost: string; const AListenPort: Integer;
      const ADbServer, ADbDatabase, ADbUserName, ADbPassword,
      ADbOdbcDriver: string; const ADbEncrypt, ADbTrustServerCertificate: Boolean;
      const ADbLoginTimeoutSeconds: Integer; const AApiKey: string;
      const AHttpReadTimeoutSeconds: Integer = 10;
      const ADbCommandTimeoutSeconds: Integer = 15;
      const AHttpWriteTimeoutSeconds: Integer = 10;
      const AHttpMaxConnections: Integer = 64);
    class function FromEnvironment: TServiceConfig;
    function DescribeSafe: string;

    property ListenHost: string read FListenHost;
    property ListenPort: Integer read FListenPort;
    property HttpReadTimeoutSeconds: Integer read FHttpReadTimeoutSeconds;
    property HttpWriteTimeoutSeconds: Integer read FHttpWriteTimeoutSeconds;
    property HttpMaxConnections: Integer read FHttpMaxConnections;
    property DbServer: string read FDbServer;
    property DbDatabase: string read FDbDatabase;
    property DbUserName: string read FDbUserName;
    property DbPassword: string read FDbPassword;
    property DbOdbcDriver: string read FDbOdbcDriver;
    property DbEncrypt: Boolean read FDbEncrypt;
    property DbTrustServerCertificate: Boolean read FDbTrustServerCertificate;
    property DbLoginTimeoutSeconds: Integer read FDbLoginTimeoutSeconds;
    property DbCommandTimeoutSeconds: Integer read FDbCommandTimeoutSeconds;
    property ApiKey: string read FApiKey;
  end;

implementation

const
  DEFAULT_LISTEN_HOST = '127.0.0.1';
  DEFAULT_LISTEN_PORT = 8080;
  DEFAULT_DB_SERVER = 'localhost';
  DEFAULT_DB_DATABASE = 'delphi_challenge';
  DEFAULT_DB_ODBC_DRIVER = 'ODBC Driver 17 for SQL Server';
  DEFAULT_DB_LOGIN_TIMEOUT_SECONDS = 10;
  DEFAULT_HTTP_READ_TIMEOUT_SECONDS = 10;
  DEFAULT_HTTP_WRITE_TIMEOUT_SECONDS = 10;
  DEFAULT_HTTP_MAX_CONNECTIONS = 64;
  DEFAULT_DB_COMMAND_TIMEOUT_SECONDS = 15;

function GetEnvRaw(const AName, ADefault: string): string;
begin
  Result := GetEnvironmentVariable(AName);
  if Result = '' then
    Result := ADefault;
end;

function GetEnvTrimmed(const AName, ADefault: string): string;
begin
  Result := Trim(GetEnvironmentVariable(AName));
  if Result = '' then
    Result := ADefault;
end;

function ParseBooleanEnv(const AName: string; const ADefault: Boolean): Boolean;
var
  LValue: string;
begin
  LValue := LowerCase(Trim(GetEnvironmentVariable(AName)));
  if LValue = '' then
    Exit(ADefault);
  if (LValue = '1') or (LValue = 'true') or (LValue = 'yes') or (LValue = 'on') then
    Exit(True);
  if (LValue = '0') or (LValue = 'false') or (LValue = 'no') or (LValue = 'off') then
    Exit(False);
  raise EArgumentException.CreateFmt(
    'Environment variable %s must be one of: true/false, yes/no, 1/0, on/off.', [AName]);
end;

function ParseIntegerEnv(const AName: string; const ADefault, AMin, AMax: Integer): Integer;
var
  LValue: string;
  LNumber: Integer;
begin
  LValue := Trim(GetEnvironmentVariable(AName));
  if LValue = '' then
    Exit(ADefault);
  if not TryStrToInt(LValue, LNumber) then
    raise EArgumentException.CreateFmt(
      'Environment variable %s must be an integer.', [AName]);
  if (LNumber < AMin) or (LNumber > AMax) then
    raise EArgumentException.CreateFmt(
      'Environment variable %s must be between %d and %d.', [AName, AMin, AMax]);
  Result := LNumber;
end;

{ TServiceConfig }

constructor TServiceConfig.Create(const AListenHost: string;
  const AListenPort: Integer; const ADbServer, ADbDatabase, ADbUserName,
  ADbPassword, ADbOdbcDriver: string; const ADbEncrypt,
  ADbTrustServerCertificate: Boolean; const ADbLoginTimeoutSeconds: Integer;
  const AApiKey: string; const AHttpReadTimeoutSeconds: Integer;
  const ADbCommandTimeoutSeconds: Integer;
  const AHttpWriteTimeoutSeconds: Integer;
  const AHttpMaxConnections: Integer);
begin
  inherited Create;

  FListenHost := Trim(AListenHost);
  if FListenHost = '' then
    raise EArgumentException.Create('Listen host is required.');
  if (AListenPort < 1) or (AListenPort > 65535) then
    raise EArgumentException.Create('Listen port must be between 1 and 65535.');
  if (AHttpReadTimeoutSeconds < 1) or (AHttpReadTimeoutSeconds > 120) then
    raise EArgumentException.Create('HTTP read timeout must be between 1 and 120 seconds.');
  if (AHttpWriteTimeoutSeconds < 1) or (AHttpWriteTimeoutSeconds > 120) then
    raise EArgumentException.Create('HTTP write timeout must be between 1 and 120 seconds.');
  if (AHttpMaxConnections < 1) or (AHttpMaxConnections > 1024) then
    raise EArgumentException.Create('HTTP max connections must be between 1 and 1024.');

  FDbServer := Trim(ADbServer);
  if FDbServer = '' then
    raise EArgumentException.Create('Database server is required.');
  FDbDatabase := Trim(ADbDatabase);
  if FDbDatabase = '' then
    raise EArgumentException.Create('Database name is required.');
  FDbUserName := Trim(ADbUserName);
  // Password and API key are intentionally kept verbatim.
  FDbPassword := ADbPassword;
  FDbOdbcDriver := Trim(ADbOdbcDriver);
  if FDbOdbcDriver = '' then
    raise EArgumentException.Create('ODBC driver name is required.');
  if (ADbLoginTimeoutSeconds < 1) or (ADbLoginTimeoutSeconds > 120) then
    raise EArgumentException.Create('Database login timeout must be between 1 and 120 seconds.');
  if (ADbCommandTimeoutSeconds < 1) or (ADbCommandTimeoutSeconds > 300) then
    raise EArgumentException.Create('Database command timeout must be between 1 and 300 seconds.');

  FListenPort := AListenPort;
  FHttpReadTimeoutSeconds := AHttpReadTimeoutSeconds;
  FHttpWriteTimeoutSeconds := AHttpWriteTimeoutSeconds;
  FHttpMaxConnections := AHttpMaxConnections;
  FDbEncrypt := ADbEncrypt;
  FDbTrustServerCertificate := ADbTrustServerCertificate;
  FDbLoginTimeoutSeconds := ADbLoginTimeoutSeconds;
  FDbCommandTimeoutSeconds := ADbCommandTimeoutSeconds;
  FApiKey := AApiKey;
end;

class function TServiceConfig.FromEnvironment: TServiceConfig;
begin
  Result := TServiceConfig.Create(
    GetEnvTrimmed('TASK_LISTEN_HOST', DEFAULT_LISTEN_HOST),
    ParseIntegerEnv('TASK_LISTEN_PORT', DEFAULT_LISTEN_PORT, 1, 65535),
    GetEnvTrimmed('TASK_DB_SERVER', DEFAULT_DB_SERVER),
    GetEnvTrimmed('TASK_DB_DATABASE', DEFAULT_DB_DATABASE),
    GetEnvTrimmed('TASK_DB_USER', ''),
    GetEnvRaw('TASK_DB_PASSWORD', ''),
    GetEnvTrimmed('TASK_DB_ODBC_DRIVER', DEFAULT_DB_ODBC_DRIVER),
    ParseBooleanEnv('TASK_DB_ENCRYPT', True),
    ParseBooleanEnv('TASK_DB_TRUST_SERVER_CERTIFICATE', True),
    ParseIntegerEnv('TASK_DB_LOGIN_TIMEOUT_SECONDS',
      DEFAULT_DB_LOGIN_TIMEOUT_SECONDS, 1, 120),
    GetEnvRaw('TASK_API_KEY', ''),
    ParseIntegerEnv('TASK_HTTP_READ_TIMEOUT_SECONDS',
      DEFAULT_HTTP_READ_TIMEOUT_SECONDS, 1, 120),
    ParseIntegerEnv('TASK_DB_COMMAND_TIMEOUT_SECONDS',
      DEFAULT_DB_COMMAND_TIMEOUT_SECONDS, 1, 300),
    ParseIntegerEnv('TASK_HTTP_WRITE_TIMEOUT_SECONDS',
      DEFAULT_HTTP_WRITE_TIMEOUT_SECONDS, 1, 120),
    ParseIntegerEnv('TASK_HTTP_MAX_CONNECTIONS',
      DEFAULT_HTTP_MAX_CONNECTIONS, 1, 1024));
end;

function TServiceConfig.DescribeSafe: string;
var
  LAuthMode: string;
  LKeyMode: string;
begin
  if FDbUserName = '' then
    LAuthMode := 'Windows Integrated'
  else
    LAuthMode := 'SQL login (' + FDbUserName + ')';
  if FApiKey = '' then
    LKeyMode := 'disabled (development/local mode)'
  else
    LKeyMode := 'required (X-API-Key)';
  Result := Format(
    'Listen=%s:%d; HTTP read=%ds writeConfigured=%ds (Horse/Indy read timeout applied; write setting validated only); maxConnections=%d; DB=%s/%s via "%s"; auth=%s; encrypt=%s; trustServerCertificate=%s; loginTimeout=%ds; commandTimeout=%ds; API key=%s',
    [FListenHost, FListenPort, FHttpReadTimeoutSeconds,
     FHttpWriteTimeoutSeconds, FHttpMaxConnections, FDbServer, FDbDatabase,
     FDbOdbcDriver, LAuthMode, BoolToStr(FDbEncrypt, True),
     BoolToStr(FDbTrustServerCertificate, True), FDbLoginTimeoutSeconds,
     FDbCommandTimeoutSeconds, LKeyMode]);
end;

end.
