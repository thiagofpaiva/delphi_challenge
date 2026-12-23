/// <summary>
///   Focused tests for the Abstract Factory / Factory Method composition used
///   by the service: interface contracts, config propagation, concrete SQL
///   Server family creation (without opening a database connection), custom
///   in-memory Factory Method hooks and defensive failure behavior.
/// </summary>
unit TaskManager.Tests.Factories;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  TaskManager.Domain.Task,
  TaskManager.Application.Ports,
  TaskManager.Infrastructure.Config,
  TaskManager.Infrastructure.TaskApplicationFactory;

type
  [TestFixture]
  TTaskApplicationFactoryTests = class
  private
    function MakeConfig: TServiceConfig;
  public
    [Test]
    procedure SqlServerConcreteFactoryExposesBorrowedConfig;
    [Test]
    procedure InterfaceFactoryCreatesSqlServerRepositoryAndServiceFamily;
    [Test]
    procedure FactoryMethodHookCreatesInMemoryFamilyAndPropagatesConfig;
    [Test]
    procedure FactoryRejectsNilConfigAndNilProducts;
  end;

implementation

uses
  TaskManager.Application.TaskService,
  TaskManager.Infrastructure.SQLServerTaskRepository,
  TaskManager.Tests.Support;

type
  TStubInMemoryApplicationFactory = class(TTaskApplicationFactory)
  private
    FCreateRepositoryCalls: Integer;
    FCapturedConfig: TServiceConfig;
    FSeededTaskId: Integer;
  protected
    function CreateRepositoryInstance: ITaskRepository; override;
  public
    property CreateRepositoryCalls: Integer read FCreateRepositoryCalls;
    property CapturedConfig: TServiceConfig read FCapturedConfig;
    property SeededTaskId: Integer read FSeededTaskId;
  end;

  TNilRepositoryFactory = class(TTaskApplicationFactory)
  protected
    function CreateRepositoryInstance: ITaskRepository; override;
  end;

  TNilServiceFactory = class(TTaskApplicationFactory)
  protected
    function CreateRepositoryInstance: ITaskRepository; override;
    function CreateServiceInstance(const ARepository: ITaskRepository):
      ITaskService; override;
  end;

function TStubInMemoryApplicationFactory.CreateRepositoryInstance:
  ITaskRepository;
var
  LRepository: TInMemoryTaskRepository;
  LTask: TTask;
begin
  Inc(FCreateRepositoryCalls);
  FCapturedConfig := Config;
  LRepository := TInMemoryTaskRepository.Create;
  LTask := LRepository.Seed('Factory seed', 7);
  FSeededTaskId := LTask.Id;
  Result := LRepository;
end;

function TNilRepositoryFactory.CreateRepositoryInstance: ITaskRepository;
begin
  Result := nil;
end;

function TNilServiceFactory.CreateRepositoryInstance: ITaskRepository;
begin
  Result := TInMemoryTaskRepository.Create;
end;

function TNilServiceFactory.CreateServiceInstance(
  const ARepository: ITaskRepository): ITaskService;
begin
  Result := nil;
end;

{ TTaskApplicationFactoryTests }

function TTaskApplicationFactoryTests.MakeConfig: TServiceConfig;
begin
  Result := TServiceConfig.Create(
    '127.0.0.1', 18123,
    'factory-db-host', 'factory-db', 'factory-user', 'factory-pass',
    'ODBC Driver 17 for SQL Server', False, False, 7,
    'factory-api-key', 11, 22, 13, 42);
end;

procedure TTaskApplicationFactoryTests.SqlServerConcreteFactoryExposesBorrowedConfig;
var
  LConfig: TServiceConfig;
  LFactory: TSQLServerTaskApplicationFactory;
begin
  LConfig := MakeConfig;
  LFactory := TSQLServerTaskApplicationFactory.Create(LConfig);
  try
    Assert.IsTrue(LFactory.Config = LConfig,
      'Factory must borrow and expose the exact configuration instance');
  finally
    LFactory.Free;
    LConfig.Free;
  end;
end;

procedure TTaskApplicationFactoryTests.InterfaceFactoryCreatesSqlServerRepositoryAndServiceFamily;
var
  LConfig: TServiceConfig;
  LFactory: ITaskApplicationFactory;
  LRepository: ITaskRepository;
  LService: ITaskService;
