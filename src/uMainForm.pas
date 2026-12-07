unit uMainForm;

{$mode objfpc}{$H+}{$MINFPCONSTPREC 64}

interface

uses
  Windows, Messages, SysUtils, Classes, Controls, Forms, Dialogs, StdCtrls, ExtCtrls, Menus, Graphics, Math,
  uTypes, uFormat, uPrefs, uThemes, uTransport, uDeviceController, uDialogs,
  uFrameDmm, uFrameDmmTest, uFrameScope, uFrameScopeDecode, uFrameGen, uFrameBode;

type
  TMainForm = class(TForm)
  private
    FCtrl: TDeviceController;
    FPrefs: TViewPrefs;
    FPal: TThemePalette;
    FLastSnap: TUiSnapshot;
    FDirty: Boolean;
    FUpdatingUi: Boolean;
    FTimer: TTimer;
    FToastUntil: QWord;

    // Connect screen
    FPnlConnect: TPanel;
    FPnlConnCard: TPanel;
    FCbComPorts: TComboBox;
    FBtnRefreshPorts: TButton;
    FBtnConnectUsb: TButton;
    FEdWifiHost: TEdit;
    FBtnConnectWifi: TButton;
    FLblConnStatus: TLabel;
    FLblConnWarn: TLabel;
    FPorts: TSerialPortInfoArray;

    // Connected shell
    FPnlShell: TPanel;
    FPnlHeader: TPanel;
    FLblTitle: TLabel;
    FModeBtns: array[TMode] of TButton;
    FBtnRecBadge, FBtnGenBadge: TButton;
    FLblNotIso, FLblConnInfo: TLabel;
    FBtnRemote, FBtnShot, FBtnConsole, FBtnMore: TButton;
    FCbTheme: TComboBox;
    FPmMore: TPopupMenu;
    FMiInfo, FMiFiles, FMiDisconnect: TMenuItem;

    FPnlWsBar: TPanel;
    FBtnWsLive, FBtnWsTest, FBtnWsTrace, FBtnWsDecode: TButton;

    FPnlSignalWarn: TPanel;
    FLblSignalWarn: TLabel;
    FBtnSignalDismiss: TButton;

    FPnlStatusBar: TPanel;
    FLblStats: TLabel;
    FLblErrorToast: TLabel;

    FPnlConsole: TPanel;
    FMemoConsole: TMemo;
    FEdConsole: TEdit;
    FBtnConsoleSend, FBtnConsoleClear: TButton;
    FConsoleHistory: TStringList;
    FHistoryIdx: Integer;

    FPnlOverlay: TPanel;
    FLblOverlay: TLabel;

    FPnlWorkspaceHost: TPanel;
    FFrameDmm: TFrameDmm;
    FFrameDmmTest: TFrameDmmTest;
    FFrameScope: TFrameScope;
    FFrameScopeDecode: TFrameScopeDecode;
    FFrameGen: TFrameGen;
    FFrameBode: TFrameBode;

    FDlgFiles: TDlgFiles;
    FFwWarnShown: Boolean;
    FLastUiSeq: LongInt;

    procedure BuildConnectScreen;
    procedure BuildShell;
    procedure RefreshSerialPorts;
    procedure ApplyCurrentTheme;
    procedure SyncUiFromController;

    procedure OnTimerTick(Sender: TObject);
    procedure OnRefreshPortsClick(Sender: TObject);
    procedure OnConnectUsbClick(Sender: TObject);
    procedure OnConnectWifiClick(Sender: TObject);
    procedure OnModeBtnClick(Sender: TObject);
    procedure OnWsBtnClick(Sender: TObject);
    procedure OnRecBadgeClick(Sender: TObject);
    procedure OnGenBadgeClick(Sender: TObject);
    procedure OnRemoteClick(Sender: TObject);
    procedure OnShotClick(Sender: TObject);
    procedure OnConsoleToggleClick(Sender: TObject);
    procedure OnThemeChange(Sender: TObject);
    procedure OnMoreClick(Sender: TObject);
    procedure OnMoreInfoClick(Sender: TObject);
    procedure OnMoreFilesClick(Sender: TObject);
    procedure OnMoreDisconnectClick(Sender: TObject);
    procedure OnSignalDismissClick(Sender: TObject);
    procedure OnConsoleSendClick(Sender: TObject);
    procedure OnConsoleClearClick(Sender: TObject);
    procedure OnConsoleKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure OnFormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure OnFormKeyPress(Sender: TObject; var Key: Char);
    procedure OnFormCloseQuery(Sender: TObject; var CanClose: Boolean);

    procedure HandleDevUpdate(var Msg: TMessage); message WM_APP_DEV_UPDATE;
    procedure HandleDevToast(var Msg: TMessage); message WM_APP_DEV_TOAST;
    procedure HandleExportDone(var Msg: TMessage); message WM_APP_EXPORT_DONE;
    procedure HandleShotReady(var Msg: TMessage); message WM_APP_SHOT_READY;
    procedure HandleFilesList(var Msg: TMessage); message WM_APP_FILES_LIST;
    procedure HandleFileData(var Msg: TMessage); message WM_APP_FILE_DATA;
  protected
    procedure CreateWnd; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

var
  MainForm: TMainForm;

implementation

{ TMainForm }

