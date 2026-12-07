unit uFrameGen;

{$mode objfpc}{$H+}{$MINFPCONSTPREC 64}

interface

uses
  SysUtils, Classes, Controls, Forms, StdCtrls, ExtCtrls, ComCtrls, Graphics, Math,
  uTypes, uFormat, uThemes, uDeviceController;

type
  TFrameGen = class(TPanel)
  private
    FCtrl: TDeviceController;
    FPal: TThemePalette;
    FLastSnap: TUiSnapshot;
    FUpdatingUi: Boolean;

    FSideScroll: TScrollBox;
    FMainPanel: TPanel;

    // Waveform cards
    FPnlWave: TPanel;
    FWavePbs: array[TShape] of TPaintBox;
    FWaveBtns: array[TShape] of TButton;
    FWaveMaxLbls: array[TShape] of TLabel;

    // Frequency card
    FPnlFreq: TPanel;
    FLblOutBadge: TLabel;
    FEdFreq: TEdit;
    FBtnMults: array[0..3] of TButton;
    FBtnPresets: array[0..4] of TButton;
    FPbFreqBar: TProgressBar;
    FLblFreqRange: TLabel;
    FLblFreqNote: TLabel;

    // Preview card
    FPnlPreview: TPanel;
    FLblPreviewMeta: TLabel;
    FPbPreview: TPaintBox;
    FPreviewBmp: TBitmap;

    // Sidebar: Output
    FPnlOutput: TPanel;
    FBtnOutToggle: TButton;
    FLblHalvedNote: TLabel;

    // Sidebar: Square
    FPnlSquare: TPanel;
    FLblDutyVal: TLabel;
    FTbDuty: TTrackBar;
    FLblDrive: TLabel;
    FBtnDriveFact, FBtnDrivePwm: TButton;

    // Sidebar: Level (ZT703S) / Amplitude (ZT706S)
    FPnlLevel: TPanel;
    FProfBtns: array[TGenProf] of TButton;
    FLblLowVal, FLblHighVal: TLabel;
    FTbLow, FTbHigh: TTrackBar;

    FPnlAmp: TPanel;
    FLblAmpVal: TLabel;
    FTbAmp: TTrackBar;
    FLblAmpCap: TLabel;

    // Sidebar: Power-on
    FPnlStartup: TPanel;
    FChkStartup: TCheckBox;

    procedure BuildUi;
    procedure OnWaveBtnClick(Sender: TObject);
    procedure OnWaveMiniPaint(Sender: TObject);
    procedure OnFreqEditingDone(Sender: TObject);
    procedure OnFreqKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure OnMultBtnClick(Sender: TObject);
    procedure OnPresetBtnClick(Sender: TObject);
    procedure OnPreviewPaint(Sender: TObject);
    procedure OnOutToggleClick(Sender: TObject);
    procedure OnDutyChange(Sender: TObject);
    procedure OnDriveClick(Sender: TObject);
    procedure OnProfClick(Sender: TObject);
    procedure OnLevelChange(Sender: TObject);
    procedure OnAmpChange(Sender: TObject);
    procedure OnStartupClick(Sender: TObject);
    procedure CommitFreqText(const Txt: string);
    function WaveVal(Sh: TShape; P, Duty: Double): Double;
  public
    constructor CreateFrame(AOwner: TComponent; ACtrl: TDeviceController; const Pal: TThemePalette);
    destructor Destroy; override;
    procedure ApplyTheme(const Pal: TThemePalette);
    procedure UpdateFromSnapshot(const S: TUiSnapshot);
    procedure HandleFormKeyPress(var Key: Char);
  end;

implementation

const
  MULT_LABELS: array[0..3] of string = ('÷10', '÷2', '×2', '×10');
  MULT_FACTORS: array[0..3] of Double = (0.1, 0.5, 2.0, 10.0);
  PRESET_HZ: array[0..4] of Double = (50, 1000, 10000, 100000, 1000000);

{ TFrameGen }

constructor TFrameGen.CreateFrame(AOwner: TComponent; ACtrl: TDeviceController; const Pal: TThemePalette);
begin
  inherited Create(AOwner);
  BevelOuter := bvNone;
  Caption := '';
  FCtrl := ACtrl;
  FPal := Pal;
  FPreviewBmp := TBitmap.Create;
  BuildUi;
  ApplyTheme(Pal);
end;

destructor TFrameGen.Destroy;
begin
  FPreviewBmp.Free;
  inherited Destroy;
end;

function TFrameGen.WaveVal(Sh: TShape; P, Duty: Double): Double;
begin
  case Sh of
    shSIN: Result := 0.5 + 0.5 * Sin(2.0 * Pi * P);
    shSQU: if P < Duty / 100.0 then Result := 1.0 else Result := 0.0;
    shTRI: if P < 0.5 then Result := 2.0 * P else Result := 2.0 - 2.0 * P;
    shHALF: if P < 0.5 then Result := Sin(2.0 * Pi * P) else Result := 0.0;
    shPOS: Result := Abs(Sin(Pi * P));
    shRAMP: Result := P;
  end;
