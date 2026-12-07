unit uTransport;

{$mode objfpc}{$H+}

interface

uses
  Windows, WinSock2, SysUtils, Classes, SyncObjs, sha1, base64, uTypes;

type
  TSerialPortInfo = record
    PortName: string;      // e.g. 'COM3'
    FriendlyName: string;  // e.g. 'USB Serial Device (COM3)'
    HardwareId: string;
    Vid: Word;
    Pid: Word;
    IsOpenOsc: Boolean;
  end;
  TSerialPortInfoArray = array of TSerialPortInfo;

  TTransportBase = class
  protected
    FKind: TLinkKind;
    FClosed: Boolean;
    FLock: TCriticalSection;
    FLastError: string;
  public
    constructor Create(AKind: TLinkKind);
    destructor Destroy; override;
    procedure Close; virtual;
    function WriteBytes(const Data: TBytes): Boolean; virtual; abstract;
    // Returns >0 bytes read, 0 on timeout, -1 on EOF / error / closed
    function ReadBytes(var Buf: TBytes; MaxLen: Integer; TimeoutMs: Integer): Integer; virtual; abstract;
    property Kind: TLinkKind read FKind;
    property Closed: Boolean read FClosed;
    property LastError: string read FLastError;
  end;

  TUsbSerialTransport = class(TTransportBase)
  private
    FHandle: THandle;
    FPortName: string;
    FWriteLock: TCriticalSection;
  public
    constructor Create;
    destructor Destroy; override;
    function Open(const APortName: string): Boolean;
    procedure Close; override;
    function WriteBytes(const Data: TBytes): Boolean; override;
    function ReadBytes(var Buf: TBytes; MaxLen: Integer; TimeoutMs: Integer): Integer; override;
    property PortName: string read FPortName;
  end;

  TWifiWsTransport = class(TTransportBase)
  private
    FSock: TSocket;
    FHost: string;
    FPort: Word;
    FWriteLock: TCriticalSection;
    FRawBuf: TBytes;
    FRawLen: Integer;
    FPayloadQueue: TBytes;
    function SendAll(const Data: TBytes): Boolean;
    function SendWsFrame(Opcode: Byte; const Payload: TBytes): Boolean;
    function RecvMore(TimeoutMs: Integer): Integer;
    function TryDecodeFrame(out Opcode: Byte; out Payload: TBytes): Integer; // 1=frame, 0=need more, -1=err/close
  public
    constructor Create;
    destructor Destroy; override;
    function Open(const AHost: string; APort: Word = 5026): Boolean;
    procedure Close; override;
    function WriteBytes(const Data: TBytes): Boolean; override;
    function ReadBytes(var Buf: TBytes; MaxLen: Integer; TimeoutMs: Integer): Integer; override;
    property Host: string read FHost;
  end;

function EnumerateSerialPorts: TSerialPortInfoArray;

implementation

uses
  Registry;

// ---- SetupAPI dynamic bindings for USB VID/PID COM port enumeration ----

type
  HDEVINFO = Pointer;
  PSP_DEVINFO_DATA = ^TSP_DEVINFO_DATA;
  TSP_DEVINFO_DATA = packed record
    cbSize: DWORD;
    ClassGuid: TGUID;
    DevInst: DWORD;
    Reserved: ULONG_PTR;
  end;

const
  DIGCF_PRESENT = $00000002;
  DIGCF_ALLCLASSES = $00000004;
  SPDRP_HARDWAREID = $00000001;
  SPDRP_FRIENDLYNAME = $0000000C;
  DICS_FLAG_GLOBAL = $00000001;
  DIREG_DEV = $00000001;
  GUID_DEVCLASS_PORTS: TGUID = '{4D36E978-E325-11CE-BFC1-08002BE10318}';

