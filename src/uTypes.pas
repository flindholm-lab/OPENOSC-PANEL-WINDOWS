unit uTypes;

{$mode objfpc}{$H+}{$MINFPCONSTPREC 64}

interface

uses
  SysUtils, Classes, Types, Math;

type
  TDoubleArray = array of Double;
  TMode = (mdDmm, mdScope, mdGen, mdBode);
  TProfile = (prDS1052, prXDM1041);
  TWorkspace = (wsLive, wsTest, wsTrace, wsDecoder, wsOutput, wsSweep);
  TLinkKind = (lkUsb, lkWifi);
  TLinkState = (lsDisconnected, lsConnecting, lsConnected, lsSwitching, lsReconnecting);
  TModel = (mdlZT703S, mdlZT706S);

  TDmmFunc = (
    dfVDC, dfVAC, dfMVDC, dfMVAC,
    dfADC, dfAAC, dfMADC, dfMAAC,
    dfRES, dfCONT, dfDIOD, dfCAP, dfTEMP
  );
  THoldMode = (hmMAN, hmDEL, hmSTAB, hmAUTO);
  TTcType = (tcK, tcB, tcE, tcJ, tcN, tcR, tcS, tcT); // tcK = meter native K

  TShape = (shSIN, shSQU, shTRI, shHALF, shPOS, shRAMP);
  TGenProf = (gpDED, gpLOW, gpHIGH, gpCUST);
  TGenDrive = (gdFACT, gdPWM);

  TTrigType = (ttEDGE, ttPULS, ttRUNT, ttSLOP, ttVID);
  TTrigWhen = (twANY, twLESS, twGRE, twINS, twOUTS);
  TTrigSlope = (tsPOS, tsNEG);
  TSweepMode = (swAUTO, swNORM, swSING);
  TCoupling = (cpDC, cpAC);
  TInterleaveMode = (imOFF, imON, imAUTO);

  TCursorMode = (cmOFF, cmT, cmV, cmTV);
  TFftWindow = (fwRECT, fwHANN, fwHAMM, fwBLACK);
  TFftScale = (fsDBV, fsDBFS, fsLIN);
  TFftSpan = (fspAUTO, fspFULL);
  TXyStyle = (xyDots, xyLines);
  TThemeChoice = (thSystem, thDark, thCarbon, thDatasheet, thFrontPanel);
  TResolvedTheme = (rtDark, rtCarbon, rtDatasheet, rtFrontPanel);

  TTestFunc = (tfRES, tfDIOD, tfCAP);
  TTolMode = (tmPercent, tmAbsolute);
  TTestPhase = (tpNone, tpSettling, tpStable);
  TTestVerdict = (tvPASS, tvFAIL);

  TVoltWarn = record
    Active: Boolean;
    HasMeter: Boolean;
    DC: Integer;
    AC: Integer;
  end;

  TSignalState = record
    HasDbm: Boolean;
    Dbm: Double;
    Warn: Boolean;
    Hidden: Boolean;
    Good: Integer;
  end;

  TChannelCfg = record
    On: Boolean;
    Coup: TCoupling;
    Probe: Integer;
    VdivMv: Integer;
    OffsetDiv: Double;
  end;

  TScopeTrigCfg = record
    TrigType: TTrigType;
    Src: Integer; // 1 or 2
    Slope: TTrigSlope;
    Level: Double;
    Nrej: Boolean;
    Pos: Double; // 0..100 %
    WhenCond: TTrigWhen;
    TLow: Double;
    TUpp: Double;
    LvLow: Double;
    LvHigh: Double;
  end;

  TScopeCfg = record
    Sweep: TSweepMode;
    Ch: array[0..1] of TChannelCfg;
    Tb: Integer; // index into TIMEBASES
    Hoff: Double;
    Trig: TScopeTrigCfg;
    MDepth: Integer;
    Roll: Boolean;
    Interleave: TInterleaveMode;
  end;

  TInterleaveStatus = record
    Valid: Boolean;
    Active: Boolean;
    Blockers: Integer;
  end;

  TCaptureProg = record
    Active: Boolean;
    Seq: Double;
    SinceMs: Int64;
  end;

  TScopeStatus = record
    Stat: string;
    Srate: Double;
    LastSweep: TSweepMode;
    Fcnt: array[0..1] of Double;
    Qual: string;
    Interleave: TInterleaveStatus;
    Capture: TCaptureProg;
  end;

  TDmmCfg = record
    Func: TDmmFunc;
    Auto: Boolean;
    RangeIdx: Integer;
    Hold: Boolean;
    HoldMode: THoldMode;
    Rel: Boolean;
    HasCj: Boolean;
    Cj: Double;
    HasTcType: Boolean;
    TcType: TTcType; // when HasTcType, tcK means null/K, else B..T
  end;

  TDmmReading = record
    Valid: Boolean;
    V: Double;
    HasV: Boolean;
    Over: Boolean;
    Blank: Boolean;
    HasSec: Boolean;
    Sec: Double;
    Seq: Integer;
    Func: TDmmFunc;
    HasTc: Boolean;
    Tc: TTcType;
  end;

  TRecordedMeta = record
    Valid: Boolean;
    Func: TDmmFunc;
    Fahrenheit: Boolean;
    HasRangeMax: Boolean;
    RangeMax: Double;
    HasTc: Boolean;
    Tc: TTcType;
  end;

  TLogCond = record
    Enabled: Boolean;
    Above: Boolean;
    V: Double;
  end;

  TLogTrig = record
    Key: string;
    StartCond: TLogCond;
    StopCond: TLogCond;
    RepeatMode: Boolean;
  end;

  TGenCfg = record
    Shape: TShape;
    Freq: Double;
    Duty: Double;
    Prof: TGenProf;
    Low: Integer;
    High: Integer;
    Drive: TGenDrive;
    Amp: Double;
    OutOn: Boolean;
    Startup: Boolean;
  end;

  TBodePt = record
    F: Double;
    Db: Double;
    Ph: Double;
  end;
  TBodePtArray = array of TBodePt;

  TBodeCfg = record
    StartHz: Double;
    StopHz: Double;
    Custom: Boolean;
    Ppd: Integer;
    Count: Integer;
    Running: Boolean;
    Stopping: Boolean;
    Progress: Double;
    HasAt: Boolean;
    AtHz: Double;
    Points: TBodePtArray;
  end;

  TDecFieldKind = (dfkChoice, dfkInt, dfkVolt, dfkTime, dfkPct);

  TDecOpt = record
    Id: string;
    LabelStr: string;
  end;

  TDecKey = (
    dkSrc, dkBaud, dkBits, dkPar, dkStop, dkOrder, dkPol,
    dkRs232Thr, dkRs485Src, dkRs485Pol, dkRs485Thr,
    dkI2cSda, dkSpiSclk, dkSpiMode, dkSpiBits, dkSpiOrder, dkSpiWord, dkSpiPause, dkSpiPoint,
    dkLinBaud, dkLinChk,
    dkCanSrc, dkCanRate, dkCanSamp, dkFdRate, dkFdSamp, dkCanThr,
    dkThr1, dkThr2, dkHystMode, dkHyst
  );

  TDecFieldDef = record
    Key: TDecKey;
    LabelStr: string;
    Path: string;
    Kind: TDecFieldKind;
    MinVal: Double;
    MaxVal: Double;
    DefNum: Double;
    DefStr: string;
    Options: array of TDecOpt;
  end;

  TDecProtocolDef = record
    Id: string;
    LabelStr: string;
    FwReq: string; // 'v022' or 'v023'
    LinesMode: string; // 'src', 'both', 'rs485', 'can', 'none'
    Fields: array of TDecKey;
    SrcLabelOverride: string;
  end;

  TDecSetup = record
    Prot: string; // 'OFF' or protocol id
    StrVals: array[TDecKey] of string;
    NumVals: array[TDecKey] of Double;
  end;

  TDecRes = record
    Valid: Boolean;
    Status: string;
    Protocol: string;
    Events: Integer;
    Lost: Integer;
    Dropped: Integer;
    Hash: string;
    Revision: Integer;
  end;

  TDecEvent = record
    StartS: Double;
    Kind: string;
    IdHex: string;
    DataHex: string;
    DataAscii: string;
    Flags: string;
    Extra: string; // preformatted key=val ...
  end;
  TDecEventArray = array of TDecEvent;

  TDecTable = record
    Valid: Boolean;
    Revision: Integer;
    Events: TDecEventArray;
    Csv: string;
  end;

  TDecoderState = record
    Known: Boolean;
    IsOn: Boolean;
    Res: TDecRes;
    Table: TDecTable;
    OffAtMeter: Boolean;
  end;

  TTestRef = record
    RefStr: string;
    TolStr: string;
    Mode: TTolMode;
  end;

  TTestRow = record
    TimeUnixMs: Int64;
    Func: TTestFunc;
    V: Double;
    RefVal: Double;
    TolStr: string;
    Verdict: TTestVerdict;
    Dev: Double;
  end;
  TTestRowArray = array of TTestRow;

  TTestState = record
    Refs: array[TTestFunc] of TTestRef;
    Rows: TTestRowArray;
    Captured: Integer;
    Dropped: Integer;
    Sound: Boolean;
    Phase: TTestPhase;
  end;

  TIdnInfo = record
    Valid: Boolean;
    Model: string;
    Serial: string;
    Fw: string;
  end;

  TFolderKind = (fkScreenshots, fkLogs, fkCaptures, fkDecode, fkFra);

  TDeviceFile = record
    Name: string;
    Bytes: Int64;
  end;
  TDeviceFileArray = array of TDeviceFile;

  TDmmScale = record
    Divisor: Double;
    UnitStr: string;
    Dp: Integer;
    Lsd: Double;
  end;

