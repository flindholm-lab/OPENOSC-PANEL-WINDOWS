program TestRunner;

{$mode objfpc}{$H+}{$MINFPCONSTPREC 64}

uses
  Windows, SysUtils, Classes, SyncObjs, Math, zstream,
  uTypes, uFormat, uThermocouple, uDsp, uRecording, uDmmTest, uSrZip, uScpiHelpers,
  uTransport, uLink;

var
  TotalTests: Integer = 0;
  FailedTests: Integer = 0;

procedure AssertTrue(Cond: Boolean; const Name: string);
begin
  Inc(TotalTests);
  if not Cond then
  begin
    Inc(FailedTests);
    WriteLn('FAIL: ', Name);
  end;
end;

procedure AssertNear(Actual, Expected, Tol: Double; const Name: string);
begin
  Inc(TotalTests);
  if IsNan(Actual) or (Abs(Actual - Expected) > Tol) then
  begin
    Inc(FailedTests);
    WriteLn('FAIL: ', Name, ' (got ', FloatToStr(Actual, InvariantFS),
      ', expected ', FloatToStr(Expected, InvariantFS), ' +- ', FloatToStr(Tol, InvariantFS), ')');
  end;
end;

procedure AssertEqStr(const Actual, Expected, Name: string);
begin
  Inc(TotalTests);
  if Actual <> Expected then
  begin
    Inc(FailedTests);
    WriteLn('FAIL: ', Name, ' (got "', Actual, '", expected "', Expected, '")');
  end;
end;

procedure TestFormat;
var
  V: Double;
  Num, Un: string;
  Sc: TDmmScale;
begin
  AssertTrue(ParseHz('1k', V) and (Abs(V - 1000.0) < 1e-6), 'ParseHz 1k');
  AssertTrue(ParseHz('2.5 MHz', V) and (Abs(V - 2.5e6) < 1e-3), 'ParseHz 2.5 MHz');
  AssertTrue(ParseHz('440', V) and (Abs(V - 440.0) < 1e-6), 'ParseHz 440');
  AssertTrue(not ParseHz('abc', V), 'ParseHz rejects invalid');

  AssertTrue(ParseSI('4k7', 'Ω', V) and (Abs(V - 4700.0) < 1e-3), 'ParseSI 4k7');
  AssertTrue(ParseSI('10µF', 'F', V) and (Abs(V - 1e-5) < 1e-12), 'ParseSI 10uF');
  AssertTrue(ParseSI('2.2M', 'Ω', V) and (Abs(V - 2.2e6) < 1.0), 'ParseSI 2.2M');
  AssertTrue(not ParseSI('', 'V', V), 'ParseSI rejects empty');

  AssertEqStr(FmtCharge(0.05), '50 mAh', 'FmtCharge 50mAh');
  AssertEqStr(FmtCharge(1.2345), '1.234 Ah', 'FmtCharge 1.234Ah');

  Sc := DmmScale(dfVDC, 6.0, True, False);
  DmmValueText(3.14159, Sc, 0, Num, Un);
  AssertEqStr(Num, '3.1416', 'DmmValueText 3.1416');
  AssertEqStr(Un, 'V', 'DmmValueText unit V');

  AssertTrue(Pos('1970-01-01T00:00:01', UnixMsToIso8601(1000)) = 1, 'UnixMsToIso8601');
end;

procedure TestThermocouple;
var
  Tc: TTcType;
  Emf, Cel: Double;
  T: TTcType;
begin
  AssertTrue(TcOf('K', Tc) and (Tc = tcK), 'TcOf K');
  AssertTrue(TcOf('T', Tc) and (Tc = tcT), 'TcOf T');

  for T := tcB to tcT do
  begin
    Emf := TcEmf(T, 250.0);
    AssertTrue(TcCelsius(T, Emf / 1000.0, 0.0, Cel), 'TcCelsius 250C');
    AssertNear(Cel, 250.0, 0.05, 'Tc round-trip at 250C');
  end;
  AssertTrue(TcCelsius(tcJ, TcEmf(tcJ, 100.0) / 1000.0, 25.0, Cel), 'TcCelsius J with CJC');
  AssertTrue((Cel > 120.0) and (Cel < 130.0), 'TcCelsius J adds cold junction');
end;

procedure TestTypes;
var
  S: TDecSetup;