end;

procedure TFrameGen.BuildUi;
var
  Sh: TShape;
  Gp: TGenProf;
  I, X: Integer;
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

  // Waveform selector
  FPnlWave := TPanel.Create(Self);
  FPnlWave.Parent := FMainPanel;
  FPnlWave.Align := alTop;
  FPnlWave.Height := 118;
  FPnlWave.BorderSpacing.Bottom := 8;
  FPnlWave.BevelOuter := bvLowered;

  with TLabel.Create(Self) do
  begin
    Parent := FPnlWave; Left := 12; Top := 6; Caption := 'Waveform'; Font.Style := [fsBold]; Tag := 999;
  end;

  X := 12;
  for Sh := Low(TShape) to High(TShape) do
  begin
    FWavePbs[Sh] := TPaintBox.Create(Self);
    FWavePbs[Sh].Parent := FPnlWave;
    FWavePbs[Sh].Left := X + 12; FWavePbs[Sh].Top := 28;
    FWavePbs[Sh].Width := 74; FWavePbs[Sh].Height := 28;
    FWavePbs[Sh].Tag := Ord(Sh);
    FWavePbs[Sh].OnPaint := @OnWaveMiniPaint;

    FWaveBtns[Sh] := TButton.Create(Self);
    FWaveBtns[Sh].Parent := FPnlWave;
    FWaveBtns[Sh].Caption := SHAPE_LABELS[Sh];
    FWaveBtns[Sh].Tag := Ord(Sh);
    FWaveBtns[Sh].Left := X; FWaveBtns[Sh].Top := 60; FWaveBtns[Sh].Width := 98; FWaveBtns[Sh].Height := 26;
    FWaveBtns[Sh].OnClick := @OnWaveBtnClick;

    FWaveMaxLbls[Sh] := TLabel.Create(Self);
    FWaveMaxLbls[Sh].Parent := FPnlWave;
    FWaveMaxLbls[Sh].Left := X; FWaveMaxLbls[Sh].Top := 90; FWaveMaxLbls[Sh].Width := 98;
    FWaveMaxLbls[Sh].Alignment := taCenter;
    FWaveMaxLbls[Sh].Font.Name := 'Consolas';
    FWaveMaxLbls[Sh].Font.Size := 8;
    FWaveMaxLbls[Sh].Tag := 999;

    Inc(X, 106);
  end;

  // Frequency panel
  FPnlFreq := TPanel.Create(Self);
  FPnlFreq.Parent := FMainPanel;
  FPnlFreq.Align := alTop;
  FPnlFreq.Height := 214;
  FPnlFreq.BorderSpacing.Bottom := 8;
  FPnlFreq.BevelOuter := bvLowered;

  with TLabel.Create(Self) do
  begin
    Parent := FPnlFreq; Left := 12; Top := 8; Caption := 'Frequency'; Font.Style := [fsBold]; Tag := 999;
  end;

  FLblOutBadge := TLabel.Create(Self);
  FLblOutBadge.Parent := FPnlFreq;
  FLblOutBadge.Left := 480; FLblOutBadge.Top := 8; FLblOutBadge.Width := 160;
  FLblOutBadge.Anchors := [akRight, akTop];
  FLblOutBadge.Alignment := taRightJustify;
  FLblOutBadge.Font.Style := [fsBold];

  FEdFreq := TEdit.Create(Self);
  FEdFreq.Parent := FPnlFreq;
  FEdFreq.Left := 60; FEdFreq.Top := 36; FEdFreq.Width := 540;
  FEdFreq.Anchors := [akLeft, akRight, akTop];
  FEdFreq.Alignment := taCenter;
  FEdFreq.BorderStyle := bsNone;
  FEdFreq.Font.Name := 'Consolas';
  FEdFreq.Font.Size := 34;
  FEdFreq.Font.Style := [fsBold];
  FEdFreq.Text := '1.0000 kHz';
  FEdFreq.OnEditingDone := @OnFreqEditingDone;
  FEdFreq.OnKeyDown := @OnFreqKeyDown;

  X := 40;
  for I := 0 to 3 do
  begin
    FBtnMults[I] := TButton.Create(Self);
    FBtnMults[I].Parent := FPnlFreq;
    FBtnMults[I].Caption := MULT_LABELS[I];
    FBtnMults[I].Tag := I;
    FBtnMults[I].Left := X; FBtnMults[I].Top := 112; FBtnMults[I].Width := 52; FBtnMults[I].Height := 26;
    FBtnMults[I].OnClick := @OnMultBtnClick;
    Inc(X, 56);
  end;
  Inc(X, 16);
  for I := 0 to 4 do
  begin
    FBtnPresets[I] := TButton.Create(Self);
    FBtnPresets[I].Parent := FPnlFreq;
    FBtnPresets[I].Caption := FmtHz(PRESET_HZ[I], True);
    FBtnPresets[I].Tag := I;
    FBtnPresets[I].Left := X; FBtnPresets[I].Top := 112; FBtnPresets[I].Width := 68; FBtnPresets[I].Height := 26;
    FBtnPresets[I].OnClick := @OnPresetBtnClick;
    Inc(X, 72);
  end;

  FPbFreqBar := TProgressBar.Create(Self);
  FPbFreqBar.Parent := FPnlFreq;
  FPbFreqBar.Left := 40; FPbFreqBar.Top := 150; FPbFreqBar.Width := 580; FPbFreqBar.Height := 10;
  FPbFreqBar.Anchors := [akLeft, akRight, akTop];
  FPbFreqBar.Min := 0; FPbFreqBar.Max := 1000;

  FLblFreqRange := TLabel.Create(Self);
  FLblFreqRange.Parent := FPnlFreq;
  FLblFreqRange.Left := 40; FLblFreqRange.Top := 166;
  FLblFreqRange.Font.Name := 'Consolas'; FLblFreqRange.Font.Size := 8; FLblFreqRange.Tag := 999;

  FLblFreqNote := TLabel.Create(Self);
  FLblFreqNote.Parent := FPnlFreq;
  FLblFreqNote.Left := 40; FLblFreqNote.Top := 186;
  FLblFreqNote.Font.Size := 9;
  FLblFreqNote.Caption := '';

  // Preview panel
  FPnlPreview := TPanel.Create(Self);
  FPnlPreview.Parent := FMainPanel;
  FPnlPreview.Align := alClient;
  FPnlPreview.BevelOuter := bvLowered;

  with TLabel.Create(Self) do
  begin
    Parent := FPnlPreview; Left := 12; Top := 8; Caption := 'Preview'; Font.Style := [fsBold]; Tag := 999;
  end;
  FLblPreviewMeta := TLabel.Create(Self);
  FLblPreviewMeta.Parent := FPnlPreview;
  FLblPreviewMeta.Left := 300; FLblPreviewMeta.Top := 8; FLblPreviewMeta.Width := 340;
  FLblPreviewMeta.Anchors := [akRight, akTop];
  FLblPreviewMeta.Alignment := taRightJustify;
  FLblPreviewMeta.Font.Name := 'Consolas'; FLblPreviewMeta.Font.Size := 9; FLblPreviewMeta.Tag := 999;

  FPbPreview := TPaintBox.Create(Self);
  FPbPreview.Parent := FPnlPreview;
  FPbPreview.Left := 8; FPbPreview.Top := 30;
  FPbPreview.Width := FPnlPreview.Width - 16;
  FPbPreview.Height := FPnlPreview.Height - 38;
  FPbPreview.Anchors := [akLeft, akTop, akRight, akBottom];
  FPbPreview.OnPaint := @OnPreviewPaint;

  // ---- Sidebar ----
  FPnlOutput := TPanel.Create(Self);
  FPnlOutput.Parent := FSideScroll;
  FPnlOutput.Align := alTop; FPnlOutput.Top := 0; FPnlOutput.Height := 132;
  FPnlOutput.BorderSpacing.Bottom := 8; FPnlOutput.BevelOuter := bvLowered;

  with TLabel.Create(Self) do
  begin
    Parent := FPnlOutput; Left := 10; Top := 6; Caption := 'Output'; Font.Style := [fsBold]; Tag := 999;
  end;
  FBtnOutToggle := TButton.Create(Self);
  FBtnOutToggle.Parent := FPnlOutput;
  FBtnOutToggle.Left := 12; FBtnOutToggle.Top := 28; FBtnOutToggle.Width := 280; FBtnOutToggle.Height := 42;
  FBtnOutToggle.Font.Size := 12; FBtnOutToggle.Font.Style := [fsBold];
  FBtnOutToggle.Caption := 'OFF';
  FBtnOutToggle.OnClick := @OnOutToggleClick;

  with TLabel.Create(Self) do
  begin
    Parent := FPnlOutput; Left := 12; Top := 76; Width := 280; WordWrap := True; Font.Size := 8; Tag := 999;
    Caption := 'Output keeps running when you switch to another view.';
  end;
  FLblHalvedNote := TLabel.Create(Self);
  FLblHalvedNote.Parent := FPnlOutput;
  FLblHalvedNote.Left := 12; FLblHalvedNote.Top := 96; FLblHalvedNote.Width := 280;
  FLblHalvedNote.WordWrap := True; FLblHalvedNote.Font.Size := 8;
  FLblHalvedNote.Caption := HALVED_NOTE;
  FLblHalvedNote.Visible := False;

  // Square panel
  FPnlSquare := TPanel.Create(Self);
  FPnlSquare.Parent := FSideScroll;
  FPnlSquare.Align := alTop; FPnlSquare.Top := 200; FPnlSquare.Height := 118;
  FPnlSquare.BorderSpacing.Bottom := 8; FPnlSquare.BevelOuter := bvLowered;
  FPnlSquare.Visible := False;

  with TLabel.Create(Self) do
  begin
    Parent := FPnlSquare; Left := 10; Top := 6; Caption := 'Square'; Font.Style := [fsBold]; Tag := 999;
  end;
  FLblDutyVal := TLabel.Create(Self);
  FLblDutyVal.Parent := FPnlSquare;
  FLblDutyVal.Left := 12; FLblDutyVal.Top := 28;
  FLblDutyVal.Caption := 'Duty cycle: 50.0 %';
  FTbDuty := TTrackBar.Create(Self);
  FTbDuty.Parent := FPnlSquare;
  FTbDuty.Left := 10; FTbDuty.Top := 46; FTbDuty.Width := 284;
  FTbDuty.Min := 0; FTbDuty.Max := 200; FTbDuty.Position := 100;
  FTbDuty.TickStyle := tsNone;
  FTbDuty.OnChange := @OnDutyChange;

  FLblDrive := TLabel.Create(Self);
  FLblDrive.Parent := FPnlSquare;
  FLblDrive.Left := 12; FLblDrive.Top := 84;
  FLblDrive.Caption := 'Drive:';
  FBtnDriveFact := TButton.Create(Self);
  FBtnDriveFact.Parent := FPnlSquare;
  FBtnDriveFact.Caption := 'Factory'; FBtnDriveFact.Tag := 0;
  FBtnDriveFact.Left := 110; FBtnDriveFact.Top := 80; FBtnDriveFact.Width := 86; FBtnDriveFact.Height := 26;
  FBtnDriveFact.OnClick := @OnDriveClick;

  FBtnDrivePwm := TButton.Create(Self);
  FBtnDrivePwm.Parent := FPnlSquare;
  FBtnDrivePwm.Caption := 'PWM'; FBtnDrivePwm.Tag := 1;
  FBtnDrivePwm.Left := 202; FBtnDrivePwm.Top := 80; FBtnDrivePwm.Width := 86; FBtnDrivePwm.Height := 26;
  FBtnDrivePwm.OnClick := @OnDriveClick;

  // Level panel (ZT703S)
  FPnlLevel := TPanel.Create(Self);
  FPnlLevel.Parent := FSideScroll;
  FPnlLevel.Align := alTop; FPnlLevel.Top := 350; FPnlLevel.Height := 190;
  FPnlLevel.BorderSpacing.Bottom := 8; FPnlLevel.BevelOuter := bvLowered;

  with TLabel.Create(Self) do
  begin
    Parent := FPnlLevel; Left := 10; Top := 6; Caption := 'Level'; Font.Style := [fsBold]; Tag := 999;
  end;
  X := 10;
  for Gp := Low(TGenProf) to High(TGenProf) do
  begin
    FProfBtns[Gp] := TButton.Create(Self);
    FProfBtns[Gp].Parent := FPnlLevel;
    case Gp of
      gpDED: FProfBtns[Gp].Caption := 'Dedicated';
      gpLOW: FProfBtns[Gp].Caption := 'Low';
      gpHIGH: FProfBtns[Gp].Caption := 'High';
      gpCUST: FProfBtns[Gp].Caption := 'Custom';
    end;
    FProfBtns[Gp].Tag := Ord(Gp);
    FProfBtns[Gp].Left := X; FProfBtns[Gp].Top := 28; FProfBtns[Gp].Width := 70; FProfBtns[Gp].Height := 24;
    FProfBtns[Gp].OnClick := @OnProfClick;
    Inc(X, 72);
  end;

  FLblLowVal := TLabel.Create(Self);
  FLblLowVal.Parent := FPnlLevel; FLblLowVal.Left := 12; FLblLowVal.Top := 60; FLblLowVal.Caption := 'Low code: 0';
  FTbLow := TTrackBar.Create(Self);
  FTbLow.Parent := FPnlLevel; FTbLow.Left := 10; FTbLow.Top := 78; FTbLow.Width := 284;
  FTbLow.Min := 0; FTbLow.Max := 4095; FTbLow.TickStyle := tsNone;
  FTbLow.OnChange := @OnLevelChange;

  FLblHighVal := TLabel.Create(Self);
  FLblHighVal.Parent := FPnlLevel; FLblHighVal.Left := 12; FLblHighVal.Top := 112; FLblHighVal.Caption := 'High code: 4095';
  FTbHigh := TTrackBar.Create(Self);
  FTbHigh.Parent := FPnlLevel; FTbHigh.Left := 10; FTbHigh.Top := 130; FTbHigh.Width := 284;
  FTbHigh.Min := 0; FTbHigh.Max := 4095; FTbHigh.Position := 4095; FTbHigh.TickStyle := tsNone;
  FTbHigh.OnChange := @OnLevelChange;

  with TLabel.Create(Self) do
  begin
    Parent := FPnlLevel; Left := 12; Top := 162; Width := 280; WordWrap := True; Font.Size := 8; Tag := 999;
    Caption := 'Raw DAC codes 0–4095 (no voltage calibration).';
  end;

  // Amplitude panel (ZT706S)
  FPnlAmp := TPanel.Create(Self);
  FPnlAmp.Parent := FSideScroll;
  FPnlAmp.Align := alTop; FPnlAmp.Top := 560; FPnlAmp.Height := 100;
  FPnlAmp.BorderSpacing.Bottom := 8; FPnlAmp.BevelOuter := bvLowered;
  FPnlAmp.Visible := False;

  with TLabel.Create(Self) do
  begin
    Parent := FPnlAmp; Left := 10; Top := 6; Caption := 'Amplitude'; Font.Style := [fsBold]; Tag := 999;
  end;
  FLblAmpVal := TLabel.Create(Self);
  FLblAmpVal.Parent := FPnlAmp; FLblAmpVal.Left := 12; FLblAmpVal.Top := 28;
  FTbAmp := TTrackBar.Create(Self);
  FTbAmp.Parent := FPnlAmp; FTbAmp.Left := 10; FTbAmp.Top := 46; FTbAmp.Width := 284;
  FTbAmp.Min := 1; FTbAmp.Max := 50; FTbAmp.Position := 30; FTbAmp.TickStyle := tsNone;
  FTbAmp.OnChange := @OnAmpChange;
  FLblAmpCap := TLabel.Create(Self);
  FLblAmpCap.Parent := FPnlAmp; FLblAmpCap.Left := 12; FLblAmpCap.Top := 78; FLblAmpCap.Font.Size := 8; Tag := 999;

  // Power-on panel
  FPnlStartup := TPanel.Create(Self);
  FPnlStartup.Parent := FSideScroll;
  FPnlStartup.Align := alTop; FPnlStartup.Top := 700; FPnlStartup.Height := 64;
  FPnlStartup.BevelOuter := bvLowered;
  with TLabel.Create(Self) do
  begin
    Parent := FPnlStartup; Left := 10; Top := 6; Caption := 'Power-on'; Font.Style := [fsBold]; Tag := 999;
  end;
  FChkStartup := TCheckBox.Create(Self);
  FChkStartup.Parent := FPnlStartup;
  FChkStartup.Caption := 'Restore output at power-on';
  FChkStartup.Left := 12; FChkStartup.Top := 30; FChkStartup.Width := 270;
  FChkStartup.OnClick := @OnStartupClick;
