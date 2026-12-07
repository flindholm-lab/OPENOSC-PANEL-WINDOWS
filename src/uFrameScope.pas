unit uFrameScope;

{$mode objfpc}{$H+}{$MINFPCONSTPREC 64}

interface

uses
  Windows, SysUtils, Classes, Controls, Forms, StdCtrls, ExtCtrls, ComCtrls, Grids, Menus, Dialogs, Graphics, Math,
  uTypes, uFormat, uDsp, uThemes, uDeviceController, uDialogs;

type
  TCurLine = (clNone, clA, clB, clYa, clYb);

  TFrameScope = class(TPanel)
  private
    FCtrl: TDeviceController;
    FPal: TThemePalette;
    FLastSnap: TUiSnapshot;
    FUpdatingUi: Boolean;
    FKeyChSel: Integer; // 0 or 1 for Up/Down Volts/div shortcut

    FSideScroll: TScrollBox;
    FMainPanel: TPanel;

    // Top bar
    FPnlTopBar: TPanel;
    FBtnRunStop, FBtnSingle, FBtnForce, FBtnAuto: TButton;
    FLblStatPill, FLblToast: TLabel;
    FBtnYT, FBtnXY, FBtnXyDots, FBtnXyLines: TButton;
    FCbCursors: TComboBox;
    FBtnFft, FBtnRefs, FBtnExport: TButton;
    FPmRefs, FPmExport: TPopupMenu;

    // Main scope canvas
    FPnlPlot: TPanel;
    FPbScope: TPaintBox;
    FScopeBmp: TBitmap;
    FCurA, FCurB, FCurYa, FCurYb: Double;
    FDragCur: TCurLine;

    // FFT panel
    FPnlFft: TPanel;
    FCbFftSrc, FCbFftWin, FCbFftScale, FCbFftSpan: TComboBox;
    FBtnFftMarkers: TButton;
    FLblFftNotes: TLabel;
    FPbFft: TPaintBox;
    FFftBmp: TBitmap;
    FFftMarkAHz, FFftMarkBHz: Double;
    FFftDragMark: Integer; // -1 none, 0=A, 1=B

    // Measurements panel
    FPnlMeas: TPanel;
    FLblCursorReadout: TLabel;
    FBtnMeasurePick, FBtnResetStats: TButton;
    FGridMeas: TStringGrid;

    // Sidebar controls
    FPnlCh: array[0..1] of TPanel;
    FBtnChOn: array[0..1] of TButton;
    FBtnChDc: array[0..1] of TButton;
    FBtnChAc: array[0..1] of TButton;
    FCbChProbe: array[0..1] of TComboBox;
    FLblChVdiv: array[0..1] of TLabel;
    FBtnVdivMinus, FBtnVdivPlus: array[0..1] of TButton;
    FLblChOffs: array[0..1] of TLabel;
    FTbChOffs: array[0..1] of TTrackBar;

    FPnlHor: TPanel;
    FLblTbVal, FLblHoffVal: TLabel;
    FBtnTbMinus, FBtnTbPlus: TButton;
    FTbHoff: TTrackBar;

    FPnlTrig: TPanel;
    FBtnTrigCh1, FBtnTrigCh2: TButton;
    FCbTrigType: TComboBox;
    FBtnTrigPos, FBtnTrigNeg: TButton;
    FCbSweep: TComboBox;
    FLblTrigLev1, FLblTrigLev2: TLabel;
    FTbTrigLev1, FTbTrigLev2: TTrackBar;
    FCbTrigWhen: TComboBox;
    FEdTrigTLow, FEdTrigTUpp: TEdit;
    FLblTrigPos: TLabel;
    FTbTrigPos: TTrackBar;
    FChkNrej: TCheckBox;
    FBtnTrig50, FBtnTrigCenter: TButton;

    FPnlAcq: TPanel;
    FCbMdep: TComboBox;
    FChkRoll: TCheckBox;
    FCbInterleave: TComboBox;
    FLblInterleaveStat: TLabel;

    // Cached XY held pair
    FHasHeldXy: Boolean;
    FHeldXyX, FHeldXyY: TFrame;

    // Cached FFT spectrum
    FCachedFftFrameSeq: Integer;
    FCachedFftCh: Integer;
    FCachedFftWin: TFftWindow;
    FCachedSp: TSpectrum;
    FCachedSwing: Double;

    FToastClearAt: QWord;

    procedure BuildUi;
    procedure SayToast(const Msg: string; Ms: Integer = 3000);
    procedure OnRunStopClick(Sender: TObject);
    procedure OnSingleClick(Sender: TObject);
    procedure OnForceClick(Sender: TObject);
    procedure OnAutoClick(Sender: TObject);
    procedure OnYtXyClick(Sender: TObject);
    procedure OnXyStyleClick(Sender: TObject);
    procedure OnCursorsChange(Sender: TObject);
    procedure OnFftToggleClick(Sender: TObject);
    procedure OnRefsBtnClick(Sender: TObject);
    procedure OnExportBtnClick(Sender: TObject);
    procedure OnRefFreezeClick(Sender: TObject);
    procedure OnRefLoadCsvClick(Sender: TObject);
    procedure OnRefClearClick(Sender: TObject);
    procedure OnExportItemClick(Sender: TObject);
    procedure OnMeasurePickClick(Sender: TObject);
    procedure OnResetStatsClick(Sender: TObject);

    procedure OnChOnClick(Sender: TObject);
    procedure OnChCoupClick(Sender: TObject);
    procedure OnChProbeChange(Sender: TObject);
    procedure OnChVdivStep(Sender: TObject);
    procedure OnChOffsChange(Sender: TObject);
    procedure OnTbStep(Sender: TObject);
    procedure OnHoffChange(Sender: TObject);
    procedure OnTrigSrcClick(Sender: TObject);
    procedure OnTrigTypeChange(Sender: TObject);
    procedure OnTrigSlopeClick(Sender: TObject);
    procedure OnSweepChange(Sender: TObject);
    procedure OnTrigLevChange(Sender: TObject);
    procedure OnTrigWhenChange(Sender: TObject);
    procedure OnTrigTimeDone(Sender: TObject);
    procedure OnTrigPosChange(Sender: TObject);
    procedure OnNrejClick(Sender: TObject);
    procedure OnTrig50Click(Sender: TObject);
    procedure OnTrigCenterClick(Sender: TObject);
    procedure OnMdepChange(Sender: TObject);
    procedure OnRollClick(Sender: TObject);
    procedure OnInterleaveChange(Sender: TObject);

    procedure OnFftOptChange(Sender: TObject);
    procedure OnFftMarkersClick(Sender: TObject);

    procedure OnScopePaint(Sender: TObject);
    procedure OnScopeMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure OnScopeMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure OnScopeMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);

    procedure OnFftPaint(Sender: TObject);
    procedure OnFftMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure OnFftMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure OnFftMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);

    procedure DrawScopeToCanvas(C: TCanvas; W, H: Integer);
    procedure DrawFftToCanvas(C: TCanvas; W, H: Integer);
    procedure UpdateMeasTable(const S: TUiSnapshot);
    function TrigSummaryText(const T: TScopeTrigCfg): string;
    function IsRolling(const S: TScopeCfg): Boolean;
    procedure SaveCombinedPng;
  public
    constructor CreateFrame(AOwner: TComponent; ACtrl: TDeviceController; const Pal: TThemePalette);
    destructor Destroy; override;
    procedure ApplyTheme(const Pal: TThemePalette);
    procedure UpdateFromSnapshot(const S: TUiSnapshot);
    procedure RedrawPlots;
    function HandleKeyDown(Key: Word; Shift: TShiftState): Boolean;
  end;

implementation

function IndexOfInt(const Arr: array of Integer; Val: Integer): Integer;
var I: Integer;
begin
  for I := 0 to High(Arr) do if Arr[I] = Val then Exit(I);
  Result := 0;
end;

{ TFrameScope }

constructor TFrameScope.CreateFrame(AOwner: TComponent; ACtrl: TDeviceController; const Pal: TThemePalette);
begin
  inherited Create(AOwner);
  BevelOuter := bvNone;
  Caption := '';
  FCtrl := ACtrl;
  FPal := Pal;
  FScopeBmp := TBitmap.Create;
  FFftBmp := TBitmap.Create;
  FCurA := 0.3; FCurB := 0.7; FCurYa := 0.3; FCurYb := 0.55;
  FDragCur := clNone;
  FFftDragMark := -1;
  FFftMarkAHz := NaN; FFftMarkBHz := NaN;
  FCachedFftFrameSeq := -1;
  BuildUi;
  ApplyTheme(Pal);
end;

destructor TFrameScope.Destroy;
begin
  FFftBmp.Free;
  FScopeBmp.Free;
  inherited Destroy;
end;

function TFrameScope.IsRolling(const S: TScopeCfg): Boolean;
begin
  Result := S.Roll and (S.Sweep = swAUTO) and (TIMEBASES[S.Tb] >= 0.2) and (S.Trig.TrigType = ttEDGE);
end;

function TFrameScope.TrigSummaryText(const T: TScopeTrigCfg): string;
var
  NameStr, ArrowStr, CondStr, LevStr, LoS, HiS: string;
begin
  if T.TrigType = ttVID then Exit('Video CH' + IntToStr(T.Src));
  if T.TrigType = ttSLOP then
  begin
    if T.Slope = tsPOS then NameStr := 'Rise' else NameStr := 'Fall';
    ArrowStr := '';
  end
  else
  begin
    if T.TrigType = ttEDGE then NameStr := '' else NameStr := TRIG_TYPE_LABELS[T.TrigType];
    if T.Slope = tsPOS then ArrowStr := '↑' else ArrowStr := '↓';
  end;
  if IsBandTrig(T.TrigType) then LevStr := FmtVolt(T.LvLow) + '–' + FmtVolt(T.LvHigh)
  else LevStr := FmtVolt(T.Level);

  CondStr := '';
  if T.TrigType <> ttEDGE then
  begin
    LoS := FmtTime(Min(T.TLow, T.TUpp));
    HiS := FmtTime(Max(T.TLow, T.TUpp));
    case T.WhenCond of
      twLESS: CondStr := '<' + FmtTime(T.TUpp);
      twGRE: CondStr := '>' + FmtTime(T.TLow);
      twINS: CondStr := 'in ' + LoS + '–' + HiS;
      twOUTS: CondStr := 'out ' + LoS + '–' + HiS;
    end;
  end;
  Result := Trim(NameStr + ' ' + ArrowStr + ' ' + CondStr + ' CH' + IntToStr(T.Src) + ' ' + LevStr);
end;

procedure TFrameScope.BuildUi;
var
  I, Ch, X: Integer;
  Mi: TMenuItem;
  FftHdr, MeasHdr: TPanel;

  function MakeSideCard(const Title: string; H, TopVal: Integer): TPanel;
  begin
    Result := TPanel.Create(Self);
    Result.Parent := FSideScroll;
    Result.Align := alTop;
    Result.Top := TopVal;
    Result.Height := H;
    Result.BorderSpacing.Bottom := 6;
    Result.BevelOuter := bvLowered;
    with TLabel.Create(Self) do
    begin
      Parent := Result; Left := 10; Top := 6; Caption := Title; Font.Style := [fsBold]; Tag := 999;
    end;
  end;

