unit uFrameDmm;

{$mode objfpc}{$H+}{$MINFPCONSTPREC 64}

interface

uses
  Windows, SysUtils, Classes, Controls, Forms, StdCtrls, ExtCtrls, Dialogs, Graphics, Math, DateUtils,
  uTypes, uFormat, uThermocouple, uDsp, uRecording, uThemes, uDeviceController;

type
  TFrameDmm = class(TPanel)
  private
    FCtrl: TDeviceController;
    FPal: TThemePalette;
    FLastSnap: TUiSnapshot;

    // Layout
    FSideScroll: TScrollBox;
    FMainPanel: TPanel;

    // Readout
    FPnlReadout: TPanel;
    FLblFuncTitle: TLabel;
    FLblBadges: TLabel;
    FLblReading: TLabel;
    FLblUnit: TLabel;
    FLblDanger: TLabel;
    FLblProbeWarn: TLabel;
    FLblMeta: TLabel;

    // Saved recovery banner
    FPnlSaved: TPanel;
    FLblSaved: TLabel;
    FBtnRestore: TButton;
    FBtnDiscard: TButton;

    // Trend / Histogram
    FPnlChart: TPanel;
    FBtnModeLine: TButton;
    FBtnModeHist: TButton;
    FWinBtns: array[0..4] of TButton;
    FBtnAutoY: TButton;
    FEdYMin: TEdit;
    FEdYMax: TEdit;
    FBtnSetY: TButton;
    FLblHover: TLabel;
    FPbChart: TPaintBox;
    FChartBmp: TBitmap;
    FChartHistMode: Boolean;
    FHoverX: Integer;
    FHoverIn: Boolean;

    // Stats
    FPnlStats: TPanel;
    FLblStatsRow: TLabel;

    // Sidebar: Function
    FPnlFunc: TPanel;
    FFuncBtns: array[0..8] of TButton;

    // Sidebar: Range
    FPnlRange: TPanel;
    FBtnRangeAuto: TButton;
    FCbRange: TComboBox;

    // Sidebar: Hold & Rel
    FPnlHold: TPanel;
    FHoldModeBtns: array[THoldMode] of TButton;
    FBtnHold: TButton;
    FBtnRel: TButton;
    FLblHoldNote: TLabel;

    // Sidebar: Thermocouple
    FPnlTc: TPanel;
    FTcBtns: array[TTcType] of TButton;
    FEdCj: TEdit;
    FBtnSetCj: TButton;
    FLblTcNote: TLabel;

    // Sidebar: Logging
    FPnlLog: TPanel;
    FBtnLogStartStop: TButton;
    FBtnLogClear: TButton;
    FBtnLogCsv: TButton;
    FChkStartTrig: TCheckBox;
    FCbStartDir: TComboBox;
    FEdStartVal: TEdit;
    FChkStopTrig: TCheckBox;
    FCbStopDir: TComboBox;
    FEdStopVal: TEdit;
    FChkRepeat: TCheckBox;
    FBtnApplyTrig: TButton;
    FLblLogBlocked: TLabel;

    FPrevFuncWasCurrent: Boolean;
    FProbeWarnUntil: QWord;
    FShowingHazard: Boolean;
    FStatsCache: TDmmStats;
    FUpdatingUi: Boolean;

    function ApplyTrigFromUi(QuietOnInvalid: Boolean): Boolean;
    procedure BuildUi;
    procedure OnFuncBtnClick(Sender: TObject);
    procedure OnRangeAutoClick(Sender: TObject);
    procedure OnRangeSelect(Sender: TObject);
    procedure OnHoldModeClick(Sender: TObject);
    procedure OnHoldClick(Sender: TObject);
    procedure OnRelClick(Sender: TObject);
    procedure OnTcBtnClick(Sender: TObject);
    procedure OnSetCjClick(Sender: TObject);
    procedure OnChartModeClick(Sender: TObject);
    procedure OnWinBtnClick(Sender: TObject);
    procedure OnAutoYClick(Sender: TObject);
    procedure OnSetYClick(Sender: TObject);
    procedure OnLogStartStopClick(Sender: TObject);
    procedure OnLogClearClick(Sender: TObject);
    procedure OnLogCsvClick(Sender: TObject);
    procedure OnApplyTrigClick(Sender: TObject);
    procedure OnRestoreClick(Sender: TObject);
    procedure OnDiscardClick(Sender: TObject);
    procedure OnChartPaint(Sender: TObject);
    procedure OnChartMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure OnChartMouseLeave(Sender: TObject);
    procedure DrawTrendChart(C: TCanvas; W, H: Integer);
    procedure DrawHistChart(C: TCanvas; W, H: Integer);
  public
    constructor CreateFrame(AOwner: TComponent; ACtrl: TDeviceController; const Pal: TThemePalette);
    destructor Destroy; override;
    procedure ApplyTheme(const Pal: TThemePalette);
    procedure UpdateFromSnapshot(const S: TUiSnapshot);
    procedure RedrawChart;
  end;

implementation

const
  FUNC_GROUPS: array[0..8] of record Primary, Alt: TDmmFunc; HasAlt: Boolean; Cap: string; end = (
    (Primary: dfVDC; Alt: dfVAC; HasAlt: True; Cap: 'V DC/AC'),
    (Primary: dfRES; Alt: dfRES; HasAlt: False; Cap: 'Ω'),
    (Primary: dfCONT; Alt: dfCONT; HasAlt: False; Cap: '•)) Cont'),
    (Primary: dfDIOD; Alt: dfDIOD; HasAlt: False; Cap: '→| Diode'),
    (Primary: dfCAP; Alt: dfCAP; HasAlt: False; Cap: '⊣⊢ Cap'),
    (Primary: dfADC; Alt: dfAAC; HasAlt: True; Cap: 'A DC/AC'),
    (Primary: dfMVDC; Alt: dfMVAC; HasAlt: True; Cap: 'mV DC/AC'),
    (Primary: dfTEMP; Alt: dfTEMP; HasAlt: False; Cap: '°C Temp'),
    (Primary: dfMADC; Alt: dfMAAC; HasAlt: True; Cap: 'mA DC/AC')
  );

  WIN_LABELS: array[0..4] of string = ('10s', '1m', '10m', '1h', 'All');

function IsCurrentFunc(F: TDmmFunc): Boolean;
begin
  Result := F in [dfADC, dfAAC, dfMADC, dfMAAC];
end;

function SiRangeLabel(V: Double; const Base: string): string;
var
  Sc: TDmmScale;
begin
  Sc := ScaleFor(V, Base);
  Result := FmtPrecision(V / Sc.Divisor, 4) + ' ' + Sc.UnitStr;
end;

{ TFrameDmm }

constructor TFrameDmm.CreateFrame(AOwner: TComponent; ACtrl: TDeviceController; const Pal: TThemePalette);
begin
  inherited Create(AOwner);
  BevelOuter := bvNone;
  Caption := '';
  FCtrl := ACtrl;
  FPal := Pal;
  FChartBmp := TBitmap.Create;
  FStatsCache := TDmmStats.Create;
  FHoverX := -1;
  BuildUi;
  ApplyTheme(Pal);
end;

destructor TFrameDmm.Destroy;
begin
  FStatsCache.Free;
  FChartBmp.Free;
  inherited Destroy;
end;

procedure TFrameDmm.BuildUi;
var
  I, X, Y: Integer;
  Hm: THoldMode;
  Tc: TTcType;
  TopBar, ChartHdr, LogBtns: TPanel;

  function MakeCard(AParent: TWinControl; const TitleText: string; H: Integer): TPanel;
  var
    Lbl: TLabel;
  begin
    Result := TPanel.Create(Self);
    Result.Parent := AParent;
    Result.Align := alTop;
    Result.Height := H;
    Result.BorderSpacing.Bottom := 8;
    Result.BevelOuter := bvLowered;
    Result.Caption := '';
    Lbl := TLabel.Create(Self);
    Lbl.Parent := Result;
    Lbl.Left := 10; Lbl.Top := 6;
    Lbl.Caption := TitleText;
    Lbl.Font.Style := [fsBold];
    Lbl.Font.Size := 9;
    Lbl.Tag := 999; // muted header tag
  end;