end;

procedure TFrameGen.ApplyTheme(const Pal: TThemePalette);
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
      else if P.Controls[I] is TCheckBox then TCheckBox(P.Controls[I]).Font.Color := Pal.Fg;
    end;
  end;
var
  Sh: TShape;
begin
  FPal := Pal;
  Color := Pal.Canvas;
  FMainPanel.Color := Pal.Canvas;
  FSideScroll.Color := Pal.Canvas;
  PaintP(FPnlWave);
  PaintP(FPnlFreq);
  PaintP(FPnlPreview);
  PaintP(FPnlOutput);
  PaintP(FPnlSquare);
  PaintP(FPnlLevel);
  PaintP(FPnlAmp);
  PaintP(FPnlStartup);
  FEdFreq.Color := Pal.Panel;
  FLblHalvedNote.Font.Color := Pal.Amber;
  FLblFreqNote.Font.Color := Pal.Amber;
  for Sh := Low(TShape) to High(TShape) do FWavePbs[Sh].Invalidate;
  FPbPreview.Invalidate;
end;

procedure TFrameGen.UpdateFromSnapshot(const S: TUiSnapshot);
var
  Sh: TShape;
  Gp: TGenProf;
  MaxHz, MinHz, CapV: Double;
  Over: Boolean;
  I: Integer;
  Frac: Double;
