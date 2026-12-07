unit uDeviceController;

{$mode objfpc}{$H+}{$MINFPCONSTPREC 64}

interface

uses
  Windows, SysUtils, Classes, SyncObjs, Math,
  uTypes, uFormat, uThermocouple, uDsp, uRecording, uDmmTest, uSrZip, uPrefs,
  uTransport, uLink, uScpiHelpers;

const
  WM_APP_DEV_UPDATE = WM_APP + 101;
  WM_APP_DEV_TOAST  = WM_APP + 102;
  WM_APP_EXPORT_DONE = WM_APP + 103;
  WM_APP_SHOT_READY = WM_APP + 104;
  WM_APP_FILES_LIST = WM_APP + 105;
  WM_APP_FILE_DATA  = WM_APP + 106;

type
  TUiSnapshot = record
    LinkState: TLinkState;
    ErrorMsg: string;
    ErrorsCount: Integer;
    Idn: TIdnInfo;
    FwWarnVisible: Boolean;
    FwWarnVersion: string;
    Model: TModel;
    Profile: TProfile;
    Via: TLinkKind;
    VoltWarn: TVoltWarn;
    Signal: TSignalState;
    Par: Boolean;
    Mode: TMode;
    Remote: Boolean;
    StatsText: string;
    Lease: string; // '', 'files', 'bode'
    StatusToast: string;
    Workspaces: array[TMode] of TWorkspace;

    // View flags
    Cursors: TCursorMode;
    FftOn: Boolean;
    FftWin: TFftWindow;
    FftScale: TFftScale;
    FftSrc: Integer;
    FftSpan: TFftSpan;
    FftMarkers: Boolean;
    XyOn: Boolean;
    XyStyle: TXyStyle;
    TrendWin: Integer;
    HasTrendY: Boolean;
    TrendYKey: string;
    TrendYLo: Double;
    TrendYHi: Double;
    Logging: Boolean;
    Armed: Boolean;
    LogTrig: TLogTrig;
    SavedOffer: TSavedOffer;
    JunctionNeeded: Boolean;

    // DMM
    Dmm: TDmmCfg;
    Ranges: TDoubleArray;
    Fahrenheit: Boolean;
    HasTc: Boolean;
    Tc: TTcType;
    TcCj: Double;
    Reading: TDmmReading;
    Recorded: TRecordedMeta;
    TestState: TTestState;

    // Scope
    Scope: TScopeCfg;
    ScopeStatus: TScopeStatus;
    ScopeMeasPicks: TStringArray;
    Meas: array[0..1] of TMeas;
    MeasStats: TMeasStatMap;
    FrameVersion: Integer;
    Decoder: TDecoderState;
    DecSetup: TDecSetup;

    // Gen & Bode
    Gen: TGenCfg;
    Bode: TBodeCfg;
    BodeCursors: Boolean;

    // Console
    ConsoleLog: TStringArray;
  end;

  TExportReadyKind = (erkScopeCsv, erkScopeSr, erkDmmCsv, erkTestCsv, erkDecCsv, erkBodeCsv);

  TDeviceController = class;

  TLoopThread = class(TThread)
  private
    FCtrl: TDeviceController;
    FLoopId: Integer;
    FKind: (lkNone, lkDmm, lkScope, lkBode);
  protected
    procedure Execute; override;
  public
    constructor Create(ACtrl: TDeviceController; ALoopId: Integer; AKind: Integer);
  end;

  TWatchThread = class(TThread)
  private
    FCtrl: TDeviceController;
    FOpens: Integer;
  protected
    procedure Execute; override;
  public
    constructor Create(ACtrl: TDeviceController; AOpens: Integer);
  end;

  TAsyncProc = procedure of object;

  TDeviceController = class
  private
    FLock: TCriticalSection;
    FLink: TScpiLink;
    FNotifyHwnd: HWND;
    FUiSeq: LongInt;

    // State
    FLinkState: TLinkState;
    FErrorMsg: string;
    FErrorsCount: Integer;
    FIdn: TIdnInfo;
    FFwWarnVisible: Boolean;
    FFwWarnVersion: string;
    FFwAnswerEvent: TEvent;
    FFwAnswerOk: Boolean;

    FModel: TModel;
    FProfile: TProfile;
    FVia: TLinkKind;
    FVoltWarn: TVoltWarn;
    FSignal: TSignalState;
    FPar: Boolean;
    FMode: TMode;
    FWorkspaces: array[TMode] of TWorkspace;
    FRemote: Boolean;
    FStatsText: string;
    FLease: string;
    FSession: Integer;
    FSwitching: Boolean;
    FExpectClose: Boolean;
    FLastComPort: string;
    FWifiHost: string;

    // View
    FCursors: TCursorMode;
    FFftOn: Boolean;
    FFftWin: TFftWindow;
    FFftScale: TFftScale;
    FFftSrc: Integer;
    FFftSpan: TFftSpan;
    FFftMarkers: Boolean;
    FXyOn: Boolean;
    FXyStyle: TXyStyle;
    FTrendWin: Integer;
    FHasTrendY: Boolean;
    FTrendYKey: string;
    FTrendYLo: Double;
    FTrendYHi: Double;
    FBodeCursors: Boolean;
    FScopeMeasPicks: TStringArray;

    // DMM
    FDmm: TDmmCfg;
    FDmmSent: TDmmCfg;
    FHasDmmSent: Boolean;
    FDmmLocalAt: QWord;
    FRanges: TDoubleArray;
    FFahrenheit: Boolean;
    FHasTc: Boolean;
    FTc: TTcType;
    FTcCj: Double;
    FReading: TDmmReading;
    FDmmRec: TRecording;
    FDmmStats: TDmmStats;
    FRecorded: TRecordedMeta;
    FSavedOffer: TSavedOffer;
    FSavedLen: Integer;
    FSavedGen: Integer;
    FLastFlushTick: QWord;
    FJunctionNeeded: Boolean;
    FLogging: Boolean;
    FArmed: Boolean;
    FLogTrig: TLogTrig;
    FLogOutside: Boolean;
    FDiscardNextDmm: Boolean;
    FConfBusyDmm: Boolean;
    FLastDmmFuncStr: string;
    FLastDmmSeq: Integer;

    // DMM Test
    FTestState: TTestState;
    FTestTrack: TTestTrack;

    // Scope
    FScope: TScopeCfg;
    FScopeSent: TScopeCfg;
    FHasScopeSent: Boolean;
    FScopeLocalAt: QWord;
    FScopeStatus: TScopeStatus;
    FFrames: TFrameArray;
    FRefs: array[0..1] of TFrame;
    FFftFrame: TFrame;
    FMeas: array[0..1] of TMeas;
    FMeasStats: TMeasStatMap;
    FStatsKey: string;
    FStatsSeq: array[0..1] of Integer;
    FFrameVersion: Integer;
    FWavSent: TStringList;
    FLastRecValid: Boolean;
    FLastRecSamples: Integer;
    FLastRecInterval: Double;
    FLastRecOrigin0: Double;
    FGroupedOffOpens: Integer;
    FPausedCount: Integer;
    FDueStatusAt: QWord;
    FDueSettingsAt: QWord;

    // Decoder
    FDecSetup: TDecSetup;
    FDecSent: TDecSetup;
    FHasDecSent: Boolean;
    FDecLocalAt: QWord;
    FDecoder: TDecoderState;
    FDecPollDue: QWord;
    FDecCfgDue: QWord;
    FDecHash: string;
    FLeaveDecOwed: Boolean;

    // Gen & Bode
    FGen: TGenCfg;
    FGenSent: TGenCfg;
    FHasGenSent: Boolean;
    FGenLocalAt: QWord;
    FBode: TBodeCfg;

    // Console
    FConsoleLog: TStringList;

    // Loops & Flush timers
    FLoopId: Integer;
    FLoopThread: TLoopThread;
    FWatchThread: TWatchThread;
    FFlushPending: array[0..3] of Boolean; // 0=dmm, 1=scope, 2=gen, 3=dec
    FFlushDueAt: array[0..3] of QWord;

    // Pending async result payloads for UI dialogs
    FPendingExportBytes: TBytes;
    FPendingExportName: string;
    FPendingShotBmp: TBytes;
    FPendingFiles: TDeviceFileArray;
    FPendingFilesSkipped: Integer;
    FPendingFilesErr: string;
    FPendingFileBytes: TBytes;
    FPendingFileName: string;
    FPendingFileErr: string;

    procedure NotifyUI;
    procedure PostToast(const Msg: string);
    procedure Fail(const Msg: string);
    procedure CLog(const Line: string);
    procedure OnLinkClosed;
    function Serves(P: TProfile): Boolean;
    function Alive(LoopId: Integer): Boolean;
    function CurrentLoop(LoopId: Integer): Boolean;

    function Ctl(const Cmds: array of string; TimeoutMs: Integer = 0; Quiet: Boolean = False): string;
    procedure ForgetWav;
    function WavRun(const Lines: array of string; TimeoutMs: Integer;
      Each: TReplyCallback; out Replies: TReplyArray; out ErrMsg: string; InsideTx: Boolean): Boolean;

    // Connection helpers
    procedure DoConnectUsb(const PortName: string);
    procedure DoConnectWifi(const Host: string);
    function Handshake(Probe: Boolean): Boolean;
    procedure ProbeBoard;
    function AskFw(const Fw: string): Boolean;
    procedure AfterOpen;
    procedure StartLoopLocked;
    procedure StopLoop(WaitMs: Integer = 10000);
    procedure ReconnectWorker;
    function ReopenUsb(const OldPort: string; TimeoutMs: Integer; Probe: Boolean;
      MineSession: Integer; const ExpectedSerial: string): Boolean;
    function ReopenWifi(TimeoutMs: Integer; Probe: Boolean;
      MineSession: Integer; const ExpectedSerial: string): Boolean;
    function SwitchProfile(Want: TProfile; MineSession: Integer): Boolean;
    function ToProfile(Want: TProfile; MineSession: Integer): Boolean;

    // DMM Loop
    procedure RunDmmLoop(LoopId: Integer);
    function ReadDmmCfg(Force: Boolean): Boolean;
    procedure ReadDmmDeviceSide;
    procedure PushDmmReading(const F: TStringArray);
    procedure LogDmmReading(IdFunc: TDmmFunc; HasV: Boolean; V: Double; RangeIdx1Based: Integer; Joins: Boolean);
    procedure ProcessDmmTestReading(IdFunc: TDmmFunc; HasV: Boolean; V: Double; RangeIdx1Based: Integer);
    procedure FlushDmm;

    // Scope Loop
    procedure RunScopeLoop(LoopId: Integer);
    function ReadScope(Force, ReadSettings, Lease: Boolean): Boolean;
    procedure ReadWaiting;
    function FetchChannel(Ch: Integer; Pts, TimeoutMs: Integer; Full, Peak: Boolean;
      out Fr: TFrame; InsideTx: Boolean; out ErrMsg: string): Boolean;
    procedure MeasureLive(const Got: TFrameArray; const ReadUnderKey: string);
    procedure ReadSpectrum(var FftCh: Integer; var FftDue: QWord; const Got: TFrameArray);
    procedure FlushScope;

    // Decoder
    procedure EnterDecoder;
    procedure LeaveDecoder(Quick: Boolean);
    function ReadDecoder: Boolean;
    function ReadDecCfg(Force: Boolean): Boolean;
    procedure FlushDec;

    // Gen
    function ReadGen(Force: Boolean): Boolean;
    procedure FlushGen;

    // Bode
    procedure RunBodeSweep(LoopId: Integer);

    procedure SpawnWorker(Proc: TAsyncProc);
    procedure DoDisconnect;
    procedure DoResetDmmStat;
    function GetUiSeq: LongInt;
  public
    constructor Create(ANotifyHwnd: HWND);
    destructor Destroy; override;
    procedure SetNotifyHwnd(Hwnd: HWND);
    property UiSeq: LongInt read GetUiSeq;
    procedure ApplyViewPrefs(const P: TViewPrefs);
    procedure ExtractViewPrefs(var P: TViewPrefs);
    procedure GetSnapshot(out S: TUiSnapshot);

    // Trend & DMM recording thread-safe snapshots for drawing
    function DecimateRecording(X0, X1: Double; Cols: Integer): TRecTrace;
    function GetRecordingBounds(out FirstT, LastT, Coulombs: Double; out ValidCount: Integer): Boolean;
    function GetDmmStatsCopy(Dest: TDmmStats): Boolean;
    procedure GetScopeFramesCopy(out LiveFrames: TFrameArray; out Ref0, Ref1, FftFr: TFrame);

    // Commands from GUI
    procedure ConnectUsbAsync(const PortName: string);
    procedure ConnectWifiAsync(const Host: string);
    procedure DisconnectAsync;
    procedure AnswerFwWarn(Ok: Boolean);
    procedure SetModeAsync(M: TMode);
    procedure SetWorkspace(M: TMode; W: TWorkspace);
    procedure SetRemoteAsync(V: Boolean);
    procedure TakeScreenshotAsync;
    procedure ConsoleSendAsync(const Cmd: string);
    procedure DeviceInfoAsync;
    procedure DismissSignalWarning;

    // Periodic 50ms tick from main thread to flush coalesced slice edits & save recording
    procedure Tick50ms;

    // Slice updates from GUI
    procedure PatchDmm(const NewCfg: TDmmCfg);
    procedure SetDmmFunc(F: TDmmFunc);
    procedure SetThermocouple(Tc: TTcType);
    procedure SetTcCj(V: Double);
    procedure ClearDmmDataAsync;
    procedure StartDmmLog;
    procedure StopDmmLog;
    procedure SetLogTrig(const T: TLogTrig);
    procedure RestoreSavedLog;
    procedure DiscardSavedLog;
    procedure SetTrendWin(WinSec: Integer);
    procedure SetTrendY(HasY: Boolean; const Key: string; Lo, Hi: Double);
    procedure ExportDmmCsv(const FilePath: string);

    // Test workspace
    procedure SetTestRef(Tf: TTestFunc; const Ref: TTestRef);
    procedure SetTestSound(On: Boolean);
    procedure ClearTestBatch;
    procedure ExportTestCsv(const FilePath: string);

    // Scope & Decoder actions
    procedure PatchScope(const NewCfg: TScopeCfg);
    procedure ScopeRunAsync;
    procedure ScopeStopAsync;
    procedure ScopeSingleAsync;
    procedure ScopeForceAsync;
    procedure ScopeAutoAsync;
    procedure ExportScopeAsync(Fmt: TExportReadyKind);
    function FreezeRef(Ch: Integer): Boolean;
    procedure ClearRef(Ch: Integer);
    function LoadRefCsv(const Text: string): string;
    procedure ResetMeasStatsCmd;
    procedure SetCursors(C: TCursorMode);
    procedure SetXy(On: Boolean);
    procedure SetXyStyle(St: TXyStyle);
    procedure SetFft(On: Boolean);
    procedure SetFftOpts(Win: TFftWindow; Scale: TFftScale; Src: Integer; Span: TFftSpan; Markers: Boolean);
    procedure SetMeasPicks(const Picks: TStringArray);
    procedure PatchDec(const NewDec: TDecSetup);
    procedure ExportDecCsv(const FilePath: string);

    // Gen & Bode actions
    procedure PatchGen(const NewGen: TGenCfg);
    procedure PatchBode(const NewBode: TBodeCfg);
    procedure SetBodeCursors(On: Boolean);
    procedure BodeSweepStartAsync;
    procedure BodeSweepStop;
    procedure ExportBodeCsv(const FilePath: string);

    // Files
    procedure OpenFilesAsync;
    procedure CloseFilesAsync;
    procedure ListFolderAsync(Folder: TFolderKind);
    procedure DownloadFileAsync(Folder: TFolderKind; const F: TDeviceFile);

    // Retrieve pending buffers from main thread on WM_APP_*
    procedure TakePendingExport(out Name: string; out Data: TBytes);
    procedure TakePendingShot(out BmpData: TBytes);
    procedure TakePendingFilesList(out Files: TDeviceFileArray; out Skipped: Integer; out ErrMsg: string);
    procedure TakePendingFileData(out Name: string; out Data: TBytes; out ErrMsg: string);
  end;

implementation

const
  LIVE_PTS = 1024;
  XY_PTS = 8192;
  FFT_MAX = 65536;
  FFT_MS = 500;
  MEAS_MS = 300;
  WIRELESS_PTS = 320;
  WIRELESS_VIEWS = 3;
  WIRELESS_MEAS_MS = 500;
  WIRELESS_XY_PTS = 1024;
  WIRELESS_FFT_MAX = 8192;
  WIRELESS_BODE_PTS = 2048;
  FRAME_MAX_MS = 1000;
  STATUS_MS = 500;
  SETTINGS_MS = 500;
  LOCKED_SETTINGS_MS = 5000;
  EDIT_READ_MS = 1300;
  PROFILE_WAIT_MS = 10000;
  DISCONNECT_WAIT_MS = 1500;

type
  TAnonThread = class(TThread)
  private
    FProc: TAsyncProc;
  protected
    procedure Execute; override;
  public
    constructor Create(AProc: TAsyncProc);
  end;

  TConnectThread = class(TThread)
  private
    FCtrl: TDeviceController;
    FIsUsb: Boolean;
    FArg: string;
  protected
    procedure Execute; override;
  public
    constructor Create(ACtrl: TDeviceController; IsUsb: Boolean; const Arg: string);
  end;

  TModeThread = class(TThread)
  private
    FCtrl: TDeviceController;
    FMode: TMode;
  protected
    procedure Execute; override;
  public
    constructor Create(ACtrl: TDeviceController; M: TMode);
  end;

  TStrArgThread = class(TThread)
  private
    FCtrl: TDeviceController;
    FKind: Integer;
    FArg: string;
  protected
    procedure Execute; override;
  public
    constructor Create(ACtrl: TDeviceController; Kind: Integer; const Arg: string);
  end;

  TFileThread = class(TThread)
  private
    FCtrl: TDeviceController;
    FIsDownload: Boolean;
    FFolder: TFolderKind;
    FFile: TDeviceFile;
  protected
    procedure Execute; override;
  public
    constructor CreateList(ACtrl: TDeviceController; Folder: TFolderKind);
    constructor CreateDownload(ACtrl: TDeviceController; Folder: TFolderKind; const F: TDeviceFile);
  end;

{ Helper Threads }

constructor TAnonThread.Create(AProc: TAsyncProc);
begin
  inherited Create(False);
  FreeOnTerminate := True;
  FProc := AProc;
end;

procedure TAnonThread.Execute;
begin
  if Assigned(FProc) then FProc();
end;

constructor TConnectThread.Create(ACtrl: TDeviceController; IsUsb: Boolean; const Arg: string);
begin
  inherited Create(False);
  FreeOnTerminate := True;
  FCtrl := ACtrl; FIsUsb := IsUsb; FArg := Arg;
end;

procedure TConnectThread.Execute;
begin
  if FIsUsb then FCtrl.DoConnectUsb(FArg) else FCtrl.DoConnectWifi(FArg);
end;

constructor TModeThread.Create(ACtrl: TDeviceController; M: TMode);
begin
  inherited Create(False);
  FreeOnTerminate := True;
  FCtrl := ACtrl;
  FMode := M;
end;

procedure TModeThread.Execute;
var
  Id: Integer;
  Want: TProfile;
  HasWant, NeedLeave, IsPar: Boolean;
begin
  FCtrl.FLock.Acquire;
  try
    if (FCtrl.FLinkState in [lsSwitching, lsReconnecting]) or (FCtrl.FLease <> '') then Exit;
    NeedLeave := (FCtrl.FMode = mdScope) and (FCtrl.FWorkspaces[mdScope] = wsDecoder) and
                 (FMode <> mdScope) and (FCtrl.FLinkState = lsConnected);
    if NeedLeave then FCtrl.FLeaveDecOwed := True;
    FCtrl.FMode := FMode;
    FCtrl.NotifyUI;
  finally
    FCtrl.FLock.Release;
  end;

  FCtrl.StopLoop;

  FCtrl.FLock.Acquire;
  Id := FCtrl.FLoopId;
  NeedLeave := FCtrl.FLeaveDecOwed and not ((FCtrl.FMode = mdScope) and (FCtrl.FWorkspaces[mdScope] = wsDecoder));
  if not NeedLeave then FCtrl.FLeaveDecOwed := False;
  if FCtrl.FLinkState <> lsConnected then begin FCtrl.FLock.Release; Exit; end;
  FCtrl.FLock.Release;

  if NeedLeave then FCtrl.LeaveDecoder(False);

  HasWant := ProfileOf(FMode, Want);
  if HasWant then
    FCtrl.ToProfile(Want, FCtrl.FSession);

  FCtrl.FLock.Acquire;
  IsPar := False;
  try
    if not FCtrl.CurrentLoop(Id) or (FCtrl.FLinkState <> lsConnected) then Exit;
    if FCtrl.FPar and (FMode <> mdDmm) and (FMode <> mdGen) then
      IsPar := True;
  finally
    FCtrl.FLock.Release;
  end;
  if IsPar then FCtrl.StopDmmLog;

  FCtrl.FLock.Acquire;
  IsPar := FMode = mdGen;
  FCtrl.FLock.Release;

  if IsPar then FCtrl.ReadGen(True);

  FCtrl.FLock.Acquire;
  try
    if FCtrl.CurrentLoop(Id) and (FCtrl.FLinkState = lsConnected) then
      FCtrl.StartLoopLocked;
    FCtrl.NotifyUI;
  finally
    FCtrl.FLock.Release;
  end;
end;

constructor TStrArgThread.Create(ACtrl: TDeviceController; Kind: Integer; const Arg: string);
begin
  inherited Create(False);
  FreeOnTerminate := True;
  FCtrl := ACtrl; FKind := Kind; FArg := Arg;
end;

procedure TStrArgThread.Execute;
var
  Cmd, StatTxt, SweepCmd, Err: string;
  Replies: TReplyArray;
  WasRunning: Boolean;
  Got: TFrameArray;
  Chans: array of Integer;
  I: Integer;
