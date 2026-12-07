unit uDsp;

{$mode objfpc}{$H+}{$MINFPCONSTPREC 64}

interface

uses
  SysUtils, Classes, Math, fgl, uTypes, uFormat;

type
  TSingleArray = array of Single;

  TRecordWindow = record
    Valid: Boolean;
    First: Integer;
    EndIdx: Integer;
    Interval: Double;
    StartPos: Double;
    Len: Double;
  end;

  TFrameScale = record
    Valid: Boolean;
    Yinc: Double;
    Zero: Double;
    Yref: Double;
  end;

  TFrame = record
    Valid: Boolean;
    Ch: Integer; // 0 or 1
    Seq: Integer;
    Xinc: Double;
    Xorig: Double;
    Volts: TSingleArray;
    Lo: TSingleArray; // empty if non-PEAK
    Hi: TSingleArray;
    Win: TRecordWindow;
    Scale: TFrameScale;
    Screen: Integer;
    Clipped: Boolean;
  end;
  TFrameArray = array of TFrame;

  TBodeAt = record
    Valid: Boolean;
    F: Double;
    V: Double;
  end;

  TBodeResults = record
    HasCentre: Boolean;
    CentreF: Double;
    CentreDb: Double;
    Notch: Boolean;
    RefPassband: Boolean; // True='passband', False='peak'
    HasF1: Boolean; F1: Double;
    HasF2: Boolean; F2: Double;
    HasBw: Boolean; Bw: Double;
    Gm: TBodeAt;
    Pm: TBodeAt;
    HasSlope: Boolean; Slope: Double;
  end;

  TMeasKey = (
    mkFreq, mkPeriod, mkVpp, mkMax, mkMin, mkAmp, mkTop, mkBase,
    mkMean, mkRms, mkAcRms, mkDuty, mkEdges, mkRise, mkPwid, mkNwid
  );

  TMeas = record
    Valid: Boolean;
    Vals: array[TMeasKey] of Double; // NaN = not measured
    Pt: Double;
    Clipped: Boolean;
    Src: string;
  end;

  TRunStat = record
    N: Integer;
    Mean: Double;
    M2: Double;
    MinVal: Double;
    MaxVal: Double;
  end;

  TMeasStat = record
    Run: TRunStat;
    Skipped: Integer;
  end;

  TMeasStatMap = array[0..1, TMeasKey] of TMeasStat;

  TSpectrum = record
    Valid: Boolean;
    Amp: TSingleArray;
    BinHz: Double;
    ResHz: Double;
    TopHz: Double;
  end;

  TFftWithheld = (fwNone, fwNoSignal, fwLow, fwLimit);

  TFftPeak = record
    Hz: Double;
    Amp: Double;
    Withheld: TFftWithheld;
    FewPeriods: Boolean;
    ApproxHz: Boolean;
    ApproxLevel: Boolean;
  end;

  TFftNoteId = (
    fnPartial, fnPartialLink, fnClipped, fnSmall, fnFew,
    fnLow, fnLimit, fnPeriods, fnRect, fnBeyond
  );
  TFftNotes = set of TFftNoteId;

  TCountMap = specialize TFPGMap<Int64, Integer>;

  TDmmStats = class
  public
    Run: TRunStat;
    Lsd: Double;
    Counts: TCountMap; // keyed by Round(v / lsd) using BaseLsd once set
    BinStep: Double;
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    procedure Add(V, ALsd: Double);
    procedure AssignFrom(Src: TDmmStats);
  end;

  THistBinKind = (hbkUnder, hbkIn, hbkOver);
  THistBin = record
    Value: Double;
    Count: Integer;
    Kind: THistBinKind;
  end;
  THistBinArray = array of THistBin;

const
  MIN_FFT_SAMPLES = 64;
  MEAS_KEY_IDS: array[TMeasKey] of string = (
    'freq', 'period', 'vpp', 'max', 'min', 'amp', 'top', 'base',
    'mean', 'rms', 'acRms', 'duty', 'edges', 'rise', 'pwid', 'nwid'
  );
  MEAS_KEY_LABELS: array[TMeasKey] of string = (
    'Freq', 'Period', 'Vpp', 'Max', 'Min', 'Amp', 'Top', 'Base',
    'Mean', 'RMS', 'AC RMS', 'Duty', 'Edges', 'Rise', '+Width', '−Width'
  );
  MEAS_KEY_UNITS: array[TMeasKey] of string = (
    'Hz', 's', 'V', 'V', 'V', 'V', 'V', 'V',
    'V', 'V', 'V', '%', '', 's', 's', 's'
  );
  MEAS_KEY_DIGITS: array[TMeasKey] of Integer = (
    5, 4, 4, 4, 4, 4, 4, 4,
    4, 4, 4, 1, 0, 4, 4, 4
  );

function FrameTriggered(const F: TFrame): Boolean;
procedure Extent(const V: TSingleArray; out Mn, Mx: Double);
function BodeTone(const Inp, OutF: TFrame; FReq: Double): TBodePt;
function UnwrapPhase(const Ph: array of Double): TDoubleArray;
function Wrap180(D: Double): Double;
function BodeResultsOf(const Pts: array of TBodePt): TBodeResults;

function EmptyRunStat: TRunStat;
function AddRunStat(const S: TRunStat; V: Double): TRunStat;
function RunStdDev(const S: TRunStat): Double;
procedure ResetMeasStats(var Stats: TMeasStatMap);
procedure AddMeasStats(var Stats: TMeasStatMap; Ch: Integer; const M: TMeas);
function MeasureFrame(const F: TFrame): TMeas;
function ApproxFreqSrc(const Src: string): Boolean;