begin
  FLastSnap := S;
  FUpdatingUi := True;
  try
    MinHz := ModelMinHz(S.Model);
    MaxHz := GenMaxHz(S.Model, S.Gen.Shape, S.Idn.Fw);
    Over := S.Gen.Freq > MaxHz;

    for Sh := Low(TShape) to High(TShape) do
    begin
      FWaveMaxLbls[Sh].Caption := '≤ ' + FmtHz(GenMaxHz(S.Model, Sh, S.Idn.Fw), True);
      if Sh = S.Gen.Shape then FWaveBtns[Sh].Font.Style := [fsBold]
      else FWaveBtns[Sh].Font.Style := [];
      FWavePbs[Sh].Invalidate;
    end;

    if S.Gen.OutOn then
    begin
      FLblOutBadge.Caption := 'OUTPUT ON';
      FLblOutBadge.Font.Color := FPal.Success;
      FBtnOutToggle.Caption := 'ON';
    end
    else
    begin
      FLblOutBadge.Caption := 'OUTPUT OFF';
      FLblOutBadge.Font.Color := FPal.Muted;
      FBtnOutToggle.Caption := 'OFF';
    end;
    FBtnOutToggle.Enabled := not Over;

    if not FEdFreq.Focused then
      FEdFreq.Text := FmtHz(S.Gen.Freq);
    if Over then FEdFreq.Font.Color := FPal.Danger
    else if S.Gen.OutOn then FEdFreq.Font.Color := FPal.Success
    else FEdFreq.Font.Color := FPal.Accent;

    for I := 0 to 4 do
      FBtnPresets[I].Enabled := PRESET_HZ[I] <= MaxHz;

    if MaxHz > MinHz then
      Frac := Log10(Max(MinHz, S.Gen.Freq) / MinHz) / Log10(MaxHz / MinHz)
    else
      Frac := 0;
    FPbFreqBar.Position := Round(Min(1000.0, Max(0.0, Frac * 1000.0)));
    if Over then
      FLblFreqRange.Caption := Format('%s  ...  OVER SHAPE LIMIT (%s max %s)', [FmtHz(MinHz, True), SHAPE_LABELS[S.Gen.Shape], FmtHz(MaxHz, True)])
    else
      FLblFreqRange.Caption := Format('%s  ...  %s max %s', [FmtHz(MinHz, True), SHAPE_LABELS[S.Gen.Shape], FmtHz(MaxHz, True)]);

    FLblHalvedNote.Visible := GenHalvesScope(S.Model, S.Gen);

    FPnlSquare.Visible := S.Gen.Shape = shSQU;
    FLblDutyVal.Caption := Format('Duty cycle: %.1f %%', [S.Gen.Duty], InvariantFS);
    if S.Model = mdlZT703S then
    begin
      FTbDuty.Min := 0; FTbDuty.Max := 200; FTbDuty.Position := Round(S.Gen.Duty * 2.0);
    end
    else
    begin
      FTbDuty.Min := 10; FTbDuty.Max := 1000; FTbDuty.Position := Round(S.Gen.Duty * 10.0);
    end;
    FLblDrive.Visible := ModelHasLevels(S.Model);
    FBtnDriveFact.Visible := ModelHasLevels(S.Model);
    FBtnDrivePwm.Visible := ModelHasLevels(S.Model);
    if S.Gen.Drive = gdFACT then begin FBtnDriveFact.Font.Style := [fsBold]; FBtnDrivePwm.Font.Style := []; end
    else begin FBtnDriveFact.Font.Style := []; FBtnDrivePwm.Font.Style := [fsBold]; end;

    FPnlLevel.Visible := ModelHasLevels(S.Model);
    FPnlAmp.Visible := ModelHasAmp(S.Model);
    if ModelHasLevels(S.Model) then
    begin
      for Gp := Low(TGenProf) to High(TGenProf) do
        if S.Gen.Prof = Gp then FProfBtns[Gp].Font.Style := [fsBold] else FProfBtns[Gp].Font.Style := [];
      FLblLowVal.Caption := 'Low code: ' + IntToStr(S.Gen.Low);
      FTbLow.Position := S.Gen.Low;
      FLblHighVal.Caption := 'High code: ' + IntToStr(S.Gen.High);
      FTbHigh.Position := S.Gen.High;
      FLblPreviewMeta.Caption := Format('DAC code %d -> %d', [S.Gen.Low, S.Gen.High]);
    end
    else
    begin
      CapV := AmpLimit(S.Gen.Shape, S.Gen.Freq);
      FTbAmp.Max := Round(CapV * 10.0);
      FTbAmp.Position := Min(FTbAmp.Max, Round(S.Gen.Amp * 10.0));
      FLblAmpVal.Caption := Format('Amplitude: %.1f V', [S.Gen.Amp], InvariantFS);
      FLblAmpCap.Caption := Format('Max %.1f V for %s at %s', [CapV, SHAPE_LABELS[S.Gen.Shape], FmtHz(S.Gen.Freq, True)], InvariantFS);
      FLblPreviewMeta.Caption := Format('Amplitude %.1f V (nominal)', [S.Gen.Amp], InvariantFS);
    end;

    FChkStartup.Checked := S.Gen.Startup;
  finally
    FUpdatingUi := False;
  end;
  FPbPreview.Invalidate;