begin
  FSideScroll := TScrollBox.Create(Self);
  FSideScroll.Parent := Self;
  FSideScroll.Align := alRight;
  FSideScroll.Width := 326;
  FSideScroll.BorderStyle := bsNone;
  FSideScroll.ChildSizing.LeftRightSpacing := 4;

  FMainPanel := TPanel.Create(Self);
  FMainPanel.Parent := Self;
  FMainPanel.Align := alClient;
  FMainPanel.BevelOuter := bvNone;
  FMainPanel.BorderSpacing.Right := 6;

  // Top capture & view toolbar
  FPnlTopBar := TPanel.Create(Self);
  FPnlTopBar.Parent := FMainPanel;
  FPnlTopBar.Align := alTop;
  FPnlTopBar.Height := 38;
  FPnlTopBar.BorderSpacing.Bottom := 6;
  FPnlTopBar.BevelOuter := bvNone;

  FBtnRunStop := TButton.Create(Self);
  FBtnRunStop.Parent := FPnlTopBar; FBtnRunStop.Left := 2; FBtnRunStop.Top := 5; FBtnRunStop.Width := 82; FBtnRunStop.Height := 28;
  FBtnRunStop.Caption := 'Running'; FBtnRunStop.OnClick := @OnRunStopClick;

  FBtnSingle := TButton.Create(Self);
  FBtnSingle.Parent := FPnlTopBar; FBtnSingle.Left := 88; FBtnSingle.Top := 5; FBtnSingle.Width := 60; FBtnSingle.Height := 28;
  FBtnSingle.Caption := 'Single'; FBtnSingle.OnClick := @OnSingleClick;

  FBtnForce := TButton.Create(Self);
  FBtnForce.Parent := FPnlTopBar; FBtnForce.Left := 152; FBtnForce.Top := 5; FBtnForce.Width := 56; FBtnForce.Height := 28;
  FBtnForce.Caption := 'Force'; FBtnForce.OnClick := @OnForceClick;

  FBtnAuto := TButton.Create(Self);
  FBtnAuto.Parent := FPnlTopBar; FBtnAuto.Left := 212; FBtnAuto.Top := 5; FBtnAuto.Width := 54; FBtnAuto.Height := 28;
  FBtnAuto.Caption := 'Auto'; FBtnAuto.OnClick := @OnAutoClick;

  FLblStatPill := TLabel.Create(Self);
  FLblStatPill.Parent := FPnlTopBar; FLblStatPill.Left := 274; FLblStatPill.Top := 11;
  FLblStatPill.Font.Name := 'Consolas'; FLblStatPill.Font.Style := [fsBold];
  FLblStatPill.Caption := '—';

  FLblToast := TLabel.Create(Self);
  FLblToast.Parent := FPnlTopBar; FLblToast.Left := 330; FLblToast.Top := 11;
  FLblToast.Font.Size := 8; FLblToast.Caption := '';

  // Right-side view tools
  FBtnExport := TButton.Create(Self);
  FBtnExport.Parent := FPnlTopBar; FBtnExport.Left := FPnlTopBar.Width - 78; FBtnExport.Top := 5; FBtnExport.Width := 76; FBtnExport.Height := 28;
  FBtnExport.Anchors := [akRight, akTop]; FBtnExport.Caption := 'Export ▾'; FBtnExport.OnClick := @OnExportBtnClick;

  FBtnRefs := TButton.Create(Self);
  FBtnRefs.Parent := FPnlTopBar; FBtnRefs.Left := FPnlTopBar.Width - 154; FBtnRefs.Top := 5; FBtnRefs.Width := 72; FBtnRefs.Height := 28;
  FBtnRefs.Anchors := [akRight, akTop]; FBtnRefs.Caption := 'Refs ▾'; FBtnRefs.OnClick := @OnRefsBtnClick;

  FBtnFft := TButton.Create(Self);
  FBtnFft.Parent := FPnlTopBar; FBtnFft.Left := FPnlTopBar.Width - 208; FBtnFft.Top := 5; FBtnFft.Width := 50; FBtnFft.Height := 28;
  FBtnFft.Anchors := [akRight, akTop]; FBtnFft.Caption := 'FFT'; FBtnFft.OnClick := @OnFftToggleClick;

  FCbCursors := TComboBox.Create(Self);
  FCbCursors.Parent := FPnlTopBar; FCbCursors.Style := csDropDownList;
  FCbCursors.Left := FPnlTopBar.Width - 300; FCbCursors.Top := 6; FCbCursors.Width := 88;
  FCbCursors.Anchors := [akRight, akTop];
  FCbCursors.Items.Add('Cur: Off'); FCbCursors.Items.Add('Cur: Time'); FCbCursors.Items.Add('Cur: Level'); FCbCursors.Items.Add('Cur: Both');
  FCbCursors.ItemIndex := 0; FCbCursors.OnChange := @OnCursorsChange;

  FBtnXY := TButton.Create(Self);
  FBtnXY.Parent := FPnlTopBar; FBtnXY.Left := FPnlTopBar.Width - 342; FBtnXY.Top := 5; FBtnXY.Width := 38; FBtnXY.Height := 28;
  FBtnXY.Anchors := [akRight, akTop]; FBtnXY.Caption := 'XY'; FBtnXY.Tag := 1; FBtnXY.OnClick := @OnYtXyClick;

  FBtnYT := TButton.Create(Self);
  FBtnYT.Parent := FPnlTopBar; FBtnYT.Left := FPnlTopBar.Width - 382; FBtnYT.Top := 5; FBtnYT.Width := 38; FBtnYT.Height := 28;
  FBtnYT.Anchors := [akRight, akTop]; FBtnYT.Caption := 'Y-T'; FBtnYT.Tag := 0; FBtnYT.OnClick := @OnYtXyClick;

  FBtnXyDots := TButton.Create(Self);
  FBtnXyDots.Parent := FPnlTopBar; FBtnXyDots.Left := FPnlTopBar.Width - 472; FBtnXyDots.Top := 5; FBtnXyDots.Width := 42; FBtnXyDots.Height := 28;
  FBtnXyDots.Anchors := [akRight, akTop]; FBtnXyDots.Caption := 'Dots'; FBtnXyDots.Tag := 0; FBtnXyDots.Visible := False; FBtnXyDots.OnClick := @OnXyStyleClick;

  FBtnXyLines := TButton.Create(Self);
  FBtnXyLines.Parent := FPnlTopBar; FBtnXyLines.Left := FPnlTopBar.Width - 428; FBtnXyLines.Top := 5; FBtnXyLines.Width := 44; FBtnXyLines.Height := 28;
  FBtnXyLines.Anchors := [akRight, akTop]; FBtnXyLines.Caption := 'Lines'; FBtnXyLines.Tag := 1; FBtnXyLines.Visible := False; FBtnXyLines.OnClick := @OnXyStyleClick;

  // Popup Menus
  FPmRefs := TPopupMenu.Create(Self);
  Mi := TMenuItem.Create(FPmRefs); Mi.Caption := 'Freeze CH1 as R1'; Mi.Tag := 0; Mi.OnClick := @OnRefFreezeClick; FPmRefs.Items.Add(Mi);
  Mi := TMenuItem.Create(FPmRefs); Mi.Caption := 'Freeze CH2 as R2'; Mi.Tag := 1; Mi.OnClick := @OnRefFreezeClick; FPmRefs.Items.Add(Mi);
  Mi := TMenuItem.Create(FPmRefs); Mi.Caption := 'Load CSV...'; Mi.OnClick := @OnRefLoadCsvClick; FPmRefs.Items.Add(Mi);
  Mi := TMenuItem.Create(FPmRefs); Mi.Caption := 'Clear R1'; Mi.Tag := 0; Mi.OnClick := @OnRefClearClick; FPmRefs.Items.Add(Mi);
  Mi := TMenuItem.Create(FPmRefs); Mi.Caption := 'Clear R2'; Mi.Tag := 1; Mi.OnClick := @OnRefClearClick; FPmRefs.Items.Add(Mi);

  FPmExport := TPopupMenu.Create(Self);
  Mi := TMenuItem.Create(FPmExport); Mi.Caption := 'CSV (Full record)'; Mi.Tag := 0; Mi.OnClick := @OnExportItemClick; FPmExport.Items.Add(Mi);
  Mi := TMenuItem.Create(FPmExport); Mi.Caption := 'PNG (Plot image)'; Mi.Tag := 1; Mi.OnClick := @OnExportItemClick; FPmExport.Items.Add(Mi);
  Mi := TMenuItem.Create(FPmExport); Mi.Caption := 'PulseView (.sr)'; Mi.Tag := 2; Mi.OnClick := @OnExportItemClick; FPmExport.Items.Add(Mi);

  // Measurements panel at bottom
  FPnlMeas := TPanel.Create(Self);
  FPnlMeas.Parent := FMainPanel;
  FPnlMeas.Align := alBottom;
  FPnlMeas.Height := 168;
  FPnlMeas.BorderSpacing.Top := 6;
  FPnlMeas.BevelOuter := bvLowered;

  MeasHdr := TPanel.Create(Self);
  MeasHdr.Parent := FPnlMeas; MeasHdr.Align := alTop; MeasHdr.Height := 30; MeasHdr.BevelOuter := bvNone;

  with TLabel.Create(Self) do
  begin
    Parent := MeasHdr; Left := 10; Top := 7; Caption := 'Measurements'; Font.Style := [fsBold]; Tag := 999;
  end;

  FLblCursorReadout := TLabel.Create(Self);
  FLblCursorReadout.Parent := MeasHdr; FLblCursorReadout.Left := 120; FLblCursorReadout.Top := 8;
  FLblCursorReadout.Font.Name := 'Consolas'; FLblCursorReadout.Font.Size := 8;

  FBtnResetStats := TButton.Create(Self);
  FBtnResetStats.Parent := MeasHdr; FBtnResetStats.Caption := 'Reset stats';
  FBtnResetStats.Left := MeasHdr.Width - 180; FBtnResetStats.Top := 3; FBtnResetStats.Width := 84; FBtnResetStats.Height := 24;
  FBtnResetStats.Anchors := [akRight, akTop]; FBtnResetStats.OnClick := @OnResetStatsClick;

  FBtnMeasurePick := TButton.Create(Self);
  FBtnMeasurePick.Parent := MeasHdr; FBtnMeasurePick.Caption := 'Measure...';
  FBtnMeasurePick.Left := MeasHdr.Width - 90; FBtnMeasurePick.Top := 3; FBtnMeasurePick.Width := 84; FBtnMeasurePick.Height := 24;
  FBtnMeasurePick.Anchors := [akRight, akTop]; FBtnMeasurePick.OnClick := @OnMeasurePickClick;

  FGridMeas := TStringGrid.Create(Self);
  FGridMeas.Parent := FPnlMeas;
  FGridMeas.Align := alClient;
  FGridMeas.FixedCols := 0; FGridMeas.FixedRows := 1;
  FGridMeas.ColCount := 7; FGridMeas.RowCount := 2;
  FGridMeas.Options := [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goRowSelect];
  FGridMeas.Cells[0, 0] := 'Metric'; FGridMeas.ColWidths[0] := 115;
  FGridMeas.Cells[1, 0] := 'Current'; FGridMeas.ColWidths[1] := 105;
  FGridMeas.Cells[2, 0] := 'Min'; FGridMeas.ColWidths[2] := 95;
  FGridMeas.Cells[3, 0] := 'Max'; FGridMeas.ColWidths[3] := 95;
  FGridMeas.Cells[4, 0] := 'Mean'; FGridMeas.ColWidths[4] := 95;
  FGridMeas.Cells[5, 0] := 'σ'; FGridMeas.ColWidths[5] := 85;
  FGridMeas.Cells[6, 0] := 'n'; FGridMeas.ColWidths[6] := 60;

  // Collapsible FFT panel above Measurements
  FPnlFft := TPanel.Create(Self);
  FPnlFft.Parent := FMainPanel;
  FPnlFft.Align := alBottom;
  FPnlFft.Height := 206;
  FPnlFft.BorderSpacing.Top := 6;
  FPnlFft.BevelOuter := bvLowered;
  FPnlFft.Visible := False;

  FftHdr := TPanel.Create(Self);
  FftHdr.Parent := FPnlFft; FftHdr.Align := alTop; FftHdr.Height := 32; FftHdr.BevelOuter := bvNone;

  with TLabel.Create(Self) do
  begin
    Parent := FftHdr; Left := 10; Top := 8; Caption := 'Spectrum (FFT)'; Font.Style := [fsBold]; Tag := 999;
  end;
  FCbFftSrc := TComboBox.Create(Self);
  FCbFftSrc.Parent := FftHdr; FCbFftSrc.Style := csDropDownList; FCbFftSrc.Left := 116; FCbFftSrc.Top := 4; FCbFftSrc.Width := 64;
  FCbFftSrc.Items.Add('CH1'); FCbFftSrc.Items.Add('CH2'); FCbFftSrc.ItemIndex := 0; FCbFftSrc.OnChange := @OnFftOptChange;

  FCbFftWin := TComboBox.Create(Self);
  FCbFftWin.Parent := FftHdr; FCbFftWin.Style := csDropDownList; FCbFftWin.Left := 186; FCbFftWin.Top := 4; FCbFftWin.Width := 88;
  FCbFftWin.Items.Add('Rect'); FCbFftWin.Items.Add('Hann'); FCbFftWin.Items.Add('Hamming'); FCbFftWin.Items.Add('Blackman');
  FCbFftWin.ItemIndex := 1; FCbFftWin.OnChange := @OnFftOptChange;

  FCbFftScale := TComboBox.Create(Self);
  FCbFftScale.Parent := FftHdr; FCbFftScale.Style := csDropDownList; FCbFftScale.Left := 280; FCbFftScale.Top := 4; FCbFftScale.Width := 74;
  FCbFftScale.Items.Add('dBV'); FCbFftScale.Items.Add('dBFS'); FCbFftScale.Items.Add('Linear');
  FCbFftScale.ItemIndex := 0; FCbFftScale.OnChange := @OnFftOptChange;

  FCbFftSpan := TComboBox.Create(Self);
  FCbFftSpan.Parent := FftHdr; FCbFftSpan.Style := csDropDownList; FCbFftSpan.Left := 360; FCbFftSpan.Top := 4; FCbFftSpan.Width := 68;
  FCbFftSpan.Items.Add('Auto'); FCbFftSpan.Items.Add('Full');
  FCbFftSpan.ItemIndex := 0; FCbFftSpan.OnChange := @OnFftOptChange;

  FBtnFftMarkers := TButton.Create(Self);
  FBtnFftMarkers.Parent := FftHdr; FBtnFftMarkers.Caption := 'Markers A B';
  FBtnFftMarkers.Left := 434; FBtnFftMarkers.Top := 4; FBtnFftMarkers.Width := 88; FBtnFftMarkers.Height := 24;
  FBtnFftMarkers.OnClick := @OnFftMarkersClick;

  FLblFftNotes := TLabel.Create(Self);
  FLblFftNotes.Parent := FPnlFft; FLblFftNotes.Align := alBottom; FLblFftNotes.Height := 20;
  FLblFftNotes.Font.Name := 'Consolas'; FLblFftNotes.Font.Size := 8;

  FPbFft := TPaintBox.Create(Self);
  FPbFft.Parent := FPnlFft; FPbFft.Align := alClient;
  FPbFft.OnPaint := @OnFftPaint;
  FPbFft.OnMouseDown := @OnFftMouseDown;
  FPbFft.OnMouseMove := @OnFftMouseMove;
  FPbFft.OnMouseUp := @OnFftMouseUp;

  // Main Scope Plot
  FPnlPlot := TPanel.Create(Self);
  FPnlPlot.Parent := FMainPanel;
  FPnlPlot.Align := alClient;
  FPnlPlot.BevelOuter := bvLowered;

  FPbScope := TPaintBox.Create(Self);
  FPbScope.Parent := FPnlPlot;
  FPbScope.Align := alClient;
  FPbScope.OnPaint := @OnScopePaint;
  FPbScope.OnMouseDown := @OnScopeMouseDown;
  FPbScope.OnMouseMove := @OnScopeMouseMove;
  FPbScope.OnMouseUp := @OnScopeMouseUp;

  // ---- Sidebar ----
  for Ch := 0 to 1 do
  begin
    FPnlCh[Ch] := MakeSideCard('Channel ' + IntToStr(Ch + 1), 124, Ch * 150);
    FBtnChOn[Ch] := TButton.Create(Self);
    FBtnChOn[Ch].Parent := FPnlCh[Ch]; FBtnChOn[Ch].Tag := Ch;
    FBtnChOn[Ch].Left := 92; FBtnChOn[Ch].Top := 3; FBtnChOn[Ch].Width := 42; FBtnChOn[Ch].Height := 22;
    FBtnChOn[Ch].OnClick := @OnChOnClick;

    FBtnChDc[Ch] := TButton.Create(Self);
    FBtnChDc[Ch].Parent := FPnlCh[Ch]; FBtnChDc[Ch].Tag := Ch; FBtnChDc[Ch].Caption := 'DC';
    FBtnChDc[Ch].Left := 142; FBtnChDc[Ch].Top := 3; FBtnChDc[Ch].Width := 38; FBtnChDc[Ch].Height := 22;
    FBtnChDc[Ch].OnClick := @OnChCoupClick;

    FBtnChAc[Ch] := TButton.Create(Self);
    FBtnChAc[Ch].Parent := FPnlCh[Ch]; FBtnChAc[Ch].Tag := Ch + 10; FBtnChAc[Ch].Caption := 'AC';
    FBtnChAc[Ch].Left := 182; FBtnChAc[Ch].Top := 3; FBtnChAc[Ch].Width := 38; FBtnChAc[Ch].Height := 22;
    FBtnChAc[Ch].OnClick := @OnChCoupClick;

    FCbChProbe[Ch] := TComboBox.Create(Self);
    FCbChProbe[Ch].Parent := FPnlCh[Ch]; FCbChProbe[Ch].Style := csDropDownList; FCbChProbe[Ch].Tag := Ch;
    FCbChProbe[Ch].Left := 226; FCbChProbe[Ch].Top := 3; FCbChProbe[Ch].Width := 68;
    FCbChProbe[Ch].OnChange := @OnChProbeChange;

    FLblChVdiv[Ch] := TLabel.Create(Self);
    FLblChVdiv[Ch].Parent := FPnlCh[Ch]; FLblChVdiv[Ch].Left := 12; FLblChVdiv[Ch].Top := 34;
    FLblChVdiv[Ch].Font.Name := 'Consolas';

    FBtnVdivMinus[Ch] := TButton.Create(Self);
    FBtnVdivMinus[Ch].Parent := FPnlCh[Ch]; FBtnVdivMinus[Ch].Tag := Ch; FBtnVdivMinus[Ch].Caption := '‹';
    FBtnVdivMinus[Ch].Left := 224; FBtnVdivMinus[Ch].Top := 30; FBtnVdivMinus[Ch].Width := 32; FBtnVdivMinus[Ch].Height := 24;
    FBtnVdivMinus[Ch].OnClick := @OnChVdivStep;

    FBtnVdivPlus[Ch] := TButton.Create(Self);
    FBtnVdivPlus[Ch].Parent := FPnlCh[Ch]; FBtnVdivPlus[Ch].Tag := Ch + 10; FBtnVdivPlus[Ch].Caption := '›';
    FBtnVdivPlus[Ch].Left := 260; FBtnVdivPlus[Ch].Top := 30; FBtnVdivPlus[Ch].Width := 32; FBtnVdivPlus[Ch].Height := 24;
    FBtnVdivPlus[Ch].OnClick := @OnChVdivStep;

    FLblChOffs[Ch] := TLabel.Create(Self);
    FLblChOffs[Ch].Parent := FPnlCh[Ch]; FLblChOffs[Ch].Left := 12; FLblChOffs[Ch].Top := 64;
    FLblChOffs[Ch].Font.Name := 'Consolas';

    FTbChOffs[Ch] := TTrackBar.Create(Self);
    FTbChOffs[Ch].Parent := FPnlCh[Ch]; FTbChOffs[Ch].Tag := Ch;
    FTbChOffs[Ch].Left := 10; FTbChOffs[Ch].Top := 82; FTbChOffs[Ch].Width := 286;
    FTbChOffs[Ch].Min := -40; FTbChOffs[Ch].Max := 40; FTbChOffs[Ch].TickStyle := tsNone;
    FTbChOffs[Ch].OnChange := @OnChOffsChange;
  end;

  // Horizontal
  FPnlHor := MakeSideCard('Horizontal', 112, 300);
  FLblTbVal := TLabel.Create(Self);
  FLblTbVal.Parent := FPnlHor; FLblTbVal.Left := 12; FLblTbVal.Top := 32; FLblTbVal.Font.Name := 'Consolas';
  FBtnTbMinus := TButton.Create(Self);
  FBtnTbMinus.Parent := FPnlHor; FBtnTbMinus.Caption := '‹'; FBtnTbMinus.Tag := -1;
  FBtnTbMinus.Left := 224; FBtnTbMinus.Top := 28; FBtnTbMinus.Width := 32; FBtnTbMinus.Height := 24;
  FBtnTbMinus.OnClick := @OnTbStep;
  FBtnTbPlus := TButton.Create(Self);
  FBtnTbPlus.Parent := FPnlHor; FBtnTbPlus.Caption := '›'; FBtnTbPlus.Tag := 1;
  FBtnTbPlus.Left := 260; FBtnTbPlus.Top := 28; FBtnTbPlus.Width := 32; FBtnTbPlus.Height := 24;
  FBtnTbPlus.OnClick := @OnTbStep;

  FLblHoffVal := TLabel.Create(Self);
  FLblHoffVal.Parent := FPnlHor; FLblHoffVal.Left := 12; FLblHoffVal.Top := 60; FLblHoffVal.Font.Name := 'Consolas';
  FTbHoff := TTrackBar.Create(Self);
  FTbHoff.Parent := FPnlHor; FTbHoff.Left := 10; FTbHoff.Top := 78; FTbHoff.Width := 286;
  FTbHoff.Min := -50; FTbHoff.Max := 50; FTbHoff.TickStyle := tsNone;
  FTbHoff.OnChange := @OnHoffChange;

  // Trigger
  FPnlTrig := MakeSideCard('Trigger', 316, 450);
  FBtnTrigCh1 := TButton.Create(Self);
  FBtnTrigCh1.Parent := FPnlTrig; FBtnTrigCh1.Caption := 'CH1'; FBtnTrigCh1.Tag := 1;
  FBtnTrigCh1.Left := 204; FBtnTrigCh1.Top := 3; FBtnTrigCh1.Width := 42; FBtnTrigCh1.Height := 22;
  FBtnTrigCh1.OnClick := @OnTrigSrcClick;
  FBtnTrigCh2 := TButton.Create(Self);
  FBtnTrigCh2.Parent := FPnlTrig; FBtnTrigCh2.Caption := 'CH2'; FBtnTrigCh2.Tag := 2;
  FBtnTrigCh2.Left := 250; FBtnTrigCh2.Top := 3; FBtnTrigCh2.Width := 42; FBtnTrigCh2.Height := 22;
  FBtnTrigCh2.OnClick := @OnTrigSrcClick;

  with TLabel.Create(Self) do begin Parent := FPnlTrig; Left := 12; Top := 34; Caption := 'Type / Sweep:'; end;
  FCbTrigType := TComboBox.Create(Self);
  FCbTrigType.Parent := FPnlTrig; FCbTrigType.Style := csDropDownList;
  FCbTrigType.Left := 110; FCbTrigType.Top := 30; FCbTrigType.Width := 92;
  FCbTrigType.Items.Add('Edge'); FCbTrigType.Items.Add('Pulse'); FCbTrigType.Items.Add('Runt'); FCbTrigType.Items.Add('Rise/fall');
  FCbTrigType.OnChange := @OnTrigTypeChange;

  FCbSweep := TComboBox.Create(Self);
  FCbSweep.Parent := FPnlTrig; FCbSweep.Style := csDropDownList;
  FCbSweep.Left := 208; FCbSweep.Top := 30; FCbSweep.Width := 84;
  FCbSweep.Items.Add('Auto'); FCbSweep.Items.Add('Normal'); FCbSweep.Items.Add('Single');
  FCbSweep.OnChange := @OnSweepChange;

  with TLabel.Create(Self) do begin Parent := FPnlTrig; Left := 12; Top := 64; Caption := 'Slope / Polarity:'; end;
  FBtnTrigPos := TButton.Create(Self);
  FBtnTrigPos.Parent := FPnlTrig; FBtnTrigPos.Caption := '↑ Pos'; FBtnTrigPos.Tag := 0;
  FBtnTrigPos.Left := 128; FBtnTrigPos.Top := 60; FBtnTrigPos.Width := 78; FBtnTrigPos.Height := 24;
  FBtnTrigPos.OnClick := @OnTrigSlopeClick;
  FBtnTrigNeg := TButton.Create(Self);
  FBtnTrigNeg.Parent := FPnlTrig; FBtnTrigNeg.Caption := '↓ Neg'; FBtnTrigNeg.Tag := 1;
  FBtnTrigNeg.Left := 212; FBtnTrigNeg.Top := 60; FBtnTrigNeg.Width := 80; FBtnTrigNeg.Height := 24;
  FBtnTrigNeg.OnClick := @OnTrigSlopeClick;

  FLblTrigLev1 := TLabel.Create(Self);
  FLblTrigLev1.Parent := FPnlTrig; FLblTrigLev1.Left := 12; FLblTrigLev1.Top := 90; FLblTrigLev1.Font.Name := 'Consolas';
  FTbTrigLev1 := TTrackBar.Create(Self);
  FTbTrigLev1.Parent := FPnlTrig; FTbTrigLev1.Left := 10; FTbTrigLev1.Top := 106; FTbTrigLev1.Width := 286;
  FTbTrigLev1.Min := -100; FTbTrigLev1.Max := 100; FTbTrigLev1.TickStyle := tsNone; FTbTrigLev1.Tag := 0;
  FTbTrigLev1.OnChange := @OnTrigLevChange;

  FLblTrigLev2 := TLabel.Create(Self);
  FLblTrigLev2.Parent := FPnlTrig; FLblTrigLev2.Left := 12; FLblTrigLev2.Top := 134; FLblTrigLev2.Font.Name := 'Consolas';
  FTbTrigLev2 := TTrackBar.Create(Self);
  FTbTrigLev2.Parent := FPnlTrig; FTbTrigLev2.Left := 10; FTbTrigLev2.Top := 150; FTbTrigLev2.Width := 286;
  FTbTrigLev2.Min := -100; FTbTrigLev2.Max := 100; FTbTrigLev2.TickStyle := tsNone; FTbTrigLev2.Tag := 1;
  FTbTrigLev2.OnChange := @OnTrigLevChange;

  FCbTrigWhen := TComboBox.Create(Self);
  FCbTrigWhen.Parent := FPnlTrig; FCbTrigWhen.Style := csDropDownList;
  FCbTrigWhen.Left := 12; FCbTrigWhen.Top := 180; FCbTrigWhen.Width := 92;
  for I := 0 to 4 do FCbTrigWhen.Items.Add(TRIG_WHEN_LABELS[TTrigWhen(I)]);
  FCbTrigWhen.OnChange := @OnTrigWhenChange;

  FEdTrigTLow := TEdit.Create(Self);
  FEdTrigTLow.Parent := FPnlTrig; FEdTrigTLow.Left := 110; FEdTrigTLow.Top := 180; FEdTrigTLow.Width := 88;
  FEdTrigTLow.Tag := 0; FEdTrigTLow.OnEditingDone := @OnTrigTimeDone;

  FEdTrigTUpp := TEdit.Create(Self);
  FEdTrigTUpp.Parent := FPnlTrig; FEdTrigTUpp.Left := 204; FEdTrigTUpp.Top := 180; FEdTrigTUpp.Width := 88;
  FEdTrigTUpp.Tag := 1; FEdTrigTUpp.OnEditingDone := @OnTrigTimeDone;

  FLblTrigPos := TLabel.Create(Self);
  FLblTrigPos.Parent := FPnlTrig; FLblTrigPos.Left := 12; FLblTrigPos.Top := 210; FLblTrigPos.Font.Name := 'Consolas';
  FTbTrigPos := TTrackBar.Create(Self);
  FTbTrigPos.Parent := FPnlTrig; FTbTrigPos.Left := 10; FTbTrigPos.Top := 226; FTbTrigPos.Width := 286;
  FTbTrigPos.Min := 0; FTbTrigPos.Max := 200; FTbTrigPos.TickStyle := tsNone;
  FTbTrigPos.OnChange := @OnTrigPosChange;

  FChkNrej := TCheckBox.Create(Self);
  FChkNrej.Parent := FPnlTrig; FChkNrej.Caption := 'Noise reject';
  FChkNrej.Left := 12; FChkNrej.Top := 256; FChkNrej.Width := 120;
  FChkNrej.OnClick := @OnNrejClick;

  FBtnTrig50 := TButton.Create(Self);
  FBtnTrig50.Parent := FPnlTrig; FBtnTrig50.Caption := 'Trigger 50%';
  FBtnTrig50.Left := 12; FBtnTrig50.Top := 282; FBtnTrig50.Width := 136; FBtnTrig50.Height := 25;
  FBtnTrig50.OnClick := @OnTrig50Click;

  FBtnTrigCenter := TButton.Create(Self);
  FBtnTrigCenter.Parent := FPnlTrig; FBtnTrigCenter.Caption := 'Center trigger';
  FBtnTrigCenter.Left := 156; FBtnTrigCenter.Top := 282; FBtnTrigCenter.Width := 136; FBtnTrigCenter.Height := 25;
  FBtnTrigCenter.OnClick := @OnTrigCenterClick;

  // Acquisition
  FPnlAcq := MakeSideCard('Acquisition', 132, 800);
  with TLabel.Create(Self) do begin Parent := FPnlAcq; Left := 12; Top := 34; Caption := 'Memory depth:'; end;
  FCbMdep := TComboBox.Create(Self);
  FCbMdep.Parent := FPnlAcq; FCbMdep.Style := csDropDownList;
  FCbMdep.Left := 132; FCbMdep.Top := 30; FCbMdep.Width := 160;
  for I := 0 to High(MEM_DEPTHS) do FCbMdep.Items.Add(IntToStr(MEM_DEPTHS[I] div 1024) + 'K pts');
  FCbMdep.OnChange := @OnMdepChange;

  FChkRoll := TCheckBox.Create(Self);
  FChkRoll.Parent := FPnlAcq; FChkRoll.Caption := 'Roll mode (≥200ms/div)';
  FChkRoll.Left := 12; FChkRoll.Top := 62; FChkRoll.Width := 180;
  FChkRoll.OnClick := @OnRollClick;

  with TLabel.Create(Self) do begin Parent := FPnlAcq; Left := 12; Top := 90; Caption := 'Interleave:'; end;
  FCbInterleave := TComboBox.Create(Self);
  FCbInterleave.Parent := FPnlAcq; FCbInterleave.Style := csDropDownList;
  FCbInterleave.Left := 132; FCbInterleave.Top := 86; FCbInterleave.Width := 160;
  FCbInterleave.Items.Add('Off'); FCbInterleave.Items.Add('On'); FCbInterleave.Items.Add('Auto');
  FCbInterleave.OnChange := @OnInterleaveChange;

  FLblInterleaveStat := TLabel.Create(Self);
  FLblInterleaveStat.Parent := FPnlAcq; FLblInterleaveStat.Left := 12; FLblInterleaveStat.Top := 112;
  FLblInterleaveStat.Font.Size := 8;
