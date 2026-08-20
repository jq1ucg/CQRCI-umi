unit fRTTYKeys;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, uMyIni;

type

  { TfrmRTTYKeys }

  TfrmRTTYKeys = class(TForm)
    btnClose: TButton;
    btnReadAll: TButton;
    btnWrite: TButton;
    btnWriteAll: TButton;
    chkM1: TCheckBox;
    chkM2: TCheckBox;
    chkM3: TCheckBox;
    chkM4: TCheckBox;
    chkM5: TCheckBox;
    chkM6: TCheckBox;
    chkM7: TCheckBox;
    chkM8: TCheckBox;
    edtCIV: TEdit;
    edtM1: TEdit;
    edtM2: TEdit;
    edtM3: TEdit;
    edtM4: TEdit;
    edtM5: TEdit;
    edtM6: TEdit;
    edtM7: TEdit;
    edtM8: TEdit;
    lblCIV: TLabel;
    lblM1: TLabel;
    lblM2: TLabel;
    lblM3: TLabel;
    lblM4: TLabel;
    lblM5: TLabel;
    lblM6: TLabel;
    lblM7: TLabel;
    lblM8: TLabel;
    lblNote: TLabel;
    memStatus: TMemo;
    procedure btnWriteClick(Sender: TObject);
    procedure btnReadAllClick(Sender: TObject);
    procedure btnWriteAllClick(Sender: TObject);
    procedure btnCloseClick(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
  private
    function  EditFor(Channel : Integer) : TEdit;
    function  CheckFor(Channel : Integer) : TCheckBox;
    function  RigReady : Boolean;
    procedure WriteChannel(Channel : Integer);
    procedure ReadChannel(Channel : Integer);
    procedure PausePolling(out WasNewQSO, WasTRXControl : Boolean);
    procedure ResumePolling(WasNewQSO, WasTRXControl : Boolean);
  public
  end;

var
  frmRTTYKeys: TfrmRTTYKeys;

implementation

{$R *.lfm}

uses uRTTYMemory, uCWKeying, fNewQSO, fTRXControl;

{ TfrmRTTYKeys }

function TfrmRTTYKeys.EditFor(Channel : Integer) : TEdit;
begin
  case Channel of
    1 : Result := edtM1;
    2 : Result := edtM2;
    3 : Result := edtM3;
    4 : Result := edtM4;
    5 : Result := edtM5;
    6 : Result := edtM6;
    7 : Result := edtM7;
    8 : Result := edtM8;
  else
    Result := nil
  end
end;

function TfrmRTTYKeys.CheckFor(Channel : Integer) : TCheckBox;
begin
  case Channel of
    1 : Result := chkM1;
    2 : Result := chkM2;
    3 : Result := chkM3;
    4 : Result := chkM4;
    5 : Result := chkM5;
    6 : Result := chkM6;
    7 : Result := chkM7;
    8 : Result := chkM8;
  else
    Result := nil
  end
end;

function TfrmRTTYKeys.RigReady : Boolean;
begin
  Result := (frmNewQSO.CWint <> nil) and (frmNewQSO.CWint is TCWHamLib)
            and TCWHamLib(frmNewQSO.CWint).IsActive;
  if not Result then
    memStatus.Lines.Add('Rig control (Hamlib/rigctld) is not connected.')
end;

procedure TfrmRTTYKeys.FormCreate(Sender: TObject);
begin
  edtCIV.Text     := cqrini.ReadString('RTTYKeys','CIVAddr','98');
  edtM1.Text      := cqrini.ReadString('RTTYKeys','M1','');
  edtM2.Text      := cqrini.ReadString('RTTYKeys','M2','');
  edtM3.Text      := cqrini.ReadString('RTTYKeys','M3','');
  edtM4.Text      := cqrini.ReadString('RTTYKeys','M4','');
  edtM5.Text      := cqrini.ReadString('RTTYKeys','M5','');
  edtM6.Text      := cqrini.ReadString('RTTYKeys','M6','');
  edtM7.Text      := cqrini.ReadString('RTTYKeys','M7','');
  edtM8.Text      := cqrini.ReadString('RTTYKeys','M8','')
end;

procedure TfrmRTTYKeys.FormClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  cqrini.WriteString('RTTYKeys','CIVAddr',edtCIV.Text);
  cqrini.WriteString('RTTYKeys','M1',edtM1.Text);
  cqrini.WriteString('RTTYKeys','M2',edtM2.Text);
  cqrini.WriteString('RTTYKeys','M3',edtM3.Text);
  cqrini.WriteString('RTTYKeys','M4',edtM4.Text);
  cqrini.WriteString('RTTYKeys','M5',edtM5.Text);
  cqrini.WriteString('RTTYKeys','M6',edtM6.Text);
  cqrini.WriteString('RTTYKeys','M7',edtM7.Text);
  cqrini.WriteString('RTTYKeys','M8',edtM8.Text)
end;

procedure TfrmRTTYKeys.btnCloseClick(Sender: TObject);
begin
  Close
end;

procedure TfrmRTTYKeys.WriteChannel(Channel : Integer);
var
  ed     : TEdit;
  frame  : String;
  reply  : String;
  errMsg : String;
begin
  ed := EditFor(Channel);
  if ed.Text = '' then
    exit;

  frame := BuildRTTYMemoryFrame(edtCIV.Text, Channel, ed.Text, errMsg);
  if frame = '' then
  begin
    memStatus.Lines.Add('M'+IntToStr(Channel)+': skipped - '+errMsg);
    exit
  end;

  if TCWHamLib(frmNewQSO.CWint).SendRawCIV(frame, reply) then
    memStatus.Lines.Add('M'+IntToStr(Channel)+': written OK')
  else
    memStatus.Lines.Add('M'+IntToStr(Channel)+': no reply from radio (timeout)')
end;

procedure TfrmRTTYKeys.ReadChannel(Channel : Integer);
var
  ed      : TEdit;
  frame   : String;
  reply   : String;
  errMsg  : String;
  rdText  : String;
  isNG    : Boolean;
begin
  ed := EditFor(Channel);

  frame := BuildRTTYMemoryReadFrame(edtCIV.Text, Channel, errMsg);
  if frame = '' then
  begin
    memStatus.Lines.Add('M'+IntToStr(Channel)+': skipped - '+errMsg);
    exit
  end;

  if not TCWHamLib(frmNewQSO.CWint).SendRawCIV(frame, reply) then
  begin
    memStatus.Lines.Add('M'+IntToStr(Channel)+': no reply from radio (timeout)');
    exit
  end;

  if not ParseRTTYMemoryReply(reply, Channel, rdText, isNG) then
  begin
    memStatus.Lines.Add('M'+IntToStr(Channel)+': could not parse radio reply');
    exit
  end;

  if isNG then
  begin
    memStatus.Lines.Add('M'+IntToStr(Channel)+': radio returned NG');
    exit
  end;

  ed.Text := rdText;
  ed.SelStart := 0;
  ed.SelLength := 0;
  memStatus.Lines.Add('M'+IntToStr(Channel)+': read OK')
end;

// frmNewQSO.tmrRadio/frmTRXControl.tmrRadio only refresh the UI from
// TRigControl's already-cached state - they are NOT what puts "+f +m" on
// the wire. The actual poll scheduler is TRigControl (frmTRXControl.radio,
// see uRigControl.pas), which runs its own rigctld TCP connection onto the
// same physical CI-V bus our raw "w x..." send_cmd exchanges use.
// debug_rtty2.log showed a poll landing immediately after our SendRawCIV
// send even with the UI timers disabled - TRigControl.SuspendPolling
// actually halts its poll scheduler (a plain tmrRigPoll.Enabled:=False is
// not enough, since a reply to an already in-flight poll silently
// re-arms it - see the fPollSuspended guard in uRigControl.pas).
procedure TfrmRTTYKeys.PausePolling(out WasNewQSO, WasTRXControl : Boolean);
begin
  WasNewQSO      := frmNewQSO.tmrRadio.Enabled;
  WasTRXControl  := (frmTRXControl.radio <> nil) and frmTRXControl.radio.PollActive;
  frmNewQSO.tmrRadio.Enabled := False;
  if frmTRXControl.radio <> nil then
    frmTRXControl.radio.SuspendPolling
end;

procedure TfrmRTTYKeys.ResumePolling(WasNewQSO, WasTRXControl : Boolean);
begin
  frmNewQSO.tmrRadio.Enabled := WasNewQSO;
  if frmTRXControl.radio <> nil then
    frmTRXControl.radio.ResumePolling(WasTRXControl)
end;

procedure TfrmRTTYKeys.btnWriteClick(Sender: TObject);
var
  i : Integer;
  wasNewQSO, wasTRXControl : Boolean;
begin
  if not RigReady then exit;
  memStatus.Lines.Clear;
  PausePolling(wasNewQSO, wasTRXControl);
  try
    for i := 1 to 8 do
      if CheckFor(i).Checked then
        WriteChannel(i)
  finally
    ResumePolling(wasNewQSO, wasTRXControl)
  end
end;

procedure TfrmRTTYKeys.btnReadAllClick(Sender: TObject);
var
  i : Integer;
  wasNewQSO, wasTRXControl : Boolean;
begin
  if not RigReady then exit;
  memStatus.Lines.Clear;
  PausePolling(wasNewQSO, wasTRXControl);
  try
    for i := 1 to 8 do
      ReadChannel(i)
  finally
    ResumePolling(wasNewQSO, wasTRXControl)
  end
end;

procedure TfrmRTTYKeys.btnWriteAllClick(Sender: TObject);
var
  i : Integer;
  wasNewQSO, wasTRXControl : Boolean;
begin
  if not RigReady then exit;
  memStatus.Lines.Clear;
  PausePolling(wasNewQSO, wasTRXControl);
  try
    for i := 1 to 8 do
      WriteChannel(i)
  finally
    ResumePolling(wasNewQSO, wasTRXControl)
  end
end;

end.
