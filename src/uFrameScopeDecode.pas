unit uFrameScopeDecode;

{$mode objfpc}{$H+}{$MINFPCONSTPREC 64}

interface

uses
  Windows, SysUtils, Classes, Controls, Forms, StdCtrls, ExtCtrls, ComCtrls, Dialogs, Graphics, Math,
  uTypes, uFormat, uScpiHelpers, uThemes, uDeviceController;

type
  TFrameScopeDecode = class(TPanel)
  private
    FCtrl: TDeviceController;
    FPal: TThemePalette;
    FLastSnap: TUiSnapshot;
    FUpdatingUi: Boolean;

    FSideScroll: TScrollBox;
    FMainPanel: TPanel;

    // Top bar
    FPnlTopBar: TPanel;
    FBtnRunStop, FBtnSingle: TButton;
    FLblStatPill: TLabel;

    // Protocol panel
    FPnlProt: TPanel;
    FBtnDecOff: TButton;
    FProtBtns: array of TButton;
    FLblProtNote: TLabel;
    FPnlSettings: TPanel;
    FSettingEdits: array[0..15] of TControl;
    FSettingKeys: array[0..15] of TDecKey;
    FSettingCount: Integer;
    FLblSettingErr: TLabel;
    FLastRenderedProt: string;
    FLastRenderedFieldsKey: string;

    // Events panel
    FPnlEvents: TPanel;
    FLblEventsTitle: TLabel;
    FEdFilter: TEdit;
    FChkFlagged: TCheckBox;
    FBtnExportCsv: TButton;
    FLblEventsMsg: TLabel;
    FLvEvents: TListView;
    FLastTableRev: Integer;
    FLastFilterKey: string;

    // Sidebar
    FPnlCh12: TPanel;
    FBtnChOn, FBtnChDc, FBtnChAc: array[0..1] of TButton;
    FPnlHor: TPanel;
    FLblTbVal: TLabel;
    FBtnTbMinus, FBtnTbPlus: TButton;
    FTbHoff: TTrackBar;

    procedure BuildUi;
    procedure RebuildProtocolButtons(const Fw: string);
    procedure RebuildSettingsFields(const Setup: TDecSetup);
    procedure OnRunStopClick(Sender: TObject);
    procedure OnSingleClick(Sender: TObject);
    procedure OnProtBtnClick(Sender: TObject);
    procedure OnDecOffClick(Sender: TObject);
    procedure OnSettingComboChange(Sender: TObject);
    procedure OnSettingEditDone(Sender: TObject);
    procedure OnFilterChanged(Sender: TObject);
    procedure OnExportCsvClick(Sender: TObject);
    procedure OnChOnClick(Sender: TObject);
    procedure OnChCoupClick(Sender: TObject);
    procedure OnTbStep(Sender: TObject);
    procedure OnHoffChange(Sender: TObject);
  public
    constructor CreateFrame(AOwner: TComponent; ACtrl: TDeviceController; const Pal: TThemePalette);
    procedure ApplyTheme(const Pal: TThemePalette);
    procedure UpdateFromSnapshot(const S: TUiSnapshot);
  end;

implementation

const
  STATUS_DESC: array[0..8] of record Key, Msg: string; end = (
    (Key: 'idle'; Msg: 'The decoder is idle.'),
    (Key: 'decoding'; Msg: 'Decoding...'),
    (Key: 'cancelled'; Msg: 'Decoding was cancelled.'),
    (Key: 'no_scale'; Msg: 'A source channel has no scale yet: nothing decoded.'),
    (Key: 'out_of_range'; Msg: 'The decoder''s threshold is outside the channel''s range (THR OUT on the meter).'),
    (Key: 'channel_off'; Msg: 'A source channel is off: switch it on at the right.'),
    (Key: 'unsupported'; Msg: 'The meter cannot decode this capture.'),
    (Key: 'timing'; Msg: 'The bit rate is out of range at this sample rate: change Time/div.'),
    (Key: 'ac_coupled'; Msg: 'A source channel is AC coupled: RS-485, DMX512 and Modbus RTU need DC.')
  );

