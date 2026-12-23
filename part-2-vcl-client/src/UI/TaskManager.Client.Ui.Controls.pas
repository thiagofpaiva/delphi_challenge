/// <summary>
///   Small owner-drawn VCL controls used to express the visual language of
///   the redesign (light background, rounded white cards, flat accent buttons
///   and vector icons) without third-party dependencies. Behaviour, keyboard
///   access and view/presenter contracts stay in the existing units.
/// </summary>
unit TaskManager.Client.Ui.Controls;

interface

uses
  Winapi.Windows,
  Winapi.Messages,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.ComCtrls,
  Vcl.ExtCtrls,
  Vcl.ImgList,
  Vcl.StdCtrls;

const
  UI_DESIGN_DPI = 96;
  UI_COLOR_BG = $00FBF7F5;
  UI_COLOR_CARD = $00FFFFFF;
  UI_COLOR_CARD_BORDER = $00F5ECEA;
  UI_COLOR_TEXT = $00332017;
  UI_COLOR_SECONDARY = $008B7464;
  UI_COLOR_MUTED = $00B8A394;
  UI_COLOR_SLATE = $00695547;
  UI_COLOR_BORDER = $00F0E8E2;
  UI_COLOR_TABLE_HEADER = $00F9F5F1;
  UI_COLOR_SOFT_SLATE = $00FCFAF8;
  UI_COLOR_INPUT_BORDER = $00E1D5CB;
  UI_COLOR_PRIMARY = $00E5464F;
  UI_COLOR_PRIMARY_HOVER = $00CA3843;
  UI_COLOR_PRIMARY_PRESSED = $00A33037;
  UI_COLOR_PRIMARY_SOFT = $00FFF2EE;
  UI_COLOR_PRIMARY_SOFT_HOVER = $00FFE7E0;
  UI_COLOR_PRIMARY_SOFT_PRESSED = $00FED2C7;
  UI_COLOR_PRIMARY_BORDER = $00FED2C7;
  UI_COLOR_PRIMARY_TEXT = $00CA3843;
  UI_COLOR_GREEN = $004AA316;
  UI_COLOR_GREEN_BG = $00E7FCDC;
  UI_COLOR_GREEN_TEXT = $003D8015;
  UI_COLOR_AMBER = $000677D9;
  UI_COLOR_AMBER_BG = $00C7F3FE;
  UI_COLOR_AMBER_TEXT = $000953B4;
  UI_COLOR_RED = $002626DC;
  UI_COLOR_RED_BG = $00F2F2FE;
  UI_COLOR_RED_BORDER = $00CACAFE;
  UI_COLOR_RED_TEXT = $001C1CB9;
  UI_COLOR_FOCUS_DARK = $003B291E; // #1E293B, high contrast on light fills

type
  TUiIconKind = (ikNone, ikApp, ikTotal, ikAverage, ikRecent, ikEmpty,
    ikError, ikCheck, ikPlus, ikClose, ikRefresh, ikReopen, ikTrash);

  TFlatButtonStyle = (fbsPrimary, fbsSecondary, fbsSoft, fbsGhost, fbsDanger);

  /// <summary>Rounded panel used for cards, toolbars and banners.</summary>
  TRoundedPanel = class(TPanel)
  protected
    FCardColor: TColor;
    FCardBorderColor: TColor;
    FCornerRadius: Integer;
    FShowCardBorder: Boolean;
    procedure Paint; override;
    procedure SetCardColor(const AValue: TColor);
    procedure SetCardBorderColor(const AValue: TColor);
    procedure SetCornerRadius(const AValue: Integer);
  public
    constructor Create(AOwner: TComponent); override;
  published
    property CardColor: TColor read FCardColor write SetCardColor default clWhite;
    property CardBorderColor: TColor read FCardBorderColor write SetCardBorderColor
      default UI_COLOR_CARD_BORDER;
    property CornerRadius: Integer read FCornerRadius write SetCornerRadius default 12;
  end;

  /// <summary>Rounded input frame with a purple focus border.</summary>
  TInputPanel = class(TRoundedPanel)
  private
    FActive: Boolean;
    FActiveBorderColor: TColor;
    procedure SetActiveBorderColor(const AValue: TColor);
  protected
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure SetActive(const AValue: Boolean);
  published
    property ActiveBorderColor: TColor read FActiveBorderColor
      write SetActiveBorderColor default UI_COLOR_PRIMARY;
  end;

  /// <summary>Vector icon rendered inside an optional rounded tinted box.</summary>
  TIconBox = class(TCustomControl)
  private
    FIconKind: TUiIconKind;
    FIconColor: TColor;
    FBoxColor: TColor;
    FCornerRadius: Integer;
    procedure SetIconKind(const AValue: TUiIconKind);
    procedure SetIconColor(const AValue: TColor);
    procedure SetBoxColor(const AValue: TColor);
    procedure SetCornerRadius(const AValue: Integer);
  protected
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
  published
    property Color;
    property Align;
    property Anchors;
    property Constraints;
    property IconKind: TUiIconKind read FIconKind write SetIconKind default ikNone;
    property IconColor: TColor read FIconColor write SetIconColor default UI_COLOR_PRIMARY;
    property BoxColor: TColor read FBoxColor write SetBoxColor default clNone;
    property CornerRadius: Integer read FCornerRadius write SetCornerRadius default 10;
    property Hint;
  end;

  /// <summary>
  ///   Flat owner-drawn push button with rounded corners, hover/pressed/focus
  ///   feedback, optional vector icon and keyboard activation (Space/Enter).
  /// </summary>
  TFlatButton = class(TCustomControl)
  private
    FCaption: string;
    FAccessibleName: string;
    FButtonStyle: TFlatButtonStyle;
    FButtonIcon: TUiIconKind;
    FCornerRadius: Integer;
    FHovered: Boolean;
    FPressed: Boolean;
    FOnClick: TNotifyEvent;
    FAccessibleImpl: TObject;
    FAccessibleRef: IInterface;
    procedure SetCaption(const AValue: string);
    procedure SetAccessibleName(const AValue: string);
    procedure SetButtonStyle(const AValue: TFlatButtonStyle);
    procedure SetButtonIcon(const AValue: TUiIconKind);
    procedure SetCornerRadius(const AValue: Integer);
    procedure CMMouseEnter(var Message: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var Message: TMessage); message CM_MOUSELEAVE;
    procedure CMEnabledChanged(var Message: TMessage); message CM_ENABLEDCHANGED;
    procedure CMEnter(var Message: TCMEnter); message CM_ENTER;
    procedure CMExit(var Message: TCMExit); message CM_EXIT;
    procedure WMGetObject(var Message: TMessage); message WM_GETOBJECT;
    procedure WMGetText(var Message: TMessage); message WM_GETTEXT;
    procedure WMGetTextLength(var Message: TMessage); message WM_GETTEXTLENGTH;
  protected
    procedure Paint; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState;
      X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState;
      X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Click; override;
  published
    property Caption: string read FCaption write SetCaption;
    property AccessibleName: string read FAccessibleName write SetAccessibleName;
    property ButtonStyle: TFlatButtonStyle read FButtonStyle write SetButtonStyle
      default fbsSecondary;
    property ButtonIcon: TUiIconKind read FButtonIcon write SetButtonIcon default ikNone;
    property CornerRadius: Integer read FCornerRadius write SetCornerRadius default 8;
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
    property Color;
    property Enabled;
    property Visible;
    property Align;
    property Anchors;
    property Constraints;
    property Font;
    property ParentFont;
    property Hint;
    property ShowHint;
    property ParentShowHint;
    property TabOrder;
    property TabStop default True;
  end;

  /// <summary>
  ///   Flat themed status bar replacing the native gray TStatusBar. Keeps the
  ///   SimpleText contract used by the form and tests.
  /// </summary>
  TUiStatusBar = class(TPanel)
  private
    FSimpleText: string;
    FAccessibleImpl: TObject;
    FAccessibleRef: IInterface;
    procedure SetSimpleText(const AValue: string);
    procedure WMGetObject(var Message: TMessage); message WM_GETOBJECT;
    procedure WMGetText(var Message: TMessage); message WM_GETTEXT;
    procedure WMGetTextLength(var Message: TMessage); message WM_GETTEXTLENGTH;
  protected
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    property SimpleText: string read FSimpleText write SetSimpleText;
  end;

  /// <summary>
  ///   TEdit with an optional accessible name exposed through MSAA/UIA so
  ///   screen readers can identify empty title/priority fields.
  /// </summary>
  TUiEdit = class(TEdit)
  private
    FAccessibleName: string;
    FAccessibleDescription: string;
    FAccessibleImpl: TObject;
    FAccessibleRef: IInterface;
    procedure SetAccessibleName(const AValue: string);
    procedure SetAccessibleDescription(const AValue: string);
    procedure WMGetObject(var Message: TMessage); message WM_GETOBJECT;
  protected
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure Change; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    property AccessibleName: string read FAccessibleName write SetAccessibleName;
    property AccessibleDescription: string read FAccessibleDescription
      write SetAccessibleDescription;
  end;

  /// <summary>
  ///   Windowed static text that exposes its current Caption via MSAA/UIA
  ///   (ROLE_SYSTEM_STATICTEXT), so dynamic state, validation, error and
  ///   confirmation messages are reachable by screen readers.
  /// </summary>
  TUiText = class(TStaticText)
  private
    FAccessibleImpl: TObject;
    FAccessibleRef: IInterface;
    procedure WMGetObject(var Message: TMessage); message WM_GETOBJECT;
  protected
    procedure WndProc(var Message: TMessage); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