begin
  FSideScroll := TScrollBox.Create(Self);
  FSideScroll.Parent := Self;
  FSideScroll.Align := alRight;
  FSideScroll.Width := 320;
  FSideScroll.BorderStyle := bsNone;
  FSideScroll.ChildSizing.LeftRightSpacing := 6;
  FSideScroll.ChildSizing.TopBottomSpacing := 4;

  FMainPanel := TPanel.Create(Self);
  FMainPanel.Parent := Self;
  FMainPanel.Align := alClient;
  FMainPanel.BevelOuter := bvNone;
  FMainPanel.BorderSpacing.Right := 8;

  // Readout card
  FPnlReadout := TPanel.Create(Self);
  FPnlReadout.Parent := FMainPanel;
  FPnlReadout.Align := alTop;
  FPnlReadout.Height := 228;
  FPnlReadout.BorderSpacing.Bottom := 8;
  FPnlReadout.BevelOuter := bvLowered;

  TopBar := TPanel.Create(Self);
  TopBar.Parent := FPnlReadout;
  TopBar.Align := alTop;
  TopBar.Height := 36;
  TopBar.BevelOuter := bvNone;
  TopBar.BorderSpacing.Left := 14;
  TopBar.BorderSpacing.Right := 14;
  TopBar.BorderSpacing.Top := 6;

  FLblFuncTitle := TLabel.Create(Self);
  FLblFuncTitle.Parent := TopBar;
  FLblFuncTitle.Align := alLeft;
  FLblFuncTitle.Layout := tlCenter;
  FLblFuncTitle.Font.Size := 16;
  FLblFuncTitle.Font.Style := [fsBold];
  FLblFuncTitle.Caption := 'DC Voltage';

  FLblBadges := TLabel.Create(Self);
  FLblBadges.Parent := TopBar;
  FLblBadges.Align := alRight;
  FLblBadges.Layout := tlCenter;
  FLblBadges.Alignment := taRightJustify;
  FLblBadges.Font.Size := 12;
  FLblBadges.Font.Style := [fsBold];
  FLblBadges.Caption := '';

  FLblReading := TLabel.Create(Self);
  FLblReading.Parent := FPnlReadout;
  FLblReading.AutoSize := False;
  FLblReading.Left := 14; FLblReading.Top := 40;
  FLblReading.Width := 466; FLblReading.Height := 112;
  FLblReading.Alignment := taRightJustify;
  FLblReading.Layout := tlCenter;
  FLblReading.Font.Name := 'Consolas';
  FLblReading.Font.Size := 72;
  FLblReading.Font.Style := [fsBold];
  FLblReading.Caption := '—';

  FLblUnit := TLabel.Create(Self);
  FLblUnit.Parent := FPnlReadout;
  FLblUnit.AutoSize := False;
  FLblUnit.Left := 516; FLblUnit.Top := 40;
  FLblUnit.Width := 160; FLblUnit.Height := 112;
  FLblUnit.Layout := tlCenter;
  FLblUnit.Font.Name := 'Consolas';
  FLblUnit.Font.Size := 72;
  FLblUnit.Font.Style := [fsBold];
  FLblUnit.Caption := 'V';

  FLblDanger := TLabel.Create(Self);
  FLblDanger.Parent := FPnlReadout;
  FLblDanger.Left := 14; FLblDanger.Top := 156;
  FLblDanger.Font.Style := [fsBold];
  FLblDanger.Visible := False;

  FLblProbeWarn := TLabel.Create(Self);
  FLblProbeWarn.Parent := FPnlReadout;
  FLblProbeWarn.Left := 14; FLblProbeWarn.Top := 176;
  FLblProbeWarn.Font.Style := [fsBold];
  FLblProbeWarn.Caption := 'Check the probes: move the red lead out of the A / mA jack.';
  FLblProbeWarn.Visible := False;

  FLblMeta := TLabel.Create(Self);
  FLblMeta.Parent := FPnlReadout;
  FLblMeta.Left := 14; FLblMeta.Top := 198;
  FLblMeta.Font.Name := 'Consolas';
  FLblMeta.Font.Size := 10;
  FLblMeta.Caption := 'Range: —   |   Secondary: —   |   Resolution: —   |   Samples: 0';

  // Saved recording banner
  FPnlSaved := TPanel.Create(Self);
  FPnlSaved.Parent := FMainPanel;
  FPnlSaved.Align := alTop;
  FPnlSaved.Height := 42;
  FPnlSaved.BorderSpacing.Bottom := 8;
  FPnlSaved.BevelOuter := bvLowered;
  FPnlSaved.Visible := False;

  FLblSaved := TLabel.Create(Self);
  FLblSaved.Parent := FPnlSaved;
  FLblSaved.Align := alClient;
  FLblSaved.BorderSpacing.Left := 10;
  FLblSaved.BorderSpacing.Right := 8;
  FLblSaved.Layout := tlCenter;
  FLblSaved.Caption := 'Saved recording available';

  FBtnDiscard := TButton.Create(Self);
  FBtnDiscard.Parent := FPnlSaved;
  FBtnDiscard.Align := alRight;
  FBtnDiscard.Width := 80;
  FBtnDiscard.BorderSpacing.Top := 7;
  FBtnDiscard.BorderSpacing.Bottom := 7;
  FBtnDiscard.BorderSpacing.Right := 8;
  FBtnDiscard.Caption := 'Discard';
  FBtnDiscard.OnClick := @OnDiscardClick;

  FBtnRestore := TButton.Create(Self);
  FBtnRestore.Parent := FPnlSaved;
  FBtnRestore.Align := alRight;
  FBtnRestore.Width := 80;
  FBtnRestore.BorderSpacing.Top := 7;
  FBtnRestore.BorderSpacing.Bottom := 7;
  FBtnRestore.BorderSpacing.Right := 6;
  FBtnRestore.Caption := 'Restore';
  FBtnRestore.OnClick := @OnRestoreClick;

  // Stats card at bottom
  FPnlStats := TPanel.Create(Self);
  FPnlStats.Parent := FMainPanel;
  FPnlStats.Align := alBottom;
  FPnlStats.Height := 52;
  FPnlStats.BorderSpacing.Top := 8;
  FPnlStats.BevelOuter := bvLowered;

  FLblStatsRow := TLabel.Create(Self);
  FLblStatsRow.Parent := FPnlStats;
  FLblStatsRow.Left := 14; FLblStatsRow.Top := 16;
  FLblStatsRow.Font.Name := 'Consolas';
  FLblStatsRow.Font.Size := 10;
  FLblStatsRow.Caption := 'n: 0   Min: —   Max: —   Mean: —   σ: —';

  // Chart card
  FPnlChart := TPanel.Create(Self);
  FPnlChart.Parent := FMainPanel;
  FPnlChart.Align := alClient;
  FPnlChart.BevelOuter := bvLowered;

  ChartHdr := TPanel.Create(Self);
  ChartHdr.Parent := FPnlChart;
  ChartHdr.Align := alTop;
  ChartHdr.Height := 38;
  ChartHdr.BevelOuter := bvNone;

  FBtnModeLine := TButton.Create(Self);
  FBtnModeLine.Parent := ChartHdr;
  FBtnModeLine.Caption := 'Line';
  FBtnModeLine.Tag := 0;
  FBtnModeLine.Left := 8; FBtnModeLine.Top := 6; FBtnModeLine.Width := 54; FBtnModeLine.Height := 26;
  FBtnModeLine.OnClick := @OnChartModeClick;

  FBtnModeHist := TButton.Create(Self);
  FBtnModeHist.Parent := ChartHdr;
  FBtnModeHist.Caption := 'Histogram';
  FBtnModeHist.Tag := 1;
  FBtnModeHist.Left := 64; FBtnModeHist.Top := 6; FBtnModeHist.Width := 74; FBtnModeHist.Height := 26;
  FBtnModeHist.OnClick := @OnChartModeClick;

  X := 148;
  for I := 0 to 4 do
  begin
    FWinBtns[I] := TButton.Create(Self);
    FWinBtns[I].Parent := ChartHdr;
    FWinBtns[I].Caption := WIN_LABELS[I];
    FWinBtns[I].Tag := I;
    FWinBtns[I].Left := X; FWinBtns[I].Top := 6; FWinBtns[I].Width := 38; FWinBtns[I].Height := 26;
    FWinBtns[I].OnClick := @OnWinBtnClick;
    Inc(X, 40);
  end;

  FBtnAutoY := TButton.Create(Self);
  FBtnAutoY.Parent := ChartHdr;
  FBtnAutoY.Caption := 'Auto Y';
  FBtnAutoY.Left := 360; FBtnAutoY.Top := 6; FBtnAutoY.Width := 56; FBtnAutoY.Height := 26;
  FBtnAutoY.OnClick := @OnAutoYClick;

  FEdYMin := TEdit.Create(Self);
  FEdYMin.Parent := ChartHdr;
  FEdYMin.Left := 420; FEdYMin.Top := 7; FEdYMin.Width := 56;
  FEdYMin.TextHint := 'Min';

  FEdYMax := TEdit.Create(Self);
  FEdYMax.Parent := ChartHdr;
  FEdYMax.Left := 480; FEdYMax.Top := 7; FEdYMax.Width := 56;
  FEdYMax.TextHint := 'Max';

  FBtnSetY := TButton.Create(Self);
  FBtnSetY.Parent := ChartHdr;
  FBtnSetY.Caption := 'Y';
  FBtnSetY.Left := 540; FBtnSetY.Top := 6; FBtnSetY.Width := 30; FBtnSetY.Height := 26;
  FBtnSetY.OnClick := @OnSetYClick;

  FLblHover := TLabel.Create(Self);
  FLblHover.Parent := ChartHdr;
  FLblHover.Left := 578; FLblHover.Top := 11;
  FLblHover.Font.Name := 'Consolas';
  FLblHover.Font.Size := 8;
  FLblHover.Caption := '';

  FPbChart := TPaintBox.Create(Self);
  FPbChart.Parent := FPnlChart;
  FPbChart.Align := alClient;
  FPbChart.OnPaint := @OnChartPaint;
  FPbChart.OnMouseMove := @OnChartMouseMove;
  FPbChart.OnMouseLeave := @OnChartMouseLeave;

  // ---- Right Sidebar Cards (built bottom-to-top or top-to-bottom via alTop order) ----
  // Note: alTop panels stack in creation order if Top increases, so we set Top explicitly
  FPnlFunc := MakeCard(FSideScroll, 'Function', 124);
  FPnlFunc.Top := 0;
  for I := 0 to 8 do
  begin
    FFuncBtns[I] := TButton.Create(Self);
    FFuncBtns[I].Parent := FPnlFunc;
    FFuncBtns[I].Caption := FUNC_GROUPS[I].Cap;
    FFuncBtns[I].Tag := I;
    FFuncBtns[I].Left := 10 + (I mod 3) * 96;
    FFuncBtns[I].Top := 28 + (I div 3) * 30;
    FFuncBtns[I].Width := 92;
    FFuncBtns[I].Height := 26;
    FFuncBtns[I].OnClick := @OnFuncBtnClick;
  end;

  FPnlRange := MakeCard(FSideScroll, 'Range', 72);
  FPnlRange.Top := 200;
  FBtnRangeAuto := TButton.Create(Self);
  FBtnRangeAuto.Parent := FPnlRange;
  FBtnRangeAuto.Caption := 'Auto';
  FBtnRangeAuto.Left := 10; FBtnRangeAuto.Top := 30; FBtnRangeAuto.Width := 70; FBtnRangeAuto.Height := 26;
  FBtnRangeAuto.OnClick := @OnRangeAutoClick;

  FCbRange := TComboBox.Create(Self);
  FCbRange.Parent := FPnlRange;
  FCbRange.Style := csDropDownList;
  FCbRange.Left := 88; FCbRange.Top := 30; FCbRange.Width := 204;
  FCbRange.OnChange := @OnRangeSelect;

  FPnlHold := MakeCard(FSideScroll, 'Hold & Relative', 118);
  FPnlHold.Top := 300;
  X := 10;
  for Hm := Low(THoldMode) to High(THoldMode) do
  begin
    FHoldModeBtns[Hm] := TButton.Create(Self);
    FHoldModeBtns[Hm].Parent := FPnlHold;
    FHoldModeBtns[Hm].Caption := HOLD_MODE_LABELS[Hm];
    FHoldModeBtns[Hm].Tag := Ord(Hm);
    FHoldModeBtns[Hm].Left := X; FHoldModeBtns[Hm].Top := 28; FHoldModeBtns[Hm].Width := 68; FHoldModeBtns[Hm].Height := 24;
    FHoldModeBtns[Hm].OnClick := @OnHoldModeClick;
    Inc(X, 72);
  end;

  FBtnHold := TButton.Create(Self);
  FBtnHold.Parent := FPnlHold;
  FBtnHold.Caption := 'HOLD';
  FBtnHold.Left := 10; FBtnHold.Top := 58; FBtnHold.Width := 138; FBtnHold.Height := 26;
  FBtnHold.OnClick := @OnHoldClick;

  FBtnRel := TButton.Create(Self);
  FBtnRel.Parent := FPnlHold;
  FBtnRel.Caption := 'REL Δ';
  FBtnRel.Left := 154; FBtnRel.Top := 58; FBtnRel.Width := 138; FBtnRel.Height := 26;
  FBtnRel.OnClick := @OnRelClick;

  FLblHoldNote := TLabel.Create(Self);
  FLblHoldNote.Parent := FPnlHold;
  FLblHoldNote.Left := 10; FLblHoldNote.Top := 90;
  FLblHoldNote.Font.Size := 8;
  FLblHoldNote.Caption := '';

  FPnlTc := MakeCard(FSideScroll, 'Thermocouple', 114);
  FPnlTc.Top := 450;
  FPnlTc.Visible := False;
  X := 10;
  for Tc := Low(TTcType) to High(TTcType) do
  begin
    FTcBtns[Tc] := TButton.Create(Self);
    FTcBtns[Tc].Parent := FPnlTc;
    FTcBtns[Tc].Caption := TC_IDS[Tc];
    FTcBtns[Tc].Tag := Ord(Tc);
    FTcBtns[Tc].Left := X; FTcBtns[Tc].Top := 28; FTcBtns[Tc].Width := 33; FTcBtns[Tc].Height := 24;
    FTcBtns[Tc].OnClick := @OnTcBtnClick;
    Inc(X, 36);
  end;

  with TLabel.Create(Self) do
  begin
    Parent := FPnlTc;
    Left := 10; Top := 62;
    Caption := 'Junction °C:';
  end;
  FEdCj := TEdit.Create(Self);
  FEdCj.Parent := FPnlTc;
  FEdCj.Left := 94; FEdCj.Top := 58; FEdCj.Width := 74;
  FEdCj.Text := '25';

  FBtnSetCj := TButton.Create(Self);
  FBtnSetCj.Parent := FPnlTc;
  FBtnSetCj.Caption := 'Set';
  FBtnSetCj.Left := 174; FBtnSetCj.Top := 57; FBtnSetCj.Width := 56; FBtnSetCj.Height := 25;
  FBtnSetCj.OnClick := @OnSetCjClick;

  FLblTcNote := TLabel.Create(Self);
  FLblTcNote.Parent := FPnlTc;
  FLblTcNote.Left := 10; FLblTcNote.Top := 88;
  FLblTcNote.Font.Size := 8;
  FLblTcNote.Caption := '';

  FPnlLog := MakeCard(FSideScroll, 'Logging & Trigger', 242);
  FPnlLog.Top := 600;
  FBtnLogStartStop := TButton.Create(Self);
  FBtnLogStartStop.Parent := FPnlLog;
  FBtnLogStartStop.Caption := 'Start logging';
  FBtnLogStartStop.Left := 10; FBtnLogStartStop.Top := 28; FBtnLogStartStop.Width := 138; FBtnLogStartStop.Height := 28;
  FBtnLogStartStop.OnClick := @OnLogStartStopClick;

  FBtnLogClear := TButton.Create(Self);
  FBtnLogClear.Parent := FPnlLog;
  FBtnLogClear.Caption := 'Clear';
  FBtnLogClear.Left := 154; FBtnLogClear.Top := 28; FBtnLogClear.Width := 66; FBtnLogClear.Height := 28;
  FBtnLogClear.OnClick := @OnLogClearClick;

  FBtnLogCsv := TButton.Create(Self);
  FBtnLogCsv.Parent := FPnlLog;
  FBtnLogCsv.Caption := 'CSV';
  FBtnLogCsv.Left := 224; FBtnLogCsv.Top := 28; FBtnLogCsv.Width := 68; FBtnLogCsv.Height := 28;
  FBtnLogCsv.OnClick := @OnLogCsvClick;

  FChkStartTrig := TCheckBox.Create(Self);
  FChkStartTrig.Parent := FPnlLog;
  FChkStartTrig.Caption := 'Start when';
  FChkStartTrig.Left := 10; FChkStartTrig.Top := 68; FChkStartTrig.Width := 88;
  FCbStartDir := TComboBox.Create(Self);
  FCbStartDir.Parent := FPnlLog;
  FCbStartDir.Style := csDropDownList;
  FCbStartDir.Items.Add('>'); FCbStartDir.Items.Add('<'); FCbStartDir.ItemIndex := 0;
  FCbStartDir.Left := 104; FCbStartDir.Top := 66; FCbStartDir.Width := 48;
  FEdStartVal := TEdit.Create(Self);
  FEdStartVal.Parent := FPnlLog;
  FEdStartVal.Left := 158; FEdStartVal.Top := 66; FEdStartVal.Width := 134;
  FEdStartVal.TextHint := 'e.g. 100m, 5';

  FChkStopTrig := TCheckBox.Create(Self);
  FChkStopTrig.Parent := FPnlLog;
  FChkStopTrig.Caption := 'Stop when';
  FChkStopTrig.Left := 10; FChkStopTrig.Top := 98; FChkStopTrig.Width := 88;
  FCbStopDir := TComboBox.Create(Self);
  FCbStopDir.Parent := FPnlLog;
  FCbStopDir.Style := csDropDownList;
  FCbStopDir.Items.Add('>'); FCbStopDir.Items.Add('<'); FCbStopDir.ItemIndex := 1;
  FCbStopDir.Left := 104; FCbStopDir.Top := 96; FCbStopDir.Width := 48;
  FEdStopVal := TEdit.Create(Self);
  FEdStopVal.Parent := FPnlLog;
  FEdStopVal.Left := 158; FEdStopVal.Top := 96; FEdStopVal.Width := 134;
  FEdStopVal.TextHint := 'e.g. 50m, 1';

  FChkRepeat := TCheckBox.Create(Self);
  FChkRepeat.Parent := FPnlLog;
  FChkRepeat.Caption := 'Repeat';
  FChkRepeat.Left := 10; FChkRepeat.Top := 130; FChkRepeat.Width := 100;

  FBtnApplyTrig := TButton.Create(Self);
  FBtnApplyTrig.Parent := FPnlLog;
  FBtnApplyTrig.Caption := 'Apply trigger';
  FBtnApplyTrig.Left := 158; FBtnApplyTrig.Top := 126; FBtnApplyTrig.Width := 134; FBtnApplyTrig.Height := 26;
  FBtnApplyTrig.OnClick := @OnApplyTrigClick;

  FLblLogBlocked := TLabel.Create(Self);
  FLblLogBlocked.Parent := FPnlLog;
  FLblLogBlocked.Left := 10; FLblLogBlocked.Top := 160; FLblLogBlocked.Width := 284;
  FLblLogBlocked.WordWrap := True;
  FLblLogBlocked.Font.Size := 8;
  FLblLogBlocked.Caption := '';
  FLblLogBlocked.Visible := False;