function DecStatusText(const St: string): string;
var I: Integer;
begin
  for I := 0 to High(STATUS_DESC) do
    if STATUS_DESC[I].Key = St then Exit(STATUS_DESC[I].Msg);
  Result := 'Decoder status: ' + St;
end;

{ TFrameScopeDecode }

constructor TFrameScopeDecode.CreateFrame(AOwner: TComponent; ACtrl: TDeviceController; const Pal: TThemePalette);
begin
  inherited Create(AOwner);
  BevelOuter := bvNone;
  Caption := '';
  FCtrl := ACtrl;
  FPal := Pal;
  FLastTableRev := -1;
  BuildUi;
  ApplyTheme(Pal);
end;

procedure TFrameScopeDecode.BuildUi;
var
  Ch: Integer;
  EvHdr: TPanel;
  Col: TListColumn;
begin
  FSideScroll := TScrollBox.Create(Self);
  FSideScroll.Parent := Self;
  FSideScroll.Align := alRight;
  FSideScroll.Width := 320;
  FSideScroll.BorderStyle := bsNone;
  FSideScroll.ChildSizing.LeftRightSpacing := 4;

  FMainPanel := TPanel.Create(Self);
  FMainPanel.Parent := Self;
  FMainPanel.Align := alClient;
  FMainPanel.BevelOuter := bvNone;
  FMainPanel.BorderSpacing.Right := 6;

  // Top bar
  FPnlTopBar := TPanel.Create(Self);
  FPnlTopBar.Parent := FMainPanel;
  FPnlTopBar.Align := alTop; FPnlTopBar.Height := 38; FPnlTopBar.BorderSpacing.Bottom := 6; FPnlTopBar.BevelOuter := bvNone;

  FBtnRunStop := TButton.Create(Self);
  FBtnRunStop.Parent := FPnlTopBar; FBtnRunStop.Left := 2; FBtnRunStop.Top := 5; FBtnRunStop.Width := 82; FBtnRunStop.Height := 28;
  FBtnRunStop.OnClick := @OnRunStopClick;

  FBtnSingle := TButton.Create(Self);
  FBtnSingle.Parent := FPnlTopBar; FBtnSingle.Left := 88; FBtnSingle.Top := 5; FBtnSingle.Width := 60; FBtnSingle.Height := 28;
  FBtnSingle.Caption := 'Single'; FBtnSingle.OnClick := @OnSingleClick;

  FLblStatPill := TLabel.Create(Self);
  FLblStatPill.Parent := FPnlTopBar; FLblStatPill.Left := 160; FLblStatPill.Top := 11;
  FLblStatPill.Font.Name := 'Consolas'; FLblStatPill.Font.Style := [fsBold];

  // Protocol panel
  FPnlProt := TPanel.Create(Self);
  FPnlProt.Parent := FMainPanel;
  FPnlProt.Align := alTop; FPnlProt.Height := 230; FPnlProt.BorderSpacing.Bottom := 8; FPnlProt.BevelOuter := bvLowered;

  with TLabel.Create(Self) do
  begin
    Parent := FPnlProt; Left := 12; Top := 8; Caption := 'Protocol'; Font.Style := [fsBold]; Tag := 999;
  end;

  FBtnDecOff := TButton.Create(Self);
  FBtnDecOff.Parent := FPnlProt; FBtnDecOff.Caption := 'Off';
  FBtnDecOff.Left := FPnlProt.Width - 72; FBtnDecOff.Top := 4; FBtnDecOff.Width := 60; FBtnDecOff.Height := 24;
  FBtnDecOff.Anchors := [akRight, akTop]; FBtnDecOff.OnClick := @OnDecOffClick;

  FLblProtNote := TLabel.Create(Self);
  FLblProtNote.Parent := FPnlProt; FLblProtNote.Left := 12; FLblProtNote.Top := 88;
  FLblProtNote.Font.Size := 8;

  FPnlSettings := TPanel.Create(Self);
  FPnlSettings.Parent := FPnlProt;
  FPnlSettings.Left := 10; FPnlSettings.Top := 106;
  FPnlSettings.Width := FPnlProt.Width - 20; FPnlSettings.Height := 116;
  FPnlSettings.Anchors := [akLeft, akTop, akRight, akBottom];
  FPnlSettings.BevelOuter := bvNone;

  FLblSettingErr := TLabel.Create(Self);
  FLblSettingErr.Parent := FPnlProt; FLblSettingErr.Left := 12; FLblSettingErr.Top := 208;
  FLblSettingErr.Font.Size := 8;

  // Events panel
  FPnlEvents := TPanel.Create(Self);
  FPnlEvents.Parent := FMainPanel;
  FPnlEvents.Align := alClient;
  FPnlEvents.BevelOuter := bvLowered;

  EvHdr := TPanel.Create(Self);
  EvHdr.Parent := FPnlEvents; EvHdr.Align := alTop; EvHdr.Height := 36; EvHdr.BevelOuter := bvNone;

  FLblEventsTitle := TLabel.Create(Self);
  FLblEventsTitle.Parent := EvHdr; FLblEventsTitle.Left := 12; FLblEventsTitle.Top := 10;
  FLblEventsTitle.Font.Style := [fsBold]; FLblEventsTitle.Caption := 'Events';

  FEdFilter := TEdit.Create(Self);
  FEdFilter.Parent := EvHdr; FEdFilter.Left := EvHdr.Width - 360; FEdFilter.Top := 6; FEdFilter.Width := 160;
  FEdFilter.Anchors := [akRight, akTop]; FEdFilter.TextHint := 'Filter...';
  FEdFilter.OnChange := @OnFilterChanged;

  FChkFlagged := TCheckBox.Create(Self);
  FChkFlagged.Parent := EvHdr; FChkFlagged.Caption := 'Flagged';
  FChkFlagged.Left := EvHdr.Width - 190; FChkFlagged.Top := 8; FChkFlagged.Width := 84;
  FChkFlagged.Anchors := [akRight, akTop]; FChkFlagged.OnClick := @OnFilterChanged;

  FBtnExportCsv := TButton.Create(Self);
  FBtnExportCsv.Parent := EvHdr; FBtnExportCsv.Caption := 'CSV';
  FBtnExportCsv.Left := EvHdr.Width - 94; FBtnExportCsv.Top := 5; FBtnExportCsv.Width := 82; FBtnExportCsv.Height := 26;
  FBtnExportCsv.Anchors := [akRight, akTop]; FBtnExportCsv.OnClick := @OnExportCsvClick;

  FLblEventsMsg := TLabel.Create(Self);
  FLblEventsMsg.Parent := FPnlEvents; FLblEventsMsg.Align := alTop; FLblEventsMsg.Height := 22;
  FLblEventsMsg.BorderSpacing.Left := 12;

  FLvEvents := TListView.Create(Self);
  FLvEvents.Parent := FPnlEvents; FLvEvents.Align := alClient;
  FLvEvents.ViewStyle := vsReport; FLvEvents.RowSelect := True; FLvEvents.ReadOnly := True;
  Col := FLvEvents.Columns.Add; Col.Caption := 'Time'; Col.Width := 92;
  Col := FLvEvents.Columns.Add; Col.Caption := 'Kind'; Col.Width := 110;
  Col := FLvEvents.Columns.Add; Col.Caption := 'ID'; Col.Width := 74;
  Col := FLvEvents.Columns.Add; Col.Caption := 'Hex'; Col.Width := 120;
  Col := FLvEvents.Columns.Add; Col.Caption := 'ASCII'; Col.Width := 90;
  Col := FLvEvents.Columns.Add; Col.Caption := 'Flags'; Col.Width := 90;
  Col := FLvEvents.Columns.Add; Col.Caption := 'Details'; Col.Width := 180;

  // Sidebar
  FPnlCh12 := TPanel.Create(Self);
  FPnlCh12.Parent := FSideScroll; FPnlCh12.Align := alTop; FPnlCh12.Top := 0; FPnlCh12.Height := 78;
  FPnlCh12.BorderSpacing.Bottom := 8; FPnlCh12.BevelOuter := bvLowered;
  for Ch := 0 to 1 do
  begin
    with TLabel.Create(Self) do
    begin
      Parent := FPnlCh12; Left := 12; Top := 10 + Ch * 34;
      Caption := 'CH' + IntToStr(Ch + 1); Font.Style := [fsBold]; Tag := 100 + Ch;
    end;
    FBtnChOn[Ch] := TButton.Create(Self);
    FBtnChOn[Ch].Parent := FPnlCh12; FBtnChOn[Ch].Tag := Ch;
    FBtnChOn[Ch].Left := 70; FBtnChOn[Ch].Top := 6 + Ch * 34; FBtnChOn[Ch].Width := 54; FBtnChOn[Ch].Height := 24;
    FBtnChOn[Ch].OnClick := @OnChOnClick;

    FBtnChDc[Ch] := TButton.Create(Self);
    FBtnChDc[Ch].Parent := FPnlCh12; FBtnChDc[Ch].Tag := Ch; FBtnChDc[Ch].Caption := 'DC';
    FBtnChDc[Ch].Left := 178; FBtnChDc[Ch].Top := 6 + Ch * 34; FBtnChDc[Ch].Width := 52; FBtnChDc[Ch].Height := 24;
    FBtnChDc[Ch].OnClick := @OnChCoupClick;

    FBtnChAc[Ch] := TButton.Create(Self);
    FBtnChAc[Ch].Parent := FPnlCh12; FBtnChAc[Ch].Tag := Ch + 10; FBtnChAc[Ch].Caption := 'AC';
    FBtnChAc[Ch].Left := 236; FBtnChAc[Ch].Top := 6 + Ch * 34; FBtnChAc[Ch].Width := 52; FBtnChAc[Ch].Height := 24;
    FBtnChAc[Ch].OnClick := @OnChCoupClick;
  end;

  FPnlHor := TPanel.Create(Self);
  FPnlHor.Parent := FSideScroll; FPnlHor.Align := alTop; FPnlHor.Top := 100; FPnlHor.Height := 112;
  FPnlHor.BevelOuter := bvLowered;
  with TLabel.Create(Self) do
  begin
    Parent := FPnlHor; Left := 10; Top := 6; Caption := 'Horizontal'; Font.Style := [fsBold]; Tag := 999;
  end;
  FLblTbVal := TLabel.Create(Self);
  FLblTbVal.Parent := FPnlHor; FLblTbVal.Left := 12; FLblTbVal.Top := 32; FLblTbVal.Font.Name := 'Consolas';
  FBtnTbMinus := TButton.Create(Self);
  FBtnTbMinus.Parent := FPnlHor; FBtnTbMinus.Caption := '‹'; FBtnTbMinus.Tag := -1;
  FBtnTbMinus.Left := 218; FBtnTbMinus.Top := 28; FBtnTbMinus.Width := 32; FBtnTbMinus.Height := 24;
  FBtnTbMinus.OnClick := @OnTbStep;
  FBtnTbPlus := TButton.Create(Self);
  FBtnTbPlus.Parent := FPnlHor; FBtnTbPlus.Caption := '›'; FBtnTbPlus.Tag := 1;
  FBtnTbPlus.Left := 254; FBtnTbPlus.Top := 28; FBtnTbPlus.Width := 32; FBtnTbPlus.Height := 24;
  FBtnTbPlus.OnClick := @OnTbStep;
  FTbHoff := TTrackBar.Create(Self);
  FTbHoff.Parent := FPnlHor; FTbHoff.Left := 10; FTbHoff.Top := 68; FTbHoff.Width := 280;
  FTbHoff.Min := -50; FTbHoff.Max := 50; FTbHoff.TickStyle := tsNone;
  FTbHoff.OnChange := @OnHoffChange;

  RebuildProtocolButtons('0.23.7');