type
  TSetupDiGetClassDevsA = function(ClassGuid: PGUID; Enumerator: PAnsiChar; hwndParent: HWND; Flags: DWORD): HDEVINFO; stdcall;
  TSetupDiEnumDeviceInfo = function(DeviceInfoSet: HDEVINFO; MemberIndex: DWORD; DeviceInfoData: PSP_DEVINFO_DATA): BOOL; stdcall;
  TSetupDiGetDeviceRegistryPropertyA = function(DeviceInfoSet: HDEVINFO; DeviceInfoData: PSP_DEVINFO_DATA; Property_: DWORD;
    PropertyRegDataType: PDWORD; PropertyBuffer: PByte; PropertyBufferSize: DWORD; RequiredSize: PDWORD): BOOL; stdcall;
  TSetupDiOpenDevRegKey = function(DeviceInfoSet: HDEVINFO; DeviceInfoData: PSP_DEVINFO_DATA; Scope, HwProfile, KeyType: DWORD; samDesired: REGSAM): HKEY; stdcall;
  TSetupDiDestroyDeviceInfoList = function(DeviceInfoSet: HDEVINFO): BOOL; stdcall;

function ParseHex4(const S: string; StartIdx: Integer; out Val: Word): Boolean;
var
  V: Integer;
begin
  Result := False;
  if StartIdx + 3 > Length(S) then Exit;
  if TryStrToInt('$' + Copy(S, StartIdx, 4), V) then
  begin
    Val := Word(V);
    Result := True;
  end;
end;

procedure ExtractVidPid(const HwId: string; out Vid, Pid: Word);
var
  U: string;
  P: Integer;
begin
  Vid := 0;
  Pid := 0;
  U := UpperCase(HwId);
  P := Pos('VID_', U);
  if P > 0 then ParseHex4(U, P + 4, Vid);
  P := Pos('PID_', U);
  if P > 0 then ParseHex4(U, P + 4, Pid);
end;

function EnumerateSerialPorts: TSerialPortInfoArray;
var
  Lib: HMODULE;
  pGetClassDevs: TSetupDiGetClassDevsA;
  pEnumInfo: TSetupDiEnumDeviceInfo;
  pGetProp: TSetupDiGetDeviceRegistryPropertyA;
  pOpenKey: TSetupDiOpenDevRegKey;
  pDestroyList: TSetupDiDestroyDeviceInfoList;
  DevInfo: HDEVINFO;
  Data: TSP_DEVINFO_DATA;
  Idx, BufLen, RegType, ValSize: DWORD;
  Buf: array[0..1023] of AnsiChar;
  HKeyDev: HKEY;
  PortBuf: array[0..127] of AnsiChar;
  PortName, Friendly, HwId: string;
  Vid, Pid: Word;
  N, I: Integer;
  Seen: TStringList;
  Reg: TRegistry;
  RegNames: TStringList;

  procedure AddPort(const APort, AFriendly, AHwId: string; AVid, APid: Word);
  begin
    if (APort = '') or (Seen.IndexOf(UpperCase(APort)) >= 0) then Exit;
    Seen.Add(UpperCase(APort));
    N := Length(Result);
    SetLength(Result, N + 1);
    Result[N].PortName := APort;
    if AFriendly <> '' then Result[N].FriendlyName := AFriendly else Result[N].FriendlyName := APort;
    Result[N].HardwareId := AHwId;
    Result[N].Vid := AVid;
    Result[N].Pid := APid;
    Result[N].IsOpenOsc := (AVid = OPENOSC_VID) and (APid = OPENOSC_PID);
  end;

