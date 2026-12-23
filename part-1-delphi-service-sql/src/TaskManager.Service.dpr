program TaskManager.Service;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Winapi.Windows,
  TaskManager.Domain.Task in 'Domain\TaskManager.Domain.Task.pas',
  TaskManager.Application.Ports in 'Application\TaskManager.Application.Ports.pas',
  TaskManager.Application.TaskService in 'Application\TaskManager.Application.TaskService.pas',
  TaskManager.Infrastructure.Config in 'Infrastructure\TaskManager.Infrastructure.Config.pas',
  TaskManager.Infrastructure.SQLServerTaskRepository in 'Infrastructure\TaskManager.Infrastructure.SQLServerTaskRepository.pas',
  TaskManager.Infrastructure.TaskApplicationFactory in 'Infrastructure\TaskManager.Infrastructure.TaskApplicationFactory.pas',
  TaskManager.Infrastructure.HttpServer in 'Infrastructure\TaskManager.Infrastructure.HttpServer.pas',
  TaskManager.Api.Controller in 'Api\TaskManager.Api.Controller.pas',
  TaskManager.Api.Types in 'Api\TaskManager.Api.Types.pas',
  TaskManager.Api.Json in 'Api\TaskManager.Api.Json.pas';

procedure WriteLog(const ALevel, AMessage: string);
begin
  Writeln(FormatDateTime('yyyy-mm-dd hh:nn:ss', Now), ' [', ALevel, '] ',
    AMessage);
  Flush(Output);
end;

function StandardInputIsConsole: Boolean;
var
  LHandle: THandle;
  LMode: DWORD;
begin
  LHandle := GetStdHandle(STD_INPUT_HANDLE);
  Result := (LHandle <> 0) and (LHandle <> INVALID_HANDLE_VALUE) and
    GetConsoleMode(LHandle, LMode);
end;

var
  LConfig: TServiceConfig;
  LFactory: ITaskApplicationFactory;
  LRepository: ITaskRepository;
  LService: ITaskService;
  LController: TTaskApiController;
  LServer: TTaskHttpServer;
begin
  try
    LConfig := TServiceConfig.FromEnvironment;
    try
      // Abstract Factory selects the SQL Server family and creates the
      // repository + application service, keeping concrete constructors out
      // of the composition root.
      LFactory := TSQLServerTaskApplicationFactory.Create(LConfig);
      LRepository := LFactory.CreateRepository;
      LService := LFactory.CreateService(LRepository);
      LController := TTaskApiController.Create(LService, LConfig.ApiKey);
      LController.OnLog := WriteLog;
      LServer := TTaskHttpServer.Create(LController, LConfig.ListenHost,
        LConfig.ListenPort, LConfig.HttpReadTimeoutSeconds,
        LConfig.HttpWriteTimeoutSeconds, LConfig.HttpMaxConnections);
      try
        LServer.OnLog := WriteLog;
        LServer.Start;
        WriteLog('INFO', 'Task service listening on http://' +
          LConfig.ListenHost + ':' + IntToStr(LConfig.ListenPort) + '/api/v1');
        WriteLog('INFO', LConfig.DescribeSafe);
        WriteLog('WARN', 'TASK_HTTP_WRITE_TIMEOUT_SECONDS is validated in configuration but not applied by the Horse 3.3.17 Console/Indy provider; provider default send behavior is used.');
        if LConfig.ApiKey = '' then
          WriteLog('WARN', 'API key authentication is disabled; configure ' +
            'TASK_API_KEY and TLS termination outside local development.');
        if StandardInputIsConsole then
        begin
          Writeln('Press Enter to stop the service...');
          ReadLn;
        end
        else
        begin
          // Started without an interactive console (process launcher,
          // service wrapper or test harness): keep serving until terminated.
          while True do
            Sleep(1000);
        end;
        LServer.Stop;
        WriteLog('INFO', 'Task service stopped.');
      finally
        LServer.Free;
      end;
      LController.Free;
      LService := nil;
      LRepository := nil;
      LFactory := nil;
    finally
      LConfig.Free;
    end;
  except
    on E: Exception do
    begin
      Writeln('Fatal error: ', E.ClassName, ': ', E.Message);
      ExitCode := 1;
    end;
  end;
end.
