unit uDialogs;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, Controls, Forms, Dialogs, StdCtrls, ExtCtrls, ComCtrls, Graphics,
  uTypes, uFormat, uDsp, uThemes, uDeviceController;

type
  TDlgScreenshot = class(TForm)
  private
    FImg: TImage;
    FBmp: TBitmap;
    FRawBmp: TBytes;
    FBtnSaveBmp: TButton;
    FBtnSavePng: TButton;
    FBtnClose: TButton;
    procedure OnSaveBmp(Sender: TObject);
    procedure OnSavePng(Sender: TObject);
  public
    constructor CreateWithData(AOwner: TComponent; const BmpData: TBytes; const Pal: TThemePalette);
    destructor Destroy; override;
  end;

  TDlgFiles = class(TForm)
  private
    FCtrl: TDeviceController;
    FCurFolder: TFolderKind;
    FFolderBtns: array[TFolderKind] of TButton;
    FList: TListView;
    FLblStatus: TLabel;
    FBtnRefresh: TButton;
    FBtnDownload: TButton;
    FBtnClose: TButton;
    FFiles: TDeviceFileArray;
    FBusy: Boolean;
    procedure SelectFolder(F: TFolderKind);
    procedure OnFolderClick(Sender: TObject);
    procedure OnRefreshClick(Sender: TObject);
    procedure OnDownloadClick(Sender: TObject);
    procedure OnCloseClick(Sender: TObject);
    procedure OnFormClose(Sender: TObject; var CloseAction: TCloseAction);
  public
    constructor CreateWithCtrl(AOwner: TComponent; ACtrl: TDeviceController; const Pal: TThemePalette);
    procedure HandleListReady;
    procedure HandleFileReady;
  end;

  TDlgMeasPicker = class(TForm)
  private
    FPicks: TStringList;
    FChks: array[0..1, TMeasKey] of TCheckBox;
    FFcChks: array[0..1] of TCheckBox;
    FLblCount: TLabel;
    procedure OnChkClick(Sender: TObject);
    procedure UpdateCount;
  public
    constructor CreateWithPicks(AOwner: TComponent; const CurrentPicks: TStringArray; const Pal: TThemePalette);
    destructor Destroy; override;
    function GetPicks: TStringArray;
  end;

implementation

function SizeStr(Bytes: Int64): string;
begin
  if Bytes < 1024 then Result := IntToStr(Bytes) + ' B'
  else if Bytes < 1024 * 1024 then Result := FormatFloat('0.0', Bytes / 1024.0, InvariantFS) + ' KB'
  else Result := FormatFloat('0.00', Bytes / (1024.0 * 1024.0), InvariantFS) + ' MB';
end;

{ TDlgScreenshot }

constructor TDlgScreenshot.CreateWithData(AOwner: TComponent; const BmpData: TBytes; const Pal: TThemePalette);
var
  TopBar, BotBar: TPanel;
  Mem: TMemoryStream;
