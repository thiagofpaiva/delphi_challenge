/// <summary>
///   HTTP transport adapter built on the native Delphi System.Net.HttpClient
///   (WinHTTP on Windows). Each request creates its own THTTPClient instance,
///   so the transport can be used safely from worker threads. WinHTTP performs
///   normal TLS certificate validation against the Windows certificate store;
///   this unit never installs a callback that accepts invalid certificates and
///   never follows redirects (so headers such as X-API-Key are not forwarded
///   to another host).
/// </summary>
unit TaskManager.Client.HttpTransport;

interface

uses
  System.SysUtils,
  System.Net.URLClient,
  TaskManager.Client.Config,
  TaskManager.Client.Ports;

type
  THttpTransportResponse = record
    StatusCode: Integer;
    Body: string;
  end;

  /// <summary>Minimal transport contract used by TTaskApiClient and tests.</summary>
  IHttpTransport = interface
    ['{7D55A3C0-3C4A-4C43-9F5B-2A1E8F0C2F05}']
    /// <summary>
    ///   Sends a request relative to the configured API base URL. APath starts
    ///   with '/', e.g. '/tasks'. AJsonBody is UTF-8 encoded when non-empty.
    ///   Non-2xx responses are returned normally; connection/TLS failures raise
    ///   ETaskApiTransportException with a safe message.
    /// </summary>
    function Send(const AMethod, APath,
      AJsonBody: string): THttpTransportResponse;
  end;

  THttpTransport = class(TInterfacedObject, IHttpTransport)
  private
    FSettings: TClientSettings;
    function BuildUrl(const APath: string): string;
    function BuildHeaders(const AHasBody: Boolean): TNetHeaders;
  public
    constructor Create(const ASettings: TClientSettings);
    function Send(const AMethod, APath,
      AJsonBody: string): THttpTransportResponse;
  end;

implementation

uses
  System.Classes,
  System.Net.HttpClient;

const
  JSON_CONTENT_TYPE = 'application/json; charset=utf-8';

function MakeTransportError(const AMessage: string): ETaskApiTransportException;
begin
  Result := ETaskApiTransportException.Create(AMessage, 'TRANSPORT_ERROR', 0);
end;

{ THttpTransport }

constructor THttpTransport.Create(const ASettings: TClientSettings);
begin
  inherited Create;
  FSettings := ASettings;
end;

function THttpTransport.BuildUrl(const APath: string): string;
begin
  if (APath = '') or (APath[1] = '/') then
    Result := FSettings.BaseUrl + APath
  else
    Result := FSettings.BaseUrl + '/' + APath;
end;

function THttpTransport.BuildHeaders(const AHasBody: Boolean): TNetHeaders;
var
  LCount: Integer;

  procedure Append(const AName, AValue: string);
  begin
    SetLength(Result, LCount + 1);
    Result[LCount].Name := AName;
    Result[LCount].Value := AValue;
    Inc(LCount);
  end;

begin
  Result := nil;
  LCount := 0;
  Append('Accept', 'application/json');
  if FSettings.ApiKey <> '' then
    Append('X-API-Key', FSettings.ApiKey);
  if AHasBody then
    Append('Content-Type', JSON_CONTENT_TYPE);
end;

function THttpTransport.Send(const AMethod, APath,
  AJsonBody: string): THttpTransportResponse;
var
  LClient: THTTPClient;
  LResponse: IHTTPResponse;
  LHeaders: TNetHeaders;
  LSource: TMemoryStream;
  LBytes: TBytes;
  LUrl: string;
  LHasBody: Boolean;
  LMethod: string;
begin
  LMethod := UpperCase(Trim(AMethod));
  LUrl := BuildUrl(APath);
  LHasBody := AJsonBody <> '';
  LHeaders := BuildHeaders(LHasBody);
  LClient := THTTPClient.Create;
  LSource := nil;
  try
    LClient.ConnectionTimeout := FSettings.ConnectTimeoutMs;
    LClient.ResponseTimeout := FSettings.ResponseTimeoutMs;
    LClient.HandleRedirects := False;
    LClient.AllowCookies := False;
    try
      if LMethod = 'GET' then
        LResponse := LClient.Get(LUrl, nil, LHeaders)
      else if LMethod = 'DELETE' then
        LResponse := LClient.Delete(LUrl, nil, LHeaders)
      else
      begin
        LSource := TMemoryStream.Create;
        if LHasBody then
        begin
          LBytes := TEncoding.UTF8.GetBytes(AJsonBody);
          if Length(LBytes) > 0 then
            LSource.WriteBuffer(LBytes[0], Length(LBytes));
          LSource.Position := 0;
        end;
        if LMethod = 'POST' then
          LResponse := LClient.Post(LUrl, LSource, nil, LHeaders)
        else if LMethod = 'PATCH' then
          LResponse := LClient.Patch(LUrl, LSource, nil, LHeaders)
        else
          raise ETaskApiException.Create(
            'Método HTTP não suportado pelo cliente: ' + LMethod,
            'UNSUPPORTED_HTTP_METHOD', 0);
      end;
    except
      on E: ETaskApiException do
        raise;
      on E: ENetHTTPCertificateException do
        raise MakeTransportError(
          'Falha na validação do certificado TLS do serviço em ' +
          FSettings.BaseUrl + '. Verifique o certificado do servidor/proxy.');
      on E: ENetException do
        raise MakeTransportError(
          'Serviço indisponível: não foi possível comunicar com ' +
          FSettings.BaseUrl + '. Verifique se o serviço está em execução e ' +
          'tente novamente. Detalhe: ' + E.Message);
      on E: Exception do
        raise MakeTransportError(
          'Serviço indisponível: falha ao comunicar com ' + FSettings.BaseUrl +
          '. Verifique se o serviço está em execução e tente novamente. ' +
          'Detalhe: ' + E.Message);
    end;
    Result.StatusCode := LResponse.StatusCode;
    Result.Body := LResponse.ContentAsString(TEncoding.UTF8);
  finally
    LSource.Free;
    LClient.Free;
  end;
end;

end.