end;

procedure TFrameGen.OnWaveMiniPaint(Sender: TObject);
var
  Pb: TPaintBox;
  Sh: TShape;
  C: TCanvas;
  W, H, I, Px, Py: Integer;
  P, V: Double;
begin
  Pb := Sender as TPaintBox;
  Sh := TShape(Pb.Tag);
  C := Pb.Canvas;
  W := Pb.Width; H := Pb.Height;
  C.Brush.Color := FPal.Panel;
  C.FillRect(0, 0, W, H);
  if Sh = FLastSnap.Gen.Shape then C.Pen.Color := FPal.Accent
  else C.Pen.Color := FPal.Muted;
  C.Pen.Width := 2;
  for I := 0 to 60 do
  begin
    P := Frac((I / 60.0) * 2.0);
    V := WaveVal(Sh, P, FLastSnap.Gen.Duty);
    Px := Round((I / 60.0) * (W - 4)) + 2;
    Py := 3 + Round((1.0 - V) * (H - 6));
    if I = 0 then C.MoveTo(Px, Py) else C.LineTo(Px, Py);
  end;
  C.Pen.Width := 1;
end;

procedure TFrameGen.OnPreviewPaint(Sender: TObject);
var
  W, H, I, Px, Py, YLo, YHi: Integer;
  C: TCanvas;
  LoFrac, HiFrac, P, V: Double;
