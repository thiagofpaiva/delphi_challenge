object ConfirmForm: TTaskConfirmForm
  Left = 0
  Top = 0
  BorderStyle = bsNone
  Caption = 'Excluir tarefa'
  ClientHeight = 252
  ClientWidth = 520
  Color = clWhite
  Font.Charset = DEFAULT_CHARSET
  Font.Color = 3350551
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  KeyPreview = True
  Position = poMainFormCenter
  OnKeyDown = FormKeyDown
  OnPaint = FormPaint
  OnShow = FormShow
  object pnlHeader: TPanel
    Left = 0
    Top = 0
    Width = 520
    Height = 64
    Align = alTop
    BevelOuter = bvNone
    Color = clWhite
    ParentBackground = False
    TabOrder = 0
    object lblTitle: TUiText
      Transparent = False
      Color = clWhite
      Left = 28
      Top = 18
      Width = 400
      Height = 29
      Caption = 'Excluir tarefa'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 3350551
      Font.Height = -19
      Font.Name = 'Segoe UI'
      Font.Style = [fsBold]
      ParentFont = False
    end
  end
  object pnlButtons: TPanel
    Left = 0
    Top = 180
    Width = 520
    Height = 72
    Align = alBottom
    BevelOuter = bvNone
    Color = clWhite
    ParentBackground = False
    TabOrder = 2
    object pnlDivider: TPanel
      Left = 0
      Top = 0
      Width = 520
      Height = 1
      Align = alTop
      BevelOuter = bvNone
      Color = 15788258
      ParentBackground = False
      TabOrder = 0
    end
    object btnCancel: TFlatButton
      Left = 188
      Top = 17
      Width = 120
      Height = 38
      Anchors = [akTop, akRight]
      Caption = 'Cancelar'
      ButtonStyle = fbsSecondary
      Color = clWhite
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 3350551
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
      TabOrder = 0
      OnClick = btnCancelClick
    end
    object btnConfirm: TFlatButton
      Left = 320
      Top = 17
      Width = 172
      Height = 38
      Anchors = [akTop, akRight]
      Caption = 'Excluir tarefa'
      ButtonStyle = fbsDanger
      ButtonIcon = ikTrash
      Color = clWhite
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 3350551
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
      TabOrder = 1
      OnClick = btnConfirmClick
    end
  end
  object pnlBody: TPanel
    Left = 0
    Top = 64
    Width = 520
    Height = 116
    Align = alClient
    BevelOuter = bvNone
    Color = clWhite
    ParentBackground = False
    TabOrder = 1
    object lblMessage: TUiText
      Transparent = False
      Color = clWhite
      Left = 28
      Top = 8
      Width = 464
      Height = 88
      AutoSize = False
      Caption = ''
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 3350551
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
  end
end