begin
  AssertTrue(FwAtLeast('0.23.7', '0.22.12'), 'FwAtLeast 0.23.7 >= 0.22.12');
  AssertTrue(not FwAtLeast('0.21.9', '0.22.12'), 'FwAtLeast 0.21.9 < 0.22.12');
  AssertTrue(FwHas('0.23.7', 'v023'), 'FwHas v023 in 0.23.7');
  AssertTrue(not FwHas('0.22.12', 'v023'), 'FwHas no v023 in 0.22.12');

  AssertTrue(BlockedHeader('MMEMory:UPLoad "/tmp/a"'), 'BlockedHeader MMEM:UPL');
  AssertTrue(BlockedHeader('mmem:upl foo'), 'BlockedHeader short MMEM:UPL');
  AssertTrue(BlockedHeader('SYSTem:RECovery'), 'BlockedHeader SYST:REC');
  AssertTrue(not BlockedHeader('MMEM:DOWN "/data/a.csv"'), 'BlockedHeader allows MMEM:DOWN');
  AssertTrue(not BlockedHeader(':STAT:OPER?'), 'BlockedHeader allows normal SCPI');

  AssertNear(GenMaxHz(mdlZT703S, shSIN, '0.23.7'), 223214.0, 1.0, 'GenMaxHz 703S sine dacCap');
  AssertNear(GenMaxHz(mdlZT706S, shSQU, '0.23.7'), 2000000.0, 1.0, 'GenMaxHz 706S square');
  AssertTrue(BodeRangeError(1000, 100) <> '', 'BodeRangeError stop <= start');
  AssertEqStr(BodeRangeError(10, 10000), '', 'BodeRangeError valid');

  S := DefaultDecSetup;
  S.NumVals[dkCanRate] := 500000;
  AssertTrue(DecRefusal(dkFdRate, 250000, S) <> '', 'DecRefusal FD rate below CAN rate');
end;

procedure TestDsp;
var
  F, OutF: TFrame;
  I, N: Integer;
  Sp: TSpectrum;
  Pk: TFftPeak;
  M: TMeas;
  Pt: TBodePt;
  Pts: array[0..4] of TBodePt;
  BRes: TBodeResults;
  St: TDmmStats;
  Hist: THistBinArray;
  R0, R1: TFrame;
  Err: string;
begin
  N := 1024;
  F.Valid := True;
  F.Ch := 0;
  F.Seq := 1;
  F.Xinc := 1.0 / 100000.0; // 100 kS/s
  F.Xorig := 0.0;
  F.Screen := 1024;
  F.Clipped := False;
  F.Win.Valid := False;
  F.Scale.Valid := False;
  SetLength(F.Volts, N);
  for I := 0 to N - 1 do
    F.Volts[I] := 1.0 * Sin(2.0 * Pi * 5000.0 * I * F.Xinc); // 5 kHz, 1Vpk (2Vpp)

  M := MeasureFrame(F);
  AssertTrue(M.Valid, 'MeasureFrame valid');
  AssertNear(M.Vals[mkFreq], 5000.0, 120.0, 'MeasureFrame freq ~5kHz');
  AssertNear(M.Vals[mkVpp], 2.0, 0.05, 'MeasureFrame Vpp ~2V');
  AssertNear(M.Vals[mkRms], Sqrt(0.5), 0.03, 'MeasureFrame RMS ~0.707V');

  Sp := SpectrumOf(F, fwHANN);
  AssertTrue(Sp.Valid, 'SpectrumOf valid');
  Pk := FindFftPeak(Sp, 1.0, fwHANN);
  AssertNear(Pk.Hz, 5000.0, 150.0, 'FindFftPeak ~5kHz');
  AssertTrue(Pk.Withheld = fwNone, 'FindFftPeak not withheld');

  OutF := F;
  OutF.Ch := 1;
  SetLength(OutF.Volts, N);
  for I := 0 to N - 1 do
    OutF.Volts[I] := 0.5 * Sin(2.0 * Pi * 5000.0 * I * F.Xinc - Pi / 4.0); // -6.02 dB, -45 deg
  Pt := BodeTone(F, OutF, 5000.0);
  AssertNear(Pt.Db, -6.0206, 0.08, 'BodeTone gain -6dB');
  AssertNear(Pt.Ph, -45.0, 0.5, 'BodeTone phase -45deg');

  Pts[0].F := 100;  Pts[0].Db := 0.0;  Pts[0].Ph := -5;
  Pts[1].F := 500;  Pts[1].Db := -1.0; Pts[1].Ph := -20;
  Pts[2].F := 1000; Pts[2].Db := -3.0; Pts[2].Ph := -45;
  Pts[3].F := 5000; Pts[3].Db := -14.0; Pts[3].Ph := -80;
  Pts[4].F := 10000; Pts[4].Db := -20.0; Pts[4].Ph := -88;
  BRes := BodeResultsOf(Pts);
  AssertTrue(BRes.HasF2, 'BodeResultsOf finds -3dB upper cutoff');
  AssertNear(BRes.F2, 1000.0, 5.0, 'BodeResultsOf F2 ~1kHz');

  St := TDmmStats.Create;
  try
    St.Add(5.000, 0.001);
    St.Add(5.000, 0.001);
    St.Add(5.001, 0.001);
    St.Add(5.002, 0.001);
    AssertNear(St.Run.Mean, 5.00075, 1e-6, 'TDmmStats Mean');
    Hist := BuildHistogram(St, 0.01, 5.000);
    AssertTrue(Length(Hist) >= 3, 'BuildHistogram non-empty');
  finally
    St.Free;
  end;

  AssertTrue(RefsFromCsv(ScopeCsv([F]), R0, R1, Err), 'RefsFromCsv parses ScopeCsv');
  AssertTrue(R0.Valid and (Length(R0.Volts) = N), 'RefsFromCsv CH1 len');
