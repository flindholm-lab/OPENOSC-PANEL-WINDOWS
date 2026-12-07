unit uThemes;

{$mode objfpc}{$H+}

interface

uses
  Windows, Graphics, Registry, SysUtils, Controls, StdCtrls, ExtCtrls, uTypes;

type
  TThemePalette = record
    IsDark: Boolean;
    Accent: TColor;
    Panel: TColor;
    Surface: TColor;
    Border: TColor;
    Success: TColor;
    Danger: TColor;
    Amber: TColor;
    Muted: TColor;
    Canvas: TColor;
    Fg: TColor;
    Command: TColor;
    Ch: array[0..1] of TColor;
    Plot: TColor;
    Grid: TColor;
    Axis: TColor;
    ChartGrid: TColor;
    Fft: TColor;
    OnAccent: TColor;
    OnChannel: TColor;
  end;

function HexToColor(const Hex: string): TColor;
function IsWindowsDarkMode: Boolean;
function ResolveTheme(Choice: TThemeChoice): TResolvedTheme;
function GetPalette(T: TResolvedTheme): TThemePalette;
function BlendColor(C1, C2: TColor; WeightC1: Double): TColor;
function ThemeLabel(Choice: TThemeChoice): string;

implementation

function HexToColor(const Hex: string): TColor;
var
  S: string;
  R, G, B: Byte;
begin
  S := Hex;
  if S.StartsWith('#') then Delete(S, 1, 1);
  R := StrToInt('$' + Copy(S, 1, 2));
  G := StrToInt('$' + Copy(S, 3, 2));
  B := StrToInt('$' + Copy(S, 5, 2));
  Result := RGB(R, G, B);
end;

function IsWindowsDarkMode: Boolean;
var
  Reg: TRegistry;
begin
  Result := True; // default dark
  Reg := TRegistry.Create(KEY_READ);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if Reg.OpenKeyReadOnly('\Software\Microsoft\Microsoft\Windows\CurrentVersion\Themes\Personalize') or
       Reg.OpenKeyReadOnly('\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize') then
    begin
      if Reg.ValueExists('AppsUseLightTheme') then
        Result := Reg.ReadInteger('AppsUseLightTheme') = 0;
    end;
  except
    Result := True;
  end;
  Reg.Free;
end;

function ResolveTheme(Choice: TThemeChoice): TResolvedTheme;
begin
  case Choice of
    thSystem: if IsWindowsDarkMode then Result := rtDark else Result := rtDatasheet;
    thDark: Result := rtDark;
    thCarbon: Result := rtCarbon;
    thDatasheet: Result := rtDatasheet;
    thFrontPanel: Result := rtFrontPanel;
  end;
end;