function SpectrumOf(const F: TFrame; Win: TFftWindow): TSpectrum;
function PeakIn(const Amp: TSingleArray; Lo, Hi: Double; out OutBin, OutAmp: Double): Boolean;
function PeakNear(const Sp: TSpectrum; Hz, ReachHz: Double; out OutHz, OutAmp: Double): Boolean;
function FftSpanHz(const Sp: TSpectrum; Span: TFftSpan): Double;
function FindFftPeak(const Sp: TSpectrum; VDivVal: Double; Win: TFftWindow): TFftPeak;
function ComputeFftNotes(Samples, Screen: Integer; Clipped: Boolean; Swing, VDivVal: Double;
  const Peak: TFftPeak; HasPeak: Boolean; SpanHz: Double; Wireless: Boolean): TFftNotes;

function BuildHistogram(Stats: TDmmStats; Width: Double; Center: Double = 0.0): THistBinArray;
procedure SpanAtLeast(Mn, Mx, Span: Double; out OutLo, OutHi: Double);
procedure WindowExtent(const T: TDoubleArray; const V: TDoubleArray; const IsGap: array of Boolean;
  Count: Integer; X0, X1: Double; out Lo, Hi: Double);
function HeldIdx(const T: TDoubleArray; Count, NearIdx: Integer; X: Double): Integer;

procedure XyAxis(VDivVal, OffsetDiv, Px, Divs: Double; out AtPx, PerV: Double);
function XyPair(const Frames: TFrameArray; out Fx, Fy: TFrame): Boolean;

function RefsFromCsv(const Text: string; out R0, R1: TFrame; out ErrMsg: string): Boolean;

implementation

function FrameTriggered(const F: TFrame): Boolean;
begin
  Result := F.Win.Valid and (Round((F.Win.First * F.Win.Interval - F.Xorig) / F.Win.Interval) > 0);
end;

procedure Extent(const V: TSingleArray; out Mn, Mx: Double);
var
  I: Integer;
  X: Double;
begin
  Mn := Infinity;
  Mx := -Infinity;
  for I := 0 to High(V) do
  begin
    X := V[I];
    if X < Mn then Mn := X;
    if X > Mx then Mx := X;
  end;
end;

procedure HannWeighted(const V: TSingleArray; out X: TDoubleArray; out SumW: Double);
var
  N, I: Integer;
  Mean, W: Double;
begin
  N := Length(V);
  SetLength(X, N);
  Mean := 0;
  for I := 0 to N - 1 do Mean := Mean + V[I];
  if N > 0 then Mean := Mean / N;
  SumW := 0;
  for I := 0 to N - 1 do
  begin
    if N > 1 then
      W := 0.5 - 0.5 * Cos((2.0 * Pi * I) / (N - 1))
    else
      W := 1.0;
    X[I] := (V[I] - Mean) * W;
    SumW := SumW + W;
  end;
end;

procedure ComplexBin(const X: TDoubleArray; SumW, Cyc: Double; out Re, Im: Double);
var
  Dc, Ds, C, S, Nc: Double;
  I: Integer;
begin
  Dc := Cos(2.0 * Pi * Cyc);
  Ds := Sin(2.0 * Pi * Cyc);
  C := 1.0;
  S := 0.0;
  Re := 0.0;
  Im := 0.0;
  for I := 0 to High(X) do
  begin
    Re := Re + X[I] * C;
    Im := Im - X[I] * S;
    Nc := C * Dc - S * Ds;
    S := S * Dc + C * Ds;
    C := Nc;
  end;
  Re := (2.0 * Re) / SumW;
  Im := (2.0 * Im) / SumW;
end;

function BodeTone(const Inp, OutF: TFrame; FReq: Double): TBodePt;
var
  X, Y: TDoubleArray;
  SumX, SumY: Double;
  N: Integer;
  C0, G, A, B, P, Q, Mp, Mq, Cyc: Double;
  XRe, XIm, YRe, YIm, Ph: Double;

  function Mag(C: Double): Double;
  var R, ImVal: Double;
  begin
    ComplexBin(X, SumX, C, R, ImVal);
    Result := Sqrt(R * R + ImVal * ImVal);
  end;

begin
  HannWeighted(Inp.Volts, X, SumX);
  HannWeighted(OutF.Volts, Y, SumY);
  N := Length(X);
  C0 := FReq * Inp.Xinc;
  G := (Sqrt(5.0) - 1.0) * 0.5;
  A := Max(C0 * 0.5, C0 - 1.0 / N);
  B := C0 + 1.0 / N;
  P := B - G * (B - A);
  Q := A + G * (B - A);
  Mp := Mag(P);
  Mq := Mag(Q);
  while (B - A) > C0 * 1e-7 do
  begin
    if Mp < Mq then
    begin
      A := P; P := Q; Mp := Mq;
      Q := A + G * (B - A);
      Mq := Mag(Q);
    end
    else
    begin
      B := Q; Q := P; Mq := Mp;
      P := B - G * (B - A);
      Mp := Mag(P);
    end;
  end;
  Cyc := (A + B) * 0.5;
  ComplexBin(X, SumX, Cyc, XRe, XIm);
  ComplexBin(Y, SumY, Cyc, YRe, YIm);
  Ph := ((ArcTan2(YIm, YRe) - ArcTan2(XIm, XRe)) * 180.0) / Pi;
  Ph := Ph + 540.0;
  Ph := Ph - 360.0 * Floor(Ph / 360.0) - 180.0;
  Result.F := Cyc / Inp.Xinc;
  Result.Db := 20.0 * Log10(Sqrt(YRe * YRe + YIm * YIm) / Max(1e-30, Sqrt(XRe * XRe + XIm * XIm)));
  Result.Ph := Ph;
end;

function UnwrapPhase(const Ph: array of Double): TDoubleArray;
var
  I: Integer;
begin
  SetLength(Result, Length(Ph));
  for I := 0 to High(Ph) do
  begin
    if I = 0 then Result[I] := Ph[I]
    else Result[I] := Ph[I] - 360.0 * Round((Ph[I] - Result[I - 1]) / 360.0);
  end;
end;

function Wrap180(D: Double): Double;
begin
  Result := D - 360.0 * Ceil((D - 180.0) / 360.0);
end;

