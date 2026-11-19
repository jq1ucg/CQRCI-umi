unit uRigControl;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Process, ExtCtrls, lNetComponents, lnet, Forms, strutils, DateUtils, Math;

const
    StartupPoll = 100;  //polling ms during rig init (replaces user value during int)

type TRigMode =  record
    mode : String[10];
    pass : integer;   //this can not be word as rigctld uses "-1"="keep as is" IntToStr gives 65535 for word with -1
    raw  : String[10];
end;

type TVFO = (VFOA,VFOB);


type
  TExplodeArray = Array of String;


type TRigControl = class
    RigctldConnect : TLTCPComponent;
    rigProcess     : TProcess;
    tmrRigPoll     : TTimer;
  private
    fRigCtldPath   : String;
    fRigCtldArgs   : String;
    fRunRigCtld    : Boolean;
    fMode          : TRigMode;
    fFreq          : Double;
    fFreqPending   : Boolean;   //get_freq reply started, its RPRT not received yet (ok2cqr 599ddc3)
    fFreqOkTick    : QWord;     //GetTickCount64 of the last frequency read from the rig
    fSFreq         : Double;
    fRigPoll       : Word;
    fRigCtldPort   : Word;
    fLastError     : String;
    fRigId         : Word;
    fRigDevice     : String;
    fDebugMode     : Boolean;
    fRigCtldHost   : String;
    fVFO           : TVFO;
    RigCommand     : TStringList;
    fRigSendCWR    : Boolean;
    fRigChkVfo     : Boolean;
    fRXOffset      : Double;
    fTXOffset      : Double;
    fMorse         : boolean;
    fPower         : boolean;
    fPowerON	    : boolean;
    fGetVfo         : boolean;
    fCompoundPoll   : Boolean;
    fVoice          : Boolean;
    fIsNewHamlib    : Boolean;
    fSimpleRig      : Boolean;
    fModelName      : string;
    fGetSplitTX     : Boolean;
    fRigSplitActive : Boolean;
    fPollTimeout    : integer;
    fPollCount      : integer;
    fPollReplyPending : integer;  //【不具合修正】このラウンドで送信し、まだRPRT応答が届いていないコマンド数。0になって初めて次の巡回へ進む
    fNeedsPollAdvance : Boolean;  //【高速化】このラウンドの応答が全部揃った直後、次のタイマTickを待たず即座に次のコマンドを送るためのフラグ
    fPollMinAdvanceMs : Integer;  //【全体最適化①】即時進行(fNeedsPollAdvance)時でも、最低これだけの間隔は空けてから次のコマンドを送る(輻輳回避)
    fUsingMinAdvanceInterval : Boolean;  //【全体最適化①】tmrRigPoll.Intervalを一時的にfPollMinAdvanceMsへ変更中かどうか。次回OnRigPollTimer冒頭でfRigPollへ復帰させる目印
    fPollSuspended    : Boolean;  //polling paused by an external raw CI-V exchange (e.g. RTTY memory keys);
                                   //OnReceivedRigctldConnect must not silently re-arm tmrRigPoll while this is set,
                                   //since a reply to an already in-flight poll can still arrive after we disable the timer
    fPwrPcnt        : String;   //not actually %, but value 0.0 .. 1.0
    fPwrmW          : String;
    fRfPwrMtrWtts   : String;
    fMemRfPwrMtrWtts: String;   //last TX value <>0W of meter
    fGetRFPower     : boolean;
    fMemGetRFP      : boolean;
    fSetRFPower     : boolean;
    fMemSetRFP      : boolean;

    fSetLevel       : boolean;
    fGetLevel       : boolean;
    fSupSetLevels   : String;
    fSupGetLevels   : String;

    fSetFunc        : boolean; //if can set/get func then test "U currVFO ?" supported functions "fSupFuncs"
    fGetFunc        : boolean;
    fSupSetFuncs    : String;
    fSupGetFuncs    : String;

    fSetParam       : boolean;
    fGetParam       : boolean;
    fSupSetParms    : String;
    fSupGetParms   : String;


    fVfoOps         : boolean;
    fSupGetVfoOp    : String;

    fPtt            : String;
    fPttTail        : integer;
    fResponseTimeout: Boolean;
    AllowCommand    : integer; //for command priority
    fRawHoldUntil   : TDateTime; //no command before this time (after a raw "w \" user command), 0 = none
    ErrorRigctldConnect : Boolean;
    ConnectionDone  : Boolean;
    PowerOffIssued  : Boolean;

    RigCmdChannelBusy : Boolean;
    RigCmdChannelMsg  : String;
    TimeOutCounter    : LongInt;
    DumpCapsPending   : boolean; //because it seems that +\dump_caps response may spilt to parts

    //rigctld connection loss / automatic reconnect (build 65)
    fWasInitDone      : Boolean;  //the init sequence has ended at least once on this link: a later loss is recoverable
    fLinkLost         : Boolean;  //connection to rigctld lost after a working session, reconnecting in the background
    fSocketError      : String;   //text of the last socket error / disconnect reported by lNet
    fLossReason       : String;   //why the link was lost (first error of the loss, kept while reconnecting)
    fReconnectTries   : Integer;  //reconnect attempts made since the link was lost
    fReconnectDue     : QWord;    //GetTickCount64 of the next attempt
    tmrReconnect      : TTimer;   //watches the link (500 ms) and drives the reconnect back-off

    function  RigConnected   : Boolean;
    function  GetPollActive  : Boolean;
    function  StartRigctld   : Boolean;
    function  Explode(const cSeparator, vString: String): TExplodeArray;
    function  SendPoll(msg:string):boolean;
    procedure SendPollImmediate(cmd:string);  //【不具合修正】進行中のポーリング応答待ち(AllowCommand)を破壊せず、PTT等を即時送信するためのヘルパー
    procedure InitFinal;

    //Connect is for rig initate and fmv polling
    procedure OnReceivedRigctldConnect(aSocket: TLSocket);
    procedure OnConnectRigctldConnect(aSocket: TLSocket);
    procedure OnErrorRigctldConnect(const msg: string; aSocket: TLSocket);
    procedure OnDisconnectRigctldConnect(aSocket: TLSocket);
    procedure OnRigPollTimer(Sender: TObject);
    procedure OnReconnectTimer(Sender: TObject);
    procedure LinkLostDetected;
    procedure TryReconnect;
    function  GetReconnectIn : Integer;
    procedure SetLinkWatchMs(ms : Integer);
    function  GetLinkWatchMs : Integer;

    procedure HamlibErrors(e:string);
    procedure InitReceive(var Imsg:string;Hit:boolean);