const
  OPENOSC_VID = $0483;
  OPENOSC_PID = $572A;

  FW_MIN = '0.21.4';
  FW_DACCAP = '0.21.8';
  FW_DESKTOP = '0.21.9';
  FW_QUALTRIG = '0.21.19';
  FW_V022 = '0.22.12';
  FW_V023 = '0.23.7';

  SWITCH_MS = 760;
  RECONNECT_MS = 5000;
  WIFI_RECONNECT_MS = 35000;

  TIMEBASES: array[0..28] of Double = (
    10e-9, 25e-9, 50e-9, 100e-9, 250e-9, 500e-9,
    1e-6, 2e-6, 5e-6, 10e-6, 20e-6, 50e-6, 100e-6, 200e-6, 500e-6,
    1e-3, 2e-3, 5e-3, 10e-3, 20e-3, 50e-3, 100e-3, 200e-3, 500e-3,
    1.0, 2.0, 5.0, 10.0, 20.0
  );
  XY_TB_MAX = 21; // index of 100e-3

  VDIV_MV: array[0..10] of Integer = (20, 40, 50, 100, 200, 500, 1000, 2000, 2500, 5000, 10000);
  PROBES_V021: array[0..6] of Integer = (1, 10, 50, 100, 500, 1000, 10000);
  PROBES_V022: array[0..8] of Integer = (1, 10, 20, 50, 100, 200, 500, 1000, 10000);
  MEM_DEPTHS: array[0..3] of Integer = (65536, 131072, 262144, 524288);

  BODE_STARTS: array[0..3] of Integer = (1, 10, 100, 1000);
  BODE_PPD: array[0..3] of Integer = (5, 10, 20, 50);
  BODE_COUNTS: array[0..3] of Integer = (25, 50, 100, 200);
  BODE_MIN_HZ = 1.0;
  BODE_MIN_SPAN = 1.01;

  TREND_WINDOWS: array[0..4] of Integer = (10, 60, 600, 3600, 0);
  MEAS_MAX = 8;

  SHAPE_IDS: array[TShape] of string = ('SIN', 'SQU', 'TRI', 'HALF', 'POS', 'RAMP');
  SHAPE_LABELS: array[TShape] of string = ('Sine', 'Square', 'Triangle', 'Half sine', 'Positive sine', 'Ramp');
  SHAPE_CMDS: array[TShape] of string = ('SINusoid', 'SQUare', 'TRIangle', 'HALF', 'POSitive', 'RAMP');

  DMM_FUNC_IDS: array[TDmmFunc] of string = (
    'VDC', 'VAC', 'MVDC', 'MVAC', 'ADC', 'AAC', 'MADC', 'MAAC', 'RES', 'CONT', 'DIOD', 'CAP', 'TEMP'
  );
  DMM_FUNC_LABELS: array[TDmmFunc] of string = (
    'DC Voltage', 'AC Voltage', 'DC Millivolts', 'AC Millivolts',
    'DC Current', 'AC Current', 'DC Milliamps', 'AC Milliamps',
    'Resistance', 'Continuity', 'Diode', 'Capacitance', 'Temperature'
  );
  DMM_FUNC_SHORTS: array[TDmmFunc] of string = (
    'V=', 'V~', 'mV=', 'mV~', 'A=', 'A~', 'mA=', 'mA~', 'Ohm', 'Cont', 'Diode', 'Cap', '°C'
  );
  DMM_FUNC_BASES: array[TDmmFunc] of string = (
    'V', 'V', 'V', 'V', 'A', 'A', 'A', 'A', 'Ω', 'Ω', 'V', 'F', '°C'
  );
  DMM_FUNC_DP: array[TDmmFunc] of Integer = (
    -1, -1, -1, -1, -1, -1, -1, -1, -1, 2, 3, -1, 1
  );

  HOLD_MODE_IDS: array[THoldMode] of string = ('MAN', 'DEL', 'STAB', 'AUTO');
  HOLD_MODE_LABELS: array[THoldMode] of string = ('Manual', 'Delay', 'Stable', 'Auto');

  TC_IDS: array[TTcType] of string = ('K', 'B', 'E', 'J', 'N', 'R', 'S', 'T');

  TRIG_TYPE_IDS: array[TTrigType] of string = ('EDGE', 'PULS', 'RUNT', 'SLOP', 'VID');
  TRIG_TYPE_LABELS: array[TTrigType] of string = ('Edge', 'Pulse', 'Runt', 'Rise/fall', 'Video');
  TRIG_WHEN_IDS: array[TTrigWhen] of string = ('ANY', 'LESS', 'GRE', 'INS', 'OUTS');
  TRIG_WHEN_LABELS: array[TTrigWhen] of string = ('Any', '< max', '> min', 'Inside', 'Outside');

  FOLDER_NAMES: array[TFolderKind] of string = ('SCREENSHOTS', 'LOGS', 'CAPTURES', 'DECODE', 'FRA');

  HALVED_NOTE = 'Generator on: scope max sample rate is halved while it runs (the DAC shares the bus with the capture).';