end;

procedure TFrameDmm.ApplyTheme(const Pal: TThemePalette);
  procedure PaintPanel(P: TPanel);
  var I: Integer;
  begin
    P.Color := Pal.Panel;
    P.Font.Color := Pal.Fg;
    for I := 0 to P.ControlCount - 1 do
    begin
      if P.Controls[I] is TLabel then
      begin
        if TLabel(P.Controls[I]).Tag = 999 then TLabel(P.Controls[I]).Font.Color := Pal.Muted
        else TLabel(P.Controls[I]).Font.Color := Pal.Fg;
      end
      else if P.Controls[I] is TCheckBox then
        TCheckBox(P.Controls[I]).Font.Color := Pal.Fg
      else if P.Controls[I] is TPanel then
        PaintPanel(TPanel(P.Controls[I]))
      else if P.Controls[I] is TEdit then
      begin
        TEdit(P.Controls[I]).Color := Pal.Canvas;
        TEdit(P.Controls[I]).Font.Color := Pal.Fg;
      end;
    end;
  end;
begin
  FPal := Pal;
  Color := Pal.Canvas;
  FMainPanel.Color := Pal.Canvas;
  FSideScroll.Color := Pal.Canvas;
  PaintPanel(FPnlReadout);
  PaintPanel(FPnlSaved);
  PaintPanel(FPnlChart);
  PaintPanel(FPnlStats);
  PaintPanel(FPnlFunc);
  PaintPanel(FPnlRange);
  PaintPanel(FPnlHold);
  PaintPanel(FPnlTc);
  PaintPanel(FPnlLog);
  FLblLogBlocked.Font.Color := Pal.Amber;
  FLblBadges.Font.Color := Pal.Amber;
  FLblUnit.Font.Color := Pal.Fg;
  FLblDanger.Font.Color := Pal.Danger;
  FLblProbeWarn.Font.Color := Pal.Amber;
  FLblMeta.Font.Color := Pal.Muted;
  FLblHover.Font.Color := Pal.Muted;
  FLblHoldNote.Font.Color := Pal.Muted;
  FLblTcNote.Font.Color := Pal.Muted;
  RedrawChart;
