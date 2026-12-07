unit uDmmTest;

{$mode objfpc}{$H+}{$MINFPCONSTPREC 64}

interface

uses
  SysUtils, Math, uTypes, uFormat;

const
  TEST_ROW_MAX = 10000;
  TEST_CSV_HEADER = 'time,function,measured,unit,reference,tolerance,deviation,verdict';
  TEST_UNIT: array[TTestFunc] of string = ('Ω', 'V', 'F');

type
  TTestEntryParsed = record
    HasRef: Boolean; Ref: Double;
    HasTol: Boolean; Tol: Double;
    HasBand: Boolean; Band: Double;
    RefOk: Boolean;
    TolOk: Boolean;
  end;

  TTestTrack = record
    HasAnchor: Boolean;
    Anchor: Double;
    RunN: Integer;
    HasLast: Boolean;
    LastVal: Double;
  end;

  TTestSummary = record
    Valid: Boolean;
    Passed: Integer;
    Failed: Integer;
    YieldPct: Double;
    N: Integer;
    Mean: Double;
    Sd: Double;
    MinVal: Double;
    MaxVal: Double;
  end;

function IsTestFunc(F: TDmmFunc; out Tf: TTestFunc): Boolean;
function TestFuncToDmm(Tf: TTestFunc): TDmmFunc;
function TestRefMax(Tf: TTestFunc; const Ranges: array of Double): Double;
function ParseTestEntry(const E: TTestRef; const UnitStr: string; MaxVal: Double): TTestEntryParsed;
function JudgePart(M, Ref, Band: Double): TTestVerdict;
function NoPart(Tf: TTestFunc; HasV: Boolean; V: Double): Boolean;
function TrackPart(const T: TTestTrack; Tf: TTestFunc; HasV: Boolean; V, Lsd: Double;
  Judgeable: Boolean; out NextT: TTestTrack; out Stable, Capture: Boolean): Boolean;
procedure AddTestRow(var State: TTestState; const Row: TTestRow; MaxRows: Integer = TEST_ROW_MAX);
function SummarizeBatch(const Rows: TTestRowArray; Tf: TTestFunc): TTestSummary;
function TolText(const E: TTestRef; Tf: TTestFunc): string;
function TestCsvLine(const R: TTestRow): string;
function NoTestTrack: TTestTrack;

implementation

const
  STABLE_N = 3;
  STABLE_LSD = 20.0;
  NO_PART_CAP = 1e-12;
  MAJOR_CHANGE = 0.5;

function NoTestTrack: TTestTrack;
begin
  Result.HasAnchor := False;
  Result.Anchor := 0;
  Result.RunN := 0;
  Result.HasLast := False;
  Result.LastVal := 0;
end;

function IsTestFunc(F: TDmmFunc; out Tf: TTestFunc): Boolean;
begin
  case F of
    dfRES: begin Tf := tfRES; Result := True; end;
    dfDIOD: begin Tf := tfDIOD; Result := True; end;
    dfCAP: begin Tf := tfCAP; Result := True; end;
    else Result := False;
  end;
end;

function TestFuncToDmm(Tf: TTestFunc): TDmmFunc;
begin
  case Tf of
    tfRES: Result := dfRES;
    tfDIOD: Result := dfDIOD;
    tfCAP: Result := dfCAP;
  end;
end;

function TestRefMax(Tf: TTestFunc; const Ranges: array of Double): Double;
var
  I: Integer;
  Top: Double;
  HasTop: Boolean;
  Lo, Hi: Double;
begin
  HasTop := Length(Ranges) > 0;
  Top := 0;
  for I := 0 to High(Ranges) do
    if (I = 0) or (Ranges[I] > Top) then Top := Ranges[I];
  DmmLimits(TestFuncToDmm(Tf), HasTop, Top, 0, False, tcK, False, False, Lo, Hi);
  Result := Hi;
end;

function IsBareNumber(const S: string): Boolean;
var
  T: string;
  V: Double;
  I: Integer;
begin
  T := Trim(S);
  if T = '' then Exit(False);
  for I := 1 to Length(T) do
    if not (T[I] in ['0'..'9', '.', '+', '-', 'e', 'E']) then Exit(False);
  Result := TryStrToFloat(T, V, InvariantFS) and not IsNan(V) and not IsInfinite(V);
end;

function PrefixExpOfVal(V: Double): Integer;
begin
  if V = 0 then Exit(0);
  Result := Floor(Log10(Abs(V)) / 3.0) * 3;
  if Result > 9 then Result := 9;
  if Result < -12 then Result := -12;
end;

function ParseTestEntry(const E: TTestRef; const UnitStr: string; MaxVal: Double): TTestEntryParsed;
var
  TypedTol, V: Double;
  HasTyped, Prefixed: Boolean;
  RefClean: string;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.HasRef := ParseSI(E.RefStr, UnitStr, Result.Ref);
  HasTyped := ParseSI(E.TolStr, UnitStr, TypedTol);
  RefClean := Trim(StringReplace(E.RefStr, UnitStr, '', [rfReplaceAll, rfIgnoreCase]));
  Prefixed := not IsBareNumber(RefClean);
  if HasTyped then
  begin
    if (E.Mode = tmAbsolute) and Result.HasRef and (Result.Ref <> 0) and Prefixed and IsBareNumber(E.TolStr) then
    begin
      if TryStrToFloat(FloatToStr(TypedTol, InvariantFS) + 'e' + IntToStr(PrefixExpOfVal(Result.Ref)), V, InvariantFS) then
      begin
        Result.Tol := V;
        Result.HasTol := True;
      end;
    end
    else
    begin
      Result.Tol := TypedTol;
      Result.HasTol := True;
    end;
  end;
  Result.RefOk := Result.HasRef and (Result.Ref > 0) and (Result.Ref <= MaxVal);
  if Result.HasTol and (Result.Tol > 0) then
  begin
    if E.Mode = tmPercent then Result.TolOk := Result.Tol < 100.0
    else Result.TolOk := (not Result.RefOk) or (Result.Tol < Result.Ref);
  end;
  if Result.RefOk and Result.TolOk then
  begin
    Result.HasBand := True;
    if E.Mode = tmPercent then Result.Band := (Result.Ref * Result.Tol) / 100.0
    else Result.Band := Result.Tol;
  end;