/// <summary>Scales a 96-DPI pixel measure to the given DPI.</summary>
function UiScalePx(const AValue, ADPI: Integer): Integer;
/// <summary>Returns the effective current DPI of a control (96 when unknown).</summary>
function UiGetDPI(const AControl: TControl): Integer;
function UiScaleFor(const AControl: TControl; const AValue: Integer): Integer;
/// <summary>Focus ring color for a flat button, chosen for >= 3:1 contrast.</summary>
function UiFocusRingColor(const AStyle: TFlatButtonStyle): TColor;

procedure DrawUiIcon(ACanvas: TCanvas; const ARect: TRect;
  const AKind: TUiIconKind; const AColor: TColor;
  const ALineWidth: Integer = 2);

/// <summary>Renders a UI icon (and optional rounded background box) into a
/// native TImage, keeping the same vector artwork in designer-safe forms.</summary>
procedure UiSetIconImage(const AImage: TImage; const AKind: TUiIconKind;
  const AIconColor, ABoxColor: TColor;
  const ACornerRadius: Integer = 10);

/// <summary>Populates a native TImageList with all UI icons in enum order,
/// so native TButton controls can show the same glyphs via ImageIndex.</summary>
procedure UiInitIconImageList(const AImages: TImageList;
  const AIconSize: Integer; const AColor: TColor);

function UiIconImageIndex(const AKind: TUiIconKind): Integer;

/// <summary>Attaches an explicit MSAA accessible name to a native TEdit and
/// returns an attachment token that must be freed with the form.</summary>
function UiAttachEditAccessibility(AEdit: TCustomEdit;
  const AName: string; const ADescription: string = ''): TObject;

/// <summary>Attaches MSAA name/value tracking to a native TStatusBar so
/// SimpleText remains reachable by assistive technology.</summary>
function UiAttachStatusBarAccessibility(AStatusBar: TStatusBar): TObject;

implementation

uses
  Winapi.ActiveX,
  Winapi.oleacc,
  System.Math,
  System.Variants;

type
  TControlDpiAccess = class(TControl);

  TUiAccessibleBase = class(TInterfacedObject, IDispatch, IAccessible)
  private
    FControl: TWinControl;
    function IsSelfChild(const AVarChild: OleVariant): Boolean;
  protected
    function GetAccessibleName: WideString; virtual;
    function GetAccessibleValue: WideString; virtual;
    function GetAccessibleDescription: WideString; virtual;
    function GetAccessibleRole: Integer; virtual; abstract;
    function GetAccessibleState: Integer; virtual;
    function GetAccessibleDefaultAction: WideString; virtual;
    function DoDefaultAction: Boolean; virtual;
    function SetAccessibleValue(const AValue: WideString): HResult; virtual;
    property TargetControl: TWinControl read FControl;
  public
    constructor Create(AControl: TWinControl);
    procedure Detach;
    { IDispatch }
    function GetTypeInfoCount(out Count: Integer): HResult; stdcall;
    function GetTypeInfo(Index, LocaleID: Integer;
      out TypeInfo): HResult; stdcall;
    function GetIDsOfNames(const IID: TGUID; Names: Pointer;
      NameCount, LocaleID: Integer; DispIDs: Pointer): HResult; stdcall;
    function Invoke(DispID: Integer; const IID: TGUID; LocaleID: Integer;
      Flags: Word; var Params; VarResult, ExcepInfo, ArgErr: Pointer): HResult;
      stdcall;
    { IAccessible }
    function Get_accParent(out ppdispParent: IDispatch): HResult; stdcall;
    function Get_accChildCount(out pcountChildren: Integer): HResult; stdcall;
    function Get_accChild(varChild: OleVariant;
      out ppdispChild: IDispatch): HResult; stdcall;
    function Get_accName(varChild: OleVariant;
      out pszName: WideString): HResult; stdcall;
    function Get_accValue(varChild: OleVariant;
      out pszValue: WideString): HResult; stdcall;
    function Get_accDescription(varChild: OleVariant;
      out pszDescription: WideString): HResult; stdcall;
    function Get_accRole(varChild: OleVariant;
      out pvarRole: OleVariant): HResult; stdcall;
    function Get_accState(varChild: OleVariant;
      out pvarState: OleVariant): HResult; stdcall;
    function Get_accHelp(varChild: OleVariant;
      out pszHelp: WideString): HResult; stdcall;
    function Get_accHelpTopic(out pszHelpFile: WideString;
      varChild: OleVariant; out pidTopic: Integer): HResult; stdcall;
    function Get_accKeyboardShortcut(varChild: OleVariant;
      out pszKeyboardShortcut: WideString): HResult; stdcall;
    function Get_accFocus(out pvarChild: OleVariant): HResult; stdcall;
    function Get_accSelection(out pvarChildren: OleVariant): HResult; stdcall;
    function Get_accDefaultAction(varChild: OleVariant;
      out pszDefaultAction: WideString): HResult; stdcall;
    function accSelect(flagsSelect: Integer;
      varChild: OleVariant): HResult; stdcall;
    function accLocation(out pxLeft: Integer; out pyTop: Integer;
      out pcxWidth: Integer; out pcyHeight: Integer;
      varChild: OleVariant): HResult; stdcall;
    function accNavigate(navDir: Integer; varStart: OleVariant;
      out pvarEndUpAt: OleVariant): HResult; stdcall;
    function accHitTest(xLeft: Integer; yTop: Integer;
      out pvarChild: OleVariant): HResult; stdcall;
    function accDoDefaultAction(varChild: OleVariant): HResult; stdcall;
    function Set_accName(varChild: OleVariant;
      const pszName: WideString): HResult; stdcall;
    function Set_accValue(varChild: OleVariant;
      const pszValue: WideString): HResult; stdcall;
  end;

  TFlatButtonAccessible = class(TUiAccessibleBase)
  protected
    function GetAccessibleName: WideString; override;
    function GetAccessibleRole: Integer; override;
    function GetAccessibleState: Integer; override;
    function GetAccessibleDefaultAction: WideString; override;
    function DoDefaultAction: Boolean; override;
  end;

  TUiEditAccessible = class(TUiAccessibleBase)
  protected
    function GetAccessibleName: WideString; override;
    function GetAccessibleValue: WideString; override;
    function GetAccessibleDescription: WideString; override;
    function GetAccessibleRole: Integer; override;
    function GetAccessibleState: Integer; override;
    function GetAccessibleDefaultAction: WideString; override;
    function DoDefaultAction: Boolean; override;
    function SetAccessibleValue(const AValue: WideString): HResult; override;
  end;

  TUiStatusBarAccessible = class(TUiAccessibleBase)
  protected
    function GetAccessibleName: WideString; override;
    function GetAccessibleValue: WideString; override;
    function GetAccessibleRole: Integer; override;
    function GetAccessibleDefaultAction: WideString; override;
    function DoDefaultAction: Boolean; override;
  end;

  TUiTextAccessible = class(TUiAccessibleBase)
  protected
    function GetAccessibleName: WideString; override;
    function GetAccessibleValue: WideString; override;
    function GetAccessibleRole: Integer; override;
    function GetAccessibleDefaultAction: WideString; override;
    function DoDefaultAction: Boolean; override;
  end;

  /// <summary>Accessibility bridge for native TEdit/TButton controls that keeps
  /// explicit accessible names without requiring a custom registered class.</summary>
  TUiNativeEditAccessible = class(TUiAccessibleBase)
  private
    FAccessibleName: string;
    FAccessibleDescription: string;
  protected
    function GetAccessibleName: WideString; override;
    function GetAccessibleValue: WideString; override;
    function GetAccessibleDescription: WideString; override;
    function GetAccessibleRole: Integer; override;
    function GetAccessibleState: Integer; override;
    function GetAccessibleDefaultAction: WideString; override;
    function DoDefaultAction: Boolean; override;
    function SetAccessibleValue(const AValue: WideString): HResult; override;
  public
    constructor Create(AControl: TWinControl; const AName,
      ADescription: string);
  end;

  TUiNativeStatusBarAccessible = class(TUiAccessibleBase)
  protected
    function GetAccessibleName: WideString; override;
    function GetAccessibleValue: WideString; override;
    function GetAccessibleRole: Integer; override;
    function GetAccessibleDefaultAction: WideString; override;
    function DoDefaultAction: Boolean; override;
  end;

  TUiAccessibilityAttachment = class
  private
    FControl: TWinControl;
    FOldWindowProc: TWndMethod;
    FImpl: TObject;
    FRef: IAccessible;
    procedure WindowProc(var Message: TMessage);
  public
    constructor Create(AControl: TWinControl; AImpl: TObject;
      const ARef: IAccessible);
    destructor Destroy; override;
  end;

function UiScalePx(const AValue, ADPI: Integer): Integer;
var
  LDpi: Integer;
begin
  LDpi := ADPI;
  if LDpi <= 0 then
    LDpi := UI_DESIGN_DPI;
  if AValue < 0 then
    Result := -MulDiv(-AValue, LDpi, UI_DESIGN_DPI)
  else
    Result := MulDiv(AValue, LDpi, UI_DESIGN_DPI);