public

    ParmVfoChkd : Boolean;
    ParmHasVfo  : integer;
    VfoStr      : String;
    InitDone    : Boolean;

    constructor Create;
    destructor  Destroy; override;

    property DebugMode   : Boolean read fDebugMode write fDebugMode;

    property RigCtldPath : String  read fRigCtldPath write fRigCtldPath;     //path to rigctld binary
    property RigCtldArgs : String  read fRigCtldArgs write fRigCtldArgs;     //rigctld command line arguments
    property RunRigCtld  : Boolean read fRunRigCtld  write fRunRigCtld;      //run rigctld command before connection
    property RigId       : Word    read fRigId       write fRigId;           //hamlib rig id
    property RigDevice   : String  read fRigDevice   write fRigDevice;       //port where is rig connected
    property RigCtldPort : Word    read fRigCtldPort write fRigCtldPort;     // port where rigctld is listening to connecions, default 4532
    property RigCtldHost : String  read fRigCtldHost write fRigCtldHost;     //host where is rigctld running
    property Connected   : Boolean read RigConnected;                        //connect rigctld
    property RigPoll     : Word    read fRigPoll     write fRigPoll;         //poll rate in milliseconds
    property RigSendCWR  : Boolean read fRigSendCWR  write fRigSendCWR;      //send CWR instead of CW
    property SimpleRig   : Boolean read fSimpleRig   write fSimpleRig;       //bypass \dump_caps do just get/set freq and mode
    property RigChkVfo   : Boolean read fRigChkVfo   write fRigChkVfo;       //test if rigctld "--vfo" start parameter is used
    property Morse       : Boolean read fMorse;                              //can rig send CW
    property Voice       : Boolean read fVoice;                              //can rig launch voice memories
    property IsNewHamlib : Boolean read fIsNewHamlib;                        //Is Hamlib version date higer than 2023-06-01
                                                                             //not used internally, but can give info out
    property ModelName   : string  read fModelName;                          //rig model
    property Power       : Boolean read fPower;                              //can rig switch power
    property PowerON     : Boolean write fPowerON;                           //may rig switch power on at start
    property CanGetVfo   : Boolean read fGetVfo;                             //can rig show vfo (many Icoms can not)
    property LastError   : String  read fLastError;                          //last error during operation
    property RXOffset    : Double  read fRXOffset     write fRXOffset;       //RX offset for transvertor in MHz
    property TXOffset    : Double  read fTXOffset     write fTXOffset;       //TX offset for transvertor in MHz
    property GetSplitTX  : Boolean read fGetSplitTX   write  fGetSplitTX;    //TX freq from split vfo
    property RigSplitActive : Boolean read fRigSplitActive;

    property GetRFPower  : boolean read fGetRFPower   write fGetRFPower;     //Can get RFpower
    property SetRFPower  : boolean read fSetRFPower   write fSetRFPower;     //Can set RFpower
    property MemGetRFP   : boolean read fMemGetRFP;                          //Memory what rig said
    property MemSetRFP   : boolean read fMemSetRFP;                          //Memory what rig said
    property RfPwrMtrWtts : String read fRfPwrMtrWtts;
    property MemRfPwrMtrWtts : String read fMemRfPwrMtrWtts;                 //last TX value of meter.

    property SetFunc     : boolean read fSetFunc;                            //Can set
    property GetFunc     : boolean read fGetFunc;                            //can get functions
    property SupSetFuncs : String  read fSupSetFuncs;                        //list of supported functions set
    property SupGetFuncs : String  read fSupGetFuncs;                        //list of supported functions set
    property SetLevel    : boolean read fSetLevel;                           //Can set
    property GetLevel    : boolean read fGetLevel;                           //can get Levels
    property SupSetLevels: String  read fSupSetLevels;                       //list of supported Levels set
    property SupGetLevels: String  read fSupGetLevels;                       //list of supported Levels get
    property SetParam    : boolean read fSetParam;                           //Can set Param Note: rigctld bug: \dump_caps talk about 'param' commands are 'parm'
    property GetParam    : boolean read fGetParam;                           //can get Param
    property SupSetParms : String  read fSupSetLevels;                       //list of supported Parm set
    property SupGetParms : String  read fSupGetLevels;                       //list of supported Parm get
    property SupGetVfoOp : String  read fSupGetVfoOp;                        //list of supported  VFO operations
    property Ptt         : String  read fPtt;                                //PTT state;

    property PwrPcnt     :  String read fPwrPcnt write fPwrPcnt;             //Set/Get the amount of Power level in %
    property PwrmW       :  String read fPwrmW   write fPwrmW;               //Mode-band related milliWatts for  Power level in %

    property ResponseTimeout : Boolean read fResponseTimeout;
    property LinkLost    : Boolean read fLinkLost;                                //rigctld connection lost, reconnecting in the background
    property SocketError : String  read fSocketError;                            //real text of the last socket error / disconnect
    property LossReason  : String  read fLossReason;                             //what made the link to rigctld drop
    property ReconnectIn : Integer read GetReconnectIn;                          //seconds until the next reconnect attempt (0 = connecting now)
    property ReconnectTries : Integer read fReconnectTries;
    property LinkWatchMs : Integer read GetLinkWatchMs write SetLinkWatchMs;    //link check interval in ms (200..60000, default 1000)
    property CompoundPoll: Boolean read fCompoundPoll  write  fCompoundPoll; //Char to use between compound commands.
                                                                             //Default is space, can be also LineEnding that breaks compound
    property PollTimeout : integer read fPollTimeout write fPolltimeout;     //Poll timeout in poll rounds (PollTimeout X RigPoll = timeout in milliseconds)
    property PollCount   : integer read fPollCount;                         //Remaining poll rounds before ResponseTimeout. = PollTimeout when healthy, decreasing while retrying.
    property PollActive  : Boolean read GetPollActive;                      //true if the poll timer is currently scheduling rounds (for save/restore around SuspendPolling)

    procedure SuspendPolling;                //stop scheduling further poll rounds; safe to call repeatedly
    procedure ResumePolling(WasActive : Boolean); //undo SuspendPolling; only re-arms the timer if WasActive

    function  GetCurrVFO  : TVFO;
    function  GetModePass : TRigMode;
    function  GetPassOnly : integer;
    function  GetModeOnly : String;
    function  GetFreqHz   : Double;
    function  GetFreqKHz  : Double;
    function  GetFreqMHz  : Double;
    function  GetSplitTXFreqMHz  : Double;
    function  GetModePass(vfo : TVFO) : TRigMode;  overload;
    function  GetModeOnly(vfo : TVFO) : String; overload;
    function  GetFreqHz(vfo : TVFO)   : Double; overload;
    function  GetFreqKHz(vfo : TVFO)  : Double; overload;
    function  GetFreqMHz(vfo : TVFO)  : Double; overload;
    function  GetRawMode : String;
    function  GetPowerPercent: integer;
    function  GetPowermW : integer;

    procedure SetCurrVFO(vfo : TVFO);
    procedure SetModePass(mode : TRigMode);
    procedure SetFreqKHz(freq : Double);
    procedure SetSplit(up:integer);
    procedure DisableSplit;  //this is disable XIT
    procedure ClearXit;
    procedure ClearRit;
    procedure DisableRit;
    procedure Restart;
    procedure PwrOn;
    procedure PwrOff;
    procedure PwrStBy;
    procedure PttOn;
    procedure PttOff;
    procedure SendVoice(VMem:String);
    procedure StopVoice;
    procedure UsrCmd(cmd:String);
    procedure SetPowerPercent(p:integer);
    procedure SetTuner;
    procedure ReSetTuner;
    procedure Tune;
end;

implementation

const
  C_FREQ_HOLD_POLLS = 3; //poll intervals without a frequency before a get_freq failure clears it
  C_RECONNECT_WATCH_MS = 1000;  //default: how often the link to rigctld is checked (Preferences > TRX control > Link check)
  C_RECONNECT_MAX_MS   = 60000; //longest wait between two reconnect attempts

constructor TRigControl.Create;
begin
  RigCommand           := TStringList.Create;
  RigCommand.Sorted    :=False;
  fDebugMode           := False;
  if fDebugMode then Writeln('In create');
  fRigCtldHost         := 'localhost';
  fRigCtldPort         := 4532;
  fRigPoll             := 500;   //Check relationship to fPollTimeout
  fRunRigCtld          := True;
  RigctldConnect       := TLTCPComponent.Create(nil);
  rigProcess           := TProcess.Create(nil);
  tmrRigPoll           := TTimer.Create(nil);
  tmrRigPoll.Enabled   := False;
  VfoStr               := ''; //defaults to non-"--vfo" (legacy) mode
  fPowerON             := false;  //we do this via rigctld startup parameter autopower_on
  fIsNewHamlib         := false;
  fPower               := false;
  fGetVfo              := false;
  fGetFunc             := false;
  fSetFunc             := false;
  fGetLevel            := false;
  fSetLevel            := false;
  fGetParam             := false;
  fSetParam             := false;
  fVfoOps              := false;
  fMorse               := false;
  fVoice               := false;
  fGetRFPower          := false;
  fSetRFPower          := false;
  fGetSplitTX          := false;  //poll rig polls also split TX vfo
  PowerOffIssued       := false;
  fCompoundPoll        := True;
  fPollTimeout         := 15;  //max count of false responses when polled. Set_power ON is critical. Must be big enough to allow rig wake up.
  fPollCount           := fPollTimeout;
  fPollReplyPending    := 0;   //【不具合修正】初期値。実際の期待値は各コマンド送信時に設定される
  fNeedsPollAdvance    := false;
  fPollMinAdvanceMs    := 200;  //【全体最適化①】既定200ms(旧80ms)。WSJT-X等rigctld相乗り時のCPU負荷軽減のため引き上げ
  fUsingMinAdvanceInterval := false;
  fRigSplitActive      := False;
  fSimpleRig           := false; //simple rig knows just set/get frequency and mode (bypas startup \dump_caps)

  fSupSetFuncs         := '';
  fSupGetFuncs         := '';
  fSupSetLevels        := '';
  fSupGetLevels        := '';
  fSupSetParms         := '';
  fSupGetParms         := '';
  fSupGetVfoOp         := '';
  fRfPwrMtrWtts        := '';
  fMemRfPwrMtrWtts     := '0';
  fPtt                 := '';
  fPttTail             := 0;
  fPollSuspended       := false;
  fWasInitDone         := false;
  fLinkLost            := false;
  fSocketError         := '';
  fLossReason          := '';
  fReconnectTries      := 0;
  fReconnectDue        := 0;
  tmrReconnect         := TTimer.Create(nil);
  tmrReconnect.Enabled := False;
  tmrReconnect.Interval:= C_RECONNECT_WATCH_MS;
  tmrReconnect.OnTimer := @OnReconnectTimer;
  tmrRigPoll.OnTimer       := @OnRigPollTimer;
  RigctldConnect.OnReceive := @OnReceivedRigctldConnect;
  RigctldConnect.OnConnect := @OnConnectRigctldConnect;
  RigctldConnect.OnError   := @OnErrorRigctldConnect;
  RigctldConnect.OnDisconnect := @OnDisconnectRigctldConnect;
end;

function TRigControl.GetPollActive : Boolean;
begin
  Result := tmrRigPoll.Enabled or fNeedsPollAdvance
end;

// Stops the poll timer from scheduling further rounds AND stops
// OnReceivedRigctldConnect from silently re-arming it when a reply to an
// already in-flight poll arrives (see the fPollSuspended guard there).
// Use around a raw CI-V exchange that must not race with the +f/+m
// status poll on the same rigctld daemon/physical CI-V bus.
procedure TRigControl.SuspendPolling;
begin
  fPollSuspended     := True;
  tmrRigPoll.Enabled := False
end;

procedure TRigControl.ResumePolling(WasActive : Boolean);
begin
  fPollSuspended := False;
  if not WasActive then exit;
  if fNeedsPollAdvance then
  begin
    fNeedsPollAdvance        := False;
    fUsingMinAdvanceInterval := True;
    tmrRigPoll.Interval      := fPollMinAdvanceMs;
    tmrRigPoll.Enabled       := True
  end
  else
    tmrRigPoll.Enabled := True
end;

function TRigControl.StartRigctld : Boolean;
var
   index     : integer;
   paramList : TStringList;
