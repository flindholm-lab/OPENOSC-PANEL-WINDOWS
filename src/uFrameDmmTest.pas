unit uFrameDmmTest;

{$mode objfpc}{$H+}{$MINFPCONSTPREC 64}

interface

uses
  SysUtils, Classes, Controls, Forms, StdCtrls, ExtCtrls, ComCtrls, Dialogs, Graphics, DateUtils, Math,
  uTypes, uFormat, uDmmTest, uThemes, uDeviceController;

type
  TFrameDmmTest = class(TPanel)
  private
    FCtrl: TDeviceController;
    FPal: TThemePalette;
    FLastSnap: TUiSnapshot;
    FUpdatingUi: Boolean;

    // Unsupported panel
    FPnlUnsup: TPanel;
    FLblUnsup: TLabel;
    FBtnPickRes, FBtnPickDiod, FBtnPickCap: TButton;

    // Supported tester panels
    FPnlTester: TPanel;
    FPnlVerdict: TPanel;
    FLblFuncTitle: TLabel;
    FLblVerdict: TLabel;
    FLblMeasured: TLabel;
    FLblDev: TLabel;

    FPnlRef: TPanel;
    FEdRef: TEdit;
    FLblRefNote: TLabel;
    FEdTol: TEdit;
    FLblTolNote: TLabel;
    FBtnTolPct: TButton;
    FBtnTolUnit: TButton;
    FChkSound: TCheckBox;

    FPnlBatch: TPanel;
    FLblSummary: TLabel;
    FBtnClearBatch: TButton;
    FBtnExportCsv: TButton;
    FLvRows: TListView;

    procedure BuildUi;
    procedure OnPickFuncClick(Sender: TObject);
    procedure OnRefChanged(Sender: TObject);
    procedure OnTolModeClick(Sender: TObject);
    procedure OnSoundClick(Sender: TObject);
    procedure OnClearBatchClick(Sender: TObject);
    procedure OnExportCsvClick(Sender: TObject);
  public
    constructor CreateFrame(AOwner: TComponent; ACtrl: TDeviceController; const Pal: TThemePalette);
    procedure ApplyTheme(const Pal: TThemePalette);
    procedure UpdateFromSnapshot(const S: TUiSnapshot);
  end;

implementation

{ TFrameDmmTest }

constructor TFrameDmmTest.CreateFrame(AOwner: TComponent; ACtrl: TDeviceController; const Pal: TThemePalette);
begin
  inherited Create(AOwner);
  BevelOuter := bvNone;
  Caption := '';
  FCtrl := ACtrl;
  FPal := Pal;
  BuildUi;
  ApplyTheme(Pal);
end;

procedure TFrameDmmTest.BuildUi;
var
  Col: TListColumn;