end;

procedure TFrameDmm.UpdateFromSnapshot(const S: TUiSnapshot);
var
  EffFunc, RecEffFunc: TDmmFunc;
  EffHasTc: Boolean;
  EffTc: TTcType;
  Sc, RecSc: TDmmScale;
  RMax, RecRMax: Double;
  HasRMax, HasRecRMax, LiveReadingMatch, V022: Boolean;
  NumTxt, UnitTxt, Badges, SecTxt, RangeTxt, ResTxt, HazTxt: string;
  I: Integer;
  Hm: THoldMode;
  Tc: TTcType;
  BaseUnit: string;
  FirstT, LastT, Coulombs: Double;
  ValidCnt: Integer;
  ExtraDigits: Integer;
  MinTxt, MaxTxt, MeanTxt, SdTxt, U1, U2, U3, U4, ChgTxt: string;
  CurTrigKey, BlockReason: string;
  RecMatches, LiveStartTrig: Boolean;
begin
  FLastSnap := S;
  FUpdatingUi := True;
  try
    V022 := FwHas(S.Idn.Fw, 'v022');
    if S.HasTc and (((V022) and (S.Dmm.Func = dfTEMP)) or ((not V022) and (S.Dmm.Func = dfMVDC))) then
    begin
      EffFunc := dfTEMP; EffHasTc := True; EffTc := S.Tc;
    end
    else
    begin
      EffFunc := S.Dmm.Func; EffHasTc := False; EffTc := tcK;
    end;

    HasRMax := (S.Dmm.RangeIdx >= 0) and (S.Dmm.RangeIdx < Length(S.Ranges));
    if HasRMax then RMax := S.Ranges[S.Dmm.RangeIdx] else RMax := 1.0;
    Sc := DmmScale(EffFunc, RMax, HasRMax, S.Fahrenheit);

    FLblFuncTitle.Caption := DmmLabel(EffFunc, EffHasTc, EffTc);

    LiveReadingMatch := S.Reading.Valid and (S.Reading.Func = EffFunc) and
                        (S.Reading.HasTc = EffHasTc) and ((not EffHasTc) or (S.Reading.Tc = EffTc));

    if not LiveReadingMatch then
    begin
      NumTxt := '—'; UnitTxt := Sc.UnitStr;
      FLblReading.Font.Color := FPal.Muted;
    end
    else if S.Reading.Over then
    begin
      NumTxt := 'OL'; UnitTxt := Sc.UnitStr;
      FLblReading.Font.Color := FPal.Danger;
    end
    else if S.Reading.Blank then
    begin
      NumTxt := '—'; UnitTxt := Sc.UnitStr;
      FLblReading.Font.Color := FPal.Muted;
    end
    else
    begin
      if ((EffFunc = dfRES) or (EffFunc = dfCAP)) and V022 then
        DmmValueText(S.Reading.V, Sc, 0, NumTxt, UnitTxt)
      else
        DmmRangeText(S.Reading.V, Sc, 0, NumTxt, UnitTxt);
      if S.Dmm.Hold then FLblReading.Font.Color := FPal.Amber
      else FLblReading.Font.Color := FPal.Accent;
    end;
    FLblReading.Caption := NumTxt;
    FLblUnit.Caption := UnitTxt;

    Badges := '';
    if S.Dmm.Auto and (Length(S.Ranges) > 0) then Badges := Badges + '[AUTO] ';
    if S.Dmm.Rel then Badges := Badges + '[REL Δ] ';
    if S.Dmm.Hold then Badges := Badges + '[HOLD] ';
    if S.Logging then Badges := Badges + '[REC] '
    else if S.Armed then Badges := Badges + '[ARMED] ';
    if LiveReadingMatch and (not S.Dmm.Hold) and (not S.Reading.Blank) and (not S.Reading.Over) then
      Badges := Badges + '[LIVE]';
    FLblBadges.Caption := Trim(Badges);

    // Hazard warning
    HazTxt := '';
    if LiveReadingMatch then
      HazTxt := HazardCheck(S.Dmm.Func, S.Reading.HasV, S.Reading.V, S.Reading.Over,
        (Length(S.Ranges) > 0) and (S.Dmm.RangeIdx = Length(S.Ranges) - 1), S.VoltWarn, FShowingHazard);
    FShowingHazard := HazTxt <> '';
    FLblDanger.Visible := FShowingHazard;
    FLblDanger.Caption := '▲ ' + HazTxt;

    if FPrevFuncWasCurrent and (not IsCurrentFunc(S.Dmm.Func)) then
      FProbeWarnUntil := GetTickCount64 + 2000;
    FPrevFuncWasCurrent := IsCurrentFunc(S.Dmm.Func);
    FLblProbeWarn.Visible := GetTickCount64 < FProbeWarnUntil;

    if Length(S.Ranges) = 0 then RangeTxt := '—'
    else
    begin
      if S.Dmm.Auto then RangeTxt := 'Auto · ' else RangeTxt := '';
      if (S.Dmm.RangeIdx >= 0) and (S.Dmm.RangeIdx < Length(S.Ranges)) then
        RangeTxt := RangeTxt + SiRangeLabel(S.Ranges[S.Dmm.RangeIdx], DMM_FUNC_BASES[S.Dmm.Func])
      else
        RangeTxt := RangeTxt + '?';
    end;

    if (not LiveReadingMatch) or (not S.Reading.HasSec) then SecTxt := '—'
    else if (S.Dmm.Func in [dfVAC, dfMVAC, dfAAC, dfMAAC]) then SecTxt := SiRangeLabel(S.Reading.Sec, 'Hz')
    else if EffHasTc then SecTxt := FormatFloat('0.000', S.Reading.Sec * 1000.0, InvariantFS) + ' mV'
    else SecTxt := FloatToStr(S.Reading.Sec, InvariantFS);

    ResTxt := FormatFloat('0.' + StringOfChar('0', Sc.Dp), Power(10.0, -Sc.Dp), InvariantFS) + ' ' + Sc.UnitStr;
    FCtrl.GetRecordingBounds(FirstT, LastT, Coulombs, ValidCnt);
    FLblMeta.Caption := Format('Range: %s   |   Secondary: %s   |   Resolution: %s   |   Samples: %d',
      [RangeTxt, SecTxt, ResTxt, ValidCnt]);

    // Saved recovery banner
    FPnlSaved.Visible := S.SavedOffer.Available;
    if S.SavedOffer.Available then
      FLblSaved.Caption := Format('Unsaved recording found (%d readings of %s)',
        [S.SavedOffer.ValidCount, DmmLabel(S.SavedOffer.Meta.Func, S.SavedOffer.Meta.HasTc, S.SavedOffer.Meta.Tc)]);

    // Stats row
    if FCtrl.GetDmmStatsCopy(FStatsCache) then
    begin
      if S.Recorded.Valid then
      begin
        RecEffFunc := S.Recorded.Func;
        RecRMax := S.Recorded.RangeMax;
        HasRecRMax := S.Recorded.HasRangeMax;
        RecSc := DmmScale(RecEffFunc, RecRMax, HasRecRMax, S.Recorded.Fahrenheit);
      end
      else
        RecSc := Sc;
      ExtraDigits := 1;
      if ((EffFunc = dfRES) or (EffFunc = dfCAP)) and V022 then
      begin
        DmmValueText(FStatsCache.Run.MinVal, RecSc, 0, MinTxt, U1);
        DmmValueText(FStatsCache.Run.MaxVal, RecSc, 0, MaxTxt, U2);
        DmmValueText(FStatsCache.Run.Mean, RecSc, ExtraDigits, MeanTxt, U3);
      end
      else
      begin
        DmmRangeText(FStatsCache.Run.MinVal, RecSc, 0, MinTxt, U1);
        DmmRangeText(FStatsCache.Run.MaxVal, RecSc, 0, MaxTxt, U2);
        DmmRangeText(FStatsCache.Run.Mean, RecSc, ExtraDigits, MeanTxt, U3);
      end;
      DmmRangeText(RunStdDev(FStatsCache.Run), RecSc, ExtraDigits, SdTxt, U4);
      ChgTxt := '';
      if S.Recorded.Valid and (S.Recorded.Func in [dfADC, dfMADC]) then
        ChgTxt := '   Charge: ' + FmtCharge(Coulombs / 3600.0);
      FLblStatsRow.Caption := Format('n: %d   Min: %s %s   Max: %s %s   Mean: %s %s   σ: %s %s%s',
        [FStatsCache.Run.N, MinTxt, U1, MaxTxt, U2, MeanTxt, U3, SdTxt, U4, ChgTxt]);
    end
    else
      FLblStatsRow.Caption := 'n: 0   Min: —   Max: —   Mean: —   σ: —';

    // Function buttons
    for I := 0 to 8 do
    begin
      if (S.Dmm.Func = FUNC_GROUPS[I].Primary) or
         (FUNC_GROUPS[I].HasAlt and (S.Dmm.Func = FUNC_GROUPS[I].Alt)) then
        FFuncBtns[I].Font.Style := [fsBold]
      else
        FFuncBtns[I].Font.Style := [];
    end;

    // Range combo
    FBtnRangeAuto.Enabled := Length(S.Ranges) > 0;
    if S.Dmm.Auto then FBtnRangeAuto.Font.Style := [fsBold] else FBtnRangeAuto.Font.Style := [];
    if FCbRange.Items.Count <> Length(S.Ranges) then
    begin
      FCbRange.Items.Clear;
      for I := 0 to High(S.Ranges) do
        FCbRange.Items.Add(SiRangeLabel(S.Ranges[I], DMM_FUNC_BASES[S.Dmm.Func]));
    end;
    if (S.Dmm.RangeIdx >= 0) and (S.Dmm.RangeIdx < FCbRange.Items.Count) then
      FCbRange.ItemIndex := S.Dmm.RangeIdx;
    FCbRange.Enabled := (Length(S.Ranges) > 0) and (not S.Dmm.Auto);

    // Hold & Rel
    for Hm := Low(THoldMode) to High(THoldMode) do
      if S.Dmm.HoldMode = Hm then FHoldModeBtns[Hm].Font.Style := [fsBold]
      else FHoldModeBtns[Hm].Font.Style := [];
    if S.Dmm.Hold then FBtnHold.Font.Style := [fsBold] else FBtnHold.Font.Style := [];
    if S.Dmm.Rel then FBtnRel.Font.Style := [fsBold] else FBtnRel.Font.Style := [];

    // Thermocouple panel
    FPnlTc.Visible := (EffFunc = dfTEMP) or S.JunctionNeeded;
    for Tc := Low(TTcType) to High(TTcType) do
    begin
      if ((not EffHasTc) and (Tc = tcK)) or (EffHasTc and (EffTc = Tc)) then
        FTcBtns[Tc].Font.Style := [fsBold]
      else
        FTcBtns[Tc].Font.Style := [];
    end;
    if EffHasTc and (not V022) then
      FLblTcNote.Caption := 'App-converted DC mV (NIST ITS-90)'
    else if S.JunctionNeeded then
      FLblTcNote.Caption := 'Set manual junction °C for Type K'
    else
      FLblTcNote.Caption := 'Manual cold junction (-50..100 °C)';

    // Logging buttons & block reason
    RecMatches := (not S.Recorded.Valid) or (ValidCnt = 0) or
                  ((S.Recorded.Func = EffFunc) and
                   ((EffFunc <> dfTEMP) or ((S.Recorded.Fahrenheit = S.Fahrenheit) and (S.Recorded.HasTc = EffHasTc) and ((not EffHasTc) or (S.Recorded.Tc = EffTc)))));

    CurTrigKey := DMM_FUNC_IDS[EffFunc];
    if EffHasTc then CurTrigKey := CurTrigKey + ' ' + TC_IDS[EffTc];
    CurTrigKey := CurTrigKey + ' ' + DmmBase(EffFunc, S.Fahrenheit);
    LiveStartTrig := S.LogTrig.StartCond.Enabled and ((S.LogTrig.Key = '') or (S.LogTrig.Key = CurTrigKey));

    BlockReason := '';
    if S.SavedOffer.Available then
      BlockReason := 'Restore or discard the saved recording first.'
    else if (not S.Logging) and (ValidCnt >= REC_MAX) then
      BlockReason := 'Limit of 1,800,000 readings reached. Export CSV and Clear.'
    else if (not S.Logging) and (ValidCnt > 0) and (not RecMatches) then
      BlockReason := Format('Data is from %s. Switch back to it, or press Clear.',
        [DmmLabel(S.Recorded.Func, S.Recorded.HasTc, S.Recorded.Tc)]);

    if S.Logging then FBtnLogStartStop.Caption := 'Stop logging'
    else if S.Armed then FBtnLogStartStop.Caption := 'Disarm'
    else if LiveStartTrig then FBtnLogStartStop.Caption := 'Arm'
    else FBtnLogStartStop.Caption := 'Start logging';

    FBtnLogStartStop.Enabled := S.Logging or S.Armed or (BlockReason = '');
    FLblLogBlocked.Visible := (not S.Logging) and (not S.Armed) and (BlockReason <> '');
    FLblLogBlocked.Caption := BlockReason;

    FChkStartTrig.Enabled := not (S.Logging or S.Armed);
    FCbStartDir.Enabled := not (S.Logging or S.Armed);
    FEdStartVal.Enabled := not (S.Logging or S.Armed);

    FBtnLogClear.Enabled := (ValidCnt > 0) or (S.LinkState = lsConnected);
    FBtnLogCsv.Enabled := ValidCnt > 0;

    // Trend window buttons
    for I := 0 to 4 do
      if S.TrendWin = TREND_WINDOWS[I] then FWinBtns[I].Font.Style := [fsBold]
      else FWinBtns[I].Font.Style := [];
    if S.HasTrendY then FBtnAutoY.Font.Style := [] else FBtnAutoY.Font.Style := [fsBold];
  finally
    FUpdatingUi := False;
  end;
  RedrawChart;
