unit uPrefs;

{$mode objfpc}{$H+}{$MINFPCONSTPREC 64}

interface

uses
  SysUtils, Classes, IniFiles, uTypes, uDsp, uRecording, uFormat;

type
  TViewPrefs = record
    ThemeChoice: TThemeChoice;
    Cursors: TCursorMode;
    FftWin: TFftWindow;
    FftScale: TFftScale;
    FftSpan: TFftSpan;
    ScopeFolds: set of (sfCh0, sfCh1, sfHor, sfTrig, sfAcq);
    ScopeMeas: array of string; // e.g. '0:freq'
    TrendWin: Integer;
    HasTrendY: Boolean;
    TrendYKey: string;
    TrendYLo: Double;
    TrendYHi: Double;
    Workspaces: array[TMode] of TWorkspace;
    BodeStart: Double;
    BodeStop: Double;
    BodeCustom: Boolean;
    BodePpd: Integer;
    BodeCount: Integer;
    TestRefs: array[TTestFunc] of TTestRef;
    WifiHost: string;
    LastComPort: string;
  end;

  TSavedOffer = record
    Available: Boolean;
    ValidCount: Integer;
    LastTimeSec: Double;
    Meta: TRecordedMeta;
  end;

function AppDataDir: string;
function DefaultViewPrefs: TViewPrefs;
procedure LoadViewPrefs(out P: TViewPrefs);
procedure SaveViewPrefs(const P: TViewPrefs);

function CheckSavedRecording(out Offer: TSavedOffer): Boolean;
function RestoreSavedRecording(Rec: TRecording; Stats: TDmmStats; out Meta: TRecordedMeta; out ErrMsg: string): Boolean;
procedure FlushSavedRecording(Rec: TRecording; Stats: TDmmStats; const Meta: TRecordedMeta; var SavedCount, SavedGen: Integer);
procedure DiscardSavedRecording;

implementation

uses
  Math;

function AppDataDir: string;
begin
  Result := GetAppConfigDir(False);
  if Result = '' then Result := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0))) + 'config\';
  Result := IncludeTrailingPathDelimiter(Result);
  ForceDirectories(Result);
end;

function DefaultViewPrefs: TViewPrefs;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.ThemeChoice := thSystem;
  Result.Cursors := cmOFF;
  Result.FftWin := fwHANN;
  Result.FftScale := fsDBV;
  Result.FftSpan := fspAUTO;
  Result.ScopeFolds := [sfCh0, sfHor, sfTrig];
  Result.ScopeMeas := ['0:freq', '0:amp', '0:vpp', '0:duty', '1:freq', '1:amp', '1:vpp', '1:duty'];
  Result.TrendWin := 0;
  Result.HasTrendY := False;
  Result.Workspaces[mdDmm] := wsLive;
  Result.Workspaces[mdScope] := wsTrace;
  Result.Workspaces[mdGen] := wsOutput;
  Result.Workspaces[mdBode] := wsSweep;
  Result.BodeStart := 10.0;
  Result.BodeStop := 100000.0;
  Result.BodeCustom := False;
  Result.BodePpd := 10;
  Result.BodeCount := 100;
  Result.TestRefs[tfRES].TolStr := '1'; Result.TestRefs[tfRES].Mode := tmPercent;
  Result.TestRefs[tfDIOD].TolStr := '1'; Result.TestRefs[tfDIOD].Mode := tmPercent;
  Result.TestRefs[tfCAP].TolStr := '1'; Result.TestRefs[tfCAP].Mode := tmPercent;
  Result.WifiHost := 'openosc.local';
  Result.LastComPort := '';
end;

procedure LoadViewPrefs(out P: TViewPrefs);
var
  Ini: TIniFile;
  Fn, S: string;
  Parts: TStringArray;
  I: Integer;
  Tf: TTestFunc;
