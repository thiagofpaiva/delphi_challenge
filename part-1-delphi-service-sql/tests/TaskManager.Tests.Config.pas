unit TaskManager.Tests.Config;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  TaskManager.Infrastructure.Config;

type
  [TestFixture]
  TTaskServiceConfigTests = class
  private
    procedure ExpectCreateArgumentException(const AListenPort: Integer;
      const ALoginTimeout, ACommandTimeout, AHttpTimeout: Integer;
      const AWriteTimeout: Integer = 10; const AMaxConnections: Integer = 64);
    procedure SetEnv(const AName, AValue: string);
  public
    [Test]
    procedure DefaultTimeoutsAreApplied;
    [Test]
    procedure CustomTimeoutsAreAccepted;
    [Test]
    procedure InvalidTimeoutRangesAreRejected;
    [Test]
    procedure FromEnvironmentReadsAndValidatesTimeouts;
    [Test]
    procedure FromEnvironmentReadsWriteTimeoutAndMaxConnections;
  end;

implementation

uses
  Winapi.Windows;

procedure TTaskServiceConfigTests.SetEnv(const AName, AValue: string);
begin
  if AValue = '' then
    SetEnvironmentVariable(PChar(AName), nil)
  else
    SetEnvironmentVariable(PChar(AName), PChar(AValue));
end;

procedure TTaskServiceConfigTests.ExpectCreateArgumentException(
  const AListenPort, ALoginTimeout, ACommandTimeout, AHttpTimeout: Integer;
  const AWriteTimeout: Integer = 10; const AMaxConnections: Integer = 64);
var
  LConfig: TServiceConfig;
  LRaised: Boolean;
begin
  LConfig := nil;
  LRaised := False;
  try
    LConfig := TServiceConfig.Create('127.0.0.1', AListenPort,
      'localhost', 'delphi_challenge', '', '',
      'ODBC Driver 17 for SQL Server', True, True, ALoginTimeout, '',
      AHttpTimeout, ACommandTimeout, AWriteTimeout, AMaxConnections);
  except
    on E: EArgumentException do
      LRaised := True;
  end;
  LConfig.Free;
  Assert.IsTrue(LRaised, 'Expected EArgumentException');
end;

procedure TTaskServiceConfigTests.DefaultTimeoutsAreApplied;
var
  LConfig: TServiceConfig;
begin
  LConfig := TServiceConfig.Create('127.0.0.1', 8080,
    'localhost', 'delphi_challenge', '', '',
    'ODBC Driver 17 for SQL Server', True, True, 10, '');
  try
    Assert.AreEqual(10, LConfig.HttpReadTimeoutSeconds);
    Assert.AreEqual(15, LConfig.DbCommandTimeoutSeconds);
    Assert.AreEqual(10, LConfig.HttpWriteTimeoutSeconds);
    Assert.AreEqual(64, LConfig.HttpMaxConnections);
  finally
    LConfig.Free;
  end;
end;

procedure TTaskServiceConfigTests.CustomTimeoutsAreAccepted;
var
  LConfig: TServiceConfig;
begin
  LConfig := TServiceConfig.Create('127.0.0.1', 8080,
    'localhost', 'delphi_challenge', '', '',
    'ODBC Driver 17 for SQL Server', True, True, 10, '', 7, 23, 5, 17);
  try
    Assert.AreEqual(7, LConfig.HttpReadTimeoutSeconds);
    Assert.AreEqual(23, LConfig.DbCommandTimeoutSeconds);
    Assert.AreEqual(5, LConfig.HttpWriteTimeoutSeconds);
    Assert.AreEqual(17, LConfig.HttpMaxConnections);
  finally
    LConfig.Free;
  end;
end;

procedure TTaskServiceConfigTests.InvalidTimeoutRangesAreRejected;
begin
  ExpectCreateArgumentException(8080, 10, 15, 0);
  ExpectCreateArgumentException(8080, 10, 15, 121);
  ExpectCreateArgumentException(8080, 10, 0, 10);
  ExpectCreateArgumentException(8080, 10, 301, 10);
  ExpectCreateArgumentException(8080, 0, 15, 10);
  ExpectCreateArgumentException(8080, 121, 15, 10);
  ExpectCreateArgumentException(0, 10, 15, 10);
  ExpectCreateArgumentException(65536, 10, 15, 10);
  ExpectCreateArgumentException(8080, 10, 15, 10, 0);
  ExpectCreateArgumentException(8080, 10, 15, 10, 121);
  ExpectCreateArgumentException(8080, 10, 15, 10, 10, 0);
  ExpectCreateArgumentException(8080, 10, 15, 10, 10, 1025);
