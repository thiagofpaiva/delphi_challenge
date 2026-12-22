unit TaskManager.Client.Tests.Async;

interface

uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  DUnitX.TestFramework,
  TaskManager.Client.Ports,
  TaskManager.Client.AsyncExecutor;

type
  [TestFixture]
  TAsyncExecutorTests = class
  public
    [Test]
    procedure RunsWorkOffMainThreadAndCompletionOnMainThread;
    [Test]
    procedure WorkExceptionStillQueuesCompletion;
    [Test]
    procedure LifetimeTokenTransitions;
  end;

implementation

procedure TAsyncExecutorTests.RunsWorkOffMainThreadAndCompletionOnMainThread;
var
  LExecutor: TVclAsyncExecutor;
  LMainThreadId, LWorkThreadId, LCompletionThreadId: Cardinal;
  LCompleted: Boolean;
  LDeadline: Cardinal;
begin
  LExecutor := TVclAsyncExecutor.Create;
  try
    LMainThreadId := GetCurrentThreadId;
    LWorkThreadId := 0;
    LCompletionThreadId := 0;
    LCompleted := False;

    LExecutor.Run(
      procedure
      begin
        LWorkThreadId := GetCurrentThreadId;
      end,
      procedure
      begin
        LCompletionThreadId := GetCurrentThreadId;
        LCompleted := True;
      end);

    LDeadline := GetTickCount + 5000;
    while (not LCompleted) and (GetTickCount < LDeadline) do
    begin
      CheckSynchronize(10);
      Sleep(1);
    end;

    Assert.IsTrue(LCompleted, 'Completion callback was not delivered.');
    Assert.IsTrue(LWorkThreadId <> 0);
    Assert.IsTrue(LMainThreadId <> LWorkThreadId,
      'Work must run off the main thread.');
    Assert.AreEqual(LMainThreadId, LCompletionThreadId,
      'Completion must run on the main thread.');
  finally
    LExecutor.Free;
  end;
end;

procedure TAsyncExecutorTests.WorkExceptionStillQueuesCompletion;
var
  LExecutor: TVclAsyncExecutor;
  LCompleted: Boolean;
  LDeadline: Cardinal;
begin
  LExecutor := TVclAsyncExecutor.Create;
  try
    LCompleted := False;
    LExecutor.Run(
      procedure
      begin
        raise Exception.Create('Simulated worker failure.');
      end,
      procedure
      begin
        LCompleted := True;
      end);

    LDeadline := GetTickCount + 5000;
    while (not LCompleted) and (GetTickCount < LDeadline) do
    begin
      CheckSynchronize(10);
      Sleep(1);
    end;

    Assert.IsTrue(LCompleted,
      'Completion must be queued even when work raises.');
  finally
    LExecutor.Free;
  end;
end;

procedure TAsyncExecutorTests.LifetimeTokenTransitions;
var
  LToken: ILifetimeToken;
begin
  LToken := NewLifetimeToken;
  Assert.IsTrue(LToken.IsAlive);
  LToken.Invalidate;
  Assert.IsFalse(LToken.IsAlive);
  LToken.Invalidate;
  Assert.IsFalse(LToken.IsAlive);
end;

initialization
  TDUnitX.RegisterTestFixture(TAsyncExecutorTests);

end.
