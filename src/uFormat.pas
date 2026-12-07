unit uFormat;

{$mode objfpc}{$H+}{$MINFPCONSTPREC 64}

interface

uses
  SysUtils, Math, DateUtils, uTypes;

var
  InvariantFS: TFormatSettings;

function FmtTime(S: Double): string;
function FmtVolt(V: Double): string;
function FmtCharge(Ah: Double): string;
function FmtHz(F: Double; Compact: Boolean = False): string;
function FmtSps(R: Double): string;
function FmtStable(V: Double; const UnitStr: string; Digits: Integer; PrevExp: Integer; out OutExp: Integer): string;
function FmtStableAuto(V: Double; const UnitStr: string; Digits: Integer): string;
function FmtPrecision(V: Double; SigDigits: Integer): string;
function FmtEntry(V: Double; const UnitStr: string): string;

procedure DmmRangeText(V: Double; const Sc: TDmmScale; Extra: Integer; out NumText, UnitText: string);
procedure DmmValueText(V: Double; const Sc: TDmmScale; Extra: Integer; out NumText, UnitText: string);

function ParseSI(const Text, UnitStr: string; out Val: Double): Boolean;
function ParseHz(const Text: string; out Val: Double): Boolean;
function UnixMsToIso8601(Ms: Int64): string;
function NowUnixMs: Int64;

implementation

function FmtPrecision(V: Double; SigDigits: Integer): string;
var
  S: string;
  P: Integer;
begin
  if IsNan(V) or IsInfinite(V) then Exit('—');
  if V = 0 then Exit('0');
  S := FloatToStrF(V, ffGeneral, SigDigits, 0, InvariantFS);
  // Ensure clean decimal without trailing zeros if ffGeneral left any
  P := Pos('E', UpperCase(S));
  if P = 0 then
  begin
    if Pos('.', S) > 0 then
    begin
      while S.EndsWith('0') do Delete(S, Length(S), 1);
      if S.EndsWith('.') then Delete(S, Length(S), 1);
    end;
  end;
  Result := S;
end;

function FmtTime(S: Double): string;
var
  A: Double;
begin
  if IsNan(S) or IsInfinite(S) then Exit('—');
  A := Abs(S);
  if A = 0 then Exit('0 s');
  if A < 1e-6 then Exit(FmtPrecision(S * 1e9, 4) + ' ns');
  if A < 1e-3 then Exit(FmtPrecision(S * 1e6, 4) + ' µs');
  if A < 1.0 then Exit(FmtPrecision(S * 1e3, 4) + ' ms');
  Result := FmtPrecision(S, 4) + ' s';
end;

function FmtVolt(V: Double): string;
var
  A: Double;
begin
  if IsNan(V) or IsInfinite(V) then Exit('—');
  A := Abs(V);
  if (A <> 0) and (A < 1.0) then Exit(FmtPrecision(V * 1e3, 4) + ' mV');
  Result := FmtPrecision(V, 4) + ' V';
end;

function FmtCharge(Ah: Double): string;
var
  Mah: Int64;
  SignStr: string;
begin
  if Ah < 0 then
    Mah := -Round(Abs(Ah) * 1000.0)
  else
    Mah := Round(Abs(Ah) * 1000.0);
  if Mah = 0 then Exit('0 mAh');
  if Abs(Mah) < 1000 then
    Result := IntToStr(Mah) + ' mAh'
  else
  begin
    if Mah < 0 then SignStr := '-' else SignStr := '';
    Result := SignStr + FormatFloat('0.000', Abs(Mah) / 1000.0, InvariantFS) + ' Ah';
  end;
end;

function FmtHz(F: Double; Compact: Boolean): string;
var
  V: Double;
  U, Num: string;
begin
  if IsNan(F) or IsInfinite(F) then Exit('—');
  if F >= 1e6 then begin V := F / 1e6; U := 'MHz'; end
  else if F >= 1e3 then begin V := F / 1e3; U := 'kHz'; end
  else begin V := F; U := 'Hz'; end;
  if Compact then
    Num := FmtPrecision(V, 3)
  else
    Num := FloatToStrF(V, ffGeneral, 5, 0, InvariantFS);
  Result := Num + ' ' + U;
end;