begin
  case FKind of
    0: // ConsoleSend
      begin
        Cmd := FArg;
        FCtrl.CLog('> ' + Cmd);
        FCtrl.FLink.TxBegin;
        try
          FCtrl.ForgetWav;
          if Pos('?', Cmd) > 0 then
          begin
            if FCtrl.FLink.TxRun([Cmd], 10000, nil, Replies, Err) then
            begin
              if Length(Replies) > 0 then
              begin
                if Replies[0].IsBin then FCtrl.CLog(Format('<%d-byte block>', [Length(Replies[0].Bin)]))
                else FCtrl.CLog(Replies[0].Text);
              end;
            end
            else
              FCtrl.CLog('<' + Err + '>');
          end
          else
          begin
            if FCtrl.FLink.TxRun([Cmd, 'SYST:ERR?'], 5000, nil, Replies, Err) then
            begin
              if (Length(Replies) > 0) and (not Replies[0].Text.StartsWith('0,')) then
                FCtrl.CLog(Replies[0].Text);
            end
            else
              FCtrl.CLog('<' + Err + '>');
          end;
        finally
          FCtrl.ForgetWav;
          FCtrl.FLink.TxEnd;
        end;
      end;
    1: // ExportScope ('csv' or 'sr')
      begin
        FCtrl.FLock.Acquire;
        Inc(FCtrl.FPausedCount);
        FCtrl.FLock.Release;
        try
          // Fetch full records in transaction
          FCtrl.FLink.TxBegin;
          try
            FCtrl.FLock.Acquire;
            Chans := nil;
            for I := 0 to 1 do
              if FCtrl.FScope.Ch[I].On then
              begin
                SetLength(Chans, Length(Chans) + 1);
                Chans[High(Chans)] := I;
              end;
            if FCtrl.FScope.Sweep = swSING then SweepCmd := 'SING' else SweepCmd := 'RUN';
            FCtrl.FLock.Release;
            if Length(Chans) = 0 then Exit;

            if not FCtrl.FLink.TxRun(['TRIG:STAT?'], 1500, nil, Replies, Err) then
            begin
              FCtrl.Fail('Export failed: ' + Err);
              Exit;
            end;
            StatTxt := '';
            if Length(Replies) > 0 then StatTxt := Replies[0].Text;
            WasRunning := (StatTxt = 'RUN') or (StatTxt = 'AUTO') or (StatTxt = 'TD') or (StatTxt = 'WAIT');
            if WasRunning then
              FCtrl.FLink.TxRun(['STOP'], 1500, nil, Replies, Err);
            try
              SetLength(Got, Length(Chans));
              for I := 0 to High(Chans) do
              begin
                if not FCtrl.FetchChannel(Chans[I], 0, 30000, True, False, Got[I], True, Err) then
                begin
                  FCtrl.Fail('Export failed: ' + Err);
                  Exit;
                end;
              end;
              if (Length(Got) > 1) and (Got[0].Seq <> Got[1].Seq) then
              begin
                FCtrl.Fail('Export failed: channels came from different frames');
                Exit;
              end;
              FCtrl.FLock.Acquire;
              if FArg = 'csv' then
              begin
                FCtrl.FPendingExportBytes := TEncoding.UTF8.GetBytes(ScopeCsv(Got));
                FCtrl.FPendingExportName := Format('scope-%d.csv', [NowUnixMs]);
              end
              else
              begin
                FCtrl.FPendingExportBytes := SigrokSessionZip(Got);
                FCtrl.FPendingExportName := Format('scope-%d.sr', [NowUnixMs]);
              end;
              FCtrl.FLock.Release;
              if FCtrl.FNotifyHwnd <> 0 then
              begin
                if FArg = 'csv' then PostMessage(FCtrl.FNotifyHwnd, WM_APP_EXPORT_DONE, Ord(erkScopeCsv), 0)
                else PostMessage(FCtrl.FNotifyHwnd, WM_APP_EXPORT_DONE, Ord(erkScopeSr), 0);
              end;
            finally
              if WasRunning then
                FCtrl.FLink.TxRun([SweepCmd], 1500, nil, Replies, Err);
            end;
          finally
            FCtrl.FLink.TxEnd;
          end;
        finally
          FCtrl.FLock.Acquire;
          Dec(FCtrl.FPausedCount);
          FCtrl.FDueStatusAt := 0;
          FCtrl.FLock.Release;
        end;
      end;
  end;
end;

constructor TFileThread.CreateList(ACtrl: TDeviceController; Folder: TFolderKind);
begin
  inherited Create(False);
  FreeOnTerminate := True;
  FCtrl := ACtrl; FIsDownload := False; FFolder := Folder;
end;

constructor TFileThread.CreateDownload(ACtrl: TDeviceController; Folder: TFolderKind; const F: TDeviceFile);
begin
  inherited Create(False);
  FreeOnTerminate := True;
  FCtrl := ACtrl; FIsDownload := True; FFolder := Folder; FFile := F;
end;

procedure TFileThread.Execute;
var
  StartIdx, Total, Count, Skipped, N, P, Q: Integer;
  Reply, Err, NameStr, SizeStr, FName: string;
  Files: TDeviceFileArray;
  Replies: TReplyArray;
  Plain: TBytes;
  TimeoutMs: Integer;
begin
  if not FIsDownload then
  begin
    Files := nil;
    Skipped := 0;
    Err := '';
    StartIdx := 0;
    Total := 1;
    while StartIdx < Total do
    begin
      if not FCtrl.FLink.Query(Format('MMEM:CAT? "%s",%d', [FOLDER_NAMES[FFolder], StartIdx]), Reply, 5000) then
      begin
        Err := FCtrl.FLink.LastError;
        Break;
      end;
      P := Pos(',', Reply);
      if P <= 0 then begin Err := Reply; Break; end;
      Q := Pos(',', Reply, P + 1);
      if Q <= 0 then Q := Length(Reply) + 1;
      if (not TryStrToInt(Trim(Copy(Reply, 1, P - 1)), Total)) or
         (not TryStrToInt(Trim(Copy(Reply, P + 1, Q - P - 1)), Count)) then
      begin
        FCtrl.FLink.Query('SYST:ERR?', Err, 2000);
        if Err.StartsWith('-221') then Err := 'in use on the device (its Waveforms menu, or Clear waveforms running)';
        Break;
      end;
      // Parse "name",bytes pairs
      P := Q + 1;
      while P <= Length(Reply) do
      begin
        P := Pos('"', Reply, P);
        if P = 0 then Break;
        Q := Pos('"', Reply, P + 1);
        if Q = 0 then Break;
        NameStr := Copy(Reply, P + 1, Q - P - 1);
        P := Pos(',', Reply, Q + 1);
        if P = 0 then Break;
        Q := Pos(',', Reply, P + 1);
        if Q = 0 then Q := Length(Reply) + 1;
        SizeStr := Trim(Copy(Reply, P + 1, Q - P - 1));
        N := Length(Files);
        SetLength(Files, N + 1);
        Files[N].Name := NameStr;
        Files[N].Bytes := StrToInt64Def(SizeStr, 0);
        P := Q + 1;
      end;
      if Count > 0 then Inc(StartIdx, Count)
      else if StartIdx < Total then
      begin
        Inc(Skipped);
        Inc(StartIdx);
        FCtrl.FLink.Query('SYST:ERR?', Err, 2000);
        Err := '';
      end;
    end;
    FCtrl.FLock.Acquire;
    FCtrl.FPendingFiles := Files;
    FCtrl.FPendingFilesSkipped := Skipped;
    FCtrl.FPendingFilesErr := Err;
    FCtrl.FLock.Release;
    if FCtrl.FNotifyHwnd <> 0 then
      PostMessage(FCtrl.FNotifyHwnd, WM_APP_FILES_LIST, 0, 0);
  end
  else
  begin
    TimeoutMs := 3000 + Integer(FFile.Bytes div 250);
    FName := FFile.Name;
    Plain := nil;
    Err := '';
    if not FCtrl.FLink.Run([Format('MMEM:DATA? "%s/%s"', [FOLDER_NAMES[FFolder], FFile.Name])], TimeoutMs, Replies, Err) then
    begin
      if Err = '' then Err := 'Transfer failed';
    end
    else if (Length(Replies) = 0) or (not Replies[0].IsBin) then
    begin
      FCtrl.FLink.Query('SYST:ERR?', Err, 2000);
      if Err.StartsWith('-221') then Err := 'in use on the device (its Waveforms menu, or Clear waveforms running)';
      if (Err = '') and (Length(Replies) > 0) then Err := Replies[0].Text;
    end
    else
    begin
      if LowerCase(FFile.Name).EndsWith('.gz') then
      begin
        if GunzipBytes(Replies[0].Bin, Plain, Err) then
          FName := Copy(FFile.Name, 1, Length(FFile.Name) - 3)
        else
          Err := 'Decompress failed: ' + Err;
      end
      else
        Plain := Replies[0].Bin;
    end;
    FCtrl.FLock.Acquire;
    FCtrl.FPendingFileName := FName;
    FCtrl.FPendingFileBytes := Plain;
    FCtrl.FPendingFileErr := Err;
    FCtrl.FLock.Release;
    if FCtrl.FNotifyHwnd <> 0 then
      PostMessage(FCtrl.FNotifyHwnd, WM_APP_FILE_DATA, 0, 0);
  end;
end;

{ TLoopThread }

constructor TLoopThread.Create(ACtrl: TDeviceController; ALoopId: Integer; AKind: Integer);
begin
  inherited Create(False);
  FreeOnTerminate := False;
  FCtrl := ACtrl;
  FLoopId := ALoopId;
  case AKind of
    1: FKind := lkDmm;
    2: FKind := lkScope;
    3: FKind := lkBode;
    else FKind := lkNone;
  end;
end;

procedure TLoopThread.Execute;
begin
  case FKind of
    lkDmm: FCtrl.RunDmmLoop(FLoopId);
    lkScope: FCtrl.RunScopeLoop(FLoopId);
    lkBode: FCtrl.RunBodeSweep(FLoopId);
  end;
end;

{ TWatchThread }

constructor TWatchThread.Create(ACtrl: TDeviceController; AOpens: Integer);
begin
  inherited Create(False);
  FreeOnTerminate := True;
  FCtrl := ACtrl;
  FOpens := AOpens;
end;

procedure TWatchThread.Execute;
const
  PROFILE_POLL_MS = 1500;
  SIGNAL_POLL_MS = 5000;
var
  SignalDue, T0: QWord;
  IdnStr, RssiReply, WantFw: string;
  Parts: TStringArray;
  NewProf: TProfile;
  Dbm, Elapsed: Double;
  HasDbm, ShouldReadSig, DoFollow: Boolean;
  CurOpens: Integer;
  Rep: TReplyArray;
  Err: string;
begin
  SignalDue := 0;
  while not Terminated do
  begin
    Sleep(PROFILE_POLL_MS);
    if Terminated then Break;
    FCtrl.FLock.Acquire;
    CurOpens := FCtrl.FLink.Opens;
    if (FCtrl.FLink.Closed) or (CurOpens <> FOpens) then
    begin
      FCtrl.FLock.Release;
      Break;
    end;
    if FCtrl.FSwitching or (FCtrl.FLinkState <> lsConnected) or (FCtrl.FLease <> '') then
    begin
      FCtrl.FLock.Release;
      Continue;
    end;
    FCtrl.FLock.Release;

    if FCtrl.FLink.Query('*IDN?', IdnStr, 2000) and (IdnStr <> '') then
    begin
      Parts := IdnStr.Split([',']);
      if Length(Parts) >= 4 then
      begin
        if Trim(Parts[1]) = 'XDM1041' then NewProf := prXDM1041 else NewProf := prDS1052;
        FCtrl.FLock.Acquire;
        DoFollow := (not FCtrl.FSwitching) and (FCtrl.FLinkState = lsConnected) and (NewProf <> FCtrl.FProfile);
        if DoFollow then
          FCtrl.FLinkState := lsReconnecting;
        FCtrl.FLock.Release;

        if DoFollow then
        begin
          FCtrl.NotifyUI;
          FCtrl.StopLoop;
          FCtrl.FLock.Acquire;
          if not FCtrl.FLink.Closed and (FCtrl.FLink.Opens = FOpens) then
          begin
            FCtrl.FIdn.Model := Trim(Parts[1]);
            FCtrl.FIdn.Serial := Trim(Parts[2]);
            FCtrl.FIdn.Fw := Trim(Parts[3]);
            FCtrl.FIdn.Valid := True;
            FCtrl.FProfile := NewProf;
            FCtrl.FPar := False;
            FCtrl.FLock.Release;
            FCtrl.AfterOpen;
          end
          else
            FCtrl.FLock.Release;
        end;
      end;
    end;

    FCtrl.FLock.Acquire;
    WantFw := FCtrl.FIdn.Fw;
    ShouldReadSig := (GetTickCount64 >= SignalDue) and FwHas(WantFw, 'v023') and
                     (FCtrl.FLinkState = lsConnected) and (FCtrl.FLink.Opens = FOpens);
    FCtrl.FLock.Release;

    if ShouldReadSig then
    begin
      SignalDue := GetTickCount64 + SIGNAL_POLL_MS;
      // Clean RSSI query using Run inside Tx
      FCtrl.FLink.TxBegin;
      try
        T0 := GetTickCount64;
        if FCtrl.FLink.TxRun(['SYST:WIRE:RSSI?'], 2000, nil, Rep, Err) and (Length(Rep) > 0) then
        begin
          Elapsed := Double(GetTickCount64 - T0);
          RssiReply := Rep[0].Text;
          HasDbm := RssiOf(RssiReply, FCtrl.FLink.Kind, Dbm);
        end
        else
        begin
          Elapsed := 1e9;
          HasDbm := False;
          Dbm := 0;
        end;
      finally
        FCtrl.FLink.TxEnd;
      end;
      FCtrl.FLock.Acquire;
      if FCtrl.FLinkState = lsConnected then
        NextSignal(FCtrl.FSignal, HasDbm, Dbm, Elapsed);
      FCtrl.FLock.Release;
      FCtrl.NotifyUI;
    end;
  end;
end;

{ TDeviceController }

constructor TDeviceController.Create(ANotifyHwnd: HWND);
var
  M: TMode;
begin
  inherited Create;
  FNotifyHwnd := ANotifyHwnd;
  FLock := TCriticalSection.Create;
  FLink := TScpiLink.Create;
  FLink.OnClose := @OnLinkClosed;
  FFwAnswerEvent := TEvent.Create(nil, True, False, '');
  FDmmRec := TRecording.Create;
  FDmmStats := TDmmStats.Create;
  FWavSent := TStringList.Create;
  FConsoleLog := TStringList.Create;

  FLinkState := lsDisconnected;
  FModel := mdlZT703S;
  FProfile := prDS1052;
  FVia := lkUsb;
  FMode := mdScope;
  FWorkspaces[mdDmm] := wsLive;
  FWorkspaces[mdScope] := wsTrace;
  FWorkspaces[mdGen] := wsOutput;
  FWorkspaces[mdBode] := wsSweep;
  FGroupedOffOpens := -1;
  FLastDmmSeq := -1;

  // Defaults matching store.ts
  FCursors := cmOFF;
  FFftWin := fwHANN;
  FFftScale := fsDBV;
  FFftSrc := 0;
  FFftSpan := fspAUTO;
  FTrendWin := 0;
  FXyStyle := xyDots;
  FScopeMeasPicks := ['0:freq', '0:amp', '0:vpp', '0:duty', '1:freq', '1:amp', '1:vpp', '1:duty'];

  FDmm.Func := dfVDC;
  FDmm.Auto := True;
  FDmm.HoldMode := hmMAN;
  FTcCj := 25.0;

  FScope.Sweep := swAUTO;
  FScope.Ch[0].On := True; FScope.Ch[0].Coup := cpDC; FScope.Ch[0].Probe := 1; FScope.Ch[0].VdivMv := 1000;
  FScope.Ch[1].On := False; FScope.Ch[1].Coup := cpDC; FScope.Ch[1].Probe := 1; FScope.Ch[1].VdivMv := 1000;
  FScope.Tb := 15;
  FScope.Trig.TrigType := ttEDGE;
  FScope.Trig.Src := 1;
  FScope.Trig.Slope := tsPOS;
  FScope.Trig.Pos := 50.0;
  FScope.Trig.WhenCond := twGRE;
  FScope.Trig.TLow := 1e-6;
  FScope.Trig.TUpp := 1e-5;
  FScope.MDepth := 131072;
  FScope.Interleave := imOFF;

  FScopeStatus.Stat := '—';
  FScopeStatus.Srate := NaN;
  FScopeStatus.LastSweep := swAUTO;
  FScopeStatus.Fcnt[0] := NaN;
  FScopeStatus.Fcnt[1] := NaN;
  FScopeStatus.Capture.Seq := NaN;

  FDecSetup := DefaultDecSetup;

  FGen.Shape := shSIN;
  FGen.Freq := 1000.0;
  FGen.Duty := 50.0;
  FGen.Prof := gpDED;
  FGen.Low := 0;
  FGen.High := 4095;
  FGen.Drive := gdFACT;
  FGen.Amp := 3.0;

  FBode.StartHz := 10.0;
  FBode.StopHz := 100000.0;
  FBode.Ppd := 10;
  FBode.Count := 100;

  FTestState.Refs[tfRES].TolStr := '1';
  FTestState.Refs[tfDIOD].TolStr := '1';
  FTestState.Refs[tfCAP].TolStr := '1';
  FTestTrack := NoTestTrack;

  ResetMeasStats(FMeasStats);
  FStatsSeq[0] := -1; FStatsSeq[1] := -1;

  CheckSavedRecording(FSavedOffer);
end;

destructor TDeviceController.Destroy;
begin
  StopLoop(2000);
  FLink.OnClose := nil;
  FLink.Close;
  FLink.Free;
  FConsoleLog.Free;
  FWavSent.Free;
  FDmmStats.Free;
  FDmmRec.Free;
  FFwAnswerEvent.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TDeviceController.ApplyViewPrefs(const P: TViewPrefs);
var
  M: TMode;
  Tf: TTestFunc;
begin
  FLock.Acquire;
  try
    FCursors := P.Cursors;
    FFftWin := P.FftWin;
    FFftScale := P.FftScale;
    FFftSpan := P.FftSpan;
    if Length(P.ScopeMeas) > 0 then FScopeMeasPicks := Copy(P.ScopeMeas);
    FTrendWin := P.TrendWin;
    FHasTrendY := P.HasTrendY;
    FTrendYKey := P.TrendYKey;
    FTrendYLo := P.TrendYLo;
    FTrendYHi := P.TrendYHi;
    for M := Low(TMode) to High(TMode) do FWorkspaces[M] := P.Workspaces[M];
    FBode.StartHz := P.BodeStart;
    FBode.StopHz := P.BodeStop;
    FBode.Custom := P.BodeCustom;
    FBode.Ppd := P.BodePpd;
    FBode.Count := P.BodeCount;
    for Tf := Low(TTestFunc) to High(TTestFunc) do FTestState.Refs[Tf] := P.TestRefs[Tf];
    FWifiHost := P.WifiHost;
    FLastComPort := P.LastComPort;
  finally
    FLock.Release;
  end;
end;

procedure TDeviceController.ExtractViewPrefs(var P: TViewPrefs);
var
  M: TMode;
  Tf: TTestFunc;
begin
  FLock.Acquire;
  try
    P.Cursors := FCursors;
    P.FftWin := FFftWin;
    P.FftScale := FFftScale;
    P.FftSpan := FFftSpan;
    P.ScopeMeas := Copy(FScopeMeasPicks);
    P.TrendWin := FTrendWin;
    P.HasTrendY := FHasTrendY;
    P.TrendYKey := FTrendYKey;
    P.TrendYLo := FTrendYLo;
    P.TrendYHi := FTrendYHi;
    for M := Low(TMode) to High(TMode) do P.Workspaces[M] := FWorkspaces[M];
    P.BodeStart := FBode.StartHz;
    P.BodeStop := FBode.StopHz;
    P.BodeCustom := FBode.Custom;
    P.BodePpd := FBode.Ppd;
    P.BodeCount := FBode.Count;
    for Tf := Low(TTestFunc) to High(TTestFunc) do P.TestRefs[Tf] := FTestState.Refs[Tf];
    P.WifiHost := FWifiHost;
    P.LastComPort := FLastComPort;
  finally
    FLock.Release;
  end;
end;

procedure TDeviceController.GetSnapshot(out S: TUiSnapshot);
var
  I: Integer;
begin
  FLock.Acquire;
  try
    S.LinkState := FLinkState;
    S.ErrorMsg := FErrorMsg;
    S.ErrorsCount := FErrorsCount;
    S.Idn := FIdn;
    S.FwWarnVisible := FFwWarnVisible;
    S.FwWarnVersion := FFwWarnVersion;
    S.Model := FModel;
    S.Profile := FProfile;
    S.Via := FVia;
    S.VoltWarn := FVoltWarn;
    S.Signal := FSignal;
    S.Par := FPar;
    S.Mode := FMode;
    S.Remote := FRemote;
    S.StatsText := FStatsText;
    S.Lease := FLease;
    S.Workspaces := FWorkspaces;

    S.Cursors := FCursors;
    S.FftOn := FFftOn;
    S.FftWin := FFftWin;
    S.FftScale := FFftScale;
    S.FftSrc := FFftSrc;
    S.FftSpan := FFftSpan;
    S.FftMarkers := FFftMarkers;
    S.XyOn := FXyOn;
    S.XyStyle := FXyStyle;
    S.TrendWin := FTrendWin;
    S.HasTrendY := FHasTrendY;
    S.TrendYKey := FTrendYKey;
    S.TrendYLo := FTrendYLo;
    S.TrendYHi := FTrendYHi;
    S.Logging := FLogging;
    S.Armed := FArmed;
    S.LogTrig := FLogTrig;
    S.SavedOffer := FSavedOffer;
    S.JunctionNeeded := FJunctionNeeded;

    S.Dmm := FDmm;
    S.Ranges := Copy(FRanges);
    S.Fahrenheit := FFahrenheit;
    S.HasTc := FHasTc;
    S.Tc := FTc;
    S.TcCj := FTcCj;
    S.Reading := FReading;
    S.Recorded := FRecorded;
    S.TestState := FTestState;
    S.TestState.Rows := Copy(FTestState.Rows);

    S.Scope := FScope;
    S.ScopeStatus := FScopeStatus;
    S.ScopeMeasPicks := Copy(FScopeMeasPicks);
    S.Meas[0] := FMeas[0];
    S.Meas[1] := FMeas[1];
    S.MeasStats := FMeasStats;
    S.FrameVersion := FFrameVersion;
    S.Decoder := FDecoder;
    S.DecSetup := FDecSetup;

    S.Gen := FGen;
    S.Bode := FBode;
    S.Bode.Points := Copy(FBode.Points);
    S.BodeCursors := FBodeCursors;

    SetLength(S.ConsoleLog, FConsoleLog.Count);
    for I := 0 to FConsoleLog.Count - 1 do
      S.ConsoleLog[I] := FConsoleLog[I];
  finally
    FLock.Release;
  end;
end;

function TDeviceController.GetUiSeq: LongInt;
begin
  Result := InterlockedCompareExchange(FUiSeq, 0, 0);
end;

procedure TDeviceController.SetNotifyHwnd(Hwnd: HWND);
begin
  FLock.Acquire;
  FNotifyHwnd := Hwnd;
  FLock.Release;
end;

procedure TDeviceController.NotifyUI;
var
  H: HWND;
begin
  InterlockedIncrement(FUiSeq);
  H := FNotifyHwnd;
  if H <> 0 then
    PostMessage(H, WM_APP_DEV_UPDATE, 0, 0);
end;

procedure TDeviceController.PostToast(const Msg: string);
begin
  FLock.Acquire;
  FErrorMsg := Msg;
  FLock.Release;
  if FNotifyHwnd <> 0 then
    PostMessage(FNotifyHwnd, WM_APP_DEV_TOAST, 0, 0);
  NotifyUI;
end;

procedure TDeviceController.Fail(const Msg: string);
begin
  FLock.Acquire;
  FErrorMsg := Msg;
  Inc(FErrorsCount);
  FLock.Release;
  if FNotifyHwnd <> 0 then
    PostMessage(FNotifyHwnd, WM_APP_DEV_TOAST, 0, 0);
  NotifyUI;
end;

procedure TDeviceController.CLog(const Line: string);
begin
  FLock.Acquire;
  FConsoleLog.Add(Line);
  while FConsoleLog.Count > 500 do FConsoleLog.Delete(0);
  FLock.Release;
  NotifyUI;
end;

function TDeviceController.Serves(P: TProfile): Boolean;
begin
  Result := FPar or (FProfile = P);
end;

function TDeviceController.Alive(LoopId: Integer): Boolean;
begin
  Result := (LoopId = FLoopId) and (not FLink.Closed);
