unit fGrayline;

{$mode objfpc}{$H+}

interface

uses
  Classes,SysUtils,LResources,Forms,Controls,Graphics,Dialogs,gline2,
  ExtCtrls,Buttons,inifiles,FileUtil,Menus,ActnList,ComCtrls,lNetComponents,
  lnet, lclType, LazFileUtils, StrUtils, DateUtils, Math, uRbnLink;

type
  TRBNList = record
    spotter  : String[20];
    band     : String[8];
    lat      : Double;
    long     : Double;
    strengt  : Integer;
    time     : TDateTime;
  end;

const
  MAX_ITEMS = 300;


type

  { TfrmGrayline }

  TfrmGrayline = class(TForm)
    acGrayLine : TActionList;
    acConnect : TAction;
    acShowStatusBar : TAction;
    acLinkToRbnMonitor: TAction;
    pumShowBeamPath: TMenuItem;
    pumShowLongPath: TMenuItem;
    pumShowShortPath: TMenuItem;
    pumMnuLine2: TMenuItem;
    pumClearAllSpots: TMenuItem;
    pumWatchFor: TMenuItem;
    pumConnect : TMenuItem;
    pumMnuLine1 : TMenuItem;
    pumShowStatusbar : TMenuItem;
    pumLinkToRBNMonitor: TMenuItem;
    popGrayLine : TPopupMenu;
    sbGrayLine : TStatusBar;
    sbtnGrayLine : TSpeedButton;
    tmrAutoConnect : TTimer;
    tmrGrayLine: TTimer;
    tmrSpotDots: TTimer;
    procedure acConnectExecute(Sender : TObject);
    procedure acLinkToRbnMonitorExecute(Sender: TObject);
    procedure acShowStatusBarExecute(Sender : TObject);
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure FormCloseQuery(Sender: TObject; var CanClose: boolean);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormKeyUp(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormPaint(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure popGrayLinePopup(Sender: TObject);
    procedure pumClearAllSpotsClick(Sender: TObject);
    procedure pumShowBeamPathClick(Sender: TObject);
    procedure pumShowLongPathClick(Sender: TObject);
    procedure pumShowShortPathClick(Sender: TObject);
    procedure pumWatchForClick(Sender: TObject);
    procedure sbtnGrayLineClick(Sender : TObject);
    procedure tmrAutoConnectTimer(Sender : TObject);
    procedure tmrGrayLineTimer(Sender: TObject);
    procedure tmrSpotDotsTimer(Sender: TObject);
  private
    lTelnet    : TLTelnetClientComponent;
    FFramer    : TRbnLineFramer;   // telnet bytes -> complete lines (a cut spot waits for its rest)
    FLines     : TStringList;
    FLogin     : TRbnLogin;        // the call is sent once per connection
    FReconn    : TRbnReconnect;    // the user wants the connection: retry after a loss
    tmrReconnect : TTimer;
    csRBN : TRTLCriticalSection;
    login      : String;
    delAfter : integer;
    watchFor : String;
    LocalDbg : boolean;
    GC_lock  : boolean;
    FRbnSig  : String;      //what SynRBN last drew (own band + spot dots): equal again -> no repaint of the map
    FKresliKey : String;    //inputs + map state (ob^.chg) after the last kresli: equal again -> nothing to redraw

    procedure lConnect(aSocket: TLSocket);
    procedure lDisconnect(aSocket: TLSocket);
    procedure lReceive(aSocket: TLSocket);
    procedure lError(const msg: AnsiString; aSocket: TLSocket);
    procedure ScheduleReconnect;
    procedure tmrReconnectTimer(Sender : TObject);
    procedure SendLogin;

    function  ConnectToRBN : Boolean;
    procedure SetRbnLink(Linked : Boolean);
    procedure CalculateBearing(lat0, long0, lat1, long1: extended; var bearing: extended);
  public
    RBNSpotList : array[1..MAX_ITEMS] of TRBNList;
    band   : String;
    ob  : Pgrayline;
    s,d : String;
    pfx : String;
    rbn_status  : String;
    procedure kresli;
    procedure PlotGreatCircleArcLine(longitude1,latitude1,longitude2,latitude2:extended; LongP:integer);
    procedure CalculateLatLonOfNewPoint(BaseLon,BaseLat:extended;dist,bearing:integer;var lon2,lat2:extended);
    procedure SavePosition;
    procedure SynRBN;
    function  GetEmptyPos : Word;
    function  SpotterExists(spotter : String) : Word;
    procedure RemoveOldSpots(RemoveAfter:integer);
    procedure AddSpotToList(spot : String);
  end;

var
  frmGrayline : TfrmGrayline;
implementation
{$R *.lfm}

{ TfrmGrayline }

uses dUtils, dData, uMyIni, dDXCluster, fNewQSO, fRotControl;

procedure TfrmGrayline.lConnect(aSocket: TLSocket);
begin
  //a connection that completes after the user's Disconnect, the link to the RBN monitor or the closing of the
  //window is not wanted any more
  if not FReconn.Wanted then
  begin
    lTelnet.Disconnect(True);
    exit
  end;
  FFramer.Clear;
  FLogin.Reset;
  rbn_status := 'Connected';
end;

procedure TfrmGrayline.lDisconnect(aSocket: TLSocket);
begin
  rbn_status := 'Disconnected';
  ScheduleReconnect          //only when the user still wants the link
end;

//Timer driven, never blocks the GUI. The delay grows 5, 10, 20 ... 300 s and starts again after a connection that
//delivered spots. Nothing is scheduled after the user's own Disconnect or when the window is closed.
procedure TfrmGrayline.ScheduleReconnect;
var
  secs : Integer;
begin
  if (not FReconn.Wanted) or tmrReconnect.Enabled then
    exit;
  secs := FReconn.NextDelaySec;
  tmrReconnect.Interval := secs * 1000;
  tmrReconnect.Enabled  := True;
  rbn_status := 'Reconnecting in ' + IntToStr(secs) + ' s'
end;

procedure TfrmGrayline.tmrReconnectTimer(Sender : TObject);
begin
  tmrReconnect.Enabled := False;
  if FReconn.Wanted and (not lTelnet.Connected) then
    ConnectToRBN
end;

procedure TfrmGrayline.lError(const msg: AnsiString; aSocket: TLSocket);
begin
  if LocalDbg then Writeln('Connect RBN FAILED: ', msg);
  if not lTelnet.Connected then
    ScheduleReconnect
end;

procedure TfrmGrayline.SendLogin;
begin
  if cqrini.ReadString('RBN','login','') <> '' then
    lTelnet.SendMessage(cqrini.ReadString('RBN','login','')+#13+#10)
end;

procedure TfrmGrayline.lReceive(aSocket: TLSocket);
var
  tmp, buffer : String;
  k : Integer;
  f : Double;
begin
  if lTelnet.GetMessage(buffer) = 0 then
    exit;

  //a read can end in the middle of a spot: the unfinished tail waits in the framer for the next read
  FLines.Clear;
  FFramer.Feed(buffer, FLines);
  for k := 0 to FLines.Count - 1 do
  begin
    tmp := Trim(FLines[k]);
    if tmp = '' then
      continue;
    if LocalDbg then Writeln('Rcvd:',tmp);
    if (Pos('DX DE',UpperCase(tmp)) > 0) or TryStrToFloat(copy(tmp,1,Pos(' ',tmp)-1),f) then
    begin
      if LocalDbg then Writeln('  RBN:',tmp);
      FReconn.Reset;       //this connection delivers: the next loss starts with the short delay again
      AddSpotToList(tmp)
    end
    else
      if FLogin.WantsAnswer(tmp) then
        SendLogin
  end;

  //"login:" / "Please enter your call:" do not end with a line end: they sit in the framer
  if (FFramer.Pending <> '') and FLogin.WantsAnswer(FFramer.Pending) then
    SendLogin;
  lTelnet.CallAction
end;

function TfrmGrayline.GetEmptyPos : Word;
var
  i : Integer;
begin
  Result := 0;
  for i:= 1 to MAX_ITEMS do
  begin
    if RBNSpotList[i].band='' then
    begin
      Result := i;
      break
    end
  end
end;

function TfrmGrayline.SpotterExists(spotter : String) : Word;
var
  i : Integer;
begin
  Result := 0;
  for i:= 1 to MAX_ITEMS do
  begin
    if RBNSpotList[i].spotter=spotter then
    begin
      Result := i;
      break
    end
  end
end;

function TfrmGrayline.ConnectToRBN : Boolean;
var
  server : String;
  port   : Integer;
  tmp    : String;
begin
  Result := True;
  try
    tmp    := cqrini.ReadString('RBN','Server','telnet.reversebeacon.net:7000');
    server := copy(tmp,1,Pos(':',tmp)-1);
    tmp    := copy(tmp,Pos(':',tmp)+1,5);
    if not TryStrToInt(tmp,port) then
      port := 7000; //default value

    if LocalDbg then Writeln('Server:',server,' Port:',port);

    lTelnet.Host := server;
    lTelnet.Port := port;
    lTelnet.Connect;
    lTelnet.CallAction
  except
    on E : Exception do
    begin
      Result := False;
      if LocalDbg then Writeln('Can not connect to RBN! ',E.Message);
      ScheduleReconnect
    end
  end
end;

procedure TfrmGrayline.acShowStatusBarExecute(Sender : TObject);
begin
  if acShowStatusBar.Checked then
  begin
    sbGrayLine.Visible      := False;
    acShowStatusBar.Checked := False
  end
  else begin
    sbGrayLine.Visible      := True;
    acShowStatusBar.Checked := True
  end
end;


procedure TfrmGrayline.acConnectExecute(Sender : TObject);
begin
  if (cqrini.ReadString('RBN','login','')='') then
    Application.MessageBox('Login to RBN server is not set. Go to Preferences -> RBN support and do the basic settings','Information ...',mb_OK+mb_IconInformation)
  else begin
    if acConnect.Caption = 'Disconnect' then
    begin
      FReconn.SetWanted(False);   //the user's own disconnect: no reconnect
      tmrReconnect.Enabled := False;
      if Assigned(ltelnet) then
       Begin
         //unconditional: also cancels a connect that is still in progress (safe when there is no socket)
         lTelnet.Disconnect(true);   //do not wait for the server to close its side
         rbn_status := 'Disconnected';  //OnDisconnect does not come until the server has closed too
       end;
    end
    else begin
      acLinkToRbnMonitor.Checked :=false;
      FReconn.SetWanted(True);
      tmrReconnect.Enabled := False;
      ConnectToRBN;
    end
  end
end;

procedure TfrmGrayline.acLinkToRbnMonitorExecute(Sender: TObject);
begin
    //only the user toggles and stores the link, see tmrAutoConnectTimer
    SetRbnLink(not acLinkToRbnMonitor.Checked);
    cqrini.WriteBool('RBN','AutoLink',acLinkToRbnMonitor.Checked)
end;

procedure TfrmGrayline.SetRbnLink(Linked : Boolean);
begin
    acLinkToRbnMonitor.Checked := Linked;
    pumConnect.Enabled:=not Linked;
    if Linked then
     begin
      FReconn.SetWanted(False);
      tmrReconnect.Enabled := False;
      rbn_status := 'Linked to RBNMonitor'
     end
    else
     rbn_status := 'Disconnected';
end;

procedure TfrmGrayline.FormCreate(Sender: TObject);
var
  ImageFile : String;
  i : Integer;
begin
  InitCriticalSection(csRBN);
  tmrSpotDots.Enabled:=false;
  lTelnet := TLTelnetClientComponent.Create(nil);
    lTelnet.OnConnect    := @lConnect;
    lTelnet.OnDisconnect := @lDisconnect;
    lTelnet.OnReceive    := @lReceive;
    lTelnet.OnError      := @lError;
  FFramer := TRbnLineFramer.Create;
  FLines  := TStringList.Create;
  FLogin.Reset;
  FReconn.Init;
  tmrReconnect := TTimer.Create(Self);
  tmrReconnect.Enabled := False;
  tmrReconnect.OnTimer := @tmrReconnectTimer;
  for i:=1 to MAX_ITEMS do
   begin
    RBNSpotList[i].band    := '';
    RBNSpotList[i].spotter := '';
    RBNSpotList[i].time    := DateTimeToUnix(now);
    RBNSpotList[i].strengt := 0;
    RBNSpotList[i].lat  := 0;
    RBNSpotList[i].long := 0;
   end;
  GC_lock:=false;
  ImageFile := dmData.HomeDir+'images'+PathDelim+'grayline.bmp';
  if not FileExists(ImageFile) then
    ImageFile := ExpandFileNameUTF8('..'+PathDelim+'share'+PathDelim+'cqrlog'+
                 PathDelim+'images'+PathDelim+'grayline.bmp');
  ob:=new(Pgrayline,init(ImageFile));

  //set debug rules for this form
  // bit 5, %10000,  ---> -16 for routines in this form
  if dmData.DebugLevel < 0 then
      LocalDbg := ((abs(dmData.DebugLevel) and 16) = 16 )
     else
      LocalDbg := dmData.DebugLevel >= 1 ;

end;

procedure TfrmGrayline.FormShow(Sender: TObject);
begin
  dmUtils.LoadWindowPos(Self);
  sbGrayLine.Visible        := cqrini.ReadBool('Grayline','Statusbar',True);
  pumShowShortPath.Checked  := cqrini.ReadBool('Grayline','ShortPath',False);
  pumShowLongPath.Checked   := cqrini.ReadBool('Grayline','LongPath',False);
  pumShowBeamPath.Checked   := cqrini.ReadBool('Grayline','BeamPath',False);
  acShowStatusBar.Checked   := sbGrayLine.Visible;
  rbn_status                :='Disconnected';
  sbGrayLine.SimpleText     := rbn_status;
  tmrGrayLine.Enabled       := True;
  tmrGrayLineTimer(nil);
  tmrAutoConnect.Enabled    := True;
  delAfter                  := cqrini.ReadInteger('RBN','deleteAfter',60);
  tmrSpotDots.Interval      :=1000;  //remove Spots(DOts) timer will always run 1 sec period.
  tmrSpotDots.Enabled       :=true;
  ob^.GC_line_clear;
  if frmNewQSO <> nil then frmNewQSO.ClearGrayLineMapLine   //own QTH dot (New QSO skips this while the window is not shown)
end;

procedure TfrmGrayline.FormCloseQuery(Sender: TObject; var CanClose: boolean);
begin
  tmrGrayLine.Enabled := False;
  tmrAutoConnect.Enabled:=False;
  tmrSpotDots.Enabled:=False;
  FReconn.SetWanted(False);
  tmrReconnect.Enabled := False;
  if Assigned(lTelnet) then
    lTelnet.Disconnect(true);   //unconditional: also cancels a connect that is still in progress
  RemoveOldSpots(0);
end;

procedure TfrmGrayline.FormClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  cqrini.WriteBool('Grayline','Statusbar',sbGrayLine.Visible);
  dmUtils.SaveWindowPos(Self)
end;

procedure TfrmGrayline.FormDestroy(Sender: TObject);
begin
  if LocalDbg then Writeln('Closing GrayLine window');
  if Assigned(lTelnet) then
     FreeAndNil(lTelnet);
  FreeAndNil(FFramer);
  FreeAndNil(FLines);
  dispose(ob,done);
  DoneCriticalsection(csRBN)
end;

procedure TfrmGrayline.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if not (Shift = [ssCtrl,ssAlt]) then
    key := 0;
end;

procedure TfrmGrayline.FormKeyUp(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if (key= VK_ESCAPE) then
  begin
    frmNewQSO.ReturnToNewQSO;
    key := 0
  end
end;

procedure TfrmGrayline.FormPaint(Sender: TObject);
var
  r:Trect;
begin
  r.left:=0;r.right:=width-1;
  r.top:=0;r.bottom:=width*obvy div obsi-1;
  //GetDateTime is UTC either way: the system clock, or local time with the offset from preferences
  ob^.VypocitejSunClock(dmUtils.GetDateTime(0) - (dmUtils.GrayLineOffset/24));
  ob^.kresli(r,Canvas)
end;


procedure TfrmGrayline.popGrayLinePopup(Sender: TObject);
begin
   watchFor := cqrini.ReadString('RBN','watch','');
   pumWatchFor.Caption:='Watch for: '+watchFor;
end;

procedure TfrmGrayline.pumClearAllSpotsClick(Sender: TObject);
begin
  tmrSpotDots.Enabled:=False;
  RemoveOldSpots(0);
  delAfter := cqrini.ReadInteger('RBN','deleteAfter',60);
  tmrSpotDots.Enabled:=true;
end;

procedure TfrmGrayline.pumShowBeamPathClick(Sender: TObject);
begin
  pumShowBeamPath.Checked:= not pumShowBeamPath.Checked;
  cqrini.WriteBool('Grayline','BeamPath',pumShowBeamPath.Checked);
  if  pumShowBeamPath.Checked then
                               frmRotControl.BeamDir:=-1
                              else
                               ob^.GC_line_clear(2);
end;

procedure TfrmGrayline.pumShowLongPathClick(Sender: TObject);
begin
  pumShowLongPath.Checked:= not pumShowLongPath.Checked;
  cqrini.WriteBool('Grayline','LongPath',pumShowLongPath.Checked);
end;

procedure TfrmGrayline.pumShowShortPathClick(Sender: TObject);
begin
  pumShowShortPath.Checked:= not pumShowShortPath.Checked;
  cqrini.WriteBool('Grayline','ShortPath',pumShowShortPath.Checked);
end;

procedure TfrmGrayline.pumWatchForClick(Sender: TObject);
var inpWF:string;
begin
   inpWF := cqrini.ReadString('RBN','watch','');
   if InputQuery('Watch for:','Enter up- or lowcase callsign or prefix and asterisk like OK2* ', false, inpWF) then
     Begin
          EnterCriticalsection(csRBN);
           watchFor:= uppercase(inpWF);
           pumWatchFor.Caption:='Watch for: '+watchFor;
           cqrini.WriteString('RBN','watch',watchFor);
          LeaveCriticalsection(csRBN);
          RemoveOldSpots(0);
     end;
end;

procedure TfrmGrayline.sbtnGrayLineClick(Sender : TObject);
var
  p : TPoint;
begin
  p.x := 10;
  p.y := 10;
  p := sbtnGrayLine.ClientToScreen(p);
  popGrayLine.PopUp(p.x, p.y)
end;

procedure TfrmGrayline.tmrAutoConnectTimer(Sender : TObject);
begin
    tmrAutoConnect.Enabled:=False; //runs once, FormShow starts it again
    if (rbn_status='Connected') or (rbn_status='Linked to RBNMonitor' ) or FReconn.Wanted then
                                                                            exit;
    //set, not toggled: the action keeps its Checked state while the window is closed, so toggling here switched the
    //link off on the second FormShow and stored AutoLink=False (ok2cqr 41d0af4). Also follows a change in Preferences
    SetRbnLink(cqrini.ReadBool('RBN','AutoLink',false));
    if acLinkToRbnMonitor.Checked then
      exit;

    if cqrini.ReadBool('RBN','AutoConnect',False) and (cqrini.ReadString('RBN','login','') <> '')
       and (not lTelnet.Connected) then
                           acConnect.Execute
end;

procedure TfrmGrayline.tmrGrayLineTimer(Sender: TObject);
begin
  Refresh
end;

procedure TfrmGrayline.tmrSpotDotsTimer(Sender: TObject);
begin
   tmrSpotDots.Enabled:=false;

   dec(delAfter);
   if delAfter < 1 then
     Begin
      delAfter := cqrini.ReadInteger('RBN','deleteAfter',60);
      RemoveOldSpots(delAfter);
     end;
    
  if sbGrayLine.SimpleText <> rbn_status then
    sbGrayLine.SimpleText := rbn_status;
  //"Disconnect" also while a reconnect is pending: it is the way to cancel it
  if (rbn_status='Connected') or FReconn.Wanted then
   Begin
    if acConnect.Caption <> 'Disconnect' then acConnect.Caption := 'Disconnect';
    if pumLinkToRBNMonitor.Enabled then pumLinkToRBNMonitor.Enabled:=false;
   end
  else
   Begin
    if acConnect.Caption <> 'Connect to RBN' then acConnect.Caption := 'Connect to RBN';
    if not pumLinkToRBNMonitor.Enabled then pumLinkToRBNMonitor.Enabled:=True;
   end;

   SynRBN;

   tmrSpotDots.Enabled:=true;
end;

procedure TfrmGrayline.kresli;
var
  lat,long : Currency;
  lat1,long1 : Currency;
  my_loc : String;
  key : String;
begin
    my_loc := frmNewQSO.CurrentMyLoc;   //cqrini.ReadString('Station','LOC','JO70GG');
  //New QSO calls this on every key-up in the call field: same target, same settings and no other change of the
  //map lines/points since the last call (ob^.chg) -> the map already shows it, skip the plot and the full repaint
  key := my_loc + '|' + s + '|' + d + '|' + pfx + '|' + BoolToStr(pumShowShortPath.Checked, '1', '0') +
         BoolToStr(pumShowLongPath.Checked, '1', '0');
  if pumShowShortPath.Checked or pumShowLongPath.Checked then   //settings PlotGreatCircleArcLine reads
    key := key + '|' + cqrini.ReadString('Program', 'GraylineGCstep', '') + '|' +
           cqrini.ReadString('Program', 'GraylineGCLineWidth', '') + '|' +
           cqrini.ReadString('Program', 'GraylineGBeamLineWidth', '') + '|' +
           cqrini.ReadString('Program', 'GraylineGCLineSPColor', '') + '|' +
           cqrini.ReadString('Program', 'GraylineGCLineLPColor', '') + '|' +
           cqrini.ReadString('Program', 'GraylineGCLineBEColor', '');
  if key + '|' + IntToStr(ob^.chg) = FKresliKey then
  begin
    s := '';
    d := '';
    exit
  end;
  if (s='') or (d='') then
    dmUtils.GetCoordinate(pfx,lat1,long1)
  else begin
    if s[Length(s)] = 'S' then  //if S is there, the data must be negative
      s := '-' +s ;
    s := copy(s,1,Length(s)-1);
    if pos('.',s) > 0 then
      s[pos('.',s)] := FormatSettings.DecimalSeparator;
    if not TryStrToCurr(s,lat1) then
      lat1 := 0;

    if d[Length(d)] = 'W' then  //  if there is a W it must be negative
      d := '-' + d ;
    d := copy(d,1,Length(d)-1);
    if pos('.',d) > 0 then
      d[pos('.',d)] := FormatSettings.DecimalSeparator;
    if not TryStrToCurr(d,long1) then
      long1 := 0
  end;
  s := '';
  d := '';
  dmUtils.CoordinateFromLocator(dmUtils.CompleteLoc(my_loc),lat,long);
  if pumShowShortPath.Checked or pumShowLongPath.Checked  then
    Begin
      if pumShowShortPath.Checked then
                                      PlotGreatCircleArcLine(long,lat,long1,lat1,0);
      if pumShowLongPath.Checked then
                                      PlotGreatCircleArcLine(long,lat,long1,lat1,1);
    end
   else
    ob^.jachcucaru(true,long,lat*-1,long1,lat1*-1);
  FKresliKey := key + '|' + IntToStr(ob^.chg);
  Refresh
end;

procedure TfrmGrayline.CalculateBearing(lat0, long0, lat1, long1: extended; var bearing: extended);
    var
     x, y: extended;
    begin
      // bearing
      y := Sin(long1 - long0) * Cos(lat1);
      x := Cos(lat0) * Sin(lat1) - Sin(lat0) * Cos(lat1) * Cos(long1 - long0);
      bearing := ArcTan2(y, x);
    end;

procedure TfrmGrayline.CalculateLatLonOfNewPoint(BaseLon,BaseLat:extended;dist,bearing:integer;var lon2,lat2:extended);
var R,B :extended;
    distCount,
    f:integer;
    di:string;
Begin
  f:=dist;
  R:=6378.15;     (* Radius of the earth *)

  if cqrini.ReadBool('xplanet', 'BeamArcLen', False) then
   begin
    if pos('mi', frmNewQSO.lblQRA.Caption)>0 then
      Begin
        di:=copy(frmNewQSO.lblQRA.Caption,1,pos('mi', frmNewQSO.lblQRA.Caption)-1);
        if TryStrToInt(di,f) then
          f:=Round(f * 1.609344);
      end;
    if pos('km', frmNewQSO.lblQRA.Caption)>0 then
      Begin
        di:=copy(frmNewQSO.lblQRA.Caption,1,pos('km', frmNewQSO.lblQRA.Caption)-1);
        if TryStrToInt(di,f) then
      end;
   end;

  if LocalDbg then
   begin
      write('Lat:',FormatFloat('0.00;;',BaseLat));
      write(' Lon:',FormatFloat('0.00;;',BaseLon));
      write('     ',FormatFloat('0.00;;',bearing),'      ');
      writeln( 'Dist: ' , di);
   end;


   lat2 := RadToDeg(arcsin(sin(DegToRad(BaseLat))*cos(f/R) +
                            cos(DegToRad(BaseLat))*sin(f/R)*cos(DegToRad(bearing)) ));

   lon2 := RadToDeg(DegToRad(BaseLon) +arctan2(sin(DegToRad(bearing))*sin(f/R)*cos(DegToRad(BaseLat)),
                            cos(f/R)-sin(DegToRad(BaseLat))*sin(DegToRad(Lat2))));

  if LocalDbg then
   begin
      write('Lat:',FormatFloat('0.00;;',lat2));
      writeln(' Lon:',FormatFloat('0.00;;',lon2));
   end;
end;


procedure TfrmGrayline.PlotGreatCircleArcLine(longitude1,latitude1,longitude2,latitude2:extended; LongP:integer);
 { Ref: http://www.movable-type.co.uk/scripts/latlong.html }

Const
  MEC       = 170  *pi/180;       // Map image horizontal Edge Crossing "no print" limit in degrees (converted to radians)

var
  lat1,lat2,lon1,lon2,
  latFrom,lonFrom,
  BaseStep,step,                  // degree steps (converted to radians) for path line
  PolarStep,                      // steps in polar regions where distances/degrees are smaller
  bearing, oldbearing : extended;
  CountLimit,
  LP                  : integer;  //LongPath instead of ShortPath

Begin
while GC_lock do
      sleep(1);
GC_lock:=true;
BaseStep  := cqrini.ReadFloat('Program', 'GraylineGCstep',15E-001) * pi/180;
PolarStep := Basestep/cqrini.ReadInteger('Program', 'GraylineGCstep',10);
ob^.GC_LWidth := cqrini.ReadInteger('Program', 'GraylineGCLineWidth',2);
ob^.GB_LWidth := cqrini.ReadInteger('Program', 'GraylineGBeamLineWidth',2);
ob^.GC_SP_Color:=StringToColor(cqrini.ReadString('Program', 'GraylineGCLineSPColor', 'clYellow' ));
ob^.GC_LP_Color:=StringToColor(cqrini.ReadString('Program', 'GraylineGCLineLPColor', 'clFuchsia' ));
ob^.GC_BE_Color:=StringToColor(cqrini.ReadString('Program', 'GraylineGCLineBEColor', 'clRed' ));

if LocalDbg then
      begin
        writeln ('-------------------------------------------------------------------');
        writeln ('Start:',round(latitude1),' ',round(longitude1),' ',round(latitude2),' ',round(longitude2));
      end;

step := BaseStep;

case LongP of
        2    :  LP:=0;     //beam
        1    :  LP:=1;     //long path
        0    :  LP:=0;     //short path
end;
ob^.GC_line_clear(LongP);
longitude1 := degToRad(longitude1);
latitude1 := degToRad(latitude1);
longitude2 := degToRad(longitude2);
latitude2 := degToRad(latitude2);

CalculateBearing(latitude1, longitude1, latitude2, longitude2, bearing);
bearing:=bearing+LP*pi;
oldbearing:=bearing;
CountLimit:=ob^.GC_Points_Max;

if LocalDbg then
         writeln ('Bearing:',round(radTodeg(bearing)));
while (CountLimit > 0) do
 Begin
  latFrom:=latitude1;
  lonFrom:=longitude1;
  dec(CountLimit);

  if abs(latFrom) > 1.45 then
     step:=PolarStep
    else
     step:=BaseStep;

 if LocalDbg then
         writeln (LineEnding,'FROM (',Round(RadToDeg(latFrom)),' ',Round(RadToDeg(lonFrom)),')','  To: ',Round(RadToDeg(latitude2)),' ',Round(RadToDeg(longitude2)));

  CalculateBearing(latFrom, lonFrom, latitude2, longitude2,bearing);
  bearing:=bearing+LP*pi; //makes LongPath if LP=1 counting plot points in "wrong direction"

  if abs(oldbearing -bearing) > (pi/2) then
         Begin
         if LocalDbg then
                           Begin
                             writeln('Obe:',round(radtodeg(oldbearing)));
                             writeln('Nbe:',round(radtodeg(bearing)));
                           end;
          if LP = 1 then
           begin
            if LocalDbg then
                             writeln ('Release LP value in count round ',CountLimit);
            LP:=0;  //we are on globe's opposite side of target. Release LP and now on calculate rest via ShortPath
            CalculateBearing(latFrom, lonFrom, latitude2, longitude2, bearing);
           end
          else
           begin
           if LocalDbg then
                              writeln ('Stop counting in round ',CountLimit);
            CountLimit:=0;
           end;
         end;
  if LocalDbg then
    writeln ('Bearing:',round(radTodeg(bearing)));

  longitude1 := longitude1 + (sin(bearing) * step) / cos(latitude1);
  latitude1 :=  latitude1 + (cos(bearing) * step);

  //swap on horizontal or veritcal edges
  if longitude1 < -Pi  then longitude1 :=  2*Pi+longitude1;
  if longitude1 >  Pi  then longitude1 := -2*Pi+longitude1;

  if latitude1 > Pi/2 then latitude1:= Pi/2 - (latitude1-Pi/2);
  if latitude1 < -Pi/2 then latitude1:= -Pi/2 - (latitude1+Pi/2);

  if LocalDbg then
    writeln ('From (',Round(RadToDeg(latFrom)),' ',Round(RadToDeg(lonFrom)),')','  To: ',Round(RadToDeg(latitude1)),' ',Round(RadToDeg(longitude1)));

  //map image horizontal edge crossing check. Allow plot if we are not in edge of image.
  if not (((lonFrom >  MEC) and (longitude1 < -MEC))  //right crossing
     or   ((lonFrom < -MEC) and (longitude1 >  MEC))  //left crossing
     ) then
      begin
       if LongP=0 then
         ob^.GC_line_part(RadToDeg(lonFrom),RadToDeg(latFrom)*-1,RadToDeg(longitude1),RadToDeg(latitude1)*-1);
       if LongP=1 then
         ob^.GC_Lline_part(RadToDeg(lonFrom),RadToDeg(latFrom)*-1,RadToDeg(longitude1),RadToDeg(latitude1)*-1);
       if (LongP=2) and (LP=0) then
         ob^.GC_Bline_part(RadToDeg(lonFrom),RadToDeg(latFrom)*-1,RadToDeg(longitude1),RadToDeg(latitude1)*-1);
      end;

  oldbearing:=bearing;
 end;
 GC_lock:=false;
end;

procedure TfrmGrayline.SavePosition;
begin
  cqrini.WriteInteger('Grayline','Height',Height);
  cqrini.WriteInteger('Grayline','Width',Width);
  cqrini.WriteInteger('Grayline','Top',Top);
  cqrini.WriteInteger('Grayline','Left',Left);
end;

procedure TfrmGrayline.SynRBN;
var
  i : Integer;
  Sig : String;
  c : TColor;
  CqrBand:String;

begin
  CqrBand := dmUtils.GetBandFromFreq(frmNewQSO.cmbFreq.Text);

  //signature of the dots to draw; it ran every second and repainted the whole map even with no change
  Sig := CqrBand + '|';
  for i:=1 to MAX_ITEMS do
    if (RBNSpotList[i].band <> '') and (CqrBand <> '') and (CqrBand = RBNSpotList[i].band) then
      Sig := Sig + IntToStr(i) + ':' + RBNSpotList[i].spotter + ':' + IntToStr(RBNSpotList[i].strengt) + ';';
  if Sig = FRbnSig then
    exit;
  FRbnSig := Sig;
  ob^.body_smaz;

  for i:=1 to MAX_ITEMS do
  begin

   if (RBNSpotList[i].band='') then  //skip empty
      Continue;

    if (CqrBand = '') or (CqrBand<>RBNSpotList[i].band) then //skip if no cqrlog band or it differs from spot band
        Continue;

    if LocalDbg then
    begin
      writeln('Cqr:band:   ',cqrband);
      Writeln('Syn:spotter:',RBNSpotList[i].spotter);
      Writeln('Syn:stren:  ',RBNSpotList[i].strengt);
      Writeln('Syn:band:   ',RBNSpotList[i].band);
      Writeln('Syn:lat:    ',RBNSpotList[i].lat);
      Writeln('Syn:long:   ',RBNSpotList[i].long);
    end;
    case RBNSpotList[i].strengt of
      11..20  : c := cqrini.ReadInteger('RBN','20db',clPurple);
      21..30  : c := cqrini.ReadInteger('RBN','30db',clMaroon);
      31..100 : c := cqrini.ReadInteger('RBN','over30db',clRed)
      else
        c := cqrini.ReadInteger('RBN','10db',clWhite)
    end; //case
    ob^.body_add(3,RBNSpotList[i].long,RBNSpotList[i].lat*-1,RBNSpotList[i].long,RBNSpotList[i].lat*-1,RBNSpotList[i].spotter,c,1);
  end;
  Refresh
end;

procedure  TfrmGrayline.RemoveOldSpots(RemoveAfter:integer); //setting RemoveAfter:=0 removes all Spots
var
  i        : Integer;
  time,
  SpotTime: int64;

begin
  time := DateTimeToUnix(now);
  EnterCriticalsection(csRBN);
  for i:=1 to MAX_ITEMS do
   begin
     if ((time - RBNSpotList[i].time) > RemoveAfter) then
         RBNSpotList[i].band :='';
   end;
  SynRBN;
  LeaveCriticalsection(csRBN);

end;
procedure TfrmGrayline.AddSpotToList(spot : String);

  procedure GetRealCoordinate(lat,long : String; var latitude, longitude: Currency);
  var
    s,d : String;
  begin
    s := lat;
    d := long;
    if ((Length(s)=0) or (Length(d)=0)) then
    begin
      longitude := 0;
      latitude  := 0;
      exit
    end;

    if s[Length(s)] = 'S' then
      s := '-' +s ;
    s := copy(s,1,Length(s)-1);
    if pos('.',s) > 0 then
      s[pos('.',s)] := FormatSettings.DecimalSeparator;
    if not TryStrToCurr(s,latitude) then
      latitude := 0;

    if d[Length(d)] = 'W' then
      d := '-' + d ;
    d := copy(d,1,Length(d)-1);
    if pos('.',d) > 0 then
      d[pos('.',d)] := FormatSettings.DecimalSeparator;
    if not TryStrToCurr(d,longitude) then
      longitude := 0;
    if LocalDbg then
    begin
      Writeln('Lat:  ',latitude);
      Writeln('Long: ',longitude);
    end;
  end;

  procedure ParseSpot(spot : String; var spotter, dxstn, freq, mode, stren : String);
  var
     i: integer;
     sp, fr, dx, md, st : String;
  begin
    //an RBN line: the shared parser also reads the six digit VHF frequency that has no space after the colon
    if RbnParseSpotLine(spot, sp, fr, dx, md, st) then
    begin
      spotter := sp;
      dxstn   := dx;
      freq    := fr;
      mode    := md;
      stren   := st;
      exit
    end;
    spotter := ExtractWord(3,spot,[' ']);
     i := pos('-', spotter);
    if i > 0 then
      spotter := copy(spotter, 1, i-1);
    dxstn := ExtractWord(5,spot,[' ']);
    freq  := ExtractWord(4,spot,[' ']);
    mode  := ExtractWord(6,spot,[' ']);
    stren := ExtractWord(7,spot,[' ']);
  end;

var
  spotter : String;
  call    : String;
  stren   : String;
  freq    : String;
  lat     : String;
  long    : String;
  index   : Word;
  tmp     : Integer;
  wCall   : String;
  mode    : String;
  latitude, longitude: Currency;
begin
  if pos('DX DE',UpperCase(spot) )<> 1 then exit;
  watchFor   := cqrini.ReadString('RBN','watch','');
  ParseSpot(spot, spotter, call, freq, mode, stren);

  if watchFor<>'' then
  begin
    if Pos('*',watchFor) > 0 then   //ZL*
    begin
      wCall := copy(watchFor,1,Pos('*',watchFor)-1);
      if (Pos(wCall,call) <> 1) then    //all callsign started with ZL
        exit
    end
    else begin
      if (call <> watchFor) then exit;
    end
  end;

  if LocalDbg then
  begin
    Writeln('Spotter:',spotter,'*');
    Writeln('Signal: ',stren,'*');
    Writeln('*Freq:  ',freq,'*')
  end;

  dmDXCluster.id_country(spotter,lat,long);

  index := SpotterExists(spotter);
  if index = 0 then //spotter doesn't exist, we need new position
    index := GetEmptyPos;

  if index = 0 then
  begin
    Writeln('CRITICAL ERROR! THIS SHOULD NOT HAPPEN, RBN LIST IS FULL');
    exit
  end;
  band := dmDXCluster.GetBandFromFreq(freq,True);

  frmGrayline.RBNSpotList[index].band    := band;
  frmGrayline.RBNSpotList[index].spotter := spotter;
  frmGrayline.RBNSpotList[index].time    := DateTimeToUnix(now);
  if TryStrToInt(stren,tmp) then
    frmGrayline.RBNSpotList[index].strengt := tmp
  else
    frmGrayline.RBNSpotList[index].strengt := 0;

  GetRealCoordinate(lat,long,latitude, longitude);
  frmGrayline.RBNSpotList[index].lat  := latitude;
  frmGrayline.RBNSpotList[index].long := longitude;
  if  LocalDbg then
   begin
    Write('Add call:   ',call);
    Write('Add spotter:',spotter);
    Write('Add stren:  ',stren);
    Write('Add freq:   ',freq);
    Write('Add band:   ',band);
    Write('Add Lat:    ',lat);
    Writeln('Add Long:   ',long)
   end;
end;

end.