end;

procedure TFrameScopeDecode.RebuildProtocolButtons(const Fw: string);
var
  Prots: TStringArray;
  I, X, Y: Integer;
  Def: TDecProtocolDef;
begin
  for I := 0 to High(FProtBtns) do FProtBtns[I].Free;
  Prots := DecAvailableProtocols(Fw);
  SetLength(FProtBtns, Length(Prots));
  X := 12; Y := 30;
  for I := 0 to High(Prots) do
  begin
    FindDecProtocol(Prots[I], Def);
    FProtBtns[I] := TButton.Create(Self);
    FProtBtns[I].Parent := FPnlProt;
    FProtBtns[I].Caption := Def.LabelStr;
    FProtBtns[I].Hint := Prots[I];
    FProtBtns[I].Tag := I;
    FProtBtns[I].Left := X; FProtBtns[I].Top := Y;
    FProtBtns[I].Width := 88; FProtBtns[I].Height := 24;
    FProtBtns[I].OnClick := @OnProtBtnClick;
    Inc(X, 92);
    if X + 88 > 680 then begin X := 12; Inc(Y, 28); end;
  end;
end;

procedure TFrameScopeDecode.RebuildSettingsFields(const Setup: TDecSetup);
var
  Keys: array[0..31] of TDecKey;
  Count, I, Col, Row, X, Y, J: Integer;
  K: TDecKey;
  F: TDecFieldDef;
  PDef: TDecProtocolDef;
  LblStr: string;
  Cb: TComboBox;
  Ed: TEdit;
  KeysStr: string;
