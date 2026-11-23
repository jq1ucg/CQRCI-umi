unit dLogUpload;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, sqldb, FileUtil, LResources,
  dynlibs, lcltype, ExtCtrls, sqlscript, process, mysql51dyn, ssl_openssl_lib,
  //mysql55dyn, mysql55conn, mysql51conn,
  db, httpsend, blcksock, synautil, Forms,
  Graphics,
  //mysql56conn, mysql56dyn, mysql57dyn, mysql57conn,  mysql80dyn, mysql80conn,
  lNet, lNetComponents, laz2_DOM, laz2_XMLWrite, md5, StrUtils, LazFileUtils, LazUTF8;

const
  C_HAMQTH       = 'HamQTH';
  C_CLUBLOG      = 'ClubLog';
  C_HRDLOG       = 'HRDLog';
  C_UDPLOG       = 'UDPLog';
  C_QRZLOG       = 'QRZLog';
  C_ALLDONE      = 'ALLDONE';
  C_CLUBLOG_API  = '21507885dece41ca049fec7fe02a813f2105aff2';

type
  TWhereToUpload = (upHamQTH, upClubLog, upHrdLog, upUDPLog, upQrzLog);
  { set by New QSO: stop a running upload (and hold new runs) / let uploads run again }
  TUploadStopHook   = function(TimeoutMs : Integer) : Boolean of object;
  TUploadResumeHook = procedure of object;

