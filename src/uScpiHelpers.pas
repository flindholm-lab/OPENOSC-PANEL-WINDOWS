unit uScpiHelpers;

{$mode objfpc}{$H+}{$MINFPCONSTPREC 64}

interface

uses
  SysUtils, Classes, Math, zstream, uTypes, uFormat, uDsp;

type
  TPre = record
    FmtType: Integer;
    Points: Integer;
    Xinc: Double;
    Xorig: Double;
    Yinc: Double;
    Zero: Double;
    Yref: Double;
  end;

  TScreenWin = record
    First: Integer;
    EndIdx: Integer;
    StartPos: Double;
    Len: Double;
  end;

  TSavedBodeScope = record
    Tb, Hoff, Src, Slope, Lev, Nrej, Pos, Mdep, Roll, IntMode: string;
    D1, C1, P1, S1, O1: string;
    D2, C2, P2, S2, O2: string;
    Swe, Stat, Mode: string;
  end;

function NearestInList(const List: array of Double; V: Double): Double;
function NearestIntInList(const List: array of Integer; V: Double): Integer;
function NearestIdxInList(const List: array of Double; V: Double): Integer;
function ScpiOn(const S: string): Boolean;
function ScpiOnOff(V: Boolean): string;
function ScpiFinite(const S: string; Fallback: Double): Double;

// DMM helpers
function DmmDiff(const A, B: TDmmCfg; V022: Boolean): TStringArray;
function ToMeterCmds(const Lines: array of string; V022: Boolean): TStringArray;
function FuncFromDevice(const S: string; const Ranges: array of Double; out F: TDmmFunc): Boolean;
function DmmFuncById(Id: Integer; out F: TDmmFunc): Boolean;

// Gen helpers
function GenDiff(const A, B: TGenCfg; Mdl: TModel): TStringArray;

// Scope helpers
function ScopeDiff(const A, B: TScopeCfg; Qual: Boolean): TStringArray;
function TrigDiff(const T, U: TScopeTrigCfg; Qual: Boolean): TStringArray;
function ParsePre(const Text: string; out Pre: TPre; out ErrMsg: string): Boolean;
function ToFrame(Ch, Seq: Integer; const P: TPre; const Bin: TBytes): TFrame;
function ParseFrame(const Bin: TBytes; out Frames: TFrameArray; out ErrMsg: string): Boolean;
function CalcScreenWindow(Samples: Integer; Interval, Origin0: Double; const S: TScopeCfg): TScreenWin;
function ParseMeas(const Text: string; out M: TMeas): Boolean;
function ScopeCsv(const Got: TFrameArray): string;

// Bode helpers
function SweepScopeCmds(Qual: Boolean): TStringArray;
function BodePointCmds(F, Tb, LastTb: Double; HasLastTb: Boolean): TStringArray;
function ScopeRestoreCmds(const S: TSavedBodeScope): TStringArray;
function GenRestoreCmds(const G: TGenCfg; Mdl: TModel; const Fw: string): TStringArray;
procedure RerangeFrames(const Frames: TFrameArray; const VDivArr: array of Double;
  const ProbeArr: array of Integer; out NextVDiv: TDoubleArray);

// Decoder helpers
function DecDiff(const A, B: TDecSetup): TStringArray;
function ParseDecRes(const Text: string): TDecRes;
function ParseDecCsv(const Csv: string): TDecEventArray;
function DecDetails(const Extra: string): string;
function DecMatch(const E: TDecEvent; const Query: string; FlaggedOnly: Boolean): Boolean;

// Gzip helper
function GunzipBytes(const Compressed: TBytes; out Plain: TBytes; out ErrMsg: string): Boolean;

implementation

function NearestInList(const List: array of Double; V: Double): Double;
var
  I: Integer;
  Best, BestDist, D: Double;
begin
  if Length(List) = 0 then Exit(V);
  Best := List[0];
  BestDist := Abs(Ln(Max(1e-30, List[0] / Max(1e-30, V))));
  for I := 1 to High(List) do
  begin
    D := Abs(Ln(Max(1e-30, List[I] / Max(1e-30, V))));
    if D < BestDist then
    begin
      BestDist := D;
      Best := List[I];
    end;
  end;
  Result := Best;
end;

function NearestIntInList(const List: array of Integer; V: Double): Integer;
var
  I: Integer;
  Best: Integer;
  BestDist, D: Double;
begin
  if Length(List) = 0 then Exit(Round(V));
  Best := List[0];
  BestDist := Abs(Ln(Max(1e-30, Double(List[0]) / Max(1e-30, V))));
  for I := 1 to High(List) do
  begin
    D := Abs(Ln(Max(1e-30, Double(List[I]) / Max(1e-30, V))));
    if D < BestDist then
    begin
      BestDist := D;
      Best := List[I];
    end;
  end;
  Result := Best;
end;

function NearestIdxInList(const List: array of Double; V: Double): Integer;
var
  I: Integer;
  BestDist, D: Double;
begin
  Result := 0;
  if Length(List) = 0 then Exit;
  BestDist := Abs(Ln(Max(1e-30, List[0] / Max(1e-30, V))));
  for I := 1 to High(List) do
  begin
    D := Abs(Ln(Max(1e-30, List[I] / Max(1e-30, V))));
    if D < BestDist then
    begin
      BestDist := D;
      Result := I;
    end;
  end;
end;

function ScpiOn(const S: string): Boolean;
var
  T: string;
begin
  T := UpperCase(Trim(S));
  Result := (T = '1') or (T = 'ON');
end;