function Between(A, B, Level: Double; out T: Double): Boolean;
begin
  if (A = B) or ((Level < A) and (Level < B)) or ((Level > A) and (Level > B)) then
    Exit(False);
  T := (Level - A) / (B - A);
  Result := True;
end;

function LogF(const P, Q: TBodePt; T: Double): Double;
begin
  Result := P.F * Power(Q.F / P.F, T);
end;

function ExtremeVal(const Pts: array of TBodePt; At, Dir: Integer; Highest: Boolean): Double;
var
  I: Integer;
begin
  Result := Pts[At].Db;
  I := At + Dir;
  while (I >= 0) and (I < Length(Pts)) do
  begin
    if Highest then Result := Max(Result, Pts[I].Db)
    else Result := Min(Result, Pts[I].Db);
    I := I + Dir;
  end;
end;

function BoundCross(const Pts: array of TBodePt; Centre, Dir: Integer; Level: Double; Notch: Boolean; out OutF: Double): Boolean;
var
  I, J: Integer;
  Beyond: Boolean;
  T: Double;
begin
  Result := False;
  I := Centre;
  J := I + Dir;
  while (J >= 0) and (J < Length(Pts)) do
  begin
    if Notch then Beyond := Pts[J].Db >= Level else Beyond := Pts[J].Db <= Level;
    if Beyond and Between(Pts[I].Db, Pts[J].Db, Level, T) then
    begin
      OutF := LogF(Pts[I], Pts[J], T);
      Exit(True);
    end;
    I := J;
    J := J + Dir;
  end;
end;

procedure WorstMargin(var Kept: TBodeAt; F, V: Double);
begin
  if (not Kept.Valid) or (V < Kept.V) or ((V = Kept.V) and (F < Kept.F)) then
  begin
    Kept.Valid := True;
    Kept.F := F;
    Kept.V := V;
  end;
end;

procedure ComputeMargins(const Pts: array of TBodePt; out Gm, Pm: TBodeAt);
var
  I: Integer;
  A, B, Level, T: Double;
begin
  Gm.Valid := False;
  Pm.Valid := False;
  for I := 0 to High(Pts) - 1 do
  begin
    A := Pts[I].Ph;
    B := A + Wrap180(Pts[I + 1].Ph - A);
    Level := Ceil((Min(A, B) - 180.0) / 360.0) * 360.0 + 180.0;
    while Level <= Max(A, B) do
    begin
      if Between(A, B, Level, T) then
        WorstMargin(Gm, LogF(Pts[I], Pts[I + 1], T), -(Pts[I].Db + T * (Pts[I + 1].Db - Pts[I].Db)));
      Level := Level + 360.0;
    end;
    if Between(Pts[I].Db, Pts[I + 1].Db, 0.0, T) then
      WorstMargin(Pm, LogF(Pts[I], Pts[I + 1], T), Wrap180(180.0 + A + T * (B - A)));
  end;
end;

function PassbandEnd(const Pts: array of TBodePt; Dir: Integer; Peak: Double; out OutDb: Double): Boolean;
const
  FLAT_DB_DEC = 3.0;
  FLAT_SPAN_DEC = 0.3;
  PASSBAND_DB = 20.0;
var
  E, J: Integer;
  Span: Double;
begin
  Result := False;
  if Dir = 1 then E := 0 else E := High(Pts);
  J := E + Dir;
  while (J >= 0) and (J < Length(Pts)) do
  begin
    Span := Abs(Log10(Pts[J].F / Pts[E].F));
    if Span >= FLAT_SPAN_DEC then Break;
    J := J + Dir;
  end;
  if (J < 0) or (J >= Length(Pts)) then Exit;
  Span := Abs(Log10(Pts[J].F / Pts[E].F));
  if (Abs(Pts[J].Db - Pts[E].Db) / Span < FLAT_DB_DEC) and (Pts[E].Db >= Peak - PASSBAND_DB) then
  begin
    OutDb := Pts[E].Db;
    Result := True;
  end;
end;

function ComputeRolloff(const Pts: array of TBodePt; out Slope: Double): Boolean;
var
  I, N: Integer;
  B, P, Q: TBodePt;
  T: Double;
begin
  N := Length(Pts);
  if N < 2 then Exit(False);
  B := Pts[N - 1];
  I := -1;
  for N := 0 to High(Pts) do
    if Pts[N].F >= B.F / 10.0 then begin I := N; Break; end;
  if I < 1 then
    Slope := (B.Db - Pts[0].Db) / Log10(B.F / Pts[0].F)
  else
  begin
    P := Pts[I - 1];
    Q := Pts[I];
    T := Ln(B.F / 10.0 / P.F) / Ln(Q.F / P.F);
    Slope := B.Db - (P.Db + T * (Q.Db - P.Db));
  end;
  Result := True;
end;

function BodeResultsOf(const Pts: array of TBodePt): TBodeResults;
const
  NOTCH_DB = 6.0;
var
  HighIdx, LowIdx, I, C: Integer;
  Below, Above, Rise, DropVal, EndLo, EndHi, RefLevel, Level: Double;
  HasEndLo, HasEndHi: Boolean;
