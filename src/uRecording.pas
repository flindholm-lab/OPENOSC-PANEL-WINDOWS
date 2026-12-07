unit uRecording;

{$mode objfpc}{$H+}{$MINFPCONSTPREC 64}

interface

uses
  SysUtils, Classes, Math, uTypes, uFormat;

const
  REC_MAX = 1800000;
  REC_SHIFT = 10;
  REC_CHUNK = 1 shl REC_SHIFT; // 1024
  REC_BSHIFT = 6;
  REC_BLOCK = 1 shl REC_BSHIFT; // 64
  REC_MAX_GAP_S = 2.0;

type
  PRecChunk = ^TRecChunk;
  TRecChunk = record
    T: array[0..REC_CHUNK - 1] of Double;
    V: array[0..REC_CHUNK - 1] of Double; // NaN = gap
    T0: array[0..(REC_CHUNK div REC_BLOCK) - 1] of Double;
    T1: array[0..(REC_CHUNK div REC_BLOCK) - 1] of Double;
    Lo: array[0..(REC_CHUNK div REC_BLOCK) - 1] of Double;
    Tlo: array[0..(REC_CHUNK div REC_BLOCK) - 1] of Double;
    Hi: array[0..(REC_CHUNK div REC_BLOCK) - 1] of Double;
    Thi: array[0..(REC_CHUNK div REC_BLOCK) - 1] of Double;
    Gap: array[0..(REC_CHUNK div REC_BLOCK) - 1] of Byte;
  end;

  TRecTrace = record
    T: TDoubleArray;
    V: TDoubleArray;
    IsGap: array of Boolean;
    Count: Integer;
    Gaps: TDoubleArray;
    GapCount: Integer;
  end;

  TRecording = class
  private
    FChunks: array of PRecChunk;
    FLength: Integer;
    FValid: Integer;
    FGen: Integer;
    FCoulombs: Double;
    FRunT: Double;
    FRunA: Double;
    procedure Charge(TimeSec, A: Double; Joins: Boolean);
    function NewChunk: PRecChunk;
    function GetChunkCount: Integer;
  public
    constructor Create;
    destructor Destroy; override;
    function TimeAt(I: Integer): Double;
    function ValAt(I: Integer): Double;
    function HasData: Boolean;
    function FirstTime: Double;
    function LastTime: Double;
    procedure Push(TimeSec, V: Double; Joins: Boolean = True);
    function Gap(TimeSec: Double): Boolean;
    procedure Clear;
    function Decimate(X0, X1: Double; Cols: Integer = 1200): TRecTrace;
    procedure WriteCsv(Stream: TStream; const LabelStr, UnitStr: string);
    function ChunkPtr(K: Integer): PRecChunk;
    property Length: Integer read FLength;
    property Valid: Integer read FValid;
    property Gen: Integer read FGen;
    property Coulombs: Double read FCoulombs;
    property ChunkCount: Integer read GetChunkCount;
  end;

implementation

type
  TColAccum = record
    Lo, Tlo, Hi, Thi: Double;
    G1, G2: Integer;
  end;

procedure InitCol(out C: TColAccum);
begin
  C.Lo := Infinity; C.Tlo := 0;
  C.Hi := -Infinity; C.Thi := 0;
  C.G1 := -1; C.G2 := -1;
end;

procedure ColLow(var C: TColAccum; V, T: Double);
begin
  if V < C.Lo then begin C.Lo := V; C.Tlo := T; end;
end;

procedure ColHigh(var C: TColAccum; V, T: Double);
begin
  if V >= C.Hi then begin C.Hi := V; C.Thi := T; end;
end;

procedure EnsureTraceCap(var OutT: TRecTrace; Need: Integer);
var
  Cap: Integer;
begin
  Cap := System.Length(OutT.T);
  if Need <= Cap then Exit;
  if Cap = 0 then Cap := 256 else Cap := Cap * 2;
  while Cap < Need do Cap := Cap * 2;
  SetLength(OutT.T, Cap);
  SetLength(OutT.V, Cap);
  SetLength(OutT.IsGap, Cap);