begin
  DecActiveFields(Setup.Prot, Setup, Keys, Count);
  KeysStr := Setup.Prot + ':';
  for I := 0 to Count - 1 do KeysStr := KeysStr + IntToStr(Ord(Keys[I])) + ',';
  if KeysStr = FLastRenderedFieldsKey then
  begin
    // Update control values in place
    for I := 0 to FSettingCount - 1 do
    begin
      K := FSettingKeys[I];
      F := DecFields[K];
      if FSettingEdits[I] is TComboBox then
      begin
        Cb := TComboBox(FSettingEdits[I]);
        for J := 0 to High(F.Options) do
          if F.Options[J].Id = Setup.StrVals[K] then Cb.ItemIndex := J;
      end
      else if FSettingEdits[I] is TEdit then
      begin
        Ed := TEdit(FSettingEdits[I]);
        if not Ed.Focused then
        begin
          case F.Kind of
            dfkVolt: Ed.Text := FormatFloat('0.000', Setup.NumVals[K], InvariantFS) + ' V';
            dfkTime: Ed.Text := FmtTime(Setup.NumVals[K]);
            dfkPct: Ed.Text := FormatFloat('0.0', Setup.NumVals[K], InvariantFS) + ' %';
            else Ed.Text := IntToStr(Round(Setup.NumVals[K]));
          end;
        end;
      end;
    end;
    Exit;
  end;

  FLastRenderedFieldsKey := KeysStr;
  while FPnlSettings.ControlCount > 0 do
    FPnlSettings.Controls[0].Free;
  FSettingCount := 0;

  if Setup.Prot = 'OFF' then Exit;
  FindDecProtocol(Setup.Prot, PDef);
  for I := 0 to Min(15, Count - 1) do
  begin
    K := Keys[I];
    F := DecFields[K];
    if (K = dkSrc) and (PDef.SrcLabelOverride <> '') then LblStr := PDef.SrcLabelOverride
    else LblStr := F.LabelStr;
    Col := I mod 3;
    Row := I div 3;
    X := 4 + Col * 226;
    Y := Row * 28;
    with TLabel.Create(FPnlSettings) do
    begin
      Parent := FPnlSettings; Left := X; Top := Y + 4; Caption := LblStr + ':'; Font.Color := FPal.Muted;
    end;
    if F.Kind = dfkChoice then
    begin
      Cb := TComboBox.Create(FPnlSettings);
      Cb.Parent := FPnlSettings; Cb.Style := csDropDownList;
      Cb.Left := X + 106; Cb.Top := Y; Cb.Width := 112; Cb.Tag := Ord(K);
      for J := 0 to High(F.Options) do
      begin
        Cb.Items.Add(F.Options[J].LabelStr);
        if F.Options[J].Id = Setup.StrVals[K] then Cb.ItemIndex := J;
      end;
      Cb.OnChange := @OnSettingComboChange;
      FSettingEdits[FSettingCount] := Cb;
    end
    else
    begin
      Ed := TEdit.Create(FPnlSettings);
      Ed.Parent := FPnlSettings;
      Ed.Left := X + 106; Ed.Top := Y; Ed.Width := 112; Ed.Tag := Ord(K);
      Ed.Color := FPal.Canvas; Ed.Font.Color := FPal.Fg;
      case F.Kind of
        dfkVolt: Ed.Text := FormatFloat('0.000', Setup.NumVals[K], InvariantFS) + ' V';
        dfkTime: Ed.Text := FmtTime(Setup.NumVals[K]);
        dfkPct: Ed.Text := FormatFloat('0.0', Setup.NumVals[K], InvariantFS) + ' %';
        else Ed.Text := IntToStr(Round(Setup.NumVals[K]));
      end;
      Ed.OnEditingDone := @OnSettingEditDone;
      FSettingEdits[FSettingCount] := Ed;
    end;
    FSettingKeys[FSettingCount] := K;
    Inc(FSettingCount);
  end;
  FPnlProt.Height := Max(120, 128 + ((Count + 2) div 3) * 28);