constructor TMainForm.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  Caption := 'OpenOSC Panel — ZOYI ZT703S / ZT706S';
  Width := 1340;
  Height := 860;
  Constraints.MinWidth := 980;
  Constraints.MinHeight := 640;
  Position := poScreenCenter;
  KeyPreview := True;
  OnKeyDown := @OnFormKeyDown;
  OnKeyPress := @OnFormKeyPress;
  OnCloseQuery := @OnFormCloseQuery;

  FConsoleHistory := TStringList.Create;
  FHistoryIdx := -1;

  LoadViewPrefs(FPrefs);
  FPal := uThemes.GetPalette(ResolveTheme(FPrefs.ThemeChoice));

  FCtrl := TDeviceController.Create(Self.Handle);
  FCtrl.ApplyViewPrefs(FPrefs);

  BuildConnectScreen;
  BuildShell;
  RefreshSerialPorts;
  ApplyCurrentTheme;

  FTimer := TTimer.Create(Self);
  FTimer.Interval := 35;
  FTimer.OnTimer := @OnTimerTick;
  FTimer.Enabled := True;

  FLastUiSeq := -1;
  FDirty := True;
  SyncUiFromController;
end;

procedure TMainForm.CreateWnd;
begin
  inherited CreateWnd;
  if FCtrl <> nil then
    FCtrl.SetNotifyHwnd(Handle);
end;

destructor TMainForm.Destroy;
begin
  if FTimer <> nil then FTimer.Enabled := False;
  FreeAndNil(FCtrl);
  FreeAndNil(FConsoleHistory);
  inherited Destroy;
end;

procedure TMainForm.BuildConnectScreen;
begin
  FPnlConnect := TPanel.Create(Self);
  FPnlConnect.Parent := Self;
  FPnlConnect.Align := alClient;
  FPnlConnect.BevelOuter := bvNone;

  FPnlConnCard := TPanel.Create(Self);
  FPnlConnCard.Parent := FPnlConnect;
  FPnlConnCard.Width := 460;
  FPnlConnCard.Height := 370;
  FPnlConnCard.Left := (Width - 460) div 2;
  FPnlConnCard.Top := (Height - 370) div 2;
  FPnlConnCard.BevelOuter := bvLowered;

  with TLabel.Create(Self) do
  begin
    Parent := FPnlConnCard; Left := 24; Top := 20;
    Caption := 'OpenOSC Panel'; Font.Size := 18; Font.Style := [fsBold];
  end;
  with TLabel.Create(Self) do
  begin
    Parent := FPnlConnCard; Left := 24; Top := 54; Width := 410; WordWrap := True; Tag := 999;
    Caption := 'Desktop control panel for ZOYI ZT703S / ZT706S on OpenOSC firmware (0.21.4+).';
  end;

  // USB section
  with TLabel.Create(Self) do
  begin
    Parent := FPnlConnCard; Left := 24; Top := 98; Caption := 'USB Serial (COM Port)'; Font.Style := [fsBold];
  end;
  FCbComPorts := TComboBox.Create(Self);
  FCbComPorts.Parent := FPnlConnCard;
  FCbComPorts.Style := csDropDownList;
  FCbComPorts.Left := 24; FCbComPorts.Top := 122; FCbComPorts.Width := 326;

  FBtnRefreshPorts := TButton.Create(Self);
  FBtnRefreshPorts.Parent := FPnlConnCard;
  FBtnRefreshPorts.Caption := 'Refresh';
  FBtnRefreshPorts.Left := 358; FBtnRefreshPorts.Top := 121; FBtnRefreshPorts.Width := 76; FBtnRefreshPorts.Height := 25;
  FBtnRefreshPorts.OnClick := @OnRefreshPortsClick;

  FBtnConnectUsb := TButton.Create(Self);
  FBtnConnectUsb.Parent := FPnlConnCard;
  FBtnConnectUsb.Caption := 'Connect USB';
  FBtnConnectUsb.Left := 24; FBtnConnectUsb.Top := 154; FBtnConnectUsb.Width := 410; FBtnConnectUsb.Height := 32;
  FBtnConnectUsb.Font.Style := [fsBold];
  FBtnConnectUsb.OnClick := @OnConnectUsbClick;

  // Wi-Fi section
  with TLabel.Create(Self) do
  begin
    Parent := FPnlConnCard; Left := 24; Top := 202; Caption := 'Wi-Fi (Wireless Module WebSocket · port 5026)'; Font.Style := [fsBold];
  end;
  FEdWifiHost := TEdit.Create(Self);
  FEdWifiHost.Parent := FPnlConnCard;
  FEdWifiHost.Left := 24; FEdWifiHost.Top := 226; FEdWifiHost.Width := 280;
  FEdWifiHost.Text := FPrefs.WifiHost;

  FBtnConnectWifi := TButton.Create(Self);
  FBtnConnectWifi.Parent := FPnlConnCard;
  FBtnConnectWifi.Caption := 'Connect Wi-Fi';
  FBtnConnectWifi.Left := 312; FBtnConnectWifi.Top := 225; FBtnConnectWifi.Width := 122; FBtnConnectWifi.Height := 26;
  FBtnConnectWifi.OnClick := @OnConnectWifiClick;

  FLblConnStatus := TLabel.Create(Self);
  FLblConnStatus.Parent := FPnlConnCard;
  FLblConnStatus.Left := 24; FLblConnStatus.Top := 264; FLblConnStatus.Width := 410; FLblConnStatus.WordWrap := True;
  FLblConnStatus.Caption := '';

  FLblConnWarn := TLabel.Create(Self);
  FLblConnWarn.Parent := FPnlConnCard;
  FLblConnWarn.Left := 24; FLblConnWarn.Top := 304; FLblConnWarn.Width := 410; FLblConnWarn.WordWrap := True;
  FLblConnWarn.Font.Size := 8;
  FLblConnWarn.Caption := 'CAUTION: The USB port is not isolated. Probe ground is tied to your computer''s ground. Never measure mains while the cable is in.';
end;

procedure TMainForm.BuildShell;
var
  M: TMode;
  X: Integer;
  ConHdr, ConFoot: TPanel;
  Th: TThemeChoice;
const
  MODE_CAPS: array[TMode] of string = ('Multimeter', 'Oscilloscope', 'Generator', 'Bode');