end;

function UiGetDPI(const AControl: TControl): Integer;
begin
  if AControl <> nil then
    Result := TControlDpiAccess(AControl).FCurrentPPI
  else
    Result := 0;
  if Result <= 0 then
    Result := UI_DESIGN_DPI;
end;

function UiScaleFor(const AControl: TControl; const AValue: Integer): Integer;
begin
  Result := UiScalePx(AValue, UiGetDPI(AControl));
end;

function UiFocusRingColor(const AStyle: TFlatButtonStyle): TColor;
begin
  if AStyle = fbsPrimary then
    Result := clWhite
  else
    Result := UI_COLOR_FOCUS_DARK;
end;

{ TUiAccessibleBase }

constructor TUiAccessibleBase.Create(AControl: TWinControl);
begin
  inherited Create;
  FControl := AControl;
end;

procedure TUiAccessibleBase.Detach;
begin
  FControl := nil;
end;

function TUiAccessibleBase.IsSelfChild(const AVarChild: OleVariant): Boolean;
begin
  if VarIsEmpty(AVarChild) or VarIsNull(AVarChild) then
    Exit(True);
  Result := (TVarData(AVarChild).VType = VT_I4) and
    (TVarData(AVarChild).VInteger = CHILDID_SELF);
end;

function TUiAccessibleBase.GetAccessibleName: WideString;
begin
  Result := '';
end;

function TUiAccessibleBase.GetAccessibleValue: WideString;
begin
  Result := '';
end;

function TUiAccessibleBase.GetAccessibleDescription: WideString;
begin
  if FControl <> nil then
    Result := FControl.Hint
  else
    Result := '';
end;

function TUiAccessibleBase.GetAccessibleState: Integer;
begin
  Result := 0;
  if FControl = nil then
    Exit;
  if FControl.Focused then
    Result := Result or STATE_SYSTEM_FOCUSED;
  if not FControl.Enabled then
    Result := Result or STATE_SYSTEM_UNAVAILABLE;
  if not FControl.Visible then
    Result := Result or STATE_SYSTEM_INVISIBLE;
end;

function TUiAccessibleBase.GetAccessibleDefaultAction: WideString;
begin
  Result := '';
end;

function TUiAccessibleBase.DoDefaultAction: Boolean;
begin
  Result := False;
end;

function TUiAccessibleBase.SetAccessibleValue(
  const AValue: WideString): HResult;
begin
  Result := DISP_E_MEMBERNOTFOUND;
end;

function TUiAccessibleBase.GetTypeInfoCount(out Count: Integer): HResult;
begin
  Count := 0;
  Result := E_NOTIMPL;
end;

function TUiAccessibleBase.GetTypeInfo(Index, LocaleID: Integer;
  out TypeInfo): HResult;
begin
  Result := E_NOTIMPL;
end;

function TUiAccessibleBase.GetIDsOfNames(const IID: TGUID; Names: Pointer;
  NameCount, LocaleID: Integer; DispIDs: Pointer): HResult;
begin
  Result := E_NOTIMPL;
end;

function TUiAccessibleBase.Invoke(DispID: Integer; const IID: TGUID;
  LocaleID: Integer; Flags: Word; var Params; VarResult, ExcepInfo,
  ArgErr: Pointer): HResult;
begin
  Result := E_NOTIMPL;
end;

function TUiAccessibleBase.Get_accParent(
  out ppdispParent: IDispatch): HResult;
begin
  ppdispParent := nil;
  Result := S_FALSE;
end;

function TUiAccessibleBase.Get_accChildCount(
  out pcountChildren: Integer): HResult;
begin
  pcountChildren := 0;
  Result := S_OK;
end;

function TUiAccessibleBase.Get_accChild(varChild: OleVariant;
  out ppdispChild: IDispatch): HResult;
begin
  ppdispChild := nil;
  Result := S_FALSE;
end;

function TUiAccessibleBase.Get_accName(varChild: OleVariant;
  out pszName: WideString): HResult;
begin
  pszName := '';
  if (not IsSelfChild(varChild)) or (FControl = nil) then
    Exit(S_FALSE);
  pszName := GetAccessibleName;
  if pszName <> '' then
    Result := S_OK
  else
    Result := S_FALSE;
end;

function TUiAccessibleBase.Get_accValue(varChild: OleVariant;
  out pszValue: WideString): HResult;
begin
  pszValue := '';
  if (not IsSelfChild(varChild)) or (FControl = nil) then
    Exit(S_FALSE);
  pszValue := GetAccessibleValue;
  Result := S_OK;
end;

function TUiAccessibleBase.Get_accDescription(varChild: OleVariant;
  out pszDescription: WideString): HResult;
begin
  pszDescription := '';
  if (not IsSelfChild(varChild)) or (FControl = nil) then
    Exit(S_FALSE);
  pszDescription := GetAccessibleDescription;
  if pszDescription <> '' then
    Result := S_OK
  else
    Result := S_FALSE;
end;

function TUiAccessibleBase.Get_accRole(varChild: OleVariant;
  out pvarRole: OleVariant): HResult;
begin
  VariantInit(pvarRole);
  if not IsSelfChild(varChild) then
    Exit(E_INVALIDARG);
  TVarData(pvarRole).VType := VT_I4;
  TVarData(pvarRole).VInteger := GetAccessibleRole;
  Result := S_OK;
end;

function TUiAccessibleBase.Get_accState(varChild: OleVariant;
  out pvarState: OleVariant): HResult;
begin
  VariantInit(pvarState);
  if (not IsSelfChild(varChild)) or (FControl = nil) then
    Exit(S_FALSE);
  TVarData(pvarState).VType := VT_I4;
  TVarData(pvarState).VInteger := GetAccessibleState;
  Result := S_OK;
end;

function TUiAccessibleBase.Get_accHelp(varChild: OleVariant;
  out pszHelp: WideString): HResult;
begin
  pszHelp := '';
  Result := S_FALSE;
end;

function TUiAccessibleBase.Get_accHelpTopic(out pszHelpFile: WideString;
  varChild: OleVariant; out pidTopic: Integer): HResult;
begin
  pszHelpFile := '';
  pidTopic := 0;
  Result := S_FALSE;
end;

function TUiAccessibleBase.Get_accKeyboardShortcut(varChild: OleVariant;
  out pszKeyboardShortcut: WideString): HResult;
begin
  pszKeyboardShortcut := '';
  Result := S_FALSE;
end;

function TUiAccessibleBase.Get_accFocus(out pvarChild: OleVariant): HResult;
begin
  pvarChild := CHILDID_SELF;
  if (FControl <> nil) and FControl.Focused then
    Result := S_OK
  else
    Result := S_FALSE;
end;

function TUiAccessibleBase.Get_accSelection(
  out pvarChildren: OleVariant): HResult;
begin
  VarClear(pvarChildren);
  Result := S_FALSE;
end;

function TUiAccessibleBase.Get_accDefaultAction(varChild: OleVariant;
  out pszDefaultAction: WideString): HResult;
begin
  pszDefaultAction := '';
  if (not IsSelfChild(varChild)) or (FControl = nil) then
    Exit(S_FALSE);
  pszDefaultAction := GetAccessibleDefaultAction;
  if pszDefaultAction <> '' then
    Result := S_OK
  else
    Result := S_FALSE;
end;

function TUiAccessibleBase.accSelect(flagsSelect: Integer;
  varChild: OleVariant): HResult;
begin
  if (not IsSelfChild(varChild)) or (FControl = nil) then
    Exit(E_INVALIDARG);
  if ((flagsSelect and SELFLAG_TAKEFOCUS) <> 0) and FControl.CanFocus then
  begin
    FControl.SetFocus;
    Result := S_OK;
  end
  else
    Result := S_FALSE;
end;

function TUiAccessibleBase.accLocation(out pxLeft: Integer;
  out pyTop: Integer; out pcxWidth: Integer; out pcyHeight: Integer;
  varChild: OleVariant): HResult;
var
  LPoint: TPoint;
begin
  pxLeft := 0;
  pyTop := 0;
  pcxWidth := 0;
  pcyHeight := 0;
  if (not IsSelfChild(varChild)) or (FControl = nil) then
    Exit(S_FALSE);
  LPoint := FControl.ClientToScreen(Point(0, 0));
  pxLeft := LPoint.X;
  pyTop := LPoint.Y;
  pcxWidth := FControl.Width;
  pcyHeight := FControl.Height;
  Result := S_OK;
end;

function TUiAccessibleBase.accNavigate(navDir: Integer; varStart: OleVariant;
  out pvarEndUpAt: OleVariant): HResult;
begin
  VarClear(pvarEndUpAt);
  Result := S_FALSE;
end;

function TUiAccessibleBase.accHitTest(xLeft: Integer; yTop: Integer;
  out pvarChild: OleVariant): HResult;
begin
  if (FControl <> nil) and FControl.Visible and
    PtInRect(FControl.ClientRect,
      FControl.ScreenToClient(Point(xLeft, yTop))) then
  begin
    pvarChild := CHILDID_SELF;
    Result := S_OK;
  end
  else
  begin
    VarClear(pvarChild);
    Result := S_FALSE;
  end;
end;

function TUiAccessibleBase.accDoDefaultAction(
  varChild: OleVariant): HResult;