end;

procedure TFrameScope.ApplyTheme(const Pal: TThemePalette);
  procedure PaintP(P: TPanel);
  var I: Integer;
  begin
    P.Color := Pal.Panel; P.Font.Color := Pal.Fg;
    for I := 0 to P.ControlCount - 1 do
    begin
      if P.Controls[I] is TLabel then
      begin
        if TLabel(P.Controls[I]).Tag = 999 then TLabel(P.Controls[I]).Font.Color := Pal.Muted
        else TLabel(P.Controls[I]).Font.Color := Pal.Fg;
      end
      else if P.Controls[I] is TCheckBox then TCheckBox(P.Controls[I]).Font.Color := Pal.Fg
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
  FPnlTopBar.Color := Pal.Canvas;
  FPnlPlot.Color := Pal.Plot;
  PaintP(FPnlFft);
  PaintP(FPnlMeas);
  PaintP(FPnlCh[0]); PaintP(FPnlCh[1]);
  PaintP(FPnlHor);
  PaintP(FPnlTrig);
  PaintP(FPnlAcq);
  FGridMeas.Color := Pal.Panel;
  FGridMeas.FixedColor := Pal.Surface;
  FGridMeas.Font.Color := Pal.Fg;
  FLblFftNotes.Font.Color := Pal.Amber;
  RedrawPlots;
