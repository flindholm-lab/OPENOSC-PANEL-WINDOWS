unit uFrameBode;

{$mode objfpc}{$H+}{$MINFPCONSTPREC 64}

interface

uses
  SysUtils, Classes, Controls, Forms, StdCtrls, ExtCtrls, ComCtrls, Dialogs, Graphics, Math,
  uTypes, uFormat, uDsp, uThemes, uDeviceController;

type
  TFrameBode = class(TPanel)
  private
    FCtrl: TDeviceController;
    FPal: TThemePalette;
    FLastSnap: TUiSnapshot;
    FUpdatingUi: Boolean;

    FSideScroll: TScrollBox;
    FMainPanel: TPanel;

    // Chart card
    FPnlChart: TPanel;
    FBtnCursors: TButton;
    FLblHover: TLabel;
    FPbBode: TPaintBox;
    FBodeBmp: TBitmap;
    FLblCurReadout: TLabel;
    FPbProgress: TProgressBar;
    FLblSlow: TLabel;

    // Results card
    FPnlResults: TPanel;
    FLblRes: array[0..7] of TLabel;

    // Sidebar: Sweep
    FPnlSweep: TPanel;
    FBtnPreset, FBtnCustom: TButton;
    FCbStart, FCbStop, FCbPpd: TComboBox;
    FEdStart, FEdStop: TEdit;
    FLblPpd: TLabel;
    FLblRangeErr: TLabel;
    FLblEta: TLabel;
    FBtnRunStop: TButton;
    FBtnExportCsv: TButton;

    // Sidebar: Limits & Wiring
    FPnlLimits: TPanel;
    FLblLimitTop: TLabel;
    FPnlWiring: TPanel;
    FPbWiring: TPaintBox;

    // Cursors A/B (point indices)
    FCurA, FCurB: Integer;
    FDragCur: Integer; // -1 none, 0=A, 1=B
    FHoverX: Integer;
    FHoverIn: Boolean;

    procedure BuildUi;
    procedure OnModePresetClick(Sender: TObject);
    procedure OnComboChange(Sender: TObject);
    procedure OnEndEditDone(Sender: TObject);
    procedure OnRunStopClick(Sender: TObject);
    procedure OnExportCsvClick(Sender: TObject);
    procedure OnCursorsToggleClick(Sender: TObject);
    procedure OnBodePaint(Sender: TObject);
    procedure OnBodeMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure OnBodeMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure OnBodeMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure OnBodeMouseLeave(Sender: TObject);
    procedure OnWiringPaint(Sender: TObject);
    procedure UpdateCursorReadout(const Pts: TBodePtArray);
    function NearestPointIndex(const Pts: TBodePtArray; X, W: Integer): Integer;
  public
    constructor CreateFrame(AOwner: TComponent; ACtrl: TDeviceController; const Pal: TThemePalette);
    destructor Destroy; override;
    procedure ApplyTheme(const Pal: TThemePalette);
    procedure UpdateFromSnapshot(const S: TUiSnapshot);
  end;

implementation

const
  PAD_L = 58; PAD_R = 54; PAD_T = 18; PAD_B = 28;

function EtaText(Sec: Double): string;
var
  S: Integer;
begin
  S := Round(Sec);
  if S < 60 then Result := IntToStr(S) + ' s'
  else if S < 3600 then Result := Format('%d m %d s', [S div 60, S mod 60])
  else Result := Format('%d h %d m', [S div 3600, (S mod 3600) div 60]);
end;

function StopChoices(MaxHz: Double): TDoubleArray;
const
  BASE: array[0..5] of Double = (1000, 10000, 100000, 1000000, 5000000, 10000000);
var
  I, N: Integer;
begin
  Result := nil;
  for I := 0 to High(BASE) do
    if BASE[I] <= MaxHz * 0.99 then
    begin
      N := Length(Result);
      SetLength(Result, N + 1);
      Result[N] := BASE[I];
    end;
  N := Length(Result);
  SetLength(Result, N + 1);
  Result[N] := MaxHz;
end;

{ TFrameBode }

constructor TFrameBode.CreateFrame(AOwner: TComponent; ACtrl: TDeviceController; const Pal: TThemePalette);
begin
  inherited Create(AOwner);
  BevelOuter := bvNone;
  Caption := '';
  FCtrl := ACtrl;
  FPal := Pal;
  FBodeBmp := TBitmap.Create;
  FDragCur := -1;
  BuildUi;
  ApplyTheme(Pal);
end;

destructor TFrameBode.Destroy;
begin
  FBodeBmp.Free;
  inherited Destroy;
end;

procedure TFrameBode.BuildUi;
var
  ChartHdr: TPanel;
  I, Col, Row: Integer;