end;

procedure TestRecording;
var
  Rec: TRecording;
  Tr: TRecTrace;
  I: Integer;
  T0, T1, T2: Double;
begin
  Rec := TRecording.Create;
  try
    for I := 0 to 1099 do
      Rec.Push(I * 0.5, 2.0, True); // 1100 samples = 549.5s at 2A -> 1099 C
    AssertTrue(Rec.Length = 1100, 'Recording length 1100');
    AssertTrue(Rec.Valid = 1100, 'Recording valid 1100');
    AssertNear(Rec.Coulombs, 1099.0, 1e-6, 'Recording Coulombs trapezoidal');
    Rec.Gap(600.0);
    Tr := Rec.Decimate(0.0, 600.0, 200);
    AssertTrue(Tr.Count > 0, 'Recording Decimate produces trace');
    AssertTrue(Tr.GapCount >= 1, 'Recording Decimate tracks gap');

    Rec.Clear;
    T0 := NowUnixMs / 1000.0;
    Sleep(120);
    T1 := NowUnixMs / 1000.0;
    AssertTrue((T1 - T0) > 0.05, 'Unix timestamp double precision preserves sub-second delta');
    for I := 0 to 4 do
      Rec.Push(T0 + I * 0.35, 3.30 + I * 0.01, True);
    T2 := Rec.LastTime;
    AssertTrue((T2 - Rec.FirstTime) > 1.0, 'Recording preserves epoch sub-second span');
    Tr := Rec.Decimate(Rec.FirstTime, Rec.FirstTime + 60.0, 800);
    AssertTrue(Tr.Count = 5, 'Decimate preserves all 5 points in 60s epoch window');
  finally
    Rec.Free;
  end;
end;

procedure TestDmmTest;
var
  Ref: TTestRef;
  Parsed: TTestEntryParsed;
  Trk, NextTrk: TTestTrack;
  Stable, Cap: Boolean;
  Rows: TTestRowArray;
  Sum: TTestSummary;