begin
  FPnlShell := TPanel.Create(Self);
  FPnlShell.Parent := Self;
  FPnlShell.Align := alClient;
  FPnlShell.BevelOuter := bvNone;
  FPnlShell.Visible := False;

  // Header
  FPnlHeader := TPanel.Create(Self);
  FPnlHeader.Parent := FPnlShell;
  FPnlHeader.Align := alTop;
  FPnlHeader.Height := 44;
  FPnlHeader.BevelOuter := bvLowered;

  FLblTitle := TLabel.Create(Self);
  FLblTitle.Parent := FPnlHeader;
  FLblTitle.Left := 12; FLblTitle.Top := 12;
  FLblTitle.Caption := 'OpenOSC Panel';
  FLblTitle.Font.Size := 11;
  FLblTitle.Font.Style := [fsBold];

  X := 148;
  for M := Low(TMode) to High(TMode) do
  begin
    FModeBtns[M] := TButton.Create(Self);
    FModeBtns[M].Parent := FPnlHeader;
    FModeBtns[M].Caption := MODE_CAPS[M];
    FModeBtns[M].Tag := Ord(M);
    FModeBtns[M].Left := X; FModeBtns[M].Top := 8; FModeBtns[M].Width := 92; FModeBtns[M].Height := 28;
    FModeBtns[M].OnClick := @OnModeBtnClick;
    Inc(X, 96);
  end;

  FBtnRecBadge := TButton.Create(Self);
  FBtnRecBadge.Parent := FPnlHeader; FBtnRecBadge.Left := X + 6; FBtnRecBadge.Top := 9; FBtnRecBadge.Width := 68; FBtnRecBadge.Height := 26;
  FBtnRecBadge.Caption := '● REC'; FBtnRecBadge.Visible := False; FBtnRecBadge.OnClick := @OnRecBadgeClick;

  FBtnGenBadge := TButton.Create(Self);
  FBtnGenBadge.Parent := FPnlHeader; FBtnGenBadge.Left := X + 78; FBtnGenBadge.Top := 9; FBtnGenBadge.Width := 116; FBtnGenBadge.Height := 26;
  FBtnGenBadge.Visible := False; FBtnGenBadge.OnClick := @OnGenBadgeClick;

  // Right header controls
  FBtnMore := TButton.Create(Self);
  FBtnMore.Parent := FPnlHeader; FBtnMore.Caption := 'More ▾';
  FBtnMore.Left := Width - 74; FBtnMore.Top := 8; FBtnMore.Width := 64; FBtnMore.Height := 28;
  FBtnMore.Anchors := [akRight, akTop]; FBtnMore.OnClick := @OnMoreClick;

  FCbTheme := TComboBox.Create(Self);
  FCbTheme.Parent := FPnlHeader; FCbTheme.Style := csDropDownList;
  FCbTheme.Left := Width - 186; FCbTheme.Top := 9; FCbTheme.Width := 106;
  FCbTheme.Anchors := [akRight, akTop];
  for Th := Low(TThemeChoice) to High(TThemeChoice) do FCbTheme.Items.Add(ThemeLabel(Th));
  FCbTheme.ItemIndex := Ord(FPrefs.ThemeChoice);
  FCbTheme.OnChange := @OnThemeChange;

  FBtnConsole := TButton.Create(Self);
  FBtnConsole.Parent := FPnlHeader; FBtnConsole.Caption := 'Console';
  FBtnConsole.Left := Width - 258; FBtnConsole.Top := 8; FBtnConsole.Width := 66; FBtnConsole.Height := 28;
  FBtnConsole.Anchors := [akRight, akTop]; FBtnConsole.OnClick := @OnConsoleToggleClick;

  FBtnShot := TButton.Create(Self);
  FBtnShot.Parent := FPnlHeader; FBtnShot.Caption := 'Screen';
  FBtnShot.Left := Width - 324; FBtnShot.Top := 8; FBtnShot.Width := 60; FBtnShot.Height := 28;
  FBtnShot.Anchors := [akRight, akTop]; FBtnShot.OnClick := @OnShotClick;

  FBtnRemote := TButton.Create(Self);
  FBtnRemote.Parent := FPnlHeader; FBtnRemote.Caption := 'Local';
  FBtnRemote.Left := Width - 396; FBtnRemote.Top := 8; FBtnRemote.Width := 66; FBtnRemote.Height := 28;
  FBtnRemote.Anchors := [akRight, akTop]; FBtnRemote.OnClick := @OnRemoteClick;

  FLblConnInfo := TLabel.Create(Self);
  FLblConnInfo.Parent := FPnlHeader;
  FLblConnInfo.Left := Width - 670; FLblConnInfo.Top := 14; FLblConnInfo.Width := 266;
  FLblConnInfo.Alignment := taRightJustify;
  FLblConnInfo.Anchors := [akRight, akTop];
  FLblConnInfo.Font.Size := 8;

  FLblNotIso := TLabel.Create(Self);
  FLblNotIso.Parent := FPnlHeader;
  FLblNotIso.Left := Width - 755; FLblNotIso.Top := 14;
  FLblNotIso.Anchors := [akRight, akTop];
  FLblNotIso.Font.Size := 8; FLblNotIso.Font.Style := [fsBold];
  FLblNotIso.Caption := 'Not isolated';

  FPmMore := TPopupMenu.Create(Self);
  FMiInfo := TMenuItem.Create(FPmMore); FMiInfo.Caption := 'Device info & diagnostics'; FMiInfo.OnClick := @OnMoreInfoClick; FPmMore.Items.Add(FMiInfo);
  FMiFiles := TMenuItem.Create(FPmMore); FMiFiles.Caption := 'Files (screenshots, logs...)'; FMiFiles.OnClick := @OnMoreFilesClick; FPmMore.Items.Add(FMiFiles);
  FMiDisconnect := TMenuItem.Create(FPmMore); FMiDisconnect.Caption := 'Disconnect'; FMiDisconnect.OnClick := @OnMoreDisconnectClick; FPmMore.Items.Add(FMiDisconnect);

  // Workspace sub-bar
  FPnlWsBar := TPanel.Create(Self);
  FPnlWsBar.Parent := FPnlShell;
  FPnlWsBar.Align := alTop;
  FPnlWsBar.Height := 30;
  FPnlWsBar.BevelOuter := bvLowered;

  FBtnWsLive := TButton.Create(Self); FBtnWsLive.Parent := FPnlWsBar; FBtnWsLive.Caption := 'Live'; FBtnWsLive.Tag := Ord(wsLive);
  FBtnWsLive.Left := 12; FBtnWsLive.Top := 3; FBtnWsLive.Width := 74; FBtnWsLive.Height := 23; FBtnWsLive.OnClick := @OnWsBtnClick;

  FBtnWsTest := TButton.Create(Self); FBtnWsTest.Parent := FPnlWsBar; FBtnWsTest.Caption := 'Test'; FBtnWsTest.Tag := Ord(wsTest);
  FBtnWsTest.Left := 92; FBtnWsTest.Top := 3; FBtnWsTest.Width := 74; FBtnWsTest.Height := 23; FBtnWsTest.OnClick := @OnWsBtnClick;

  FBtnWsTrace := TButton.Create(Self); FBtnWsTrace.Parent := FPnlWsBar; FBtnWsTrace.Caption := 'Trace'; FBtnWsTrace.Tag := Ord(wsTrace);
  FBtnWsTrace.Left := 12; FBtnWsTrace.Top := 3; FBtnWsTrace.Width := 74; FBtnWsTrace.Height := 23; FBtnWsTrace.OnClick := @OnWsBtnClick;

  FBtnWsDecode := TButton.Create(Self); FBtnWsDecode.Parent := FPnlWsBar; FBtnWsDecode.Caption := 'Decoder'; FBtnWsDecode.Tag := Ord(wsDecoder);
  FBtnWsDecode.Left := 92; FBtnWsDecode.Top := 3; FBtnWsDecode.Width := 74; FBtnWsDecode.Height := 23; FBtnWsDecode.OnClick := @OnWsBtnClick;

  // Signal warning bar
  FPnlSignalWarn := TPanel.Create(Self);
  FPnlSignalWarn.Parent := FPnlShell;
  FPnlSignalWarn.Align := alBottom;
  FPnlSignalWarn.Height := 28;
  FPnlSignalWarn.BevelOuter := bvLowered;
  FPnlSignalWarn.Visible := False;

  FLblSignalWarn := TLabel.Create(Self);
  FLblSignalWarn.Parent := FPnlSignalWarn; FLblSignalWarn.Left := 12; FLblSignalWarn.Top := 6; FLblSignalWarn.Font.Size := 8;

  FBtnSignalDismiss := TButton.Create(Self);
  FBtnSignalDismiss.Parent := FPnlSignalWarn; FBtnSignalDismiss.Caption := 'Dismiss';
  FBtnSignalDismiss.Left := Width - 80; FBtnSignalDismiss.Top := 2; FBtnSignalDismiss.Width := 70; FBtnSignalDismiss.Height := 22;
  FBtnSignalDismiss.Anchors := [akRight, akTop]; FBtnSignalDismiss.OnClick := @OnSignalDismissClick;

  // Status bar
  FPnlStatusBar := TPanel.Create(Self);
  FPnlStatusBar.Parent := FPnlShell;
  FPnlStatusBar.Align := alBottom;
  FPnlStatusBar.Height := 26;
  FPnlStatusBar.BevelOuter := bvLowered;

  FLblStats := TLabel.Create(Self);
  FLblStats.Parent := FPnlStatusBar;
  FLblStats.Left := 12; FLblStats.Top := 5;
  FLblStats.Font.Name := 'Consolas'; FLblStats.Font.Size := 8;

  FLblErrorToast := TLabel.Create(Self);
  FLblErrorToast.Parent := FPnlStatusBar;
  FLblErrorToast.Left := 520; FLblErrorToast.Top := 5; FLblErrorToast.Width := 700;
  FLblErrorToast.Anchors := [akRight, akTop];
  FLblErrorToast.Alignment := taRightJustify;
  FLblErrorToast.Font.Size := 8; FLblErrorToast.Font.Style := [fsBold];

  // Right SCPI Console
  FPnlConsole := TPanel.Create(Self);
  FPnlConsole.Parent := FPnlShell;
  FPnlConsole.Align := alRight;
  FPnlConsole.Width := 340;
  FPnlConsole.BevelOuter := bvLowered;
  FPnlConsole.Visible := False;

  ConHdr := TPanel.Create(Self);
  ConHdr.Parent := FPnlConsole; ConHdr.Align := alTop; ConHdr.Height := 30; ConHdr.BevelOuter := bvNone;
  with TLabel.Create(Self) do
  begin
    Parent := ConHdr; Left := 10; Top := 7; Caption := 'SCPI Console'; Font.Style := [fsBold]; Tag := 999;
  end;
  FBtnConsoleClear := TButton.Create(Self);
  FBtnConsoleClear.Parent := ConHdr; FBtnConsoleClear.Caption := 'Clear';
  FBtnConsoleClear.Left := 272; FBtnConsoleClear.Top := 3; FBtnConsoleClear.Width := 60; FBtnConsoleClear.Height := 23;
  FBtnConsoleClear.OnClick := @OnConsoleClearClick;

  ConFoot := TPanel.Create(Self);
  ConFoot.Parent := FPnlConsole; ConFoot.Align := alBottom; ConFoot.Height := 36; ConFoot.BevelOuter := bvNone;
  FEdConsole := TEdit.Create(Self);
  FEdConsole.Parent := ConFoot; FEdConsole.Left := 6; FEdConsole.Top := 6; FEdConsole.Width := 260;
  FEdConsole.TextHint := '*IDN?, MEAS:FREQ?...';
  FEdConsole.OnKeyDown := @OnConsoleKeyDown;

  FBtnConsoleSend := TButton.Create(Self);
  FBtnConsoleSend.Parent := ConFoot; FBtnConsoleSend.Caption := 'Send';
  FBtnConsoleSend.Left := 272; FBtnConsoleSend.Top := 5; FBtnConsoleSend.Width := 60; FBtnConsoleSend.Height := 25;
  FBtnConsoleSend.OnClick := @OnConsoleSendClick;

  FMemoConsole := TMemo.Create(Self);
  FMemoConsole.Parent := FPnlConsole; FMemoConsole.Align := alClient;
  FMemoConsole.ReadOnly := True; FMemoConsole.ScrollBars := ssVertical;
  FMemoConsole.Font.Name := 'Consolas'; FMemoConsole.Font.Size := 9;

  // Workspace host
  FPnlWorkspaceHost := TPanel.Create(Self);
  FPnlWorkspaceHost.Parent := FPnlShell;
  FPnlWorkspaceHost.Align := alClient;
  FPnlWorkspaceHost.BevelOuter := bvNone;
  FPnlWorkspaceHost.BorderSpacing.Around := 8;

  // Overlay banner
  FPnlOverlay := TPanel.Create(Self);
  FPnlOverlay.Parent := FPnlWorkspaceHost;
  FPnlOverlay.Align := alTop;
  FPnlOverlay.Height := 32;
  FPnlOverlay.BevelOuter := bvLowered;
  FPnlOverlay.Visible := False;
  FLblOverlay := TLabel.Create(Self);
  FLblOverlay.Parent := FPnlOverlay; FLblOverlay.Left := 14; FLblOverlay.Top := 7;
  FLblOverlay.Font.Style := [fsBold];
  FLblOverlay.Caption := 'Switching mode on the device...';

  // Instrument frames
  FFrameDmm := TFrameDmm.CreateFrame(FPnlWorkspaceHost, FCtrl, FPal);
  FFrameDmm.Parent := FPnlWorkspaceHost; FFrameDmm.Align := alClient; FFrameDmm.Visible := False;

  FFrameDmmTest := TFrameDmmTest.CreateFrame(FPnlWorkspaceHost, FCtrl, FPal);
  FFrameDmmTest.Parent := FPnlWorkspaceHost; FFrameDmmTest.Align := alClient; FFrameDmmTest.Visible := False;

  FFrameScope := TFrameScope.CreateFrame(FPnlWorkspaceHost, FCtrl, FPal);
  FFrameScope.Parent := FPnlWorkspaceHost; FFrameScope.Align := alClient; FFrameScope.Visible := False;

  FFrameScopeDecode := TFrameScopeDecode.CreateFrame(FPnlWorkspaceHost, FCtrl, FPal);
  FFrameScopeDecode.Parent := FPnlWorkspaceHost; FFrameScopeDecode.Align := alClient; FFrameScopeDecode.Visible := False;

  FFrameGen := TFrameGen.CreateFrame(FPnlWorkspaceHost, FCtrl, FPal);
  FFrameGen.Parent := FPnlWorkspaceHost; FFrameGen.Align := alClient; FFrameGen.Visible := False;

  FFrameBode := TFrameBode.CreateFrame(FPnlWorkspaceHost, FCtrl, FPal);
  FFrameBode.Parent := FPnlWorkspaceHost; FFrameBode.Align := alClient; FFrameBode.Visible := False;