function FmtSps(R: Double): string;
begin
  if IsNan(R) or IsInfinite(R) or (R <= 0) then Exit('—');
  if R >= 1e9 then Exit(FmtPrecision(R / 1e9, 3) + ' GSa/s');
  if R >= 1e6 then Exit(FmtPrecision(R / 1e6, 3) + ' MSa/s');
  if R >= 1e3 then Exit(FmtPrecision(R / 1e3, 3) + ' kSa/s');
  Result := Format('%.0f Sa/s', [R], InvariantFS);
end;

const
  NO_PREV_EXP = -999;

function FmtStable(V: Double; const UnitStr: string; Digits: Integer; PrevExp: Integer; out OutExp: Integer): string;
const
  SI_PREFIX: array[0..7] of string = ('p', 'n', 'µ', 'm', '', 'k', 'M', 'G');
var
  A, R, X, ValNum: Double;
  Natural, Exp, Dp, Idx: Integer;
  S, FmtStr: string;
begin
  if IsNan(V) or IsInfinite(V) then
  begin
    if PrevExp = NO_PREV_EXP then OutExp := 0 else OutExp := PrevExp;
    Exit('—');
  end;
  A := Abs(V);
  if PrevExp <> NO_PREV_EXP then R := A / Power(10.0, PrevExp) else R := NaN;
  if A > 0 then
    Natural := Floor(Log10(A) / 3.0) * 3
  else if PrevExp <> NO_PREV_EXP then
    Natural := PrevExp
  else
    Natural := 0;

  if (not IsNan(R) and (R >= 0.95) and (R < 1000.0)) or (A = 0) then
  begin
    if PrevExp <> NO_PREV_EXP then Exp := PrevExp else Exp := Natural;
  end
  else
    Exp := Natural;

  if Exp > 9 then Exp := 9;
  if Exp < -12 then Exp := -12;

  X := V / Power(10.0, Exp);
  if X <> 0 then
    Dp := Min(Digits - 1, Max(0, Digits - 1 - Floor(Log10(Abs(X)) + 1e-12)))
  else
    Dp := Digits - 1;
  if Dp < 0 then Dp := 0;

  if Dp = 0 then
    S := Format('%.0f', [X], InvariantFS)
  else
  begin
    FmtStr := '0.' + StringOfChar('0', Dp);
    S := FormatFloat(FmtStr, X, InvariantFS);
  end;

  if TryStrToFloat(S, ValNum, InvariantFS) and (Abs(ValNum) >= 1000.0) and (Exp < 9) then
  begin
    Result := FmtStable(V, UnitStr, Digits, Exp + 3, OutExp);
    Exit;
  end;

  OutExp := Exp;
  Idx := (Exp + 12) div 3;
  if (Idx < 0) or (Idx > 7) then Idx := 4;
  Result := S + ' ' + SI_PREFIX[Idx] + UnitStr;
end;

function FmtStableAuto(V: Double; const UnitStr: string; Digits: Integer): string;
var
  Dummy: Integer;
begin
  Result := FmtStable(V, UnitStr, Digits, NO_PREV_EXP, Dummy);
end;

function FmtEntry(V: Double; const UnitStr: string): string;
var
  S, NumPart, UnitPart: string;
  P: Integer;
begin
  S := FmtStableAuto(V, UnitStr, 9);
  P := Pos(' ', S);
  if P > 0 then
  begin
    NumPart := Copy(S, 1, P - 1);
    UnitPart := Copy(S, P, MaxInt);
    if Pos('.', NumPart) > 0 then
    begin
      while NumPart.EndsWith('0') do Delete(NumPart, Length(NumPart), 1);
      if NumPart.EndsWith('.') then Delete(NumPart, Length(NumPart), 1);
    end;
    Result := NumPart + UnitPart;
  end
  else
    Result := S;
end;

procedure DmmRangeText(V: Double; const Sc: TDmmScale; Extra: Integer; out NumText, UnitText: string);
var
  Dp: Integer;
  FmtStr: string;
begin
  Dp := Max(0, Sc.Dp + Extra);
  if Dp = 0 then
    NumText := Format('%.0f', [V / Sc.Divisor], InvariantFS)
  else
  begin
    FmtStr := '0.' + StringOfChar('0', Dp);
    NumText := FormatFloat(FmtStr, V / Sc.Divisor, InvariantFS);
  end;
  UnitText := Sc.UnitStr;