begin
  inherited CreateNew(AOwner);
  FRawBmp := Copy(BmpData);
  Caption := 'Device Screenshot (DISP:DATA?)';
  Width := 720;
  Height := 520;
  Position := poScreenCenter;
  Color := Pal.Panel;
  Font.Color := Pal.Fg;

  TopBar := TPanel.Create(Self);
  TopBar.Parent := Self;
  TopBar.Align := alTop;
  TopBar.Height := 36;
  TopBar.BevelOuter := bvNone;
  TopBar.Color := Pal.Panel;

  BotBar := TPanel.Create(Self);
  BotBar.Parent := Self;
  BotBar.Align := alBottom;
  BotBar.Height := 44;
  BotBar.BevelOuter := bvNone;
  BotBar.Color := Pal.Panel;

  FBtnSavePng := TButton.Create(Self);
  FBtnSavePng.Parent := BotBar;
  FBtnSavePng.Caption := 'Save PNG...';
  FBtnSavePng.Left := 12; FBtnSavePng.Top := 8; FBtnSavePng.Width := 110; FBtnSavePng.Height := 28;
  FBtnSavePng.OnClick := @OnSavePng;

  FBtnSaveBmp := TButton.Create(Self);
  FBtnSaveBmp.Parent := BotBar;
  FBtnSaveBmp.Caption := 'Save BMP...';
  FBtnSaveBmp.Left := 130; FBtnSaveBmp.Top := 8; FBtnSaveBmp.Width := 110; FBtnSaveBmp.Height := 28;
  FBtnSaveBmp.OnClick := @OnSaveBmp;

  FBtnClose := TButton.Create(Self);
  FBtnClose.Parent := BotBar;
  FBtnClose.Caption := 'Close';
  FBtnClose.ModalResult := mrClose;
  FBtnClose.Left := 620; FBtnClose.Top := 8; FBtnClose.Width := 88; FBtnClose.Height := 28;
  FBtnClose.Anchors := [akRight, akTop];

  FImg := TImage.Create(Self);
  FImg.Parent := Self;
  FImg.Align := alClient;
  FImg.Proportional := True;
  FImg.Center := True;
  FImg.Stretch := True;

  FBmp := TBitmap.Create;
  Mem := TMemoryStream.Create;
  try
    if Length(FRawBmp) > 0 then
    begin
      Mem.WriteBuffer(FRawBmp[0], Length(FRawBmp));
      Mem.Position := 0;
      FBmp.LoadFromStream(Mem);
      FImg.Picture.Assign(FBmp);
    end;
  finally
    Mem.Free;
  end;
end;

destructor TDlgScreenshot.Destroy;
begin
  FBmp.Free;
  inherited Destroy;
end;

procedure TDlgScreenshot.OnSaveBmp(Sender: TObject);
var
  Dlg: TSaveDialog;
  Fs: TFileStream;
begin
  Dlg := TSaveDialog.Create(Self);
  try
    Dlg.Filter := 'Bitmap (*.bmp)|*.bmp';
    Dlg.DefaultExt := 'bmp';
    Dlg.FileName := Format('openosc-screen-%d.bmp', [NowUnixMs]);
    if Dlg.Execute then
    begin
      Fs := TFileStream.Create(Dlg.FileName, fmCreate);
      try
        if Length(FRawBmp) > 0 then Fs.WriteBuffer(FRawBmp[0], Length(FRawBmp));
      finally
        Fs.Free;
      end;
    end;
  finally
    Dlg.Free;
  end;
end;

procedure TDlgScreenshot.OnSavePng(Sender: TObject);
var
  Dlg: TSaveDialog;
  Png: TPortableNetworkGraphic;
begin
  Dlg := TSaveDialog.Create(Self);
  try
    Dlg.Filter := 'PNG image (*.png)|*.png';
    Dlg.DefaultExt := 'png';
    Dlg.FileName := Format('openosc-screen-%d.png', [NowUnixMs]);
    if Dlg.Execute then
    begin
      Png := TPortableNetworkGraphic.Create;
      try
        Png.Assign(FBmp);
        Png.SaveToFile(Dlg.FileName);
      finally
        Png.Free;
      end;
    end;
  finally
    Dlg.Free;
  end;
end;

{ TDlgFiles }

constructor TDlgFiles.CreateWithCtrl(AOwner: TComponent; ACtrl: TDeviceController; const Pal: TThemePalette);
var
  TopBar, BotBar: TPanel;
  F: TFolderKind;
  X: Integer;
  Col: TListColumn;
