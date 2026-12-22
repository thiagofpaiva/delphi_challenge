object TaskListForm: TTaskListForm
  Left = 0
  Top = 0
  Caption = 'Tarefas'
  ClientHeight = 640
  ClientWidth = 980
  Color = clBtnFace
  Constraints.MinHeight = 520
  Constraints.MinWidth = 860
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  KeyPreview = True
  Position = poScreenCenter
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  OnKeyDown = FormKeyDown
  OnShow = FormShow
  object pnlHeader: TPanel
    Left = 0
    Top = 0
    Width = 980
    Height = 88
    Align = alTop
    BevelOuter = bvNone
    Color = clWindow
    ParentBackground = False
    TabOrder = 0
    object lblTitle: TLabel
      Left = 20
      Top = 10
      Width = 90
      Height = 31
      Caption = 'Tarefas'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -24
      Font.Name = 'Segoe UI'
      Font.Style = [fsBold]
      ParentFont = False
    end
    object lblSubtitle: TLabel
      Left = 22
      Top = 42
      Width = 190
      Height = 15
      Caption = 'Lista de tarefas do servi'#231'o'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
    object lblConnection: TLabel
      Left = 22
      Top = 62
      Width = 420
      Height = 15
      Caption = 'Servi'#231'o: http://127.0.0.1:8080/api/v1'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clGrayText
      Font.Height = -11
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
    object btnRefresh: TButton
      Left = 630
      Top = 26
      Width = 150
      Height = 36
      Anchors = [akTop, akRight]
      Caption = '&Atualizar (F5)'
      TabOrder = 0
      OnClick = btnRefreshClick
    end
    object btnNewTask: TButton
      Left = 790
      Top = 26
      Width = 170
      Height = 36
      Anchors = [akTop, akRight]
      Caption = '&Nova tarefa (Ctrl+N)'
      TabOrder = 1
      OnClick = btnNewTaskClick
    end
  end
  object pnlDivider: TPanel
    Left = 0
    Top = 88
    Width = 980
    Height = 1
    Align = alTop
    BevelOuter = bvNone
    Color = clBtnShadow
    ParentBackground = False
    TabOrder = 1
  end
  object sbStatus: TStatusBar
    Left = 0
    Top = 621
    Width = 980
    Height = 19
    Panels = <>
    SimplePanel = True
    SimpleText = 'Pronto'
  end
  object pnlContent: TPanel
    Left = 0
    Top = 89
    Width = 980
    Height = 532
    Align = alClient
    BevelOuter = bvNone
    Color = clWindow
    ParentBackground = False
    TabOrder = 2
    object pnlActions: TPanel
      Left = 0
      Top = 0
      Width = 980
      Height = 52
      Align = alTop
      BevelOuter = bvNone
      Color = clWindow
      ParentBackground = False
      TabOrder = 0
      object btnComplete: TButton
        Left = 20
        Top = 10
        Width = 170
        Height = 32
        Caption = '&Concluir tarefa'
        Enabled = False
        TabOrder = 0
        OnClick = btnCompleteClick
      end
      object btnReopen: TButton
        Left = 200
        Top = 10
        Width = 160
        Height = 32
        Caption = '&Reabrir tarefa'
        Enabled = False
        TabOrder = 1
        OnClick = btnReopenClick
      end
      object btnDelete: TButton
        Left = 370
        Top = 10
        Width = 150
        Height = 32
        Caption = '&Excluir tarefa'
        Enabled = False
        TabOrder = 2
        OnClick = btnDeleteClick
      end
      object btnStatistics: TButton
        Left = 800
        Top = 10
        Width = 160
        Height = 32
        Anchors = [akTop, akRight]
        Caption = '&Ver estat'#237'sticas'
        Enabled = False
        TabOrder = 3
        OnClick = btnStatisticsClick
      end
    end
    object pnlFeedback: TPanel
      Left = 0
      Top = 52
      Width = 980
      Height = 100
      Align = alTop
      BevelOuter = bvNone
      Color = clInfoBk
      ParentBackground = False
      TabOrder = 1
      Visible = False
      object lblFeedbackTitle: TLabel
        Left = 20
        Top = 10
        Width = 940
        Height = 18
        Anchors = [akLeft, akTop, akRight]
        AutoSize = False
        Caption = ''
        Font.Charset = DEFAULT_CHARSET
        Font.Color = clWindowText
        Font.Height = -13
        Font.Name = 'Segoe UI'
        Font.Style = [fsBold]
        ParentFont = False
      end
      object lblFeedbackMessage: TLabel
        Left = 20
        Top = 30
        Width = 940
        Height = 30
        Anchors = [akLeft, akTop, akRight]
        AutoSize = False
        Caption = ''
        Font.Charset = DEFAULT_CHARSET
        Font.Color = clWindowText
        Font.Height = -12
        Font.Name = 'Segoe UI'
        Font.Style = []
        ParentFont = False
        WordWrap = True
      end
      object btnFeedbackRetry: TButton
        Left = 670
        Top = 64
        Width = 130
        Height = 30
        Anchors = [akTop, akRight]
        Caption = 'Tentar novamente'
        TabOrder = 0
        OnClick = btnFeedbackRetryClick
      end
      object btnFeedbackRefresh: TButton
        Left = 810
        Top = 64
        Width = 150
        Height = 30
        Anchors = [akTop, akRight]
        Caption = 'Atualizar lista'
        TabOrder = 1
        OnClick = btnFeedbackRefreshClick
      end
    end
    object lvTasks: TListView
      Left = 0
      Top = 52
      Width = 980
      Height = 480
      Align = alClient
      Columns = <
        item
          Caption = 'ID'
          Width = 70
        end
        item
          Caption = 'T'#237'tulo'
          Width = 600
        end
        item
          Alignment = taRightJustify
          Caption = 'Prioridade'
          Width = 110
        end
        item
          Caption = 'Status'
          Width = 140
        end>
      MultiSelect = False
      ReadOnly = True
      RowSelect = True
      TabOrder = 2
      ViewStyle = vsReport
      OnResize = lvTasksResize
      OnSelectItem = lvTasksSelectItem
    end
    object pnlState: TPanel
      Left = 0
      Top = 52
      Width = 980
      Height = 480
      Align = alClient
      BevelOuter = bvNone
      Color = clWindow
      ParentBackground = False
      TabOrder = 3
      OnResize = pnlStateResize
      object pnlStateBox: TPanel
        Left = 210
        Top = 165
        Width = 560
        Height = 150
        BevelOuter = bvNone
        Color = clWindow
        ParentBackground = False
        TabOrder = 0
        object lblStateTitle: TLabel
          Left = 0
          Top = 0
          Width = 560
          Height = 28
          Alignment = taCenter
          AutoSize = False
          Caption = 'Carregando tarefas...'
          Font.Charset = DEFAULT_CHARSET
          Font.Color = clWindowText
          Font.Height = -17
          Font.Name = 'Segoe UI'
          Font.Style = [fsBold]
          ParentFont = False
          WordWrap = True
        end
        object lblStateMessage: TLabel
          Left = 0
          Top = 38
          Width = 560
          Height = 52
          Alignment = taCenter
          AutoSize = False
          Caption = 'Aguarde a resposta do servi'#231'o.'
          Font.Charset = DEFAULT_CHARSET
          Font.Color = clGrayText
          Font.Height = -12
          Font.Name = 'Segoe UI'
          Font.Style = []
          ParentFont = False
          WordWrap = True
        end
        object btnStateAction: TButton
          Left = 190
          Top = 108
          Width = 180
          Height = 34
          Caption = 'Tentar novamente'
          TabOrder = 0
          Visible = False
          OnClick = btnStateActionClick
        end
      end
    end
  end
end