begin
  P := DefaultViewPrefs;
  Fn := AppDataDir + 'prefs.ini';
  if not FileExists(Fn) then Exit;
  Ini := TIniFile.Create(Fn);
  try
    I := Ini.ReadInteger('View', 'Theme', Ord(P.ThemeChoice));
    if (I >= Ord(Low(TThemeChoice))) and (I <= Ord(High(TThemeChoice))) then P.ThemeChoice := TThemeChoice(I);

    I := Ini.ReadInteger('Scope', 'Cursors', Ord(P.Cursors));
    if (I >= Ord(Low(TCursorMode))) and (I <= Ord(High(TCursorMode))) then P.Cursors := TCursorMode(I);

    I := Ini.ReadInteger('Scope', 'FftWin', Ord(P.FftWin));
    if (I >= Ord(Low(TFftWindow))) and (I <= Ord(High(TFftWindow))) then P.FftWin := TFftWindow(I);

    I := Ini.ReadInteger('Scope', 'FftScale', Ord(P.FftScale));
    if (I >= Ord(Low(TFftScale))) and (I <= Ord(High(TFftScale))) then P.FftScale := TFftScale(I);

    I := Ini.ReadInteger('Scope', 'FftSpan', Ord(P.FftSpan));
    if (I >= Ord(Low(TFftSpan))) and (I <= Ord(High(TFftSpan))) then P.FftSpan := TFftSpan(I);

    S := Ini.ReadString('Scope', 'Folds', '');
    if S <> '' then
    begin
      P.ScopeFolds := [];
      if Pos('ch0', S) > 0 then Include(P.ScopeFolds, sfCh0);
      if Pos('ch1', S) > 0 then Include(P.ScopeFolds, sfCh1);
      if Pos('hor', S) > 0 then Include(P.ScopeFolds, sfHor);
      if Pos('trig', S) > 0 then Include(P.ScopeFolds, sfTrig);
      if Pos('acq', S) > 0 then Include(P.ScopeFolds, sfAcq);
    end;

    S := Ini.ReadString('Scope', 'Meas', '');
    if S <> '' then
    begin
      Parts := S.Split([',']);
      if Length(Parts) > MEAS_MAX then SetLength(Parts, MEAS_MAX);
      P.ScopeMeas := Parts;
    end;

    if Ini.ReadInteger('View', 'Schema', 1) >= 2 then
      P.TrendWin := Ini.ReadInteger('Dmm', 'TrendWin', P.TrendWin)
    else
      P.TrendWin := 0;
    P.HasTrendY := Ini.ReadBool('Dmm', 'HasTrendY', False);
    P.TrendYKey := Ini.ReadString('Dmm', 'TrendYKey', '');
    P.TrendYLo := StrToFloatDef(Ini.ReadString('Dmm', 'TrendYLo', '0'), 0, InvariantFS);
    P.TrendYHi := StrToFloatDef(Ini.ReadString('Dmm', 'TrendYHi', '1'), 1, InvariantFS);
    if P.TrendYLo >= P.TrendYHi then P.HasTrendY := False;

    P.BodeStart := StrToFloatDef(Ini.ReadString('Bode', 'Start', '10'), 10, InvariantFS);
    P.BodeStop := StrToFloatDef(Ini.ReadString('Bode', 'Stop', '100000'), 100000, InvariantFS);
    P.BodeCustom := Ini.ReadBool('Bode', 'Custom', False);
    P.BodePpd := Ini.ReadInteger('Bode', 'Ppd', 10);
    P.BodeCount := Ini.ReadInteger('Bode', 'Count', 100);
    if BodeRangeError(P.BodeStart, P.BodeStop) <> '' then
    begin
      P.BodeStart := 10; P.BodeStop := 100000;
    end;

    for Tf := Low(TTestFunc) to High(TTestFunc) do
    begin
      S := 'Test_' + IntToStr(Ord(Tf));
      P.TestRefs[Tf].RefStr := Ini.ReadString(S, 'Ref', '');
      P.TestRefs[Tf].TolStr := Ini.ReadString(S, 'Tol', '1');
      I := Ini.ReadInteger(S, 'Mode', 0);
      if (I = 0) or (I = 1) then P.TestRefs[Tf].Mode := TTolMode(I);
    end;

    P.WifiHost := Ini.ReadString('Connect', 'WifiHost', 'openosc.local');
    P.LastComPort := Ini.ReadString('Connect', 'LastComPort', '');
  finally
    Ini.Free;
  end;
end;

procedure SaveViewPrefs(const P: TViewPrefs);
var
  Ini: TIniFile;
  S: string;
  I: Integer;
  Tf: TTestFunc;
