program TaskManager.Tests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  DUnitX.TestFramework,
  DUnitX.Loggers.Console,
  DUnitX.AutoDetect.Console,
  TaskManager.Tests.Domain,
  TaskManager.Tests.Config,
  TaskManager.Tests.Json,
  TaskManager.Tests.Service,
  TaskManager.Tests.Api,
  TaskManager.Tests.HttpServer,
  TaskManager.Tests.Factories;

var
  LRunner: ITestRunner;
  LResults: IRunResults;
  LLogger: ITestLogger;
begin
  try
    TDUnitX.CheckCommandLine;
    LRunner := TDUnitX.CreateRunner;
    LRunner.UseRTTI := True;
    LRunner.FailsOnNoAsserts := True;
    LLogger := TDUnitXConsoleLogger.Create(False);
    LRunner.AddLogger(LLogger);
    LLogger := nil;
    LResults := LRunner.Execute;
    if not LResults.AllPassed then
      ExitCode := 1;
    LResults := nil;
    LRunner := nil;
  except
    on E: Exception do
    begin
      Writeln(E.ClassName, ': ', E.Message);
      ExitCode := 1;
    end;
  end;
end.
