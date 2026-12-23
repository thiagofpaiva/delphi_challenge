object StatisticsForm: TTaskStatisticsForm
  Left = 0
  Top = 0
  BorderStyle = bsNone
  Caption = 'Estat'#237'sticas'
  ClientHeight = 540
  ClientWidth = 680
  Color = clWhite
  Font.Charset = DEFAULT_CHARSET
  Font.Color = 3350551
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  KeyPreview = True
  Position = poMainFormCenter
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
      Caption = 'Estat'#237'sticas'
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
      Width = 420
      Height = 17
      Caption = 'Dados atuais retornados pelo servi'#231'o.'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 9139300
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
    object btnModalClose: TFlatButton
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
      TabOrder = 1
      OnClick = btnModalCloseClick
    end
  end
  object pnlBody: TPanel
    Left = 0
    Top = 104
    Width = 680
    Height = 354
    Align = alClient
    BevelOuter = bvNone
    Color = clWhite
    ParentBackground = False
    TabOrder = 1
    object pnlStats: TPanel
      Left = 0
      Top = 0
      Width = 680
      Height = 354
      Align = alClient
      BevelOuter = bvNone
      Color = clWhite
      ParentBackground = False
      TabOrder = 0
      Visible = False
      object cardTotalStats: TRoundedPanel
        Left = 32
        Top = 24
        Width = 196
        Height = 170
        BevelOuter = bvNone
        Color = clWhite
        CardColor = clWhite
        CardBorderColor = 15788258
        CornerRadius = 12
        TabOrder = 0
        object iconTotalStats: TIconBox
          Left = 16
          Top = 16
          Width = 26
          Height = 24
          Color = clWhite
          IconKind = ikTotal
          IconColor = 15025743
          CornerRadius = 4
        end
        object lblTotalCaption: TLabel
          Transparent = True
          Left = 16
          Top = 52
          Width = 164
          Height = 32
          AutoSize = False
          Caption = 'Total de tarefas'
          Font.Charset = DEFAULT_CHARSET
          Font.Color = 9139300
          Font.Height = -12
          Font.Name = 'Segoe UI'
          Font.Style = []
          ParentFont = False
          WordWrap = True
        end
        object lblTotalValue: TUiText
          Transparent = False
          Color = clWhite
          Left = 16
          Top = 88
          Width = 164
          Height = 42
          AutoSize = False
          Caption = '0'
          Font.Charset = DEFAULT_CHARSET
          Font.Color = 3350551
          Font.Height = -27
          Font.Name = 'Segoe UI'
          Font.Style = [fsBold]
          ParentFont = False
        end
      end
      object cardAverageStats: TRoundedPanel
        Left = 242
        Top = 24
        Width = 196
        Height = 170
        BevelOuter = bvNone
        Color = clWhite
        CardColor = clWhite
        CardBorderColor = 15788258
        CornerRadius = 12
        TabOrder = 1
        object iconAverageStats: TIconBox
          Left = 16
          Top = 16
          Width = 26
          Height = 24
          Color = clWhite
          IconKind = ikAverage
          IconColor = 423897
          CornerRadius = 4
        end
        object lblAverageCaption: TLabel
          Transparent = True
          Left = 16
          Top = 48
          Width = 164
          Height = 32
          AutoSize = False
          Caption = 'Prioridade m'#233'dia das pendentes'
          Font.Charset = DEFAULT_CHARSET
          Font.Color = 9139300
          Font.Height = -12
          Font.Name = 'Segoe UI'
          Font.Style = []
          ParentFont = False
          WordWrap = True
        end
        object lblAverageValue: TUiText
          Transparent = False
          Color = clWhite
          Left = 16
          Top = 88
          Width = 164
          Height = 64
          AutoSize = False
          Caption = '0'
          Font.Charset = DEFAULT_CHARSET
          Font.Color = 3350551
          Font.Height = -27
          Font.Name = 'Segoe UI'
          Font.Style = [fsBold]
          ParentFont = False
        end
      end
      object cardRecentStats: TRoundedPanel
        Left = 452
        Top = 24
        Width = 196
        Height = 170
        BevelOuter = bvNone
        Color = clWhite
        CardColor = clWhite
        CardBorderColor = 15788258
        CornerRadius = 12
        TabOrder = 2
        object iconRecentStats: TIconBox
          Left = 16
          Top = 16
          Width = 26
          Height = 24
          Color = clWhite
          IconKind = ikRecent
          IconColor = 4891414
          CornerRadius = 4
        end
        object lblRecentCaption: TLabel
          Transparent = True
          Left = 16
          Top = 52
          Width = 164
          Height = 32
          AutoSize = False
          Caption = 'Conclu'#237'das em 7 dias'
          Font.Charset = DEFAULT_CHARSET
          Font.Color = 9139300
          Font.Height = -12
          Font.Name = 'Segoe UI'
          Font.Style = []
          ParentFont = False
          WordWrap = True
        end
        object lblRecentValue: TUiText
          Transparent = False
          Color = clWhite
          Left = 16
          Top = 88
          Width = 164
          Height = 42
          AutoSize = False
          Caption = '0'
          Font.Charset = DEFAULT_CHARSET
          Font.Color = 3350551
          Font.Height = -27
          Font.Name = 'Segoe UI'
          Font.Style = [fsBold]
          ParentFont = False
        end
      end
      object lblFootnote: TLabel
        Transparent = True
        Left = 32
        Top = 218
        Width = 616
        Height = 36
        AutoSize = False
        Caption = 
          'Valores calculados pelo servi'#231'o com os dados persistidos no mom' +
          'ento da consulta.'
        Font.Charset = DEFAULT_CHARSET
        Font.Color = 9139300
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
      Width = 680
      Height = 354
      Align = alClient
      BevelOuter = bvNone
      Color = clWhite
      ParentBackground = False
      TabOrder = 1
      object pnlStateBox: TPanel
        Left = 80
        Top = 60
        Width = 520
        Height = 234
        BevelOuter = bvNone
        Color = clWhite
        ParentBackground = False
        TabOrder = 0
        object iconStateStats: TIconBox
          Left = 228
          Top = 0
          Width = 64
          Height = 64
          Color = clWhite
          IconKind = ikTotal
          IconColor = 15025743
          BoxColor = 16773870
          CornerRadius = 16
        end
        object lblStateTitle: TUiText
          Transparent = False
          Color = clWhite
          Left = 0
          Top = 78
          Width = 520
          Height = 28
          Alignment = taCenter
          AutoSize = False
          Caption = 'Carregando estat'#237'sticas...'
          Font.Charset = DEFAULT_CHARSET
          Font.Color = 3350551
          Font.Height = -17
          Font.Name = 'Segoe UI'
          Font.Style = [fsBold]
          ParentFont = False
        end
        object lblStateMessage: TUiText
          Transparent = False
          Color = clWhite
          Left = 20
          Top = 110
          Width = 480
          Height = 68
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
        object btnStateAction: TFlatButton
          Left = 170
          Top = 190
          Width = 180
          Height = 36
          Caption = 'Tentar novamente'
          ButtonStyle = fbsPrimary
          ButtonIcon = ikRefresh
          Color = clWhite
          Font.Charset = DEFAULT_CHARSET
          Font.Color = clWhite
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
  object pnlButtons: TPanel
    Left = 0
    Top = 458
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
    object btnClose: TFlatButton
      Left = 538
      Top = 22
      Width = 110
      Height = 38
      Anchors = [akTop, akRight]
      Caption = 'Voltar'
      ButtonStyle = fbsSecondary
      Color = clWhite
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 3350551
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
      TabOrder = 1
      OnClick = btnCloseClick
    end
  end
end