begin

  if fDebugMode then Writeln('Starting RigCtld ...');

  rigProcess.Executable := fRigCtldPath;
  index:=0;
  paramList := TStringList.Create;
  paramList.Delimiter := ' ';
  if (pos('AUTO_POWER',UpperCase(RigCtldArgs))=0) and (RigId>10) then  //only true rigs can do auto_power_on,
                                                                     //if user sets extra parameter AUTO_POWER=1 for
                                                                     //rig models < 10 it is on his responsible
    begin
    if fPowerON then RigCtldArgs:= RigCtldArgs+' -C auto_power_on=1';
          //2023-08-02 auto_power on is not any more default "1" and it should stay so (by W9MDB)
          //so we need just set it "1" if user wants, otherwise no parameter added. This should help old Hamlibs
          //that claim auto_power is wrong parameter and refuse to start.
          //If there are Hamlibs that defaut to "1" user must set "Extra command line parameters" as
          //-C auto_power_on=0
      //else RigCtldArgs:= RigCtldArgs+' -C auto_power_on=0';
    end;
  paramList.DelimitedText := RigCtldArgs;
  rigProcess.Parameters.Clear;
  while index < paramList.Count do
  begin
    rigProcess.Parameters.Add(paramList[index]);
    inc(index);
  end;
  paramList.Free;
  if fDebugMode then Writeln('rigProcess.Executable: ',rigProcess.Executable,LineEnding,'Parameters:',LineEnding,rigProcess.Parameters.Text);

  try
    rigProcess.Execute;
    sleep(1500);
    if not rigProcess.Active then
    begin
      Result := False;
      exit
    end
  except
    on E : Exception do
    begin
      if fDebugMode then
        Writeln('Starting rigctld E: ',E.Message);
      fLastError := E.Message;
      Result     := False;
      exit
    end
  end;
  Result := True
end;

function TRigControl.RigConnected  : Boolean;
const
  ERR_MSG = 'Could not connect to rigctld';
var
 RetryCount    : integer;
 Connection2Done: boolean;

begin
  if fDebugMode then
  begin
    Writeln('');
    Writeln('Settings:');
    Writeln('-----------------------------------------------------');
    Writeln('RigCtldPath:',RigCtldPath);
    Writeln('RigCtldArgs:',RigCtldArgs);
    Writeln('RunRigCtld: ',RunRigCtld);
    Writeln('RigDevice:  ',RigDevice);
    Writeln('RigCtldPort:',RigCtldPort);
    Writeln('RigCtldHost:',RigCtldHost);
    Writeln('RigPoll:    ',RigPoll);
    Writeln('RigSendCWR: ',RigSendCWR);
    Writeln('RigChkVfo   ',RigChkVfo);
    Writeln('RigId:      ',RigId);
    Writeln('')
  end;

  if fRunRigCtld then
   begin
    if not StartRigctld then
      begin
        if fDebugMode then Writeln('rigctld failed to start!');
        Result := False;
        exit
      end
     else
      if fDebugMode then Writeln('rigctld started!');
   end
  else
    if fDebugMode then Writeln('Not started rigctld process. (Run is set FALSE)');


  RigctldConnect.Host := fRigCtldHost;
  RigctldConnect.Port := fRigCtldPort;
  RetryCount          := 1;
  ErrorRigctldConnect := False;
  ConnectionDone      := False;
  InitDone            :=false;
  fResponseTimeout    :=false;
  fWasInitDone        :=false;   //a (re)start through here is handled by the caller, not by the auto reconnect
  fLinkLost           :=false;
  fSocketError        :='';
  tmrReconnect.Enabled:=false;

  if ( RigctldConnect.Connect(fRigCtldHost,fRigCtldPort) and (fRigCtldHost<>'') ) then
   Begin
     repeat
         begin
            if fDebugMode then
                          Writeln('Waiting for rigctld Poll ',RetryCount,' @ ',fRigCtldHost,':',fRigCtldPort);
            if  ErrorRigctldConnect then
                Begin
                  ErrorRigctldConnect := False;
                  RigctldConnect.Connect(fRigCtldHost,fRigCtldPort);
                end;
            inc(RetryCount);
            sleep(1000);
            Application.ProcessMessages;
          end;
     until (ConnectionDone or (Retrycount > 10)) ;

     if ConnectionDone then
      Begin
       if fDebugMode then
                     Writeln('Connected to rigctld Poll (RigConnected)');
       result := True
      end
    else
      begin
       if fDebugMode then
                     Writeln('RETRY ERROR: *NOT* connected to rigctld Poll @ ',fRigCtldHost,':',fRigCtldPort);
       fLastError := ERR_MSG;
       Result     := False
      end;
    end
  else
   begin
    if fDebugMode then
                  Writeln('SETTINGS ERROR: *NOT* connected to rigctld @ ',fRigCtldHost,':',fRigCtldPort);
    fLastError := ERR_MSG;
    Result     := False
   end;

end;


procedure TRigControl.SetCurrVFO(vfo : TVFO);
begin
  case vfo of
    VFOA : RigCommand.Add('V VFOA');
    VFOB : RigCommand.Add('V VFOB');
  end; //case
  //【不具合修正】以前はここでAllowcommand:=1を無条件に上書きしており、ポーリング応答待ち中
  //(AllowCommand=-1)や初期化シーケンス中に割り込むと状態が壊れる不具合があった。
  //RigCommand.Addでキューに積むだけにし、実際の送信はポーリング側の自然な巡回
  //(現在のラウンドの応答が揃った時点でAllowCommand:=1になる、既存のRPRTハンドラ)に任せる。
end;

procedure TRigControl.SetModePass(mode : TRigMode);
begin
  if (mode.mode='CW') and fRigSendCWR then
    mode.mode := 'CWR';
  RigCommand.Add('+\set_mode'+VfoStr+' '+mode.mode+' '+IntToStr(mode.pass));
end;

procedure TRigControl.SetFreqKHz(freq : Double);
begin
  RigCommand.Add('+\set_freq'+VfoStr+' '+FloatToStr(freq*1000-TXOffset*1000000));
end;
procedure TRigControl.SetTuner;
begin
  if not (fSetFunc and (Pos('TUNER', fSupSetFuncs)>0)) then exit;
  RigCommand.Add('+\set_func'+VfoStr+' TUNER 1');
end;

procedure TRigControl.ReSetTuner;
begin
  if not (fSetFunc and (Pos('TUNER', fSupSetFuncs)>0)) then exit;
  RigCommand.Add('+\set_func'+VfoStr+' TUNER 0');
end;
procedure TRigControl.Tune;
begin
  if not (fVfoOps and (Pos('TUNE', fSupGetVfoOp)>0)) then exit;
  RigCommand.Add('+\vfo_op'+VfoStr+' TUNE');
end;
procedure TRigControl.ClearRit;
begin
  if not (fSetFunc and (Pos('RIT', fSupSetFuncs)>0)) then exit;
  RigCommand.Add('+\set_rit'+VfoStr+' 0');
end;
procedure TRigControl.DisableRit;
Begin
  if not (fSetFunc and (Pos('RIT', fSupSetFuncs)>0)) then exit;
  RigCommand.Add('+\set_func'+VfoStr+' RIT 0');
end;
procedure TRigControl.SetSplit(up:integer);
Begin
  if not (fSetFunc and (Pos('XIT', fSupSetFuncs)>0)) then exit;
  RigCommand.Add('+\set_xit'+VfoStr+' '+IntToStr(up));
  RigCommand.Add( '+\set_func'+VfoStr+' XIT 1');
end;
procedure TRigControl.ClearXit;
begin
 if not (fSetFunc and (Pos('XIT', fSupSetFuncs)>0)) then exit;
 RigCommand.Add('+\set_xit'+VfoStr+' 0');
end;
procedure TRigControl.DisableSplit;
Begin
 if not (fSetFunc and (Pos('XIT', fSupSetFuncs)>0)) then exit;
 RigCommand.Add('+\set_func'+VfoStr+' XIT 0');
end;
procedure TRigControl.PttOn;
begin
  //【不具合修正】ポーリング応答待ち中の状態を壊さないよう、キュー経由ではなく即時送信する
  SendPollImmediate('+\set_ptt'+VfoStr+' 1');
end;
procedure TRigControl.PttOff;
begin
  SendPollImmediate('+\set_ptt'+VfoStr+' 0');
end;
procedure TRigControl.SendVoice(Vmem:String);
begin
  if not fVoice then exit;
  RigCommand.Add('+\send_voice_mem '+Vmem);
end;
procedure TRigControl.StopVoice;
begin
  if not fVoice then exit;
  RigCommand.Add('+\stop_voice_mem');
end;
procedure TRigControl.PwrOn;
begin
  if not fPower then exit;
  RigCommand.Add('+\set_powerstat 1');
  //【設計判断】PwrOn/PwrOff/PwrStByは他の設定コマンドと異なり、AllowCommand:=1の強制を維持する。
  //理由: set_powerstatの応答は"SET_POWERSTAT:"専用ハンドラで早期Exitする特殊経路であり、
  //fPollReplyPendingによる通常のRPRTカウント方式に参加しない。また、直前に電源OFF確認で
  //AllowCommand:=-2(ポーリング永久停止)になっている場合、ここで1に上書きしない限り、
  //キューに積んだset_powerstat 1が永久に送信されない(-2のままではcase 1へ進めないため)。
  //電源ON操作は稀な単発操作であり、進行中ポーリングとの衝突リスクはPTT等より十分小さいと判断。
  AllowCommand:=1;
  PowerOffIssued:=false;
  tmrRigPoll.Enabled:=true;