end;

procedure DmmValueText(V: Double; const Sc: TDmmScale; Extra: Integer; out NumText, UnitText: string);
const
  OHM_EXP: array[0..2] of Integer = (0, 3, 6);
  OHM_UNIT: array[0..2] of string = ('Ω', 'kΩ', 'MΩ');
  CAP_EXP: array[0..2] of Integer = (-12, -9, -6);
  CAP_UNIT: array[0..2] of string = ('pF', 'nF', 'µF');
var
  LastChar: string;
  IsOhm, IsCap: Boolean;
  E, Top, StepExp, Decimals, I: Integer;
  CountsD: Double;
  Counts, Magnitude, Shown: Int64;
  Digits, Number, ChosenUnit: string;
begin
  LastChar := Copy(Sc.UnitStr, Length(Sc.UnitStr), 1);
  // Check UTF-8 Ω (E2 84 A6) or F
  IsOhm := Sc.UnitStr.EndsWith('Ω');
  IsCap := LastChar = 'F';
  if not IsOhm and not IsCap then
  begin
    DmmRangeText(V, Sc, Extra, NumText, UnitText);
    Exit;
  end;
  E := Round(Log10(Sc.Lsd)) - Extra;
  CountsD := V / Power(10.0, E);
  if IsNan(CountsD) or IsInfinite(CountsD) or (Abs(CountsD) > 9e15) then
  begin
    DmmRangeText(V, Sc, Extra, NumText, UnitText);
    Exit;
  end;
  Counts := Round(CountsD);
  Magnitude := Abs(Counts);
  Top := E + Length(IntToStr(Magnitude)) - 1;
  if IsOhm then
  begin
    StepExp := OHM_EXP[0];
    ChosenUnit := OHM_UNIT[0];
    for I := 0 to 2 do
      if OHM_EXP[I] <= Top then
      begin
        StepExp := OHM_EXP[I];
        ChosenUnit := OHM_UNIT[I];
      end;
  end
  else
  begin
    StepExp := CAP_EXP[0];
    ChosenUnit := CAP_UNIT[0];
    for I := 0 to 2 do
      if CAP_EXP[I] <= Top then
      begin
        StepExp := CAP_EXP[I];
        ChosenUnit := CAP_UNIT[I];
      end;
  end;
  if E > StepExp then
    Shown := Magnitude * Round(Power(10.0, E - StepExp))
  else
    Shown := Magnitude;
  if Shown >= Round(Power(10.0, 5 + Extra)) then
  begin
    DmmRangeText(V, Sc, Extra, NumText, UnitText);
    Exit;
  end;
  Decimals := Max(0, StepExp - E);
  Digits := IntToStr(Shown);
  while Length(Digits) < Decimals + 1 do
    Digits := '0' + Digits;
  if Decimals > 0 then
    Number := Copy(Digits, 1, Length(Digits) - Decimals) + '.' + Copy(Digits, Length(Digits) - Decimals + 1, Decimals)
  else
    Number := Digits;
  if (Counts < 0) and (Magnitude > 0) then
    NumText := '-' + Number
  else
    NumText := Number;
  UnitText := ChosenUnit;
end;

function PrefixExpOf(const S: string; out Exp: Integer): Boolean;
begin
  Result := True;
  if S = '' then Exp := 0
  else if S = 'p' then Exp := -12
  else if S = 'n' then Exp := -9
  else if (S = 'u') or (S = 'µ') or (S = 'μ') then Exp := -6
  else if S = 'm' then Exp := -3
  else if (S = 'k') or (S = 'K') then Exp := 3
  else if S = 'M' then Exp := 6
  else if S = 'G' then Exp := 9
  else Result := False;
end;

function ParseSI(const Text, UnitStr: string; out Val: Double): Boolean;
var
  T, Mant, ExpStr, Rest, PrefixChar, LeftDig, RightDig: string;
  I, Len, EVal, PVal: Integer;
  HasDot, HasDig: Boolean;