begin
  if (not IsSelfChild(varChild)) or (FControl = nil) then
    Exit(E_INVALIDARG);
  if DoDefaultAction then
    Result := S_OK
  else
    Result := S_FALSE;
end;

function TUiAccessibleBase.Set_accName(varChild: OleVariant;
  const pszName: WideString): HResult;
begin
  Result := DISP_E_MEMBERNOTFOUND;
end;

function TUiAccessibleBase.Set_accValue(varChild: OleVariant;
  const pszValue: WideString): HResult;
begin
  if (not IsSelfChild(varChild)) or (FControl = nil) then
    Exit(E_INVALIDARG);
  Result := SetAccessibleValue(pszValue);
end;

{ TFlatButtonAccessible }

function TFlatButtonAccessible.GetAccessibleName: WideString;
var
  LButton: TFlatButton;
begin
  if TargetControl is TFlatButton then
  begin
    LButton := TFlatButton(TargetControl);
    Result := LButton.AccessibleName;
    if Result = '' then
      Result := LButton.Caption;
    if Result = '' then
      Result := LButton.Hint;
  end
  else
    Result := '';
end;

function TFlatButtonAccessible.GetAccessibleRole: Integer;
begin
  Result := ROLE_SYSTEM_PUSHBUTTON;
end;

function TFlatButtonAccessible.GetAccessibleState: Integer;
var
  LButton: TFlatButton;
begin
  Result := inherited GetAccessibleState or STATE_SYSTEM_FOCUSABLE;
  if TargetControl is TFlatButton then
  begin
    LButton := TFlatButton(TargetControl);
    if LButton.FPressed then
      Result := Result or STATE_SYSTEM_PRESSED;
  end;
end;

function TFlatButtonAccessible.GetAccessibleDefaultAction: WideString;
begin
  if (TargetControl is TFlatButton) and TargetControl.Enabled and
    TargetControl.Visible then
    Result := 'Pressionar'
  else
    Result := '';
end;

function TFlatButtonAccessible.DoDefaultAction: Boolean;
var
  LButton: TFlatButton;
begin
  Result := False;
  if not (TargetControl is TFlatButton) then
    Exit;
  LButton := TFlatButton(TargetControl);
  Result := LButton.Enabled and LButton.Visible;
  if Result then
    LButton.Click;
end;

{ TUiEditAccessible }

function TUiEditAccessible.GetAccessibleName: WideString;
begin
  if TargetControl is TUiEdit then
  begin
    Result := TUiEdit(TargetControl).AccessibleName;
    if Result = '' then
      Result := TUiEdit(TargetControl).Text;
  end
  else
    Result := '';
end;

function TUiEditAccessible.GetAccessibleValue: WideString;
begin
  if TargetControl is TUiEdit then
    Result := TUiEdit(TargetControl).Text
  else
    Result := '';
end;

function TUiEditAccessible.GetAccessibleDescription: WideString;
begin
  if TargetControl is TUiEdit then
  begin
    Result := TUiEdit(TargetControl).AccessibleDescription;
    if Result = '' then
      Result := inherited GetAccessibleDescription;
  end
  else
    Result := '';
end;

function TUiEditAccessible.GetAccessibleRole: Integer;
begin
  Result := ROLE_SYSTEM_TEXT;
end;

function TUiEditAccessible.GetAccessibleState: Integer;
begin
  Result := inherited GetAccessibleState or STATE_SYSTEM_FOCUSABLE;
end;

function TUiEditAccessible.GetAccessibleDefaultAction: WideString;
begin
  Result := '';
end;

function TUiEditAccessible.DoDefaultAction: Boolean;
begin
  Result := (TargetControl is TUiEdit) and TargetControl.CanFocus;
  if Result then
    TargetControl.SetFocus;
end;

function TUiEditAccessible.SetAccessibleValue(
  const AValue: WideString): HResult;
begin
  if TargetControl is TUiEdit then
  begin
    TUiEdit(TargetControl).Text := AValue;
    Result := S_OK;
  end
  else
    Result := E_FAIL;
end;

{ TUiNativeEditAccessible }

constructor TUiNativeEditAccessible.Create(AControl: TWinControl;
  const AName, ADescription: string);
begin
  inherited Create(AControl);
  FAccessibleName := AName;
  FAccessibleDescription := ADescription;
end;

function TUiNativeEditAccessible.GetAccessibleName: WideString;
begin
  if FAccessibleName <> '' then
    Result := FAccessibleName
  else if TargetControl is TCustomEdit then
    Result := TCustomEdit(TargetControl).Text
  else
    Result := '';
end;

function TUiNativeEditAccessible.GetAccessibleValue: WideString;
begin
  if TargetControl is TCustomEdit then
    Result := TCustomEdit(TargetControl).Text
  else
    Result := '';
end;

function TUiNativeEditAccessible.GetAccessibleDescription: WideString;
begin
  if FAccessibleDescription <> '' then
    Result := FAccessibleDescription
  else
    Result := inherited GetAccessibleDescription;
end;

function TUiNativeEditAccessible.GetAccessibleRole: Integer;
begin
  Result := ROLE_SYSTEM_TEXT;
end;

function TUiNativeEditAccessible.GetAccessibleState: Integer;
begin
  Result := inherited GetAccessibleState or STATE_SYSTEM_FOCUSABLE;
end;

function TUiNativeEditAccessible.GetAccessibleDefaultAction: WideString;
begin
  Result := '';
end;

function TUiNativeEditAccessible.DoDefaultAction: Boolean;
begin
  Result := (TargetControl <> nil) and TargetControl.CanFocus;
  if Result then
    TargetControl.SetFocus;
end;

function TUiNativeEditAccessible.SetAccessibleValue(
  const AValue: WideString): HResult;
begin
  if TargetControl is TCustomEdit then
  begin
    TCustomEdit(TargetControl).Text := AValue;
    Result := S_OK;
  end
  else
    Result := E_FAIL;
end;

{ TUiNativeStatusBarAccessible }

function TUiNativeStatusBarAccessible.GetAccessibleName: WideString;
begin
  if TargetControl is TStatusBar then
    Result := TStatusBar(TargetControl).SimpleText
  else
    Result := '';
end;

function TUiNativeStatusBarAccessible.GetAccessibleValue: WideString;
begin
  Result := GetAccessibleName;
end;

function TUiNativeStatusBarAccessible.GetAccessibleRole: Integer;
begin
  Result := ROLE_SYSTEM_STATUSBAR;
end;

function TUiNativeStatusBarAccessible.GetAccessibleDefaultAction: WideString;
begin
  Result := '';
end;

function TUiNativeStatusBarAccessible.DoDefaultAction: Boolean;
begin
  Result := False;
end;

{ TUiAccessibilityAttachment }

constructor TUiAccessibilityAttachment.Create(AControl: TWinControl;
  AImpl: TObject; const ARef: IAccessible);
begin
  inherited Create;
  FControl := AControl;
  FImpl := AImpl;
  FRef := ARef;
  FOldWindowProc := FControl.WindowProc;
  FControl.WindowProc := WindowProc;
end;

destructor TUiAccessibilityAttachment.Destroy;
begin
  if FControl <> nil then
    FControl.WindowProc := FOldWindowProc;
  if FImpl <> nil then
    TUiAccessibleBase(FImpl).Detach;
  FRef := nil;
  FImpl := nil;
  FControl := nil;
  inherited Destroy;
end;

procedure TUiAccessibilityAttachment.WindowProc(var Message: TMessage);
begin
  if (Message.Msg = WM_GETOBJECT) and
    (Message.LParam = LPARAM(OBJID_CLIENT)) and (FRef <> nil) then
  begin
    Message.Result := LresultFromObject(IID_IAccessible, Message.WParam,
      FRef);
    Exit;
  end;
  FOldWindowProc(Message);
end;

function UiAttachEditAccessibility(AEdit: TCustomEdit;
  const AName, ADescription: string): TObject;
var
  LImpl: TUiNativeEditAccessible;
  LRef: IAccessible;
begin
  Result := nil;
  if AEdit = nil then
    Exit;
  LImpl := TUiNativeEditAccessible.Create(AEdit, AName, ADescription);
  LRef := LImpl;
  Result := TUiAccessibilityAttachment.Create(AEdit, LImpl, LRef);
end;

function UiAttachStatusBarAccessibility(AStatusBar: TStatusBar): TObject;
var
  LImpl: TUiNativeStatusBarAccessible;
  LRef: IAccessible;
begin
  Result := nil;
  if AStatusBar = nil then
    Exit;
  LImpl := TUiNativeStatusBarAccessible.Create(AStatusBar);
  LRef := LImpl;
  Result := TUiAccessibilityAttachment.Create(AStatusBar, LImpl, LRef);
end;

{ TUiStatusBarAccessible }

function TUiStatusBarAccessible.GetAccessibleName: WideString;
begin
  if TargetControl is TUiStatusBar then
    Result := TUiStatusBar(TargetControl).SimpleText
  else
    Result := '';
end;

function TUiStatusBarAccessible.GetAccessibleValue: WideString;
begin
  if TargetControl is TUiStatusBar then
    Result := TUiStatusBar(TargetControl).SimpleText
  else
    Result := '';
end;

function TUiStatusBarAccessible.GetAccessibleRole: Integer;
begin
  Result := ROLE_SYSTEM_STATUSBAR;