end;

function JudgePart(M, Ref, Band: Double): TTestVerdict;
begin
  if Abs(M - Ref) <= Band * (1.0 + 1e-9) then Result := tvPASS
  else Result := tvFAIL;
end;

function NoPart(Tf: TTestFunc; HasV: Boolean; V: Double): Boolean;
begin
  Result := (not HasV) or (V = 0.0) or ((Tf = tfCAP) and (Abs(V) < NO_PART_CAP));
end;

function TrackPart(const T: TTestTrack; Tf: TTestFunc; HasV: Boolean; V, Lsd: Double;
  Judgeable: Boolean; out NextT: TTestTrack; out Stable, Capture: Boolean): Boolean;
begin
  if (not HasV) or NoPart(Tf, HasV, V) then
  begin
    NextT := NoTestTrack;
    Stable := False;
    Capture := False;
    Exit(True);
  end;
  NextT := T;
  if T.HasAnchor and (Abs(V - T.Anchor) <= Lsd * STABLE_LSD * (1.0 + 1e-9)) then
    NextT.RunN := T.RunN + 1
  else
  begin
    NextT.HasAnchor := True;
    NextT.Anchor := V;
    NextT.RunN := 1;
  end;
  Stable := NextT.RunN >= STABLE_N;
  Capture := Stable and Judgeable and
             ((not T.HasLast) or (Abs(V - T.LastVal) >= MAJOR_CHANGE * Abs(T.LastVal)));
  if Capture then
  begin
    NextT.HasLast := True;
    NextT.LastVal := V;
  end;
  Result := True;
end;

procedure AddTestRow(var State: TTestState; const Row: TTestRow; MaxRows: Integer);
var
  Len, Over, I: Integer;
begin
  Len := Length(State.Rows);
  SetLength(State.Rows, Len + 1);
  State.Rows[Len] := Row;
  Inc(State.Captured);
  Over := Length(State.Rows) - MaxRows;
  if Over > 0 then
  begin
    for I := 0 to MaxRows - 1 do
      State.Rows[I] := State.Rows[I + Over];
    SetLength(State.Rows, MaxRows);
    Inc(State.Dropped, Over);
  end;
end;

function SummarizeBatch(const Rows: TTestRowArray; Tf: TTestFunc): TTestSummary;
var
  I, FromIdx: Integer;
  D, M2: Double;
begin
  FillChar(Result, SizeOf(Result), 0);
  if Length(Rows) = 0 then Exit;
  Result.Valid := True;
  for I := 0 to High(Rows) do
    if Rows[I].Verdict = tvPASS then Inc(Result.Passed);
  Result.Failed := Length(Rows) - Result.Passed;
  Result.YieldPct := (100.0 * Result.Passed) / Length(Rows);

  FromIdx := Length(Rows);
  while (FromIdx > 0) and (Rows[FromIdx - 1].Func = Tf) do Dec(FromIdx);
  M2 := 0;
  Result.MinVal := Infinity;
  Result.MaxVal := -Infinity;
  for I := FromIdx to High(Rows) do
  begin
    Inc(Result.N);
    D := Rows[I].V - Result.Mean;
    Result.Mean := Result.Mean + D / Result.N;
    M2 := M2 + D * (Rows[I].V - Result.Mean);
    Result.MinVal := Min(Result.MinVal, Rows[I].V);
    Result.MaxVal := Max(Result.MaxVal, Rows[I].V);
  end;
  if Result.N > 1 then Result.Sd := Sqrt(M2 / (Result.N - 1)) else Result.Sd := 0.0;
end;

function TolText(const E: TTestRef; Tf: TTestFunc): string;
var
  P: TTestEntryParsed;
begin
  P := ParseTestEntry(E, TEST_UNIT[Tf], Infinity);
  if not P.HasTol then Exit('');
  if E.Mode = tmPercent then Result := FmtPrecision(P.Tol, 9) + '%'
  else Result := FmtEntry(P.Tol, TEST_UNIT[Tf]);
end;

function TestCsvLine(const R: TTestRow): string;
var
  M, RefV, Dev: Double;
  VerdictStr: string;
begin
  M := StrToFloat(FloatToStrF(R.V, ffGeneral, 12, 0, InvariantFS), InvariantFS);
  RefV := StrToFloat(FloatToStrF(R.RefVal, ffGeneral, 12, 0, InvariantFS), InvariantFS);
  Dev := M - RefV;
  if R.Verdict = tvPASS then VerdictStr := 'PASS' else VerdictStr := 'FAIL';
  Result := UnixMsToIso8601(R.TimeUnixMs) + ',' +
            DmmLabel(TestFuncToDmm(R.Func), False, tcK) + ',' +
            FloatToStr(M, InvariantFS) + ',' +
            TEST_UNIT[R.Func] + ',' +
            FloatToStr(RefV, InvariantFS) + ',' +
            R.TolStr + ',' +
            FloatToStrF(Dev, ffGeneral, 12, 0, InvariantFS) + ',' +
            VerdictStr;
end;

end.
