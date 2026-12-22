/// <summary>
///   Application boundary contracts for the VCL client. Presenters depend only
///   on these ports, which keeps them independent of VCL, WinHTTP and JSON.
///   F03/F04 will extend ITaskApi (or add a dedicated statistics port) using
///   the same adapter and exception hierarchy.
/// </summary>
unit TaskManager.Client.Ports;

interface

uses
  System.SysUtils,
  TaskManager.Client.Types;

type
  /// <summary>Base exception for failures reported by the task API adapter.</summary>
  ETaskApiException = class(Exception)
  private
    FErrorCode: string;
    FHttpStatus: Integer;
  public
    constructor Create(const AMessage: string; const AErrorCode: string = '';
      const AHttpStatus: Integer = 0);
    property ErrorCode: string read FErrorCode;
    property HttpStatus: Integer read FHttpStatus;
  end;

  /// <summary>HTTP 400 VALIDATION_ERROR with per-field details from the API.</summary>
  ETaskApiValidationException = class(ETaskApiException)
  private
    FIssues: TValidationIssues;
  public
    constructor Create(const AMessage: string; const AIssues: TValidationIssues;
      const AHttpStatus: Integer = 400;
      const AErrorCode: string = 'VALIDATION_ERROR');
    property Issues: TValidationIssues read FIssues;
  end;

  /// <summary>Connection, DNS, timeout or TLS failure before a valid response.</summary>
  ETaskApiTransportException = class(ETaskApiException);

  /// <summary>Unexpected or malformed successful response from the service.</summary>
  ETaskApiProtocolException = class(ETaskApiException);

  /// <summary>
  ///   Task operations available to the client. F02 adds listing/creation and
  ///   F03 adds status transition and deletion; F04 will add statistics here
  ///   or in a dedicated port without changing presenters' threading or
  ///   error-handling model.
  /// </summary>
  ITaskApi = interface
    ['{7D55A3C0-3C4A-4C43-9F5B-2A1E8F0C2F02}']
    function ListTasks: TTaskItems;
    function CreateTask(const ATitle: string;
      const APriority: Integer): TTaskItem;
    function ChangeTaskStatus(const AId: Integer;
      const AStatus: TClientTaskStatus): TTaskItem;
    procedure DeleteTask(const AId: Integer);
    function GetStatistics: TTaskStatistics;
  end;

  TAsyncProc = reference to procedure;

  /// <summary>
  ///   Schedules a background operation and always delivers its completion
  ///   callback on the UI/main thread, even when the work raises.
  /// </summary>
  IAsyncExecutor = interface
    ['{7D55A3C0-3C4A-4C43-9F5B-2A1E8F0C2F03}']
    procedure Run(const AWork, AOnComplete: TAsyncProc);
  end;

  /// <summary>
  ///   Shared lifetime guard captured by queued callbacks. The form invalidates
  ///   it before destroying the presenter so late completions become no-ops.
  /// </summary>
  ILifetimeToken = interface
    ['{7D55A3C0-3C4A-4C43-9F5B-2A1E8F0C2F04}']
    function IsAlive: Boolean;
    procedure Invalidate;
  end;

  TLifetimeToken = class(TInterfacedObject, ILifetimeToken)
  private
    FAlive: Boolean;
  public
    constructor Create;
    function IsAlive: Boolean;
    procedure Invalidate;
  end;

function NewLifetimeToken: ILifetimeToken;

implementation

{ ETaskApiException }

constructor ETaskApiException.Create(const AMessage, AErrorCode: string;
  const AHttpStatus: Integer);
begin
  inherited Create(AMessage);
  FErrorCode := AErrorCode;
  FHttpStatus := AHttpStatus;
end;

{ ETaskApiValidationException }

constructor ETaskApiValidationException.Create(const AMessage: string;
  const AIssues: TValidationIssues; const AHttpStatus: Integer;
  const AErrorCode: string);
begin
  inherited Create(AMessage, AErrorCode, AHttpStatus);
  FIssues := AIssues;
end;

{ TLifetimeToken }

constructor TLifetimeToken.Create;
begin
  inherited Create;
  FAlive := True;
end;

function TLifetimeToken.IsAlive: Boolean;
begin
  Result := FAlive;
end;

procedure TLifetimeToken.Invalidate;
begin
  FAlive := False;
end;

function NewLifetimeToken: ILifetimeToken;
begin
  Result := TLifetimeToken.Create;
end;

end.
