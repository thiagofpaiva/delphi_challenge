/// <summary>
///   Client connection configuration loaded exclusively from environment
///   variables. The optional API key is read verbatim, validated for header
///   safety and never written to files, logs or DescribeSafe output.
///   Plain HTTP is accepted only for loopback hosts; remote hosts require
///   https:// so traffic (and any API key) is protected by TLS.
/// </summary>
unit TaskManager.Client.Config;

interface

uses
  System.SysUtils;

type
  EClientConfigurationException = class(Exception);

  TClientSettings = record
    BaseUrl: string;
    ApiKey: string;
    ConnectTimeoutMs: Integer;
    ResponseTimeoutMs: Integer;
    function IsApiKeyConfigured: Boolean;
    function DescribeSafe: string;
  end;

const
  DEFAULT_CLIENT_BASE_URL = 'http://127.0.0.1:8080/api/v1';
  DEFAULT_CLIENT_CONNECT_TIMEOUT_MS = 5000;
  DEFAULT_CLIENT_RESPONSE_TIMEOUT_MS = 10000;
  MIN_CLIENT_TIMEOUT_MS = 100;
  MAX_CLIENT_TIMEOUT_MS = 120000;

/// <summary>
///   Parses and validates explicit values (empty strings apply defaults).
///   Raises EClientConfigurationException with a safe, actionable message.
/// </summary>
function ParseClientSettings(const ABaseUrl, AApiKey, AConnectTimeoutMs,
  AResponseTimeoutMs: string): TClientSettings;

/// <summary>Loads settings from TASK_CLIENT_* environment variables.</summary>
function LoadClientSettingsFromEnvironment: TClientSettings;

implementation

uses
  System.Net.URLClient;

function IsLoopbackIpv4(const AHost: string): Boolean;
var
  I, LOctetCount, LValue, LDigits: Integer;
  C: Char;
begin
  Result := False;
  LOctetCount := 0;
  LValue := 0;
  LDigits := 0;
  for I := 1 to Length(AHost) do
  begin
    C := AHost[I];
    if (C >= '0') and (C <= '9') then
    begin
      LValue := LValue * 10 + Ord(C) - Ord('0');
      Inc(LDigits);
      if LValue > 255 then
        Exit;
    end
    else if C = '.' then
    begin
      if LDigits = 0 then
        Exit;
      Inc(LOctetCount);
      if (LOctetCount = 1) and (LValue <> 127) then
        Exit;
      LValue := 0;
      LDigits := 0;
    end
    else
      Exit;
  end;
  if LDigits = 0 then
    Exit;
  Inc(LOctetCount);
  Result := (LOctetCount = 4) and (Copy(AHost, 1, 4) = '127.');
end;

function IsLoopbackHost(const AHost: string): Boolean;
var
  LHost: string;
begin
  LHost := LowerCase(Trim(AHost));
  Result := (LHost = 'localhost') or (LHost = '::1') or
    (LHost = '[::1]') or IsLoopbackIpv4(LHost);
end;

function ContainsHeaderControlCharacters(const AValue: string): Boolean;
var
  I: Integer;
begin
  for I := 1 to Length(AValue) do
    if (Ord(AValue[I]) < 32) or (Ord(AValue[I]) = 127) then
      Exit(True);
  Result := False;
end;

function ParseTimeoutMs(const AName, AValue: string;
  const ADefault: Integer): Integer;
var
  LText: string;
begin
  LText := Trim(AValue);
  if LText = '' then
    Exit(ADefault);
  if not TryStrToInt(LText, Result) then
    raise EClientConfigurationException.CreateFmt(
      '%s deve ser um número inteiro em milissegundos.', [AName]);
  if (Result < MIN_CLIENT_TIMEOUT_MS) or (Result > MAX_CLIENT_TIMEOUT_MS) then
    raise EClientConfigurationException.CreateFmt(
      '%s deve estar entre %d e %d ms.', [AName, MIN_CLIENT_TIMEOUT_MS,
      MAX_CLIENT_TIMEOUT_MS]);
end;

function ParseClientSettings(const ABaseUrl, AApiKey, AConnectTimeoutMs,
  AResponseTimeoutMs: string): TClientSettings;
