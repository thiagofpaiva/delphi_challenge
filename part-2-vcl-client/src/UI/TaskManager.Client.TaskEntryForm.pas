/// <summary>
///   Modal task entry form (F02, J01), styled after the reference dialog
///   while preserving title/priority validation, input preservation on error,
///   retry and blocking close during an in-flight save.
/// </summary>
unit TaskManager.Client.TaskEntryForm;

interface

uses
  Winapi.Windows,
  Winapi.Messages,
  System.SysUtils,
  System.Classes,
  System.Math,
  System.UITypes,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.ExtCtrls,
  Vcl.StdCtrls,
  Vcl.ImgList,
  TaskManager.Client.Types,
  TaskManager.Client.Ports,
  TaskManager.Client.Views,
  TaskManager.Client.TaskEntryPresenter,
  TaskManager.Client.Ui.Controls;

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
    btnClose: TButton;
    pnlBody: TPanel;
    lblTitleCaption: TLabel;
    pnlTitleInput: TPanel;
    edtTitle: TEdit;
    lblTitleHint: TLabel;
    lblTitleError: TStaticText;
    lblPriorityCaption: TLabel;
    pnlPriorityInput: TPanel;
    edtPriority: TEdit;
    lblPriorityHint: TLabel;
    lblPriorityError: TStaticText;
    pnlStatusInfo: TPanel;
    lblStatusCaption: TLabel;
    lblStatusValue: TLabel;
    lblGeneralError: TStaticText;
    pnlButtons: TPanel;
    pnlDivider: TPanel;
    lblSaving: TStaticText;
    btnSave: TButton;
    btnCancel: TButton;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure FormKeyDown(Sender: TObject; var Key: Word;
      Shift: TShiftState);
    procedure FormPaint(Sender: TObject);
    procedure btnSaveClick(Sender: TObject);
    procedure btnCancelClick(Sender: TObject);
    procedure btnCloseClick(Sender: TObject);
    procedure edtTitleEnter(Sender: TObject);
    procedure edtTitleExit(Sender: TObject);
    procedure edtPriorityEnter(Sender: TObject);
    procedure edtPriorityExit(Sender: TObject);
    procedure edtTitleChange(Sender: TObject);
    procedure edtPriorityChange(Sender: TObject);
  private
    FPresenter: TTaskEntryPresenter;
    FViewAdapter: TTaskEntryViewAdapter;
    FTaskApi: ITaskApi;
    FExecutor: IAsyncExecutor;
    FInitialized: Boolean;
    FButtonImages: TImageList;
    FTitleEditAccessibility: TObject;
    FPriorityEditAccessibility: TObject;
    procedure UpdateInputFocus;
    procedure SetInputFocusState(APanel: TPanel; AEdit: TEdit;
      const AActive: Boolean);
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
  FButtonImages := TImageList.Create(Self);
  UiInitIconImageList(FButtonImages, 16, UI_COLOR_TEXT);
  btnClose.Font.Color := UI_COLOR_TEXT;
  btnCancel.Font.Color := UI_COLOR_TEXT;
  btnSave.Font.Style := [fsBold];
  btnSave.Font.Color := UI_COLOR_TEXT;
  btnSave.Images := FButtonImages;
  btnSave.ImageIndex := UiIconImageIndex(ikCheck);
  FTitleEditAccessibility := UiAttachEditAccessibility(edtTitle, 'Título');
  FPriorityEditAccessibility := UiAttachEditAccessibility(edtPriority,
    'Prioridade');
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
  FreeAndNil(FTitleEditAccessibility);
  FreeAndNil(FPriorityEditAccessibility);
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
    UpdateInputFocus;
  end;
end;

procedure TTaskEntryForm.FormCloseQuery(Sender: TObject;
  var CanClose: Boolean);
begin
  if (FPresenter <> nil) and FPresenter.IsBusy then
    CanClose := False;
end;

procedure TTaskEntryForm.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if Key = VK_ESCAPE then
  begin
    if btnCancel.Enabled then
      btnCancel.Click;
    Key := 0;
  end
  else if Key = VK_RETURN then
  begin
    if (ActiveControl = btnCancel) and btnCancel.Enabled then
      btnCancel.Click
    else if (ActiveControl = btnClose) and btnClose.Enabled then
      btnClose.Click
    else if btnSave.Enabled then
      btnSave.Click;
    Key := 0;
  end;
end;

procedure TTaskEntryForm.FormPaint(Sender: TObject);
begin
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Color := UI_COLOR_CARD_BORDER;
  Canvas.Pen.Width := Max(1, UiScaleFor(Self, 1));
  Canvas.Brush.Style := bsClear;
  Canvas.Rectangle(0, 0, ClientWidth, ClientHeight);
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

procedure TTaskEntryForm.btnCloseClick(Sender: TObject);
begin
  if FPresenter <> nil then
    FPresenter.Cancel;
end;

procedure TTaskEntryForm.edtTitleEnter(Sender: TObject);
begin
  UpdateInputFocus;
end;

procedure TTaskEntryForm.edtTitleExit(Sender: TObject);
begin
  UpdateInputFocus;
end;

procedure TTaskEntryForm.edtPriorityEnter(Sender: TObject);
begin
  UpdateInputFocus;
end;

procedure TTaskEntryForm.edtPriorityExit(Sender: TObject);
begin
  UpdateInputFocus;
end;

procedure TTaskEntryForm.edtTitleChange(Sender: TObject);
begin
  if lblTitleError.Visible then
  begin
    lblTitleError.Caption := '';
    lblTitleError.Visible := False;
  end;
  if lblGeneralError.Visible then
  begin
    lblGeneralError.Caption := '';
    lblGeneralError.Visible := False;
  end;
end;

procedure TTaskEntryForm.edtPriorityChange(Sender: TObject);
begin
  if lblPriorityError.Visible then
  begin
    lblPriorityError.Caption := '';
    lblPriorityError.Visible := False;
  end;
  if lblGeneralError.Visible then
  begin
    lblGeneralError.Caption := '';
    lblGeneralError.Visible := False;
  end;
end;

procedure TTaskEntryForm.SetInputFocusState(APanel: TPanel; AEdit: TEdit;
  const AActive: Boolean);
begin
  if AActive then
  begin
    APanel.Color := UI_COLOR_PRIMARY_SOFT;
    AEdit.Color := UI_COLOR_PRIMARY_SOFT;
  end
  else
  begin
    APanel.Color := clWhite;
    AEdit.Color := clWhite;
  end;
end;

procedure TTaskEntryForm.UpdateInputFocus;
begin
  SetInputFocusState(pnlTitleInput, edtTitle, edtTitle.Focused);
  SetInputFocusState(pnlPriorityInput, edtPriority, edtPriority.Focused);
end;

procedure TTaskEntryForm.ApplySaving(const ASaving: Boolean);
begin
  edtTitle.Enabled := not ASaving;
  edtPriority.Enabled := not ASaving;
  btnSave.Enabled := not ASaving;
  btnCancel.Enabled := not ASaving;
  btnClose.Enabled := not ASaving;
  if ASaving then
  begin
    btnSave.Caption := 'Salvando...';
    lblSaving.Caption := 'Salvando tarefa...';
    Screen.Cursor := crHourGlass;
  end
  else
  begin
    btnSave.Caption := 'Salvar tarefa';
    lblSaving.Caption := '';
    Screen.Cursor := crDefault;
  end;
  UpdateInputFocus;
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
  UpdateInputFocus;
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