end;

procedure TFrameScope.SayToast(const Msg: string; Ms: Integer);
begin
  FLblToast.Caption := Msg;
  FToastClearAt := GetTickCount64 + QWord(Ms);
end;

procedure TFrameScope.UpdateFromSnapshot(const S: TUiSnapshot);
var
  Ch, I, ProbeCnt: Integer;
  Stopped, Qual, IsBand: Boolean;
  Vd, LoLim, HiLim, SpanLim: Double;
begin
  FLastSnap := S;
  FUpdatingUi := True;
  try
    if (FToastClearAt > 0) and (GetTickCount64 >= FToastClearAt) then
    begin
      FLblToast.Caption := '';
      FToastClearAt := 0;
    end;

    Stopped := S.ScopeStatus.Stat = 'STOP';
    if Stopped then FBtnRunStop.Caption := 'Stopped' else FBtnRunStop.Caption := 'Running';
    if S.Scope.Sweep = swSING then FBtnSingle.Font.Style := [fsBold] else FBtnSingle.Font.Style := [];
    FBtnForce.Enabled := S.ScopeStatus.Stat = 'WAIT';
    FLblStatPill.Caption := S.ScopeStatus.Stat;
    if (S.ScopeStatus.Stat = 'TD') or (S.ScopeStatus.Stat = 'RUN') then FLblStatPill.Font.Color := FPal.Success
    else if Stopped then FLblStatPill.Font.Color := FPal.Danger
    else FLblStatPill.Font.Color := FPal.Amber;

    // XY guard: back to Y-T if channel turned off
    if S.XyOn and not (S.Scope.Ch[0].On and S.Scope.Ch[1].On) then
      FCtrl.SetXy(False);

    FBtnXY.Enabled := FwHas(S.Idn.Fw, 'desktop') and S.Scope.Ch[0].On and S.Scope.Ch[1].On;
    if S.XyOn then
    begin
      FBtnXY.Font.Style := [fsBold]; FBtnYT.Font.Style := [];
    end
    else
    begin
      FBtnXY.Font.Style := []; FBtnYT.Font.Style := [fsBold];
    end;
    FBtnXyDots.Visible := S.XyOn;
    FBtnXyLines.Visible := S.XyOn;
    if S.XyStyle = xyDots then begin FBtnXyDots.Font.Style := [fsBold]; FBtnXyLines.Font.Style := []; end
    else begin FBtnXyDots.Font.Style := []; FBtnXyLines.Font.Style := [fsBold]; end;

    FCbCursors.Visible := not S.XyOn;
    FCbCursors.ItemIndex := Ord(S.Cursors);
    FBtnFft.Visible := not S.XyOn;
    if S.FftOn then FBtnFft.Font.Style := [fsBold] else FBtnFft.Font.Style := [];
    FBtnRefs.Visible := not S.XyOn;

    FPnlFft.Visible := S.FftOn and (not S.XyOn);
    if FPnlFft.Visible then
    begin
      FCbFftSrc.ItemIndex := S.FftSrc;
      FCbFftWin.ItemIndex := Ord(S.FftWin);
      FCbFftScale.ItemIndex := Ord(S.FftScale);
      FCbFftSpan.ItemIndex := Ord(S.FftSpan);
      if S.FftMarkers then FBtnFftMarkers.Font.Style := [fsBold] else FBtnFftMarkers.Font.Style := [];
    end;

    // Channels
    for Ch := 0 to 1 do
    begin
      if S.Scope.Ch[Ch].On then FBtnChOn[Ch].Caption := 'ON' else FBtnChOn[Ch].Caption := 'OFF';
      FBtnChOn[Ch].Enabled := not (S.Scope.Ch[Ch].On and (not S.Scope.Ch[1 - Ch].On));
      if S.Scope.Ch[Ch].Coup = cpDC then begin FBtnChDc[Ch].Font.Style := [fsBold]; FBtnChAc[Ch].Font.Style := []; end
      else begin FBtnChDc[Ch].Font.Style := []; FBtnChAc[Ch].Font.Style := [fsBold]; end;
      FBtnChDc[Ch].Enabled := S.Scope.Ch[Ch].On;
      FBtnChAc[Ch].Enabled := S.Scope.Ch[Ch].On;

      if FwHas(S.Idn.Fw, 'v022') then ProbeCnt := Length(PROBES_V022) else ProbeCnt := Length(PROBES_V021);
      if FCbChProbe[Ch].Items.Count <> ProbeCnt then
      begin
        FCbChProbe[Ch].Items.Clear;
        for I := 0 to ProbeCnt - 1 do
          if ProbeCnt = Length(PROBES_V022) then FCbChProbe[Ch].Items.Add('×' + IntToStr(PROBES_V022[I]))
          else FCbChProbe[Ch].Items.Add('×' + IntToStr(PROBES_V021[I]));
      end;
      if ProbeCnt = Length(PROBES_V022) then FCbChProbe[Ch].ItemIndex := IndexOfInt(PROBES_V022, S.Scope.Ch[Ch].Probe)
      else FCbChProbe[Ch].ItemIndex := IndexOfInt(PROBES_V021, S.Scope.Ch[Ch].Probe);
      FCbChProbe[Ch].Enabled := S.Scope.Ch[Ch].On;

      Vd := VDiv(S.Scope.Ch[Ch]);
      FLblChVdiv[Ch].Caption := 'Volts/div: ' + FmtVolt(Vd);
      FBtnVdivMinus[Ch].Enabled := S.Scope.Ch[Ch].On and (S.Scope.Ch[Ch].VdivMv > VDIV_MV[0]);
      FBtnVdivPlus[Ch].Enabled := S.Scope.Ch[Ch].On and (S.Scope.Ch[Ch].VdivMv < VDIV_MV[High(VDIV_MV)]);
      FLblChOffs[Ch].Caption := Format('Offset: %s (%.2f div)', [FmtVolt(S.Scope.Ch[Ch].OffsetDiv * Vd), S.Scope.Ch[Ch].OffsetDiv], InvariantFS);
      FTbChOffs[Ch].Position := Round(S.Scope.Ch[Ch].OffsetDiv * 10.0);
      FTbChOffs[Ch].Enabled := S.Scope.Ch[Ch].On;
    end;

    // Horizontal
    FLblTbVal.Caption := 'Time/div: ' + FmtTime(TIMEBASES[S.Scope.Tb]);
    FBtnTbMinus.Enabled := S.Scope.Tb > 0;
    if S.XyOn then FBtnTbPlus.Enabled := S.Scope.Tb < XY_TB_MAX else FBtnTbPlus.Enabled := S.Scope.Tb < High(TIMEBASES);
    FLblHoffVal.Caption := 'Offset: ' + FmtTime(S.Scope.Hoff);
    FTbHoff.Position := Max(-50, Min(50, Round((S.Scope.Hoff / TIMEBASES[S.Scope.Tb]) * 10.0)));

    // Trigger
    if S.Scope.Trig.Src = 1 then begin FBtnTrigCh1.Font.Style := [fsBold]; FBtnTrigCh2.Font.Style := []; end
    else begin FBtnTrigCh1.Font.Style := []; FBtnTrigCh2.Font.Style := [fsBold]; end;
    FBtnTrigCh1.Enabled := S.Scope.Ch[0].On;
    FBtnTrigCh2.Enabled := S.Scope.Ch[1].On;

    Qual := FwHas(S.Idn.Fw, 'qualTrig');
    FCbTrigType.Enabled := Qual;
    if Ord(S.Scope.Trig.TrigType) < 4 then FCbTrigType.ItemIndex := Ord(S.Scope.Trig.TrigType);
    FCbSweep.ItemIndex := Ord(S.Scope.Sweep);
    if S.Scope.Trig.Slope = tsPOS then begin FBtnTrigPos.Font.Style := [fsBold]; FBtnTrigNeg.Font.Style := []; end
    else begin FBtnTrigPos.Font.Style := []; FBtnTrigNeg.Font.Style := [fsBold]; end;

    Vd := VDiv(S.Scope.Ch[S.Scope.Trig.Src - 1]);
    LoLim := (-4.0 - S.Scope.Ch[S.Scope.Trig.Src - 1].OffsetDiv) * Vd;
    HiLim := (4.0 - S.Scope.Ch[S.Scope.Trig.Src - 1].OffsetDiv) * Vd;
    SpanLim := Max(1e-9, HiLim - LoLim);
    IsBand := IsBandTrig(S.Scope.Trig.TrigType);

    FLblTrigLev2.Visible := IsBand;
    FTbTrigLev2.Visible := IsBand;
    if IsBand then
    begin
      FLblTrigLev1.Caption := 'High level: ' + FmtVolt(S.Scope.Trig.LvHigh);
      FTbTrigLev1.Position := Round(((S.Scope.Trig.LvHigh - LoLim) / SpanLim) * 200.0) - 100;
      FLblTrigLev2.Caption := 'Low level: ' + FmtVolt(S.Scope.Trig.LvLow);
      FTbTrigLev2.Position := Round(((S.Scope.Trig.LvLow - LoLim) / SpanLim) * 200.0) - 100;
    end
    else
    begin
      FLblTrigLev1.Caption := 'Level: ' + FmtVolt(S.Scope.Trig.Level);
      FTbTrigLev1.Position := Round(((S.Scope.Trig.Level - LoLim) / SpanLim) * 200.0) - 100;
    end;

    FCbTrigWhen.Visible := Qual and (S.Scope.Trig.TrigType <> ttEDGE) and (S.Scope.Trig.TrigType <> ttVID);
    FEdTrigTLow.Visible := FCbTrigWhen.Visible and (S.Scope.Trig.WhenCond in [twGRE, twINS, twOUTS]);
    FEdTrigTUpp.Visible := FCbTrigWhen.Visible and (S.Scope.Trig.WhenCond in [twLESS, twINS, twOUTS]);
    if FCbTrigWhen.Visible then
    begin
      FCbTrigWhen.ItemIndex := Ord(S.Scope.Trig.WhenCond);
      if not FEdTrigTLow.Focused then FEdTrigTLow.Text := FmtTime(S.Scope.Trig.TLow);
      if not FEdTrigTUpp.Focused then FEdTrigTUpp.Text := FmtTime(S.Scope.Trig.TUpp);
    end;

    FLblTrigPos.Caption := Format('Position: %.1f %%', [S.Scope.Trig.Pos], InvariantFS);
    FTbTrigPos.Position := Round(S.Scope.Trig.Pos * 2.0);
    FChkNrej.Checked := S.Scope.Trig.Nrej;
    FBtnTrig50.Visible := not IsBand;

    // Acquisition
    FCbMdep.ItemIndex := IndexOfInt(MEM_DEPTHS, S.Scope.MDepth);
    FChkRoll.Checked := S.Scope.Roll;
    FCbInterleave.ItemIndex := Ord(S.Scope.Interleave);
    if (S.Scope.Interleave = imOFF) or (not S.ScopeStatus.Interleave.Valid) then
      FLblInterleaveStat.Caption := ''
    else if S.ScopeStatus.Interleave.Active then
      FLblInterleaveStat.Caption := 'Interleave in force'
    else
      FLblInterleaveStat.Caption := 'Blocked: ' + InterleaveBlockersText(S.ScopeStatus.Interleave.Blockers);

    UpdateMeasTable(S);
  finally
    FUpdatingUi := False;
  end;
  RedrawPlots;
