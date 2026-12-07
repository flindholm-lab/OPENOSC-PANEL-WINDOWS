unit uLink;

{$mode objfpc}{$H+}

interface

uses
  Windows, SysUtils, Classes, SyncObjs, uTypes, uTransport;

type
  TReply = record
    IsBin: Boolean;
    Text: string;
    Bin: TBytes;
  end;
  TReplyArray = array of TReply;

  TReplyCallback = procedure(const R: TReply) of object;
  TNotifyProc = procedure of object;

  TScpiLink = class;

  TLinkReaderThread = class(TThread)
  private
    FLink: TScpiLink;
  protected
    procedure Execute; override;
  public
    constructor Create(ALink: TScpiLink);
  end;

  TScpiLink = class
  private
    FTransport: TTransportBase;
    FReader: TLinkReaderThread;
    FKind: TLinkKind;
    FClosed: Boolean;
    FOpens: Integer;
    FBufLock: TCriticalSection;
    FTxLock: TCriticalSection;
    FDataEvent: TEvent;
    FBuf: TBytes;
    FHead: Integer;
    FTail: Integer;
    FReceived: QWord;
    FMark: Integer;
    FFailedSyncs: Integer;
    FOnClose: TNotifyProc;
    FLastError: string;
    procedure PushChunk(const Chunk: TBytes; Count: Integer);
    function TryTake(out R: TReply): Boolean;
    function TryBlock(H, N: Integer; out NeedMore: Boolean; out R: TReply): Boolean;
    function NextReply(TimeoutMs: Integer; out R: TReply; out ErrMsg: string): Boolean;
    function SendLines(const Lines: array of string): Boolean;
    function Exchange(const Lines: array of string; TimeoutMs: Integer;
      Each: TReplyCallback; out Replies: TReplyArray; out ErrMsg: string): Boolean;
    function Batch(const Lines: array of string; TimeoutMs: Integer;
      Each: TReplyCallback; out Replies: TReplyArray; out ErrMsg: string): Boolean;
    function SyncTry(const MarkStr: string; out Idn: string): Boolean;
    function Sync(Tries: Integer; out Idn: string): Boolean;
    function Resync(out ErrMsg: string): Boolean;
    procedure ReaderFinished;
  public
    constructor Create;
    destructor Destroy; override;
    procedure OpenTransport(T: TTransportBase);
    procedure Close;
    procedure TxBegin;
    procedure TxEnd;
    // Unsafe: caller must hold TxBegin/TxEnd (used inside transactions)
    function TxRun(const Lines: array of string; TimeoutMs: Integer;
      Each: TReplyCallback; out Replies: TReplyArray; out ErrMsg: string): Boolean;
    // Thread-safe high-level methods
    function Run(const Lines: array of string; TimeoutMs: Integer;
      out Replies: TReplyArray; out ErrMsg: string): Boolean;
    function Query(const Cmd: string; out Text: string; TimeoutMs: Integer = 3000): Boolean;
    function Texts(const Lines: array of string; out OutTexts: TStringArray;
      TimeoutMs: Integer = 3000): Boolean;
    function Identify(Tries: Integer; out Idn: string): Boolean;

    property Kind: TLinkKind read FKind;
    property Closed: Boolean read FClosed;
    property Opens: Integer read FOpens;
    property LastError: string read FLastError;
    property OnClose: TNotifyProc read FOnClose write FOnClose;
  end;

implementation

const
  IN_FLIGHT = 4;
  DEAD_SYNCS = 4;

{ TLinkReaderThread }

constructor TLinkReaderThread.Create(ALink: TScpiLink);
begin
  inherited Create(False);
  FreeOnTerminate := False;
  FLink := ALink;
end;

procedure TLinkReaderThread.Execute;
var
  Tmp: TBytes;
  N: Integer;
  T: TTransportBase;
begin
  SetLength(Tmp, 65536);
  T := FLink.FTransport;
  while not Terminated and (T <> nil) and (not T.Closed) do
  begin
    N := T.ReadBytes(Tmp, 65536, 50);
    if N > 0 then
      FLink.PushChunk(Tmp, N)
    else if N < 0 then
      Break;
  end;
  FLink.ReaderFinished;
end;

{ TScpiLink }

constructor TScpiLink.Create;
begin
  inherited Create;
  FClosed := True;
  FKind := lkUsb;
  FBufLock := TCriticalSection.Create;
  FTxLock := TCriticalSection.Create;
  FDataEvent := TEvent.Create(nil, True, False, '');
  SetLength(FBuf, 1 shl 20);
end;

destructor TScpiLink.Destroy;
begin
  Close;
  FDataEvent.Free;
  FTxLock.Free;
  FBufLock.Free;
  inherited Destroy;
end;