begin
  LConfig := MakeConfig;
  LFactory := TSQLServerTaskApplicationFactory.Create(LConfig);
  try
    LRepository := LFactory.CreateRepository;
    Assert.IsNotNull(LRepository,
      'SQL Server family must create an ITaskRepository');
    Assert.IsTrue(LRepository is TSQLServerTaskRepository,
      'Production family must create TSQLServerTaskRepository');

    LService := LFactory.CreateService(LRepository);
    Assert.IsNotNull(LService,
      'SQL Server family must create an ITaskService');
    Assert.IsTrue(LService is TTaskService,
      'Production family must create TTaskService');
  finally
    LService := nil;
    LRepository := nil;
    LFactory := nil;
    LConfig.Free;
  end;
end;

procedure TTaskApplicationFactoryTests.FactoryMethodHookCreatesInMemoryFamilyAndPropagatesConfig;
var
  LConfig: TServiceConfig;
  LFactory: TStubInMemoryApplicationFactory;
  LRepository: ITaskRepository;
  LService: ITaskService;
  LTask: TTask;
begin
  LConfig := MakeConfig;
  LFactory := TStubInMemoryApplicationFactory.Create(LConfig);
  try
    LRepository := LFactory.CreateRepository;
    Assert.IsNotNull(LRepository);
    Assert.AreEqual(1, LFactory.CreateRepositoryCalls);
    Assert.IsTrue(LFactory.CapturedConfig = LConfig,
      'Factory Method hook must receive the borrowed configuration');

    LService := LFactory.CreateService(LRepository);
    Assert.IsNotNull(LService);
    LTask := LService.GetTask(LFactory.SeededTaskId);
    Assert.AreEqual('Factory seed', LTask.Title);
    Assert.AreEqual(7, LTask.Priority);
    Assert.AreEqual(tsPending, LTask.Status);
    Assert.AreEqual(1, Length(LService.ListTasks));
  finally
    LService := nil;
    LRepository := nil;
    LFactory.Free;
    LConfig.Free;
  end;
end;

procedure TTaskApplicationFactoryTests.FactoryRejectsNilConfigAndNilProducts;
var
  LConfig: TServiceConfig;
  LStubFactory: TStubInMemoryApplicationFactory;
  LNilRepositoryFactory: TNilRepositoryFactory;
  LNilServiceFactory: TNilServiceFactory;
  LRepository: ITaskRepository;
  LRaised: Boolean;
begin
  LConfig := MakeConfig;
  try
    LRaised := False;
    try
      TSQLServerTaskApplicationFactory.Create(nil);
    except
      on E: EArgumentNilException do
        LRaised := True;
    end;
    Assert.IsTrue(LRaised, 'Nil configuration must be rejected');

    LNilRepositoryFactory := TNilRepositoryFactory.Create(LConfig);
    try
      LRaised := False;
      try
        LNilRepositoryFactory.CreateRepository;
      except
        on E: ETaskFactoryException do
          LRaised := True;
      end;
      Assert.IsTrue(LRaised,
        'CreateRepository must reject a nil Factory Method product');
    finally
      LNilRepositoryFactory.Free;
    end;

    LStubFactory := TStubInMemoryApplicationFactory.Create(LConfig);
    try
      LRaised := False;
      try
        LStubFactory.CreateService(nil);
      except
        on E: EArgumentNilException do
          LRaised := True;
      end;
      Assert.IsTrue(LRaised,
        'CreateService must reject a nil repository argument');
    finally
      LStubFactory.Free;
    end;

    LNilServiceFactory := TNilServiceFactory.Create(LConfig);
    try
      LRepository := LNilServiceFactory.CreateRepository;
      LRaised := False;
      try
        LNilServiceFactory.CreateService(LRepository);
      except
        on E: ETaskFactoryException do
          LRaised := True;
      end;
      Assert.IsTrue(LRaised,
        'CreateService must reject a nil service Factory Method product');
      LRepository := nil;
    finally
      LNilServiceFactory.Free;
    end;
  finally
    LConfig.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTaskApplicationFactoryTests);

end.