end;

procedure TFrameScope.UpdateMeasTable(const S: TUiSnapshot);
var
  I, RowN, Ch, DummyExp: Integer;
  P, KindStr, CurStr, MinStr, MaxStr, MeanStr, SdStr, NStr: string;
  K, Mk: TMeasKey;
  FoundMk: Boolean;
  V: Double;
  St: TMeasStat;
  Tot: Integer;
  CurTxt, Dt, Dv: string;
  T0, SpanT, Ta, Tb, Va, Vb: Double;
  Vd: Double;

  function FmtCell(KVal: TMeasKey; Val: Double; Digits: Integer): string;
  begin
    if IsNan(Val) or IsInfinite(Val) then Exit('—');
    if MEAS_KEY_UNITS[KVal] = '%' then Exit(Format('%.1f %%', [Val], InvariantFS));
    if MEAS_KEY_UNITS[KVal] = '' then Exit(FmtPrecision(Val, 4));
    Result := FmtStable(Val, MEAS_KEY_UNITS[KVal], Digits, -999, DummyExp);
  end;

begin
  // Cursor readout
  if S.Cursors = cmOFF then
    FLblCursorReadout.Caption := ''
  else
  begin
    CurTxt := '';
    if S.Cursors in [cmT, cmTV] then
    begin
      SpanT := 10.0 * TIMEBASES[S.Scope.Tb];
      T0 := -(S.Scope.Trig.Pos / 100.0) * SpanT;
      Ta := T0 + FCurA * SpanT;
      Tb := T0 + FCurB * SpanT;
      Dt := FmtTime(Tb - Ta);
      if Abs(Tb - Ta) > 1e-12 then
        CurTxt := Format('A:%s  B:%s  ΔT:%s (1/ΔT:%s)', [FmtTime(Ta), FmtTime(Tb), Dt, FmtHz(1.0 / Abs(Tb - Ta), True)])
      else
        CurTxt := Format('A:%s  B:%s  ΔT:0 s', [FmtTime(Ta), FmtTime(Tb)]);
    end;
    if S.Cursors in [cmV, cmTV] then
    begin
      Ch := 0;
      if (not S.Scope.Ch[0].On) and S.Scope.Ch[1].On then Ch := 1;
      Vd := VDiv(S.Scope.Ch[Ch]);
      Va := (0.5 - FCurYa) * 8.0 * Vd - S.Scope.Ch[Ch].OffsetDiv * Vd;
      Vb := (0.5 - FCurYb) * 8.0 * Vd - S.Scope.Ch[Ch].OffsetDiv * Vd;
      Dv := FmtVolt(Vb - Va);
      if CurTxt <> '' then CurTxt := CurTxt + '  |  ';
      CurTxt := CurTxt + Format('a:%s  b:%s  ΔV:%s', [FmtVolt(Va), FmtVolt(Vb), Dv]);
    end;
    FLblCursorReadout.Caption := CurTxt;
  end;

  RowN := 0;
  FGridMeas.RowCount := 1 + MEAS_MAX;
  for I := 0 to High(S.ScopeMeasPicks) do
  begin
    P := S.ScopeMeasPicks[I];
    if Length(P) < 3 then Continue;
    Ch := StrToIntDef(Copy(P, 1, 1), 0);
    if (Ch < 0) or (Ch > 1) or (not S.Scope.Ch[Ch].On) then Continue;
    KindStr := Copy(P, 3, MaxInt);
    Inc(RowN);
    if KindStr = 'fc' then
    begin
      FGridMeas.Cells[0, RowN] := Format('CH%d FC', [Ch + 1]);
      if (not IsNan(S.ScopeStatus.Fcnt[Ch])) and (S.ScopeStatus.Fcnt[Ch] > 0) then
        CurStr := FmtStableAuto(S.ScopeStatus.Fcnt[Ch], 'Hz', 5)
      else
        CurStr := '—';
      FGridMeas.Cells[1, RowN] := CurStr;
      FGridMeas.Cells[2, RowN] := '—';
      FGridMeas.Cells[3, RowN] := '—';
      FGridMeas.Cells[4, RowN] := '—';
      FGridMeas.Cells[5, RowN] := '—';
      FGridMeas.Cells[6, RowN] := '—';
    end
    else
    begin
      FoundMk := False;
      Mk := mkFreq;
      for K := Low(TMeasKey) to High(TMeasKey) do
        if MEAS_KEY_IDS[K] = KindStr then begin Mk := K; FoundMk := True; Break; end;
      if not FoundMk then begin Dec(RowN); Continue; end;
      FGridMeas.Cells[0, RowN] := Format('CH%d %s', [Ch + 1, MEAS_KEY_LABELS[Mk]]);
      if S.Meas[Ch].Valid then V := S.Meas[Ch].Vals[Mk] else V := NaN;
      CurStr := FmtCell(Mk, V, MEAS_KEY_DIGITS[Mk]);
      if S.Meas[Ch].Valid and ((Mk = mkFreq) or (Mk = mkPeriod)) and ApproxFreqSrc(S.Meas[Ch].Src) and (CurStr <> '—') then
        CurStr := '≈ ' + CurStr;
      FGridMeas.Cells[1, RowN] := CurStr;

      St := S.MeasStats[Ch, Mk];
      if St.Run.N > 0 then
      begin
        MinStr := FmtCell(Mk, St.Run.MinVal, MEAS_KEY_DIGITS[Mk]);
        MaxStr := FmtCell(Mk, St.Run.MaxVal, MEAS_KEY_DIGITS[Mk]);
        MeanStr := FmtCell(Mk, St.Run.Mean, MEAS_KEY_DIGITS[Mk]);
        SdStr := FmtCell(Mk, RunStdDev(St.Run), 3);
      end
      else
      begin
        MinStr := '—'; MaxStr := '—'; MeanStr := '—'; SdStr := '—';
      end;
      Tot := St.Run.N + St.Skipped;
      if St.Skipped > 0 then NStr := Format('%d/%d', [St.Run.N, Tot])
      else NStr := IntToStr(St.Run.N);
      FGridMeas.Cells[2, RowN] := MinStr;
      FGridMeas.Cells[3, RowN] := MaxStr;
      FGridMeas.Cells[4, RowN] := MeanStr;
      FGridMeas.Cells[5, RowN] := SdStr;
      FGridMeas.Cells[6, RowN] := NStr;
    end;
  end;
  if RowN = 0 then
  begin
    FGridMeas.RowCount := 2;
    for I := 0 to 6 do FGridMeas.Cells[I, 1] := '';
  end
  else
    FGridMeas.RowCount := RowN + 1;
end;

procedure TFrameScope.RedrawPlots;
begin
  FPbScope.Invalidate;
  if FPnlFft.Visible then FPbFft.Invalidate;
end;

procedure TFrameScope.OnScopePaint(Sender: TObject);
var
  W, H: Integer;
begin
  W := FPbScope.Width; H := FPbScope.Height;
  if (W <= 4) or (H <= 4) then Exit;
  if (FScopeBmp.Width <> W) or (FScopeBmp.Height <> H) then
    FScopeBmp.SetSize(W, H);
  DrawScopeToCanvas(FScopeBmp.Canvas, W, H);
  FPbScope.Canvas.Draw(0, 0, FScopeBmp);
end;

procedure TFrameScope.DrawScopeToCanvas(C: TCanvas; W, H: Integer);
var
  LiveFrames: TFrameArray;
  Ref0, Ref1, FftFr: TFrame;
  S: TScopeCfg;
  I, K, X, Y, PrevX, PrevY, PlotX, PlotW, Xa, Xb: Integer;
  Dx, Dy, T0, Span, Fspan, ScreenSpan, Vd, Offs: Double;
  Fx, Fy: TFrame;
  AxAt, AxPer, AyAt, AyPer: Double;
  HdrLeft, HdrRight, BotTxt: string;

  function VoltsToY(ChIdx: Integer; V: Double): Integer;
  var Cv, Co: Double;
  begin
    Cv := VDiv(S.Ch[ChIdx]);
    Co := S.Ch[ChIdx].OffsetDiv * Cv;
    Result := Round(H * 0.5 - ((V + Co) / Cv) * (H / 8.0));
  end;

  function ClampY(Yv: Integer): Integer;
  begin
    if Yv < -2 then Result := -2 else if Yv > H + 2 then Result := H + 2 else Result := Yv;
  end;

  procedure DrawTraceFrame(const F: TFrame; IsRef: Boolean);
  var
    Sparse, HasLo, FirstP: Boolean;
    N, FirstIdx, EndIdx, J, Xp, Yp, Ymn, Ymx, ColX, I0, I1: Integer;
    MidOff, Mn, Mx: Double;
    Col: TColor;
  begin
    if not F.Valid then Exit;
    N := Length(F.Volts);
    if N = 0 then Exit;
    Col := FPal.Ch[F.Ch];
    if IsRef then
    begin
      C.Pen.Color := BlendColor(Col, FPal.Plot, 0.45);
      C.Pen.Style := psDot;
      C.Pen.Width := 1;
    end
    else
    begin
      C.Pen.Color := Col;
      C.Pen.Style := psSolid;
      C.Pen.Width := 1;
    end;
    HasLo := Length(F.Lo) > 0;
    Sparse := (IsRef or (F.Win.Valid and (F.Xinc < 1.5 * F.Win.Interval))) and (((F.Xinc / Span) * W) > 1.0);
    if Sparse then
    begin
      if HasLo then MidOff := 0.5 else MidOff := 0.0;
      FirstIdx := Max(0, Floor((T0 - F.Xorig) / F.Xinc) - 1);
      EndIdx := Min(N, Ceil((T0 + Span - F.Xorig) / F.Xinc) + 1);
      FirstP := True;
      for J := FirstIdx to EndIdx - 1 do
      begin
        Xp := Round(((F.Xorig + (J + MidOff) * F.Xinc - T0) / Span) * W);
        if HasLo then
        begin
          Yp := ClampY(VoltsToY(F.Ch, F.Lo[J]));
          if FirstP then begin C.MoveTo(Xp, Yp); FirstP := False; end else C.LineTo(Xp, Yp);
          C.LineTo(Xp, ClampY(VoltsToY(F.Ch, F.Hi[J])));
        end
        else
        begin
          Yp := ClampY(VoltsToY(F.Ch, F.Volts[J]));
          if FirstP then begin C.MoveTo(Xp, Yp); FirstP := False; end else C.LineTo(Xp, Yp);
        end;
      end;
    end
    else
    begin
      FirstP := True;
      for ColX := 0 to W - 1 do
      begin
        I0 := Max(0, Floor((T0 + (ColX / W) * Span - F.Xorig) / F.Xinc));
        I1 := Min(N, Ceil((T0 + ((ColX + 1) / W) * Span - F.Xorig) / F.Xinc));
        if (I1 <= 0) or (I0 >= N) then Continue;
        Mn := Infinity; Mx := -Infinity;
        for J := I0 to Max(I0, I1 - 1) do
        begin
          if HasLo then
          begin
            if F.Lo[J] < Mn then Mn := F.Lo[J];
            if F.Hi[J] > Mx then Mx := F.Hi[J];
          end
          else
          begin
            if F.Volts[J] < Mn then Mn := F.Volts[J];
            if F.Volts[J] > Mx then Mx := F.Volts[J];
          end;
        end;
        Ymn := ClampY(VoltsToY(F.Ch, Mn));
        Ymx := ClampY(VoltsToY(F.Ch, Mx));
        if FirstP then begin C.MoveTo(ColX, Ymn); FirstP := False; end else C.LineTo(ColX, Ymn);
        C.LineTo(ColX, Ymx);
      end;
    end;
    C.Pen.Style := psSolid;
  end;

  procedure DrawMarkerTag(Mx, My: Integer; Col: TColor; const Txt: string; DirRight: Boolean);
  var
    Pts: array[0..4] of TPoint;
  begin
    C.Brush.Color := Col;
    C.Pen.Color := Col;
    if DirRight then
    begin
      Pts[0] := Point(Mx, My - 7); Pts[1] := Point(Mx + 12, My - 7);
      Pts[2] := Point(Mx + 17, My); Pts[3] := Point(Mx + 12, My + 7); Pts[4] := Point(Mx, My + 7);
    end
    else
    begin
      Pts[0] := Point(Mx, My - 7); Pts[1] := Point(Mx - 12, My - 7);
      Pts[2] := Point(Mx - 17, My); Pts[3] := Point(Mx - 12, My + 7); Pts[4] := Point(Mx, My + 7);
    end;
    C.Polygon(Pts);
    C.Font.Name := 'Consolas'; C.Font.Size := 8; C.Font.Style := [fsBold];
    C.Font.Color := FPal.OnChannel;
    if DirRight then C.TextOut(Mx + 3, My - 6, Txt)
    else C.TextOut(Mx - 13, My - 6, Txt);
    C.Font.Style := [];
  end;

  procedure DrawLevelLine(Yv: Integer; Col: TColor; const TagStr: string);
  begin
    if TagStr = 'T' then
    begin
      C.Pen.Color := BlendColor(Col, FPal.Plot, 0.45);
      C.Pen.Style := psDash;
    end
    else
    begin
      C.Pen.Color := BlendColor(Col, FPal.Plot, 0.75);
      C.Pen.Style := psDot;
    end;
    C.MoveTo(0, Yv); C.LineTo(W, Yv);
    C.Pen.Style := psSolid;
    DrawMarkerTag(W, Yv, Col, TagStr, False);
  end;