begin
  W := FPbPreview.Width;
  H := FPbPreview.Height;
  if (W <= 4) or (H <= 4) then Exit;
  if (FPreviewBmp.Width <> W) or (FPreviewBmp.Height <> H) then
    FPreviewBmp.SetSize(W, H);
  C := FPreviewBmp.Canvas;
  C.Brush.Color := FPal.Plot;
  C.FillRect(0, 0, W, H);

  C.Pen.Color := FPal.ChartGrid;
  C.Pen.Style := psDot;
  for I := 1 to 3 do
  begin
    Px := Round((I / 4.0) * W);
    C.MoveTo(Px, 0); C.LineTo(Px, H);
  end;

  if ModelHasLevels(FLastSnap.Model) then
  begin
    LoFrac := FLastSnap.Gen.Low / 4095.0;
    HiFrac := FLastSnap.Gen.High / 4095.0;
  end
  else
  begin
    LoFrac := 0.0;
    HiFrac := FLastSnap.Gen.Amp / 5.0;
  end;

  YHi := H - 12 - Round(HiFrac * (H - 24));
  YLo := H - 12 - Round(LoFrac * (H - 24));
  C.Pen.Color := FPal.Muted;
  C.MoveTo(0, YHi); C.LineTo(W, YHi);
  C.MoveTo(0, YLo); C.LineTo(W, YLo);

  C.Pen.Style := psSolid;
  if FLastSnap.Gen.OutOn then C.Pen.Color := FPal.Success
  else C.Pen.Color := FPal.Accent;
  C.Pen.Width := 2;
  for I := 0 to 400 do
  begin
    P := Frac((I / 400.0) * 4.0);
    V := WaveVal(FLastSnap.Gen.Shape, P, FLastSnap.Gen.Duty);
    Px := Round((I / 400.0) * W);
    Py := YLo - Round(V * (YLo - YHi));
    if I = 0 then C.MoveTo(Px, Py) else C.LineTo(Px, Py);
  end;
  C.Pen.Width := 1;
  FPbPreview.Canvas.Draw(0, 0, FPreviewBmp);