begin
  Result := nil;
  Seen := TStringList.Create;
  try
    Lib := LoadLibraryA('setupapi.dll');
    if Lib <> 0 then
    try
      Pointer(pGetClassDevs) := GetProcAddress(Lib, 'SetupDiGetClassDevsA');
      Pointer(pEnumInfo) := GetProcAddress(Lib, 'SetupDiEnumDeviceInfo');
      Pointer(pGetProp) := GetProcAddress(Lib, 'SetupDiGetDeviceRegistryPropertyA');
      Pointer(pOpenKey) := GetProcAddress(Lib, 'SetupDiOpenDevRegKey');
      Pointer(pDestroyList) := GetProcAddress(Lib, 'SetupDiDestroyDeviceInfoList');
      if Assigned(pGetClassDevs) and Assigned(pEnumInfo) and Assigned(pGetProp) and
         Assigned(pOpenKey) and Assigned(pDestroyList) then
      begin
        DevInfo := pGetClassDevs(@GUID_DEVCLASS_PORTS, nil, 0, DIGCF_PRESENT);
        if DevInfo <> Pointer(INVALID_HANDLE_VALUE) then
        try
          Idx := 0;
          FillChar(Data, SizeOf(Data), 0);
          Data.cbSize := SizeOf(Data);
          while pEnumInfo(DevInfo, Idx, @Data) do
          begin
            Inc(Idx);
            PortName := '';
            HKeyDev := pOpenKey(DevInfo, @Data, DICS_FLAG_GLOBAL, 0, DIREG_DEV, KEY_READ);
            if HKeyDev <> INVALID_HANDLE_VALUE then
            begin
              ValSize := SizeOf(PortBuf) - 1;
              RegType := 0;
              FillChar(PortBuf, SizeOf(PortBuf), 0);
              if RegQueryValueExA(HKeyDev, 'PortName', nil, @RegType, @PortBuf[0], @ValSize) = ERROR_SUCCESS then
                PortName := Trim(string(PAnsiChar(@PortBuf[0])));
              RegCloseKey(HKeyDev);
            end;
            if not UpperCase(PortName).StartsWith('COM') then Continue;

            Friendly := '';
            BufLen := SizeOf(Buf) - 1;
            FillChar(Buf, SizeOf(Buf), 0);
            if pGetProp(DevInfo, @Data, SPDRP_FRIENDLYNAME, @RegType, @Buf[0], BufLen, nil) then
              Friendly := Trim(string(PAnsiChar(@Buf[0])));

            HwId := '';
            BufLen := SizeOf(Buf) - 1;
            FillChar(Buf, SizeOf(Buf), 0);
            if pGetProp(DevInfo, @Data, SPDRP_HARDWAREID, @RegType, @Buf[0], BufLen, nil) then
              HwId := Trim(string(PAnsiChar(@Buf[0])));

            ExtractVidPid(HwId, Vid, Pid);
            AddPort(PortName, Friendly, HwId, Vid, Pid);
          end;
        finally
          pDestroyList(DevInfo);
        end;
      end;
    finally
      FreeLibrary(Lib);
    end;

    // Fallback: registry SERIALCOMM (catches virtual/Wine ports too)
    Reg := TRegistry.Create(KEY_READ);
    RegNames := TStringList.Create;
    try
      Reg.RootKey := HKEY_LOCAL_MACHINE;
      if Reg.OpenKeyReadOnly('\HARDWARE\DEVICEMAP\SERIALCOMM') then
      begin
        Reg.GetValueNames(RegNames);
        for I := 0 to RegNames.Count - 1 do
        begin
          PortName := Trim(Reg.ReadString(RegNames[I]));
          if UpperCase(PortName).StartsWith('COM') then
            AddPort(PortName, PortName + ' (' + RegNames[I] + ')', '', 0, 0);
        end;
      end;
    finally
      RegNames.Free;
      Reg.Free;
    end;
  finally
    Seen.Free;
  end;
end;

// ---- TTransportBase ----

constructor TTransportBase.Create(AKind: TLinkKind);
begin
  inherited Create;
  FKind := AKind;
  FClosed := True;
  FLock := TCriticalSection.Create;
end;

destructor TTransportBase.Destroy;
begin
  Close;
  FLock.Free;
  inherited Destroy;
end;

procedure TTransportBase.Close;
begin
  FClosed := True;
end;

// ---- TUsbSerialTransport ----

constructor TUsbSerialTransport.Create;
begin
  inherited Create(lkUsb);
  FHandle := INVALID_HANDLE_VALUE;
  FWriteLock := TCriticalSection.Create;
end;

destructor TUsbSerialTransport.Destroy;
begin
  Close;
  FWriteLock.Free;
  inherited Destroy;
end;

function TUsbSerialTransport.Open(const APortName: string): Boolean;
var
  DevPath: string;
  Dcb: TDCB;
  Timeouts: TCOMMTIMEOUTS;