end;

procedure TMainForm.RefreshSerialPorts;
var
  I, BestIdx: Integer;
  Lbl: string;
begin
  FPorts := EnumerateSerialPorts;
  FCbComPorts.Items.Clear;
  BestIdx := -1;
  for I := 0 to High(FPorts) do
  begin
    Lbl := FPorts[I].FriendlyName;
    if FPorts[I].IsOpenOsc then Lbl := '[OpenOSC] ' + Lbl;
    FCbComPorts.Items.Add(Lbl);
    if (BestIdx < 0) and FPorts[I].IsOpenOsc then BestIdx := I
    else if (BestIdx < 0) and (FPorts[I].PortName = FPrefs.LastComPort) then BestIdx := I;
  end;
  if (BestIdx < 0) and (Length(FPorts) > 0) then BestIdx := 0;
  FCbComPorts.ItemIndex := BestIdx;
  FBtnConnectUsb.Enabled := Length(FPorts) > 0;
end;

procedure TMainForm.ApplyCurrentTheme;
var
  I: Integer;
begin
  FPal := uThemes.GetPalette(ResolveTheme(FPrefs.ThemeChoice));
  Color := FPal.Canvas;
  Font.Color := FPal.Fg;

  FPnlConnect.Color := FPal.Canvas;
  FPnlConnCard.Color := FPal.Panel;
  FPnlConnCard.Font.Color := FPal.Fg;
  for I := 0 to FPnlConnCard.ControlCount - 1 do
    if FPnlConnCard.Controls[I] is TLabel then
    begin
      if TLabel(FPnlConnCard.Controls[I]).Tag = 999 then TLabel(FPnlConnCard.Controls[I]).Font.Color := FPal.Muted
      else TLabel(FPnlConnCard.Controls[I]).Font.Color := FPal.Fg;
    end;
  FLblConnWarn.Font.Color := FPal.Amber;
  FEdWifiHost.Color := FPal.Canvas; FEdWifiHost.Font.Color := FPal.Fg;

  FPnlShell.Color := FPal.Canvas;
  FPnlWorkspaceHost.Color := FPal.Canvas;
  FPnlHeader.Color := FPal.Panel;
  FLblTitle.Font.Color := FPal.Fg;
  FLblConnInfo.Font.Color := FPal.Muted;
  FLblNotIso.Font.Color := FPal.Amber;
  FPnlWsBar.Color := FPal.Panel;
  FPnlSignalWarn.Color := FPal.Panel;
  FLblSignalWarn.Font.Color := FPal.Amber;
  FPnlStatusBar.Color := FPal.Panel;
  FLblStats.Font.Color := FPal.Muted;
  FLblErrorToast.Font.Color := FPal.Danger;
  FPnlConsole.Color := FPal.Panel;
  FMemoConsole.Color := FPal.Canvas; FMemoConsole.Font.Color := FPal.Fg;
  FEdConsole.Color := FPal.Canvas; FEdConsole.Font.Color := FPal.Fg;
  FPnlOverlay.Color := FPal.Surface;
  FLblOverlay.Font.Color := FPal.Amber;

  FFrameDmm.ApplyTheme(FPal);
  FFrameDmmTest.ApplyTheme(FPal);
  FFrameScope.ApplyTheme(FPal);
  FFrameScopeDecode.ApplyTheme(FPal);
  FFrameGen.ApplyTheme(FPal);
  FFrameBode.ApplyTheme(FPal);