begin
  FillChar(Result, SizeOf(Result), 0);
  ComputeMargins(Pts, Result.Gm, Result.Pm);
  Result.HasSlope := ComputeRolloff(Pts, Result.Slope);
  if Length(Pts) = 0 then Exit;

  HighIdx := 0;
  LowIdx := 0;
  for I := 1 to High(Pts) do
  begin
    if Pts[I].Db > Pts[HighIdx].Db then HighIdx := I;
    if Pts[I].Db < Pts[LowIdx].Db then LowIdx := I;
  end;
  Below := ExtremeVal(Pts, LowIdx, -1, True);
  Above := ExtremeVal(Pts, LowIdx, 1, True);
  Rise := Min(Below, Above) - Pts[LowIdx].Db;
  DropVal := Pts[HighIdx].Db - Max(ExtremeVal(Pts, HighIdx, -1, False), ExtremeVal(Pts, HighIdx, 1, False));
  Result.Notch := (Rise >= NOTCH_DB) and (Rise > DropVal);
  if Result.Notch then C := LowIdx else C := HighIdx;

  Result.HasCentre := True;
  Result.CentreF := Pts[C].F;
  Result.CentreDb := Pts[C].Db;

  HasEndLo := PassbandEnd(Pts, 1, Pts[HighIdx].Db, EndLo);
  HasEndHi := PassbandEnd(Pts, -1, Pts[HighIdx].Db, EndHi);
  if HasEndLo and HasEndHi then RefLevel := Max(EndLo, EndHi)
  else if HasEndLo then RefLevel := EndLo
  else if HasEndHi then RefLevel := EndHi
  else RefLevel := Pts[HighIdx].Db;

  Level := RefLevel - 3.0;
  if Result.Notch then
  begin
    Result.HasF1 := BoundCross(Pts, C, -1, Below - 3.0, True, Result.F1);
    Result.HasF2 := BoundCross(Pts, C, 1, Above - 3.0, True, Result.F2);
  end
  else
  begin
    Result.HasF1 := BoundCross(Pts, C, -1, Level, False, Result.F1);
    Result.HasF2 := BoundCross(Pts, C, 1, Level, False, Result.F2);
  end;
  Result.RefPassband := (HasEndLo or HasEndHi) and (not Result.Notch);
  if Result.HasF1 and Result.HasF2 then
  begin
    Result.HasBw := True;
    Result.Bw := Result.F2 - Result.F1;
  end;
end;

function EmptyRunStat: TRunStat;
begin
  Result.N := 0;
  Result.Mean := 0;
  Result.M2 := 0;
  Result.MinVal := Infinity;
  Result.MaxVal := -Infinity;
end;

function AddRunStat(const S: TRunStat; V: Double): TRunStat;
var
  D: Double;
begin
  Result.N := S.N + 1;
  D := V - S.Mean;
  Result.Mean := S.Mean + D / Result.N;
  Result.M2 := S.M2 + D * (V - Result.Mean);
  Result.MinVal := Min(S.MinVal, V);
  Result.MaxVal := Max(S.MaxVal, V);
end;

function RunStdDev(const S: TRunStat): Double;
begin
  if S.N > 0 then Result := Sqrt(S.M2 / S.N) else Result := 0.0;
end;

procedure ResetMeasStats(var Stats: TMeasStatMap);
var
  Ch: Integer;
  K: TMeasKey;
begin
  for Ch := 0 to 1 do
    for K := Low(TMeasKey) to High(TMeasKey) do
    begin
      Stats[Ch, K].Run := EmptyRunStat;
      Stats[Ch, K].Skipped := 0;
    end;
end;

procedure AddMeasStats(var Stats: TMeasStatMap; Ch: Integer; const M: TMeas);
const
  CLIP_SAFE: set of TMeasKey = [mkFreq, mkPeriod, mkDuty, mkEdges];
var
  K: TMeasKey;
  V: Double;
  Ok: Boolean;
begin
  if (Ch < 0) or (Ch > 1) then Exit;
  for K := Low(TMeasKey) to High(TMeasKey) do
  begin
    V := M.Vals[K];
    Ok := (not IsNan(V)) and (not IsInfinite(V)) and ((not M.Clipped) or (K in CLIP_SAFE));
    if Ok then
      Stats[Ch, K].Run := AddRunStat(Stats[Ch, K].Run, V)
    else
      Inc(Stats[Ch, K].Skipped);
  end;
end;

function ApproxFreqSrc(const Src: string): Boolean;
begin
  Result := (Src = 'SPEC') or (Src = 'CNT?');
end;

function RiseSamples(const V: TSingleArray; A: Integer; Lo, Hi: Double): Double;
var
  I0, I1: Integer;
  T0, T1: Double;
begin
  I0 := A;
  I1 := A;
  while (I0 > 0) and (V[I0] > Lo) do Dec(I0);
  while (I1 < High(V)) and (V[I1] < Hi) do Inc(I1);
  if (V[I0] > Lo) or (V[I1] < Hi) then Exit(NaN);
  if (V[I0 + 1] = V[I0]) or (V[I1] = V[I1 - 1]) then Exit(NaN);
  T0 := I0 + (Lo - V[I0]) / (V[I0 + 1] - V[I0]);
  T1 := (I1 - 1) + (Hi - V[I1 - 1]) / (V[I1] - V[I1 - 1]);
  Result := T1 - T0;
end;

function CrossingInterp(const V: TSingleArray; I: Integer; Mid: Double; Up: Boolean): Double;
var
  J: Integer;
begin
  J := I;
  if Up then
    while (J > 0) and (V[J - 1] > Mid) do Dec(J)
  else
    while (J > 0) and (V[J - 1] < Mid) do Dec(J);
  if (J <= 0) or (V[J] = V[J - 1]) then Exit(J);
  Result := (J - 1) + (Mid - V[J - 1]) / (V[J] - V[J - 1]);
end;

procedure PulseWidths(const V: TSingleArray; Mid, Hyst: Double; out PosW, NegW: Double);
var
  Since: array[0..1] of Double;
  Sum: array[0..1] of Double;
  Count: array[0..1] of Integer;
  Level, NowLvl, I: Integer;
  X: Double;
begin
  Since[0] := NaN; Since[1] := NaN;
  Sum[0] := 0; Sum[1] := 0;
  Count[0] := 0; Count[1] := 0;
  Level := -1;
  for I := 0 to High(V) do
  begin
    if V[I] > Mid + Hyst then NowLvl := 1
    else if V[I] < Mid - Hyst then NowLvl := 0
    else NowLvl := Level;
    if NowLvl = Level then Continue;
    if Level >= 0 then
    begin
      X := CrossingInterp(V, I, Mid, NowLvl = 1);
      if not IsNan(Since[Level]) then
      begin
        Sum[Level] := Sum[Level] + (X - Since[Level]);
        Inc(Count[Level]);
      end;
      Since[NowLvl] := X;
    end;
    Level := NowLvl;
  end;
  if Count[1] > 0 then PosW := Sum[1] / Count[1] else PosW := NaN;
  if Count[0] > 0 then NegW := Sum[0] / Count[0] else NegW := NaN;
