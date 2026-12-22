/// <summary>
///   Task application service implementing the F01 use cases on top of the
///   ITaskRepository port.
/// </summary>
unit TaskManager.Application.TaskService;

interface

uses
  TaskManager.Domain.Task,
  TaskManager.Application.Ports;

type
  TTaskService = class(TInterfacedObject, ITaskService)
  private
    FRepository: ITaskRepository;
  public
    constructor Create(const ARepository: ITaskRepository);
    function ListTasks: TArray<TTask>;
    function GetTask(const AId: Integer): TTask;
    function CreateTask(const ATitle: string; const APriority: Int64): TTask;
    function ChangeStatus(const AId: Integer;
      const ANewStatus: TTaskStatus): TTask;
    procedure DeleteTask(const AId: Integer);
    function GetStatistics: TTaskStatistics;
  end;

implementation

uses
  System.SysUtils;

constructor TTaskService.Create(const ARepository: ITaskRepository);
begin
  inherited Create;
  if ARepository = nil then
    raise EArgumentNilException.Create('ARepository');
  FRepository := ARepository;
end;

function TTaskService.ListTasks: TArray<TTask>;
begin
  Result := FRepository.ListTasks;
end;

function TTaskService.GetTask(const AId: Integer): TTask;
begin
  if (AId <= 0) or (not FRepository.FindTaskById(AId, Result)) then
    raise ETaskNotFoundException.CreateTaskNotFound(AId);
end;

function TTaskService.CreateTask(const ATitle: string;
  const APriority: Int64): TTask;
var
  LNormalizedTitle: string;
begin
  ValidateNewTask(ATitle, APriority, LNormalizedTitle);
  Result := FRepository.InsertTask(LNormalizedTitle, Integer(APriority));
end;

function TTaskService.ChangeStatus(const AId: Integer;
  const ANewStatus: TTaskStatus): TTask;
begin
  if (AId <= 0) or (not FRepository.UpdateStatus(AId, ANewStatus, Result)) then
    raise ETaskNotFoundException.CreateTaskNotFound(AId);
end;

procedure TTaskService.DeleteTask(const AId: Integer);
begin
  if (AId <= 0) or (not FRepository.DeleteTask(AId)) then
    raise ETaskNotFoundException.CreateTaskNotFound(AId);
end;

function TTaskService.GetStatistics: TTaskStatistics;
begin
  Result := FRepository.GetStatistics;
end;

end.