end;

function TUiStatusBarAccessible.GetAccessibleDefaultAction: WideString;
begin
  Result := '';
end;

function TUiStatusBarAccessible.DoDefaultAction: Boolean;
begin
  Result := False;
end;

{ TUiTextAccessible }

function TUiTextAccessible.GetAccessibleName: WideString;
begin
  if TargetControl is TUiText then
    Result := TUiText(TargetControl).Caption
  else
    Result := '';
end;

function TUiTextAccessible.GetAccessibleValue: WideString;
begin
  if TargetControl is TUiText then
    Result := TUiText(TargetControl).Caption
  else
    Result := '';
end;

function TUiTextAccessible.GetAccessibleRole: Integer;
begin
  Result := ROLE_SYSTEM_STATICTEXT;
end;

function TUiTextAccessible.GetAccessibleDefaultAction: WideString;
begin
  Result := '';
end;

function TUiTextAccessible.DoDefaultAction: Boolean;
begin
  Result := False;
end;

procedure DrawUiIcon(ACanvas: TCanvas; const ARect: TRect;
  const AKind: TUiIconKind; const AColor: TColor;
  const ALineWidth: Integer);
var
  LWidth, LHeight: Integer;

  function SX(const X: Double): Integer;
  begin
    Result := ARect.Left + Round(X * LWidth);
  end;

  function SY(const Y: Double): Integer;
  begin
    Result := ARect.Top + Round(Y * LHeight);
  end;

  procedure LineN(const X1, Y1, X2, Y2: Double);
  begin
    ACanvas.MoveTo(SX(X1), SY(Y1));
    ACanvas.LineTo(SX(X2), SY(Y2));
  end;

  procedure CheckMark(const ALeft, ATop, ARight, ABottom: Double);
  var
    LPts: array[0..2] of TPoint;
  begin
    LPts[0] := Point(SX(ALeft), SY((ATop + ABottom) / 2));
    LPts[1] := Point(SX(ALeft + (ARight - ALeft) * 0.34),
      SY(ABottom));
    LPts[2] := Point(SX(ARight), SY(ATop));
    ACanvas.Polyline(LPts);
  end;

  procedure ArcArrow(const AClockwise: Boolean);
  const
    STEPS = 16;
  var
    LPts: array of TPoint;
    I: Integer;
    LCenterX, LCenterY, LRadius: Double;
    LStartAngle, LEndAngle, LAngle: Double;
    LEndX, LEndY, LPrevX, LPrevY, LDX, LDY, LLen: Double;
    LHead: Double;
  begin
    LCenterX := 0.5;
    LCenterY := 0.5;
    LRadius := 0.31;
    if AClockwise then
    begin
      LStartAngle := -0.65 * Pi;
      LEndAngle := 1.15 * Pi;
    end
    else
    begin
      LStartAngle := 1.65 * Pi;
      LEndAngle := -0.15 * Pi;
    end;
    SetLength(LPts, STEPS + 1);
    for I := 0 to STEPS do
    begin
      LAngle := LStartAngle + (LEndAngle - LStartAngle) * I / STEPS;
      LPts[I] := Point(SX(LCenterX + LRadius * Cos(LAngle)),
        SY(LCenterY + LRadius * Sin(LAngle)));
    end;
    ACanvas.Polyline(LPts);
    LEndX := LCenterX + LRadius * Cos(LEndAngle);
    LEndY := LCenterY + LRadius * Sin(LEndAngle);
    LDX := LEndX - (LCenterX + LRadius * Cos(LEndAngle - 0.12 * Pi));
    LDY := LEndY - (LCenterY + LRadius * Sin(LEndAngle - 0.12 * Pi));
    LLen := Sqrt(LDX * LDX + LDY * LDY);
    if LLen > 0 then
    begin
      LDX := LDX / LLen;
      LDY := LDY / LLen;
    end;
    LHead := 0.16;
    LPrevX := LEndX - LDX * LHead - LDY * LHead * 0.62;
    LPrevY := LEndY - LDY * LHead + LDX * LHead * 0.62;
    LineN(LEndX, LEndY, LPrevX, LPrevY);
    LPrevX := LEndX - LDX * LHead + LDY * LHead * 0.62;
    LPrevY := LEndY - LDY * LHead - LDX * LHead * 0.62;
    LineN(LEndX, LEndY, LPrevX, LPrevY);
  end;

  procedure DrawClipboard(const AWithLines: Boolean);
  begin
    ACanvas.Brush.Style := bsClear;
    ACanvas.RoundRect(SX(0.22), SY(0.16), SX(0.78), SY(0.88), SX(0.12), SY(0.08));
    ACanvas.Brush.Style := bsSolid;
    ACanvas.Brush.Color := AColor;
    ACanvas.RoundRect(SX(0.37), SY(0.08), SX(0.63), SY(0.24), SX(0.06), SY(0.06));
    ACanvas.Brush.Style := bsClear;
    if AWithLines then
    begin
      LineN(0.36, 0.44, 0.64, 0.44);
      LineN(0.36, 0.58, 0.64, 0.58);
      LineN(0.36, 0.72, 0.56, 0.72);
    end
    else
      LineN(0.36, 0.50, 0.64, 0.50);
  end;

begin
  if (AKind = ikNone) or (ARect.Right <= ARect.Left) or
    (ARect.Bottom <= ARect.Top) then
    Exit;
  LWidth := ARect.Right - ARect.Left;
  LHeight := ARect.Bottom - ARect.Top;

  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Color := AColor;
  ACanvas.Pen.Width := Max(1, ALineWidth);
  ACanvas.Brush.Style := bsClear;

  case AKind of
    ikPlus:
      begin
        LineN(0.50, 0.18, 0.50, 0.82);
        LineN(0.18, 0.50, 0.82, 0.50);
      end;
    ikCheck:
      CheckMark(0.16, 0.22, 0.86, 0.80);
    ikClose:
      begin
        LineN(0.22, 0.22, 0.78, 0.78);
        LineN(0.78, 0.22, 0.22, 0.78);
      end;
    ikTrash:
      begin
        LineN(0.20, 0.26, 0.80, 0.26);
        LineN(0.38, 0.18, 0.62, 0.18);
        LineN(0.28, 0.32, 0.34, 0.86);
        LineN(0.72, 0.32, 0.66, 0.86);
        LineN(0.34, 0.86, 0.66, 0.86);
        LineN(0.44, 0.42, 0.46, 0.74);
        LineN(0.56, 0.42, 0.54, 0.74);
      end;
    ikRefresh:
      ArcArrow(True);
    ikReopen:
      ArcArrow(False);
    ikApp:
      begin
        CheckMark(0.08, 0.16, 0.28, 0.32);
        LineN(0.38, 0.26, 0.88, 0.26);
        CheckMark(0.08, 0.42, 0.28, 0.58);
        LineN(0.38, 0.52, 0.88, 0.52);
        CheckMark(0.08, 0.68, 0.28, 0.84);
        LineN(0.38, 0.78, 0.72, 0.78);
      end;
    ikTotal:
      DrawClipboard(True);
    ikEmpty:
      DrawClipboard(False);
    ikAverage:
      begin
        ACanvas.Brush.Style := bsSolid;
        ACanvas.Brush.Color := AColor;
        ACanvas.Pen.Style := psClear;
        ACanvas.RoundRect(SX(0.16), SY(0.58), SX(0.34), SY(0.88), SX(0.05), SY(0.04));
        ACanvas.RoundRect(SX(0.41), SY(0.30), SX(0.59), SY(0.88), SX(0.05), SY(0.04));
        ACanvas.RoundRect(SX(0.66), SY(0.44), SX(0.84), SY(0.88), SX(0.05), SY(0.04));
        ACanvas.Pen.Style := psSolid;
      end;
    ikRecent:
      begin
        ACanvas.Ellipse(SX(0.13), SY(0.13), SX(0.87), SY(0.87));
        CheckMark(0.30, 0.32, 0.72, 0.66);
      end;
    ikError:
      begin
        ACanvas.Ellipse(SX(0.13), SY(0.13), SX(0.87), SY(0.87));
        LineN(0.50, 0.28, 0.50, 0.56);
        ACanvas.Brush.Style := bsSolid;
        ACanvas.Brush.Color := AColor;
        ACanvas.Ellipse(SX(0.44), SY(0.67), SX(0.56), SY(0.79));
      end;
  end;
  ACanvas.Brush.Style := bsClear;
  ACanvas.Pen.Style := psSolid;
end;

procedure UiSetIconImage(const AImage: TImage; const AKind: TUiIconKind;
  const AIconColor, ABoxColor: TColor;
  const ACornerRadius: Integer);
var
  LBitmap: TBitmap;
  LIconRect: TRect;
  LInset, LCorner, LLineWidth: Integer;