end;

function MeasureFrame(const F: TFrame): TMeas;
var
  N, I, HighCnt, RiseCount, A, B: Integer;
  Mn, Mx, LoEnv, HiEnv, Span, Mid, S, S2, Hyst, Mean, Rms: Double;
  YincVal, PosW, NegW, Dummy: Double;
  Rises: array of Integer;
  Armed: Boolean;
begin
  Result.Valid := True;
  Result.Clipped := False;
  Result.Src := 'HOST';
  Result.Pt := F.Xinc;
  for I := 0 to Ord(High(TMeasKey)) do Result.Vals[TMeasKey(I)] := NaN;

  N := Length(F.Volts);
  if N = 0 then Exit;
  Extent(F.Volts, Mn, Mx);
  Span := Mx - Mn;
  Mid := (Mn + Mx) * 0.5;
  S := 0; S2 := 0;
  for I := 0 to N - 1 do
  begin
    S := S + F.Volts[I];
    S2 := S2 + Sqr(Double(F.Volts[I]));
  end;

  Hyst := Span * 0.1;
  SetLength(Rises, N);
  RiseCount := 0;
  Armed := False;
  for I := 0 to N - 1 do
  begin
    if F.Volts[I] < Mid - Hyst then Armed := True
    else if Armed and (F.Volts[I] > Mid + Hyst) then
    begin
      Armed := False;
      Rises[RiseCount] := I;
      Inc(RiseCount);
    end;
  end;

  if (RiseCount > 0) and (Span > 1e-6) then
    Result.Vals[mkRise] := RiseSamples(F.Volts, Rises[0], Mn + 0.1 * Span, Mn + 0.9 * Span) * F.Xinc;

  if RiseCount >= 2 then
  begin
    A := Rises[0];
    B := Rises[RiseCount - 1];
    Result.Vals[mkFreq] := (RiseCount - 1) / ((B - A) * F.Xinc);
    Result.Vals[mkPeriod] := 1.0 / Result.Vals[mkFreq];
    HighCnt := 0;
    for I := A to B - 1 do
      if F.Volts[I] > Mid then Inc(HighCnt);
    Result.Vals[mkDuty] := (100.0 * HighCnt) / (B - A);
  end;

  if Length(F.Lo) > 0 then Extent(F.Lo, LoEnv, Dummy) else LoEnv := Mn;
  if Length(F.Hi) > 0 then Extent(F.Hi, Dummy, HiEnv) else HiEnv := Mx;
  if F.Scale.Valid then YincVal := F.Scale.Yinc else YincVal := 0.0;
  if (HiEnv - LoEnv) > Max(1e-6, 12.0 * YincVal) then
  begin
    PulseWidths(F.Volts, (LoEnv + HiEnv) * 0.5, (HiEnv - LoEnv) * 0.1, PosW, NegW);
    Result.Vals[mkPwid] := PosW * F.Xinc;
    Result.Vals[mkNwid] := NegW * F.Xinc;
  end;

  Mean := S / N;
  Rms := Sqrt(S2 / N);
  Result.Vals[mkVpp] := Span;
  Result.Vals[mkMax] := Mx;
  Result.Vals[mkMin] := Mn;
  Result.Vals[mkMean] := Mean;
  Result.Vals[mkRms] := Rms;
  Result.Vals[mkAcRms] := Sqrt(Max(0.0, Rms * Rms - Mean * Mean));
  Result.Vals[mkEdges] := RiseCount;
end;

// ---- FFT ----

var
  WinCacheType: TFftWindow = fwRECT;
  WinCacheArr: TDoubleArray;
  WinCacheSum: Double = 0;
  TwiddleCos, TwiddleSin: TDoubleArray;
  FftRe, FftIm: TDoubleArray;

procedure GetWindow(Win: TFftWindow; Len: Integer; out W: TDoubleArray; out SumW: Double);
var
  I: Integer;
  X: Double;
begin
  if (WinCacheType <> Win) or (Length(WinCacheArr) <> Len) then
  begin
    SetLength(WinCacheArr, Len);
    WinCacheSum := 0;
    for I := 0 to Len - 1 do
    begin
      if Len > 1 then X := (2.0 * Pi * I) / (Len - 1) else X := 0;
      case Win of
        fwRECT: WinCacheArr[I] := 1.0;
        fwHANN: WinCacheArr[I] := 0.5 - 0.5 * Cos(X);
        fwHAMM: WinCacheArr[I] := 0.54 - 0.46 * Cos(X);
        fwBLACK: WinCacheArr[I] := 0.42 - 0.5 * Cos(X) + 0.08 * Cos(2.0 * X);
      end;
      WinCacheSum := WinCacheSum + WinCacheArr[I];
    end;
    WinCacheType := Win;
  end;
  W := WinCacheArr;
  SumW := WinCacheSum;
end;

procedure GetTwiddles(N: Integer);
var
  K, Half: Integer;
begin
  Half := N div 2;
  if Length(TwiddleCos) <> Half then
  begin
    SetLength(TwiddleCos, Half);
    SetLength(TwiddleSin, Half);
    for K := 0 to Half - 1 do
    begin
      TwiddleCos[K] := Cos((-2.0 * Pi * K) / N);
      TwiddleSin[K] := Sin((-2.0 * Pi * K) / N);
    end;
  end;
end;

procedure FftInPlace(var Re, Im: TDoubleArray);
var
  N, I, J, Bit, Len, Half, Step, K, T, A, B: Integer;
  Tmp, Wr, Wi, Ar, Ai, Br, Bi, Tr, Ti: Double;