begin
  Result := False;
  T := Trim(Text);
  if T = '' then Exit;

  // Handle "4k7" notation: [+-]?\d+[pnuµμmkKMG]\d+
  I := 1;
  if (T[I] = '+') or (T[I] = '-') then Inc(I);
  if (I <= Length(T)) and (T[I] >= '0') and (T[I] <= '9') then
  begin
    while (I <= Length(T)) and (T[I] >= '0') and (T[I] <= '9') do Inc(I);
    if I <= Length(T) then
    begin
      // Check single-byte or 2-byte UTF-8 micro prefix
      PrefixChar := '';
      if T[I] in ['p', 'n', 'u', 'm', 'k', 'K', 'M', 'G'] then
      begin
        PrefixChar := T[I];
        Inc(I);
      end
      else if (I + 1 <= Length(T)) and ((Copy(T, I, 2) = 'µ') or (Copy(T, I, 2) = 'μ')) then
      begin
        PrefixChar := Copy(T, I, 2);
        Inc(I, 2);
      end;
      if (PrefixChar <> '') and (I <= Length(T)) and (T[I] >= '0') and (T[I] <= '9') then
      begin
        LeftDig := Copy(T, 1, I - Length(PrefixChar) - 1);
        RightDig := Copy(T, I, MaxInt);
        // Extract trailing unit if any after digits
        T := LeftDig + '.' + RightDig;
        // Wait: digits end where? Put prefix at the end of RightDig
        I := 1;
        while (I <= Length(RightDig)) and (RightDig[I] >= '0') and (RightDig[I] <= '9') do Inc(I);
        T := LeftDig + '.' + Copy(RightDig, 1, I - 1) + PrefixChar + Copy(RightDig, I, MaxInt);
      end;
    end;
  end;

  // Parse mantissa: [+-]?(\d+(\.\d*)?|\.\d+)
  Len := Length(T);
  I := 1;
  if (I <= Len) and ((T[I] = '+') or (T[I] = '-')) then Inc(I);
  HasDot := False;
  HasDig := False;
  while I <= Len do
  begin
    if (T[I] >= '0') and (T[I] <= '9') then
    begin
      HasDig := True;
      Inc(I);
    end
    else if (T[I] = '.') and not HasDot then
    begin
      HasDot := True;
      Inc(I);
    end
    else
      Break;
  end;
  if not HasDig then Exit;
  Mant := Copy(T, 1, I - 1);

  // Optional exponent [eE][+-]?\d+
  ExpStr := '0';
  if (I <= Len) and ((T[I] = 'e') or (T[I] = 'E')) then
  begin
    Inc(I);
    if (I <= Len) and ((T[I] = '+') or (T[I] = '-')) then Inc(I);
    if (I > Len) or (T[I] < '0') or (T[I] > '9') then Exit;
    while (I <= Len) and (T[I] >= '0') and (T[I] <= '9') do Inc(I);
    // Extract from after e/E
    ExpStr := Copy(T, Length(Mant) + 2, I - Length(Mant) - 2);
  end;

  Rest := Trim(Copy(T, I, MaxInt));
  if (UnitStr <> '') and (Length(Rest) >= Length(UnitStr)) and
     SameText(Copy(Rest, Length(Rest) - Length(UnitStr) + 1, Length(UnitStr)), UnitStr) then
    Rest := Trim(Copy(Rest, 1, Length(Rest) - Length(UnitStr)));

  if not PrefixExpOf(Rest, PVal) then Exit;
  if not TryStrToInt(ExpStr, EVal) then Exit;
  if not TryStrToFloat(Mant + 'e' + IntToStr(EVal + PVal), Val, InvariantFS) then Exit;
  Result := not IsNan(Val) and not IsInfinite(Val);
end;

function ParseHz(const Text: string; out Val: Double): Boolean;
begin
  Result := ParseSI(Text, 'Hz', Val) and (Val > 0);
end;

function UnixMsToIso8601(Ms: Int64): string;
var
  DT: TDateTime;
  MSRem: Integer;
begin
  MSRem := Abs(Ms mod 1000);
  DT := UnixToDateTime(Ms div 1000, True);
  Result := FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', DT) +
            Format('.%.3dZ', [MSRem]);
end;

function NowUnixMs: Int64;
var
  DT: TDateTime;
begin
  DT := Now;
  Result := DateTimeToUnix(LocalTimeToUniversal(DT), True) * 1000 + MilliSecondOf(DT);
end;

initialization
  InvariantFS := DefaultFormatSettings;
  InvariantFS.DecimalSeparator := '.';
  InvariantFS.ThousandSeparator := #0;

end.