begin
  Result := False;
  Close;
  FPortName := APortName;
  DevPath := '\\.\' + APortName;
  FHandle := CreateFileA(
    PAnsiChar(AnsiString(DevPath)),
    GENERIC_READ or GENERIC_WRITE,
    0,
    nil,
    OPEN_EXISTING,
    FILE_ATTRIBUTE_NORMAL,
    0
  );
  if FHandle = INVALID_HANDLE_VALUE then
  begin
    FLastError := Format('Cannot open %s (error %d)', [APortName, GetLastError]);
    Exit;
  end;

  SetupComm(FHandle, 65536, 65536);

  // Never toggle DTR: a DTR change resets the OpenOSC SCPI session.
  FillChar(Dcb, SizeOf(Dcb), 0);
  Dcb.DCBlength := SizeOf(Dcb);
  if GetCommState(FHandle, Dcb) then
  begin
    Dcb.BaudRate := 115200;
    Dcb.ByteSize := 8;
    Dcb.Parity := NOPARITY;
    Dcb.StopBits := ONESTOPBIT;
    SetCommState(FHandle, Dcb);
  end;

  // Immediate return if data is waiting; otherwise wait up to 25ms for first byte
  FillChar(Timeouts, SizeOf(Timeouts), 0);
  Timeouts.ReadIntervalTimeout := MAXDWORD;
  Timeouts.ReadTotalTimeoutMultiplier := MAXDWORD;
  Timeouts.ReadTotalTimeoutConstant := 25;
  Timeouts.WriteTotalTimeoutMultiplier := 0;
  Timeouts.WriteTotalTimeoutConstant := 2000;
  SetCommTimeouts(FHandle, Timeouts);

  FClosed := False;
  FLastError := '';
  Result := True;
end;

procedure TUsbSerialTransport.Close;
var
  H: THandle;
begin
  FLock.Acquire;
  try
    FClosed := True;
    H := FHandle;
    FHandle := INVALID_HANDLE_VALUE;
  finally
    FLock.Release;
  end;
  if H <> INVALID_HANDLE_VALUE then
    CloseHandle(H);
end;

function TUsbSerialTransport.WriteBytes(const Data: TBytes): Boolean;
var
  Written: DWORD;
  Total, Len: Integer;
begin
  Result := False;
  if FClosed or (FHandle = INVALID_HANDLE_VALUE) then Exit;
  Len := Length(Data);
  if Len = 0 then Exit(True);
  FWriteLock.Acquire;
  try
    Total := 0;
    while Total < Len do
    begin
      if FClosed or (FHandle = INVALID_HANDLE_VALUE) then Exit(False);
      Written := 0;
      if not WriteFile(FHandle, Data[Total], DWORD(Len - Total), Written, nil) then
      begin
        FLastError := Format('Serial write failed (error %d)', [GetLastError]);
        Close;
        Exit(False);
      end;
      if Written = 0 then
      begin
        FLastError := 'Serial write timed out';
        Exit(False);
      end;
      Inc(Total, Integer(Written));
    end;
    Result := True;
  finally
    FWriteLock.Release;
  end;
end;

function TUsbSerialTransport.ReadBytes(var Buf: TBytes; MaxLen: Integer; TimeoutMs: Integer): Integer;
var
  Got: DWORD;
  Err: DWORD;
  Deadline: QWord;
begin
  Result := -1;
  if FClosed or (FHandle = INVALID_HANDLE_VALUE) then Exit;
  if Length(Buf) < MaxLen then SetLength(Buf, MaxLen);
  Deadline := GetTickCount64 + QWord(TimeoutMs);
  while not FClosed do
  begin
    Got := 0;
    if not ReadFile(FHandle, Buf[0], DWORD(MaxLen), Got, nil) then
    begin
      Err := GetLastError;
      if Err <> ERROR_OPERATION_ABORTED then
        FLastError := Format('Serial read failed (error %d)', [Err]);
      Close;
      Exit(-1);
    end;
    if Got > 0 then
      Exit(Integer(Got));
    if GetTickCount64 >= Deadline then
      Exit(0);
  end;
end;

// ---- TWifiWsTransport (RFC 6455 over WinSock2) ----

var
  WsaReady: Boolean = False;

procedure EnsureWsa;
var
  Wsa: TWSAData;