begin
  C.Brush.Color := FPal.Plot;
  C.FillRect(0, 0, W, H);
  S := FLastSnap.Scope;
  FCtrl.GetScopeFramesCopy(LiveFrames, Ref0, Ref1, FftFr);

  if FLastSnap.XyOn then
  begin
    PlotW := Min(W, Round(H * 1.25));
    PlotX := (W - PlotW) div 2;
  end
  else
  begin
    PlotX := 0; PlotW := W;
  end;

  // Grid 10x8
  Dx := PlotW / 10.0; Dy := H / 8.0;
  C.Pen.Color := FPal.Grid; C.Pen.Style := psDot;
  for I := 1 to 9 do
  begin
    X := PlotX + Round(I * Dx);
    C.MoveTo(X, 0); C.LineTo(X, H);
  end;
  for I := 1 to 7 do
  begin
    Y := Round(I * Dy);
    C.MoveTo(PlotX, Y); C.LineTo(PlotX + PlotW, Y);
  end;
  C.Pen.Style := psSolid;
  C.Pen.Color := FPal.Axis;
  C.MoveTo(PlotX + PlotW div 2, 0); C.LineTo(PlotX + PlotW div 2, H);
  C.MoveTo(PlotX, H div 2); C.LineTo(PlotX + PlotW, H div 2);
  for I := 0 to 50 do
  begin
    X := PlotX + Round((I * PlotW) / 50.0);
    C.MoveTo(X, H div 2 - 3); C.LineTo(X, H div 2 + 4);
  end;
  for I := 0 to 40 do
  begin
    Y := Round((I * H) / 40.0);
    C.MoveTo(PlotX + PlotW div 2 - 3, Y); C.LineTo(PlotX + PlotW div 2 + 4, Y);
  end;

  if FLastSnap.XyOn then
  begin
    if Length(LiveFrames) = 0 then FHasHeldXy := False
    else if XyPair(LiveFrames, Fx, Fy) then
    begin
      FHeldXyX := Fx; FHeldXyY := Fy; FHasHeldXy := True;
    end;
    if FHasHeldXy then
    begin
      XyAxis(VDiv(S.Ch[0]), S.Ch[0].OffsetDiv, PlotW, 10.0, AxAt, AxPer);
      XyAxis(VDiv(S.Ch[1]), S.Ch[1].OffsetDiv, H, 8.0, AyAt, AyPer);
      if FLastSnap.XyStyle = xyDots then
      begin
        C.Brush.Color := FPal.Ch[0];
        C.Pen.Color := FPal.Ch[0];
        for I := 0 to High(FHeldXyX.Volts) do
        begin
          X := PlotX + Round(AxAt + FHeldXyX.Volts[I] * AxPer);
          Y := H - Round(AyAt + FHeldXyY.Volts[I] * AyPer);
          C.FillRect(X - 1, Y - 1, X + 1, Y + 1);
        end;
      end
      else
      begin
        C.Pen.Color := FPal.Ch[0];
        for I := 0 to High(FHeldXyX.Volts) do
        begin
          X := PlotX + Round(AxAt + FHeldXyX.Volts[I] * AxPer);
          Y := H - Round(AyAt + FHeldXyY.Volts[I] * AyPer);
          if I = 0 then C.MoveTo(X, Y) else C.LineTo(X, Y);
        end;
      end;
      C.Brush.Color := FPal.Plot;
      C.Font.Color := FPal.Muted; C.Font.Style := [fsBold];
      C.TextOut(PlotX + PlotW - 26, H - 18, 'XY');
      C.Font.Style := [];
    end
    else
    begin
      C.Brush.Color := FPal.Plot; C.Font.Color := FPal.Muted;
      C.TextOut(W div 2 - 60, H div 2 - 10, 'Waiting for a frame...');
    end;
  end
  else
  begin
    // Time window
    ScreenSpan := 10.0 * TIMEBASES[S.Tb];
    if Length(LiveFrames) = 0 then
    begin
      T0 := -(S.Trig.Pos / 100.0) * ScreenSpan;
      Span := ScreenSpan;
    end
    else
    begin
      Fspan := LiveFrames[0].Xinc * Length(LiveFrames[0].Volts);
      if IsRolling(S) and (not FrameTriggered(LiveFrames[0])) and (Fspan < ScreenSpan) then
      begin
        T0 := LiveFrames[0].Xorig + Fspan - ScreenSpan;
        Span := ScreenSpan;
      end
      else if LiveFrames[0].Win.Valid then
      begin
        T0 := LiveFrames[0].Xorig + (LiveFrames[0].Win.StartPos - LiveFrames[0].Win.First) * LiveFrames[0].Win.Interval;
        Span := LiveFrames[0].Win.Len * LiveFrames[0].Win.Interval;
      end
      else
      begin
        T0 := LiveFrames[0].Xorig;
        Span := Fspan;
      end;
    end;

    // Record boundary shading
    if (Length(LiveFrames) > 0) and LiveFrames[0].Win.Valid and
       not (IsRolling(S) and not FrameTriggered(LiveFrames[0])) then
    begin
      Xa := Max(0, Min(W, Round(((LiveFrames[0].Win.First - LiveFrames[0].Win.StartPos) / LiveFrames[0].Win.Len) * W)));
      Xb := Max(0, Min(W, Round(((LiveFrames[0].Win.EndIdx - LiveFrames[0].Win.StartPos) / LiveFrames[0].Win.Len) * W)));
      if (Xa > 0) or (Xb < W) then
      begin
        C.Brush.Color := BlendColor(FPal.Grid, FPal.Plot, 0.25);
        if (Xb <= 0) or (Xa >= W) then C.FillRect(0, 0, W, H)
        else
        begin
          if Xa > 0 then C.FillRect(0, 0, Xa, H);
          if Xb < W then C.FillRect(Xb, 0, W, H);
          C.Pen.Color := FPal.Muted; C.Pen.Style := psDash;
          if (Xa > 0) and (Xa < W) then begin C.MoveTo(Xa, 0); C.LineTo(Xa, H); end;
          if (Xb > 0) and (Xb < W) then begin C.MoveTo(Xb, 0); C.LineTo(Xb, H); end;
          C.Pen.Style := psSolid;
        end;
      end;
    end;

    DrawTraceFrame(Ref0, True);
    DrawTraceFrame(Ref1, True);
    for I := 0 to High(LiveFrames) do
      DrawTraceFrame(LiveFrames[I], False);

    // Channel markers & trigger lines
    for I := 0 to 1 do
    begin
      if not S.Ch[I].On then Continue;
      DrawMarkerTag(0, ClampY(VoltsToY(I, 0.0)), FPal.Ch[I], IntToStr(I + 1), True);
      if S.Trig.Src = I + 1 then
      begin
        if S.Trig.TrigType <> ttVID then
        begin
          if not IsBandTrig(S.Trig.TrigType) then
            DrawLevelLine(ClampY(VoltsToY(I, S.Trig.Level)), FPal.Ch[I], 'T')
          else if DecidesHigh(S.Trig.TrigType, S.Trig.Slope) then
          begin
            DrawLevelLine(ClampY(VoltsToY(I, S.Trig.LvHigh)), FPal.Ch[I], 'T');
            DrawLevelLine(ClampY(VoltsToY(I, S.Trig.LvLow)), FPal.Ch[I], 'L');
          end
          else
          begin
            DrawLevelLine(ClampY(VoltsToY(I, S.Trig.LvHigh)), FPal.Ch[I], 'H');
            DrawLevelLine(ClampY(VoltsToY(I, S.Trig.LvLow)), FPal.Ch[I], 'T');
          end;
        end;
      end;
    end;

    // Top trigger position triangle
    X := Round((S.Trig.Pos / 100.0) * W);
    C.Brush.Color := FPal.Amber; C.Pen.Color := FPal.Amber;
    C.Polygon([Point(X - 6, 0), Point(X + 6, 0), Point(X, 8)]);

    if Length(LiveFrames) = 0 then
    begin
      C.Brush.Color := FPal.Plot; C.Font.Color := FPal.Muted;
      C.TextOut(W div 2 - 60, H div 2 - 10, 'Waiting for a frame...');
    end;

    // Cursors
    if FLastSnap.Cursors <> cmOFF then
    begin
      C.Pen.Color := FPal.Accent; C.Pen.Style := psDash;
      C.Font.Name := 'Consolas'; C.Font.Size := 8; C.Font.Color := FPal.Accent;
      C.Brush.Color := FPal.Plot;
      if FLastSnap.Cursors in [cmT, cmTV] then
      begin
        X := Round(FCurA * W); C.MoveTo(X, 0); C.LineTo(X, H); C.TextOut(X + 4, 24, 'A');
        X := Round(FCurB * W); C.MoveTo(X, 0); C.LineTo(X, H); C.TextOut(X + 4, 24, 'B');
      end;
      if FLastSnap.Cursors in [cmV, cmTV] then
      begin
        Y := Round(FCurYa * H); C.MoveTo(0, Y); C.LineTo(W, Y); C.TextOut(20, Y - 14, 'a');
        Y := Round(FCurYb * H); C.MoveTo(0, Y); C.LineTo(W, Y); C.TextOut(20, Y - 14, 'b');
      end;
      C.Pen.Style := psSolid;
    end;
  end;

  // Header & Footer overlays
  C.Brush.Style := bsClear;
  C.Font.Name := 'Consolas'; C.Font.Size := 8; C.Font.Color := FPal.Muted;
  HdrLeft := Format('%s/div · %s · %dK pts', [FmtTime(TIMEBASES[S.Tb]), FmtSps(FLastSnap.ScopeStatus.Srate), S.MDepth div 1024]);
  if GenHalvesScope(FLastSnap.Model, FLastSnap.Gen) then HdrLeft := HdrLeft + ' (GEN: max /2)';
  HdrRight := 'T ' + TrigSummaryText(S.Trig);
  C.TextOut(10, 4, HdrLeft);
  C.TextOut(Max(10, W - C.TextWidth(HdrRight) - 10), 4, HdrRight);

  X := 10;
  for I := 0 to 1 do
    if S.Ch[I].On then
    begin
      C.Font.Color := FPal.Ch[I];
      if FLastSnap.XyOn then
      begin
        if I = 0 then BotTxt := 'X ' else BotTxt := 'Y ';
      end
      else BotTxt := '';
      if S.Ch[I].Coup = cpAC then BotTxt := BotTxt + Format('CH%d %s/div AC ×%d', [I + 1, FmtVolt(VDiv(S.Ch[I])), S.Ch[I].Probe])
      else BotTxt := BotTxt + Format('CH%d %s/div DC ×%d', [I + 1, FmtVolt(VDiv(S.Ch[I])), S.Ch[I].Probe]);
      C.TextOut(X, H - 18, BotTxt);
      Inc(X, C.TextWidth(BotTxt) + 16);
    end;
  if not FLastSnap.XyOn then
  begin
    if Ref0.Valid then begin C.Font.Color := BlendColor(FPal.Ch[0], FPal.Plot, 0.6); C.TextOut(X, H - 18, 'R1'); Inc(X, 24); end;
    if Ref1.Valid then begin C.Font.Color := BlendColor(FPal.Ch[1], FPal.Plot, 0.6); C.TextOut(X, H - 18, 'R2'); end;
  end;
  C.Brush.Style := bsSolid;
end;

procedure TFrameScope.OnScopeMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Fx, Fy, BestD, D: Double;
begin
  if (FLastSnap.Cursors = cmOFF) or FLastSnap.XyOn then Exit;
  if (FPbScope.Width <= 0) or (FPbScope.Height <= 0) then Exit;
  Fx := X / FPbScope.Width;
  Fy := Y / FPbScope.Height;
  BestD := 1e9;
  FDragCur := clNone;
  if FLastSnap.Cursors in [cmT, cmTV] then
  begin
    D := Abs(Fx - FCurA) * FPbScope.Width; if D < BestD then begin BestD := D; FDragCur := clA; end;
    D := Abs(Fx - FCurB) * FPbScope.Width; if D < BestD then begin BestD := D; FDragCur := clB; end;
  end;
  if FLastSnap.Cursors in [cmV, cmTV] then
  begin
    D := Abs(Fy - FCurYa) * FPbScope.Height; if D < BestD then begin BestD := D; FDragCur := clYa; end;
    D := Abs(Fy - FCurYb) * FPbScope.Height; if D < BestD then begin BestD := D; FDragCur := clYb; end;
  end;
  OnScopeMouseMove(Sender, Shift, X, Y);
end;

procedure TFrameScope.OnScopeMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  Fx, Fy: Double;
begin
  if FDragCur = clNone then Exit;
  Fx := Min(1.0, Max(0.0, X / Max(1, FPbScope.Width)));
  Fy := Min(1.0, Max(0.0, Y / Max(1, FPbScope.Height)));
  case FDragCur of
    clA: FCurA := Fx;
    clB: FCurB := Fx;
    clYa: FCurYa := Fy;
    clYb: FCurYb := Fy;
  end;
  UpdateMeasTable(FLastSnap);
  FPbScope.Invalidate;
end;

procedure TFrameScope.OnScopeMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FDragCur := clNone;
end;

procedure TFrameScope.OnFftPaint(Sender: TObject);
var W, H: Integer;
begin
  W := FPbFft.Width; H := FPbFft.Height;
  if (W <= 4) or (H <= 4) then Exit;
  if (FFftBmp.Width <> W) or (FFftBmp.Height <> H) then FFftBmp.SetSize(W, H);
  DrawFftToCanvas(FFftBmp.Canvas, W, H);
  FPbFft.Canvas.Draw(0, 0, FFftBmp);
