unit fLogUploadStatus;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, FileUtil, LResources, Forms, Controls, Graphics, Dialogs, StrUtils,
  Menus, ActnList, ExtCtrls, uColorMemo, lcltype,  dLogUpload, lclintf, lmessages;

const
  CRLF = #13#10;
  C_CL_MARK_FAIL_MAX = 3;   //Club Log REST: no automatic retry after this many runs stopped by a refused mark
type

  { TfrmLogUploadStatus }

  TfrmLogUploadStatus = class(TForm)
    acLogUploadStatus: TActionList;
    acClearMessages: TAction;
    acFontSettings: TAction;
    dlgFont: TFontDialog;
    MainMenu1: TMainMenu;
    MenuItem1: TMenuItem;
    MenuItem2: TMenuItem;
    MenuItem3: TMenuItem;
    mnuStatus: TMenuItem;
    pnlLogStatus: TPanel;
    tmrClose: TTimer;
    procedure acClearMessagesExecute(Sender: TObject);
    procedure acFontSettingsExecute(Sender: TObject);
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure FormCloseQuery(Sender: TObject; var CanClose: boolean);
    procedure FormCreate(Sender: TObject);
    procedure FormKeyUp(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormShow(Sender: TObject);
    procedure tmrCloseTimer(Sender: TObject);
  private
    mFont     : TFont;
    mStatus   : TColorMemo;
    debug     : Boolean;
    procedure LoadFonts;
    procedure EnsureMemo;
    procedure EnsureHighLists;
    procedure UploadDataToOnlineLogs(where : TWhereToUpload; ToAll : Boolean = False; Quiet : Boolean = False);
  public
    //Club Log High-RealtimeUpload counters (main thread only): log_changes ids since the last reset
    ClHighTargets    : TStringList;   //every Club Log change (insert/update/delete) a High run picked up
    ClHighOk         : TStringList;   //the ones Club Log accepted
    ClHighLastFailed : Boolean;       //the last Club Log REST run stopped before everything was sent
    ClHighLastEnd    : TDateTime;     //end of the last Club Log REST run
    ClHighFails      : Integer;       //failed runs in a row (retry back-off)
    ClHighMarkFails  : Integer;       //runs in a row that stopped because the log database refused the mark
    ClHighLogGen     : Integer;       //+1 at every log switch: results of a run of the old log are not counted

    SyncMsg    : String;
    SyncColor  : TColor;
    SyncUpdate : String;
    thRunning  : Boolean;

    procedure UploadDataToHamQTH(ToAll : Boolean = False);
    procedure UploadDataToClubLog(ToAll : Boolean = False);
    procedure UploadDataToHrdLog(ToAll : Boolean = False);
    procedure UploadDataToUDPLog(ToAll : Boolean = False);
    procedure UploadDataToQrzLog(ToAll : Boolean = False);
    //procedure UploadDataToAll;
    procedure SyncUploadInformation;
    procedure DoAutoCleanup;
    function  StartClubLogHigh : Boolean;
    procedure ClHighReset;
    procedure ClHighLogSwitched;
    procedure ClHighAddTargets(Ids : TStrings);
    function  ClHighOkCount : Integer;
    function  ClHighTargetCount : Integer;
    function  ClRestWaitingUntil : TDateTime;
    function  ClRestTokenBlocked : Boolean;
  end; 

type
  TUploadThread = class(TThread)
  private
    debug:Boolean;
    function CheckEnabledOnlineLogs : Boolean;
    function GetLogName : String;
    function ShouldIgnore(whereto:TWhereToUpload;mask:integer):boolean;
    function IgnoredText(const Call : String) : String;
    function ClNotMatched(const Resp : String) : Boolean;
    procedure RemoveQrzLogId(id:string);
    procedure AddQrzLogId(cqr_id,qrz_id:string);
    procedure ToMainThread(Message,Update : String);
    procedure ClubLogRestUpload;
    procedure SyncHigh;
  protected
    fCountHigh : Boolean;       //High-RealtimeUpload is on: report targets/successes to the status bar counter
    fHighTgt,
    fHighOk,
    fHighIgn   : TStringList;   //changes not sent by the preferences (ignored edits): not counted
    fRunFailed : Boolean;
    fMarkFailed: Boolean;       //an upload could not be recorded as done in the log database
    fHighFinal : Boolean;
    procedure Execute; override;
  public
    WhereToUpload : TWhereToUpload;
    ToAll         : Boolean;
    HighGen       : Integer;   //frmLogUploadStatus.ClHighLogGen when the run was started
  end;



var
  frmLogUploadStatus: TfrmLogUploadStatus;

implementation
{$R *.lfm}

uses dData, dUtils, uMyIni, fNewQSO, uClubLogRest, uVersion;

const
  //MarkOneAsUploaded failed: the online log has the change but the log database does not say so
  C_MARK_FAILED = 'could not be recorded as done in the log database - the run is stopped; ' +
                  'this change will be sent again with the next run';

{ text for a Club Log REST request that got no answer: a TLS/certificate problem is not an Internet problem }
function ClRestFailText(const Err : String) : String;
var
  e : String;
begin
  e := LowerCase(Err);
  if (Pos('certificate',e) > 0) or (Pos('tls',e) > 0) or (Pos('ssl',e) > 0) then
    Result := 'Upload not sent - TLS check: ' + Err
  else
    Result := 'Upload failed! Check Internet connection (' + Err + ')'
end;

var
  //(401/403 block: uClubLogRest.ClRestBlock - key token + callsign + URL, cleared by Preferences OK)
  //Club Log asked to wait (429 Retry-After) or answered 5xx: no request before this moment (local time)
  GClRestWaitUntil : TDateTime = 0;

function TUploadThread.CheckEnabledOnlineLogs : Boolean;
const
  C_IS_NOT_ENABLED = 'Upload to %s is not enabled! Go to Preferences and change settings.';
begin
  Result := True;
  case WhereToUpload of
    upHamQTH :  begin
                  if not cqrini.ReadBool('OnlineLog','HaUP',False) then
                  begin
                    if (not ToAll) then
                    begin
                      frmLogUploadStatus.SyncMsg := Format(C_IS_NOT_ENABLED,['HamQTH']);
                      Synchronize(@frmLogUploadStatus.SyncUploadInformation)
                    end;
                    Result := False
                  end
                end;
    upClubLog : begin
                  if not cqrini.ReadBool('OnlineLog','ClUP',False) then
                  begin
                    if (not ToAll) then
                    begin
                      frmLogUploadStatus.SyncMsg := Format(C_IS_NOT_ENABLED,['ClubLog']);
                      Synchronize(@frmLogUploadStatus.SyncUploadInformation)
                    end;
                    Result := False
                  end
                end;
    upHrdLog : begin
                  if not cqrini.ReadBool('OnlineLog','HrUP',False) then
                  begin
                    if (not ToAll) then
                    begin
                      frmLogUploadStatus.SyncMsg := Format(C_IS_NOT_ENABLED,['HRDLog']);
                      Synchronize(@frmLogUploadStatus.SyncUploadInformation)
                    end;
                    Result := False
                  end
                end;
    upUDPLog : begin
                  if not cqrini.ReadBool('OnlineLog','UdUP',False) then
                  begin
                    if (not ToAll) then
                    begin
                      frmLogUploadStatus.SyncMsg := Format(C_IS_NOT_ENABLED,['UDPLog']);
                      Synchronize(@frmLogUploadStatus.SyncUploadInformation)
                    end;
                    Result := False
                  end
                end;
    upQrzLog : begin
                  if not cqrini.ReadBool('OnlineLog','QrzUP',False) then
                  begin
                    if (not ToAll) then
                    begin
                      frmLogUploadStatus.SyncMsg := Format(C_IS_NOT_ENABLED,['QRZLog']);
                      Synchronize(@frmLogUploadStatus.SyncUploadInformation)
                    end;
                    Result := False
                  end
                end
  end //case
end;

procedure TUploadThread.RemoveQrzLogId(id:string);
Begin
  dmLogUpload.Q2.Close;
  if dmLogUpload.trQ2.Active then dmLogUpload.trQ2.RollBack;
  dmLogUpload.trQ2.StartTransaction;
  dmLogUpload.Q2.SQL.Text := 'delete from id_store where id_cqrlog_main='+id;
  if debug then
       writeln(dmLogUpload.Q2.SQL.Text );
  dmLogUpload.Q2.ExecSQL;
  dmLogUpload.trQ2.Commit;
end;

procedure TUploadThread.AddQrzLogId(cqr_id,qrz_id:string);
Begin
  dmLogUpload.Q2.Close;
  if dmLogUpload.trQ2.Active then dmLogUpload.trQ2.RollBack;
  dmLogUpload.trQ2.StartTransaction;
  dmLogUpload.Q2.SQL.Text := 'replace into id_store set qrz_logid='+QuotedStr(qrz_id)+',id_cqrlog_main='+cqr_id;
  if debug then
     writeln(dmLogUpload.Q2.SQL.Text );
  dmLogUpload.Q2.ExecSQL;
  dmLogUpload.trQ2.Commit;
  if debug then
    Writeln('QRZ LOGID saved: ', qrz_id, ' for id_cqrlog_main=', cqr_id)
end;
function TUploadThread.ShouldIgnore(whereto:TWhereToUpload;mask:integer):boolean;
Begin
  //Log mask
  //%00001   %00010  %00100  %01000  %10000
  //'QrzIgn','UdIgn','HrIgn','ClIgn','HaIgn');

  case whereto of
       upHamQTH   : Result := (%10000 and mask)>0;
       upClubLog  : Result := (%01000 and mask)>0;
       upHrdLog   : Result := (%00100 and mask)>0;
       upUDPLog   : Result := (%00010 and mask)>0;
       upQrzLog   : Result := (%00001 and mask)>0;
    else
       Result:=false;
  end;

end;

{ status window line of a change that is not sent because of Preferences > Online log upload > <log> > "Ignore"
  (log_changes.ignorelog; set for QSO edits, QSL and LoTW/eQSL changes) }
function TUploadThread.ClNotMatched(const Resp : String) : Boolean;
begin
  //old Club Log interface (delete.php): "QSO Details Not Matched" (HTTP 200 or 404, maybe with a line end)
  Result := (WhereToUpload = upClubLog) and (Pos('qso details not matched',LowerCase(Resp)) > 0)
end;

function TUploadThread.IgnoredText(const Call : String) : String;
var
  key, kinds : String;
  v : Integer;
begin
  case WhereToUpload of
    upHamQTH  : key := 'HaIgn';
    upClubLog : key := 'ClIgn';
    upHrdLog  : key := 'HrIgn';
    upUDPLog  : key := 'UdIgn';
    upQrzLog  : key := 'QrzIgn'
  else
    key := ''
  end;
  kinds := '';
  if key <> '' then
  begin
    v := cqrini.ReadInteger('OnlineLog',key,0);
    if (v and 4) = 4 then kinds := kinds + ' Edit';
    if (v and 2) = 2 then kinds := kinds + ' Qsl';
    if (v and 1) = 1 then kinds := kinds + ' Lo/eQ'
  end;
  if kinds = '' then
    kinds := ' (option)';
  Result := Call + ': edit ignored by Preferences - not sent (Online log upload > ' +
            GetLogName + ' > Ignore:' + kinds + ')'
end;

procedure TUploadThread.Execute;

// test upload with command console server (put 60006 to port settings):
//clear;while true; do printf '' | nc -lu localhost 60006; done

const
  C_SEL_UPLOAD_STATUS = 'select * from upload_status where logname=%s';
  C_SEL_LOG_CHANGES   = 'select * from log_changes where id > %d order by id';
  C_COUNT_CLUBLOG_ACTIONS = 'select ((select count(id) from log_changes where id > (select id_log_changes from upload_status where logname="ClubLog"))-'+
                                    '(select count(cmd) from log_changes where ((LOCATE("LogDONE",cmd)>0) or (LOCATE("HamQTHDONE",cmd)>0)) and '+
                                    '(id > (select id_log_changes from upload_status where logname="ClubLog")))) as act_count';

var
  data,
  tmpdata    : TStringList;
  tmp        : String;
  filepart   : Text;
  err        : String = '';
  LastId     : Integer = 0;
  Response   : String;
  ResultCode : Integer;
  Command    : String;
  UpSuccess  : Boolean = False;
  ErrorCode  : Integer = 0;
  NotMatched : Boolean = False;
  qrzLogId   : String = '';
  cqrlogId   : String = '';
  AlreadyDel : Boolean = False;
  ClubCount  : integer;
  ClubBulk   : boolean;
  StreamFile : String;
  BulkResp1,
  BulkResp2  : String;
  LastSeenId : Integer = 0;     //last log_changes id this run has handled (the "uploaded up to" mark at the end)
  OldDelTable: Boolean = False; //table upload_olddel usable (old key of an edited QSO already deleted there)
  KeyChg,
  NeedOldDel : Boolean;
  BulkUp,
  BulkIgn    : integer;


  { call of the current log_changes row for messages (DELETE rows have only old_callsign) }
  function RowCall : String;
  begin
    Result := dmLogUpload.Q.FieldByName('callsign').AsString;
    if Result = '' then
      Result := dmLogUpload.Q.FieldByName('old_callsign').AsString
  end;

  { the old QSO of a key change was deleted at this online log but the new data did not get there:
    the next run must not delete it again (kept per online log; upddeleted when the table is missing) }
  procedure OldKeyWasDeleted;
  begin
    if OldDelTable then
      dmLogUpload.OldKeyDeletedSave(GetLogName,dmLogUpload.Q.Fields[0].AsInteger)
    else
      dmLogUpload.MarkAsUpDeleted(dmLogUpload.Q.Fields[0].AsInteger)
  end;

begin
   if dmData.DebugLevel < 0 then
        debug := ((abs(dmData.DebugLevel) and 256) = 256 )
       else
        debug := dmData.DebugLevel >= 1 ;

  data := TStringList.Create;
  tmpdata := TStringList.Create;
  StreamFile := dmUtils.GetHomeDirectory+'.config/cqrlog/Clublog_BulkUp.adi';
  try
    frmLogUploadStatus.thRunning := True;
    FreeOnTerminate := True;
    frmLogUploadStatus.SyncMsg    := '';
    frmLogUploadStatus.SyncUpdate := '';
    frmLogUploadStatus.SyncColor  := dmLogUpload.GetLogUploadColor(WhereToUpload);

    if not CheckEnabledOnlineLogs then
      exit;

    err :=  dmLogUpload.CheckUserUploadSettings(WhereToUpload);
    if (err<>'') then
    begin
      frmLogUploadStatus.SyncMsg := err;
      Synchronize(@frmLogUploadStatus.SyncUploadInformation);
      exit
    end;

    if (WhereToUpload=upClubLog) and cqrini.ReadBool('OnlineLog','ClRest',False) then
    begin
      //Club Log REST API (token) instead of realtime.php/putlogs.php
      //also "Upload to all": it sends the same pending Club Log changes, they must reach the counter too
      fCountHigh := cqrini.ReadBool('OnlineLog','ClHighRT',False);
      fHighTgt   := TStringList.Create;
      fHighOk    := TStringList.Create;
      fHighIgn   := TStringList.Create;
      fRunFailed := True;   //ClubLogRestUpload clears it when everything was handled
      try
        ClubLogRestUpload
      finally
        fHighFinal := True;
        Synchronize(@SyncHigh);  //result of the run: counter (High) and automatic retry after a failure
        FreeAndNil(fHighTgt);
        FreeAndNil(fHighOk);
        FreeAndNil(fHighIgn)
      end;
      exit
    end;

    if dmLogUpload.trQ.Active then dmLogUpload.trQ.RollBack;
    dmLogUpload.trQ.StartTransaction;

    if (WhereToUpload=upClubLog) then
       begin
         dmLogUpload.Q.Close;
         dmLogUpload.Q.SQL.Text := C_COUNT_CLUBLOG_ACTIONS;
         dmLogUpload.Q.Open;
         ClubCount:=  dmLogUpload.Q.FieldByName('act_count').AsInteger;
         ClubBulk:=  (ClubCount > 3);  //How many actions cause putlogs.php usage
         dmLogUpload.Q.Close;
       end
     else
         ClubBulk:= False;

      //CLubBulk:=true; //debug for testing, comment out for production

     if debug and CLubBulk then
      writeln('Bulk upload:',ClubBulk,'    ',CLubCount,' changes');

      if dmLogUpload.trQ.Active then dmLogUpload.trQ.RollBack;
      dmLogUpload.trQ.StartTransaction;

  if not ClubBulk then   //not ClubBulk  --------------------------------------------------------------------------------------------------------
   Begin
    try try
      dmLogUpload.Q.Close;
      dmLogUpload.Q.SQL.Text := Format(C_SEL_UPLOAD_STATUS,[QuotedStr(GetLogName)]);
      dmLogUpload.Q.Open;
      LastId := dmLogUpload.Q.FieldByName('id_log_changes').AsInteger;

      dmLogUpload.Q.Close;
      dmLogUpload.Q.SQL.Text := Format(C_SEL_LOG_CHANGES,[LastId]);
      dmLogUpload.Q.Open;
      if dmLogUpload.Q.Fields[0].IsNull then
      begin
        ToMainThread('All QSO already uploaded','');
        exit
      end;
      if WhereToUpload in [upHamQTH, upClubLog, upHrdLog] then
        OldDelTable := dmLogUpload.OldKeyDelPrepare;
      while not dmLogUpload.Q.Eof do
      begin
        //program exit / log switch / online log support switched on: stop between two QSOs (REST does the same)
        if ClRestAbortRequested then
        begin
          ToMainThread('Upload stopped (program exit or log switch)','');
          ErrorCode := 1;
          Break
        end;
        LastSeenId := dmLogUpload.Q.Fields[0].AsInteger;
        KeyChg     := False;
        NeedOldDel := False;
        AlreadyDel := False;
        Command := dmLogUpload.Q.FieldByName('cmd').AsString;

        if Command='UPDATE' then //check if there is log/action-change based ignores
         Begin
            if ShouldIgnore(WhereToUpload,dmLogUpload.Q.FieldByName('ignorelog').AsInteger) then
             begin
              if debug then
                begin
                  Writeln(Command,' should be ignored with log mask ',IntToBin(dmLogUpload.Q.FieldByName('ignorelog').AsInteger,5,0));
                end;
              Command:='IGNORE';

             end;
         end;

        data.Clear;
        dmLogUpload.PrepareUserInfoHeader(WhereToUpload,data);

        case Command of
             'INSERT' :  begin
                            ToMainThread('Uploading '+dmLogUpload.Q.FieldByName('callsign').AsString,'');
                            dmLogUpload.PrepareInsertHeader(WhereToUpload,dmLogUpload.Q.Fields[0].AsInteger,dmLogUpload.Q.FieldByName('id_cqrlog_main').AsInteger,data);
                            UpSuccess := dmLogUpload.UploadLogData(WhereToUpload,Command,data,Response,ResultCode);
                         end; //INSERT

             'UPDATE' : begin
                          if (WhereToUpload=upQrzLog) then
                           Begin
                            ToMainThread('Replacing original '+dmLogUpload.Q.FieldByName('callsign').AsString,'');
                            dmLogUpload.PrepareInsertHeader(WhereToUpload,dmLogUpload.Q.Fields[0].AsInteger,dmLogUpload.Q.FieldByName('id_cqrlog_main').AsInteger,data,True);
                            UpSuccess := dmLogUpload.UploadLogData(WhereToUpload,Command,data,Response,ResultCode);
                            if (ResultCode=200) and ( (pos('OK',Response)>0) or (pos('REPLACE',Response)>0) ) then
                               Begin
                                 RemoveQrzLogId(dmLogUpload.Q.FieldByName('id_cqrlog_main').AsString);
                                 if (pos('OK',Response)>0) then
                                   Begin
                                     ToMainThread('QRZlog treats edited qso as a new one.','');
                                     ToMainThread('Original qso is left in QRZlog as is.','');
                                   end;
                               end
                           end   //upQrzLog
                          else
                           Begin
                              if (WhereToUpload=upUDPLog) then
                                  begin
                                    UpSuccess  := True;
                                    Response   := '';
                                    ResultCode := 200
                                  end
                              else begin
                                //call/date/time/band/mode changed = the old QSO has to be deleted first. Decided by the
                                //old_/new columns (upddeleted is 0 in logs from db version < 9 and is shared by
                                //all online logs); "already deleted at this online log" is kept per log
                                with dmLogUpload.Q do
                                  KeyChg := (FieldByName('callsign').AsString <> FieldByName('old_callsign').AsString) or
                                            (FieldByName('qsodate').AsString  <> FieldByName('old_qsodate').AsString)  or
                                            (Copy(FieldByName('time_on').AsString,1,5) <> Copy(FieldByName('old_time_on').AsString,1,5)) or
                                            (FieldByName('band').AsString     <> FieldByName('old_band').AsString) or
                                            //Club Log keeps a QSO with another mode (also an empty one) next to the new one
                                            ((WhereToUpload = upClubLog) and
                                             (FieldByName('mode').AsString <> FieldByName('old_mode').AsString));
                                if OldDelTable then
                                  NeedOldDel := KeyChg and not dmLogUpload.OldKeyDeleted(GetLogName,LastSeenId)
                                else
                                  NeedOldDel := dmLogUpload.Q.FieldByName('upddeleted').asInteger = 1
                              end;
                              if (WhereToUpload<>upUDPLog) and NeedOldDel then
                                  begin
                                    ToMainThread('Deleting original '+dmLogUpload.Q.FieldByName('old_callsign').AsString,'');
                                    dmLogUpload.PrepareDeleteHeader(WhereToUpload,dmLogUpload.Q.Fields[0].AsInteger,dmLogUpload.Q.FieldByName('id_cqrlog_main').AsInteger,data);

                                    if debug then
                                        begin
                                          Writeln('data.Text:');
                                          Writeln(data.Text)
                                        end;

                                    UpSuccess := dmLogUpload.UploadLogData(WhereToUpload,'DELETE',data,Response,ResultCode);

                                    if debug then
                                        begin
                                          Writeln('Response  : ',Response);
                                          Writeln('ResultCode: ',ResultCode)
                                        end
                                  end
                              else if WhereToUpload<>upUDPLog then begin
                                if KeyChg then
                                  ToMainThread('Already deleted '+dmLogUpload.Q.FieldByName('old_callsign').AsString,'');
                                UpSuccess  := True;
                                Response   := '';
                                ResultCode := 200
                              end;

                              if UpSuccess then
                                  begin
                                    NotMatched := ClNotMatched(Response);   //raw answer, before it is translated
                                    Response := dmLogUpload.GetResultMessage(WhereToUpload,Response,ResultCode,ErrorCode);
                                    if NotMatched then
                                    begin
                                      //Club Log has no QSO with the old call/date/time/band: nothing to delete. Before,
                                      //the run stopped here and the same change stopped every later run
                                      ToMainThread(dmLogUpload.Q.FieldByName('old_callsign').AsString+': Club Log has '+
                                                   'no QSO with the original data (not matched) - taken as already deleted','');
                                      ErrorCode := 0
                                    end;
                                    if (ErrorCode = 1) then
                                        begin
                                          ToMainThread('Could not delete original QSO data!','');
                                          Break
                                        end
                                    else if (ErrorCode = 2) then
                                        begin
                                          ToMainThread('Could not delete original QSO data. Reason: ' + Response,'');
                                        end
                                    else if (WhereToUpload<>upUDPLog) then
                                       ToMainThread('','OK');

                                    AlreadyDel := True;
                                    data.Clear;
                                    dmLogUpload.PrepareUserInfoHeader(WhereToUpload,data);
                                    ToMainThread('Uploading updated '+dmLogUpload.Q.FieldByName('callsign').AsString,'');
                                    dmLogUpload.PrepareInsertHeader(WhereToUpload,dmLogUpload.Q.Fields[0].AsInteger,dmLogUpload.Q.FieldByName('id_cqrlog_main').AsInteger,data);
                                    UpSuccess := dmLogUpload.UploadLogData(WhereToUpload,Command,data,Response,ResultCode)
                                  end
                              else
                                ToMainThread('Update failed! Check Internet connection','')
                           end;
                        end; //UPDATE


             'DELETE' : begin
                          ToMainThread('Deleting '+dmLogUpload.Q.FieldByName('old_callsign').AsString,'');
                          dmLogUpload.PrepareDeleteHeader(WhereToUpload,dmLogUpload.Q.Fields[0].AsInteger,dmLogUpload.Q.FieldByName('id_cqrlog_main').AsInteger,data);
                          UpSuccess := dmLogUpload.UploadLogData(WhereToUpload,Command,data,Response,ResultCode)
                        end;

             else
                         begin
                           if Command='IGNORE' then
                              ToMainThread(IgnoredText(dmLogUpload.Q.FieldByName('callsign').AsString),'');
                           if debug then
                                Writeln('Case/else command: ',Command);
                           if not dmLogUpload.MarkOneAsUploaded(GetLogName,dmLogUpload.Q.FieldByName('id').AsInteger) then
                           begin
                             ToMainThread(RowCall + ': ' + C_MARK_FAILED,'');
                             ErrorCode := 1;
                             Break
                           end;
                           dmLogUpload.Q.Next;
                           Continue
                         end;

           end; //Case Command


       if debug then
        begin
          Writeln('Past Case Command:');
          Writeln('-----------');
          Writeln('data.Text:');
          Writeln(data.Text);
          Writeln('Response  : ',Response);
          Writeln('ResultCode: ',ResultCode);
          Writeln('ErrorCode: ',ErrorCode);
          Writeln('-----------')
        end;

       //parsing responses is a big mess. Online logs should provide clear list of all possible errorcodes
       //I guess this does not work in real life if errors happen

        NotMatched := UpSuccess and (Command = 'DELETE') and ClNotMatched(Response);   //raw answer
        Response := dmLogUpload.GetResultMessage(WhereToUpload,Response,ResultCode,ErrorCode);
        if NotMatched then
        begin
          //the QSO is not (any more) at Club Log: the delete is done, go on with the queue
          ToMainThread(dmLogUpload.Q.FieldByName('old_callsign').AsString+': Club Log has no such QSO (not matched) - '+
                       'taken as already deleted','');
          ErrorCode := 0;
          Response  := 'OK'
        end;

        if UpSuccess then  //UpSucces means connect to HTTP server was ok
          begin
            if debug then
              begin
                Writeln('UpSUccess:');
                Writeln('-----------');
                Writeln('Response  : ',Response);
                Writeln('ResultCode: ',ResultCode);
                Writeln('ErrorCode: ',ErrorCode);
                Writeln('-----------')
              end;

           if    (pos('OK',Response)>0)
            or ( (pos('REPLACE',Response)>0) and (WhereToUpload = upQrzLog) and (Command = 'UPDATE') )
            and  (ErrorCode=0) then
             Begin
               if (WhereToUpload = upQrzLog) then
                Begin
                  cqrlogId := dmLogUpload.Q.FieldByName('id_cqrlog_main').AsString;
                  if (Command = 'INSERT') or (Command = 'UPDATE')then
                    begin
                      // Parse and save QRZ LOGID after successful INSERT
                      qrzLogId := ExtractWord(2,Response,[' ']);
                      AddQrzLogId(cqrlogId,qrzLogId);
                    end;
                if (Command = 'DELETE') then
                  begin
                   RemoveQrzLogId(cqrlogId);
                  end;
                end;
                if not dmLogUpload.MarkOneAsUploaded(GetLogName,dmLogUpload.Q.FieldByName('id').AsInteger) then
                begin
                  ToMainThread(RowCall + ': ' + C_MARK_FAILED,'');
                  ErrorCode := 1;
                  Break
                end;
                ToMainThread('','OK')   //only after the mark (a failed mark is not an "OK")
             end
           else
             Begin     //no success with HTTP connect
               ToMainThread('',Response);
               case ErrorCode of

                    1   :  Begin
                             if AlreadyDel then  //if cmd was update, delete was successful but new insert was not
                               begin
                                OldKeyWasDeleted;
                                Break //cannot continue when fatal error
                               end
                              else
                               begin
                                Break;
                               end;
                             {     //this below is not a good idea! It does not let user to try again with same qso.
                             else
                               begin   //this will pass by QSO and forget it for new tries
                                 dmLogUpload.MarkOneAsUploaded(GetLogName,dmLogUpload.Q.FieldByName('id').AsInteger);
                                 ErrorCode := 0  //reset duplicate/warning codes so Done... is shown
                               end;
                               }
                           end;

                    2   :  Begin
                             if dmLogUpload.MarkOneAsUploaded(GetLogName,dmLogUpload.Q.FieldByName('id').AsInteger) then
                               ErrorCode:=0
                             else
                             begin
                               ToMainThread(RowCall + ': ' + C_MARK_FAILED,'');
                               ErrorCode := 1;
                               Break
                             end
                           End;
                    3   :  Begin
                             Break;
                           End;
                    4   :  Begin
                             Break;
                           End;
                    5   :  Begin
                             Break;
                           End;

             end; //case ErrorCode
            end
          end   //UPsuccess  (network ok)
        else
            begin //not UPsuccess (network fail)
              if AlreadyDel then  //if cmd was update, delete was successful but new insert was not
                begin
                  OldKeyWasDeleted
                end;
              ToMainThread('Upload failed! Check Internet connection','');
              ToMainThread(Response,'');
              ErrorCode := 1;
              Break
            end;

        Sleep(800+Random(800)); //we don't want to make small DDOS attack to server
        dmLogUpload.Q.Next
      end; //while not dmLogUpload.Q.Eof do

        if (ErrorCode > 0) then
          ToMainThread('Failed - check reason! (start from command console as: Cqrlog --debug=-256)','')
        else
          Begin
           //up to the last change of THIS run: a QSO saved meanwhile is still waiting (max(id) marked it unsent)
           if (LastSeenId > 0) and not dmLogUpload.MarkAsUploaded(GetLogName,LastSeenId) then
             ToMainThread('Could not record the upload in the log database - the changes are sent again with the next run','')
           else begin
             if OldDelTable then
               dmLogUpload.OldKeyDeletedCleanup(GetLogName,LastSeenId);
             ToMainThread('Done ...','')
           end
          end;

      finally
        dmLogUpload.Q.Close;
        dmLogUpload.trQ.RollBack
      end;
      Sleep(500)
    except
      on E : Exception do
        Writeln(E.Message)
    end
   end //not ClubBulk --------------------------------------------------------------------------------------------------------
  else
   Begin  // ClubBulk --------------------------------------------------------------------------------------------------------
     BulkUp:=0;
     BulkIgn:=0;
     try try
         dmLogUpload.Q.Close;
         dmLogUpload.Q.SQL.Text := Format(C_SEL_UPLOAD_STATUS,[QuotedStr(GetLogName)]);
         dmLogUpload.Q.Open;
         LastId := dmLogUpload.Q.FieldByName('id_log_changes').AsInteger;

         dmLogUpload.Q.Close;
         dmLogUpload.Q.SQL.Text := Format(C_SEL_LOG_CHANGES,[LastId]);
         dmLogUpload.Q.Open;
         if dmLogUpload.Q.Fields[0].IsNull then
         begin
           ToMainThread('All QSO already uploaded','');
           exit
         end;
         ToMainThread('Using bulk upload for '+IntToStr(CLubCount)+' changes','');
         tmpdata.clear;

         AssignFile(filepart,StreamFile);
         ReWrite(filepart);

         while not dmLogUpload.Q.Eof do
         begin
           if debug then
              writeln('id:',dmLogUpload.Q.FieldByName('id').AsString);
           LastSeenId := dmLogUpload.Q.Fields[0].AsInteger;   //everything read here goes into the one bulk file
           AlreadyDel := False;
           Command := dmLogUpload.Q.FieldByName('cmd').AsString;

         if Command='UPDATE' then //check if there is log/action-change based ignores
         Begin
            if ShouldIgnore(WhereToUpload,dmLogUpload.Q.FieldByName('ignorelog').AsInteger) then
             begin
              if debug then
                begin
                  Writeln(Command,' should be ignored with log mask ',IntToBin(dmLogUpload.Q.FieldByName('ignorelog').AsInteger,5,0));
                end;
              Command:='IGNORE';
             end;
         end;

           data.Clear;

           if (pos('DONE',Command)>0) then
             begin
               if debug then
                  Writeln('xxxDONE not command:',Command);
               dmLogUpload.Q.Next;
               Continue
             end;

           if (Command = 'DELETE') then
                ToMainThread(Command+' '+dmLogUpload.Q.FieldByName('old_callsign').AsString,'')
              else
                ToMainThread(Command+' '+dmLogUpload.Q.FieldByName('callsign').AsString,'');

           inc(BulkUp); //inc one qso to upload
           case Command of
             'INSERT'   :  begin
                             dmLogUpload.PrepareInsertHeader(WhereToUpload,dmLogUpload.Q.Fields[0].AsInteger,dmLogUpload.Q.FieldByName('id_cqrlog_main').AsInteger,data);
                             tmp:=data[0];
                             Write(filepart,copy(tmp,pos('=<',tmp)+1,length(tmp))+CRLF);
                           end;

             'UPDATE'   : Begin
                            //we get better format from modified HamQth-delete
                            dmLogUpload.PrepareDeleteHeader(upHamQth,dmLogUpload.Q.Fields[0].AsInteger,dmLogUpload.Q.FieldByName('id_cqrlog_main').AsInteger,data);
                            tmp:=copy(data[0],6,length(data[0]));
                            tmp:=StringReplace(tmp,'OLD_','',[rfReplaceAll,rfIgnoreCase]);
                            tmp:=tmp+'<'+dmUtils.StringToADIF('QSLCALL',UpperCase(cqrini.ReadString('Station', 'Call', '')))+'<EOR>'+LineEnding; //station call as QSLCALL will delete qso
                            Write(filepart,tmp+CRLF);
                            AlreadyDel := true;
                            data.Clear;
                            dmLogUpload.PrepareInsertHeader(WhereToUpload,dmLogUpload.Q.Fields[0].AsInteger,dmLogUpload.Q.FieldByName('id_cqrlog_main').AsInteger,data);
                            tmp:=data[0];
                            Write(filepart,copy(tmp,pos('=<',tmp)+1,length(tmp))+CRLF);
                          end;

             'DELETE'   : Begin
                            //we get better format from modified HamQth-delete
                            dmLogUpload.PrepareDeleteHeader(upHamQth,dmLogUpload.Q.Fields[0].AsInteger,dmLogUpload.Q.FieldByName('id_cqrlog_main').AsInteger,data);
                            tmp:=copy(data[0],6,length(data[0]));
                            tmp:=StringReplace(tmp,'OLD_','',[rfReplaceAll,rfIgnoreCase]);
                            tmp:=tmp+'<'+dmUtils.StringToADIF('QSLCALL',UpperCase(cqrini.ReadString('Station', 'Call', '')))+'<EOR>'+LineEnding; //station call as QSLCALL will delete qso
                            Write(filepart,tmp+CRLF);
                            AlreadyDel := true;
                          end;

             else
                         begin
                           if Command='IGNORE' then
                             Begin
                              ToMainThread(IgnoredText(dmLogUpload.Q.FieldByName('callsign').AsString),'');
                              inc(BulkIgn); //inc one qso to ignore
                             end;
                           if debug then
                                Writeln('Case/else command: ',Command);
                           dmLogUpload.Q.Next;
                           Continue
                         end;

           end;

         dmLogUpload.Q.Next
         end; //combine bulk while dmLogUpload.Q.Eof do

         close(filepart);
         if ClRestAbortRequested then   //program exit / log switch while the file was written: send nothing
         begin
           ToMainThread('Upload stopped (program exit or log switch)','');
           exit
         end;
         tmpdata.Add('file='+StreamFile);
         dmLogUpload.PrepareUserInfoHeader(WhereToUpload,tmpdata);

         if debug then
         begin
           writeln('*Next to upload bulk data:',LineEnding,'tmpdata:',LineEnding,tmpdata.text);
         end;

         if (BulkUp<>BulkIgn) and (BulkUp>0) then   //something to upload
                UpSuccess := dmLogUpload.UploadLogData(WhereToUpload,'BULK',tmpdata,Response,ResultCode)
            else
               Begin
                UpSuccess:=True;
                ResultCode:=200;
                Response:='Bulk:No QSOs to upload';
               end;

         if debug then
           begin
             Writeln('-----------');
             Writeln('Response  : ',Response);
             Writeln('ResultCode: ',ResultCode);
             Writeln('-----------')
           end;

         if UpSuccess then
           begin
              BulkResp1 := trim(ExtractWord(1,Response,[':']));
              BulkResp2 := trim(ExtractWord(2,Response,[':']));
              Response := dmLogUpload.GetResultMessage(WhereToUpload,Response,ResultCode,ErrorCode);
              if debug then
               begin
                 Writeln('-----------');
                 Writeln('Response  : ',Response);
                 Writeln('ResultCode: ',ResultCode);
                 Writeln('ErrorCode: ',ErrorCode);
                 Writeln('-----------')
               end;
              if (pos('OK',Response)>0) and (ErrorCode=0) then
               ToMainThread('','OK')
             else
               begin
                ToMainThread(Response,'');
               end;
           end
          else
           begin //not UPsuccess (network fail)
              ToMainThread('Upload failed! Check Internet connection','');
              ErrorCode := 1;
           end;

         if (ErrorCode = 0) then
           Begin
            ToMainThread(BulkResp1,'');
            ToMainThread(BulkResp2,'');
            //up to the last change in the file: a QSO saved during the upload stays waiting
            if (LastSeenId > 0) and not dmLogUpload.MarkAsUploaded(GetLogName,LastSeenId) then
              ToMainThread('Could not record the upload in the log database - the changes are sent again with the next run','')
            else
              ToMainThread('Done ...','')
           end
         else
            ToMainThread('Failed - check reason with debug!','');

       finally
         dmLogUpload.Q.Close;
         dmLogUpload.trQ.RollBack
       end;
     except
       on E : Exception do
         Writeln(E.Message)
     end
   end;//ClubBulk --------------------------------------------------------------------------------------------------------

  finally
    FreeAndNil(tmpdata);
    FreeAndNil(data);
    frmLogUploadStatus.thRunning := False
  end
end;

type
  TClRestItem = record
    LogId      : Integer;   // log_changes.id
    CqrId      : Integer;   // cqrlog_main.id
    Cmd        : String;    // INSERT / UPDATE / DELETE / SKIP / IGNORE
    Call       : String;
    OldCall    : String;
    KeyChanged : Boolean;   // UPDATE that changed call/date/time/band of an uploaded QSO
    UpdDeleted : Integer;
  end;

procedure TUploadThread.ClubLogRestUpload;
const
  C_SEL_UPLOAD_STATUS = 'select * from upload_status where logname=%s';
  C_SEL_LOG_CHANGES   = 'select * from log_changes where id > %d order by id';
var
  items     : array of TClRestItem;
  sendIdx   : array of Integer;
  nItems,
  nSend,
  i         : Integer;
  LastId    : Integer;
  Command   : String;
  Token,
  BaseUrl,
  OwnCall   : String;
  Failed    : Boolean = False;
  PxHost, PxPort, PxUser, PxPass : String;
  UA        : String;
  QsoId     : String;
  HdrRetry  : Integer;              // Retry-After header of the last answer (seconds, 0 = none)
  delIdx    : array of Integer;     // DELETE items waiting to be sent (their qsoid is in delIds)
  delIds    : TStringList;
  nDel      : Integer;
  HaveTable : Boolean;
  Defer     : Boolean = False;     // results of a batch: written in one transaction (CommitDefer)
  defLast   : Integer = 0;
  defCqr    : array of Integer;
  defQso    : TStringList = nil;
  defLog    : TStringList = nil;   // log_changes ids of the deferred results (taken out of the counter when the mark fails)

  { do not send anything before Secs seconds have passed }
  procedure WaitFor(Secs : Integer);
  begin
    if Secs < 1 then Secs := 1;
    if Secs > 3600 then Secs := 3600;
    GClRestWaitUntil := Now + Secs / SecsPerDay;
    ToMainThread('Next try after ' + FormatDateTime('hh:nn:ss',GClRestWaitUntil) + ' (in ' + IntToStr(Secs) + ' s)','')
  end;

  function Adif(idx : Integer) : String;
  var
    d : TStringList;
  begin
    d := TStringList.Create;
    try
      dmLogUpload.PrepareInsertHeader(upClubLog,items[idx].LogId,items[idx].CqrId,d);
      Result := '';
      if d.Count > 0 then
        Result := Copy(d[0],Pos('=',d[0])+1,MaxInt)
    finally
      d.Free
    end
  end;

  { one transaction for the qsoids and the "uploaded up to" mark of the results collected while Defer }
  procedure CommitDefer;
  var
    ok : Boolean;
    k, j : Integer;
  begin
    ok := True;
    if (defLast > 0) or (defQso.Count > 0) then
      try
        ok := dmLogUpload.ClBatchMark(GetLogName,defLast,defCqr,defQso,HaveTable)
      except
        on E : Exception do
        begin
          Writeln('ClBatchMark: ',E.Message);
          ok := False
        end
      end;
    if not ok then
      fMarkFailed := True;
    if not ok then
      //nothing was recorded (rolled back): these QSOs are sent again next run, so they are not "ok" in the counter
      for k := 0 to defLog.Count-1 do
      begin
        j := fHighOk.IndexOf(defLog[k]);
        if j >= 0 then
          fHighOk.Delete(j)
      end;
    defLast := 0;
    defQso.Clear;
    defLog.Clear;
    SetLength(defCqr,0);
    if not ok then
      raise Exception.Create('the Club Log results could not be saved in the database')   //stops the run (Failed)
  end;

  procedure DeferMark(idx : Integer; const QsoId : String);
  begin
    if QsoId <> '' then
    begin
      SetLength(defCqr,defQso.Count+1);
      defCqr[defQso.Count] := items[idx].CqrId;
      defQso.Add(QsoId)
    end;
    defLog.Add(IntToStr(items[idx].LogId));
    defLast := items[idx].LogId
  end;

  { True = go on with the next contact }
  function Handle(idx : Integer; const r : TClRestResult; Quiet : Boolean = False) : Boolean;
  begin
    Result := False;
    case r.Kind of
      crkOk       : begin
                      if HaveTable and (r.QsoId <> '') and (not Defer) then
                        dmLogUpload.ClQsoIdSave(items[idx].CqrId,r.QsoId);   //needed to delete it later
                      if r.Status = 'duplicate' then
                        ToMainThread(items[idx].Call + ': already in Club Log (duplicate)','')
                      else if r.Status = 'updated' then
                        ToMainThread(items[idx].Call + ': Club Log updated the QSO' +
                                     IfThen(r.Message <> '',' - ' + r.Message,''),'');
                      if r.Warning <> '' then
                        ToMainThread(items[idx].Call + ': ' + r.Warning,'');
                      if Defer then
                        DeferMark(idx,r.QsoId)
                      else if not dmLogUpload.MarkOneAsUploaded(GetLogName,items[idx].LogId) then
                      begin
                        ToMainThread(items[idx].Call + ': ' + C_MARK_FAILED,'');
                        fMarkFailed := True;
                        exit   //Result False: the run stops and counts as failed, the QSO is not counted as ok
                      end;
                      if not Quiet then
                        ToMainThread('','OK');   //after the mark: a failed mark is not shown as OK first
                      fHighOk.Add(IntToStr(items[idx].LogId));
                      Result := True
                    end;
      crkRejected : begin
                      ToMainThread(items[idx].Call + ' rejected by Club Log: ' + r.Message,'');
                      //it will never be accepted: do not block the rest
                      if Defer then
                        DeferMark(idx,'')
                      else if not dmLogUpload.MarkOneAsUploaded(GetLogName,items[idx].LogId) then
                      begin
                        ToMainThread(items[idx].Call + ': ' + C_MARK_FAILED,'');
                        fMarkFailed := True;
                        exit
                      end;
                      Result := True
                    end;
      crkAuth     : begin
                      ClRestBlock(ClRestBlockKey(Token,OwnCall,BaseUrl));
                      ToMainThread('Club Log denied access: ' + r.Message,'');
                      ToMainThread('Check the API token and the callsign in Preferences. No further uploads are tried ' +
                                   'until the token, the callsign or the URL is changed or Preferences are saved with OK.','')
                    end;
      crkLimit    : begin
                      ToMainThread('Club Log request allowance used up: ' + r.Message + ' - try again later','');
                      WaitFor(ClRestWaitSecs(HdrRetry,r.RetryAfter))   //Retry-After header, body, else 60 s
                    end;
      crkServer   : begin
                      ToMainThread('Club Log server problem: ' + r.Message + ' - try again later','');
                      WaitFor(ClRestWaitSecs(HdrRetry,r.RetryAfter))   //"do not immediately repeat a write"; 60 s without Retry-After
                    end
    else
      ToMainThread('Unexpected Club Log answer: ' + r.Message,'')
    end
  end;

  { one contact: POST /qso }
  function SendOne(idx : Integer) : Boolean;
  var
    Code : Integer;
    Resp,
    Err  : String;
  begin
    Result := False;
    ToMainThread('Uploading ' + items[idx].Call,'');
    if not ClRestHttp('POST',BaseUrl + '/qso',Token,UA,PxHost,PxPort,PxUser,PxPass,15000,
                      ClRestSingleBody(OwnCall,Adif(idx)),Code,Resp,Err,HdrRetry) then
    begin
      ToMainThread(ClRestFailText(Err),'');
      exit
    end;
    if debug then
      Writeln('ClubLog REST single: HTTP ',Code,' ',Resp);
    Result := Handle(idx,ClRestParseQso(Code,Resp))   //a 400 with Club Log's JSON error = rejected (this QSO only)
  end;

  { sendIdx[first .. first+cnt-1]: POST /qso/batch (cnt > 1) }
  function SendMany(first,cnt : Integer) : Boolean;
  var
    Code : Integer;
    Resp,
    Err  : String;
    ad   : TStringList;
    rs   : TClRestResults;
    k,
    acc  : Integer;
    lids,
    cids : array of Integer;
  begin
    Result := False;
    ad := TStringList.Create;
    try
      //all ADIF of the batch with two selects (Adif() costs two per QSO)
      SetLength(lids,cnt);
      SetLength(cids,cnt);
      for k := 0 to cnt-1 do
      begin
        lids[k] := items[sendIdx[first+k]].LogId;
        cids[k] := items[sendIdx[first+k]].CqrId
      end;
      dmLogUpload.ClubLogAdifBatch(lids,cids,ad);
      ToMainThread('Sending ' + IntToStr(cnt) + ' QSOs in one request ...','');
      if not ClRestHttp('POST',BaseUrl + '/qso/batch',Token,UA,PxHost,PxPort,PxUser,PxPass,30000,
                        ClRestBatchBody(OwnCall,ad),Code,Resp,Err,HdrRetry) then
      begin
        ToMainThread(ClRestFailText(Err),'');
        exit
      end;
      if debug then
        Writeln('ClubLog REST batch: HTTP ',Code,' ',Resp);
      if ClRestParseBatch(Code,Resp,cnt,rs) then
      begin
        acc := 0;
        Defer := True;
        try
          for k := 0 to cnt-1 do
          begin
            if not Handle(sendIdx[first+k],rs[k],True) then
              exit;
            if rs[k].Kind = crkOk then
              Inc(acc)
          end
        finally
          Defer := False;
          CommitDefer   //also when a result stopped the run: what was handled is recorded
        end;
        ToMainThread(IntToStr(acc) + ' of ' + IntToStr(cnt) + ' QSOs accepted by Club Log','');
        Result := True
      end
      else
      begin
        if (Code = 400) or (Code = 422) then
          ToMainThread('Club Log refused the batch request as a whole (HTTP ' + IntToStr(Code) + ': ' +
                       ClRestParseSingle(Code,Resp).Message + '), sending the QSOs one by one','')
        else
          ToMainThread('The batch answer could not be read, sending the QSOs one by one','');
        for k := first to first+cnt-1 do
        begin
          if not SendOne(sendIdx[k]) then
            exit;
          Sleep(500)
        end;
        Result := True
      end
    finally
      ad.Free
    end
  end;

  { send everything collected in sendIdx (batches of up to 100, a single contact as a plain POST /qso) }
  function Flush : Boolean;
  var
    posi,
    cnt  : Integer;
    ok   : Boolean;
  begin
    Result := True;
    posi := 0;
    while posi < nSend do
    begin
      cnt := nSend - posi;
      if cnt > C_CLREST_MAX_BATCH then
        cnt := C_CLREST_MAX_BATCH;
      if cnt = 1 then
        ok := SendOne(sendIdx[posi])
      else
        ok := SendMany(posi,cnt);
      if not ok then
      begin
        Result := False;
        exit
      end;
      posi := posi + cnt;   //no fixed pause: ClRestHttp keeps to at most 50 requests per minute
    end;
    nSend := 0
  end;

  { result of one delete; True = go on }
  function HandleDel(idx : Integer; const r : TClRestResult; Quiet : Boolean = False; HttpCode : Integer = 0) : Boolean;
  var
    qid : String;
  begin
    if (r.Kind = crkOther) and ClRestDeleteGiveUp(HttpCode) then
    begin
      //the request itself is refused (e.g. 405 Not Allowed): sending it again would stop every later upload for
      //ever. Leave this QSO to be deleted by hand and go on with the rest.
      qid := dmLogUpload.ClQsoIdGet(items[idx].CqrId);
      ToMainThread(items[idx].OldCall + ': Club Log refused the delete request (HTTP ' + IntToStr(HttpCode) + ') - ' +
                   'delete this QSO on clublog.org by hand' + IfThen(qid <> '',' (qsoid ' + qid + ')','') +
                   '; the upload goes on','');
      dmLogUpload.ClQsoIdForget(items[idx].CqrId);
      if items[idx].Cmd = 'DELETE' then
      begin
        if not dmLogUpload.MarkOneAsUploaded(GetLogName,items[idx].LogId) then
        begin
          ToMainThread(items[idx].OldCall + ': ' + C_MARK_FAILED,'');
          fMarkFailed := True;
          Result := False;
          exit
        end
      end;
      Result := True;
      exit
    end;
    if r.Kind = crkOk then
    begin
      if r.Status = 'not_found' then
        ToMainThread(items[idx].OldCall + ': not in Club Log any more','')
      else if not Quiet then
        ToMainThread(items[idx].OldCall + ': deleted from Club Log','');
      dmLogUpload.ClQsoIdForget(items[idx].CqrId);
      if items[idx].Cmd = 'DELETE' then
      begin
        if not dmLogUpload.MarkOneAsUploaded(GetLogName,items[idx].LogId) then
        begin
          ToMainThread(items[idx].OldCall + ': ' + C_MARK_FAILED,'');
          fMarkFailed := True;
          Result := False;
          exit
        end;
        fHighOk.Add(IntToStr(items[idx].LogId))
      end;
      Result := True
    end
    else if r.Kind = crkRejected then
    begin
      ToMainThread(items[idx].OldCall + ': Club Log refused to delete it: ' + r.Message,'');
      if (items[idx].Cmd = 'DELETE') and (not dmLogUpload.MarkOneAsUploaded(GetLogName,items[idx].LogId)) then
      begin
        ToMainThread(items[idx].OldCall + ': ' + C_MARK_FAILED,'');
        fMarkFailed := True;
        Result := False;
        exit
      end;
      Result := True
    end
    else
      Result := Handle(idx,r,True)   //401/403/429/5xx/other: stop (Handle reports it)
  end;

  { one QSO: POST /qso/deletions (qsoids = [<qsoid>]). The documented DELETE /qso/<qsoid> was answered by the
    real server with "405 Not Allowed" (nginx, 2026-11-05); the deletions endpoint (documented on the same page,
    1..100 ids) is a POST like every upload request }
  function DeleteOne(idx : Integer; const QsoId : String) : Boolean;
  var
    Code : Integer;
    Resp,
    Err  : String;
    ids  : TStringList;
    rs   : TClRestResults;
    r    : TClRestResult;
  begin
    Result := False;
    ToMainThread('Deleting ' + items[idx].OldCall + ' (qsoid ' + QsoId + ')','');
    ids := TStringList.Create;
    try
      ids.Add(QsoId);
      if not ClRestHttp('POST',BaseUrl + '/qso/deletions',Token,UA,PxHost,PxPort,PxUser,PxPass,15000,
                        ClRestDeletionsBody(ids),Code,Resp,Err,HdrRetry) then
      begin
        ToMainThread('Delete failed! Check Internet connection (' + Err + ')','');
        exit
      end;
      if debug then
        Writeln('ClubLog REST delete: HTTP ',Code,' ',Resp);
      if ClRestParseDeletions(Code,Resp,ids,rs) then
        r := rs[0]
      else
      begin
        r := ClRestParseSingle(Code,Resp);
        if Code = 422 then
          r.Kind := crkRejected   //this id is refused (not a valid qsoid): nothing to retry
        else if r.Kind <> crkOther then
          r.Kind := crkOther;
        if r.Message = '' then
          r.Message := 'Unexpected answer (HTTP ' + IntToStr(Code) + ')'
      end;
      Result := HandleDel(idx,r,False,Code)
    finally
      ids.Free
    end
  end;

  { send the collected deletes: POST /qso/deletions (up to 100 each; one id = DeleteOne) }
  function FlushDel : Boolean;
  var
    posi, cnt, k, done : Integer;
    ids  : TStringList;
    rs   : TClRestResults;
    Code : Integer;
    Resp, Err : String;
  begin
    Result := True;
    posi := 0;
    while posi < nDel do
    begin
      cnt := nDel - posi;
      if cnt > C_CLREST_MAX_BATCH then
        cnt := C_CLREST_MAX_BATCH;
      if cnt = 1 then
      begin
        if not DeleteOne(delIdx[posi],delIds[posi]) then
        begin
          Result := False;
          exit
        end
      end
      else
      begin
        ids := TStringList.Create;
        try
          for k := posi to posi+cnt-1 do
            ids.Add(delIds[k]);
          ToMainThread('Deleting ' + IntToStr(cnt) + ' QSOs in one request ...','');
          if not ClRestHttp('POST',BaseUrl + '/qso/deletions',Token,UA,PxHost,PxPort,PxUser,PxPass,30000,
                            ClRestDeletionsBody(ids),Code,Resp,Err,HdrRetry) then
          begin
            ToMainThread('Delete failed! Check Internet connection (' + Err + ')','');
            Result := False;
            exit
          end;
          if debug then
            Writeln('ClubLog REST deletions: HTTP ',Code,' ',Resp);
          if ClRestParseDeletions(Code,Resp,ids,rs) then
          begin
            done := 0;
            for k := 0 to cnt-1 do
            begin
              if not HandleDel(delIdx[posi+k],rs[k],True,Code) then
              begin
                Result := False;
                exit
              end;
              if rs[k].Kind = crkOk then
                Inc(done)
            end;
            ToMainThread(IntToStr(done) + ' of ' + IntToStr(cnt) + ' QSOs deleted from Club Log','')
          end
          else
          begin
            if (Code = 400) or (Code = 422) then
              ToMainThread('Club Log refused the delete request as a whole (HTTP ' + IntToStr(Code) + ': ' +
                           ClRestParseSingle(Code,Resp).Message + '), deleting the QSOs one by one','')
            else
              ToMainThread('The delete answer could not be read, deleting the QSOs one by one','');
            for k := posi to posi+cnt-1 do
            begin
              if not DeleteOne(delIdx[k],delIds[k]) then
              begin
                Result := False;
                exit
              end;
              Sleep(500)
            end
          end
        finally
          ids.Free
        end
      end;
      posi := posi + cnt   //paced by ClRestHttp (at most 50 requests per minute)
    end;
    nDel := 0;
    delIds.Clear
  end;

begin
  items := nil;
  sendIdx := nil;
  nItems := 0;
  nSend  := 0;
  Token   := cqrini.ReadString('OnlineLog','ClToken','');
  OwnCall := UpperCase(Trim(cqrini.ReadString('OnlineLog','ClUserName','')));
  BaseUrl := Trim(cqrini.ReadString('OnlineLog','ClRestUrl',C_CLREST_URL));
  while (Length(BaseUrl) > 0) and (BaseUrl[Length(BaseUrl)] = '/') do
    Delete(BaseUrl,Length(BaseUrl),1);
  if BaseUrl = '' then
    BaseUrl := C_CLREST_URL;
  PxHost := cqrini.ReadString('Program','Proxy','');
  PxPort := cqrini.ReadString('Program','Port','');
  PxUser := cqrini.ReadString('Program','User','');
  PxPass := cqrini.ReadString('Program','Passwd','');
  UA     := 'Cqrlog_Improved/' + cVersion;

  //TLS certificate check of the REST requests (ini-only switch, 1/0; ClRestCaFile = own CA bundle)
  ClRestSetTls(cqrini.ReadBool('OnlineLog','ClRestVerifyTls',True),cqrini.ReadString('OnlineLog','ClRestCaFile',''));

  if ClRestIsBlocked(ClRestBlockKey(Token,OwnCall,BaseUrl)) then
  begin
    ToMainThread('Club Log refused this API token / callsign earlier. Change the token or the callsign in ' +
                 'Preferences > Online log upload (or press OK there) to try again.','');
    exit
  end;

  if Now < GClRestWaitUntil then
  begin
    ToMainThread('Club Log asked to wait - nothing is sent before ' + FormatDateTime('hh:nn:ss',GClRestWaitUntil) +
                 ', the QSOs stay queued','');
    exit
  end;

  if dmLogUpload.trQ.Active then dmLogUpload.trQ.RollBack;
  dmLogUpload.trQ.StartTransaction;
  try
    dmLogUpload.Q.Close;
    dmLogUpload.Q.SQL.Text := Format(C_SEL_UPLOAD_STATUS,[QuotedStr(GetLogName)]);
    dmLogUpload.Q.Open;
    LastId := dmLogUpload.Q.FieldByName('id_log_changes').AsInteger;

    dmLogUpload.Q.Close;
    dmLogUpload.Q.SQL.Text := Format(C_SEL_LOG_CHANGES,[LastId]);
    dmLogUpload.Q.Open;
    if dmLogUpload.Q.Fields[0].IsNull then
    begin
      fRunFailed := False;
      ToMainThread('All QSO already uploaded','');
      exit
    end;
    while not dmLogUpload.Q.Eof do
    begin
      Command := dmLogUpload.Q.FieldByName('cmd').AsString;
      if (Command = 'UPDATE') and
         ShouldIgnore(WhereToUpload,dmLogUpload.Q.FieldByName('ignorelog').AsInteger) then
        Command := 'IGNORE'
      else if (Command <> 'INSERT') and (Command <> 'UPDATE') and (Command <> 'DELETE') then
        Command := 'SKIP';   //xxxDONE markers of other logs
      if Length(items) <= nItems then
        SetLength(items,nItems + 64);
      items[nItems].LogId      := dmLogUpload.Q.Fields[0].AsInteger;
      items[nItems].CqrId      := dmLogUpload.Q.FieldByName('id_cqrlog_main').AsInteger;
      items[nItems].Cmd        := Command;
      items[nItems].Call       := dmLogUpload.Q.FieldByName('callsign').AsString;
      items[nItems].OldCall    := dmLogUpload.Q.FieldByName('old_callsign').AsString;
      items[nItems].UpdDeleted := dmLogUpload.Q.FieldByName('upddeleted').AsInteger;
      //only the old_/new key columns decide: upddeleted is 0 in logs upgraded from db version < 9 and is cleared
      //by the HamQTH/HRDLog path (MarkAsUpDeleted), which made Club Log keep the old QSO next to the new one
      items[nItems].KeyChanged := (Command = 'UPDATE') and
         ( (dmLogUpload.Q.FieldByName('callsign').AsString  <> dmLogUpload.Q.FieldByName('old_callsign').AsString) or
           (dmLogUpload.Q.FieldByName('qsodate').AsString   <> dmLogUpload.Q.FieldByName('old_qsodate').AsString)  or
           (Copy(dmLogUpload.Q.FieldByName('time_on').AsString,1,5) <> Copy(dmLogUpload.Q.FieldByName('old_time_on').AsString,1,5)) or
           (dmLogUpload.Q.FieldByName('band').AsString      <> dmLogUpload.Q.FieldByName('old_band').AsString) or
           //a changed mode (also from an empty one) is another QSO for Club Log: delete the old one first
           (dmLogUpload.Q.FieldByName('mode').AsString      <> dmLogUpload.Q.FieldByName('old_mode').AsString) );
      if (Command = 'INSERT') or (Command = 'UPDATE') or (Command = 'DELETE') then
        fHighTgt.Add(IntToStr(items[nItems].LogId))
      else if Command = 'IGNORE' then
        fHighIgn.Add(IntToStr(items[nItems].LogId));
      Inc(nItems);
      dmLogUpload.Q.Next
    end
  finally
    dmLogUpload.Q.Close;
    dmLogUpload.trQ.RollBack
  end;

  if debug then
    Writeln('ClubLog REST: ',nItems,' change(s) to handle');
  if fCountHigh then
    Synchronize(@SyncHigh);   //show the new targets at once
  SetLength(sendIdx,nItems);
  SetLength(delIdx,nItems);
  nDel := 0;
  HdrRetry := 0;
  delIds := TStringList.Create;
  defQso := TStringList.Create;
  defLog := TStringList.Create;
  HaveTable := dmLogUpload.ClQsoIdPrepare;
  if HaveTable then
    dmLogUpload.ClOldKeyDeletedCleanup(LastId);   //"old key deleted" notes of rows that are uploaded now
  try
    for i := 0 to nItems-1 do
    begin
      if ClRestAbortRequested then
      begin
        ToMainThread('Upload stopped (program exit or log switch), the rest stays queued','');
        Failed := True;
        break
      end;
      if (items[i].Cmd = 'INSERT') or (items[i].Cmd = 'UPDATE') then
      begin
        // the order is kept: deletes collected before this contact go first
        if not FlushDel then
        begin
          Failed := True;
          break
        end;
        if items[i].KeyChanged then
        begin
          // call/date/time/band/mode changed: Club Log would keep the old QSO next to the new one -> delete it first.
          // Send what is collected FIRST: an INSERT/UPDATE of this QSO still waiting in sendIdx gets its qsoid
          // only when it is uploaded (else the old entry was uploaded with the batch and could never be deleted;
          // also A->B->C in one run: B is uploaded, then deleted, then C is sent)
          if not Flush then
          begin
            Failed := True;
            break
          end;
          QsoId := '';
          if HaveTable then
            QsoId := dmLogUpload.ClQsoIdGet(items[i].CqrId);
          if QsoId <> '' then
          begin
            if not DeleteOne(i,QsoId) then
            begin
              Failed := True;
              break
            end;
            //deleted (or not there any more): remember it for this row, the POST of the new data may still fail
            if HaveTable and (dmLogUpload.ClQsoIdGet(items[i].CqrId) = '') then
              dmLogUpload.ClOldKeyDeletedSave(items[i].LogId)
          end
          else if HaveTable and dmLogUpload.ClOldKeyDeleted(items[i].LogId) then
          begin
            if debug then
              Writeln('ClubLog REST: old QSO of change ',items[i].LogId,' was deleted in an earlier run')
          end
          else
            ToMainThread(items[i].OldCall + ': the Club Log qsoid of the old QSO data is not known - ' +
                         'delete the old entry on clublog.org by hand if call, date, time, band or mode changed','')
        end;
        sendIdx[nSend] := i;
        Inc(nSend)
      end
      else
      begin
        // a contact that is not sent: first send what was collected before it, so the order is kept
        if not Flush then
        begin
          Failed := True;
          break
        end;
        if items[i].Cmd = 'DELETE' then
        begin
          QsoId := '';
          if HaveTable then
            QsoId := dmLogUpload.ClQsoIdGet(items[i].CqrId);
          if QsoId <> '' then
          begin
            delIdx[nDel] := i;
            delIds.Add(QsoId);
            Inc(nDel);
            Continue   //marked as uploaded when Club Log has answered
          end;
          // marking it moves the "uploaded up to" mark: the deletes collected before it must be done first
          if not FlushDel then
          begin
            Failed := True;
            break
          end;
          ToMainThread(items[i].OldCall + ': the Club Log qsoid of this QSO is not known (not uploaded with ' +
                       'the REST API) - delete it on clublog.org by hand','')
        end
        else
        begin
          if not FlushDel then
          begin
            Failed := True;
            break
          end;
          if items[i].Cmd = 'IGNORE' then
            ToMainThread(IgnoredText(items[i].Call),'')
        end;
        if not dmLogUpload.MarkOneAsUploaded(GetLogName,items[i].LogId) then
        begin
          ToMainThread(IfThen(items[i].Call <> '',items[i].Call,items[i].OldCall) + ': ' + C_MARK_FAILED,'');
          fMarkFailed := True;
          Failed := True;
          break
        end
      end
    end;
    if (not Failed) and ((not FlushDel) or (not Flush)) then
      Failed := True
  except
    on E : Exception do
    begin
      Failed := True;
      Writeln(E.Message);
      ToMainThread('Upload stopped: ' + E.Message,'')
    end
  end;

  FreeAndNil(delIds);
  FreeAndNil(defQso);
  FreeAndNil(defLog);
  fRunFailed := Failed;
  if fMarkFailed and (frmLogUploadStatus.ClHighMarkFails >= C_CL_MARK_FAIL_MAX-1) then
    //the same QSO would be sent again (as a duplicate) every few minutes for ever
    ToMainThread('The log database refused to record the upload ' + IntToStr(C_CL_MARK_FAIL_MAX) + ' times in a row: ' +
                 'automatic retries are stopped. Check the database (see the console); the next saved QSO or ' +
                 '"Reset High-RealtimeUpload counter" tries again.','');
  if Failed then
    ToMainThread('Failed - check reason! (start from command console as: Cqrlog --debug=-256)','')
  else
    ToMainThread('Done ...','');
  Sleep(100)   //was 500: the next online log (and the next Club Log run) waited for it
end;

procedure TUploadThread.SyncHigh;
var
  i, j : Integer;
begin
  //main thread
  with frmLogUploadStatus do
  if HighGen = ClHighLogGen then   //a run of the log that was open before a log switch is not counted
  begin
    EnsureHighLists;
    if fCountHigh then
    begin
      for i := 0 to fHighTgt.Count-1 do
        ClHighTargets.Add(fHighTgt[i]);
      for i := 0 to fHighOk.Count-1 do
      begin
        ClHighTargets.Add(fHighOk[i]);   //counted as a target too (a target from before a reset)
        ClHighOk.Add(fHighOk[i])
      end;
      for i := 0 to fHighIgn.Count-1 do
        if ClHighTargets.Find(fHighIgn[i],j) then
          ClHighTargets.Delete(j)
    end;
    if fHighFinal then
    begin
      ClHighLastFailed := fRunFailed;
      ClHighLastEnd    := Now;
      if fRunFailed then
        Inc(ClHighFails)
      else
        ClHighFails := 0;
      if fMarkFailed then
        Inc(ClHighMarkFails)
      else if not fRunFailed then
        ClHighMarkFails := 0
    end
  end;
  fHighTgt.Clear;
  fHighOk.Clear;
  fHighIgn.Clear;
  if frmNewQSO <> nil then
  begin
    if fHighFinal then
      frmNewQSO.ClHighUpdatePending;
    frmNewQSO.RefreshClubLogLiveMenu
  end
end;

function TUploadThread.GetLogName : String;
begin
  Result := '';
  case WhereToUpload of
    upHamQTH  : Result := C_HAMQTH;
    upClubLog : Result := C_CLUBLOG;
    upHrdlog  : Result := C_HRDLOG;
    upUDPLog  : Result := C_UDPLOG;
    upQrzLog  : Result := C_QRZLOG
  end //case
end;

procedure TUploadThread.ToMainThread(Message,Update : String);
begin
  Update:=StringReplace(Update,LineEnding,' ',[rfReplaceAll]);
  Message:=StringReplace(Message,LineEnding,' ',[rfReplaceAll]);
  frmLogUploadStatus.SyncUpdate := Update;
  frmLogUploadStatus.SyncMsg    := GetLogName + ': ' + Message;
  Synchronize(@frmLogUploadStatus.SyncUploadInformation);
  frmLogUploadStatus.SyncUpdate := '';
  frmLogUploadStatus.SyncMsg    := ''
end;

procedure TfrmLogUploadStatus.SyncUploadInformation;
var
  item : String;
  tmp  : LongInt;
  c    : TColor;
begin
  if debug then
   begin
        Writeln('SyncUpdate:',SyncUpdate);
        Writeln('SyncMsg   :',SyncMsg);
   end;

   //frmNewQSO.ReturnToNewQSO;  //keeps popping NewQSO to the Top with every msg line printed

   if ((SyncUpdate<>'') or (SyncMsg<>'')) then
      tmrClose.Enabled:=False;
   EnsureMemo;   //the window may be hidden (High-RealtimeUpload does not show it)

  if (SyncUpdate<>'') then
   begin
    //cti_vetu(var te:string;var bpi,bpo:Tcolor;var pom:longint;kam:longint):boolean;
    mStatus.ReadLine(item,c,c,tmp,mStatus.LastLineNumber);
    item := item + ' ... ' + SyncUpdate;
    if debug then
       Writeln('Item:',item);
    //prepis_vetu(te:string;bpi,bpo:Tcolor;pom:longint;kam:longint;msk:longint):boolean;
    mStatus.ReplaceLine(item,SyncColor,clWhite,0,mStatus.LastLineNumber,0)
   end
  else
   mStatus.AddLine(SyncMsg,SyncColor,clWhite,0);

  if (Pos('Done ...',SyncMsg)>0) or (Pos('All QSO already uploaded',SyncMsg)>0) then
    begin
     if Showing and cqrini.ReadBool('OnlineLog','CloseAfterUpload',False) then
       tmrClose.Enabled:=True; //tmr to prevent window close/open while several immediate uploads still running
    end

end;

procedure TfrmLogUploadStatus.acClearMessagesExecute(Sender: TObject);
begin
  mStatus.RemoveAllLines
end;

procedure TfrmLogUploadStatus.acFontSettingsExecute(Sender: TObject);
begin
  dlgFont.Font.Name := cqrini.ReadString('LogUploadStatus','FontName','Monospace');
  dlgFont.Font.Size := cqrini.ReadInteger('LogUploadStatus','FontSize',8);
  if dlgFont.Execute then
  begin
    cqrini.WriteString('LogUploadStatus','FontName',dlgFont.Font.Name);
    cqrini.WriteInteger('LogUploadStatus','FontSize',dlgFont.Font.Size);
    LoadFonts
  end
end;

procedure TfrmLogUploadStatus.FormClose(Sender: TObject;
  var CloseAction: TCloseAction);
begin
  //not while an upload thread works: it uses the same DB connection (LogUploadCon); cleaned the next time
  if cqrini.ReadBool('OnlineLog','AutoClean',False) and (not thRunning) then
                                                    DoAutoCleanup;
  dmUtils.SaveWindowPos(Self);
end;

procedure TfrmLogUploadStatus.FormCloseQuery(Sender: TObject;
  var CanClose: boolean);
begin
  FreeAndNil(mStatus);
  FreeAndNil(mFont)
end;

procedure TfrmLogUploadStatus.FormCreate(Sender: TObject);
begin
  if dmData.DebugLevel < 0 then
        debug := ((abs(dmData.DebugLevel) and 256) = 256 )
       else
        debug := dmData.DebugLevel >= 1 ;
  thRunning := False
end;

procedure TfrmLogUploadStatus.FormKeyUp(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  case key of
    VK_ESCAPE   :begin
                  frmNewQSO.ReturnToNewQSO;
                  key := 0;
                  Exit;
                 end;
    VK_DELETE,
    VK_BACK    :begin
                  acClearMessagesExecute(nil);
                  key := 0;
                  Exit;
                 end;
  end;
end;

procedure TfrmLogUploadStatus.EnsureMemo;
begin
  if mFont = nil then
    mFont := TFont.Create;
  if mStatus = nil then
  begin
    mStatus            := TColorMemo.Create(pnlLogStatus);
    mStatus.parent     := pnlLogStatus;
    mStatus.AutoScroll := True;
    mStatus.Align      := alClient;
    LoadFonts
  end
end;

procedure TfrmLogUploadStatus.FormShow(Sender: TObject);
begin
  EnsureMemo;   //kept when it was made while the window was hidden (messages of a High-RealtimeUpload run)
  dmUtils.LoadWindowPos(Self);
  LoadFonts;
  tmrClose.Enabled:=False;
end;

procedure TfrmLogUploadStatus.EnsureHighLists;
begin
  if ClHighTargets = nil then
  begin
    ClHighTargets := TStringList.Create;
    ClHighTargets.Sorted := True;
    ClHighTargets.Duplicates := dupIgnore
  end;
  if ClHighOk = nil then
  begin
    ClHighOk := TStringList.Create;
    ClHighOk.Sorted := True;
    ClHighOk.Duplicates := dupIgnore
  end
end;

procedure TfrmLogUploadStatus.ClHighReset;
begin
  EnsureHighLists;
  ClHighTargets.Clear;
  ClHighOk.Clear;
  ClHighLastFailed := False;
  ClHighLastEnd    := 0;
  ClHighFails      := 0;
  ClHighMarkFails  := 0
end;

procedure TfrmLogUploadStatus.ClHighLogSwitched;
begin
  Inc(ClHighLogGen);
  ClHighReset
end;

procedure TfrmLogUploadStatus.ClHighAddTargets(Ids : TStrings);
var
  i : Integer;
begin
  EnsureHighLists;
  for i := 0 to Ids.Count-1 do
    ClHighTargets.Add(Ids[i])
end;

function TfrmLogUploadStatus.ClHighOkCount : Integer;
begin
  EnsureHighLists;
  Result := ClHighOk.Count
end;

function TfrmLogUploadStatus.ClHighTargetCount : Integer;
begin
  EnsureHighLists;
  Result := ClHighTargets.Count
end;

function TfrmLogUploadStatus.ClRestWaitingUntil : TDateTime;
begin
  Result := GClRestWaitUntil
end;

function TfrmLogUploadStatus.ClRestTokenBlocked : Boolean;
begin
  Result := ClRestIsBlocked(ClRestBlockKey(cqrini.ReadString('OnlineLog','ClToken',''),
                                           cqrini.ReadString('OnlineLog','ClUserName',''),
                                           cqrini.ReadString('OnlineLog','ClRestUrl',C_CLREST_URL)))
end;

function TfrmLogUploadStatus.StartClubLogHigh : Boolean;
begin
  //High-RealtimeUpload: start a Club Log run without showing the status window and without the "still running" box
  Result := False;
  if thRunning then
    exit;
  UploadDataToOnlineLogs(upClubLog, False, True);
  Result := True
end;

procedure TfrmLogUploadStatus.tmrCloseTimer(Sender: TObject);
begin
  tmrClose.Enabled:=False;
  Self.Close;
end;

procedure TfrmLogUploadStatus.LoadFonts;
begin
  dmUtils.LoadFontSettings(self);
  mFont.Name := cqrini.ReadString('LogUploadStatus','FontName','Monospace');
  mFont.Size := cqrini.ReadInteger('LogUploadStatus','FontSize',8);
  mStatus.SetFont(mFont)
end;

procedure TfrmLogUploadStatus.UploadDataToOnlineLogs(where : TWhereToUpload; ToAll : Boolean = False; Quiet : Boolean = False);
var
  UploadThread : TUploadThread;
begin
  if thRunning then
  begin
    if not Quiet then
      Application.MessageBox('Previous job is sill running, please try again later.','Info ...',mb_OK+mb_IconInformation)
  end
  else begin
    if not Quiet then
    begin
      if not Showing then  //status window has to be visible when working
        Show;
      if cqrini.ReadBool('OnlineLog','KeepMin',False) then
                                                      Self.WindowState:=wsMinimized
    end;
    //no run is going on: a stop request left by a stop that timed out (log switch, Preferences) must not end
    //this and every later Club Log REST run at once
    ClRestAbort(False);
    thRunning := True;   //set here (main thread), not only in the thread: no second start in between
    UploadThread := TUploadThread.Create(True);
    UploadThread.WhereToUpload := where;
    UploadThread.ToAll         := ToAll;
    UploadThread.HighGen       := ClHighLogGen;
    UploadThread.Start
  end
end;

procedure TfrmLogUploadStatus.UploadDataToHamQTH(ToAll : Boolean = False);
begin
  UploadDataToOnlineLogs(upHamQTH, ToAll)
end;

procedure TfrmLogUploadStatus.UploadDataToClubLog(ToAll : Boolean = False);
begin
  UploadDataToOnlineLogs(upClubLog, ToAll)
end;

procedure TfrmLogUploadStatus.UploadDataToHrdLog(ToAll : Boolean = False);
begin
  UploadDataToOnlineLogs(upHrdLog, ToAll)
end;

procedure TfrmLogUploadStatus.UploadDataToUDPLog(ToAll : Boolean = False);
begin
  UploadDataToOnlineLogs(upUDPLog, ToAll)
end;

procedure TfrmLogUploadStatus.UploadDataToQrzLog(ToAll : Boolean = False);
begin
  UploadDataToOnlineLogs(upQrzLog, ToAll)
end;
Procedure TfrmLogUploadStatus.DoAutoCleanup;        //makes auto cleanup to table log_changes if all selected OnlineLogs are completed and user has selected autoclean
Var
  p       : integer;

function Pending(where : String):integer;
Begin
  Result:=0;
  dmLogUpload.Q2.Close;
  if dmLogUpload.trQ2.Active then dmLogUpload.trQ2.RollBack;
  dmLogUpload.trQ2.StartTransaction;
  dmLogUpload.Q2.SQL.Text :=  'select (select max(id) from log_changes)-(select id_log_changes  from upload_status where logname='+QuotedStr(where)+') as A';
  if debug then
       writeln(dmLogUpload.Q2.SQL.Text );
  dmLogUpload.Q2.Open;
  Result:=dmLogUpload.Q2.Fields[0].AsInteger;
  dmLogUpload.Q2.Close;
  dmLogUpload.trQ2.Rollback;
end;

Begin
     p:=0;
     if cqrini.ReadBool('OnlineLog','HaUP',False)  then
                                                   p:=p+Pending('HamQTH');
     if cqrini.ReadBool('OnlineLog','ClUP',False)  then
                                                   p:=p+Pending('ClubLog');
     if cqrini.ReadBool('OnlineLog','HrUP',False)  then
                                                   p:=p+Pending('HRDLog');
     if cqrini.ReadBool('OnlineLog','UdUP',False)  then
                                                   p:=p+Pending('UDPLog');
     if cqrini.ReadBool('OnlineLog','QrzUP',False) then
                                                   p:=p+Pending('QRZLog');

     if (p=0) then
              dmLogUpload.MarkAsUploadedToAllOnlineLogs;  //this cleans table log_changes but keeps it's last ID value.

end;



end.