end;

procedure TMainForm.OnTimerTick(Sender: TObject);
var
  Seq: LongInt;
begin
  FCtrl.Tick50ms;
  Seq := FCtrl.UiSeq;
  if FDirty or (FToastUntil > 0) or (Seq <> FLastUiSeq) then
    SyncUiFromController;
end;

procedure TMainForm.SyncUiFromController;
var
  S: TUiSnapshot;
  IsConnected: Boolean;
  M: TMode;
  ProfStr, SigWarnStr: string;
  Ws: TWorkspace;
  ResDlg: Integer;
begin
  FDirty := False;
  FLastUiSeq := FCtrl.UiSeq;
  FCtrl.GetSnapshot(S);
  FLastSnap := S;

  if S.FwWarnVisible and (not FFwWarnShown) then
  begin
    FFwWarnShown := True;
    ResDlg := MessageDlg(
      'Unrecognised or older firmware',
      Format('Device reported OpenOSC "%s". This panel expects %s or newer; some features may not work.', [S.FwWarnVersion, FW_MIN]),
      mtWarning, [mbYes, mbNo], 0
    );
    FCtrl.AnswerFwWarn(ResDlg = mrYes);
    FFwWarnShown := False;
  end;

  IsConnected := S.LinkState in [lsConnected, lsSwitching, lsReconnecting];
  FPnlConnect.Visible := not IsConnected;
  FPnlShell.Visible := IsConnected;

  if not IsConnected then
  begin
    if S.LinkState = lsConnecting then
      FLblConnStatus.Caption := 'Connecting...'
    else if (FToastUntil > 0) and (GetTickCount64 < FToastUntil) and (S.ErrorMsg <> '') then
    begin
      FLblConnStatus.Caption := S.ErrorMsg;
      FLblConnStatus.Font.Color := FPal.Danger;
    end
    else
      FLblConnStatus.Caption := '';
    FBtnConnectUsb.Enabled := (S.LinkState = lsDisconnected) and (Length(FPorts) > 0);
    FBtnConnectWifi.Enabled := S.LinkState = lsDisconnected;
    Exit;
  end;

  // Mode tabs
  for M := Low(TMode) to High(TMode) do
  begin
    FModeBtns[M].Enabled := S.Lease = '';
    if S.Mode = M then FModeBtns[M].Font.Style := [fsBold] else FModeBtns[M].Font.Style := [];
  end;

  FBtnRecBadge.Visible := (S.Logging or S.Armed) and not ((S.Mode = mdDmm) and (S.Workspaces[mdDmm] = wsLive));
  if S.Logging then FBtnRecBadge.Caption := '● REC' else FBtnRecBadge.Caption := '● ARMED';

  FBtnGenBadge.Visible := S.Gen.OutOn and (S.Mode <> mdGen);
  if FBtnGenBadge.Visible then
    FBtnGenBadge.Caption := Format('GEN %s %s', [SHAPE_LABELS[S.Gen.Shape], FmtHz(S.Gen.Freq, True)]);

  if S.Profile = prXDM1041 then ProfStr := 'XDM1041' else ProfStr := 'DS1052';
  if S.Par then ProfStr := ProfStr + ' · parallel';
  if S.Model = mdlZT706S then
    FLblConnInfo.Caption := Format('ZT706S · OpenOSC %s · %s', [S.Idn.Fw, ProfStr])
  else
    FLblConnInfo.Caption := Format('ZT703S · OpenOSC %s · %s', [S.Idn.Fw, ProfStr]);

  if S.Remote then begin FBtnRemote.Caption := 'Remote'; FBtnRemote.Font.Style := [fsBold]; end
  else begin FBtnRemote.Caption := 'Local'; FBtnRemote.Font.Style := []; end;

  FMiFiles.Enabled := FwHas(S.Idn.Fw, 'desktop') and (S.Lease = '');

  // Workspace sub-bar
  FPnlWsBar.Visible := S.Mode in [mdDmm, mdScope];
  FBtnWsLive.Visible := S.Mode = mdDmm;
  FBtnWsTest.Visible := S.Mode = mdDmm;
  FBtnWsTrace.Visible := S.Mode = mdScope;
  FBtnWsDecode.Visible := S.Mode = mdScope;

  Ws := S.Workspaces[S.Mode];
  if Ws = wsLive then FBtnWsLive.Font.Style := [fsBold] else FBtnWsLive.Font.Style := [];
  if Ws = wsTest then FBtnWsTest.Font.Style := [fsBold] else FBtnWsTest.Font.Style := [];
  if Ws = wsTrace then FBtnWsTrace.Font.Style := [fsBold] else FBtnWsTrace.Font.Style := [];
  if Ws = wsDecoder then FBtnWsDecode.Font.Style := [fsBold] else FBtnWsDecode.Font.Style := [];

  // Switching overlay
  FPnlOverlay.Visible := S.LinkState in [lsSwitching, lsReconnecting];
  if S.LinkState = lsReconnecting then FLblOverlay.Caption := 'Reconnecting to the device...'
  else FLblOverlay.Caption := 'Switching mode on the device...';

  // Signal warning
  SigWarnStr := SignalWarning(S.Signal, S.Via);
  FPnlSignalWarn.Visible := SigWarnStr <> '';
  FLblSignalWarn.Caption := SigWarnStr;

  // Status bar & toast
  FLblStats.Caption := S.StatsText;
  if (FToastUntil > 0) and (GetTickCount64 < FToastUntil) and (S.ErrorMsg <> '') then
    FLblErrorToast.Caption := S.ErrorMsg
  else
  begin
    FLblErrorToast.Caption := '';
    FToastUntil := 0;
  end;

  // Console log sync
  if FPnlConsole.Visible and (FMemoConsole.Lines.Count <> Length(S.ConsoleLog)) then
  begin
    FMemoConsole.Lines.BeginUpdate;
    try
      FMemoConsole.Lines.Clear;
      for Ws := Low(TWorkspace) to Low(TWorkspace) do ; // no-op
      FMemoConsole.Lines.AddStrings(S.ConsoleLog);
    finally
      FMemoConsole.Lines.EndUpdate;
    end;
    FMemoConsole.SelStart := Length(FMemoConsole.Text);
  end;

  // Active frame visibility & update
  FFrameDmm.Visible := (S.Mode = mdDmm) and (Ws = wsLive);
  FFrameDmmTest.Visible := (S.Mode = mdDmm) and (Ws = wsTest);
  FFrameScope.Visible := (S.Mode = mdScope) and (Ws = wsTrace);
  FFrameScopeDecode.Visible := (S.Mode = mdScope) and (Ws = wsDecoder);
  FFrameGen.Visible := S.Mode = mdGen;
  FFrameBode.Visible := S.Mode = mdBode;

  if FFrameDmm.Visible then FFrameDmm.UpdateFromSnapshot(S)
  else if FFrameDmmTest.Visible then FFrameDmmTest.UpdateFromSnapshot(S)
  else if FFrameScope.Visible then FFrameScope.UpdateFromSnapshot(S)
  else if FFrameScopeDecode.Visible then FFrameScopeDecode.UpdateFromSnapshot(S)
  else if FFrameGen.Visible then FFrameGen.UpdateFromSnapshot(S)
  else if FFrameBode.Visible then FFrameBode.UpdateFromSnapshot(S);