function GetPalette(T: TResolvedTheme): TThemePalette;
begin
  case T of
    rtDark:
      begin
        Result.IsDark := True;
        Result.Accent := HexToColor('#3b82f6');
        Result.Panel := HexToColor('#161b22');
        Result.Surface := HexToColor('#21262d');
        Result.Border := HexToColor('#30363d');
        Result.Success := HexToColor('#22c55e');
        Result.Danger := HexToColor('#ef4444');
        Result.Amber := HexToColor('#f59e0b');
        Result.Muted := HexToColor('#8b949e');
        Result.Canvas := HexToColor('#0d1117');
        Result.Fg := HexToColor('#f0f6fc');
        Result.Command := HexToColor('#3b82f6');
        Result.Ch[0] := HexToColor('#facc15');
        Result.Ch[1] := HexToColor('#22d3ee');
        Result.Plot := HexToColor('#07090d');
        Result.Grid := HexToColor('#465263');
        Result.Axis := HexToColor('#5a6678');
        Result.ChartGrid := HexToColor('#30363d');
        Result.Fft := HexToColor('#d946ef');
        Result.OnAccent := HexToColor('#ffffff');
        Result.OnChannel := HexToColor('#000000');
      end;
    rtCarbon:
      begin
        Result.IsDark := True;
        Result.Accent := HexToColor('#f4f4f5');
        Result.Panel := HexToColor('#0e0e10');
        Result.Surface := HexToColor('#1c1c20');
        Result.Border := HexToColor('#2c2c32');
        Result.Success := HexToColor('#4ade80');
        Result.Danger := HexToColor('#ff6b6b');
        Result.Amber := HexToColor('#ffa23a');
        Result.Muted := HexToColor('#a1a1aa');
        Result.Canvas := HexToColor('#000000');
        Result.Fg := HexToColor('#f4f4f5');
        Result.Command := HexToColor('#3fd8ff');
        Result.Ch[0] := HexToColor('#ffe14d');
        Result.Ch[1] := HexToColor('#3fd8ff');
        Result.Plot := HexToColor('#000000');
        Result.Grid := HexToColor('#46464f');
        Result.Axis := HexToColor('#62626c');
        Result.ChartGrid := HexToColor('#26262b');
        Result.Fft := HexToColor('#ff6ad5');
        Result.OnAccent := HexToColor('#09090b');
        Result.OnChannel := HexToColor('#000000');
      end;
    rtDatasheet:
      begin
        Result.IsDark := False;
        Result.Accent := HexToColor('#1f5fd0');
        Result.Panel := HexToColor('#ffffff');
        Result.Surface := HexToColor('#f4f6f9');
        Result.Border := HexToColor('#d2d9e3');
        Result.Success := HexToColor('#10703a');
        Result.Danger := HexToColor('#c11f2c');
        Result.Amber := HexToColor('#aa4300');
        Result.Muted := HexToColor('#525f73');
        Result.Canvas := HexToColor('#eef1f5');
        Result.Fg := HexToColor('#101828');
        Result.Command := HexToColor('#1f5fd0');
        Result.Ch[0] := HexToColor('#806000');
        Result.Ch[1] := HexToColor('#006d86');
        Result.Plot := HexToColor('#ffffff');
        Result.Grid := HexToColor('#b4bfce');
        Result.Axis := HexToColor('#8290a5');
        Result.ChartGrid := HexToColor('#e0e5ed');
        Result.Fft := HexToColor('#a31ab0');
        Result.OnAccent := HexToColor('#ffffff');
        Result.OnChannel := HexToColor('#ffffff');
      end;
    rtFrontPanel:
      begin
        Result.IsDark := False;
        Result.Accent := HexToColor('#0a5c66');
        Result.Panel := HexToColor('#e6e9e2');
        Result.Surface := HexToColor('#dce0d8');
        Result.Border := HexToColor('#b3baac');
        Result.Success := HexToColor('#276314');
        Result.Danger := HexToColor('#a31919');
        Result.Amber := HexToColor('#843c00');
        Result.Muted := HexToColor('#434d45');
        Result.Canvas := HexToColor('#d3d7cf');
        Result.Fg := HexToColor('#171d19');
        Result.Command := HexToColor('#0b4f9c');
        Result.Ch[0] := HexToColor('#6e5000');
        Result.Ch[1] := HexToColor('#005b66');
        Result.Plot := HexToColor('#eef0ea');
        Result.Grid := HexToColor('#a9b1a2');
        Result.Axis := HexToColor('#7a8475');
        Result.ChartGrid := HexToColor('#c7cdc0');
        Result.Fft := HexToColor('#851090');
        Result.OnAccent := HexToColor('#ffffff');
        Result.OnChannel := HexToColor('#ffffff');
      end;
  end;
end;

function BlendColor(C1, C2: TColor; WeightC1: Double): TColor;
var
  R1, G1, B1, R2, G2, B2: Byte;
  R, G, B: Byte;
  W: Double;
begin
  W := WeightC1;
  if W < 0 then W := 0;
  if W > 1 then W := 1;
  C1 := ColorToRGB(C1);
  C2 := ColorToRGB(C2);
  R1 := GetRValue(C1); G1 := GetGValue(C1); B1 := GetBValue(C1);
  R2 := GetRValue(C2); G2 := GetGValue(C2); B2 := GetBValue(C2);
  R := Round(R1 * W + R2 * (1.0 - W));
  G := Round(G1 * W + G2 * (1.0 - W));
  B := Round(B1 * W + B2 * (1.0 - W));
  Result := RGB(R, G, B);
end;

function ThemeLabel(Choice: TThemeChoice): string;
begin
  case Choice of
    thSystem: Result := 'System (auto)';
    thDark: Result := 'Dark';
    thCarbon: Result := 'Carbon';
    thDatasheet: Result := 'Datasheet';
    thFrontPanel: Result := 'Front Panel';
  end;
end;

end.