procedure TScpiLink.OpenTransport(T: TTransportBase);
begin
  Close;
  FBufLock.Acquire;
  try
    FTransport := T;
    FKind := T.Kind;
    FHead := 0;
    FTail := 0;
    FFailedSyncs := 0;
    FReceived := 0;
    FClosed := False;
    Inc(FOpens);
    FDataEvent.ResetEvent;
  finally
    FBufLock.Release;
  end;
  FReader := TLinkReaderThread.Create(Self);
end;

procedure TScpiLink.Close;
var
  R: TLinkReaderThread;
  T: TTransportBase;
begin
  FBufLock.Acquire;
  try
    FClosed := True;
    R := FReader;
    FReader := nil;
    T := FTransport;
    FDataEvent.SetEvent;
  finally
    FBufLock.Release;
  end;
  if R <> nil then
  begin
    R.Terminate;
    if T <> nil then T.Close;
    R.WaitFor;
    R.Free;
  end
  else if T <> nil then
    T.Close;

  FBufLock.Acquire;
  try
    FreeAndNil(FTransport);
  finally
    FBufLock.Release;
  end;
end;

procedure TScpiLink.ReaderFinished;
var
  Cb: TNotifyProc;
  WasClosed: Boolean;
begin
  FBufLock.Acquire;
  try
    WasClosed := FClosed;
    FClosed := True;
    Cb := FOnClose;
    FDataEvent.SetEvent;
  finally
    FBufLock.Release;
  end;
  if (not WasClosed) and Assigned(Cb) then
    Cb();
end;

procedure TScpiLink.PushChunk(const Chunk: TBytes; Count: Integer);
var
  NewCap: Integer;
  NewBuf: TBytes;
begin
  if Count <= 0 then Exit;
  FBufLock.Acquire;
  try
    if FTail + Count > Length(FBuf) then
    begin
      if FHead > 0 then
      begin
        if FTail > FHead then
          Move(FBuf[FHead], FBuf[0], FTail - FHead);
        FTail := FTail - FHead;
        FHead := 0;
      end;
      if FTail + Count > Length(FBuf) then
      begin
        NewCap := Length(FBuf) * 2;
        if NewCap < FTail + Count then NewCap := FTail + Count;
        SetLength(NewBuf, NewCap);
        if FTail > 0 then Move(FBuf[0], NewBuf[0], FTail);
        FBuf := NewBuf;
      end;
    end;
    Move(Chunk[0], FBuf[FTail], Count);
    Inc(FTail, Count);
    Inc(FReceived, QWord(Count));
    FDataEvent.SetEvent;
  finally
    FBufLock.Release;
  end;
end;

function TScpiLink.TryBlock(H, N: Integer; out NeedMore: Boolean; out R: TReply): Boolean;
var
  D, I: Integer;
  DataLen: Int64;
  Digits: string;
  EndPos: Int64;
begin
  Result := False;
  NeedMore := False;
  if N < 2 then begin NeedMore := True; Exit; end;
  D := Integer(FBuf[H + 1]) - 48;
  if (D < 1) or (D > 9) then Exit(False); // Not a valid block header -> parse as text
  if N < 2 + D then begin NeedMore := True; Exit; end;
  Digits := '';
  for I := 0 to D - 1 do
  begin
    if (FBuf[H + 2 + I] < Ord('0')) or (FBuf[H + 2 + I] > Ord('9')) then
      Exit(False);
    Digits := Digits + Char(FBuf[H + 2 + I]);
  end;
  DataLen := StrToInt64Def(Digits, -1);
  if DataLen < 0 then Exit(False);
  EndPos := Int64(H) + 2 + D + DataLen;
  if Int64(FTail) < EndPos + 1 then begin NeedMore := True; Exit; end;

  R.IsBin := True;
  R.Text := '';
  SetLength(R.Bin, Integer(DataLen));
  if DataLen > 0 then
    Move(FBuf[H + 2 + D], R.Bin[0], Integer(DataLen));
  FHead := Integer(EndPos + 1);
  Result := True;
end;

function TScpiLink.TryTake(out R: TReply): Boolean;
var
  N, I, LineEnd: Integer;
  NeedMore: Boolean;
  S: RawByteString;
begin
  Result := False;
  FBufLock.Acquire;
  try
    N := FTail - FHead;
    if N <= 0 then Exit;
    if FBuf[FHead] = $23 then
    begin
      if TryBlock(FHead, N, NeedMore, R) then Exit(True);
      if NeedMore then Exit(False);
    end;
    LineEnd := -1;
    for I := FHead to FTail - 1 do
      if FBuf[I] = $0A then
      begin
        LineEnd := I;
        Break;
      end;
    if LineEnd < 0 then Exit(False);
    N := LineEnd - FHead;
    if (N > 0) and (FBuf[FHead + N - 1] = $0D) then Dec(N);
    SetLength(S, N);
    if N > 0 then Move(FBuf[FHead], S[1], N);
    FHead := LineEnd + 1;
    R.IsBin := False;
    R.Bin := nil;
    R.Text := string(S);
    Result := True;
  finally
    FBufLock.Release;
  end;