function ScpiOnOff(V: Boolean): string;
begin
  if V then Result := 'ON' else Result := 'OFF';
end;

function ScpiFinite(const S: string; Fallback: Double): Double;
var
  V: Double;
begin
  if TryStrToFloat(Trim(S), V, InvariantFS) and (not IsNan(V)) and (not IsInfinite(V)) then
    Result := V
  else
    Result := Fallback;
end;

procedure AppendCmd(var Arr: TStringArray; const S: string);
var
  N: Integer;
begin
  N := Length(Arr);
  SetLength(Arr, N + 1);
  Arr[N] := S;
end;

// ---- DMM ----

const
  DMM_CONF_CMD: array[TDmmFunc] of string = (
    'CONF:VOLT:DC', 'CONF:VOLT:AC', 'CONF:MVOL:DC', 'CONF:MVOL:AC',
    'CONF:CURR:DC', 'CONF:CURR:AC', 'CONF:MCUR:DC', 'CONF:MCUR:AC',
    'CONF:RES', 'CONF:CONT', 'CONF:DIOD', 'CONF:CAP', 'CONF:TEMP'
  );

function DmmDiff(const A, B: TDmmCfg; V022: Boolean): TStringArray;
begin
  Result := nil;
  if V022 and ((A.HasTcType <> B.HasTcType) or (A.TcType <> B.TcType)) then
    AppendCmd(Result, 'SYST:DMM:TEMP:TYPE ' + TC_IDS[B.TcType]);
  if A.Func <> B.Func then
  begin
    AppendCmd(Result, DMM_CONF_CMD[B.Func]);
    Exit;
  end;
  if A.Auto <> B.Auto then
    AppendCmd(Result, 'AUTO ' + ScpiOnOff(B.Auto));
  if (not B.Auto) and ((A.RangeIdx <> B.RangeIdx) or (A.Auto <> B.Auto)) then
    AppendCmd(Result, 'RANGe ' + IntToStr(B.RangeIdx + 1));
  if A.HoldMode <> B.HoldMode then
    AppendCmd(Result, 'SYST:DMM:HOLD:MODE ' + HOLD_MODE_IDS[B.HoldMode]);
  if A.Hold <> B.Hold then
    AppendCmd(Result, 'SYST:DMM:HOLD ' + ScpiOnOff(B.Hold));
  if A.Rel <> B.Rel then
    AppendCmd(Result, 'SYST:DMM:REL ' + ScpiOnOff(B.Rel));
  if B.HasCj and ((not A.HasCj) or (A.Cj <> B.Cj)) then
    AppendCmd(Result, 'SYST:DMM:TEMP:CJUN ' + FloatToStr(B.Cj, InvariantFS));
end;

function ToMeterCmds(const Lines: array of string; V022: Boolean): TStringArray;
var
  I: Integer;
  C: string;
begin
  SetLength(Result, Length(Lines));
  for I := 0 to High(Lines) do
  begin
    C := Lines[I];
    if V022 and (C.StartsWith('CONF:') or C.StartsWith('AUTO') or C.StartsWith('RANGe') or
                 C.StartsWith('FUNC') or C.StartsWith('READ?')) then
      Result[I] := 'DMM:' + C
    else
      Result[I] := C;
  end;
end;

function FuncFromDevice(const S: string; const Ranges: array of Double; out F: TDmmFunc): Boolean;
var
  Clean: string;
  Small: Boolean;
  I: Integer;
  MaxR: Double;
begin
  Result := True;
  Clean := UpperCase(Trim(StringReplace(S, '"', '', [rfReplaceAll])));
  MaxR := 0;
  for I := 0 to High(Ranges) do
    if (I = 0) or (Ranges[I] > MaxR) then MaxR := Ranges[I];
  Small := (Length(Ranges) > 0) and (MaxR < 1.0);
  if Clean = 'VOLT' then begin if Small then F := dfMVDC else F := dfVDC; end
  else if Clean = 'VOLT AC' then begin if Small then F := dfMVAC else F := dfVAC; end
  else if Clean = 'CURR' then begin if Small then F := dfMADC else F := dfADC; end
  else if Clean = 'CURR AC' then begin if Small then F := dfMAAC else F := dfAAC; end
  else if Clean = 'RES' then F := dfRES
  else if Clean = 'CONT' then F := dfCONT
  else if Clean = 'DIOD' then F := dfDIOD
  else if Clean = 'CAP' then F := dfCAP
  else if Clean = 'TEMP' then F := dfTEMP
  else Result := False;
end;

function DmmFuncById(Id: Integer; out F: TDmmFunc): Boolean;
const
  BY_ID: array[0..12] of TDmmFunc = (
    dfVDC, dfVAC, dfRES, dfCONT, dfDIOD, dfCAP, dfADC, dfAAC,
    dfMVDC, dfMVAC, dfMADC, dfMAAC, dfTEMP
  );
begin
  if (Id >= 0) and (Id <= 12) then
  begin
    F := BY_ID[Id];
    Exit(True);
  end;
  Result := False;
end;

// ---- Generator ----

function GenDiff(const A, B: TGenCfg; Mdl: TModel): TStringArray;
const
  PROF_CMD: array[TGenProf] of string = ('DEDicated', 'LOW', 'HIGH', 'CUSTom');
var
  HasLev, HasAmp: Boolean;
  AmpCmd, FreqCmd, FuncCmd: string;