var
  DecFields: array[TDecKey] of TDecFieldDef;
  DecProtocols: array of TDecProtocolDef;

function ProfileOf(M: TMode; out P: TProfile): Boolean;
function LinkLabel(K: TLinkKind): string;
function ReconnectTimeoutMs(K: TLinkKind): Integer;
function FwAtLeast(const Fw, MinVer: string): Boolean;
function FwHas(const Fw, Feature: string): Boolean;
function CapsModel(const Reply: string; out Mdl: TModel): Boolean;
function ModelCounts(M: TModel): Integer;
function ModelHasLevels(M: TModel): Boolean;
function ModelHasAmp(M: TModel): Boolean;
function ModelMinHz(M: TModel): Double;
function GenMaxHz(M: TModel; S: TShape; const Fw: string): Double;
function AmpLimit(S: TShape; Hz: Double): Double;
function GenHalvesScope(M: TModel; const G: TGenCfg): Boolean;
function BodeMaxHz(M: TModel; Volts: Double; const Fw: string): Double;
function BodeTimebase(F: Double): Double;
function BodeEta(const Plan: array of Double; M: TModel; Via: TLinkKind): Double;
function BodeSlow(F: Double): Boolean;
function BodeRangeError(StartHz, StopHz: Double): string;
procedure BodeSweepPlan(StartHz, StopHz: Double; Custom: Boolean; Ppd, Count: Integer; MaxHz: Double; out Plan: TDoubleArray);

function VDiv(const C: TChannelCfg): Double;
function IsBandTrig(T: TTrigType): Boolean;
function DecidesHigh(T: TTrigType; Slope: TTrigSlope): Boolean;
function InterleaveBlockersText(Bits: Integer): string;

function DmmBase(Func: TDmmFunc; Fahrenheit: Boolean): string;
function DmmLabel(Func: TDmmFunc; HasTc: Boolean; Tc: TTcType): string;
function ScaleFor(RefVal: Double; const Base: string): TDmmScale;
function DmmScale(Func: TDmmFunc; RangeMax: Double; HasRangeMax, Fahrenheit: Boolean): TDmmScale;
procedure DmmLimits(Func: TDmmFunc; HasTop: Boolean; TopRange: Double; Counts: Integer;
  HasTc: Boolean; Tc: TTcType; Fahrenheit, Rel: Boolean; out Lo, Hi: Double);
function HazardCheck(Func: TDmmFunc; HasV: Boolean; V: Double; Over, TopRange: Boolean;
  const MeterWarn: TVoltWarn; Showing: Boolean): string;

function RssiOf(const Reply: string; Kind: TLinkKind; out Dbm: Double): Boolean;
function SignalQuality(Dbm: Double): string;
function SignalText(Dbm: Double): string;
procedure NextSignal(var S: TSignalState; HasDbm: Boolean; Dbm, Ms: Double);
function SignalWarning(const S: TSignalState; Kind: TLinkKind): string;

function DefaultDecSetup: TDecSetup;
function FindDecProtocol(const Id: string; out Def: TDecProtocolDef): Boolean;
function DecAvailableProtocols(const Fw: string): TStringArray;
procedure DecReadFields(const P: TDecProtocolDef; out Keys: array of TDecKey; out Count: Integer);
procedure DecActiveFields(const Prot: string; const Setup: TDecSetup; out Keys: array of TDecKey; out Count: Integer);
function DecRefusal(K: TDecKey; V: Double; const Cur: TDecSetup): string;
function DecArg(K: TDecKey; const Setup: TDecSetup): string;
function DecParseValue(K: TDecKey; const Reply: string; var Setup: TDecSetup): Boolean;

function BlockedHeader(const Line: string): Boolean;

implementation

uses
  uFormat, uThermocouple;

function ProfileOf(M: TMode; out P: TProfile): Boolean;
begin
  case M of
    mdDmm: begin P := prXDM1041; Result := True; end;
    mdScope, mdBode: begin P := prDS1052; Result := True; end;
    else Result := False;
  end;
end;

function LinkLabel(K: TLinkKind): string;
begin
  if K = lkUsb then Result := 'USB' else Result := 'Wi-Fi';
end;

function ReconnectTimeoutMs(K: TLinkKind): Integer;
begin
  if K = lkWifi then Result := WIFI_RECONNECT_MS else Result := RECONNECT_MS;
end;

procedure ExtractNums(const S: string; out Nums: array of Integer; out Count: Integer);
var
  I, Cur: Integer;
  InNum: Boolean;
begin
  Count := 0;
  Cur := 0;
  InNum := False;
  for I := 1 to Length(S) do
  begin
    if (S[I] >= '0') and (S[I] <= '9') then
    begin
      Cur := Cur * 10 + (Ord(S[I]) - Ord('0'));
      InNum := True;
    end
    else if InNum then
    begin
      if Count <= High(Nums) then
      begin
        Nums[Count] := Cur;
        Inc(Count);
      end;
      Cur := 0;
      InNum := False;
    end;
  end;
  if InNum and (Count <= High(Nums)) then
  begin
    Nums[Count] := Cur;
    Inc(Count);
  end;
end;

function FwAtLeast(const Fw, MinVer: string): Boolean;
var
  A, B: array[0..7] of Integer;
  CA, CB, I, VA, VB: Integer;
begin
  ExtractNums(Fw, A, CA);
  ExtractNums(MinVer, B, CB);
  for I := 0 to CB - 1 do
  begin
    if I < CA then VA := A[I] else VA := -1;
    VB := B[I];
    if VA <> VB then
    begin
      Result := VA > VB;
      Exit;
    end;
  end;
  Result := True;
end;

function FwHas(const Fw, Feature: string): Boolean;
var
  MinStr: string;
