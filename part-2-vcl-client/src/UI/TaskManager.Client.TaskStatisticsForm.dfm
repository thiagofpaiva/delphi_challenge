object StatisticsForm: TTaskStatisticsForm
  Left = 0
  Top = 0
  BorderStyle = bsDialog
  Caption = 'Estat'#237'sticas'
  ClientHeight = 500
  ClientWidth = 620
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poMainFormCenter
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  OnShow = FormShow
  object pnlHeader: TPanel
    Left = 0
    Top = 0
    Width = 620
    Height = 88
    Align = alTop
    BevelOuter = bvNone
    Color = clWindow
    ParentBackground = False
    TabOrder = 0
    object lblTitle: TLabel
      Left = 24
      Top = 12
      Width = 190
      Height = 31
      Caption = 'Estat'#237'sticas'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -24
      Font.Name = 'Segoe UI'
      Font.Style = [fsBold]
      ParentFont = False
    end
    object lblSubtitle: TLabel
      Left = 26
      Top = 48
      Width = 420
      Height = 17
      Caption = 'Dados atuais retornados pelo servi'#231'o.'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -13
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
  end
  object pnlDivider: TPanel
    Left = 0
    Top = 88
    Width = 620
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
    Width = 620
    Height = 64
    Align = alBottom
    BevelOuter = bvNone
    Color = clWindow
    ParentBackground = False
    TabOrder = 2
    object btnClose: TButton
      Left = 496
      Top = 16
      Width = 100
      Height = 34
      Anchors = [akTop, akRight]
      Cancel = True
      Caption = 'Voltar'
      TabOrder = 0
      OnClick = btnCloseClick
    end
  end
  object pnlBody: TPanel
    Left = 0
    Top = 89
    Width = 620
    Height = 347
    Align = alClient
    BevelOuter = bvNone
    Color = clWindow
    ParentBackground = False
    TabOrder = 3
    object pnlStats: TPanel
      Left = 0
      Top = 0
      Width = 620
      Height = 347
      Align = alClient
      BevelOuter = bvNone
      Color = clWindow
      ParentBackground = False
      TabOrder = 0
      Visible = False
      object lblTotalCaption: TLabel
        Left = 32
        Top = 24
        Width = 300
        Height = 17
        Caption = 'Total de tarefas'
        Font.Charset = DEFAULT_CHARSET
        Font.Color = clGrayText
        Font.Height = -13
        Font.Name = 'Segoe UI'
        Font.Style = []
        ParentFont = False
      end
      object lblTotalValue: TLabel
        Left = 32
        Top = 46
        Width = 540
        Height = 40
        Caption = '0'
        Font.Charset = DEFAULT_CHARSET
        Font.Color = clWindowText
        Font.Height = -28
        Font.Name = 'Segoe UI'
        Font.Style = [fsBold]
        ParentFont = False
      end
      object lblAverageCaption: TLabel
        Left = 32
        Top = 108
        Width = 420
        Height = 17
        Caption = 'Prioridade m'#233'dia das tarefas pendentes'
        Font.Charset = DEFAULT_CHARSET
        Font.Color = clGrayText
        Font.Height = -13
        Font.Name = 'Segoe UI'
        Font.Style = []
        ParentFont = False
      end
      object lblAverageValue: TLabel
        Left = 32
        Top = 130
        Width = 552
        Height = 42
        AutoSize = False
        Caption = 'Indispon'#237'vel (n'#227'o h'#225' tarefas pendentes)'
        Font.Charset = DEFAULT_CHARSET
        Font.Color = clWindowText
        Font.Height = -20
        Font.Name = 'Segoe UI'
        Font.Style = [fsBold]
        ParentFont = False
        WordWrap = True
      end
      object lblRecentCaption: TLabel
        Left = 32
        Top = 194
        Width = 420
        Height = 17
        Caption = 'Conclu'#237'das nos '#250'ltimos 7 dias'
        Font.Charset = DEFAULT_CHARSET
        Font.Color = clGrayText
        Font.Height = -13
        Font.Name = 'Segoe UI'
        Font.Style = []
        ParentFont = False
      end
      object lblRecentValue: TLabel
        Left = 32
        Top = 216
        Width = 540
        Height = 40
        Caption = '0'
        Font.Charset = DEFAULT_CHARSET
        Font.Color = clWindowText
        Font.Height = -28
        Font.Name = 'Segoe UI'
        Font.Style = [fsBold]
        ParentFont = False
      end
      object lblFootnote: TLabel
        Left = 32
        Top = 286
        Width = 552
        Height = 32
        AutoSize = False
        Caption = 
          'Valores calculados pelo servi'#231'o com os dados persistidos no mom' +
          'ento da consulta.'
        Font.Charset = DEFAULT_CHARSET
        Font.Color = clGrayText
        Font.Height = -11
        Font.Name = 'Segoe UI'
        Font.Style = []
        ParentFont = False
        WordWrap = True
      end
    end
    object pnlState: TPanel
      Left = 0
      Top = 0
      Width = 620
      Height = 347
      Align = alClient
      BevelOuter = bvNone
      Color = clWindow
      ParentBackground = False
      TabOrder = 1
      object pnlStateBox: TPanel
        Left = 50
        Top = 92
        Width = 520
        Height = 150
        BevelOuter = bvNone
        Color = clWindow
        ParentBackground = False
        TabOrder = 0
        object lblStateTitle: TLabel
          Left = 0
          Top = 0
          Width = 520
          Height = 28
          Alignment = taCenter
          AutoSize = False
          Caption = 'Carregando estat'#237'sticas...'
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
          Width = 520
          Height = 56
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
          Left = 170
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