end;

function TDeviceController.CurrentLoop(LoopId: Integer): Boolean;
begin
  Result := LoopId = FLoopId;
end;

function JoinCmds(const Cmds: array of string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(Cmds) do
  begin
    if I > 0 then Result := Result + '; ';
    Result := Result + Cmds[I];
  end;
end;

function TDeviceController.Ctl(const Cmds: array of string; TimeoutMs: Integer; Quiet: Boolean): string;
var
  List: array of string;
  I, N, BaseT: Integer;
  HasGen, IsZt706: Boolean;
  OutTexts: TStringArray;
  ErrTxt: string;
begin
  if FLink.Closed then Exit('not connected');
  if Length(Cmds) = 0 then Exit('');
  if TimeoutMs <= 0 then
  begin
    if FLink.Kind = lkUsb then BaseT := 3000 else BaseT := 6000;
  end
  else
    BaseT := TimeoutMs;

  HasGen := False;
  for I := 0 to High(Cmds) do
    if (Pos('?', Cmds[I]) = 0) and
       (UpperCase(Cmds[I]).StartsWith('SOUR') or UpperCase(Cmds[I]).StartsWith('OUTP')) then
    begin
      HasGen := True;
      Break;
    end;
  if HasGen and (BaseT < 8000) then BaseT := 8000;

  FLock.Acquire;
  IsZt706 := FModel = mdlZT706S;
  FLock.Release;

  SetLength(List, 2 + Length(Cmds) * 2);
  List[0] := '*CLS';
  N := 1;
  for I := 0 to High(Cmds) do
  begin
    List[N] := Cmds[I];
    Inc(N);
    if IsZt706 and (Pos('?', Cmds[I]) = 0) and
       (UpperCase(Cmds[I]).StartsWith('SOUR') or UpperCase(Cmds[I]).StartsWith('OUTP')) then
    begin
      List[N] := '*OPC?';
      Inc(N);
    end;
  end;
  List[N] := 'SYST:ERR?';
  Inc(N);
  SetLength(List, N);

  if not FLink.Texts(List, OutTexts, BaseT) then
  begin
    ErrTxt := FLink.LastError;
    if ErrTxt = '' then ErrTxt := 'failed';
    if (not FLink.Closed) and (not Quiet) then
      Fail(JoinCmds(Cmds) + ' failed: ' + ErrTxt);
    Exit(ErrTxt);
  end;

  if Length(OutTexts) = 0 then Exit('');
  ErrTxt := OutTexts[High(OutTexts)];
  if not ErrTxt.StartsWith('0,') then
  begin
    if not Quiet then Fail(JoinCmds(Cmds) + ' -> ' + ErrTxt);
    Exit(ErrTxt);
  end;
  Result := '';
end;

procedure TDeviceController.ForgetWav;
begin
  FLock.Acquire;
  FWavSent.Clear;
  FLock.Release;
end;

function TDeviceController.WavRun(const Lines: array of string; TimeoutMs: Integer;
  Each: TReplyCallback; out Replies: TReplyArray; out ErrMsg: string; InsideTx: Boolean): Boolean;
var
  Filtered: array of string;
  I, N, Sp: Integer;
  L, Head, Val: string;
  IsSess: Boolean;
begin
  SetLength(Filtered, Length(Lines));
  N := 0;
  FLock.Acquire;
  try
    for I := 0 to High(Lines) do
    begin
      L := Lines[I];
      IsSess := L.StartsWith('WAV:SOUR ') or L.StartsWith('WAV:STAR ') or
                L.StartsWith('WAV:STOP ') or L.StartsWith('WAV:POIN ') or
                L.StartsWith('WAV:POIN:MODE ');
      if IsSess then
      begin
        Sp := Pos(' ', L);
        Head := Copy(L, 1, Sp - 1);
        Val := Copy(L, Sp + 1, MaxInt);
        if FWavSent.Values[Head] = Val then Continue;
        FWavSent.Values[Head] := Val;
      end;
      Filtered[N] := L;
      Inc(N);
    end;
  finally
    FLock.Release;
  end;
  SetLength(Filtered, N);
  if InsideTx then
    Result := FLink.TxRun(Filtered, TimeoutMs, Each, Replies, ErrMsg)
  else
  begin
    FLink.TxBegin;
    try
      Result := FLink.TxRun(Filtered, TimeoutMs, Each, Replies, ErrMsg);
    finally
      FLink.TxEnd;
    end;
  end;
  if not Result then ForgetWav;
end;

// ---- Connection / Profile-Switch State Machine ----

procedure TDeviceController.ConnectUsbAsync(const PortName: string);
begin
  FLock.Acquire;
  if FLinkState <> lsDisconnected then begin FLock.Release; Exit; end;
  FLinkState := lsConnecting;
  FErrorMsg := '';
  FLastComPort := PortName;
  FLock.Release;
  NotifyUI;
  TConnectThread.Create(Self, True, PortName);
end;

procedure TDeviceController.ConnectWifiAsync(const Host: string);
begin
  FLock.Acquire;
  if FLinkState <> lsDisconnected then begin FLock.Release; Exit; end;
  FLinkState := lsConnecting;
  FErrorMsg := '';
  FWifiHost := Trim(Host);
  FLock.Release;
  NotifyUI;
  TConnectThread.Create(Self, False, Trim(Host));
end;

procedure TDeviceController.DoConnectUsb(const PortName: string);
var
  T: TUsbSerialTransport;
  Ok: Boolean;
  ErrMsg: string;
begin
  T := TUsbSerialTransport.Create;
  if not T.Open(PortName) then
  begin
    ErrMsg := T.LastError;
    T.Free;
    FLock.Acquire;
    FLinkState := lsDisconnected;
    FLock.Release;
    Fail('Connect failed: ' + ErrMsg);
    Exit;
  end;
  FLink.OnClose := nil;
  FLink.OpenTransport(T);
  Ok := Handshake(True);
  if not Ok then
  begin
    FLink.Close;
    FLock.Acquire;
    FLinkState := lsDisconnected;
    FLock.Release;
    Fail('Connect failed: No OpenOSC reply to *IDN? on ' + PortName);
    Exit;
  end;
  if not AskFw(FIdn.Fw) then
  begin
    FExpectClose := True;
    FLink.Close;
    FExpectClose := False;
    FLock.Acquire;
    FLinkState := lsDisconnected;
    FLock.Release;
    NotifyUI;
    Exit;
  end;
  AfterOpen;
end;

procedure TDeviceController.DoConnectWifi(const Host: string);
var
  T: TWifiWsTransport;
  Ok: Boolean;
  ErrMsg: string;
begin
  T := TWifiWsTransport.Create;
  if not T.Open(Host, 5026) then
  begin
    ErrMsg := T.LastError;
    T.Free;
    FLock.Acquire;
    FLinkState := lsDisconnected;
    FLock.Release;
    Fail('Connect failed: ' + ErrMsg);
    Exit;
  end;
  FLink.OnClose := nil;
  FLink.OpenTransport(T);
  Ok := Handshake(True);
  if not Ok then
  begin
    FLink.Close;
    FLock.Acquire;
    FLinkState := lsDisconnected;
    FLock.Release;
    Fail('Connect failed: No OpenOSC reply to *IDN? over Wi-Fi');
    Exit;
  end;
  if not AskFw(FIdn.Fw) then
  begin
    FExpectClose := True;
    FLink.Close;
    FExpectClose := False;
    FLock.Acquire;
    FLinkState := lsDisconnected;
    FLock.Release;
    NotifyUI;
    Exit;
  end;
  AfterOpen;
end;

function TDeviceController.Handshake(Probe: Boolean): Boolean;
var
  IdnStr: string;
  Parts: TStringArray;
begin
  if not FLink.Identify(10, IdnStr) then Exit(False);
  FLink.OnClose := @OnLinkClosed;
  Parts := IdnStr.Split([',']);
  FLock.Acquire;
  if Length(Parts) >= 4 then
  begin
    FIdn.Valid := True;
    FIdn.Model := Trim(Parts[1]);
    FIdn.Serial := Trim(Parts[2]);
    FIdn.Fw := Trim(Parts[3]);
    if FIdn.Model = 'XDM1041' then FProfile := prXDM1041 else FProfile := prDS1052;
  end;
  FVia := FLink.Kind;
  FPar := False;
  FillChar(FSignal, SizeOf(FSignal), 0);
  FillChar(FVoltWarn, SizeOf(FVoltWarn), 0);
  FLock.Release;
  if Probe then ProbeBoard;
  Result := True;
end;

procedure TDeviceController.ProbeBoard;
var
  CapStr, Dummy: string;
  Mdl: TModel;
  OutTexts: TStringArray;
  I: Integer;
  V: Double;
  HasAmp: Boolean;
begin
  if FwHas(FIdn.Fw, 'v023') then
  begin
    if FLink.Query('SYST:CAP?', CapStr, 2000) and CapsModel(CapStr, Mdl) then
    begin
      FLock.Acquire;
      FModel := Mdl;
      FLock.Release;
      Exit;
    end;
  end;
  for I := 0 to 2 do
  begin
    if FLink.Texts(['*CLS', 'SOUR:VOLT?', 'SYST:ERR?'], OutTexts, 2000) and (Length(OutTexts) >= 2) then
    begin
      HasAmp := TryStrToFloat(Trim(OutTexts[0]), V, InvariantFS) and not IsNan(V);
      if HasAmp then
      begin
        if OutTexts[1].StartsWith('0,') then
        begin
          FLock.Acquire; FModel := mdlZT706S; FLock.Release; Exit;
        end;
      end
      else if OutTexts[1].StartsWith('-241') then
      begin
        FLock.Acquire; FModel := mdlZT703S; FLock.Release; Exit;
      end;
    end;
    FLink.Identify(3, Dummy);
  end;
  FLock.Acquire;
  FModel := mdlZT703S;
  FLock.Release;
end;

function TDeviceController.AskFw(const Fw: string): Boolean;
begin
  if FwHas(Fw, 'min') then Exit(True);
  FLock.Acquire;
  FFwWarnVersion := Fw;
  FFwWarnVisible := True;
  FFwAnswerOk := False;
  FFwAnswerEvent.ResetEvent;
  FLock.Release;
  NotifyUI;
  FFwAnswerEvent.WaitFor(INFINITE);
  Result := FFwAnswerOk;
end;

procedure TDeviceController.AnswerFwWarn(Ok: Boolean);
begin
  FLock.Acquire;
  FFwAnswerOk := Ok;
  FFwWarnVisible := False;
  FFwAnswerEvent.SetEvent;
  FLock.Release;
  NotifyUI;
end;

procedure TDeviceController.AfterOpen;
var
  RemStr: string;
  Want: TProfile;
  Fits, HasWant: Boolean;
  OpensVal: Integer;
  LinkK: TLinkKind;
begin
  if not FLink.Query('SYST:REM?', RemStr, 2000) then RemStr := '0';
  FLock.Acquire;
  FRemote := ScpiOn(RemStr);
  HasWant := ProfileOf(FMode, Want);
  Fits := (not HasWant) or (Want = FProfile);
  if not Fits then
  begin
    if FProfile = prXDM1041 then FMode := mdDmm else FMode := mdScope;
  end;
  FLastDmmSeq := -1;
  FLinkState := lsConnected;
  OpensVal := FLink.Opens;
  LinkK := FLink.Kind;
  StartLoopLocked;
  FLock.Release;
  NotifyUI;
  ReadGen(True);
  if LinkK <> lkUsb then
    FWatchThread := TWatchThread.Create(Self, OpensVal);
end;

procedure TDeviceController.StartLoopLocked;
var
  KindInt: Integer;
begin
  if FLease <> '' then Exit;
  if ((FMode = mdDmm) or ((FMode = mdGen) and (FLogging or FArmed))) and Serves(prXDM1041) then
    KindInt := 1
  else if (FMode = mdScope) and Serves(prDS1052) then
    KindInt := 2
  else
  begin
    if FProfile = prDS1052 then FStatsText := LinkLabel(FLink.Kind) + ' · DS1052 profile · idle'
    else FStatsText := LinkLabel(FLink.Kind) + ' · XDM1041 profile · idle';
    Exit;
  end;
  Inc(FLoopId);
  FLoopThread := TLoopThread.Create(Self, FLoopId, KindInt);
end;

procedure TDeviceController.StopLoop(WaitMs: Integer);
var
  Th: TLoopThread;
begin
  FLock.Acquire;
  Inc(FLoopId);
  Th := FLoopThread;
  FLoopThread := nil;
  FLock.Release;
  if Th <> nil then
  begin
    Th.Terminate;
    WaitForSingleObject(Th.Handle, WaitMs);
    Th.Free;
  end;
end;

procedure TDeviceController.OnLinkClosed;
var
  ShouldReconn: Boolean;
begin
  AnswerFwWarn(False);
  FLock.Acquire;
  if FSwitching then
  begin
    FLock.Release;
    Exit;
  end;
  ShouldReconn := (not FExpectClose) and (FLinkState = lsConnected);
  FLock.Release;

  if ShouldReconn then
  begin
    SpawnWorker(@ReconnectWorker);
    Exit;
  end;

  StopLoop(DISCONNECT_WAIT_MS);
  FLock.Acquire;
  FLinkState := lsDisconnected;
  if FLease = 'files' then FLease := '';
  if not FExpectClose then
  begin
    FLock.Release;
    Fail('Device disconnected (cable, hub or reboot).');
    Exit;
  end;
  FExpectClose := False;
  FLock.Release;
  NotifyUI;
end;

procedure TDeviceController.ReconnectWorker;
var
  MineSession: Integer;
  OldPort, Serial, Host: string;
  K: TLinkKind;
  Ok: Boolean;
begin
  FLock.Acquire;
  MineSession := FSession;
  FSwitching := True;
  FLinkState := lsReconnecting;
  OldPort := FLastComPort;
  Host := FWifiHost;
  Serial := FIdn.Serial;
  K := FLink.Kind;
  if (FMode = mdDmm) or (FMode = mdGen) then StopDmmLog;
  FLeaveDecOwed := False;
  if FLease = 'files' then FLease := '';
  FLock.Release;
  NotifyUI;

  try
    StopLoop;
    FLink.Close;
    if K = lkUsb then
      Ok := ReopenUsb(OldPort, RECONNECT_MS, True, MineSession, Serial)
    else
      Ok := ReopenWifi(ReconnectTimeoutMs(K), True, MineSession, Serial);

    if (not Ok) or (MineSession <> FSession) then
    begin
      FLink.Close;
      FLock.Acquire;
      FLinkState := lsDisconnected;
      FLock.Release;
      if MineSession = FSession then
        Fail('Device disconnected (cable, hub or reboot).')
      else
        NotifyUI;
      Exit;
    end;

    if not AskFw(FIdn.Fw) or (MineSession <> FSession) then
    begin
      FLink.Close;
      FLock.Acquire;
      FLinkState := lsDisconnected;
      FLock.Release;
      NotifyUI;
      Exit;
    end;
    AfterOpen;
  finally
    FLock.Acquire;
    FSwitching := False;
    FLock.Release;
  end;
end;

function TDeviceController.ReopenUsb(const OldPort: string; TimeoutMs: Integer; Probe: Boolean;
  MineSession: Integer; const ExpectedSerial: string): Boolean;
var
  Deadline: QWord;
  Ports: TSerialPortInfoArray;
  I: Integer;
  CandPort: string;
  T: TUsbSerialTransport;
begin
  Result := False;
  Deadline := GetTickCount64 + QWord(TimeoutMs);
  while (GetTickCount64 < Deadline) and (MineSession = FSession) do
  begin
    Ports := EnumerateSerialPorts;
    CandPort := '';
    // Prefer OpenOSC VID/PID, or OldPort
    for I := 0 to High(Ports) do
      if Ports[I].IsOpenOsc and (Ports[I].PortName <> OldPort) then
      begin
        CandPort := Ports[I].PortName;
        Break;
      end;
    if CandPort = '' then
      for I := 0 to High(Ports) do
        if Ports[I].IsOpenOsc or (Ports[I].PortName = OldPort) then
        begin
          CandPort := Ports[I].PortName;
          Break;
        end;
    if CandPort = '' then begin Sleep(40); Continue; end;

    T := TUsbSerialTransport.Create;
    if T.Open(CandPort) then
    begin
      FLink.OnClose := nil;
      FLink.OpenTransport(T);
      if Handshake(Probe) then
      begin
        if (ExpectedSerial = '') or (FIdn.Serial = ExpectedSerial) then
        begin
          FLock.Acquire;
          FLastComPort := CandPort;
          FLock.Release;
          Exit(True);
        end;
      end;
      FLink.Close;
    end
    else
      T.Free;
    Sleep(50);
  end;
end;

function TDeviceController.ReopenWifi(TimeoutMs: Integer; Probe: Boolean;
  MineSession: Integer; const ExpectedSerial: string): Boolean;
var
  Deadline: QWord;
  T: TWifiWsTransport;
begin
  Result := False;
  Deadline := GetTickCount64 + QWord(TimeoutMs);
  while (GetTickCount64 < Deadline) and (MineSession = FSession) do
  begin
    T := TWifiWsTransport.Create;
    if T.Open(FWifiHost, 5026) then
    begin
      FLink.OnClose := nil;
      FLink.OpenTransport(T);
      if Handshake(Probe) then
      begin
        if (ExpectedSerial = '') or (FIdn.Serial = ExpectedSerial) then
          Exit(True);
        FLink.Close;
        Exit(False);
      end;
      FLink.Close;
    end
    else
      T.Free;
    Sleep(500);
  end;
end;

function TDeviceController.SwitchProfile(Want: TProfile; MineSession: Integer): Boolean;
var
  Cmd, OldPort, IdnStr: string;
  K: TLinkKind;
  Deadline: QWord;
  Replies: TReplyArray;
  Err: string;
  Parts: TStringArray;
  GotProf: TProfile;
begin
  Result := False;
  FLock.Acquire;
  FSwitching := True;
  FLinkState := lsSwitching;
  OldPort := FLastComPort;
  K := FLink.Kind;
  FLock.Release;
  NotifyUI;

  try
    if Want = prDS1052 then Cmd := 'SYST:MODE SCOPe' else Cmd := 'SYST:MODE DMM';
    FLink.Run([Cmd], 2000, Replies, Err);
    if K = lkUsb then
    begin
      Deadline := GetTickCount64 + 5000;
      while (not FLink.Closed) and (GetTickCount64 < Deadline) and (MineSession = FSession) do
        Sleep(10);
      FLink.Close;
      if not ReopenUsb(OldPort, PROFILE_WAIT_MS, False, MineSession, '') then
        raise Exception.Create('device did not come back');
    end
    else
    begin
      Deadline := GetTickCount64 + PROFILE_WAIT_MS;
      while (GetTickCount64 < Deadline) and (MineSession = FSession) do
      begin
        if FLink.Closed then
          if not ReopenWifi(Integer(Deadline - GetTickCount64), False, MineSession, '') then Break;
        if FProfile = Want then Break;
        if FLink.Identify(1, IdnStr) then
        begin
          Parts := IdnStr.Split([',']);
          if Length(Parts) >= 4 then
          begin
            if Trim(Parts[1]) = 'XDM1041' then GotProf := prXDM1041 else GotProf := prDS1052;
            if GotProf = Want then
            begin
              FLock.Acquire;
              FProfile := GotProf;
              FIdn.Model := Trim(Parts[1]);
              FIdn.Serial := Trim(Parts[2]);
              FIdn.Fw := Trim(Parts[3]);
              FLock.Release;
              Break;
            end;
          end;
        end;
        Sleep(80);
      end;
      if FProfile <> Want then raise Exception.Create('the meter did not switch profile');
    end;
    if MineSession <> FSession then begin FLink.Close; Exit(False); end;
    FLock.Acquire;
    FLastDmmSeq := -1;
  FLinkState := lsConnected;
    FLock.Release;
    Result := True;
  except
    on E: Exception do
    begin
      if MineSession = FSession then
      begin
        if not FLink.Closed then FLink.Close;
        FLock.Acquire;
        FLinkState := lsDisconnected;
        FLock.Release;
        Fail('Mode switch failed: ' + E.Message + '. Reconnect.');
      end;
    end;
  end;
  FLock.Acquire;
  FSwitching := False;
  FLock.Release;
end;

function TDeviceController.ToProfile(Want: TProfile; MineSession: Integer): Boolean;
var
  ParStr: string;
  NeedPar, CurPar: Boolean;
  CurProf: TProfile;
begin
  FLock.Acquire;
  NeedPar := FwHas(FIdn.Fw, 'v022') and (Want <> FProfile);
  CurProf := FProfile;
  FLock.Release;

  if NeedPar then
  begin
    if FLink.Query('SYST:PAR?', ParStr, 2000) then
    begin
      FLock.Acquire;
      FPar := ScpiOn(ParStr);
      FLock.Release;
    end;
  end;

  FLock.Acquire;
  CurPar := FPar;
  CurProf := FProfile;
  FLock.Release;

  if CurPar then
  begin
    if Want = prDS1052 then Ctl(['SYST:MODE SCOPe']) else Ctl(['SYST:MODE DMM']);
    Result := True;
  end
  else if Want <> CurProf then
    Result := SwitchProfile(Want, MineSession)
  else
    Result := True;
end;

procedure TDeviceController.DisconnectAsync;
begin
  SpawnWorker(@DoDisconnect);
end;

procedure TDeviceController.DoDisconnect;
var
  NeedLeave: Boolean;
begin
  FLock.Acquire;
  Inc(FSession);
  StopDmmLog;
  FLeaveDecOwed := False;
  FLease := '';
  NeedLeave := (FMode = mdScope) and (FWorkspaces[mdScope] = wsDecoder) and (FLinkState = lsConnected);
  FLock.Release;

  StopLoop(DISCONNECT_WAIT_MS);
  if NeedLeave then LeaveDecoder(True);

  FLock.Acquire;
  FExpectClose := True;
  FLock.Release;
  FLink.Close;
  FLock.Acquire;
  FExpectClose := False;
  FLinkState := lsDisconnected;
  FLock.Release;
  NotifyUI;
end;

procedure TDeviceController.SetModeAsync(M: TMode);
begin
  TModeThread.Create(Self, M);
end;

type
  TCmdKind = (ckRun, ckStop, ckSingle, ckForce, ckAuto, ckRemoteOn, ckRemoteOff, ckShot, ckInfo, ckLeaveDec, ckOpenFiles, ckCloseFiles);
  TCmdThread = class(TThread)
  private
    FCtrl: TDeviceController;
    FKind: TCmdKind;
  protected
    procedure Execute; override;
  public
    constructor Create(ACtrl: TDeviceController; AKind: TCmdKind);
  end;

procedure TDeviceController.SetWorkspace(M: TMode; W: TWorkspace);
var
  LeaveDec: Boolean;
begin
  FLock.Acquire;
  LeaveDec := (FLinkState = lsConnected) and (FMode = mdScope) and (M = mdScope) and
              (FWorkspaces[mdScope] = wsDecoder) and (W <> wsDecoder);
  FWorkspaces[M] := W;
  if not ((FMode = mdDmm) and (W = wsTest) and (FLinkState = lsConnected)) then
  begin
    FTestTrack.HasAnchor := False;
    FTestTrack.RunN := 0;
    FTestState.Phase := tpNone;
  end;
  FLock.Release;
  NotifyUI;
  if LeaveDec then
    TCmdThread.Create(Self, ckLeaveDec);
end;

procedure TDeviceController.SpawnWorker(Proc: TAsyncProc);
begin
  TAnonThread.Create(Proc);
end;

// ---- DMM Implementation ----

function TDeviceController.ReadDmmCfg(Force: Boolean): Boolean;
var
  V022, TempMode, Fahr: Boolean;
  Cmds, OutTexts, RangeParts: TStringArray;
  BaseCmds: array of string;
  I, N: Integer;
  FuncStr, ListStr, AutoStr, HoldStr, RelStr, HModeStr, CjStr, UnitStr, TypeStr: string;
  NewRanges: TDoubleArray;
  RV: Double;
  ParsedFunc: TDmmFunc;
  HasParsedFunc: Boolean;
  Hm: THoldMode;
  CjVal: Double;
  HasCjVal: Boolean;
  TcVal: TTcType;
  HasTcVal: Boolean;
  Unsent, Changed: Boolean;
begin
  Result := False;
  FLock.Acquire;
  V022 := FwHas(FIdn.Fw, 'v022');
  FLock.Release;

  if V022 then
    Cmds := ToMeterCmds(['FUNC2 FREQ', 'FUNC?', 'SYST:DMM:RANG:LIST?', 'AUTO?', 'SYST:DMM:HOLD?',
                         'SYST:DMM:REL?', 'SYST:DMM:HOLD:MODE?', 'SYST:DMM:TEMP:CJUN?',
                         'SYST:DMM:TEMP:UNIT?', 'SYST:DMM:TEMP:TYPE?', '*CLS'], True)
  else
    Cmds := ToMeterCmds(['FUNC2 FREQ', 'FUNC?', 'SYST:DMM:RANG:LIST?', 'AUTO?', 'SYST:DMM:HOLD?',
                         'SYST:DMM:REL?', 'SYST:DMM:HOLD:MODE?', 'SYST:DMM:TEMP:CJUN?',
                         'SYST:DMM:TEMP:UNIT?', '*CLS'], False);

  if not FLink.Texts(Cmds, OutTexts, 3000) then Exit(False);
  if Length(OutTexts) < 8 then Exit(False);

  FuncStr := OutTexts[0];
  ListStr := OutTexts[1];
  AutoStr := OutTexts[2];
  HoldStr := OutTexts[3];
  RelStr := OutTexts[4];
  HModeStr := OutTexts[5];
  CjStr := OutTexts[6];
  UnitStr := OutTexts[7];
  if V022 and (Length(OutTexts) >= 9) then TypeStr := OutTexts[8] else TypeStr := '';

  RangeParts := ListStr.Split([',']);
  NewRanges := nil;
  for I := 1 to High(RangeParts) do
    if TryStrToFloat(Trim(RangeParts[I]), RV, InvariantFS) and not IsNan(RV) then
    begin
      N := Length(NewRanges);
      SetLength(NewRanges, N + 1);
      NewRanges[N] := RV;
    end;

  HasParsedFunc := FuncFromDevice(FuncStr, NewRanges, ParsedFunc);
  Fahr := Trim(UnitStr) = 'F';

  FLock.Acquire;
  try
    TempMode := HasParsedFunc and ((ParsedFunc = dfTEMP) or (FHasTc and not V022 and (ParsedFunc = dfMVDC)));
    if ((FuncStr <> FLastDmmFuncStr) and (FLastDmmFuncStr <> '')) or (TempMode and (Fahr <> FFahrenheit)) then
    begin
      FReading.Valid := False;
      FJunctionNeeded := False;
    end;
    FLastDmmFuncStr := FuncStr;
    FRanges := NewRanges;
    FFahrenheit := Fahr;

    Unsent := FHasDmmSent and (Length(DmmDiff(FDmmSent, FDmm, V022)) > 0);
    if FConfBusyDmm or Unsent then Exit(True);

    if Force or (GetTickCount64 - FDmmLocalAt >= 1200) then
    begin
      if HasParsedFunc then FDmm.Func := ParsedFunc;
      for Hm := Low(THoldMode) to High(THoldMode) do
        if UpperCase(Trim(HModeStr)).StartsWith(HOLD_MODE_IDS[Hm]) then
        begin
          FDmm.HoldMode := Hm;
          Break;
        end;
      HasCjVal := TryStrToFloat(Trim(CjStr), CjVal, InvariantFS) and not IsNan(CjVal);
      FDmm.HasCj := HasCjVal;
      if HasCjVal then FDmm.Cj := CjVal;
      if V022 and TcOf(TypeStr, TcVal) then
      begin
        FDmm.HasTcType := (TcVal <> tcK);
        FDmm.TcType := TcVal;
      end;
      FDmm.Auto := ScpiOn(AutoStr);
      FDmm.Hold := ScpiOn(HoldStr);
      FDmm.Rel := ScpiOn(RelStr);
      FDmmSent := FDmm;
      FHasDmmSent := True;
    end;

    if V022 then
    begin
      FHasTc := (FDmm.Func = dfTEMP) and (FDmm.TcType <> tcK);
      FTc := FDmm.TcType;
    end
    else if HasParsedFunc and (ParsedFunc <> dfMVDC) and FHasTc then
      FHasTc := False;
  finally
    FLock.Release;
  end;
  NotifyUI;
  Result := True;
end;

procedure TDeviceController.ReadDmmDeviceSide;
var
  IsTemp, IsWarn: Boolean;
  QueryList: array of string;
  OutTexts: TStringArray;
  N, OVal, DVal, AVal: Integer;
  FuncStr, RemStr, UnitStr: string;
  NeedReadCfg: Boolean;
begin
  FLock.Acquire;
  IsTemp := (FDmm.Func = dfTEMP) or FHasTc;
  IsWarn := FwHas(FIdn.Fw, 'v023') and ((FDmm.Func = dfVDC) or (FDmm.Func = dfVAC));
  FLock.Release;

  SetLength(QueryList, 6);
  QueryList[0] := 'FUNC?';
  QueryList[1] := 'SYST:REM?';
  N := 2;
  if IsWarn then
  begin
    QueryList[N] := 'SYST:DMM:CONT? WARNING'; Inc(N);
    QueryList[N] := 'SYST:DMM:CONT? WARNDC'; Inc(N);
    QueryList[N] := 'SYST:DMM:CONT? WARNAC'; Inc(N);
  end;
  if IsTemp then
  begin
    QueryList[N] := 'SYST:DMM:TEMP:UNIT?'; Inc(N);
  end;
  SetLength(QueryList, N);

  if not FLink.Texts(ToMeterCmds(QueryList, FwHas(FIdn.Fw, 'v022')), OutTexts, 2000) then Exit;
  if Length(OutTexts) < 2 then Exit;

  FuncStr := OutTexts[0];
  RemStr := OutTexts[1];
  if IsTemp then UnitStr := OutTexts[High(OutTexts)] else UnitStr := '';

  FLock.Acquire;
  if IsWarn and (Length(OutTexts) >= 5) then
  begin
    OVal := StrToIntDef(Trim(OutTexts[2].Split([','])[0]), -1);
    DVal := StrToIntDef(Trim(OutTexts[3].Split([','])[0]), -1);
    AVal := StrToIntDef(Trim(OutTexts[4].Split([','])[0]), -1);
    if (OVal >= 0) and (DVal >= 0) and (AVal >= 0) then
    begin
      FVoltWarn.HasMeter := True;
      FVoltWarn.Active := OVal = 1;
      FVoltWarn.DC := DVal;
      FVoltWarn.AC := AVal;
    end;
  end;
  if (RemStr <> 'NAN') and (ScpiOn(RemStr) <> FRemote) then
    FRemote := ScpiOn(RemStr);
  NeedReadCfg := (FuncStr <> FLastDmmFuncStr) or (IsTemp and ((Trim(UnitStr) = 'F') <> FFahrenheit));
  FLock.Release;

  if NeedReadCfg then ReadDmmCfg(True)
  else NotifyUI;
end;

procedure TDeviceController.PushDmmReading(const F: TStringArray);
var
  FuncId, StatusVal, RangeIdx, SeqNum: Integer;
  Raw, Sec, Shown, Cels: Double;
  HasRaw, HasSec, Over, Blank, IsRel, IsHold, V022, UseAppTc: Boolean;
  IdFunc: TDmmFunc;
  HasIdFunc: Boolean;
  R: TDmmReading;
begin
  FuncId := StrToIntDef(Trim(F[0]), -1);
  HasRaw := TryStrToFloat(Trim(F[1]), Raw, InvariantFS) and not IsNan(Raw) and not IsInfinite(Raw);
  StatusVal := StrToIntDef(Trim(F[2]), 0);
  HasSec := TryStrToFloat(Trim(F[3]), Sec, InvariantFS) and not IsNan(Sec) and not IsInfinite(Sec) and (Sec <> 0.0);
  RangeIdx := StrToIntDef(Trim(F[5]), 0);
  IsHold := Trim(F[7]) = '1';
  IsRel := Trim(F[8]) = '1';
  SeqNum := StrToIntDef(Trim(F[9]), 0);

  Over := (StatusVal = 6) or (HasRaw and (Raw >= 9e8));
  Blank := (not Over) and ((StatusVal = 14) or (not HasRaw));
  HasIdFunc := DmmFuncById(FuncId, IdFunc);

  FLock.Acquire;
  try
    V022 := FwHas(FIdn.Fw, 'v022');
    UseAppTc := FHasTc and HasIdFunc and (IdFunc = dfMVDC) and (not V022);
    FillChar(R, SizeOf(R), 0);
    R.Valid := True;
    R.Seq := SeqNum;
    if UseAppTc then
    begin
      if (not Over) and (not Blank) and (not IsRel) and TcCelsius(FTc, Raw, FTcCj, Cels) then
      begin
        if FFahrenheit then R.V := Cels * 1.8 + 32.0 else R.V := Cels;
        R.HasV := True;
        R.Over := False;
        R.Blank := False;
      end
      else
      begin
        R.HasV := False;
        R.Over := Over or ((not Blank) and (not IsRel));
        R.Blank := Blank or IsRel;
      end;
      R.HasSec := (not Over) and (not Blank);
      R.Sec := Raw;
      R.Func := dfTEMP;
      R.HasTc := True;
      R.Tc := FTc;
    end
    else
    begin
      if Over or Blank then
      begin
        R.HasV := False;
        R.V := 0.0;
      end
      else
      begin
        if FFahrenheit and (FuncId = 12) then
        begin
          if IsRel then Shown := Raw * 1.8 else Shown := Raw * 1.8 + 32.0;
        end
        else
          Shown := Raw;
        R.HasV := True;
        R.V := Shown;
      end;
      R.Over := Over;
      R.Blank := Blank;
      R.HasSec := HasSec;
      R.Sec := Sec;
      if HasIdFunc then R.Func := IdFunc else R.Func := dfVDC;
      if V022 and FHasTc and (R.Func = dfTEMP) then
      begin
        R.HasTc := True;
        R.Tc := FTc;
      end;
    end;
    FReading := R;
  finally
    FLock.Release;
  end;

  if HasIdFunc then
  begin
    LogDmmReading(IdFunc, R.HasV, R.V, RangeIdx, (not IsHold) and (not IsRel));
    ProcessDmmTestReading(IdFunc, R.HasV, R.V, RangeIdx);
  end;
  NotifyUI;
end;

procedure TDeviceController.LogDmmReading(IdFunc: TDmmFunc; HasV: Boolean; V: Double; RangeIdx1Based: Integer; Joins: Boolean);
var
  V022: Boolean;
  EffFunc: TDmmFunc;
  EffHasTc: Boolean;
  EffTc: TTcType;
  TrigKeyStr: string;
  Fits, CondMet: Boolean;
  RMax: Double;
  HasRMax: Boolean;
  Sc: TDmmScale;
  TimeSec: Double;

  function Meets(const C: TLogCond): Boolean;
  begin
    if (not C.Enabled) or (not HasV) then Exit(False);
    if C.Above then Result := V > C.V else Result := V < C.V;
  end;

begin
  FLock.Acquire;
  try
    V022 := FwHas(FIdn.Fw, 'v022');
    if FHasTc and (((V022) and (IdFunc = dfTEMP)) or ((not V022) and (IdFunc = dfMVDC))) then
    begin
      EffFunc := dfTEMP; EffHasTc := True; EffTc := FTc;
    end
    else
    begin
      EffFunc := IdFunc; EffHasTc := False; EffTc := tcK;
    end;

    TrigKeyStr := DMM_FUNC_IDS[EffFunc];
    if EffHasTc then TrigKeyStr := TrigKeyStr + ' ' + TC_IDS[EffTc];
    TrigKeyStr := TrigKeyStr + ' ' + DmmBase(EffFunc, FFahrenheit);

    Fits := ((not FLogTrig.StartCond.Enabled) and (not FLogTrig.StopCond.Enabled)) or (FLogTrig.Key = TrigKeyStr);
    if not Fits then
    begin
      FillChar(FLogTrig, SizeOf(FLogTrig), 0);
      FArmed := False;
    end;

    if FArmed and HasV and FLogTrig.StartCond.Enabled then
    begin
      if not Meets(FLogTrig.StartCond) then
        FLogOutside := True
      else if FLogOutside then
      begin
        if (FDmmStats.Run.N < REC_MAX) and (not FSavedOffer.Available) then
        begin
          FLogging := True;
          FArmed := False;
          if FDmmStats.Run.N = 0 then FillChar(FRecorded, SizeOf(FRecorded), 0);
        end;
      end;
    end;

    if not FLogging then Exit;

    // Check log matches recorded function/unit
    if FRecorded.Valid then
    begin
      if (FRecorded.Func <> EffFunc) or
         ((EffFunc = dfTEMP) and ((FRecorded.Fahrenheit <> FFahrenheit) or (FRecorded.HasTc <> EffHasTc) or (EffHasTc and (FRecorded.Tc <> EffTc)))) then
      begin
        if FDmmRec.Gap(NowUnixMs / 1000.0) then ;
        FLogging := False;
        Exit;
      end;
    end;

    HasRMax := False; RMax := 1.0;
    if (RangeIdx1Based > 0) and (RangeIdx1Based - 1 < Length(FRanges)) then
    begin
      RMax := FRanges[RangeIdx1Based - 1]; HasRMax := True;
    end
    else if (FDmm.RangeIdx >= 0) and (FDmm.RangeIdx < Length(FRanges)) then
    begin
      RMax := FRanges[FDmm.RangeIdx]; HasRMax := True;
    end;

    FRecorded.Valid := True;
    FRecorded.Func := EffFunc;
    FRecorded.Fahrenheit := FFahrenheit;
    FRecorded.HasRangeMax := HasRMax;
    FRecorded.RangeMax := RMax;
    FRecorded.HasTc := EffHasTc;
    FRecorded.Tc := EffTc;

    TimeSec := NowUnixMs / 1000.0;
    if not HasV then
    begin
      FDmmRec.Gap(TimeSec);
      Exit;
    end;

    FDmmRec.Push(TimeSec, V, Joins);
    Sc := DmmScale(EffFunc, RMax, HasRMax, FFahrenheit);
    FDmmStats.Add(V, Sc.Lsd);

    if FDmmStats.Run.N >= REC_MAX then
    begin
      FDmmRec.Gap(TimeSec);
      FLogging := False;
    end
    else if FLogTrig.StopCond.Enabled and Meets(FLogTrig.StopCond) then
    begin
      FDmmRec.Gap(TimeSec);
      FLogging := False;
      if FLogTrig.RepeatMode and FLogTrig.StartCond.Enabled then
      begin
        FLogOutside := False;
        FArmed := True;
      end;
    end;
  finally
    FLock.Release;
  end;
end;

procedure TDeviceController.ProcessDmmTestReading(IdFunc: TDmmFunc; HasV: Boolean; V: Double; RangeIdx1Based: Integer);
var
  V022: Boolean;
  ShownFunc, IdEffFunc: TDmmFunc;
  Tf: TTestFunc;
  RMax, Lsd: Double;
  HasRMax: Boolean;
  Parsed: TTestEntryParsed;
  NextT: TTestTrack;
  Stable, Capture: Boolean;
  Row: TTestRow;
  Sc: TDmmScale;
begin
  FLock.Acquire;
  try
    if not ((FMode = mdDmm) and (FWorkspaces[mdDmm] = wsTest) and (FLinkState = lsConnected)) then Exit;
    V022 := FwHas(FIdn.Fw, 'v022');
    if FHasTc and (not V022) and (FDmm.Func = dfMVDC) then ShownFunc := dfTEMP
    else if FHasTc and V022 and (FDmm.Func = dfTEMP) then ShownFunc := dfTEMP
    else ShownFunc := FDmm.Func;

    if FHasTc and (not V022) and (IdFunc = dfMVDC) then IdEffFunc := dfTEMP
    else if FHasTc and V022 and (IdFunc = dfTEMP) then IdEffFunc := dfTEMP
    else IdEffFunc := IdFunc;

    if (not IsTestFunc(ShownFunc, Tf)) or (IdEffFunc <> ShownFunc) then
    begin
      FTestTrack := NoTestTrack;
      FTestState.Phase := tpNone;
      Exit;
    end;

    HasRMax := False; RMax := 1.0;
    if (RangeIdx1Based > 0) and (RangeIdx1Based - 1 < Length(FRanges)) then
    begin
      RMax := FRanges[RangeIdx1Based - 1]; HasRMax := True;
    end
    else if (FDmm.RangeIdx >= 0) and (FDmm.RangeIdx < Length(FRanges)) then
    begin
      RMax := FRanges[FDmm.RangeIdx]; HasRMax := True;
    end;
    Sc := DmmScale(TestFuncToDmm(Tf), RMax, HasRMax, False);
    Lsd := Sc.Lsd;

    Parsed := ParseTestEntry(FTestState.Refs[Tf], TEST_UNIT[Tf], TestRefMax(Tf, FRanges));
    TrackPart(FTestTrack, Tf, HasV, V, Lsd, Parsed.HasBand, NextT, Stable, Capture);
    FTestTrack := NextT;
    if (not HasV) or NoPart(Tf, HasV, V) then FTestState.Phase := tpNone
    else if Stable then FTestState.Phase := tpStable
    else FTestState.Phase := tpSettling;

    if Capture and HasV and Parsed.HasBand then
    begin
      Row.TimeUnixMs := NowUnixMs;
      Row.Func := Tf;
      Row.V := V;
      Row.RefVal := Parsed.Ref;
      Row.TolStr := TolText(FTestState.Refs[Tf], Tf);
      Row.Verdict := JudgePart(V, Parsed.Ref, Parsed.Band);
      Row.Dev := V - Parsed.Ref;
      AddTestRow(FTestState, Row);
      if FTestState.Sound then
      begin
        if Row.Verdict = tvPASS then Windows.Beep(1400, 60)
        else Windows.Beep(450, 140);
      end;
    end;
  finally
    FLock.Release;
  end;
end;

procedure TDeviceController.RunDmmLoop(LoopId: Integer);
var
  PollN: Integer;
  WinT, CfgDue, Elapsed: QWord;
  PrevFunc: string;
  V022, WatchType, TypeMoved, NeedCfg, Disc: Boolean;
  Cmds, OutTexts, F: TStringArray;
  SeqNum, RIdx: Integer;
  TcTmp: TTcType;
begin
  PollN := 0;
  WinT := GetTickCount64;
  CfgDue := 0;
  PrevFunc := '';
  while Alive(LoopId) do
  begin
    try
      if (CfgDue = 0) and not ReadDmmCfg(True) then
      begin
        Sleep(100);
        Continue;
      end;
      if CfgDue = 0 then CfgDue := GetTickCount64 + 1500;

      FLock.Acquire;
      V022 := FwHas(FIdn.Fw, 'v022');
      WatchType := V022 and FHasTc and (FDmm.Func = dfTEMP);
      FLock.Release;

      if WatchType then
        Cmds := ToMeterCmds(['SYST:DMM:RES?', 'SYST:DMM:TEMP:TYPE?'], V022)
      else
        Cmds := ToMeterCmds(['SYST:DMM:RES?'], V022);

      if not FLink.Texts(Cmds, OutTexts, 3000) then
      begin
        if FLink.Closed then Break;
        CfgDue := 0;
        Sleep(100);
        Continue;
      end;

      F := OutTexts[0].Split([',']);
      if Length(F) >= 10 then
      begin
        TypeMoved := False;
        if WatchType and (Length(OutTexts) >= 2) and TcOf(OutTexts[1], TcTmp) then
        begin
          FLock.Acquire;
          TypeMoved := TcTmp <> FDmm.TcType;
          FLock.Release;
        end;
        SeqNum := StrToIntDef(Trim(F[9]), -1);
        if TypeMoved then
        begin
          FLastDmmSeq := SeqNum;
          ReadDmmCfg(True);
        end
        else if SeqNum <> FLastDmmSeq then
        begin
          FLastDmmSeq := SeqNum;
          Inc(PollN);
          if (PrevFunc <> '') and (PrevFunc <> F[0]) then ReadDmmCfg(True);
          PrevFunc := F[0];
          FLock.Acquire;
          Disc := FDiscardNextDmm;
          FDiscardNextDmm := False;
          FLock.Release;
          if not Disc then PushDmmReading(F);
        end;

        // Remote update range/auto/hold/rel if no recent local edit
        FLock.Acquire;
        if GetTickCount64 - FDmmLocalAt >= 1200 then
        begin
          if Trim(F[6]) <> '-1' then FDmm.Auto := Trim(F[6]) = '1';
          RIdx := StrToIntDef(Trim(F[5]), 0);
          if RIdx > 0 then FDmm.RangeIdx := RIdx - 1;
          FDmm.Hold := Trim(F[7]) = '1';
          FDmm.Rel := Trim(F[8]) = '1';
          FDmmSent := FDmm;
          FHasDmmSent := True;
        end;
        FLock.Release;
      end;

      if GetTickCount64 > CfgDue then
      begin
        CfgDue := GetTickCount64 + 1500;
        ReadDmmDeviceSide;
      end;
    except
      if FLink.Closed then Break;
      CfgDue := 0;
    end;

    Elapsed := GetTickCount64 - WinT;
    if Elapsed > 2000 then
    begin
      FLock.Acquire;
      FStatsText := Format('%s · %.1f readings/s · errors %d', [LinkLabel(FLink.Kind), (PollN * 1000.0) / Elapsed, FErrorsCount], InvariantFS);
      FLock.Release;
      PollN := 0;
      WinT := GetTickCount64;
      NotifyUI;
    end;
    Sleep(100);
  end;
end;

procedure TDeviceController.FlushDmm;
var
  A, B: TDmmCfg;
  V022, IsConf, IsSlow: Boolean;
  Cmds, Mcmds: TStringArray;
  Err: string;
  I: Integer;
begin
  FLock.Acquire;
  V022 := FwHas(FIdn.Fw, 'v022');
  if not FHasDmmSent then FDmmSent := FDmm;
  A := FDmmSent;
  B := FDmm;
  FDmmSent := B;
  FHasDmmSent := True;
  FLock.Release;

  Cmds := DmmDiff(A, B, V022);
  if Length(Cmds) = 0 then Exit;

  IsConf := False; IsSlow := False;
  for I := 0 to High(Cmds) do
  begin
    if Cmds[I].StartsWith('CONF:') or Cmds[I].StartsWith('SYST:DMM:TEMP:TYPE ') then IsConf := True;
    if Cmds[I].StartsWith('AUTO ') or Cmds[I].StartsWith('RANGe ') then IsSlow := True;
  end;

  FLock.Acquire;
  FConfBusyDmm := IsConf;
  FLock.Release;
  try
    Mcmds := ToMeterCmds(Cmds, V022);
    if IsConf or IsSlow then Err := Ctl(Mcmds, 12000) else Err := Ctl(Mcmds, 0);
  finally
    FLock.Acquire;
    FConfBusyDmm := False;
    FLock.Release;
  end;
  if not IsConf then Exit;

  FLock.Acquire;
  if Err = '' then
  begin
    FDiscardNextDmm := True;
    FReading.Valid := False;
    FJunctionNeeded := False;
  end
  else
    FJunctionNeeded := (B.Func = dfTEMP) and (not B.HasCj) and Err.StartsWith('-221');
  FLock.Release;
  ReadDmmCfg(True);
end;

// ---- Generator Implementation ----

function TDeviceController.ReadGen(Force: Boolean): Boolean;
var
  HasLev: Boolean;
  Cmds, OutTexts: TStringArray;
  ShapeU: string;
  Sh: TShape;
  Gp: TGenProf;
  ProfU: string;
  G: TGenCfg;
begin
  Result := False;
  FLock.Acquire;
  HasLev := ModelHasLevels(FModel);
  G := FGen;
  FLock.Release;

  if HasLev then
    Cmds := ['SOUR:FUNC?', 'SOUR:FREQ?', 'SOUR:PULS:DCYC?', 'OUTP?', 'OUTP:STAR?',
             'SOUR:LEV:PROF?', 'SOUR:LEV:LOW?', 'SOUR:LEV:HIGH?', 'SOUR:SQU:DRIV?']
  else
    Cmds := ['SOUR:FUNC?', 'SOUR:FREQ?', 'SOUR:PULS:DCYC?', 'OUTP?', 'OUTP:STAR?', 'SOUR:VOLT?'];

  if not FLink.Texts(Cmds, OutTexts, 3000) then Exit(False);
  if Length(OutTexts) < 6 then Exit(False);

  ShapeU := UpperCase(Trim(OutTexts[0]));
  for Sh := Low(TShape) to High(TShape) do
    if ShapeU.StartsWith(SHAPE_IDS[Sh]) then begin G.Shape := Sh; Break; end;
  G.Freq := ScpiFinite(OutTexts[1], G.Freq);
  G.Duty := ScpiFinite(OutTexts[2], G.Duty);
  G.OutOn := ScpiOn(OutTexts[3]);
  G.Startup := UpperCase(Trim(OutTexts[4])).StartsWith('REST');

  if HasLev and (Length(OutTexts) >= 9) then
  begin
    ProfU := UpperCase(Trim(OutTexts[5]));
    for Gp := Low(TGenProf) to High(TGenProf) do
    begin
      if ((Gp = gpDED) and ProfU.StartsWith('DED')) or
         ((Gp = gpLOW) and ProfU.StartsWith('LOW')) or
         ((Gp = gpHIGH) and ProfU.StartsWith('HIGH')) or
         ((Gp = gpCUST) and ProfU.StartsWith('CUS')) then
      begin G.Prof := Gp; Break; end;
    end;
    G.Low := Round(ScpiFinite(OutTexts[6], G.Low));
    G.High := Round(ScpiFinite(OutTexts[7], G.High));
    if UpperCase(Trim(OutTexts[8])).StartsWith('PWM') then G.Drive := gdPWM else G.Drive := gdFACT;
  end
  else
    G.Amp := ScpiFinite(OutTexts[5], G.Amp);

  FLock.Acquire;
  if Force or (GetTickCount64 - FGenLocalAt >= 1200) then
  begin
    FGen := G;
    FGenSent := G;
    FHasGenSent := True;
  end;
  FLock.Release;
  NotifyUI;
  Result := True;
end;

procedure TDeviceController.FlushGen;
var
  A, B: TGenCfg;
  Mdl: TModel;
  Cmds: TStringArray;
begin
  FLock.Acquire;
  if not FHasGenSent then FGenSent := FGen;
  A := FGenSent; B := FGen;
  FGenSent := B; FHasGenSent := True;
  Mdl := FModel;
  FLock.Release;
  Cmds := GenDiff(A, B, Mdl);
  if Length(Cmds) > 0 then
  begin
    Ctl(Cmds);
    ReadGen(True);
  end;
end;

// ---- Scope Implementation ----

function TDeviceController.ReadScope(Force, ReadSettings, Lease: Boolean): Boolean;
var
  V022, Qual, Grouped: Boolean;
  QueryList: array of string;
  OutTexts, StatFields, SettFields: TStringArray;
  N, I, Probe: Integer;
  SweStr, IntStr: string;
  NowT: QWord;
  Vd, Offs, TbVal, V: Double;
  NewStatus: TScopeStatus;
  NewScope: TScopeCfg;
  HasSettings: Boolean;
  CoupStr: string;
  M: TTrigType;
  W: TTrigWhen;

  function ParseSweep(const S: string): TSweepMode;
  begin
    if S.StartsWith('SING') then Result := swSING
    else if S.StartsWith('NORM') then Result := swNORM
    else Result := swAUTO;
  end;

  procedure ApplyStatusFields(const St: TStringArray);
  var
    IntParts, ProgParts: TStringArray;
    ActInt: Integer;
    SeqD: Double;
  begin
    SweStr := UpperCase(Trim(St[1]));
    NewStatus := FScopeStatus;
    NewStatus.Stat := Trim(St[0]);
    NewStatus.Srate := ScpiFinite(St[2], NaN);
    if SweStr.StartsWith('NORM') then NewStatus.LastSweep := swNORM
    else if SweStr.StartsWith('AUTO') then NewStatus.LastSweep := swAUTO;
    NewStatus.Fcnt[0] := ScpiFinite(St[5], NaN);
    NewStatus.Fcnt[1] := ScpiFinite(St[6], NaN);
    NewStatus.Qual := Trim(St[7].Split([','])[0]);

    IntParts := St[3].Split([',']);
    if (Length(IntParts) >= 2) and TryStrToInt(Trim(IntParts[0]), ActInt) then
    begin
      NewStatus.Interleave.Valid := True;
      NewStatus.Interleave.Active := ActInt = 1;
      NewStatus.Interleave.Blockers := StrToIntDef(Trim(IntParts[1]), 0);
    end
    else
      NewStatus.Interleave.Valid := False;

    ProgParts := St[4].Split([',']);
    if Length(ProgParts) >= 2 then
    begin
      ActInt := StrToIntDef(Trim(ProgParts[0]), 0);
      SeqD := ScpiFinite(ProgParts[1], NaN);
      NewStatus.Capture.Active := ActInt = 1;
      if not (NewStatus.Capture.Active and FScopeStatus.Capture.Active and (SeqD = FScopeStatus.Capture.Seq)) then
        NewStatus.Capture.SinceMs := GetTickCount64;
      NewStatus.Capture.Seq := SeqD;
    end;
    FScopeStatus := NewStatus;
    if (Trim(St[8]) <> 'NAN') and (ScpiOn(St[8]) <> FRemote) then
    begin
      FRemote := ScpiOn(St[8]);
      if not FRemote then FDueSettingsAt := 0;
    end;
  end;

begin
  Result := False;
  FLock.Acquire;
  V022 := FwHas(FIdn.Fw, 'v022');
  Qual := FwHas(FIdn.Fw, 'qualTrig');
  Grouped := V022 and (FLink.Opens <> FGroupedOffOpens);
  FLock.Release;

  HasSettings := False;
  if Grouped then
  begin
    SetLength(QueryList, 4);
    N := 0;
    if Lease then begin QueryList[N] := 'WAV:SEQ?'; Inc(N); end;
    QueryList[N] := 'ACQ:STAT?'; Inc(N);
    if ReadSettings then begin QueryList[N] := 'ACQ:SETT?'; Inc(N); end;
    QueryList[N] := '*CLS'; Inc(N);
    SetLength(QueryList, N);
    if not FLink.Texts(QueryList, OutTexts, 3000) then Exit(False);
    if Lease then
    begin
      if Length(OutTexts) > 0 then OutTexts := Copy(OutTexts, 1, Length(OutTexts) - 1);
    end;
    if Length(OutTexts) < 1 then Exit(False);
    StatFields := OutTexts[0].Split(['|']);
    if ReadSettings and (Length(OutTexts) >= 2) then SettFields := OutTexts[1].Split(['|'])
    else SettFields := nil;

    if (Length(StatFields) < 9) or (ReadSettings and (Length(SettFields) < 26)) then
    begin
      if (OutTexts[0] <> 'NAN') and ((not ReadSettings) or (Length(OutTexts) < 2) or (OutTexts[1] <> 'NAN')) then
      begin
        FLock.Acquire;
        FGroupedOffOpens := FLink.Opens;
        FLock.Release;
      end;
      Exit(False);
    end;
    HasSettings := ReadSettings;
    Qual := True;
  end
  else
  begin
    SetLength(QueryList, 37);
    N := 0;
    if Lease then begin QueryList[N] := 'WAV:SEQ?'; Inc(N); end;
    QueryList[N] := 'TRIG:STAT?'; Inc(N); QueryList[N] := 'TRIG:SWE?'; Inc(N);
    QueryList[N] := 'ACQ:SRAT?'; Inc(N); QueryList[N] := 'ACQ:INT:STAT?'; Inc(N);
    QueryList[N] := 'ACQ:PROG?'; Inc(N); QueryList[N] := 'CHAN1:FCNT?'; Inc(N);
    QueryList[N] := 'CHAN2:FCNT?'; Inc(N); QueryList[N] := 'MEAS:FCNT:QUAL?'; Inc(N);
    QueryList[N] := 'SYST:REM?'; Inc(N);
    if ReadSettings then
    begin
      QueryList[N] := 'TIM:SCAL?'; Inc(N); QueryList[N] := 'TIM:OFFS?'; Inc(N);
      QueryList[N] := 'TRIG:EDGE:SOUR?'; Inc(N); QueryList[N] := 'TRIG:EDGE:SLOP?'; Inc(N);
      QueryList[N] := 'TRIG:EDGE:LEV?'; Inc(N); QueryList[N] := 'TRIG:EDGE:NREJ?'; Inc(N);
      QueryList[N] := 'TRIG:POS?'; Inc(N); QueryList[N] := 'ACQ:MDEP?'; Inc(N);
      QueryList[N] := 'ACQ:ROLL?'; Inc(N); QueryList[N] := 'ACQ:INT?'; Inc(N);
      QueryList[N] := 'CHAN1:DISP?'; Inc(N); QueryList[N] := 'CHAN1:COUP?'; Inc(N);
      QueryList[N] := 'CHAN1:PROB?'; Inc(N); QueryList[N] := 'CHAN1:SCAL?'; Inc(N);
      QueryList[N] := 'CHAN1:OFFS?'; Inc(N);
      QueryList[N] := 'CHAN2:DISP?'; Inc(N); QueryList[N] := 'CHAN2:COUP?'; Inc(N);
      QueryList[N] := 'CHAN2:PROB?'; Inc(N); QueryList[N] := 'CHAN2:SCAL?'; Inc(N);
      QueryList[N] := 'CHAN2:OFFS?'; Inc(N);
      if Qual then
      begin
        QueryList[N] := 'TRIG:MODE?'; Inc(N); QueryList[N] := 'TRIG:WHEN?'; Inc(N);
        QueryList[N] := 'TRIG:TIME:LOW?'; Inc(N); QueryList[N] := 'TRIG:TIME:UPP?'; Inc(N);
        QueryList[N] := 'TRIG:LEV:LOW?'; Inc(N); QueryList[N] := 'TRIG:LEV:HIGH?'; Inc(N);
      end;
    end;
    QueryList[N] := '*CLS'; Inc(N);
    SetLength(QueryList, N);
    if not FLink.Texts(QueryList, OutTexts, 3000) then Exit(False);
    if Lease and (Length(OutTexts) > 0) then OutTexts := Copy(OutTexts, 1, Length(OutTexts) - 1);
    if Length(OutTexts) < 9 then Exit(False);
    StatFields := Copy(OutTexts, 0, 9);
    if ReadSettings and (Length(OutTexts) >= 29) then
    begin
      SettFields := Copy(OutTexts, 9, Length(OutTexts) - 9);
      HasSettings := True;
    end;
  end;

  FLock.Acquire;
  try
    ApplyStatusFields(StatFields);
    if Force or (GetTickCount64 - FScopeLocalAt >= 1200) then
    begin
      NewScope := FScope;
      if HasSettings and (Length(SettFields) >= 20) then
      begin
        TbVal := ScpiFinite(SettFields[0], NaN);
        if not IsNan(TbVal) then NewScope.Tb := NearestIdxInList(TIMEBASES, TbVal);
        V := ScpiFinite(SettFields[1], NaN);
        if not IsNan(V) then NewScope.Hoff := V;
        if Trim(SettFields[2]).EndsWith('2') then NewScope.Trig.Src := 2 else NewScope.Trig.Src := 1;
        if UpperCase(Trim(SettFields[3])).StartsWith('NEG') then NewScope.Trig.Slope := tsNEG
        else NewScope.Trig.Slope := tsPOS;
        V := ScpiFinite(SettFields[4], NaN);
        if not IsNan(V) then NewScope.Trig.Level := V;
        if Trim(SettFields[5]) <> 'NAN' then NewScope.Trig.Nrej := ScpiOn(SettFields[5]);
        V := ScpiFinite(SettFields[6], NaN);
        if not IsNan(V) then NewScope.Trig.Pos := V;
        V := ScpiFinite(SettFields[7], NaN);
        if not IsNan(V) then NewScope.MDepth := Round(V);
        NewScope.Roll := ScpiOn(SettFields[8]);
        IntStr := UpperCase(Trim(SettFields[9]));
        if IntStr = 'AUTO' then NewScope.Interleave := imAUTO
        else if ScpiOn(IntStr) then NewScope.Interleave := imON
        else NewScope.Interleave := imOFF;

        for I := 0 to 1 do
        begin
          N := 10 + I * 5;
          NewScope.Ch[I].On := ScpiOn(SettFields[N]);
          CoupStr := UpperCase(Trim(SettFields[N + 1]));
          if CoupStr = 'AC' then NewScope.Ch[I].Coup := cpAC else NewScope.Ch[I].Coup := cpDC;
          Probe := Round(ScpiFinite(SettFields[N + 2], NewScope.Ch[I].Probe));
          if Probe > 0 then NewScope.Ch[I].Probe := Probe;
          Vd := ScpiFinite(SettFields[N + 3], NaN);
          if not IsNan(Vd) and (NewScope.Ch[I].Probe > 0) then
            NewScope.Ch[I].VdivMv := NearestIntInList(VDIV_MV, (Vd / NewScope.Ch[I].Probe) * 1000.0);
          Offs := ScpiFinite(SettFields[N + 4], NaN);
          if not IsNan(Offs) and (not IsNan(Vd)) and (Vd > 0) then
            NewScope.Ch[I].OffsetDiv := StrToFloatDef(FloatToStrF(Offs / Vd, ffFixed, 8, 2, InvariantFS), 0.0, InvariantFS);
        end;

        if Qual and (Length(SettFields) >= 26) then
        begin
          for M := Low(TTrigType) to High(TTrigType) do
            if TRIG_TYPE_IDS[M] = UpperCase(Trim(SettFields[20])) then begin NewScope.Trig.TrigType := M; Break; end;
          for W := Low(TTrigWhen) to High(TTrigWhen) do
            if TRIG_WHEN_IDS[W] = UpperCase(Trim(SettFields[21])) then begin NewScope.Trig.WhenCond := W; Break; end;
          NewScope.Trig.TLow := ScpiFinite(SettFields[22], NewScope.Trig.TLow);
          NewScope.Trig.TUpp := ScpiFinite(SettFields[23], NewScope.Trig.TUpp);
          NewScope.Trig.LvLow := ScpiFinite(SettFields[24], NewScope.Trig.LvLow);
          NewScope.Trig.LvHigh := ScpiFinite(SettFields[25], NewScope.Trig.LvHigh);
        end;
      end;
      if SweStr <> 'NAN' then NewScope.Sweep := ParseSweep(SweStr);
      FScope := NewScope;
      FScopeSent := NewScope;
      FHasScopeSent := True;
    end;
  finally
    FLock.Release;
  end;
  NotifyUI;
  Result := True;
end;

procedure TDeviceController.ReadWaiting;
var
  OutTexts, ProgParts: TStringArray;
  SweStr: string;
  Sw: TSweepMode;
  ActInt: Integer;
  SeqD: Double;
begin
  if not FLink.Texts(['TRIG:STAT?', 'TRIG:SWE?', 'ACQ:PROG?', '*CLS'], OutTexts, 2000) then Exit;
  if Length(OutTexts) < 3 then Exit;
  SweStr := UpperCase(Trim(OutTexts[1]));
  if SweStr.StartsWith('SING') then Sw := swSING
  else if SweStr.StartsWith('NORM') then Sw := swNORM
  else Sw := swAUTO;

  FLock.Acquire;
  if (SweStr <> 'NAN') and (GetTickCount64 - FScopeLocalAt >= 1200) then
  begin
    FScope.Sweep := Sw;
    FScopeSent := FScope;
    FHasScopeSent := True;
  end;
  FScopeStatus.Stat := Trim(OutTexts[0]);
  if Sw <> swSING then FScopeStatus.LastSweep := Sw;
  ProgParts := OutTexts[2].Split([',']);
  if Length(ProgParts) >= 2 then
  begin
    ActInt := StrToIntDef(Trim(ProgParts[0]), 0);
    SeqD := ScpiFinite(ProgParts[1], NaN);
    FScopeStatus.Capture.Active := ActInt = 1;
    if not (FScopeStatus.Capture.Active and (SeqD = FScopeStatus.Capture.Seq)) then
      FScopeStatus.Capture.SinceMs := GetTickCount64;
    FScopeStatus.Capture.Seq := SeqD;
  end;
  FLock.Release;
  NotifyUI;
end;

function TDeviceController.FetchChannel(Ch: Integer; Pts, TimeoutMs: Integer; Full, Peak: Boolean;
  out Fr: TFrame; InsideTx: Boolean; out ErrMsg: string): Boolean;
var
  Replies: TReplyArray;
  RecPre, P: TPre;
  W: TScreenWin;
  ScopeCopy: TScopeCfg;
  Desktop: Boolean;
  Stride, N, SeqVal: Integer;
  Pk: Boolean;
  Cmds: array of string;
  K: Integer;
begin
  Result := False;
  FillChar(Fr, SizeOf(Fr), 0);
  if not InsideTx then FLink.TxBegin;
  try
    if not WavRun(['WAV:SOUR CHAN' + IntToStr(Ch + 1), 'WAV:POIN 0', 'WAV:PRE?'], TimeoutMs, nil, Replies, ErrMsg, True) then Exit;
    if (Length(Replies) = 0) or (not ParsePre(Replies[0].Text, RecPre, ErrMsg)) then Exit;

    FLock.Acquire;
    FLastRecValid := True;
    FLastRecSamples := RecPre.Points;
    FLastRecInterval := RecPre.Xinc;
    FLastRecOrigin0 := RecPre.Xorig;
    ScopeCopy := FScope;
    Desktop := FwHas(FIdn.Fw, 'desktop');
    FLock.Release;

    if Full then
    begin
      W.First := 0; W.EndIdx := RecPre.Points; W.StartPos := 0; W.Len := RecPre.Points;
    end
    else
      W := CalcScreenWindow(RecPre.Points, RecPre.Xinc, RecPre.Xorig, ScopeCopy);

    if (Pts > 0) and ((W.EndIdx - W.First) > Pts) then
      Stride := ((W.EndIdx - W.First) + Pts - 1) div Pts
    else
      Stride := 1;
    Pk := Peak and Desktop and (Stride > 1);

    SetLength(Cmds, 6);
    Cmds[0] := 'WAV:STAR ' + IntToStr(W.First + 1);
    Cmds[1] := 'WAV:STOP ' + IntToStr(W.EndIdx);
    Cmds[2] := 'WAV:POIN ' + IntToStr(Pts);
    K := 3;
    if Desktop then
    begin
      if Pk then Cmds[K] := 'WAV:POIN:MODE PEAK' else Cmds[K] := 'WAV:POIN:MODE STR';
      Inc(K);
    end;
    Cmds[K] := 'WAV:DATA?'; Inc(K);
    Cmds[K] := 'WAV:SEQ?'; Inc(K);
    SetLength(Cmds, K);

    if not WavRun(Cmds, TimeoutMs, nil, Replies, ErrMsg, True) then Exit;
    if (Length(Replies) < 2) or (not Replies[0].IsBin) then
    begin
      if Length(Replies) > 0 then ErrMsg := 'WAV:DATA? gave "' + Replies[0].Text + '"'
      else ErrMsg := 'WAV:DATA? empty';
      Exit;
    end;

    P := RecPre;
    if Pk then P.FmtType := 1 else P.FmtType := 0;
    P.Xinc := RecPre.Xinc * Stride;
    P.Xorig := RecPre.Xorig + RecPre.Xinc * W.First;
    SeqVal := StrToIntDef(Trim(Replies[1].Text), 0);

    Fr := ToFrame(Ch, SeqVal, P, Replies[0].Bin);
    Fr.Win.Valid := True;
    Fr.Win.First := W.First;
    Fr.Win.EndIdx := W.EndIdx;
    Fr.Win.StartPos := W.StartPos;
    Fr.Win.Len := W.Len;
    Fr.Win.Interval := RecPre.Xinc;
    Result := True;
  finally
    if not InsideTx then FLink.TxEnd;
  end;
end;

procedure TDeviceController.MeasureLive(const Got: TFrameArray; const ReadUnderKey: string);
var
  KeyNow, SrcNow, Err: string;
  Stopped, Held, Changed, SkipStats, Desktop: Boolean;
  I, K, OrdN: Integer;
  Order: TFrameArray;
  Cmds: array of string;
  Replies: TReplyArray;
  HostM, DevM, FinalM: TMeas;
  ChOn: array[0..1] of Boolean;
begin
  if Length(Got) = 0 then Exit;
  FLock.Acquire;
  ChOn[0] := FScope.Ch[0].On;
  ChOn[1] := FScope.Ch[1].On;
  KeyNow := Format('%d_%d_%d_%d_%d_%d_%d_%d', [
    Ord(FScope.Ch[0].On), FScope.Ch[0].VdivMv, FScope.Ch[0].Probe,
    Ord(FScope.Ch[1].On), FScope.Ch[1].VdivMv, FScope.Ch[1].Probe,
    FScope.Tb, Ord(FXyOn)
  ]);
  Stopped := FScopeStatus.Stat = 'STOP';
  Held := Stopped;
  for I := 0 to High(Got) do
    if Got[I].Seq <> FStatsSeq[Got[I].Ch] then Held := False;
  if (KeyNow = FStatsKey) and Held then
  begin
    FLock.Release;
    Exit;
  end;
  Changed := KeyNow <> FStatsKey;
  SkipStats := Changed and not (Stopped and (ReadUnderKey = KeyNow));
  if Changed then
  begin
    FStatsKey := KeyNow;
    ResetMeasStats(FMeasStats);
    FStatsSeq[0] := -1; FStatsSeq[1] := -1;
  end;
  Desktop := FwHas(FIdn.Fw, 'desktop');
  SrcNow := FWavSent.Values['WAV:SOUR'];
  FLock.Release;

  SetLength(Order, Length(Got));
  OrdN := 0;
  for I := 0 to High(Got) do
    if ('CHAN' + IntToStr(Got[I].Ch + 1)) = SrcNow then
    begin
      Order[OrdN] := Got[I]; Inc(OrdN);
    end;
  for I := 0 to High(Got) do
    if ('CHAN' + IntToStr(Got[I].Ch + 1)) <> SrcNow then
    begin
      Order[OrdN] := Got[I]; Inc(OrdN);
    end;

  Replies := nil;
  if Desktop and (OrdN > 0) then
  begin
    SetLength(Cmds, OrdN * 2);
    for K := 0 to OrdN - 1 do
    begin
      Cmds[2 * K] := 'WAV:SOUR CHAN' + IntToStr(Order[K].Ch + 1);
      Cmds[2 * K + 1] := 'WAV:MEAS? SCR';
    end;
    WavRun(Cmds, 3000, nil, Replies, Err, False);
  end;

  FLock.Acquire;
  try
    for I := 0 to 1 do
      if not ChOn[I] then FMeas[I].Valid := False;
    for K := 0 to OrdN - 1 do
    begin
      HostM := MeasureFrame(Order[K]);
      if (K < Length(Replies)) and ParseMeas(Replies[K].Text, DevM) then
      begin
        FinalM := DevM;
        FinalM.Vals[mkRise] := HostM.Vals[mkRise];
        FinalM.Vals[mkPwid] := HostM.Vals[mkPwid];
        FinalM.Vals[mkNwid] := HostM.Vals[mkNwid];
        FinalM.Pt := HostM.Pt;
      end
      else
        FinalM := HostM;
      FMeas[Order[K].Ch] := FinalM;
      if not SkipStats then
      begin
        FStatsSeq[Order[K].Ch] := Order[K].Seq;
        AddMeasStats(FMeasStats, Order[K].Ch, FinalM);
      end;
    end;
  finally
    FLock.Release;
  end;
end;

procedure TDeviceController.ReadSpectrum(var FftCh: Integer; var FftDue: QWord; const Got: TFrameArray);
var
  WantFft, XyOn, IsStopped, IsClipped: Boolean;
  WantSrc, MaxSamples, First, EndIdx, Points, I, LiveIdx: Integer;
  Live, FftFr: TFrame;
  Replies: TReplyArray;
  Err: string;
  P: TPre;
begin
  FLock.Acquire;
  WantFft := FFftOn;
  XyOn := FXyOn;
  WantSrc := FFftSrc;
  IsStopped := FScopeStatus.Stat = 'STOP';
  if FLink.Kind = lkUsb then MaxSamples := FFT_MAX else MaxSamples := WIRELESS_FFT_MAX;
  if (not WantFft) or XyOn then
  begin
    FFftFrame.Valid := False;
    FLock.Release;
    Exit;
  end;
  FLock.Release;

  if Length(Got) = 0 then Exit;
  LiveIdx := 0;
  for I := 0 to High(Got) do
    if Got[I].Ch = WantSrc then begin LiveIdx := I; Break; end;
  Live := Got[LiveIdx];
  if (not Live.Win.Valid) or (not Live.Scale.Valid) then Exit;

  First := Live.Win.First + (Max(0, Live.Win.EndIdx - Live.Win.First - MaxSamples) shr 1);
  EndIdx := Min(Live.Win.EndIdx, First + MaxSamples);
  Points := EndIdx - First;
  if Points <= 0 then Exit;

  if (Live.Ch = FftCh) and (GetTickCount64 < FftDue) then Exit;
  if IsStopped and FFftFrame.Valid and (FFftFrame.Ch = Live.Ch) and (FFftFrame.Seq = Live.Seq) and
     (FFftFrame.Win.First = First) and (FFftFrame.Win.EndIdx = EndIdx) then
    Exit;

  FftCh := Live.Ch;
  FftDue := GetTickCount64 + FFT_MS;

  if not WavRun([
    'WAV:SOUR CHAN' + IntToStr(Live.Ch + 1),
    'WAV:STAR ' + IntToStr(First + 1),
    'WAV:STOP ' + IntToStr(EndIdx),
    'WAV:POIN 0',
    'WAV:DATA?',
    'WAV:SEQ?'
  ], 1500, nil, Replies, Err, False) then Exit;

  if (Length(Replies) < 2) or (not Replies[0].IsBin) or (Length(Replies[0].Bin) <> Points) then Exit;
  if StrToIntDef(Trim(Replies[1].Text), -1) <> Live.Seq then Exit;

  P.FmtType := 0;
  P.Points := Points;
  P.Xinc := Live.Win.Interval;
  P.Xorig := Live.Xorig + (First - Live.Win.First) * Live.Win.Interval;
  P.Yinc := Live.Scale.Yinc;
  P.Zero := Live.Scale.Zero;
  P.Yref := Live.Scale.Yref;

  FftFr := ToFrame(Live.Ch, Live.Seq, P, Replies[0].Bin);
  FftFr.Win := Live.Win;
  FftFr.Win.First := First;
  FftFr.Win.EndIdx := EndIdx;
  FftFr.Screen := Live.Win.EndIdx - Live.Win.First;
  IsClipped := False;
  for I := 0 to High(Replies[0].Bin) do
    if (Replies[0].Bin[I] = 0) or (Replies[0].Bin[I] = 255) then
    begin
      IsClipped := True;
      Break;
    end;
  FftFr.Clipped := IsClipped;

  FLock.Acquire;
  FFftFrame := FftFr;
  FLock.Release;
end;

procedure TDeviceController.RunScopeLoop(LoopId: Integer);
var
  Ready, InDec, GeoValid, IsPreview, Complete: Boolean;
  LastSeq, Seen, Missed, WinN, ViewN, FftCh: Integer;
  WinT, MeasDue, FftDue, NowT, Elapsed: QWord;
  GeoKey, GeoCurKey, HowStr, Err, ReadUnderKey: string;
  GeoSamples: Integer;
  GeoInterval, GeoOrigin0: Double;
  Chans: array of Integer;
  Got: TFrameArray;
  I, Pts, NViews, Stride: Integer;
  IsXy, Peak, Desktop, V022, IsUsb, IsStopped, NeedKeep, CanFram, UseView: Boolean;
  W: TScreenWin;
  ScopeCopy: TScopeCfg;
  Replies: TReplyArray;
  Cmds: array of string;
  XincExp, RecMs: Double;
  Fr: TFrame;
  FftDueFlag: Boolean;

  function CurrentGeoKey: string;
  begin
    Result := Format('%d_%d_%d_%d_%d_%d_%.1f_%.0f', [
      FScope.Tb, FScope.MDepth, Ord(FScope.Ch[0].On), Ord(FScope.Ch[1].On),
      Ord(FScope.Roll), Ord(FScope.Interleave), FScope.Trig.Pos, FScopeStatus.Srate
    ]);
  end;

  function CurrentStatsKey: string;
  begin
    Result := Format('%d_%d_%d_%d_%d_%d_%d_%d', [
      Ord(FScope.Ch[0].On), FScope.Ch[0].VdivMv, FScope.Ch[0].Probe,
      Ord(FScope.Ch[1].On), FScope.Ch[1].VdivMv, FScope.Ch[1].Probe,
      FScope.Tb, Ord(FXyOn)
    ]);
  end;

  procedure PublishFrames(const G: TFrameArray);
  var
    Seq: Integer;
  begin
    if Length(G) = 0 then Exit;
    FLock.Acquire;
    FFrames := G;
    Inc(FFrameVersion);
    FLock.Release;
    Seq := G[0].Seq;
    if Seq <> LastSeq then
    begin
      if (LastSeq >= 0) and (Seq > LastSeq) then Inc(Missed, Seq - LastSeq - 1);
      Inc(Seen);
    end;
    LastSeq := Seq;
    Inc(WinN);
    NotifyUI;
  end;

begin
  FLock.Acquire;
  FFrames := nil;
  FMeas[0].Valid := False; FMeas[1].Valid := False;
  ResetMeasStats(FMeasStats);
  FStatsSeq[0] := -1; FStatsSeq[1] := -1;
  FFftFrame.Valid := False;
  Inc(FFrameVersion);
  FDecoder.Known := False;
  FDueStatusAt := 0;
  FDueSettingsAt := 0;
  FLock.Release;
  ForgetWav;

  Ready := False; InDec := False; GeoValid := False;
  LastSeq := -1; Seen := 0; Missed := 0; WinN := 0; ViewN := 0;
  WinT := GetTickCount64; MeasDue := 0; FftCh := -1; FftDue := 0;

  try
    while Alive(LoopId) do
    begin
      FLock.Acquire;
      if FPausedCount > 0 then
      begin
        FLock.Release;
        Sleep(50);
        Continue;
      end;
      if FWorkspaces[mdScope] = wsDecoder then
      begin
        FLock.Release;
        if not InDec then
        begin
          InDec := True;
          GeoValid := False;
          FLock.Acquire;
          FFrames := nil;
          Inc(FFrameVersion);
          FDueStatusAt := 0;
          FLock.Release;
          EnterDecoder;
        end;
        NowT := GetTickCount64;
        if (NowT > FDueStatusAt) or (NowT > FDueSettingsAt) then
        begin
          if ReadScope(False, NowT > FDueSettingsAt, True) then
          begin
            FDueStatusAt := GetTickCount64 + STATUS_MS;
            if NowT > FDueSettingsAt then
            begin
              if FRemote then FDueSettingsAt := GetTickCount64 + LOCKED_SETTINGS_MS
              else FDueSettingsAt := GetTickCount64 + SETTINGS_MS;
            end;
          end;
          FLink.Run(['WAV:SNAP'], 1500, Replies, Err);
        end;
        if ReadDecoder then Inc(WinN);
        Sleep(100);
      end
      else
      begin
        FLock.Release;
        InDec := False;

        try
          if not Ready then
          begin
            if ReadScope(True, True, True) then
            begin
              FDueStatusAt := GetTickCount64 + STATUS_MS;
              if FRemote then FDueSettingsAt := GetTickCount64 + LOCKED_SETTINGS_MS
              else FDueSettingsAt := GetTickCount64 + SETTINGS_MS;
              Ready := True;
            end;
          end;

          FLock.Acquire;
          ScopeCopy := FScope;
          IsXy := FXyOn;
          Peak := not IsXy;
          Desktop := FwHas(FIdn.Fw, 'desktop');
          V022 := FwHas(FIdn.Fw, 'v022');
          IsUsb := FLink.Kind = lkUsb;
          IsStopped := FScopeStatus.Stat = 'STOP';
          ReadUnderKey := CurrentStatsKey;
          GeoCurKey := CurrentGeoKey;
          Chans := nil;
          for I := 0 to 1 do
            if ScopeCopy.Ch[I].On then
            begin
              SetLength(Chans, Length(Chans) + 1);
              Chans[High(Chans)] := I;
            end;
          FftDueFlag := FFftOn and ((GetTickCount64 >= FftDue) or (FFftSrc <> FftCh));
          FLock.Release;

          NowT := GetTickCount64;
          if IsUsb then
            NeedKeep := (NowT > MeasDue) or (NowT > FDueStatusAt) or (NowT > FDueSettingsAt) or FftDueFlag
          else
            NeedKeep := (NowT > MeasDue) or (NowT > FDueStatusAt) or (NowT > FDueSettingsAt) or FftDueFlag;

          if IsXy then
          begin
            if (not IsUsb) and (not IsStopped) then Pts := WIRELESS_XY_PTS else Pts := XY_PTS;
          end
          else
          begin
            if (not IsUsb) and (not IsStopped) then Pts := WIRELESS_PTS else Pts := LIVE_PTS;
          end;

          IsPreview := False;
          Got := nil;
          if (Length(Chans) > 0) and (FPausedCount = 0) then
          begin
            RecMs := 1000.0 * Max(GeoSamples * GeoInterval, 10.0 * TIMEBASES[ScopeCopy.Tb]);
            CanFram := Desktop and GeoValid and (GeoKey = GeoCurKey) and (GeoSamples = ScopeCopy.MDepth) and (RecMs <= FRAME_MAX_MS);
            if CanFram then
            begin
              UseView := (not NeedKeep) and (not IsXy) and V022;
              if UseView then IsPreview := True;
              W := CalcScreenWindow(GeoSamples, GeoInterval, GeoOrigin0, ScopeCopy);
              if (Pts > 0) and ((W.EndIdx - W.First) > Pts) then
                Stride := ((W.EndIdx - W.First) + Pts - 1) div Pts
              else
                Stride := 1;
              XincExp := GeoInterval * Stride;
              if UseView then HowStr := Format('VIEW %d pairs/ch', [Pts])
              else if IsXy then HowStr := Format('FRAM %d pts/ch', [Pts])
              else HowStr := Format('FRAM %d peak/ch', [Pts]);

              SetLength(Cmds, 6);
              Cmds[0] := 'WAV:STAR ' + IntToStr(W.First + 1);
              Cmds[1] := 'WAV:STOP ' + IntToStr(W.EndIdx);
              I := 2;
              if UseView then
              begin
                Cmds[I] := 'WAV:VIEW? ' + IntToStr(Pts);
                Inc(I);
              end
              else
              begin
                Cmds[I] := 'WAV:POIN ' + IntToStr(Pts); Inc(I);
                if Desktop then
                begin
                  if Peak and (Stride > 1) then Cmds[I] := 'WAV:POIN:MODE PEAK' else Cmds[I] := 'WAV:POIN:MODE STR';
                  Inc(I);
                end;
                Cmds[I] := 'WAV:FRAM?'; Inc(I);
              end;
              SetLength(Cmds, I);

              if not WavRun(Cmds, Round(1500 + RecMs), nil, Replies, Err, False) then
                raise Exception.Create(Err);
              if (Length(Replies) = 0) or (not Replies[High(Replies)].IsBin) then
                raise Exception.Create('WAV:FRAM? failed');
              if not ParseFrame(Replies[High(Replies)].Bin, Got, Err) then
                raise Exception.Create(Err);
              for I := 0 to High(Got) do
              begin
                if Abs(Got[I].Xinc / XincExp - 1.0) > 0.01 then
                  raise Exception.Create('sample interval changed');
                Got[I].Win.Valid := True;
                Got[I].Win.First := W.First;
                Got[I].Win.EndIdx := W.EndIdx;
                Got[I].Win.StartPos := W.StartPos;
                Got[I].Win.Len := W.Len;
                Got[I].Win.Interval := GeoInterval;
              end;
              if Length(Got) > 0 then
                GeoOrigin0 := Got[0].Xorig - GeoInterval * W.First;
            end
            else
            begin
              if Desktop and Peak then HowStr := Format('%d peak/ch', [Pts])
              else HowStr := Format('%d pts/ch', [Pts]);
              SetLength(Got, Length(Chans));
              for I := 0 to High(Chans) do
              begin
                if FPausedCount > 0 then Break;
                if not FetchChannel(Chans[I], Pts, 1500, False, Peak, Fr, False, Err) then
                  raise Exception.Create(Err);
                Got[I] := Fr;
              end;
              if Desktop and FLastRecValid then
              begin
                GeoValid := True;
                GeoKey := GeoCurKey;
                GeoSamples := FLastRecSamples;
                GeoInterval := FLastRecInterval;
                GeoOrigin0 := FLastRecOrigin0;
              end
              else
                GeoValid := False;
            end;
          end;

          Complete := (Length(Got) > 0) and (Length(Got) = Length(Chans));
          if Complete then
          begin
            PublishFrames(Got);
            if IsPreview then Inc(ViewN);
          end;

          if not IsPreview then
          begin
            if (Length(Got) > 0) and (GetTickCount64 > MeasDue) then
            begin
              MeasureLive(Got, ReadUnderKey);
              if IsUsb then MeasDue := GetTickCount64 + MEAS_MS
              else MeasDue := GetTickCount64 + WIRELESS_MEAS_MS;
            end;
            NowT := GetTickCount64;
            if (not IsUsb) then NowT := NowT + WIRELESS_MEAS_MS;
            if (NowT > FDueStatusAt) or (NowT > FDueSettingsAt) then
            begin
              if ReadScope(False, NowT > FDueSettingsAt, False) then
              begin
                FDueStatusAt := GetTickCount64 + STATUS_MS;
                if NowT > FDueSettingsAt then
                begin
                  if FRemote then FDueSettingsAt := GetTickCount64 + LOCKED_SETTINGS_MS
                  else FDueSettingsAt := GetTickCount64 + SETTINGS_MS;
                end;
              end;
            end;
            if Complete then ReadSpectrum(FftCh, FftDue, Got);
          end;

          if Length(Chans) = 0 then Sleep(300);
          if FScopeStatus.Stat = 'STOP' then Sleep(250);
        except
          if not Alive(LoopId) then Break;
          GeoValid := False;
          FDueStatusAt := 0;
          FDueSettingsAt := 0;
          ReadWaiting;
          Sleep(50);
        end;
      end;

      Elapsed := GetTickCount64 - WinT;
      if Elapsed > 1000 then
      begin
        FLock.Acquire;
        if InDec then
          FStatsText := Format('%s · decoder %.1f checks/s · errors %d', [LinkLabel(FLink.Kind), (WinN * 1000.0) / Elapsed, FErrorsCount], InvariantFS)
        else
        begin
          if Seen + Missed > 0 then I := Round((100.0 * Seen) / (Seen + Missed)) else I := 100;
          FStatsText := Format('%s · %.1f fps · %d%% frames seen · %s · errors %d', [LinkLabel(FLink.Kind), (WinN * 1000.0) / Elapsed, I, HowStr, FErrorsCount], InvariantFS);
        end;
        FLock.Release;
        WinN := 0; ViewN := 0; WinT := GetTickCount64;
        NotifyUI;
      end;
    end;
  finally
    if not FLink.Closed then
      FLink.Run(['WAV:SNAP'], 1500, Replies, Err);
  end;
end;

procedure TDeviceController.FlushScope;
var
  A, B: TScopeCfg;
  Qual: Boolean;
  Cmds: TStringArray;
begin
  FLock.Acquire;
  if not FHasScopeSent then FScopeSent := FScope;
  A := FScopeSent; B := FScope;
  FScopeSent := B; FHasScopeSent := True;
  Qual := FwHas(FIdn.Fw, 'qualTrig');
  FLock.Release;
  Cmds := ScopeDiff(A, B, Qual);
  if Length(Cmds) > 0 then
  begin
    Ctl(Cmds);
    FLock.Acquire;
    FDueStatusAt := 0;
    if FRemote then FDueSettingsAt := GetTickCount64 + EDIT_READ_MS;
    FLock.Release;
  end;
end;

// ---- Decoder ----

procedure TDeviceController.EnterDecoder;
begin
  FDecPollDue := 0;
  FDecCfgDue := 0;
  FDecHash := '';
  FLock.Acquire;
  FillChar(FDecoder, SizeOf(FDecoder), 0);
  FLock.Release;
  NotifyUI;
end;

procedure TDeviceController.LeaveDecoder(Quick: Boolean);
var
  V022: Boolean;
  Tmo: Integer;
begin
  FLock.Acquire;
  V022 := FwHas(FIdn.Fw, 'v022');
  FLock.Release;
  if (not V022) or FLink.Closed then Exit;
  if Quick then Tmo := 1000 else Tmo := 0;
  Ctl(['DEC:PROT OFF'], Tmo, Quick);
  FLock.Acquire;
  FDecSetup.Prot := 'OFF';
  FDecSent.Prot := 'OFF';
  FillChar(FDecoder, SizeOf(FDecoder), 0);
  FLock.Release;
  NotifyUI;
end;

function TDeviceController.ReadDecCfg(Force: Boolean): Boolean;
var
  ProtReply: string;
  P: TDecProtocolDef;
  HasP: Boolean;
  Keys: array[0..31] of TDecKey;
  Count, I: Integer;
  Cmds, Replies: TStringArray;
  NewSetup: TDecSetup;
begin
  Result := False;
  if not FLink.Query('DEC:PROT?', ProtReply, 2000) then Exit;
  HasP := FindDecProtocol(UpperCase(Trim(ProtReply)), P);
  FLock.Acquire;
  NewSetup := FDecSetup;
  FLock.Release;
  if HasP then
  begin
    NewSetup.Prot := P.Id;
    DecReadFields(P, Keys, Count);
    SetLength(Cmds, Count);
    for I := 0 to Count - 1 do Cmds[I] := DecFields[Keys[I]].Path + '?';
    if FLink.Texts(Cmds, Replies, 3000) then
      for I := 0 to Min(Count - 1, High(Replies)) do
        DecParseValue(Keys[I], Replies[I], NewSetup);
  end
  else
    NewSetup.Prot := 'OFF';

  FLock.Acquire;
  if Force or (GetTickCount64 - FDecLocalAt >= 1200) then
  begin
    FDecSetup := NewSetup;
    FDecSent := NewSetup;
    FHasDecSent := True;
  end;
  FLock.Release;
  Result := True;
end;

function TDeviceController.ReadDecoder: Boolean;
var
  NowT: QWord;
  V022, WithRes, IsOn, OffAtMeter, NeedCfg: Boolean;
  ShownProt, Err, Csv: string;
  OutTexts: TStringArray;
  Res: TDecRes;
  Tbl: TDecTable;
  PrevOn, PrevOffAtMeter: Boolean;
  PrevTbl: TDecTable;
  Replies: TReplyArray;
  PDef: TDecProtocolDef;
begin
  NowT := GetTickCount64;
  if NowT < FDecPollDue then Exit(False);
  FDecPollDue := NowT + 500;

  FLock.Acquire;
  V022 := FwHas(FIdn.Fw, 'v022');
  ShownProt := FDecSetup.Prot;
  PrevOn := (not FDecoder.Known) or FDecoder.IsOn;
  PrevOffAtMeter := FDecoder.OffAtMeter;
  PrevTbl := FDecoder.Table;
  FLock.Release;

  if V022 and (NowT >= FDecCfgDue) then
  begin
    FDecCfgDue := NowT + 5000;
    ReadDecCfg(False);
  end;

  if PrevOn then
  begin
    if not FLink.Texts(['DEC:STAT?', 'DEC:RES?', '*CLS'], OutTexts, 2000) then Exit(False);
  end
  else
  begin
    if not FLink.Texts(['DEC:STAT?'], OutTexts, 2000) then Exit(False);
  end;
  if Length(OutTexts) = 0 then Exit(False);

  IsOn := ScpiOn(OutTexts[0]);
  FillChar(Res, SizeOf(Res), 0);
  if IsOn and (Length(OutTexts) >= 2) then
  begin
    Res := ParseDecRes(OutTexts[1]);
    if Res.Valid and (Res.Hash <> FDecHash) then
    begin
      if FDecHash <> '' then FDecCfgDue := FDecLocalAt + 1500;
      FDecHash := Res.Hash;
    end;
  end;

  OffAtMeter := False;
  if V022 then
  begin
    OffAtMeter := (not IsOn) and PrevOffAtMeter;
    if GetTickCount64 - FDecLocalAt > 1500 then
    begin
      if (ShownProt <> 'OFF') and (not IsOn) then
      begin
        FLock.Acquire;
        FDecSetup.Prot := 'OFF';
        FDecSent.Prot := 'OFF';
        FLock.Release;
        OffAtMeter := True;
      end
      else if IsOn then
      begin
        if (Res.Valid and (Res.Protocol <> ShownProt) and FindDecProtocol(Res.Protocol, PDef)) or
           ((not Res.Valid) and (ShownProt = 'OFF')) then
          FDecCfgDue := 0;
      end;
    end;
  end;

  Tbl := PrevTbl;
  if not IsOn then
    FillChar(Tbl, SizeOf(Tbl), 0)
  else if Res.Valid and (Res.Status = 'done') and ((not Tbl.Valid) or (Res.Revision <> Tbl.Revision)) then
  begin
    if FLink.Run(['DEC:DATA?'], 5000, Replies, Err) and (Length(Replies) > 0) and Replies[0].IsBin then
    begin
      Csv := TEncoding.UTF8.GetString(Replies[0].Bin);
      Tbl.Valid := True;
      Tbl.Revision := Res.Revision;
      Tbl.Csv := Csv;
      Tbl.Events := ParseDecCsv(Csv);
    end;
  end;

  FLock.Acquire;
  FDecoder.Known := True;
  FDecoder.IsOn := IsOn;
  FDecoder.Res := Res;
  FDecoder.Table := Tbl;
  FDecoder.OffAtMeter := OffAtMeter;
  FLock.Release;
  NotifyUI;
  Result := True;
end;

procedure TDeviceController.FlushDec;
var
  A, B: TDecSetup;
  Cmds: TStringArray;
  Err: string;
begin
  FLock.Acquire;
  if not FHasDecSent then FDecSent := FDecSetup;
  A := FDecSent; B := FDecSetup;
  FDecSent := B; FHasDecSent := True;
  FLock.Release;
  Cmds := DecDiff(A, B);
  if Length(Cmds) = 0 then Exit;
  Err := Ctl(Cmds);
  if Err <> '' then ReadDecCfg(True)
  else FDecCfgDue := GetTickCount64 + 1500;
end;

// ---- Bode Sweep ----

procedure TDeviceController.RunBodeSweep(LoopId: Integer);
var
  Mdl: TModel;
  G0: TGenCfg;
  B: TBodeCfg;
  Fw, Serial, ErrMsg: string;
  MaxHz, F, Tb, LastTb: Double;
  Freqs, NextVDiv: TDoubleArray;
  Qual, V022, Resend, HasLastTb, Dropped, IsLost: Boolean;
  Saved: TSavedBodeScope;
  RestoreCmds, GenRestCmds, SetupCmds, ScpInit, PtCmds, FixCmds: TStringArray;
  Probe: array[0..1] of Integer;
  VDivArr: array[0..1] of Double;
  Steps: array[0..10] of Double;
  I, J, K, Tries, Attempt, Skipped, Opened: Integer;
  Replies: TReplyArray;
  OutTexts: TStringArray;
  PairA, PairB: TFrame;
  Pt: TBodePt;
  GotPt: Boolean;

  function WaitTimeMs: Integer;
  begin
    if FLink.Kind = lkUsb then Result := 3000 else Result := 8000;
  end;

  function Ours: Boolean;
  begin
    Result := (FLink.Opens = Opened) and (not FLink.Closed);
  end;

  function Sweeping: Boolean;
  begin
    FLock.Acquire;
    Result := (not FBode.Stopping) and (LoopId = FLoopId);
    FLock.Release;
  end;

  function Rejoin: Boolean;
  var
    Deadline: QWord;
  begin
    Deadline := GetTickCount64 + QWord(ReconnectTimeoutMs(FLink.Kind) + 5000);
    while GetTickCount64 < Deadline do
    begin
      FLock.Acquire;
      if FLinkState = lsDisconnected then begin FLock.Release; Exit(False); end;
      if (FLinkState = lsConnected) and (not FLink.Closed) and (FLink.Opens <> Opened) then
      begin
        if FIdn.Serial <> Serial then begin FLock.Release; Exit(False); end;
        Opened := FLink.Opens;
        FLease := 'bode';
        FLock.Release;
        ForgetWav;
        Exit(True);
      end;
      FLock.Release;
      Sleep(100);
    end;
    Result := False;
  end;

  function ReadSavedScope: Boolean;
  var
    Vals, StF, SeF: TStringArray;
    CmdList: array of string;
    QOffset: Integer;
  begin
    FillChar(Saved, SizeOf(Saved), 0);
    if V022 then
    begin
      if FLink.Texts(['WAV:SEQ?', 'ACQ:STAT?', 'ACQ:SETT?', '*CLS'], Vals, 3000) and (Length(Vals) >= 3) then
      begin
        StF := Vals[1].Split(['|']);
        SeF := Vals[2].Split(['|']);
        if (Length(StF) >= 9) and (Length(SeF) >= 26) then
        begin
          Saved.Stat := StF[0]; Saved.Swe := StF[1];
          Saved.Tb := SeF[0]; Saved.Hoff := SeF[1]; Saved.Src := SeF[2]; Saved.Slope := SeF[3];
          Saved.Lev := SeF[4]; Saved.Nrej := SeF[5]; Saved.Pos := SeF[6]; Saved.Mdep := SeF[7];
          Saved.Roll := SeF[8]; Saved.IntMode := SeF[9];
          Saved.D1 := SeF[10]; Saved.C1 := SeF[11]; Saved.P1 := SeF[12]; Saved.S1 := SeF[13]; Saved.O1 := SeF[14];
          Saved.D2 := SeF[15]; Saved.C2 := SeF[16]; Saved.P2 := SeF[17]; Saved.S2 := SeF[18]; Saved.O2 := SeF[19];
          Saved.Mode := SeF[20];
          Exit(True);
        end;
      end;
    end;
    SetLength(CmdList, 25);
    CmdList[0] := 'WAV:SEQ?';
    CmdList[1] := 'TIM:SCAL?'; CmdList[2] := 'TIM:OFFS?'; CmdList[3] := 'TRIG:EDGE:SOUR?';
    CmdList[4] := 'TRIG:EDGE:SLOP?'; CmdList[5] := 'TRIG:EDGE:LEV?'; CmdList[6] := 'TRIG:EDGE:NREJ?';
    CmdList[7] := 'TRIG:POS?'; CmdList[8] := 'ACQ:MDEP?'; CmdList[9] := 'ACQ:ROLL?';
    CmdList[10] := 'ACQ:INT?';
    CmdList[11] := 'CHAN1:DISP?'; CmdList[12] := 'CHAN1:COUP?'; CmdList[13] := 'CHAN1:PROB?';
    CmdList[14] := 'CHAN1:SCAL?'; CmdList[15] := 'CHAN1:OFFS?';
    CmdList[16] := 'CHAN2:DISP?'; CmdList[17] := 'CHAN2:COUP?'; CmdList[18] := 'CHAN2:PROB?';
    CmdList[19] := 'CHAN2:SCAL?'; CmdList[20] := 'CHAN2:OFFS?';
    CmdList[21] := 'TRIG:SWE?'; CmdList[22] := 'TRIG:STAT?';
    QOffset := 23;
    if Qual then begin CmdList[23] := 'TRIG:MODE?'; Inc(QOffset); end;
    SetLength(CmdList, QOffset);
    if not FLink.Texts(CmdList, Vals, 3000) then Exit(False);
    if Length(Vals) < 23 then Exit(False);
    Saved.Tb := Vals[1]; Saved.Hoff := Vals[2]; Saved.Src := Vals[3]; Saved.Slope := Vals[4];
    Saved.Lev := Vals[5]; Saved.Nrej := Vals[6]; Saved.Pos := Vals[7]; Saved.Mdep := Vals[8];
    Saved.Roll := Vals[9]; Saved.IntMode := Vals[10];
    Saved.D1 := Vals[11]; Saved.C1 := Vals[12]; Saved.P1 := Vals[13]; Saved.S1 := Vals[14]; Saved.O1 := Vals[15];
    Saved.D2 := Vals[16]; Saved.C2 := Vals[17]; Saved.P2 := Vals[18]; Saved.S2 := Vals[19]; Saved.O2 := Vals[20];
    Saved.Swe := Vals[21]; Saved.Stat := Vals[22];
    if Qual and (Length(Vals) >= 24) then Saved.Mode := Vals[23];
    Result := True;
  end;

  function LatestSeq(TimeoutMs: Integer; out SeqOut: Integer): Boolean;
  var Rep: TReplyArray; E: string;
  begin
    Result := False;
    if not WavRun(['WAV:SOUR CHAN1', 'WAV:POIN 0', 'WAV:PRE?', 'WAV:SEQ?'], TimeoutMs, nil, Rep, E, False) then
      raise Exception.Create(E);
    if (Length(Rep) < 2) or (StrToIntDef(Trim(Rep[1].Text), -999999) = -999999) then
    begin
      if (Length(Rep) > 0) and Rep[0].Text.Contains('NAN') then Exit(False);
      raise Exception.Create('preamble NAN');
    end;
    SeqOut := StrToIntDef(Trim(Rep[1].Text), 0);
    Result := True;
  end;

  function SeqAtLeast(UntilTick: QWord; MinSeq: Integer; out SeqOut: Integer): Boolean;
  var E: string; R: TReplyArray;
  begin
    Result := False;
    while (GetTickCount64 < UntilTick) and Sweeping do
    begin
      try
        if LatestSeq(Max(1500, Integer(UntilTick - GetTickCount64)), SeqOut) then
        begin
          if SeqOut >= MinSeq then Exit(True);
          Continue;
        end;
      except
        on Ex: Exception do
        begin
          if not Ex.Message.Contains('NAN') then raise;
        end;
      end;
      FLink.Run(['*CLS'], 1500, R, E);
    end;
  end;

  function FreshPair(RecordMs: Double): Boolean;
  var
    UntilTick: QWord;
    S0, DummySeq, BodePts: Integer;
    E: string;
    R: TReplyArray;
  begin
    Result := False;
    if FLink.Kind = lkUsb then BodePts := 0 else BodePts := WIRELESS_BODE_PTS;
    if FLink.Kind = lkUsb then UntilTick := GetTickCount64 + 2000 + Round(3 * RecordMs)
    else UntilTick := GetTickCount64 + 6000 + Round(3 * RecordMs);

    if not SeqAtLeast(UntilTick, 0, S0) then Exit(False);
    if not SeqAtLeast(UntilTick, S0 + 1, DummySeq) then Exit(False);

    while (GetTickCount64 < UntilTick) and Sweeping do
    begin
      PairA.Valid := False;
      while ((not PairA.Valid) or (PairA.Seq < S0 + 2)) and (GetTickCount64 < UntilTick) and Sweeping do
      begin
        if not FetchChannel(0, BodePts, Max(1500, Integer(UntilTick - GetTickCount64)), True, False, PairA, False, E) then
        begin
          if E.Contains('preamble "NAN') then
          begin
            FLink.Run(['*CLS'], 1500, R, E);
            PairA.Valid := False;
            Continue;
          end;
          raise Exception.Create(E);
        end;
      end;
      if not PairA.Valid then Exit(False);
      if not FetchChannel(1, BodePts, Max(1500, Integer(UntilTick - GetTickCount64)), True, False, PairB, False, E) then
      begin
        if E.Contains('preamble "NAN') then
        begin
          FLink.Run(['*CLS'], 1500, R, E);
          Continue;
        end;
        raise Exception.Create(E);
      end;
      if PairA.Seq = PairB.Seq then Exit(True);
    end;
  end;

begin
  FLock.Acquire;
  Mdl := FModel; G0 := FGen; B := FBode; Fw := FIdn.Fw; Serial := FIdn.Serial;
  Opened := FLink.Opens;
  MaxHz := BodeMaxHz(Mdl, G0.Amp, Fw);
  BodeSweepPlan(B.StartHz, B.StopHz, B.Custom, B.Ppd, B.Count, MaxHz, Freqs);
  Qual := FwHas(Fw, 'qualTrig');
  V022 := FwHas(Fw, 'v022');
  FLock.Release;

  RestoreCmds := nil;
  Skipped := 0;
  try
    if not ReadSavedScope then raise Exception.Create('Could not read current scope settings');
    RestoreCmds := ScopeRestoreCmds(Saved);
    Probe[0] := Max(1, Round(ScpiFinite(Saved.P1, 1)));
    Probe[1] := Max(1, Round(ScpiFinite(Saved.P2, 1)));
    for I := 0 to 1 do
    begin
      for J := 0 to 10 do Steps[J] := (VDIV_MV[J] * Probe[I]) / 1000.0;
      VDivArr[I] := NearestInList(Steps, Probe[I]);
    end;
    ForgetWav;

    SetupCmds := ['SOUR:FREQ ' + FloatToStr(Freqs[0], InvariantFS), 'SOUR:FUNC SINusoid', 'OUTP ON'];
    ScpInit := SweepScopeCmds(Qual);
    SetLength(SetupCmds, 3 + Length(ScpInit) + 2);
    for I := 0 to High(ScpInit) do SetupCmds[3 + I] := ScpInit[I];
    SetupCmds[3 + Length(ScpInit)] := 'CHAN1:SCAL ' + FloatToStr(VDivArr[0], InvariantFS);
    SetupCmds[4 + Length(ScpInit)] := 'CHAN2:SCAL ' + FloatToStr(VDivArr[1], InvariantFS);

    ErrMsg := Ctl(SetupCmds, WaitTimeMs, True);
    if ErrMsg <> '' then raise Exception.Create('setup refused: ' + ErrMsg);

    for K := 0 to High(Freqs) do
    begin
      if not Sweeping then Break;
      F := Freqs[K];
      FLock.Acquire;
      FBode.HasAt := True;
      FBode.AtHz := F;
      FLock.Release;
      NotifyUI;

      GotPt := False;
      Tries := 1;
      Resend := False;
      while True do
      begin
        try
          if Resend then
          begin
            ErrMsg := Ctl(SetupCmds, WaitTimeMs, True);
            if ErrMsg <> '' then raise Exception.Create('setup refused after reconnecting: ' + ErrMsg);
          end;
          Tb := BodeTimebase(F);
          HasLastTb := (K > 0) and (Tries = 1);
          if HasLastTb then LastTb := BodeTimebase(Freqs[K - 1]) else LastTb := 0;
          PtCmds := BodePointCmds(F, Tb, LastTb, HasLastTb);
          ErrMsg := Ctl(PtCmds, WaitTimeMs, True);
          if ErrMsg <> '' then raise Exception.Create(ErrMsg);

          Sleep(Max(80, Round(5000.0 / F)));
          if not Ours then raise Exception.Create('disconnected');

          GotPt := False;
          for Attempt := 0 to 10 do
          begin
            if not Sweeping then Break;
            if not FreshPair(20000.0 * Tb) then Break;
            RerangeFrames([PairA, PairB], VDivArr, Probe, NextVDiv);
            FixCmds := nil;
            for I := 0 to 1 do
              if NextVDiv[I] <> VDivArr[I] then
              begin
                SetLength(FixCmds, Length(FixCmds) + 1);
                FixCmds[High(FixCmds)] := Format('CHAN%d:SCAL %s', [I + 1, FloatToStr(NextVDiv[I], InvariantFS)]);
              end;
            if Length(FixCmds) = 0 then
            begin
              Pt := BodeTone(PairA, PairB, F);
              GotPt := True;
              Break;
            end;
            ErrMsg := Ctl(FixCmds, WaitTimeMs, True);
            if ErrMsg <> '' then raise Exception.Create('range change refused: ' + ErrMsg);
            VDivArr[0] := NextVDiv[0]; VDivArr[1] := NextVDiv[1];
          end;

          if not FLink.Texts(['OUTP?'], OutTexts, WaitTimeMs) then
            raise Exception.Create('timeout');
          if (Length(OutTexts) > 0) and (not ScpiOn(OutTexts[0])) then
            raise Exception.Create('the generator output turned off (DAC underrun?)');
          Break;
        except
          on Ex: Exception do
          begin
            Dropped := not Ours;
            IsLost := (Ex.Message = 'timeout') or (Ex.Message = 'disconnected') or (Ex.Message = 'not connected');
            if (not IsLost) or (Tries >= 3) or (not Sweeping) or ((not Ours) and (not Rejoin)) then
              raise;
            Resend := Resend or Dropped;
            Inc(Tries);
          end;
        end;
      end;

      FLock.Acquire;
      if GotPt then
      begin
        I := Length(FBode.Points);
        SetLength(FBode.Points, I + 1);
        FBode.Points[I] := Pt;
      end
      else if not FBode.Stopping then
        Inc(Skipped);
      FBode.Progress := (K + 1) / Length(Freqs);
      FLock.Release;
      NotifyUI;
    end;
  except
    on E: Exception do
      if Ours then Fail('Bode sweep stopped: ' + E.Message);
  end;

  // Restore
  FLock.Acquire;
  FBode.HasAt := False;
  FLock.Release;
  if not Ours then Rejoin;
  if Ours then
  begin
    FLink.Run(['WAV:SNAP'], WaitTimeMs, Replies, ErrMsg);
    GenRestCmds := GenRestoreCmds(G0, Mdl, Fw);
    SetLength(SetupCmds, Length(GenRestCmds) + Length(RestoreCmds));
    for I := 0 to High(GenRestCmds) do SetupCmds[I] := GenRestCmds[I];
    for I := 0 to High(RestoreCmds) do SetupCmds[Length(GenRestCmds) + I] := RestoreCmds[I];
    Ctl(SetupCmds, WaitTimeMs);
    ReadGen(True);
  end;
  FLock.Acquire;
  FBode.Running := False;
  FBode.Stopping := False;
  if FLease = 'bode' then FLease := '';
  StartLoopLocked;
  FLock.Release;
  NotifyUI;
  if (Skipped > 0) and Ours then
    Fail(Format('Bode: %d point(s) skipped: no clean CH1/CH2 frame pair, or the range never settled.', [Skipped]));
end;

// ---- GUI Command Methods & Coalesced 50ms Tick ----

procedure TDeviceController.Tick50ms;
var
  NowT: QWord;
  NeedFlush: array[0..3] of Boolean;
  NeedSaveFlush: Boolean;
  MetaCopy: TRecordedMeta;
begin
  NowT := GetTickCount64;
  FLock.Acquire;
  NeedFlush[0] := (FLinkState = lsConnected) and FFlushPending[0] and (NowT >= FFlushDueAt[0]);
  NeedFlush[1] := (FLinkState = lsConnected) and FFlushPending[1] and (NowT >= FFlushDueAt[1]);
  NeedFlush[2] := (FLinkState = lsConnected) and FFlushPending[2] and (NowT >= FFlushDueAt[2]);
  NeedFlush[3] := (FLinkState = lsConnected) and FFlushPending[3] and (NowT >= FFlushDueAt[3]);
  if NeedFlush[0] then FFlushPending[0] := False;
  if NeedFlush[1] then FFlushPending[1] := False;
  if NeedFlush[2] then FFlushPending[2] := False;
  if NeedFlush[3] then FFlushPending[3] := False;

  NeedSaveFlush := (not FSavedOffer.Available) and (NowT - FLastFlushTick >= 5000) and
                   ((FDmmRec.Gen <> FSavedGen) or (FDmmRec.Length <> FSavedLen));
  if NeedSaveFlush then
  begin
    FLastFlushTick := NowT;
    MetaCopy := FRecorded;
    FlushSavedRecording(FDmmRec, FDmmStats, MetaCopy, FSavedLen, FSavedGen);
  end;
  FLock.Release;

  if NeedFlush[0] then SpawnWorker(@FlushDmm);
  if NeedFlush[1] then SpawnWorker(@FlushScope);
  if NeedFlush[2] then SpawnWorker(@FlushGen);
  if NeedFlush[3] then SpawnWorker(@FlushDec);
end;

procedure TDeviceController.PatchDmm(const NewCfg: TDmmCfg);
begin
  FLock.Acquire;
  FDmm := NewCfg;
  FDmmLocalAt := GetTickCount64;
  if FLinkState = lsConnected then
  begin
    if not FFlushPending[0] then FFlushDueAt[0] := FDmmLocalAt + 60;
    FFlushPending[0] := True;
  end;
  FLock.Release;
  NotifyUI;
end;

procedure TDeviceController.SetDmmFunc(F: TDmmFunc);
var
  Cfg: TDmmCfg;
  V022: Boolean;
begin
  FLock.Acquire;
  FHasTc := False;
  Cfg := FDmm;
  V022 := FwHas(FIdn.Fw, 'v022');
  Cfg.Func := F;
  Cfg.RangeIdx := 0;
  Cfg.Auto := True;
  Cfg.Rel := False;
  Cfg.Hold := False;
  if (F = dfTEMP) and V022 then
  begin
    Cfg.HasTcType := False;
    Cfg.TcType := tcK;
  end;
  FLock.Release;
  PatchDmm(Cfg);
end;

procedure TDeviceController.SetThermocouple(Tc: TTcType);
var
  V022, OnTemp: Boolean;
  CurFunc: TDmmFunc;
  Cfg: TDmmCfg;
begin
  FLock.Acquire;
  V022 := FwHas(FIdn.Fw, 'v022');
  if FHasTc and (not V022) and (FDmm.Func = dfMVDC) then CurFunc := dfTEMP else CurFunc := FDmm.Func;
  if (CurFunc = dfTEMP) and ((FHasTc and (FTc = Tc)) or ((not FHasTc) and (Tc = tcK))) then
  begin
    FLock.Release;
    Exit;
  end;
  if V022 then
  begin
    OnTemp := FDmm.Func = dfTEMP;
    FHasTc := Tc <> tcK;
    FTc := Tc;
    Cfg := FDmm;
    Cfg.Func := dfTEMP;
    Cfg.HasTcType := Tc <> tcK;
    Cfg.TcType := Tc;
    if not OnTemp then
    begin
      Cfg.RangeIdx := 0; Cfg.Auto := True; Cfg.Rel := False; Cfg.Hold := False;
    end;
    FLock.Release;
    PatchDmm(Cfg);
    Exit;
  end;
  FLock.Release;
  if Tc = tcK then
    SetDmmFunc(dfTEMP)
  else
  begin
    SetDmmFunc(dfMVDC);
    FLock.Acquire;
    FHasTc := True;
    FTc := Tc;
    FLock.Release;
    NotifyUI;
  end;
end;

procedure TDeviceController.SetTcCj(V: Double);
begin
  FLock.Acquire;
  FTcCj := V;
  FLock.Release;
  NotifyUI;
end;

procedure TDeviceController.DoResetDmmStat;
begin
  Ctl(['SYST:DMM:STAT:RES'], 0, True);
end;

procedure TDeviceController.ClearDmmDataAsync;
begin
  FLock.Acquire;
  FDmmRec.Clear;
  FDmmStats.Clear;
  FillChar(FRecorded, SizeOf(FRecorded), 0);
  FSavedOffer.Available := False;
  FlushSavedRecording(FDmmRec, FDmmStats, FRecorded, FSavedLen, FSavedGen);
  FLock.Release;
  NotifyUI;
  SpawnWorker(@DoResetDmmStat);
end;

procedure TDeviceController.StartDmmLog;
var
  V022, EffHasTc, RecFits, TrigFits: Boolean;
  EffFunc: TDmmFunc;
  EffTc: TTcType;
  CurKey: string;
begin
  FLock.Acquire;
  if (FDmmStats.Run.N < REC_MAX) and (not FSavedOffer.Available) then
  begin
    V022 := FwHas(FIdn.Fw, 'v022');
    if FHasTc and ((V022 and (FDmm.Func = dfTEMP)) or ((not V022) and (FDmm.Func = dfMVDC))) then
    begin
      EffFunc := dfTEMP; EffHasTc := True; EffTc := FTc;
    end
    else
    begin
      EffFunc := FDmm.Func; EffHasTc := False; EffTc := tcK;
    end;

    CurKey := DMM_FUNC_IDS[EffFunc];
    if EffHasTc then CurKey := CurKey + ' ' + TC_IDS[EffTc];
    CurKey := CurKey + ' ' + DmmBase(EffFunc, FFahrenheit);

    RecFits := (not FRecorded.Valid) or (FDmmStats.Run.N = 0) or
               ((FRecorded.Func = EffFunc) and
                ((EffFunc <> dfTEMP) or ((FRecorded.Fahrenheit = FFahrenheit) and (FRecorded.HasTc = EffHasTc) and ((not EffHasTc) or (FRecorded.Tc = EffTc)))));

    if RecFits then
    begin
      TrigFits := ((not FLogTrig.StartCond.Enabled) and (not FLogTrig.StopCond.Enabled)) or
                  (FLogTrig.Key = '') or (FLogTrig.Key = CurKey);
      if not TrigFits then
        FillChar(FLogTrig, SizeOf(FLogTrig), 0);

      if FLogTrig.StartCond.Enabled then
      begin
        FLogOutside := True;
        FArmed := True;
      end
      else
      begin
        FLogging := True;
        FArmed := False;
        if FDmmStats.Run.N = 0 then FillChar(FRecorded, SizeOf(FRecorded), 0);
      end;
    end;
  end;
  FLock.Release;
  NotifyUI;
end;

procedure TDeviceController.StopDmmLog;
begin
  FLock.Acquire;
  if FArmed then FArmed := False;
  if FLogging then
  begin
    FDmmRec.Gap(NowUnixMs / 1000.0);
    FLogging := False;
  end;
  FLock.Release;
  NotifyUI;
end;

procedure TDeviceController.SetLogTrig(const T: TLogTrig);
begin
  FLock.Acquire;
  if not (FArmed or FLogging) then FLogTrig.StartCond := T.StartCond;
  FLogTrig.StopCond := T.StopCond;
  FLogTrig.RepeatMode := T.RepeatMode;
  FLogTrig.Key := T.Key;
  FLock.Release;
  NotifyUI;
end;

procedure TDeviceController.RestoreSavedLog;
var
  Meta: TRecordedMeta;
  ErrMsg: string;
begin
  FLock.Acquire;
  if RestoreSavedRecording(FDmmRec, FDmmStats, Meta, ErrMsg) then
  begin
    FRecorded := Meta;
    FSavedLen := FDmmRec.Length;
    FSavedGen := FDmmRec.Gen;
    FLogging := False;
    FSavedOffer.Available := False;
  end
  else
    PostToast('Restore failed: ' + ErrMsg);
  FLock.Release;
  NotifyUI;
end;

procedure TDeviceController.DiscardSavedLog;
begin
  FLock.Acquire;
  DiscardSavedRecording;
  FSavedLen := 0;
  FSavedOffer.Available := False;
  FLock.Release;
  NotifyUI;
end;

procedure TDeviceController.SetTrendWin(WinSec: Integer);
begin
  FLock.Acquire; FTrendWin := WinSec; FLock.Release; NotifyUI;
end;

procedure TDeviceController.SetTrendY(HasY: Boolean; const Key: string; Lo, Hi: Double);
begin
  FLock.Acquire;
  FHasTrendY := HasY; FTrendYKey := Key; FTrendYLo := Lo; FTrendYHi := Hi;
  FLock.Release;
  NotifyUI;
end;

procedure TDeviceController.ExportDmmCsv(const FilePath: string);
var
  Fs: TFileStream;
  Lbl, UnitStr: string;
begin
  FLock.Acquire;
  try
    if not FRecorded.Valid then Exit;
    Lbl := DmmLabel(FRecorded.Func, FRecorded.HasTc, FRecorded.Tc);
    UnitStr := DmmBase(FRecorded.Func, FRecorded.Fahrenheit);
    Fs := TFileStream.Create(FilePath, fmCreate);
    try
      FDmmRec.WriteCsv(Fs, Lbl, UnitStr);
    finally
      Fs.Free;
    end;
  finally
    FLock.Release;
  end;
end;

procedure TDeviceController.SetTestRef(Tf: TTestFunc; const Ref: TTestRef);
begin
  FLock.Acquire; FTestState.Refs[Tf] := Ref; FLock.Release; NotifyUI;
end;

procedure TDeviceController.SetTestSound(On: Boolean);
begin
  FLock.Acquire; FTestState.Sound := On; FLock.Release; NotifyUI;
end;

procedure TDeviceController.ClearTestBatch;
begin
  FLock.Acquire;
  SetLength(FTestState.Rows, 0);
  FTestState.Dropped := 0;
  FLock.Release;
  NotifyUI;
end;

procedure TDeviceController.ExportTestCsv(const FilePath: string);
var
  SL: TStringList;
  I: Integer;
begin
  SL := TStringList.Create;
  try
    SL.Add(TEST_CSV_HEADER);
    FLock.Acquire;
    for I := 0 to High(FTestState.Rows) do
      SL.Add(TestCsvLine(FTestState.Rows[I]));
    FLock.Release;
    SL.SaveToFile(FilePath);
  finally
    SL.Free;
  end;
end;

procedure TDeviceController.PatchScope(const NewCfg: TScopeCfg);
begin
  FLock.Acquire;
  FScope := NewCfg;
  FScopeLocalAt := GetTickCount64;
  if FLinkState = lsConnected then
  begin
    if not FFlushPending[1] then FFlushDueAt[1] := FScopeLocalAt + 60;
    FFlushPending[1] := True;
  end;
  FLock.Release;
  NotifyUI;
end;

constructor TCmdThread.Create(ACtrl: TDeviceController; AKind: TCmdKind);
begin
  inherited Create(False);
  FreeOnTerminate := True;
  FCtrl := ACtrl; FKind := AKind;
end;

procedure TCmdThread.Execute;
var
  Cmd, BeforeKey, AfterKey, Err: string;
  Sw: TSweepMode;
  Replies: TReplyArray;
  InfoCmds: array[0..7] of string;
  I: Integer;
begin
  case FKind of
    ckRun:
      begin
        FCtrl.FLock.Acquire;
        if FCtrl.FScope.Sweep = swSING then Sw := FCtrl.FScopeStatus.LastSweep else Sw := FCtrl.FScope.Sweep;
        if Sw = swNORM then Cmd := 'TRIG:SWE NORM' else Cmd := 'TRIG:SWE AUTO';
        FCtrl.FLock.Release;
        FCtrl.Ctl([Cmd, 'RUN']);
        FCtrl.FLock.Acquire; FCtrl.FDueStatusAt := 0; FCtrl.FLock.Release;
      end;
    ckStop:
      begin
        FCtrl.Ctl(['STOP']);
        FCtrl.FLock.Acquire; FCtrl.FDueStatusAt := 0; FCtrl.FLock.Release;
      end;
    ckSingle:
      begin
        FCtrl.Ctl(['SING']);
        FCtrl.FLock.Acquire; FCtrl.FDueStatusAt := 0; FCtrl.FLock.Release;
      end;
    ckForce:
      begin
        FCtrl.Ctl(['TFORce']);
        FCtrl.FLock.Acquire; FCtrl.FDueStatusAt := 0; FCtrl.FLock.Release;
      end;
    ckAuto:
      begin
        FCtrl.FLock.Acquire;
        Inc(FCtrl.FPausedCount);
        BeforeKey := Format('%d_%d_%d_%.4f', [FCtrl.FScope.Tb, FCtrl.FScope.Ch[0].VdivMv, FCtrl.FScope.Ch[1].VdivMv, FCtrl.FScope.Trig.Level], InvariantFS);
        FCtrl.FLock.Release;
        try
          Err := FCtrl.Ctl(['AUToscale', '*OPC?'], 60000);
          FCtrl.ReadScope(True, True, True);
          FCtrl.FLock.Acquire;
          AfterKey := Format('%d_%d_%d_%.4f', [FCtrl.FScope.Tb, FCtrl.FScope.Ch[0].VdivMv, FCtrl.FScope.Ch[1].VdivMv, FCtrl.FScope.Trig.Level], InvariantFS);
          FCtrl.FLock.Release;
          if Err <> '' then FCtrl.PostToast('Auto setup failed')
          else if AfterKey = BeforeKey then FCtrl.PostToast('Auto found no new settings — check the device screen')
          else FCtrl.PostToast('Auto setup applied');
        finally
          FCtrl.FLock.Acquire;
          Dec(FCtrl.FPausedCount);
          FCtrl.FDueStatusAt := 0;
          FCtrl.FLock.Release;
        end;
      end;
    ckRemoteOn, ckRemoteOff:
      begin
        if FKind = ckRemoteOn then Err := FCtrl.Ctl(['SYST:REM ON']) else Err := FCtrl.Ctl(['SYST:REM OFF']);
        if Err = '' then
        begin
          if FCtrl.FLink.Query('SYST:REM?', Cmd, 2000) then
          begin
            FCtrl.FLock.Acquire;
            FCtrl.FRemote := ScpiOn(Cmd);
            FCtrl.FLock.Release;
            FCtrl.NotifyUI;
          end;
        end;
      end;
    ckShot:
      begin
        if not FCtrl.FLink.Run(['DISP:DATA?'], 10000, Replies, Err) then
          FCtrl.Fail('Screenshot failed: ' + Err)
        else if (Length(Replies) = 0) or (not Replies[0].IsBin) then
        begin
          if Length(Replies) > 0 then FCtrl.Fail('Screenshot: ' + Replies[0].Text)
          else FCtrl.Fail('Screenshot: empty reply');
        end
        else
        begin
          FCtrl.FLock.Acquire;
          FCtrl.FPendingShotBmp := Replies[0].Bin;
          FCtrl.FLock.Release;
          if FCtrl.FNotifyHwnd <> 0 then
            PostMessage(FCtrl.FNotifyHwnd, WM_APP_SHOT_READY, 0, 0);
        end;
      end;
    ckInfo:
      begin
        InfoCmds[0] := '*IDN?'; InfoCmds[1] := 'SYST:MODE?'; InfoCmds[2] := 'SYST:REM?';
        InfoCmds[3] := 'SYST:CLOC:MODE?'; InfoCmds[4] := 'SYST:PERF?'; InfoCmds[5] := 'SYST:MEM?';
        InfoCmds[6] := 'SYST:CAL:FACT?'; InfoCmds[7] := 'SYST:ERR?';
        for I := 0 to 7 do
        begin
          FCtrl.CLog('> ' + InfoCmds[I]);
          if FCtrl.FLink.Query(InfoCmds[I], Cmd, 3000) then FCtrl.CLog(Cmd)
          else FCtrl.CLog('<' + FCtrl.FLink.LastError + '>');
        end;
      end;
    ckLeaveDec:
      FCtrl.LeaveDecoder(False);
    ckOpenFiles:
      begin
        FCtrl.StopLoop;
        FCtrl.FLock.Acquire;
        if FCtrl.FLease = '' then FCtrl.FLease := 'files';
        FCtrl.FLock.Release;
        FCtrl.NotifyUI;
      end;
    ckCloseFiles:
      begin
        FCtrl.FLock.Acquire;
        if FCtrl.FLease = 'files' then FCtrl.FLease := '';
        if (FCtrl.FLinkState = lsConnected) and (FCtrl.FLease = '') then
          FCtrl.StartLoopLocked;
        FCtrl.FLock.Release;
        FCtrl.NotifyUI;
      end;
  end;
end;

{ Remaining public methods of TDeviceController }

procedure TDeviceController.ScopeRunAsync; begin TCmdThread.Create(Self, ckRun); end;
procedure TDeviceController.ScopeStopAsync; begin TCmdThread.Create(Self, ckStop); end;
procedure TDeviceController.ScopeSingleAsync; begin TCmdThread.Create(Self, ckSingle); end;
procedure TDeviceController.ScopeForceAsync; begin TCmdThread.Create(Self, ckForce); end;
procedure TDeviceController.ScopeAutoAsync; begin PostToast('Auto setup... (frame reads paused)'); TCmdThread.Create(Self, ckAuto); end;

procedure TDeviceController.SetRemoteAsync(V: Boolean);
begin
  if V then TCmdThread.Create(Self, ckRemoteOn) else TCmdThread.Create(Self, ckRemoteOff);
end;

procedure TDeviceController.TakeScreenshotAsync; begin TCmdThread.Create(Self, ckShot); end;
procedure TDeviceController.DeviceInfoAsync; begin TCmdThread.Create(Self, ckInfo); end;
procedure TDeviceController.ConsoleSendAsync(const Cmd: string); begin TStrArgThread.Create(Self, 0, Cmd); end;

procedure TDeviceController.ExportScopeAsync(Fmt: TExportReadyKind);
begin
  PostToast('Fetching full record...');
  if Fmt = erkScopeCsv then TStrArgThread.Create(Self, 1, 'csv')
  else TStrArgThread.Create(Self, 1, 'sr');
end;

procedure TDeviceController.OpenFilesAsync;
begin
  FLock.Acquire;
  if FLease <> '' then begin FLock.Release; Exit; end;
  FLease := 'files';
  FLock.Release;
  NotifyUI;
  TCmdThread.Create(Self, ckOpenFiles);
end;

procedure TDeviceController.CloseFilesAsync; begin TCmdThread.Create(Self, ckCloseFiles); end;
procedure TDeviceController.ListFolderAsync(Folder: TFolderKind); begin TFileThread.CreateList(Self, Folder); end;
procedure TDeviceController.DownloadFileAsync(Folder: TFolderKind; const F: TDeviceFile); begin TFileThread.CreateDownload(Self, Folder, F); end;

procedure TDeviceController.DismissSignalWarning;
begin
  FLock.Acquire; FSignal.Hidden := True; FLock.Release; NotifyUI;
end;

function TDeviceController.FreezeRef(Ch: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  FLock.Acquire;
  try
    for I := 0 to High(FFrames) do
      if FFrames[I].Ch = Ch then
      begin
        FRefs[Ch] := FFrames[I];
        FRefs[Ch].Volts := Copy(FFrames[I].Volts);
        FRefs[Ch].Lo := Copy(FFrames[I].Lo);
        FRefs[Ch].Hi := Copy(FFrames[I].Hi);
        FRefs[Ch].Valid := True;
        Exit(True);
      end;
  finally
    FLock.Release;
    if Result then NotifyUI;
  end;
end;

procedure TDeviceController.ClearRef(Ch: Integer);
begin
  FLock.Acquire; FRefs[Ch].Valid := False; FLock.Release; NotifyUI;
end;

function TDeviceController.LoadRefCsv(const Text: string): string;
var
  R0, R1: TFrame;
begin
  if not RefsFromCsv(Text, R0, R1, Result) then Exit;
  FLock.Acquire;
  if R0.Valid then FRefs[0] := R0;
  if R1.Valid then FRefs[1] := R1;
  FLock.Release;
  NotifyUI;
  Result := '';
end;

procedure TDeviceController.ResetMeasStatsCmd;
begin
  FLock.Acquire;
  ResetMeasStats(FMeasStats);
  FStatsSeq[0] := -1; FStatsSeq[1] := -1;
  FLock.Release;
  NotifyUI;
end;

procedure TDeviceController.SetCursors(C: TCursorMode);
begin
  FLock.Acquire; FCursors := C; FLock.Release; NotifyUI;
end;

procedure TDeviceController.SetXy(On: Boolean);
var
  Cfg: TScopeCfg;
  ChangedScope: Boolean;
begin
  FLock.Acquire;
  FXyOn := On;
  ChangedScope := On;
  Cfg := FScope;
  if On then
  begin
    Cfg.Sweep := swAUTO;
    if Cfg.Tb > XY_TB_MAX then Cfg.Tb := XY_TB_MAX;
  end;
  FLock.Release;
  if ChangedScope then PatchScope(Cfg) else NotifyUI;
end;

procedure TDeviceController.SetXyStyle(St: TXyStyle);
begin
  FLock.Acquire; FXyStyle := St; FLock.Release; NotifyUI;
end;

procedure TDeviceController.SetFft(On: Boolean);
begin
  FLock.Acquire; FFftOn := On; if not On then FFftFrame.Valid := False; FLock.Release; NotifyUI;
end;

procedure TDeviceController.SetFftOpts(Win: TFftWindow; Scale: TFftScale; Src: Integer; Span: TFftSpan; Markers: Boolean);
begin
  FLock.Acquire;
  FFftWin := Win; FFftScale := Scale; FFftSrc := Src; FFftSpan := Span; FFftMarkers := Markers;
  FLock.Release;
  NotifyUI;
end;

procedure TDeviceController.SetMeasPicks(const Picks: TStringArray);
begin
  FLock.Acquire; FScopeMeasPicks := Copy(Picks); FLock.Release; NotifyUI;
end;

procedure TDeviceController.PatchDec(const NewDec: TDecSetup);
begin
  FLock.Acquire;
  FDecSetup := NewDec;
  FDecLocalAt := GetTickCount64;
  if FLinkState = lsConnected then
  begin
    if not FFlushPending[3] then FFlushDueAt[3] := FDecLocalAt + 60;
    FFlushPending[3] := True;
  end;
  FLock.Release;
  NotifyUI;
end;

procedure TDeviceController.ExportDecCsv(const FilePath: string);
var
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    FLock.Acquire;
    if FDecoder.Table.Valid then SL.Text := FDecoder.Table.Csv;
    FLock.Release;
    if SL.Text <> '' then SL.SaveToFile(FilePath);
  finally
    SL.Free;
  end;
end;

procedure TDeviceController.PatchGen(const NewGen: TGenCfg);
begin
  FLock.Acquire;
  FGen := NewGen;
  FGenLocalAt := GetTickCount64;
  if FLinkState = lsConnected then
  begin
    if not FFlushPending[2] then FFlushDueAt[2] := FGenLocalAt + 60;
    FFlushPending[2] := True;
  end;
  FLock.Release;
  NotifyUI;
end;

procedure TDeviceController.PatchBode(const NewBode: TBodeCfg);
begin
  FLock.Acquire;
  FBode.StartHz := NewBode.StartHz;
  FBode.StopHz := NewBode.StopHz;
  FBode.Custom := NewBode.Custom;
  FBode.Ppd := NewBode.Ppd;
  FBode.Count := NewBode.Count;
  FLock.Release;
  NotifyUI;
end;

procedure TDeviceController.SetBodeCursors(On: Boolean);
begin
  FLock.Acquire; FBodeCursors := On; FLock.Release; NotifyUI;
end;

procedure TDeviceController.BodeSweepStartAsync;
var
  MaxHz: Double;
  Bad: string;
begin
  FLock.Acquire;
  try
    if not Serves(prDS1052) then begin Fail('Bode needs the scope profile.'); Exit; end;
    if FBode.Running then begin Fail('Bode: a sweep is already running.'); Exit; end;
    if FLease <> '' then begin Fail('Bode: close the Files dialog first.'); Exit; end;
    MaxHz := BodeMaxHz(FModel, FGen.Amp, FIdn.Fw);
    Bad := BodeRangeError(FBode.StartHz, Min(FBode.StopHz, MaxHz));
    if Bad <> '' then begin Fail('Bode: ' + Bad); Exit; end;
  finally
    FLock.Release;
  end;

  StopLoop;
  FLock.Acquire;
  FLease := 'bode';
  FBode.Running := True;
  FBode.Stopping := False;
  FBode.Progress := 0;
  FBode.HasAt := False;
  SetLength(FBode.Points, 0);
  Inc(FLoopId);
  FLoopThread := TLoopThread.Create(Self, FLoopId, 3);
  FLock.Release;
  NotifyUI;
end;

procedure TDeviceController.BodeSweepStop;
begin
  FLock.Acquire; FBode.Stopping := True; FLock.Release; NotifyUI;
end;

procedure TDeviceController.ExportBodeCsv(const FilePath: string);
var
  SL: TStringList;
  Pts: TBodePtArray;
  Unwrapped: TDoubleArray;
  PhIn: array of Double;
  I: Integer;
begin
  FLock.Acquire;
  Pts := Copy(FBode.Points);
  FLock.Release;
  if Length(Pts) = 0 then Exit;
  SetLength(PhIn, Length(Pts));
  for I := 0 to High(Pts) do PhIn[I] := Pts[I].Ph;
  Unwrapped := UnwrapPhase(PhIn);
  SL := TStringList.Create;
  try
    SL.Add('frequency_hz,gain_db,phase_deg');
    for I := 0 to High(Pts) do
      SL.Add(Format('%s,%s,%s', [
        FloatToStrF(Pts[I].F, ffGeneral, 6, 0, InvariantFS),
        FloatToStrF(Pts[I].Db, ffFixed, 8, 3, InvariantFS),
        FloatToStrF(Unwrapped[I], ffFixed, 8, 2, InvariantFS)
      ]));
    SL.SaveToFile(FilePath);
  finally
    SL.Free;
  end;
end;

function TDeviceController.DecimateRecording(X0, X1: Double; Cols: Integer): TRecTrace;
begin
  FLock.Acquire;
  try
    Result := FDmmRec.Decimate(X0, X1, Cols);
  finally
    FLock.Release;
  end;
end;

function TDeviceController.GetRecordingBounds(out FirstT, LastT, Coulombs: Double; out ValidCount: Integer): Boolean;
begin
  FLock.Acquire;
  try
    Result := FDmmRec.HasData;
    FirstT := FDmmRec.FirstTime;
    LastT := FDmmRec.LastTime;
    Coulombs := FDmmRec.Coulombs;
    ValidCount := FDmmRec.Valid;
  finally
    FLock.Release;
  end;
end;

function TDeviceController.GetDmmStatsCopy(Dest: TDmmStats): Boolean;
begin
  FLock.Acquire;
  try
    Dest.AssignFrom(FDmmStats);
    Result := Dest.Run.N > 0;
  finally
    FLock.Release;
  end;
end;

procedure TDeviceController.GetScopeFramesCopy(out LiveFrames: TFrameArray; out Ref0, Ref1, FftFr: TFrame);
begin
  FLock.Acquire;
  try
    LiveFrames := Copy(FFrames);
    Ref0 := FRefs[0];
    Ref1 := FRefs[1];
    FftFr := FFftFrame;
  finally
    FLock.Release;
  end;
end;

procedure TDeviceController.TakePendingExport(out Name: string; out Data: TBytes);
begin
  FLock.Acquire;
  Name := FPendingExportName;
  Data := FPendingExportBytes;
  FPendingExportName := '';
  FPendingExportBytes := nil;
  FLock.Release;
end;

procedure TDeviceController.TakePendingShot(out BmpData: TBytes);
begin
  FLock.Acquire;
  BmpData := FPendingShotBmp;
  FPendingShotBmp := nil;
  FLock.Release;
end;

procedure TDeviceController.TakePendingFilesList(out Files: TDeviceFileArray; out Skipped: Integer; out ErrMsg: string);
begin
  FLock.Acquire;
  Files := FPendingFiles;
  Skipped := FPendingFilesSkipped;
  ErrMsg := FPendingFilesErr;
  FPendingFiles := nil;
  FLock.Release;
end;

procedure TDeviceController.TakePendingFileData(out Name: string; out Data: TBytes; out ErrMsg: string);
begin
  FLock.Acquire;
  Name := FPendingFileName;
  Data := FPendingFileBytes;
  ErrMsg := FPendingFileErr;
  FPendingFileName := '';
  FPendingFileBytes := nil;
  FLock.Release;
end;

end.