begin
  Result := nil;
  HasLev := ModelHasLevels(Mdl);
  HasAmp := ModelHasAmp(Mdl);

  AmpCmd := '';
  if HasAmp and (A.Amp <> B.Amp) then
    AmpCmd := 'SOUR:VOLT ' + FormatFloat('0.0', B.Amp, InvariantFS);

  if (AmpCmd <> '') and (B.Amp < A.Amp) then AppendCmd(Result, AmpCmd);

  if A.Freq <> B.Freq then FreqCmd := 'SOUR:FREQ ' + FloatToStr(B.Freq, InvariantFS)
  else FreqCmd := '';
  if A.Shape <> B.Shape then
  begin
    FuncCmd := 'SOUR:FUNC ' + SHAPE_CMDS[B.Shape];
    if (FreqCmd <> '') and (B.Freq < A.Freq) then
    begin
      AppendCmd(Result, FreqCmd);
      AppendCmd(Result, FuncCmd);
    end
    else
    begin
      AppendCmd(Result, FuncCmd);
      if FreqCmd <> '' then AppendCmd(Result, FreqCmd);
    end;
  end
  else if FreqCmd <> '' then
    AppendCmd(Result, FreqCmd);

  if (AmpCmd <> '') and (B.Amp > A.Amp) then AppendCmd(Result, AmpCmd);

  if A.Duty <> B.Duty then
    AppendCmd(Result, 'SOUR:PULS:DCYC ' + FloatToStr(B.Duty, InvariantFS));
  if HasLev then
  begin
    if A.Prof <> B.Prof then AppendCmd(Result, 'SOUR:LEV:PROF ' + PROF_CMD[B.Prof]);
    if A.Low <> B.Low then AppendCmd(Result, 'SOUR:LEV:LOW ' + IntToStr(B.Low));
    if A.High <> B.High then AppendCmd(Result, 'SOUR:LEV:HIGH ' + IntToStr(B.High));
    if A.Drive <> B.Drive then
    begin
      if B.Drive = gdPWM then AppendCmd(Result, 'SOUR:SQU:DRIV PWM')
      else AppendCmd(Result, 'SOUR:SQU:DRIV FACTory');
    end;
  end;
  if A.OutOn <> B.OutOn then
    AppendCmd(Result, 'OUTP ' + ScpiOnOff(B.OutOn));
  if A.Startup <> B.Startup then
  begin
    if B.Startup then AppendCmd(Result, 'OUTP:STAR RESTore')
    else AppendCmd(Result, 'OUTP:STAR OFF');
  end;
end;

// ---- Scope ----

function VoltsFmt(V: Double): string;
begin
  Result := FmtPrecision(V, 4);
end;

function TrigDiff(const T, U: TScopeTrigCfg; Qual: Boolean): TStringArray;
var
  Band: Boolean;
  LowCmd, HighCmd: string;
begin
  Result := nil;
  Band := Qual and IsBandTrig(U.TrigType);
  if Qual and (T.TrigType <> U.TrigType) then
    AppendCmd(Result, 'TRIG:MODE ' + TRIG_TYPE_IDS[U.TrigType]);
  if T.Src <> U.Src then
    AppendCmd(Result, 'TRIG:EDGE:SOUR CHAN' + IntToStr(U.Src));
  if T.Slope <> U.Slope then
  begin
    if U.Slope = tsNEG then AppendCmd(Result, 'TRIG:EDGE:SLOP NEG')
    else AppendCmd(Result, 'TRIG:EDGE:SLOP POS');
  end;
  if Qual then
  begin
    if T.WhenCond <> U.WhenCond then
      AppendCmd(Result, 'TRIG:WHEN ' + TRIG_WHEN_IDS[U.WhenCond]);
    if T.TLow <> U.TLow then
      AppendCmd(Result, 'TRIG:TIME:LOW ' + FloatToStr(U.TLow, InvariantFS));
    if T.TUpp <> U.TUpp then
      AppendCmd(Result, 'TRIG:TIME:UPP ' + FloatToStr(U.TUpp, InvariantFS));
  end;
  if Band then
  begin
    if T.LvLow <> U.LvLow then LowCmd := 'TRIG:LEV:LOW ' + VoltsFmt(U.LvLow) else LowCmd := '';
    if T.LvHigh <> U.LvHigh then HighCmd := 'TRIG:LEV:HIGH ' + VoltsFmt(U.LvHigh) else HighCmd := '';
    if U.LvHigh > T.LvHigh then
    begin
      if HighCmd <> '' then AppendCmd(Result, HighCmd);
      if LowCmd <> '' then AppendCmd(Result, LowCmd);
    end
    else
    begin
      if LowCmd <> '' then AppendCmd(Result, LowCmd);
      if HighCmd <> '' then AppendCmd(Result, HighCmd);
    end;
  end
  else if T.Level <> U.Level then
    AppendCmd(Result, 'TRIG:EDGE:LEV ' + VoltsFmt(U.Level));
  if T.Nrej <> U.Nrej then
    AppendCmd(Result, 'TRIG:EDGE:NREJ ' + ScpiOnOff(U.Nrej));
  if T.Pos <> U.Pos then
    AppendCmd(Result, 'TRIG:POS ' + FloatToStr(U.Pos, InvariantFS));
end;

function ScopeDiff(const A, B: TScopeCfg; Qual: Boolean): TStringArray;
const
  SWEEP_CMD: array[TSweepMode] of string = ('AUTO', 'NORM', 'SING');
  INT_CMD: array[TInterleaveMode] of string = ('OFF', 'ON', 'AUTO');
var
  I: Integer;
  N, CoupStr: string;
  Vd: Double;
  ScalChanged: Boolean;
  TCmds: TStringArray;
