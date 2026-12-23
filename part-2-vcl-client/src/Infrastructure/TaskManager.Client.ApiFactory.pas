/// <summary>
///   Abstract Factory / Factory Method for the REST client composition.
///   ITaskApiFactory creates the transport and task API product family from
///   TClientSettings; TTaskApiFactory provides virtual factory methods
///   (NewTransport/NewTaskApi) that concrete subclasses or test doubles can
///   override. The production composition root uses this factory instead of
///   instantiating THttpTransport and TTaskApiClient directly.
/// </summary>
unit TaskManager.Client.ApiFactory;

interface

uses
  System.SysUtils,
  TaskManager.Client.Config,
  TaskManager.Client.HttpTransport,
  TaskManager.Client.Ports;

type
  ITaskApiFactory = interface
    ['{7D55A3C0-3C4A-4C43-9F5B-2A1E8F0C2F06}']
    function CreateTransport(const ASettings: TClientSettings): IHttpTransport;
    function CreateTaskApi(const ATransport: IHttpTransport): ITaskApi;
    function CreateTaskApiFromSettings(
      const ASettings: TClientSettings): ITaskApi;
  end;

  TTaskApiFactory = class(TInterfacedObject, ITaskApiFactory)
  private
    procedure ValidateSettings(const ASettings: TClientSettings);
  protected
    /// <summary>Factory Method for the HTTP transport product.</summary>
    function NewTransport(const ASettings: TClientSettings): IHttpTransport; virtual;
    /// <summary>Factory Method for the task API product.</summary>
    function NewTaskApi(const ATransport: IHttpTransport): ITaskApi; virtual;
  public
    class function New: ITaskApiFactory;
    function CreateTransport(const ASettings: TClientSettings): IHttpTransport;
    function CreateTaskApi(const ATransport: IHttpTransport): ITaskApi;
    function CreateTaskApiFromSettings(
      const ASettings: TClientSettings): ITaskApi;
  end;

implementation

uses
  TaskManager.Client.TaskApiClient;

class function TTaskApiFactory.New: ITaskApiFactory;
begin
  Result := TTaskApiFactory.Create;
end;

procedure TTaskApiFactory.ValidateSettings(const ASettings: TClientSettings);
begin
  if Trim(ASettings.BaseUrl) = '' then
    raise EClientConfigurationException.Create(
      'Configuração de conexão ausente: URL base não informada.');
  if ASettings.ConnectTimeoutMs <= 0 then
    raise EClientConfigurationException.Create(
      'Timeout de conexão inválido para o cliente.');
  if ASettings.ResponseTimeoutMs <= 0 then
    raise EClientConfigurationException.Create(
      'Timeout de resposta inválido para o cliente.');
end;

function TTaskApiFactory.NewTransport(
  const ASettings: TClientSettings): IHttpTransport;
begin
  Result := THttpTransport.Create(ASettings);
end;

function TTaskApiFactory.NewTaskApi(
  const ATransport: IHttpTransport): ITaskApi;
begin
  Result := TTaskApiClient.Create(ATransport);
end;

function TTaskApiFactory.CreateTransport(
  const ASettings: TClientSettings): IHttpTransport;
begin
  ValidateSettings(ASettings);
  Result := NewTransport(ASettings);
  if Result = nil then
    raise EClientConfigurationException.Create(
      'Falha na composição do cliente: a fábrica não criou o transporte HTTP.');
end;

function TTaskApiFactory.CreateTaskApi(
  const ATransport: IHttpTransport): ITaskApi;
begin
  if ATransport = nil then
    raise EArgumentNilException.Create('ATransport');
  Result := NewTaskApi(ATransport);
  if Result = nil then
    raise EClientConfigurationException.Create(
      'Falha na composição do cliente: a fábrica não criou a API de tarefas.');
end;

function TTaskApiFactory.CreateTaskApiFromSettings(
  const ASettings: TClientSettings): ITaskApi;
begin
  Result := CreateTaskApi(CreateTransport(ASettings));
end;

end.