end;

procedure TFrameScopeDecode.ApplyTheme(const Pal: TThemePalette);
  procedure PaintP(P: TPanel);
  var I: Integer;
  begin
    P.Color := Pal.Panel; P.Font.Color := Pal.Fg;
    for I := 0 to P.ControlCount - 1 do
    begin
      if P.Controls[I] is TLabel then
      begin
        if TLabel(P.Controls[I]).Tag = 999 then TLabel(P.Controls[I]).Font.Color := Pal.Muted
        else if TLabel(P.Controls[I]).Tag = 100 then TLabel(P.Controls[I]).Font.Color := Pal.Ch[0]
        else if TLabel(P.Controls[I]).Tag = 101 then TLabel(P.Controls[I]).Font.Color := Pal.Ch[1]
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
  PaintP(FPnlProt);
  PaintP(FPnlEvents);
  PaintP(FPnlCh12);
  PaintP(FPnlHor);
  FLvEvents.Color := Pal.Canvas;
  FLvEvents.Font.Color := Pal.Fg;
  FLblSettingErr.Font.Color := Pal.Danger;
end;

procedure TFrameScopeDecode.UpdateFromSnapshot(const S: TUiSnapshot);
var
  V022: Boolean;
  Ch, I, ShownCnt: Integer;
  FilterKey, MsgTxt: string;
  Ev: TDecEvent;
  Item: TListItem;