end;

procedure TFrameDmm.RedrawChart;
begin
  FPbChart.Invalidate;
end;

procedure TFrameDmm.OnChartPaint(Sender: TObject);
var
  W, H: Integer;
begin
  W := FPbChart.Width;
  H := FPbChart.Height;
  if (W <= 4) or (H <= 4) then Exit;
  if (FChartBmp.Width <> W) or (FChartBmp.Height <> H) then
    FChartBmp.SetSize(W, H);
  if FChartHistMode then
    DrawHistChart(FChartBmp.Canvas, W, H)
  else
    DrawTrendChart(FChartBmp.Canvas, W, H);
  FPbChart.Canvas.Draw(0, 0, FChartBmp);
end;

procedure TFrameDmm.DrawTrendChart(C: TCanvas; W, H: Integer);
const
  PAD_L = 70; PAD_R = 16; PAD_T = 14; PAD_B = 26;
var
  FirstT, LastT, Coulombs, X0, X1, YLo, YHi, SpanY, V: Double;
  ValidCnt, PW, PH, I, Px, Py, PrevPx, PrevPy, NearI, HIdx: Integer;
  HasData, FirstPt: Boolean;
  Tr: TRecTrace;
  Sc: TDmmScale;
  EffFunc: TDmmFunc;
  EffRMax: Double;
  EffHasRMax, EffFahr: Boolean;
  WinSec: Integer;
  HoverT: Double;
  NumStr, UnitStr, TimeStr: string;
  TimePt: TDateTime;