end;

procedure TFrameGen.OnWaveBtnClick(Sender: TObject);
var
  Sh: TShape;
  G: TGenCfg;
  MaxHz: Double;
begin
  Sh := TShape(TButton(Sender).Tag);
  G := FLastSnap.Gen;
  MaxHz := GenMaxHz(FLastSnap.Model, Sh, FLastSnap.Idn.Fw);
  G.Shape := Sh;
  if G.Freq > MaxHz then
  begin
    FLblFreqNote.Caption := Format('%s is limited to %s: frequency lowered from %s.', [SHAPE_LABELS[Sh], FmtHz(MaxHz), FmtHz(G.Freq)]);
    G.Freq := MaxHz;
  end
  else
    FLblFreqNote.Caption := '';
  FCtrl.PatchGen(G);
end;

procedure TFrameGen.CommitFreqText(const Txt: string);
var
  F, MinHz, MaxHz: Double;
  G: TGenCfg;
begin
  MinHz := ModelMinHz(FLastSnap.Model);
  MaxHz := GenMaxHz(FLastSnap.Model, FLastSnap.Gen.Shape, FLastSnap.Idn.Fw);
  if not ParseHz(Txt, F) then
  begin
    FLblFreqNote.Caption := Format('"%s" is not a frequency: try 1k, 2.5 MHz or 500 mHz.', [Trim(Txt)]);
    FEdFreq.Text := FmtHz(FLastSnap.Gen.Freq);
    Exit;
  end;
  if F < MinHz then
  begin
    FLblFreqNote.Caption := Format('"%s" is below the generator''s %s minimum.', [Trim(Txt), FmtStableAuto(MinHz, 'Hz', 1)]);
    FEdFreq.Text := FmtHz(FLastSnap.Gen.Freq);
    Exit;
  end;
  G := FLastSnap.Gen;
  if F > MaxHz then
  begin
    FLblFreqNote.Caption := Format('%s is limited to %s.', [SHAPE_LABELS[G.Shape], FmtHz(MaxHz)]);
    G.Freq := MaxHz;
  end
  else
  begin
    FLblFreqNote.Caption := '';
    G.Freq := F;
  end;
  FCtrl.PatchGen(G);