begin
  Ini := TIniFile.Create(AppDataDir + 'prefs.ini');
  try
    Ini.WriteInteger('View', 'Schema', 2);
    Ini.WriteInteger('View', 'Theme', Ord(P.ThemeChoice));
    Ini.WriteInteger('Scope', 'Cursors', Ord(P.Cursors));
    Ini.WriteInteger('Scope', 'FftWin', Ord(P.FftWin));
    Ini.WriteInteger('Scope', 'FftScale', Ord(P.FftScale));
    Ini.WriteInteger('Scope', 'FftSpan', Ord(P.FftSpan));

    S := '';
    if sfCh0 in P.ScopeFolds then S := S + 'ch0,';
    if sfCh1 in P.ScopeFolds then S := S + 'ch1,';
    if sfHor in P.ScopeFolds then S := S + 'hor,';
    if sfTrig in P.ScopeFolds then S := S + 'trig,';
    if sfAcq in P.ScopeFolds then S := S + 'acq,';
    Ini.WriteString('Scope', 'Folds', S);

    S := '';
    for I := 0 to High(P.ScopeMeas) do
    begin
      if I > 0 then S := S + ',';
      S := S + P.ScopeMeas[I];
    end;
    Ini.WriteString('Scope', 'Meas', S);

    Ini.WriteInteger('Dmm', 'TrendWin', P.TrendWin);
    Ini.WriteBool('Dmm', 'HasTrendY', P.HasTrendY);
    Ini.WriteString('Dmm', 'TrendYKey', P.TrendYKey);
    Ini.WriteString('Dmm', 'TrendYLo', FloatToStr(P.TrendYLo, InvariantFS));
    Ini.WriteString('Dmm', 'TrendYHi', FloatToStr(P.TrendYHi, InvariantFS));

    Ini.WriteString('Bode', 'Start', FloatToStr(P.BodeStart, InvariantFS));
    Ini.WriteString('Bode', 'Stop', FloatToStr(P.BodeStop, InvariantFS));
    Ini.WriteBool('Bode', 'Custom', P.BodeCustom);
    Ini.WriteInteger('Bode', 'Ppd', P.BodePpd);
    Ini.WriteInteger('Bode', 'Count', P.BodeCount);

    for Tf := Low(TTestFunc) to High(TTestFunc) do
    begin
      S := 'Test_' + IntToStr(Ord(Tf));
      Ini.WriteString(S, 'Ref', P.TestRefs[Tf].RefStr);
      Ini.WriteString(S, 'Tol', P.TestRefs[Tf].TolStr);
      Ini.WriteInteger(S, 'Mode', Ord(P.TestRefs[Tf].Mode));
    end;

    Ini.WriteString('Connect', 'WifiHost', P.WifiHost);
    Ini.WriteString('Connect', 'LastComPort', P.LastComPort);
  finally
    Ini.Free;
  end;
end;

// ---- Crash-safe DMM recording persistence ----

function RecMetaFile: string; begin Result := AppDataDir + 'dmm_rec.meta'; end;
function RecDataFile: string; begin Result := AppDataDir + 'dmm_rec.bin'; end;

function CheckSavedRecording(out Offer: TSavedOffer): Boolean;
var
  Ini: TIniFile;
  Len: Integer;
begin
  FillChar(Offer, SizeOf(Offer), 0);
  Result := False;
  if (not FileExists(RecMetaFile)) or (not FileExists(RecDataFile)) then Exit;
  Ini := TIniFile.Create(RecMetaFile);
  try
    if Ini.ReadInteger('Meta', 'Schema', 0) <> 1 then Exit;
    Offer.ValidCount := Ini.ReadInteger('Meta', 'Valid', 0);
    Len := Ini.ReadInteger('Meta', 'Length', 0);
    if (Offer.ValidCount <= 0) or (Len <= 0) then Exit;
    Offer.LastTimeSec := StrToFloatDef(Ini.ReadString('Meta', 'Last', '0'), 0, InvariantFS);
    Offer.Meta.Valid := True;
    Offer.Meta.Func := TDmmFunc(Ini.ReadInteger('Meta', 'Func', 0));
    Offer.Meta.Fahrenheit := Ini.ReadBool('Meta', 'Fahrenheit', False);
    Offer.Meta.HasRangeMax := Ini.ReadBool('Meta', 'HasRangeMax', False);
    Offer.Meta.RangeMax := StrToFloatDef(Ini.ReadString('Meta', 'RangeMax', '1'), 1, InvariantFS);
    Offer.Meta.HasTc := Ini.ReadBool('Meta', 'HasTc', False);
    Offer.Meta.Tc := TTcType(Ini.ReadInteger('Meta', 'Tc', 0));
    Offer.Available := True;
    Result := True;
  finally
    Ini.Free;
  end;
end;

function RestoreSavedRecording(Rec: TRecording; Stats: TDmmStats; out Meta: TRecordedMeta; out ErrMsg: string): Boolean;
var
  Ini: TIniFile;
  Fs: TFileStream;
  ExpectedLen, I: Integer;
  T, V: Double;
  Sc: TDmmScale;