begin
  inherited CreateNew(AOwner);
  FCtrl := ACtrl;
  Caption := 'Device Files (read-only · live view paused)';
  Width := 680;
  Height := 480;
  Position := poScreenCenter;
  Color := Pal.Panel;
  Font.Color := Pal.Fg;
  OnClose := @OnFormClose;

  TopBar := TPanel.Create(Self);
  TopBar.Parent := Self;
  TopBar.Align := alTop;
  TopBar.Height := 42;
  TopBar.BevelOuter := bvNone;
  TopBar.Color := Pal.Panel;

  X := 10;
  for F := Low(TFolderKind) to High(TFolderKind) do
  begin
    FFolderBtns[F] := TButton.Create(Self);
    FFolderBtns[F].Parent := TopBar;
    FFolderBtns[F].Caption := FOLDER_NAMES[F];
    FFolderBtns[F].Tag := Ord(F);
    FFolderBtns[F].Left := X;
    FFolderBtns[F].Top := 8;
    FFolderBtns[F].Width := 102;
    FFolderBtns[F].Height := 26;
    FFolderBtns[F].OnClick := @OnFolderClick;
    Inc(X, 108);
  end;

  FBtnRefresh := TButton.Create(Self);
  FBtnRefresh.Parent := TopBar;
  FBtnRefresh.Caption := 'Refresh';
  FBtnRefresh.Left := 580; FBtnRefresh.Top := 8; FBtnRefresh.Width := 88; FBtnRefresh.Height := 26;
  FBtnRefresh.Anchors := [akRight, akTop];
  FBtnRefresh.OnClick := @OnRefreshClick;

  BotBar := TPanel.Create(Self);
  BotBar.Parent := Self;
  BotBar.Align := alBottom;
  BotBar.Height := 44;
  BotBar.BevelOuter := bvNone;
  BotBar.Color := Pal.Panel;

  FLblStatus := TLabel.Create(Self);
  FLblStatus.Parent := BotBar;
  FLblStatus.Left := 12; FLblStatus.Top := 14;
  FLblStatus.Caption := 'Loading...';
  FLblStatus.Font.Color := Pal.Muted;

  FBtnDownload := TButton.Create(Self);
  FBtnDownload.Parent := BotBar;
  FBtnDownload.Caption := 'Download...';
  FBtnDownload.Left := 468; FBtnDownload.Top := 8; FBtnDownload.Width := 100; FBtnDownload.Height := 28;
  FBtnDownload.Anchors := [akRight, akTop];
  FBtnDownload.OnClick := @OnDownloadClick;

  FBtnClose := TButton.Create(Self);
  FBtnClose.Parent := BotBar;
  FBtnClose.Caption := 'Close';
  FBtnClose.Left := 576; FBtnClose.Top := 8; FBtnClose.Width := 92; FBtnClose.Height := 28;
  FBtnClose.Anchors := [akRight, akTop];
  FBtnClose.OnClick := @OnCloseClick;

  FList := TListView.Create(Self);
  FList.Parent := Self;
  FList.Align := alClient;
  FList.ViewStyle := vsReport;
  FList.RowSelect := True;
  FList.ReadOnly := True;
  FList.Color := Pal.Canvas;
  FList.Font.Color := Pal.Fg;
  Col := FList.Columns.Add; Col.Caption := 'File Name'; Col.Width := 460;
  Col := FList.Columns.Add; Col.Caption := 'Size'; Col.Width := 120; Col.Alignment := taRightJustify;

  FCtrl.OpenFilesAsync;
  SelectFolder(fkScreenshots);
end;

procedure TDlgFiles.SelectFolder(F: TFolderKind);
var
  I: TFolderKind;
begin
  FCurFolder := F;
  for I := Low(TFolderKind) to High(TFolderKind) do
    FFolderBtns[I].Enabled := I <> F;
  FList.Items.Clear;
  FLblStatus.Caption := 'Listing ' + FOLDER_NAMES[F] + '...';
  FBtnDownload.Enabled := False;
  FCtrl.ListFolderAsync(F);
end;

procedure TDlgFiles.OnFolderClick(Sender: TObject);
begin
  if FBusy then Exit;
  SelectFolder(TFolderKind(TButton(Sender).Tag));
end;

procedure TDlgFiles.OnRefreshClick(Sender: TObject);
begin
  if FBusy then Exit;
  SelectFolder(FCurFolder);
end;

procedure TDlgFiles.OnDownloadClick(Sender: TObject);
var
  Idx: Integer;
begin
  if FBusy or (FList.Selected = nil) then Exit;
  Idx := FList.Selected.Index;
  if (Idx < 0) or (Idx > High(FFiles)) then Exit;
  FBusy := True;
  FBtnDownload.Enabled := False;
  FLblStatus.Caption := 'Downloading ' + FFiles[Idx].Name + '...';
  FCtrl.DownloadFileAsync(FCurFolder, FFiles[Idx]);
