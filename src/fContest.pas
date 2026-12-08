unit fContest;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, FileUtil, LResources, Forms, Controls, Graphics, Dialogs,
  StdCtrls, ExtCtrls, LCLType, Buttons, ComCtrls, ExtDlgs, Menus, Spin, Grids,
  strutils, fscp, iniFiles, db, fMultiCsvTable, uContestRule;

type

  { TfrmContest }

  // which Status procedure a contest name selects (one place for cmbContestNameExit and tmrScoreTimer)
  TContestStatusKind = (cskCommon, cskMWC, cskNAC, cskSRAL, cskFieldDay, cskAllJa, cskYamaguchi, cskMie, cskQRP,
                        cskShizuoka, cskMultTable);

  TfrmContest = class(TForm)
    btClearAll: TButton;
    btSave: TButton;
    btClearQso : TButton;
    btDupChkStart: TButton;
    btnCQstart: TButton;
    cdDupeDate: TCalendarDialog;
    chkNRstr: TCheckBox;
    chkNRString: TCheckBox;
    chkSetFilter: TCheckBox;
    chkHint: TCheckBox;
    chkMarkDupe: TCheckBox;
    chkSP: TCheckBox;
    chkTabAll: TCheckBox;
    chkPosRev: TCheckBox;
    chkMsgUpper: TCheckBox;
    chkQsp: TCheckBox;
    chkTrueRST: TCheckBox;
    chkNoNr: TCheckBox;
    chkSpace: TCheckBox;
    chkLoc: TCheckBox;
    chkNRInc: TCheckBox;
    cmbContestName: TComboBox;
    edtCall: TEdit;
    edtRSTs: TEdit;
    edtSTX: TEdit;
    edtSTXStr: TEdit;
    edtRSTr: TEdit;
    edtSRX: TEdit;
    edtSRXStr: TEdit;
    gbStatus: TGroupBox;
    lblQSOSince: TLabel;
    lblRate10: TLabel;
    lblRate60: TLabel;
    lblRunSp: TLabel;
    lblCqFreq: TLabel;
    lblCqMode: TLabel;
    lblCQLbl: TLabel;
    lblCQperiod: TLabel;
    lblCQrepeat: TLabel;
    lblSpeed: TLabel;
    lblContestName: TLabel;
    lblCall: TLabel;
    lblRSTs: TLabel;
    lblMSGs: TLabel;
    lblRSTr: TLabel;
    lblNRr: TLabel;
    lblMSGr: TLabel;
    lblNRs: TLabel;
    btnHelp : TSpeedButton;
    Band_070: TMenuItem;
    Band_160: TMenuItem;
    Load: TMenuItem;
    Band_023: TMenuItem;
    AdifExp: TMenuItem;
    CabrilloExp: TMenuItem;
    EdiExp: TMenuItem;
    mnuModeRelated: TMenuItem;
    mnuReSetAllHF: TMenuItem;
    mnuReSetAllVHF: TMenuItem;
    OpenDialog1: TOpenDialog;
    Save: TMenuItem;
    Band_2: TMenuItem;
    Band_4: TMenuItem;
    Band_6: TMenuItem;
    Band_10: TMenuItem;
    Band_15: TMenuItem;
    Band_20: TMenuItem;
    Band_40: TMenuItem;
    Band_80: TMenuItem;
    mnuReSetAllCounters: TMenuItem;
    mnuExit: TMenuItem;
    mnuQSOcount: TMenuItem;
    mnuDXQSOCount: TMenuItem;
    mnuCountyrCountAll: TMenuItem;
    mnuDXCountryCount: TMenuItem;
    mnuDXCountryList: TMenuItem;
    mnuOwnCountryCount: TMenuItem;
    mnuOwnCountryList: TMenuItem;
    mnuMsgMultipCount: TMenuItem;
    mnuMsgMultipList: TMenuItem;
    mStatus: TMemo;
    mnuGrid: TMenuItem;
    mnyIOTA: TMenuItem;
    mnuState: TMenuItem;
    mnuCounty: TMenuItem;
    mnuAward: TMenuItem;
    mnuQSLvia: TMenuItem;
    mnuComment: TMenuItem;
    mnuName: TMenuItem;
    CQpanel: TPanel;
    popQuickExport: TPopupMenu;
    popSetMsg: TPopupMenu;
    popCommonStatus: TPopupMenu;
    rbDupeCheck: TRadioButton;
    chkDupeBand: TCheckBox;
    chkDupeMode: TCheckBox;
    rbIgnoreDupes: TRadioButton;
    chkDupeByName: TCheckBox;
    SaveDialog1: TSaveDialog;
    sbContest: TStatusBar;
    Separator1: TMenuItem;
    Separator2: TMenuItem;
    spCQperiod: TSpinEdit;
    spCQrepeat: TSpinEdit;
    sgStatus: TStringGrid;
    tmrScore: TTimer;
    tmrCQ: TTimer;
    tmrESC2: TTimer;
    procedure btClearAllClick(Sender: TObject);
    procedure btDupChkStartClick(Sender: TObject);
    procedure btnCQstartClick(Sender: TObject);
    procedure btSaveClick(Sender: TObject);
    procedure btClearQsoClick(Sender : TObject);
    procedure chkHintChange(Sender: TObject);
    procedure chkNoNrChange(Sender: TObject);
    procedure chkNRIncChange(Sender: TObject);
    procedure chkNRIncClick(Sender : TObject);
    procedure chkNRStringChange(Sender: TObject);
    procedure chkQspChange(Sender: TObject);
    procedure chkSetFilterClick(Sender: TObject);
    procedure chkSetFilterMouseUp(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure chkSpaceChange(Sender: TObject);
    procedure chkSPClick(Sender: TObject);
    procedure chkTrueRSTChange(Sender: TObject);
    procedure chkTabAllChange(Sender: TObject);
    procedure chkPosRevChange(Sender: TObject);
    procedure chkMsgUpperChange(Sender: TObject);
    procedure cmbContestNameChange(Sender: TObject);
    procedure cmbContestNameEnter(Sender: TObject);
    procedure cmbContestNameExit(Sender: TObject);
    procedure edtRSTrEnter(Sender: TObject);
    procedure edtRSTsEnter(Sender: TObject);
    procedure edtSRXStrKeyPress(Sender: TObject; var Key: char);
    procedure edtSTXStrChange(Sender: TObject);
    procedure edtSTXStrKeyDown(Sender: TObject; var Key: Word;
      Shift: TShiftState);
    procedure lblCqFreqClick(Sender: TObject);
    procedure LoadClick(Sender: TObject);
    procedure mnuReSetAllCountersClick(Sender: TObject);
    procedure edtCallChange(Sender: TObject);
    procedure edtCallExit(Sender: TObject);
    procedure edtCallKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure edtCallKeyPress(Sender: TObject; var Key: char);
    procedure edtSRXChange(Sender: TObject);
    procedure edtSRXStrChange(Sender: TObject);
    procedure edtSRXExit(Sender: TObject);
    procedure edtSTXStrEnter(Sender: TObject);
    procedure edtSTXStrExit(Sender: TObject);
    procedure edtSTXExit(Sender: TObject);
    procedure edtSTXKeyPress(Sender: TObject; var Key: char);
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure FormCreate(Sender: TObject);
    procedure FormHide(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure FormShow(Sender: TObject);
    procedure btnHelpClick(Sender : TObject);
    procedure mnuQSOcountClick(Sender: TObject);
    procedure mnuGridClick(Sender: TObject);
    procedure mnuReSetAllHFClick(Sender: TObject);
    procedure mnuReSetAllVHFClick(Sender: TObject);
    procedure mnyIOTAClick(Sender: TObject);
    procedure mnuStateClick(Sender: TObject);
    procedure mnuCountyClick(Sender: TObject);
    procedure mnuAwardClick(Sender: TObject);
    procedure mnuQSLviaClick(Sender: TObject);
    procedure mnuCommentClick(Sender: TObject);
    procedure mnuNameClick(Sender: TObject);
    procedure rbIgnoreDupesChange(Sender: TObject);
    procedure chkDupeByNameChange(Sender: TObject);
    procedure chkDupeBandChange(Sender: TObject);
    procedure chkDupeModeChange(Sender: TObject);
    procedure SaveClick(Sender: TObject);
    procedure sgStatusMouseUp(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure sgStatusPrepareCanvas(Sender: TObject; aCol, aRow: Integer;
      aState: TGridDrawState);
    procedure spCQperiodChange(Sender: TObject);
    procedure tmrCQTimer(Sender: TObject);
    procedure tmrESC2Timer(Sender: TObject);
    procedure tmrScoreTimer(Sender: TObject);
  private
    FStarKey : String;     // rule/name/date of the last Band map star refresh (RefreshBandMapStars)
    FMultiSrcKey : String;   // NR/MSG/comment options of the last data fetch of the CSV multi table
    FRunLast60, FSpLast60 : Integer;   // RUN / S&P QSOs of the last hour (from Rates)
    FStatKey : String;     // contest name + data generation of the last full status run
    FStatTick: QWord;      // GetTickCount64 of the last full status run
    FStatusBuf: TStringList;   // status memo text being built by the Status procedures
    FStatusShown: String;      // FStatusBuf.Text last put into mStatus (#0: nothing yet)
    { private declarations }
      btnRules : TButton;   // opens the contest definitions dialog
      btnALLJAMult : TButton; // 【新機能】マルチ表別ウィンドウ用トグルボタン(動的生成、.lfmは無変更)
      AllQsos,
      AllDx,
      AllOwnC,
      AllCountries,
      QsoRate10,
      QsoRate60    : integer;
      RunSpKey     : String;     // contest name + QSO count of the last total RUN/S&P query (the total is only asked again when it changes)
      RunAllCnt,
      SpAllCnt     : integer;
      CQcount      : integer;

    procedure WarnIfDupeFromTooLate;
    procedure AsyncWarnDupeFrom(Data : PtrInt);
    procedure SetActualReportForModeFromRadio;
    procedure InitInput;
    procedure SetTabOrders;
    procedure TabStopAllOn;
    procedure QspMsg;
    procedure ClearStatusBar;
    procedure ShowStatusBarInfo;
    procedure MsgIsPopChk(nr:integer);
    procedure MWCStatus;
    procedure NACStatus;
    procedure SRALFt8Status;
    procedure RuleStatusByName;
    procedure RuleStatus(R: TContestRule); // tally of a contest defined by a contests/*.ini file (was ALLJAStatus)
    procedure EnsureALLJAMultButton; // 【新機能】マルチ表別ウィンドウのトグルボタンを遅延生成(常時表示)
    procedure ApplyMultiLayout;
    procedure RefreshMultiCsv;    // worked multipliers of the CSV multi table
    procedure MultiCsvLoaded(Sender: TObject);
    procedure MultiCsvOptions(Sender: TObject);
    procedure MultiCsvNeedData(Sender: TObject);
    function  MultiCsvIniKey: String;
    procedure ShowMultiCsv;
    procedure UpdateALLJAMultButtonState; // 【新機能】選択中コンテストに応じてボタンの有効/グレーアウトを切替
    procedure RulesButtonClick(Sender: TObject);
    procedure ALLJAMultButtonClick(Sender: TObject); // 【新機能】マルチ表別ウィンドウの開閉トグル
    procedure ShizuokaStatus; // 20260504 nakajimak for Shizuoka Contest
    procedure ALLMieStatus; // 20260505 nakajimak
    procedure JAQRPSPRINTStatus; // 20260505 nakajimak
    procedure ALLYamaguchiStatus; //20260509 nakajimak
    
    function GetNumbers(const S: string): string;
    procedure CommonStatus;
    procedure Rates;
    procedure RunSpRatio;
    function  ContestStatusKind(const AName: String): TContestStatusKind;
    procedure RunContestStatus(AKind: TContestStatusKind);
    procedure SendFmemory(key:word);
    function CheckDupe(call:string):boolean;
    procedure CQstart(start:boolean);
    procedure ResetCQButton;
    procedure ChangeStatusPop(Sender: TObject);
    procedure FlushStatusLines;
  public
    { public declarations }
    ContestReady: Boolean;
    destructor Destroy; override;
    procedure ChkSerialNrUpd(IncNr: boolean);
    procedure AdvanceSerialAfterNewQSOSave;   //New QSO saved another call with this window's serial: next number
    procedure InvalidateRunSp;     // the RUN/S&P of a QSO was edited: ask the total again
    function  QsoCountsForStar(const QsoContest : String; QsoDate : TDateTime) : Boolean;  // a just saved/edited QSO makes its slots "worked"?
    procedure RefreshBandMapStars;          // rule/name/date changed: recompute the "*" of the slots already on the map
    procedure SaveSettings;
  end;

var
  frmContest: TfrmContest;
  ResetStx: string = ''; //contest mode serial numbers store
  ResetStxStr: string = ''; //contest mode additional string store
  EscTimes         :integer = 0;
  DupeFromDate :string = '1900-01-01';
  MsgIs        :integer = 0;
  MWC40,MWC80  :integer;
  UseStatus    :integer;  //can be used for status procedure specific operations
                          //-1:no status, 0:common status, 1..x specific status procedures

  MyAdif   : word;        //These will be filled in FormShow
  Mypfx    : String = '';
  Mycont   : String = '';
  Mycountry: String = '';
  Mywaz    : String = '';
  Myposun  : String = '';
  Myitu    : String = '';
  Mylat    : String = '';
  Mylong   : String = '';

  FmemorySent: Boolean;  //for semiAuto sending

  C   : integer;
  ContestBandPtr  : array[0..10] of byte =
   // contest bands 160M to 23cm  Points to dUtils.cBands [0..30]
   // 160M  80M  40M  20M  15M  10M   6M    4M    2M    0,7M   0,23M
      (2,    3,   5,   7,   9,  11,   13,   15,   16,    18,    20);

  WasContestName:string;
  WasContestNameChange:String;
  LastDupeFromWarn : String = '';

implementation

{$R *.lfm}

uses dData, dUtils, dDXCC, fNewQSO, fMain, fWorkedGrids, fTRXControl, fCWKeys, fCWType, uMyIni, fBandMap, LazUTF8,
  uAcagMult, uAcagDb, fContestDefs, uMultLayout;

type
  // supplies Codes=db:... (JARL master list) to the contest definition files
  TCRHost = class
    function DbCodes(const Kinds: String): TStringList;
  end;

var
  GRuleMgr: TContestRuleManager = nil;
  GRuleHost: TCRHost = nil;

function TCRHost.DbCodes(const Kinds: String): TStringList;
var
  Items: TAcagItems;
  Err: String;
  i: Integer;
begin
  Result := TStringList.Create;
  if not AcagLoadMaster(Items, Err) then exit;
  for i := 0 to High(Items) do
    if Pos(AcagKindName(Items[i].Kind), Kinds) > 0 then Result.Add(Items[i].Code);
end;

function ContestRules: TContestRuleManager; forward;

var
  GLayoutKey: String = '';

// Layout file of the contest's definition -> Mult Table window (only when the file or the contest changed)
procedure ApplyMultiLayoutFor(const ContestName: String);
var
  R: TContestRule;
  fn, key: String;
  L: TMultLayout;
begin
  if frmMultiCsv = nil then exit;
  R := ContestRules.FindRule(ContestName);
  fn := '';
  if (R <> nil) and (R.Layout <> '') then fn := ContestRules.Dir + R.Layout;
  if fn <> '' then key := fn + '|' + IntToStr(FileAge(fn)) else key := '';
  if key = GLayoutKey then exit;
  GLayoutKey := key;
  if fn <> '' then MultLayoutLoad(fn, L) else MultLayoutDefault(L);
  if L.Problems <> nil then
  begin
    if dmData.DebugLevel > 0 then Writeln('Layout ', fn, ': ', L.Problems.Text);
    L.Problems.Free;
    L.Problems := nil;
  end;
  frmMultiCsv.SetLayout(L);
end;

// the contest definitions of <config dir>/contests (sample files are written when they are missing)
function ContestRules: TContestRuleManager;
begin
  if GRuleMgr = nil then
  begin
    CREnsureDefaultFiles(dmData.HomeDir + 'contests');
    GRuleHost := TCRHost.Create;
    GRuleMgr := TContestRuleManager.Create(dmData.HomeDir + 'contests');
    GRuleMgr.OnDbCodes := @GRuleHost.DbCodes;
    GRuleMgr.Reload;
  end
  else
    GRuleMgr.CheckReload(3000);   // a changed / new / removed file is picked up within a few seconds
  Result := GRuleMgr;
end;

procedure TfrmContest.FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
var
  tmp: string;
  speed: integer = 0;
  i: integer = 0;
  n: string;
begin
  // enter anywhere
  if key = VK_RETURN then
  begin
    if (length(edtCall.Text) > 2) and (not edtCall.Focused) then   //must be some kind of call and cursor away from edtCall
      btSave.Click;
    key := 0;
    Exit;
  end;

  //Ctrl+esc
  if ((Shift = [ssShift]) and (key = VK_ESCAPE)) then
    EscTimes:=2;  //removes callsing on following "case EscTimes of"

  //esc, double and triple esc
  if key = VK_ESCAPE then
  begin
    case EscTimes of

      0:Begin  //1st press stops CW/voice memory;
        case frmNewQSO.cmbMode.Text of
         'SSB',
         'FM',
         'AM'  :  frmTRXControl.StopVoice;
         'CW'  :   if Assigned(frmNewQSO.CWint)then
                              Begin
                                frmNewQSO.CWint.StopSending;
                                CQstart(false);
                              end;
         end;
         inc(EscTimes);
         tmrESC2.Enabled := True;
        end;

      1:Begin //2nd returns to callsign column
         frmNewQSO.old_call:='';             //this is stupid hack but only way to reproduce
         frmNewQSO.edtName.Text :='';        //new seek from log (important to see if wkd before,
         frmNewQSO.edtQth.Text  :='';        //and qrz, if one wants)
         frmNewQSO.edtGrid.Text :='';        //otherwise we do not get cursor at the end of call
         edtCall.SetFocus;
         edtCall.SelStart:=length(edtCall.Text);
         edtCall.SelLength:=0;
         FmemorySent:=false;
         CQstart(false);
         inc(EscTimes);
        end;
      2:Begin   // 3rd removes callsign
         frmNewQSO.ClearAll;
         if dmData.DebugLevel >= 1 then
             writeln('Clear all done next focus');
         initInput;
         tmrESC2Timer(nil);
         end;
    end; //case
    key := 0;
    Exit;
  end;

  //memory keys
  if (Key >= VK_F1) and (Key <= VK_F10) and (Shift = []) then
  begin

     if key=VK_F1 then
        Begin
          lblCqMode.Caption:=frmTRXControl.GetRawMode;
          lblCqFreq.Caption := FormatFloat('0.00',frmTRXControl.GetFreqkHz);

          if Assigned(frmNewQSO.CWint) and (chkSP.Checked=False) and (edtCall.Text<>'') then//run mode with uncomplete call
           Begin
              frmNewQSO.CWint.SendText(edtCall.Text);
              Key := 0;
              Exit;
            end;

        end;

    SendFmemory(key);
    key := 0;
  end;

  //CQ timer
  if (Key = VK_F1) and (Shift = [ssShift]) and (edtCall.Text='') then
   begin
     CQstart(true);
     key := 0;
     Exit;
   end;

   n:=IntToStr(frmTRXControl.cmbRig.ItemIndex);

  if( (key in [33,34]) and (Assigned(frmNewQSO.CWint)) )then
   begin
     case key of
       33 : speed := frmNewQSO.CWint.GetSpeed+ cqrini.ReadInteger('CW','SpeedStep', 2);
       34 : speed := frmNewQSO.CWint.GetSpeed+ -1*cqrini.ReadInteger('CW','SpeedStep', 2);
     end;
    frmNewQSO.CWint.SetSpeed(speed);
    if (cqrini.ReadInteger('CW'+n,'Type',0)=1) and cqrini.ReadBool('CW'+n,'PotSpeed',False) then
        frmNewQSO.sbNewQSO.Panels[4].Text := 'Pot WPM'
       else
        frmNewQSO.sbNewQSO.Panels[4].Text := IntToStr(speed) + 'WPM';
    lblSpeed.Caption:= frmNewQSO.sbNewQSO.Panels[4].Text;
    if (frmCWType <> nil ) then
         frmCWType.UpdateTop;
    key := 0;
    Exit;
   end;


  //S&P mode
  if (key = VK_Tab) then
   begin
     if (Shift = [ssShift]) then  //off
      Begin
          chkSP.Checked:= False;
          key:=0;
          Exit;
      end;
     if (Shift = [ssCTRL]) then  //on
      Begin
          chkSP.Checked:= True;
          key := 0;
          Exit;
      end;
   end;

  //Ctrl+A = "add to band map" only in the Call field; in the other fields it stays "select all" of the edit
  //(it added the call to the Band map while the operator wanted to select the NR text)
  if ((Shift = [ssCtrl]) and (key = VK_A)) then
  begin
    if ActiveControl = edtCall then
      frmNewQSO.acAddToBandMap.Execute
    else if ActiveControl is TCustomEdit then
      TCustomEdit(ActiveControl).SelectAll;
    key := 0;
    Exit;
  end;

  //split keys
   if (Shift = [ssCTRL]) then
    if key in [VK_1..VK_9] then frmNewQSO.SetSplit(chr(key));
  if ((Shift = [ssCTRL]) and (key = VK_0)) then
   begin
    frmTRXControl.DisableSplit;
    key := 0;
    Exit;
   end;

  //Jump to last CQ freq,mode
  if  ((Shift = [ssCTRL]) and (key = VK_L)) then
                          begin
                              lblCqFreqClick(nil);
                              key := 0;
                              Exit;
                          end;

  //tune
   if  ((Shift = [ssCTRL]) and (key = VK_T)) then
                           Begin
                            frmNewQSO.acTuneExecute(nil);
                            Key := 0;
                            Exit;
                           end;
end;

procedure TfrmContest.edtCallExit(Sender: TObject);
var
  dupe : Integer;
begin
  //be sure report is ok for radio mode;
  frmContest.SetActualReportForModeFromRadio;

  // if frmNewQSO is in viewmode or editmode it overwrites old data or will not save
  // because saving is disabled in view mode. this if statement starts a fresh newqso form
  if frmNewQSO.ViewQSO or frmNewQSO.EditQSO then
  begin
    frmNewQSO.Caption := dmUtils.GetNewQSOCaption('New QSO');
    frmNewQSO.UnsetEditLabel;
    frmNewQSO.BringToFront;
    frmNewQSO.ClearAll;
    edtCallExit(nil);
  end;

  frmNewQSO.edtCall.Text := edtCall.Text;

  frmNewQSO.edtHisRST.Text := edtRSTs.Text;
  frmNewQSO.edtContestSerialSent.Text := edtSTX.Text;
  frmNewQSO.edtContestExchangeMessageSent.Text := edtSTXStr.Text;
  //so that CW macros work
  frmNewQSO.edtCallExit(nil);
  frmContest.ShowOnTop;
  frmContest.SetFocus;

   if CheckDupe(edtCall.Text) then
    Begin
     //send macro F3
     if ((not chkSP.Checked) and (length(edtCall.Text)>2)) then
              Begin
                FmemorySent:=true;
                SendFmemory(VK_F3);
              end;
    end;

  ShowStatusBarInfo;
end;

procedure TfrmContest.btSaveClick(Sender: TObject);
begin
  if (edtSRXStr.Font.Color=clRed) and chkLoc.Checked then exit; //there is error in loc, no save until fixed
  if frmNewQSO.AnyRemoteOn then
    begin
      Application.MessageBox('Log is in remote mode, please disable it.','Info ...',mb_ok + mb_IconInformation);
      edtCall.SetFocus;
      exit
    end;
  tmrScore.Enabled:=false;
  if chkLoc.Checked then
   begin
     case MsgIs of
     0:   frmNewQSO.edtName.Caption:=edtSRXStr.Text;             //Name
     1:   if dmUtils.isLocOK(edtSRXStr.Text) then
             frmNewQSO.edtGrid.Text := edtSRXStr.Text;           //Grid copied only if it is valid
     2:   frmNewQSO.cmbIOTA.Caption:= edtSRXStr.Text;            //IOTA
     3:   Begin
              if frmNewQSO.edtState.Visible then
                frmNewQSO.edtState.Caption:= edtSRXStr.Text       //State
               else
                frmNewQSO.edtDOK.Caption:=edtSRXStr.Text;         //DOK
          end;
     4:   frmNewQSO.edtCounty.Caption:= edtSRXStr.Text;          //County
     5:   frmNewQSO.edtAward.Caption:= edtSRXStr.Text;           //Award
     6:   frmNewQSO.edtQSL_VIA.Caption:= edtSRXStr.Text;         //QSL via
     7:   frmNewQSO.edtRemQSO.Caption:=edtSRXStr.Text;           //Comment.
    end;
   end;

  //NOTE! if mode is not in list program dies! In that case skip next
  if frmNewQSO.cmbMode.ItemIndex >=0 then
   begin
     case frmNewQSO.cmbMode.Items[frmNewQSO.cmbMode.ItemIndex] of
       'SSB','AM','FM' :   begin
                             edtRSTs.Text := copy(edtRSTs.Text,0,2);
                             edtRSTr.Text := copy(edtRSTr.Text,0,2);
                           end;
       else
                           begin
                             edtRSTs.Text := copy(edtRSTs.Text,0,3);
                             edtRSTr.Text := copy(edtRSTr.Text,0,3);
                           end;
     end;
   end;

  frmNewQSO.edtHisRST.Text := edtRSTs.Text;
  if chkMarkDupe.Checked and CheckDupe(edtCall.Text) then
        frmNewQSO.edtHisRST.Text:=frmNewQSO.edtHisRST.Text+'/Dupe';
  frmNewQSO.edtMyRST.Text := edtRSTr.Text;
  frmNewQSO.edtContestSerialReceived.Text := edtSRX.Text;
  frmNewQSO.edtContestSerialSent.Text := edtSTX.Text;
  frmNewQSO.edtContestExchangeMessageReceived.Text := edtSRXStr.Text;
  frmNewQSO.edtContestExchangeMessageSent.Text := edtSTXStr.Text;
  frmNewQSO.edtContestName.Text := cmbContestName.Text;
  if chkSP.Checked then            //stored with the QSO: cqrlog_main.runsp
    frmNewQSO.cmbRunSp.ItemIndex := 2
  else
    frmNewQSO.cmbRunSp.ItemIndex := 1;

  if (not chkSP.Checked) then
  begin
    //check first so that F4 is not sent for a QSO that New QSO refuses to save (a second Save sent it again)
    frmNewQSO.SaveCheckOnly := True;
    try
      frmNewQSO.btnSave.Click
    finally
      frmNewQSO.SaveCheckOnly := False
    end;
    if not frmNewQSO.LastSaveOk then
    begin
      frmNewQSO.cmbRunSp.ItemIndex := 0;
      tmrScore.Enabled := True;
      if edtCall.CanFocus then
        edtCall.SetFocus;
      exit
    end;
    SendFmemory(VK_F4)
  end;
  try
    frmNewQSO.btnSave.Click
  finally
    frmNewQSO.cmbRunSp.ItemIndex := 0   //a QSO saved from New QSO later must not inherit it (also when the save raises)
  end;
  if not frmNewQSO.LastSaveOk then
  begin
    //the save was refused (empty call, no mode, bad frequency/date/time/zone): keep the serial number and what was
    //typed so the operator can correct it and save again
    tmrScore.Enabled := True;
    if edtCall.CanFocus then
      edtCall.SetFocus;
    exit
  end;
  if dmData.DebugLevel >= 1 then
    Writeln('input finale');
  //the QSO is saved at this point: the score timer and the input fields must be reset even if the serial number update raises
  try
    ChkSerialNrUpd(chkNRInc.Checked)
  finally
    tmrScore.Interval:=300;   //refresh the status soon after a saved QSO (the tick restores 5000)
    tmrScore.Enabled:=true;
    initInput
  end;
end;

procedure TfrmContest.btClearAllClick(Sender: TObject);
var
   f:integer;
begin
  chkTabAll.Checked:=False;
  chkHint.Checked:=True;
  chkSetFilter.Checked:=False;

  rbDupeCheck.Checked := True;
  chkDupeBand.Checked := True;
  chkDupeMode.Checked := False;
  rbIgnoreDupes.Checked := False;

  chkSpace.Checked :=  False;
  chkTrueRST.Checked := False;
  chkNRInc.Checked := False;
  chkQsp.Checked := False;
  chkSP.Checked:=True;       //this prevents automated release of Messages F2..F4 by accident
  chkNoNr.Checked := False;
  chkLoc.Checked := False;

  edtSTX.Text := '';
  edtSTXStr.Text := '';
  cmbContestName.Text:= '';

  for f:=0 to 8 do
     popCommonStatus.Items[f].Checked:=True;
end;

procedure TfrmContest.btDupChkStartClick(Sender: TObject);
begin
  cdDupeDate.Date := StrToDate(DupeFromDate,'-');
  if cdDupeDate.Execute then
    begin
      DupeFromDate:=FormatDateTime( 'yyyy-mm-dd',cdDupeDate.Date );
      cqrini.WriteString('frmContest', 'DupeFrom', DupeFromDate);
      btDupChkStart.Caption:=DupeFromDate;
      RefreshBandMapStars;
      WarnIfDupeFromTooLate
    end

end;

// WkdCall compares "Dupe check from" with the QSO date stored in the log, which is UTC. A date typed as the local
// (e.g. JST) contest start date is later than every QSO made before 00:00 UTC, so those QSOs never count as dupes
// (no red call, no "*" in the Band Map). Warn once per contest name + date, and offer to fix it.
procedure TfrmContest.WarnIfDupeFromTooLate;
var
  utcToday, firstDate, key, msg : String;
  cnt : Integer;
begin
  //checked once per contest name + date: cmbContestNameExit also runs on every tmrScore tick (5 s) and the query
  //below is a full table scan, so it must not run again for the same name and date
  key := cmbContestName.Text + '|' + DupeFromDate;
  if key = LastDupeFromWarn then
    exit;
  LastDupeFromWarn := key;
  utcToday := FormatDateTime('yyyy-mm-dd', dmUtils.GetDateTime(0));
  cnt := 0;
  firstDate := '';
  if cmbContestName.Text <> '' then
  begin
    try
      if dmData.trCQ.Active then dmData.trCQ.Rollback;
      dmData.CQ.Close;
      dmData.CQ.SQL.Text := 'SELECT COUNT(*), MIN(qsodate) FROM cqrlog_main WHERE contestname=' +
                            QuotedSqlStr(cmbContestName.Text) + ' AND qsodate < ' + QuotedStr(DupeFromDate);
      if dmData.DebugLevel >= 1 then
        Writeln(dmData.CQ.SQL.Text);
      dmData.CQ.Open;
      cnt := dmData.CQ.Fields[0].AsInteger;
      if (cnt > 0) and (not dmData.CQ.Fields[1].IsNull) then
        firstDate := FormatDateTime('yyyy-mm-dd', dmData.CQ.Fields[1].AsDateTime)
    finally
      dmData.CQ.Close;
      if dmData.trCQ.Active then dmData.trCQ.Rollback
    end
  end;
  if (cnt = 0) and (DupeFromDate <= utcToday) then
    exit;
  if (cnt > 0) and (firstDate <> '') then
  begin
    msg := '"Dupe check from" is ' + DupeFromDate + ', but ' + IntToStr(cnt) + ' QSO(s) of this contest are dated earlier ' +
           '(first: ' + firstDate + ').' + LineEnding +
           'QSO dates are stored in UTC, so those QSOs are NOT counted as dupes (no red call, no * in Band Map).' + LineEnding + LineEnding +
           'Set "Dupe check from" to ' + firstDate + ' now?';
    if Application.MessageBox(PChar(msg), 'Dupe check from', mb_YesNo + mb_IconQuestion) = idYes then
    begin
      DupeFromDate := firstDate;
      cqrini.WriteString('frmContest', 'DupeFrom', DupeFromDate);
      btDupChkStart.Caption := DupeFromDate;
      dmData.ClearContestWorkedCache;
      RefreshBandMapStars
    end
  end
  else
  begin
    msg := '"Dupe check from" is ' + DupeFromDate + ', but the UTC date now is ' + utcToday + '.' + LineEnding +
           'QSO dates are stored in UTC, so QSOs made before 00:00 UTC will NOT be counted as dupes ' +
           '(no red call, no * in Band Map).' + LineEnding +
           'Use the UTC date of the first QSO of the contest.';
    Application.MessageBox(PChar(msg), 'Dupe check from', mb_OK + mb_IconWarning)
  end
end;

procedure TfrmContest.AsyncWarnDupeFrom(Data : PtrInt);
begin
  if Showing then
  begin
    WarnIfDupeFromTooLate;
    RefreshBandMapStars   //FormHide cleared FStarKey: slots added while the window was hidden get their star
  end
end;

procedure TfrmContest.btnCQstartClick(Sender: TObject);
begin
    { tmrCQ.Enabled, not btnCQstart.Font.Color, is what CQstart itself uses to
      decide whether there is anything to start/stop -- reading the same flag
      here keeps the two in sync. Font.Color used to be its own copy of the
      run/stop state, and FormHide/FormClose/FormShow force tmrCQ.Enabled to
      False directly (bypassing CQstart) without touching Font.Color, which
      could leave the button showing red/'CQ n' while tmrCQ was already
      stopped -- clicking it then took the "stop" branch below, but CQstart's
      own "if tmrCQ.Enabled=True" guard silently did nothing, so the button
      never recovered. }
    if dmData.DebugLevel >=1 then
      Writeln('btnCQstartClick: tmrCQ.Enabled=',tmrCQ.Enabled,' Font.Color=',ColorToString(btnCQstart.Font.Color),' Caption=',btnCQstart.Caption);
    if not tmrCQ.Enabled then
     begin
      CQstart(true);
      lblCqMode.Caption:=frmTRXControl.GetRawMode;
      lblCqFreq.Caption := FormatFloat('0.00',frmTRXControl.GetFreqkHz);
      edtCall.SetFocus;
     end
  else
     Cqstart(false);
end;

{ Puts btnCQstart's visuals back to the idle state. Called by CQstart(false)
  indirectly via the caption/color lines below, and directly by every place
  that force-disables tmrCQ outside of CQstart (FormHide/FormClose/FormShow)
  so the button never shows red/'CQ n' while tmrCQ is already stopped. }
procedure TfrmContest.ResetCQButton;
begin
  btnCQstart.Font.Color:=clGreen;
  btnCQstart.Caption:='CQ start';
  btnCQstart.Repaint;
end;

procedure TfrmContest.CQstart(start:boolean);
begin
    if start and (tmrCQ.Enabled=False) then
   Begin
     btnCQstart.Font.Color:=clRed;
     btnCQstart.Repaint;
     tmrCQ.Enabled:=True;
     tmrCQTimer(nil);
   end
  else
   Begin
     if (tmrCQ.Enabled=True) then
      begin
       tmrCQ.Enabled:=false;
       CQcount:=0;
       ResetCQButton;
       if Assigned(frmNewQSO.CWint) then
        frmNewQSO.CWint.StopSending;
      end;
   end;
end;
 
procedure TfrmContest.tmrCQTimer(Sender: TObject);
begin
  if (CQcount<spCQrepeat.Value) then
     Begin
      inc(CQcount);
      btnCQstart.Caption:='CQ '+IntToStr(CQcount);
      SendFmemory(VK_F1);
      exit;
     end;
  CQstart(false);
end;

procedure TfrmContest.spCQperiodChange(Sender: TObject);
begin
    tmrCQ.Interval:=spCQperiod.Value;
end;

procedure TfrmContest.btClearQsoClick(Sender : TObject);
begin
  frmNewQSO.ClearAll;
  initInput
end;

procedure TfrmContest.chkHintChange(Sender: TObject);
var
   i      :integer;
   chk,rb :TCheckBox;
   b      :boolean;

begin
   b:=cmbContestName.ShowHint;
   try
    for i := 0 to frmContest.ComponentCount - 1 do
    begin
      if frmContest.Components[i] is TCheckBox then
      begin
        chk := frmContest.Components[i] as TCheckBox;
        chk.ShowHint:=not b ;
      end;
    end;
    spCQperiod.ShowHint:=not b;
    spCQrepeat.ShowHint:=not b;
    btnCQStart.ShowHint:=not b;
    rbDupeCheck.ShowHint:=not b;
    btDupChkStart.ShowHint:=not b;
    chkDupeBand.ShowHint:=not b;
    chkDupeMode.ShowHint:=not b;
    rbIgnoreDupes.ShowHint:=not b;;
    chkDupeByName.ShowHint:=not b;
    cmbContestName.ShowHint:=not b;
    mStatus.ShowHint:=not b;
    lblCqMode.ShowHint:=not b;
    lblCqFreq.ShowHint:=not b;
    lblQSOSince.ShowHint:=not b;
    lblRate10.ShowHint:=not b;
    lblRate60.ShowHint:=not b;
   finally
   end;
end;

procedure TfrmContest.chkNoNrChange(Sender: TObject);
Begin
  SetTabOrders;
end;

procedure TfrmContest.chkNRIncChange(Sender: TObject);
begin
  if chkNRInc.Checked then
          chkNRString.Checked := False;
  SetTabOrders;
end;

procedure TfrmContest.chkNRIncClick(Sender : TObject);
begin
  if chkNRInc.Checked and (edtSTX.Text = '') then
    begin
      edtSTX.Text := '001';
      edtCall.SetFocus
    end
end;

procedure TfrmContest.chkNRStringChange(Sender: TObject);
begin
  if chkNRString.Checked then
               Begin
                   chkNRInc.Checked:=false;
                   edtSTX.Text:='';
                   edtSRX.Text:='';
               end;

end;

procedure TfrmContest.chkQspChange(Sender: TObject);
begin
  SetTabOrders;
end;

procedure TfrmContest.chkSetFilterClick(Sender: TObject);

begin
  if chkSetFilter.Checked then
   Begin
    if(cmbContestName.Text <>'') then
     Begin
      dmData.qCQRLOG.Close;
      dmData.qCQRLOG.SQL.Text :=  'SELECT * FROM view_cqrlog_main_by_qsodate WHERE contestname='
                                   + QuotedSqlStr(cmbContestName.Text);
      if dmData.DebugLevel >=1 then
        Writeln(dmData.qCQRLOG.SQL.Text);
      if dmData.trCQRLOG.Active then
        dmData.trCQRLOG.Rollback;
      dmData.trCQRLOG.StartTransaction;
      dmData.qCQRLOG.Open;
      dmData.IsFilter := True;
      frmMain.sbMain.Panels[2].Text := 'Filter is ACTIVE!';
      WasContestName:=cmbContestName.Text;
     end;
   end
  else
   if dmData.IsFilter then
        frmMain.acCancelFilterExecute(nil);

  if ContestReady then
                edtCall.SetFocus;
end;

procedure TfrmContest.chkSetFilterMouseUp(Sender: TObject;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if (Button=mbRight) and chkSetFIlter.Checked then
   Begin
    AdifExp.Checked:=False;
    AdifExp.ShortCut:=0000;
    CabrilloExp.Checked:=False;
    EdiExp.Checked:=False;
    popQuickExport.PopUp;
   end;
end;

procedure TfrmContest.chkSpaceChange(Sender: TObject);
begin

end;

procedure TfrmContest.chkSPClick(Sender: TObject);
begin
     if chkSP.Checked then
     Begin
        lblCall.Font.Color:=clRed;
        lblRSTs.Font.Color:=clRed;
        lblNRs.Font.Color:=clRed;
        lblMSGs.Font.Color:=clRed;
     end
    else
     Begin
        lblCall.Font.Color:=clGreen;
        lblRSTs.Font.Color:=clGreen;
        lblNRs.Font.Color:=clGreen;
        lblMSGs.Font.Color:=clGreen;
     end;
   cqrini.WriteBool('CW','S&P',chkSP.Checked);
   frmNewQSO.UpdateFKeyLabels;
end;

procedure TfrmContest.chkTrueRSTChange(Sender: TObject);
begin
  SetTabOrders;
end;

procedure TfrmContest.chkTabAllChange(Sender: TObject);
begin
  SetTabOrders;
end;

// Swap the screen positions of NR r and MSG r (labels + edits). Only the
// anchors change; tab order, field contents and save logic are untouched.
procedure TfrmContest.chkMsgUpperChange(Sender: TObject);
begin
  if chkMsgUpper.Checked then
  begin
    edtSRXStr.CharCase := ecUppercase;
    edtSRXStr.Text := UpperCase(edtSRXStr.Text);
  end
  else
    edtSRXStr.CharCase := ecNormal;
  cqrini.WriteBool('frmContest', 'MsgUpper', chkMsgUpper.Checked);
end;

procedure TfrmContest.chkPosRevChange(Sender: TObject);
begin
  if chkPosRev.Checked then
  begin
    edtSRXStr.AnchorSideLeft.Control := edtRSTr;
    edtSRX.AnchorSideLeft.Control    := edtSRXStr;
    lblMSGr.AnchorSideLeft.Control   := edtSRXStr;
    lblNRr.AnchorSideLeft.Control    := edtSRX;
    lblNRr.AnchorSideTop.Control     := lblRSTr;
    lblMSGr.AnchorSideTop.Control    := lblRSTr;
    cmbContestName.AnchorSideRight.Control := edtSRX;
  end
  else
  begin
    edtSRX.AnchorSideLeft.Control    := edtRSTr;
    edtSRXStr.AnchorSideLeft.Control := edtSRX;
    lblNRr.AnchorSideLeft.Control    := edtSRX;
    lblMSGr.AnchorSideLeft.Control   := edtSRXStr;
    lblNRr.AnchorSideTop.Control     := lblRSTr;
    lblMSGr.AnchorSideTop.Control    := lblNRr;
    cmbContestName.AnchorSideRight.Control := edtSRXStr;
  end;
  cqrini.WriteBool('frmContest', 'PosRev', chkPosRev.Checked);
  SetTabOrders;
end;

procedure TfrmContest.cmbContestNameChange(Sender: TObject);

begin
  cmbContestName.Caption:= dmUtils.NoNonAsciiChrs(cmbContestName.Caption,True);
  //cmbContestName.SelStart:=length(cmbContestName.Caption);
end;

procedure TfrmContest.cmbContestNameEnter(Sender: TObject);
begin
  tmrScore.Enabled:=False;
  WasContestName:=cmbContestName.Text;
end;

procedure TfrmContest.cmbContestNameExit(Sender: TObject);
var
   f: integer;

begin
    cmbContestName.Text:= Trim(ExtractWord(1,cmbContestName.Text,['|']));

    // 【新機能】選択中コンテストに応じてマルチ表ボタンの有効/グレーアウトを更新(常に1回だけ実行)
    UpdateALLJAMultButtonState;

    if (cmbContestName.Text='') then
       begin
         UseStatus:=-1; //no Contest name, noStatus
         FStatusBuf.Clear;
         FlushStatusLines;
         sgStatus.Visible:=False;
         gbStatus.Visible:=False;
         if chkSetFilter.Checked then
             chkSetFilter.Checked:=false;
         WasContestName:='';
         tmrScore.Enabled:=False;
         Exit;
       end;

    gbStatus.Visible:=True;
    WarnIfDupeFromTooLate;
    RefreshBandMapStars;    //no-op unless the contest name / rule / date changed since the last refresh

    //this happen when Contest window is opened with saved value of SetFilter and ContestName
    if  chkSetFilter.Checked and (not dmData.IsFilter) and ContestReady then
             chkSetFilterClick(nil);

    //contest name changed while filter was active
    if (WasContestName <> cmbContestName.Text) and chkSetFilter.Checked and dmData.IsFilter  then
             chkSetFilterClick(nil);

    if ((pos('MWC',uppercase(cmbContestName.Text))>0)
     or (pos('OK1WC',uppercase(cmbContestName.Text))>0)) then
      Begin
        if (WasContestNameChange <> cmbContestName.Text) then
         Begin //do some presets
           frmTRXControl.DisableRitXit;
           chkSpace.Checked:=true;
           chkTrueRST.Checked:=false;
           chkNRInc.Checked:=true;
           chkQsp.Checked:=false;
           chkSP.Checked:=true;
           chkNoNr.Checked:=false;
           chkLoc.Checked:=false;
           rbDupeCheck.Checked:=true;
           chkMarkDupe.Checked:=true;
           chkHint.Checked:=false;
           chkNRString.Checked:=false;
           WasContestNameChange :=cmbContestName.Text
         end;
        RunContestStatus(cskMWC); //OK1WC memorial contest
        tmrScore.Enabled:=True;
        Exit;
      end;

    if (pos('NAC',uppercase(cmbContestName.Text))>0) then
      Begin
        if (WasContestNameChange <> cmbContestName.Text) then
         Begin //do some presets
           frmTRXControl.DisableRitXit;
           mnuGridClick(nil);
           chkSpace.Checked:=true;
           chkTrueRST.Checked:=false;
           chkNRInc.Checked:=false;
           edtSTX.Text:='';
           edtSTXStr.Text:='';
           chkQsp.Checked:=false;
           chkSP.Checked:=true;
           chkNoNr.Checked:=true;
           chkLoc.Checked:=true;
           rbDupeCheck.Checked:=true;
           chkMarkDupe.Checked:=true;
           chkHint.Checked:=false;
           chkNRString.Checked:=false;
           WasContestNameChange :=cmbContestName.Text
         end;
        RunContestStatus(cskNAC); //Nordic V,U,SHF activity contest
        tmrScore.Enabled:=True;
        Exit;
      end;

    if ((pos('SRAL',uppercase(cmbContestName.Text))>0)
     and (pos('FT8',uppercase(cmbContestName.Text))>0)) then
      Begin
        if (WasContestNameChange <> cmbContestName.Text) then
         Begin //do some presets
           frmTRXControl.DisableRitXit;
           mnuGridClick(nil);
           chkSpace.Checked:=true;
           chkTrueRST.Checked:=false;
           chkNRInc.Checked:=false;
           edtSTX.Text:='';
           edtSTXStr.Text:='';
           chkQsp.Checked:=false;
           chkSP.Checked:=true;
           chkNoNr.Checked:=true;
           chkLoc.Checked:=true;
           rbDupeCheck.Checked:=true;
           chkMarkDupe.Checked:=true;
           chkHint.Checked:=false;
           chkNRString.Checked:=false;
           WasContestNameChange :=cmbContestName.Text
         end;
        RunContestStatus(cskSRAL); //SRAL FT8 contest for OH stations
        tmrScore.Enabled:=True;
        Exit;
      end;

    if ContestStatusKind(cmbContestName.Text) = cskFieldDay then
    begin

      // --- 入力検証(バリデーション)を無効化する設定 ---
      chkLoc.Checked      := True;  // 欄自体は表示させる
      chkNRString.Checked := True;  // 文字列として扱う（これで数字が打てるようになる）

      // グリッドロケーターとしての自動修正や検証を無効化
      // CQRLOG内部でこれらがチェックされていると数字入力が弾かれます
      chkHint.Checked     := False;

      // 強制的に「何でも入力できる」状態にする
      edtSRXStr.Enabled   := True;
      edtSRXStr.ReadOnly  := False;
      edtSRXStr.NumbersOnly := False; // 数字も文字も両方許可

      // 重要：イベントハンドラを空にする（グリッドロケーター形式チェックの回避）
      edtSRXStr.OnExit    := nil;
      edtSRXStr.OnKeyUp   := nil;
      edtSRXStr.OnKeyPress := nil;

      edtSTXStr.Enabled   := True;
      edtSTXStr.ReadOnly  := False;
      edtSTXStr.OnExit    := nil;

      // 統計表示へ
      RunContestStatus(cskFieldDay);
      tmrScore.Enabled := True;
      WasContestNameChange := cmbContestName.Text;
      Exit;
    end;

    if (pos('JARL-6MANDDOWN', uppercase(cmbContestName.Text)) > 0) then
    begin
      RunContestStatus(cskAllJa);
      tmrScore.Enabled := True;
      WasContestNameChange := cmbContestName.Text;
      Exit;
    end;

    if (pos('JARL-ALLJA', uppercase(cmbContestName.Text)) > 0) then
    begin

      // --- 入力検証(バリデーション)を無効化する設定 ---
      chkLoc.Checked      := True;  // 欄自体は表示させる
      chkNRString.Checked := True;  // 文字列として扱う（これで数字が打てるようになる）

      // グリッドロケーターとしての自動修正や検証を無効化
      // CQRLOG内部でこれらがチェックされていると数字入力が弾かれます
      chkHint.Checked     := False;

      // 強制的に「何でも入力できる」状態にする
      edtSRXStr.Enabled   := True;
      edtSRXStr.ReadOnly  := False;
      edtSRXStr.NumbersOnly := False; // 数字も文字も両方許可

      // 重要：イベントハンドラを空にする（グリッドロケーター形式チェックの回避）
      edtSRXStr.OnExit    := nil;
      edtSRXStr.OnKeyUp   := nil;
      edtSRXStr.OnKeyPress := nil;

      edtSTXStr.Enabled   := True;
      edtSTXStr.ReadOnly  := False;
      edtSTXStr.OnExit    := nil;

      // 統計表示へ
      RunContestStatus(cskAllJa);
      tmrScore.Enabled := True;
      WasContestNameChange := cmbContestName.Text;
      Exit;
    end;
    
    // おいでませ山口コンテスト判定
    if (pos('ALLYAMAGUCHI', uppercase(cmbContestName.Text)) > 0) then
    begin
      // バリデーション解除 (タイマー内直書き)
      chkLoc.Checked      := True;
      chkNRString.Checked := True;
      chkHint.Checked     := False;
      edtSRXStr.Enabled   := True;
      edtSRXStr.ReadOnly  := False;
      edtSRXStr.NumbersOnly := False; 
      // ロケーターチェック関連のイベントを無効化
      edtSRXStr.OnExit     := nil;
      edtSRXStr.OnKeyUp    := nil;
      edtSRXStr.OnKeyPress := nil;
      edtSTXStr.OnExit     := nil;
      RunContestStatus(cskYamaguchi); // 集計実行
      // タイマーを有効にして自動更新を開始
      tmrScore.Enabled := True;
      WasContestNameChange := cmbContestName.Text;
      Exit;
    end;

// オール三重コンテスト (ALL MIE) の判定
    if (pos('ALLMIE', uppercase(cmbContestName.Text)) > 0) or (pos('三重', cmbContestName.Text) > 0) then
    begin
      // --- 入力環境の最適化 ---
      // 1. 交換ナンバー（年齢+符号）を文字列として自由に打てるようにする
      chkLoc.Checked      := True;  // Exchange欄を有効化
      chkNRString.Checked := True;  // ロケーター検証ではなく「文字列」として扱う
      chkHint.Checked     := False; // 入力補完（ヒント）による誤変換を防止

      // 2. 入力フィールド（edtSRXStr / edtSTXStr）の制限解除
      // NumbersOnlyをFalseにすることで "20ME" などの混在入力を許可
      edtSRXStr.Enabled     := True;
      edtSRXStr.ReadOnly    := False;
      edtSRXStr.NumbersOnly := False; 

      // 3. 既存のバリデーション・イベントを無効化
      // これを nil にしないと、フォーカスが外れた際にグリッドロケーター形式チェックが走り
      // 「Invalid Locator」エラーで入力を弾かれることがあります
      edtSRXStr.OnExit      := nil;
      edtSRXStr.OnKeyUp     := nil;
      edtSRXStr.OnKeyPress  := nil;

      edtSTXStr.Enabled     := True;
      edtSTXStr.ReadOnly    := False;
      edtSTXStr.OnExit      := nil;

      // --- 統計表示の実行 ---
      // 先ほど作成した三重コンテスト専用の集計ロジックを呼び出す
      RunContestStatus(cskMie);

      // タイマーを有効にして自動更新を開始
      tmrScore.Enabled := True;
      WasContestNameChange := cmbContestName.Text;
      Exit;
    end;
    
    if (Pos('JAQRPSPRINT', uppercase(cmbContestName.Text)) > 0) then
    begin

      // --- バリデーション解除設定 ---
      chkLoc.Checked      := True;  // 欄有効
      chkNRString.Checked := True;  // 文字列扱い
      chkHint.Checked     := False; // 補完無効
      
      edtSRXStr.Enabled     := True;
      edtSRXStr.ReadOnly    := False;
      edtSRXStr.NumbersOnly := False; // P/Q入力を許可

      // ロケーター形式チェックによるエラーを完全に封殺
      edtSRXStr.OnExit      := nil;
      edtSRXStr.OnKeyUp     := nil;
      edtSRXStr.OnKeyPress  := nil;
      edtSTXStr.OnExit      := nil;

      // 集計実行
      RunContestStatus(cskQRP);

      tmrScore.Enabled := True;
      WasContestNameChange := cmbContestName.Text;
      Exit;
    end;

    // any other contest with a definition file (contests/*.ini)
    if ContestRules.FindRule(cmbContestName.Text) <> nil then
    begin
      if (WasContestNameChange <> cmbContestName.Text) then
        frmTRXControl.DisableRitXit;
      WasContestNameChange := cmbContestName.Text;
      sgStatus.Visible := False;
      UseStatus := 15;
      RunContestStatus(cskMultTable);
      tmrScore.Enabled := True;
      Exit;
    end;

    {
    //if you create a Status procedure you can call it here
    if (pos('xxxx',uppercase(cmbContestName.Text))>0) then
      Begin
        UseStatus:=4; //Next status counting procedure to be #4
        xxxxStatus;
        Exit;
      end;
     }
     if (WasContestNameChange <> cmbContestName.Text) then
        frmTRXControl.DisableRitXit;
     WasContestNameChange :=cmbContestName.Text;
     UseStatus:=0;  //Common status display for contests where name is not '' and does not fit to any above
     for f:=10 to 20 do
      sgStatus.Columns.Items[f-9].Visible:=popCommonStatus.Items[f].Checked;
     tmrScore.Enabled:=True;
     try
       CommonStatus;
     finally
       FlushStatusLines
     end;
end;

procedure TfrmContest.edtRSTrEnter(Sender: TObject); //launch memory key F2 when RSTr,NRr or MSGr is entered
begin
   if FmemorySent then exit;

    //send macro F2
    if ((not chkSP.Checked) and (length(edtCall.Text)>2)) then
             Begin
                FmemorySent:=true;
                SendFmemory(VK_F2);
              end;
end;

procedure TfrmContest.edtRSTsEnter(Sender: TObject);
begin
  if chkTrueRST.Checked then
     Begin
          edtRSTs.Text:='';
          edtRSTr.Text:='';
     end;
end;

procedure TfrmContest.edtSRXStrKeyPress(Sender: TObject; var Key: char);
begin
   if ((chkLoc.Checked) and (MsgIs=1 ))then
                         dmUtils.KeyInLoc(edtSRXStr.Text,Key);
end;

procedure TfrmContest.edtSTXStrChange(Sender: TObject);
begin
  edtSTXStr.Text := dmUtils.NoNonAsciiChrs(edtSTXStr.Text, true);
  edtSTXStr.SelStart:=length(edtSTXStr.Text);
end;

procedure TfrmContest.edtSTXStrKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
   if ((Key = VK_SPACE) and (chkSpace.Checked)) then
  begin
    Key := 0;
    SelectNext(Sender as TWinControl, True, True);
  end;
end;

procedure TfrmContest.lblCqFreqClick(Sender: TObject);
var
   f:double;
Begin
 if TryStrToFloat(lblCqFreq.Caption,f) then
     frmtrxcontrol.SetModeFreq(lblCqMode.Caption,lblCqFreq.Caption);
end;

procedure TfrmContest.edtCallChange(Sender: TObject);
var
  i : Integer;
  t : String;
begin
  //pasted text is not filtered by edtCallKeyPress: keep letters, digits and '/' only
  t := '';
  for i := 1 to Length(edtCall.Text) do
    if edtCall.Text[i] in ['a'..'z','A'..'Z','0'..'9','/'] then
      t := t + UpCase(edtCall.Text[i]);
  if t <> edtCall.Text then
  begin
    edtCall.Text := t;            //runs this handler again with the clean text
    edtCall.SelStart := Length(t);
    exit
  end;
  CQstart(false);
  if frmSCP.Showing and (Length(edtCall.Text)>2) then
    frmSCP.mSCP.Text := dmData.GetSCPCalls(edtCall.Text)
  else
    frmSCP.mSCP.Clear;
  CheckDupe(edtCall.Text);
  if not (edtCall.Text='') then //This prevents focus move to NewQSO when edtCall deleted to empty
      frmNewQSO.edtCall.text:=edtCall.Text;

end;

procedure TfrmContest.edtCallKeyDown(Sender: TObject; var Key: word;
  Shift: TShiftState);
begin
  //with Ctrl held only the Ctrl+letter rule below applies: the allow-list zeroed the Ctrl key's own KeyDown
  //(VK_CONTROL), and Qt then did not run copy / cut / paste / undo
  if ssCtrl in Shift then
  begin
    if (key in [VK_A..VK_Z]) and not (key in [VK_C, VK_X, VK_V, VK_Z]) then
      Key := 0;
    exit
  end;

  if ((Key = VK_SPACE) and (chkSpace.Checked)) then
  begin
    Key := 0;
    SelectNext(Sender as TWinControl, True, True);
  end;

  if not (key in [VK_A..VK_Z, VK_0..VK_9, VK_NUMPAD0..VK_NUMPAD9,
    VK_TAB, VK_LCL_SLASH, VK_DELETE,VK_BACK,VK_RIGHT,VK_LEFT,
    VK_HOME,VK_DIVIDE, VK_END]) then
     key := 0;

  //Ctrl+C / Ctrl+X / Ctrl+V / Ctrl+Z work as in every edit field (they were blocked: Ctrl+C copied nothing and the
  //clipboard kept older text); the other Ctrl+letter keys stay blocked here (Ctrl+A is handled by FormKeyDown)
  if (Shift = [ssCTRL]) then
    if (key in [VK_A..VK_Z]) and not (key in [VK_C, VK_X, VK_V, VK_Z]) then  Key:=0;
end;

procedure TfrmContest.edtCallKeyPress(Sender: TObject; var Key: char);
begin
  //#3 #22 #24 #26 = Ctrl+C / V / X / Z: let the edit copy, paste, cut and undo (edtCallChange cleans pasted text)
  if not (key in ['a'..'z','A'..'Z', '0'..'9',
    '/',#08,#3,#22,#24,#26,#127]) then
    key := #0;
end;

procedure TfrmContest.edtSRXChange(Sender: TObject);
begin
  frmNewQSO.edtContestSerialReceived.Text:=edtSRX.Text;
end;

procedure TfrmContest.edtSRXStrChange(Sender: TObject);
var
   Key:char;
begin
  edtSRXStr.Text := dmUtils.NoNonAsciiChrs(edtSRXStr.Text, true);
  if (UseStatus = 14) or chkMsgUpper.Checked then // JARL-FieldDay / MSGr UPPER: 大文字化
    edtSRXStr.Text := UpperCase(edtSRXStr.Text);
  edtSRXStr.SelStart:=length(edtSRXStr.Text);
  if ((chkLoc.Checked) and (MsgIs=1 ))then
  begin
   edtSRXStr.Text := dmUtils.StdFormatLocator(edtSRXStr.Text);
   edtSRXStr.SelStart := Length(edtSRXStr.Text);
   edtSRXStr.SelLength:=0;
   if ( Length(edtSRXStr.Text) in [1,3,5] )then
       edtSRXStr.Font.Color:=clRed
      else
       edtSRXStr.Font.Color:=clDefault;
   if ( Length(edtSRXStr.Text) > 6 )then
          edtSRXStr.Text:=copy(edtSRXStr.Text,1,6); //accept only 6chr locator input here
  end;
  frmNewQSO.edtContestExchangeMessageReceived.Text:=edtSRXStr.Text;
end;
procedure TfrmContest.edtSRXExit(Sender: TObject);
begin
  ChkSerialNrUpd(False); //just save it
end;

procedure TfrmContest.edtSTXStrEnter(Sender: TObject);
begin
  if chkQsp.Checked then
   QspMsg;
end;

procedure TfrmContest.edtSTXStrExit(Sender: TObject);
begin
  ChkSerialNrUpd(False); //just save it
end;

procedure TfrmContest.edtSTXExit(Sender: TObject);
begin
  ChkSerialNrUpd(False); //just save it
end;

procedure TfrmContest.edtSTXKeyPress(Sender: TObject; var Key: char);
begin
  if chkNRString.Checked then
   begin
    //#3 #22 #24 #26 = Ctrl+C / V / X / Z (copy, paste, cut, undo), #127 = Delete
    if not (key in ['0'..'9','A'..'Z','a'..'z', chr(VK_SPACE), chr(VK_DELETE), chr(VK_BACK),
    chr(VK_RIGHT), chr(VK_LEFT), #3, #22, #24, #26, #127]) then
                                  key := #0;
   end
  else
   begin
    if not (key in ['0'..'9', chr(VK_SPACE), chr(VK_DELETE), chr(VK_BACK),
    chr(VK_RIGHT), chr(VK_LEFT), #3, #22, #24, #26, #127]) then
                                  key := #0;
   end;
end;

destructor TfrmContest.Destroy;
begin
  inherited Destroy;
  FreeAndNil(FStatusBuf)
end;

procedure TfrmContest.FormCreate(Sender: TObject);
begin
  ContestReady:=False;
  WasContestName:='';
  WasContestNameChange:='';
  frmContest.KeyPreview := True;
  FStatusBuf := TStringList.Create;
  FStatusShown := #0;
  dmUtils.InsertContests(cmbContestName);
  sgStatus.Cells[0,0]:='Settings';
  sgStatus.Cells[0,1]:='QSOs';
  sgStatus.Cells[0,2]:='DXs';
  sgStatus.Cells[0,3]:='Ctrys';
  sgStatus.Cells[0,4]:='DXCtrys';
  sgStatus.Cells[0,5]:='OwnCtrys';
  sgStatus.Cells[0,6]:='MMults';
  sgStatus.Cells[0,7]:='Dupes';
  sgStatus.ColWidths[0]:=80;
end;
procedure TfrmContest.SaveSettings;
var
  f       :integer;
begin
  dmUtils.SaveWindowPos(Self);
  cqrini.WriteString('frmContest', 'ContestName', cmbContestName.Text);

  cqrini.WriteBool('frmContest', 'TabAll', chkTabAll.Checked);
  cqrini.WriteBool('frmContest', 'PosRev', chkPosRev.Checked);
  cqrini.WriteBool('frmContest', 'MsgUpper', chkMsgUpper.Checked);
  cqrini.WriteBool('frmContest', 'ShowHint', chkHint.Checked);
  cqrini.WriteBool('frmContest', 'SetFilter', chkSetFilter.Checked);
  cqrini.WriteInteger('frmContest','CQperiod',spCQperiod.Value);
  cqrini.WriteInteger('frmContest','CQrepeat',spCQrepeat.Value);

  cqrini.WriteBool('frmContest', 'DupeCheck', rbDupeCheck.Checked);
  cqrini.WriteBool('frmContest', 'DupeBand', chkDupeBand.Checked);
  cqrini.WriteBool('frmContest', 'NoMode4Dupe', chkDupeMode.Checked);   //old key reused as the Mode flag
  cqrini.WriteBool('frmContest', 'IgnoreDupes', rbIgnoreDupes.Checked);
  cqrini.WriteBool('frmContest', 'DupeByName', chkDupeByName.Checked);
  cqrini.WriteString('frmContest', 'DupeFrom', DupeFromDate);
  cqrini.WriteBool('frmContest', 'MarkDupe', chkMarkDupe.Checked);

  cqrini.WriteBool('frmContest', 'SpaceIsTab', chkSpace.Checked);
  cqrini.WriteBool('frmContest', 'TrueRST', chkTrueRST.Checked);
  cqrini.WriteBool('frmContest', 'NRInc', chkNRInc.Checked);
  cqrini.WriteBool('frmContest', 'NRString', chkNRString.Checked);
  cqrini.WriteBool('frmContest', 'QSP', chkQsp.Checked);
  cqrini.WriteBool('frmContest', 'NoNR', chkNoNr.Checked);
  cqrini.WriteBool('frmContest', 'Loc', chkLoc.Checked);
  cqrini.WriteString('frmContest','MsgIsStr',chkLoc.Caption);
  cqrini.WriteInteger('frmContest','MsgIs',MsgIs);

  cqrini.WriteString('frmContest', 'STX', edtSTX.Text);
  cqrini.WriteString('frmContest', 'STXStr', edtSTXStr.Text);

  cqrini.WriteBool('frmContest', 'SP', chkSP.Checked);

  cqrini.WriteBool('frmContest', 'mnuQSOcount',mnuQSOcount.Checked);
  cqrini.WriteBool('frmContest', 'mnuDXQSOCount',mnuDXQSOCount.Checked);
  cqrini.WriteBool('frmContest', 'mnuCountyrCountAll',mnuCountyrCountAll.Checked);
  cqrini.WriteBool('frmContest', 'mnuDXCountryCount',mnuDXCountryCount.Checked);
  cqrini.WriteBool('frmContest', 'mnuDXCountryList',mnuDXCountryList.Checked);
  cqrini.WriteBool('frmContest', 'mnuOwnCountryCount',mnuOwnCountryCount.Checked);   //was mnuDXCountryList twice
  cqrini.WriteBool('frmContest', 'mnuOwnCountryList',mnuOwnCountryList.Checked);
  cqrini.WriteBool('frmContest', 'mnuMsgMultipCount',mnuMsgMultipCount.Checked);
  cqrini.WriteBool('frmContest', 'mnuMsgMultipList',mnuMsgMultipList.Checked);
  cqrini.WriteBool('frmContest', 'mnuModeRelated',mnuModeRelated.Checked);
  cqrini.WriteBool('frmContest', 'Band_160',Band_160.Checked);
  cqrini.WriteBool('frmContest', 'Band_80',Band_80.Checked);
  cqrini.WriteBool('frmContest', 'Band_40',Band_40.Checked);
  cqrini.WriteBool('frmContest', 'Band_20',Band_20.Checked);
  cqrini.WriteBool('frmContest', 'Band_15',Band_15.Checked);
  cqrini.WriteBool('frmContest', 'Band_10',Band_10.Checked);
  cqrini.WriteBool('frmContest', 'Band_6',Band_6.Checked);
  cqrini.WriteBool('frmContest', 'Band_4',Band_4.Checked);
  cqrini.WriteBool('frmContest', 'Band_2',Band_2.Checked);
  cqrini.WriteBool('frmContest', 'Band_070',Band_070.Checked);
  cqrini.WriteBool('frmContest', 'Band_023',Band_023.Checked);


end;
procedure TfrmContest.FormClose(Sender: TObject; var CloseAction: TCloseAction);
Begin
   ContestReady:=False;
   SaveSettings;
   cqrini.WriteBool('CW','S&P',True);  //set default CW memories
   frmNewQSO.UpdateFKeyLabels;
   tmrScore.Enabled:=false;
   tmrESC2.Enabled:=false;
   tmrCQ.Enabled:=false;
   ResetCQButton;
   if dmData.IsFilter then
        frmMain.acCancelFilterExecute(nil);
end;

procedure TfrmContest.FormHide(Sender: TObject);
begin
  frmNewQSO.pnlContest.Visible := false;
  dmUtils.SaveWindowPos(Self);
  FStarKey := '';   //Band map slots added while the window is hidden get no star: recompute at the next show
  tmrScore.Enabled:=false;
  tmrESC2.Enabled:=false;
  tmrCQ.Enabled:=false;
  ResetCQButton;
  frmContest.Hide;
end;

procedure TfrmContest.FormShow(Sender: TObject);
var
  f: integer;

begin
  frmNewQSO.pnlContest.Visible := true;
  dmUtils.LoadWindowPos(Self);

  chkTabAll.Checked         := cqrini.ReadBool('frmContest', 'TabAll', False);
  chkPosRev.Checked         := cqrini.ReadBool('frmContest', 'PosRev', False);
  chkMsgUpper.Checked       := cqrini.ReadBool('frmContest', 'MsgUpper', False);
  chkHint.Checked           := cqrini.ReadBool('frmContest', 'ShowHint', True);
  spCQperiod.Value          :=cqrini.ReadInteger('frmContest','CQperiod',5000);
  spCQrepeat.Value          :=cqrini.ReadInteger('frmContest','CQrepeat',1);

  rbDupeCheck.Checked       := cqrini.ReadBool('frmContest', 'DupeCheck', True);
  chkDupeBand.Checked       := cqrini.ReadBool('frmContest', 'DupeBand', True);
  chkDupeMode.Checked       := cqrini.ReadBool('frmContest', 'NoMode4Dupe', False);
  rbIgnoreDupes.Checked     := cqrini.ReadBool('frmContest', 'IgnoreDupes', False);
  if not rbIgnoreDupes.Checked then
    rbDupeCheck.Checked := True;   //old configs stored NoMode4Dupe as a third radio (DupeCheck=0): it is now the Mode check box
  chkDupeByName.Checked     := cqrini.ReadBool('frmContest', 'DupeByName', True);
  DupeFromDate              := cqrini.ReadString('frmContest', 'DupeFrom', FormatDateTime( 'yyyy-mm-dd',dmUtils.GetDateTime(0) )); //QSO dates in the log are UTC
  cqrini.WriteString('frmContest', 'DupeFrom', DupeFromDate);   //ContestDupeSql (dUtils) reads the ini key: keep it equal to the date shown here
  chkMarkDupe.Checked       := cqrini.ReadBool('frmContest', 'MarkDupe', True);
  chkSpace.Checked          := cqrini.ReadBool('frmContest', 'SpaceIsTab', False);
  chkTrueRST.Checked        := cqrini.ReadBool('frmContest', 'TrueRST', False);
  chkNRInc.Checked          := cqrini.ReadBool('frmContest', 'NRInc', False);
  chkNRString.Checked        := cqrini.ReadBool('frmContest', 'NRString', False);
  chkQsp.Checked            := cqrini.ReadBool('frmContest', 'QSP', False);
  chkNoNr.Checked           := cqrini.ReadBool('frmContest', 'NoNR', False);
  chkLoc.Checked            := cqrini.ReadBool('frmContest', 'Loc', False);
  chkLoc.Caption            :=cqrini.ReadString('frmContest','MsgIsStr','MSG is Grid');
  MsgIs                     :=cqrini.ReadInteger('frmContest','MsgIs',1); //defaults to MSG is Grid
  chkSP.Checked             := cqrini.ReadBool('frmContest', 'SP', False);

  edtSTX.Text               := cqrini.ReadString('frmContest', 'STX', '');
  ResetStx                  := edtSTX.Text;
  edtSTXStr.Text            := cqrini.ReadString('frmContest', 'STXStr', '');
  ResetStxStr               := edtSTXStr.Text;

  popSetMsg.Items[MsgIs].Checked:=true;

  mnuQSOcount.Checked       :=cqrini.ReadBool('frmContest', 'mnuQSOcount',True);
  mnuDXQSOCount.Checked     :=cqrini.ReadBool('frmContest', 'mnuDXQSOCount',True);
  mnuCountyrCountAll.Checked:=cqrini.ReadBool('frmContest', 'mnuCountyrCountAll',True);
  mnuDXCountryCount.Checked :=cqrini.ReadBool('frmContest', 'mnuDXCountryCount',True);
  mnuDXCountryList.Checked  :=cqrini.ReadBool('frmContest', 'mnuDXCountryList',True);
  mnuOwnCountryCount.Checked:=cqrini.ReadBool('frmContest', 'mnuOwnCountryCount',True);   //was mnuDXCountryList twice
  mnuOwnCountryList.Checked :=cqrini.ReadBool('frmContest', 'mnuOwnCountryList',True);
  mnuMsgMultipCount.Checked :=cqrini.ReadBool('frmContest', 'mnuMsgMultipCount',True);
  mnuMsgMultipList.Checked  :=cqrini.ReadBool('frmContest', 'mnuMsgMultipList',True);
  mnuModeRelated.Checked    :=cqrini.ReadBool('frmContest', 'mnuModeRelated',True);
  Band_160.Checked          :=cqrini.ReadBool('frmContest', 'Band_160',True);
  Band_80.Checked           :=cqrini.ReadBool('frmContest', 'Band_80',True);
  Band_40.Checked           :=cqrini.ReadBool('frmContest', 'Band_40',True);
  Band_20.Checked           :=cqrini.ReadBool('frmContest', 'Band_20',True);
  Band_15.Checked           :=cqrini.ReadBool('frmContest', 'Band_15',True);
  Band_10.Checked           :=cqrini.ReadBool('frmContest', 'Band_10',True);
  Band_6.Checked            :=cqrini.ReadBool('frmContest', 'Band_6',True);
  Band_4.Checked            :=cqrini.ReadBool('frmContest', 'Band_4',True);
  Band_2.Checked            :=cqrini.ReadBool('frmContest', 'Band_2',True);
  Band_070.Checked          :=cqrini.ReadBool('frmContest', 'Band_070',True);
  Band_023.Checked          :=cqrini.ReadBool('frmContest', 'Band_023',True);

  sbContest.Panels[0].Width := 450;
  sbContest.Panels[1].Width := 65;
  sbContest.Panels[2].Width := 65;
  sbContest.Panels[3].Width := 65;
  sbContest.Panels[4].Width := 20;
  lblSpeed.Caption:= frmNewQSO.sbNewQSO.Panels[4].Text;
  cmbContestName.Text := cqrini.ReadString('frmContest', 'ContestName','');
  btDupChkStart.Caption := DupeFromDate;
  MWC40:=0;
  MWC80:=0;

  MyAdif:= dmDXCC.id_country(cqrini.ReadString('Station', 'Call', ''), Now(), Mypfx, Mycont,  Mycountry, MyWAZ, Myposun, MyITU, Mylat, Mylong);
  mnuOwnCountryCount.Caption:=Mycont+' country count';
  mnuOwnCountryList.Caption:=Mycont+' country list';
  FmemorySent:=False;

  tmrCQ.Enabled:=False;
  tmrCQ.Interval:=spCQperiod.Value;
  tmrScore.Enabled:=(cmbContestName.Text<>'');
  CQcount:=0;
  ResetCQButton;
  chkSPClick(nil); //to set the right color to TX labels
  sgStatus.Visible:=False;

  InitInput;

  cmbContestName.Text       := cqrini.ReadString('frmContest', 'ContestName', '');
  chkSetFilter.Checked      := cqrini.ReadBool('frmContest', 'SetFilter', False);
  // 【新機能】FormShow時はcmbContestName.Textを直接設定するだけでcmbContestNameExit(OnExit)が
  // 発火しないため、マルチ表ボタンの有効/グレーアウト状態がここで別途更新されないまま
  // 一度も生成されない不具合があった。ここで明示的に呼び出して解消する。
  UpdateALLJAMultButtonState;
  ContestReady:=True; //indicates that all values are loaded and ready to go
  Application.QueueAsyncCall(@AsyncWarnDupeFrom, 0) //after the window is up, not inside FormShow
end;

procedure TfrmContest.MsgIsPopChk(nr:integer);
var i:integer ;
begin
   for i:=0 to popSetMsg.Items.Count-1 do
       popSetMsg.Items[i].Checked:=false;
   popSetMsg.Items[nr].Checked:=true;
end;

procedure TfrmContest.btnHelpClick(Sender : TObject);
begin
  ShowHelp
end;

procedure TfrmContest.mnuQSOcountClick(Sender: TObject);   //This works for all selections
var
   f:integer;
   p:TPoint;
Begin
  p:=popCommonStatus.PopupPoint;
  TMenuitem(Sender).checked:= not TMenuitem(Sender).checked;
  for f:=10 to 20 do                                            //redefine sgStatus grid's band columns visible
     sgStatus.Columns.Items[f-9].Visible:=popCommonStatus.Items[f].Checked;
  popCommonStatus.PopUp(p.x,p.y);
  //frmContest.Left,frmContest.Top);
end;

procedure TfrmContest.mnuReSetAllCountersClick(Sender: TObject);     //9
var
    f: integer;
    b: boolean;
    p:TPoint;
Begin
  p:=popCommonStatus.PopupPoint;
  b:= not popCommonStatus.Items[0].Checked;
  for f:=0 to 8 do
    popCommonStatus.Items[f].Checked:=b;
  popCommonStatus.PopUp(p.x,p.y);
end;

procedure TfrmContest.mnuReSetAllHFClick(Sender: TObject);
var
    f: integer;
    b: boolean;
    p:TPoint;
Begin
  p:=popCommonStatus.PopupPoint;
   b:= not popCommonStatus.Items[10].Checked;
   for f:=10 to 15 do
    begin
     popCommonStatus.Items[f].Checked:=b;
     sgStatus.Columns.Items[f-9].Visible:=popCommonStatus.Items[f].Checked;
    end;
  popCommonStatus.PopUp(p.x,p.y);
end;

procedure TfrmContest.mnuReSetAllVHFClick(Sender: TObject);
var
    f: integer;
    b: boolean;
    p:TPoint;
Begin
  p:=popCommonStatus.PopupPoint;
   b:= not popCommonStatus.Items[16].Checked;
   for f:=16 to 20 do
     begin
      popCommonStatus.Items[f].Checked:=b;
      sgStatus.Columns.Items[f-9].Visible:=popCommonStatus.Items[f].Checked;
     end;
   popCommonStatus.PopUp(p.x,p.y);
end;

procedure TfrmContest.SaveClick(Sender: TObject);            //11
var
  CTST : TIniFile;
  f:integer;
begin
  SaveDialog1.InitialDir := dmData.HomeDir;
  if SaveDialog1.Execute then
  begin
    if pos('.',SaveDialog1.FileName)=0 then
            SaveDialog1.FileName:=SaveDialog1.FileName+'.ctst'; //in case no extension
    CTST := TIniFile.Create(SaveDialog1.FileName);
    try
      CTST.WriteString('frmContest', 'ContestName', cmbContestName.Text);

      CTST.WriteBool('frmContest', 'SetFilter', chkSetFilter.Checked);
      CTST.WriteBool('frmContest', 'TabAll', chkTabAll.Checked);
      CTST.WriteBool('frmContest', 'PosRev', chkPosRev.Checked);
      CTST.WriteBool('frmContest', 'MsgUpper', chkMsgUpper.Checked);
      CTST.WriteBool('frmContest', 'ShowHint', chkHint.Checked);
      CTST.WriteInteger('frmContest','CQperiod',spCQperiod.Value);
      CTST.WriteInteger('frmContest','CQrepeat',spCQrepeat.Value);

      CTST.WriteBool('frmContest', 'DupeCheck', rbDupeCheck.Checked);
      CTST.WriteBool('frmContest', 'DupeBand', chkDupeBand.Checked);
      CTST.WriteBool('frmContest', 'NoMode4Dupe', chkDupeMode.Checked);
      CTST.WriteBool('frmContest', 'IgnoreDupes', rbIgnoreDupes.Checked);
      CTST.WriteBool('frmContest', 'DupeByName', chkDupeByName.Checked);
      CTST.WriteString('frmContest', 'DupeFrom', DupeFromDate);
      CTST.WriteBool('frmContest', 'MarkDupe', chkMarkDupe.Checked);

      CTST.WriteBool('frmContest', 'SpaceIsTab', chkSpace.Checked);
      CTST.WriteBool('frmContest', 'TrueRST', chkTrueRST.Checked);
      CTST.WriteBool('frmContest', 'NRInc', chkNRInc.Checked);
      CTST.WriteBool('frmContest', 'NRString', chkNRString.Checked);   //LoadClick reads 'NRString'

      CTST.WriteBool('frmContest', 'QSP', chkQsp.Checked);
      CTST.WriteBool('frmContest', 'NoNR', chkNoNr.Checked);
      CTST.WriteBool('frmContest', 'Loc', chkLoc.Checked);
      CTST.WriteString('frmContest','MsgIsStr',chkLoc.Caption);
      CTST.WriteInteger('frmContest','MsgIs',MsgIs);

      CTST.WriteString('frmContest', 'STX', edtSTX.Text);
      CTST.WriteString('frmContest', 'STXStr', edtSTXStr.Text);
      CTST.WriteBool('frmContest', 'SP', chkSP.Checked);

      CTST.WriteBool('frmContest', 'mnuQSOcount',mnuQSOcount.Checked);
      CTST.WriteBool('frmContest', 'mnuDXQSOCount',mnuDXQSOCount.Checked);
      CTST.WriteBool('frmContest', 'mnuCountyrCountAll',mnuCountyrCountAll.Checked);
      CTST.WriteBool('frmContest', 'mnuDXCountryCount',mnuDXCountryCount.Checked);
      CTST.WriteBool('frmContest', 'mnuDXCountryList',mnuDXCountryList.Checked);
      CTST.WriteBool('frmContest', 'mnuOwnCountryCount',mnuOwnCountryCount.Checked);   //was mnuDXCountryList twice
      CTST.WriteBool('frmContest', 'mnuOwnCountryList',mnuOwnCountryList.Checked);
      CTST.WriteBool('frmContest', 'mnuMsgMultipCount',mnuMsgMultipCount.Checked);
      CTST.WriteBool('frmContest', 'mnuMsgMultipList',mnuMsgMultipList.Checked);
      CTST.WriteBool('frmContest', 'mnuModeRelated',mnuModeRelated.Checked);
      CTST.WriteBool('frmContest', 'Band_160',Band_160.Checked);
      CTST.WriteBool('frmContest', 'Band_80',Band_80.Checked);
      CTST.WriteBool('frmContest', 'Band_40',Band_40.Checked);
      CTST.WriteBool('frmContest', 'Band_20',Band_20.Checked);
      CTST.WriteBool('frmContest', 'Band_15',Band_15.Checked);
      CTST.WriteBool('frmContest', 'Band_10',Band_10.Checked);
      CTST.WriteBool('frmContest', 'Band_6',Band_6.Checked);
      CTST.WriteBool('frmContest', 'Band_4',Band_4.Checked);
      CTST.WriteBool('frmContest', 'Band_2',Band_2.Checked);
      CTST.WriteBool('frmContest', 'Band_070',Band_070.Checked);
      CTST.WriteBool('frmContest', 'Band_023',Band_023.Checked);


      CTST.UpdateFile;
    finally
      FreeAndNil(CTST);
    end;
  end;
end;

procedure TfrmContest.sgStatusMouseUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var w,h:integer;
begin
  w:=sgStatus.ColWidths[0];
  h:=sgStatus.RowHeights[0];
  if ( (x<w) and (y<h) and (UseStatus=0) ) then
     popCommonStatus.PopUp;
end;

procedure TfrmContest.sgStatusPrepareCanvas(Sender: TObject; aCol,aRow: Integer; aState: TGridDrawState);
var
  f:integer;
  BandColor:TColor;
begin
   if (aCol = 0) and (aRow = 0)then
      sgStatus.Canvas.Brush.Color := clLime;
   for f:=0 to 10 do
    Begin
     if dUtils.cBands[ContestBandPtr[f]] = dmUtils.GetBandFromFreq(frmNewQSO.cmbFreq.Text) then
       Break;  //found current band
    end;
   { f reaches 11 (past ContestBandPtr's 0..10 range) when the current band
     never matched any of the 11 entries -- reading ContestBandPtr[11] there
     would be an out-of-bounds array access, so bail out before touching it. }
   if (f > 10) or (dUtils.cBands[ContestBandPtr[f]] <> dmUtils.GetBandFromFreq(frmNewQSO.cmbFreq.Text)) then
       exit;   //not in contest band list

   if ((Red(ColorToRGB(GetDefaultColor(dctBrush))))>$77) then
    Begin             //this is selected if background is light
      if cqrini.ReadBool('Fonts', 'GridGreenBar', False) then
       BandColor:=$E1A3A1
      else
       BandColor:=$CCFEFF;
    end
   else
    Begin             //this is selected if background is dark
      if cqrini.ReadBool('Fonts', 'GridGreenBar', False) then
       BandColor:=$054445        //this may need fixing!!!
      else
       BandColor:=$054445;
    end;

   if (aCol = f+2) and ((aRow >= 1) and (aRow <= 7)) then
      sgStatus.Canvas.Brush.Color := BandColor;
end;


procedure TfrmContest.LoadClick(Sender: TObject);          //12
  var
  CTST : TIniFile;
  f    : integer;
begin
 OpenDialog1.InitialDir := dmData.HomeDir;
 if OpenDialog1.Execute then
 begin
   CTST := TIniFile.Create(OpenDialog1.FileName);
   try
      cmbContestName.Text       := CTST.ReadString('frmContest', 'ContestName', '');
      chkSetFilter.Checked      := CTST.ReadBool('frmContest', 'SetFilter',False);
      chkTabAll.Checked         := CTST.ReadBool('frmContest', 'TabAll', False);
      chkPosRev.Checked         := CTST.ReadBool('frmContest', 'PosRev', False);
      chkMsgUpper.Checked       := CTST.ReadBool('frmContest', 'MsgUpper', False);

      chkHint.Checked           := CTST.ReadBool('frmContest', 'ShowHint', True);
      spCQperiod.Value          := CTST.ReadInteger('frmContest','CQperiod',5000);
      spCQrepeat.Value          := CTST.ReadInteger('frmContest','CQrepeat',1);
      rbDupeCheck.Checked       := CTST.ReadBool('frmContest', 'DupeCheck', True);
      chkDupeBand.Checked       := CTST.ReadBool('frmContest', 'DupeBand', True);
      chkDupeMode.Checked       := CTST.ReadBool('frmContest', 'NoMode4Dupe', False);
      rbIgnoreDupes.Checked     := CTST.ReadBool('frmContest', 'IgnoreDupes', False);
      if not rbIgnoreDupes.Checked then
        rbDupeCheck.Checked := True;
      chkDupeByName.Checked     := CTST.ReadBool('frmContest', 'DupeByName', True);
      DupeFromDate              := CTST.ReadString('frmContest', 'DupeFrom', FormatDateTime( 'yyyy-mm-dd',dmUtils.GetDateTime(0) )); //UTC date like FormShow
      cqrini.WriteString('frmContest', 'DupeFrom', DupeFromDate);   //ContestDupeSql (dUtils) reads the ini key
      btDupChkStart.Caption     := DupeFromDate;
      chkMarkDupe.Checked       := CTST.ReadBool('frmContest', 'MarkDupe', True);
      chkSpace.Checked          := CTST.ReadBool('frmContest', 'SpaceIsTab', False);
      chkTrueRST.Checked        := CTST.ReadBool('frmContest', 'TrueRST', False);
      chkNRInc.Checked          := CTST.ReadBool('frmContest', 'NRInc', False);
      chkNRString.Checked       := CTST.ReadBool('frmContest', 'NRString', False);
      chkQsp.Checked            := CTST.ReadBool('frmContest', 'QSP', False);
      chkNoNr.Checked           := CTST.ReadBool('frmContest', 'NoNR', False);
      chkLoc.Checked            := CTST.ReadBool('frmContest', 'Loc', False);
      chkLoc.Caption            := CTST.ReadString('frmContest','MsgIsStr','MSG is Grid');
      MsgIs                     := CTST.ReadInteger('frmContest','MsgIs',1); //defaults to MSG is Grid
      chkSP.Checked             := CTST.ReadBool('frmContest', 'SP', False);
      edtSTX.Text               := CTST.ReadString('frmContest', 'STX', '');
      ResetStx                  := edtSTX.Text;
      edtSTXStr.Text            := CTST.ReadString('frmContest', 'STXStr', '');
      ResetStxStr               := edtSTXStr.Text;

      mnuQSOcount.Checked       :=CTST.ReadBool('frmContest', 'mnuQSOcount',True);
      mnuDXQSOCount.Checked     :=CTST.ReadBool('frmContest', 'mnuDXQSOCount',True);
      mnuCountyrCountAll.Checked:=CTST.ReadBool('frmContest', 'mnuCountyrCountAll',True);
      mnuDXCountryCount.Checked :=CTST.ReadBool('frmContest', 'mnuDXCountryCount',True);
      mnuDXCountryList.Checked  :=CTST.ReadBool('frmContest', 'mnuDXCountryList',True);
      mnuOwnCountryCount.Checked:=CTST.ReadBool('frmContest', 'mnuOwnCountryCount',True);   //was mnuDXCountryList twice
      mnuOwnCountryList.Checked :=CTST.ReadBool('frmContest', 'mnuOwnCountryList',True);
      mnuMsgMultipCount.Checked :=CTST.ReadBool('frmContest', 'mnuMsgMultipCount',True);
      mnuMsgMultipList.Checked  :=CTST.ReadBool('frmContest', 'mnuMsgMultipList',True);
      mnuModeRelated.Checked    :=CTST.ReadBool('frmContest', 'mnuModeRelated',True);
      Band_160.Checked          :=CTST.ReadBool('frmContest', 'Band_160',True);
      Band_80.Checked           :=CTST.ReadBool('frmContest', 'Band_80',True);
      Band_40.Checked           :=CTST.ReadBool('frmContest', 'Band_40',True);
      Band_20.Checked           :=CTST.ReadBool('frmContest', 'Band_20',True);
      Band_15.Checked           :=CTST.ReadBool('frmContest', 'Band_15',True);
      Band_10.Checked           :=CTST.ReadBool('frmContest', 'Band_10',True);
      Band_6.Checked            :=CTST.ReadBool('frmContest', 'Band_6',True);
      Band_4.Checked            :=CTST.ReadBool('frmContest', 'Band_4',True);
      Band_2.Checked            :=CTST.ReadBool('frmContest', 'Band_2',True);
      Band_070.Checked          :=CTST.ReadBool('frmContest', 'Band_070',True);
      Band_023.Checked          :=CTST.ReadBool('frmContest', 'Band_023',True);
   finally
     FreeAndNil(CTST);
   end;
   //the loaded name / rule / "Dupe check from" may differ: same follow-up as the date button
   RefreshBandMapStars;
   WarnIfDupeFromTooLate;
 end;
end;

procedure TfrmContest.ChangeStatusPop(Sender: TObject);
 Begin
  TMenuitem(Sender).checked:= not TMenuitem(Sender).checked;
  popCommonStatus.PopUp;
 end;

procedure TfrmContest.mnuNameClick(Sender: TObject);
begin
  MsgIs:=0;
  chkLoc.Caption:='MSG is Name';
  MsgIsPopChk(MsgIs);
end;


procedure TfrmContest.mnuGridClick(Sender: TObject);
begin
  MsgIs:=1;
  chkLoc.Caption:='MSG is Grid';
  MsgIsPopChk(MsgIs);
end;

procedure TfrmContest.mnyIOTAClick(Sender: TObject);
begin
  MsgIs:=2;
  chkLoc.Caption:='MSG is IOTA';
  MsgIsPopChk(MsgIs);
end;

procedure TfrmContest.mnuStateClick(Sender: TObject);
begin
  MsgIs:=3;
  chkLoc.Caption:='MSG is Stat';
  MsgIsPopChk(MsgIs);
end;

procedure TfrmContest.mnuCountyClick(Sender: TObject);
begin
    MsgIs:=4;
    chkLoc.Caption:='MSG is Cnty';
    MsgIsPopChk(MsgIs);
end;

procedure TfrmContest.mnuAwardClick(Sender: TObject);
begin
  MsgIs:=5;
  chkLoc.Caption:='MSG is Awrd';
  MsgIsPopChk(MsgIs);
end;

procedure TfrmContest.mnuQSLviaClick(Sender: TObject);
begin
  MsgIs:=6;
  chkLoc.Caption:='MSG is Qvia';
  MsgIsPopChk(MsgIs);
end;

procedure TfrmContest.mnuCommentClick(Sender: TObject);
begin
  MsgIs:=7;
  chkLoc.Caption:='MSG is Cmnt';
  MsgIsPopChk(MsgIs);
end;

procedure TfrmContest.chkDupeByNameChange(Sender: TObject);
begin
  cqrini.WriteBool('frmContest', 'DupeByName', chkDupeByName.Checked);  //WkdCall/IsCallWorkedInContest read it from here
  RefreshBandMapStars;                                                  //Band map "*" is recomputed with the new rule
end;

procedure TfrmContest.chkDupeBandChange(Sender: TObject);
begin
  cqrini.WriteBool('frmContest', 'DupeBand', chkDupeBand.Checked);   //ContestDupe/IsCallWorkedInContest read the check boxes directly
  RefreshBandMapStars;
end;

procedure TfrmContest.chkDupeModeChange(Sender: TObject);
begin
  cqrini.WriteBool('frmContest', 'NoMode4Dupe', chkDupeMode.Checked);   //old key = the Mode flag
  RefreshBandMapStars;
end;

procedure TfrmContest.rbIgnoreDupesChange(Sender: TObject);
begin
  //the "Dupe check from" button stays visible and usable: the Band map "*" still depends on that date with "Ignore dupes"
  RefreshBandMapStars;
end;

//Same rule as IsCallWorkedInContest for the QSO that was just saved/edited: it must carry a contest name, the same one as the
//Contest window when "Name" is on, and not be older than "Dupe check from".
function TfrmContest.QsoCountsForStar(const QsoContest : String; QsoDate : TDateTime) : Boolean;
begin
  Result := False;
  if Trim(QsoContest) = '' then exit;
  if chkDupeByName.Checked and (Trim(cmbContestName.Text) <> '')
     and (UTF8CompareText(Trim(QsoContest), Trim(cmbContestName.Text)) <> 0) then exit;
  if FormatDateTime('yyyy-mm-dd', QsoDate) < DupeFromDate then exit;
  Result := True;
end;

//Nothing is done when the rule is the same as at the last refresh (cmbContestNameExit runs on every score tick).
procedure TfrmContest.RefreshBandMapStars;
var
  key : String;
begin
  if (not Showing) or (frmBandMap = nil) or (dmData = nil) then exit;
  key := cmbContestName.Text + '|' + DupeFromDate + '|' + BoolToStr(chkDupeByName.Checked, True) + '|' +
         BoolToStr(chkDupeBand.Checked, True) + '|' + BoolToStr(chkDupeMode.Checked, True);
  if key = FStarKey then exit;
  FStarKey := key;
  dmData.ClearContestWorkedCache;
  frmBandMap.RefreshContestWorked;
end;
procedure TfrmContest.tmrESC2Timer(Sender: TObject);
begin
  EscTimes := 0; //time for counts passed
  tmrESC2.Enabled := False;
end;

procedure TfrmContest.tmrScoreTimer(Sender: TObject);
var
  ContestUpper: string;
  Kind: TContestStatusKind;
begin
  tmrScore.Enabled:=false;
  tmrScore.Interval:=5000;
  try
    ContestUpper := UpperCase(cmbContestName.Text);
    //nothing changed (same contest, no QSO/DXCC data change) and < 30 s since the last full run: skip the queries
    //(also the ones of the CSV multi table window)
    if (ContestUpper <> '') and (FStatKey = ContestUpper + '|' + IntToStr(dmData.DataGeneration))
       and (GetTickCount64 - FStatTick < 30000) then
      exit;
    FStatKey := ContestUpper + '|' + IntToStr(dmData.DataGeneration);
    FStatTick := GetTickCount64;
    RefreshMultiCsv;
    if ContestUpper <> '' then
    begin
      Kind := ContestStatusKind(cmbContestName.Text);
      // MWC / NAC / SRAL / common contests keep the set-up of cmbContestNameExit (it only changes anything when the name changed)
      if Kind in [cskCommon, cskMWC, cskNAC, cskSRAL] then
        cmbContestNameExit(nil)
      else
        RunContestStatus(Kind);
    end;
  finally
    // 更新頻度を保つためタイマーを再開
    tmrScore.Enabled := Showing;   //not when the window was hidden while a dialog of this tick was open
  end;
end;

procedure TfrmContest.SetActualReportForModeFromRadio;
 var
   mode,
   band:  string;

begin
  edtRSTs.Text := '599';
  edtRSTr.Text := '599';

  if frmTRXControl.GetModeBand(mode, band) then
   case mode of
    'SSB','AM','FM' :  begin
                         edtRSTs.Text := '59';
                         edtRSTr.Text := '59';
                       end;
   end;
end;
procedure TfrmContest.InitInput;
Begin
  SetActualReportForModeFromRadio;
  FmemorySent:=False;

  if not ((edtSTX.Text <> '') and (ResetStx = ''))  then
    edtSTX.Text := ResetStx;

  edtSTXStr.Text := ResetStxStr;
  edtSRX.Text := '';
  edtSRXStr.Text := '';
  edtCall.Font.Color:=clDefault;
  edtCall.Font.Style:= [];
  edtCall.Clear;
  EscTimes := 0;

  SetTabOrders;
  ClearStatusBar;
  frmContest.ShowOnTop;
  frmContest.SetFocus;
  edtCall.SetFocus;

end;

//New QSO saved a QSO with this window's sent serial (another call than the one typed here): advance it like a save
//from this window does. ChkSerialNrUpd only stores the next value in ResetStx; InitInput normally shows it.
procedure TfrmContest.AdvanceSerialAfterNewQSOSave;
begin
  ChkSerialNrUpd(chkNRInc.Checked);
  if chkNRInc.Checked and (ResetStx <> '') then
    edtSTX.Text := ResetStx
end;

procedure TfrmContest.ChkSerialNrUpd(IncNr: boolean);   // do we need serial nr inc
var                                                    //otherwise just update memos
  stxLen, stxInt: integer;
  lZero: boolean;
  stx: string;

begin
  stx := trim(edtSTX.Text);

  if IncNr then
  begin
    stxlen := length(stx);
    if chkNRInc.Checked and (stx <> '') then //inc of number requested; an empty field has no stx[1] (access violation)
    begin
      lZero := stx[1] = '0'; //do we have leading zero(es)
      if dmData.DebugLevel >= 1 then
        Writeln('Need inc number:', stx, ' Has leading zero:', lZero, ' len:', stxlen);
      if TryStrToInt(stx, stxint) then
      begin
        if dmData.DebugLevel >= 1 then
          Writeln('Integer is:', stxInt);
        Inc(stxInt);
        stx := IntToStr(stxInt);
        if dmData.DebugLevel >= 1 then
          Writeln('New number is:', stx);
        if (length(stx) < stxLen) and lZero then //pad with zero(es)
        begin
          //AddChar('0',stx,stxLen); // why does this NOT work???
          while length(stx) < stxlen do
            stx := '0' + stx;
          if dmData.DebugLevel >= 1 then
            Writeln('After leading zero(es) added:', stx);
        end;
      end;
    end;
  end;

  ResetStx := stx;
  ResetStxStr := edtSTXStr.Text;

  if dmData.DebugLevel >= 1 then
    Writeln(' Inc number is: ', IncNr);
end;
procedure  TfrmContest.SetTabOrders;
begin
  TabStopAllOn;
  if not chkTabAll.Checked then
    begin
      //NRs no need to touch
      edtSTX.TabStop      := False;
      //"Qsp" adds MSGs, else drops
      edtSTXStr.TabStop:= chkQsp.Checked;
      //"No" drops NRr
      edtSRX.TabStop   := not chkNoNr.Checked;
      //"Tru" checked adds RST fields, else drops
      edtRSTs.TabStop  := chkTrueRST.Checked;
      edtRSTr.TabStop  := chkTrueRST.Checked;
    end;
end;

procedure  TfrmContest.TabStopAllOn;
//set all tabstops
Begin
    edtCall.TabStop     := True;
    edtCall.TabOrder    := 0;
    edtRSTs.TabStop     := True;
    edtRSTs.TabOrder    := 1;
    edtSTX.TabStop      := True;
    edtSTX.TabOrder     := 2;
    edtSTXStr.TabStop   := True;
    edtSTXStr.TabOrder  := 3;

    edtRSTr.TabStop     := True;
    edtRSTr.TabOrder    := 4;
    edtSRX.TabStop      := True;
    edtSRXStr.TabStop   := True;
    if chkPosRev.Checked then
      begin           //Pos Rev: MSG r comes before NR r
        edtSRXStr.TabOrder  := 5;
        edtSRX.TabOrder     := 6;
      end
    else
      begin
        edtSRX.TabOrder     := 5;
        edtSRXStr.TabOrder  := 6;
      end;

    btSave.TabStop      := True;
    btSave.TabOrder     := 7;
    btClearQso.TabStop  := True;
    btClearQso.TabOrder := 8;

    rbDupeCheck.TabStop:=false;
    chkDupeBand.TabStop:=false;
    chkDupeMode.TabStop:=false;
    rbIgnoreDupes.TabStop:=false;
    btClearAll.TabStop:=false;
    chkTabAll.TabStop:=false;
    cmbContestName.TabStop:=false;
    btDupChkStart.TabStop:=False;
    chkSetFilter.TabStop:=False;
    chkHint.TabStop:=False;
end;
procedure TfrmContest.QspMsg;
Begin
   try
    dmData.Q.Close;
    if dmData.trQ.Active then dmData.trQ.Rollback;
    dmData.Q.SQL.Text := 'SELECT srx_string FROM cqrlog_main ORDER BY qsodate DESC, time_on DESC LIMIT 1';
    dmData.trQ.StartTransaction;
    if dmData.DebugLevel >=1 then
      Writeln(dmData.Q.SQL.Text);
    dmData.Q.Open();
    edtSTXStr.Text := dmData.Q.Fields[0].AsString;
    dmData.Q.Close();
    dmData.trQ.Rollback;
   finally
     edtSTXStr.SetFocus;
     edtSTXStr.SelStart:=length(edtSTXStr.Text);
     edtSTXStr.SelLength:=0;
   end;
end;

procedure TfrmContest.ClearStatusBar;
var
  i : Integer;
begin
  for i:=0 to sbContest.Panels.Count-1 do
    sbContest.Panels.Items[i].Text := '';

end;

procedure TfrmContest.ShowStatusBarInfo;
begin
      sbContest.Panels.Items[0].Text := ExtractWord(1,Trim(frmNewQSO.mCountry.Text),[#$0A]);
      sbContest.Panels.Items[1].Text := 'WAZ: ' + frmNewQSO.lblWAZ.Caption;
      sbContest.Panels.Items[2].Text := 'ITU: ' + frmNewQSO.lblITU.Caption;
      sbContest.Panels.Items[3].Text := 'AZ: ' + frmNewQSO.lblAzi.Caption;
      sbContest.Panels.Items[4].Text := frmNewQSO.lblCont.Caption;
end;

procedure TfrmContest.SendFmemory(key:word);
Begin
  case frmNewQSO.cmbMode.Text of
    'CW' :if Assigned(frmNewQSO.CWint)  then
            frmNewQSO.CWint.SendText(dmUtils.GetCWMessage(dmUtils.GetDescKeyFromCode(Key),edtCall.Text,
            edtRSTs.Text, edtSTX.Text,edtSTXStr.Text, edtSRX.Text, edtSRXstr.Text, frmNewQSO.edtName.Text,frmNewQSO.lblGreeting.Caption,''))
            else ShowMessage('CW interface:  No keyer defined for current radio!');
     'SSB',
     'AM',
     'FM': frmNewQSO.RunVK(dmUtils.GetDescKeyFromCode(Key));
  end
end;

function TfrmContest.CheckDupe(call:string):boolean;
Begin
   Result:=false;
   if not (rbIgnoreDupes.Checked) then
   begin
     //dupe check
     if (Length(edtCall.Text) >= 3) and dmUtils.ContestDupe(edtCall.Text, dmUtils.GetBandFromFreq(frmNewQSO.cmbFreq.Text), frmNewQSO.cmbMode.Text) then
        Begin
          edtCall.Font.Color:=clRed;
          edtCall.Font.Style:= [fsBold];
          Result:=true;
        end
     else
         Begin
          edtCall.Font.Color:=clDefault;
          edtCall.Font.Style:= [];
         end;
    end
   else
    begin   //"Ignore dupes": a call that was red must not stay red
      edtCall.Font.Color:=clDefault;
      edtCall.Font.Style:= [];
    end;
end;

procedure  TfrmContest.MWCStatus;
{
OK1WC memorial contest MWC: OK1WC or MWC (no case sensitive) must appear in contest name to activate score counting
Bands: 40,80M
Modes: CW
Points: 1p/Qso on each band
Multipliers: last letter (or number) in callsign on each band
}
var
   Mlist         : array [1..2] of string[40];
   Band          : integer;
   QSOc,MULc     : array [1..2] of integer;
   DUPEc         : array [1..2] of integer;
   f,p           : integer;
   M             : char;
   bands         : array [1..2] of string=('80M','40M');
Begin
   sgStatus.Visible:=False;
   FStatusBuf.Clear;
    for band:=2 downto 1 do
      begin
       QSOc[band]:=0;
       MULc[band]:=0;
       DUPEc[band]:=0;
       try
        //total qso count
        if dmData.trCQ.Active then dmData.trCQ.Rollback;
          dmData.CQ.SQL.Text :=
               'SELECT COUNT(callsign) AS QSOCount FROM cqrlog_main WHERE contestname='+
               QuotedSqlStr(cmbContestName.Text)+' AND band='+QuotedStr(bands[band])+' AND mode='+QuotedStr('CW');
          if dmData.DebugLevel >=1 then
                                       Writeln(dmData.CQ.SQL.Text);
         dmData.CQ.Open();

         {
         //different ways to check that sql query is not "Empty set"
         Writeln('-------------');
         Writeln('Is EOF:',dmData.CQ.EOF);
         Writeln('Is empty:',dmData.CQ.IsEmpty);
         Writeln('FindField:', dmData.CQ.Fields.FindField('QSOCount')<> nil);
         Writeln('Fieds.Count:',dmData.CQ.Fields.Count);
         }


         if (dmData.CQ.Fields.FindField('QSOCount')<> nil) then
               QSOc[band]:= dmData.CQ.FieldByName('QSOCount').AsInteger;
         //duplicate count
         dmData.CQ.Close;
         if dmData.trCQ.Active then dmData.trCQ.Rollback;
          dmData.CQ.SQL.Text :=
               'SELECT COUNT(callsign) AS Dcount FROM cqrlog_main WHERE contestname='+
               QuotedSqlStr(cmbContestName.Text)+' AND band='+QuotedStr(bands[band])+' AND mode='+QuotedStr('CW')+
               'AND rst_s LIKE '+QuotedStr('%/Dupe');
          if dmData.DebugLevel >=1 then
                                       Writeln(dmData.CQ.SQL.Text);
         dmData.CQ.Open();
         if (dmData.CQ.Fields.FindField('Dcount')<> nil) then
               DUPEc[band]:= dmData.CQ.FieldByName('Dcount').AsInteger;

         //multipliers
          Mlist[band]:='....................................' ; //A-Z0-9
          dmData.CQ.Close;
          if dmData.trCQ.Active then dmData.trCQ.Rollback;
          dmData.CQ.SQL.Text :=
               'SELECT DISTINCT ASCII(MID(callsign,LENGTH(callsign),1)) AS SuffixEnd FROM cqrlog_main WHERE contestname='+
               QuotedSqlStr(cmbContestName.Text)+' AND band='+QuotedStr(bands[band])+' AND mode='+QuotedStr('CW')+
               'AND rst_s NOT LIKE '+QuotedStr('%/Dupe');

          if dmData.DebugLevel >=1 then
                                       Writeln(dmData.CQ.SQL.Text);
          dmData.CQ.Open();
          dmData.CQ.First;
          while not dmData.CQ.EOF do
          Begin
            if (dmData.CQ.Fields.FindField('SuffixEnd')<> nil) then
               f:= dmData.CQ.FieldByName('SuffixEnd').AsInteger;
            if f>0 then
             Begin
               case f of
                    65..90 : p:=0;
                    48..57 : p:=43;
                 else
                   p:=-1;
               end;
               if p>-1 then
                begin
                 if Mlist[band][f+p-64]='.' then
                  Begin
                    inc(MULc[band]);
                    Mlist[band][f+p-64]:=char(f);
                  end;
                end;
             end;
             dmData.CQ.Next;
            end;
          finally
           dmData.CQ.Close();
           dmData.trCQ.Rollback;

           FStatusBuf.Add(bands[band]+' CW:    '+Mlist[band]+'   '+IntToStr(MULc[band])+
           '   QSOs:' + IntToStr(QSOc[band])+'   DUPEs:' + IntToStr(DUPEc[band]));
          end;
      end;
    FStatusBuf.Add('-----------------------------------------------------------------------------------------');
    FStatusBuf.Add(' Total    QSOs: ' + IntToStr(QSOc[1]+QSOc[2])+'   DUPEs: '+ IntToStr( DUPEc[1]+DUPEc[2]) );
    FStatusBuf.Add(' Total    Pts:  ' + IntToStr(QSOc[1]+QSOc[2]-(DUPEc[1]+DUPEc[2]))+'   Multipliers: '+IntToStr(MULc[1]+MULc[2])+
                      '   Score: '+ IntToStr(  (QSOc[1]+QSOc[2]-DUPEc[1]-DUPEc[2]) * (MULc[1]+MULc[2])  ) );

    AllQsos:= QSOc[1]+QSOc[2];
    Rates;
end; //MWC status end

procedure  TfrmContest.NACStatus;
{
Nordic Activity Contest NAC: (no case sensitive) must appear in contest name to activate score counting
Bands: 28, 50, 70 ,2M, 70cm, 23cm and up (microwaves several bands in same contest, otherwise one band contest)
Modes: CW, SSB, FM, MGM
Points: by qso distance. below 10km=10p, otherwise QSOkm=p.
Exception: 13cm multiply km*2=p and raise multiplier by 1 on every higer band than 13cm
Multipliers: 500p for every 4chr locator grid
}
var
    QSOs,
    Dupes,
    LOCs,
    QRB,
    MaxQRB,
    Points,
    QSOPoints,
    LocPoints: integer;
    LOCList,
    distance: string;
Begin
    sgStatus.Visible:=False;
    QSOs:=0;
    Dupes:=0;
    LOCs:=0;
    MaxQRB:=0;
    Points:=0;
    LocPoints:=0;
    LocList:='';
    FStatusBuf.Clear;

    //QSO count  (28MHz and up)
    //--------------------------------------------------------------
    dmData.CQ.Close;
    if dmData.trCQ.Active then dmData.trCQ.Rollback;
    dmData.CQ.SQL.Text :=
        'SELECT  COUNT(callsign) AS QSOCount FROM cqrlog_main WHERE contestname='+ QuotedSqlStr(cmbContestName.Text)+
         ' AND freq > 27.99999';
    if dmData.DebugLevel >=1 then
                                     Writeln(dmData.CQ.SQL.Text);
    dmData.CQ.Open();
    if (dmData.CQ.Fields.FindField('QSOCount')<> nil) then
               QSOs:= dmData.CQ.FieldByName('QSOCount').AsInteger;

    //Dupe count  (28MHz and up)
    //--------------------------------------------------------------
    dmData.CQ.Close;
    if dmData.trCQ.Active then dmData.trCQ.Rollback;
    dmData.CQ.SQL.Text :=
        'SELECT  COUNT(callsign) AS QSOCount FROM cqrlog_main WHERE contestname='+ QuotedSqlStr(cmbContestName.Text)+
         ' AND freq > 27.99999 AND rst_s LIKE '+ QuotedStr('%Dupe%');
    if dmData.DebugLevel >=1 then
                                     Writeln(dmData.CQ.SQL.Text);
    dmData.CQ.Open();
    if (dmData.CQ.Fields.FindField('QSOCount')<> nil) then
               DUPEs:= dmData.CQ.FieldByName('QSOCount').AsInteger;


    //Points count  (up to 47GHz)
    //--------------------------------------------------------------
    dmData.CQ.Close;
    if dmData.trCQ.Active then dmData.trCQ.Rollback;
    dmData.CQ.SQL.Text :=
        'SELECT  my_loc,loc,band,COUNT(*) AS cnt FROM cqrlog_main WHERE contestname='+ QuotedSqlStr(cmbContestName.Text)+
         ' AND freq > 27.99999 AND rst_s NOT LIKE '+ QuotedStr('%Dupe%')+' GROUP BY my_loc,loc,band';
    if dmData.DebugLevel >=1 then
                                     Writeln(dmData.CQ.SQL.Text);
    dmData.CQ.Open();
    dmData.CQ.First;
    while not dmData.CQ.EOF do
      begin
         if (dmData.CQ.Fields.FindField('my_loc')<> nil)
          and (dmData.CQ.Fields.FindField('loc')<> nil) then
             distance:=frmMain.CalcQrb(dmData.CQ.FieldByName('my_loc').AsString,dmData.CQ.FieldByName('loc').AsString,False);
         if distance<>'' then
          Begin
            QRB:=StrToInt(distance);
            if QRB < 10 then
                     QSOPoints := 10
               else
                     QSOPoints := QRB;
            if (dmData.CQ.Fields.FindField('band')<> nil) then
            begin
              case dmData.CQ.FieldByName('band').AsString of
                '13CM'    :  QSOPoints:=QSOPoints*2;
                '9CM'     :  QSOPoints:=QSOPoints*3;
                '6CM'     :  QSOPoints:=QSOPoints*4;
                '3CM'     :  QSOPoints:=QSOPoints*5;
                '1.25CM'  :  QSOPoints:=QSOPoints*6;
                '6MM'     :  QSOPoints:=QSOPoints*7;
               end;
            end;
            if QRB > MaxQRB then
                     MaxQRB :=  QRB;

            Points:=Points+QSOPoints*dmData.CQ.FieldByName('cnt').AsInteger;   //identical QSOs are grouped by the query
          end;
         dmData.CQ.Next;
      end;

    //list of different main locators (locator multipliers)
    //--------------------------------------------------------------
    dmData.CQ.Close;
    if dmData.trCQ.Active then dmData.trCQ.Rollback;
    dmData.CQ.SQL.Text :=
        'SELECT DISTINCT(SUBSTRING(UPPER(loc),1,4)) AS MainLoc FROM cqrlog_main WHERE contestname='+
        QuotedSqlStr(cmbContestName.Text)+' AND rst_s NOT LIKE '+ QuotedStr('%Dupe%')+' ORDER BY MainLoc ASC';
    if dmData.DebugLevel >=1 then
                                     Writeln(dmData.CQ.SQL.Text);
     dmData.CQ.Open();
     dmData.CQ.First;
     while not dmData.CQ.EOF do
      begin
        if (dmData.CQ.Fields.FindField('MainLoc')<> nil) then
         if dmData.CQ.FieldByName('MainLoc').AsString<>'' then
          Begin
           LocList:= LocList+dmData.CQ.FieldByName('Mainloc').AsString+',';
           LocPoints:= LocPoints + 500;
           inc(LOCs);
          end;
        dmData.CQ.Next;
      end;
     dmData.CQ.Close;
     dmData.trCQ.Rollback;

     FStatusBuf.Add('QSO count: '+IntToStr(QSOs));
     FStatusBuf.Add('DUPE count: '+IntToStr(Dupes));
     FStatusBuf.Add('QSO points: '+IntToStr(Points));
     FStatusBuf.Add('-----------------------------------------------------------');
     FStatusBuf.Add('Locator count: '+IntToStr(LOCs));
     FStatusBuf.Add('Locator points: '+IntToStr(LocPoints));
     FStatusBuf.Add('Locator list: '+LocList);
     FStatusBuf.Add('-----------------------------------------------------------');
     FStatusBuf.Add('Total points: '+ IntToStr(Points+LocPoints)+'          Max QRB: '+IntToStr(MaxQRB));

     AllQsos:=Qsos;
     Rates;
end; //NAC status end

procedure  TfrmContest.SRALFt8Status;
{
SRAL FT8 conntest for OH stations: SRAL *and* FT8  (no case sensitive) must appear in contest name to activate score counting
Bands: 40,80M
Modes: FT8
Points: 2p/Qso on each band
Multipliers: each 4chr locator/band
}
var
   Mlist         : array [1..2] of string;
   Band          : integer;
   QSOc,MULc     : array [1..2] of integer;
   DUPEc         : array [1..2] of integer;
   f,p           : integer;
   M             : char;
   bands         : array [1..2] of string=('80M','40M');
Begin
   sgStatus.Visible:=False;
   FStatusBuf.Clear;
    for band:=2 downto 1 do
      begin
       QSOc[band]:=0;
       MULc[band]:=0;
       DUPEc[band]:=0;
       try
        //total qso count
        if dmData.trCQ.Active then dmData.trCQ.Rollback;
          dmData.CQ.SQL.Text :=
               'SELECT COUNT(callsign) AS QSOCount FROM cqrlog_main WHERE contestname='+
               QuotedSqlStr(cmbContestName.Text)+' AND band='+QuotedStr(bands[band])+' AND mode='+QuotedStr('FT8');
          if dmData.DebugLevel >=1 then
                                       Writeln(dmData.CQ.SQL.Text);
         dmData.CQ.Open();
         if (dmData.CQ.Fields.FindField('QSOCount')<> nil) then
               QSOc[band]:= dmData.CQ.FieldByName('QSOCount').AsInteger;
         //duplicate count
         dmData.CQ.Close;
         if dmData.trCQ.Active then dmData.trCQ.Rollback;
          dmData.CQ.SQL.Text :=
               'SELECT COUNT(callsign) AS Dcount FROM cqrlog_main WHERE contestname='+
               QuotedSqlStr(cmbContestName.Text)+' AND band='+QuotedStr(bands[band])+' AND mode='+QuotedStr('FT8')+
               'AND rst_s LIKE '+QuotedStr('%/Dupe');
          if dmData.DebugLevel >=1 then
                                       Writeln(dmData.CQ.SQL.Text);
         dmData.CQ.Open();
         if (dmData.CQ.Fields.FindField('Dcount')<> nil) then
               DUPEc[band]:= dmData.CQ.FieldByName('Dcount').AsInteger;


         //list of different 4chr locators (locator multipliers) in srx_string
         //--------------------------------------------------------------
         Mlist[band]:='';
         dmData.CQ.Close;
         if dmData.trCQ.Active then dmData.trCQ.Rollback;
         dmData.CQ.SQL.Text :=
             'SELECT DISTINCT(SUBSTRING(UPPER(srx_string),1,4)) AS MainLoc FROM cqrlog_main WHERE contestname='+
             QuotedSqlStr(cmbContestName.Text)+' AND band='+QuotedStr(bands[band])+' AND mode='+QuotedStr('FT8')+
             ' AND rst_s NOT LIKE '+ QuotedStr('%Dupe%')+' ORDER BY MainLoc ASC';
         if dmData.DebugLevel >=1 then
                                          Writeln(dmData.CQ.SQL.Text);
          dmData.CQ.Open();
          dmData.CQ.First;
          while not dmData.CQ.EOF do
           begin
            if (dmData.CQ.Fields.FindField('MainLoc')<> nil) then
              if dmData.CQ.FieldByName('MainLoc').AsString<>'' then
               Begin
                MList[band]:= MList[band]+dmData.CQ.FieldByName('Mainloc').AsString+',';
                MULc[band]:= MULc[band]+1;
               end;
             dmData.CQ.Next;
           end;
         finally
           dmData.CQ.Close();
           dmData.trCQ.Rollback;
         end;
           FStatusBuf.Add(bands[band]+':   Loc:'+IntToStr(MULc[band])+
           '   QSOs:' + IntToStr(QSOc[band])+'   DUPEs:' + IntToStr(DUPEc[band])+LineEnding+
           Mlist[band]+LineEnding);
      end;

    FStatusBuf.Add('-----------------------------------------------------------------------------------------');
    FStatusBuf.Add(' Total    QSOs: ' + IntToStr(QSOc[1]+QSOc[2])+'   DUPEs: '+ IntToStr( DUPEc[1]+DUPEc[2]) );
    FStatusBuf.Add(' Total    Pts:  ' + IntToStr( (QSOc[1]+QSOc[2]-DUPEc[1]-DUPEc[2])*2 )+'   Multipliers: '+IntToStr(MULc[1]+MULc[2])+
                      '   Score: '+ IntToStr(  ((QSOc[1]+QSOc[2]-DUPEc[1]-DUPEc[2])*2) * (MULc[1]+MULc[2])  ) );

    AllQsos:= QSOc[1]+QSOc[2];
    Rates;
end; //SRAL FT8 status end


// 【新機能】マルチ表別ウィンドウ用トグルボタンを遅延生成する(常時表示、有効/グレーアウトで対応可否を示す)。
// 既存のSave QSO/Clear QSOボタン(Left=680)と座標が衝突していたため、gbStatus(Statusグループボックス)の
// "内部"上端に帯を確保し、そこに配置する方式へ変更。sgStatusの上端アンカーをこのボタンの下端へ
// 一度だけ付け替えることでレイアウトを押し下げ、既存コントロール同士の重なりを避ける。
// .lfm自体は無変更、すべて実行時の生成・付け替えのみ。
procedure TfrmContest.RulesButtonClick(Sender: TObject);
begin
  ShowContestDefs(ContestRules);
end;

procedure TfrmContest.EnsureALLJAMultButton;
begin
  if btnALLJAMult <> nil then
    exit;
  btnALLJAMult := TButton.Create(Self);
  btnALLJAMult.Parent := gbStatus;
  btnALLJAMult.Caption := 'Mult Table';
  btnALLJAMult.Width := 90;
  btnALLJAMult.Height := 20;
  btnALLJAMult.AnchorSideTop.Control := gbStatus;
  btnALLJAMult.AnchorSideRight.Control := gbStatus;
  btnALLJAMult.AnchorSideRight.Side := asrBottom;
  btnALLJAMult.BorderSpacing.Top := 2;
  btnALLJAMult.BorderSpacing.Right := 2;
  btnALLJAMult.Anchors := [akTop, akRight];
  btnALLJAMult.Visible := True; // 常時表示。対応可否はEnabled(グレーアウト)で示す
  btnALLJAMult.Enabled := False; // 既定は非対応(グレーアウト)
  btnALLJAMult.OnClick := @ALLJAMultButtonClick;

  // "Rules": the contest definitions dialog (left of Mult Table)
  btnRules := TButton.Create(Self);
  btnRules.Parent := gbStatus;
  btnRules.Caption := 'Rules';
  btnRules.Width := 50;
  btnRules.Height := 20;
  btnRules.AnchorSideTop.Control := gbStatus;
  btnRules.AnchorSideRight.Control := btnALLJAMult;
  btnRules.AnchorSideRight.Side := asrLeft;
  btnRules.BorderSpacing.Top := 2;
  btnRules.BorderSpacing.Right := 4;
  btnRules.Anchors := [akTop, akRight];
  btnRules.Hint := 'Contest definition files (contests/*.ini)';
  btnRules.ShowHint := True;
  btnRules.OnClick := @RulesButtonClick;

  // ボタン用に確保した帯の分、sgStatusを恒久的に押し下げる(ボタンは常時領域を占有するため)
  sgStatus.AnchorSideTop.Control := btnALLJAMult;
  sgStatus.AnchorSideTop.Side := asrBottom
end;

// The Status procedure that belongs to a contest name (same order of tests as cmbContestNameExit used; the
// Shizuoka test and the generic multiplier-table contests were only in the timer before).
function TfrmContest.ContestStatusKind(const AName: String): TContestStatusKind;
var
  u: String;
begin
  u := UpperCase(AName);
  if (Pos('MWC', u) > 0) or (Pos('OK1WC', u) > 0) then Result := cskMWC
  else if Pos('NAC', u) > 0 then Result := cskNAC
  else if (Pos('SRAL', u) > 0) and (Pos('FT8', u) > 0) then Result := cskSRAL
  else if Pos('JARL-FIELDDAY', u) > 0 then Result := cskFieldDay
  else if (Pos('JARL-6MANDDOWN', u) > 0) or (Pos('JARL-ALLJA', u) > 0) then Result := cskAllJa
  else if Pos('ALLYAMAGUCHI', u) > 0 then Result := cskYamaguchi
  else if (Pos('ALLMIE', u) > 0) or (Pos('三重', AName) > 0) then Result := cskMie
  else if Pos('JAQRPSPRINT', u) > 0 then Result := cskQRP
  else if Pos('SHIZUOKA', u) > 0 then Result := cskShizuoka
  else if ContestRules.FindRule(AName) <> nil then Result := cskMultTable   // any contest with a definition file
  else Result := cskCommon;
end;

// Run the Status procedure of a kind (MWC / NAC / SRAL / common keep their own set-up in cmbContestNameExit)
procedure TfrmContest.RunContestStatus(AKind: TContestStatusKind);
begin
  //the status routines fill FStatusBuf; the memo is rewritten only when the text changed (on Qt every Clear/Add is a
  //QTextEdit relayout + repaint, Lines.BeginUpdate does nothing there)
  try
  case AKind of
    cskFieldDay : begin UseStatus := 14; RuleStatusByName end;
    cskAllJa    : begin UseStatus := 4;  RuleStatusByName end;
    cskMultTable: RuleStatusByName;
    cskYamaguchi: begin UseStatus := 13; ALLYamaguchiStatus end;
    cskMie      : begin UseStatus := 11; ALLMieStatus end;
    cskQRP      : begin UseStatus := 12; JAQRPSPRINTStatus end;
    cskShizuoka : begin UseStatus := 10; ShizuokaStatus end;
    cskMWC      : begin UseStatus := 1;  MWCStatus end;
    cskNAC      : begin UseStatus := 2;  NACStatus end;
    cskSRAL     : begin UseStatus := 3;  SRALFt8Status end;
    else begin end   // cskCommon: cmbContestNameExit does the common status
  end;
  finally
    FlushStatusLines
  end;
end;

// Show FStatusBuf in mStatus when it differs from what was shown last (same Clear + Add sequence as before)
procedure TfrmContest.FlushStatusLines;
var
  i: Integer;
begin
  if FStatusBuf.Text = FStatusShown then
    exit;
  FStatusShown := FStatusBuf.Text;
  mStatus.Clear;
  for i := 0 to FStatusBuf.Count - 1 do
    mStatus.Lines.Add(FStatusBuf[i]);
end;

// 【新機能】選択中のコンテスト名に応じてボタンの有効/グレーアウトを切り替える。
// 非対応コンテストに切り替わった場合は、開いていればマルチ表ウィンドウも閉じる。
procedure TfrmContest.UpdateALLJAMultButtonState;
begin
  EnsureALLJAMultButton;
  btnALLJAMult.Enabled := True;   // unsupported contests open the CSV multi table
  if (frmMultiCsv <> nil) and frmMultiCsv.Showing and (frmMultiCsv.ContestKey <> MultiCsvIniKey) then
    ShowMultiCsv    // contest name changed: load the table of the new contest
end;

function TfrmContest.MultiCsvIniKey: String;
begin
  Result := UpperCase(Trim(cmbContestName.Text));
  Result := StringReplace(Result, '=', '_', [rfReplaceAll]);
end;

procedure TfrmContest.MultiCsvLoaded(Sender: TObject);
begin
  if MultiCsvIniKey = '' then
    exit;
  cqrini.WriteString('MultiCsv', MultiCsvIniKey, frmMultiCsv.FileName);
  RefreshMultiCsv;
end;

procedure TfrmContest.MultiCsvNeedData(Sender: TObject);
begin
  RefreshMultiCsv;
end;

procedure TfrmContest.MultiCsvOptions(Sender: TObject);
begin
  cqrini.WriteBool('MultiCsv', 'UseNR',  frmMultiCsv.UseNR);
  cqrini.WriteBool('MultiCsv', 'UseMSG', frmMultiCsv.UseMSG);
  cqrini.WriteBool('MultiCsv', 'UseCmt', frmMultiCsv.UseCmt);
  if MultiCsvIniKey <> '' then
    cqrini.WriteString('MultiCsv', MultiCsvIniKey + '_ACAG', frmMultiCsv.AcagState);
  // the data holds only the columns of the options at the last fetch: a changed NR / MSG / comment option needs a new one
  if FMultiSrcKey <> BoolToStr(frmMultiCsv.UseNR, '1', '0') + BoolToStr(frmMultiCsv.UseMSG, '1', '0') +
                     BoolToStr(frmMultiCsv.UseCmt, '1', '0') then
    RefreshMultiCsv;
end;

procedure TfrmContest.ApplyMultiLayout;
begin
  ApplyMultiLayoutFor(cmbContestName.Text);
end;

procedure TfrmContest.ShowMultiCsv;
var
  f: String;
begin
  if frmMultiCsv = nil then
    Application.CreateForm(TfrmMultiCsv, frmMultiCsv);
  GLayoutKey := '';
  ApplyMultiLayout;      // look from the layout file of the contest's definition (before the state is applied)
  frmMultiCsv.OnLoaded := nil;
  frmMultiCsv.ClearTable;
  frmMultiCsv.ContestKey := MultiCsvIniKey;
  frmMultiCsv.Caption := 'Multi (CSV):' + cmbContestName.Text;
  if MultiCsvIniKey <> '' then
  begin
    f := cqrini.ReadString('MultiCsv', MultiCsvIniKey, '');
    if f <> '' then
      frmMultiCsv.LoadFromFile(f);
  end;
  frmMultiCsv.UseNR  := cqrini.ReadBool('MultiCsv', 'UseNR', True);
  frmMultiCsv.UseMSG := cqrini.ReadBool('MultiCsv', 'UseMSG', True);
  frmMultiCsv.UseCmt := cqrini.ReadBool('MultiCsv', 'UseCmt', False);
  frmMultiCsv.OnOptions := nil;
  frmMultiCsv.OnNeedData := nil;
  if MultiCsvIniKey <> '' then
    frmMultiCsv.AcagState := cqrini.ReadString('MultiCsv', MultiCsvIniKey + '_ACAG', '')
  else
    frmMultiCsv.AcagState := '';
  frmMultiCsv.OnLoaded := @MultiCsvLoaded;
  frmMultiCsv.OnOptions := @MultiCsvOptions;
  frmMultiCsv.OnNeedData := @MultiCsvNeedData;
  if not frmMultiCsv.Showing then
    frmMultiCsv.Show;
  RefreshMultiCsv;
end;

procedure TfrmContest.RefreshMultiCsv;
var
  Raw: TStringList;
  Started: Boolean;
  useNR, useMSG, useCmt: Boolean;
  cols: String;
  fBand, fSrx, fMsg, fRem: TField;
begin
  if (frmMultiCsv = nil) or (not frmMultiCsv.Showing) or ((not frmMultiCsv.HasTable) and (not frmMultiCsv.AcagOn)) then
    exit;
  ApplyMultiLayout;   // a changed layout file is applied here (no restart)
  Raw := TStringList.Create;
  Started := False;
  try
    try
      if not dmData.trCQ.Active then
      begin
        dmData.trCQ.StartTransaction;
        Started := True;
      end;
      dmData.CQ.Close;
      // only the columns the table reads (NR / MSG / comment options): a column that is not used is a constant, so
      // DISTINCT does not keep one row per QSO because of a free-text remarks column nobody looks at
      useNR  := frmMultiCsv.UseNR;
      useMSG := frmMultiCsv.UseMSG;
      useCmt := frmMultiCsv.UseCmt;
      FMultiSrcKey := BoolToStr(useNR, '1', '0') + BoolToStr(useMSG, '1', '0') + BoolToStr(useCmt, '1', '0');
      cols := 'band';
      if useNR  then cols := cols + ', srx'        else cols := cols + ', '''' AS srx';
      if useMSG then cols := cols + ', srx_string' else cols := cols + ', '''' AS srx_string';
      if useCmt then cols := cols + ', remarks'    else cols := cols + ', '''' AS remarks';
      dmData.CQ.SQL.Text := 'SELECT DISTINCT ' + cols + ' FROM cqrlog_main WHERE contestname = ' +
        QuotedSqlStr(cmbContestName.Text) + ' AND rst_s NOT LIKE "%/Dupe"';
      dmData.CQ.Open;
      fBand := dmData.CQ.FieldByName('band');
      fSrx  := dmData.CQ.FieldByName('srx');
      fMsg  := dmData.CQ.FieldByName('srx_string');
      fRem  := dmData.CQ.FieldByName('remarks');
      while not dmData.CQ.Eof do
      begin
        Raw.Add(fBand.AsString + #9 + fSrx.AsString + #9 + fMsg.AsString + #9 +
                StringReplace(fRem.AsString, #9, ' ', [rfReplaceAll]));
        dmData.CQ.Next;
      end;
      dmData.CQ.Close;
    finally
      if Started then
        dmData.trCQ.Rollback;
    end;
    frmMultiCsv.SetData(Raw);
  finally
    Raw.Free;
  end;
end;

// 【新機能】マルチ表別ウィンドウの開閉トグル(同一ボタンで開閉両方を担う)。
// ボタンが無効(グレーアウト)の間はEnabled=FalseによりOnClick自体が発火しないため、
// ここでの対応可否チェックは不要。
procedure TfrmContest.ALLJAMultButtonClick(Sender: TObject);
begin
  if (frmMultiCsv <> nil) and frmMultiCsv.Showing then
    frmMultiCsv.Close
  else
    ShowMultiCsv
end;

// ---- one-pass band status helpers (ALL JA / Field Day / Shizuoka / Yamaguchi / Mie / QRP SPRINT) ----
// One query (band, srx_string, count) replaces 16 statements; the per-band multipliers and points are derived
// from the distinct srx_string values with the same string rules the old SQL used (case-sensitive REPLACE, TRIM of
// spaces only, UPPER, LIKE, CAST(... AS UNSIGNED) order).
type
  TBandSrx = record
    Band : Integer;     // index into the 8 bands, -1 = other band (ignored)
    Srx  : String;
    Cnt  : Integer;
  end;
  TBandSrxArr = array of TBandSrx;

const
  C_STATUS_BANDS : array[0..7] of string = ('160M', '80M', '40M', '20M', '15M', '10M', '6M', '70CM');

function SqlTrimSp(const s: String): String;   // MySQL TRIM(): spaces only
var
  a, b: Integer;
begin
  a := 1; b := Length(s);
  while (a <= b) and (s[a] = ' ') do Inc(a);
  while (b >= a) and (s[b] = ' ') do Dec(b);
  Result := Copy(s, a, b - a + 1);
end;

function SqlReplace(const s, f, r: String): String;   // MySQL REPLACE(): case sensitive, left to right
begin
  Result := StringReplace(s, f, r, [rfReplaceAll]);
end;

function SqlCastUnsigned(const s: String): QWord;      // CAST(s AS UNSIGNED): leading digits, '-' wraps, no digit = 0
var
  i: Integer;
  neg: Boolean;
  v, d: QWord;
begin
  Result := 0; i := 1; neg := False;
  while (i <= Length(s)) and (s[i] in [' ', #9, #10, #13]) do Inc(i);
  if (i <= Length(s)) and (s[i] in ['+', '-']) then
  begin
    neg := s[i] = '-';
    Inc(i);
  end;
  v := 0;
  while (i <= Length(s)) and (s[i] in ['0'..'9']) do
  begin
    d := Ord(s[i]) - 48;
    if v > (High(QWord) - d) div 10 then begin v := High(QWord); Break end;
    v := v * 10 + d;
    Inc(i);
  end;
  if neg and (v <> 0) then Result := QWord(0) - v else Result := v;
end;

function SqlHasDigit(const s: String): Boolean;        // s REGEXP "[0-9]+"
var
  i: Integer;
begin
  Result := False;
  for i := 1 to Length(s) do
    if s[i] in ['0'..'9'] then Exit(True);
end;

// the multipliers of Mie / QRP: distinct codes with a digit, ordered like ORDER BY CAST(code AS UNSIGNED)
procedure SortDigitCodes(L: TStringList);
var
  i, j: Integer;
  t: String;
  vi, vj: QWord;
begin
  for i := 0 to L.Count - 2 do
    for j := i + 1 to L.Count - 1 do
    begin
      vi := SqlCastUnsigned(L[i]); vj := SqlCastUnsigned(L[j]);
      if (vj < vi) or ((vj = vi) and (CompareStr(L[j], L[i]) < 0)) then
      begin
        t := L[i]; L[i] := L[j]; L[j] := t;
      end;
    end;
end;

function LoadBandSrx(const cName: String; const Bands: array of String): TBandSrxArr;
var
  n, i, b: Integer;
begin
  Result := nil; n := 0;
  dmData.CQ.Close;
  dmData.CQ.SQL.Text :=
    'SELECT band, srx_string, COUNT(*) AS c FROM cqrlog_main WHERE (contestname = ' + cName +
    ') AND rst_s NOT LIKE "%/Dupe" GROUP BY band, srx_string';
  dmData.CQ.Open;
  while not dmData.CQ.Eof do
  begin
    b := -1;
    for i := 0 to High(Bands) do
      if dmData.CQ.FieldByName('band').AsString = Bands[i] then begin b := i; Break end;
    if b >= 0 then
    begin
      if n >= Length(Result) then SetLength(Result, n * 2 + 64);
      Result[n].Band := b;
      Result[n].Srx := dmData.CQ.FieldByName('srx_string').AsString;   // NULL = ''
      Result[n].Cnt := dmData.CQ.FieldByName('c').AsInteger;
      Inc(n);
    end;
    dmData.CQ.Next;
  end;
  dmData.CQ.Close;
  SetLength(Result, n);
end;

function LoadRuleRows(R: TContestRule; const cName: String): TCRRows;
var
  n: Integer;
begin
  Result := nil; n := 0;
  dmData.CQ.Close;
  dmData.CQ.SQL.Text := R.BuildSql(cName);
  dmData.CQ.Open;
  while not dmData.CQ.Eof do
  begin
    if n >= Length(Result) then SetLength(Result, n * 2 + 64);
    Result[n].Band := dmData.CQ.FieldByName('band').AsString;
    if R.NeedMode then Result[n].Mode := dmData.CQ.FieldByName('mode').AsString else Result[n].Mode := '';
    Result[n].Value := dmData.CQ.FieldByName('v').AsString;   // NULL = ''
    Result[n].Cnt := dmData.CQ.FieldByName('c').AsInteger;
    Inc(n);
    dmData.CQ.Next;
  end;
  dmData.CQ.Close;
  SetLength(Result, n);
end;

procedure TfrmContest.RuleStatusByName;
var
  R: TContestRule;
begin
  R := ContestRules.FindRule(cmbContestName.Text);
  if R <> nil then RuleStatus(R)
  else
  begin
    FStatusBuf.BeginUpdate;
    try
      FStatusBuf.Clear;
      FStatusBuf.Add('No definition file (contests/*.ini) for "' + cmbContestName.Text + '".');
    finally
      FStatusBuf.EndUpdate;
    end;
  end;
end;

// Status of a contest that is defined by a contests/*.ini file: one grouped query, the rest in uContestRule
procedure TfrmContest.RuleStatus(R: TContestRule);
var
  i, dupes: Integer;
  Rows: TCRRows;
  Res: TCRResult;
  cName: String;
begin
  cName := QuotedSqlStr(cmbContestName.Text);   // the selected contest only (exact name)
  Res := nil;
  if not dmData.trCQ.Active then dmData.trCQ.StartTransaction;
  try
    try
      Rows := LoadRuleRows(R, cName);
      dupes := 0;
      if R.NeedDupes then
      begin
        dmData.CQ.Close;
        dmData.CQ.SQL.Text := 'SELECT COUNT(*) AS c FROM cqrlog_main WHERE (contestname = ' + cName + ') AND rst_s LIKE "%/Dupe"';
        dmData.CQ.Open;
        dupes := dmData.CQ.FieldByName('c').AsInteger;
        dmData.CQ.Close;
      end;
      Res := R.Compute(Rows, dupes);
      FStatusBuf.BeginUpdate;
      try
        FStatusBuf.Clear;
        if R.FmtHeader <> '' then FStatusBuf.Add(R.FmtHeader);
        for i := 0 to High(Res.Bands) do
          if Res.Bands[i].Qso > 0 then
            FStatusBuf.Add(R.FormatBandLine(Res.Bands[i], Res.Bands[i].Codes.Count));
        if R.FmtSeparator <> '' then FStatusBuf.Add(R.FmtSeparator);
        FStatusBuf.Add(R.FormatTotal(Res, False));
        if R.FmtTotal2 <> '' then FStatusBuf.Add(R.FormatTotal(Res, True));
      finally
        FStatusBuf.EndUpdate;
      end;
      dmData.trCQ.Commit;
      //RUN/S&P and rate labels; the transaction is ended above
      AllQsos := Res.Qso;
      Rates;
    except
      on E: Exception do
      begin
        if dmData.trCQ.Active then dmData.trCQ.Rollback;
        FStatusBuf.Add('Error: ' + E.Message);
      end;
    end;
  finally
    Res.Free;
  end;
end;

procedure TfrmContest.ShizuokaStatus;
var
  i, TotalQSO, TotalMUL, qCount, mCount: Integer;
  // 画像 image_a99d57.png の表記に合わせた検索条件
  bands: array[0..7] of string = ('160M', '80M', '40M', '20M', '15M', '10M', '6M', '70CM');
  bandLabels: array[0..7] of string = ('1.9M', '3.5M', '7M', '14M', '21M', '28M', '50M', '430M');
  ValidCodes, sqlStr, cName, code, bandQuery: string;
  SL: TStringList;
  Rows: TBandSrxArr;
  r: Integer;
  u: String;
  Cand: TStringList; // ソート用
begin
  ValidCodes := 
    ',AO,SG,SI,TN,CO,HN,NU,AT,MI,FM,IT,SM,IW,YZ,FJ,KK,FE,GB,FR,SD,SU,KS,IZ,OE,KI,IK,MH,' +
    'HI,KZ,MN,MZ,NI,MR,SZ,NM,OY,KN,YD,KH,' +
    '01,02,03,04,05,06,07,08,09,10,11,12,13,14,15,16,17,19,20,' +
    '21,22,23,24,25,26,27,28,29,30,31,32,33,34,35,36,37,38,39,40,' +
    '41,42,43,44,45,46,47,48,101,102,103,104,105,106,107,108,109,110,111,112,113,114,';

  cName := QuotedSqlStr(cmbContestName.Text); // the selected contest only (exact name, like ALLJAStatus), not every '%SHIZUOKA%' QSO
  SL := TStringList.Create;
  SL.CaseSensitive := False;
  SL.Sorted := True; SL.Duplicates := dupIgnore;

  if not dmData.trCQ.Active then dmData.trCQ.StartTransaction;
  
  try
    FStatusBuf.BeginUpdate;
    try
      FStatusBuf.Clear;
      FStatusBuf.Add('--- 静岡コンテスト集計 (Sorted & Upper) ---');
      TotalQSO := 0; TotalMUL := 0;

      Rows := LoadBandSrx(cName, C_STATUS_BANDS);
      for i := Low(bands) to High(bands) do
      begin
        SL.Clear; qCount := 0;
        for r := 0 to High(Rows) do
          if Rows[r].Band = i then
          begin
            Inc(qCount, Rows[r].Cnt);
            code := SqlReplace(SqlReplace(SqlReplace(Rows[r].Srx, '599', ''), '59', ''), ' ', '');
            if (code <> '') and (Pos(',' + code + ',', ValidCodes) > 0) then SL.Add(UTF8UpperCase(code));   // distinct + sorted
          end;
        if qCount > 0 then begin
          TotalQSO := TotalQSO + qCount;
          TotalMUL := TotalMUL + SL.Count;
          FStatusBuf.Add(Format('%-6s: %3d QSO / %2d Multi [%s]',
            [bandLabels[i], qCount, SL.Count, SL.CommaText]));
        end;
      end;

      FStatusBuf.Add('---------------------------------------------');
      FStatusBuf.Add(Format('合 計: %d QSO x %d Multi = %d 点', [TotalQSO, TotalMUL, TotalQSO * TotalMUL]));
        
    finally
      FStatusBuf.EndUpdate;
      SL.Free;
    end;
    dmData.trCQ.Commit;
    //RUN/S&P and rate labels (Rates was only called by the non-JA status procedures); the transaction is ended above
    AllQsos := TotalQSO;
    Rates;
  except
    on E: Exception do begin
      if dmData.trCQ.Active then dmData.trCQ.Rollback;
      FStatusBuf.Add('Error: ' + E.Message);
    end;
  end;
end;

procedure TfrmContest.ALLYamaguchiStatus;
var
  i, TotalQSO, TotalMUL, TotalPoints, qCount, mCount, bPoints: Integer;
  bands: array[0..7] of string = ('160M', '80M', '40M', '20M', '15M', '10M', '6M', '70CM');
  bandLabels: array[0..7] of string = ('1.8M', '3.5M', '7M', '14M', '21M', '28M', '50M', '430M');
  sqlStr, cName, code, bandQuery: string;
  SL: TStringList;
  Rows: TBandSrxArr;
  r: Integer;
  u: String;
  Cand: TStringList;
begin
  cName := QuotedSqlStr(cmbContestName.Text); // the selected contest only (exact name, like ALLJAStatus)
  SL := TStringList.Create;
  SL.Sorted := True;
  SL.Duplicates := dupIgnore;

  if not dmData.trCQ.Active then dmData.trCQ.StartTransaction;
  
  try
    FStatusBuf.BeginUpdate;
    FStatusBuf.Clear;
    FStatusBuf.Add('--- おいでませ山口コンテスト集計 ---');
    TotalQSO := 0; TotalMUL := 0; TotalPoints := 0;

    Rows := LoadBandSrx(cName, C_STATUS_BANDS);
    for i := Low(bands) to High(bands) do
    begin
      SL.Clear; qCount := 0; bPoints := 0;
      for r := 0 to High(Rows) do
        if Rows[r].Band = i then
        begin
          Inc(qCount, Rows[r].Cnt);
          code := SqlTrimSp(SqlReplace(SqlReplace(UTF8UpperCase(Rows[r].Srx), '599', ''), '59', ''));
          if code <> '' then SL.Add(code);                       // sorted, duplicates ignored
          if Copy(code, 1, 2) = '33' then Inc(bPoints, 2 * Rows[r].Cnt) else Inc(bPoints, Rows[r].Cnt);
        end;
      mCount := SL.Count;
      if qCount > 0 then begin
        TotalQSO += qCount; TotalMUL += mCount; TotalPoints += bPoints;
        FStatusBuf.Add(Format('%-6s: %3d QSO / %2d Multi / %3d Pts [%s]', [bandLabels[i], qCount, mCount, bPoints, SL.CommaText]));
      end;
    end;
    FStatusBuf.Add('---------------------------------------------');
    FStatusBuf.Add(Format('合 計: %d 点 x %d Multi = %d 点', [TotalPoints, TotalMUL, TotalPoints * TotalMUL]));
    FStatusBuf.Add(Format('(総QSO: %d)', [TotalQSO]));
  finally
    FStatusBuf.EndUpdate;
    SL.Free;
    dmData.trCQ.Commit;
  end;
  //RUN/S&P and rate labels (Rates was only called by the non-JA status procedures); the transaction is ended above
  AllQsos := TotalQSO;
  Rates;
end;

procedure TfrmContest.ALLMieStatus;
var
  i, TotalQSO, TotalMUL, TotalPoints, qCount, mCount, bPoints: Integer;
  // cQRLOG内部のDB表記（image_a99d57.png に準拠）
  bands: array[0..7] of string = ('160M', '80M', '40M', '20M', '15M', '10M', '6M', '70CM');
  // 1.8M 表記を標準採用
  bandLabels: array[0..7] of string = ('1.8M', '3.5M', '7M', '14M', '21M', '28M', '50M', '430M');
  sqlStr, cName, code, bandQuery: string;
  SL: TStringList;
  Rows: TBandSrxArr;
  r: Integer;
  u: String;
  Cand: TStringList;
begin
  UseStatus := 11;
  cName := QuotedSqlStr(cmbContestName.Text); // the selected contest only (exact name, like ALLJAStatus)
  SL := TStringList.Create;
  
  if not dmData.trCQ.Active then dmData.trCQ.StartTransaction;
  
  try
    FStatusBuf.BeginUpdate;
    try
      FStatusBuf.Clear;
      FStatusBuf.Add('--- オール三重コンテスト集計 (1.8M準拠版) ---');
      TotalQSO := 0; TotalMUL := 0; TotalPoints := 0;

      Rows := LoadBandSrx(cName, C_STATUS_BANDS);
      for i := Low(bands) to High(bands) do
      begin
        Cand := TStringList.Create;
        try
          Cand.Sorted := True; Cand.Duplicates := dupIgnore; Cand.CaseSensitive := True;
          qCount := 0; bPoints := 0;
          for r := 0 to High(Rows) do
            if Rows[r].Band = i then
            begin
              Inc(qCount, Rows[r].Cnt);
              u := UTF8UpperCase(Rows[r].Srx);
              code := SqlTrimSp(SqlReplace(SqlReplace(SqlReplace(SqlReplace(SqlReplace(u, '599', ''), '59', ''), 'MEJ', ''), 'ME', ''), ' ', ''));
              if SqlHasDigit(code) then Cand.Add(code);
              if Pos('ME', u) > 0 then Inc(bPoints, 3 * Rows[r].Cnt) else Inc(bPoints, Rows[r].Cnt);
            end;
          Cand.Sorted := False;
          SortDigitCodes(Cand);
          SL.Clear;
          for r := 0 to Cand.Count - 1 do
          begin
            code := GetNumbers(Cand[r]);
            if code <> '' then SL.Add(code);
          end;
        finally
          Cand.Free;
        end;
        mCount := SL.Count;
        if qCount > 0 then begin
          TotalQSO := TotalQSO + qCount;
          TotalMUL := TotalMUL + mCount;
          TotalPoints := TotalPoints + bPoints;
          FStatusBuf.Add(Format('%-6s: %3d QSO / %2d Multi / %3d Pts [%s]',
            [bandLabels[i], qCount, mCount, bPoints, SL.CommaText]));
        end;
      end;

      FStatusBuf.Add('---------------------------------------------');
      FStatusBuf.Add(Format('合 計: %d 点 x %d Multi = %d 点', [TotalPoints, TotalMUL, TotalPoints * TotalMUL]));
      FStatusBuf.Add(Format('(総QSO: %d)', [TotalQSO]));
        
    finally
      FStatusBuf.EndUpdate;
      SL.Free;
    end;
    dmData.trCQ.Commit;
    //RUN/S&P and rate labels (Rates was only called by the non-JA status procedures); the transaction is ended above
    AllQsos := TotalQSO;
    Rates;
  except
    on E: Exception do begin
      if dmData.trCQ.Active then dmData.trCQ.Rollback;
      FStatusBuf.Add('Error: ' + E.Message);
    end;
  end;
end;

function TfrmContest.GetNumbers(const S: string): string;
var
  C: Char;
begin
  Result := '';
  for C in S do
    if C in ['0'..'9'] then Result := Result + C;
end;

procedure TfrmContest.JAQRPSPRINTStatus;
var
  i, TotalQSO, TotalMUL, TotalPoints, qCount, mCount, bPoints: Integer;
  bands: array[0..7] of string = ('160M', '80M', '40M', '20M', '15M', '10M', '6M', '70CM');
  bandLabels: array[0..7] of string = ('1.8M', '3.5M', '7M', '14M', '21M', '28M', '50M', '430M');
  sqlStr, cName, code, bandQuery: string;
  SL: TStringList;
  Rows: TBandSrxArr;
  r: Integer;
  u: String;
  Cand: TStringList;
begin
  UseStatus := 12;
  cName := QuotedSqlStr(cmbContestName.Text); // the selected contest only (exact name, like ALLJAStatus)
  SL := TStringList.Create;

  if not dmData.trCQ.Active then dmData.trCQ.StartTransaction;

  try
    FStatusBuf.BeginUpdate;
    try
      FStatusBuf.Clear;
      FStatusBuf.Add('--- QRP SPRINT 集計 (P:2pt, Q:5pt) ---');
      TotalQSO := 0; TotalMUL := 0; TotalPoints := 0;
      Rows := LoadBandSrx(cName, C_STATUS_BANDS);
      for i := Low(bands) to High(bands) do
      begin
        Cand := TStringList.Create;
        try
          Cand.Sorted := True; Cand.Duplicates := dupIgnore; Cand.CaseSensitive := True;
          qCount := 0; bPoints := 0;
          for r := 0 to High(Rows) do
            if Rows[r].Band = i then
            begin
              Inc(qCount, Rows[r].Cnt);
              u := UTF8UpperCase(Rows[r].Srx);
              code := SqlTrimSp(SqlReplace(SqlReplace(SqlReplace(SqlReplace(SqlReplace(u, '599', ''), '59', ''), 'P', ''), 'Q', ''), ' ', ''));
              if SqlHasDigit(code) then Cand.Add(code);
              if (u <> '') and (u[Length(u)] = 'Q') then Inc(bPoints, 5 * Rows[r].Cnt)
              else if (u <> '') and (u[Length(u)] = 'P') then Inc(bPoints, 2 * Rows[r].Cnt)
              else Inc(bPoints, Rows[r].Cnt);
            end;
          Cand.Sorted := False;
          SortDigitCodes(Cand);
          SL.Clear;
          for r := 0 to Cand.Count - 1 do
          begin
            code := GetNumbers(Cand[r]);
            if code <> '' then SL.Add(code);
          end;
        finally
          Cand.Free;
        end;
        mCount := SL.Count;
        if qCount > 0 then begin
          TotalQSO := TotalQSO + qCount;
          TotalMUL := TotalMUL + mCount;
          TotalPoints := TotalPoints + bPoints;
          FStatusBuf.Add(Format('%-6s: %3d QSO / %2d Multi / %3d Pts [%s]',
            [bandLabels[i], qCount, mCount, bPoints, SL.CommaText]));
        end;
      end;

      FStatusBuf.Add('---------------------------------------------');
      FStatusBuf.Add(Format('合 計: %d 点 x %d Multi = %d 点', [TotalPoints, TotalMUL, TotalPoints * TotalMUL]));
      FStatusBuf.Add(Format('(総QSO: %d)', [TotalQSO]));

    finally
      FStatusBuf.EndUpdate;
      SL.Free;
    end;
    dmData.trCQ.Commit;
    //RUN/S&P and rate labels (Rates was only called by the non-JA status procedures); the transaction is ended above
    AllQsos := TotalQSO;
    Rates;
  except
    on E: Exception do begin
      if dmData.trCQ.Active then dmData.trCQ.Rollback;
      FStatusBuf.Add('Error: ' + E.Message);
    end;
  end;
end;

procedure  TfrmContest.CommonStatus;
{ The 97 statements of the older version (one per metric and band) are replaced by one GROUP BY band statement with
  conditional aggregates, one total statement, the two prefix lists and one statement for the message lists.  Every
  cell, list and line of the Status grid / memo is the same as before; all statements run in one transaction. }
const
  // index into the aggregate columns
  aQ = 0; aD = 1; aDX = 2; aC = 3; aDXC = 4; aMYC = 5; aM = 6;
var
  DXList,
  SRXSList,
  MyCountList,
  cName,
  mc,
  aggSql          : string;
  b,f             : integer;
  NeedAgg         : Boolean;
  Tot             : array[0..6] of string;
  PerBand         : array[0..10] of array[0..6] of string;
  BandNames       : array[0..10] of string;
  k               : integer;
  G               : array of array of string;   //the grid as it is to be shown: written to sgStatus only where it differs

  //sgStatus.Clean + Cells[] invalidated (Clean: repainted) the whole grid every run even when no number changed
  procedure ApplyGrid;
  var
    c, r: integer;
  begin
    for c := 0 to High(G) do
      for r := 0 to High(G[c]) do
        if sgStatus.Cells[c,r] <> G[c][r] then
          sgStatus.Cells[c,r] := G[c][r];
  end;

  function AggExprs: string;
  begin
    Result :=
      'COUNT(callsign) AS q, '+
      'COUNT(CASE WHEN rst_s LIKE '+QuotedStr('%Dupe%')+' THEN callsign END) AS d, '+
      'COUNT(CASE WHEN cont<>'+mc+' AND rst_s NOT LIKE '+QuotedStr('%Dupe%')+' THEN callsign END) AS dx, '+
      'COUNT(DISTINCT adif) AS c, '+
      'COUNT(DISTINCT CASE WHEN cont<>'+mc+' THEN adif END) AS dxc, '+
      'COUNT(DISTINCT CASE WHEN cont='+mc+' THEN adif END) AS myc, '+
      'COUNT(DISTINCT CASE WHEN srx_string<>'+QuotedStr('')+' THEN UPPER(srx_string) END) AS m';
  end;

  // one metric: total cell + the cells of the ticked bands
  procedure PutMetric(Row, AggIdx: integer);
  var
    i: integer;
  begin
    G[1][Row] := Tot[AggIdx];
    for i := 0 to 10 do
      if popCommonStatus.Items[i+10].Checked then
        G[i+2][Row] := PerBand[i][AggIdx];
  end;

  // country prefixes of the DX (cont <> own) and own continent (cont = own) lists: one statement
  procedure LoadPrefLists(WantDx, WantOwn: Boolean);
  var
    pf: string;
  begin
    DXList := '';
    MyCountList := '';
    dmData.CQ.Close;
    dmData.CQ.SQL.Text :=
       'SELECT DISTINCT (cqrlog_main.cont='+mc+') AS own, pref FROM cqrlog_common.dxcc_ref RIGHT JOIN cqrlog_main ON '+
       'cqrlog_common.dxcc_ref.adif = cqrlog_main.adif WHERE contestname='+cName+
       ' AND cqrlog_main.cont IS NOT NULL';
    if WantDx and (not WantOwn) then
      dmData.CQ.SQL.Text := dmData.CQ.SQL.Text + ' AND cqrlog_main.cont<>'+mc
    else if WantOwn and (not WantDx) then
      dmData.CQ.SQL.Text := dmData.CQ.SQL.Text + ' AND cqrlog_main.cont='+mc;
    dmData.CQ.SQL.Text := dmData.CQ.SQL.Text + ' ORDER BY cqrlog_common.dxcc_ref.pref ASC';
    if dmData.DebugLevel >=1 then
      Writeln(dmData.CQ.SQL.Text);
    dmData.CQ.Open();
    dmData.CQ.First;
    while not dmData.CQ.EOF do
     begin
      if dmData.CQ.FieldByName('pref').AsString<>'' then
        pf := dmData.CQ.FieldByName('pref').AsString+','
      else
        pf := '?,';
      if dmData.CQ.FieldByName('own').AsInteger = 0 then
        DXList := DXList+pf
      else
        MyCountList := MyCountList+pf;
      dmData.CQ.Next;
     end;
    dmData.CQ.Close;
  end;

Begin
    DXList:='';
    MyCountList:='';
    sgStatus.Visible:=True;
    FStatusBuf.Clear;
    //same result as sgStatus.Clean([gzNormal]): the normal (non fixed) cells start empty
    SetLength(G, sgStatus.ColCount, sgStatus.RowCount);
    for f := 0 to sgStatus.ColCount - 1 do
      for k := 0 to sgStatus.RowCount - 1 do
        if (f >= sgStatus.FixedCols) and (k >= sgStatus.FixedRows) then
          G[f][k] := ''
        else
          G[f][k] := sgStatus.Cells[f,k];
    cName := QuotedSqlStr(cmbContestName.Text);
    mc    := QuotedStr(mycont);
    for f := 0 to 10 do
      BandNames[f] := dUtils.cBands[ContestBandPtr[f]];
    { The other Status procedures explicitly StartTransaction before their query sequence and Commit at the end
      (a transaction left to Close/Open pairs pinned the connection to a stale REPEATABLE READ snapshot). }
    if not dmData.trCQ.Active then
      dmData.trCQ.StartTransaction;
    try
      NeedAgg := popCommonStatus.Items[0].Checked or popCommonStatus.Items[1].Checked or
                 popCommonStatus.Items[2].Checked or popCommonStatus.Items[3].Checked or
                 popCommonStatus.Items[5].Checked or popCommonStatus.Items[7].Checked;
      if NeedAgg then
      begin
        for k := 0 to 6 do
          Tot[k] := '0';
        for f := 0 to 10 do
          for k := 0 to 6 do
            PerBand[f][k] := '0';
        // one statement: per band rows + the ROLLUP row (band NULL, always the last row) = totals of the contest
        // (all bands, also QSOs on bands that are not in the grid; COUNT(DISTINCT) is exact in the rollup row)
        if popCommonStatus.Items[0].Checked then
          AllQsos := 0;
        dmData.CQ.Close;
        dmData.CQ.SQL.Text := 'SELECT band, '+AggExprs+' FROM cqrlog_main WHERE contestname='+cName+
                              ' GROUP BY band WITH ROLLUP';
        if dmData.DebugLevel >=1 then
          Writeln(dmData.CQ.SQL.Text);
        dmData.CQ.Open();
        while not dmData.CQ.EOF do
        begin
          if dmData.CQ.FieldByName('band').IsNull then
          begin   // totals row (a NULL band group, if any, comes first and is overwritten by the rollup row)
            Tot[aQ]   := dmData.CQ.FieldByName('q').AsString;
            Tot[aD]   := dmData.CQ.FieldByName('d').AsString;
            Tot[aDX]  := dmData.CQ.FieldByName('dx').AsString;
            Tot[aC]   := dmData.CQ.FieldByName('c').AsString;
            Tot[aDXC] := dmData.CQ.FieldByName('dxc').AsString;
            Tot[aMYC] := dmData.CQ.FieldByName('myc').AsString;
            Tot[aM]   := dmData.CQ.FieldByName('m').AsString;
            if popCommonStatus.Items[0].Checked then
              AllQsos := dmData.CQ.FieldByName('q').AsInteger;
          end
          else
            for f := 0 to 10 do
              if dmData.CQ.FieldByName('band').AsString = BandNames[f] then
              begin
                PerBand[f][aQ]   := dmData.CQ.FieldByName('q').AsString;
                PerBand[f][aD]   := dmData.CQ.FieldByName('d').AsString;
                PerBand[f][aDX]  := dmData.CQ.FieldByName('dx').AsString;
                PerBand[f][aC]   := dmData.CQ.FieldByName('c').AsString;
                PerBand[f][aDXC] := dmData.CQ.FieldByName('dxc').AsString;
                PerBand[f][aMYC] := dmData.CQ.FieldByName('myc').AsString;
                PerBand[f][aM]   := dmData.CQ.FieldByName('m').AsString;
              end;
          dmData.CQ.Next;
        end;
        dmData.CQ.Close;

        if popCommonStatus.Items[0].Checked then
        begin
          PutMetric(1, aQ);
          PutMetric(7, aD);
        end;
        if popCommonStatus.Items[2].Checked then
          PutMetric(3, aC);
        if popCommonStatus.Items[1].Checked then
          PutMetric(2, aDX);
        if popCommonStatus.Items[3].Checked then
          PutMetric(4, aDXC);
        if popCommonStatus.Items[5].Checked then
        begin
          G[0][5] := mycont+'Ctrys';
          PutMetric(5, aMYC);
        end;
        if popCommonStatus.Items[7].Checked then
          PutMetric(6, aM);
      end;

      if popCommonStatus.Items[4].Checked or popCommonStatus.Items[6].Checked then
        LoadPrefLists(popCommonStatus.Items[4].Checked, popCommonStatus.Items[6].Checked);

      //list of DX country prefixes
      if popCommonStatus.Items[4].Checked then
        FStatusBuf.Add('DX Country list : '+DXList);

      //list of own continent country prefixes
      if popCommonStatus.Items[6].Checked then
        FStatusBuf.Add(mycont+' Country list : '+MyCountList);

      //list of different srx_strings (msg multipliers) of every band: one statement
      if popCommonStatus.Items[8].Checked then
      begin
        FStatusBuf.Add('Msg multipliers list:');
        aggSql := '';
        for f := 0 to 10 do
        begin
          if aggSql <> '' then aggSql := aggSql + ',';
          aggSql := aggSql + QuotedStr(BandNames[f]);
        end;
        dmData.CQ.Close;
        dmData.CQ.SQL.Text :=
            'SELECT DISTINCT band, UPPER(srx_string) AS srx_msg FROM cqrlog_main WHERE contestname='+cName+
            ' AND band IN ('+aggSql+') ORDER BY srx_msg ASC';
        if dmData.DebugLevel >=1 then
          Writeln(dmData.CQ.SQL.Text);
        dmData.CQ.Open();
        for b := 0 to 10 do
        begin
          SRXSList := '';
          dmData.CQ.First;
          while not dmData.CQ.EOF do
          begin
            if (dmData.CQ.FieldByName('band').AsString = BandNames[b]) and
               (dmData.CQ.FieldByName('srx_msg').AsString <> '') then
              SRXSList := SRXSList+dmData.CQ.FieldByName('srx_msg').AsString+',';
            dmData.CQ.Next;
          end;
          if SRXSList<>'' then
            FStatusBuf.Add('-'+BandNames[b]+'='+copy(SRXSList,1,length(SRXSList)-1));
        end;
      end;
    finally
      ApplyGrid;
      dmData.CQ.Close;
      { Every other Status procedure ends its refresh cycle with Commit, not Rollback (see the note in the older
        version: a Rollback tick after tick can leave the connection on a stale snapshot). }
      if dmData.trCQ.Active then
        dmData.trCQ.Commit;
    end;
   Rates;
end;

procedure TfrmContest.InvalidateRunSp;
begin
  RunSpKey := ''
end;

procedure  TfrmContest.Rates;
var
  cn: String;
  rt10, rt60: Integer;
Begin
  if AllQsos>0 then
    Begin
      try
      // the numbers are those of the selected contest (the window is about this contest); the date prefilter is a
      // safe superset (a QSO older than the boundary date is always more than 60 minutes old) that lets the server
      // skip old rows instead of evaluating timestampdiff() on the whole log
      cn := QuotedSqlStr(cmbContestName.Text);
    //last qso since
    //--------------------------------------------------------------
      dmData.CQ.Close;
      if dmData.trCQ.Active then dmData.trCQ.Rollback;
      dmData.CQ.SQL.Text :=
      'select sec_to_time(timestampdiff(second,concat(qsodate," ",time_off),utc_timestamp())) as last from cqrlog_main where contestname='+cn+' order by id_cqrlog_main desc limit 1';
      if dmData.DebugLevel >=1 then
                                       Writeln(dmData.CQ.SQL.Text);
      dmData.CQ.Open();
      if (dmData.CQ.Fields.FindField('last')<> nil) then
               lblQsoSince.Caption:='QS:'+dmData.CQ.FieldByName('last').AsString;

    //qso rate 10 min and 1 h: one statement
    //--------------------------------------------------------------
      dmData.CQ.Close;
      if dmData.trCQ.Active then dmData.trCQ.Rollback;
      dmData.CQ.SQL.Text :=
      'select runsp, count(case when timestampdiff(minute,concat(qsodate," ",time_off),utc_timestamp())<10 then callsign end) as rate10, '+
      'count(case when timestampdiff(minute,concat(qsodate," ",time_off),utc_timestamp())<60 then callsign end) as rate60 '+
      'from cqrlog_main where contestname='+cn+' and qsodate >= date(utc_timestamp()-interval 1 hour) group by runsp';
      if dmData.DebugLevel >=1 then
                                       Writeln(dmData.CQ.SQL.Text);
      dmData.CQ.Open();
      rt10 := 0; rt60 := 0; FRunLast60 := 0; FSpLast60 := 0;   //the RUN / S&P split of the last hour comes from the same rows
      while not dmData.CQ.EOF do
      begin
        Inc(rt10, dmData.CQ.FieldByName('rate10').AsInteger);
        Inc(rt60, dmData.CQ.FieldByName('rate60').AsInteger);
        if dmData.CQ.FieldByName('runsp').AsString = 'R' then
          FRunLast60 := dmData.CQ.FieldByName('rate60').AsInteger
        else if dmData.CQ.FieldByName('runsp').AsString = 'S' then
          FSpLast60 := dmData.CQ.FieldByName('rate60').AsInteger;
        dmData.CQ.Next
      end;
      lblRate10.Caption:=IntToStr(rt10)+'/10';
      lblRate60.Caption:=IntToStr(rt60)+'/60';

    RunSpRatio;

    finally
      dmData.CQ.Close;
      dmData.trCQ.Rollback;
    end;
    end   // AllQsos>0
  else
    begin   //no QSO in this contest: do not keep the RUN/S&P numbers of the contest shown before (design-time texts)
      lblRunSp.Caption := 'RUN -' + LineEnding + 'S&&P -';
      lblRunSp.Hint := 'RUN / S&P QSOs of this contest (the Save QSO button stores the S&P checkbox state with each QSO)'
    end;

end;

//RUN / S&P share of this contest: the total comes from one GROUP BY over the contest and is only asked again when the
//contest or its QSO count changes (the Rates tick runs every 5 s); the last hour is a small indexed range (qsodate)
procedure TfrmContest.RunSpRatio;
var
  key      : String;
  r60, s60 : Integer;
  pr, ps   : Integer;
  hintText     : String;
begin
  key := cmbContestName.Text + '|' + IntToStr(AllQsos);
  if key <> RunSpKey then
  begin
    RunAllCnt := 0;
    SpAllCnt  := 0;
    dmData.CQ.Close;
    if dmData.trCQ.Active then dmData.trCQ.Rollback;
    dmData.CQ.SQL.Text := 'select runsp, count(*) as n from cqrlog_main where contestname=' +
                          QuotedSqlStr(cmbContestName.Text) + ' group by runsp';
    if dmData.DebugLevel >=1 then Writeln(dmData.CQ.SQL.Text);
    dmData.CQ.Open();
    while not dmData.CQ.EOF do
    begin
      if dmData.CQ.FieldByName('runsp').AsString = 'R' then
        RunAllCnt := dmData.CQ.FieldByName('n').AsInteger
      else if dmData.CQ.FieldByName('runsp').AsString = 'S' then
        SpAllCnt := dmData.CQ.FieldByName('n').AsInteger;
      dmData.CQ.Next
    end;
    RunSpKey := key
  end;

  r60 := FRunLast60;   // filled by Rates (same rows as the rate counters)
  s60 := FSpLast60;

  if (RunAllCnt + SpAllCnt) = 0 then
    lblRunSp.Caption := 'RUN -' + LineEnding + 'S&&P -'
  else
  begin
    pr := Round(100 * RunAllCnt / (RunAllCnt + SpAllCnt));
    ps := 100 - pr;
    lblRunSp.Caption := 'RUN ' + IntToStr(RunAllCnt) + ' (' + IntToStr(pr) + '%)' + LineEnding + 'S&&P ' + IntToStr(SpAllCnt) + ' (' + IntToStr(ps) + '%)'
  end;
  hintText := 'RUN / S&P QSOs of this contest.' + LineEnding + 'Last hour: RUN ' + IntToStr(r60) + ' / S&P ' + IntToStr(s60);
  if (r60 + s60) > 0 then
    hintText := hintText + ' (RUN ' + IntToStr(Round(100 * r60 / (r60 + s60))) + '%)';
  if AllQsos > (RunAllCnt + SpAllCnt) then
    hintText := hintText + LineEnding + IntToStr(AllQsos - RunAllCnt - SpAllCnt) + ' QSOs without RUN/S&P mark are not counted.';
  lblRunSp.Hint := hintText
end;



end.