end;

procedure TMainForm.HandleDevUpdate(var Msg: TMessage);
begin
  FDirty := True;
end;

procedure TMainForm.HandleDevToast(var Msg: TMessage);
begin
  FToastUntil := GetTickCount64 + 8000;
  FDirty := True;
end;

procedure TMainForm.HandleExportDone(var Msg: TMessage);
var
  NameStr: string;
  Data: TBytes;
  Dlg: TSaveDialog;
  Fs: TFileStream;
begin
  FCtrl.TakePendingExport(NameStr, Data);
  if NameStr = '' then Exit;
  Dlg := TSaveDialog.Create(Self);
  try
    if NameStr.EndsWith('.sr') then
    begin
      Dlg.Filter := 'sigrok session (*.sr)|*.sr';
      Dlg.DefaultExt := 'sr';
    end
    else
    begin
      Dlg.Filter := 'CSV (*.csv)|*.csv';
      Dlg.DefaultExt := 'csv';
    end;
    Dlg.FileName := NameStr;
    if Dlg.Execute then
    begin
      Fs := TFileStream.Create(Dlg.FileName, fmCreate);
      try
        if Length(Data) > 0 then Fs.WriteBuffer(Data[0], Length(Data));
      finally
        Fs.Free;
      end;
    end;
  finally
    Dlg.Free;
  end;