begin
  // Unsupported message
  FPnlUnsup := TPanel.Create(Self);
  FPnlUnsup.Parent := Self;
  FPnlUnsup.Align := alTop;
  FPnlUnsup.Height := 120;
  FPnlUnsup.BevelOuter := bvLowered;
  FPnlUnsup.Visible := False;

  FLblUnsup := TLabel.Create(Self);
  FLblUnsup.Parent := FPnlUnsup;
  FLblUnsup.Left := 16; FLblUnsup.Top := 14; FLblUnsup.Width := 700;
  FLblUnsup.WordWrap := True;

  FBtnPickRes := TButton.Create(Self);
  FBtnPickRes.Parent := FPnlUnsup;
  FBtnPickRes.Caption := 'Resistance'; FBtnPickRes.Tag := Ord(dfRES);
  FBtnPickRes.Left := 16; FBtnPickRes.Top := 72; FBtnPickRes.Width := 110; FBtnPickRes.Height := 28;
  FBtnPickRes.OnClick := @OnPickFuncClick;

  FBtnPickDiod := TButton.Create(Self);
  FBtnPickDiod.Parent := FPnlUnsup;
  FBtnPickDiod.Caption := 'Diode'; FBtnPickDiod.Tag := Ord(dfDIOD);
  FBtnPickDiod.Left := 134; FBtnPickDiod.Top := 72; FBtnPickDiod.Width := 110; FBtnPickDiod.Height := 28;
  FBtnPickDiod.OnClick := @OnPickFuncClick;

  FBtnPickCap := TButton.Create(Self);
  FBtnPickCap.Parent := FPnlUnsup;
  FBtnPickCap.Caption := 'Capacitance'; FBtnPickCap.Tag := Ord(dfCAP);
  FBtnPickCap.Left := 252; FBtnPickCap.Top := 72; FBtnPickCap.Width := 110; FBtnPickCap.Height := 28;
  FBtnPickCap.OnClick := @OnPickFuncClick;

  // Tester container
  FPnlTester := TPanel.Create(Self);
  FPnlTester.Parent := Self;
  FPnlTester.Align := alClient;
  FPnlTester.BevelOuter := bvNone;

  // Verdict card
  FPnlVerdict := TPanel.Create(Self);
  FPnlVerdict.Parent := FPnlTester;
  FPnlVerdict.Align := alTop;
  FPnlVerdict.Height := 190;
  FPnlVerdict.BorderSpacing.Bottom := 8;
  FPnlVerdict.BevelOuter := bvLowered;

  FLblFuncTitle := TLabel.Create(Self);
  FLblFuncTitle.Parent := FPnlVerdict;
  FLblFuncTitle.Left := 14; FLblFuncTitle.Top := 8;
  FLblFuncTitle.Font.Size := 14;
  FLblFuncTitle.Font.Style := [fsBold];

  FLblVerdict := TLabel.Create(Self);
  FLblVerdict.Parent := FPnlVerdict;
  FLblVerdict.Left := 16; FLblVerdict.Top := 36; FLblVerdict.Width := 700; FLblVerdict.Height := 68;
  FLblVerdict.Anchors := [akLeft, akRight, akTop];
  FLblVerdict.Alignment := taCenter;
  FLblVerdict.Font.Name := 'Consolas';
  FLblVerdict.Font.Size := 40;
  FLblVerdict.Font.Style := [fsBold];
  FLblVerdict.Caption := 'PLACE PART';

  FLblMeasured := TLabel.Create(Self);
  FLblMeasured.Parent := FPnlVerdict;
  FLblMeasured.Left := 16; FLblMeasured.Top := 110; FLblMeasured.Width := 700;
  FLblMeasured.Anchors := [akLeft, akRight, akTop];
  FLblMeasured.Alignment := taCenter;
  FLblMeasured.Font.Name := 'Consolas';
  FLblMeasured.Font.Size := 26;
  FLblMeasured.Font.Style := [fsBold];
  FLblMeasured.Caption := '—';

  FLblDev := TLabel.Create(Self);
  FLblDev.Parent := FPnlVerdict;
  FLblDev.Left := 16; FLblDev.Top := 154; FLblDev.Width := 700;
  FLblDev.Anchors := [akLeft, akRight, akTop];
  FLblDev.Alignment := taCenter;
  FLblDev.Font.Name := 'Consolas';
  FLblDev.Caption := 'Enter a reference and tolerance below.';

  // Reference card
  FPnlRef := TPanel.Create(Self);
  FPnlRef.Parent := FPnlTester;
  FPnlRef.Align := alTop;
  FPnlRef.Height := 112;
  FPnlRef.BorderSpacing.Bottom := 8;
  FPnlRef.BevelOuter := bvLowered;

  with TLabel.Create(Self) do
  begin
    Parent := FPnlRef; Left := 14; Top := 8; Caption := 'Reference'; Font.Style := [fsBold];
  end;

  FChkSound := TCheckBox.Create(Self);
  FChkSound.Parent := FPnlRef;
  FChkSound.Caption := 'Sound';
  FChkSound.Left := 620; FChkSound.Top := 6; FChkSound.Width := 80;
  FChkSound.Anchors := [akRight, akTop];
  FChkSound.OnClick := @OnSoundClick;

  with TLabel.Create(Self) do
  begin
    Parent := FPnlRef; Left := 14; Top := 32; Caption := 'Target (e.g. 4k7, 100n, 0.65):';
  end;
  FEdRef := TEdit.Create(Self);
  FEdRef.Parent := FPnlRef;
  FEdRef.Left := 14; FEdRef.Top := 52; FEdRef.Width := 240;
  FEdRef.OnEditingDone := @OnRefChanged;

  FLblRefNote := TLabel.Create(Self);
  FLblRefNote.Parent := FPnlRef;
  FLblRefNote.Left := 14; FLblRefNote.Top := 82;
  FLblRefNote.Font.Name := 'Consolas';

  with TLabel.Create(Self) do
  begin
    Parent := FPnlRef; Left := 280; Top := 32; Caption := 'Tolerance:';
  end;
  FEdTol := TEdit.Create(Self);
  FEdTol.Parent := FPnlRef;
  FEdTol.Left := 280; FEdTol.Top := 52; FEdTol.Width := 150;
  FEdTol.OnEditingDone := @OnRefChanged;

  FBtnTolPct := TButton.Create(Self);
  FBtnTolPct.Parent := FPnlRef;
  FBtnTolPct.Caption := '%'; FBtnTolPct.Tag := 0;
  FBtnTolPct.Left := 436; FBtnTolPct.Top := 51; FBtnTolPct.Width := 38; FBtnTolPct.Height := 25;
  FBtnTolPct.OnClick := @OnTolModeClick;

  FBtnTolUnit := TButton.Create(Self);
  FBtnTolUnit.Parent := FPnlRef;
  FBtnTolUnit.Caption := 'Ω'; FBtnTolUnit.Tag := 1;
  FBtnTolUnit.Left := 478; FBtnTolUnit.Top := 51; FBtnTolUnit.Width := 38; FBtnTolUnit.Height := 25;
  FBtnTolUnit.OnClick := @OnTolModeClick;

  FLblTolNote := TLabel.Create(Self);
  FLblTolNote.Parent := FPnlRef;
  FLblTolNote.Left := 280; FLblTolNote.Top := 82;
  FLblTolNote.Font.Name := 'Consolas';

  // Batch card
  FPnlBatch := TPanel.Create(Self);
  FPnlBatch.Parent := FPnlTester;
  FPnlBatch.Align := alClient;
  FPnlBatch.BevelOuter := bvLowered;

  FLblSummary := TLabel.Create(Self);
  FLblSummary.Parent := FPnlBatch;
  FLblSummary.Left := 14; FLblSummary.Top := 12;
  FLblSummary.Font.Name := 'Consolas';
  FLblSummary.Caption := 'No parts yet. Each settled part adds one row; lift the probes between parts.';

  FBtnClearBatch := TButton.Create(Self);
  FBtnClearBatch.Parent := FPnlBatch;
  FBtnClearBatch.Caption := 'Clear batch';
  FBtnClearBatch.Left := 500; FBtnClearBatch.Top := 8; FBtnClearBatch.Width := 96; FBtnClearBatch.Height := 26;
  FBtnClearBatch.Anchors := [akRight, akTop];
  FBtnClearBatch.OnClick := @OnClearBatchClick;

  FBtnExportCsv := TButton.Create(Self);
  FBtnExportCsv.Parent := FPnlBatch;
  FBtnExportCsv.Caption := 'CSV';
  FBtnExportCsv.Left := 604; FBtnExportCsv.Top := 8; FBtnExportCsv.Width := 80; FBtnExportCsv.Height := 26;
  FBtnExportCsv.Anchors := [akRight, akTop];
  FBtnExportCsv.OnClick := @OnExportCsvClick;

  FLvRows := TListView.Create(Self);
  FLvRows.Parent := FPnlBatch;
  FLvRows.Left := 12; FLvRows.Top := 42;
  FLvRows.Width := FPnlBatch.Width - 24;
  FLvRows.Height := FPnlBatch.Height - 54;
  FLvRows.Anchors := [akLeft, akTop, akRight, akBottom];
  FLvRows.ViewStyle := vsReport;
  FLvRows.RowSelect := True;
  FLvRows.ReadOnly := True;
  Col := FLvRows.Columns.Add; Col.Caption := 'Time'; Col.Width := 100;
  Col := FLvRows.Columns.Add; Col.Caption := 'Measured'; Col.Width := 130;
  Col := FLvRows.Columns.Add; Col.Caption := 'Reference'; Col.Width := 160;
  Col := FLvRows.Columns.Add; Col.Caption := 'Deviation'; Col.Width := 130;
  Col := FLvRows.Columns.Add; Col.Caption := 'Verdict'; Col.Width := 90;