begin
  FLastSnap := S;
  FUpdatingUi := True;
  try
    if S.ScopeStatus.Stat = 'STOP' then FBtnRunStop.Caption := 'Stopped' else FBtnRunStop.Caption := 'Running';
    if S.Scope.Sweep = swSING then FBtnSingle.Font.Style := [fsBold] else FBtnSingle.Font.Style := [];
    FLblStatPill.Caption := S.ScopeStatus.Stat;

    for Ch := 0 to 1 do
    begin
      if S.Scope.Ch[Ch].On then FBtnChOn[Ch].Caption := 'ON' else FBtnChOn[Ch].Caption := 'OFF';
      FBtnChOn[Ch].Enabled := not (S.Scope.Ch[Ch].On and (not S.Scope.Ch[1 - Ch].On));
      if S.Scope.Ch[Ch].Coup = cpDC then begin FBtnChDc[Ch].Font.Style := [fsBold]; FBtnChAc[Ch].Font.Style := []; end
      else begin FBtnChDc[Ch].Font.Style := []; FBtnChAc[Ch].Font.Style := [fsBold]; end;
      FBtnChDc[Ch].Enabled := S.Scope.Ch[Ch].On;
      FBtnChAc[Ch].Enabled := S.Scope.Ch[Ch].On;
    end;
    FLblTbVal.Caption := 'Time/div: ' + FmtTime(TIMEBASES[S.Scope.Tb]);
    FBtnTbMinus.Enabled := S.Scope.Tb > 0;
    FBtnTbPlus.Enabled := S.Scope.Tb < High(TIMEBASES);
    FTbHoff.Position := Max(-50, Min(50, Round((S.Scope.Hoff / TIMEBASES[S.Scope.Tb]) * 10.0)));

    V022 := FwHas(S.Idn.Fw, 'v022');
    FPnlProt.Visible := V022;
    if V022 then
    begin
      FBtnDecOff.Visible := (S.DecSetup.Prot <> 'OFF') or (S.Decoder.Known and S.Decoder.IsOn);
      for I := 0 to High(FProtBtns) do
        if FProtBtns[I].Hint = S.DecSetup.Prot then FProtBtns[I].Font.Style := [fsBold]
        else FProtBtns[I].Font.Style := [];
      if not S.Decoder.Known then FLblProtNote.Caption := 'Reading the decoder...'
      else if S.Decoder.OffAtMeter and (S.DecSetup.Prot = 'OFF') then FLblProtNote.Caption := 'The decoder was turned off at the meter.'
      else if S.DecSetup.Prot = 'OFF' then FLblProtNote.Caption := 'Choose a protocol to start decoding.'
      else FLblProtNote.Caption := '';
      RebuildSettingsFields(S.DecSetup);
    end;

    // Events
    MsgTxt := '';
    if not S.Decoder.Known then MsgTxt := 'Reading the decoder...'
    else if not S.Decoder.IsOn then MsgTxt := 'Decoder is off.'
    else if not S.Decoder.Res.Valid then MsgTxt := 'Waiting for a decoded capture.'
    else if S.Decoder.Res.Status <> 'done' then MsgTxt := DecStatusText(S.Decoder.Res.Status)
    else if not S.Decoder.Table.Valid then MsgTxt := 'Reading events...'
    else if Length(S.Decoder.Table.Events) = 0 then MsgTxt := 'No events in this capture.';

    FLblEventsMsg.Visible := MsgTxt <> '';
    FLblEventsMsg.Caption := MsgTxt;

    FBtnExportCsv.Enabled := S.Decoder.Table.Valid and (Length(S.Decoder.Table.Events) > 0);
    FilterKey := FEdFilter.Text + '|' + BoolToStr(FChkFlagged.Checked, True);

    if (S.Decoder.Table.Valid and ((S.Decoder.Table.Revision <> FLastTableRev) or (FilterKey <> FLastFilterKey))) or
       ((not S.Decoder.Table.Valid) and (FLvEvents.Items.Count > 0)) then
    begin
      if not S.Decoder.Table.Valid then
      begin
        FLvEvents.Items.Clear;
        FLastTableRev := -1;
        FLblEventsTitle.Caption := 'Events';
      end
      else
      begin
        FLastTableRev := S.Decoder.Table.Revision;
        FLastFilterKey := FilterKey;
        ShownCnt := 0;
        FLvEvents.Items.BeginUpdate;
        try
          FLvEvents.Items.Clear;
          for I := 0 to Min(2000, High(S.Decoder.Table.Events)) do
          begin
            Ev := S.Decoder.Table.Events[I];
            if not DecMatch(Ev, FEdFilter.Text, FChkFlagged.Checked) then Continue;
            Inc(ShownCnt);
            Item := FLvEvents.Items.Add;
            Item.Caption := FmtTime(Ev.StartS);
            Item.SubItems.Add(Ev.Kind);
            Item.SubItems.Add(Ev.IdHex);
            Item.SubItems.Add(Ev.DataHex);
            Item.SubItems.Add(Ev.DataAscii);
            Item.SubItems.Add(Ev.Flags);
            Item.SubItems.Add(Ev.Extra);
          end;
        finally
          FLvEvents.Items.EndUpdate;
        end;
        if S.Decoder.Res.Valid then
          FLblEventsTitle.Caption := Format('Events · %s · %d shown (%d total)', [S.Decoder.Res.Protocol, ShownCnt, Length(S.Decoder.Table.Events)]);
      end;
    end;
  finally
    FUpdatingUi := False;
  end;
