/// <summary>
///   Application boundary contracts (ports) implemented by infrastructure
///   adapters and consumed by the task application service.
/// </summary>
unit TaskManager.Application.Ports;

interface

uses
  System.SysUtils,
  TaskManager.Domain.Task;

type
  /// <summary>
  ///   Raised by persistence adapters when SQL Server cannot be reached or a
  ///   database operation fails. The API maps it to HTTP 503 and never reports
  ///   the failed operation as successful.
  /// </summary>
  ETaskStorageException = class(Exception);

  /// <summary>
  ///   Raised by application factories when a Factory Method hook returns
  ///   nil, keeping composition failures explicit and safe.
  /// </summary>
  ETaskFactoryException = class(Exception);

  ITaskRepository = interface
    ['{6B6C86C5-6F8C-4F3F-9F63-5D1B3A4D0A01}']
    function ListTasks: TArray<TTask>;
    function FindTaskById(const AId: Integer; out ATask: TTask): Boolean;
    function InsertTask(const ATitle: string; const APriority: Integer): TTask;
    /// <summary>
    ///   Atomically changes the status and applies the completion-timestamp
    ///   rule. Returns False when the task does not exist.
    /// </summary>
    function UpdateStatus(const AId: Integer; const ANewStatus: TTaskStatus;
      out ATask: TTask): Boolean;
    function DeleteTask(const AId: Integer): Boolean;
    /// <summary>
    ///   Computes statistics from current persisted state using SQL Server's
    ///   UTC clock at a single instant per call.
    /// </summary>
    function GetStatistics: TTaskStatistics;
  end;

  ITaskService = interface
    ['{6B6C86C5-6F8C-4F3F-9F63-5D1B3A4D0A02}']
    function ListTasks: TArray<TTask>;
    function GetTask(const AId: Integer): TTask;
    function CreateTask(const ATitle: string; const APriority: Int64): TTask;
    function ChangeStatus(const AId: Integer;
      const ANewStatus: TTaskStatus): TTask;
    procedure DeleteTask(const AId: Integer);
    function GetStatistics: TTaskStatistics;
  end;

  /// <summary>
  ///   Abstract Factory for the task application family: creates the
  ///   persistence port implementation for the selected provider and the
  ///   application service that consumes it. Infrastructure factories
  ///   implement this interface; the composition root depends only on it.
  /// </summary>
  ITaskApplicationFactory = interface
    ['{8F3C2A41-5E7D-4B6A-A1C2-3D4E5F607182}']
    function CreateRepository: ITaskRepository;
    function CreateService(const ARepository: ITaskRepository): ITaskService;
  end;

implementation

end.