begin
  if (AImage = nil) or (AImage.Width <= 0) or (AImage.Height <= 0) then
    Exit;
  LBitmap := TBitmap.Create;
  try
    LBitmap.Width := AImage.Width;
    LBitmap.Height := AImage.Height;
    LBitmap.Canvas.Brush.Style := bsSolid;
    LBitmap.Canvas.Brush.Color := clFuchsia;
    LBitmap.Canvas.FillRect(Rect(0, 0, LBitmap.Width, LBitmap.Height));
    LCorner := UiScaleFor(AImage, ACornerRadius);
    if ABoxColor <> clNone then
    begin
      LBitmap.Canvas.Brush.Color := ABoxColor;
      LBitmap.Canvas.Pen.Style := psClear;
      LBitmap.Canvas.RoundRect(0, 0, LBitmap.Width, LBitmap.Height,
        LCorner * 2, LCorner * 2);
      LInset := Max(UiScaleFor(AImage, 4),
        Min(LBitmap.Width, LBitmap.Height) * 22 div 100);
    end
    else
      LInset := Max(UiScaleFor(AImage, 1),
        Min(LBitmap.Width, LBitmap.Height) * 12 div 100);
    LIconRect := Rect(LInset, LInset, LBitmap.Width - LInset,
      LBitmap.Height - LInset);
    LLineWidth := Max(1, Min(LBitmap.Width, LBitmap.Height) div 12);
    DrawUiIcon(LBitmap.Canvas, LIconRect, AKind, AIconColor, LLineWidth);
    LBitmap.Transparent := True;
    LBitmap.TransparentColor := clFuchsia;
    AImage.Picture.Bitmap.Assign(LBitmap);
    AImage.Picture.Bitmap.Transparent := True;
    AImage.Picture.Bitmap.TransparentColor := clFuchsia;
    AImage.Transparent := True;
    AImage.Stretch := True;
  finally
    LBitmap.Free;
  end;
end;

procedure UiInitIconImageList(const AImages: TImageList;
  const AIconSize: Integer; const AColor: TColor);
var
  LBitmap: TBitmap;
  LKind: TUiIconKind;
begin
  if (AImages = nil) or (AIconSize <= 0) then
    Exit;
  AImages.Clear;
  AImages.Width := AIconSize;
  AImages.Height := AIconSize;
  LBitmap := TBitmap.Create;
  try
    LBitmap.Width := AIconSize;
    LBitmap.Height := AIconSize;
    for LKind := Succ(Low(TUiIconKind)) to High(TUiIconKind) do
    begin
      LBitmap.Canvas.Brush.Style := bsSolid;
      LBitmap.Canvas.Brush.Color := clFuchsia;
      LBitmap.Canvas.FillRect(Rect(0, 0, AIconSize, AIconSize));
      DrawUiIcon(LBitmap.Canvas, Rect(2, 2, AIconSize - 2, AIconSize - 2),
        LKind, AColor, Max(1, AIconSize div 10));
      AImages.AddMasked(LBitmap, clFuchsia);
    end;
  finally
    LBitmap.Free;
  end;
end;

function UiIconImageIndex(const AKind: TUiIconKind): Integer;
begin
  if AKind = ikNone then
    Result := -1
  else
    Result := Ord(AKind) - 1;
end;

{ TRoundedPanel }

constructor TRoundedPanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  BevelOuter := bvNone;
  BorderWidth := 0;
  FCardColor := clWhite;
  FCardBorderColor := UI_COLOR_CARD_BORDER;
  FCornerRadius := 12;
  FShowCardBorder := True;
  DoubleBuffered := True;
  ParentBackground := False;
  Color := UI_COLOR_BG;
end;

procedure TRoundedPanel.SetCardColor(const AValue: TColor);
begin
  if FCardColor <> AValue then
  begin
    FCardColor := AValue;
    Invalidate;
  end;
end;

procedure TRoundedPanel.SetCardBorderColor(const AValue: TColor);
begin
  if FCardBorderColor <> AValue then
  begin
    FCardBorderColor := AValue;
    Invalidate;
  end;
end;

procedure TRoundedPanel.SetCornerRadius(const AValue: Integer);
begin
  if FCornerRadius <> AValue then
  begin
    FCornerRadius := AValue;
    Invalidate;
  end;
end;

procedure TRoundedPanel.Paint;
var
  LCorner: Integer;
begin
  if (Width <= 0) or (Height <= 0) then
    Exit;
  LCorner := UiScaleFor(Self, FCornerRadius);
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := Color;
  Canvas.FillRect(ClientRect);
  Canvas.Brush.Color := FCardColor;
  if FShowCardBorder then
  begin
    Canvas.Pen.Style := psSolid;
    Canvas.Pen.Color := FCardBorderColor;
    Canvas.Pen.Width := Max(1, UiScaleFor(Self, 1));
  end
  else
    Canvas.Pen.Style := psClear;
  Canvas.RoundRect(0, 0, Width, Height, LCorner * 2, LCorner * 2);
end;

{ TInputPanel }

constructor TInputPanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FCardColor := clWhite;
  FCardBorderColor := UI_COLOR_INPUT_BORDER;
  FCornerRadius := 8;
  FActiveBorderColor := UI_COLOR_PRIMARY;
  FActive := False;
  Color := clWhite;
end;

procedure TInputPanel.SetActive(const AValue: Boolean);
begin
  if FActive <> AValue then
  begin
    FActive := AValue;
    Invalidate;
  end;
end;

procedure TInputPanel.SetActiveBorderColor(const AValue: TColor);
begin
  if FActiveBorderColor <> AValue then
  begin
    FActiveBorderColor := AValue;
    Invalidate;
  end;
end;

procedure TInputPanel.Paint;
var
  LInset, LCorner: Integer;
begin
  if (Width <= 0) or (Height <= 0) then
    Exit;
  LCorner := UiScaleFor(Self, FCornerRadius);
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := Color;
  Canvas.FillRect(ClientRect);
  Canvas.Brush.Color := FCardColor;
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Width := Max(1, UiScaleFor(Self, 1));
  if FActive then
  begin
    Canvas.Pen.Color := FActiveBorderColor;
    Canvas.Pen.Width := Max(1, UiScaleFor(Self, 2));
    LInset := Max(1, UiScaleFor(Self, 1));
  end
  else
  begin
    Canvas.Pen.Color := FCardBorderColor;
    LInset := 0;
  end;
  Canvas.RoundRect(LInset, LInset, Width - LInset, Height - LInset,
    LCorner * 2, LCorner * 2);
end;

{ TIconBox }

constructor TIconBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FIconKind := ikNone;
  FIconColor := UI_COLOR_PRIMARY;
  FBoxColor := clNone;
  FCornerRadius := 10;
  Color := clWhite;
  Width := 32;
  Height := 32;
  DoubleBuffered := True;
end;

procedure TIconBox.SetIconKind(const AValue: TUiIconKind);
begin
  if FIconKind <> AValue then
  begin
    FIconKind := AValue;
    Invalidate;
  end;
end;

procedure TIconBox.SetIconColor(const AValue: TColor);
begin
  if FIconColor <> AValue then
  begin
    FIconColor := AValue;
    Invalidate;
  end;
end;

procedure TIconBox.SetBoxColor(const AValue: TColor);
begin
  if FBoxColor <> AValue then
  begin
    FBoxColor := AValue;
    Invalidate;
  end;
end;

procedure TIconBox.SetCornerRadius(const AValue: Integer);
begin
  if FCornerRadius <> AValue then
  begin
    FCornerRadius := AValue;
    Invalidate;
  end;
end;

procedure TIconBox.Paint;
var
  LIconRect: TRect;
  LInset: Integer;
  LLineWidth, LCorner: Integer;
begin
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := Color;
  Canvas.FillRect(ClientRect);
  if Width <= 0 then
    Exit;
  LCorner := UiScaleFor(Self, FCornerRadius);
  if FBoxColor <> clNone then
  begin
    Canvas.Brush.Color := FBoxColor;
    Canvas.Pen.Style := psClear;
    Canvas.RoundRect(0, 0, Width, Height, LCorner * 2, LCorner * 2);
    LInset := Max(UiScaleFor(Self, 4), Min(Width, Height) * 22 div 100);
  end
  else
    LInset := Max(UiScaleFor(Self, 1), Min(Width, Height) * 12 div 100);
  LIconRect := Rect(LInset, LInset, Width - LInset, Height - LInset);
  LLineWidth := Max(1, Min(Width, Height) div 12);
  DrawUiIcon(Canvas, LIconRect, FIconKind, FIconColor, LLineWidth);
end;

{ TFlatButton }

constructor TFlatButton.Create(AOwner: TComponent);
var
  LAccessible: TFlatButtonAccessible;
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csClickEvents];
  TabStop := True;
  DoubleBuffered := True;
  Width := 120;
  Height := 36;
  Cursor := crHandPoint;
  Color := clWhite;
  ParentFont := False;
  Font.Name := 'Segoe UI';
  Font.Height := -12;
  Font.Style := [];
  FCornerRadius := 8;
  FButtonStyle := fbsSecondary;
  FButtonIcon := ikNone;
  FAccessibleName := '';
  ShowHint := True;
  LAccessible := TFlatButtonAccessible.Create(Self);
  FAccessibleImpl := LAccessible;
  FAccessibleRef := LAccessible;
end;

destructor TFlatButton.Destroy;
begin
  if FAccessibleImpl <> nil then
    TUiAccessibleBase(FAccessibleImpl).Detach;
  FAccessibleRef := nil;
  FAccessibleImpl := nil;
  inherited Destroy;
end;

procedure TFlatButton.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Invalidate;
    if HandleAllocated then
      NotifyWinEvent(EVENT_OBJECT_NAMECHANGE, Handle, OBJID_CLIENT,
        CHILDID_SELF);
  end;