end;

function TScpiLink.NextReply(TimeoutMs: Integer; out R: TReply; out ErrMsg: string): Boolean;
var
  Seen, CurRecv: QWord;
  Deadline: QWord;
  WaitMs: Integer;
begin
  Result := False;
  ErrMsg := '';
  if TimeoutMs < 1 then TimeoutMs := 1;
  FBufLock.Acquire;
  Seen := FReceived;
  FBufLock.Release;
  Deadline := GetTickCount64 + QWord(TimeoutMs);

  while True do
  begin
    if TryTake(R) then Exit(True);
    FBufLock.Acquire;
    try
      if FClosed then begin ErrMsg := 'disconnected'; Exit(False); end;
      CurRecv := FReceived;
      if CurRecv <> Seen then
      begin
        Seen := CurRecv;
        Deadline := GetTickCount64 + QWord(TimeoutMs);
      end;
      FDataEvent.ResetEvent;
    finally
      FBufLock.Release;
    end;
    if GetTickCount64 >= Deadline then
    begin
      ErrMsg := 'timeout';
      Exit(False);
    end;
    WaitMs := Integer(Deadline - GetTickCount64);
    if WaitMs > 50 then WaitMs := 50;
    FDataEvent.WaitFor(WaitMs);
  end;
end;

function TScpiLink.SendLines(const Lines: array of string): Boolean;
var
  I: Integer;
  Payload: string;
  Bytes: TBytes;
  T: TTransportBase;
begin
  if Length(Lines) = 0 then Exit(True);
  Payload := '';
  for I := 0 to High(Lines) do
    Payload := Payload + Lines[I] + #10;
  Bytes := TEncoding.UTF8.GetBytes(Payload);
  FBufLock.Acquire;
  T := FTransport;
  FBufLock.Release;
  if (T = nil) or FClosed then Exit(False);
  Result := T.WriteBytes(Bytes);
end;

function TScpiLink.Exchange(const Lines: array of string; TimeoutMs: Integer;
  Each: TReplyCallback; out Replies: TReplyArray; out ErrMsg: string): Boolean;
var
  Queries: array of Integer;
  QHead, QTail: Integer;
  Answered, I, CCount: Integer;
  Chunk: array of string;
  R: TReply;

  procedure PushQuery(Idx: Integer);
  begin
    Queries[QTail] := Idx;
    Inc(QTail);
  end;

  function PullOneAnswer: Boolean;
  var
    At: Integer;
    N: Integer;
  begin
    At := Queries[QHead];
    Inc(QHead);
    if not NextReply(TimeoutMs, R, ErrMsg) then Exit(False);
    N := Length(Replies);
    SetLength(Replies, N + 1);
    Replies[N] := R;
    Answered := At;
    if Assigned(Each) then Each(R);
    Result := True;
  end;

begin
  Result := False;
  Replies := nil;
  ErrMsg := '';
  SetLength(Queries, Length(Lines) + 1);
  QHead := 0;
  QTail := 0;
  Answered := -1;
  SetLength(Chunk, Length(Lines));
  CCount := 0;

  for I := 0 to High(Lines) do
  begin
    if ((I - Answered) > IN_FLIGHT) and (QHead < QTail) then
    begin
      if CCount > 0 then
      begin
        if not SendLines(Copy(Chunk, 0, CCount)) then
        begin
          ErrMsg := 'disconnected';
          Exit(False);
        end;
        CCount := 0;
      end;
      while ((I - Answered) > IN_FLIGHT) and (QHead < QTail) do
        if not PullOneAnswer then Exit(False);
    end;
    Chunk[CCount] := Lines[I];
    Inc(CCount);
    if Pos('?', Lines[I]) > 0 then PushQuery(I);
  end;

  if CCount > 0 then
  begin
    if not SendLines(Copy(Chunk, 0, CCount)) then
    begin
      ErrMsg := 'disconnected';
      Exit(False);
    end;
  end;
  while QHead < QTail do
    if not PullOneAnswer then Exit(False);

  Result := True;
end;

function TScpiLink.SyncTry(const MarkStr: string; out Idn: string): Boolean;
var
  EndTick: QWord;
  Marked: Boolean;
  R: TReply;
  Err: string;
  WaitMs: Integer;