end;

procedure TFrameScopeDecode.OnRunStopClick(Sender: TObject);
begin
  if FLastSnap.ScopeStatus.Stat = 'STOP' then FCtrl.ScopeRunAsync else FCtrl.ScopeStopAsync;
end;

procedure TFrameScopeDecode.OnSingleClick(Sender: TObject); begin FCtrl.ScopeSingleAsync; end;

procedure TFrameScopeDecode.OnProtBtnClick(Sender: TObject);
var Setup: TDecSetup;
begin
  Setup := FLastSnap.DecSetup;
  Setup.Prot := TButton(Sender).Hint;
  FLblSettingErr.Caption := '';
  FCtrl.PatchDec(Setup);
end;

procedure TFrameScopeDecode.OnDecOffClick(Sender: TObject);
var Setup: TDecSetup;
begin
  Setup := FLastSnap.DecSetup;
  Setup.Prot := 'OFF';
  FLblSettingErr.Caption := '';
  FCtrl.PatchDec(Setup);
end;

procedure TFrameScopeDecode.OnSettingComboChange(Sender: TObject);
var
  Cb: TComboBox;
  K: TDecKey;
  Setup: TDecSetup;
begin
  if FUpdatingUi then Exit;
  Cb := Sender as TComboBox;
  if Cb.ItemIndex < 0 then Exit;
  K := TDecKey(Cb.Tag);
  Setup := FLastSnap.DecSetup;
  Setup.StrVals[K] := DecFields[K].Options[Cb.ItemIndex].Id;
  FLblSettingErr.Caption := '';
  FCtrl.PatchDec(Setup);
