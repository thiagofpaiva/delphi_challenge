/// <summary>
///   Non-owning view contracts consumed by presenters. Views are plain
///   abstract classes so VCL forms can implement them through small adapters
///   without inheriting from TInterfacedObject or mixing component lifetimes
///   with reference counting. Forms clear the presenter before destroying the
///   adapter.
/// </summary>
unit TaskManager.Client.Views;

interface

uses
  TaskManager.Client.Types,
  TaskManager.Client.StatisticsDisplay;

type
  TTaskListView = class
  public
    procedure ShowLoading; virtual; abstract;
    procedure ShowTasks(const ATasks: TTaskItems); virtual; abstract;
    procedure ShowEmpty; virtual; abstract;
    procedure ShowLoadError(const ATitle, AMessage: string); virtual; abstract;
    procedure SetStatus(const AText: string); virtual; abstract;
    procedure SetBusy(const ABusy: Boolean); virtual; abstract;
    /// <summary>Identity (id) of the currently selected row, or 0.</summary>
    function SelectedTaskId: Integer; virtual; abstract;
    /// <summary>Restores selection by identity after a refresh, if present.</summary>
    procedure SelectTask(const ATaskId: Integer); virtual; abstract;
    procedure ShowActionError(const ATitle, AMessage: string;
      const ACanRetry: Boolean); virtual; abstract;
    procedure ClearActionError; virtual; abstract;
    function ConfirmTaskDeletion(const ATaskId: Integer;
      const ATitle: string): Boolean; virtual; abstract;
  end;

  TTaskEntryView = class
  public
    procedure SetSaving(const ASaving: Boolean); virtual; abstract;
    procedure ClearErrors; virtual; abstract;
    procedure ShowFieldErrors(const ATitleError,
      APriorityError: string); virtual; abstract;
    procedure ShowGeneralError(const AMessage: string); virtual; abstract;
    procedure FocusField(const AField: TTaskEntryFocus); virtual; abstract;
    procedure CloseWithSuccess; virtual; abstract;
    procedure CloseWithCancel; virtual; abstract;
  end;

  TTaskStatisticsView = class
  public
    procedure ShowLoading; virtual; abstract;
    procedure ShowStatistics(const ADisplay: TStatisticsDisplay); virtual; abstract;
    procedure ShowError(const AMessage: string); virtual; abstract;
    procedure SetBusy(const ABusy: Boolean); virtual; abstract;
    procedure CloseView; virtual; abstract;
  end;

implementation

end.