begin
  Result := nil;
  for I := 0 to 1 do
  begin
    N := 'CHAN' + IntToStr(I + 1);
    Vd := VDiv(B.Ch[I]);
    if A.Ch[I].On <> B.Ch[I].On then
      AppendCmd(Result, N + ':DISP ' + ScpiOnOff(B.Ch[I].On));
    if A.Ch[I].Coup <> B.Ch[I].Coup then
    begin
      if B.Ch[I].Coup = cpAC then CoupStr := 'AC' else CoupStr := 'DC';
      AppendCmd(Result, N + ':COUP ' + CoupStr);
    end;
    if A.Ch[I].Probe <> B.Ch[I].Probe then
      AppendCmd(Result, N + ':PROB ' + IntToStr(B.Ch[I].Probe));
    ScalChanged := (A.Ch[I].VdivMv <> B.Ch[I].VdivMv) or (A.Ch[I].Probe <> B.Ch[I].Probe);
    if ScalChanged then
      AppendCmd(Result, N + ':SCAL ' + FloatToStr(Vd, InvariantFS));
    if ScalChanged or (A.Ch[I].OffsetDiv <> B.Ch[I].OffsetDiv) then
      AppendCmd(Result, N + ':OFFS ' + VoltsFmt(B.Ch[I].OffsetDiv * Vd));
  end;
  if A.Tb <> B.Tb then
    AppendCmd(Result, 'TIM:SCAL ' + FloatToStr(TIMEBASES[B.Tb], InvariantFS));
  if A.Hoff <> B.Hoff then
    AppendCmd(Result, 'TIM:OFFS ' + VoltsFmt(B.Hoff));

  TCmds := TrigDiff(A.Trig, B.Trig, Qual);
  for I := 0 to High(TCmds) do AppendCmd(Result, TCmds[I]);

  if (A.Sweep <> B.Sweep) and (B.Sweep <> swSING) then
    AppendCmd(Result, 'TRIG:SWE ' + SWEEP_CMD[B.Sweep]);
  if A.MDepth <> B.MDepth then
    AppendCmd(Result, 'ACQ:MDEP ' + IntToStr(B.MDepth));
  if A.Roll <> B.Roll then
    AppendCmd(Result, 'ACQ:ROLL ' + ScpiOnOff(B.Roll));
  if A.Interleave <> B.Interleave then
  begin
    AppendCmd(Result, 'WAV:SNAP');
    AppendCmd(Result, 'ACQ:INT ' + INT_CMD[B.Interleave]);
  end;
end;

function ParsePre(const Text: string; out Pre: TPre; out ErrMsg: string): Boolean;
var
  Parts: TStringArray;
  V: array[0..9] of Double;
  I: Integer;
begin
  Result := False;
  Parts := Text.Split([',']);
  if Length(Parts) < 10 then
  begin
    ErrMsg := 'preamble "' + Text + '"';
    Exit;
  end;
  for I := 0 to 9 do
    if not TryStrToFloat(Trim(Parts[I]), V[I], InvariantFS) then
    begin
      ErrMsg := 'preamble "' + Text + '"';
      Exit;
    end;
  Pre.FmtType := Round(V[1]);
  Pre.Points := Round(V[2]);
  Pre.Xinc := V[4];
  Pre.Xorig := V[5];
  Pre.Yinc := V[7];
  Pre.Zero := V[8];
  Pre.Yref := V[9];
  if not ((Pre.Points > 0) and (Pre.Xinc > 0)) then
  begin
    ErrMsg := 'preamble "' + Text + '"';
    Exit;
  end;
  Result := True;
end;

function ToFrame(Ch, Seq: Integer; const P: TPre; const Bin: TBytes): TFrame;
var
  I, N: Integer;
  LoV, HiV: Single;
  function ByteToVolt(B: Byte): Single; inline;
  begin
    Result := (Integer(B) - P.Yref - P.Zero) * P.Yinc;
  end;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Valid := True;
  Result.Ch := Ch;
  Result.Seq := Seq;
  Result.Xinc := P.Xinc;
  Result.Xorig := P.Xorig;
  Result.Scale.Valid := True;
  Result.Scale.Yinc := P.Yinc;
  Result.Scale.Zero := P.Zero;
  Result.Scale.Yref := P.Yref;

  if P.FmtType <> 1 then
  begin
    N := Length(Bin);
    SetLength(Result.Volts, N);
    for I := 0 to N - 1 do
      Result.Volts[I] := ByteToVolt(Bin[I]);
  end
  else
  begin
    N := Length(Bin) shr 1;
    SetLength(Result.Lo, N);
    SetLength(Result.Hi, N);
    SetLength(Result.Volts, N);
    for I := 0 to N - 1 do
    begin
      LoV := ByteToVolt(Bin[2 * I]);
      HiV := ByteToVolt(Bin[2 * I + 1]);
      Result.Lo[I] := LoV;
      Result.Hi[I] := HiV;
      Result.Volts[I] := (LoV + HiV) * 0.5;
    end;
  end;
end;

function ParseFrame(const Bin: TBytes; out Frames: TFrameArray; out ErrMsg: string): Boolean;
var
  At, Len, K, Count, Seq, Comma, Ch, N: Integer;
  Heads: array of record Ch: Integer; Pre: TPre; end;
  LineText: string;
  Parts: TStringArray;
  Sub: TBytes;

  function ReadLine(out S: string): Boolean;
  var
    I: Integer;
    Raw: RawByteString;
  begin
    for I := At to Len - 1 do
      if Bin[I] = $0A then
      begin
        SetLength(Raw, I - At);
        if I > At then Move(Bin[At], Raw[1], I - At);
        S := TrimRight(string(Raw));
        At := I + 1;
        Exit(True);
      end;
    Result := False;
  end;