end;

procedure TFlatButton.SetAccessibleName(const AValue: string);
begin
  if FAccessibleName <> AValue then
  begin
    FAccessibleName := AValue;
    if HandleAllocated then
      NotifyWinEvent(EVENT_OBJECT_NAMECHANGE, Handle, OBJID_CLIENT,
        CHILDID_SELF);
  end;
end;

procedure TFlatButton.WMGetObject(var Message: TMessage);
begin
  if (Message.LParam = LPARAM(OBJID_CLIENT)) and (FAccessibleRef <> nil) then
  begin
    Message.Result := LresultFromObject(IID_IAccessible, Message.WParam,
      FAccessibleRef);
    Exit;
  end;
  inherited;
end;

procedure TFlatButton.WMGetText(var Message: TMessage);
begin
  if Message.LParam = 0 then
  begin
    Message.Result := 0;
    Exit;
  end;
  if Message.WParam <= 1 then
  begin
    PChar(Message.LParam)^ := #0;
    Message.Result := 0;
    Exit;
  end;
  Message.Result := StrLen(StrLCopy(PChar(Message.LParam), PChar(FCaption),
    Message.WParam - 1));
end;

procedure TFlatButton.WMGetTextLength(var Message: TMessage);
begin
  Message.Result := Length(FCaption);
end;

procedure TFlatButton.SetButtonStyle(const AValue: TFlatButtonStyle);
begin
  if FButtonStyle <> AValue then
  begin
    FButtonStyle := AValue;
    Invalidate;
  end;
end;

procedure TFlatButton.SetButtonIcon(const AValue: TUiIconKind);
begin
  if FButtonIcon <> AValue then
  begin
    FButtonIcon := AValue;
    Invalidate;
  end;
end;

procedure TFlatButton.SetCornerRadius(const AValue: Integer);
begin
  if FCornerRadius <> AValue then
  begin
    FCornerRadius := AValue;
    Invalidate;
  end;
end;

procedure TFlatButton.CMMouseEnter(var Message: TMessage);
begin
  FHovered := True;
  Invalidate;
end;

procedure TFlatButton.CMMouseLeave(var Message: TMessage);
begin
  FHovered := False;
  FPressed := False;
  Invalidate;
end;

procedure TFlatButton.CMEnabledChanged(var Message: TMessage);
begin
  inherited;
  Invalidate;
  if HandleAllocated then
    NotifyWinEvent(EVENT_OBJECT_STATECHANGE, Handle, OBJID_CLIENT,
      CHILDID_SELF);
end;

procedure TFlatButton.CMEnter(var Message: TCMEnter);
begin
  inherited;
  Invalidate;
  if HandleAllocated then
    NotifyWinEvent(EVENT_OBJECT_FOCUS, Handle, OBJID_CLIENT, CHILDID_SELF);
end;

procedure TFlatButton.CMExit(var Message: TCMExit);
begin
  inherited;
  Invalidate;
  if HandleAllocated then
    NotifyWinEvent(EVENT_OBJECT_STATECHANGE, Handle, OBJID_CLIENT,
      CHILDID_SELF);
end;

procedure TFlatButton.Click;
begin
  if Enabled and Assigned(FOnClick) then
    FOnClick(Self);
end;

procedure TFlatButton.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_SPACE) or (Key = VK_RETURN) then
  begin
    if Enabled then
      Click;
    Key := 0;
    Exit;
  end;
  inherited;
end;