begin
  C.Brush.Color := FPal.Plot;
  C.FillRect(0, 0, W, H);
  PW := W - PAD_L - PAD_R;
  PH := H - PAD_T - PAD_B;
  if (PW < 20) or (PH < 20) then Exit;

  HasData := FCtrl.GetRecordingBounds(FirstT, LastT, Coulombs, ValidCnt);
  if FLastSnap.Recorded.Valid then
  begin
    EffFunc := FLastSnap.Recorded.Func;
    EffRMax := FLastSnap.Recorded.RangeMax;
    EffHasRMax := FLastSnap.Recorded.HasRangeMax;
    EffFahr := FLastSnap.Recorded.Fahrenheit;
  end
  else
  begin
    EffFunc := FLastSnap.Dmm.Func;
    EffHasRMax := (FLastSnap.Dmm.RangeIdx >= 0) and (FLastSnap.Dmm.RangeIdx < Length(FLastSnap.Ranges));
    if EffHasRMax then EffRMax := FLastSnap.Ranges[FLastSnap.Dmm.RangeIdx] else EffRMax := 1.0;
    EffFahr := FLastSnap.Fahrenheit;
  end;
  Sc := DmmScale(EffFunc, EffRMax, EffHasRMax, EffFahr);

  WinSec := FLastSnap.TrendWin;
  if not HasData then
  begin
    X1 := NowUnixMs / 1000.0;
    if WinSec > 0 then X0 := X1 - WinSec else X0 := X1 - 60.0;
    YLo := -Sc.Lsd * 5;
    YHi := Sc.Lsd * 5;
    Tr.Count := 0;
  end
  else
  begin
    if WinSec > 0 then
    begin
      X1 := Max(LastT, FirstT + WinSec);
      X0 := X1 - WinSec;
      // Actually anchor right edge to LastT if logging or LastT > FirstT
      if LastT - FirstT > WinSec then begin X1 := LastT; X0 := LastT - WinSec; end
      else begin X0 := FirstT; X1 := FirstT + WinSec; end;
    end
    else
    begin
      X0 := FirstT;
      X1 := Max(LastT, FirstT + 1.0);
    end;
    Tr := FCtrl.DecimateRecording(X0, X1, PW);
    if FLastSnap.HasTrendY and (FLastSnap.TrendYKey = DMM_FUNC_IDS[EffFunc]) then
    begin
      YLo := FLastSnap.TrendYLo;
      YHi := FLastSnap.TrendYHi;
    end
    else
    begin
      WindowExtent(Tr.T, Tr.V, Tr.IsGap, Tr.Count, X0, X1, YLo, YHi);
      if IsInfinite(YLo) or IsInfinite(YHi) then
      begin
        YLo := -Sc.Lsd * 5;
        YHi := Sc.Lsd * 5;
      end
      else
        SpanAtLeast(YLo, YHi, 8.0 * Sc.Lsd, YLo, YHi);
    end;
  end;
  SpanY := Max(1e-12, YHi - YLo);

  // Grid
  C.Pen.Color := FPal.ChartGrid;
  C.Pen.Style := psDot;
  C.Font.Name := 'Consolas';
  C.Font.Size := 8;
  C.Font.Color := FPal.Muted;
  for I := 0 to 4 do
  begin
    Py := PAD_T + Round((I / 4.0) * PH);
    C.MoveTo(PAD_L, Py); C.LineTo(PAD_L + PW, Py);
    V := YHi - (I / 4.0) * SpanY;
    DmmRangeText(V, Sc, 0, NumStr, UnitStr);
    C.TextOut(4, Py - 6, NumStr);
  end;
  for I := 0 to 5 do
  begin
    Px := PAD_L + Round((I / 5.0) * PW);
    C.MoveTo(Px, PAD_T); C.LineTo(Px, PAD_T + PH);
    HoverT := X0 + (I / 5.0) * (X1 - X0);
    TimeStr := FormatDateTime('hh:nn:ss', UnixToDateTime(Round(HoverT), False));
    C.TextOut(Px - 22, PAD_T + PH + 4, TimeStr);
  end;

  C.Pen.Style := psSolid;
  C.Pen.Color := FPal.Border;
  C.Brush.Style := bsClear;
  C.Rectangle(PAD_L, PAD_T, PAD_L + PW, PAD_T + PH);
  C.Brush.Style := bsSolid;

  if (ValidCnt > 0) and (Tr.Count > 0) then
  begin
    C.Pen.Color := FPal.Accent;
    C.Pen.Width := 2;
    FirstPt := True;
    PrevPx := 0; PrevPy := 0;
    for I := 0 to Tr.Count - 1 do
    begin
      if Tr.IsGap[I] then
      begin
        FirstPt := True;
        Continue;
      end;
      Px := PAD_L + Round(((Tr.T[I] - X0) / Max(1e-9, X1 - X0)) * PW);
      Py := PAD_T + PH - Round(((Tr.V[I] - YLo) / SpanY) * PH);
      if Py < PAD_T then Py := PAD_T;
      if Py > PAD_T + PH then Py := PAD_T + PH;
      if FirstPt then
      begin
        C.MoveTo(Px, Py);
        C.LineTo(Px + 1, Py);
        C.MoveTo(Px, Py);
        FirstPt := False;
      end
      else
      begin
        // Stepped line: horizontal to Px at PrevPy, then vertical to Py
        C.LineTo(Px, PrevPy);
        C.LineTo(Px, Py);
      end;
      PrevPx := Px;
      PrevPy := Py;
    end;
    C.Pen.Width := 1;

    // Hover crosshair
    if FHoverIn and (FHoverX >= PAD_L) and (FHoverX <= PAD_L + PW) then
    begin
      HoverT := X0 + ((FHoverX - PAD_L) / PW) * (X1 - X0);
      NearI := Round(((FHoverX - PAD_L) / PW) * (Tr.Count - 1));
      HIdx := HeldIdx(Tr.T, Tr.Count, NearI, HoverT);
      C.Pen.Color := FPal.Muted;
      C.Pen.Style := psDash;
      C.MoveTo(FHoverX, PAD_T); C.LineTo(FHoverX, PAD_T + PH);
      C.Pen.Style := psSolid;
      if (HIdx >= 0) and (not Tr.IsGap[HIdx]) then
      begin
        DmmRangeText(Tr.V[HIdx], Sc, 0, NumStr, UnitStr);
        TimeStr := FormatDateTime('hh:nn:ss', UnixToDateTime(Round(HoverT), False));
        FLblHover.Caption := Format('%s  %s %s', [TimeStr, NumStr, UnitStr]);
      end
      else
        FLblHover.Caption := '';
    end;
  end
  else
  begin
    C.Font.Color := FPal.Muted;
    C.TextOut(PAD_L + PW div 2 - 70, PAD_T + PH div 2 - 8, 'No logged readings yet');
  end;