begin
  N := Length(Re);
  GetTwiddles(N);
  J := 0;
  for I := 1 to N - 1 do
  begin
    Bit := N shr 1;
    while (J and Bit) <> 0 do
    begin
      J := J xor Bit;
      Bit := Bit shr 1;
    end;
    J := J xor Bit;
    if I < J then
    begin
      Tmp := Re[I]; Re[I] := Re[J]; Re[J] := Tmp;
      Tmp := Im[I]; Im[I] := Im[J]; Im[J] := Tmp;
    end;
  end;

  Len := 2;
  while Len <= N do
  begin
    Half := Len shr 1;
    Step := N div Len;
    I := 0;
    while I < N do
    begin
      T := 0;
      for K := 0 to Half - 1 do
      begin
        Wr := TwiddleCos[T];
        Wi := TwiddleSin[T];
        A := I + K;
        B := A + Half;
        Ar := Re[A]; Ai := Im[A];
        Br := Re[B]; Bi := Im[B];
        Tr := Br * Wr - Bi * Wi;
        Ti := Br * Wi + Bi * Wr;
        Re[A] := Ar + Tr;
        Im[A] := Ai + Ti;
        Re[B] := Ar - Tr;
        Im[B] := Ai - Ti;
        Inc(T, Step);
      end;
      Inc(I, Len);
    end;
    Len := Len shl 1;
  end;
end;

function SpectrumOf(const F: TFrame; Win: TFftWindow): TSpectrum;
var
  L, N, I, K: Integer;
  Mean, SumW, Mult: Double;
  W: TDoubleArray;
begin
  Result.Valid := False;
  L := Length(F.Volts);
  if L < 2 then Exit;
  GetWindow(Win, L, W, SumW);
  N := 1;
  while N < L do N := N shl 1;
  Mean := 0;
  for I := 0 to L - 1 do Mean := Mean + F.Volts[I];
  Mean := Mean / L;

  if Length(FftRe) <> N then
  begin
    SetLength(FftRe, N);
    SetLength(FftIm, N);
  end;
  for I := 0 to L - 1 do
  begin
    FftRe[I] := (F.Volts[I] - Mean) * W[I];
    FftIm[I] := 0.0;
  end;
  for I := L to N - 1 do
  begin
    FftRe[I] := 0.0;
    FftIm[I] := 0.0;
  end;
  FftInPlace(FftRe, FftIm);

  SetLength(Result.Amp, N div 2);
  for K := 0 to High(Result.Amp) do
  begin
    if K = 0 then Mult := 1.0 else Mult := 2.0;
    Result.Amp[K] := (Mult * Sqrt(FftRe[K] * FftRe[K] + FftIm[K] * FftIm[K])) / SumW;
  end;
  Result.TopHz := 1.0 / (2.0 * F.Xinc);
  Result.BinHz := Result.TopHz / Length(Result.Amp);
  Result.ResHz := 1.0 / (L * F.Xinc);
  Result.Valid := True;
end;

function PeakIn(const Amp: TSingleArray; Lo, Hi: Double; out OutBin, OutAmp: Double): Boolean;
var
  FromIdx, ToIdx, K, I: Integer;
  A, B, C, La, Lb, Lc, Curve, Shift: Double;
begin
  FromIdx := Max(1, Round(Lo));
  ToIdx := Min(High(Amp), Round(Hi));
  if FromIdx > ToIdx then Exit(False);
  K := FromIdx;
  for I := FromIdx + 1 to ToIdx do
    if Amp[I] > Amp[K] then K := I;
  A := Amp[K - 1];
  B := Amp[K];
  if K + 1 <= High(Amp) then C := Amp[K + 1] else C := Infinity;
  if not ((A > 0) and (C > 0) and (B >= A) and (B >= C)) then
  begin
    OutBin := K;
    OutAmp := B;
    Exit(True);
  end;
  La := Ln(A); Lb := Ln(B); Lc := Ln(C);
  Curve := La - 2.0 * Lb + Lc;
  if Curve < 0 then Shift := (0.5 * (La - Lc)) / Curve else Shift := 0.0;
  OutBin := K + Shift;
  OutAmp := Exp(Lb - 0.25 * (La - Lc) * Shift);
  Result := True;
end;

function PeakNear(const Sp: TSpectrum; Hz, ReachHz: Double; out OutHz, OutAmp: Double): Boolean;
var
  BinVal: Double;
begin
  if not Sp.Valid or not (Hz <= Sp.TopHz) then Exit(False);
  if PeakIn(Sp.Amp, (Hz - ReachHz) / Sp.BinHz, (Hz + ReachHz) / Sp.BinHz, BinVal, OutAmp) then
  begin
    OutHz := BinVal * Sp.BinHz;
    Exit(True);
  end;
  Result := False;
end;

function FftSpanHz(const Sp: TSpectrum; Span: TFftSpan): Double;
begin
  if Span = fspFULL then Result := Sp.TopHz
  else Result := Min(Sp.TopHz, 1000.0 * Sp.ResHz);
end;

function FindFftPeak(const Sp: TSpectrum; VDivVal: Double; Win: TFftWindow): TFftPeak;
var
  BinVal, AmpVal, Periods: Double;
begin
  if not PeakIn(Sp.Amp, 1, High(Sp.Amp), BinVal, AmpVal) then
  begin
    BinVal := 0; AmpVal := 0;
  end;
  Result.Hz := BinVal * Sp.BinHz;
  Result.Amp := AmpVal;
  Periods := Result.Hz / Sp.ResHz;
  Result.Withheld := fwNone;
  if AmpVal < VDivVal / 50.0 then Result.Withheld := fwNoSignal
  else if Periods < 2.0 then Result.Withheld := fwLow
  else if Result.Hz > Sp.TopHz - 2.0 * Sp.ResHz then Result.Withheld := fwLimit;
  Result.FewPeriods := Periods < 5.0;
  Result.ApproxHz := Win = fwRECT;
  Result.ApproxLevel := (Win = fwRECT) or Result.FewPeriods;
end;

function ComputeFftNotes(Samples, Screen: Integer; Clipped: Boolean; Swing, VDivVal: Double;
  const Peak: TFftPeak; HasPeak: Boolean; SpanHz: Double; Wireless: Boolean): TFftNotes;