begin
  FSideScroll := TScrollBox.Create(Self);
  FSideScroll.Parent := Self;
  FSideScroll.Align := alRight;
  FSideScroll.Width := 320;
  FSideScroll.BorderStyle := bsNone;
  FSideScroll.ChildSizing.LeftRightSpacing := 6;

  FMainPanel := TPanel.Create(Self);
  FMainPanel.Parent := Self;
  FMainPanel.Align := alClient;
  FMainPanel.BevelOuter := bvNone;
  FMainPanel.BorderSpacing.Right := 8;

  // Results at bottom
  FPnlResults := TPanel.Create(Self);
  FPnlResults.Parent := FMainPanel;
  FPnlResults.Align := alBottom;
  FPnlResults.Height := 104;
  FPnlResults.BorderSpacing.Top := 8;
  FPnlResults.BevelOuter := bvLowered;

  for I := 0 to 7 do
  begin
    Col := I mod 4;
    Row := I div 4;
    FLblRes[I] := TLabel.Create(Self);
    FLblRes[I].Parent := FPnlResults;
    FLblRes[I].Left := 14 + Col * 185;
    FLblRes[I].Top := 12 + Row * 44;
    FLblRes[I].Width := 178;
    FLblRes[I].Font.Name := 'Consolas';
    FLblRes[I].Font.Size := 9;
    FLblRes[I].Caption := '—';
  end;

  // Chart panel
  FPnlChart := TPanel.Create(Self);
  FPnlChart.Parent := FMainPanel;
  FPnlChart.Align := alClient;
  FPnlChart.BevelOuter := bvLowered;

  ChartHdr := TPanel.Create(Self);
  ChartHdr.Parent := FPnlChart;
  ChartHdr.Align := alTop;
  ChartHdr.Height := 34;
  ChartHdr.BevelOuter := bvNone;

  with TLabel.Create(Self) do
  begin
    Parent := ChartHdr; Left := 12; Top := 9; Caption := 'Frequency response'; Font.Style := [fsBold]; Tag := 999;
  end;
  FLblHover := TLabel.Create(Self);
  FLblHover.Parent := ChartHdr;
  FLblHover.Left := 180; FLblHover.Top := 9;
  FLblHover.Font.Name := 'Consolas'; FLblHover.Font.Size := 9;

  FBtnCursors := TButton.Create(Self);
  FBtnCursors.Parent := ChartHdr;
  FBtnCursors.Caption := 'Cursors A B';
  FBtnCursors.Left := 580; FBtnCursors.Top := 5; FBtnCursors.Width := 96; FBtnCursors.Height := 24;
  FBtnCursors.Anchors := [akRight, akTop];
  FBtnCursors.OnClick := @OnCursorsToggleClick;

  FLblSlow := TLabel.Create(Self);
  FLblSlow.Parent := FPnlChart;
  FLblSlow.Align := alBottom;
  FLblSlow.Height := 20;
  FLblSlow.Font.Name := 'Consolas'; FLblSlow.Font.Size := 8;
  FLblSlow.Visible := False;

  FPbProgress := TProgressBar.Create(Self);
  FPbProgress.Parent := FPnlChart;
  FPbProgress.Align := alBottom;
  FPbProgress.Height := 8;
  FPbProgress.Min := 0; FPbProgress.Max := 1000;
  FPbProgress.Visible := False;

  FLblCurReadout := TLabel.Create(Self);
  FLblCurReadout.Parent := FPnlChart;
  FLblCurReadout.Align := alBottom;
  FLblCurReadout.Height := 24;
  FLblCurReadout.Font.Name := 'Consolas'; FLblCurReadout.Font.Size := 9;
  FLblCurReadout.Visible := False;

  FPbBode := TPaintBox.Create(Self);
  FPbBode.Parent := FPnlChart;
  FPbBode.Align := alClient;
  FPbBode.OnPaint := @OnBodePaint;
  FPbBode.OnMouseDown := @OnBodeMouseDown;
  FPbBode.OnMouseMove := @OnBodeMouseMove;
  FPbBode.OnMouseUp := @OnBodeMouseUp;
  FPbBode.OnMouseLeave := @OnBodeMouseLeave;

  // ---- Sidebar ----
  FPnlSweep := TPanel.Create(Self);
  FPnlSweep.Parent := FSideScroll;
  FPnlSweep.Align := alTop; FPnlSweep.Top := 0; FPnlSweep.Height := 284;
  FPnlSweep.BorderSpacing.Bottom := 8; FPnlSweep.BevelOuter := bvLowered;

  with TLabel.Create(Self) do
  begin
    Parent := FPnlSweep; Left := 10; Top := 6; Caption := 'Sweep'; Font.Style := [fsBold]; Tag := 999;
  end;

  with TLabel.Create(Self) do begin Parent := FPnlSweep; Left := 12; Top := 34; Caption := 'Range:'; end;
  FBtnPreset := TButton.Create(Self);
  FBtnPreset.Parent := FPnlSweep; FBtnPreset.Caption := 'Presets'; FBtnPreset.Tag := 0;
  FBtnPreset.Left := 130; FBtnPreset.Top := 30; FBtnPreset.Width := 78; FBtnPreset.Height := 24;
  FBtnPreset.OnClick := @OnModePresetClick;

  FBtnCustom := TButton.Create(Self);
  FBtnCustom.Parent := FPnlSweep; FBtnCustom.Caption := 'Custom'; FBtnCustom.Tag := 1;
  FBtnCustom.Left := 214; FBtnCustom.Top := 30; FBtnCustom.Width := 78; FBtnCustom.Height := 24;
  FBtnCustom.OnClick := @OnModePresetClick;

  with TLabel.Create(Self) do begin Parent := FPnlSweep; Left := 12; Top := 66; Caption := 'Start:'; end;
  FCbStart := TComboBox.Create(Self);
  FCbStart.Parent := FPnlSweep; FCbStart.Style := csDropDownList;
  FCbStart.Left := 130; FCbStart.Top := 62; FCbStart.Width := 162;
  for I := 0 to High(BODE_STARTS) do FCbStart.Items.Add(FmtHz(BODE_STARTS[I], True));
  FCbStart.OnChange := @OnComboChange;

  FEdStart := TEdit.Create(Self);
  FEdStart.Parent := FPnlSweep; FEdStart.Left := 130; FEdStart.Top := 62; FEdStart.Width := 162;
  FEdStart.Visible := False; FEdStart.Tag := 0;
  FEdStart.OnEditingDone := @OnEndEditDone;

  with TLabel.Create(Self) do begin Parent := FPnlSweep; Left := 12; Top := 98; Caption := 'Stop:'; end;
  FCbStop := TComboBox.Create(Self);
  FCbStop.Parent := FPnlSweep; FCbStop.Style := csDropDownList;
  FCbStop.Left := 130; FCbStop.Top := 94; FCbStop.Width := 162;
  FCbStop.OnChange := @OnComboChange;

  FEdStop := TEdit.Create(Self);
  FEdStop.Parent := FPnlSweep; FEdStop.Left := 130; FEdStop.Top := 94; FEdStop.Width := 162;
  FEdStop.Visible := False; FEdStop.Tag := 1;
  FEdStop.OnEditingDone := @OnEndEditDone;

  FLblRangeErr := TLabel.Create(Self);
  FLblRangeErr.Parent := FPnlSweep;
  FLblRangeErr.Left := 12; FLblRangeErr.Top := 122; FLblRangeErr.Width := 280;
  FLblRangeErr.Font.Size := 8;
  FLblRangeErr.Caption := '';

  FLblPpd := TLabel.Create(Self);
  FLblPpd.Parent := FPnlSweep; FLblPpd.Left := 12; FLblPpd.Top := 146; FLblPpd.Caption := 'Points / decade:';
  FCbPpd := TComboBox.Create(Self);
  FCbPpd.Parent := FPnlSweep; FCbPpd.Style := csDropDownList;
  FCbPpd.Left := 130; FCbPpd.Top := 142; FCbPpd.Width := 162;
  FCbPpd.OnChange := @OnComboChange;

  FLblEta := TLabel.Create(Self);
  FLblEta.Parent := FPnlSweep; FLblEta.Left := 12; FLblEta.Top := 176;
  FLblEta.Font.Name := 'Consolas';
  FLblEta.Caption := 'Est. time: ~—';

  FBtnRunStop := TButton.Create(Self);
  FBtnRunStop.Parent := FPnlSweep;
  FBtnRunStop.Caption := 'Run sweep';
  FBtnRunStop.Left := 12; FBtnRunStop.Top := 204; FBtnRunStop.Width := 280; FBtnRunStop.Height := 32;
  FBtnRunStop.Font.Style := [fsBold];
  FBtnRunStop.OnClick := @OnRunStopClick;

  FBtnExportCsv := TButton.Create(Self);
  FBtnExportCsv.Parent := FPnlSweep;
  FBtnExportCsv.Caption := 'Export CSV';
  FBtnExportCsv.Left := 12; FBtnExportCsv.Top := 244; FBtnExportCsv.Width := 280; FBtnExportCsv.Height := 26;
  FBtnExportCsv.OnClick := @OnExportCsvClick;

  // Limits
  FPnlLimits := TPanel.Create(Self);
  FPnlLimits.Parent := FSideScroll;
  FPnlLimits.Align := alTop; FPnlLimits.Top := 320; FPnlLimits.Height := 72;
  FPnlLimits.BorderSpacing.Bottom := 8; FPnlLimits.BevelOuter := bvLowered;
  with TLabel.Create(Self) do
  begin
    Parent := FPnlLimits; Left := 10; Top := 6; Caption := 'Limits'; Font.Style := [fsBold]; Tag := 999;
  end;
  FLblLimitTop := TLabel.Create(Self);
  FLblLimitTop.Parent := FPnlLimits; FLblLimitTop.Left := 12; FLblLimitTop.Top := 28; FLblLimitTop.Width := 280;
  FLblLimitTop.WordWrap := True; FLblLimitTop.Font.Size := 8;

  // Wiring
  FPnlWiring := TPanel.Create(Self);
  FPnlWiring.Parent := FSideScroll;
  FPnlWiring.Align := alTop; FPnlWiring.Top := 420; FPnlWiring.Height := 160;
  FPnlWiring.BevelOuter := bvLowered;
  with TLabel.Create(Self) do
  begin
    Parent := FPnlWiring; Left := 10; Top := 6; Caption := 'Wiring'; Font.Style := [fsBold]; Tag := 999;
  end;
  FPbWiring := TPaintBox.Create(Self);
  FPbWiring.Parent := FPnlWiring;
  FPbWiring.Left := 10; FPbWiring.Top := 28; FPbWiring.Width := 280; FPbWiring.Height := 122;
  FPbWiring.OnPaint := @OnWiringPaint;