begin
  if not FwAtLeast(Fw, FW_MIN) then
  begin
    Result := False;
    Exit;
  end;
  if Feature = 'min' then MinStr := FW_MIN
  else if Feature = 'dacCap' then MinStr := FW_DACCAP
  else if Feature = 'desktop' then MinStr := FW_DESKTOP
  else if Feature = 'qualTrig' then MinStr := FW_QUALTRIG
  else if Feature = 'v022' then MinStr := FW_V022
  else if Feature = 'v023' then MinStr := FW_V023
  else MinStr := '999.0.0';
  Result := FwAtLeast(Fw, MinStr);
end;

function CapsModel(const Reply: string; out Mdl: TModel): Boolean;
var
  Parts: TStringArray;
  I: Integer;
  Val: string;
begin
  Result := False;
  Parts := Reply.Split([',']);
  for I := 0 to High(Parts) do
  begin
    if Parts[I].StartsWith('MODEL=') then
    begin
      Val := Trim(Copy(Parts[I], 7, MaxInt));
      if Val = 'ZT703S' then begin Mdl := mdlZT703S; Exit(True); end;
      if Val = 'ZT706S' then begin Mdl := mdlZT706S; Exit(True); end;
    end;
  end;
end;

function ModelCounts(M: TModel): Integer;
begin
  if M = mdlZT703S then Result := 25000 else Result := 66000;
end;

function ModelHasLevels(M: TModel): Boolean;
begin
  Result := M = mdlZT703S;
end;

function ModelHasAmp(M: TModel): Boolean;
begin
  Result := M = mdlZT706S;
end;

function ModelMinHz(M: TModel): Double;
begin
  if M = mdlZT703S then Result := 0.001 else Result := 1.0;
end;

function GenMaxHz(M: TModel; S: TShape; const Fw: string): Double;
const
  ZT703_MAX: array[TShape] of Double = (343999, 1000000, 100000, 129000, 294000, 100000);
  ZT706_MAX: array[TShape] of Double = (10000000, 2000000, 2000000, 2000000, 2000000, 200000);
  ZT703S_DAC_MAX = 223214.0;
begin
  if M = mdlZT706S then
    Result := ZT706_MAX[S]
  else
  begin
    Result := ZT703_MAX[S];
    if FwHas(Fw, 'dacCap') and ((S = shSIN) or (S = shPOS)) then
      if Result > ZT703S_DAC_MAX then Result := ZT703S_DAC_MAX;
  end;
end;

function AmpLimit(S: TShape; Hz: Double): Double;
begin
  case S of
    shSIN:
      if Hz < 1e6 then Result := 5.0
      else if Hz < 7e6 then Result := 4.0
      else if Hz < 10e6 then Result := 3.5
      else Result := 3.0;
    shTRI, shHALF, shPOS:
      if Hz < 1e6 then Result := 5.0 else Result := 4.0;
    shRAMP: Result := 4.0;
    else Result := 5.0;
  end;
end;

function SineMaxAt(Volts: Double): Double;
begin
  if Volts <= 3.0 then Result := 10e6
  else if Volts <= 3.5 then Result := 9.52e6
  else if Volts <= 4.0 then Result := 6.9e6
  else Result := 995e3;
end;

function GenHalvesScope(M: TModel; const G: TGenCfg): Boolean;
var
  Pwm: Boolean;
begin
  Pwm := (G.Shape = shSQU) and (G.Prof = gpDED) and ((G.Drive = gdPWM) or (G.Freq >= 1000));
  Result := (M = mdlZT703S) and G.OutOn and (not Pwm);
end;

function BodeMaxHz(M: TModel; Volts: Double; const Fw: string): Double;
begin
  Result := GenMaxHz(M, shSIN, Fw);
  if ModelHasAmp(M) then
    Result := Min(Result, SineMaxAt(Volts));
end;

function BodeTimebase(F: Double): Double;
var
  I: Integer;
begin
  for I := 0 to High(TIMEBASES) do
    if TIMEBASES[I] * 10 >= 4.0 / F then
      Exit(TIMEBASES[I]);
  Result := TIMEBASES[High(TIMEBASES)];
end;

function BodeEta(const Plan: array of Double; M: TModel; Via: TLinkKind): Double;
var
  I: Integer;
  F, R, Settle, Pt: Double;
begin
  Result := 0;
  for I := 0 to High(Plan) do
  begin
    F := Plan[I];
    R := 10.0 * BodeTimebase(F);
    Settle := Max(0.08, 5.0 / F);
    if Via = lkUsb then
      Pt := Max(0.5, Settle + 3.0 * (R + Min(R, 1.2)))
    else
      Pt := Settle + 2.5 * R + 0.2;
    if M = mdlZT706S then Pt := Pt + 0.6;
    Result := Result + Pt;
  end;
end;

function BodeSlow(F: Double): Boolean;
var
  S: string;
  V: Double;
begin
  S := FloatToStrF(F, ffGeneral, 6, 0, InvariantFS);
  V := StrToFloatDef(S, F, InvariantFS);
  Result := V <= 10.0;
end;

function BodeRangeError(StartHz, StopHz: Double): string;
begin
  if StartHz < BODE_MIN_HZ then
    Exit('Start can''t go below ' + FmtHz(BODE_MIN_HZ) + '.');
  if StartHz >= StopHz then
    Exit('Start (' + FmtHz(StartHz) + ') must be below Stop (' + FmtHz(StopHz) + ').');
  if StopHz < BODE_MIN_SPAN * StartHz then
    Exit('Stop must be at least 1 % above Start: ' + FmtHz(BODE_MIN_SPAN * StartHz) + ' or more.');
  Result := '';
end;

procedure LogSpace(StartHz, StopHz: Double; N: Integer; out Plan: TDoubleArray);
var
  I: Integer;
begin
  if N < 2 then N := 2;
  SetLength(Plan, N);
  for I := 0 to N - 1 do
    Plan[I] := StartHz * Power(StopHz / StartHz, I / (N - 1));
end;

procedure BodeSweepPlan(StartHz, StopHz: Double; Custom: Boolean; Ppd, Count: Integer; MaxHz: Double; out Plan: TDoubleArray);
var
  StopClamped: Double;
  N: Integer;
begin
  StopClamped := Min(StopHz, MaxHz);
  if Custom then
    LogSpace(StartHz, StopClamped, Count, Plan)
  else
  begin
    N := Max(2, Round(Log10(StopClamped / StartHz) * Ppd) + 1);
    LogSpace(StartHz, StopClamped, N, Plan);
  end;
end;

function VDiv(const C: TChannelCfg): Double;
begin
  Result := (C.VdivMv * C.Probe) / 1000.0;
end;

function IsBandTrig(T: TTrigType): Boolean;
begin
  Result := (T = ttRUNT) or (T = ttSLOP);
end;

function DecidesHigh(T: TTrigType; Slope: TTrigSlope): Boolean;
begin
  Result := (T = ttSLOP) = (Slope = tsPOS);
end;