end;

procedure AddTracePt(var OutT: TRecTrace; T, V: Double; Gap: Boolean);
begin
  EnsureTraceCap(OutT, OutT.Count + 1);
  OutT.T[OutT.Count] := T;
  OutT.V[OutT.Count] := V;
  OutT.IsGap[OutT.Count] := Gap;
  Inc(OutT.Count);
end;

procedure EmitCol(const C: TColAccum; R: TRecording; var OutT: TRecTrace);
type
  TPt = record T, V: Double; Gap: Boolean; end;
var
  Pts: array[0..5] of TPt;
  N, I, J: Integer;
  LowFirst: Boolean;
  Tmp: TPt;
  Gs: array[0..1] of Integer;
  GCount, GIdx: Integer;
begin
  if C.G1 < 0 then
  begin
    if C.Lo > C.Hi then Exit;
    LowFirst := C.Tlo <= C.Thi;
    if LowFirst then
    begin
      AddTracePt(OutT, C.Tlo, C.Lo, False);
      if (C.Thi <> C.Tlo) or (C.Hi <> C.Lo) then
        AddTracePt(OutT, C.Thi, C.Hi, False);
    end
    else
    begin
      AddTracePt(OutT, C.Thi, C.Hi, False);
      if (C.Thi <> C.Tlo) or (C.Hi <> C.Lo) then
        AddTracePt(OutT, C.Tlo, C.Lo, False);
    end;
    Exit;
  end;

  if OutT.GapCount >= System.Length(OutT.Gaps) then
  begin
    if System.Length(OutT.Gaps) = 0 then SetLength(OutT.Gaps, 32)
    else SetLength(OutT.Gaps, System.Length(OutT.Gaps) * 2);
  end;
  OutT.Gaps[OutT.GapCount] := R.TimeAt(C.G1);
  Inc(OutT.GapCount);

  N := 0;
  if C.Lo <= C.Hi then
  begin
    LowFirst := C.Tlo <= C.Thi;
    if LowFirst then
    begin
      Pts[N].T := C.Tlo; Pts[N].V := C.Lo; Pts[N].Gap := False; Inc(N);
      if (C.Thi <> C.Tlo) or (C.Hi <> C.Lo) then
      begin
        Pts[N].T := C.Thi; Pts[N].V := C.Hi; Pts[N].Gap := False; Inc(N);
      end;
    end
    else
    begin
      Pts[N].T := C.Thi; Pts[N].V := C.Hi; Pts[N].Gap := False; Inc(N);
      if (C.Thi <> C.Tlo) or (C.Hi <> C.Lo) then
      begin
        Pts[N].T := C.Tlo; Pts[N].V := C.Lo; Pts[N].Gap := False; Inc(N);
      end;
    end;
  end;

  Gs[0] := C.G1;
  if C.G2 = C.G1 then GCount := 1 else begin Gs[1] := C.G2; GCount := 2; end;
  for I := 0 to GCount - 1 do
  begin
    GIdx := Gs[I];
    if (GIdx > 0) and (not IsNan(R.ValAt(GIdx - 1))) then
    begin
      Pts[N].T := R.TimeAt(GIdx);
      Pts[N].V := R.ValAt(GIdx - 1);
      Pts[N].Gap := False;
      Inc(N);
    end;
    Pts[N].T := R.TimeAt(GIdx);
    Pts[N].V := NaN;
    Pts[N].Gap := True;
    Inc(N);
  end;

  for I := 0 to N - 2 do
    for J := I + 1 to N - 1 do
      if Pts[J].T < Pts[I].T then
      begin
        Tmp := Pts[I]; Pts[I] := Pts[J]; Pts[J] := Tmp;
      end;
  for I := 0 to N - 1 do
    AddTracePt(OutT, Pts[I].T, Pts[I].V, Pts[I].Gap);
end;

{ TRecording }

constructor TRecording.Create;
begin
  inherited Create;
  FRunT := NaN;