begin
  Result := [];
  if (Screen > Samples) and (not Wireless) then Include(Result, fnPartial);
  if (Screen > Samples) and Wireless then Include(Result, fnPartialLink);
  if Clipped then Include(Result, fnClipped);
  if Swing < VDivVal then Include(Result, fnSmall);
  if Samples < MIN_FFT_SAMPLES then Include(Result, fnFew);
  if HasPeak and (Peak.Withheld = fwLow) then Include(Result, fnLow);
  if HasPeak and (Peak.Withheld = fwLimit) then Include(Result, fnLimit);
  if HasPeak and (Peak.Withheld = fwNone) and Peak.FewPeriods then Include(Result, fnPeriods);
  if HasPeak and Peak.ApproxHz then Include(Result, fnRect);
  if HasPeak and (Peak.Withheld <> fwNoSignal) and (Peak.Hz > SpanHz) then Include(Result, fnBeyond);
end;

// ---- TDmmStats & Histogram ----

constructor TDmmStats.Create;
begin
  inherited Create;
  Counts := TCountMap.Create;
  Counts.Sorted := True;
  Clear;
end;

destructor TDmmStats.Destroy;
begin
  Counts.Free;
  inherited Destroy;
end;

procedure TDmmStats.Clear;
begin
  Run := EmptyRunStat;
  Lsd := 0.0;
  BinStep := 0.0;
  Counts.Clear;
end;

procedure TDmmStats.Add(V, ALsd: Double);
var
  Key: Int64;
  Idx, Cur: Integer;
begin
  if (BinStep = 0.0) and (ALsd > 0.0) then
    BinStep := ALsd;
  if BinStep > 0.0 then
  begin
    Key := Round(V / BinStep);
    if Counts.Find(Key, Idx) then
      Counts.Data[Idx] := Counts.Data[Idx] + 1
    else
      Counts.Add(Key, 1);
  end;
  Run := AddRunStat(Run, V);
  if ALsd > Lsd then Lsd := ALsd;
end;

procedure TDmmStats.AssignFrom(Src: TDmmStats);
var
  I: Integer;
begin
  Run := Src.Run;
  Lsd := Src.Lsd;
  BinStep := Src.BinStep;
  Counts.Clear;
  for I := 0 to Src.Counts.Count - 1 do
    Counts.Add(Src.Counts.Keys[I], Src.Counts.Data[I]);
end;

function BuildHistogram(Stats: TDmmStats; Width: Double; Center: Double): THistBinArray;
var
  I, Best, N, Under, Over, B, Cb, Lo, Hi, OutIdx: Integer;
  V: Double;
  InRange: array of Integer;
begin
  Result := nil;
  if (Width <= 0) or (Stats = nil) or (Stats.BinStep <= 0) then Exit;
  Best := -1;
  for I := 0 to Stats.Counts.Count - 1 do
  begin
    N := Stats.Counts.Data[I];
    if N > Best then
    begin
      Best := N;
      Center := Stats.Counts.Keys[I] * Stats.BinStep;
    end;
  end;
  Cb := Round(Center / Width);
  Lo := Cb - 10;
  Hi := Cb + 10;
  for I := 0 to Stats.Counts.Count - 1 do
  begin
    V := Stats.Counts.Keys[I] * Stats.BinStep;
    B := Round(V / Width);
    if Abs(B - Cb) <= 100 then
    begin
      if B < Lo then Lo := B;
      if B > Hi then Hi := B;
    end;
  end;
  SetLength(InRange, Hi - Lo + 1);
  FillChar(InRange[0], Length(InRange) * SizeOf(Integer), 0);
  Under := 0;
  Over := 0;
  for I := 0 to Stats.Counts.Count - 1 do
  begin
    V := Stats.Counts.Keys[I] * Stats.BinStep;
    N := Stats.Counts.Data[I];
    B := Round(V / Width);
    if B < Lo then Inc(Under, N)
    else if B > Hi then Inc(Over, N)
    else Inc(InRange[B - Lo], N);
  end;

  N := Length(InRange) + Ord(Under > 0) + Ord(Over > 0);
  SetLength(Result, N);
  OutIdx := 0;
  if Under > 0 then
  begin
    Result[OutIdx].Value := (Lo - 1) * Width;
    Result[OutIdx].Count := Under;
    Result[OutIdx].Kind := hbkUnder;
    Inc(OutIdx);
  end;
  for I := 0 to High(InRange) do
  begin
    Result[OutIdx].Value := (Lo + I) * Width;
    Result[OutIdx].Count := InRange[I];
    Result[OutIdx].Kind := hbkIn;
    Inc(OutIdx);
  end;
  if Over > 0 then
  begin
    Result[OutIdx].Value := (Hi + 1) * Width;
    Result[OutIdx].Count := Over;
    Result[OutIdx].Kind := hbkOver;
  end;
end;

procedure SpanAtLeast(Mn, Mx, Span: Double; out OutLo, OutHi: Double);
var
  Pad: Double;
begin
  if IsNan(Mn) or IsInfinite(Mn) or IsNan(Mx) or IsInfinite(Mx) then
  begin
    OutLo := -Span * 0.5;
    OutHi := Span * 0.5;
    Exit;
  end;
  Pad := Max(0.0, Span - (Mx - Mn)) * 0.5;
  OutLo := Mn - Pad;
  OutHi := Mx + Pad;
end;

procedure WindowExtent(const T: TDoubleArray; const V: TDoubleArray; const IsGap: array of Boolean;
  Count: Integer; X0, X1: Double; out Lo, Hi: Double);
var
  I: Integer;
begin
  Lo := Infinity;
  Hi := -Infinity;
  I := 0;
  while (I < Count) and (T[I] <= X1) do
  begin
    if not IsGap[I] and ((I + 1 >= Count) or (T[I + 1] >= X0)) then
    begin
      if V[I] < Lo then Lo := V[I];
      if V[I] > Hi then Hi := V[I];
    end;
    Inc(I);
  end;