function InterleaveBlockersText(Bits: Integer): string;
const
  NAMES: array[0..7] of string = (
    'board', 'performance profile', 'timebase', 'not CH1 alone',
    'Roll', 'internal capture', 'generator DAC', 'option off'
  );
var
  I: Integer;
begin
  Result := '';
  for I := 0 to 7 do
    if (Bits and (1 shl I)) <> 0 then
    begin
      if Result <> '' then Result := Result + ', ';
      Result := Result + NAMES[I];
    end;
end;

function DmmBase(Func: TDmmFunc; Fahrenheit: Boolean): string;
begin
  if Fahrenheit and (Func = dfTEMP) then Result := '°F'
  else Result := DMM_FUNC_BASES[Func];
end;

function DmmLabel(Func: TDmmFunc; HasTc: Boolean; Tc: TTcType): string;
begin
  Result := DMM_FUNC_LABELS[Func];
  if HasTc then Result := Result + ' (type ' + TC_IDS[Tc] + ')';
end;

function ScaleFor(RefVal: Double; const Base: string): TDmmScale;
const
  PREFIX_DIV: array[0..6] of Double = (1e6, 1e3, 1.0, 1e-3, 1e-6, 1e-9, 1e-12);
  PREFIX_STR: array[0..6] of string = ('M', 'k', '', 'm', 'µ', 'n', 'p');
var
  R, Divisor: Double;
  I, Digits, Dp: Integer;
  P: string;
begin
  R := Abs(RefVal);
  if R = 0 then R := 1.0;
  Divisor := PREFIX_DIV[6];
  P := PREFIX_STR[6];
  for I := 0 to 6 do
  begin
    if (R / PREFIX_DIV[I] >= 1.0) and not ((R = 1000.0) and (PREFIX_DIV[I] > 1.0)) then
    begin
      Divisor := PREFIX_DIV[I];
      P := PREFIX_STR[I];
      Break;
    end;
  end;
  if Base = 'F' then Digits := 4 else Digits := 5;
  if (Abs(R - 750.0) < 1e-6) or (Abs(R - 250e6) < 1.0) then
    Dp := 1
  else
    Dp := Max(0, Digits - 1 - Floor(Log10(R / Divisor) + 1e-9));
  Result.Divisor := Divisor;
  Result.UnitStr := P + Base;
  Result.Dp := Dp;
  Result.Lsd := Divisor * Power(10.0, -Dp);
end;

function DmmScale(Func: TDmmFunc; RangeMax: Double; HasRangeMax, Fahrenheit: Boolean): TDmmScale;
var
  Base: string;
  Dp: Integer;
  Ref: Double;
begin
  Base := DmmBase(Func, Fahrenheit);
  Dp := DMM_FUNC_DP[Func];
  if Dp < 0 then
  begin
    if HasRangeMax then Ref := RangeMax else Ref := 1.0;
    Result := ScaleFor(Ref, Base);
  end
  else
  begin
    Result.Divisor := 1.0;
    Result.UnitStr := Base;
    Result.Dp := Dp;
    Result.Lsd := Power(10.0, -Dp);
  end;
end;

procedure DmmLimits(Func: TDmmFunc; HasTop: Boolean; TopRange: Double; Counts: Integer;
  HasTc: Boolean; Tc: TTcType; Fahrenheit, Rel: Boolean; out Lo, Hi: Double);
var
  Top, C0, C1: Double;
begin
  if HasTop then Top := TopRange else Top := 1e30;
  if Func = dfTEMP then
  begin
    if HasTc then TcRange(Tc, C0, C1)
    else begin C0 := -270.0; C1 := 1372.0; end;
    if Fahrenheit then begin Lo := C0 * 1.8 + 32.0; Hi := C1 * 1.8 + 32.0; end
    else begin Lo := C0; Hi := C1; end;
  end
  else if Func = dfDIOD then
  begin
    Lo := 0.0; Hi := 3.3;
  end
  else if Func = dfCONT then
  begin
    Lo := 0.0; Hi := Counts / 100.0;
  end
  else
  begin
    if DMM_FUNC_IDS[Func].EndsWith('DC') then Lo := -Top else Lo := 0.0;
    Hi := Top;
  end;
  if Rel then
  begin
    C0 := Lo - Hi;
    C1 := Hi - Lo;
    Lo := C0;
    Hi := C1;
  end;
end;

function HazardCheck(Func: TDmmFunc; HasV: Boolean; V: Double; Over, TopRange: Boolean;
  const MeterWarn: TVoltWarn; Showing: Boolean): string;
var
  Limit: Integer;
  UnitKind: string;
  WarnOn, Live: Boolean;
  Thresh: Double;
begin
  Result := '';
  if (Func <> dfVDC) and (Func <> dfVAC) then Exit;
  if MeterWarn.HasMeter then
  begin
    WarnOn := MeterWarn.Active;
    if Func = dfVDC then Limit := MeterWarn.DC else Limit := MeterWarn.AC;
  end
  else
  begin
    WarnOn := True;
    if Func = dfVDC then Limit := 60 else Limit := 30;
  end;
  if Func = dfVDC then UnitKind := 'DC' else UnitKind := 'AC rms';
  if Showing then Thresh := 0.95 * Limit else Thresh := 1.0 * Limit;
  if MeterWarn.HasMeter then
    Live := HasV and (not Over) and WarnOn and (Abs(V) >= Thresh)
  else
    Live := HasV and (not Over) and WarnOn and (Abs(V) > Limit);
  if (Over and TopRange) or Live then
    Result := Format('Hazardous voltage: above %d V %s', [Limit, UnitKind]);
end;

function RssiOf(const Reply: string; Kind: TLinkKind; out Dbm: Double): Boolean;
var
  Parts: TStringArray;
  V: Double;
begin
  Result := False;
  Parts := Reply.Split([',']);
  if Length(Parts) = 0 then Exit;
  if not TryStrToFloat(Trim(Parts[0]), V, InvariantFS) then Exit;
  if not IsNan(V) and not IsInfinite(V) and (V <= 0) and (V > -128) then
  begin
    Dbm := V;
    Result := True;
  end;
end;

function SignalQuality(Dbm: Double): string;
begin
  if Dbm >= -60 then Result := 'Good'
  else if Dbm >= -75 then Result := 'Fair'
  else Result := 'Weak';
end;

function SignalText(Dbm: Double): string;
begin
  Result := Format('%.0f dBm (%s)', [Dbm, SignalQuality(Dbm)], InvariantFS);
end;

procedure NextSignal(var S: TSignalState; HasDbm: Boolean; Dbm, Ms: Double);
const
  SIGNAL_RISKY_DBM = -81.0;
  SIGNAL_STALL_MS = 1000.0;
  SIGNAL_CLEAR_POLLS = 2;
var
  Stalled: Boolean;