end;

destructor TRecording.Destroy;
begin
  Clear;
  inherited Destroy;
end;

function TRecording.NewChunk: PRecChunk;
var
  I, BCount: Integer;
begin
  New(Result);
  BCount := REC_CHUNK div REC_BLOCK;
  for I := 0 to BCount - 1 do
  begin
    Result^.Lo[I] := Infinity;
    Result^.Hi[I] := -Infinity;
    Result^.Gap[I] := 0;
  end;
end;

function TRecording.GetChunkCount: Integer;
begin
  Result := System.Length(FChunks);
end;

function TRecording.ChunkPtr(K: Integer): PRecChunk;
begin
  Result := FChunks[K];
end;

function TRecording.TimeAt(I: Integer): Double;
begin
  Result := FChunks[I shr REC_SHIFT]^.T[I and (REC_CHUNK - 1)];
end;

function TRecording.ValAt(I: Integer): Double;
begin
  Result := FChunks[I shr REC_SHIFT]^.V[I and (REC_CHUNK - 1)];
end;

function TRecording.HasData: Boolean;
begin
  Result := FLength > 0;
end;

function TRecording.FirstTime: Double;
begin
  if FLength > 0 then Result := TimeAt(0) else Result := 0.0;
end;

function TRecording.LastTime: Double;
begin
  if FLength > 0 then Result := TimeAt(FLength - 1) else Result := 0.0;
end;

procedure TRecording.Charge(TimeSec, A: Double; Joins: Boolean);
var
  Links: Boolean;
  Dt: Double;
begin
  Links := Joins and (not IsNan(A));
  Dt := TimeSec - FRunT;
  if Links and (not IsNan(FRunT)) and (Dt >= 0) and (Dt <= REC_MAX_GAP_S) then
    FCoulombs := FCoulombs + ((FRunA + A) * 0.5) * Dt;
  if Links then FRunT := TimeSec else FRunT := NaN;
  FRunA := A;
end;

procedure TRecording.Push(TimeSec, V: Double; Joins: Boolean);
var
  I, Slot, B, N: Integer;
  C: PRecChunk;
  T: Double;
begin
  I := FLength;
  Slot := I and (REC_CHUNK - 1);
  if Slot = 0 then
  begin
    N := System.Length(FChunks);
    SetLength(FChunks, N + 1);
    FChunks[N] := NewChunk;
  end;
  C := FChunks[I shr REC_SHIFT];
  B := Slot shr REC_BSHIFT;
  if I > 0 then T := Max(TimeSec, TimeAt(I - 1)) else T := TimeSec;
  Charge(TimeSec, V, Joins);
  C^.T[Slot] := T;
  C^.V[Slot] := V;
  if (Slot and (REC_BLOCK - 1)) = 0 then C^.T0[B] := T;
  C^.T1[B] := T;
  Inc(FLength);
  if IsNan(V) then
  begin
    C^.Gap[B] := 1;
    Exit;
  end;
  Inc(FValid);
  if V < C^.Lo[B] then begin C^.Lo[B] := V; C^.Tlo[B] := T; end;
  if V >= C^.Hi[B] then begin C^.Hi[B] := V; C^.Thi[B] := T; end;
end;

function TRecording.Gap(TimeSec: Double): Boolean;
begin
  if (FLength = 0) or IsNan(ValAt(FLength - 1)) then Exit(False);
  Push(TimeSec, NaN, False);
  Result := True;
end;

procedure TRecording.Clear;
var
  I: Integer;
begin
  for I := 0 to High(FChunks) do
    Dispose(FChunks[I]);
  SetLength(FChunks, 0);
  FLength := 0;
  FValid := 0;
  FCoulombs := 0.0;
  FRunT := NaN;
  FRunA := 0.0;
  Inc(FGen);
end;

function FindIndex(R: TRecording; X: Double): Integer;
var
  Lo, Hi, M: Integer;