end;

procedure TFrameDmm.DrawHistChart(C: TCanvas; W, H: Integer);
const
  PAD_L = 56; PAD_R = 16; PAD_T = 14; PAD_B = 26;
var
  PW, PH, I, MaxCnt, Bx, Bw, Bh: Integer;
  Sc: TDmmScale;
  EffFunc: TDmmFunc;
  EffRMax: Double;
  EffHasRMax, EffFahr: Boolean;
  Bins: THistBinArray;
  NumStr, UnitStr: string;
begin
  C.Brush.Color := FPal.Plot;
  C.FillRect(0, 0, W, H);
  PW := W - PAD_L - PAD_R;
  PH := H - PAD_T - PAD_B;
  if (PW < 20) or (PH < 20) then Exit;

  if not FCtrl.GetDmmStatsCopy(FStatsCache) or (FStatsCache.Lsd <= 0) then
  begin
    C.Font.Color := FPal.Muted;
    C.TextOut(PAD_L + PW div 2 - 60, PAD_T + PH div 2 - 8, 'No histogram data yet');
    Exit;
  end;

  if FLastSnap.Recorded.Valid then
  begin
    EffFunc := FLastSnap.Recorded.Func;
    EffRMax := FLastSnap.Recorded.RangeMax;
    EffHasRMax := FLastSnap.Recorded.HasRangeMax;
    EffFahr := FLastSnap.Recorded.Fahrenheit;
  end
  else
  begin
    EffFunc := FLastSnap.Dmm.Func;
    EffHasRMax := False; EffRMax := 1.0; EffFahr := False;
  end;
  Sc := DmmScale(EffFunc, EffRMax, EffHasRMax, EffFahr);
  Bins := BuildHistogram(FStatsCache, FStatsCache.Lsd, 0.0);
  if Length(Bins) = 0 then Exit;

  MaxCnt := 1;
  for I := 0 to High(Bins) do
    if Bins[I].Count > MaxCnt then MaxCnt := Bins[I].Count;

  C.Pen.Color := FPal.Border;
  C.Rectangle(PAD_L, PAD_T, PAD_L + PW, PAD_T + PH);

  Bw := Max(2, PW div Length(Bins));
  C.Font.Name := 'Consolas';
  C.Font.Size := 8;
  for I := 0 to High(Bins) do
  begin
    Bh := Round((Bins[I].Count / MaxCnt) * (PH - 6));
    Bx := PAD_L + Round((I / Length(Bins)) * PW);
    if Bins[I].Kind = hbkIn then C.Brush.Color := FPal.Accent
    else C.Brush.Color := FPal.Amber;
    C.Pen.Color := FPal.Plot;
    if Bh > 0 then
      C.Rectangle(Bx + 1, PAD_T + PH - Bh, Bx + Bw - 1, PAD_T + PH);
    if (I = 0) or (I = Length(Bins) div 2) or (I = High(Bins)) then
    begin
      DmmRangeText(Bins[I].Value, Sc, 0, NumStr, UnitStr);
      C.Brush.Color := FPal.Plot;
      C.Font.Color := FPal.Muted;
      C.TextOut(Bx, PAD_T + PH + 4, NumStr);
    end;
  end;