begin
  Ref.RefStr := '1k';
  Ref.TolStr := '5';
  Ref.Mode := tmPercent;
  Parsed := ParseTestEntry(Ref, 'Ω', 50e6);
  AssertTrue(Parsed.HasRef and Parsed.HasTol and Parsed.HasBand, 'ParseTestEntry 1k 5%');
  AssertNear(Parsed.Band, 50.0, 1e-6, 'ParseTestEntry band 50 ohm');
  AssertTrue(JudgePart(1020.0, Parsed.Ref, Parsed.Band) = tvPASS, 'JudgePart PASS');
  AssertTrue(JudgePart(1080.0, Parsed.Ref, Parsed.Band) = tvFAIL, 'JudgePart FAIL');
  AssertTrue(NoPart(tfRES, False, 0), 'NoPart open circuit');
  AssertTrue(NoPart(tfCAP, True, 0.5e-12), 'NoPart open cap <1pF');

  Trk := NoTestTrack;
  TrackPart(Trk, tfRES, True, 1000.0, 1.0, True, Trk, Stable, Cap);
  AssertTrue(not Cap, 'TrackPart sample 1 not captured');
  TrackPart(Trk, tfRES, True, 1001.0, 1.0, True, Trk, Stable, Cap);
  AssertTrue(not Cap, 'TrackPart sample 2 not captured');
  TrackPart(Trk, tfRES, True, 1000.5, 1.0, True, NextTrk, Stable, Cap);
  AssertTrue(Stable and Cap, 'TrackPart captures after 3 stable samples');

  SetLength(Rows, 2);
  Rows[0].Func := tfRES; Rows[0].V := 1000.0; Rows[0].Verdict := tvPASS;
  Rows[1].Func := tfRES; Rows[1].V := 1080.0; Rows[1].Verdict := tvFAIL;
  Sum := SummarizeBatch(Rows, tfRES);
  AssertTrue(Sum.Valid and (Sum.Passed = 1) and (Sum.Failed = 1), 'SummarizeBatch counts');
  AssertNear(Sum.YieldPct, 50.0, 1e-6, 'SummarizeBatch yield 50%');
end;

procedure TestSrZip;
var
  CheckBytes, ZipBytes: TBytes;
  F: TFrame;
  I: Integer;
begin
  CheckBytes := BytesOf('123456789');
  AssertTrue(Crc32Bytes(CheckBytes) = $CBF43926, 'Crc32Bytes standard check');

  F.Valid := True; F.Ch := 0; F.Xinc := 1e-6; F.Xorig := 0;
  SetLength(F.Volts, 32);
  for I := 0 to 31 do F.Volts[I] := Sin(I * 0.2);
  ZipBytes := SigrokSessionZip([F]);
  AssertTrue((Length(ZipBytes) > 40) and (ZipBytes[0] = Ord('P')) and (ZipBytes[1] = Ord('K')),
    'SigrokSessionZip starts with PK');
end;

procedure TestScpiHelpers;
var
  A, B: TDmmCfg;
  Cmds: TStringArray;
  Pre: TPre;
  Err: string;
  Bin, Gz, Plain, FrmBytes: TBytes;
  Frames: TFrameArray;
  M: TMeas;
  DecRes: TDecRes;
  Evs: TDecEventArray;
  Cs: TCompressionStream;
  RawStream: TMemoryStream;
  Payload, HdrStr, PlainStr: RawByteString;
  Crc, ISize: LongWord;
  CompBytes: TBytes;
