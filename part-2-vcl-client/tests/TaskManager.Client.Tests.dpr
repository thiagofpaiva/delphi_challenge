program TaskManager.Client.Tests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  DUnitX.TestFramework,
  DUnitX.Loggers.Console,
  DUnitX.AutoDetect.Console,
  TaskManager.Client.Tests.Validation,
  TaskManager.Client.Tests.Config,
  TaskManager.Client.Tests.Api,
  TaskManager.Client.Tests.Presenters,
  TaskManager.Client.Tests.Statistics,
  TaskManager.Client.Tests.Async,
  TaskManager.Client.Tests.Transport,
  TaskManager.Client.Tests.Factory;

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