begin
  Result := False;
  Frames := nil;
  ErrMsg := '';
  At := 0;
  Len := Length(Bin);
  if not ReadLine(LineText) then
  begin
    ErrMsg := 'WAV:FRAM? header cut short';
    Exit;
  end;
  Parts := LineText.Split([',']);
  if Length(Parts) < 2 then
  begin
    ErrMsg := 'WAV:FRAM? header invalid';
    Exit;
  end;
  Seq := StrToIntDef(Trim(Parts[0]), 0);
  Count := StrToIntDef(Trim(Parts[1]), 0);
  SetLength(Heads, Count);
  for K := 0 to Count - 1 do
  begin
    if not ReadLine(LineText) then
    begin
      ErrMsg := 'WAV:FRAM? header cut short';
      Exit;
    end;
    Comma := Pos(',', LineText);
    if Comma <= 0 then
    begin
      ErrMsg := 'WAV:FRAM? channel header invalid';
      Exit;
    end;
    if LineText.StartsWith('CHAN2') then Ch := 1 else Ch := 0;
    Heads[K].Ch := Ch;
    if not ParsePre(Copy(LineText, Comma + 1, MaxInt), Heads[K].Pre, ErrMsg) then Exit;
  end;
  SetLength(Frames, Count);
  for K := 0 to Count - 1 do
  begin
    if Heads[K].Pre.FmtType = 1 then N := Heads[K].Pre.Points * 2 else N := Heads[K].Pre.Points;
    if At + N > Len then
    begin
      ErrMsg := 'WAV:FRAM? data cut short';
      Exit;
    end;
    SetLength(Sub, N);
    if N > 0 then Move(Bin[At], Sub[0], N);
    Inc(At, N);
    Frames[K] := ToFrame(Heads[K].Ch, Seq, Heads[K].Pre, Sub);
  end;
  Result := True;
end;

function CalcScreenWindow(Samples: Integer; Interval, Origin0: Double; const S: TScopeCfg): TScreenWin;
const
  LIVE_PTS = 1024;
var
  PosFrac, Len, Trig, StartVal: Double;
  SInt, Idx, First: Integer;
begin
  PosFrac := S.Trig.Pos / 100.0;
  Len := (10.0 * TIMEBASES[S.Tb]) / Interval;
  SInt := Round(Len);
  Idx := Round(-Origin0 / Interval);
  if Idx > 0 then Trig := Idx else Trig := PosFrac * Samples;
  if SInt >= Samples then
  begin
    Result.First := 0;
    Result.EndIdx := Samples;
    Result.StartPos := Trig - PosFrac * Len;
    Result.Len := Len;
    Exit;
  end;
  if Len + 3.0 <= LIVE_PTS then
  begin
    StartVal := Min(Samples - Len, Max(0.0, Trig - PosFrac * Len));
    Result.First := Floor(StartVal);
    Result.EndIdx := Min(Samples, Ceil(StartVal + Len) + 1);
    Result.StartPos := StartVal;
    Result.Len := Len;
    Exit;
  end;
  First := Round(Min(Double(Samples - SInt), Max(0.0, Trig - PosFrac * SInt)));
  Result.First := First;
  Result.EndIdx := First + SInt;
  Result.StartPos := First;
  Result.Len := SInt;
end;

function ParseMeas(const Text: string; out M: TMeas): Boolean;
var
  Parts: TStringArray;
  V: array[0..14] of Double;
  I: Integer;
begin
  Result := False;
  Parts := Text.Split([',']);
  if Length(Parts) < 17 then Exit;
  for I := 0 to 14 do
    V[I] := ScpiFinite(Parts[I], NaN);
  M.Valid := True;
  M.Vals[mkFreq] := V[0];
  M.Vals[mkVpp] := V[1];
  M.Vals[mkRms] := V[2];
  M.Vals[mkPeriod] := V[3];
  M.Vals[mkMean] := V[4];
  M.Vals[mkMin] := V[5];
  M.Vals[mkMax] := V[6];
  M.Vals[mkAcRms] := V[7];
  M.Vals[mkDuty] := V[8];
  M.Vals[mkEdges] := V[9];
  M.Vals[mkAmp] := V[12];
  M.Vals[mkTop] := V[13];
  M.Vals[mkBase] := V[14];
  M.Vals[mkRise] := NaN;
  M.Vals[mkPwid] := NaN;
  M.Vals[mkNwid] := NaN;
  M.Pt := NaN;
  M.Clipped := Trim(Parts[15]) = '1';
  M.Src := Trim(Parts[16]);
  Result := True;
end;

function ScopeCsv(const Got: TFrameArray): string;
var
  N, I, K: Integer;
  F0: TFrame;
  Sb: TStringBuilder;