end;

procedure TMainForm.HandleShotReady(var Msg: TMessage);
var
  Bmp: TBytes;
  Dlg: TDlgScreenshot;
begin
  FCtrl.TakePendingShot(Bmp);
  if Length(Bmp) = 0 then Exit;
  Dlg := TDlgScreenshot.CreateWithData(Self, Bmp, FPal);
  try
    Dlg.ShowModal;
  finally
    Dlg.Free;
  end;
end;

procedure TMainForm.HandleFilesList(var Msg: TMessage);
begin
  if FDlgFiles <> nil then FDlgFiles.HandleListReady;
end;

procedure TMainForm.HandleFileData(var Msg: TMessage);
begin
  if FDlgFiles <> nil then FDlgFiles.HandleFileReady;
end;

procedure TMainForm.OnRefreshPortsClick(Sender: TObject);
begin
  RefreshSerialPorts;
end;

procedure TMainForm.OnConnectUsbClick(Sender: TObject);
var
  Idx: Integer;
begin
  Idx := FCbComPorts.ItemIndex;
  if (Idx < 0) or (Idx > High(FPorts)) then Exit;
  FPrefs.LastComPort := FPorts[Idx].PortName;
  SaveViewPrefs(FPrefs);
  FCtrl.ConnectUsbAsync(FPorts[Idx].PortName);
end;

procedure TMainForm.OnConnectWifiClick(Sender: TObject);
begin
  FPrefs.WifiHost := Trim(FEdWifiHost.Text);
  if FPrefs.WifiHost = '' then FPrefs.WifiHost := 'openosc.local';
  SaveViewPrefs(FPrefs);
  FCtrl.ConnectWifiAsync(FPrefs.WifiHost);
end;

procedure TMainForm.OnModeBtnClick(Sender: TObject);
begin
  FCtrl.SetModeAsync(TMode(TButton(Sender).Tag));
end;