var
  LUrl: string;
  LUri: TURI;
  LPath: string;
  LScheme: string;
begin
  LUrl := Trim(ABaseUrl);
  if LUrl = '' then
    LUrl := DEFAULT_CLIENT_BASE_URL;
  while (Length(LUrl) > 0) and (LUrl[Length(LUrl)] = '/') do
    Delete(LUrl, Length(LUrl), 1);

  try
    LUri := TURI.Create(LUrl);
  except
    raise EClientConfigurationException.Create(
      'TASK_CLIENT_BASE_URL não é uma URL válida.');
  end;

  LScheme := LowerCase(LUri.Scheme);
  if (LScheme <> 'http') and (LScheme <> 'https') then
    raise EClientConfigurationException.Create(
      'TASK_CLIENT_BASE_URL deve usar http:// (somente loopback) ou https://.');
  if LUri.Host = '' then
    raise EClientConfigurationException.Create(
      'TASK_CLIENT_BASE_URL deve incluir um host.');
  if (LUri.Username <> '') or (LUri.Password <> '') then
    raise EClientConfigurationException.Create(
      'TASK_CLIENT_BASE_URL não deve conter usuário ou senha.');
  if (LUri.Query <> '') or (LUri.Fragment <> '') then
    raise EClientConfigurationException.Create(
      'TASK_CLIENT_BASE_URL não deve conter query string ou fragmento.');

  LPath := LUri.Path;
  while (Length(LPath) > 1) and (LPath[Length(LPath)] = '/') do
    Delete(LPath, Length(LPath), 1);
  if (Length(LPath) < Length('/api/v1')) or
    (Copy(LPath, Length(LPath) - Length('/api/v1') + 1, Length('/api/v1')) <>
      '/api/v1') then
    raise EClientConfigurationException.Create(
      'TASK_CLIENT_BASE_URL deve apontar para a base versionada da API, ' +
      'terminando em /api/v1.');

  if (LScheme = 'http') and (not IsLoopbackHost(LUri.Host)) then
    raise EClientConfigurationException.Create(
      'Conexão sem TLS (http://) é permitida somente para loopback ' +
      '(localhost, 127.0.0.0/8 ou ::1). Use https:// para hosts remotos.');

  if ContainsHeaderControlCharacters(AApiKey) then
    raise EClientConfigurationException.Create(
      'TASK_CLIENT_API_KEY contém caracteres de controle inválidos.');

  Result.BaseUrl := LUrl;
  Result.ApiKey := AApiKey;
  Result.ConnectTimeoutMs := ParseTimeoutMs('TASK_CLIENT_CONNECT_TIMEOUT_MS',
    AConnectTimeoutMs, DEFAULT_CLIENT_CONNECT_TIMEOUT_MS);
  Result.ResponseTimeoutMs := ParseTimeoutMs('TASK_CLIENT_RESPONSE_TIMEOUT_MS',
    AResponseTimeoutMs, DEFAULT_CLIENT_RESPONSE_TIMEOUT_MS);
end;

function LoadClientSettingsFromEnvironment: TClientSettings;
begin
  Result := ParseClientSettings(
    GetEnvironmentVariable('TASK_CLIENT_BASE_URL'),
    GetEnvironmentVariable('TASK_CLIENT_API_KEY'),
    GetEnvironmentVariable('TASK_CLIENT_CONNECT_TIMEOUT_MS'),
    GetEnvironmentVariable('TASK_CLIENT_RESPONSE_TIMEOUT_MS'));
end;

{ TClientSettings }

function TClientSettings.IsApiKeyConfigured: Boolean;
begin
  Result := ApiKey <> '';
end;

function TClientSettings.DescribeSafe: string;
var
  LKeyMode: string;
begin
  if IsApiKeyConfigured then
    LKeyMode := 'configurada'
  else
    LKeyMode := 'não configurada (modo local)';
  Result := Format(
    'URL=%s; timeout de conexão=%d ms; timeout de resposta=%d ms; chave de API=%s',
    [BaseUrl, ConnectTimeoutMs, ResponseTimeoutMs, LKeyMode]);
end;

end.