begin
  Lo := 0;
  Hi := R.Length;
  while Lo < Hi do
  begin
    M := (Lo + Hi) shr 1;
    if R.TimeAt(M) <= X then Lo := M + 1 else Hi := M;
  end;
  Result := Lo - 1;
end;

function TRecording.Decimate(X0, X1: Double; Cols: Integer): TRecTrace;
var
  EndIdx, I, Slot, B: Integer;
  W, T, V: Double;
  Cur, K: Int64;
  HasCur: Boolean;
  C: TColAccum;
  Ch: PRecChunk;
  StartOfBlock: Boolean;
begin
  Result.Count := 0;
  Result.GapCount := 0;
  Result.T := nil;
  Result.V := nil;
  Result.IsGap := nil;
  Result.Gaps := nil;
  if FLength = 0 then Exit;

  EndIdx := FindIndex(Self, X1);
  if X1 > X0 then W := (X1 - X0) / Cols else W := 1.0;
  HasCur := False;
  Cur := 0;
  InitCol(C);

  I := Max(0, FindIndex(Self, X0));
  while I <= EndIdx do
  begin
    Ch := FChunks[I shr REC_SHIFT];
    Slot := I and (REC_CHUNK - 1);
    B := Slot shr REC_BSHIFT;
    StartOfBlock := (Slot and (REC_BLOCK - 1)) = 0;
    if StartOfBlock then T := Ch^.T0[B] else T := Ch^.T[Slot];
    K := Floor((T - X0) / W);
    if (not HasCur) or (K <> Cur) then
    begin
      if HasCur then EmitCol(C, Self, Result);
      InitCol(C);
      Cur := K;
      HasCur := True;
    end;
    if StartOfBlock and (I + REC_BLOCK - 1 <= EndIdx) and (Ch^.Gap[B] = 0) and
       (Floor((Ch^.T1[B] - X0) / W) = K) then
    begin
      ColLow(C, Ch^.Lo[B], Ch^.Tlo[B]);
      ColHigh(C, Ch^.Hi[B], Ch^.Thi[B]);
      Inc(I, REC_BLOCK);
      Continue;
    end;
    V := Ch^.V[Slot];
    if IsNan(V) then
    begin
      if C.G1 < 0 then C.G1 := I;
      C.G2 := I;
    end
    else
    begin
      ColLow(C, V, T);
      ColHigh(C, V, T);
    end;
    Inc(I);
  end;
  if HasCur then EmitCol(C, Self, Result);
  SetLength(Result.T, Result.Count);
  SetLength(Result.V, Result.Count);
  SetLength(Result.IsGap, Result.Count);
  SetLength(Result.Gaps, Result.GapCount);
end;

procedure TRecording.WriteCsv(Stream: TStream; const LabelStr, UnitStr: string);
var
  Hdr, Line: RawByteString;
  K, J, ChunkLim: Integer;
  Ch: PRecChunk;
  Sb: TStringBuilder;
begin
  Hdr := 'time,function,value,unit'#10;
  Stream.WriteBuffer(Hdr[1], System.Length(Hdr));
  Sb := TStringBuilder.Create;
  try
    for K := 0 to High(FChunks) do
    begin
      Sb.Clear;
      Ch := FChunks[K];
      ChunkLim := Min(REC_CHUNK, FLength - K * REC_CHUNK);
      for J := 0 to ChunkLim - 1 do
      begin
        if not IsNan(Ch^.V[J]) then
        begin
          Sb.Append(UnixMsToIso8601(Round(Ch^.T[J] * 1000.0)));
          Sb.Append(',');
          Sb.Append(LabelStr);
          Sb.Append(',');
          Sb.Append(FloatToStr(Ch^.V[J], InvariantFS));
          Sb.Append(',');
          Sb.Append(UnitStr);
          Sb.Append(#10);
        end;
      end;
      if Sb.Length > 0 then
      begin
        Line := UTF8Encode(Sb.ToString);
        Stream.WriteBuffer(Line[1], System.Length(Line));
      end;
    end;
  finally
    Sb.Free;
  end;
end;

end.
