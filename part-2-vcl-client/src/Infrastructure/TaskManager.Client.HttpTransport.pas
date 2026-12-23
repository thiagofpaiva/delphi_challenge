/// <summary>
///   HTTP transport adapter built on the vendored RESTRequest4Delphi library
///   (TRequest/IResponse API, RR4D_NETHTTP engine). The NetHTTP engine uses
///   Delphi's TNetHTTPClient/THTTPClient stack (WinHTTP/Schannel on Windows),
///   so TLS certificate validation remains native and no OpenSSL DLL is needed.
///   Each Send creates its own request/client instance, so the transport can be
///   used safely from worker threads. The vendored engine copy disables
///   redirects and cookies and keeps the platform certificate validation; this
///   unit never installs a callback that accepts invalid certificates.
/// </summary>
unit TaskManager.Client.HttpTransport;

interface

uses
  System.SysUtils,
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
  public
    constructor Create(const ASettings: TClientSettings);
    function Send(const AMethod, APath,
      AJsonBody: string): THttpTransportResponse;
  end;

implementation

uses
  System.Net.HttpClient,
  System.Net.URLClient,
  RESTRequest4D;

const
  JSON_CONTENT_TYPE = 'application/json; charset=utf-8';
  ACCEPT_CONTENT_TYPE = 'application/json';

function MakeTransportError(const AMessage: string): ETaskApiTransportException;
begin
  Result := ETaskApiTransportException.Create(AMessage, 'TRANSPORT_ERROR', 0);
end;

function IsTlsFailureMessage(const AMessage: string): Boolean;
var
  LText: string;
begin
  LText := LowerCase(AMessage);
  Result := (Pos('certificate', LText) > 0) or
    (Pos('certificado', LText) > 0) or
    (Pos('ssl/tls', LText) > 0) or
    (Pos('tls handshake', LText) > 0) or
    (Pos('tls negotiation', LText) > 0) or
    (Pos('tls connection', LText) > 0) or
    (Pos('ssl handshake', LText) > 0) or
    (Pos('ssl connection', LText) > 0) or
    (Pos('schannel', LText) > 0) or
    (Pos('trust relationship', LText) > 0);
end;

{ THttpTransport }

constructor THttpTransport.Create(const ASettings: TClientSettings);
begin
  inherited Create;
  FSettings := ASettings;
end;

function THttpTransport.Send(const AMethod, APath,
  AJsonBody: string): THttpTransportResponse;
var
  LRequest: IRequest;
  LResponse: IResponse;
  LMethod: string;
  LHasBody: Boolean;
begin
  LMethod := UpperCase(Trim(AMethod));
  if (LMethod <> 'GET') and (LMethod <> 'DELETE') and (LMethod <> 'POST') and
    (LMethod <> 'PATCH') then
    raise ETaskApiException.Create(
      'Método HTTP não suportado pelo cliente: ' + LMethod,
      'UNSUPPORTED_HTTP_METHOD', 0);

  LHasBody := AJsonBody <> '';
  try
    LRequest := TRequest.New
      .BaseURL(FSettings.BaseUrl)
      .Resource(APath)
      .Accept(ACCEPT_CONTENT_TYPE)
      .Timeout(FSettings.ResponseTimeoutMs)
      .ConnectionTimeout(FSettings.ConnectTimeoutMs);
    if FSettings.ApiKey <> '' then
      LRequest.AddHeader('X-API-Key', FSettings.ApiKey);
    if LHasBody then
    begin
      LRequest.ContentType(JSON_CONTENT_TYPE);
      LRequest.AddBody(AJsonBody);
    end;

    if LMethod = 'GET' then
      LResponse := LRequest.Get
    else if LMethod = 'DELETE' then
      LResponse := LRequest.Delete
    else if LMethod = 'POST' then
      LResponse := LRequest.Post
    else
      LResponse := LRequest.Patch;
  except
    on E: ETaskApiException do
      raise;
    on E: ENetHTTPCertificateException do
      raise MakeTransportError(
        'Falha na validação do certificado TLS do serviço em ' +
        FSettings.BaseUrl + '. Verifique o certificado do servidor/proxy.');
    on E: ENetHTTPClientException do
    begin
      if IsTlsFailureMessage(E.Message) then
        raise MakeTransportError(
          'Falha na validação do certificado TLS do serviço em ' +
          FSettings.BaseUrl + '. Verifique o certificado do servidor/proxy.');
      raise MakeTransportError(
        'Serviço indisponível: não foi possível comunicar com ' +
        FSettings.BaseUrl + '. Verifique se o serviço está em execução e ' +
        'tente novamente. Detalhe: ' + E.Message);
    end;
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

  if LResponse = nil then
    raise MakeTransportError(
      'Serviço indisponível: o cliente REST não retornou resposta de ' +
      FSettings.BaseUrl + '. Verifique se o serviço está em execução e ' +
      'tente novamente.');

  Result.StatusCode := LResponse.StatusCode;
  Result.Body := LResponse.Content;
end;

end.
