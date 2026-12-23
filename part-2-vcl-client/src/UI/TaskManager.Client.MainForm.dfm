object TaskListForm: TTaskListForm
  Left = 0
  Top = 0
  Caption = 'Task Manager - Gerenciamento de tarefas'
  ClientHeight = 720
  ClientWidth = 1040
  Color = 16513013
  Constraints.MinHeight = 700
  Constraints.MinWidth = 900
  Font.Charset = DEFAULT_CHARSET
  Font.Color = 3350551
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  KeyPreview = True
  Position = poScreenCenter
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  OnKeyDown = FormKeyDown
  OnResize = FormResize
  OnShow = FormShow
  object pnlHeader: TPanel
    Left = 0
    Top = 0
    Width = 1040
    Height = 88
    Align = alTop
    BevelOuter = bvNone
    Color = 16513013
    ParentBackground = False
    TabOrder = 0
    object iconApp: TImage
      AutoSize = False
      Stretch = True
      Transparent = True
      Left = 24
      Top = 20
      Width = 44
      Height = 44
    end
    object lblTitle: TLabel
      Transparent = True
      Left = 80
      Top = 15
      Width = 220
      Height = 29
      Caption = 'Task Manager'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 3350551
      Font.Height = -21
      Font.Name = 'Segoe UI'
      Font.Style = [fsBold]
      ParentFont = False
    end
    object lblSubtitle: TLabel
      Transparent = True
      Left = 82
      Top = 46
      Width = 220
      Height = 17
      Caption = 'Gerenciamento de tarefas'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 6903111
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
    object lblConnectionStatus: TStaticText
      Transparent = False
      Color = 16513013
      Left = 786
      Top = 18
      Width = 190
      Height = 20
      Anchors = [akTop, akRight]
      Alignment = taRightJustify
      AutoSize = False
      Caption = 'Carregando...'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 9139300
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = [fsBold]
      ParentFont = False
    end
    object iconConnection: TImage
      AutoSize = False
      Stretch = True
      Transparent = True
      Left = 998
      Top = 19
      Width = 18
      Height = 18
      Anchors = [akTop, akRight]
    end
    object lblConnection: TStaticText
      Transparent = False
      Color = 16513013
      Left = 480
      Top = 45
      Width = 530
      Height = 17
      Anchors = [akTop, akRight]
      Alignment = taRightJustify
      AutoSize = False
      Caption = 'Servi'#231'o: http://127.0.0.1:8080/api/v1'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 6903111
      Font.Height = -11
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
  end
  object pnlStatsArea: TPanel
    Left = 0
    Top = 88
    Width = 1040
    Height = 128
    Align = alTop
    BevelOuter = bvNone
    Color = 16513013
    ParentBackground = False
    TabOrder = 1
    object cardTotal: TPanel
      Left = 24
      Top = 6
      Width = 321
      Height = 116
      BevelOuter = bvNone
      Color = clWhite
      TabOrder = 0
      BorderStyle = bsSingle
      object iconTotal: TImage
        AutoSize = False
        Stretch = True
        Transparent = True
        Left = 18
        Top = 16
        Width = 26
        Height = 24
      end
      object lblCardTotalValue: TStaticText
        Transparent = False
        Color = clWhite
        Left = 18
        Top = 44
        Width = 285
        Height = 38
        AutoSize = False
        Caption = #8212
        Font.Charset = DEFAULT_CHARSET
        Font.Color = 3350551
        Font.Height = -27
        Font.Name = 'Segoe UI'
        Font.Style = [fsBold]
        ParentFont = False
      end
      object lblCardTotalCaption: TLabel
        Transparent = True
        Left = 19
        Top = 86
        Width = 180
        Height = 16
        Caption = 'Total de tarefas'
        Font.Charset = DEFAULT_CHARSET
        Font.Color = 9139300
        Font.Height = -12
        Font.Name = 'Segoe UI'
        Font.Style = []
        ParentFont = False
      end
    end
    object cardAverage: TPanel
      Left = 359
      Top = 6
      Width = 321
      Height = 116
      BevelOuter = bvNone
      Color = clWhite
      TabOrder = 1
      BorderStyle = bsSingle
      object iconAverage: TImage
        AutoSize = False
        Stretch = True
        Transparent = True
        Left = 18
        Top = 16
        Width = 26
        Height = 24
      end
      object lblCardAverageValue: TStaticText
        Transparent = False
        Color = clWhite
        Left = 18
        Top = 42
        Width = 285
        Height = 42
        AutoSize = False
        Caption = #8212
        Font.Charset = DEFAULT_CHARSET
        Font.Color = 3350551
        Font.Height = -27
        Font.Name = 'Segoe UI'
        Font.Style = [fsBold]
        ParentFont = False
      end
      object lblCardAverageCaption: TLabel
        Transparent = True
        Left = 19
        Top = 86
        Width = 180
        Height = 16
        Caption = 'Prioridade m'#233'dia'
        Font.Charset = DEFAULT_CHARSET
        Font.Color = 9139300
        Font.Height = -12
        Font.Name = 'Segoe UI'
        Font.Style = []
        ParentFont = False
      end
    end
    object cardRecent: TPanel
      Left = 694
      Top = 6
      Width = 322
      Height = 116
      BevelOuter = bvNone
      Color = clWhite
      TabOrder = 2
      BorderStyle = bsSingle
      object iconRecent: TImage
        AutoSize = False
        Stretch = True
        Transparent = True
        Left = 18
        Top = 16
        Width = 26
        Height = 24
      end
      object lblCardRecentValue: TStaticText
        Transparent = False
        Color = clWhite
        Left = 18
        Top = 44
        Width = 286
        Height = 38
        AutoSize = False
        Caption = #8212
        Font.Charset = DEFAULT_CHARSET
        Font.Color = 3350551
        Font.Height = -27
        Font.Name = 'Segoe UI'
        Font.Style = [fsBold]
        ParentFont = False
      end
      object lblCardRecentCaption: TLabel
        Transparent = True
        Left = 19
        Top = 86
        Width = 200
        Height = 16
        Caption = 'Conclu'#237'das em 7 dias'
        Font.Charset = DEFAULT_CHARSET
        Font.Color = 9139300
        Font.Height = -12
        Font.Name = 'Segoe UI'
        Font.Style = []
        ParentFont = False
      end
    end
  end
  object pnlStatsError: TPanel
    Left = 0
    Top = 216
    Width = 1040
    Height = 74
    Align = alTop
    BevelOuter = bvNone
    Color = 16513013
    ParentBackground = False
    TabOrder = 2
    Visible = False
    object cardStatsError: TPanel
      Left = 24
      Top = 2
      Width = 992
      Height = 68
      Anchors = [akLeft, akTop, akRight]
      BevelOuter = bvNone
      Color = 15921918
      TabOrder = 0
      object lblStatsError: TStaticText
        Transparent = False
        Color = 15921918
        Left = 16
        Top = 6
        Width = 792
        Height = 56
        Anchors = [akLeft, akTop, akRight]
        AutoSize = False
        Caption = ''
        Font.Charset = DEFAULT_CHARSET
        Font.Color = 1842361
        Font.Height = -12
        Font.Name = 'Segoe UI'
        Font.Style = []
        ParentFont = False
      end
      object btnStatsRetry: TButton
        Left = 816
        Top = 17
        Width = 160
        Height = 34
        Anchors = [akTop, akRight]
        Caption = 'Tentar novamente'
        Font.Charset = DEFAULT_CHARSET
        Font.Color = 3350551
        Font.Height = -12
        Font.Name = 'Segoe UI'
        Font.Style = []
        ParentFont = False
        TabOrder = 0
        OnClick = btnStatsRetryClick
      end
    end
  end
  object sbStatus: TStatusBar
    Left = 0
    Top = 696
    Width = 1040
    Height = 24
    Align = alBottom
    Color = 16381425
    SimplePanel = True
    SimpleText = 'Pronto'
    SizeGrip = False
  end
  object pnlBodyHost: TPanel
    Left = 0
    Top = 282
    Width = 1040
    Height = 414
    Align = alClient
    BevelOuter = bvNone
    Color = 16513013
    ParentBackground = False
    TabOrder = 3
    object pnlContent: TPanel
      Left = 24
      Top = 6
      Width = 992
      Height = 462
      BevelOuter = bvNone
      Color = clWhite
      TabOrder = 0
      object pnlToolbar: TPanel
        Left = 8
        Top = 8
        Width = 976
        Height = 54
        BevelOuter = bvNone
        Color = clWhite
        ParentBackground = False
        TabOrder = 0
        object lblSectionTitle: TLabel
          Transparent = True
          Left = 18
          Top = 16
          Width = 220
          Height = 23
          Caption = 'Minhas tarefas'
          Font.Charset = DEFAULT_CHARSET
          Font.Color = 3350551
          Font.Height = -18
          Font.Name = 'Segoe UI'
          Font.Style = [fsBold]
          ParentFont = False
        end
        object btnNewTask: TButton
          Left = 810
          Top = 10
          Width = 148
          Height = 34
          Anchors = [akTop, akRight]
          Caption = 'Nova tarefa'
          Font.Charset = DEFAULT_CHARSET
          Font.Color = 3350551
          Font.Height = -12
          Font.Name = 'Segoe UI'
          Font.Style = []
          ParentFont = False
          TabOrder = 0
          OnClick = btnNewTaskClick
        end
        object btnRefresh: TButton
          Left = 700
          Top = 10
          Width = 100
          Height = 34
          Anchors = [akTop, akRight]
          Caption = 'Atualizar'
          Font.Charset = DEFAULT_CHARSET
          Font.Color = 3350551
          Font.Height = -12
          Font.Name = 'Segoe UI'
          Font.Style = []
          ParentFont = False
          Hint = 'Atualizar (F5)'
          ParentShowHint = False
          ShowHint = True
          TabOrder = 1
          OnClick = btnRefreshClick
        end
        object btnStatistics: TButton
          Left = 548
          Top = 10
          Width = 142
          Height = 34
          Anchors = [akTop, akRight]
          Caption = 'Ver estat'#237'sticas'
          Font.Charset = DEFAULT_CHARSET
          Font.Color = 3350551
          Font.Height = -12
          Font.Name = 'Segoe UI'
          Font.Style = []
          ParentFont = False
          Hint = 'Abrir relat'#243'rio detalhado de estat'#237'sticas'
          ParentShowHint = False
          ShowHint = True
          TabOrder = 2
          OnClick = btnStatisticsClick
        end
      end
      object pnlActions: TPanel
        Left = 8
        Top = 62
        Width = 976
        Height = 46
        BevelOuter = bvNone
        Color = clWhite
        ParentBackground = False
        TabOrder = 1
        object btnComplete: TButton
          Left = 18
          Top = 6
          Width = 162
          Height = 34
          Caption = 'Concluir tarefa'
          Enabled = False
          Font.Charset = DEFAULT_CHARSET
          Font.Color = 3350551
          Font.Height = -12
          Font.Name = 'Segoe UI'
          Font.Style = []
          ParentFont = False
          TabOrder = 0
          OnClick = btnCompleteClick
        end
        object btnReopen: TButton
          Left = 190
          Top = 6
          Width = 162
          Height = 34
          Caption = 'Reabrir tarefa'
          Enabled = False
          Font.Charset = DEFAULT_CHARSET
          Font.Color = 3350551
          Font.Height = -12
          Font.Name = 'Segoe UI'
          Font.Style = []
          ParentFont = False
          TabOrder = 1
          OnClick = btnReopenClick
        end
        object btnDelete: TButton
          Left = 362
          Top = 6
          Width = 142
          Height = 34
          Caption = 'Excluir tarefa'
          Enabled = False
          Font.Charset = DEFAULT_CHARSET
          Font.Color = 3350551
          Font.Height = -12
          Font.Name = 'Segoe UI'
          Font.Style = []
          ParentFont = False
          TabOrder = 2
          OnClick = btnDeleteClick
        end
      end
      object pnlFeedback: TPanel
        Left = 8
        Top = 108
        Width = 976
        Height = 110
        BevelOuter = bvNone
        Color = clWhite
        ParentBackground = False
        TabOrder = 2
        Visible = False
        object cardFeedback: TPanel
          Left = 8
          Top = 4
          Width = 960
          Height = 102
          Anchors = [akLeft, akTop, akRight, akBottom]
          BevelOuter = bvNone
          Color = 15921918
          TabOrder = 0
          object lblFeedbackTitle: TStaticText
            Transparent = False
            Color = 15921918
            Left = 16
            Top = 10
            Width = 600
            Height = 18
            AutoSize = False
            Caption = ''
            Font.Charset = DEFAULT_CHARSET
            Font.Color = 1842361
            Font.Height = -13
            Font.Name = 'Segoe UI'
            Font.Style = [fsBold]
            ParentFont = False
          end
          object lblFeedbackMessage: TStaticText
            Transparent = False
            Color = 15921918
            Left = 16
            Top = 30
            Width = 610
            Height = 68
            Anchors = [akLeft, akTop, akRight]
            AutoSize = False
            Caption = ''
            Font.Charset = DEFAULT_CHARSET
            Font.Color = 1842361
            Font.Height = -12
            Font.Name = 'Segoe UI'
            Font.Style = []
            ParentFont = False
          end
          object btnFeedbackRetry: TButton
            Left = 622
            Top = 34
            Width = 160
            Height = 34
            Anchors = [akTop, akRight]
            Caption = 'Tentar novamente'
            Font.Charset = DEFAULT_CHARSET
            Font.Color = 3350551
            Font.Height = -12
            Font.Name = 'Segoe UI'
            Font.Style = []
            ParentFont = False
            TabOrder = 0
            OnClick = btnFeedbackRetryClick
          end
          object btnFeedbackRefresh: TButton
            Left = 792
            Top = 34
            Width = 150
            Height = 34
            Anchors = [akTop, akRight]
            Caption = 'Atualizar lista'
            Font.Charset = DEFAULT_CHARSET
            Font.Color = 3350551
            Font.Height = -12
            Font.Name = 'Segoe UI'
            Font.Style = []
            ParentFont = False
            TabOrder = 1
            OnClick = btnFeedbackRefreshClick
          end
        end
      end
      object pnlTableArea: TPanel
        Left = 8
        Top = 108
        Width = 976
        Height = 346
        BevelOuter = bvNone
        Color = clWhite
        ParentBackground = False
        TabOrder = 3
        object pnlTableHeader: TPanel
          Left = 14
          Top = 0
          Width = 948
          Height = 38
          BevelOuter = bvNone
          Color = 16381425
          ParentBackground = False
          TabOrder = 0
          object lblColId: TLabel
            Transparent = True
            Left = 14
            Top = 11
            Width = 30
            Height = 15
            Caption = 'ID'
            Font.Charset = DEFAULT_CHARSET
            Font.Color = 6903111
            Font.Height = -11
            Font.Name = 'Segoe UI'
            Font.Style = [fsBold]
            ParentFont = False
          end
          object lblColTitle: TLabel
            Transparent = True
            Left = 76
            Top = 11
            Width = 120
            Height = 15
            Caption = 'Tarefa'
            Font.Charset = DEFAULT_CHARSET
            Font.Color = 6903111
            Font.Height = -11
            Font.Name = 'Segoe UI'
            Font.Style = [fsBold]
            ParentFont = False
          end
          object lblColPriority: TLabel
            Transparent = True
            Left = 400
            Top = 11
            Width = 120
            Height = 15
            Caption = 'Prioridade'
            Font.Charset = DEFAULT_CHARSET
            Font.Color = 6903111
            Font.Height = -11
            Font.Name = 'Segoe UI'
            Font.Style = [fsBold]
            ParentFont = False
          end
          object lblColStatus: TLabel
            Transparent = True
            Left = 700
            Top = 11
            Width = 120
            Height = 15
            Caption = 'Status'
            Font.Charset = DEFAULT_CHARSET
            Font.Color = 6903111
            Font.Height = -11
            Font.Name = 'Segoe UI'
            Font.Style = [fsBold]
            ParentFont = False
          end
        end
        object pnlTableBody: TPanel
          Left = 14
          Top = 38
          Width = 948
          Height = 298
          BevelOuter = bvNone
          Color = clWhite
          ParentBackground = False
          TabOrder = 1
          object lvTasks: TListView
            Left = 0
            Top = 0
            Width = 948
            Height = 298
            Align = alClient
            BorderStyle = bsNone
            Color = clWhite
            Columns = <
              item
                Caption = 'ID'
                Width = 64
              end
              item
                Caption = 'Tarefa'
                Width = 624
              end
              item
                Caption = 'Prioridade'
                Width = 130
              end
              item
                Caption = 'Status'
                Width = 130
              end>
            Font.Charset = DEFAULT_CHARSET
            Font.Color = 3350551
            Font.Height = -12
            Font.Name = 'Segoe UI'
            Font.Style = []
            MultiSelect = False
            OwnerDraw = True
            ReadOnly = True
            RowSelect = True
            ShowColumnHeaders = False
            TabOrder = 0
            ViewStyle = vsReport
            OnCustomDrawItem = lvTasksCustomDrawItem
            OnCustomDrawSubItem = lvTasksCustomDrawSubItem
            OnResize = lvTasksResize
            OnSelectItem = lvTasksSelectItem
          end
          object pnlState: TPanel
            Left = 0
            Top = 0
            Width = 948
            Height = 298
            Align = alClient
            BevelOuter = bvNone
            Color = clWhite
            ParentBackground = False
            TabOrder = 1
            OnResize = pnlStateResize
            object pnlStateBox: TPanel
              Left = 234
              Top = 44
              Width = 480
              Height = 162
              BevelOuter = bvNone
              Color = clWhite
              ParentBackground = False
              TabOrder = 0
              object iconState: TImage
                AutoSize = False
                Stretch = True
                Transparent = True
                Left = 224
                Top = 0
                Width = 32
                Height = 32
              end
              object lblStateTitle: TStaticText
                Transparent = False
                Color = clWhite
                Left = 0
                Top = 34
                Width = 480
                Height = 24
                Alignment = taCenter
                AutoSize = False
                Caption = 'Carregando tarefas...'
                Font.Charset = DEFAULT_CHARSET
                Font.Color = 3350551
                Font.Height = -17
                Font.Name = 'Segoe UI'
                Font.Style = [fsBold]
                ParentFont = False
              end
              object lblStateMessage: TStaticText
                Transparent = False
                Color = clWhite
                Left = 10
                Top = 58
                Width = 460
                Height = 66
                Alignment = taCenter
                AutoSize = False
                Caption = 'Aguarde a resposta do servi'#231'o.'
                Font.Charset = DEFAULT_CHARSET
                Font.Color = 9139300
                Font.Height = -12
                Font.Name = 'Segoe UI'
                Font.Style = []
                ParentFont = False
              end
              object btnStateAction: TButton
                Left = 155
                Top = 126
                Width = 170
                Height = 32
                Caption = 'Tentar novamente'
                Font.Charset = DEFAULT_CHARSET
                Font.Color = 3350551
                Font.Height = -12
                Font.Name = 'Segoe UI'
                Font.Style = []
                ParentFont = False
                TabOrder = 0
                Visible = False
                OnClick = btnStateActionClick
              end
            end
          end
        end
      end
    end
  end
end
