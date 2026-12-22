/// <summary>
///   Asynchronous executor for the VCL client. Work runs in an anonymous
///   worker thread; completion is always queued back to the main thread.
///   Callers combine this with an ILifetimeToken so completions cannot touch
///   a destroyed presenter or form.
/// </summary>
unit TaskManager.Client.AsyncExecutor;

interface

uses
  TaskManager.Client.Ports;

type
  TVclAsyncExecutor = class(TInterfacedObject, IAsyncExecutor)
  public
    procedure Run(const AWork, AOnComplete: TAsyncProc);
  end;

implementation

uses
  System.SysUtils,
  System.Classes;

procedure TVclAsyncExecutor.Run(const AWork, AOnComplete: TAsyncProc);
begin
  if not Assigned(AWork) then
    raise EArgumentNilException.Create('AWork');
  if not Assigned(AOnComplete) then
    raise EArgumentNilException.Create('AOnComplete');

  TThread.CreateAnonymousThread(
    procedure
    begin
      try
        AWork();
      except
        // Presenters capture expected failures inside AWork. This guard only
        // guarantees that the UI completion path is queued and never stuck
        // in a busy state if an unexpected exception escapes.
      end;
      TThread.Queue(nil,
        procedure
        begin
          AOnComplete();
        end);
    end).Start;
end;

end.