end;

procedure TFrameDmmTest.ApplyTheme(const Pal: TThemePalette);
  procedure PaintP(P: TPanel);
  var I: Integer;
  begin
    P.Color := Pal.Panel;
    P.Font.Color := Pal.Fg;
    for I := 0 to P.ControlCount - 1 do
    begin
      if P.Controls[I] is TLabel then TLabel(P.Controls[I]).Font.Color := Pal.Fg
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
  FPnlTester.Color := Pal.Canvas;
  PaintP(FPnlUnsup);
  PaintP(FPnlVerdict);
  PaintP(FPnlRef);
  PaintP(FPnlBatch);
  FLvRows.Color := Pal.Canvas;
  FLvRows.Font.Color := Pal.Fg;
  FLblDev.Font.Color := Pal.Muted;
  FLblRefNote.Font.Color := Pal.Muted;
  FLblTolNote.Font.Color := Pal.Muted;
end;

procedure TFrameDmmTest.UpdateFromSnapshot(const S: TUiSnapshot);
var
  EffFunc: TDmmFunc;
  Tf: TTestFunc;
  Supported, V022, LiveMatch: Boolean;
  RefCfg: TTestRef;
  MaxV, RMax: Double;
  Parsed: TTestEntryParsed;
  Sc: TDmmScale;
  NumTxt, UnitTxt, UnitStr, DevTxt: string;
  Vrd: TTestVerdict;
  Sum: TTestSummary;
  I, StartIdx: Integer;
  Item: TListItem;
  Row: TTestRow;