begin
  if not WsaReady then
  begin
    if WSAStartup($0202, Wsa) = 0 then
      WsaReady := True;
  end;
end;

constructor TWifiWsTransport.Create;
begin
  inherited Create(lkWifi);
  EnsureWsa;
  FSock := INVALID_SOCKET;
  FWriteLock := TCriticalSection.Create;
end;

destructor TWifiWsTransport.Destroy;
begin
  Close;
  FWriteLock.Free;
  inherited Destroy;
end;

function TWifiWsTransport.SendAll(const Data: TBytes): Boolean;
var
  Sent, Total, Len: Integer;
begin
  Result := False;
  Len := Length(Data);
  Total := 0;
  while Total < Len do
  begin
    if FClosed or (FSock = INVALID_SOCKET) then Exit;
    Sent := WinSock2.send(FSock, Data[Total], Len - Total, 0);
    if Sent <= 0 then
    begin
      if WSAGetLastError = WSAEWOULDBLOCK then
      begin
        Sleep(2);
        Continue;
      end;
      Exit(False);
    end;
    Inc(Total, Sent);
  end;
  Result := True;
end;

function TWifiWsTransport.Open(const AHost: string; APort: Word): Boolean;
const
  WS_OPEN_MS = 8000;
var
  He: PHostEnt;
  Addr: TSockAddrIn;
  InAddr: u_long;
  NonBlock: u_long;
  FdWrite, FdErr: TFDSet;
  Tv: TTimeVal;
  Sel, ErrCode, ErrLen: Integer;
  KeyBytes: array[0..15] of Byte;
  I: Integer;
  KeyB64, Req, Resp, Line, StatusLine, ExpectedAccept: string;
  ReqBytes: TBytes;
  Ch: AnsiChar;
  N: Integer;
  Deadline: QWord;
  ShaDig: TSHA1Digest;
  B64Stream: TStringStream;
  Enc: TBase64EncodingStream;