begin
  Result := False;
  ErrMsg := '';
  if (not FileExists(RecMetaFile)) or (not FileExists(RecDataFile)) then
  begin
    ErrMsg := 'Saved recording files missing.';
    Exit;
  end;
  Ini := TIniFile.Create(RecMetaFile);
  try
    ExpectedLen := Ini.ReadInteger('Meta', 'Length', 0);
    Meta.Valid := True;
    Meta.Func := TDmmFunc(Ini.ReadInteger('Meta', 'Func', 0));
    Meta.Fahrenheit := Ini.ReadBool('Meta', 'Fahrenheit', False);
    Meta.HasRangeMax := Ini.ReadBool('Meta', 'HasRangeMax', False);
    Meta.RangeMax := StrToFloatDef(Ini.ReadString('Meta', 'RangeMax', '1'), 1, InvariantFS);
    Meta.HasTc := Ini.ReadBool('Meta', 'HasTc', False);
    Meta.Tc := TTcType(Ini.ReadInteger('Meta', 'Tc', 0));
  finally
    Ini.Free;
  end;

  Fs := TFileStream.Create(RecDataFile, fmOpenRead or fmShareDenyWrite);
  try
    if Fs.Size <> Int64(ExpectedLen) * 16 then
    begin
      ErrMsg := 'The saved recording is incomplete and cannot be restored. Discard it to start a new one.';
      Exit;
    end;
    Rec.Clear;
    Stats.Clear;
    Sc := DmmScale(Meta.Func, Meta.RangeMax, Meta.HasRangeMax, Meta.Fahrenheit);
    for I := 0 to ExpectedLen - 1 do
    begin
      Fs.ReadBuffer(T, SizeOf(Double));
      Fs.ReadBuffer(V, SizeOf(Double));
      Rec.Push(T, V, True);
      if not IsNan(V) then
        Stats.Add(V, Sc.Lsd);
    end;
    if Rec.HasData then Rec.Gap(Rec.LastTime);
    Result := True;
  finally
    Fs.Free;
  end;
end;

procedure FlushSavedRecording(Rec: TRecording; Stats: TDmmStats; const Meta: TRecordedMeta; var SavedCount, SavedGen: Integer);
var
  Fs: TFileStream;
  Ini: TIniFile;
  I: Integer;
  T, V: Double;
begin
  if Rec.Valid = 0 then
  begin
    if SavedCount > 0 then
    begin
      DiscardSavedRecording;
      SavedCount := 0;
    end;
    SavedGen := Rec.Gen;
    Exit;
  end;
  if (Rec.Gen = SavedGen) and (Rec.Length = SavedCount) then Exit;

  if (Rec.Gen <> SavedGen) or (not FileExists(RecDataFile)) then
  begin
    Fs := TFileStream.Create(RecDataFile, fmCreate);
    SavedCount := 0;
  end
  else
  begin
    Fs := TFileStream.Create(RecDataFile, fmOpenReadWrite or fmShareDenyWrite);
    Fs.Position := Int64(SavedCount) * 16;
  end;
  try
    for I := SavedCount to Rec.Length - 1 do
    begin
      T := Rec.TimeAt(I);
      V := Rec.ValAt(I);
      Fs.WriteBuffer(T, SizeOf(Double));
      Fs.WriteBuffer(V, SizeOf(Double));
    end;
  finally
    Fs.Free;
  end;

  Ini := TIniFile.Create(RecMetaFile);
  try
    Ini.WriteInteger('Meta', 'Schema', 1);
    Ini.WriteInteger('Meta', 'Length', Rec.Length);
    Ini.WriteInteger('Meta', 'Valid', Rec.Valid);
    Ini.WriteString('Meta', 'Last', FloatToStr(Rec.LastTime, InvariantFS));
    Ini.WriteInteger('Meta', 'Func', Ord(Meta.Func));
    Ini.WriteBool('Meta', 'Fahrenheit', Meta.Fahrenheit);
    Ini.WriteBool('Meta', 'HasRangeMax', Meta.HasRangeMax);
    Ini.WriteString('Meta', 'RangeMax', FloatToStr(Meta.RangeMax, InvariantFS));
    Ini.WriteBool('Meta', 'HasTc', Meta.HasTc);
    Ini.WriteInteger('Meta', 'Tc', Ord(Meta.Tc));
  finally
    Ini.Free;
  end;
  SavedCount := Rec.Length;
  SavedGen := Rec.Gen;
end;

procedure DiscardSavedRecording;
begin
  if FileExists(RecMetaFile) then DeleteFile(RecMetaFile);
  if FileExists(RecDataFile) then DeleteFile(RecDataFile);
end;

end.