begin
  if Length(Got) = 0 then Exit('');
  N := Length(Got[0].Volts);
  for K := 1 to High(Got) do
    if Length(Got[K].Volts) < N then N := Length(Got[K].Volts);
  F0 := Got[0];
  Sb := TStringBuilder.Create;
  try
    Sb.Append('time_s');
    for K := 0 to High(Got) do
      Sb.Append(',CH' + IntToStr(Got[K].Ch + 1) + '_V');
    Sb.Append(#10);
    for I := 0 to N - 1 do
    begin
      Sb.Append(FloatToStrF(F0.Xorig + I * F0.Xinc, ffExponent, 7, 2, InvariantFS));
      for K := 0 to High(Got) do
      begin
        Sb.Append(',');
        Sb.Append(FloatToStrF(Got[K].Volts[I], ffGeneral, 5, 0, InvariantFS));
      end;
      Sb.Append(#10);
    end;
    Result := Sb.ToString;
  finally
    Sb.Free;
  end;
end;

// ---- Bode ----

function SweepScopeCmds(Qual: Boolean): TStringArray;
begin
  Result := nil;
  if Qual then AppendCmd(Result, 'TRIG:MODE EDGE');
  AppendCmd(Result, 'CHAN1:DISP ON');
  AppendCmd(Result, 'CHAN2:DISP ON');
  AppendCmd(Result, 'CHAN1:COUP AC');
  AppendCmd(Result, 'CHAN2:COUP AC');
  AppendCmd(Result, 'CHAN1:OFFS 0');
  AppendCmd(Result, 'CHAN2:OFFS 0');
  AppendCmd(Result, 'ACQ:ROLL OFF');
  AppendCmd(Result, 'ACQ:MDEP ' + IntToStr(MEM_DEPTHS[0] div 2));
  AppendCmd(Result, 'TIM:OFFS 0');
  AppendCmd(Result, 'TRIG:EDGE:SOUR CHAN1');
  AppendCmd(Result, 'TRIG:EDGE:SLOP POS');
  AppendCmd(Result, 'TRIG:EDGE:NREJ OFF');
  AppendCmd(Result, 'TRIG:EDGE:LEV 0');
  AppendCmd(Result, 'TRIG:SWE AUTO');
  AppendCmd(Result, 'RUN');
end;

function BodePointCmds(F, Tb, LastTb: Double; HasLastTb: Boolean): TStringArray;
begin
  Result := nil;
  AppendCmd(Result, 'SOUR:FREQ ' + FloatToStrF(F, ffGeneral, 6, 0, InvariantFS));
  if (not HasLastTb) or (Tb <> LastTb) then
    AppendCmd(Result, 'TIM:SCAL ' + FloatToStr(Tb, InvariantFS));
end;

function ScopeRestoreCmds(const S: TSavedBodeScope): TStringArray;
  procedure AddNumVal(const Head, Raw: string);
  var V: Double;
  begin
    if TryStrToFloat(Trim(Raw), V, InvariantFS) and not IsNan(V) and not IsInfinite(V) then
      AppendCmd(Result, Head + ' ' + FloatToStrF(V, ffGeneral, 6, 0, InvariantFS));
  end;
  procedure AddCoup(const Head, Raw: string);
  var U: string;
  begin
    U := UpperCase(Trim(Raw));
    if U.StartsWith('AC') then AppendCmd(Result, Head + ' AC')
    else if U.StartsWith('DC') then AppendCmd(Result, Head + ' DC')
    else if U.StartsWith('GND') then AppendCmd(Result, Head + ' GND');
  end;
var
  Chans: Integer;
  MdepVal: Double;
  Swe, ModeU: string;
  T: TTrigType;
begin
  Result := nil;
  AppendCmd(Result, 'CHAN1:DISP ' + ScpiOnOff(ScpiOn(S.D1)));
  AppendCmd(Result, 'CHAN2:DISP ' + ScpiOnOff(ScpiOn(S.D2)));
  AddCoup('CHAN1:COUP', S.C1);
  AddCoup('CHAN2:COUP', S.C2);
  if TryStrToFloat(Trim(S.Roll), MdepVal, InvariantFS) and not IsNan(MdepVal) then
    AppendCmd(Result, 'ACQ:ROLL ' + ScpiOnOff(ScpiOn(S.Roll)));
  Chans := Max(1, Ord(ScpiOn(S.D1)) + Ord(ScpiOn(S.D2)));
  if TryStrToFloat(Trim(S.Mdep), MdepVal, InvariantFS) and not IsNan(MdepVal) then
    AppendCmd(Result, 'ACQ:MDEP ' + IntToStr(NearestIntInList(MEM_DEPTHS, MdepVal * Chans) div Chans));
  AddNumVal('CHAN1:SCAL', S.S1);
  AddNumVal('CHAN2:SCAL', S.S2);
  AddNumVal('CHAN1:OFFS', S.O1);
  AddNumVal('CHAN2:OFFS', S.O2);
  AddNumVal('TIM:SCAL', S.Tb);
  AddNumVal('TIM:OFFS', S.Hoff);
  if Trim(S.Src).EndsWith('2') then AppendCmd(Result, 'TRIG:EDGE:SOUR CHAN2')
  else AppendCmd(Result, 'TRIG:EDGE:SOUR CHAN1');
  if UpperCase(Trim(S.Slope)).StartsWith('NEG') then AppendCmd(Result, 'TRIG:EDGE:SLOP NEG')
  else AppendCmd(Result, 'TRIG:EDGE:SLOP POS');
  AppendCmd(Result, 'TRIG:EDGE:NREJ ' + ScpiOnOff(ScpiOn(S.Nrej)));
  AddNumVal('TRIG:EDGE:LEV', S.Lev);

  ModeU := UpperCase(Trim(S.Mode));
  for T := Low(TTrigType) to High(TTrigType) do
    if TRIG_TYPE_IDS[T] = ModeU then
    begin
      AppendCmd(Result, 'TRIG:MODE ' + ModeU);
      Break;
    end;

  Swe := UpperCase(Trim(S.Swe));
  if Swe.StartsWith('SING') then AppendCmd(Result, 'SING')
  else if Swe.StartsWith('NORM') then AppendCmd(Result, 'TRIG:SWE NORM')
  else AppendCmd(Result, 'TRIG:SWE AUTO');

  if UpperCase(Trim(S.Stat)).StartsWith('STOP') then
    AppendCmd(Result, 'STOP');
end;

function GenRestoreCmds(const G: TGenCfg; Mdl: TModel; const Fw: string): TStringArray;
begin
  Result := nil;
  AppendCmd(Result, 'OUTP ' + ScpiOnOff(G.OutOn));
  AppendCmd(Result, 'SOUR:FREQ ' + FloatToStr(Min(G.Freq, GenMaxHz(Mdl, G.Shape, Fw)), InvariantFS));
  AppendCmd(Result, 'SOUR:FUNC ' + SHAPE_CMDS[G.Shape]);
  AppendCmd(Result, 'SOUR:FREQ ' + FloatToStr(G.Freq, InvariantFS));
end;

procedure RerangeFrames(const Frames: TFrameArray; const VDivArr: array of Double;
  const ProbeArr: array of Integer; out NextVDiv: TDoubleArray);
const
  CLIP_DIV = 3.8;
  TINY_DIV = 1.5;
var
  I, J, Idx, Lowest, Down, Want: Integer;
  Mn, Mx, Peak, Pp, Seen, YincVal: Double;
  Steps: array[0..10] of Double;
begin
  SetLength(NextVDiv, Length(Frames));
  for I := 0 to High(Frames) do
  begin
    Extent(Frames[I].Volts, Mn, Mx);
    Peak := Max(Abs(Mn), Abs(Mx));
    Pp := Mx - Mn;
    for J := 0 to 10 do
      Steps[J] := (VDIV_MV[J] * ProbeArr[I]) / 1000.0;
    Idx := NearestIdxInList(Steps, VDivArr[I]);
    if Frames[I].Scale.Valid then YincVal := Frames[I].Scale.Yinc else YincVal := 0.0;
    Seen := Max(Pp, YincVal);

    Lowest := 0;
    for J := 0 to 10 do
      if Peak / Steps[J] <= CLIP_DIV then
      begin
        Lowest := J;
        Break;
      end;
    Down := Lowest;
    for J := Idx - 1 downto 0 do
      if Seen / Steps[J] >= TINY_DIV then
      begin
        if J > Down then Down := J;
        Break;
      end;

    if Peak / VDivArr[I] > CLIP_DIV then
      Want := Min(10, Idx + 1)
    else if Pp / VDivArr[I] < TINY_DIV then
      Want := Down
    else
      Want := Idx;

    if Want = Idx then NextVDiv[I] := VDivArr[I]
    else NextVDiv[I] := Steps[Want];
  end;
end;

// ---- Decoder ----

function DecDiff(const A, B: TDecSetup): TStringArray;
var
  Keys: array[0..31] of TDecKey;
  Count, I: Integer;
  K: TDecKey;
  Changed: Boolean;
begin
  Result := nil;
  if A.Prot <> B.Prot then
    AppendCmd(Result, 'DEC:PROT ' + B.Prot);
  DecActiveFields(B.Prot, B, Keys, Count);
  for I := 0 to Count - 1 do
  begin
    K := Keys[I];
    if DecFields[K].Kind = dfkChoice then
      Changed := A.StrVals[K] <> B.StrVals[K]
    else
      Changed := A.NumVals[K] <> B.NumVals[K];
    if Changed then
      AppendCmd(Result, DecFields[K].Path + ' ' + DecArg(K, B));
  end;
end;

function ParseDecRes(const Text: string): TDecRes;
var
  F: TStringArray;
begin
  FillChar(Result, SizeOf(Result), 0);
  F := Text.Split([',']);
  if Length(F) <> 18 then Exit;
  Result.Status := Trim(F[0]);
  Result.Protocol := Trim(F[1]);
  Result.Events := StrToIntDef(Trim(F[2]), 0);
  Result.Lost := StrToIntDef(Trim(F[3]), 0);
  Result.Dropped := StrToIntDef(Trim(F[4]), 0);
  Result.Hash := Trim(F[14]);
  Result.Revision := StrToIntDef(Trim(F[17]), 0);
  Result.Valid := True;
end;

function SplitCsvCells(const Line: string): TStringArray;
var
  I, Len, N: Integer;
  InQuote: Boolean;
  Cur: string;
  procedure PushCell;
  begin
    N := Length(Result);
    SetLength(Result, N + 1);
    Result[N] := Cur;
    Cur := '';
  end;
begin
  Result := nil;
  Cur := '';
  InQuote := False;
  I := 1;
  Len := Length(Line);
  while I <= Len do
  begin
    if InQuote then
    begin
      if Line[I] = '"' then
      begin
        if (I + 1 <= Len) and (Line[I + 1] = '"') then
        begin
          Cur := Cur + '"';
          Inc(I);
        end
        else
          InQuote := False;
      end
      else
        Cur := Cur + Line[I];
    end
    else
    begin
      if Line[I] = '"' then InQuote := True
      else if Line[I] = ',' then PushCell
      else Cur := Cur + Line[I];
    end;
    Inc(I);
  end;
  PushCell;
end;

function IsKnownOrBookkeeping(const Col: string): Boolean;
const
  COLS: array[0..18] of string = (
    'start_s', 'kind', 'id_hex', 'data_hex', 'data_ascii', 'flags',
    'event_index', 'group', 'cont', 'group_last', 'start_sample', 'end_sample',
    'end_s', 'time_ref', 'protocol', 'status', 'flags_hex', 'element_bits', 'element_count'
  );
var
  I: Integer;
begin
  for I := 0 to High(COLS) do
    if Col = COLS[I] then Exit(True);
  Result := False;
end;

function ParseDecCsv(const Csv: string): TDecEventArray;
var
  Lines, Head, Cells: TStringArray;
  I, J, N: Integer;
  HasHead: Boolean;
  Ev: TDecEvent;
  ColName, ValStr: string;
begin
  Result := nil;
  Lines := StringReplace(Csv, #13#10, #10, [rfReplaceAll]).Split([#10]);
  HasHead := False;
  for I := 0 to High(Lines) do
  begin
    if (Lines[I] = '') or Lines[I].StartsWith('#') then Continue;
    Cells := SplitCsvCells(Lines[I]);
    if not HasHead then
    begin
      Head := Cells;
      HasHead := True;
      Continue;
    end;
    FillChar(Ev, SizeOf(Ev), 0);
    Ev.StartS := NaN;
    for J := 0 to High(Head) do
    begin
      ColName := Head[J];
      if J <= High(Cells) then ValStr := Cells[J] else ValStr := '';
      if ColName = 'start_s' then TryStrToFloat(ValStr, Ev.StartS, InvariantFS)
      else if ColName = 'kind' then Ev.Kind := ValStr
      else if ColName = 'id_hex' then Ev.IdHex := ValStr
      else if ColName = 'data_hex' then Ev.DataHex := ValStr
      else if ColName = 'data_ascii' then Ev.DataAscii := ValStr
      else if ColName = 'flags' then Ev.Flags := ValStr
      else if (ValStr <> '') and not IsKnownOrBookkeeping(ColName) then
      begin
        if Ev.Extra <> '' then Ev.Extra := Ev.Extra + ' ';
        Ev.Extra := Ev.Extra + ColName + '=' + ValStr;
      end;
    end;
    N := Length(Result);
    SetLength(Result, N + 1);
    Result[N] := Ev;
  end;
end;

function DecDetails(const Extra: string): string;
begin
  Result := Extra;
end;

function DecMatch(const E: TDecEvent; const Query: string; FlaggedOnly: Boolean): Boolean;
var
  Q: string;
begin
  if FlaggedOnly and (E.Flags = '') then Exit(False);
  Q := LowerCase(Trim(Query));
  if Q = '' then Exit(True);
  Result := (Pos(Q, LowerCase(E.Kind)) > 0) or
            (Pos(Q, LowerCase(E.IdHex)) > 0) or
            (Pos(Q, LowerCase(E.DataHex)) > 0) or
            (Pos(Q, LowerCase(E.DataAscii)) > 0) or
            (Pos(Q, LowerCase(E.Flags)) > 0) or
            (Pos(Q, LowerCase(E.Extra)) > 0);
end;

// ---- Gzip decompression (RFC 1952) ----

function GunzipBytes(const Compressed: TBytes; out Plain: TBytes; out ErrMsg: string): Boolean;
var
  Idx, Len, Xlen: Integer;
  Flg: Byte;
  MemIn, MemOut: TMemoryStream;
  Decomp: TDecompressionStream;
  Buf: array[0..16383] of Byte;
  ReadN: Integer;
begin
  Result := False;
  Plain := nil;
  ErrMsg := '';
  Len := Length(Compressed);
  if (Len < 18) or (Compressed[0] <> $1F) or (Compressed[1] <> $8B) or (Compressed[2] <> 8) then
  begin
    ErrMsg := 'Invalid gzip header';
    Exit;
  end;
  Flg := Compressed[3];
  Idx := 10;
  if (Flg and $04) <> 0 then // FEXTRA
  begin
    if Idx + 2 > Len then begin ErrMsg := 'Truncated gzip header'; Exit; end;
    Xlen := Integer(Compressed[Idx]) or (Integer(Compressed[Idx + 1]) shl 8);
    Inc(Idx, 2 + Xlen);
  end;
  if (Flg and $08) <> 0 then // FNAME
  begin
    while (Idx < Len) and (Compressed[Idx] <> 0) do Inc(Idx);
    Inc(Idx);
  end;
  if (Flg and $10) <> 0 then // FCOMMENT
  begin
    while (Idx < Len) and (Compressed[Idx] <> 0) do Inc(Idx);
    Inc(Idx);
  end;
  if (Flg and $02) <> 0 then // FHCRC
    Inc(Idx, 2);

  if Idx >= Len - 8 then
  begin
    ErrMsg := 'Truncated gzip payload';
    Exit;
  end;

  MemIn := TMemoryStream.Create;
  MemOut := TMemoryStream.Create;
  try
    // Pass deflate stream (excluding 8-byte trailer)
    MemIn.WriteBuffer(Compressed[Idx], (Len - 8) - Idx);
    MemIn.Position := 0;
    Decomp := TDecompressionStream.Create(MemIn, True);
    try
      repeat
        ReadN := Decomp.Read(Buf[0], SizeOf(Buf));
        if ReadN > 0 then MemOut.WriteBuffer(Buf[0], ReadN);
      until ReadN = 0;
    finally
      Decomp.Free;
    end;
    SetLength(Plain, MemOut.Size);
    MemOut.Position := 0;
    if MemOut.Size > 0 then
      MemOut.ReadBuffer(Plain[0], MemOut.Size);
    Result := True;
  except
    on E: Exception do
      ErrMsg := E.Message;
  end;
  MemOut.Free;
  MemIn.Free;
end;

end.