begin
  Result := False;
  Close;
  FHost := Trim(AHost);
  FPort := APort;
  FRawLen := 0;
  SetLength(FRawBuf, 65536);
  SetLength(FPayloadQueue, 0);

  if FHost = '' then
  begin
    FLastError := 'No Wi-Fi host specified.';
    Exit;
  end;

  InAddr := inet_addr(PAnsiChar(AnsiString(FHost)));
  if InAddr = u_long(INADDR_NONE) then
  begin
    He := gethostbyname(PAnsiChar(AnsiString(FHost)));
    if (He = nil) or (He^.h_addr_list^ = nil) then
    begin
      FLastError := Format('Cannot resolve "%s". Check the device is on this network and Wi-Fi SCPI is enabled.', [FHost]);
      Exit;
    end;
    InAddr := PInAddr(He^.h_addr_list^)^.S_addr;
  end;

  FSock := WinSock2.socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  if FSock = INVALID_SOCKET then
  begin
    FLastError := 'Cannot create TCP socket.';
    Exit;
  end;

  NonBlock := 1;
  ioctlsocket(FSock, FIONBIO, NonBlock);

  FillChar(Addr, SizeOf(Addr), 0);
  Addr.sin_family := AF_INET;
  Addr.sin_port := htons(FPort);
  Addr.sin_addr.S_addr := InAddr;

  if WinSock2.connect(FSock, PSockAddr(@Addr), SizeOf(Addr)) = SOCKET_ERROR then
  begin
    if WSAGetLastError <> WSAEWOULDBLOCK then
    begin
      FLastError := 'Connection refused by Wireless Module.';
      Close;
      Exit;
    end;
    FD_ZERO(FdWrite);
    FD_SET(FSock, FdWrite);
    FD_ZERO(FdErr);
    FD_SET(FSock, FdErr);
    Tv.tv_sec := WS_OPEN_MS div 1000;
    Tv.tv_usec := (WS_OPEN_MS mod 1000) * 1000;
    Sel := WinSock2.select(0, nil, @FdWrite, @FdErr, @Tv);
    if Sel <= 0 then
    begin
      FLastError := 'No answer from the Wireless Module. Wake it in Settings -> Wireless Module -> Power and check it is on this network.';
      Close;
      Exit;
    end;
    ErrCode := 0;
    ErrLen := SizeOf(ErrCode);
    getsockopt(FSock, SOL_SOCKET, SO_ERROR, @ErrCode, ErrLen);
    if ErrCode <> 0 then
    begin
      FLastError := 'Cannot reach Wireless Module (error ' + IntToStr(ErrCode) + ').';
      Close;
      Exit;
    end;
  end;

  // Back to blocking mode with select-guarded reads
  NonBlock := 0;
  ioctlsocket(FSock, FIONBIO, NonBlock);

  Randomize;
  for I := 0 to 15 do KeyBytes[I] := Byte(Random(256));
  B64Stream := TStringStream.Create('');
  try
    Enc := TBase64EncodingStream.Create(B64Stream);
    try
      Enc.WriteBuffer(KeyBytes[0], 16);
    finally
      Enc.Free;
    end;
    KeyB64 := B64Stream.DataString;
  finally
    B64Stream.Free;
  end;

  ShaDig := SHA1String(KeyB64 + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11');
  B64Stream := TStringStream.Create('');
  try
    Enc := TBase64EncodingStream.Create(B64Stream);
    try
      Enc.WriteBuffer(ShaDig[0], SizeOf(ShaDig));
    finally
      Enc.Free;
    end;
    ExpectedAccept := B64Stream.DataString;
  finally
    B64Stream.Free;
  end;

  Req := 'GET /scpi HTTP/1.1'#13#10 +
         'Host: ' + FHost + ':' + IntToStr(FPort) + #13#10 +
         'Origin: http://' + FHost + #13#10 +
         'Upgrade: websocket'#13#10 +
         'Connection: Upgrade'#13#10 +
         'Sec-WebSocket-Key: ' + KeyB64 + #13#10 +
         'Sec-WebSocket-Version: 13'#13#10#13#10;
  ReqBytes := TEncoding.ANSI.GetBytes(Req);
  FClosed := False;
  if not SendAll(ReqBytes) then
  begin
    FLastError := 'Failed to send WebSocket handshake.';
    Close;
    Exit;
  end;

  // Read HTTP response headers up to \r\n\r\n
  Resp := '';
  Deadline := GetTickCount64 + WS_OPEN_MS;
  while GetTickCount64 < Deadline do
  begin
    FD_ZERO(FdWrite);
    FD_SET(FSock, FdWrite);
    Tv.tv_sec := 0;
    Tv.tv_usec := 100000;
    Sel := WinSock2.select(0, @FdWrite, nil, nil, @Tv);
    if Sel > 0 then
    begin
      N := WinSock2.recv(FSock, Ch, 1, 0);
      if N <= 0 then Break;
      Resp := Resp + Ch;
      if Resp.EndsWith(#13#10#13#10) then Break;
      if Length(Resp) > 8192 then Break;
    end;
  end;

  if not Resp.EndsWith(#13#10#13#10) then
  begin
    FLastError := 'No WebSocket handshake response from the Wireless Module.';
    Close;
    Exit;
  end;

  I := Pos(#13#10, Resp);
  StatusLine := Copy(Resp, 1, I - 1);
  if Pos(' 101 ', StatusLine) = 0 then
  begin
    if (Pos(' 403 ', StatusLine) > 0) or (Pos(' 409 ', StatusLine) > 0) then
      FLastError := 'The Wireless Module refused Wi-Fi SCPI (' + StatusLine + '). Turn on Wi-Fi SCPI in Settings -> Wireless Module and close any other wireless client.'
    else
      FLastError := 'WebSocket handshake refused: ' + StatusLine;
    Close;
    Exit;
  end;

  // Check Sec-WebSocket-Accept if present
  for Line in Resp.Split([#13#10]) do
    if LowerCase(Line).StartsWith('sec-websocket-accept:') then
    begin
      if Trim(Copy(Line, 22, MaxInt)) <> ExpectedAccept then
      begin
        FLastError := 'Invalid Sec-WebSocket-Accept from Wireless Module.';
        Close;
        Exit;
      end;
    end;

  Result := True;
end;

procedure TWifiWsTransport.Close;
var
  S: TSocket;
begin
  FLock.Acquire;
  try
    FClosed := True;
    S := FSock;
    FSock := INVALID_SOCKET;
  finally
    FLock.Release;
  end;
  if S <> INVALID_SOCKET then
    closesocket(S);
end;

function TWifiWsTransport.SendWsFrame(Opcode: Byte; const Payload: TBytes): Boolean;
var
  Hdr: TBytes;
  PLen, HLen, I: Integer;
  Mask: array[0..3] of Byte;
  Frame: TBytes;
begin
  PLen := Length(Payload);
  if PLen <= 125 then
    HLen := 2
  else if PLen <= 65535 then
    HLen := 4
  else
    HLen := 10;

  SetLength(Frame, HLen + 4 + PLen);
  Frame[0] := $80 or (Opcode and $0F); // FIN=1
  if PLen <= 125 then
    Frame[1] := $80 or Byte(PLen)
  else if PLen <= 65535 then
  begin
    Frame[1] := $80 or 126;
    Frame[2] := Byte((PLen shr 8) and $FF);
    Frame[3] := Byte(PLen and $FF);
  end
  else
  begin
    Frame[1] := $80 or 127;
    FillChar(Frame[2], 8, 0);
    Frame[6] := Byte((PLen shr 24) and $FF);
    Frame[7] := Byte((PLen shr 16) and $FF);
    Frame[8] := Byte((PLen shr 8) and $FF);
    Frame[9] := Byte(PLen and $FF);
  end;

  for I := 0 to 3 do
  begin
    Mask[I] := Byte(Random(256));
    Frame[HLen + I] := Mask[I];
  end;
  for I := 0 to PLen - 1 do
    Frame[HLen + 4 + I] := Payload[I] xor Mask[I and 3];

  Result := SendAll(Frame);
end;

function TWifiWsTransport.WriteBytes(const Data: TBytes): Boolean;
const
  WS_FRAME = 1024;
var
  Offset, ChunkLen: Integer;
  Chunk: TBytes;
begin
  Result := False;
  if FClosed or (FSock = INVALID_SOCKET) then Exit;
  FWriteLock.Acquire;
  try
    Offset := 0;
    while Offset < Length(Data) do
    begin
      ChunkLen := Length(Data) - Offset;
      if ChunkLen > WS_FRAME then ChunkLen := WS_FRAME;
      SetLength(Chunk, ChunkLen);
      Move(Data[Offset], Chunk[0], ChunkLen);
      if not SendWsFrame($01, Chunk) then
      begin
        FLastError := 'Wi-Fi WebSocket write failed.';
        Close;
        Exit(False);
      end;
      Inc(Offset, ChunkLen);
    end;
    Result := True;
  finally
    FWriteLock.Release;
  end;
end;

function TWifiWsTransport.RecvMore(TimeoutMs: Integer): Integer;
var
  FdRead: TFDSet;
  Tv: TTimeVal;
  Sel, Got: Integer;
  Cap: Integer;
begin
  if FClosed or (FSock = INVALID_SOCKET) then Exit(-1);
  FD_ZERO(FdRead);
  FD_SET(FSock, FdRead);
  Tv.tv_sec := TimeoutMs div 1000;
  Tv.tv_usec := (TimeoutMs mod 1000) * 1000;
  Sel := WinSock2.select(0, @FdRead, nil, nil, @Tv);
  if Sel < 0 then Exit(-1);
  if Sel = 0 then Exit(0);
  if FRawLen + 16384 > Length(FRawBuf) then
  begin
    Cap := Length(FRawBuf) * 2;
    if Cap < FRawLen + 16384 then Cap := FRawLen + 16384;
    SetLength(FRawBuf, Cap);
  end;
  Got := WinSock2.recv(FSock, FRawBuf[FRawLen], Length(FRawBuf) - FRawLen, 0);
  if Got <= 0 then Exit(-1);
  Inc(FRawLen, Got);
  Result := Got;
end;

function TWifiWsTransport.TryDecodeFrame(out Opcode: Byte; out Payload: TBytes): Integer;
var
  B0, B1: Byte;
  Masked: Boolean;
  PLen64: QWord;
  PosIdx, TotalNeed, I: Integer;
  MaskKey: array[0..3] of Byte;
begin
  Result := 0;
  if FRawLen < 2 then Exit;
  B0 := FRawBuf[0];
  B1 := FRawBuf[1];
  Opcode := B0 and $0F;
  Masked := (B1 and $80) <> 0;
  PLen64 := B1 and $7F;
  PosIdx := 2;
  if PLen64 = 126 then
  begin
    if FRawLen < 4 then Exit;
    PLen64 := (QWord(FRawBuf[2]) shl 8) or QWord(FRawBuf[3]);
    PosIdx := 4;
  end
  else if PLen64 = 127 then
  begin
    if FRawLen < 10 then Exit;
    PLen64 := 0;
    for I := 0 to 7 do
      PLen64 := (PLen64 shl 8) or QWord(FRawBuf[2 + I]);
    PosIdx := 10;
  end;
  if PLen64 > 32 * 1024 * 1024 then Exit(-1);
  if Masked then
  begin
    if FRawLen < PosIdx + 4 then Exit;
    for I := 0 to 3 do MaskKey[I] := FRawBuf[PosIdx + I];
    Inc(PosIdx, 4);
  end;
  TotalNeed := PosIdx + Integer(PLen64);
  if FRawLen < TotalNeed then Exit;

  SetLength(Payload, Integer(PLen64));
  if PLen64 > 0 then
  begin
    Move(FRawBuf[PosIdx], Payload[0], Integer(PLen64));
    if Masked then
      for I := 0 to Integer(PLen64) - 1 do
        Payload[I] := Payload[I] xor MaskKey[I and 3];
  end;

  if FRawLen > TotalNeed then
    Move(FRawBuf[TotalNeed], FRawBuf[0], FRawLen - TotalNeed);
  Dec(FRawLen, TotalNeed);
  Result := 1;
end;

function TWifiWsTransport.ReadBytes(var Buf: TBytes; MaxLen: Integer; TimeoutMs: Integer): Integer;
var
  Deadline: QWord;
  TakeLen, Rem, Rc, StepMs: Integer;
  Opcode: Byte;
  Payload: TBytes;
begin
  Result := -1;
  if FClosed or (FSock = INVALID_SOCKET) then Exit;
  if Length(Buf) < MaxLen then SetLength(Buf, MaxLen);

  Deadline := GetTickCount64 + QWord(TimeoutMs);
  while not FClosed do
  begin
    // First drain queued payload bytes
    if Length(FPayloadQueue) > 0 then
    begin
      TakeLen := Length(FPayloadQueue);
      if TakeLen > MaxLen then TakeLen := MaxLen;
      Move(FPayloadQueue[0], Buf[0], TakeLen);
      Rem := Length(FPayloadQueue) - TakeLen;
      if Rem > 0 then
        Move(FPayloadQueue[TakeLen], FPayloadQueue[0], Rem);
      SetLength(FPayloadQueue, Rem);
      Exit(TakeLen);
    end;

    // Try decoding buffered WebSocket frames
    Rc := TryDecodeFrame(Opcode, Payload);
    if Rc < 0 then
    begin
      Close;
      Exit(-1);
    end;
    if Rc > 0 then
    begin
      case Opcode of
        $00, $01, $02:
          if Length(Payload) > 0 then
          begin
            TakeLen := Length(FPayloadQueue);
            SetLength(FPayloadQueue, TakeLen + Length(Payload));
            Move(Payload[0], FPayloadQueue[TakeLen], Length(Payload));
            Continue;
          end;
        $08: // Close frame
          begin
            Close;
            Exit(-1);
          end;
        $09: // Ping -> Pong
          begin
            FWriteLock.Acquire;
            try
              SendWsFrame($0A, Payload);
            finally
              FWriteLock.Release;
            end;
          end;
      end;
      Continue;
    end;

    if GetTickCount64 >= Deadline then
      Exit(0);

    StepMs := Integer(Deadline - GetTickCount64);
    if StepMs > 25 then StepMs := 25;
    Rc := RecvMore(StepMs);
    if Rc < 0 then
    begin
      Close;
      Exit(-1);
    end;
  end;
end;

end.