begin
  Stalled := not (Ms <= SIGNAL_STALL_MS);
  if HasDbm then
  begin
    S.HasDbm := True;
    S.Dbm := Dbm;
  end;
  if Stalled or (HasDbm and (Dbm <= SIGNAL_RISKY_DBM)) then
  begin
    S.Hidden := S.Warn and S.Hidden;
    S.Warn := True;
    S.Good := 0;
  end
  else
  begin
    Inc(S.Good);
    S.Warn := S.Warn and (S.Good < SIGNAL_CLEAR_POLLS);
    S.Hidden := S.Warn and S.Hidden;
  end;
end;

function SignalWarning(const S: TSignalState; Kind: TLinkKind): string;
begin
  if (not S.Warn) or S.Hidden or (Kind = lkUsb) then Exit('');
  Result := LinkLabel(Kind) + ' link unstable';
  if S.HasDbm then Result := Result + Format(' (%.0f dBm)', [S.Dbm], InvariantFS);
  Result := Result + ': the panel may freeze or drop. Move the meter closer to the router, or raise Wi-Fi TX power on the meter (Settings -> Wireless Module).';
end;

// ---- Protocol Decoder Definitions ----

procedure AddOpt(var Arr: array of TDecOpt);
begin
end;

function MakeOpt(const Id, Lbl: string): TDecOpt;
begin
  Result.Id := Id;
  Result.LabelStr := Lbl;
end;

procedure InitDecoderTables;
  procedure SetChoice(K: TDecKey; const Lbl, Path, Def: string; const Opts: array of TDecOpt);
  var I: Integer;
  begin
    DecFields[K].Key := K;
    DecFields[K].LabelStr := Lbl;
    DecFields[K].Path := Path;
    DecFields[K].Kind := dfkChoice;
    DecFields[K].DefStr := Def;
    SetLength(DecFields[K].Options, Length(Opts));
    for I := 0 to High(Opts) do DecFields[K].Options[I] := Opts[I];
  end;
  procedure SetNum(K: TDecKey; const Lbl, Path: string; Kind: TDecFieldKind; Mn, Mx, Def: Double);
  begin
    DecFields[K].Key := K;
    DecFields[K].LabelStr := Lbl;
    DecFields[K].Path := Path;
    DecFields[K].Kind := Kind;
    DecFields[K].MinVal := Mn;
    DecFields[K].MaxVal := Mx;
    DecFields[K].DefNum := Def;
  end;
  procedure AddProt(const Id, Lbl, Fw, Lines: string; const Flds: array of TDecKey; const SrcOv: string = '');
  var N, I: Integer;
  begin
    N := Length(DecProtocols);
    SetLength(DecProtocols, N + 1);
    DecProtocols[N].Id := Id;
    DecProtocols[N].LabelStr := Lbl;
    DecProtocols[N].FwReq := Fw;
    DecProtocols[N].LinesMode := Lines;
    DecProtocols[N].SrcLabelOverride := SrcOv;
    SetLength(DecProtocols[N].Fields, Length(Flds));
    for I := 0 to High(Flds) do DecProtocols[N].Fields[I] := Flds[I];
  end;
var
  Chans, OrderOpt, IdleOpt: array of TDecOpt;
  SpiBitsOpts: array of TDecOpt;
  I: Integer;