begin
  FillChar(A, SizeOf(A), 0);
  FillChar(B, SizeOf(B), 0);
  A.Func := dfVDC; A.Auto := True;
  B.Func := dfRES; B.Auto := True;
  Cmds := DmmDiff(A, B, True);
  AssertTrue(Length(Cmds) >= 1, 'DmmDiff generates change command');
  Cmds := ToMeterCmds(['CONF:VOLT:DC'], True);
  AssertEqStr(Cmds[0], 'DMM:CONF:VOLT:DC', 'ToMeterCmds v022 prefix');

  AssertTrue(ParsePre('0, 0, 4, 1, 1.0E-6, 0.0, 0, 0.001, 0, 128', Pre, Err), 'ParsePre valid');
  AssertTrue(Pre.Points = 4, 'ParsePre points');
  AssertNear(Pre.Yinc, 0.001, 1e-9, 'ParsePre Yinc');

  HdrStr := '7,1'#10'CHAN1,0,0,4,1,1.0E-6,0.0,0,0.01,0,128'#10;
  SetLength(FrmBytes, Length(HdrStr) + 4);
  Move(HdrStr[1], FrmBytes[0], Length(HdrStr));
  FrmBytes[Length(HdrStr) + 0] := 128;
  FrmBytes[Length(HdrStr) + 1] := 178;
  FrmBytes[Length(HdrStr) + 2] := 78;
  FrmBytes[Length(HdrStr) + 3] := 128;
  AssertTrue(ParseFrame(FrmBytes, Frames, Err) and (Length(Frames) = 1), 'ParseFrame 1ch: ' + Err);
  AssertTrue((Frames[0].Seq = 7) and (Length(Frames[0].Volts) = 4), 'ParseFrame seq and points');
  AssertNear(Frames[0].Volts[1], 0.5, 1e-5, 'ParseFrame sample volts +0.5V');

  AssertTrue(ParseMeas('1000,2.0,0.707,1e-3,0.0,-1.0,1.0,0.707,50,10,0,0,2.0,1.0,-1.0,0,CH1', M), 'ParseMeas');
  AssertNear(M.Vals[mkFreq], 1000.0, 1e-6, 'ParseMeas freq');
  AssertEqStr(M.Src, 'CH1', 'ParseMeas src');

  DecRes := ParseDecRes('DONE,UART,3,0,0,0,0,0,0,0,0,0,0,0,abc123,0,0,7');
  AssertEqStr(DecRes.Status, 'DONE', 'ParseDecRes status');
  AssertEqStr(DecRes.Protocol, 'UART', 'ParseDecRes protocol');
  AssertTrue((DecRes.Events = 3) and (DecRes.Hash = 'abc123') and (DecRes.Revision = 7), 'ParseDecRes counts');

  Evs := ParseDecCsv('start_s,kind,id_hex,data_hex,data_ascii,flags,extra'#10'0.001,DATA,0x00,0x41,A,,');
  AssertTrue((Length(Evs) = 1) and (Evs[0].DataAscii = 'A'), 'ParseDecCsv parses 1 event');

  // Build a real RFC 1952 gzip byte buffer and test GunzipBytes
  Payload := 'OpenOSC Gzip Test Payload 1234567890!';
  Bin := BytesOf(Payload);
  Crc := Crc32Bytes(Bin);
  ISize := Length(Bin);
  RawStream := TMemoryStream.Create;
  try
    Cs := TCompressionStream.Create(clDefault, RawStream, True); // skipHeader=True -> raw deflate!
    try
      Cs.WriteBuffer(Bin[0], Length(Bin));
    finally
      Cs.Free;
    end;
    SetLength(CompBytes, RawStream.Size);
    if RawStream.Size > 0 then
    begin
      RawStream.Position := 0;
      RawStream.ReadBuffer(CompBytes[0], RawStream.Size);
    end;
  finally
    RawStream.Free;
  end;
  SetLength(Gz, 10 + Length(CompBytes) + 8);
  Gz[0] := $1F; Gz[1] := $8B; Gz[2] := 8; Gz[3] := 0;
  Gz[4] := 0; Gz[5] := 0; Gz[6] := 0; Gz[7] := 0; Gz[8] := 0; Gz[9] := $FF;
  Move(CompBytes[0], Gz[10], Length(CompBytes));
  Move(Crc, Gz[10 + Length(CompBytes)], 4);
  Move(ISize, Gz[10 + Length(CompBytes) + 4], 4);
  AssertTrue(GunzipBytes(Gz, Plain, Err), 'GunzipBytes succeeds: ' + Err);
  SetString(PlainStr, PAnsiChar(@Plain[0]), Length(Plain));
  AssertEqStr(string(PlainStr), string(Payload), 'GunzipBytes payload matches');
end;

type
  TMockTransport = class(TTransportBase)
  private
    FRxQueue: TBytes;
    FRxLock: TCriticalSection;
    FRxEvent: TEvent;
    FEseVal: string;
    procedure EnqueueText(const S: RawByteString);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Close; override;
    function WriteBytes(const Data: TBytes): Boolean; override;
    function ReadBytes(var Buf: TBytes; MaxLen: Integer; TimeoutMs: Integer): Integer; override;
  end;

constructor TMockTransport.Create;
begin
  inherited Create(lkUsb);
  FClosed := False;
  FRxLock := TCriticalSection.Create;
  FRxEvent := TEvent.Create(nil, True, False, '');
end;

destructor TMockTransport.Destroy;
begin
  Close;
  FRxEvent.Free;
  FRxLock.Free;
  inherited Destroy;
end;

procedure TMockTransport.Close;
begin
  inherited Close;
  if FRxEvent <> nil then FRxEvent.SetEvent;
end;

procedure TMockTransport.EnqueueText(const S: RawByteString);
var
  OldLen: Integer;
begin
  if Length(S) = 0 then Exit;
  FRxLock.Enter;
  try
    OldLen := Length(FRxQueue);
    SetLength(FRxQueue, OldLen + Length(S));
    Move(S[1], FRxQueue[OldLen], Length(S));
    FRxEvent.SetEvent;
  finally
    FRxLock.Leave;
  end;
end;

function TMockTransport.WriteBytes(const Data: TBytes): Boolean;
var
  CmdStr, Line, Clean: string;
  Lines: TStringArray;
  I: Integer;
begin
  if FClosed then Exit(False);
  if Length(Data) = 0 then Exit(True);
  SetString(CmdStr, PAnsiChar(@Data[0]), Length(Data));
  Lines := CmdStr.Split([#10]);
  for I := 0 to High(Lines) do
  begin
    Line := Trim(Lines[I]);
    if Line = '' then Continue;
    if Line = '*IDN?' then
      EnqueueText('OpenOSC,ZT703S,SN0001,0.23.7'#10)
    else if Line.StartsWith('*ESE ') then
      FEseVal := Trim(Copy(Line, 6, MaxInt))
    else if Line = '*ESE?' then
      EnqueueText(RawByteString(FEseVal + #10))
    else if Line = 'WAV:DATA?' then
      EnqueueText('#15ABCDE'#10)
    else if Line = 'ECHO?' then
      EnqueueText('OK'#10)
    else
    begin
      Clean := Line;
      if Pos('?', Clean) > 0 then EnqueueText('1'#10);
    end;
  end;
  Result := True;
end;

function TMockTransport.ReadBytes(var Buf: TBytes; MaxLen: Integer; TimeoutMs: Integer): Integer;
var
  N: Integer;
begin
  if FClosed then Exit(-1);
  if FRxEvent.WaitFor(TimeoutMs) <> wrSignaled then Exit(0);
  if FClosed then Exit(-1);
  FRxLock.Enter;
  try
    N := Min(MaxLen, Length(FRxQueue));
    if N > 0 then
    begin
      Move(FRxQueue[0], Buf[0], N);
      if N < Length(FRxQueue) then
        Move(FRxQueue[N], FRxQueue[0], Length(FRxQueue) - N);
      SetLength(FRxQueue, Length(FRxQueue) - N);
    end;
    if Length(FRxQueue) = 0 then FRxEvent.ResetEvent;
    Result := N;
  finally
    FRxLock.Leave;
  end;
end;

procedure TestScpiLink;
var
  Mock: TMockTransport;
  Link: TScpiLink;
  Idn, OutText, ErrMsg: string;
  Replies: TReplyArray;
begin
  Mock := TMockTransport.Create;
  Link := TScpiLink.Create;
  try
    Link.OpenTransport(Mock);
    AssertTrue(Link.Identify(2, Idn), 'TScpiLink Identify succeeds: ' + Link.LastError);
    AssertEqStr(Idn, 'OpenOSC,ZT703S,SN0001,0.23.7', 'TScpiLink Identify text');

    AssertTrue(Link.Query('ECHO?', OutText, 1500), 'TScpiLink Query ECHO?: ' + Link.LastError);
    AssertEqStr(OutText, 'OK', 'TScpiLink Query text');

    AssertTrue(Link.Run(['WAV:DATA?', 'ECHO?'], 1500, Replies, ErrMsg), 'TScpiLink Run mixed bin+text: ' + ErrMsg);
    AssertTrue(Length(Replies) = 2, 'TScpiLink 2 replies');
    if Length(Replies) = 2 then
    begin
      AssertTrue(Replies[0].IsBin and (Length(Replies[0].Bin) = 5) and (Replies[0].Bin[0] = Ord('A')),
        'TScpiLink IEEE 488.2 block payload');
      AssertTrue((not Replies[1].IsBin) and (Replies[1].Text = 'OK'), 'TScpiLink trailing text reply');
    end;

    AssertTrue(not Link.Run(['MMEM:UPL "/x"'], 1500, Replies, ErrMsg), 'TScpiLink blocks MMEM:UPL');
    AssertTrue(not Link.Run(['SYST:REC'], 1500, Replies, ErrMsg), 'TScpiLink blocks SYST:REC');
    Link.Close;
  finally
    Link.Free;
  end;
end;

begin
  TestFormat;
  TestThermocouple;
  TestTypes;
  TestDsp;
  TestRecording;
  TestDmmTest;
  TestSrZip;
  TestScpiHelpers;
  TestScpiLink;
  WriteLn(Format('Tests run: %d, Failures: %d', [TotalTests, FailedTests]));
  if FailedTests > 0 then Halt(1);
end.