end;

procedure TFrameScope.DrawFftToCanvas(C: TCanvas; W, H: Integer);
const
  PAD_L = 62; PAD_R = 16; PAD_T = 18; PAD_B = 24;
var
  LiveFrames: TFrameArray;
  Ref0, Ref1, FftFr: TFrame;
  Ch, PW, PH, I, Px, Py, Lines, DummyExp: Integer;
  Vd, Fs, LoY, HiY, SpanHz, StepHz, F, YVal, Mn, Mx: Double;
  Peak: TFftPeak;
  Notes: TFftNotes;
  InfoStr, NoteStr: string;
  MarkHz, MarkAmp: Double;

  function AmpToVal(A: Double): Double;
  begin
    case FLastSnap.FftScale of
      fsDBV: Result := 20.0 * Log10(A / Sqrt(2.0) + 1e-12);
      fsDBFS: Result := 20.0 * Log10(A / (4.0 * Vd) + 1e-12);
      fsLIN: Result := A;
    end;
  end;
  function ValToY(V: Double): Integer;
  begin
    Result := PAD_T + Round(Min(1.0, Max(0.0, (HiY - V) / Max(1e-12, HiY - LoY))) * PH);
  end;
begin
  C.Brush.Color := FPal.Plot; C.FillRect(0, 0, W, H);
  PW := W - PAD_L - PAD_R; PH := H - PAD_T - PAD_B;
  if (PW < 20) or (PH < 20) then Exit;

  FCtrl.GetScopeFramesCopy(LiveFrames, Ref0, Ref1, FftFr);
  if not FftFr.Valid or (Length(FftFr.Volts) < MIN_FFT_SAMPLES) then
  begin
    C.Font.Color := FPal.Muted;
    C.TextOut(PAD_L + 20, PAD_T + PH div 2 - 8, 'Waiting for spectrum data...');
    Exit;
  end;

  Ch := FftFr.Ch;
  Vd := VDiv(FLastSnap.Scope.Ch[Ch]);
  if (FCachedFftFrameSeq <> FftFr.Seq) or (FCachedFftCh <> Ch) or (FCachedFftWin <> FLastSnap.FftWin) then
  begin
    Extent(FftFr.Volts, Mn, Mx);
    FCachedSwing := Mx - Mn;
    FCachedSp := SpectrumOf(FftFr, FLastSnap.FftWin);
    FCachedFftFrameSeq := FftFr.Seq;
    FCachedFftCh := Ch;
    FCachedFftWin := FLastSnap.FftWin;
  end;
  if not FCachedSp.Valid then Exit;

  case FLastSnap.FftScale of
    fsDBV: begin HiY := 20; LoY := -80; Lines := 5; end;
    fsDBFS: begin HiY := 0; LoY := -100; Lines := 5; end;
    fsLIN: begin HiY := 4.0 * Vd; LoY := 0; Lines := 4; end;
  end;

  SpanHz := FftSpanHz(FCachedSp, FLastSnap.FftSpan);
  Peak := FindFftPeak(FCachedSp, Vd, FLastSnap.FftWin);
  Notes := ComputeFftNotes(Length(FftFr.Volts), FftFr.Screen, FftFr.Clipped, FCachedSwing, Vd,
    Peak, True, SpanHz, FLastSnap.Via <> lkUsb);

  NoteStr := '';
  if fnClipped in Notes then NoteStr := NoteStr + 'Signal clipped · ';
  if fnSmall in Notes then NoteStr := NoteStr + 'Signal small · ';
  if fnPartial in Notes then NoteStr := NoteStr + 'Partial window · ';
  if fnPartialLink in Notes then NoteStr := NoteStr + 'Wireless sample limit · ';
  if fnRect in Notes then NoteStr := NoteStr + 'Rect window (approx) · ';
  if fnBeyond in Notes then NoteStr := NoteStr + 'Peak outside view · ';
  FLblFftNotes.Caption := NoteStr;

  // Grid
  C.Font.Name := 'Consolas'; C.Font.Size := 8;
  C.Pen.Color := FPal.ChartGrid; C.Pen.Style := psDot;
  for I := 0 to Lines do
  begin
    Py := PAD_T + Round((I / Lines) * PH);
    C.MoveTo(PAD_L, Py); C.LineTo(PAD_L + PW, Py);
    YVal := HiY - (I / Lines) * (HiY - LoY);
    C.Font.Color := FPal.Muted;
    case FLastSnap.FftScale of
      fsDBV: C.TextOut(4, Py - 6, Format('%.0f dBV', [YVal], InvariantFS));
      fsDBFS: C.TextOut(4, Py - 6, Format('%.0f dBFS', [YVal], InvariantFS));
      fsLIN: C.TextOut(4, Py - 6, FmtVolt(YVal));
    end;
  end;

  for I := 0 to 5 do
  begin
    Px := PAD_L + Round((I / 5.0) * PW);
    C.MoveTo(Px, PAD_T); C.LineTo(Px, PAD_T + PH);
    F := (I / 5.0) * SpanHz;
    C.Font.Color := FPal.Muted;
    C.TextOut(Px - 16, PAD_T + PH + 4, FmtHz(F, True));
  end;
  C.Pen.Style := psSolid; C.Pen.Color := FPal.Border;
  C.Brush.Style := bsClear;
  C.Rectangle(PAD_L, PAD_T, PAD_L + PW, PAD_T + PH);
  C.Brush.Style := bsSolid;

  // Spectrum trace
  C.Pen.Color := FPal.Fft;
  for I := 1 to High(FCachedSp.Amp) do
  begin
    F := I * FCachedSp.BinHz;
    if F > SpanHz then Break;
    Px := PAD_L + Round((F / SpanHz) * PW);
    Py := ValToY(AmpToVal(FCachedSp.Amp[I]));
    if I = 1 then C.MoveTo(Px, Py) else C.LineTo(Px, Py);
  end;

  // Peak & resolution readout
  if Peak.Withheld = fwNone then
    InfoStr := Format('Peak: %s  %.1f', [FmtHz(Peak.Hz), AmpToVal(Peak.Amp)], InvariantFS)
  else
    InfoStr := 'Peak: —';
  InfoStr := InfoStr + Format('  |  Res: %s', [FmtHz(FCachedSp.ResHz, True)]);

  if FLastSnap.FftMarkers then
  begin
    if IsNan(FFftMarkAHz) then FFftMarkAHz := SpanHz * 0.2;
    if IsNan(FFftMarkBHz) then FFftMarkBHz := SpanHz * 0.45;
    if PeakNear(FCachedSp, FFftMarkAHz, FCachedSp.ResHz, MarkHz, MarkAmp) then
    begin
      Px := PAD_L + Round((MarkHz / SpanHz) * PW);
      Py := ValToY(AmpToVal(MarkAmp));
      C.Pen.Color := FPal.Accent; C.MoveTo(Px, PAD_T); C.LineTo(Px, PAD_T + PH);
      C.Brush.Color := FPal.Accent; C.Ellipse(Px - 3, Py - 3, Px + 4, Py + 4);
      InfoStr := InfoStr + Format('  |  A: %s (%.1f)', [FmtHz(MarkHz, True), AmpToVal(MarkAmp)], InvariantFS);
    end;
    if PeakNear(FCachedSp, FFftMarkBHz, FCachedSp.ResHz, MarkHz, MarkAmp) then
    begin
      Px := PAD_L + Round((MarkHz / SpanHz) * PW);
      Py := ValToY(AmpToVal(MarkAmp));
      C.Pen.Color := FPal.Accent; C.MoveTo(Px, PAD_T); C.LineTo(Px, PAD_T + PH);
      C.Brush.Color := FPal.Accent; C.Ellipse(Px - 3, Py - 3, Px + 4, Py + 4);
      InfoStr := InfoStr + Format('  B: %s (%.1f)', [FmtHz(MarkHz, True), AmpToVal(MarkAmp)], InvariantFS);
    end;
  end;
  C.Brush.Color := FPal.Plot; C.Font.Color := FPal.Fg;
  C.TextOut(PAD_L + 6, 2, InfoStr);
end;

procedure TFrameScope.OnFftMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  PW: Integer;
  SpanHz, Hz: Double;
begin
  if (not FLastSnap.FftMarkers) or (not FCachedSp.Valid) then Exit;
  PW := FPbFft.Width - 62 - 16;
  if PW <= 0 then Exit;
  SpanHz := FftSpanHz(FCachedSp, FLastSnap.FftSpan);
  Hz := Max(0.0, Min(SpanHz, ((X - 62) / PW) * SpanHz));
  if Abs(Hz - FFftMarkAHz) <= Abs(Hz - FFftMarkBHz) then FFftDragMark := 0 else FFftDragMark := 1;
  OnFftMouseMove(Sender, Shift, X, Y);
end;

procedure TFrameScope.OnFftMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  PW: Integer;
  SpanHz, Hz: Double;
begin
  if (FFftDragMark < 0) or (not FCachedSp.Valid) then Exit;
  PW := FPbFft.Width - 62 - 16;
  if PW <= 0 then Exit;
  SpanHz := FftSpanHz(FCachedSp, FLastSnap.FftSpan);
  Hz := Max(0.0, Min(SpanHz, ((X - 62) / PW) * SpanHz));
  if FFftDragMark = 0 then FFftMarkAHz := Hz else FFftMarkBHz := Hz;
  FPbFft.Invalidate;
end;

procedure TFrameScope.OnFftMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FFftDragMark := -1;
end;

// ---- Actions & Event Handlers ----

procedure TFrameScope.OnRunStopClick(Sender: TObject);
begin
  if FLastSnap.ScopeStatus.Stat = 'STOP' then FCtrl.ScopeRunAsync else FCtrl.ScopeStopAsync;
end;

procedure TFrameScope.OnSingleClick(Sender: TObject); begin FCtrl.ScopeSingleAsync; end;
procedure TFrameScope.OnForceClick(Sender: TObject); begin FCtrl.ScopeForceAsync; end;

procedure TFrameScope.OnAutoClick(Sender: TObject);
begin
  SayToast('Auto setup... (frame reads paused)', 4000);
  FCtrl.ScopeAutoAsync;
end;

procedure TFrameScope.OnYtXyClick(Sender: TObject);
begin
  FCtrl.SetXy(TButton(Sender).Tag = 1);
end;

procedure TFrameScope.OnXyStyleClick(Sender: TObject);
begin
  if TButton(Sender).Tag = 1 then FCtrl.SetXyStyle(xyLines) else FCtrl.SetXyStyle(xyDots);
end;

procedure TFrameScope.OnCursorsChange(Sender: TObject);
begin
  if not FUpdatingUi and (FCbCursors.ItemIndex >= 0) then
    FCtrl.SetCursors(TCursorMode(FCbCursors.ItemIndex));
end;

procedure TFrameScope.OnFftToggleClick(Sender: TObject);
begin
  FCtrl.SetFft(not FLastSnap.FftOn);
end;

procedure TFrameScope.OnRefsBtnClick(Sender: TObject);
var Pt: TPoint;
begin
  Pt := FBtnRefs.ClientToScreen(Point(0, FBtnRefs.Height));
  FPmRefs.PopUp(Pt.X, Pt.Y);
end;

procedure TFrameScope.OnExportBtnClick(Sender: TObject);
var Pt: TPoint;
begin
  Pt := FBtnExport.ClientToScreen(Point(0, FBtnExport.Height));
  FPmExport.PopUp(Pt.X, Pt.Y);
end;

procedure TFrameScope.OnRefFreezeClick(Sender: TObject);
var Ch: Integer;
begin
  Ch := TMenuItem(Sender).Tag;
  if not FCtrl.FreezeRef(Ch) then SayToast(Format('No CH%d trace to freeze yet', [Ch + 1]));
end;

procedure TFrameScope.OnRefLoadCsvClick(Sender: TObject);
var
  Dlg: TOpenDialog;
  SL: TStringList;
  Err: string;
begin
  Dlg := TOpenDialog.Create(Self);
  SL := TStringList.Create;
  try
    Dlg.Filter := 'CSV (*.csv)|*.csv';
    if Dlg.Execute then
    begin
      SL.LoadFromFile(Dlg.FileName);
      Err := FCtrl.LoadRefCsv(SL.Text);
      if Err <> '' then SayToast(ExtractFileName(Dlg.FileName) + ': ' + Err)
      else SayToast(ExtractFileName(Dlg.FileName) + ' loaded');
    end;
  finally
    SL.Free;
    Dlg.Free;
  end;
end;

procedure TFrameScope.OnRefClearClick(Sender: TObject);
begin
  FCtrl.ClearRef(TMenuItem(Sender).Tag);
end;

procedure TFrameScope.SaveCombinedPng;
var
  Dlg: TSaveDialog;
  Png: TPortableNetworkGraphic;
  Comb: TBitmap;
  W, H1, H2: Integer;
begin
  Dlg := TSaveDialog.Create(Self);
  try
    Dlg.Filter := 'PNG image (*.png)|*.png';
    Dlg.DefaultExt := 'png';
    Dlg.FileName := Format('openosc-scope-%d.png', [NowUnixMs]);
    if Dlg.Execute then
    begin
      W := FPbScope.Width;
      H1 := FPbScope.Height;
      if FPnlFft.Visible then H2 := FPbFft.Height else H2 := 0;
      Comb := TBitmap.Create;
      Png := TPortableNetworkGraphic.Create;
      try
        Comb.SetSize(W, H1 + H2);
        DrawScopeToCanvas(Comb.Canvas, W, H1);
        if H2 > 0 then
        begin
          FFftBmp.SetSize(W, H2);
          DrawFftToCanvas(FFftBmp.Canvas, W, H2);
          Comb.Canvas.Draw(0, H1, FFftBmp);
        end;
        Png.Assign(Comb);
        Png.SaveToFile(Dlg.FileName);
      finally
        Png.Free;
        Comb.Free;
      end;
    end;
  finally
    Dlg.Free;
  end;
