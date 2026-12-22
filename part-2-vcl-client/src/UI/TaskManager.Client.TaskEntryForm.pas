/// <summary>
///   Modal task entry form (F02, J01). The form keeps the operator's entered
///   values untouched on validation or service failures and only closes with
///   mrOk after the service confirms creation. Closing or cancelling is
///   blocked while a save request is in flight.
/// </summary>
unit TaskManager.Client.TaskEntryForm;

interface

uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.ExtCtrls,
  Vcl.StdCtrls,
  TaskManager.Client.Types,
  TaskManager.Client.Ports,
  TaskManager.Client.Views,
  TaskManager.Client.TaskEntryPresenter;

type
  TTaskEntryForm = class;

  TTaskEntryViewAdapter = class(TTaskEntryView)
  private
    FForm: TTaskEntryForm;
  public
    constructor Create(AForm: TTaskEntryForm);
    procedure SetSaving(const ASaving: Boolean); override;
    procedure ClearErrors; override;
    procedure ShowFieldErrors(const ATitleError,
      APriorityError: string); override;
    procedure ShowGeneralError(const AMessage: string); override;
    procedure FocusField(const AField: TTaskEntryFocus); override;
    procedure CloseWithSuccess; override;
    procedure CloseWithCancel; override;
  end;

  TTaskEntryForm = class(TForm)
    pnlHeader: TPanel;
    lblTitle: TLabel;
    lblSubtitle: TLabel;
    pnlDivider: TPanel;
    pnlButtons: TPanel;
    lblSaving: TLabel;
    btnSave: TButton;
    btnCancel: TButton;
    pnlBody: TPanel;
    lblTitleCaption: TLabel;
    edtTitle: TEdit;
    lblTitleHint: TLabel;
    lblTitleError: TLabel;
    lblPriorityCaption: TLabel;
    edtPriority: TEdit;
    lblPriorityHint: TLabel;
    lblPriorityError: TLabel;
    lblStatusCaption: TLabel;
    lblStatusValue: TLabel;
    lblGeneralError: TLabel;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure btnSaveClick(Sender: TObject);
    procedure btnCancelClick(Sender: TObject);
  private
    FPresenter: TTaskEntryPresenter;
    FViewAdapter: TTaskEntryViewAdapter;
    FTaskApi: ITaskApi;
    FExecutor: IAsyncExecutor;
    FInitialized: Boolean;
    procedure ApplySaving(const ASaving: Boolean);
    procedure ApplyClearErrors;
    procedure ApplyFieldErrors(const ATitleError, APriorityError: string);
    procedure ApplyGeneralError(const AMessage: string);
    procedure ApplyFocus(const AField: TTaskEntryFocus);
    procedure ApplyCloseSuccess;
    procedure ApplyCloseCancel;
    function GetCreatedTaskId: Integer;
  public
    procedure Initialize(const ATaskApi: ITaskApi;
      const AExecutor: IAsyncExecutor);
    property CreatedTaskId: Integer read GetCreatedTaskId;
  end;

implementation

{$R *.dfm}

{ TTaskEntryViewAdapter }

constructor TTaskEntryViewAdapter.Create(AForm: TTaskEntryForm);
begin
  inherited Create;
  FForm := AForm;
end;

procedure TTaskEntryViewAdapter.SetSaving(const ASaving: Boolean);
begin
  FForm.ApplySaving(ASaving);
end;

procedure TTaskEntryViewAdapter.ClearErrors;
begin
  FForm.ApplyClearErrors;
end;

procedure TTaskEntryViewAdapter.ShowFieldErrors(const ATitleError,
  APriorityError: string);
begin
  FForm.ApplyFieldErrors(ATitleError, APriorityError);
end;

procedure TTaskEntryViewAdapter.ShowGeneralError(const AMessage: string);
begin
  FForm.ApplyGeneralError(AMessage);
end;

procedure TTaskEntryViewAdapter.FocusField(const AField: TTaskEntryFocus);
begin
  FForm.ApplyFocus(AField);
end;

procedure TTaskEntryViewAdapter.CloseWithSuccess;
begin
  FForm.ApplyCloseSuccess;
end;

procedure TTaskEntryViewAdapter.CloseWithCancel;
begin
  FForm.ApplyCloseCancel;
end;

{ TTaskEntryForm }

