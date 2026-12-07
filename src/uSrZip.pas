unit uSrZip;

{$mode objfpc}{$H+}{$MINFPCONSTPREC 64}

interface

uses
  SysUtils, Classes, Math, uDsp;

function Crc32Bytes(const B: TBytes): LongWord;
function SigrokSessionZip(const Frames: TFrameArray): TBytes;

implementation

var
  CrcTable: array[0..255] of LongWord;
  CrcInit: Boolean = False;

procedure EnsureCrcTable;
var
  N, K: Integer;
  C: LongWord;
begin
  if CrcInit then Exit;
  for N := 0 to 255 do
  begin
    C := LongWord(N);
    for K := 0 to 7 do
      if (C and 1) <> 0 then C := $EDB88320 xor (C shr 1) else C := C shr 1;
    CrcTable[N] := C;
  end;
  CrcInit := True;
end;

function Crc32Bytes(const B: TBytes): LongWord;
var
  C: LongWord;
  I: Integer;
begin
  EnsureCrcTable;
  C := $FFFFFFFF;
  for I := 0 to High(B) do
    C := CrcTable[(C xor B[I]) and $FF] xor (C shr 8);
  Result := C xor $FFFFFFFF;
end;

procedure WriteU16(S: TStream; V: Word);
begin
  S.WriteBuffer(V, 2);
end;

procedure WriteU32(S: TStream; V: LongWord);
begin
  S.WriteBuffer(V, 4);
end;

procedure WriteZipHeader(S: TStream; Central: Boolean; const NameBytes: TBytes;
  Crc, Len, Offset: LongWord);
const
  DOS_DATE = $0021;
begin
  if Central then WriteU32(S, $02014B50) else WriteU32(S, $04034B50);
  if Central then WriteU16(S, 20);
  WriteU16(S, 20);
  WriteU16(S, 0);
  WriteU16(S, 0);
  WriteU16(S, 0);
  WriteU16(S, DOS_DATE);
  WriteU32(S, Crc);
  WriteU32(S, Len);
  WriteU32(S, Len);
  WriteU16(S, Word(Length(NameBytes)));
  WriteU16(S, 0);
  if Central then
  begin
    WriteU16(S, 0);
    WriteU16(S, 0);
    WriteU16(S, 0);
    WriteU32(S, 0);
    WriteU32(S, Offset);
  end;
  if Length(NameBytes) > 0 then
    S.WriteBuffer(NameBytes[0], Length(NameBytes));
end;

function SigrokSessionZip(const Frames: TFrameArray): TBytes;
type
  TEntry = record
    Name: string;
    Data: TBytes;
    Crc: LongWord;
    Offset: LongWord;
  end;
var
  N, K, Rate: Integer;
  Meta: string;
  Entries: array of TEntry;
  Body, Dir: TMemoryStream;
  NameB, DirB: TBytes;
  DirLen, Offset: LongWord;
begin
  Result := nil;
  if Length(Frames) = 0 then Exit;
  N := Length(Frames[0].Volts);
  for K := 1 to High(Frames) do
    if Length(Frames[K].Volts) < N then N := Length(Frames[K].Volts);

  Rate := Max(1, Round(1.0 / Frames[0].Xinc));
  Meta := '[global]'#10'sigrok version=0.5.2'#10#10'[device 1]'#10 +
          'samplerate=' + IntToStr(Rate) + #10 +
          'total analog=' + IntToStr(Length(Frames)) + #10;
  for K := 0 to High(Frames) do
    Meta := Meta + 'analog' + IntToStr(K + 1) + '=CH' + IntToStr(Frames[K].Ch + 1) + #10;
  Meta := Meta + #10;

  SetLength(Entries, 2 + Length(Frames));
  Entries[0].Name := 'version';
  Entries[0].Data := TEncoding.UTF8.GetBytes('2');
  Entries[1].Name := 'metadata';
  Entries[1].Data := TEncoding.UTF8.GetBytes(Meta);
  for K := 0 to High(Frames) do
  begin
    Entries[2 + K].Name := 'analog-1-' + IntToStr(K + 1) + '-1';
    SetLength(Entries[2 + K].Data, N * SizeOf(Single));
    if N > 0 then
      Move(Frames[K].Volts[0], Entries[2 + K].Data[0], N * SizeOf(Single));
  end;

  Body := TMemoryStream.Create;
  Dir := TMemoryStream.Create;
  try
    for K := 0 to High(Entries) do
    begin
      NameB := TEncoding.UTF8.GetBytes(Entries[K].Name);
      Entries[K].Crc := Crc32Bytes(Entries[K].Data);
      Entries[K].Offset := LongWord(Body.Position);
      WriteZipHeader(Body, False, NameB, Entries[K].Crc, LongWord(Length(Entries[K].Data)), 0);
      if Length(Entries[K].Data) > 0 then
        Body.WriteBuffer(Entries[K].Data[0], Length(Entries[K].Data));
      WriteZipHeader(Dir, True, NameB, Entries[K].Crc, LongWord(Length(Entries[K].Data)), Entries[K].Offset);
    end;
    Offset := LongWord(Body.Position);
    DirLen := LongWord(Dir.Size);
    if DirLen > 0 then
    begin
      SetLength(DirB, DirLen);
      Dir.Position := 0;
      Dir.ReadBuffer(DirB[0], DirLen);
      Body.WriteBuffer(DirB[0], DirLen);
    end;
    WriteU32(Body, $06054B50);
    WriteU16(Body, 0);
    WriteU16(Body, 0);
    WriteU16(Body, Word(Length(Entries)));
    WriteU16(Body, Word(Length(Entries)));
    WriteU32(Body, DirLen);
    WriteU32(Body, Offset);
    WriteU16(Body, 0);

    SetLength(Result, Body.Size);
    Body.Position := 0;
    if Body.Size > 0 then
      Body.ReadBuffer(Result[0], Body.Size);
  finally
    Dir.Free;
    Body.Free;
  end;
end;

end.
