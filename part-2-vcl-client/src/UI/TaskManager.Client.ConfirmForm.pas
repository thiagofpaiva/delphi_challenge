/// <summary>
///   Themed modal confirmation dialog used before deleting a task. Replaces
///   the native MessageDlg (gray/system captions) with the same visual language
///   as the entry and statistics dialogs while preserving the destructive
///   confirmation contract.
/// </summary>
unit TaskManager.Client.ConfirmForm;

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
  TaskManager.Client.Ui.Controls;

type
  TTaskConfirmForm = class(TForm)
    pnlHeader: TPanel;
    lblTitle: TStaticText;
    pnlBody: TPanel;
    lblMessage: TStaticText;
    pnlButtons: TPanel;
    pnlDivider: TPanel;
    btnCancel: TButton;
    btnConfirm: TButton;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word;
      Shift: TShiftState);
    procedure FormPaint(Sender: TObject);
    procedure btnCancelClick(Sender: TObject);
    procedure btnConfirmClick(Sender: TObject);
  private
    FButtonImages: TImageList;
  public
    function ConfirmDelete(const ATaskId: Integer;
      const ATitle: string): Boolean;
  end;

var
  ConfirmForm: TTaskConfirmForm;

implementation

{$R *.dfm}

procedure TTaskConfirmForm.FormCreate(Sender: TObject);
begin
  FButtonImages := TImageList.Create(Self);
  UiInitIconImageList(FButtonImages, 16, UI_COLOR_TEXT);
  btnCancel.Font.Color := UI_COLOR_TEXT;
  btnConfirm.Font.Color := UI_COLOR_RED_TEXT;
  btnConfirm.Images := FButtonImages;
  btnConfirm.ImageIndex := UiIconImageIndex(ikTrash);
end;

function TTaskConfirmForm.ConfirmDelete(const ATaskId: Integer;
  const ATitle: string): Boolean;
begin
  lblTitle.Caption := 'Excluir tarefa';
  lblMessage.Caption := Format(
    'Excluir a tarefa #%d "%s"? Esta ação não pode ser desfeita.',
    [ATaskId, ATitle]);
  ModalResult := mrNone;
  Result := ShowModal = mrYes;
end;

procedure TTaskConfirmForm.FormShow(Sender: TObject);
begin
  if btnCancel.CanFocus then
    btnCancel.SetFocus;
end;

procedure TTaskConfirmForm.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if Key = VK_ESCAPE then
  begin
    ModalResult := mrNo;
    Key := 0;
  end;
end;

procedure TTaskConfirmForm.FormPaint(Sender: TObject);
begin
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Color := UI_COLOR_CARD_BORDER;
  Canvas.Pen.Width := Max(1, UiScaleFor(Self, 1));
  Canvas.Brush.Style := bsClear;
  Canvas.Rectangle(0, 0, ClientWidth, ClientHeight);
end;

procedure TTaskConfirmForm.btnCancelClick(Sender: TObject);
begin
  ModalResult := mrNo;
end;

procedure TTaskConfirmForm.btnConfirmClick(Sender: TObject);
begin
  ModalResult := mrYes;
end;

end.