begin
  Chans := [MakeOpt('CHAN1', 'CH1'), MakeOpt('CHAN2', 'CH2')];
  OrderOpt := [MakeOpt('LSBF', 'LSB first'), MakeOpt('MSBF', 'MSB first')];
  IdleOpt := [MakeOpt('NORM', 'Idle high'), MakeOpt('INV', 'Idle low')];

  SetChoice(dkSrc, 'Source', 'DEC:UART:SOUR', 'CHAN1', Chans);
  SetNum(dkBaud, 'Baud', 'DEC:UART:BAUD', dfkInt, 50, 20000000, 115200);
  SetChoice(dkBits, 'Data bits', 'DEC:UART:BITS', '8', [
    MakeOpt('5', '5'), MakeOpt('6', '6'), MakeOpt('7', '7'), MakeOpt('8', '8'), MakeOpt('9', '9')
  ]);
  SetChoice(dkPar, 'Parity', 'DEC:UART:PAR', 'NONE', [
    MakeOpt('NONE', 'None'), MakeOpt('EVEN', 'Even'), MakeOpt('ODD', 'Odd'), MakeOpt('MARK', 'Mark'), MakeOpt('SPAC', 'Space')
  ]);
  SetChoice(dkStop, 'Stop bits', 'DEC:UART:STOP', '1', [
    MakeOpt('1', '1'), MakeOpt('1.5', '1.5'), MakeOpt('2', '2')
  ]);
  SetChoice(dkOrder, 'Bit order', 'DEC:UART:BITO', 'LSBF', OrderOpt);
  SetChoice(dkPol, 'Polarity', 'DEC:UART:POL', 'NORM', IdleOpt);

  SetNum(dkRs232Thr, 'Threshold', 'DEC:RS232:THR', dfkVolt, -25, 25, 0);
  SetChoice(dkRs485Src, 'Source', 'DEC:RS485:SOUR', 'DIFF', [
    MakeOpt('DIFF', 'CH1 - CH2'), MakeOpt('CHAN1', 'RO on CH1'), MakeOpt('CHAN2', 'RO on CH2')
  ]);
  SetChoice(dkRs485Pol, 'Polarity', 'DEC:RS485:POL', 'NORM', IdleOpt);
  SetNum(dkRs485Thr, 'Threshold CH1 - CH2', 'DEC:RS485:THR', dfkVolt, -400, 400, 0);

  SetChoice(dkI2cSda, 'SDA', 'DEC:I2C:SDA', 'CHAN1', Chans);
  SetChoice(dkSpiSclk, 'Clock', 'DEC:SPI:SCLK', 'CHAN2', Chans);
  SetChoice(dkSpiMode, 'Mode', 'DEC:SPI:MODE', '0', [
    MakeOpt('0', '0'), MakeOpt('1', '1'), MakeOpt('2', '2'), MakeOpt('3', '3')
  ]);
  SetLength(SpiBitsOpts, 13);
  for I := 0 to 12 do SpiBitsOpts[I] := MakeOpt(IntToStr(I + 4), IntToStr(I + 4));
  SetChoice(dkSpiBits, 'Bits a word', 'DEC:SPI:BITS', '8', SpiBitsOpts);
  SetChoice(dkSpiOrder, 'Bit order', 'DEC:SPI:BITO', 'MSBF', OrderOpt);
  SetChoice(dkSpiWord, 'Word starts', 'DEC:SPI:WORD', 'PAUS', [
    MakeOpt('PAUS', 'After a pause'), MakeOpt('MAN', 'At a point')
  ]);
  SetNum(dkSpiPause, 'Pause', 'DEC:SPI:PAUS', dfkTime, 1e-9, 0.1, 10e-6);
  SetNum(dkSpiPoint, 'First word at point', 'DEC:SPI:POIN', dfkInt, 0, 2147483647, 0);

  SetNum(dkLinBaud, 'Baud', 'DEC:LIN:BAUD', dfkInt, 50, 20000000, 19200);
  SetChoice(dkLinChk, 'Checksum', 'DEC:LIN:CHEC', 'ENH', [
    MakeOpt('CLAS', 'Classic'), MakeOpt('ENH', 'Enhanced')
  ]);

  SetChoice(dkCanSrc, 'Source', 'DEC:CAN:SOUR', 'CHAN1', [
    MakeOpt('CHAN1', 'RXD on CH1'), MakeOpt('CHAN2', 'RXD on CH2'), MakeOpt('DIFF', 'CANH - CANL')
  ]);
  SetNum(dkCanRate, 'Bit rate', 'DEC:CAN:BITR', dfkInt, 5000, 1000000, 500000);
  SetNum(dkCanSamp, 'Sample point %', 'DEC:CAN:SAMP', dfkPct, 10, 90, 75);
  SetNum(dkFdRate, 'FD data rate', 'DEC:CAN:FD:BITR', dfkInt, 5000, 10000000, 2000000);
  SetNum(dkFdSamp, 'FD sample point %', 'DEC:CAN:FD:SAMP', dfkPct, 10, 90, 75);
  SetNum(dkCanThr, 'Threshold CANH - CANL', 'DEC:CAN:THR', dfkVolt, -400, 400, 0.7);

  SetNum(dkThr1, 'CH1 threshold', 'DEC:THR:CHAN1', dfkVolt, -400, 400, 1.65);
  SetNum(dkThr2, 'CH2 threshold', 'DEC:THR:CHAN2', dfkVolt, -400, 400, 1.65);
  SetChoice(dkHystMode, 'Hysteresis', 'DEC:HYST:MODE', 'AUTO', [
    MakeOpt('AUTO', 'Auto'), MakeOpt('MAN', 'Manual')
  ]);
  SetNum(dkHyst, 'Hysteresis band', 'DEC:HYST', dfkVolt, 0, 100, 0.2);

  AddProt('UART', 'UART', 'v022', 'src', [dkSrc, dkBaud, dkBits, dkPar, dkStop, dkOrder, dkPol]);
  AddProt('I2C', 'I2C', 'v022', 'both', [dkI2cSda]);
  AddProt('SPI', 'SPI', 'v022', 'both', [dkSpiSclk, dkSpiMode, dkSpiBits, dkSpiOrder, dkSpiWord, dkSpiPause, dkSpiPoint]);
  AddProt('LIN', 'LIN', 'v022', 'src', [dkSrc, dkLinBaud, dkLinChk]);
  AddProt('CAN', 'CAN / CAN FD', 'v022', 'can', [dkCanSrc, dkCanRate, dkCanSamp, dkFdRate, dkFdSamp, dkCanThr]);
  AddProt('RS232', 'RS-232', 'v022', 'none', [dkSrc, dkBaud, dkBits, dkPar, dkStop, dkOrder, dkRs232Thr]);
  AddProt('RS485', 'RS-485 / 422', 'v022', 'rs485', [dkRs485Src, dkRs485Pol, dkRs485Thr, dkBaud, dkBits, dkPar, dkStop, dkOrder]);
  AddProt('DMX512', 'DMX512', 'v022', 'rs485', [dkRs485Src, dkRs485Pol, dkRs485Thr]);
  AddProt('ONEWIRE', '1-Wire', 'v023', 'src', [dkSrc]);
  AddProt('MODBUS', 'Modbus RTU', 'v023', 'rs485', [dkRs485Src, dkRs485Pol, dkRs485Thr, dkBaud, dkPar, dkStop]);
  AddProt('WS2812', 'WS2812', 'v023', 'src', [dkSrc]);
  AddProt('IR', 'IR (NEC)', 'v023', 'src', [dkSrc]);
  AddProt('MDIO', 'MDIO', 'v023', 'both', [dkSrc], 'MDC');
end;

function DefaultDecSetup: TDecSetup;
var
  K: TDecKey;
begin
  Result.Prot := 'OFF';
  for K := Low(TDecKey) to High(TDecKey) do
  begin
    Result.StrVals[K] := DecFields[K].DefStr;
    Result.NumVals[K] := DecFields[K].DefNum;
  end;
end;

function FindDecProtocol(const Id: string; out Def: TDecProtocolDef): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(DecProtocols) do
    if DecProtocols[I].Id = Id then
    begin
      Def := DecProtocols[I];
      Exit(True);
    end;
  Result := False;
end;

function DecAvailableProtocols(const Fw: string): TStringArray;
var
  I, N: Integer;
begin
  SetLength(Result, Length(DecProtocols));
  N := 0;
  for I := 0 to High(DecProtocols) do
    if FwHas(Fw, DecProtocols[I].FwReq) then
    begin
      Result[N] := DecProtocols[I].Id;
      Inc(N);
    end;
  SetLength(Result, N);
end;

procedure DecReadFields(const P: TDecProtocolDef; out Keys: array of TDecKey; out Count: Integer);
var
  I: Integer;
begin
  Count := 0;
  for I := 0 to High(P.Fields) do
  begin
    Keys[Count] := P.Fields[I];
    Inc(Count);
  end;
  Keys[Count] := dkThr1; Inc(Count);
  Keys[Count] := dkThr2; Inc(Count);
  Keys[Count] := dkHystMode; Inc(Count);
  Keys[Count] := dkHyst; Inc(Count);
end;

procedure DecActiveFields(const Prot: string; const Setup: TDecSetup; out Keys: array of TDecKey; out Count: Integer);
var
  P: TDecProtocolDef;
  I: Integer;
  K: TDecKey;
  Skip: Boolean;
  SrcStr: string;
begin
  Count := 0;
  if not FindDecProtocol(Prot, P) then Exit;
  for I := 0 to High(P.Fields) do
  begin
    K := P.Fields[I];
    Skip := ((K = dkRs485Thr) and (Setup.StrVals[dkRs485Src] <> 'DIFF')) or
            ((K = dkCanThr) and (Setup.StrVals[dkCanSrc] <> 'DIFF')) or
            ((K = dkSpiPause) and (Setup.StrVals[dkSpiWord] <> 'PAUS')) or
            ((K = dkSpiPoint) and (Setup.StrVals[dkSpiWord] <> 'MAN'));
    if not Skip then
    begin
      Keys[Count] := K;
      Inc(Count);
    end;
  end;
  if P.LinesMode = 'both' then
  begin
    Keys[Count] := dkThr1; Inc(Count);
    Keys[Count] := dkThr2; Inc(Count);
  end
  else if P.LinesMode <> 'none' then
  begin
    if P.LinesMode = 'src' then SrcStr := Setup.StrVals[dkSrc]
    else if P.LinesMode = 'rs485' then SrcStr := Setup.StrVals[dkRs485Src]
    else if P.LinesMode = 'can' then SrcStr := Setup.StrVals[dkCanSrc]
    else SrcStr := '';
    if SrcStr = 'CHAN1' then begin Keys[Count] := dkThr1; Inc(Count); end
    else if SrcStr = 'CHAN2' then begin Keys[Count] := dkThr2; Inc(Count); end;
  end;
  Keys[Count] := dkHystMode; Inc(Count);
  if Setup.StrVals[dkHystMode] = 'MAN' then
  begin
    Keys[Count] := dkHyst;
    Inc(Count);
  end;