begin
  FLastSnap := S;
  FUpdatingUi := True;
  try
    V022 := FwHas(S.Idn.Fw, 'v022');
    if S.HasTc and (((V022) and (S.Dmm.Func = dfTEMP)) or ((not V022) and (S.Dmm.Func = dfMVDC))) then
      EffFunc := dfTEMP
    else
      EffFunc := S.Dmm.Func;

    Supported := IsTestFunc(EffFunc, Tf);
    FPnlUnsup.Visible := not Supported;
    FPnlTester.Visible := Supported;
    if not Supported then
    begin
      FLblUnsup.Caption := Format('Pass/Fail judges resistance, diode and capacitance parts. %s isn''t offered: voltage and current read 0 both without a signal and without anything connected.', [DmmLabel(EffFunc, False, tcK)]);
      Exit;
    end;

    UnitStr := TEST_UNIT[Tf];
    FBtnTolUnit.Caption := UnitStr;
    RefCfg := S.TestState.Refs[Tf];
    if not FEdRef.Focused then FEdRef.Text := RefCfg.RefStr;
    if not FEdTol.Focused then FEdTol.Text := RefCfg.TolStr;
    FChkSound.Checked := S.TestState.Sound;
    if RefCfg.Mode = tmPercent then
    begin
      FBtnTolPct.Font.Style := [fsBold];
      FBtnTolUnit.Font.Style := [];
    end
    else
    begin
      FBtnTolPct.Font.Style := [];
      FBtnTolUnit.Font.Style := [fsBold];
    end;

    MaxV := TestRefMax(Tf, S.Ranges);
    Parsed := ParseTestEntry(RefCfg, UnitStr, MaxV);

    if Trim(RefCfg.RefStr) = '' then FLblRefNote.Caption := 'e.g. 4k7, 100n, 0.65'
    else if not Parsed.HasRef then FLblRefNote.Caption := 'not a value'
    else if Parsed.RefOk then FLblRefNote.Caption := FmtEntry(Parsed.Ref, UnitStr)
    else FLblRefNote.Caption := 'out of range';

    if Trim(RefCfg.TolStr) = '' then FLblTolNote.Caption := ''
    else if not Parsed.HasTol then FLblTolNote.Caption := 'not a value'
    else if Parsed.TolOk then
    begin
      if RefCfg.Mode = tmPercent then FLblTolNote.Caption := '± ' + FmtPrecision(Parsed.Tol, 6) + ' %'
      else FLblTolNote.Caption := '± ' + FmtEntry(Parsed.Tol, UnitStr);
    end
    else
      FLblTolNote.Caption := 'invalid tolerance';

    FLblFuncTitle.Caption := DmmLabel(EffFunc, False, tcK);
    if (S.Dmm.RangeIdx >= 0) and (S.Dmm.RangeIdx < Length(S.Ranges)) then
      RMax := S.Ranges[S.Dmm.RangeIdx]
    else
      RMax := 1.0;
    Sc := DmmScale(EffFunc, RMax, (S.Dmm.RangeIdx >= 0) and (S.Dmm.RangeIdx < Length(S.Ranges)), False);
    LiveMatch := S.Reading.Valid and (S.Reading.Func = EffFunc) and S.Reading.HasV;
    if LiveMatch then
    begin
      if V022 and ((EffFunc = dfRES) or (EffFunc = dfCAP)) then
        DmmValueText(S.Reading.V, Sc, 0, NumTxt, UnitTxt)
      else
        DmmRangeText(S.Reading.V, Sc, 0, NumTxt, UnitTxt);
      FLblMeasured.Caption := NumTxt + ' ' + UnitTxt;
    end
    else
      FLblMeasured.Caption := '—';

    if (S.TestState.Phase = tpStable) and LiveMatch and Parsed.HasBand then
    begin
      Vrd := JudgePart(S.Reading.V, Parsed.Ref, Parsed.Band);
      if Vrd = tvPASS then
      begin
        FLblVerdict.Caption := 'PASS';
        FLblVerdict.Font.Color := FPal.Success;
      end
      else
      begin
        FLblVerdict.Caption := 'FAIL';
        FLblVerdict.Font.Color := FPal.Danger;
      end;
      DevTxt := FmtStableAuto(S.Reading.V - Parsed.Ref, UnitStr, 4);
      if (S.Reading.V - Parsed.Ref) > 0 then DevTxt := '+' + DevTxt;
      FLblDev.Caption := 'deviation ' + DevTxt;
    end
    else
    begin
      FLblVerdict.Font.Color := FPal.Muted;
      if S.TestState.Phase = tpNone then FLblVerdict.Caption := 'PLACE PART'
      else if not Parsed.HasBand then FLblVerdict.Caption := 'NO REFERENCE'
      else FLblVerdict.Caption := 'MEASURING';
      if not Parsed.HasBand then FLblDev.Caption := 'Enter a reference and tolerance below.'
      else FLblDev.Caption := '';
    end;

    // Batch summary & table
    Sum := SummarizeBatch(S.TestState.Rows, Tf);
    FBtnClearBatch.Enabled := Length(S.TestState.Rows) > 0;
    FBtnExportCsv.Enabled := Length(S.TestState.Rows) > 0;
    if not Sum.Valid then
      FLblSummary.Caption := 'No parts yet. Each settled part adds one row; lift the probes between parts.'
    else
      FLblSummary.Caption := Format('%d pass · %d fail · yield %.1f %% · mean %s · σ %s · min %s · max %s', [
        Sum.Passed, Sum.Failed, Sum.YieldPct,
        FmtStableAuto(Sum.Mean, UnitStr, 5),
        FmtStableAuto(Sum.Sd, UnitStr, 5),
        FmtStableAuto(Sum.MinVal, UnitStr, 5),
        FmtStableAuto(Sum.MaxVal, UnitStr, 5)
      ], InvariantFS);

    // Update ListView only if row count/captured changed
    if FLvRows.Items.Count <> Min(50, Length(S.TestState.Rows)) then
    begin
      FLvRows.Items.BeginUpdate;
      try
        FLvRows.Items.Clear;
        StartIdx := Length(S.TestState.Rows) - 1;
        for I := StartIdx downto Max(0, StartIdx - 49) do
        begin
          Row := S.TestState.Rows[I];
          Item := FLvRows.Items.Add;
          Item.Caption := FormatDateTime('hh:nn:ss', UnixToDateTime(Row.TimeUnixMs div 1000, False));
          Item.SubItems.Add(FmtStableAuto(Row.V, TEST_UNIT[Row.Func], 5));
          Item.SubItems.Add(FmtEntry(Row.RefVal, TEST_UNIT[Row.Func]) + ' ± ' + Row.TolStr);
          DevTxt := FmtStableAuto(Row.Dev, TEST_UNIT[Row.Func], 4);
          if Row.Dev > 0 then DevTxt := '+' + DevTxt;
          Item.SubItems.Add(DevTxt);
          if Row.Verdict = tvPASS then Item.SubItems.Add('PASS') else Item.SubItems.Add('FAIL');
        end;
      finally
        FLvRows.Items.EndUpdate;
      end;
    end;
  finally
    FUpdatingUi := False;
  end;
