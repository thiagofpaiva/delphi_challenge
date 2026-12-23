object TaskEntryForm: TTaskEntryForm
  Left = 0
  Top = 0
  BorderStyle = bsNone
  Caption = 'Nova tarefa'
  ClientHeight = 548
  ClientWidth = 680
  Color = clWhite
  Font.Charset = DEFAULT_CHARSET
  Font.Color = 3350551
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  KeyPreview = True
  Position = poMainFormCenter
  OnCloseQuery = FormCloseQuery
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  OnKeyDown = FormKeyDown
  OnPaint = FormPaint
  OnShow = FormShow
  object pnlHeader: TPanel
    Left = 0
    Top = 0
    Width = 680
    Height = 104
    Align = alTop
    BevelOuter = bvNone
    Color = clWhite
    ParentBackground = False
    TabOrder = 0
    object lblTitle: TLabel
      Transparent = True
      Left = 32
      Top = 22
      Width = 220
      Height = 31
      Caption = 'Nova tarefa'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 3350551
      Font.Height = -24
      Font.Name = 'Segoe UI'
      Font.Style = [fsBold]
      ParentFont = False
    end
    object lblSubtitle: TLabel
      Transparent = True
      Left = 33
      Top = 60
      Width = 500
      Height = 17
      Caption = 'Preencha as informa'#231#245'es para cadastrar uma tarefa.'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 9139300
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
    object btnClose: TFlatButton
      Left = 622
      Top = 20
      Width = 34
      Height = 34
      Anchors = [akTop, akRight]
      Caption = ''
      AccessibleName = 'Fechar'
      ButtonStyle = fbsGhost
      ButtonIcon = ikClose
      Color = clWhite
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 3350551
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
      Hint = 'Fechar (Esc)'
      ParentShowHint = False
      ShowHint = True
      TabOrder = 3
      OnClick = btnCloseClick
    end
  end
  object pnlBody: TPanel
    Left = 0
    Top = 104
    Width = 680
    Height = 362
    Align = alClient
    BevelOuter = bvNone
    Color = clWhite
    ParentBackground = False
    TabOrder = 1
    object lblTitleCaption: TLabel
      Transparent = True
      Left = 32
      Top = 10
      Width = 90
      Height = 17
      Caption = 'T'#237'tulo *'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 3350551
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = [fsBold]
      ParentFont = False
    end
    object pnlTitleInput: TInputPanel
      Left = 32
      Top = 32
      Width = 616
      Height = 44
      Anchors = [akLeft, akTop, akRight]
      BevelOuter = bvNone
      Color = clWhite
      CardColor = clWhite
      CardBorderColor = 14800331
      CornerRadius = 8
      TabOrder = 0
      object edtTitle: TUiEdit
        Left = 14
        Top = 10
        Width = 588
        Height = 24
        Anchors = [akLeft, akTop, akRight]
        BorderStyle = bsNone
        Color = clWhite
        Font.Charset = DEFAULT_CHARSET
        Font.Color = 3350551
        Font.Height = -14
        Font.Name = 'Segoe UI'
        Font.Style = []
        ParentFont = False
        TabOrder = 0
        AccessibleName = 'T'#237'tulo'
        TextHint = 'Informe o t'#237'tulo da tarefa'
        OnChange = edtTitleChange
        OnEnter = edtTitleEnter
        OnExit = edtTitleExit
      end
    end
    object lblTitleHint: TLabel
      Transparent = True
      Left = 34
      Top = 82
      Width = 360
      Height = 15
      Caption = 'De 1 a 200 caracteres, sem caracteres de controle.'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 9139300
      Font.Height = -11
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
    object lblTitleError: TUiText
      Transparent = False
      Color = clWhite
      Left = 34
      Top = 100
      Width = 612
      Height = 30
      AutoSize = False
      Caption = ''
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 1842361
      Font.Height = -11
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
      Visible = False
    end
    object lblPriorityCaption: TLabel
      Transparent = True
      Left = 32
      Top = 140
      Width = 120
      Height = 17
      Caption = 'Prioridade *'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 3350551
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = [fsBold]
      ParentFont = False
    end
    object pnlPriorityInput: TInputPanel
      Left = 32
      Top = 164
      Width = 220
      Height = 44
      BevelOuter = bvNone
      Color = clWhite
      CardColor = clWhite
      CardBorderColor = 14800331
      CornerRadius = 8
      TabOrder = 1
      object edtPriority: TUiEdit
        Left = 14
        Top = 10
        Width = 192
        Height = 24
        BorderStyle = bsNone
        Color = clWhite
        Font.Charset = DEFAULT_CHARSET
        Font.Color = 3350551
        Font.Height = -14
        Font.Name = 'Segoe UI'
        Font.Style = []
        ParentFont = False
        TabOrder = 0
        AccessibleName = 'Prioridade'
        TextHint = 'Ex.: 3'
        OnChange = edtPriorityChange
        OnEnter = edtPriorityEnter
        OnExit = edtPriorityExit
      end
    end
    object lblPriorityHint: TLabel
      Transparent = True
      Left = 268
      Top = 178
      Width = 370
      Height = 15
      Caption = 'N'#250'mero inteiro entre 0 e 2147483647.'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 9139300
      Font.Height = -11
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
    object lblPriorityError: TUiText
      Transparent = False
      Color = clWhite
      Left = 34
      Top = 214
      Width = 612
      Height = 30
      AutoSize = False
      Caption = ''
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 1842361
      Font.Height = -11
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
      Visible = False
    end
    object pnlStatusInfo: TRoundedPanel
      Left = 32
      Top = 254
      Width = 616
      Height = 46
      BevelOuter = bvNone
      Color = clWhite
      CardColor = 16579320
      CardBorderColor = 15788258
      CornerRadius = 8
      TabOrder = 2
      object lblStatusCaption: TLabel
        Transparent = True
        Left = 16
        Top = 15
        Width = 100
        Height = 15
        Caption = 'Status inicial:'
        Font.Charset = DEFAULT_CHARSET
        Font.Color = 9139300
        Font.Height = -12
        Font.Name = 'Segoe UI'
        Font.Style = []
        ParentFont = False
      end
      object lblStatusValue: TLabel
        Transparent = True
        Left = 118
        Top = 15
        Width = 260
        Height = 15
        Caption = 'Pendente (definido pelo servi'#231'o)'
        Font.Charset = DEFAULT_CHARSET
        Font.Color = 3350551
        Font.Height = -12
        Font.Name = 'Segoe UI'
        Font.Style = [fsBold]
        ParentFont = False
      end
    end
    object lblGeneralError: TUiText
      Transparent = False
      Color = clWhite
      Left = 32
      Top = 304
      Width = 616
      Height = 52
      AutoSize = False
      Caption = ''
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 1842361
      Font.Height = -11
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
      Visible = False
    end
  end
  object pnlButtons: TPanel
    Left = 0
    Top = 466
    Width = 680
    Height = 82
    Align = alBottom
    BevelOuter = bvNone
    Color = clWhite
    ParentBackground = False
    TabOrder = 2
    object pnlDivider: TPanel
      Left = 0
      Top = 0
      Width = 680
      Height = 1
      Align = alTop
      BevelOuter = bvNone
      Color = 15788258
      ParentBackground = False
      TabOrder = 0
    end
    object lblSaving: TUiText
      Transparent = False
      Color = clWhite
      Left = 32
      Top = 32
      Width = 260
      Height = 15
      Caption = ''
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 9139300
      Font.Height = -11
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
    object btnCancel: TFlatButton
      Left = 374
      Top = 22
      Width = 112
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
      TabOrder = 1
      OnClick = btnCancelClick
    end
    object btnSave: TFlatButton
      Left = 496
      Top = 22
      Width = 152
      Height = 38
      Anchors = [akTop, akRight]
      Caption = 'Salvar tarefa'
      ButtonStyle = fbsPrimary
      ButtonIcon = ikCheck
      Color = clWhite
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWhite
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
      TabOrder = 2
      OnClick = btnSaveClick
    end
  end
end