procedure TFlatButton.MouseDown(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
begin
  inherited;
  if (Button = mbLeft) and Enabled then
  begin
    FPressed := True;
    if CanFocus then
      SetFocus;
    Invalidate;
  end;
end;

procedure TFlatButton.MouseUp(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var
  LWasPressed: Boolean;
begin
  inherited;
  if (Button = mbLeft) and FPressed then
  begin
    LWasPressed := True;
    FPressed := False;
    Invalidate;
    if LWasPressed and Enabled and PtInRect(ClientRect, Point(X, Y)) then
      Click;
  end;
end;

procedure TFlatButton.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited;
  if not FHovered then
  begin
    FHovered := True;
    Invalidate;
  end;
end;

procedure TFlatButton.Paint;
var
  LFillColor, LTextColor, LBorderColor: TColor;
  LHasBorder: Boolean;
  LText: string;
  LDPI, LCorner, LFocusInset, LPad, LIconSize, LSpacing, LTextWidth,
    LContentWidth, LStartX: Integer;
  LIconRect, LTextRect, LFocusRect: TRect;
  LTextExtent: TSize;
  LFlags: TTextFormat;
begin
  if (Width <= 0) or (Height <= 0) then
    Exit;

  LDPI := UiGetDPI(Self);
  LCorner := UiScalePx(FCornerRadius, LDPI);
  LBorderColor := UI_COLOR_BORDER;
  LHasBorder := True;

  case FButtonStyle of
    fbsPrimary:
      begin
        LHasBorder := False;
        LTextColor := clWhite;
        if not Enabled then
          LFillColor := UI_COLOR_PRIMARY_BORDER
        else if FPressed then
          LFillColor := UI_COLOR_PRIMARY_PRESSED
        else if FHovered then
          LFillColor := UI_COLOR_PRIMARY_HOVER
        else
          LFillColor := UI_COLOR_PRIMARY;
      end;
    fbsSoft:
      begin
        LBorderColor := UI_COLOR_PRIMARY_BORDER;
        if not Enabled then
        begin
          LFillColor := UI_COLOR_SOFT_SLATE;
          LTextColor := UI_COLOR_MUTED;
          LBorderColor := UI_COLOR_BORDER;
        end
        else
        begin
          LTextColor := UI_COLOR_PRIMARY_TEXT;
          if FPressed then
            LFillColor := UI_COLOR_PRIMARY_SOFT_PRESSED
          else if FHovered then
            LFillColor := UI_COLOR_PRIMARY_SOFT_HOVER
          else
            LFillColor := UI_COLOR_PRIMARY_SOFT;
        end;
      end;
    fbsGhost:
      begin
        LBorderColor := UI_COLOR_BORDER;
        if not Enabled then
        begin
          LFillColor := clWhite;
          LTextColor := UI_COLOR_MUTED;
        end
        else
        begin
          LTextColor := UI_COLOR_PRIMARY_TEXT;
          if FPressed then
            LFillColor := UI_COLOR_PRIMARY_SOFT
          else if FHovered then
            LFillColor := UI_COLOR_SOFT_SLATE
          else
            LFillColor := clWhite;
        end;
      end;
    fbsDanger:
      begin
        LBorderColor := UI_COLOR_RED_BORDER;
        if not Enabled then
        begin
          LFillColor := UI_COLOR_SOFT_SLATE;
          LTextColor := UI_COLOR_MUTED;
          LBorderColor := UI_COLOR_BORDER;
        end
        else
        begin
          LTextColor := UI_COLOR_RED_TEXT;
          if FPressed then
            LFillColor := UI_COLOR_RED_BORDER
          else if FHovered then
            LFillColor := UI_COLOR_RED_BG
          else
            LFillColor := UI_COLOR_RED_BG;
        end;
      end;
  else
    begin
      // Secondary: white surface with slate border.
      LHasBorder := True;
      LBorderColor := UI_COLOR_INPUT_BORDER;
      if not Enabled then
      begin
        LFillColor := UI_COLOR_SOFT_SLATE;
        LTextColor := UI_COLOR_MUTED;
        LBorderColor := UI_COLOR_BORDER;
      end
      else
      begin
        LTextColor := UI_COLOR_SLATE;
        if FPressed then
          LFillColor := UI_COLOR_PRIMARY_SOFT
        else if FHovered then
          LFillColor := UI_COLOR_SOFT_SLATE
        else
          LFillColor := clWhite;
      end;
    end;
  end;

  // Fill the rectangular backdrop with the parent/background color first so
  // the rounded corners blend with the surrounding card or banner.
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := Color;
  Canvas.FillRect(ClientRect);

  Canvas.Brush.Color := LFillColor;
  if LHasBorder then
  begin
    Canvas.Pen.Style := psSolid;
    Canvas.Pen.Color := LBorderColor;
    Canvas.Pen.Width := Max(1, UiScalePx(1, LDPI));
  end
  else
    Canvas.Pen.Style := psClear;
  Canvas.RoundRect(0, 0, Width, Height, LCorner * 2, LCorner * 2);

  if Focused and Enabled then
  begin
    LFocusInset := Max(1, UiScalePx(2, LDPI));
    LFocusRect := Rect(LFocusInset, LFocusInset, Width - LFocusInset,
      Height - LFocusInset);
    Canvas.Pen.Style := psSolid;
    Canvas.Pen.Color := UiFocusRingColor(FButtonStyle);
    Canvas.Pen.Width := Max(1, UiScalePx(2, LDPI));
    Canvas.Brush.Style := bsClear;
    Canvas.RoundRect(LFocusRect.Left, LFocusRect.Top, LFocusRect.Right,
      LFocusRect.Bottom, Max(0, LCorner * 2 - UiScalePx(4, LDPI)),
      Max(0, LCorner * 2 - UiScalePx(4, LDPI)));
  end;

  Canvas.Brush.Style := bsClear;
  Canvas.Font.Assign(Font);
  Canvas.Font.Color := LTextColor;
  LText := FCaption;
  LPad := Max(1, UiScalePx(8, LDPI));
  LIconSize := UiScalePx(16, LDPI);
  LSpacing := UiScalePx(7, LDPI);
  if FButtonIcon <> ikNone then
  begin
    if LText <> '' then
    begin
      LTextExtent := Canvas.TextExtent(LText);
      LTextWidth := LTextExtent.cx;
      LContentWidth := LIconSize + LSpacing + LTextWidth;
      LStartX := (Width - LContentWidth) div 2;
      if LStartX < LPad then
        LStartX := LPad;
      LIconRect := Rect(LStartX, (Height - LIconSize) div 2,
        LStartX + LIconSize, (Height - LIconSize) div 2 + LIconSize);
      DrawUiIcon(Canvas, LIconRect, FButtonIcon, LTextColor,
        Max(1, UiScalePx(2, LDPI)));
      Canvas.Brush.Style := bsClear;
      Canvas.Font.Assign(Font);
      Canvas.Font.Color := LTextColor;
      LTextRect := Rect(LIconRect.Right + LSpacing, 0, Width - LPad, Height);
      LFlags := [tfLeft, tfVerticalCenter, tfSingleLine, tfEndEllipsis];
      Canvas.TextRect(LTextRect, LText, LFlags);
    end
    else
    begin
      LIconRect := Rect((Width - LIconSize) div 2, (Height - LIconSize) div 2,
        (Width + LIconSize) div 2, (Height + LIconSize) div 2);
      DrawUiIcon(Canvas, LIconRect, FButtonIcon, LTextColor,
        Max(1, UiScalePx(2, LDPI)));
    end;
  end
  else if LText <> '' then
  begin
    Canvas.Brush.Style := bsClear;
    LTextRect := Rect(LPad, 0, Width - LPad, Height);
    LFlags := [tfCenter, tfVerticalCenter, tfSingleLine, tfEndEllipsis];
    Canvas.TextRect(LTextRect, LText, LFlags);
  end;
end;

{ TUiStatusBar }

constructor TUiStatusBar.Create(AOwner: TComponent);
var
  LAccessible: TUiStatusBarAccessible;
begin
  inherited Create(AOwner);
  BevelOuter := bvNone;
  BorderWidth := 0;
  DoubleBuffered := True;
  ParentBackground := False;
  Color := UI_COLOR_TABLE_HEADER;
  ParentFont := False;
  Font.Name := 'Segoe UI';
  Font.Height := -11;
  Font.Color := UI_COLOR_SLATE;
  FSimpleText := '';
  LAccessible := TUiStatusBarAccessible.Create(Self);
  FAccessibleImpl := LAccessible;
  FAccessibleRef := LAccessible;
end;

destructor TUiStatusBar.Destroy;
begin
  if FAccessibleImpl <> nil then
    TUiAccessibleBase(FAccessibleImpl).Detach;
  FAccessibleRef := nil;
  FAccessibleImpl := nil;
  inherited Destroy;
end;

procedure TUiStatusBar.SetSimpleText(const AValue: string);
begin
  if FSimpleText <> AValue then
  begin
    FSimpleText := AValue;
    Invalidate;
    if HandleAllocated then
    begin
      NotifyWinEvent(EVENT_OBJECT_NAMECHANGE, Handle, OBJID_CLIENT,
        CHILDID_SELF);
      NotifyWinEvent(EVENT_OBJECT_VALUECHANGE, Handle, OBJID_CLIENT,
        CHILDID_SELF);
    end;
  end;
end;

procedure TUiStatusBar.WMGetObject(var Message: TMessage);
begin
  if (Message.LParam = LPARAM(OBJID_CLIENT)) and (FAccessibleRef <> nil) then
  begin
    Message.Result := LresultFromObject(IID_IAccessible, Message.WParam,
      FAccessibleRef);
    Exit;
  end;
  inherited;
end;

procedure TUiStatusBar.WMGetText(var Message: TMessage);
begin
  if Message.LParam = 0 then
  begin
    Message.Result := 0;
    Exit;
  end;
  if Message.WParam <= 1 then
  begin
    PChar(Message.LParam)^ := #0;
    Message.Result := 0;
    Exit;
  end;
  Message.Result := StrLen(StrLCopy(PChar(Message.LParam), PChar(FSimpleText),
    Message.WParam - 1));
end;

procedure TUiStatusBar.WMGetTextLength(var Message: TMessage);
begin
  Message.Result := Length(FSimpleText);
end;

procedure TUiStatusBar.Paint;
var
  LTextRect: TRect;
  LPad: Integer;
begin
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := Color;
  Canvas.FillRect(ClientRect);
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Color := UI_COLOR_BORDER;
  Canvas.Pen.Width := Max(1, UiScaleFor(Self, 1));
  Canvas.MoveTo(0, 0);
  Canvas.LineTo(Width, 0);

  LPad := UiScaleFor(Self, 14);
  LTextRect := Rect(LPad, 0, Width - LPad, Height);
  Canvas.Brush.Style := bsClear;
  Canvas.Font.Assign(Font);
  Canvas.Font.Color := UI_COLOR_SLATE;
  Canvas.TextRect(LTextRect, FSimpleText,
    [tfLeft, tfVerticalCenter, tfSingleLine, tfEndEllipsis]);
end;

{ TUiEdit }

constructor TUiEdit.Create(AOwner: TComponent);
var
  LAccessible: TUiEditAccessible;
begin
  inherited Create(AOwner);
  FAccessibleName := '';
  FAccessibleDescription := '';
  LAccessible := TUiEditAccessible.Create(Self);
  FAccessibleImpl := LAccessible;
  FAccessibleRef := LAccessible;
end;

destructor TUiEdit.Destroy;
begin
  if FAccessibleImpl <> nil then
    TUiAccessibleBase(FAccessibleImpl).Detach;
  FAccessibleRef := nil;
  FAccessibleImpl := nil;
  inherited Destroy;
end;

procedure TUiEdit.SetAccessibleName(const AValue: string);
begin
  if FAccessibleName <> AValue then
  begin
    FAccessibleName := AValue;
    if HandleAllocated then
      NotifyWinEvent(EVENT_OBJECT_NAMECHANGE, Handle, OBJID_CLIENT,
        CHILDID_SELF);
  end;
end;

procedure TUiEdit.SetAccessibleDescription(const AValue: string);
begin
  if FAccessibleDescription <> AValue then
  begin
    FAccessibleDescription := AValue;
    if HandleAllocated then
      NotifyWinEvent(EVENT_OBJECT_DESCRIPTIONCHANGE, Handle, OBJID_CLIENT,
        CHILDID_SELF);
  end;
end;

procedure TUiEdit.WMGetObject(var Message: TMessage);
begin
  if (Message.LParam = LPARAM(OBJID_CLIENT)) and (FAccessibleRef <> nil) then
  begin
    Message.Result := LresultFromObject(IID_IAccessible, Message.WParam,
      FAccessibleRef);
    Exit;
  end;
  inherited;
end;

procedure TUiEdit.DoEnter;
begin
  inherited;
  if HandleAllocated then
    NotifyWinEvent(EVENT_OBJECT_FOCUS, Handle, OBJID_CLIENT, CHILDID_SELF);
end;

procedure TUiEdit.DoExit;
begin
  inherited;
  if HandleAllocated then
    NotifyWinEvent(EVENT_OBJECT_STATECHANGE, Handle, OBJID_CLIENT,
      CHILDID_SELF);
end;

procedure TUiEdit.Change;
begin
  inherited;
  if HandleAllocated then
    NotifyWinEvent(EVENT_OBJECT_VALUECHANGE, Handle, OBJID_CLIENT,
      CHILDID_SELF);
end;

{ TUiText }

constructor TUiText.Create(AOwner: TComponent);
var
  LAccessible: TUiTextAccessible;
begin
  inherited Create(AOwner);
  Transparent := True;
  TabStop := False;
  DoubleBuffered := True;
  LAccessible := TUiTextAccessible.Create(Self);
  FAccessibleImpl := LAccessible;
  FAccessibleRef := LAccessible;
end;

destructor TUiText.Destroy;
begin
  if FAccessibleImpl <> nil then
    TUiAccessibleBase(FAccessibleImpl).Detach;
  FAccessibleRef := nil;
  FAccessibleImpl := nil;
  inherited Destroy;
end;

procedure TUiText.WndProc(var Message: TMessage);
begin
  inherited;
  if (Message.Msg = WM_SETTEXT) and HandleAllocated then
  begin
    NotifyWinEvent(EVENT_OBJECT_NAMECHANGE, Handle, OBJID_CLIENT,
      CHILDID_SELF);
    NotifyWinEvent(EVENT_OBJECT_VALUECHANGE, Handle, OBJID_CLIENT,
      CHILDID_SELF);
  end;
end;

procedure TUiText.WMGetObject(var Message: TMessage);
begin
  if (Message.LParam = LPARAM(OBJID_CLIENT)) and (FAccessibleRef <> nil) then
  begin
    Message.Result := LresultFromObject(IID_IAccessible, Message.WParam,
      FAccessibleRef);
    Exit;
  end;
  inherited;
end;

initialization
  RegisterClasses([TRoundedPanel, TInputPanel, TIconBox, TFlatButton,
    TUiStatusBar, TUiEdit, TUiText]);

end.