end;
procedure TRigControl.PwrOff;
begin
  if not fPower then exit;
  RigCommand.Add('+\set_powerstat 0');
  AllowCommand:=1;  //【設計判断】PwrOnと同様の理由でAllowCommand:=1の強制を維持
  PowerOffIssued:=true;
end;
procedure TRigControl.PwrStBy;
begin
   if not fPower then exit;
   RigCommand.Add('+\set_powerstat 2');
   AllowCommand:=1;  //【設計判断】PwrOnと同様の理由でAllowCommand:=1の強制を維持
   PowerOffIssued:=true;
end;
procedure TRigControl.UsrCmd(cmd:String);
begin
  if (cmd<>'') then RigCommand.Add(cmd);
end;

procedure TRigControl.SetPowerPercent(p:integer);
var
   s:String;
begin
  if not fSetRFPower then exit;
  case p of
     0:   s:='0';
     100: s:='1';
   else
    s:='0.'+IntToStr(p)+'66';
  end;
  RigCommand.Add('+\set_level'+VfoStr+' RFPOWER '+s);
end;

function TRigControl.GetCurrVFO  : TVFO;
begin
  result := fVFO
end;

function TRigControl.GetModePass : TRigMode;
begin
  result := fMode
end;
function TRigControl.GetRawMode : String;
begin
  Result := fMode.raw
end;
function TRigControl.GetModeOnly : String;
begin
  result := fMode.mode
end;
function TRigControl.GetPassOnly : integer;
begin
  result := fMode.pass
end;

function TRigControl.GetFreqHz : Double;
begin
  result := fFreq + fRXOffset*1000000;
end;

function TRigControl.GetFreqKHz : Double;
begin
  result := (fFreq + fRXOffset*1000000) / 1000
end;

function TRigControl.GetFreqMHz : Double;
begin
  result := (fFreq + fRXOffset*1000000) / 1000000
end;

function TRigControl.GetSplitTXFreqMHz : Double;
begin
  result := fSFreq / 1000000
end;

function  TRigControl.GetPowerPercent: integer;
var
   p:integer;
Begin
    if TryStrToInt(fPwrPcnt,p) then
     Result:=p
    else
     Result:=-1;
end;
function  TRigControl.GetPowermW : integer;
var
 f:string;
 r:integer;
begin
   if not fGetRFPower then exit;
   if TryStrToInt(fPwrmW,r) then
      Result:=r
    else
      Result:=-1;
end;

function TRigControl.GetModePass(vfo : TVFO) : TRigMode;
var
  old_vfo : TVFO;
begin
  if fVFO <> vfo then
  begin
    old_vfo := fVFO;
    SetCurrVFO(vfo);
    Sleep(fRigPoll*2);
    result := fMode;
    SetCurrVFO(old_vfo)
  end;
  result := fMode
end;

function TRigControl.GetModeOnly(vfo : TVFO) : String;
var
  old_vfo : TVFO;
begin
  if fVFO <> vfo then
  begin
    old_vfo := fVFO;
    SetCurrVFO(vfo);
    Sleep(fRigPoll*2);
    result := fMode.mode;
    SetCurrVFO(old_vfo)
  end;
  result := fMode.mode
end;

function TRigControl.GetFreqHz(vfo : TVFO)   : Double;
var
  old_vfo : TVFO;
begin
  if fVFO <> vfo then
  begin
    old_vfo := fVFO;
    SetCurrVFO(vfo);
    Sleep(fRigPoll*2);
    result := fFreq;
    SetCurrVFO(old_vfo)
  end;
  result := fFreq
end;

function TRigControl.GetFreqKHz(vfo : TVFO)  : Double;
var
  old_vfo : TVFO;
begin
  if fVFO <> vfo then
  begin
    old_vfo := fVFO;
    SetCurrVFO(vfo);
    Sleep(fRigPoll*2);
    result := fFreq/1000;
    SetCurrVFO(old_vfo)
  end;
  result := fFreq
end;

function TRigControl.GetFreqMHz(vfo : TVFO)  : Double;
var
  old_vfo : TVFO;
begin
  if fVFO <> vfo then
  begin
    old_vfo := fVFO;
    SetCurrVFO(vfo);
    Sleep(fRigPoll*2);
    result := fFreq/1000000;
    SetCurrVFO(old_vfo)
  end;
  result := fFreq
end;


procedure TRigControl.OnReceivedRigctldConnect(aSocket: TLSocket);
var
  msg,
  Imsg : String;
  a,b : TExplodeArray;
  i   : Integer;
  f   : Double;
  Hit : boolean;
  tmp : string;
  MaxArg : integer;
