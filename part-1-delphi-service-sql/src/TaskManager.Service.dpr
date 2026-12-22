program TaskManager.Service;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Winapi.Windows,
  TaskManager.Domain.Task,
  TaskManager.Application.Ports,
  TaskManager.Application.TaskService,
  TaskManager.Infrastructure.Config,
  TaskManager.Infrastructure.SQLServerTaskRepository,
  TaskManager.Infrastructure.HttpServer,
  TaskManager.Api.Controller,
  TaskManager.Api.Types;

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
  LRepository: ITaskRepository;
  LService: ITaskService;
  LController: TTaskApiController;
  LServer: TTaskHttpServer;
begin
  try
    LConfig := TServiceConfig.FromEnvironment;
    try
      LRepository := TSQLServerTaskRepository.Create(LConfig);
      LService := TTaskService.Create(LRepository);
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