end;

function DecRefusal(K: TDecKey; V: Double; const Cur: TDecSetup): string;
const
  DEC_STEP: array[TDecFieldKind] of Double = (0, 1.0, 1e-3, 1e-9, 0.1);
  DEC_UNIT: array[TDecFieldKind] of string = ('', '', ' V', ' s', ' %');
var
  F: TDecFieldDef;
  Steps: Double;
begin
  Result := '';
  F := DecFields[K];
  if F.Kind = dfkChoice then Exit;
  if IsNan(V) or IsInfinite(V) or (V < F.MinVal) or (V > F.MaxVal) then
    Exit(Format('%s: %g%s to %g%s', [F.LabelStr, F.MinVal, DEC_UNIT[F.Kind], F.MaxVal, DEC_UNIT[F.Kind]], InvariantFS));
  Steps := V / DEC_STEP[F.Kind];
  if Abs(Steps - Round(Steps)) > 1e-6 * Max(1.0, Abs(Steps)) then
    Exit(Format('%s: in steps of %g%s', [F.LabelStr, DEC_STEP[F.Kind], DEC_UNIT[F.Kind]], InvariantFS));
  if (K = dkFdRate) and (V < Cur.NumVals[dkCanRate]) then
    Exit(Format('The FD data rate can''t be below the bit rate (%.0f)', [Cur.NumVals[dkCanRate]], InvariantFS));
  if (K = dkCanRate) and (V > Cur.NumVals[dkFdRate]) then
    Exit(Format('The bit rate can''t be above the FD data rate (%.0f): raise that first', [Cur.NumVals[dkFdRate]], InvariantFS));
end;

function DecArg(K: TDecKey; const Setup: TDecSetup): string;
var
  F: TDecFieldDef;
  V: Double;
begin
  F := DecFields[K];
  if F.Kind = dfkChoice then Exit(Setup.StrVals[K]);
  V := Setup.NumVals[K];
  case F.Kind of
    dfkTime: Result := IntToStr(Round(V * 1e9)) + 'NS';
    dfkInt: Result := IntToStr(Round(V));
    dfkVolt: Result := FormatFloat('0.000', V, InvariantFS);
    dfkPct: Result := FormatFloat('0.0', V, InvariantFS);
    else Result := '';
  end;
end;

function DecParseValue(K: TDecKey; const Reply: string; var Setup: TDecSetup): Boolean;
var
  F: TDecFieldDef;
  U: string;
  I: Integer;
  V: Double;
begin
  Result := False;
  F := DecFields[K];
  if F.Kind = dfkChoice then
  begin
    U := UpperCase(Trim(Reply));
    for I := 0 to High(F.Options) do
      if F.Options[I].Id = U then
      begin
        Setup.StrVals[K] := U;
        Exit(True);
      end;
  end
  else
  begin
    if TryStrToFloat(Trim(Reply), V, InvariantFS) and not IsNan(V) and not IsInfinite(V) then
    begin
      Setup.NumVals[K] := V;
      Exit(True);
    end;
  end;
end;

// ---- SCPI blockedHeader safety guard ----

function IsScpiWord(const Actual, Pattern: string): Boolean;
var
  ShortLen, I: Integer;
begin
  ShortLen := Length(Pattern);
  for I := Length(Pattern) downto 1 do
  begin
    if (Pattern[I] >= 'a') and (Pattern[I] <= 'z') then
      Dec(ShortLen)
    else
      Break;
  end;
  Result := (Length(Actual) >= ShortLen) and (Length(Actual) <= Length(Pattern)) and
            UpperCase(Pattern).StartsWith(UpperCase(Actual));
end;

function BlockedHeader(const Line: string): Boolean;
var
  Clean, TextLine, Part, Cmd, Own, Header, Path, A, B: string;
  Lines: TStringArray;
  I, J, StartPos, ColonPos: Integer;
  QuoteChar: Char;
  Root: Boolean;
begin
  Result := False;
  Clean := StringReplace(Line, #13, '', [rfReplaceAll]);
  Lines := Clean.Split([#10]);
  for I := 0 to High(Lines) do
  begin
    TextLine := Lines[I];
    Path := '';
    J := 1;
    while J <= Length(TextLine) do
    begin
      StartPos := J;
      QuoteChar := #0;
      while J <= Length(TextLine) do
      begin
        if QuoteChar <> #0 then
        begin
          if TextLine[J] = QuoteChar then QuoteChar := #0;
        end
        else
        begin
          if (TextLine[J] = '"') or (TextLine[J] = '''') then QuoteChar := TextLine[J]
          else if TextLine[J] = ';' then Break;
        end;
        Inc(J);
      end;
      Part := Trim(Copy(TextLine, StartPos, J - StartPos));
      if J <= Length(TextLine) then Inc(J); // skip ';'
      if Part = '' then Continue;
      Root := Part[1] = ':';
      if Root then Cmd := Copy(Part, 2, MaxInt) else Cmd := Part;
      // first token before space or tab
      Own := Cmd;
      for ColonPos := 1 to Length(Cmd) do
        if (Cmd[ColonPos] = ' ') or (Cmd[ColonPos] = #9) then
        begin
          Own := Copy(Cmd, 1, ColonPos - 1);
          Break;
        end;
      if Own.EndsWith('?') then Own := Copy(Own, 1, Length(Own) - 1);
      if Own.StartsWith('*') then Continue;
      if Root then Header := Own else Header := Path + Own;
      ColonPos := LastDelimiter(':', Header);
      if ColonPos > 0 then Path := Copy(Header, 1, ColonPos) else Path := '';
      ColonPos := Pos(':', Header);
      if ColonPos > 0 then
      begin
        A := Copy(Header, 1, ColonPos - 1);
        B := Copy(Header, ColonPos + 1, MaxInt);
        // If there is a third node, only take up to next colon
        ColonPos := Pos(':', B);
        if ColonPos > 0 then B := Copy(B, 1, ColonPos - 1);
      end
      else
      begin
        A := Header;
        B := '';
      end;
      if (IsScpiWord(A, 'MMEMory') and IsScpiWord(B, 'UPLoad')) or
         (IsScpiWord(A, 'SYSTem') and IsScpiWord(B, 'RECovery')) then
        Exit(True);
    end;
  end;
end;

initialization
  InitDecoderTables;

end.