end;

procedure TFrameScope.OnExportItemClick(Sender: TObject);
begin
  case TMenuItem(Sender).Tag of
    0: FCtrl.ExportScopeAsync(erkScopeCsv);
    1: SaveCombinedPng;
    2: FCtrl.ExportScopeAsync(erkScopeSr);
  end;
end;

procedure TFrameScope.OnMeasurePickClick(Sender: TObject);
var
  Dlg: TDlgMeasPicker;
begin
  Dlg := TDlgMeasPicker.CreateWithPicks(Self, FLastSnap.ScopeMeasPicks, FPal);
  try
    if Dlg.ShowModal = mrOk then
      FCtrl.SetMeasPicks(Dlg.GetPicks);
  finally
    Dlg.Free;
  end;
end;

procedure TFrameScope.OnResetStatsClick(Sender: TObject);
begin
  FCtrl.ResetMeasStatsCmd;
end;

procedure TFrameScope.OnChOnClick(Sender: TObject);
var Ch: Integer; S: TScopeCfg;
begin
  Ch := TButton(Sender).Tag;
  S := FLastSnap.Scope;
  S.Ch[Ch].On := not S.Ch[Ch].On;
  FCtrl.PatchScope(S);
end;

procedure TFrameScope.OnChCoupClick(Sender: TObject);
var TagVal, Ch: Integer; S: TScopeCfg;
begin
  TagVal := TButton(Sender).Tag;
  Ch := TagVal mod 10;
  S := FLastSnap.Scope;
  if TagVal >= 10 then S.Ch[Ch].Coup := cpAC else S.Ch[Ch].Coup := cpDC;
  FCtrl.PatchScope(S);
end;

procedure TFrameScope.OnChProbeChange(Sender: TObject);
var Ch, Idx: Integer; S: TScopeCfg;
begin
  if FUpdatingUi then Exit;
  Ch := TComboBox(Sender).Tag;
  Idx := TComboBox(Sender).ItemIndex;
  if Idx < 0 then Exit;
  S := FLastSnap.Scope;
  if FwHas(FLastSnap.Idn.Fw, 'v022') then S.Ch[Ch].Probe := PROBES_V022[Idx]
  else S.Ch[Ch].Probe := PROBES_V021[Idx];
  FCtrl.PatchScope(S);
end;

procedure TFrameScope.OnChVdivStep(Sender: TObject);
var TagVal, Ch, Dir, Idx: Integer; S: TScopeCfg;
begin
  TagVal := TButton(Sender).Tag;
  Ch := TagVal mod 10;
  if TagVal >= 10 then Dir := 1 else Dir := -1;
  S := FLastSnap.Scope;
  Idx := IndexOfInt(VDIV_MV, S.Ch[Ch].VdivMv);
  Idx := Max(0, Min(High(VDIV_MV), Idx + Dir));
  S.Ch[Ch].VdivMv := VDIV_MV[Idx];
  FCtrl.PatchScope(S);
end;

procedure TFrameScope.OnChOffsChange(Sender: TObject);
var Ch: Integer; S: TScopeCfg;
begin
  if FUpdatingUi then Exit;
  Ch := TTrackBar(Sender).Tag;
  S := FLastSnap.Scope;
  S.Ch[Ch].OffsetDiv := FTbChOffs[Ch].Position / 10.0;
  FCtrl.PatchScope(S);
end;

procedure TFrameScope.OnTbStep(Sender: TObject);
var MaxTb: Integer; S: TScopeCfg;
begin
  S := FLastSnap.Scope;
  if FLastSnap.XyOn then MaxTb := XY_TB_MAX else MaxTb := High(TIMEBASES);
  S.Tb := Max(0, Min(MaxTb, S.Tb + TButton(Sender).Tag));
  FCtrl.PatchScope(S);
end;

procedure TFrameScope.OnHoffChange(Sender: TObject);
var S: TScopeCfg;
begin
  if FUpdatingUi then Exit;
  S := FLastSnap.Scope;
  S.Hoff := (FTbHoff.Position / 10.0) * TIMEBASES[S.Tb];
  FCtrl.PatchScope(S);
end;

procedure TFrameScope.OnTrigSrcClick(Sender: TObject);
var S: TScopeCfg;
begin
  S := FLastSnap.Scope;
  S.Trig.Src := TButton(Sender).Tag;
  FCtrl.PatchScope(S);
end;

procedure TFrameScope.OnTrigTypeChange(Sender: TObject);
var S: TScopeCfg;
begin
  if FUpdatingUi or (FCbTrigType.ItemIndex < 0) then Exit;
  S := FLastSnap.Scope;
  S.Trig.TrigType := TTrigType(FCbTrigType.ItemIndex);
  FCtrl.PatchScope(S);
end;

procedure TFrameScope.OnTrigSlopeClick(Sender: TObject);
var S: TScopeCfg;
begin
  S := FLastSnap.Scope;
  if TButton(Sender).Tag = 1 then S.Trig.Slope := tsNEG else S.Trig.Slope := tsPOS;
  FCtrl.PatchScope(S);
end;

procedure TFrameScope.OnSweepChange(Sender: TObject);
var S: TScopeCfg;
begin
  if FUpdatingUi or (FCbSweep.ItemIndex < 0) then Exit;
  if FCbSweep.ItemIndex = Ord(swSING) then
    FCtrl.ScopeSingleAsync
  else
  begin
    S := FLastSnap.Scope;
    S.Sweep := TSweepMode(FCbSweep.ItemIndex);
    FCtrl.PatchScope(S);
  end;
end;

procedure TFrameScope.OnTrigLevChange(Sender: TObject);
var
  S: TScopeCfg;
  Vd, LoLim, HiLim, Val, Gap: Double;
begin
  if FUpdatingUi then Exit;
  S := FLastSnap.Scope;
  Vd := VDiv(S.Ch[S.Trig.Src - 1]);
  LoLim := (-4.0 - S.Ch[S.Trig.Src - 1].OffsetDiv) * Vd;
  HiLim := (4.0 - S.Ch[S.Trig.Src - 1].OffsetDiv) * Vd;
  Val := LoLim + ((TTrackBar(Sender).Position + 100) / 200.0) * (HiLim - LoLim);
  Gap := Vd / 25.0;
  if IsBandTrig(S.Trig.TrigType) then
  begin
    if TTrackBar(Sender).Tag = 0 then S.Trig.LvHigh := Max(Val, S.Trig.LvLow + Gap)
    else S.Trig.LvLow := Min(Val, S.Trig.LvHigh - Gap);
  end
  else
    S.Trig.Level := Val;
  FCtrl.PatchScope(S);
end;

procedure TFrameScope.OnTrigWhenChange(Sender: TObject);
var S: TScopeCfg;
begin
  if FUpdatingUi or (FCbTrigWhen.ItemIndex < 0) then Exit;
  S := FLastSnap.Scope;
  S.Trig.WhenCond := TTrigWhen(FCbTrigWhen.ItemIndex);
  FCtrl.PatchScope(S);
end;

procedure TFrameScope.OnTrigTimeDone(Sender: TObject);
var
  Ed: TEdit;
  V: Double;
  S: TScopeCfg;
begin
  if FUpdatingUi then Exit;
  Ed := Sender as TEdit;
  if (not ParseSI(Ed.Text, 's', V)) or (V < 1e-9) or (V > 1.0) then
  begin
    SayToast('Time must be from 1 ns to 1 s (e.g. 50us, 1.2 ms)');
    Exit;
  end;
  S := FLastSnap.Scope;
  if Ed.Tag = 0 then S.Trig.TLow := V else S.Trig.TUpp := V;
  FCtrl.PatchScope(S);
end;

procedure TFrameScope.OnTrigPosChange(Sender: TObject);
var S: TScopeCfg;
begin
  if FUpdatingUi then Exit;
  S := FLastSnap.Scope;
  S.Trig.Pos := FTbTrigPos.Position / 2.0;
  FCtrl.PatchScope(S);
end;

procedure TFrameScope.OnNrejClick(Sender: TObject);
var S: TScopeCfg;
begin
  if FUpdatingUi then Exit;
  S := FLastSnap.Scope;
  S.Trig.Nrej := FChkNrej.Checked;
  FCtrl.PatchScope(S);
end;

procedure TFrameScope.OnTrig50Click(Sender: TObject);
var
  LiveFrames: TFrameArray;
  R0, R1, FftF: TFrame;
  I: Integer;
  Mn, Mx: Double;
  S: TScopeCfg;
begin
  FCtrl.GetScopeFramesCopy(LiveFrames, R0, R1, FftF);
  for I := 0 to High(LiveFrames) do
    if LiveFrames[I].Ch = FLastSnap.Scope.Trig.Src - 1 then
    begin
      if Length(LiveFrames[I].Lo) > 0 then Extent(LiveFrames[I].Lo, Mn, Mx)
      else Extent(LiveFrames[I].Volts, Mn, Mx);
      if Length(LiveFrames[I].Hi) > 0 then Extent(LiveFrames[I].Hi, Mn, Mx);
      S := FLastSnap.Scope;
      S.Hoff := 0.0;
      S.Trig.Pos := 50.0;
      S.Trig.Level := (Mn + Mx) * 0.5;
      FCtrl.PatchScope(S);
      Exit;
    end;
  SayToast('No frame from the trigger channel yet');
end;

procedure TFrameScope.OnTrigCenterClick(Sender: TObject);
var S: TScopeCfg;
begin
  S := FLastSnap.Scope;
  S.Hoff := 0.0;
  S.Trig.Pos := 50.0;
  FCtrl.PatchScope(S);
end;

procedure TFrameScope.OnMdepChange(Sender: TObject);
var S: TScopeCfg;
begin
  if FUpdatingUi or (FCbMdep.ItemIndex < 0) then Exit;
  S := FLastSnap.Scope;
  S.MDepth := MEM_DEPTHS[FCbMdep.ItemIndex];
  FCtrl.PatchScope(S);
end;

procedure TFrameScope.OnRollClick(Sender: TObject);
var S: TScopeCfg;
begin
  if FUpdatingUi then Exit;
  S := FLastSnap.Scope;
  S.Roll := FChkRoll.Checked;
  FCtrl.PatchScope(S);
end;

procedure TFrameScope.OnInterleaveChange(Sender: TObject);
var S: TScopeCfg;
begin
  if FUpdatingUi or (FCbInterleave.ItemIndex < 0) then Exit;
  S := FLastSnap.Scope;
  S.Interleave := TInterleaveMode(FCbInterleave.ItemIndex);
  FCtrl.PatchScope(S);
end;

procedure TFrameScope.OnFftOptChange(Sender: TObject);
begin
  if FUpdatingUi then Exit;
  FCtrl.SetFftOpts(
    TFftWindow(Max(0, FCbFftWin.ItemIndex)),
    TFftScale(Max(0, FCbFftScale.ItemIndex)),
    Max(0, FCbFftSrc.ItemIndex),
    TFftSpan(Max(0, FCbFftSpan.ItemIndex)),
    FLastSnap.FftMarkers
  );
end;

procedure TFrameScope.OnFftMarkersClick(Sender: TObject);
begin
  FCtrl.SetFftOpts(FLastSnap.FftWin, FLastSnap.FftScale, FLastSnap.FftSrc, FLastSnap.FftSpan, not FLastSnap.FftMarkers);
end;

function TFrameScope.HandleKeyDown(Key: Word; Shift: TShiftState): Boolean;
var
  S: TScopeCfg;
  Idx, MaxTb: Integer;
begin
  Result := False;
  if (Shift <> []) or (FLastSnap.LinkState <> lsConnected) or (FLastSnap.Lease <> '') then Exit;
  S := FLastSnap.Scope;
  case Key of
    VK_SPACE:
      begin
        OnRunStopClick(nil);
        Exit(True);
      end;
    Ord('S'):
      begin
        FCtrl.ScopeSingleAsync;
        Exit(True);
      end;
    VK_LEFT:
      begin
        S.Tb := Max(0, S.Tb - 1);
        FCtrl.PatchScope(S);
        Exit(True);
      end;
    VK_RIGHT:
      begin
        if FLastSnap.XyOn then MaxTb := XY_TB_MAX else MaxTb := High(TIMEBASES);
        S.Tb := Min(MaxTb, S.Tb + 1);
        FCtrl.PatchScope(S);
        Exit(True);
      end;
    VK_UP:
      begin
        if not S.Ch[FKeyChSel].On then SayToast(Format('CH%d is off', [FKeyChSel + 1]))
        else
        begin
          Idx := IndexOfInt(VDIV_MV, S.Ch[FKeyChSel].VdivMv);
          S.Ch[FKeyChSel].VdivMv := VDIV_MV[Min(High(VDIV_MV), Idx + 1)];
          FCtrl.PatchScope(S);
        end;
        Exit(True);
      end;
    VK_DOWN:
      begin
        if not S.Ch[FKeyChSel].On then SayToast(Format('CH%d is off', [FKeyChSel + 1]))
        else
        begin
          Idx := IndexOfInt(VDIV_MV, S.Ch[FKeyChSel].VdivMv);
          S.Ch[FKeyChSel].VdivMv := VDIV_MV[Max(0, Idx - 1)];
          FCtrl.PatchScope(S);
        end;
        Exit(True);
      end;
    Ord('1'):
      begin
        FKeyChSel := 0;
        SayToast('CH1: ↑/↓ step its Volts/div');
        Exit(True);
      end;
    Ord('2'):
      begin
        FKeyChSel := 1;
        SayToast('CH2: ↑/↓ step its Volts/div');
        Exit(True);
      end;
  end;
end;

end.