type

  { TdmLogUpload }

  TdmLogUpload = class(TDataModule)
    Q: TSQLQuery;
    Q1: TSQLQuery;
    Q2: TSQLQuery;
    trQ2: TSQLTransaction;
    trQ1: TSQLTransaction;
    trQ: TSQLTransaction;
    procedure DataModuleCreate(Sender: TObject);
    procedure DataModuleDestroy(Sender: TObject);
    procedure Q1BeforeOpen(DataSet: TDataSet);
    procedure Q2BeforeOpen(DataSet: TDataSet);
    procedure QBeforeOpen(DataSet: TDataSet);
  private
    debug : Boolean;
    function  GetAdifValue(Field,Value : String) : String;
    function  RemoveSpaces(s : String) : String;
    function  GetQSOInAdif(id_cqrlog_main : Integer) : String;
    function  QsoAdifTail(D : TDataSet) : String;
    function  AdifHeader(D : TDataSet; M : TDataSet = nil) : String;
    function  EncodeBandForClubLog(band : String) : String;
    function  EncodeBandForUDPLog(band : String) : String;
    function  ParseHrdLogOutput(Output : String; var Response : String) : Integer;
    procedure AddQSOKeyValue(id_cqrlog_main : Integer; data : TStringList);
  public
    csLogUpload  : TRTLCriticalSection;

    function  UploadLogData(where : TWhereToUpload; cmd: String; data : TStringList; var Response : String; var ResultCode : Integer) : Boolean;
    function  UploadLogDataHTTP(Url : String; data : TStringList; var Response : String; var ResultCode : Integer) : Boolean;
    function  UploadLogDataUDP(cmd : String; data : TStringList; var Response : String; var ResultCode : Integer) : Boolean;
    function  CheckUserUploadSettings(where : TWhereToUpload) : String;
    function  GetLogUploadColor(where : TWhereToUpload) : Integer;
    function  GetUploadUrl(where : TWhereToUpload; cmd : String) : String;
    function  GetResultMessage(where : TWhereToUpload; Response : String; ResultCode : Integer; var ErrorCode : Integer) : String;
    function  LogUploadEnabled : Boolean;

    procedure PrepareUserInfoHeader(where : TWhereToUpload; data : TStringList);
    procedure PrepareInsertHeader(where : TWhereToUpload; id_log_changes,id_cqrlog_main : Integer; data : TStringList;QRZIsReplace : Boolean=false);
    procedure PrepareDeleteHeader(where : TWhereToUpload; id_log_changes,id_cqrlog_main : Integer; data : TStringList);
    procedure MarkAsUploadedToAllOnlineLogs;
    function  MarkAsUploaded(LogName : String; UpToId : Integer = -1) : Boolean;
    function  MarkOneAsUploaded(LogName : String; id_log_changes : Integer) : Boolean;
    { Club Log REST: qsoid of an uploaded QSO (table clublog_qsoid of the log, made when missing) }
    function  ClQsoIdPrepare : Boolean;
    procedure ClQsoIdSave(id_cqrlog_main : Integer; const QsoId : String);
    procedure ClubLogAdifBatch(const LogIds, CqrIds : array of Integer; Adifs : TStrings);
    function  ClBatchMark(const LogName : String; LastLogId : Integer; CqrIds : array of Integer; QsoIds : TStrings; HaveTable : Boolean) : Boolean;
    function  ClQsoIdGet(id_cqrlog_main : Integer) : String;
    procedure ClQsoIdForget(id_cqrlog_main : Integer);
    procedure ClOldKeyDeletedSave(id_log_changes : Integer);
    function  ClOldKeyDeleted(id_log_changes : Integer) : Boolean;
    procedure ClOldKeyDeletedCleanup(UploadedUpTo : Integer);
    { old upload path (HamQTH, HRDLog, old Club Log): "the old QSO of this key change is already deleted at
      <LogName>" per online log (table upload_olddel of the log, made when missing) }
    function  OldKeyDelPrepare : Boolean;
    function  OldKeyDeleted(const LogName : String; id_log_changes : Integer) : Boolean;
    procedure OldKeyDeletedSave(const LogName : String; id_log_changes : Integer);
    procedure OldKeyDeletedCleanup(const LogName : String; UploadedUpTo : Integer);
    procedure MarkAsUpDeleted(id_log_upload : Integer);
    procedure DisableOnlineLogSupport;
    procedure EnableOnlineLogSupport(RemoveOldChanges : Boolean = True;ForceRecreateTrigs : Boolean = False);
    procedure DoUploadIgnore(act:integer);
  end;

var
  dmLogUpload: TdmLogUpload;
  UploadStopHook   : TUploadStopHook   = nil;
  UploadResumeHook : TUploadResumeHook = nil;

implementation
  {$R *.lfm}

uses dData, dDXCluster, uMyIni, dSatellite, uVersion, uClubLogRest;

{ upload_status needs one row per online log. The mark below is an UPDATE: without a row that matches the name exactly
  (row missing, or written as e.g. "Clublog" by an old version - the log tables are case sensitive since utf8mb4_bin)
  it changed nothing, every run sent all changes again and the "not yet uploaded" count never went down.
  Adds the row (id_log_changes NULL = nothing marked yet) when it is missing; runs inside the caller's transaction. }
procedure EnsureUploadStatusRow(AQ : TSQLQuery; const LogName : String; Debug : Boolean);
begin
  AQ.SQL.Text := Format('insert into upload_status (logname,id_log_changes) select %s,NULL from dual '+
                        'where not exists (select 1 from upload_status where logname=%s)',
                        [QuotedStr(LogName),QuotedStr(LogName)]);
  if Debug then
    Writeln(AQ.SQL.Text);
  AQ.ExecSQL
end;

procedure TdmLogUpload.DataModuleCreate(Sender: TObject);
var
  i : Integer;
begin
   //set debug rules for this form
  if dmData.DebugLevel < 0 then
        debug := ((abs(dmData.DebugLevel) and 256) = 256 )
       else
        debug := dmData.DebugLevel >= 1 ;

  InitCriticalSection(csLogUpload);

  dmData.LogUploadCon.KeepConnection := True;  //OH1KH 2025-01 that is set at connection creation already -> TdmData.getNewMySQLConnectionObject!!
  //transactions first, queries second (see TdmData.DataModuleCreate); Q2 used to end up on the connection default
  for i:=0 to ComponentCount-1 do
    if Components[i] is TSQLTransaction then
      (Components[i] as TSQLTransaction).DataBase := dmData.LogUploadCon;
  for i:=0 to ComponentCount-1 do
    if Components[i] is TSQLQuery then
      (Components[i] as TSQLQuery).DataBase := dmData.LogUploadCon
end;

procedure TdmLogUpload.DataModuleDestroy(Sender: TObject);
begin
  DoneCriticalSection(csLogUpload);
end;

procedure TdmLogUpload.Q1BeforeOpen(DataSet: TDataSet);
begin
  if debug then
   Writeln(Q1.SQL.Text)
end;

procedure TdmLogUpload.Q2BeforeOpen(DataSet: TDataSet);
begin
  if debug then
   Writeln(Q2.SQL.Text)
end;

procedure TdmLogUpload.QBeforeOpen(DataSet: TDataSet);
begin
  if debug then
   Writeln(Q.SQL.Text)
end;

function TdmLogUpload.UploadLogData(where : TWhereToUpload; cmd: String; data : TStringList; var Response : String; var ResultCode : Integer) : Boolean;
begin
  case where of
       upUDPLog  : Result := UploadLogDataUDP(cmd,data,Response,ResultCode);
    else
       Result := UploadLogDataHTTP(dmLogUpload.GetUploadUrl(where,cmd), data, Response, ResultCode);
  end; // case
end;

function TdmLogUpload.UploadLogDataHTTP(Url : String; data : TStringList; var Response : String; var ResultCode : Integer) : Boolean;
var
  HTTP  : THTTPSend;
  Bound : string;
  i     : Integer;
  Key   : String;
  Value : String;
  l,
  Dummy : TStringList;
  F     : TMemoryStream;
  s     : String;
begin

  Bound := IntToHex(Random(MaxInt), 8) + '_Synapse_boundary';
  HTTP  := THTTPSend.Create;
  l     := TStringList.Create;
  try
    HTTP.Clear;
    HTTP.ProxyHost := cqrini.ReadString('Program','Proxy','');
    HTTP.ProxyPort := cqrini.ReadString('Program','Port','');
    HTTP.UserName  := cqrini.ReadString('Program','User','');
    HTTP.Password  := cqrini.ReadString('Program','Passwd','');
    if pos('QRZ.COM',UpCase(Url))>0 then  //QRZlog wants program name/version as UserAgent
                     HTTP.UserAgent := 'Cqrlog_Improved/'+cVersion;


    for i:=0 to data.Count-1 do
    begin
      Key   := copy(data.Strings[i],1,Pos('=',data.Strings[i])-1);
      Value := copy(data.Strings[i],Pos('=',data.Strings[i])+1,MaxInt);

      if Key='file' then
        begin
          WriteStrToStream(HTTP.Document,
            '--' + Bound + CRLF +
            'Content-Disposition: form-data; name=' + AnsiQuotedStr(Key, '"') + '; ' +
            ' filename=' + AnsiQuotedStr(Value, '"')  + CRLF+
            'Content-Type: application/octet-string' + CRLF +
            CRLF);
          F:=TMemoryStream.Create;
          F.LoadFromFile(Value);
          HTTP.Document.CopyFrom(F, 0);
          F.Destroy;
          WriteStrToStream(HTTP.Document,CRLF);
        end
        else
         begin
          WriteStrToStream(HTTP.Document,
            '--' + Bound + CRLF +
            'Content-Disposition: form-data; name=' + AnsiQuotedStr(Key, '"') + CRLF +
            'Content-Type: text/plain' + CRLF +
            CRLF);
          WriteStrToStream(HTTP.Document, Value);
          WriteStrToStream(HTTP.Document,CRLF);
         end;

    end;
    WriteStrToStream(HTTP.Document,'--' + Bound + '--' + CRLF);

    if debug then
      begin
        writeln('**HTTP.Document contents:');
        Dummy := TStringList.Create;
        try
          HTTP.Document.Position := 0;
          Dummy.LoadFromStream(HTTP.Document);
          Writeln(Dummy.Text);
        finally
          Dummy.Free;
        end;
      end;

    HTTP.MimeType := 'multipart/form-data; boundary=' + Bound;
    if HTTP.HTTPMethod('POST',Url) then
    begin
      l.LoadFromStream(HTTP.Document);
      ResultCode := http.ResultCode;
      Response   := l.Text;
      Result     := True
    end
    else begin
      ResultCode := http.ResultCode;
      Response   := '';
      Result     := False
    end;
  if debug then
      begin
        writeln('**HTTP.Document response:');
        writeln('ResultCode:', ResultCode);
        writeln('Response:' , Response);
        Writeln('Result:', Result);
      end;
  finally
    FreeAndNil(HTTP);
    FreeAndNil(l)
  end
end;

function TdmLogUpload.UploadLogDataUDP(cmd : String; data : TStringList; var Response : String; var ResultCode : Integer) : Boolean;
var
  i       : Integer;
  Key     : String;
  Value   : String;
  Address,
  Add     : String;
  Port    : String;
  Tries   : integer;
  SynUDP  : TUDPBlockSocket;
  Doc     : TXMLDocument;
  RootNode,
  ItemNode,
  TextNode: TDOMNode;
  msg     : TStringStream;
  msg_len : Integer;
  sent    : Integer;
  LastErr : integer;
  Cut     : Boolean;
begin
  Result  := False;
  sent    := 0;
  Address := '';
  Add     :='';
  Port    :='';
  Tries   := 20;
  Cut     := False;

  try
    Doc := TXMLDocument.Create;
    case cmd of
         'DELETE'      : RootNode := Doc.CreateElement('contactdelete');
         'UPDATE'      : RootNode := Doc.CreateElement('contactreplace');
         else
                         RootNode := Doc.CreateElement('contactinfo');
    end;

    Doc.Appendchild(RootNode);
    RootNode := Doc.DocumentElement;

    try
    for i:=0 to data.Count-1 do
    begin
      Key   := copy(data.Strings[i],1,Pos('=',data.Strings[i])-1);
      Value := copy(data.Strings[i],Pos('=',data.Strings[i])+1,Length(data.Strings[i])-Pos('=',data.Strings[i])+1);
      case Key of
        'Address' : Address := Value;
      else
        ItemNode := Doc.CreateElement(Key);
        TextNode := Doc.CreateTextNode(Value);
        ItemNode.AppendChild(TextNode);
        RootNode.AppendChild(ItemNode)
      end; // case
    end;
    finally
    end;

    if (Address='') then
    begin
      ResultCode := 500;
      Response   := 'Address not set; check config';
      Result := False;
      exit
    end;

    try
      msg := TStringStream.Create('', TEncoding.UTF8);
      WriteXMLFile(Doc, msg);
    except
      FreeAndNil(msg);
      raise;
    end;
  finally
    FreeAndNil(Doc);
  end;
  msg_len := msg.Size;

  try
    //udp := TLUDPComponent.Create(nil);  OH1KH Replaced with Synaptic because that does not cause errors with GTK2 (QT5,6 were working ok)
    SynUDP := TUDPBlockSocket.Create;
    SynUDP.CreateSocket;
    SynUDP.EnableReuse(True);
    Assert(SynUDP.LastError = 0);

    //--------------------- this should handle also IPv6 address with ":port" and check port range.
    for i:=length(Address) downto 1 do
     Begin
      if (Address[i]=':') and (not Cut)  then
        Begin
          Cut := true;
        end
       else
        begin
          if not cut then
                      Port := Address[i]+Port
                      else
                      Add:= Address[i]+Add;
        end;
      end;
     Address := Add;
     if (not Cut) then
                      Port := '5444'; //defaults when no ":" found. Assume only address given.

    i:= StrToInt(Port);
    if ((i<1024) or (i>65535)) then
     begin
      ResultCode := 500;
      Response   := 'Port value should be between 1024-65535!';
      Result := False;
      exit
     end;
    //--------------------- this should handle also IPv6 address with ":port" and check port range.


    SynUDP.Bind(Address,Port);
    while ((SynUDP.LastError <> 0) and (tries > 0 )) do
       begin
         LastErr:= SynUDP.LastError;
         dec(tries);
         sleep(10);
         SynUDP.bind(Address,Port);
       end;
    if (Tries=0) then
                 Begin
                   ResultCode := 403;
                   Response := 'Fail: Could not bind address:port';
                   Result := False
                 end;

    SynUDP.Connect(Address,Port);
    SynUDP.SendString(msg.DataString);
    sent:=SynUDP.SendCounter;
    LastErr:= SynUDP.LastError;
  finally
    SynUDP.CloseSocket;
    FreeAndNil(SynUDP);
    FreeAndNil(msg);
  end;

  if (sent = msg_len) and (LastErr=0) then
  begin
    ResultCode := 200;
    Response := 'Success';
    Result := True;
  end
  else
  begin
    ResultCode := 400;
    Response := 'Failed. Only sent ' + IntToStr(sent) + ' of ' + IntToStr(msg_len) + ' bytes to ' + Address +':'+Port+' with LatError:'+IntToStr(LastErr);
    Result := False;
  end;

end;


procedure TdmLogUpload.MarkAsUploadedToAllOnlineLogs;
var
  err : Boolean = False;
  max : Integer;
begin
  EnterCriticalsection(csLogUpload);
  try try
    Q.Close;
    if trQ.Active then trQ.RollBack;
    trQ.StartTransaction;
    Q.SQL.Text := 'insert into log_changes (cmd) values('+QuotedStr(C_ALLDONE)+')';
    if debug then
     Writeln(Q.SQL.Text);
    Q.ExecSQL;

    Q.SQL.Text := 'select max(id) from log_changes';
    Q.Open;
    max := Q.Fields[0].AsInteger;
    Q.Close;

    EnsureUploadStatusRow(Q,C_HAMQTH,debug);
    EnsureUploadStatusRow(Q,C_CLUBLOG,debug);
    EnsureUploadStatusRow(Q,C_HRDLOG,debug);
    EnsureUploadStatusRow(Q,C_UDPLOG,debug);
    EnsureUploadStatusRow(Q,C_QRZLOG,debug);
    Q.SQL.Text := 'update upload_status set id_log_changes='+IntToStr(max);
    if debug then
     Writeln(Q.SQL.Text);
    Q.ExecSQL;

    Q.SQL.Text := 'delete from log_changes where id<'+IntToStr(max);
    if debug then
     Writeln(Q.SQL.Text);
    Q.ExecSQL;

    Q.SQL.Text := 'delete from  id_store where not exists(select null from cqrlog_main where id_store.id_cqrlog_main=cqrlog_main.id_cqrlog_main)';
    if debug then
             Writeln(Q.SQL.Text);
    Q.ExecSQL;

  except
    on E : Exception do
    begin
      Application.MessageBox(PChar('Could not mark all QSO as uploaded:'+E.Message),'Error ...',mb_ok+mb_IconError);
      err := True
    end
  end
  finally
    if err then
      trQ.RollBack
    else
      trQ.Commit;
    Q.Close;
    LeaveCriticalsection(csLogUpload)
  end
end;


{ UpToId < 0: everything in log_changes now (menus "Mark all as uploaded").
  An upload run passes the last id it has handled itself: changes saved while it was running stay waiting
  (with max(id) they were marked without ever being sent). False on a DB error; the message box is shown only
  on the main thread (the upload thread reports through its status window). }
function TdmLogUpload.MarkAsUploaded(LogName : String; UpToId : Integer = -1) : Boolean;
var
  err : Boolean = False;
  max : Integer;
begin
  EnterCriticalsection(csLogUpload);
  try try
    Q.Close;
    if trQ.Active then trQ.RollBack;
    trQ.StartTransaction;
    { OH1KH: what is this needed for? Debug?
    Q.SQL.Text := 'insert into log_changes (cmd) values('+QuotedStr(LogName+'DONE')+')';
    if debug then
     Writeln(Q.SQL.Text);
    Q.ExecSQL;
    }
    if UpToId >= 0 then
      max := UpToId
    else begin
      Q.SQL.Text := 'select max(id) from log_changes';
      Q.Open;
      max := Q.Fields[0].AsInteger;
      Q.Close
    end;
    EnsureUploadStatusRow(Q,LogName,debug);
    Q.SQL.Text := 'update upload_status set id_log_changes='+IntToStr(max)+' where logname='+QuotedStr(LogName);
    if debug then
     Writeln(Q.SQL.Text);
    Q.ExecSQL;

  except
    on E : Exception do
    begin
      err := True;
      Writeln('MarkAsUploaded(',LogName,'): ',E.Message);
      if GetCurrentThreadId = MainThreadID then
        Application.MessageBox(PChar('Could not mark QSO as uploaded:'+E.Message),'Error ...',mb_ok+mb_IconError)
    end
  end
  finally
    if err then
    begin
      if trQ.Active then trQ.RollBack
    end
    else
      try
        trQ.Commit
      except
        on E : Exception do
        begin
          err := True;
          Writeln('MarkAsUploaded commit(',LogName,'): ',E.Message);
          if trQ.Active then trQ.RollBack
        end
      end;
    Q.Close;
    LeaveCriticalsection(csLogUpload)
  end;
  Result := not err
end;

{ False when the mark could not be written (the change is sent again by the next run); the caller reports it }
function TdmLogUpload.MarkOneAsUploaded(LogName : String; id_log_changes : Integer) : Boolean;
const
  C_UPD = 'update upload_status set id_log_changes=%d where logname=%s';
var
  err : Boolean = False;
begin
  Q2.Close;
  if trQ2.Active then trQ2.RollBack;
  try try
    trQ2.StartTransaction;
    EnsureUploadStatusRow(Q2,LogName,debug);
    Q2.SQL.Text := Format(C_UPD,[id_log_changes,QuotedStr(LogName)]);
    if debug then
        Writeln(Q2.SQL.Text);
    Q2.ExecSQL
  except
    on E : Exception do
    begin
      err := True;
      Writeln('MarkOneAsUploaded(',LogName,',',id_log_changes,'): ',E.Message)
    end
  end
  finally
    Q2.Close;
    if err then
    begin
      if trQ2.Active then trQ2.Rollback
    end
    else
      try
        trQ2.Commit
      except
        on E : Exception do
        begin
          err := True;
          Writeln('MarkOneAsUploaded commit(',LogName,'): ',E.Message);
          if trQ2.Active then trQ2.Rollback
        end
      end
  end;
  Result := not err
end;

{ Runs one statement on Q2 in its own transaction; False (and a console line) when it failed }
function ClQsoIdExec(const Sql : String) : Boolean;
begin
  Result := True;
  with dmLogUpload do
  begin
    Q2.Close;
    if trQ2.Active then trQ2.RollBack;
    try
      trQ2.StartTransaction;
      Q2.SQL.Text := Sql;
      if debug then
        Writeln(Q2.SQL.Text);
      Q2.ExecSQL;
      trQ2.Commit
    except
      on E : Exception do
      begin
        Result := False;
        Writeln('clublog_qsoid: ',E.Message);
        if trQ2.Active then trQ2.Rollback
      end
    end;
    Q2.Close
  end
end;

// Club Log gives every uploaded QSO a qsoid (201 reply); it is the only way to delete that QSO later.
// One row per cqrlog_main.id; the row outlives a deleted QSO until its DELETE has been sent.
// A table of its own (no db_version step and no change to cqrlog_main, its triggers or views).
function TdmLogUpload.ClQsoIdPrepare : Boolean;
begin
  Result := ClQsoIdExec('create table if not exists clublog_qsoid ('+
                        'id_cqrlog_main int(11) not null primary key, '+
                        'qsoid varchar(32) not null, '+
                        'saved timestamp not null default current_timestamp)')
end;

procedure TdmLogUpload.ClQsoIdSave(id_cqrlog_main : Integer; const QsoId : String);
begin
  if (id_cqrlog_main <= 0) or (not ClRestValidQsoId(QsoId)) then
    exit;   //only digits: the qsoid is used in a URL path later
  ClQsoIdExec(Format('replace into clublog_qsoid (id_cqrlog_main,qsoid) values (%d,%s)',
                     [id_cqrlog_main,QuotedStr(Copy(QsoId,1,32))]))
end;

function TdmLogUpload.ClQsoIdGet(id_cqrlog_main : Integer) : String;
begin
  Result := '';
  Q2.Close;
  if trQ2.Active then trQ2.RollBack;
  try
    trQ2.StartTransaction;
    try
      Q2.SQL.Text := Format('select qsoid from clublog_qsoid where id_cqrlog_main=%d',[id_cqrlog_main]);
      Q2.Open;
      if not Q2.EOF then
        Result := Q2.Fields[0].AsString;
      if not ClRestValidQsoId(Result) then
        Result := ''
    finally
      Q2.Close;
      trQ2.Rollback
    end
  except
    on E : Exception do
      Writeln('clublog_qsoid: ',E.Message)
  end
end;

procedure TdmLogUpload.ClQsoIdForget(id_cqrlog_main : Integer);
begin
  ClQsoIdExec(Format('delete from clublog_qsoid where id_cqrlog_main=%d',[id_cqrlog_main]))
end;

function TdmLogUpload.GetAdifValue(Field,Value : String) : String;
begin
  if (Length(Value)=0) then
    Result := ''
  else
    Result := '<'+UpperCase(Field)+':'+ IntToStr(Length(Value)) + '>'+ Value
end;

function TdmLogUpload.RemoveSpaces(s : String) : String;
var
  i : Integer;
begin
  Result := '';
  for i := 1 to Length(s) do
  begin
    if s[i] <> #10 then
      Result := Result + s[i]
  end
end;


function TdmLogUpload.QsoAdifTail(D : TDataSet) : String;
//ADIF of one cqrlog_main row (D = select * from cqrlog_main), after the header from log_changes, with <EOR>
var
  data : String;
  Rf,Tf: String;
begin
  Result := '';
    {
    data   := DateToStr(D.Fields[1].AsDateTime);
    data   := copy(data,1,4) + copy(data,6,2) + copy(data,9,2);
    data   := GetAdifValue('QSO_DATE',data);
    Result := data;

    data   := D.Fields[2].AsString;
    data   := copy(data,1,2) + copy(data,4,2);
    data   := GetAdifValue('TIME_ON',data);
    Result := Result + data;
    }

    data   := D.Fields[3].AsString;
    data   := copy(data,1,2) + copy(data,4,2);
    data   := GetAdifValue('TIME_OFF',data);
    Result := Result + data;

    {
    data   := RemoveSpaces(D.Fields[4].AsString);
    data   := GetAdifValue('CALL',data);
    Result := Result + data;

    Result := Result + GetAdifValue('FREQ',CurrToStr(D.Fields[5].AsCurrency));
    Result := Result + GetAdifValue('BAND',D.FieldByName('band').AsString);
    Result := Result + GetAdifValue('MODE',D.Fields[6].AsString);
    }

    Result := Result + GetAdifValue('RST_SENT',D.FieldByName('rst_s').AsString);
    Result := Result + GetAdifValue('RST_RCVD',D.FieldByName('rst_r').AsString);
    Result := Result + GetAdifValue('NAME',D.FieldByName('name').AsString);
    Result := Result + GetAdifValue('QTH',D.FieldByName('qth').AsString);

    if D.FieldByName('qsl_s').AsString <> '' then
      data := GetAdifValue('QSL_SENT','Y')
    else
      data := GetAdifValue('QSL_SENT','N');
    Result := Result + data;

    if D.FieldByName('qsl_r').AsString <> '' then
      data := GetAdifValue('QSL_RCVD','Y')
    else
      data := GetAdifValue('QSL_RCVD','N');
    Result := Result + data;

    Result := Result + GetAdifValue('QSL_VIA',D.FieldByName('qsl_via').AsString);
    Result := Result + GetAdifValue('IOTA',D.FieldByName('iota').AsString);
    Result := Result + GetAdifValue('GRIDSQUARE',D.FieldByName('loc').AsString);
    Result := Result + GetAdifValue('MY_GRIDSQUARE',D.FieldByName('my_loc').AsString);
    Result := Result + GetAdifValue('AWARD',D.FieldByName('award').AsString);
    Result := Result + GetAdifValue('TX_PWR',D.FieldByName('pwr').AsString);
    Result := Result + GetAdifValue('COMMENT',D.FieldByName('remarks').AsString);
    Result := Result + GetAdifValue('ITUZ',D.FieldByName('itu').AsString);
    Result := Result + GetAdifValue('CQZ',D.FieldByName('waz').AsString);
    Result := Result + GetAdifValue('STATE',D.FieldByName('state').AsString);
    Result := Result + GetAdifValue('CNTY',D.FieldByName('county').AsString);

    if D.FieldByName('lotw_qsls').AsString<>'' then
    begin
      data   := D.FieldByName('lotw_qslsdate').AsString;
      data   := copy(data,1,4) + copy(data,6,2) + copy(data,9,2);
      Result := Result + GetAdifValue('LOTW_QSL_SENT','Y');
      Result := Result + GetAdifValue('LOTW_QSLSDATE',data)
    end
    else
      Result := Result + GetAdifValue('LOTW_QSL_SENT','N');

    if D.FieldByName('lotw_qslr').AsString<>'' then
    begin
      data   := D.FieldByName('lotw_qslrdate').AsString;
      data   := copy(data,1,4) + copy(data,6,2) + copy(data,9,2);
      Result := Result + GetAdifValue('LOTW_QSL_RCVD','Y');
      Result := Result + GetAdifValue('LOTW_QSLRDATE',data)
    end
    else
      Result := Result + GetAdifValue('LOTW_QSL_RCVD','N');

    Result := Result + GetAdifValue('CONT',D.FieldByName('cont').AsString);

    if (D.FieldByName('qsls_date').AsString<>'') then
    begin
      data   := D.FieldByName('qsls_date').AsString;
      data   := copy(data,1,4) + copy(data,6,2) + copy(data,9,2);
      Result := Result + GetAdifValue('QSLSDATE',data)
    end;

    if (D.FieldByName('qslr_date').AsString<>'') then
    begin
      data   := D.FieldByName('qslr_date').AsString;
      data   := copy(data,1,4) + copy(data,6,2) + copy(data,9,2);
      Result := Result + GetAdifValue('QSLRDATE',data)
    end;

    if (D.FieldByName('eqsl_qsl_sent').AsString='Y') then
    begin
      data   := D.FieldByName('eqsl_qslsdate').AsString;
      data   := copy(data,1,4) + copy(data,6,2) + copy(data,9,2);

      Result := Result + GetAdifValue('EQSL_QSL_SENT','Y');
      Result := Result + GetAdifValue('EQSL_QSLSDATE',data)
    end;

    if (D.FieldByName('eqsl_qsl_rcvd').AsString='E') then
    begin
      data   := D.FieldByName('eqsl_qslrdate').AsString;
      data   := copy(data,1,4) + copy(data,6,2) + copy(data,9,2);

      Result := Result + GetAdifValue('EQSL_QSL_RCVD','Y');
      Result := Result + GetAdifValue('EQSL_QSLRDATE',data)
    end;

    if (D.FieldByName('satellite').AsString<>'')
     and (D.FieldByName('prop_mode').AsString='SAT') then
    begin
      data   := D.FieldByName('satellite').AsString;
      Result := Result + GetAdifValue('SAT_NAME',data);
      Rf     := D.FieldByName('rxfreq').AsString;
      Tf     := D.FieldByName('freq').AsString;
      data   := dmSatellite.GetSatMode(Tf, Rf);
      Result := Result + GetAdifValue('SAT_MODE',data);
    end;

    if (Result <> '') then
      Result := Result + '<EOR>'
end;

function TdmLogUpload.GetQSOInAdif(id_cqrlog_main : Integer) : String;
begin
  Result := '';
  Q1.Close;
  if trQ1.Active then trQ1.Rollback;

  trQ1.StartTransaction;
  try
    Q1.SQL.Text := 'select * from cqrlog_main where id_cqrlog_main='+IntToStr(id_cqrlog_main);
    Q1.Open;

    if Q1.Fields[0].IsNull then
    begin  //this shouldn't happen
      if debug then
       Writeln('GetQSOInAdif: QSO not found in the log. ID:', id_cqrlog_main);
      Result := '<EOR>';
      exit
    end;
    Result := QsoAdifTail(Q1)
  finally
    Q1.Close;
    trQ1.Rollback
  end
end;

function TdmLogUpload.EncodeBandForClubLog(band : String) : String;
var
  i : Integer;
begin
  Result := '';
  for i := 1 to Length(band) do
  begin
    if (band[i] in ['0'..'9']) then
      Result := Result + band[i]
  end
end;

function TdmLogUpload.EncodeBandForUDPLog(band : String) : String;
var
  i : Integer;
begin
  case band of
    '160M'   : Result := '1.8';
    '80M'    : Result := '3.5';
    '60M'    : Result := '5';
    '40M'    : Result := '7';
    '30M'    : Result := '10';
    '20M'    : Result := '14';
    '17M'    : Result := '18';
    '15M'    : Result := '21';
    '12M'    : Result := '24';
    '10M'    : Result := '28';
    '6M'     : Result := '50';
    '4M'     : Result := '70';
    '2M'     : Result := '144';
    '1.25M'  : Result := '222';
    '70CM'   : Result := '420';
    '33CM'   : Result := '902';
    '23CM'   : Result := '1240';
    '13CM'   : Result := '2300';
    '9CM'    : Result := '3300';
    '6CM'    : Result := '5650';
    '3CM'    : Result := '10000';
    '1.25CM' : Result := '24000';
    '6MM'    : Result := '47000';
    '4MM'    : Result := '76000';
    '2MM'    : Result := '142000';
    '1MM'    : Result := '241000';
  else
    Result := '';
  end;
end;

function TdmLogUpload.ParseHrdLogOutput(Output : String; var Response : String) : Integer;
var
  ErrPos : Integer;
begin
  Result := 200;
  // 200 OK, 500 Internal error, 400 QSO rejected, 403 Forbidden, 404 QSO not found
  ErrPos := Pos('<error>',Output);
  if ( ErrPos > 0) then
  begin
    Response := copy(Output,ErrPos+7,Pos('</error>',Output)-ErrPos-7);

    if (LowerCase(Response)='unknown user') then
      Result := 403
     else if (LowerCase(Response)='unable to find qso') then
       Result := 404
      else
        Result := 500
  end
end;

procedure TdmLogUpload.AddQSOKeyValue(id_cqrlog_main : Integer; data : TStringList);
begin
  Q1.Close;
  if trQ1.Active then trQ1.Rollback;

  trQ1.StartTransaction;
  try
    Q1.SQL.Text := 'select * from cqrlog_main where id_cqrlog_main='+IntToStr(id_cqrlog_main);
    Q1.Open;

    if Q1.Fields[0].IsNull then
    begin  //this should not happen
      if debug then
       Writeln('AddQsoKeyValue: QSO not found in the log. ID:', id_cqrlog_main);
      exit
    end;

    data.Add('snt='+Q1.FieldByName('rst_s').AsString);
    data.Add('rcv='+Q1.FieldByName('rst_r').AsString);
    data.Add('name='+Q1.FieldByName('name').AsString);
    data.Add('qth='+Q1.FieldByName('qth').AsString);
    data.Add('gridsquare='+Q1.FieldByName('loc').AsString);
    data.Add('continent='+Q1.FieldByName('cont').AsString);
    data.Add('zone='+Q1.FieldByName('waz').AsString);
    {
      data.Add('zone='+Q1.FieldByName('itu').AsString);
    }
    data.Add('power='+Q1.FieldByName('pwr').AsString);
    data.Add('contestname='+Q1.FieldByName('contestname').AsString);
    data.Add('operator='+Q1.FieldByName('operator').AsString);
    if cqrini.ReadBool('OnlineLog','UdIncExch',True) then
    begin
      data.Add('sntnr='+Q1.FieldByName('stx').AsString);
      data.Add('rcvnr='+Q1.FieldByName('srx').AsString);
      data.Add('exchange1='+Q1.FieldByName('stx_string').AsString+' '+Q1.FieldByName('srx_string').AsString)
    end
    else
    begin
      data.Add('sntnr=');
      data.Add('rcvnr=');
      data.Add('exchange1=');
    end;

  finally
    Q1.Close;
    trQ1.Rollback
  end
end;

function TdmLogUpload.CheckUserUploadSettings(where : TWhereToUpload) : String;
const
  C_IS_NOT_SET   = '%s is not set! Go to Preferences and change settings.';
begin
  Result := '';
  case where of
    upHamQTH  : begin
                  if debug then
                      writeln('Uploading to: '+C_HAMQTH );
                  if (cqrini.ReadString('OnlineLog','HaUrl','')='') then
                    Result := C_HAMQTH + ' ' + Format(C_IS_NOT_SET,['Url'])
                  else if (cqrini.ReadString('OnlineLog','HaUserName','')='') then
                    Result := C_HAMQTH + ' ' + Format(C_IS_NOT_SET,['User name'])
                  else if (cqrini.ReadString('OnlineLog','HaPasswd','')='') then
                    Result := C_HAMQTH + ' ' + Format(C_IS_NOT_SET,['Password'])
                end;
    upClubLog : begin
                  if debug then
                      writeln('Uploading to: '+C_CLUBLOG );
                  if cqrini.ReadBool('OnlineLog','ClRest',False) then
                  begin  //Club Log REST API: callsign + API token only
                    if (cqrini.ReadString('OnlineLog','ClUserName','')='') then
                      Result := C_CLUBLOG + ' ' + Format(C_IS_NOT_SET,['Callsign'])
                    else if (cqrini.ReadString('OnlineLog','ClToken','')='') then
                      Result := C_CLUBLOG + ' ' + Format(C_IS_NOT_SET,['API token'])
                  end
                  else if (cqrini.ReadString('OnlineLog','ClUrl','')='') then
                    Result := C_CLUBLOG + ' ' + Format(C_IS_NOT_SET,['Url'])
                  else if (cqrini.ReadString('OnlineLog','ClUrlDel','')='') then
                    Result := C_CLUBLOG + ' ' + Format(C_IS_NOT_SET,['Url delete'])
                  else if (cqrini.ReadString('OnlineLog','ClUrlBulk','')='') then
                    Result := C_CLUBLOG + ' ' + Format(C_IS_NOT_SET,['Url bulk'])
                  else if (cqrini.ReadString('OnlineLog','ClUserName','')='') then
                    Result := C_CLUBLOG + ' ' + Format(C_IS_NOT_SET,['Callsign'])
                  else if (cqrini.ReadString('OnlineLog','ClPasswd','')='') then
                    Result := C_CLUBLOG + ' ' + Format(C_IS_NOT_SET,['Password'])
                  else if (cqrini.ReadString('OnlineLog','ClEmail','')='') then
                    Result := C_CLUBLOG + ' ' + Format(C_IS_NOT_SET,['Email'])
                end;
    upHrdLog :  begin
                  if debug then
                      writeln('Uploading to: '+C_HRDLOG );
                  if (cqrini.ReadString('OnlineLog','HrUrl','')='') then
                    Result := C_HRDLOG + ' ' + Format(C_IS_NOT_SET,['Url'])
                  else if (cqrini.ReadString('OnlineLog','HrUserName','')='') then
                    Result := C_HRDLOG + ' ' + Format(C_IS_NOT_SET,['Callsign'])
                  else if (cqrini.ReadString('OnlineLog','HrCode','')='') then
                    Result := C_HRDLOG + ' ' + Format(C_IS_NOT_SET,['Code'])
                end;
    upUDPLog :  begin
                  if debug then
                      writeln('Uploading to: '+C_UDPLOG );
                  if (cqrini.ReadString('OnlineLog','UdAddress','')='') then
                    Result := C_UDPLOG + ' ' + Format(C_IS_NOT_SET,['Address'])
                end;
    upQrzLog :  begin
                  if debug then
                      writeln('Uploading to: '+C_QRZLOG );
                  if (cqrini.ReadString('OnlineLog','QrzUrl','')='') then
                    Result := C_QRZLOG + ' ' + Format(C_IS_NOT_SET,['Url'])
                  else if (cqrini.ReadString('OnlineLog','QrzApiKey','')='') then
                    Result := C_QRZLOG + ' ' + Format(C_IS_NOT_SET,['API key'])
                end
  end //case
end;

function TdmLogUpload.GetLogUploadColor(where : TWhereToUpload) : Integer;
begin
  Result := clBlack;
  case where of
    upHamQTH  : Result := cqrini.ReadInteger('OnlineLog','HaColor',clBlue);
    upClubLog : Result := cqrini.ReadInteger('OnlineLog','ClColor',clRed);
    upHrdLog  : Result := cqrini.ReadInteger('OnlineLog','HrColor',clPurple);
    upUDPLog  : Result := cqrini.ReadInteger('OnlineLog','UdColor',clGreen);
    upQrzLog  : Result := cqrini.ReadInteger('OnlineLog','QrzColor',clTeal)
  end
end;

procedure TdmLogUpload.PrepareUserInfoHeader(where : TWhereToUpload; data : TStringList);
begin
  case where of
    upHamQTH  :  begin
                   data.Add('u='+cqrini.ReadString('OnlineLog','HaUserName',''));
                   data.Add('p='+cqrini.ReadString('OnlineLog','HaPasswd',''));
                   data.Add('prg=CQRLOG')
                 end;
    upClublog :  begin
                   data.Add('email='+cqrini.ReadString('OnlineLog','ClEmail',''));
                   data.Add('password='+cqrini.ReadString('OnlineLog','ClPasswd',''));
                   data.Add('callsign='+cqrini.ReadString('OnlineLog','ClUserName',''));
                   data.Add('api='+C_CLUBLOG_API)
                 end;
    upHrdLog  :  begin
                   data.Add('Callsign='+cqrini.ReadString('OnlineLog','HrUserName',''));
                   data.Add('Code='+cqrini.ReadString('OnlineLog','HrCode',''));
                   data.Add('App=CQRLOG')
                 end;
    upUDPLog  :  begin
                   data.Add('Address='+cqrini.ReadString('OnlineLog','UdAddress',''));
                   data.Add('mycall='+cqrini.ReadString('Station', 'Call', ''));
                   data.Add('app=CQRLOG')
                 end;
    upQrzLog  :  begin
                   data.Add('KEY='+cqrini.ReadString('OnlineLog','QrzApiKey',''));
                 end;
  end //case
end;

function TdmLogUpload.AdifHeader(D : TDataSet; M : TDataSet = nil) : String;
//QSO_DATE..FREQ of one log_changes row (D = select * from log_changes).
//M = the cqrlog_main row of the same QSO (or nil): a field that is empty in the log_changes row (e.g. a QSO
//saved once without a mode and corrected later: the INSERT row keeps the empty mode for ever, HRDLog rejected it
//with "Missing Mode" and the queue stopped there) is taken from the QSO as it is now.
  function Val(const f : String) : String;
  begin
    Result := Trim(D.FieldByName(f).AsString);
    if (Result = '') and Assigned(M) and M.Active and (not M.EOF) and (M.FindField(f) <> nil) then
      Result := Trim(M.FieldByName(f).AsString)
  end;
var
  qsodate : String;
  time_on : String;
  freq    : String;
begin
    qsodate := Val('qsodate');
    qsodate := copy(qsodate,1,4) + copy(qsodate,6,2) + copy(qsodate,9,2);
    time_on := Val('time_on');
    time_on := copy(time_on,1,2) + copy(time_on,4,2);
    if (D.FieldByName('freq').IsNull or (D.FieldByName('freq').AsCurrency = 0)) and Assigned(M) and M.Active
       and (not M.EOF) and (M.FindField('freq') <> nil) then
      freq := CurrToStr(M.FieldByName('freq').AsCurrency)
    else
      freq := CurrToStr(D.FieldByName('freq').AsCurrency);

    //2022-05-05 OH1KH I do not know (I can not test) are mode+submode pairs needed with log uploads
    // or is the CqrMode ok here ???????
    //If mode+submode needed then  use dmUtils.ModeFromCqr to get mode and submode at this point
    // (look sample from fLoTWExport.pas line 453-460)
    Result := GetAdifValue('QSO_DATE',qsodate)+GetAdifValue('TIME_ON',time_on)+
            GetAdifValue('CALL',Val('callsign'))+
            GetAdifValue('BAND',Val('band'))+
            GetAdifValue('MODE',Val('mode'))+
            GetAdifValue('FREQ',freq)
end;

function IdList(const Ids : array of Integer) : String;
var
  i : Integer;
begin
  Result := '';
  for i := 0 to High(Ids) do
  begin
    if Result <> '' then Result := Result + ',';
    Result := Result + IntToStr(Ids[i])
  end;
  if Result = '' then
    Result := '0'
end;

procedure TdmLogUpload.ClubLogAdifBatch(const LogIds, CqrIds : array of Integer; Adifs : TStrings);
//The Club Log ADIF of many changes with two selects (instead of two per QSO, PrepareInsertHeader + GetQSOInAdif).
//Adifs[i] is exactly what PrepareInsertHeader(upClubLog,LogIds[i],CqrIds[i]) gives ('' when the change is gone).
var
  i : Integer;
  cq : array of Integer;
  n : Integer;
  adif : String;
begin
  Adifs.Clear;
  SetLength(cq,Length(CqrIds));
  n := 0;
  for i := 0 to High(CqrIds) do
    if CqrIds[i] > 0 then
    begin
      cq[n] := CqrIds[i];
      Inc(n)
    end;
  SetLength(cq,n);
  Q2.Close;
  if trQ2.Active then trQ2.RollBack;
  Q1.Close;
  if trQ1.Active then trQ1.Rollback;
  trQ1.StartTransaction;
  try
    Q2.SQL.Text := 'select * from log_changes where id in (' + IdList(LogIds) + ')';
    Q2.Open;
    Q1.SQL.Text := 'select * from cqrlog_main where id_cqrlog_main in (' + IdList(cq) + ')';
    Q1.Open;
    for i := 0 to High(LogIds) do
    begin
      if not Q2.Locate('id',LogIds[i],[]) then
      begin
        Adifs.Add('');
        Continue
      end;
      if (CqrIds[i] > 0) and Q1.Locate('id_cqrlog_main',CqrIds[i],[]) then
        adif := AdifHeader(Q2,Q1) + QsoAdifTail(Q1)
      else
        adif := AdifHeader(Q2) + '<EOR>';
      Adifs.Add(adif)
    end
  finally
    Q1.Close;
    Q2.Close;
    trQ1.Rollback;
    if trQ2.Active then trQ2.Rollback
  end
end;

// Key change (call/date/time/band) of an uploaded QSO = DELETE of the old Club Log entry + POST of the new data.
// When the DELETE worked but the POST failed, the next run sees the same log_changes row again without a qsoid
// and would wrongly ask to "delete by hand". So the done DELETE is remembered for that log_changes row:
// a row in clublog_qsoid with id_cqrlog_main = -id_log_changes and qsoid 'olddel' (never a valid qsoid, so
// ClQsoIdGet ignores it). Rows of log_changes that are already uploaded are removed at the next run.
procedure TdmLogUpload.ClOldKeyDeletedSave(id_log_changes : Integer);
begin
  if id_log_changes > 0 then
    ClQsoIdExec(Format('replace into clublog_qsoid (id_cqrlog_main,qsoid) values (%d,''olddel'')',[-id_log_changes]))
end;

function TdmLogUpload.ClOldKeyDeleted(id_log_changes : Integer) : Boolean;
begin
  Result := False;
  if id_log_changes <= 0 then
    exit;
  Q2.Close;
  if trQ2.Active then trQ2.RollBack;
  try
    trQ2.StartTransaction;
    try
      Q2.SQL.Text := Format('select qsoid from clublog_qsoid where id_cqrlog_main=%d',[-id_log_changes]);
      Q2.Open;
      Result := (not Q2.EOF) and (Q2.Fields[0].AsString = 'olddel')
    finally
      Q2.Close;
      trQ2.Rollback
    end
  except
    on E : Exception do
      Writeln('clublog_qsoid: ',E.Message)
  end
end;

procedure TdmLogUpload.ClOldKeyDeletedCleanup(UploadedUpTo : Integer);
begin
  ClQsoIdExec(Format('delete from clublog_qsoid where id_cqrlog_main < 0 and id_cqrlog_main >= %d',[-UploadedUpTo]))
end;

function TdmLogUpload.OldKeyDelPrepare : Boolean;
begin
  Result := ClQsoIdExec('create table if not exists upload_olddel (logname varchar(16) not null, '+
                        'id_log_changes int not null, primary key (logname, id_log_changes))')
end;

function TdmLogUpload.OldKeyDeleted(const LogName : String; id_log_changes : Integer) : Boolean;
begin
  Result := False;
  Q2.Close;
  if trQ2.Active then trQ2.RollBack;
  try
    trQ2.StartTransaction;
    try
      Q2.SQL.Text := Format('select 1 from upload_olddel where logname=%s and id_log_changes=%d',
                            [QuotedStr(LogName),id_log_changes]);
      Q2.Open;
      Result := not Q2.EOF
    finally
      Q2.Close;
      trQ2.Rollback
    end
  except
    on E : Exception do
      Writeln('upload_olddel: ',E.Message)
  end
end;

procedure TdmLogUpload.OldKeyDeletedSave(const LogName : String; id_log_changes : Integer);
begin
  ClQsoIdExec(Format('replace into upload_olddel (logname,id_log_changes) values (%s,%d)',
                     [QuotedStr(LogName),id_log_changes]))
end;

procedure TdmLogUpload.OldKeyDeletedCleanup(const LogName : String; UploadedUpTo : Integer);
begin
  ClQsoIdExec(Format('delete from upload_olddel where logname=%s and id_log_changes <= %d',
                     [QuotedStr(LogName),UploadedUpTo]))
end;

function TdmLogUpload.ClBatchMark(const LogName : String; LastLogId : Integer; CqrIds : array of Integer; QsoIds : TStrings; HaveTable : Boolean) : Boolean;
//results of one Club Log batch in ONE transaction: all new qsoids (one REPLACE) + the "uploaded up to" mark
//False = nothing was written (rolled back): the caller must stop the run, the QSOs are sent again next time
var
  i : Integer;
  vals : String;
  err : Boolean = False;
begin
  vals := '';
  if HaveTable then
    for i := 0 to QsoIds.Count-1 do
      if (CqrIds[i] > 0) and ClRestValidQsoId(QsoIds[i]) then
      begin
        if vals <> '' then vals := vals + ',';
        vals := vals + Format('(%d,%s)',[CqrIds[i],QuotedStr(Copy(QsoIds[i],1,32))])
      end;
  Q2.Close;
  if trQ2.Active then trQ2.RollBack;
  try try
    trQ2.StartTransaction;
    if vals <> '' then
    begin
      Q2.SQL.Text := 'replace into clublog_qsoid (id_cqrlog_main,qsoid) values ' + vals;
      if debug then
        Writeln(Q2.SQL.Text);
      Q2.ExecSQL
    end;
    if LastLogId > 0 then
    begin
      EnsureUploadStatusRow(Q2,LogName,debug);
      Q2.SQL.Text := Format('update upload_status set id_log_changes=%d where logname=%s',[LastLogId,QuotedStr(LogName)]);
      if debug then
        Writeln(Q2.SQL.Text);
      Q2.ExecSQL
    end
  except
    on E : Exception do
    begin
      err := True;
      Writeln(E.Message)
    end
  end
  finally
    Q2.Close;
    if err then
      trQ2.Rollback
    else
      trQ2.Commit
  end;
  Result := not err
end;

procedure TdmLogUpload.PrepareInsertHeader(where : TWhereToUpload; id_log_changes,id_cqrlog_main : Integer; data : TStringList;QRZIsReplace : Boolean=false);
const
  C_SEL_LOG_CHANGES = 'select * from log_changes where id=%d';
var
  adif    : String;
begin
  Q2.Close;
  if trQ2.Active then trQ2.RollBack;
  try
    Q2.SQL.Text := Format(C_SEL_LOG_CHANGES,[id_log_changes]);
    Q2.Open;
    if Q2.Fields[0].IsNull then exit; //this shouldn't happen

    //header + tail from the same cqrlog_main row (header fields empty in log_changes are filled from it)
    adif := '';
    if (id_cqrlog_main>0) then
    begin
      Q1.Close;
      if trQ1.Active then trQ1.Rollback;
      trQ1.StartTransaction;
      try
        Q1.SQL.Text := 'select * from cqrlog_main where id_cqrlog_main='+IntToStr(id_cqrlog_main);
        Q1.Open;
        if Q1.EOF or Q1.Fields[0].IsNull then
        begin  //this shouldn't happen
          if debug then
            Writeln('GetQSOInAdif: QSO not found in the log. ID:', id_cqrlog_main);
          adif := AdifHeader(Q2) + '<EOR>'
        end
        else
          adif := AdifHeader(Q2,Q1) + QsoAdifTail(Q1)
      finally
        Q1.Close;
        trQ1.Rollback
      end
    end
    else
      adif := AdifHeader(Q2)+'<EOR>';

    case where of
      upHamQTH  :  begin
                     data.Add('adif='+adif);
                     data.Add('cmd=INSERT')
                   end;
      upClublog :  begin
                     data.Add('adif='+adif)
                   end;
      upHrdLog  :  begin
                     data.Add('ADIFData='+adif)
                   end;
      upUDPLog  :  begin
                     data.Add('IsOriginal=True');
                     data.Add('timestamp='+Q2.FieldByName('qsodate').AsString+' '+Q2.FieldByName('time_on').AsString+':00');
                     data.Add('call='+Q2.FieldByName('callsign').AsString);
                     data.Add('band='+EncodeBandForUDPLog(Q2.FieldByName('band').AsString));
                     data.Add('mode='+Q2.FieldByName('mode').AsString);
                     data.Add('rxfreq='+IntToStr(round(Q2.FieldByName('freq').AsFloat*100000)));
                     data.Add('txfreq='+IntToStr(round(Q2.FieldByName('freq').AsFloat*100000)));
                     if (id_cqrlog_main>0) then
                     begin
                        AddQSOKeyValue(id_cqrlog_main, data);
                        data.Add('ID='+MD5Print(MD5String(cqrini.ReadString('Station', 'Call', '') + ':' + IntToStr(id_cqrlog_main))));
                     end;
                     if (Q2.FieldByName('old_qsodate').AsString <> '') then
                     begin
                       data.Add('oldtimestamp='+Q2.FieldByName('old_qsodate').AsString+' '+Q2.FieldByName('old_time_on').AsString+':00');
                       data.Add('oldcall='+Q2.FieldByName('old_callsign').AsString);
                     end
                   end;
      upQrzLog  :  begin
                     data.Add('ACTION=INSERT');
                     if QRZIsReplace then
                                     data.Add('OPTION=REPLACE');
                     data.Add('ADIF='+StringReplace(adif,'<EOR>','',[rfReplaceAll])+
                              GetAdifValue('STATION_CALLSIGN',cqrini.ReadString('Station','Call',''))+'<EOR>');
                   end;
    end //case
  finally
    Q2.Close;
    trQ2.RollBack
  end
end;

procedure TdmLogUpload.PrepareDeleteHeader(where : TWhereToUpload; id_log_changes,id_cqrlog_main : Integer; data : TStringList);
const
  C_SEL_LOG_CHANGES = 'select * from log_changes where id = %d';
var
  adif    : String;
  time_on : String;
  qsodate : String;
begin
  Q2.Close;
  if trQ2.Active then trQ2.RollBack;
  try
    Q2.SQL.Text := Format(C_SEL_LOG_CHANGES,[id_log_changes]);
    Q2.Open;
    if Q2.Fields[0].IsNull then exit; //this shouldn't happen

    qsodate := Q2.FieldByName('old_qsodate').AsString;
    qsodate := copy(qsodate,1,4) + copy(qsodate,6,2) + copy(qsodate,9,2);
    time_on := Q2.FieldByName('old_time_on').AsString;
    time_on := copy(time_on,1,2) + copy(time_on,4,2);
    id_cqrlog_main := Q2.FieldByName('id_cqrlog_main').AsInteger;

    case where of
      upHamQTH  :  begin
                     adif := GetAdifValue('OLD_QSO_DATE',qsodate)+GetAdifValue('OLD_TIME_ON',time_on)+
                             GetAdifValue('OLD_CALL',Q2.FieldByName('old_callsign').AsString)+
                             GetAdifValue('OLD_BAND',Q2.FieldByName('old_band').AsString)+
                             GetAdifValue('OLD_MODE',Q2.FieldByName('old_mode').AsString);
                     data.Add('adif='+adif);
                     data.Add('cmd=DELETE')
                   end;
      upClublog :  begin
                     data.Add('dxcall='+Q2.FieldByName('old_callsign').AsString);
                     data.Add('datetime='+Q2.FieldByName('old_qsodate').AsString+' '+
                               Q2.FieldByName('old_time_on').AsString+':00');
                     data.Add('bandid='+EncodeBandForClubLog(Q2.FieldByName('old_band').AsString))
                   end;
      upHrdLog  :  begin
                    adif := '<qso_date:8:d>'+qsodate+'<time_on:6>'+time_on+'00'+
                            GetAdifValue('CALL',Q2.FieldByName('old_callsign').AsString);
                    data.Add('ADIFKey='+adif);
                    data.Add('Cmd=DELETE')
                   end;
      upUDPLog  :  begin
                     data.Add('timestamp='+Q2.FieldByName('old_qsodate').AsString+' '+Q2.FieldByName('old_time_on').AsString+':00');
                     data.Add('call='+Q2.FieldByName('old_callsign').AsString);
                     data.Add('band='+EncodeBandForUDPLog(Q2.FieldByName('old_band').AsString));
                     data.Add('mode='+Q2.FieldByName('old_mode').AsString);
                     data.Add('rxfreq='+IntToStr(round(Q2.FieldByName('old_freq').AsFloat*100000)));
                     data.Add('txfreq='+IntToStr(round(Q2.FieldByName('old_freq').AsFloat*100000)));
                     if (id_cqrlog_main>0) then
                     begin
                        data.Add('ID='+MD5Print(MD5String(cqrini.ReadString('Station', 'Call', '') + ':' + IntToStr(id_cqrlog_main))));
                     end
                   end;
      upQrzLog  :  begin
                     Q2.Close;
                     trQ2.RollBack;
                     Q2.SQL.Text :='select qrz_logid from id_store where id_cqrlog_main='+IntToStr(id_cqrlog_main);
                     Q2.Open;
                     data.Add('ACTION=DELETE');
                     data.Add('LOGIDS='+Trim(Q2.FieldByName('qrz_logid').AsString));
                   end;
    end //case
  finally
    Q2.Close;
    trQ2.RollBack
  end
end;

function TdmLogUpload.GetUploadUrl(where : TWhereToUpload; cmd : String) : String;
begin
  Result := '';
  case where of
    upHamQTH  : Result := cqrini.ReadString('OnlineLog','HaUrl','http://www.hamqth.com/qso_realtime.php');
    upClubLog : begin
                 case cmd of
                  'DELETE': Result := cqrini.ReadString('OnlineLog','ClUrlDel','https://clublog.org/delete.php');
                  'BULK'  : Result := cqrini.ReadString('OnlineLog','ClUrlBulk','https://clublog.org/putlogs.php');
                  else
                    Result := cqrini.ReadString('OnlineLog','ClUrl','https://clublog.org/realtime.php');
                 end;
                end;
    upHrdLog  : Result := cqrini.ReadString('OnlineLog','HrUrl','http://robot.hrdlog.net/NewEntry.aspx');
    upQrzLog  : Result := cqrini.ReadString('OnlineLog','QrzUrl', 'https://logbook.qrz.com/api');
  end //case
end;

function HrdLogDataRejected(const Msg : String) : Boolean;
//error text of HRDLog that means "this record is not acceptable" (not a login/server problem)
var
  u : String;
begin
  u := UpperCase(Msg);
  Result := (Pos('MISSING',u) > 0) or (Pos('SHOULD CONTAIN',u) > 0)
end;

function TdmLogUpload.GetResultMessage(where : TWhereToUpload; Response : String; ResultCode : Integer; var ErrorCode : Integer) : String;
var
  qrzLogId : String;
begin
  Result     := '';
  ErrorCode  := 0;  //all ok so far...
  Response   := Trim(Response);

  case where of
    upHamQTH  : begin
                  case ResultCode of
                    200 : Result := 'OK';
                    500 : begin
                            Result     := Response;
                            ErrorCode  := 4;
                          end;//something wrong with HamQTH server
                    400 : begin
                            Result := Response;
                            if (Response = 'QSO already exists in the log')  then
                              Result := 'Already exists'
                            else if (Response = 'QSO not found in the log!') then
                              ErrorCode := 1
                            else begin
                              ErrorCode  := 2; //QSO rejected; continue with next one
                              Result     := Response
                            end
                          end;
                    403 : begin
                            Result     := 'Access denied';
                            Errorcode := 3
                          end;

                    else  begin
                            Result     := Response;
                            ErrorCode  := 5
                          end;
                  end
                end;

  //errorcode 1:  QSO not found / already exist
  //errorcode 2:  QSO rejected (INSERT or DELETE) but perhaps upload can continue
  //errorcode 3:  access denied, wrong password or key
  //errorcode 4:  internal server error
  //errorcode 5:  undefined

    upClubLog : begin
                  case ResultCode of
                    200 : Begin    //200 means HTTP transaction was ok, but payload may carry qso handling error
                           Result := 'OK';
                           case  LowerCase(Response) of
                                 'qso details not matched':begin
                                                              Result:= Response;
                                                              ErrorCode := 1;
                                                           end;
                                'access denied'           :begin
                                                              Result:= Response;
                                                              ErrorCode := 1;
                                                           end;
                                'internal error'          :begin
                                                              Result:= Response;
                                                              ErrorCode := 3;
                                                           end;
                                'skipping qso'            :begin
                                                              Result:= Response;
                                                              ErrorCode := 2;
                                                           end;
                           end;
                         end;

                    400 : begin   //these are HTTP errors
                            Result     := Response;
                            if (Pos('skipping qso',LowerCase(Response))=0) then //consider skiping QSO as non fatal error, the app can live with it :)
                              ErrorCode := 2
                          end;
                    403 : begin
                            Result := 'Access denied';
                            ErrorCode := 3
                          end;
                    500 : begin
                            Result := 'Internal error';
                            ErrorCode := 4
                          end;
                    404 : begin
                            Result     := Response;
                            if (Response = 'QSO Details Not Matched') then
                            begin
                                ErrorCode := 1;
                            end
                    else
                            begin
                                ErrorCode := 5;
                            end;
                          end
                  end //case
                end;

    //errorcode 1:  QSO not found / already exist
    //errorcode 2:  QSO rejected (INSERT or DELETE) but perhaps upload can continue
    //errorcode 3:  access denied, wrong password or key
    //errorcode 4:  internal server error
    //errorcode 5:  undefined

    upHrdLog  : begin
                  case ParseHrdLogOutput(Response,Result) of
                    200:Begin
                         if (Response<>'') then Result := 'OK'
                                           else
                                               Begin
                                                  Result := 'Empty response !';
                                                  ErrorCode := 4;
                                               end;
                         if pos('<INSERT>0',UpperCase(Response))>0 then  //duplicate qso
                            Begin
                              Result:='Duplicate qso!';
                              ErrorCode:=2;
                            end;
                         if pos('<ERROR>',UpperCase(Response))>0 then
                            Begin
                              if pos(' USER',UpperCase(Response))>0 then //wrong user/passcode
                                Begin
                                 Result:='Wrong callsign or key code';
                                 ErrorCode:=3;
                                end;
                              if pos('FIND QSO',UpperCase(Response))>0 then //qso to delete not found
                                Begin
                                 Result:='Unable to find qso';
                                 ErrorCode:=1;
                                end;
                            end;
                         end;
                    400 : ErrorCode := 5;
                    403 : ErrorCode := 3;
                    404 : ErrorCode := 1;
                    500 : begin
                            //HRDLog refused the data of this one QSO ("Missing Mode A record should contain at
                            //least: ..."): the same record is refused at every run, so stopping here blocked every
                            //later QSO for ever. Skip it like a rejected QSO and go on with the queue.
                            if HrdLogDataRejected(Result) then
                            begin
                              Result := 'Rejected by HRDLog: ' + Result + ' - skipped, the upload goes on';
                              ErrorCode := 2
                            end
                            else
                              ErrorCode := 5
                          end;
                  end //case
                end;
    upUDPLog  : begin
                  case ResultCode of
                    200 : Result := 'OK';
                    400 : begin
                            Result     := Response;
                            ErrorCode := 2
                          end;
                    500 : begin
                            Result     := Response;
                            ErrorCode := 1
                          end
                  end //case
                end;

    upQrzLog  : begin
                // this need still checking with true QRZ server
                  case ResultCode of
                    200 : begin

                           if (Pos('RESULT=OK', Response)>0 )
                              or (Pos('RESULT=REPLACE', Response)>0 )then
                               begin
                                  qrzLogId := '';
                                  if Pos('LOGID', Response) > 0 then
                                   begin
                                    qrzLogId := ExtractWord(1,ExtractWord(2,copy(Response, Pos('LOGID',Response), Length(Response)),['=']),['&']);
                                   end;
                                  Result := 'OK '+qrzLogId;
                                  ErrorCode:=0;
                               end;

                           if (Pos('RESULT=FAIL', Response)>0) then
                               begin
                                 if pos('DELETE',Response)>0 then
                                    Result := 'Fail: '+copy(Response,pos('ACTION',Response),length(Response));
                                 if  pos('STATUS=FAIL&RESULT=FAIL&REASON=',Response)>0  then
                                    Result:= copy(Response,pos('STATUS=FAIL&RESULT=FAIL&REASON=',Response)+31,length(Response));
                                 Result  := StringReplace(Result,LineEnding,'',[rfReplaceAll]);
                                 if  pos('&',Result)>0 then
                                     Result := copy(Result,1,pos('&',Result)-1);
                                 if (Pos('duplicate', Response)>0) then
                                   ErrorCode:=2
                                 else
                                   ErrorCode:=1;
                               end;

                           if (Pos('RESULT=AUTH', Response)>0) then
                               begin
                                 Result :='AUTH: '+copy(Response,pos('STATUS=AUTH&RESULT=AUTH&REASON=',Response)+31,length(Response));
                                 Result  := StringReplace(Result,LineEnding,'',[rfReplaceAll]);
                                 Result := copy(Result,1,pos('&EXTENDED',Result));
                                 ErrorCode:=3;
                               end;
                          End;
                     //check these, just quess..
                    400 : Begin Result := 'Bad Request';ErrorCode:=1;       End;
                    401 : Begin Result := 'Unauthorized';ErrorCode:=3;      End;
                    402 : Begin Result := 'Payment Required';ErrorCode:=5;  End;
                    403 : Begin Result := 'Forbidden';ErrorCode:=3;         End;
                    404 : Begin Result := 'URL Not Found';ErrorCode:=1;     End; //tested with wrong url
                    405 : Begin Result := 'Method Not Allowed';ErrorCode:=5;End;
                    406 : Begin Result := 'Not Acceptable';ErrorCode:=5;    End;

                    500 : begin
                            ErrorCode := 4;
                            Result := 'Server not found'
                          end;
                    501 : begin
                            ErrorCode := 2;
                            Result := 'Duplicate'
                          end;
                  end //case
                end
  end //case
end;

procedure TdmLogUpload.MarkAsUpDeleted(id_log_upload : Integer);
const
  C_UPD = 'update log_changes set upddeleted=0 where id=%d';
var
  err : Boolean = False;
begin
  Q2.Close;
  if trQ2.Active then trQ2.RollBack;
  try try
    Q2.SQL.Text := Format(C_UPD,[id_log_upload]);
    if debug then
     Writeln(Q2.SQL.Text);
    Q2.ExecSQL
  except
    on E : Exception do
    begin
      err := True;
      Writeln(E.Message)
    end
  end
  finally
    Q2.Close;
    if err then
      trQ2.Rollback
    else
      trQ2.Commit
  end
end;

function TdmLogUpload.LogUploadEnabled : Boolean;
begin
  Result := cqrini.ReadBool('OnlineLog','HaUp',False) or
            cqrini.ReadBool('OnlineLog','ClUp',False) or
            cqrini.ReadBool('OnlineLog','HrUp',False) or
            cqrini.ReadBool('OnlineLog','UdUp',False) or
            cqrini.ReadBool('OnlineLog','QrzUp',False)
end;

procedure TdmLogUpload.DisableOnlineLogSupport;
//const
  //C_DROP = 'DROP TRIGGER IF EXISTS %s';
var
  t  : TSQLQuery;
begin
  t := TSQLQuery.Create(nil);
  try
    t.DataBase    := dmData.MainCon;

    try
      t.SQL.Text := 'update db_version set stop_trigs=1';
      if debug then
         Writeln(t.SQL.Text);
      t.ExecSQL;
    except
        on E : Exception do
          Writeln('DeleteTriggers:',E.Message);
    end
  finally
    t.Free;
  end
end;

procedure TdmLogUpload.EnableOnlineLogSupport(RemoveOldChanges : Boolean = True;ForceRecreateTrigs : Boolean = False);
const
  C_DEL = 'DELETE FROM %s';
var
  tr : TSQLTransaction;
  t  : TSQLQuery;
  i  : Integer;
  Stopped : Boolean = False;

begin
  t := TSQLQuery.Create(nil);
  tr:= TSQLTransaction.Create(nil);
  try
   tr.DataBase    := dmData.MainCon;
    t.DataBase    := dmData.MainCon;
    // every step in its own transaction that is committed here (t used to run on the connection's default one)
    t.Transaction := tr;

    if RemoveOldChanges then
    begin
      //an upload run in progress would mark (and count) changes that are deleted here: its marks fail and
      //those QSOs are sent again. Stop it first and keep new runs back until the tables are rewritten.
      Stopped := (not Assigned(UploadStopHook)) or UploadStopHook(35000);
      if not Stopped then
      begin
        Writeln('EnableOnlineLogSupport: upload still running, old changes NOT removed');
        Application.MessageBox('An online log upload is still running and did not stop, so the old pending changes '+
                               'were not removed. Online log upload is switched on.','Info ...',mb_Ok + mb_IconInformation)
      end
      else
      try
        tr.StartTransaction;
        t.SQL.Text := Format(C_DEL,['upload_status']);
        if debug then
         Writeln(t.SQL.Text);
        t.ExecSQL;

        t.SQL.Text := Format(C_DEL,['log_changes']);
        if debug then
         Writeln(t.SQL.Text);
        t.ExecSQL;
        // the new rows at once, in the same transaction: they used to be written only after the triggers, so an
        // error while creating the triggers left upload_status EMPTY (then nothing was ever marked as uploaded)
        dmData.PrepareEmptyLogUploadStatusTables(t);
        tr.Commit
      except
        on E : Exception do
        begin
          if tr.Active then tr.Rollback;
          Writeln('EnableOnlineLogSupport_tables:',E.Message);
          exit
        end
      end
    end;

    try

     t.SQL.Text := 'select count(trigger_name) as count from information_schema.triggers where trigger_schema = '+ QuotedStr(dmData.DBName);
     if debug then
         Writeln(t.SQL.Text);
     tr.StartTransaction;
     t.Open;
     i:=t.Fields[0].AsInteger;
     t.Close;
     tr.Rollback;

     tr.StartTransaction;
     if (i < 3 ) or ForceRecreateTrigs then //Trigger recreation works properly only with (nearly) empty logs or called from database version update.
      Begin
      t.SQL.Text := '';
      for i:=0 to dmData.scOnlineLogTriggers.Script.Count-1 do
      begin
        if Pos('$', dmData.scOnlineLogTriggers.Script.Strings[i]) = 0 then
          t.SQL.Add(dmData.scOnlineLogTriggers.Script.Strings[i])
        else begin
          if debug then
           Writeln(t.SQL.Text);
          t.ExecSQL;
          t.SQL.Text := ''
        end
      end;

      end;

      t.SQL.Text := 'update db_version set stop_trigs=0';
      if debug then
         Writeln(t.SQL.Text);
      t.ExecSQL;


      tr.Commit

    except
      on E : Exception do
      begin
        if tr.Active then tr.Rollback;
        Writeln('EnableOnlineLogSupport_triggers/tables:',E.Message)
      end
    end
  finally
    tr.Free;
    t.Free;
    if RemoveOldChanges and Assigned(UploadResumeHook) then
      UploadResumeHook   //also after a failed stop: the hook was set, release it
  end
end;

procedure TdmLogUpload.DoUploadIgnore(act:integer);
{
Here check latest log_changes ID appeared and set ignorelog flag(s) for that row
 ignore is binary flag (1) in order
 HamQTH,CLublog,Hrdlog,Udplog,Qrzlog -> %11111 (Hamlog is MSB, Qrzlog LSB)

What is binary flag act to ignore:
 %001=1;    //LoTW/eQSL
 %010=2;    //QSL
 %100=4;    //Edit
}

const
                                //%00001   %00010  %00100  %01000  %10000
  logs   : array of string[6] = ('QrzIgn','UdIgn','HrIgn','ClIgn','HaIgn');
                                    //%001  %010      %100
  ops    : array of string[5] = ('','Lo/eQ','QSL','','Edit');
var
  tr : TSQLTransaction;
  t  : TSQLQuery;

  l      : integer;
  LastId : integer;    //last ID of log_changes to work with


//---------------------------------------------------------------------------------------
  procedure SetLogIgnoreFlagToLog(id:integer;log:byte);
  var
  IgnLog : byte;

   Begin
   //get current state of flags
   t.SQL.Text     := 'select ignorelog from log_changes where id='+IntToStr(id);
   if debug then
         Writeln(t.SQL.Text);
   tr.StartTransaction;
   t.Open;
   IgnLog:=t.Fields[0].AsInteger;
   t.Close;
   tr.Rollback;

   //set new flag
   if debug then
         Write('Logs was: ',IntToBin(IgnLog,5,0), ' Log to set is :',IntToBin(log,5,0));
   IgnLog:=(IgnLog OR log);
   if debug then
         Writeln(' Logs Now: ',IntToBin(IgnLog,5,0));


   //set current flag
   t.SQL.Text := 'update log_changes set ignorelog='+IntToStr(IgnLog)+' where id='+IntToStr(id);
   if debug then
         Writeln(t.SQL.Text);
   t.ExecSQL;
   end;
//---------------------------------------------------------------------------------------
  procedure WantIgnore(log,what:integer);
  var
   b: byte;
   logignore:string;
   Begin
     logignore:=logs[log];
     b:=%00001;
     if log>0 then
        b:= b shl log;
     if  debug then
                writeln('Log in process: ',logignore,' ',IntToBin(b,5,0),' Operation to ignore: ',ops[what],' ',IntToBin(what,3,0));

    case what of
      1  : if (cqrini.ReadInteger('OnlineLog',logIgnore,0) and what) = what then
              Begin
               if debug then
                writeln('Ignore LoTW,eQSL:',logIgnore);
               SetLogIgnoreFlagToLog(LastId,b);
              end;

      2  : if (cqrini.ReadInteger('OnlineLog',logIgnore,0) and what) = what then
              Begin
               if debug then
                writeln('Ignore QSL:',logIgnore);
               SetLogIgnoreFlagToLog(LastId,b);
              end;

      4  : if (cqrini.ReadInteger('OnlineLog',logIgnore,0) and what) = what then
              Begin
               if debug then
                writeln('Ignore Edit:',logIgnore);
               SetLogIgnoreFlagToLog(LastId,b);
              end;
    end;
   end;
//---------------------------------------------------------------------------------------


Begin
  try
  t := TSQLQuery.Create(nil);
  tr:= TSQLTransaction.Create(nil);
  try
   t.DataBase     := dmData.MainCon;
   tr.DataBase    := dmData.MainCon;
   t.SQL.Text     := 'select id from log_changes order by id desc limit 1';
   if debug then
         Writeln(t.SQL.Text);
   tr.StartTransaction;
   t.Open;
   LastId:=t.Fields[0].AsInteger;
   t.Close;
   tr.Rollback;

  for l:=0 to 4 do   //go through logs and see if they want to ignore this(what)
   Begin
     WantIgnore(l,act);
   end;

 except
     on E : Exception do
       Writeln('DoUploadIgnores:',E.Message);
 end
 finally
   tr.Free;
   t.Free;
 end
end;


end.
