/// <summary>
///   Abstract Factory / Factory Method implementation for the task
///   application family.
///
///   ITaskApplicationFactory (Application port) defines the family contract:
///   create an ITaskRepository and the ITaskService that consumes it.
///   TTaskApplicationFactory is the reusable base with two virtual Factory
///   Method hooks (CreateRepositoryInstance and CreateServiceInstance) and
///   defensive validation of the created products. TSQLServerTaskApplicationFactory
///   is the production family: it receives the immutable-borrowed
///   TServiceConfig and creates the FireDAC/ODBC SQL Server repository plus
///   the standard TTaskService.
///
///   The base class works with any ITaskRepository implementation (including
///   in-memory/test doubles) without knowing Infrastructure details.
/// </summary>
unit TaskManager.Infrastructure.TaskApplicationFactory;

interface

uses
  System.SysUtils,
  TaskManager.Application.Ports,
  TaskManager.Infrastructure.Config;

type
  /// <summary>
  ///   Base factory with virtual Factory Method hooks. The configuration is
  ///   borrowed from the composition root (not owned) and exposed read-only
  ///   so concrete families and tests can inspect/use it.
  /// </summary>
  TTaskApplicationFactory = class(TInterfacedObject, ITaskApplicationFactory)
  private
    FConfig: TServiceConfig;
  protected
    /// <summary>
    ///   Factory Method hook: creates the concrete repository adapter.
    ///   Descendants select the persistence provider.
    /// </summary>
    function CreateRepositoryInstance: ITaskRepository; virtual; abstract;
    /// <summary>
    ///   Factory Method hook: creates the application service around the
    ///   repository produced by CreateRepository. The default returns the
    ///   standard TTaskService; tests/custom families may override it.
    /// </summary>
    function CreateServiceInstance(const ARepository: ITaskRepository):
      ITaskService; virtual;
  public
    constructor Create(const AConfig: TServiceConfig);
    function CreateRepository: ITaskRepository;
    function CreateService(const ARepository: ITaskRepository): ITaskService;
    property Config: TServiceConfig read FConfig;
  end;

  /// <summary>
  ///   Production Abstract Factory family for SQL Server: creates
  ///   TSQLServerTaskRepository using the supplied TServiceConfig and
  ///   TTaskService around it. Connection-per-operation behavior remains in
  ///   TSQLServerTaskRepository unchanged.
  /// </summary>
  TSQLServerTaskApplicationFactory = class(TTaskApplicationFactory)
  protected
    function CreateRepositoryInstance: ITaskRepository; override;
  end;

implementation

uses
  TaskManager.Application.TaskService,
  TaskManager.Infrastructure.SQLServerTaskRepository;

constructor TTaskApplicationFactory.Create(const AConfig: TServiceConfig);
begin
  inherited Create;
  if AConfig = nil then
    raise EArgumentNilException.Create('AConfig');
  FConfig := AConfig;
end;

function TTaskApplicationFactory.CreateRepository: ITaskRepository;
begin
  Result := CreateRepositoryInstance;
  if Result = nil then
    raise ETaskFactoryException.Create(
      'The repository factory method returned nil.');
end;

function TTaskApplicationFactory.CreateServiceInstance(
  const ARepository: ITaskRepository): ITaskService;
begin
  Result := TTaskService.Create(ARepository);
end;

function TTaskApplicationFactory.CreateService(
  const ARepository: ITaskRepository): ITaskService;
begin
  if ARepository = nil then
    raise EArgumentNilException.Create('ARepository');
  Result := CreateServiceInstance(ARepository);
  if Result = nil then
    raise ETaskFactoryException.Create(
      'The service factory method returned nil.');
end;

function TSQLServerTaskApplicationFactory.CreateRepositoryInstance:
  ITaskRepository;
begin
  Result := TSQLServerTaskRepository.Create(Config);
end;

end.