begin
  msg:='';
  Hit:=false;
  while (( aSocket.GetMessage(msg) > 0 ) and (not fResponseTimeout)) do
  begin
    msg := StringReplace(upcase(trim(msg)),#$09,' ',[rfReplaceAll]); //note the char case upper for now on! Remove TABs
    Imsg:=StringReplace(msg,LineEnding,'|',[rfReplaceAll]);
    if fDebugMode then
         Writeln('Msg from rig:',Imsg);

    if not InitDone then
                    InitReceive(Imsg,Hit)
    else

     Begin   //other than init
        a := Explode(LineEnding,msg);
        MaxArg:=Length(a)-1;

        for i:=0 to MaxArg do     //this handles received message line by line
        begin
          Hit:=false;
          if fDebugMode then
             Writeln('a['+IntToStr(i)+']:',a[i]);
          if a[i]='' then Continue;


          //we send all commands with '+' prefix that makes receiving sort lot easier
          b:= Explode(' ', a[i]);

          if (( not Hit ) and (pos('RFPOWER_METER_',a[i])>0) and (i+2 <= MaxArg)) then //must check that array a[] has i+2 members
            if (pos('RPRT 0',a[i+2])>0) then
             Begin
              Hit:=true;
              fRfPwrMtrWtts:= trim(a[i+1]);
              if (fRfPwrMtrWtts<>'0') and (fRfPwrMtrWtts<>'') then
                                                 // fMemRfPwrMtrWtts:= floattostr((strtofloat(fMemRfPwrMtrWtts)+ strtofloat(fRfPwrMtrWtts))/2);   //average of two
               if strtofloat(fRfPwrMtrWtts)>strtofloat(fMemRfPwrMtrWtts) then
                                                                       fMemRfPwrMtrWtts:=fRfPwrMtrWtts;      //peak value
             end;

           if (( not Hit ) and (pos('RFPOWER',a[i])>0) and (pos('RFPOWER_MET',a[i])=0) and (i+2 <= MaxArg)) then //must check that array a[] has i+2 members
             if (pos('RPRT 0',a[i+2])>0) then
              Begin
               Hit:=true;
               fPwrPcnt:= a[i+1];
              end;

           if (( not Hit ) and (pos('POWER MW:',a[i])>0) and (i+1 <= MaxArg)) then
            if(pos('RPRT 0',a[i+1])>0) then
             Begin
              Hit:=true;
              fPwrmW:=b[2];
             end;

           if (( not Hit ) and (pos('SET_POWERSTAT:',a[i])>0)) then
           Begin
             Hit:=true;
             if pos('1',a[i])>0 then //line may have 'STAT: 1' or 'STAT: CURRVFO 1'
              Begin
                if fDebugMode then Writeln('Power on, start polling');
                OnConnectRigctldConnect(nil); //simulate tcp just connected
                Exit;
              end
             else
              Begin
                if fDebugMode then Writeln('Power off, stop poll decode (-2)');
                AllowCommand:=-2; //there is no timeout for this
                Exit;
              end;
           end;

          if ( not Hit ) then
           Begin
           if b[0]='GET_FREQ:' then
             fFreqPending := true;
           case b[0] of

            'FREQUENCY:'         : Begin
                                     fFreqPending := false;
                                     fFreqOkTick  := GetTickCount64;
                                     if TryStrToFloat(b[1],f) then
                                       Begin
                                         fFReq := f;
                                       end
                                      else
                                       fFReq := 0;
                                      Hit:=true;
                                   end;

            'TX'                   : begin
                                      if (b[1]='FREQUENCY:') then    //get split TX freq
                                       Begin
                                         if TryStrToFloat(b[2],f) then
                                           Begin
                                             fSFReq := f;
                                           end
                                          else
                                           fSFReq := 0;
                                          Hit:=true;
                                       end;

                                       if (b[1]='MODE:')  then   //WFview false rigctld emulating says "TX MODE:"
                                          Begin
                                            b[0]:=b[1];
                                            b[1]:=b[2];
                                          end;
                                     end;

             'SPLIT:'              : Begin
                                       fRigSplitActive:= (b[1] = '1');
                                       //【不具合修正】ここも897行目付近と同じ問題があった。
                                       //直後に続く本来のRPRT行でfPollReplyPendingがカウントダウンされるため、
                                       //ここでAllowCommand:=1を直接セットする必要はない(むしろ有害)。
                                     end;

             'MODE:'               : Begin
                                       fMode.mode  := b[1];
                                       fMode.raw := fMode.mode; //raw is legacy "clean mode only string"
                                       if (fMode.mode = 'USB') or (fMode.mode = 'LSB') then
                                         fMode.mode := 'SSB';
                                       if fMode.mode = 'CWR' then
                                         fMode.mode := 'CW';
                                       Hit:=true;
                                      end;

             'PASSBAND:'           : Begin
                                       if not TryStrToInt(b[1],fMode.pass) then
                                          fMode.Pass:=0;
                                       Hit:=true;
                                      end;


              'VFO:'                : //FT-920 returned VFO as MEM
                                      //Some rigs report VFO as Main,MainA,MainB or Sub,SubA,SubB
                                      //Hamlib dummy has also "None" could it be in some real rigs too?
                                       Begin
                                         b:= Explode(' ', a[i]);
                                         case b[1] of
                                           'VFOA',
                                           'MAIN',
                                           'MAINA',
                                           'SUBA'    :fVFO := VFOA;

                                           'VFOB',
                                           'SUB',
                                           'MAINB',
                                           'SUBB'    :fVFO := VFOB;
                                          else
                                            fVFO := VFOA;
                                         end;
                                         Hit:=true;
                                        end;

              'PTT:'                  : Begin
                                         fPtt:= b[1];
                                         if fPtt='1' then
                                            fPttTail := 3;      //delay to zero RF-meter value
                                         if fPttTail>0 then
                                            dec(fPttTail)
                                          else
                                            fMemRfPwrMtrWtts:='0';
                                        end;

              'RPRT'                  : Begin
                                         //【不具合修正】以前はRPRTを1回受信しただけで無条件にAllowCommand:=1へ
                                         //遷移しており、compound/non-compoundポーリングで複数コマンドをまとめて
                                         //送った場合に「残りの応答がまだ届いていないのに次の巡回を開始してしまう」
                                         //不具合があった(dump_capsが分割応答することを示すDumpCapsPendingの
                                         //既存コメントからも、応答分割は実際に起こりうることが分かっている)。
                                         //送信済みコマンド数(fPollReplyPending)を数え、全部のRPRTが揃うまでは
                                         //待機状態を維持する。
                                           //get_freq failed (rig switched off: -20, or timed out: -5): do not keep the last
                                           //frequency, or it cannot be entered by hand. Only when there was none for a few
                                           //polls, so a single lost reply does not blank it. Time, not a count: with a
                                           //switched off rig one timeout can take seconds (ok2cqr 599ddc3)
                                           if fFreqPending and (b[1]<>'0') and
                                              (GetTickCount64 - fFreqOkTick >= C_FREQ_HOLD_POLLS * fRigPoll) then
                                             fFreq := 0;
                                           fFreqPending := false;
                                           HamlibErrors(b[1]);
                                           if fPollReplyPending>0 then
                                              dec(fPollReplyPending);
                                           if fPollReplyPending<=0 then
                                              Begin
                                                AllowCommand:=1; //check pending commands
                                                fNeedsPollAdvance := true;  //【高速化】次のTickを待たず即座に進める
                                              end;
                                        end;
          end; //case
         end   //not Hit
        else  //Hit from first block (RFPOWER_METER/POWER MW等の値行)
         Begin
           //【不具合修正】以前はここで無条件にAllowCommand:=1としており、
           //fPollReplyPendingのカウントを経ずに巡回を先に進めてしまっていた。
           //この行はRPRT自体ではなく値行(2〜1行先に本物のRPRT行が続く)なので、
           //ここでは何もせず、後続でループがそのRPRT行に到達した時点で
           //通常のRPRTハンドラ(fPollReplyPendingのカウントダウン)に処理させる。
         end;
     end; //max arg loop
    if Hit then
             fPollCount :=  fPollTimeout;
   end; //other than init
  end;  //while rcvd

  //【高速化+全体最適化①】このラウンド(定常ポーリング or 初期化シーケンス)の応答が出揃った直後、
  //次のタイマTick(最大fRigPoll ms)を漫然と待つ無駄は解消しつつ、完全な即時送信は行わない。
  //完全な即時送信は連続送信によるリモート回線の輻輳(TRX-NG再発の疑い)を招く恐れがあるため、
  //最低fPollMinAdvanceMs(既定80ms)だけ間隔を空けてから次のコマンドを送る。
  //ResponseTimeout確定時やソケット未接続時は何もしない(OnRigPollTimer側の既存ガードに任せる)。
  if fNeedsPollAdvance and (not fResponseTimeout) and (not fPollSuspended) then
    Begin
      fNeedsPollAdvance := false;
      fUsingMinAdvanceInterval := true;
      tmrRigPoll.Interval := fPollMinAdvanceMs;
      tmrRigPoll.Enabled  := true;

    end;
end;

procedure TRigControl.OnRigPollTimer(Sender: TObject);
var
  cmd     : String;
  i       : Integer;
  f       :integer;
  s       :array[1..5] of string=('','','','','');


begin
 tmrRigPoll.Enabled:=false;
 if fPollSuspended then exit; //defensive: SuspendPolling should already prevent this timer from firing

 //500 ms after a raw "w \" command nothing is sent (the rig may still be busy with the raw bytes)
 if (fRawHoldUntil > 0) and (Now < fRawHoldUntil) then
   Begin
     tmrRigPoll.Interval := Max(20, Round((fRawHoldUntil - Now) * 86400000) + 5);
     fUsingMinAdvanceInterval := true;   //the tick after the hold restores fRigPoll
     tmrRigPoll.Enabled := true;
     Exit
   end;
 fRawHoldUntil := 0;

 //【全体最適化①】直前にfPollMinAdvanceMs(短い一時Interval)で起動された場合は、
 //ここで通常のfRigPoll間隔に復帰させる。この復帰を怠ると、以後のポーリング全体が
 //fPollMinAdvanceMs間隔のまま固定されてしまい、fPollTimeoutが前提とするタイムアウト
 //猶予(fPollTimeout×fRigPoll)が大幅に縮んで誤タイムアウトを誘発する。
 if fUsingMinAdvanceInterval then
   Begin
     fUsingMinAdvanceInterval := false;
     tmrRigPoll.Interval := fRigPoll;
   end;

 if fDebugMode then
               Writeln('Polling - allowcommand:',AllowCommand);

 case AllowCommand of
     -2:  Begin
               Exit; //this disables tmrRigPoll permanently!
          end;
     -1:  Begin
               dec(fPollCount);
               if fPollCount<1 then
                  Begin
                    if fDebugMode then
                                Writeln('Rig/rigctld did not respond to command within timeout!');
                    tmrRigPoll.Enabled  := False;
                    fResponseTimeout := true;
                    Exit;   //【不具合修正】タイムアウト確定時はタイマを無効のまま維持する。
                            //以前は直後の無条件Enabled:=trueで即座に再有効化されてしまい、
                            //意図(ポーリング停止)に反してAllowCommand=-1のままポーリングし続けていた。
                  end;
                if fDebugMode then
                                Writeln('Response waited: ',DateTimeToUnix(now)-TimeOutCounter,'sec');

               tmrRigPoll.Enabled:=true;
               Exit;   //no sending allowed
           end;

     //delay up to 10 timer rounds with this selecting one of numbers
     99:  Begin AllowCommand:=98;  end;
     98:  Begin AllowCommand:=97;  end;
     97:  Begin AllowCommand:=96;  end;
     96:  Begin AllowCommand:=95;  end;
     95:  Begin AllowCommand:=94;  end;
     94:  Begin AllowCommand:=93;  end;
     93:  Begin AllowCommand:=92;  end;
     92:  Begin AllowCommand:=91;  end;
     91:  AllowCommand:=12;

     //high priority (init) commands
     12:  Begin
               cmd:='+\chk_vfo'+LineEnding;
               if fDebugMode then
                     Write(LineEnding+'Rig init sending: '+cmd);
               if not SendPoll(cmd) then
                 begin
                  tmrRigPoll.Enabled:=true;
                  Exit;
                 end;
               AllowCommand:=-1; //waiting for reply
               fPollCount :=  fPollTimeout;
               fPollReplyPending := 1;  //【不具合修正】単発コマンド送信、期待するRPRTは1個
          end;
     11:  Begin
               cmd:='+\dump_caps'+LineEnding;
                if fDebugMode then
                     Write(LineEnding+'Rig init sending: '+cmd);
               if not SendPoll(cmd) then
                 begin
                  tmrRigPoll.Enabled:=true;
                  Exit;
                 end;
               AllowCommand:=-1; //waiting for reply
               fPollCount :=  fPollTimeout;
               fPollReplyPending := 1;  //【不具合修正】単発コマンド送信、期待するRPRTは1個
          end;
     10:  Begin
            if fGetFunc then
             begin
               cmd:=('+\get_func'+VfoStr+' ?'+LineEnding);
               if fDebugMode then
                   Write(LineEnding+'Rig init sending: '+cmd);
               if not SendPoll(cmd) then
                 begin
                  tmrRigPoll.Enabled:=true;
                  Exit;
                 end;
               AllowCommand:=-1; //waiting for reply
               fPollCount :=  fPollTimeout;
               fPollReplyPending := 1;  //【不具合修正】単発コマンド送信、期待するRPRTは1個
             end
            else
               dec(Allowcommand);
          end;
      9:  Begin
           if fSetFunc then
           begin
               cmd:=('+\set_func'+VfoStr+' ?'+LineEnding);
               if fDebugMode then
                   Write(LineEnding+'Rig init sending: '+cmd);
               if not SendPoll(cmd) then
                 begin
                  tmrRigPoll.Enabled:=true;
                  Exit;
                 end;
               AllowCommand:=-1; //waiting for reply
               fPollCount :=  fPollTimeout;
               fPollReplyPending := 1;  //【不具合修正】単発コマンド送信、期待するRPRTは1個
             end
            else
               dec(Allowcommand);
          end;
      8:  Begin
           if  fGetLevel then
            begin
               cmd:=('+\get_level'+VfoStr+' ?'+LineEnding);
               if fDebugMode then
                     Write(LineEnding+'Rig init sending: '+cmd);
               if not SendPoll(cmd) then
                 begin
                  tmrRigPoll.Enabled:=true;
                  Exit;
                 end;
               AllowCommand:=-1; //waiting for reply
               fPollCount :=  fPollTimeout;
               fPollReplyPending := 1;  //【不具合修正】単発コマンド送信、期待するRPRTは1個
            end
            else
               dec(Allowcommand);
          end;
      7:  Begin
           if fSetLevel then
            begin
               cmd:=('+\set_level'+VfoStr+' ?'+LineEnding);
               if fDebugMode then
                     Write(LineEnding+'Rig init sending: '+cmd);
               if not SendPoll(cmd) then
                 begin
                  tmrRigPoll.Enabled:=true;
                  Exit;
                 end;
               AllowCommand:=-1; //waiting for reply
               fPollCount :=  fPollTimeout;
               fPollReplyPending := 1;  //【不具合修正】単発コマンド送信、期待するRPRTは1個
            end
            else
               dec(Allowcommand);
          end;

      6:  Begin
           if  fGetParam then
            begin
               cmd:=('+\get_parm'+' ?'+LineEnding);
               if fDebugMode then
                     Write(LineEnding+'Rig init sending: '+cmd);
               if not SendPoll(cmd) then
                 begin
                  tmrRigPoll.Enabled:=true;
                  Exit;
                 end;
               AllowCommand:=-1; //waiting for reply
               fPollCount :=  fPollTimeout;
               fPollReplyPending := 1;  //【不具合修正】単発コマンド送信、期待するRPRTは1個
            end
            else
               dec(Allowcommand);
          end;
      5:  Begin
           if fSetLevel then
            begin
               cmd:=('+\set_parm'+' ?'+LineEnding);
               if fDebugMode then
                     Write(LineEnding+'Rig init sending: '+cmd);
               if not SendPoll(cmd) then
                 begin
                  tmrRigPoll.Enabled:=true;
                  Exit;
                 end;
               AllowCommand:=-1; //waiting for reply
               fPollCount :=  fPollTimeout;
               fPollReplyPending := 1;  //【不具合修正】単発コマンド送信、期待するRPRTは1個
            end
            else
               dec(Allowcommand);
          end;

      4:  Begin
            if fVfoOps then
             begin
               cmd:=('+\vfo_op'+VfoStr+' ?'+LineEnding);
               if fDebugMode then
                     Write(LineEnding+'Rig init sending: '+cmd);
               if not SendPoll(cmd) then
                 begin
                  tmrRigPoll.Enabled:=true;
                  Exit;
                 end;
               AllowCommand:=-1; //waiting for reply
               fPollCount :=  fPollTimeout;
               fPollReplyPending := 1;  //【不具合修正】単発コマンド送信、期待するRPRTは1個
             end
            else
               dec(Allowcommand);
          end;

      3:  Begin
               if not InitDone then
                               InitFinal;
          end;

      //lower priority commands queue handled here
      1:  Begin
           if (RigCommand.Text<>'') then
              begin
                if fDebugMode then
                     write('Queue has:'+LineEnding,RigCommand.Text);
                 cmd := Trim(RigCommand.Strings[0])+LineEnding;
                  if fDebugMode then
                          Write(LineEnding+'Queue Sending[0]:',cmd);
                 for i:=0 to RigCommand.Count-2 do
                    RigCommand.Exchange(i,i+1);
                  RigCommand.Delete(RigCommand.Count-1);
                  if fDebugMode then
                     write('Queue left:'+LineEnding,RigCommand.Text);
                  if not SendPoll(cmd) then
                                           begin
                                            tmrRigPoll.Enabled:=true;
                                            Exit;
                                           end;
                  AllowCommand:=-1; //wait answer
                  if (pos('set_powerstat 1',cmd)>0) then
                       fPollCount :=  fPollTimeout*10   //give time for rig to wake up
                     else
                       fPollCount :=  fPollTimeout;
               fPollReplyPending := 1;  //【不具合修正】単発コマンド送信、期待するRPRTは1個
               //upstream 040750b: a user command "w \0x.." (raw bytes, default protocol) gets no RPRT from rigctld
               //(hamlib 4.5.5: no answer at all; 5.0 git: only a reply line). Waiting for one ended in TRX-NG.
               //Only the plain "w \" form: "+w \" is answered with RPRT 0 by hamlib 5.0 and is counted as usual.
               //No sleep(500) as upstream (it froze the GUI): the next tick comes at least 500 ms later.
               if (Pos('w \', cmd) = 1) then
                 begin
                   if fDebugMode then
                     Writeln('Raw command "w \": no RPRT expected, next command after 500 ms at the earliest');
                   AllowCommand := 1;
                   fPollReplyPending := 0;
                   //a time, not an interval: a reply line of rigctld re-arms the timer with the short advance
                   //interval, OnRigPollTimer waits until this time has passed
                   fRawHoldUntil := Now + 500 / 86400000
                 end;
               end
            else
              AllowCommand :=0;
          end;

       end;//case

     //polling has lowest prority, do if there is nothing else to do
    if (AllowCommand=0 ) then
     begin
      if   ((not RigctldConnect.Connected)
             or fResponseTimeout )
                           then
                 begin
                  tmrRigPoll.Enabled:=true;
                  Exit;
                 end;

     if  ParmHasVfo=2 then
       begin
         if fGetVfo then
            begin
              s[1]:='+f'+VfoStr;
              s[2]:='+m'+VfoStr;
              s[3]:='+v'+VfoStr;
              if fGetSplitTX then
               Begin
                 s[4]:='+i'+VfoStr;
                 s[5]:='+s'+VfoStr;
               end;
              //cmd := '+f'+VfoStr+' +m'+VfoStr+' +v'+VfoStr+LineEnding //chk this with rigctld v3.1
            end
          else
            begin
              s[1]:='+f'+VfoStr;
              s[2]:='+m'+VfoStr;
              if fGetSplitTX then
               Begin
                 s[3]:='+i'+VfoStr;
                 s[4]:='+s'+VfoStr;
               end;
              //cmd := '+f'+VfoStr+' +m'+VfoStr+LineEnding //do not ask vfo if rig can't
            end
       end
      else
       begin
         if fGetVfo then
            begin
              s[1]:='+f'+VfoStr;
              s[2]:='+m'+VfoStr;
              s[3]:='+v';
              if fGetSplitTX then
               Begin
                 s[4]:='+i'+VfoStr;
                 s[5]:='+s'+VfoStr;
               end;
              //cmd := '+f'+VfoStr+' +m'+VfoStr+' +v'+LineEnding
            end
          else
          begin
              s[1]:='+f'+VfoStr;
              s[2]:='+m'+VfoStr;
              if fGetSplitTX then
               Begin
                 s[3]:='+i'+VfoStr;
                 s[4]:='+s'+VfoStr;
               end;
              //cmd := '+f'+VfoStr+' +m'+VfoStr+LineEnding //do not ask vfo if rig can't
            end
       end;


     //【不具合修正】このラウンドで送るサブコマンド数(=期待するRPRT応答数)を数えておく。
     //compound/non-compoundどちらの経路でも、rigctld/実機側の応答が複数パケットに分割されて
     //届くことがあるため(uRigControl.pas冒頭のDumpCapsPendingのコメント参照)、全部揃うまでは
     //次の巡回(AllowCommand:=1)へ進ませないようにする。
     f := 0;
     while (f<5) and (s[f+1]<>'') do
       inc(f);
     fPollReplyPending := f;

     if fCompoundPoll then
           Begin
            if fDebugMode then
               Write(LineEnding+'Poll Sending:'+trim(s[1]+' '+s[2]+' '+s[3]+' '+s[4]+' '+s[5])+LineEnding);
            if not SendPoll(trim(s[1]+' '+s[2]+' '+s[3]+' '+s[4]+' '+s[5])+LineEnding) then
                 begin
                  tmrRigPoll.Enabled:=true;
                  Exit;
                 end;
           end
          else
            Begin
              for f:=1 to 5 do
                Begin
                  if s[f]<>'' then
                   Begin
                      if fDebugMode then
                            Write(LineEnding+'Poll Sending:'+s[f]+LineEnding);
                      if not SendPoll(s[f]+LineEnding) then
                 begin
                  tmrRigPoll.Enabled:=true;
                  Exit;
                 end;
                   end
                  else
                  break;
                  sleep(2);
                end;
            end;

       if fGetRFPower and fGetLevel then   //if it is possible and allowed by user
           Begin
            rigCommand.Add('+\get_ptt'+VfoStr);  //PTT controls TRXCOntrol Power out display
            if (fPtt='0') and (Pos('RFPOWER ', fSupGetLevels)>0) then
                       rigCommand.Add('+\get_level'+VfoStr+' RFPOWER'+LineEnding);
            if (fPtt='1') and (Pos('RFPOWER_METER_WATTS', fSupGetLevels)>0) then
                       rigCommand.Add('+\get_level'+VfoStr+' RFPOWER_METER_WATTS'+LineEnding);
           end
        else
           fPtt:='';

     AllowCommand:=-1; //waiting for reply
     fPollCount :=  fPollTimeout;

    end;    //end of Allowcommand=0
   tmrRigPoll.Enabled:=true;
end;
procedure TRigControl.OnConnectRigctldConnect(aSocket: TLSocket);
Begin
    tmrRigPoll.Enabled  := False;
    if fDebugMode then
                   Writeln('Connecting to rigctld Poll (OnConnect)');

    ParmHasVfo:=0;   //default: "--vfo" is not used as start parameter
    RigCommand.Clear;
    tmrRigPoll.Interval := StartupPoll; //to speed up init

    if not fSimpleRig then
     begin
       if RigChkVfo then
        Begin
          ParmVfoChkd  :=false;
          InitDone     :=false;
          AllowCommand :=12;  //start with chkvfo
        end
       else
        Begin
          ParmVfoChkd  :=false;
          InitDone     :=false;
          AllowCommand :=11;  //otherwise start with dump caps
        end;
     end;

    ConnectionDone :=true;
    DumpCapsPending:=false;
    if fLinkLost then
     begin
       //reconnected after a loss: the init sequence above runs again and the poll state starts clean
       if fDebugMode then
          Writeln('Reconnected to rigctld after ',fReconnectTries,' attempt(s)');
       fLinkLost            := false;
       fReconnectTries      := 0;
       fSocketError         := '';
       fLossReason          := '';
       fResponseTimeout     := false;
       fPollCount           := fPollTimeout;
       fPollReplyPending    := 0;
       fNeedsPollAdvance    := false;
       fUsingMinAdvanceInterval := false;
     end;

   if SimpleRig then
    Begin
     ParmVfoChkd:=true;
     InitFinal;  //bypass all \dump_caps checking
    end;

    tmrRigPoll.Enabled  := True;



end;
procedure TRigControl.OnErrorRigctldConnect(const msg: string; aSocket: TLSocket);

begin
  ErrorRigctldConnect:= True;
  fSocketError       := msg;   //keep the real text for the status line / dialogs
  if fDebugMode then
                   writeln('Error with rigctld: ' ,msg);
   if (pos('[107]',msg)>0) or (pos('[104]',msg)>0) then
   Begin
     tmrRigPoll.Enabled  := False;
     //lost after a working session: tmrReconnect notices the closed socket and reconnects.
     //before the first init has ended there is nothing to recover: report it as before.
     if not fWasInitDone then
        fResponseTimeout := true;
   end;
end;

procedure TRigControl.OnDisconnectRigctldConnect(aSocket: TLSocket);
begin
  //clean close (FIN) from rigctld, e.g. the service was stopped or restarted
  if fSocketError = '' then
     fSocketError := 'rigctld closed the connection';
  if fDebugMode then
                   writeln('rigctld closed the connection');
end;

function TRigControl.GetLinkWatchMs : Integer;
begin
  Result := tmrReconnect.Interval;
end;

procedure TRigControl.SetLinkWatchMs(ms : Integer);
begin
  if ms < 200 then ms := 200;
  if ms > 60000 then ms := 60000;
  tmrReconnect.Interval := ms;
end;

//seconds until the next reconnect attempt, 0 when an attempt is due/running
function TRigControl.GetReconnectIn : Integer;
var
  t : QWord;
begin
  Result := 0;
  if not fLinkLost then exit;
  t := GetTickCount64;
  if fReconnectDue > t then
     Result := Integer((fReconnectDue - t + 999) div 1000);
end;

//the connection to rigctld is gone after a working session: stop polling (no timeout
//counting, no modal dialog) and let tmrReconnect try again with growing waits
procedure TRigControl.LinkLostDetected;
begin
  if fDebugMode then
     Writeln('Lost connection to rigctld: ',fSocketError);
  tmrRigPoll.Enabled       := False;
  fNeedsPollAdvance        := False;
  fUsingMinAdvanceInterval := False;
  tmrRigPoll.Interval      := fRigPoll;
  RigCommand.Clear;
  fPollCount               := fPollTimeout;
  fPollReplyPending        := 0;
  fFreqPending             := False;
  fLinkLost                := True;
  fReconnectTries          := 0;
  fReconnectDue            := GetTickCount64;  //first attempt at once, then 5, 10, 20, 40, 60, 60 ... s
  if fSocketError = '' then
     fSocketError := 'Connection to rigctld lost';
  fLossReason := fSocketError;
end;

procedure TRigControl.TryReconnect;
var
  wait : QWord;
begin
  inc(fReconnectTries);
  if fReconnectTries > 5 then
     wait := C_RECONNECT_MAX_MS
  else
     wait := QWord(5000) shl (fReconnectTries - 1);   //5, 10, 20, 40, 60, 60 ... s
  if wait > C_RECONNECT_MAX_MS then
     wait := C_RECONNECT_MAX_MS;
  fReconnectDue := GetTickCount64 + wait;   //next try if this one does not end in OnConnect
  if fDebugMode then
     Writeln('Reconnecting to rigctld, attempt ',fReconnectTries,' next try in ',wait div 1000,' s');
  //rigctld started by us may have died with the rig: start it again
  if fRunRigCtld and (not rigProcess.Running) then
     if not StartRigctld then
        begin
          fSocketError := 'Could not restart rigctld';
          exit;
        end;
  ErrorRigctldConnect := False;
  if not (RigctldConnect.Connect(fRigCtldHost,fRigCtldPort) and (fRigCtldHost<>'')) then
     fSocketError := 'Could not connect to rigctld @ '+fRigCtldHost+':'+IntToStr(fRigCtldPort);
end;

procedure TRigControl.OnReconnectTimer(Sender: TObject);
begin
  if fResponseTimeout or (not fWasInitDone and not fLinkLost) then exit;
  if not fLinkLost then
   begin
     //working link, nothing to do unless the socket has disappeared
     if not RigctldConnect.Connected then
        LinkLostDetected;
     exit;
   end;
  if RigctldConnect.Connected then exit;   //OnConnect clears fLinkLost
  if GetTickCount64 >= fReconnectDue then
     TryReconnect;
end;
function TRigControl.SendPoll(msg:string):boolean;
var r: integer;
begin
  Result:=false;
  if   ((not RigctldConnect.Connected)
         or fResponseTimeout )
                       then exit;
  r:=RigctldConnect.SendMessage(msg);
  Result:=(r=length(msg)); //SendMessage returns sent char count (inc LineEnding)
  if fDebugMode then
                writeln('Sent :',r,' ',Result);
  TimeOutCounter:=DateTimeToUnix(now);
end;

//【不具合修正】PttOn/PttOff等、応答待ち中でも即座に送信したいコマンド用。
//RigCommand経由のキュー・AllowCommandの状態遷移は一切使わず、SendPollで直接送信する。
//このコマンドの応答(RPRT)も、進行中のポーリングラウンドと共通のfPollReplyPendingで
//まとめて数える(SendPoll成功時のみ+1する)。こうすることで:
//  ・PTTの送信自体は他の処理を一切待たず即座に行われる(遅延なし)
//  ・応答をきちんと数に入れるため、fPollReplyPendingが実際に届く応答数とズレない
//  ・AllowCommand自体には触れないため、進行中のポーリング巡回の状態を破壊しない
//単純にAllowCommand:=1を直接セットしてしまうと、ポーリング応答待ち中(AllowCommand=-1)や
//初期化シーケンス中(AllowCommand=91..3)にPTTが割り込んだ場合、その状態を問答無用で
//上書きしてしまい、ポーリング側の状態遷移・fPollReplyPendingのカウントが狂う不具合があった。
procedure TRigControl.SendPollImmediate(cmd:string);
begin
  if SendPoll(cmd) then
     inc(fPollReplyPending);
end;

procedure TRigControl.Restart;
var
  excode : Integer = 0;
begin
  tmrRigPoll.Enabled := False;
  tmrReconnect.Enabled := False;   //a planned restart is not a lost link
  fWasInitDone := False;
  sleep(fRigPoll);
  RigctldConnect.Disconnect(true);
  sleep(100);
  rigProcess.Terminate(excode);

  RigConnected
end;

function TRigControl.Explode(const cSeparator, vString: String): TExplodeArray;
var
  i: Integer;
  S: String;
begin
  S := vString;
  Result:=nil;
  SetLength(Result, 0);
  i := 0;
  while Pos(cSeparator, S) > 0 do begin
    SetLength(Result, Length(Result) +1);
    Result[i] := Copy(S, 1, Pos(cSeparator, S) -1);
    Inc(i);
    S := Copy(S, Pos(cSeparator, S) + Length(cSeparator), Length(S));
  end;
  SetLength(Result, Length(Result) +1);
  Result[i] := Copy(S, 1, Length(S))
end;

destructor TRigControl.Destroy;
var
  excode : Integer=0;
begin
  inherited;
  if fDebugMode then Writeln('Destroy rigctld'+LineEnding+'1');
  if fRunRigCtld then
  begin
    if rigProcess.Running then
    begin
      if fDebugMode then Writeln('1a');
      rigProcess.Terminate(excode)
    end
  end;
  if fDebugMode then Writeln(2);
  tmrReconnect.Enabled := False;
  tmrRigPoll.Enabled := False;
  sleep(fRigPoll);
  if fDebugMode then Writeln(3);
  RigctldConnect.Disconnect();
  if fDebugMode then Writeln(4);
  FreeAndNil(RigctldConnect);
  if fDebugMode then Writeln(5);
  FreeAndNil(rigProcess);
  FreeAndNil(RigCommand);
  FreeAndNil(tmrReconnect);
  if fDebugMode then Writeln('6'+LineEnding+'Done!')
end;

procedure TRigControl.HamlibErrors(e:string);
var
  ErrorString :String;
Begin
  ErrorString:='';
  case e of
     '-1' : ErrorString:='Invalid parameter';
     '-2' : ErrorString:='Invalid configuration (serial,..)';
     '-3' : ErrorString:='Memory shortage';
     '-4' : ErrorString:='Function not implemented, but will be';
     '-5' : ErrorString:='Communication timed out';
     '-6' : ErrorString:='IO error, including open failed';
     '-7' : ErrorString:='Internal Hamlib error, huh!';
     '-8' : ErrorString:='Protocol error';
     '-9' : ErrorString:='Command rejected by the rig';
     '-10': ErrorString:='Command performed, but arg truncated';
     '-11': ErrorString:='Function not available';
     '-12': ErrorString:='VFO not targetable';
     '-13': ErrorString:='Error talking on the bus';
     '-14': ErrorString:='Collision on the bus';
     '-15': ErrorString:='NULL RIG handle or any invalid pointer parameter in get arg';
     '-16': ErrorString:='Invalid VFO';
     '-17': ErrorString:='Argument out of domain of func';
     '-18': ErrorString:='Function deprecated';
     '-19': ErrorString:='Security error password not provided or crypto failure';
     '-20': ErrorString:='Rig is not powered on';
  end;
  if fDebugMode and (ErrorString<>'') then
                                      Writeln('Hamlib: ',ErrorString);
end;
 procedure TRigControl.InitReceive(var Imsg:string;Hit:boolean);

 Begin
     if pos('CHKVFO',Imsg)>0 then
       Begin
       ParmVfoChkd:=true;
       if  (pos('1', Imsg)>0) then
         if (pos('CHKVFO:', Imsg)>0) then   //oller rigctld has 'CHKVFO' (without double dot)
                                                      ParmHasVfo := 1  //rigctld > 4.0
                                                     else
                                                      ParmHasVfo := 2;  // rigctld vers 3.x

       if ParmHasVfo > 0 then VfoStr:=' currVFO';  //note set leading one space to string!
       if fDebugMode then
                         Writeln('"--vfo" checked:',ParmHasVfo,' using VfoString:',VfoStr);
       Hit:=true;
       AllowCommand:=11; //next dump_caps
       fNeedsPollAdvance := true;  //【高速化】次のTickを待たず即座に進める
      end;

     if (pos('DUMP_CAPS',Imsg)>0) or DumpCapsPending then
       Begin
          DumpCapsPending := true;
          fIsNewHamlib := (pos('HAMLIB VERSION:',      Imsg)>0);  //old versions do not have this
          fPower       := (pos('CAN SET POWER STAT: Y',Imsg)>0);
          fGetVfo      := (pos('CAN GET VFO: Y',       Imsg)>0);
          fSetFunc     := (pos('CAN SET FUNC: Y',      Imsg)>0);
          fGetFunc     := (pos('CAN GET FUNC: Y',      Imsg)>0);
          fSetLevel    := (pos('CAN SET LEVEL: Y',     Imsg)>0);
          fGetLevel    := (pos('CAN GET LEVEL: Y',     Imsg)>0);
          fSetParam     := (pos('CAN SET PARAM: Y',      Imsg)>0);
          fGetParam     := (pos('CAN GET PARAM: Y',      Imsg)>0);
          fVfoOps      := (pos('CAN CTL MEM/VFO: Y',   Imsg)>0);
          fMorse       := (pos('CAN SEND MORSE: Y',    Imsg)>0);
          fVoice       := (pos('CAN SEND VOICE: Y',    Imsg)>0);
          fGetRFPower  := (pos('CAN GET POWER2MW: Y',  Imsg)>0);
          fMemGetRFP   := fGetRFPower; //this is to remember rig's answer
          fSetRFPower  := (pos('CAN GET MW2POWER: Y',  Imsg)>0);
          fMemSetRFP   := fSetRFPower; //this is to remember rig's answer

          //for debug  set and release these manually:

          //fIsNewHamlib := FALSE;
          //fPower       := FALSE;
          //fGetVfo      := FALSE;
          //fGetFunc     := FALSE;
          //fSetFunc     := FALSE;
          //fGetLevel    := FALSE;
          //fSetLevel    := FALSE;
          //fVfoOps      := FALSE;
          //fMorse       := FALSE;
          //fVoice       := FALSE;
          {fGetRFPower  := FALSE;
           fMemGetRFP   := fGetRFPower; //this is to remember rig's answer
           }
          {fSetRFPower  := FALSE;
           fMemSetRFP   := fSetRFPower; //this is to remember rig's answer
          }


          if pos('MODEL NAME:',Imsg)>0 then
                                       begin
                                        fModelName   := copy(Imsg,
                                                             (pos('MODEL NAME:',Imsg)+12),
                                                             ((pos('MFG NAME:',Imsg)-1)-(pos('MODEL NAME:',Imsg)+12))
                                                             );
                                       end;

        if (DumpCapsPending and (pos('RPRT',Imsg)>0)) then
          begin
             if fDebugMode then
               Begin
                  Writeln(LineEnding,'This is New Hamlib: ',fIsNewHamlib);
                  Writeln('Cqrlog can switch power: ',fPower);
                  Writeln('Cqrlog can get VFO: ',fGetVfo);
                  Writeln('Cqrlog can get func: ',fGetFunc);
                  Writeln('Cqrlog can set func: ',fSetFunc);
                  Writeln('Cqrlog can get level: ',fGetLevel);
                  Writeln('Cqrlog can set level: ',fSetLevel);
                  Writeln('Cqrlog can get param: ',fGetParam);
                  Writeln('Cqrlog can set param: ',fSetParam);
                  Writeln('Cqrlog can set vfoOps: ',fVfoOps);
                  Writeln('Cqrlog can send Morse: ',fMorse);
                  Writeln('Cqrlog can launch voice memories: ',fVoice);
                  Writeln('Cqrlog can get power2mW: ',fGetRFPower);
                  Writeln('Cqrlog can set mW2power: ',fSetRFPower,LineEnding);
               end;
              DumpCapsPending:=false;
              Hit:=true;Imsg:='';
              AllowCommand:=10; //next get_func
              fNeedsPollAdvance := true;  //【高速化】次のTickを待たず即座に進める
          end;


        end;

     if pos('GET_FUNC',Imsg)>0 then
      Begin
        fSupGetFuncs:= ExtractWord(2,Imsg,['|']);
        if fDebugMode then
                   Writeln(LineEnding,'Get functions: ',fSupGetFuncs);
        Hit:=true;Imsg:='';
        AllowCommand:=9; //next get_set_func
        fNeedsPollAdvance := true;  //【高速化】次のTickを待たず即座に進める
      end;

     if pos('SET_FUNC',Imsg)>0 then
      Begin
         fSupSetFuncs:= ExtractWord(2,Imsg,['|']);
         if fDebugMode then
                    Writeln(LineEnding,'Set functions: ',fSupSetFuncs);
         Hit:=true;Imsg:='';
         AllowCommand:=8; //next get_level
         fNeedsPollAdvance := true;  //【高速化】次のTickを待たず即座に進める
      end;

      if pos('GET_LEVEL',Imsg)>0 then
       Begin
          fSupGetLevels:= ExtractWord(2,Imsg,['|']);
          if fDebugMode then
                     Writeln(LineEnding,'Get levels: ',fSupGetLevels);
          Hit:=true;Imsg:='';
          AllowCommand:=7; //next set_level
          fNeedsPollAdvance := true;  //【高速化】次のTickを待たず即座に進める
       end;

     if pos('SET_LEVEL',Imsg)>0 then
      Begin
        fSupSetLevels:= ExtractWord(2,Imsg,['|']);
        if fDebugMode then
                    Writeln(LineEnding,'Set Levels: ',fSupSetLevels);
         Hit:=true;Imsg:='';
         AllowCommand:=6; //next vfo_op
          fNeedsPollAdvance := true;  //【高速化】次のTickを待たず即座に進める
       end;

     if pos('GET_PARM',Imsg)>0 then
      Begin
         fSupGetParms:= ExtractWord(2,Imsg,['|']);
         if fDebugMode then
                    Writeln(LineEnding,'Get Parms: ',fSupGetParms);
         Hit:=true;Imsg:='';
         AllowCommand:=5; //next set_level
         fNeedsPollAdvance := true;  //【高速化】次のTickを待たず即座に進める
      end;

    if pos('SET_PARM',Imsg)>0 then
     Begin
       fSupSetParms:= ExtractWord(2,Imsg,['|']);
       if fDebugMode then
                   Writeln(LineEnding,'Set Parms: ',fSupSetParms);
        Hit:=true;Imsg:='';
        AllowCommand:=4; //next vfo_op
        fNeedsPollAdvance := true;  //【高速化】次のTickを待たず即座に進める
      end;

     if pos('VFO_OP',Imsg)>0 then
      Begin
         fSupGetVfoOp:= ExtractWord(2,Imsg,['|']);
         if fDebugMode then
                    Writeln(LineEnding,'VFO Ops: ',fSupGetVfoOp);
         Hit:=true;Imsg:='';
         AllowCommand:=3;    //this is the last init command
         fNeedsPollAdvance := true;  //【高速化】次のTickを待たず即座に進める
      end;

     if Hit then
           fPollCount :=  fPollTimeout;
end; //init

procedure TRigControl.InitFinal;
   begin
      //this is the endpoint of getting rig properties
      RigCommand.Clear;
      tmrRigPoll.Interval := fRigPoll;  //set user poll speed
      InitDone:=true;
      fWasInitDone:=true;       //from now on a lost connection is recovered by the auto reconnect
      tmrReconnect.Enabled:=true;
      //fSupGetVfoOp:='';               //release to debug non-hamlib tune with rig able to hamlib tune
      if fDebugMode then
                    Writeln(LineEnding,'**** Rig init ended ****');
      Allowcommand:=0;
   end;
end.