end;

procedure TDlgFiles.OnCloseClick(Sender: TObject);
begin
  Close;
end;

procedure TDlgFiles.OnFormClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  FCtrl.CloseFilesAsync;
  CloseAction := caFree;
end;

procedure TDlgFiles.HandleListReady;
var
  Skipped: Integer;
  ErrMsg: string;
  I: Integer;
  Item: TListItem;
begin
  FCtrl.TakePendingFilesList(FFiles, Skipped, ErrMsg);
  FList.Items.BeginUpdate;
  try
    FList.Items.Clear;
    for I := 0 to High(FFiles) do
    begin
      Item := FList.Items.Add;
      Item.Caption := FFiles[I].Name;
      Item.SubItems.Add(SizeStr(FFiles[I].Bytes));
    end;
  finally
    FList.Items.EndUpdate;
  end;
  if ErrMsg <> '' then
    FLblStatus.Caption := 'Listing failed: ' + ErrMsg
  else if Length(FFiles) = 0 then
    FLblStatus.Caption := 'Folder is empty.'
  else if Skipped > 0 then
    FLblStatus.Caption := Format('%d files (%d long-named skipped)', [Length(FFiles), Skipped])
  else
    FLblStatus.Caption := Format('%d files', [Length(FFiles)]);
  FBtnDownload.Enabled := Length(FFiles) > 0;
end;

procedure TDlgFiles.HandleFileReady;
var
  FName, ErrMsg: string;
  Data: TBytes;
  Dlg: TSaveDialog;
  Fs: TFileStream;
begin
  FBusy := False;
  FBtnDownload.Enabled := Length(FFiles) > 0;
  FCtrl.TakePendingFileData(FName, Data, ErrMsg);
  if ErrMsg <> '' then
  begin
    FLblStatus.Caption := FName + ': ' + ErrMsg;
    Exit;
  end;
  FLblStatus.Caption := 'Downloaded ' + FName + ' (' + SizeStr(Length(Data)) + ')';
  Dlg := TSaveDialog.Create(Self);
  try
    Dlg.FileName := FName;
    if Dlg.Execute then
    begin
      Fs := TFileStream.Create(Dlg.FileName, fmCreate);
      try
        if Length(Data) > 0 then Fs.WriteBuffer(Data[0], Length(Data));
      finally
        Fs.Free;
      end;
    end;
  finally
    Dlg.Free;
  end;
end;

{ TDlgMeasPicker }

constructor TDlgMeasPicker.CreateWithPicks(AOwner: TComponent; const CurrentPicks: TStringArray; const Pal: TThemePalette);
var
  I, Ch, RowIdx: Integer;
  K: TMeasKey;
  IdStr: string;
  BtnOk, BtnCancel: TButton;
  BotBar: TPanel;