end;

function HeldIdx(const T: TDoubleArray; Count, NearIdx: Integer; X: Double): Integer;
var
  I: Integer;
begin
  if (Count = 0) or (X > T[Count - 1]) then Exit(-1);
  I := NearIdx;
  if I >= Count then I := Count - 1;
  while (I >= 0) and (T[I] > X) do Dec(I);
  while (I + 1 < Count) and (T[I + 1] <= X) do Inc(I);
  Result := I;
end;

procedure XyAxis(VDivVal, OffsetDiv, Px, Divs: Double; out AtPx, PerV: Double);
begin
  AtPx := Px * 0.5 + (OffsetDiv * Px) / Divs;
  PerV := Px / Divs / VDivVal;
end;

function XyPair(const Frames: TFrameArray; out Fx, Fy: TFrame): Boolean;
var
  I: Integer;
  HasX, HasY: Boolean;
begin
  HasX := False; HasY := False;
  for I := 0 to High(Frames) do
  begin
    if Frames[I].Ch = 0 then begin Fx := Frames[I]; HasX := True; end
    else if Frames[I].Ch = 1 then begin Fy := Frames[I]; HasY := True; end;
  end;
  Result := HasX and HasY and (Length(Fx.Lo) = 0) and (Length(Fy.Lo) = 0) and
            (Fx.Seq = Fy.Seq) and (Length(Fx.Volts) = Length(Fy.Volts));
end;

// ---- CSV reference waveform import ----

function ReducedFrame(const F: TFrame): TFrame;
const
  REF_MAX = 16384;
var
  N, K, M, B, I, EndI: Integer;
  Mn, Mx, V: Double;
begin
  Result := F;
  N := Length(F.Volts);
  K := (N + REF_MAX - 1) div REF_MAX;
  if K <= 1 then Exit;
  M := (N + K - 1) div K;
  SetLength(Result.Lo, M);
  SetLength(Result.Hi, M);
  SetLength(Result.Volts, M);
  for B := 0 to M - 1 do
  begin
    Mn := Infinity;
    Mx := -Infinity;
    EndI := Min(N, (B + 1) * K);
    for I := B * K to EndI - 1 do
    begin
      V := F.Volts[I];
      if V < Mn then Mn := V;
      if V > Mx then Mx := V;
    end;
    Result.Lo[B] := Mn;
    Result.Hi[B] := Mx;
    Result.Volts[B] := (Mn + Mx) * 0.5;
  end;
  Result.Xinc := F.Xinc * K;
end;

function RefsFromCsv(const Text: string; out R0, R1: TFrame; out ErrMsg: string): Boolean;
var
  Lines, Head, Cells: TStringArray;
  N, R, C, Width: Integer;
  Chs: array of Integer;
  SeenCh: array[0..1] of Boolean;
  Times: TDoubleArray;
  Cols: array of TSingleArray;
  V, Xinc: Double;
  Fr: TFrame;
begin
  Result := False;
  R0.Valid := False;
  R1.Valid := False;
  Lines := StringReplace(Text, #13#10, #10, [rfReplaceAll]).Split([#10]);
  while (Length(Lines) > 0) and (Lines[High(Lines)] = '') do
    SetLength(Lines, Length(Lines) - 1);
  if Length(Lines) < 3 then
  begin
    if Length(Lines) = 0 then
      ErrMsg := 'not a scope CSV exported by this app (time_s, CH1_V, CH2_V)'
    else
      ErrMsg := 'the file has fewer than two rows';
    Exit;
  end;
  Head := Lines[0].Split([',']);
  Width := Length(Head);
  if (Width < 2) or (Head[0] <> 'time_s') then
  begin
    ErrMsg := 'not a scope CSV exported by this app (time_s, CH1_V, CH2_V)';
    Exit;
  end;
  SetLength(Chs, Width - 1);
  SeenCh[0] := False; SeenCh[1] := False;
  for C := 1 to Width - 1 do
  begin
    if Head[C] = 'CH1_V' then Chs[C - 1] := 0
    else if Head[C] = 'CH2_V' then Chs[C - 1] := 1
    else
    begin
      ErrMsg := 'not a scope CSV exported by this app (time_s, CH1_V, CH2_V)';
      Exit;
    end;
    if SeenCh[Chs[C - 1]] then
    begin
      ErrMsg := 'duplicate channel column in scope CSV';
      Exit;
    end;
    SeenCh[Chs[C - 1]] := True;
  end;

  N := Length(Lines) - 1;
  SetLength(Times, N);
  SetLength(Cols, Width - 1);
  for C := 0 to High(Cols) do SetLength(Cols[C], N);

  for R := 0 to N - 1 do
  begin
    Cells := Lines[R + 1].Split([',']);
    if Length(Cells) <> Width then
    begin
      ErrMsg := Format('row %d: %d cells, not %d', [R + 2, Length(Cells), Width]);
      Exit;
    end;
    for C := 0 to Width - 1 do
    begin
      if (Cells[C] = '') or (not TryStrToFloat(Cells[C], V, InvariantFS)) or IsNan(V) or IsInfinite(V) then
      begin
        ErrMsg := Format('row %d: "%s" is not a number', [R + 2, Cells[C]]);
        Exit;
      end;
      if C = 0 then Times[R] := V
      else Cols[C - 1][R] := V;
    end;
  end;

  Xinc := (Times[N - 1] - Times[0]) / (N - 1);
  for C := 0 to High(Chs) do
  begin
    FillChar(Fr, SizeOf(Fr), 0);
    Fr.Valid := True;
    Fr.Ch := Chs[C];
    Fr.Seq := 0;
    Fr.Xorig := Times[0];
    Fr.Xinc := Xinc;
    Fr.Volts := Cols[C];
    Fr := ReducedFrame(Fr);
    if Chs[C] = 0 then R0 := Fr else R1 := Fr;
  end;
  Result := True;
end;

end.