end;

procedure TTaskServiceConfigTests.FromEnvironmentReadsAndValidatesTimeouts;
var
  LOldHttpTimeout, LOldCommandTimeout: string;
  LConfig: TServiceConfig;
  LRaised: Boolean;
begin
  LOldHttpTimeout := GetEnvironmentVariable('TASK_HTTP_READ_TIMEOUT_SECONDS');
  LOldCommandTimeout := GetEnvironmentVariable('TASK_DB_COMMAND_TIMEOUT_SECONDS');
  try
    SetEnv('TASK_HTTP_READ_TIMEOUT_SECONDS', '7');
    SetEnv('TASK_DB_COMMAND_TIMEOUT_SECONDS', '23');
    LConfig := TServiceConfig.FromEnvironment;
    try
      Assert.AreEqual(7, LConfig.HttpReadTimeoutSeconds);
      Assert.AreEqual(23, LConfig.DbCommandTimeoutSeconds);
    finally
      LConfig.Free;
    end;

    SetEnv('TASK_HTTP_READ_TIMEOUT_SECONDS', '0');
    LRaised := False;
    try
      LConfig := TServiceConfig.FromEnvironment;
      LConfig.Free;
    except
      on E: EArgumentException do
        LRaised := True;
    end;
    Assert.IsTrue(LRaised, 'HTTP timeout 0 must be rejected');

    SetEnv('TASK_HTTP_READ_TIMEOUT_SECONDS', '7');
    SetEnv('TASK_DB_COMMAND_TIMEOUT_SECONDS', 'not-a-number');
    LRaised := False;
    try
      LConfig := TServiceConfig.FromEnvironment;
      LConfig.Free;
    except
      on E: EArgumentException do
        LRaised := True;
    end;
    Assert.IsTrue(LRaised, 'Non-integer command timeout must be rejected');
  finally
    SetEnv('TASK_HTTP_READ_TIMEOUT_SECONDS', LOldHttpTimeout);
    SetEnv('TASK_DB_COMMAND_TIMEOUT_SECONDS', LOldCommandTimeout);
  end;
end;

procedure TTaskServiceConfigTests.FromEnvironmentReadsWriteTimeoutAndMaxConnections;
var
  LOldWriteTimeout, LOldMaxConnections: string;
  LConfig: TServiceConfig;
  LRaised: Boolean;
begin
  LOldWriteTimeout := GetEnvironmentVariable('TASK_HTTP_WRITE_TIMEOUT_SECONDS');
  LOldMaxConnections := GetEnvironmentVariable('TASK_HTTP_MAX_CONNECTIONS');
  try
    SetEnv('TASK_HTTP_WRITE_TIMEOUT_SECONDS', '5');
    SetEnv('TASK_HTTP_MAX_CONNECTIONS', '17');
    LConfig := TServiceConfig.FromEnvironment;
    try
      Assert.AreEqual(5, LConfig.HttpWriteTimeoutSeconds);
      Assert.AreEqual(17, LConfig.HttpMaxConnections);
    finally
      LConfig.Free;
    end;

    SetEnv('TASK_HTTP_WRITE_TIMEOUT_SECONDS', '0');
    LRaised := False;
    try
      LConfig := TServiceConfig.FromEnvironment;
      LConfig.Free;
    except
      on E: EArgumentException do
        LRaised := True;
    end;
    Assert.IsTrue(LRaised, 'HTTP write timeout 0 must be rejected');

    SetEnv('TASK_HTTP_WRITE_TIMEOUT_SECONDS', '5');
    SetEnv('TASK_HTTP_MAX_CONNECTIONS', '1025');
    LRaised := False;
    try
      LConfig := TServiceConfig.FromEnvironment;
      LConfig.Free;
    except
      on E: EArgumentException do
        LRaised := True;
    end;
    Assert.IsTrue(LRaised, 'HTTP max connections 1025 must be rejected');
  finally
    SetEnv('TASK_HTTP_WRITE_TIMEOUT_SECONDS', LOldWriteTimeout);
    SetEnv('TASK_HTTP_MAX_CONNECTIONS', LOldMaxConnections);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTaskServiceConfigTests);

end.