begin
  Result := False;
  Idn := '';
  if not SendLines(['*IDN?']) then Exit(False);
  EndTick := GetTickCount64 + 1000;
  Marked := False;
  while True do
  begin
    if GetTickCount64 >= EndTick then Exit(False);
    WaitMs := Integer(EndTick - GetTickCount64);
    if WaitMs < 1 then WaitMs := 1;
    if not NextReply(WaitMs, R, Err) then Exit(False);
    if (Idn <> '') and (not R.IsBin) and (R.Text = MarkStr) then
      Exit(True);
    if (not R.IsBin) and R.Text.StartsWith('OpenOSC') then
      Idn := R.Text
    else
      Idn := '';
    if (Idn = '') or Marked then Continue;
    Marked := True;
    EndTick := GetTickCount64 + 1000;
    if not SendLines(['*ESE ' + MarkStr, '*ESE?']) then Exit(False);
  end;
end;

function TScpiLink.Sync(Tries: Integer; out Idn: string): Boolean;
var
  I: Integer;
  MarkStr: string;
begin
  Result := False;
  Idn := '';
  for I := 0 to Tries - 1 do
  begin
    if FClosed then Exit(False);
    FMark := (FMark mod 255) + 1;
    MarkStr := IntToStr(FMark);
    if SyncTry(MarkStr, Idn) then Exit(True);
    Sleep(400);
    FBufLock.Acquire;
    FHead := 0;
    FTail := 0;
    FBufLock.Release;
  end;
end;

function TScpiLink.Resync(out ErrMsg: string): Boolean;
var
  Dummy: string;
  ShouldClose: Boolean;
begin
  if Sync(3, Dummy) then
  begin
    FFailedSyncs := 0;
    ErrMsg := '';
    Exit(True);
  end;
  Inc(FFailedSyncs);
  ShouldClose := (FFailedSyncs >= DEAD_SYNCS) and (FKind <> lkUsb) and (not FClosed);
  if ShouldClose then
    Close;
  ErrMsg := 'timeout';
  Result := False;
end;

function TScpiLink.Batch(const Lines: array of string; TimeoutMs: Integer;
  Each: TReplyCallback; out Replies: TReplyArray; out ErrMsg: string): Boolean;
var
  I: Integer;
  ResErr: string;
begin
  Replies := nil;
  for I := 0 to High(Lines) do
    if BlockedHeader(Lines[I]) then
    begin
      ErrMsg := 'blocked: firmware commands are disabled in this panel';
      FLastError := ErrMsg;
      Exit(False);
    end;
  if FFailedSyncs > 0 then
  begin
    if not Resync(ErrMsg) then
    begin
      FLastError := ErrMsg;
      Exit(False);
    end;
  end;
  if Exchange(Lines, TimeoutMs, Each, Replies, ErrMsg) then
    Exit(True);
  if not FClosed then
    Resync(ResErr);
  FLastError := ErrMsg;
  Result := False;
end;

procedure TScpiLink.TxBegin;
begin
  FTxLock.Acquire;
end;

procedure TScpiLink.TxEnd;
begin
  FTxLock.Release;
end;

function TScpiLink.TxRun(const Lines: array of string; TimeoutMs: Integer;
  Each: TReplyCallback; out Replies: TReplyArray; out ErrMsg: string): Boolean;
begin
  if FClosed then
  begin
    ErrMsg := 'not connected';
    FLastError := ErrMsg;
    Exit(False);
  end;
  Result := Batch(Lines, TimeoutMs, Each, Replies, ErrMsg);
end;

function TScpiLink.Run(const Lines: array of string; TimeoutMs: Integer;
  out Replies: TReplyArray; out ErrMsg: string): Boolean;
begin
  FTxLock.Acquire;
  try
    Result := TxRun(Lines, TimeoutMs, nil, Replies, ErrMsg);
  finally
    FTxLock.Release;
  end;
end;

function TScpiLink.Query(const Cmd: string; out Text: string; TimeoutMs: Integer): Boolean;
var
  Replies: TReplyArray;
  ErrMsg: string;
begin
  Text := '';
  Result := Run([Cmd], TimeoutMs, Replies, ErrMsg);
  if Result and (Length(Replies) > 0) and (not Replies[0].IsBin) then
    Text := Replies[0].Text;
end;

function TScpiLink.Texts(const Lines: array of string; out OutTexts: TStringArray;
  TimeoutMs: Integer): Boolean;
var
  Replies: TReplyArray;
  ErrMsg: string;
  I: Integer;
begin
  OutTexts := nil;
  Result := Run(Lines, TimeoutMs, Replies, ErrMsg);
  if not Result then Exit;
  SetLength(OutTexts, Length(Replies));
  for I := 0 to High(Replies) do
    if not Replies[I].IsBin then
      OutTexts[I] := Replies[I].Text
    else
      OutTexts[I] := '';
end;

function TScpiLink.Identify(Tries: Integer; out Idn: string): Boolean;
begin
  FTxLock.Acquire;
  try
    if FClosed then Exit(False);
    Result := Sync(Tries, Idn);
  finally
    FTxLock.Release;
  end;
end;

end.