begin
  inherited CreateNew(AOwner);
  FPicks := TStringList.Create;
  for I := 0 to High(CurrentPicks) do
    FPicks.Add(CurrentPicks[I]);

  Caption := 'Select Oscilloscope Readouts (up to 8)';
  Width := 460;
  Height := 520;
  Position := poScreenCenter;
  Color := Pal.Panel;
  Font.Color := Pal.Fg;

  BotBar := TPanel.Create(Self);
  BotBar.Parent := Self;
  BotBar.Align := alBottom;
  BotBar.Height := 44;
  BotBar.BevelOuter := bvNone;
  BotBar.Color := Pal.Panel;

  FLblCount := TLabel.Create(Self);
  FLblCount.Parent := BotBar;
  FLblCount.Left := 14; FLblCount.Top := 14;
  FLblCount.Font.Color := Pal.Muted;

  BtnOk := TButton.Create(Self);
  BtnOk.Parent := BotBar;
  BtnOk.Caption := 'Apply';
  BtnOk.ModalResult := mrOk;
  BtnOk.Left := 260; BtnOk.Top := 8; BtnOk.Width := 90; BtnOk.Height := 28;

  BtnCancel := TButton.Create(Self);
  BtnCancel.Parent := BotBar;
  BtnCancel.Caption := 'Cancel';
  BtnCancel.ModalResult := mrCancel;
  BtnCancel.Left := 358; BtnCancel.Top := 8; BtnCancel.Width := 90; BtnCancel.Height := 28;

  for Ch := 0 to 1 do
  begin
    with TLabel.Create(Self) do
    begin
      Parent := Self;
      Left := 16 + Ch * 220; Top := 10;
      Caption := 'CH' + IntToStr(Ch + 1);
      Font.Style := [fsBold];
      Font.Color := Pal.Ch[Ch];
    end;

    FFcChks[Ch] := TCheckBox.Create(Self);
    FFcChks[Ch].Parent := Self;
    FFcChks[Ch].Left := 16 + Ch * 220;
    FFcChks[Ch].Top := 34;
    FFcChks[Ch].Width := 200;
    FFcChks[Ch].Caption := 'FC (Hardware Counter)';
    FFcChks[Ch].Font.Color := Pal.Fg;
    IdStr := IntToStr(Ch) + ':fc';
    FFcChks[Ch].Checked := FPicks.IndexOf(IdStr) >= 0;
    FFcChks[Ch].OnClick := @OnChkClick;

    RowIdx := 1;
    for K := Low(TMeasKey) to High(TMeasKey) do
    begin
      FChks[Ch, K] := TCheckBox.Create(Self);
      FChks[Ch, K].Parent := Self;
      FChks[Ch, K].Left := 16 + Ch * 220;
      FChks[Ch, K].Top := 34 + RowIdx * 24;
      FChks[Ch, K].Width := 200;
      FChks[Ch, K].Caption := MEAS_KEY_LABELS[K];
      FChks[Ch, K].Font.Color := Pal.Fg;
      IdStr := IntToStr(Ch) + ':' + MEAS_KEY_IDS[K];
      FChks[Ch, K].Checked := FPicks.IndexOf(IdStr) >= 0;
      FChks[Ch, K].OnClick := @OnChkClick;
      Inc(RowIdx);
    end;
  end;
  UpdateCount;
end;

destructor TDlgMeasPicker.Destroy;
begin
  FPicks.Free;
  inherited Destroy;
end;

procedure TDlgMeasPicker.OnChkClick(Sender: TObject);
var
  Ch: Integer;
  K: TMeasKey;
  Cnt: Integer;
  Chk: TCheckBox;
begin
  Chk := Sender as TCheckBox;
  Cnt := 0;
  for Ch := 0 to 1 do
  begin
    if FFcChks[Ch].Checked then Inc(Cnt);
    for K := Low(TMeasKey) to High(TMeasKey) do
      if FChks[Ch, K].Checked then Inc(Cnt);
  end;
  if Cnt > MEAS_MAX then
  begin
    Chk.Checked := False;
    Exit;
  end;
  UpdateCount;
end;

procedure TDlgMeasPicker.UpdateCount;
var
  Ch, Cnt: Integer;
  K: TMeasKey;
begin
  Cnt := 0;
  for Ch := 0 to 1 do
  begin
    if FFcChks[Ch].Checked then Inc(Cnt);
    for K := Low(TMeasKey) to High(TMeasKey) do
      if FChks[Ch, K].Checked then Inc(Cnt);
  end;
  FLblCount.Caption := Format('%d / %d selected', [Cnt, MEAS_MAX]);
end;

function TDlgMeasPicker.GetPicks: TStringArray;
var
  Ch, N: Integer;
  K: TMeasKey;
begin
  SetLength(Result, MEAS_MAX);
  N := 0;
  for Ch := 0 to 1 do
  begin
    if FFcChks[Ch].Checked and (N < MEAS_MAX) then
    begin
      Result[N] := IntToStr(Ch) + ':fc';
      Inc(N);
    end;
    for K := Low(TMeasKey) to High(TMeasKey) do
      if FChks[Ch, K].Checked and (N < MEAS_MAX) then
      begin
        Result[N] := IntToStr(Ch) + ':' + MEAS_KEY_IDS[K];
        Inc(N);
      end;
  end;
  SetLength(Result, N);
end;

end.