procedure TTaskEntryForm.FormCreate(Sender: TObject);
begin
  FPresenter := nil;
  FViewAdapter := nil;
  FTaskApi := nil;
  FExecutor := nil;
  FInitialized := False;
end;

procedure TTaskEntryForm.Initialize(const ATaskApi: ITaskApi;
  const AExecutor: IAsyncExecutor);
begin
  if FPresenter <> nil then
    Exit;
  FTaskApi := ATaskApi;
  FExecutor := AExecutor;
  FViewAdapter := TTaskEntryViewAdapter.Create(Self);
  FPresenter := TTaskEntryPresenter.Create(FViewAdapter, FTaskApi, FExecutor);
end;

procedure TTaskEntryForm.FormDestroy(Sender: TObject);
begin
  Screen.Cursor := crDefault;
  if FPresenter <> nil then
    FPresenter.Deactivate;
  FreeAndNil(FPresenter);
  FreeAndNil(FViewAdapter);
  FTaskApi := nil;
  FExecutor := nil;
end;

procedure TTaskEntryForm.FormShow(Sender: TObject);
begin
  if not FInitialized then
  begin
    FInitialized := True;
    if FPresenter <> nil then
      FPresenter.Initialize;
  end;
end;

procedure TTaskEntryForm.FormCloseQuery(Sender: TObject;
  var CanClose: Boolean);
begin
  if (FPresenter <> nil) and FPresenter.IsBusy then
    CanClose := False;
end;

procedure TTaskEntryForm.btnSaveClick(Sender: TObject);
begin
  if FPresenter <> nil then
    FPresenter.Save(edtTitle.Text, edtPriority.Text);
end;

procedure TTaskEntryForm.btnCancelClick(Sender: TObject);
begin
  if FPresenter <> nil then
    FPresenter.Cancel;
end;

procedure TTaskEntryForm.ApplySaving(const ASaving: Boolean);
begin
  edtTitle.Enabled := not ASaving;
  edtPriority.Enabled := not ASaving;
  btnSave.Enabled := not ASaving;
  btnCancel.Enabled := not ASaving;
  if ASaving then
  begin
    btnSave.Caption := 'Salvando...';
    lblSaving.Caption := 'Salvando tarefa...';
    Screen.Cursor := crHourGlass;
  end
  else
  begin
    btnSave.Caption := '&Salvar';
    lblSaving.Caption := '';
    Screen.Cursor := crDefault;
  end;
end;

procedure TTaskEntryForm.ApplyClearErrors;
begin
  lblTitleError.Caption := '';
  lblTitleError.Visible := False;
  lblPriorityError.Caption := '';
  lblPriorityError.Visible := False;
  lblGeneralError.Caption := '';
  lblGeneralError.Visible := False;
end;

procedure TTaskEntryForm.ApplyFieldErrors(const ATitleError,
  APriorityError: string);
begin
  lblTitleError.Caption := ATitleError;
  lblTitleError.Visible := ATitleError <> '';
  lblPriorityError.Caption := APriorityError;
  lblPriorityError.Visible := APriorityError <> '';
end;

procedure TTaskEntryForm.ApplyGeneralError(const AMessage: string);
begin
  lblGeneralError.Caption := AMessage;
  lblGeneralError.Visible := AMessage <> '';
end;

procedure TTaskEntryForm.ApplyFocus(const AField: TTaskEntryFocus);
begin
  case AField of
    tefTitle:
      begin
        ActiveControl := edtTitle;
        if edtTitle.CanFocus then
          edtTitle.SetFocus;
      end;
    tefPriority:
      begin
        ActiveControl := edtPriority;
        if edtPriority.CanFocus then
          edtPriority.SetFocus;
      end;
    tefSave:
      begin
        ActiveControl := btnSave;
        if btnSave.CanFocus then
          btnSave.SetFocus;
      end;
  end;
end;

procedure TTaskEntryForm.ApplyCloseSuccess;
begin
  ModalResult := mrOk;
end;

procedure TTaskEntryForm.ApplyCloseCancel;
begin
  ModalResult := mrCancel;
end;

function TTaskEntryForm.GetCreatedTaskId: Integer;
begin
  Result := 0;
  if (FPresenter <> nil) and FPresenter.Saved then
    Result := FPresenter.CreatedTask.Id;
end;

end.