end;

procedure TFrameGen.OnFreqEditingDone(Sender: TObject);
begin
  if not FUpdatingUi then CommitFreqText(FEdFreq.Text);
end;

procedure TFrameGen.OnFreqKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = 13 then
  begin
    Key := 0;
    CommitFreqText(FEdFreq.Text);
    FPnlFreq.SetFocus;
  end;
end;

procedure TFrameGen.HandleFormKeyPress(var Key: Char);
begin
  if (Key in ['0'..'9', '.']) and (not FEdFreq.Focused) then
  begin
    FEdFreq.SetFocus;
    FEdFreq.Text := Key;
    FEdFreq.SelStart := 1;
    Key := #0;
  end;
end;

procedure TFrameGen.OnMultBtnClick(Sender: TObject);
var
  G: TGenCfg;
  MinHz, MaxHz, NextF: Double;
begin
  G := FLastSnap.Gen;
  MinHz := ModelMinHz(FLastSnap.Model);
  MaxHz := GenMaxHz(FLastSnap.Model, G.Shape, FLastSnap.Idn.Fw);
  NextF := G.Freq * MULT_FACTORS[TButton(Sender).Tag];
  G.Freq := Min(MaxHz, Max(MinHz, NextF));
  FLblFreqNote.Caption := '';
  FCtrl.PatchGen(G);
end;

procedure TFrameGen.OnPresetBtnClick(Sender: TObject);
var
  G: TGenCfg;
begin
  G := FLastSnap.Gen;
  G.Freq := PRESET_HZ[TButton(Sender).Tag];
  FLblFreqNote.Caption := '';
  FCtrl.PatchGen(G);
end;

procedure TFrameGen.OnOutToggleClick(Sender: TObject);
var G: TGenCfg;
begin
  G := FLastSnap.Gen;
  G.OutOn := not G.OutOn;
  FCtrl.PatchGen(G);
end;

procedure TFrameGen.OnDutyChange(Sender: TObject);
var G: TGenCfg;
begin
  if FUpdatingUi then Exit;
  G := FLastSnap.Gen;
  if FLastSnap.Model = mdlZT703S then G.Duty := FTbDuty.Position / 2.0
  else G.Duty := FTbDuty.Position / 10.0;
  FCtrl.PatchGen(G);
end;

procedure TFrameGen.OnDriveClick(Sender: TObject);
var G: TGenCfg;
begin
  G := FLastSnap.Gen;
  if TButton(Sender).Tag = 1 then G.Drive := gdPWM else G.Drive := gdFACT;
  FCtrl.PatchGen(G);
end;

procedure TFrameGen.OnProfClick(Sender: TObject);
var G: TGenCfg;
begin
  G := FLastSnap.Gen;
  G.Prof := TGenProf(TButton(Sender).Tag);
  FCtrl.PatchGen(G);
end;

procedure TFrameGen.OnLevelChange(Sender: TObject);
var G: TGenCfg;
begin
  if FUpdatingUi then Exit;
  G := FLastSnap.Gen;
  if Sender = FTbLow then G.Low := Min(FTbLow.Position, G.High)
  else G.High := Max(FTbHigh.Position, G.Low);
  G.Prof := gpCUST;
  FCtrl.PatchGen(G);
end;

procedure TFrameGen.OnAmpChange(Sender: TObject);
var G: TGenCfg;
begin
  if FUpdatingUi then Exit;
  G := FLastSnap.Gen;
  G.Amp := FTbAmp.Position / 10.0;
  FCtrl.PatchGen(G);
end;

procedure TFrameGen.OnStartupClick(Sender: TObject);
var G: TGenCfg;
begin
  if FUpdatingUi then Exit;
  G := FLastSnap.Gen;
  G.Startup := FChkStartup.Checked;
  FCtrl.PatchGen(G);
end;

end.
