object TaskEntryForm: TTaskEntryForm
  Left = 0
  Top = 0
  BorderStyle = bsDialog
  Caption = 'Nova tarefa'
  ClientHeight = 500
  ClientWidth = 600
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poMainFormCenter
  OnCloseQuery = FormCloseQuery
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  OnShow = FormShow
  object pnlHeader: TPanel
    Left = 0
    Top = 0
    Width = 600
    Height = 88
    Align = alTop
    BevelOuter = bvNone
    Color = clWindow
    ParentBackground = False
    TabOrder = 0
    object lblTitle: TLabel
      Left = 24
      Top = 12
      Width = 140
      Height = 31
      Caption = 'Nova tarefa'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -24
      Font.Name = 'Segoe UI'
      Font.Style = [fsBold]
      ParentFont = False
    end
    object lblSubtitle: TLabel
      Left = 26
      Top = 46
      Width = 540
      Height = 32
      AutoSize = False
      Caption = 
        'Informe o t'#237'tulo e a prioridade. A tarefa ser'#225' criada como p' +
        'endente.'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
      WordWrap = True
    end
  end
  object pnlDivider: TPanel
    Left = 0
    Top = 88
    Width = 600
    Height = 1
    Align = alTop
    BevelOuter = bvNone
    Color = clBtnShadow
    ParentBackground = False
    TabOrder = 1
  end
  object pnlButtons: TPanel
    Left = 0
    Top = 436
    Width = 600
    Height = 64
    Align = alBottom
    BevelOuter = bvNone
    Color = clWindow
    ParentBackground = False
    TabOrder = 2
    object lblSaving: TLabel
      Left = 24
      Top = 25
      Width = 200
      Height = 15
      Caption = ''
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clGrayText
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
    object btnSave: TButton
      Left = 382
      Top = 16
      Width = 96
      Height = 34
      Anchors = [akTop, akRight]
      Caption = '&Salvar'
      Default = True
      TabOrder = 0
      OnClick = btnSaveClick
    end
    object btnCancel: TButton
      Left = 488
      Top = 16
      Width = 90
      Height = 34
      Anchors = [akTop, akRight]
      Cancel = True
      Caption = 'Cancelar'
      TabOrder = 1
      OnClick = btnCancelClick
    end
  end
  object pnlBody: TPanel
    Left = 0
    Top = 89
    Width = 600
    Height = 347
    Align = alClient
    BevelOuter = bvNone
    Color = clWindow
    ParentBackground = False
    TabOrder = 3
    object lblTitleCaption: TLabel
      Left = 24
      Top = 18
      Width = 76
      Height = 17
      Caption = '&T'#237'tulo *'
      FocusControl = edtTitle
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -13
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
    object edtTitle: TEdit
      Left = 24
      Top = 38
      Width = 552
      Height = 27
      Anchors = [akLeft, akTop, akRight]
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -13
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
      TabOrder = 0
    end
    object lblTitleHint: TLabel
      Left = 24
      Top = 69
      Width = 340
      Height = 14
      Caption = 'De 1 a 200 caracteres, sem caracteres de controle.'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clGrayText
      Font.Height = -11
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
    object lblTitleError: TLabel
      Left = 24
      Top = 87
      Width = 552
      Height = 34
      AutoSize = False
      Caption = ''
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clMaroon
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
      Visible = False
      WordWrap = True
    end
    object lblPriorityCaption: TLabel
      Left = 24
      Top = 126
      Width = 104
      Height = 17
      Caption = '&Prioridade *'
      FocusControl = edtPriority
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -13
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
    object edtPriority: TEdit
      Left = 24
      Top = 146
      Width = 200
      Height = 27
      Anchors = [akLeft, akTop]
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -13
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
      TabOrder = 1
    end
    object lblPriorityHint: TLabel
      Left = 24
      Top = 177
      Width = 250
      Height = 14
      Caption = 'N'#250'mero inteiro entre 0 e 2147483647.'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clGrayText
      Font.Height = -11
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
    object lblPriorityError: TLabel
      Left = 24
      Top = 195
      Width = 552
      Height = 34
      AutoSize = False
      Caption = ''
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clMaroon
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
      Visible = False
      WordWrap = True
    end
    object lblStatusCaption: TLabel
      Left = 24
      Top = 242
      Width = 88
      Height = 15
      Caption = 'Status inicial:'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clGrayText
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
    object lblStatusValue: TLabel
      Left = 122
      Top = 242
      Width = 230
      Height = 15
      Caption = 'Pendente (definido pelo servi'#231'o)'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
    object lblGeneralError: TLabel
      Left = 24
      Top = 276
      Width = 552
      Height = 56
      AutoSize = False
      Caption = ''
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clMaroon
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
      Visible = False
      WordWrap = True
    end
  end
end