end;

procedure TFrameDmm.OnChartMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
begin
  FHoverX := X;
  FHoverIn := True;
  if not FChartHistMode then RedrawChart;
end;

procedure TFrameDmm.OnChartMouseLeave(Sender: TObject);
begin
  FHoverIn := False;
  FLblHover.Caption := '';
  if not FChartHistMode then RedrawChart;
end;

procedure TFrameDmm.OnFuncBtnClick(Sender: TObject);
var
  Idx: Integer;
begin
  Idx := TButton(Sender).Tag;
  if FUNC_GROUPS[Idx].HasAlt and (FLastSnap.Dmm.Func = FUNC_GROUPS[Idx].Primary) then
    FCtrl.SetDmmFunc(FUNC_GROUPS[Idx].Alt)
  else
    FCtrl.SetDmmFunc(FUNC_GROUPS[Idx].Primary);
end;

procedure TFrameDmm.OnRangeAutoClick(Sender: TObject);
var Cfg: TDmmCfg;
begin
  Cfg := FLastSnap.Dmm;
  Cfg.Auto := True;
  FCtrl.PatchDmm(Cfg);
end;

procedure TFrameDmm.OnRangeSelect(Sender: TObject);
var Cfg: TDmmCfg;
begin
  if FUpdatingUi or (FCbRange.ItemIndex < 0) then Exit;
  Cfg := FLastSnap.Dmm;
  Cfg.Auto := False;
  Cfg.RangeIdx := FCbRange.ItemIndex;
  FCtrl.PatchDmm(Cfg);
end;

procedure TFrameDmm.OnHoldModeClick(Sender: TObject);
var Cfg: TDmmCfg;
begin
  Cfg := FLastSnap.Dmm;
  Cfg.HoldMode := THoldMode(TButton(Sender).Tag);
  FCtrl.PatchDmm(Cfg);
end;

procedure TFrameDmm.OnHoldClick(Sender: TObject);
var Cfg: TDmmCfg;
begin
  Cfg := FLastSnap.Dmm;
  Cfg.Hold := not Cfg.Hold;
  FCtrl.PatchDmm(Cfg);
end;

procedure TFrameDmm.OnRelClick(Sender: TObject);
var Cfg: TDmmCfg;
begin
  Cfg := FLastSnap.Dmm;
  Cfg.Rel := not Cfg.Rel;
  FCtrl.PatchDmm(Cfg);
end;

procedure TFrameDmm.OnTcBtnClick(Sender: TObject);
begin
  FCtrl.SetThermocouple(TTcType(TButton(Sender).Tag));
end;

procedure TFrameDmm.OnSetCjClick(Sender: TObject);
var
  V: Double;
  Cfg: TDmmCfg;
  V022: Boolean;
begin
  if not TryStrToFloat(Trim(FEdCj.Text), V, InvariantFS) or (V < -50) or (V > 100) then
  begin
    ShowMessage('Junction temperature must be between -50 and 100 °C.');
    Exit;
  end;
  V := Round(V * 10.0) / 10.0;
  V022 := FwHas(FLastSnap.Idn.Fw, 'v022');
  if FLastSnap.HasTc and (not V022) then
    FCtrl.SetTcCj(V)
  else
  begin
    Cfg := FLastSnap.Dmm;
    Cfg.HasCj := True;
    Cfg.Cj := V;
    FCtrl.PatchDmm(Cfg);
  end;
end;

procedure TFrameDmm.OnChartModeClick(Sender: TObject);
begin
  FChartHistMode := TButton(Sender).Tag = 1;
  RedrawChart;
end;

procedure TFrameDmm.OnWinBtnClick(Sender: TObject);
begin
  FCtrl.SetTrendWin(TREND_WINDOWS[TButton(Sender).Tag]);
end;

procedure TFrameDmm.OnAutoYClick(Sender: TObject);
begin
  FCtrl.SetTrendY(False, '', 0, 1);
end;

procedure TFrameDmm.OnSetYClick(Sender: TObject);
var
  Lo, Hi: Double;
begin
  if (not ParseSI(FEdYMin.Text, '', Lo)) or (not ParseSI(FEdYMax.Text, '', Hi)) or (Lo >= Hi) then
  begin
    ShowMessage('Enter valid Min and Max values (Min < Max).');
    Exit;
  end;
  FCtrl.SetTrendY(True, DMM_FUNC_IDS[FLastSnap.Dmm.Func], Lo, Hi);
end;

function TFrameDmm.ApplyTrigFromUi(QuietOnInvalid: Boolean): Boolean;
var
  T: TLogTrig;
  V: Double;
  UnitStr: string;
  EffFunc: TDmmFunc;
  EffHasTc, V022: Boolean;
  EffTc: TTcType;
begin
  Result := False;
  V022 := FwHas(FLastSnap.Idn.Fw, 'v022');
  if FLastSnap.HasTc and ((V022 and (FLastSnap.Dmm.Func = dfTEMP)) or ((not V022) and (FLastSnap.Dmm.Func = dfMVDC))) then
  begin
    EffFunc := dfTEMP; EffHasTc := True; EffTc := FLastSnap.Tc;
  end
  else
  begin
    EffFunc := FLastSnap.Dmm.Func; EffHasTc := False; EffTc := tcK;
  end;
  UnitStr := DmmBase(EffFunc, FLastSnap.Fahrenheit);
  FillChar(T, SizeOf(T), 0);
  T.Key := DMM_FUNC_IDS[EffFunc];
  if EffHasTc then T.Key := T.Key + ' ' + TC_IDS[EffTc];
  T.Key := T.Key + ' ' + UnitStr;

  if FChkStartTrig.Checked then
  begin
    if not ParseSI(FEdStartVal.Text, UnitStr, V) then
    begin
      if not QuietOnInvalid then ShowMessage('Invalid Start trigger value.');
      Exit;
    end;
    T.StartCond.Enabled := True;
    T.StartCond.Above := FCbStartDir.ItemIndex = 0;
    T.StartCond.V := V;
  end;
  if FChkStopTrig.Checked then
  begin
    if not ParseSI(FEdStopVal.Text, UnitStr, V) then
    begin
      if not QuietOnInvalid then ShowMessage('Invalid Stop trigger value.');
      Exit;
    end;
    T.StopCond.Enabled := True;
    T.StopCond.Above := FCbStopDir.ItemIndex = 0;
    T.StopCond.V := V;
  end;
  T.RepeatMode := FChkRepeat.Checked;
  FCtrl.SetLogTrig(T);
  Result := True;
end;

procedure TFrameDmm.OnLogStartStopClick(Sender: TObject);
begin
  if FLastSnap.Logging or FLastSnap.Armed then
    FCtrl.StopDmmLog
  else
  begin
    if not ApplyTrigFromUi(False) then Exit;
    FCtrl.StartDmmLog;
  end;
end;

procedure TFrameDmm.OnLogClearClick(Sender: TObject);
begin
  FCtrl.ClearDmmDataAsync;
end;

procedure TFrameDmm.OnLogCsvClick(Sender: TObject);
var
  Dlg: TSaveDialog;
begin
  Dlg := TSaveDialog.Create(Self);
  try
    Dlg.Filter := 'CSV (*.csv)|*.csv';
    Dlg.DefaultExt := 'csv';
    Dlg.FileName := Format('dmm-%d.csv', [NowUnixMs]);
    if Dlg.Execute then
      FCtrl.ExportDmmCsv(Dlg.FileName);
  finally
    Dlg.Free;
  end;
end;

procedure TFrameDmm.OnApplyTrigClick(Sender: TObject);
begin
  ApplyTrigFromUi(False);
end;

procedure TFrameDmm.OnRestoreClick(Sender: TObject);
begin
  FCtrl.RestoreSavedLog;
end;

procedure TFrameDmm.OnDiscardClick(Sender: TObject);
begin
  FCtrl.DiscardSavedLog;
end;

end.