end;

procedure TFrameDmmTest.OnPickFuncClick(Sender: TObject);
begin
  FCtrl.SetDmmFunc(TDmmFunc(TButton(Sender).Tag));
end;

procedure TFrameDmmTest.OnRefChanged(Sender: TObject);
var
  Tf: TTestFunc;
  RefCfg: TTestRef;
begin
  if FUpdatingUi then Exit;
  if not IsTestFunc(FLastSnap.Dmm.Func, Tf) then Exit;
  RefCfg := FLastSnap.TestState.Refs[Tf];
  RefCfg.RefStr := FEdRef.Text;
  RefCfg.TolStr := FEdTol.Text;
  FCtrl.SetTestRef(Tf, RefCfg);
end;

procedure TFrameDmmTest.OnTolModeClick(Sender: TObject);
var
  Tf: TTestFunc;
  RefCfg: TTestRef;
begin
  if not IsTestFunc(FLastSnap.Dmm.Func, Tf) then Exit;
  RefCfg := FLastSnap.TestState.Refs[Tf];
  RefCfg.Mode := TTolMode(TButton(Sender).Tag);
  FCtrl.SetTestRef(Tf, RefCfg);
end;

procedure TFrameDmmTest.OnSoundClick(Sender: TObject);
begin
  if not FUpdatingUi then
    FCtrl.SetTestSound(FChkSound.Checked);
end;

procedure TFrameDmmTest.OnClearBatchClick(Sender: TObject);
begin
  FCtrl.ClearTestBatch;
end;

procedure TFrameDmmTest.OnExportCsvClick(Sender: TObject);
var
  Dlg: TSaveDialog;
begin
  Dlg := TSaveDialog.Create(Self);
  try
    Dlg.Filter := 'CSV (*.csv)|*.csv';
    Dlg.DefaultExt := 'csv';
    Dlg.FileName := Format('dmm-test-%d.csv', [NowUnixMs]);
    if Dlg.Execute then
      FCtrl.ExportTestCsv(Dlg.FileName);
  finally
    Dlg.Free;
  end;
end;

end.