procedure TMainForm.OnWsBtnClick(Sender: TObject);
begin
  FCtrl.SetWorkspace(FLastSnap.Mode, TWorkspace(TButton(Sender).Tag));
end;

procedure TMainForm.OnRecBadgeClick(Sender: TObject);
begin
  FCtrl.SetWorkspace(mdDmm, wsLive);
  FCtrl.SetModeAsync(mdDmm);
end;

procedure TMainForm.OnGenBadgeClick(Sender: TObject);
begin
  FCtrl.SetModeAsync(mdGen);
end;

procedure TMainForm.OnRemoteClick(Sender: TObject);
begin
  FCtrl.SetRemoteAsync(not FLastSnap.Remote);
end;

procedure TMainForm.OnShotClick(Sender: TObject);
begin
  FCtrl.TakeScreenshotAsync;
end;

procedure TMainForm.OnConsoleToggleClick(Sender: TObject);
begin
  FPnlConsole.Visible := not FPnlConsole.Visible;
  if FPnlConsole.Visible then FBtnConsole.Font.Style := [fsBold] else FBtnConsole.Font.Style := [];
  FDirty := True;
end;

procedure TMainForm.OnThemeChange(Sender: TObject);
begin
  if FCbTheme.ItemIndex < 0 then Exit;
  FPrefs.ThemeChoice := TThemeChoice(FCbTheme.ItemIndex);
  SaveViewPrefs(FPrefs);
  ApplyCurrentTheme;
end;

procedure TMainForm.OnMoreClick(Sender: TObject);
var Pt: TPoint;
begin
  Pt := FBtnMore.ClientToScreen(Point(0, FBtnMore.Height));
  FPmMore.PopUp(Pt.X, Pt.Y);
end;

procedure TMainForm.OnMoreInfoClick(Sender: TObject);
begin
  if not FPnlConsole.Visible then OnConsoleToggleClick(nil);
  FCtrl.DeviceInfoAsync;
end;

procedure TMainForm.OnMoreFilesClick(Sender: TObject);
begin
  FDlgFiles := TDlgFiles.CreateWithCtrl(Self, FCtrl, FPal);
  try
    FDlgFiles.ShowModal;
  finally
    FDlgFiles := nil;
  end;
end;

procedure TMainForm.OnMoreDisconnectClick(Sender: TObject);
begin
  FCtrl.DisconnectAsync;
end;

procedure TMainForm.OnSignalDismissClick(Sender: TObject);
begin
  FCtrl.DismissSignalWarning;
end;

procedure TMainForm.OnConsoleSendClick(Sender: TObject);
var
  Cmd: string;
begin
  Cmd := Trim(FEdConsole.Text);
  if Cmd = '' then Exit;
  FEdConsole.Text := '';
  if BlockedHeader(Cmd) then
  begin
    FMemoConsole.Lines.Add('> ' + Cmd);
    FMemoConsole.Lines.Add('<blocked: firmware upload and recovery commands are disabled in this panel>');
    Exit;
  end;
  FConsoleHistory.Add(Cmd);
  if FConsoleHistory.Count > 50 then FConsoleHistory.Delete(0);
  FHistoryIdx := -1;
  FCtrl.ConsoleSendAsync(Cmd);
end;

procedure TMainForm.OnConsoleClearClick(Sender: TObject);
begin
  FMemoConsole.Lines.Clear;
end;

procedure TMainForm.OnConsoleKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    Key := 0;
    OnConsoleSendClick(nil);
  end
  else if (Key = VK_UP) and (FConsoleHistory.Count > 0) then
  begin
    Key := 0;
    if FHistoryIdx < 0 then FHistoryIdx := FConsoleHistory.Count - 1
    else if FHistoryIdx > 0 then Dec(FHistoryIdx);
    FEdConsole.Text := FConsoleHistory[FHistoryIdx];
    FEdConsole.SelStart := Length(FEdConsole.Text);
  end
  else if (Key = VK_DOWN) and (FConsoleHistory.Count > 0) then
  begin
    Key := 0;
    if (FHistoryIdx >= 0) and (FHistoryIdx + 1 < FConsoleHistory.Count) then
    begin
      Inc(FHistoryIdx);
      FEdConsole.Text := FConsoleHistory[FHistoryIdx];
      FEdConsole.SelStart := Length(FEdConsole.Text);
    end
    else
    begin
      FHistoryIdx := -1;
      FEdConsole.Text := '';
    end;
  end;
end;

procedure TMainForm.OnFormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  Ac: TWinControl;
begin
  Ac := ActiveControl;
  if (Ac is TCustomEdit) or (Ac is TCustomComboBox) then Exit;
  if FFrameScope.Visible and FFrameScope.HandleKeyDown(Key, Shift) then
    Key := 0;
end;

procedure TMainForm.OnFormKeyPress(Sender: TObject; var Key: Char);
var
  Ac: TWinControl;
begin
  Ac := ActiveControl;
  if (Ac is TCustomEdit) or (Ac is TCustomComboBox) then Exit;
  if FFrameGen.Visible then
    FFrameGen.HandleFormKeyPress(Key);
end;

procedure TMainForm.OnFormCloseQuery(Sender: TObject; var CanClose: Boolean);
var
  FirstT, LastT, Coulombs: Double;
  ValidCnt: Integer;
  HasUnsaved: Boolean;
begin
  FCtrl.ExtractViewPrefs(FPrefs);
  SaveViewPrefs(FPrefs);
  FCtrl.GetRecordingBounds(FirstT, LastT, Coulombs, ValidCnt);
  HasUnsaved := FLastSnap.Bode.Running or (Length(FLastSnap.Bode.Points) > 0);
  if HasUnsaved then
  begin
    CanClose := MessageDlg('Unsaved Bode results', 'A Bode sweep or results are in memory. Close anyway?',
      mtConfirmation, [mbYes, mbNo], 0) = mrYes;
  end
  else
    CanClose := True;
end;

end.