end;

procedure TFrameScopeDecode.OnSettingEditDone(Sender: TObject);
var
  Ed: TEdit;
  K: TDecKey;
  F: TDecFieldDef;
  UnitStr, Err: string;
  V: Double;
  Setup: TDecSetup;
begin
  if FUpdatingUi then Exit;
  Ed := Sender as TEdit;
  K := TDecKey(Ed.Tag);
  F := DecFields[K];
  case F.Kind of
    dfkVolt: UnitStr := 'V';
    dfkTime: UnitStr := 's';
    dfkPct: UnitStr := '%';
    else UnitStr := '';
  end;
  if not ParseSI(Ed.Text, UnitStr, V) then
  begin
    FLblSettingErr.Caption := Format('"%s" is not a number', [Trim(Ed.Text)]);
    Exit;
  end;
  Err := DecRefusal(K, V, FLastSnap.DecSetup);
  if Err <> '' then
  begin
    FLblSettingErr.Caption := Err;
    Exit;
  end;
  FLblSettingErr.Caption := '';
  Setup := FLastSnap.DecSetup;
  Setup.NumVals[K] := V;
  FCtrl.PatchDec(Setup);
end;

procedure TFrameScopeDecode.OnFilterChanged(Sender: TObject);
begin
  if not FUpdatingUi then UpdateFromSnapshot(FLastSnap);
end;

procedure TFrameScopeDecode.OnExportCsvClick(Sender: TObject);
var Dlg: TSaveDialog;
begin
  Dlg := TSaveDialog.Create(Self);
  try
    Dlg.Filter := 'CSV (*.csv)|*.csv';
    Dlg.DefaultExt := 'csv';
    Dlg.FileName := Format('decode-%s-%d.csv', [FLastSnap.DecSetup.Prot, NowUnixMs]);
    if Dlg.Execute then FCtrl.ExportDecCsv(Dlg.FileName);
  finally
    Dlg.Free;
  end;
end;

procedure TFrameScopeDecode.OnChOnClick(Sender: TObject);
var Ch: Integer; S: TScopeCfg;
begin
  Ch := TButton(Sender).Tag; S := FLastSnap.Scope;
  S.Ch[Ch].On := not S.Ch[Ch].On;
  FCtrl.PatchScope(S);
end;

procedure TFrameScopeDecode.OnChCoupClick(Sender: TObject);
var TagVal, Ch: Integer; S: TScopeCfg;
begin
  TagVal := TButton(Sender).Tag; Ch := TagVal mod 10; S := FLastSnap.Scope;
  if TagVal >= 10 then S.Ch[Ch].Coup := cpAC else S.Ch[Ch].Coup := cpDC;
  FCtrl.PatchScope(S);
end;

procedure TFrameScopeDecode.OnTbStep(Sender: TObject);
var S: TScopeCfg;
begin
  S := FLastSnap.Scope;
  S.Tb := Max(0, Min(High(TIMEBASES), S.Tb + TButton(Sender).Tag));
  FCtrl.PatchScope(S);
end;

procedure TFrameScopeDecode.OnHoffChange(Sender: TObject);
var S: TScopeCfg;
begin
  if FUpdatingUi then Exit;
  S := FLastSnap.Scope;
  S.Hoff := (FTbHoff.Position / 10.0) * TIMEBASES[S.Tb];
  FCtrl.PatchScope(S);
end;

end.