end;

procedure TFrameBode.ApplyTheme(const Pal: TThemePalette);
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
  PaintP(FPnlChart);
  PaintP(FPnlResults);
  PaintP(FPnlSweep);
  PaintP(FPnlLimits);
  PaintP(FPnlWiring);
  FLblRangeErr.Font.Color := Pal.Danger;
  FLblSlow.Font.Color := Pal.Muted;
  FPbBode.Invalidate;
  FPbWiring.Invalidate;
end;

procedure TFrameBode.UpdateFromSnapshot(const S: TUiSnapshot);
var
  SineMax: Double;
  Plan: TDoubleArray;
  Stops: TDoubleArray;
  I: Integer;
  Res: TBodeResults;
  RangeErr, Under: string;
  Notch: Boolean;
begin
  FLastSnap := S;
  FUpdatingUi := True;
  try
    SineMax := BodeMaxHz(S.Model, S.Gen.Amp, S.Idn.Fw);
    BodeSweepPlan(S.Bode.StartHz, S.Bode.StopHz, S.Bode.Custom, S.Bode.Ppd, S.Bode.Count, SineMax, Plan);
    RangeErr := BodeRangeError(S.Bode.StartHz, Min(S.Bode.StopHz, SineMax));

    if S.Bode.Custom then begin FBtnCustom.Font.Style := [fsBold]; FBtnPreset.Font.Style := []; end
    else begin FBtnCustom.Font.Style := []; FBtnPreset.Font.Style := [fsBold]; end;

    FCbStart.Visible := not S.Bode.Custom;
    FEdStart.Visible := S.Bode.Custom;
    FCbStop.Visible := not S.Bode.Custom;
    FEdStop.Visible := S.Bode.Custom;

    FCbStart.Enabled := not S.Bode.Running;
    FCbStop.Enabled := not S.Bode.Running;
    FCbPpd.Enabled := not S.Bode.Running;
    FEdStart.Enabled := not S.Bode.Running;
    FEdStop.Enabled := not S.Bode.Running;
    FBtnPreset.Enabled := not S.Bode.Running;
    FBtnCustom.Enabled := not S.Bode.Running;

    if S.Bode.Custom then
    begin
      if not FEdStart.Focused then FEdStart.Text := FmtHz(S.Bode.StartHz);
      if not FEdStop.Focused then FEdStop.Text := FmtHz(S.Bode.StopHz);
      FLblPpd.Caption := 'Points:';
      if FCbPpd.Items.Count <> Length(BODE_COUNTS) then
      begin
        FCbPpd.Items.Clear;
        for I := 0 to High(BODE_COUNTS) do FCbPpd.Items.Add(IntToStr(BODE_COUNTS[I]));
      end;
      for I := 0 to High(BODE_COUNTS) do
        if BODE_COUNTS[I] = S.Bode.Count then FCbPpd.ItemIndex := I;
    end
    else
    begin
      for I := 0 to High(BODE_STARTS) do
        if Abs(BODE_STARTS[I] - S.Bode.StartHz) < 0.1 then FCbStart.ItemIndex := I;
      Stops := StopChoices(SineMax);
      if FCbStop.Items.Count <> Length(Stops) then
      begin
        FCbStop.Items.Clear;
        for I := 0 to High(Stops) do FCbStop.Items.Add(FmtHz(Stops[I], True));
      end;
      for I := 0 to High(Stops) do
        if Abs(Stops[I] - S.Bode.StopHz) <= Stops[I] * 0.01 then FCbStop.ItemIndex := I;

      FLblPpd.Caption := 'Points / decade:';
      if FCbPpd.Items.Count <> Length(BODE_PPD) then
      begin
        FCbPpd.Items.Clear;
        for I := 0 to High(BODE_PPD) do FCbPpd.Items.Add(IntToStr(BODE_PPD[I]));
      end;
      for I := 0 to High(BODE_PPD) do
        if BODE_PPD[I] = S.Bode.Ppd then FCbPpd.ItemIndex := I;
    end;

    FLblRangeErr.Caption := RangeErr;
    FLblEta.Caption := 'Est. time: ~' + EtaText(BodeEta(Plan, S.Model, S.Via));

    if not S.Bode.Running then
    begin
      FBtnRunStop.Caption := 'Run sweep';
      FBtnRunStop.Enabled := RangeErr = '';
    end
    else
    begin
      if S.Bode.Stopping then FBtnRunStop.Caption := 'Stopping...' else FBtnRunStop.Caption := 'Stop sweep';
      FBtnRunStop.Enabled := not S.Bode.Stopping;
    end;
    FBtnExportCsv.Enabled := (Length(S.Bode.Points) > 0) and (not S.Bode.Running);

    FPbProgress.Visible := S.Bode.Running;
    if S.Bode.Running then FPbProgress.Position := Round(S.Bode.Progress * 1000.0);

    FLblSlow.Visible := S.Bode.Running and S.Bode.HasAt and BodeSlow(S.Bode.AtHz);
    if FLblSlow.Visible then
      FLblSlow.Caption := Format('Measuring %s · slow signal (~%s)', [FmtHz(S.Bode.AtHz, True), EtaText(BodeEta([S.Bode.AtHz], S.Model, S.Via))]);

    FLblLimitTop.Caption := Format('Max sine frequency: %s. Each point sweeps the generator and auto-ranges CH1/CH2.', [FmtHz(SineMax, True)]);

    if S.BodeCursors then FBtnCursors.Font.Style := [fsBold] else FBtnCursors.Font.Style := [];
    FLblCurReadout.Visible := S.BodeCursors;
    if S.BodeCursors then UpdateCursorReadout(S.Bode.Points);

    // Results summary
    Res := BodeResultsOf(S.Bode.Points);
    Notch := Res.HasCentre and Res.Notch;
    if Notch then Under := 'notch -3 dB'
    else if Res.RefPassband then Under := '-3 dB vs passband'
    else Under := '-3 dB vs peak';

    if Res.HasCentre then
    begin
      if Notch then FLblRes[0].Caption := Format('Notch (f0):' + #10 + '%.2f dB @ %s', [Res.CentreDb, FmtHz(Res.CentreF, True)], InvariantFS)
      else FLblRes[0].Caption := Format('Peak (f0):' + #10 + '%.2f dB @ %s', [Res.CentreDb, FmtHz(Res.CentreF, True)], InvariantFS);
    end
    else
      FLblRes[0].Caption := 'Peak (f0):'#10'—';

    if Res.HasF1 then FLblRes[1].Caption := Format('f1 (%s):'#10'%s', [Under, FmtHz(Res.F1, True)])
    else FLblRes[1].Caption := Format('f1 (%s):'#10'—', [Under]);

    if Res.HasF2 then FLblRes[2].Caption := Format('f2 (%s):'#10'%s', [Under, FmtHz(Res.F2, True)])
    else FLblRes[2].Caption := Format('f2 (%s):'#10'—', [Under]);

    if Res.HasBw then FLblRes[3].Caption := 'Bandwidth:'#10 + FmtHz(Res.Bw, True)
    else FLblRes[3].Caption := 'Bandwidth:'#10'—';

    if Res.Gm.Valid then FLblRes[4].Caption := Format('Gain margin:'#10'%.1f dB @ %s', [Res.Gm.V, FmtHz(Res.Gm.F, True)], InvariantFS)
    else FLblRes[4].Caption := 'Gain margin:'#10'—';

    if Res.Pm.Valid then FLblRes[5].Caption := Format('Phase margin:'#10'%.1f° @ %s', [Res.Pm.V, FmtHz(Res.Pm.F, True)], InvariantFS)
    else FLblRes[5].Caption := 'Phase margin:'#10'—';

    if Res.HasSlope then FLblRes[6].Caption := Format('Roll-off:'#10'%.1f dB/dec', [Res.Slope], InvariantFS)
    else FLblRes[6].Caption := 'Roll-off:'#10'—';

    FLblRes[7].Caption := Format('Points:'#10'%d / %d', [Length(S.Bode.Points), Length(Plan)]);
  finally
    FUpdatingUi := False;
  end;
  FPbBode.Invalidate;
end;

procedure TFrameBode.UpdateCursorReadout(const Pts: TBodePtArray);
var
  Ia, Ib: Integer;
  PhRaw: array of Double;
  PhUnw: TDoubleArray;
  I: Integer;
  Ratio: Double;
begin
  if Length(Pts) = 0 then
  begin
    FLblCurReadout.Caption := 'A: —   B: —   Δ: —';
    Exit;
  end;
  SetLength(PhRaw, Length(Pts));
  for I := 0 to High(Pts) do PhRaw[I] := Pts[I].Ph;
  PhUnw := UnwrapPhase(PhRaw);
  Ia := Min(High(Pts), Max(0, FCurA));
  Ib := Min(High(Pts), Max(0, FCurB));
  Ratio := Pts[Ib].F / Max(1e-12, Pts[Ia].F);
  FLblCurReadout.Caption := Format('A: %s  %.2f dB  %.1f°   |   B: %s  %.2f dB  %.1f°   |   Δ: %s (%.2fx)  %+.2f dB  %+.1f°', [
    FmtHz(Pts[Ia].F, True), Pts[Ia].Db, PhUnw[Ia],
    FmtHz(Pts[Ib].F, True), Pts[Ib].Db, PhUnw[Ib],
    FmtHz(Pts[Ib].F - Pts[Ia].F, True), Ratio, Pts[Ib].Db - Pts[Ia].Db, PhUnw[Ib] - PhUnw[Ia]
  ], InvariantFS);
end;

procedure TFrameBode.OnBodePaint(Sender: TObject);
var
  W, H, PW, PH, I, Px, Py, PrevX, PrevY: Integer;
  C: TCanvas;
  Pts: TBodePtArray;
  PhRaw: array of Double;
  PhUnw: TDoubleArray;
  FMin, FMax, LogMin, LogMax, DbLo, DbHi, PhLo, PhHi, V: Double;
  Res: TBodeResults;
  Dec: Integer;

  function FreqToX(F: Double): Integer;
  begin
    Result := PAD_L + Round(((Log10(F) - LogMin) / Max(1e-9, LogMax - LogMin)) * PW);
  end;
  function DbToY(D: Double): Integer;
  begin
    Result := PAD_T + PH - Round(((D - DbLo) / Max(1e-9, DbHi - DbLo)) * PH);
  end;
  function PhToY(P: Double): Integer;
  begin
    Result := PAD_T + PH - Round(((P - PhLo) / Max(1e-9, PhHi - PhLo)) * PH);
  end;

  procedure DrawVertMark(F: Double; const Lbl: string; Col: TColor; Dashed: Boolean; TopOff: Integer);
  var X: Integer;
  begin
    X := FreqToX(F);
    if (X < PAD_L) or (X > PAD_L + PW) then Exit;
    C.Pen.Color := Col;
    if Dashed then C.Pen.Style := psDot else C.Pen.Style := psSolid;
    C.MoveTo(X, PAD_T); C.LineTo(X, PAD_T + PH);
    C.Pen.Style := psSolid;
    C.Brush.Color := FPal.Plot;
    C.Font.Color := Col;
    C.TextOut(X + 3, PAD_T + TopOff, Lbl);
  end;

begin
  W := FPbBode.Width; H := FPbBode.Height;
  if (W <= 10) or (H <= 10) then Exit;
  if (FBodeBmp.Width <> W) or (FBodeBmp.Height <> H) then FBodeBmp.SetSize(W, H);
  C := FBodeBmp.Canvas;
  C.Brush.Color := FPal.Plot;
  C.FillRect(0, 0, W, H);
  PW := W - PAD_L - PAD_R;
  PH := H - PAD_T - PAD_B;
  if (PW < 20) or (PH < 20) then begin FPbBode.Canvas.Draw(0, 0, FBodeBmp); Exit; end;

  Pts := FLastSnap.Bode.Points;
  if Length(Pts) = 0 then
  begin
    C.Font.Color := FPal.Muted;
    C.TextOut(PAD_L + PW div 2 - 80, PAD_T + PH div 2 - 8, 'Run a sweep to plot gain and phase');
    FPbBode.Canvas.Draw(0, 0, FBodeBmp);
    Exit;
  end;

  FMin := Pts[0].F; FMax := Pts[High(Pts)].F;
  if FMax <= FMin then FMax := FMin * 10.0;
  LogMin := Log10(FMin); LogMax := Log10(FMax);

  DbLo := Infinity; DbHi := -Infinity;
  SetLength(PhRaw, Length(Pts));
  for I := 0 to High(Pts) do
  begin
    if Pts[I].Db < DbLo then DbLo := Pts[I].Db;
    if Pts[I].Db > DbHi then DbHi := Pts[I].Db;
    PhRaw[I] := Pts[I].Ph;
  end;
  PhUnw := UnwrapPhase(PhRaw);
  PhLo := Infinity; PhHi := -Infinity;
  for I := 0 to High(PhUnw) do
  begin
    if PhUnw[I] < PhLo then PhLo := PhUnw[I];
    if PhUnw[I] > PhHi then PhHi := PhUnw[I];
  end;
  SpanAtLeast(DbLo, DbHi, 6.0, DbLo, DbHi);
  SpanAtLeast(PhLo, PhHi, 90.0, PhLo, PhHi);

  // Grid & axes
  C.Font.Name := 'Consolas'; C.Font.Size := 8;
  C.Pen.Color := FPal.ChartGrid; C.Pen.Style := psDot;
  for I := 0 to 4 do
  begin
    Py := PAD_T + Round((I / 4.0) * PH);
    C.MoveTo(PAD_L, Py); C.LineTo(PAD_L + PW, Py);
    V := DbHi - (I / 4.0) * (DbHi - DbLo);
    C.Font.Color := FPal.Ch[0];
    C.TextOut(4, Py - 6, Format('%.1f dB', [V], InvariantFS));
    V := PhHi - (I / 4.0) * (PhHi - PhLo);
    C.Font.Color := FPal.Ch[1];
    C.TextOut(PAD_L + PW + 4, Py - 6, Format('%.0f°', [V], InvariantFS));
  end;

  for Dec := Floor(LogMin) to Ceil(LogMax) do
  begin
    V := Power(10.0, Dec);
    if (V >= FMin * 0.99) and (V <= FMax * 1.01) then
    begin
      Px := FreqToX(V);
      C.Pen.Color := FPal.ChartGrid; C.Pen.Style := psDot;
      C.MoveTo(Px, PAD_T); C.LineTo(Px, PAD_T + PH);
      C.Font.Color := FPal.Muted;
      C.TextOut(Px - 16, PAD_T + PH + 4, FmtHz(V, True));
    end;
  end;

  C.Pen.Style := psSolid; C.Pen.Color := FPal.Border;
  C.Brush.Style := bsClear;
  C.Rectangle(PAD_L, PAD_T, PAD_L + PW, PAD_T + PH);
  C.Brush.Style := bsSolid;

  // Phase curve (CH2 color)
  C.Pen.Color := FPal.Ch[1]; C.Pen.Width := 2;
  for I := 0 to High(Pts) do
  begin
    Px := FreqToX(Pts[I].F);
    Py := PhToY(PhUnw[I]);
    if I = 0 then C.MoveTo(Px, Py) else C.LineTo(Px, Py);
  end;

  // Gain curve (CH1 color)
  C.Pen.Color := FPal.Ch[0]; C.Pen.Width := 2;
  for I := 0 to High(Pts) do
  begin
    Px := FreqToX(Pts[I].F);
    Py := DbToY(Pts[I].Db);
    if I = 0 then C.MoveTo(Px, Py) else C.LineTo(Px, Py);
  end;
  C.Pen.Width := 1;

  // f0 / f1 / f2 markers
  Res := BodeResultsOf(Pts);
  if Res.HasCentre then DrawVertMark(Res.CentreF, 'f0', FPal.Muted, True, 4);
  if Res.HasF1 then DrawVertMark(Res.F1, 'f1', FPal.Muted, True, 4);
  if Res.HasF2 then DrawVertMark(Res.F2, 'f2', FPal.Muted, True, 4);

  // A/B cursors
  if FLastSnap.BodeCursors then
  begin
    I := Min(High(Pts), Max(0, FCurA));
    DrawVertMark(Pts[I].F, 'A', FPal.Accent, False, 18);
    I := Min(High(Pts), Max(0, FCurB));
    DrawVertMark(Pts[I].F, 'B', FPal.Accent, False, 18);
  end;

  // Hover indicator
  if FHoverIn and (FHoverX >= PAD_L) and (FHoverX <= PAD_L + PW) then
  begin
    I := NearestPointIndex(Pts, FHoverX, W);
    if (I >= 0) and (I <= High(Pts)) then
      FLblHover.Caption := Format('%s · %.2f dB · %.1f°', [FmtHz(Pts[I].F, True), Pts[I].Db, PhUnw[I]], InvariantFS);
  end;

  FPbBode.Canvas.Draw(0, 0, FBodeBmp);
end;

function TFrameBode.NearestPointIndex(const Pts: TBodePtArray; X, W: Integer): Integer;
var
  PW, I, BestI: Integer;
  LogMin, LogMax, TargetLog, D, BestD: Double;
begin
  if Length(Pts) = 0 then Exit(-1);
  PW := W - PAD_L - PAD_R;
  if PW <= 0 then Exit(0);
  LogMin := Log10(Pts[0].F);
  LogMax := Log10(Max(Pts[0].F * 1.01, Pts[High(Pts)].F));
  TargetLog := LogMin + ((X - PAD_L) / PW) * (LogMax - LogMin);
  BestI := 0;
  BestD := Abs(Log10(Pts[0].F) - TargetLog);
  for I := 1 to High(Pts) do
  begin
    D := Abs(Log10(Pts[I].F) - TargetLog);
    if D < BestD then begin BestD := D; BestI := I; end;
  end;
  Result := BestI;
end;

procedure TFrameBode.OnBodeMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Pts: TBodePtArray;
  Idx: Integer;
begin
  if not FLastSnap.BodeCursors then Exit;
  Pts := FLastSnap.Bode.Points;
  if Length(Pts) = 0 then Exit;
  Idx := NearestPointIndex(Pts, X, FPbBode.Width);
  if Abs(Idx - FCurA) <= Abs(Idx - FCurB) then FDragCur := 0 else FDragCur := 1;
  if FDragCur = 0 then FCurA := Idx else FCurB := Idx;
  UpdateCursorReadout(Pts);
  FPbBode.Invalidate;
end;

procedure TFrameBode.OnBodeMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  Pts: TBodePtArray;
  Idx: Integer;
begin
  FHoverX := X; FHoverIn := True;
  Pts := FLastSnap.Bode.Points;
  if (FDragCur >= 0) and (Length(Pts) > 0) then
  begin
    Idx := NearestPointIndex(Pts, X, FPbBode.Width);
    if FDragCur = 0 then FCurA := Idx else FCurB := Idx;
    UpdateCursorReadout(Pts);
  end;
  FPbBode.Invalidate;
end;

procedure TFrameBode.OnBodeMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FDragCur := -1;
end;

procedure TFrameBode.OnBodeMouseLeave(Sender: TObject);
begin
  FHoverIn := False;
  FLblHover.Caption := '';
  FPbBode.Invalidate;
end;

procedure TFrameBode.OnWiringPaint(Sender: TObject);
var
  C: TCanvas;
begin
  C := FPbWiring.Canvas;
  C.Brush.Color := FPal.Panel;
  C.FillRect(0, 0, FPbWiring.Width, FPbWiring.Height);
  C.Font.Name := 'Consolas'; C.Font.Size := 8;

  C.Pen.Color := FPal.Muted;
  C.Rectangle(8, 36, 62, 72);
  C.Font.Color := FPal.Fg; C.TextOut(24, 48, 'GEN');

  C.Pen.Color := FPal.Accent;
  C.Rectangle(124, 36, 178, 72);
  C.Font.Color := FPal.Accent; C.TextOut(140, 48, 'DUT');

  C.Pen.Color := FPal.Muted;
  C.MoveTo(62, 54); C.LineTo(124, 54);
  C.Pen.Color := FPal.Ch[0];
  C.MoveTo(92, 54); C.LineTo(92, 18); C.LineTo(234, 18);
  C.Font.Color := FPal.Ch[0]; C.TextOut(238, 12, 'CH1');

  C.Pen.Color := FPal.Ch[1];
  C.MoveTo(178, 54); C.LineTo(234, 54);
  C.Font.Color := FPal.Ch[1]; C.TextOut(238, 48, 'CH2');

  C.Font.Color := FPal.Muted;
  C.TextOut(8, 94, 'CH1 = DUT input · CH2 = DUT output');
end;

procedure TFrameBode.OnModePresetClick(Sender: TObject);
var
  B: TBodeCfg;
  SineMax: Double;
  Stops: TDoubleArray;
  I: Integer;
begin
  B := FLastSnap.Bode;
  B.Custom := TButton(Sender).Tag = 1;
  if not B.Custom then
  begin
    SineMax := BodeMaxHz(FLastSnap.Model, FLastSnap.Gen.Amp, FLastSnap.Idn.Fw);
    for I := High(BODE_STARTS) downto 0 do
      if BODE_STARTS[I] <= B.StartHz then begin B.StartHz := BODE_STARTS[I]; Break; end;
    if B.StartHz < BODE_STARTS[0] then B.StartHz := BODE_STARTS[0];
    Stops := StopChoices(SineMax);
    B.StopHz := SineMax;
    for I := 0 to High(Stops) do
      if Stops[I] >= FLastSnap.Bode.StopHz then begin B.StopHz := Stops[I]; Break; end;
  end;
  FCtrl.PatchBode(B);
end;

procedure TFrameBode.OnComboChange(Sender: TObject);
var
  B: TBodeCfg;
  Stops: TDoubleArray;
  SineMax: Double;
begin
  if FUpdatingUi then Exit;
  B := FLastSnap.Bode;
  SineMax := BodeMaxHz(FLastSnap.Model, FLastSnap.Gen.Amp, FLastSnap.Idn.Fw);
  if Sender = FCbStart then
  begin
    if (FCbStart.ItemIndex >= 0) and (FCbStart.ItemIndex <= High(BODE_STARTS)) then
      B.StartHz := BODE_STARTS[FCbStart.ItemIndex];
  end
  else if Sender = FCbStop then
  begin
    Stops := StopChoices(SineMax);
    if (FCbStop.ItemIndex >= 0) and (FCbStop.ItemIndex <= High(Stops)) then
      B.StopHz := Stops[FCbStop.ItemIndex];
  end
  else if Sender = FCbPpd then
  begin
    if B.Custom and (FCbPpd.ItemIndex >= 0) and (FCbPpd.ItemIndex <= High(BODE_COUNTS)) then
      B.Count := BODE_COUNTS[FCbPpd.ItemIndex]
    else if (not B.Custom) and (FCbPpd.ItemIndex >= 0) and (FCbPpd.ItemIndex <= High(BODE_PPD)) then
      B.Ppd := BODE_PPD[FCbPpd.ItemIndex];
  end;
  FCtrl.PatchBode(B);
end;

procedure TFrameBode.OnEndEditDone(Sender: TObject);
var
  B: TBodeCfg;
  Typed, SineMax, F: Double;
  Ed: TEdit;
begin
  if FUpdatingUi then Exit;
  Ed := Sender as TEdit;
  if not ParseHz(Ed.Text, Typed) then
  begin
    if Ed.Tag = 0 then Ed.Text := FmtHz(FLastSnap.Bode.StartHz)
    else Ed.Text := FmtHz(FLastSnap.Bode.StopHz);
    Exit;
  end;
  SineMax := BodeMaxHz(FLastSnap.Model, FLastSnap.Gen.Amp, FLastSnap.Idn.Fw);
  B := FLastSnap.Bode;
  if Ed.Tag = 0 then B.StartHz := Typed
  else B.StopHz := Min(Typed, SineMax);
  if BodeRangeError(B.StartHz, Min(B.StopHz, SineMax)) = '' then
    FCtrl.PatchBode(B)
  else
  begin
    if Ed.Tag = 0 then Ed.Text := FmtHz(FLastSnap.Bode.StartHz)
    else Ed.Text := FmtHz(FLastSnap.Bode.StopHz);
  end;
end;

procedure TFrameBode.OnRunStopClick(Sender: TObject);
begin
  if FLastSnap.Bode.Running then FCtrl.BodeSweepStop
  else
  begin
    FCurA := 0;
    FCurB := Max(0, FLastSnap.Bode.Count - 1);
    FCtrl.BodeSweepStartAsync;
  end;
end;

procedure TFrameBode.OnExportCsvClick(Sender: TObject);
var
  Dlg: TSaveDialog;
begin
  Dlg := TSaveDialog.Create(Self);
  try
    Dlg.Filter := 'CSV (*.csv)|*.csv';
    Dlg.DefaultExt := 'csv';
    Dlg.FileName := Format('bode-%d.csv', [NowUnixMs]);
    if Dlg.Execute then
      FCtrl.ExportBodeCsv(Dlg.FileName);
  finally
    Dlg.Free;
  end;
end;

procedure TFrameBode.OnCursorsToggleClick(Sender: TObject);
begin
  FCurA := 0;
  FCurB := Max(0, Length(FLastSnap.Bode.Points) - 1);
  FCtrl.SetBodeCursors(not FLastSnap.BodeCursors);
end;

end.
