(*
 ***************************************************************************
 *                                                                         *
 *   This program is free software; you can redistribute it and/or modify  *
 *   it under the terms of the GNU General Public License as published by  *
 *   the Free Software Foundation; either version 2 of the License.        *
 *                                                                         *
 ***************************************************************************
*)


unit dData;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, LResources, Forms, Controls, Dialogs, DB, FileUtil,
  memds, mysql51conn, sqldb, inifiles, stdctrls, RegExpr,
  dynlibs, lcltype, ExtCtrls, sqlscript, process, mysql51dyn, ssl_openssl_lib,
  mysql55dyn, mysql55conn, CustApp, mysql56dyn, mysql56conn, grids, LazFileUtils,
  mysql57dyn, mysql57conn, mysql80dyn, mysql80conn, uMyFindFile, Graphics, LazUTF8, LCLVersion,
  Generics.Collections, uRbnLink;

const
  cDB_LIMIT = 500;
  cDB_MAIN_VER = 22;
  //per-session setup of every connection. lock_wait_timeout: a metadata lock held by a stale connection (a client that
  //died without closing its TCP session) would block any DDL for a year, the server default, and the program would
  //hang; an error after 30 s at least says why (ok2cqr 9212dbc)
  cDBSessionSetupSql = 'SET SESSION sql_mode=(SELECT REPLACE(@@sql_mode,''ONLY_FULL_GROUP_BY'','''')), lock_wait_timeout=30;';
  cDB_COMN_VER = 8;
  cDB_PING_INT = 300;  //ping interval for database connection in seconds
                       //program crashed after long time of inactivity
                       //so now after cDB_PING_INT will be run simple sql query
                       //which refresh connection

Type TMode = (tmRun,tmSP);
Type TCurPos = (cpBegin,cpEnd);
type TSortType = (stDate,stCall);

type
  TExpProfile = record
    ProfNr : Word;
    text   : String;
end;

type
  TZipCode  = record
    Name       : String;
    LongName   : String;
    StoreField : String;
    ZipPos     : Integer;
    DXCC       : String;
  end;

type
  // 20260820: caches for RBN monitor spot checks (avoid a DB round-trip per spot)
  TIsCallInLogRCache = specialize TDictionary<String,Boolean>;
  TLastQsoCache      = specialize TDictionary<String,String>;   // call|band|mode -> time of the latest QSO, 'yyyy-mm-dd hh:nn' or ''
  TRbnMonDXCCInfoCache = specialize TDictionary<String,String>; // value packs Result+'|'+index

  { TdmData }

  TdmData = class(TDataModule)
    dsrFreqs: TDataSource;
    dsrSQLConsole: TDatasource;
    dsrLogList: TDatasource;
    dsrmQ: TDatasource;
    mQ: TSQLQuery;
    Q2: TSQLQuery;
    CQ: TSQLQuery;
    QCallInLogR: TSQLQuery;
    QDXCCStat: TSQLQuery;
    QStatNewQSO: TSQLQuery;
    Qstate: TSQLQuery;
    qFreqMemGrid: TSQLQuery;
    qFreqs: TSQLQuery;
    QCallInLogB: TSQLQuery;
    trFreqMemGrid: TSQLTransaction;
    trFreqs: TSQLTransaction;
    trQ2: TSQLTransaction;
    qSQLConsole: TSQLQuery;
    scCommon: TSQLScript;
    scLog: TSQLScript;
    qLogList: TSQLQuery;
    qQSLMgr: TSQLQuery;
    qCallBook: TSQLQuery;
    qLongNote: TSQLQuery;
    qProfiles: TSQLQuery;
    qIOTAList: TSQLQuery;
    qBands: TSQLQuery;
    qWorkedContests: TSQLQuery;
    qDXClusters: TSQLQuery;
    qComment: TSQLQuery;
    qException: TSQLQuery;
    qQSOBefore: TSQLQuery;
    Q1: TSQLQuery;
    Q: TSQLQuery;
    qCQRLOG: TSQLQuery;
    scOnlineLogTriggers: TSQLScript;
    scViews: TSQLScript;
    scQSLExport : TSQLScript;
    scMySQLConfig: TSQLScript;
    qBandMapFil: TSQLQuery;
    qRbnMon: TSQLQuery;
    qFreqMem: TSQLQuery;
    trCQ: TSQLTransaction;
    trQCallInLogR: TSQLTransaction;
    trQDXCCStat: TSQLTransaction;
    trQStatNewQSO: TSQLTransaction;
    trQstate: TSQLTransaction;
    trQCallInLogB: TSQLTransaction;
    trW: TSQLTransaction;
    trUpStat: TSQLTransaction;
    trWorkedContests: TSQLTransaction;
    W1: TSQLQuery;
    trW1: TSQLTransaction;
    W: TSQLQuery;
    trFreqMem: TSQLTransaction;
    trRbnMon: TSQLTransaction;
    trBandMapFil: TSQLTransaction;
    tmrDBPing: TTimer;
    trCQRLOG: TSQLTransaction;
    trQ: TSQLTransaction;
    trQ1: TSQLTransaction;
    trQSOBefore: TSQLTransaction;
    trException: TSQLTransaction;
    trComment: TSQLTransaction;
    trDXClusters: TSQLTransaction;
    trBands: TSQLTransaction;
    trIOTAList: TSQLTransaction;
    trProfiles: TSQLTransaction;
    trLongNote: TSQLTransaction;
    trCallBook: TSQLTransaction;
    trQSLMgr: TSQLTransaction;
    trSQLConsole: TSQLTransaction;
    trLogList: TSQLTransaction;
    trmQ: TSQLTransaction;
    dsrQSLMgr: TDatasource;
    dsrDXCluster: TDatasource;
    dsrProfiles: TDatasource;
    dsrBands: TDatasource;
    dsrWorkedContests: TDatasource;
    dsrImport: TDatasource;
    dsrQSOBefore: TDatasource;
    dsrMain: TDatasource;
    UpStat: TSQLQuery;
    procedure DataModuleCreate(Sender: TObject);
    procedure DataModuleDestroy(Sender: TObject);
    procedure Q1BeforeOpen(DataSet: TDataSet);
    procedure Q2BeforeOpen(DataSet: TDataSet);
    procedure qBandsBeforeOpen(DataSet: TDataSet);
    procedure QBeforeOpen(DataSet: TDataSet);
    procedure mQBeforeOpen(DataSet: TDataSet);
    procedure qCQRLOGBeforeOpen(DataSet: TDataSet);
    procedure qLogListBeforeOpen(DataSet: TDataSet);
    procedure qLongNoteBeforeOpen(DataSet: TDataSet);
    procedure scLogException(Sender: TObject; Statement: TStrings;
      TheException: Exception; var Continue: boolean);
    procedure scViewsException(Sender: TObject; Statement: TStrings;
      TheException: Exception; var Continue: boolean);
    procedure tmrDBPingTimer(Sender: TObject);
    procedure W1BeforeOpen(DataSet: TDataSet);
    procedure WBeforeOpen(DataSet: TDataSet);
  private
    fDBName  : String;
    fHomeDir : String;
    fDataDir : String;
    fMembersDir : String;
    fGlobalMembersDir : String;
    fDebugLevel : Integer;
    fOrderBy : String;
    fVersionString : String;
    fHelpDir  : String;
    fCWStopped : Boolean;
    fZipCodeDir : String;
    fSortType   : TSortType;
    fDLLSSLName  : String;
    fDLLUtilName : String;
    fLogName     : String;
    fUsrHomeDir  : String;
    fShareDir    : String;
    fFirstMemId  : Integer;
    fLastMemId   : Integer;
    aProf : Array of TExpProfile;
    aSCP  : Array of String[20];
    MySQLProcess : TProcess;
    fMySQLVersion : Currency;
    fDbHost, fDbPort, fDbUser, fDbPass : String;   //kept for the mysqldump backup before utf8mb4 conversion
    fCommonUtf8Checked : Boolean;
    FreqMemCount  : integer;
    DebugThis     : boolean;
	FIsDBVersionChecked : Boolean; // 20260504nakajimak

    FIsCallInLogRCache : TLastQsoCache;
    FIsCallInLogRCalls : TIsCallInLogRCache;   // build 111: calls whose band/mode combinations are ALL in FIsCallInLogRCache (a combination without an entry = not in the log)
    FRbnMonDXCCInfoCache : TRbnMonDXCCInfoCache;
    FRbnWorked      : TRbnWorkedIndex;   //per entity/band/mode summary of the log, see LoadRbnWorked
    FRbnWorkedValid : Boolean;
    FOnUserListsLoaded : TNotifyEvent;
    FDataGen : Cardinal;
    // result cache of the QSO list header numbers (QSO count, DXCC counts, distance sum), see InvalidateCountCache
    FCntQsoOk, FCntDxccOk, FCntCmfOk, FCntDistOk : Boolean;
    FCntQsoKey, FCntDxccKey, FCntCmfKey, FCntDistKey : String;
    FCntQso, FCntDxcc, FCntCmf, FCntLongest, FCntLocCount : Integer;
    FCntDistSum : Int64;
    FRbnBatch       : Boolean;           //RbnBatchBegin..End: the RBN monitor's queries share one transaction
    FIsCallWorkedInContestCache : TIsCallInLogRCache; // same String->Boolean shape, reused for the Band Map contest-worked check

    function  LoadRbnWorked : Boolean;
    function  RbnMonDXCCInfoOneQuery(adif : Word; band, mode : String; DxccWithLoTW : Boolean) : Integer;
    function  FindLib(const Path,LibName : String) : String;
    function  GetMysqldPath : String;
    function  TableExists(TableName : String) : Boolean;
    function  GetDebugLevel : Integer;
    function  FieldExists(TableName, FieldName : String) : Boolean;
    function ConstraintExists(TableName, ConstraintName : String) : Boolean;

    procedure CreateDBConnections;
    procedure CreateViews;
    procedure PrepareBandDatabase;
    procedure PrepareDXClusterDatabase;
    procedure DeleteMySQLPidFile;
    procedure PrepareDirectories;
    procedure PrepareCtyData;
    procedure PrepareDXCCData;
    procedure PrepareXplanetDir;
    procedure PrepareVoice_keyerDir;
    procedure KillMySQL(const OnStart : Boolean = True);
    procedure UpgradeMainDatabase(old_version : Integer);
    procedure UpgradeCommonDatabase(old_version : Integer);
    function  ExtractPotaFromAward(const AwardText : String) : String;
    procedure MigrateAwardToPota;
    procedure PrepareMysqlConfigFile;
    procedure DeleteOldConfigFiles;
    procedure GetCurrentFreqFromMem(var freq : Double; var mode : String; var bandwidth : Integer; var info : String);
  public
    MainCon      : TSQLConnection;
    BandMapCon   : TSQLConnection;
    RbnMonCon    : TSQLConnection;
    LogUploadCon : TSQLConnection;
    dbDXC        : TSQLConnection;
    WGMWCon      : TSQLConnection;
    UpStatCon    : TSQLConnection;

    MySqlLocalRunning : boolean ;
    eQSLUsers : Array of ShortString;
    CallArray : Array of String[20];
    IsFilterSQL : String; //String that is created with Filter settings. Isvalid if isfilter is valid, no cleanups.
    IsFilter  : Boolean;
    IsSFilter : Boolean; //Search filter
    //search function uses filter function but user doesn't need to know about it
    //if he wants to use export, program use the same functions for filter enabled

    Ascening  : Boolean;

    Zip1  : TZipCode;
    Zip2  : TZipCode;
    Zip3  : TZipCode;

    UseQSOColor  : Boolean;
    QSOColor     : TColor;
    QSOColorDate : TDateTime;

    property DBName  : String read fDbName;
    property HomeDir : String read fHomeDir write fHomeDir; //~/.config/cqrlog
    property OrderBy : String read fOrderBy write fOrderBy;  //default value is qsodate,time_on
    property DataDir : String read fDataDir write fDataDir;
    property ShareDir   : String read fShareDir write fShareDir;
    property MembersDir : String read fMembersDir;
    property GlobalMembersDir : string read fGlobalMembersDir;
    property ZipCodeDir : String read fZipCodeDir;
    property UsrHomeDir : String read fUsrHomeDir;
    property DebugLevel : Integer read fDebugLevel write fDebugLevel;
    //^ 0 - nothing, 1 - SQL queries 2 - Transactions, etc.
    property VersionString : String read fVersionString write fVersionString;
    property HelpDir : String read fHelpDir write fHelpDir;

    property CWStopped   : Boolean read fCWStopped write fCWStopped;
    property SortType    : TSortType read fSortType write fSortType;

    property cDLLSSLName  : String read fDLLSSLName;
    property cDLLUtilName : String read fDLLUtilName;

    property LogName : String read fLogName write fLogName;

    property MySQLVersion : Currency read fMySQLVersion write fMySQLVersion;

    function  GetComment(call : String) : String;
    function  GetProfileText(nr : Integer) : String;
    function  GetCompleteProfileText(nr : Integer) : String;
    function  GetExportProfileText(nr : Integer) : String;
    function  GetNRFromProfile(text : String) : Integer;
    function  GetDefaultProfileText : String;
    function  QSLMgrFound(call,date : String; var qsl_via : String) : Boolean;
    function  GetWAZInfoIndex(waz,freq : String) : Integer;
    function  GetWAZInfoString(Index : Integer) : String;
    function  GetITUInfoIndex(itu,freq : String) : Integer;
    function  GetITUInfoString(Index : Integer) : String;
    function  GetIOTAInfoIndex(iota : String) : Integer;
    function  GetIOTAInfoString(Index : Integer) : String;
    function  GetIOTAName(iota : String) : String;
    function  GetIOTAForDXCC(call,pref : String;cmbIOTA : TComboBox; date : TDateTime) : Boolean;
    function  FindCounty1(qth,pfx : String; var StoreTo : String) : String;
    function  FindCounty2(qth,pfx : String; var StoreTo : String) : String;
    function  FindCounty3(qth,pfx : String; var StoreTo : String) : String;
    function  GetMyLocFromProfile(profile : String) : String;
    function  SendQSL(call,mode,freq : String; adif : Word) : String;
    function  GetSCPCalls(call : String) : String;
    function  UsesLotw(call : String) : Boolean;
    procedure ClearRbnMonCache;          //RBN monitor / count caches only: callers use InvalidateWorkedCaches
    procedure NoteQsoAdded(const ACall, ABand, AMode : String; AAdif : Integer; AQslQ : Boolean; const AContest : String = '');  //new QSO saved: updates the RBN look-up caches instead of dropping them
    procedure InvalidateWorkedCaches;    //public: THE call for QSO saved/edited/deleted, import, QSL/LoTW marks, log switch
    property  OnUserListsLoaded : TNotifyEvent read FOnUserListsLoaded write FOnUserListsLoaded; //RBN monitor: its per-call LoTW/eQSL cache (lotw1.txt / eqsl.txt reloaded)
    function  DataGeneration : Cardinal; //counts every InvalidateCountCache call: changes whenever QSO/DXCC data may have changed
    procedure InvalidateCountCache;      //public: anything that can change cqrlog_main / the DXCC tables, see QSOCountCached
    function  QSOCountCached : Integer;  //same value as GetQSOCount, cached per log/filter
    procedure QSODistanceSumCached(var SumDist:int64;var LongestDist:integer;var MainLocCount:Integer);
    function  DXCCCountCached : Integer; //same value as dmDXCC.DXCCCount
    function  DXCCCmfCountCached : Integer;
    procedure ClearContestWorkedCache;   //public: the contest window calls it after fixing "Dupe check from"
    function  OpenConnections(host,port,user,pass : String) : Boolean;
    function  EnsureUtf8mb4(const db : String) : Boolean;
    function  BackupDbBeforeConversion(const db : String; out backupFile, err : String) : Boolean;
    function  LogExists(nr : Word) : Boolean;
    function  GetProperDBName(nr : Word) : String;
    function  GetQSOCount : Integer;
    procedure GetQSODistanceSum(var SumDist:int64;var LongestDist:integer;var MainLocCount:Integer);
    function  UseseQSL(call : String) : Boolean;
    function  QueryLocate(qry : TSQLQuery; Column : String; Value : Variant; DisableGrid : Boolean; exatly : Boolean = True) : Boolean;
    function  BandModFromFreq(freq : String;var mode,band : String) : Boolean;
    function  TriggersExistsOnCqrlog_main : Boolean;
    function  GetLastAllertCallId(const callsign,band,mode : String) : Integer;
    function  RbnMonDXCCInfo(adif : Word; band, mode : String;DxccWithLoTW:Boolean;  var index : integer) : String;
    function  WsjtMonDXCCInfo(adif : Word; band, mode : String;DxccWithLoTW:Boolean;  var index : integer) : String;
    function  IsCallInLogB(callsign,band,mode,LastDate,LastTime : String) : Boolean;
    function  IsCallInLogR(callsign,band,mode,LastDate,LastTime : String) : Boolean;
    function  IsCallWorkedInContest(callsign,band,mode : String; UseBand, UseMode : Boolean) : Boolean;
    procedure PrefetchContestWorked(const Calls, Bands, Modes : array of String; UseBand, UseMode : Boolean);
    function  CallNoteExists(Callsign : String) : Boolean;
    function  GetNewLogNumber : Integer;
    procedure RbnBatchBegin;   //the RBN monitor processes a batch of spots: no START/ROLLBACK per look-up
    procedure RbnBatchEnd;
    function  getNewMySQLConnectionObject : TMySQL80Connection;
    //own connection (same server, user and log database as MainCon) for a worker thread: sqldb/libmysql connections must
    //not be used by two threads at once. The caller frees it.
    function  NewThreadConnection : TMySQL80Connection;
    //FindCounty1..3 with the caller's own query and transaction (n = 1..3)
    function  FindCountyOwnQ(n : Integer; qth,pfx : String; var StoreTo : String; AQ : TSQLQuery; ATr : TSQLTransaction) : String;

    procedure SaveQSO(date : TDateTime; time_on,time_off,call : String; freq : Currency;mode,rst_s,
                      rst_r, stn_name,qth,qsl_s,qsl_r,qsl_via,iota,pwr : String; itu,waz : Integer;
                      loc, my_loc,county,award,pota,sota,remarks : String; adif : Integer;
                      idcall,state,dok,cont : String; qso_dxcc : Boolean; profile : Integer;
                      nclub1,nclub2,nclub3,nclub4,nclub5, PropMode, Satellite : String;
                      RxFreq : Currency;srx : String;stx : String;srx_string : String;stx_string : String;
                      contestname : String; runsp : String; Op : String);

    procedure EditQSO(date : TDateTime; time_on,time_off,call : String; freq : Currency;mode,rst_s,
                      rst_r, stn_name,qth,qsl_s,qsl_r,qsl_via,iota,pwr : String; itu,waz : Integer;
                      loc, my_loc,county,award,pota,sota,remarks : String; adif : Word; idcall,state,dok,cont : String;
                      qso_dxcc : Boolean; profile : Integer; PropMode, Satellite : String;
                      RxFreq : Currency; idx : LongInt;srx : String;stx : String;srx_string : String;stx_string : String;
                      contestname : String; runsp : String; Op : String);
    procedure SaveComment(call,text : String);
    procedure DeleteComment(id : Integer);
    procedure PrepareImport;
    procedure DoAfterImport;
    procedure InsertProfiles(cmbProfile : TComboBox; ShowAll : Boolean);
    procedure InsertProfiles(cmbProfile : TComboBox; ShowAll,loc,qth,rig : Boolean); overload;
    procedure RefreshMainDatabase(id : Integer = 0; ACountLater : Boolean = False);
    procedure LoadClubsSettings;
    procedure LoadZipSettings;
    procedure CheckForDatabases;
    procedure CreateDatabase(nr : Word; log_name : String);
    procedure EditDatabaseName(nr : Word; log_name : String);
    procedure RefreshLogList(nr : Word = 0);
    procedure DeleteLogDatabase(nr : Word);
    procedure OpenDatabase(nr : Word);
    procedure SaveConfigFile;
    procedure CloseDatabases;
    procedure TruncateTables(nr : Word; all:Boolean=True); //all or just qsos
    //writes Text as the config of log database Db, inserting the row when the
    //log has none (a log cleared before build 106); raises on failure
    procedure StoreConfigFile(const Db, Text : String);
    procedure PrepareProfileExport;
    procedure CloseProfileExport;
    procedure LoadLoTWCalls;
    procedure SortLoTWCalls;
    procedure LoadeQSLCalls;
    procedure LoadMasterSCP;
    procedure RepairTables(nr : Word);
    procedure CreateQSLTmpTable;
    procedure DropQSLTmpTable;
    procedure StartMysqldProcess;
    procedure DeleteCallAlert(const id : Integer);
    procedure AddCallAlert(const callsign, band, mode : String);
    procedure EditCallAlert(const id : Integer; const callsign, band, mode : String);
    procedure MarkAllAsUploadedToeQSL;
    procedure MarkAllAsUploadedToLoTW;
    procedure RemoveeQSLUploadedFlag(id : Integer);
    procedure RemoveLoTWUploadedFlag(id : Integer);
    procedure StoreFreqMemories(grid : TStringGrid);
    procedure LoadFreqMemories(grid : TStringGrid);
    procedure GetFreqFromMem(up:boolean);
    procedure OpenFreqMemories(mode : String);
    procedure SaveBandChanges(band : String; BandBegin, BandEnd, BandCW, BandRTTY, BandSSB, RXOffset, TXOffset,
                                      Bcw, Ecw, Bdata, Edata, Bssb, Essb, Bam, Eam, Bfm, Efm:currency);
    procedure GetRXTXOffset(Freq : Currency; var RXOffset,TXOffset : Currency);
    procedure LoadQSODateColorSettings;
    procedure PrepareEmptyLogUploadStatusTables(lQ : TSQLQuery);
    procedure SyncGridTitles;

  protected
   // This procedure will receive the events that are logged by the connection:
   procedure GetLogEvent(Sender: TSQLConnection; EventType: TDBEventType; Const Msg : String);

  end;

var

{$IF (LCL_FULLVERSION < 4060000)}
   handle : THandle;  //deprecated on Laz 4.6
{$ELSE}
   handle : TLCLHandle;
{$ENDIF}
  dmData : TdmData;
  reg    : TRegExpr;
  MemNR  : array of integer;

implementation

  {$R *.lfm}

uses dUtils, dDXCC, fMain, fWorking, fUpgrade, fImportProgress, fNewQSO, dDXCluster, uMyIni,
     fTRXControl, fRotControl, uVersion, dLogUpload, fDbError, dMembership, fBandMap, fContest, fLogUploadStatus;

const
  // Secondary indexes on cqrlog_main for the IOTA / WAZ / ITU look-ups (GetIOTAInfoIndex: iota = X [and qsl_r];
  // GetWAZInfoIndex / GetITUInfoIndex: waz|itu = N [and band = B]; IOTA statistic: iota like 'XX-%').
  // Created idempotently in OpenDatabase, dropped / re-created around an ADIF import (PrepareImport / DoAfterImport).
  C_ZONE_IDX_COUNT = 4;
  C_ZONE_IDX_NAMES : array[0..C_ZONE_IDX_COUNT-1] of String = ('iota', 'waz_band', 'itu_band', 'contestname_band');
  C_ZONE_IDX_COLS  : array[0..C_ZONE_IDX_COUNT-1] of String = ('iota', 'waz,band', 'itu,band', 'contestname,band');

procedure TdmData.CheckForDatabases;
var
  Exists : Boolean = False;
begin
  if trmQ.Active then
    trmQ.Rollback;
  mQ.SQL.Clear;
  mQ.SQL.Text := 'select * from tables where table_schema = '+
                  QuotedStr('cqrlog_common');
  trmQ.StartTransaction;
  mQ.Open;
  if mQ.RecordCount > 0 then
    Exists := True;
  mQ.Close;
  trmQ.Rollback;
  if not Exists then
  begin
    trmQ.StartTransaction;
    if fDebugLevel>=1 then Writeln(scCommon.Script.Text);
    scCommon.ExecuteScript;
    trmQ.Commit;


    trmQ.StartTransaction;
    mQ.Close;
    mQ.SQL.Text := 'insert into db_version (nr) values('+IntToStr(cDB_COMN_VER)+')';
    mQ.ExecSQL;
    trmQ.Commit;

    PrepareBandDatabase;
    PrepareDXClusterDatabase;

    CreateDatabase(1,'Log 001');

    //we must incialize dxcc tables, first
    with TfrmImportProgress.Create(self) do
    try
      lblComment.Caption := 'Importing DXCC data ...';
      Directory  := dmData.fHomeDir + 'ctyfiles' + PathDelim;
      ImportType := imptImportDXCCTables;
      ShowModal
    finally
      Free
    end;

    with TfrmImportProgress.Create(self) do
    try
      lblComment.Caption := 'Importing QSL data ...';
      Directory     := dmData.fHomeDir + 'ctyfiles' + PathDelim;
      FileName      := Directory+'qslmgr.csv';
      ImportType    := imptImportQSLMgrs;
      CloseAfImport := True;
      ShowModal
    finally
      Free
    end
  end;
  mQ.SQL.Clear;
  qLogList.Close;
  if trLogList.Active then
    trLogList.Rollback;
  qLogList.SQL.Text := 'SELECT log_nr,log_name FROM cqrlog_common.log_list order by log_nr';
  trLogList.StartTransaction;
  qLogList.Open;
end;

procedure TdmData.CreateViews;
var
  i : Integer;
begin
  if trmQ.Active then trmQ.Rollback;
  trmQ.StartTransaction;
  mQ.SQL.Text := '';
  for i:=0 to scViews.Script.Count-1 do
  begin
    if Pos(';',scViews.Script.Strings[i]) = 0 then
      mQ.SQL.Add(scViews.Script.Strings[i])
    else begin
      mQ.SQL.Add(scViews.Script.Strings[i]);
      if fDebugLevel>=1 then Writeln(mQ.SQL.Text);
      mQ.ExecSQL;
      mQ.SQL.Text := ''
    end
  end;
  trmQ.Commit
end;

procedure TdmData.CreateDatabase(nr : Word; log_name : String);
var
  db : String;
  i  : Integer;
begin
  db := GetProperDBName(nr);

  mQ.Close;
  if trmQ.Active then
    trmQ.Rollback;

  mQ.SQL.Clear;
  mQ.SQL.Text := 'CREATE DATABASE IF NOT EXISTS '+db+' DEFAULT CHARACTER SET = '+
                 'utf8mb4 DEFAULT COLLATE = utf8mb4_bin;';
//"if not exists is" because bug in TSQLScript caused that database was created but without
//any table, so if user try to create new database which already exists but it is not in the
//log list, database will be created and added to the log list

  trmQ.StartTransaction;
  if fDebugLevel>=1 then Writeln(mQ.SQL.Text);
  mQ.ExecSQL;
  trmQ.Commit;

  mQ.SQL.Text := 'use '+db+';';
  if fDebugLevel>=1 then Writeln(mQ.SQL.Text);
  trmQ.StartTransaction;
  mQ.ExecSQL;
  trmQ.Commit;

  trmQ.StartTransaction;
  mQ.SQL.Text := '';
  for i:=0 to scLog.Script.Count-1 do
  begin
    if Pos(';',scLog.Script.Strings[i]) = 0 then
      mQ.SQL.Add(scLog.Script.Strings[i])
    else begin
      mQ.SQL.Add(scLog.Script.Strings[i]);
      if fDebugLevel>=1 then Writeln(mQ.SQL.Text);
      mQ.ExecSQL;
      mQ.SQL.Text := ''
    end
  end;
  trmQ.Commit;

//^^ because of bug in  TSQLSript. For the firt time cretreates the database,
//second database - no effect. My workaround works. Semicolon is a delimitter.

  CreateViews;

  trmQ.StartTransaction;
  mQ.SQL.Text := 'insert into db_version (nr) values('+IntToStr(cDB_MAIN_VER)+')';
  if fDebugLevel>=1 then Writeln(mQ.SQL.Text);
  mQ.ExecSQL;
  trmQ.Commit;

  mQ.SQL.Text := 'insert into cqrlog_common.log_list (log_nr,log_name) values '+
                 '('+IntToStr(nr)+','+QuotedStr(log_name)+')';
  trmQ.StartTransaction;
  if fDebugLevel>=1 then Writeln(mQ.SQL.Text);
  mQ.ExecSQL;
  trmQ.Commit;

  PrepareEmptyLogUploadStatusTables(mQ);
  trmQ.Commit;

  RefreshLogList(nr)
end;

function TdmData.OpenConnections(host,port,user,pass : String) : Boolean;
var
  sql : String;
begin
  //set debug rules
  //DebugThis := dmData.DebugLevel >= 1 ; // allow only -64, otherwise debug fills with SQL (if debug=1)
  // bit 7, %1000000,  ---> -64 for sql routines
  if dmData.DebugLevel < 0 then
      DebugThis :=  ((abs(dmData.DebugLevel) and 64) = 64 );

  Result := True;
  fDbHost := host;
  fDbPort := port;
  fDbUser := user;
  fDbPass := pass;
  fCommonUtf8Checked := False;

  if MainCon.Connected then  MainCon.Connected := False;
  if dbDXC.Connected then  dbDXC.Connected := False;
  if LogUploadCon.Connected then LogUploadCon.Connected := False;
  if RbnMonCon.Connected then  RbnMonCon.Connected := False;
  if WGMWCon.Connected then  WGMWCon.Connected := False;
  if UpStatCon.Connected then  UpStatCon.Connected := False;

  MainCon.CharSet      :='UTF8mb4';
  MainCon.HostName     := host;
  MainCon.Params.Text  := 'Port='+port;
  MainCon.UserName     := user;
  MainCon.Password     := pass;
  MainCon.DatabaseName := 'information_schema';

  if DebugThis then
     Begin
       MainCon.LogEvents:=LogAllEvents;
       MainCon.OnLog:=@GetLogEvent;
     end;

  BandMapCon.CharSet      :='UTF8mb4';
  BandMapCon.HostName     := host;
  BandMapCon.Params.Text  := 'Port='+port;
  BandMapCon.UserName     := user;
  BandMapCon.Password     := pass;
  BandMapCon.DatabaseName := 'information_schema';

  if DebugThis then
     Begin
       BandMapCon.LogEvents:=LogAllEvents;
       BandMapCon.OnLog:=@GetLogEvent;
     end;

  RbnMonCon.CharSet      :='UTF8mb4';
  RbnMonCon.HostName     := host;
  RbnMonCon.Params.Text  := 'Port='+port;
  RbnMonCon.UserName     := user;
  RbnMonCon.Password     := pass;
  RbnMonCon.DatabaseName := 'information_schema';

  if DebugThis then
     Begin
       RbnMonCon.LogEvents:=LogAllEvents;
       RbnMonCon.OnLog:=@GetLogEvent;
     end;

  dbDXC.CharSet      :='UTF8mb4';
  dbDXC.HostName     := host;
  dbDXC.Params.Text  := 'Port='+port;
  dbDXC.UserName     := user;
  dbDXC.Password     := pass;
  dbDXC.DatabaseName := 'information_schema';

  if DebugThis then
     Begin
       dbDXC.LogEvents:=LogAllEvents;
       dbDXC.OnLog:=@GetLogEvent;
     end;

  LogUploadCon.CharSet      :='UTF8mb4';
  LogUploadCon.HostName     := host;
  LogUploadCon.Params.Text  := 'Port='+port;
  LogUploadCon.UserName     := user;
  LogUploadCon.Password     := pass;
  LogUploadCon.DatabaseName := 'information_schema';

  if DebugThis then
     Begin
       LogUploadCon.LogEvents:=LogAllEvents;
       LogUploadCon.OnLog:=@GetLogEvent;
     end;

  WGMWCon.CharSet      :='UTF8mb4';
  WGMWCon.HostName     := host;
  WGMWCon.Params.Text  := 'Port='+port;
  WGMWCon.UserName     := user;
  WGMWCon.Password     := pass;
  WGMWCon.DatabaseName := 'information_schema';

  if DebugThis then
     Begin
       WGMWCon.LogEvents:=LogAllEvents;
       WGMWCon.OnLog:=@GetLogEvent;
     end;

  UpStatCon.CharSet      :='UTF8mb4';
  UpStatCon.HostName     := host;
  UpStatCon.Params.Text  := 'Port='+port;
  UpStatCon.UserName     := user;
  UpStatCon.Password     := pass;
  UpStatCon.DatabaseName := 'information_schema';

  if DebugThis then
     Begin
       UpStatCon.LogEvents:=LogAllEvents;
       UpStatCon.OnLog:=@GetLogEvent;
     end;

  try
    MainCon.Connected      := True;
    dbDXC.Connected        := True;
    LogUploadCon.Connected := True;
    BandMapCon.Connected   := True;
    RbnMonCon.Connected    := True;
    WGMWCon.Connected      := True;
    UpStatCon.Connected    := True;

	FIsDBVersionChecked := False; // 20260504nakajimak

    sql := cDBSessionSetupSql;

    MainCon.ExecuteDirect(sql);
    dbDXC.ExecuteDirect(sql);
    LogUploadCon.ExecuteDirect(sql);
    BandMapCon.ExecuteDirect(sql);
    RbnMonCon.ExecuteDirect(sql);
    WGMWCon.ExecuteDirect(sql);
    UpStatCon.ExecuteDirect(sql);

  except
    on E : Exception do
    begin
      Application.MessageBox(PChar('Error during connection to database: '+E.Message),
                             'Error',mb_ok + mb_IconError);
      Result := False
    end
  end
end;

function TdmData.BackupDbBeforeConversion(const db : String; out backupFile, err : String) : Boolean;
// mysqldump of one database into <home>/utf8mb4_backup/; the password goes in MYSQL_PWD, not on the command line
var
  AProcess : TProcess;
  exe, dir, outText : String;
  i : Integer;
  fs : TFileStream;
  tail : String;
begin
  Result := False;
  backupFile := '';
  err := '';
  exe := FileSearch('mysqldump', GetEnvironmentVariable('PATH'), False);
  if exe = '' then
    exe := FileSearch('mariadb-dump', GetEnvironmentVariable('PATH'), False);   //newer MariaDB packages
  if exe = '' then
  begin
    err := 'mysqldump (mariadb-dump) was not found in PATH (it is part of the MariaDB/MySQL client package)';
    exit
  end;
  dir := fHomeDir + 'utf8mb4_backup' + PathDelim;
  if not DirectoryExistsUTF8(dir) then
    if not ForceDirectoriesUTF8(dir) then
    begin
      err := 'Cannot create directory ' + dir;
      exit
    end;
  backupFile := dir + db + '_before_utf8mb4_' + FormatDateTime('yyyymmdd_hhnnss', Now) + '.sql';

  AProcess := TProcess.Create(nil);
  try
    AProcess.Executable := exe;
    AProcess.Parameters.Add('--host=' + fDbHost);
    //the app itself reaches 'localhost' through the UNIX socket (libmariadb ignores the port then); mysqldump
    //switches to TCP 127.0.0.1 as soon as --port is given, which a 'user'@'localhost' account refuses (error 1130)
    if LowerCase(fDbHost) = 'localhost' then
      AProcess.Parameters.Add('--protocol=socket')
    else
      if fDbPort <> '' then
        AProcess.Parameters.Add('--port=' + fDbPort);
    AProcess.Parameters.Add('--user=' + fDbUser);
    AProcess.Parameters.Add('--single-transaction');
    AProcess.Parameters.Add('--routines');
    AProcess.Parameters.Add('--triggers');
    AProcess.Parameters.Add('--default-character-set=utf8mb4');
    AProcess.Parameters.Add('--result-file=' + backupFile);
    AProcess.Parameters.Add('--databases');
    AProcess.Parameters.Add(db);
    for i := 1 to GetEnvironmentVariableCount do
      AProcess.Environment.Add(GetEnvironmentString(i));
    AProcess.Environment.Add('MYSQL_PWD=' + fDbPass);
    AProcess.Options := [poWaitOnExit, poUsePipes, poStderrToOutPut, poNoConsole];
    if fDebugLevel >= 1 then
      Writeln('Backup: ', exe, ' ', StringReplace(AProcess.Parameters.Text, LineEnding, ' ', [rfReplaceAll]));
    try
      AProcess.Execute
    except
      on E : Exception do
      begin
        err := E.Message;
        exit
      end
    end;
    outText := '';
    if AProcess.Output.NumBytesAvailable > 0 then
    begin
      SetLength(outText, AProcess.Output.NumBytesAvailable);
      AProcess.Output.Read(outText[1], Length(outText))
    end;
    if AProcess.ExitStatus <> 0 then
    begin
      err := 'mysqldump exit code ' + IntToStr(AProcess.ExitStatus) + ': ' + Trim(outText);
      exit
    end
  finally
    AProcess.Free
  end;

  if not FileExists(backupFile) then
  begin
    err := 'The backup file was not created';
    exit
  end;
  fs := TFileStream.Create(backupFile, fmOpenRead or fmShareDenyNone);
  try
    SetLength(tail, 0);
    if fs.Size > 0 then
    begin
      if fs.Size > 512 then
        fs.Position := fs.Size - 512;
      SetLength(tail, fs.Size - fs.Position);
      fs.Read(tail[1], Length(tail))
    end
  finally
    fs.Free
  end;
  if Pos('Dump completed', tail) = 0 then
  begin
    err := 'The backup file looks incomplete: ' + backupFile;
    exit
  end;
  Result := True
end;

function TdmData.EnsureUtf8mb4(const db : String) : Boolean;
// Result False = left as it was (user said no, backup/conversion failed). Idempotent: when everything is
// already utf8mb4_bin it costs two information_schema queries and nothing else.
const
  C_COL = 'utf8mb4_bin';
var
  tables : TStringList;
  dbOk   : Boolean;
  i      : Integer;
  bkFile, err, msg, oldTimeout, tableName : String;
  t0     : TDateTime;

  procedure Exec(const sql : String);
  begin
    if fDebugLevel >= 1 then
      Writeln(sql);
    if trQ.Active then
      trQ.Rollback;
    Q.Close;
    Q.SQL.Text := sql;
    trQ.StartTransaction;
    Q.ExecSQL;
    trQ.Commit
  end;

begin
  Result := True;
  tables := TStringList.Create;
  try
    try
      if trQ.Active then
        trQ.Rollback;
      Q.Close;
      Q.SQL.Text := 'select default_collation_name from information_schema.schemata where schema_name = ' + QuotedStr(db);
      trQ.StartTransaction;
      Q.Open;
      if Q.EOF then
      begin
        Q.Close;
        trQ.Rollback;
        exit
      end;
      dbOk := Q.Fields[0].AsString = C_COL;
      Q.Close;
      Q.SQL.Text := 'select table_name from information_schema.tables where table_schema = ' + QuotedStr(db) +
                    ' and table_type = ' + QuotedStr('BASE TABLE') +
                    ' and (table_collation is null or table_collation <> ' + QuotedStr(C_COL) + ')' +
                    ' union select c.table_name from information_schema.columns c' +
                    ' join information_schema.tables t on t.table_schema = c.table_schema and t.table_name = c.table_name' +
                    ' where c.table_schema = ' + QuotedStr(db) + ' and t.table_type = ' + QuotedStr('BASE TABLE') +
                    ' and c.collation_name is not null and c.collation_name <> ' + QuotedStr(C_COL);
      Q.Open;
      while not Q.EOF do
      begin
        tables.Add(Q.Fields[0].AsString);
        Q.Next
      end;
      Q.Close;
      trQ.Rollback
    except
      on E : Exception do
      begin
        if trQ.Active then
          trQ.Rollback;
        if fDebugLevel >= 1 then
          Writeln('EnsureUtf8mb4 check failed for ', db, ': ', E.Message);
        exit
      end
    end;

    if dbOk and (tables.Count = 0) then
      exit;

    msg := 'Database ' + db + ' is not stored as UTF-8 with binary collation (utf8mb4_bin).' + LineEnding +
           'Characters outside the Basic Multilingual Plane (emoji, rare kanji and names) cannot be saved in it.' + LineEnding + LineEnding +
           IntToStr(tables.Count) + ' table(s) will be converted. A backup is taken first (mysqldump) to:' + LineEnding +
           fHomeDir + 'utf8mb4_backup' + PathDelim + LineEnding + LineEnding +
           'Convert now?' + LineEnding +
           '(No = keep it as it is; you will be asked again the next time this log is opened)';
    if Application.MessageBox(PChar(msg), 'Database character set update', mb_YesNo + mb_IconQuestion) <> idYes then
    begin
      Result := False;
      exit
    end;

    Screen.Cursor := crHourGlass;
    try
      if not BackupDbBeforeConversion(db, bkFile, err) then
      begin
        Result := False;
        if (bkFile <> '') and FileExists(bkFile) then
          DeleteFile(bkFile);   //do not leave an empty/incomplete backup behind
        Application.MessageBox(PChar('The backup of ' + db + ' failed, so it was NOT converted:' + LineEnding + err),
                               'Database character set update', mb_ok + mb_IconError);
        exit
      end;

      t0 := Now;
      tableName := '';
      oldTimeout := '86400';
      try
        Q.Close;
        if trQ.Active then
          trQ.Rollback;
        Q.SQL.Text := 'select @@lock_wait_timeout';
        trQ.StartTransaction;
        Q.Open;
        oldTimeout := Q.Fields[0].AsString;
        Q.Close;
        trQ.Rollback;

        Exec('SET SESSION lock_wait_timeout=10');   //do not wait forever if another connection holds a table
        try
          if not dbOk then
            Exec('ALTER DATABASE `' + db + '` CHARACTER SET utf8mb4 COLLATE utf8mb4_bin');
          for i := 0 to tables.Count - 1 do
          begin
            tableName := tables[i];
            Exec('ALTER TABLE `' + db + '`.`' + tableName + '` CONVERT TO CHARACTER SET utf8mb4 COLLATE utf8mb4_bin')
          end
        finally
          try
            Exec('SET SESSION lock_wait_timeout=' + oldTimeout)
          except
          end
        end;
        Application.MessageBox(PChar('Database ' + db + ' was converted to utf8mb4_bin (' + IntToStr(tables.Count) +
                                     ' table(s), ' + FormatFloat('0.0', (Now - t0) * 86400) + ' s).' + LineEnding +
                                     'Backup: ' + bkFile),
                               'Database character set update', mb_ok + mb_IconInformation)
      except
        on E : Exception do
        begin
          Result := False;
          if trQ.Active then
            trQ.Rollback;
          Application.MessageBox(PChar('Converting ' + db + ' stopped' + LineEnding + 'at table ' + tableName + ':' + LineEnding +
                                       E.Message + LineEnding + LineEnding +
                                       'The log keeps working; the remaining tables are converted the next time it is opened.' +
                                       LineEnding + 'Backup: ' + bkFile),
                                 'Database character set update', mb_ok + mb_IconError)
        end
      end
    finally
      Screen.Cursor := crDefault
    end
  finally
    tables.Free
  end
end;

function TdmData.LogExists(nr : Word) : Boolean;
begin
  if trmQ.Active then
    trmQ.Rollback;
  mQ.SQL.Text := 'select log_nr from cqrlog_common.log_list where log_nr = '+
                 IntToStr(nr);
  trmQ.StartTransaction;
  mQ.Open;
  Result := mQ.RecordCount > 0;
  mQ.Close;
  trmQ.Rollback
end;

procedure TdmData.EditDatabaseName(nr : Word; log_name : String);
begin
  mQ.Close;
  if trmQ.Active then
    trmQ.Rollback;
  mQ.SQL.Text := 'UPDATE cqrlog_common.log_list SET log_name = '+
                 QuotedStr(log_name) + ' where log_nr = '+IntToStr(nr);
  trmQ.StartTransaction;
  mQ.ExecSQL;
  trmQ.Commit;
  RefreshLogList(nr)
end;

procedure TdmData.RefreshLogList(nr : Word = 0);
begin
  qLogList.Close;
  if trLogList.Active then
    trLogList.Rollback;
  qLogList.SQL.Text := 'SELECT log_nr,log_name FROM cqrlog_common.log_list order by log_nr';
  trLogList.StartTransaction;
  qLogList.Open;
  if nr > 0 then
    qLogList.Locate('log_nr',nr,[])
end;

procedure TdmData.DeleteLogDatabase(nr : Word);
var
  db : String;
begin
  db := GetProperDBName(nr);

  mQ.Close;
  if trmQ.Active then
    trmQ.Rollback;
  mQ.SQL.Text := 'DROP DATABASE '+db;
  trmQ.StartTransaction;
  mQ.ExecSQL;
  mQ.SQL.Text := 'DELETE FROM cqrlog_common.log_list WHERE log_nr = '+IntToStr(nr);
  mQ.ExecSQL;
  trmQ.Commit;
  RefreshLogList()
end;

function TdmData.GetProperDBName(nr : Word) : String;
begin
  if (nr < 10) then
    Result := '00'+IntToStr(nr)
  else if (nr < 100) then
    Result := '0'+IntToStr(nr)
  else
    Result := IntToStr(nr);
  Result := 'cqrlog'+Result
end;

procedure TdmData.OpenDatabase(nr : Word);
var
  l : TStringList;
  i_title: Integer;
  S_title: String;
  NeedIgnoreLog, NeedIdxCsb, NeedRunSp, NeedSota : Boolean;
  iZoneIdx : Integer;
  NeedZoneIdx : Boolean;
begin
  //Must run BEFORE cqrini is freed: the confirmation dialog lets the event loop (timers of other forms) run.
  //Makes sure the shared and the opened log database can store all of UTF-8 (utf8mb4_bin); asks and backs up first.
  if not fCommonUtf8Checked then
  begin
    fCommonUtf8Checked := True;
    EnsureUtf8mb4('cqrlog_common')
  end;
  EnsureUtf8mb4(GetProperDBName(nr));

  fDBName := GetProperDBName(nr);
  InvalidateCountCache;     //another log (or the same one re-read): the header numbers are recomputed

  if trQ.Active then
    trQ.Rollback;
  Q.SQL.Text := 'use ' + fDBName;
  if fDebugLevel>=1 then Writeln(Q.SQL.Text);
  trQ.StartTransaction;
  Q.ExecSQL;
  trQ.Commit;

  if dmDXCluster.trQ.Active then
    dmDXCluster.trQ.Rollback;
  dmDXCluster.Q.Close;
  dmDXCluster.Q.SQL.Text := 'use ' + fDBName;
  if fDebugLevel>=1 then Writeln(dmDXCluster.Q.SQL.Text);
  dmDXCluster.trQ.StartTransaction;
  dmDXCluster.Q.ExecSQL;
  dmDXCluster.trQ.Commit;

  if dmLogUpload.trQ.Active then dmLogUpload.trQ.Rollback;
  dmLogUpload.Q.Close;
  dmLogUpload.Q.SQL.Text := 'use ' + fDBName;
  if fDebugLevel>=1 then Writeln(dmLogUpload.Q.SQL.Text);
  dmLogUpload.Q.ExecSQL;
  dmLogUpload.trQ.Commit;

  if trBandMapFil.Active then trBandMapFil.Rollback;
  qBandMapFil.Close;
  qBandMapFil.SQL.Text := 'use ' + fDBName;
  if fDebugLevel>=1 then Writeln(qBandMapFil.SQL.Text);
  qBandMapFil.ExecSQL;
  trBandMapFil.Commit;

  if trRbnMon.Active then trRbnMon.Rollback;
  qRbnMon.Close;
  qRbnMon.SQL.Text := 'use ' + fDBName;
  if (fDebugLevel>=1) then Writeln(qRbnMon.SQL.Text);
  trRbnMon.StartTransaction;
  qRbnMon.ExecSQL;
  trRbnMon.Commit;

  if trW.Active then trW.Rollback;
  W.Close;
  W.SQL.Text := 'use ' + fDBName;
  if (fDebugLevel>=1) then Writeln(W.SQL.Text);
  trW.StartTransaction;
  W.ExecSQL;
  trW.Commit;


  Q.SQL.Text := 'SELECT * FROM cqrlog_config';
  trQ.StartTransaction;
  l := TStringList.Create;
  try
    Q.Open;
    l.Text := Q.Fields[1].AsString;
    Q.Close;
    trQ.Rollback;

    //the old ini is dropped only once the new log answered (ok2cqr 1d2018c): a log that fails above (missing
    //database, ...) used to leave cqrini nil and every later open, even of a healthy log, ended in an access violation
    if Assigned(cqrini) then
    begin
      DeleteFile(cqrini.IniFileName);
      FreeAndNil(cqrini)
    end;
    l.SaveToFile(fHomeDir+IntToStr(nr)+'cqrlog.cfg')
  finally
    Q.Close;
    if trQ.Active then trQ.Rollback;
    l.Free
  end;

  cqrini := TMyIni.Create(fHomeDir+IntToStr(nr)+'cqrlog.cfg',fHomeDir+IntToStr(nr)+'local.cfg');
  cqrini.LoadLocalSectionsList;

  trQ.StartTransaction;
  Q.SQL.Text := 'truncate table dxcc_id';
  Q.ExecSQL;
  Q.SQL.Text := 'insert into '+fDBName+'.dxcc_id select id_dxcc_ref,adif,pref,name from cqrlog_common.dxcc_ref';
  Q.ExecSQL;
  Q.SQL.Text := 'insert into '+fDBName+'.dxcc_id (adif,dxcc_ref,country) values (0,'+QuotedStr('!')+','+
                QuotedStr('Unknown country')+')';
  Q.ExecSQL;
  trQ.Commit;

  trQ.StartTransaction;
  try
    Q.SQL.Text := 'select * from db_version';
    Q.Open;
    UpgradeMainDatabase(Q.Fields[0].AsInteger)
  finally
    Q.Close();
    trQ.Rollback
  end;

  // Logs created from the dData.lfm script before build (143)zk have no log_changes.ignorelog (the script lacked it
  // while new logs get db_version = cDB_MAIN_VER, so the "< 21" upgrade step never ran for them): add it when missing.
  try
    trQ.StartTransaction;
    try
      Q.SQL.Text := 'select count(*) from information_schema.columns where table_schema='+QuotedStr(fDBName)+
                    ' and table_name=''log_changes'' and column_name=''ignorelog''';
      Q.Open;
      NeedIgnoreLog := Q.Fields[0].AsInteger = 0;
      Q.Close
    finally
      trQ.Rollback
    end;
    if NeedIgnoreLog then
    begin
      trQ.StartTransaction;
      Q.SQL.Text := 'alter table log_changes add column if not exists ignorelog int(1) default 0';
      if fDebugLevel>=1 then Writeln(Q.SQL.Text);
      Q.ExecSQL;
      trQ.Commit
    end
  except
    on E : Exception do
    begin
      if trQ.Active then trQ.Rollback;
      Writeln('Could not check/add log_changes.ignorelog: ',E.Message)
    end
  end;

  // cqrlog_main.runsp (RUN / S&P of a contest QSO: 'R', 'S' or ''): added when missing, together with the views that list it.
  // No db_version step: the numbering of this fork and of upstream would collide.
  try
    trQ.StartTransaction;
    try
      Q.SQL.Text := 'select count(*) from information_schema.columns where table_schema='+QuotedStr(fDBName)+
                    ' and table_name=''cqrlog_main'' and column_name=''runsp''';
      Q.Open;
      NeedRunSp := Q.Fields[0].AsInteger = 0;
      Q.Close
    finally
      trQ.Rollback
    end;
    if NeedRunSp then
    begin
      trQ.StartTransaction;
      Q.SQL.Text := 'alter table cqrlog_main add column if not exists runsp varchar(1) default ''''';
      if fDebugLevel>=1 then Writeln(Q.SQL.Text);
      Q.ExecSQL;
      Q.SQL.Text := 'alter table cqrlog_main add column if not exists sota varchar(100) default ''''';   // the views list sota too
      Q.ExecSQL;
      Q.SQL.Text := 'drop view if exists view_cqrlog_main_by_callsign';
      Q.ExecSQL;
      Q.SQL.Text := 'drop view if exists view_cqrlog_main_by_qsodate';
      Q.ExecSQL;
      Q.SQL.Text := 'drop view if exists view_cqrlog_main_by_qsodate_asc';
      Q.ExecSQL;
      trQ.Commit;
      CreateViews
    end
  except
    on E : Exception do
    begin
      if trQ.Active then trQ.Rollback;
      Writeln('Could not check/add cqrlog_main.runsp: ',E.Message)
    end
  end;

  // cqrlog_main.sota (SOTA summit reference of the contacted station, e.g. JA/KN-020; ADIF SOTA_REF): added when missing,
  // together with the views that list it. No db_version step (same reason as runsp).
  try
    trQ.StartTransaction;
    try
      Q.SQL.Text := 'select count(*) from information_schema.columns where table_schema='+QuotedStr(fDBName)+
                    ' and table_name=''cqrlog_main'' and column_name=''sota''';
      Q.Open;
      NeedSota := Q.Fields[0].AsInteger = 0;
      Q.Close
    finally
      trQ.Rollback
    end;
    if NeedSota then
    begin
      trQ.StartTransaction;
      Q.SQL.Text := 'alter table cqrlog_main add column if not exists sota varchar(100) default ''''';
      if fDebugLevel>=1 then Writeln(Q.SQL.Text);
      Q.ExecSQL;
      Q.SQL.Text := 'drop view if exists view_cqrlog_main_by_callsign';
      Q.ExecSQL;
      Q.SQL.Text := 'drop view if exists view_cqrlog_main_by_qsodate';
      Q.ExecSQL;
      Q.SQL.Text := 'drop view if exists view_cqrlog_main_by_qsodate_asc';
      Q.ExecSQL;
      trQ.Commit;
      CreateViews
    end
  except
    on E : Exception do
    begin
      if trQ.Active then trQ.Rollback;
      Writeln('Could not check/add cqrlog_main.sota: ',E.Message)
    end
  end;

  // Composite index for the callsign + date + band look-ups (IsCallWorkedInContest, worked-before probes); same name as in
  // ok2cqr 3.x, added idempotently here instead of through a db_version step so the numbering of both lines stays apart.
  try
    trQ.StartTransaction;
    try
      Q.SQL.Text := 'select count(*) from information_schema.statistics where table_schema='+QuotedStr(fDBName)+
                    ' and table_name=''cqrlog_main'' and index_name=''callsign_qsodate_band''';
      Q.Open;
      NeedIdxCsb := Q.Fields[0].AsInteger = 0;
      Q.Close
    finally
      trQ.Rollback
    end;
    if NeedIdxCsb then
    begin
      trQ.StartTransaction;
      Q.SQL.Text := 'CREATE INDEX IF NOT EXISTS callsign_qsodate_band ON cqrlog_main(callsign,qsodate,band)';
      if fDebugLevel>=1 then Writeln(Q.SQL.Text);
      Q.ExecSQL;
      trQ.Commit
    end
  except
    on E : Exception do
    begin
      if trQ.Active then trQ.Rollback;
      Writeln('Could not check/add index callsign_qsodate_band: ',E.Message)
    end
  end;

  // Indexes for the IOTA / WAZ / ITU / contest status look-ups (see C_ZONE_IDX_NAMES); same idempotent information_schema check, no db_version step.
  for iZoneIdx := 0 to C_ZONE_IDX_COUNT-1 do
  try
    trQ.StartTransaction;
    try
      Q.SQL.Text := 'select count(*) from information_schema.statistics where table_schema='+QuotedStr(fDBName)+
                    ' and table_name=''cqrlog_main'' and index_name='+QuotedStr(C_ZONE_IDX_NAMES[iZoneIdx]);
      Q.Open;
      NeedZoneIdx := Q.Fields[0].AsInteger = 0;
      Q.Close
    finally
      trQ.Rollback
    end;
    if NeedZoneIdx then
    begin
      trQ.StartTransaction;
      Q.SQL.Text := 'CREATE INDEX IF NOT EXISTS '+C_ZONE_IDX_NAMES[iZoneIdx]+' ON cqrlog_main('+C_ZONE_IDX_COLS[iZoneIdx]+')';
      if fDebugLevel>=1 then Writeln(Q.SQL.Text);
      Q.ExecSQL;
      trQ.Commit
    end
  except
    on E : Exception do
    begin
      if trQ.Active then trQ.Rollback;
      Writeln('Could not check/add index ',C_ZONE_IDX_NAMES[iZoneIdx],': ',E.Message)
    end
  end;

  trQ.StartTransaction;
  try
    Q.SQL.Text := 'select * from cqrlog_common.db_version';
    Q.Open;
    UpgradeCommonDatabase(Q.Fields[0].AsInteger)
  finally
    Q.Close();
    trQ.Rollback
  end;

  dmUtils.TimeOffset     := cqrini.ReadFloat('Program','offset',0);
  //the offset compensated a wrong shadow (about -1.25 h); with the shadow
  //computed right (uSunPosition) an old value would move it off, so it is
  //cleared once (ok2cqr aa151dd)
  if not cqrini.ReadBool('Program','GraylineOffsetCleared',False) then
  begin
    cqrini.WriteFloat('Program','GraylineOffset',0);
    cqrini.WriteBool('Program','GraylineOffsetCleared',True)
  end;
  dmUtils.GrayLineOffset := cqrini.ReadFloat('Program','GraylineOffset',0);
  dmUtils.SysUTC         := cqrini.ReadBool('Program','SysUTC',True);

  //qCQRLOG.SQL.Text := GetMainSQL;
  //qCQRLOG.Open;
  fSortType := stDate;

  dmDXCC.LoadDXCCRefArray;
  dmDXCC.LoadAmbiguousArray;
  dmDXCC.LoadExceptionArray;

  dmDXCluster.LoadDXCCRefArray;
  dmDXCluster.LoadExceptionArray;

  dmUtils.LoadBandsSettings;

  frmTRXControl.cmbRig.ItemIndex:=cqrini.ReadInteger('TRX', 'RigInUse', 1);
  frmTRXControl.cmbRigCloseUp(nil);
  frmTRXControl.InitializeRig;
  frmRotControl.rbRotor1.Checked:= cqrini.ReadBool('ROT','Use1',True);
  frmRotControl.rbRotor2.Checked:= not(cqrini.ReadBool('ROT','Use1',True));
  frmRotControl.InicializeRot;

  OpenFreqMemories('');

  LoadClubsSettings;
  LoadZipSettings;

  LoadQSODateColorSettings;
  
//TThread.Synchronize(nil, @SyncGridTitles);
  TThread.Queue(nil, @SyncGridTitles);
  
end;

procedure TdmData.SaveConfigFile;
var
  l   : TStringList;
begin
  if trQ.Active then
    trQ.Rollback;
  Q.Close;
  cqrini.SaveToDisk;
  l := TStringList.Create;
  try
    l.LoadFromFile(cqrini.IniFileName);
    StoreConfigFile(fDBName, l.Text)
  finally
    l.Free
  end;
  if fDebugLevel>=1 then Writeln('Saving ini file to database')
end;

procedure TdmData.StoreConfigFile(const Db, Text : String);
var
  ins : Boolean;
begin
  Q.Close;
  if trQ.Active then
    trQ.Rollback;
  trQ.StartTransaction;
  try
    Q.SQL.Text := 'select count(*) from '+Db+'.cqrlog_config';
    Q.Open;
    ins := Q.Fields[0].AsInteger = 0;
    Q.Close;
    //an update alone changes nothing when the row is missing (ok2cqr #527)
    if ins then
      Q.SQL.Text := 'insert into '+Db+'.cqrlog_config (config_file) values(:cnf)'
    else
      Q.SQL.Text := 'update '+Db+'.cqrlog_config set config_file = :cnf';
    Q.Prepare;
    Q.Params[0].AsString := Text;
    if fDebugLevel>=1 then Writeln(Q.SQL.Text);
    Q.ExecSQL;
    trQ.Commit
  except
    Q.Close;
    if trQ.Active then
      trQ.Rollback;
    raise
  end;
  Q.Close
end;

procedure TdmData.CloseDatabases;
var
  i : Integer;
begin
  InvalidateWorkedCaches; //the RBN monitor's answers belong to the log that is closing
  SaveConfigFile;
  for i := 0 to ComponentCount-1 do
  begin
    if (Components[i] is TSQLQuery) then
    begin
      if (Components[i] as TSQLQuery).Name <> 'qLogList' then
        (Components[i] as TSQLQuery).Close
    end;
    if (Components[i] is TSQLTransaction) then
    begin
      if (Components[i] as TSQLTransaction).Name <> 'trLogList' then
        (Components[i] as TSQLTransaction).Rollback
    end
  end;
  for i := 0 to dmDXCluster.ComponentCount-1 do
  begin
    if (dmDXCluster.Components[i] is TSQLQuery) then
    begin
      (dmDXCluster.Components[i] as TSQLQuery).Close
    end;
    if (dmDXCluster.Components[i] is TSQLTransaction) then
    begin
      (dmDXCluster.Components[i] as TSQLTransaction).Rollback
    end
  end
end;

procedure TdmData.DeleteMySQLPidFile;
var
  res       : Byte;
  SearchRec : TSearchRec;
begin
  res := FindFirst(fHomeDir+'database/' + '*.pid', faAnyFile, SearchRec);
  while Res = 0 do
  begin
    if FileExists(fHomeDir+'database/' + SearchRec.Name) then
      DeleteFileUTF8(fHomeDir+'database/' + SearchRec.Name);
    Res := FindNext(SearchRec)
  end;
  FindClose(SearchRec)
end;

procedure TdmData.KillMySQL(const OnStart : Boolean = True);
var
  res       : Longint;
  SearchRec : TSearchRec;
  f         : TextFile;
  pid       : String = '';
  pidfile   : String = '';
  p         : TProcess;
begin
  res := FindFirst(fDataDir + '*.pid', faAnyFile, SearchRec);
  while Res = 0 do
  begin
    if fDebugLevel>=1 then Writeln(fDataDir + SearchRec.Name);
    if FileExists(fDataDir + SearchRec.Name) then
    begin
      pidfile := fDataDir + SearchRec.Name;
      AssignFile(f,pidfile);
      Reset(f);
      ReadLn(f,pid); //get process id from <computer-name.pid>
      pid := Trim(pid);
      CloseFile(f);
      break
    end;
    Res := FindNext(SearchRec)
  end;
  FindClose(SearchRec);

  if pid <> '' then
  begin
    p := TProcess.Create(nil);
    try
      p.Executable := 'kill';
      p.Parameters.Add(pid);
      if (dmData.DebugLevel>=1) or (fDebugLevel>=1) then Writeln('p.Executable: ',p.Executable,' Parameters: ',p.Parameters.Text);
      p.Execute;
      if OnStart then
        Sleep(3000);
      DeleteFileUTF8(pidfile);
      DeleteFileUTF8(fDataDir+'sock')
    finally
      p.Free
    end
  end
end;

procedure TdmData.PrepareDirectories;
begin
  //creting directory in $HOME/.config
  chdir(ExtractFilePath(ParamStr(0)));

  if not DirectoryExistsUTF8(fHomeDir) then
    CreateDirUTF8(fHomeDir);

  if not DirectoryExistsUTF8(fHomeDir+'database') then
    CreateDir(fHomeDir+'database');

  if not DirectoryExistsUTF8(fHomeDir+'members') then
    CreateDirUTF8(fHomeDir+'members');
  fMembersDir := fHomeDir+'members'+PathDelim;
  fGlobalMembersDir := ExpandFileNameUTF8('..'+PathDelim+'share'+PathDelim+'cqrlog'+
                       PathDelim+'members'+PathDelim);

  if DirectoryExistsUTF8(fHomeDir+'zipcodes') then
    fZipCodeDir := fHomeDir+'zipcodes'+PathDelim
  else
    fZipCodeDir := ExpandFileNameUTF8('..'+PathDelim+'share'+PathDelim+'cqrlog')+
                   PathDelim+'zipcodes'+PathDelim;

  if not DirectoryExistsUTF8(fHomeDir+'images') then
    CreateDirUTF8(fHomeDir+'images');

  fHelpDir := ExpandFileNameUTF8('..'+PathDelim+'share'+PathDelim+'cqrlog'+
              PathDelim+'help'+PathDelim);

  fShareDir := ExpandFileNameUTF8('..'+PathDelim+'share'+PathDelim+'cqrlog'+
               PathDelim);

  if not DirectoryExistsUTF8(fHomeDir + 'lotw') then
    CreateDirUTF8(fHomeDir + 'lotw');
  if not DirectoryExistsUTF8(fHomeDir + 'eQSL') then
    CreateDirUTF8(fHomeDir + 'eQSL');
  if not DirectoryExistsUTF8(fHomeDir + 'call_data') then
    CreateDirUTF8(fHomeDir + 'call_data');
  if not DirectoryExistsUTF8(fHomeDir+'dxcc_data') then
    CreateDirUTF8(fHomeDir+'dxcc_data');
  if not DirectoryExistsUTF8(fHomeDir+'ctyfiles') then
    CreateDirUTF8(fHomeDir+'ctyfiles');
  if not DirectoryExistsUTF8(fHomeDir+'xplanet') then
    CreateDirUTF8(fHomeDir+'xplanet');
  if not DirectoryExistsUTF8(fHomeDir+'voice_keyer') then
    CreateDirUTF8(fHomeDir+'voice_keyer');
  if not DirectoryExistsUTF8(fHomeDir+'dok_data') then
    CreateDirUTF8(fHomeDir+'dok_data')
end;

procedure TdmData.PrepareCtyData;
var
  s,d : String;
begin
  s := ExpandFileNameUTF8('..'+PathDelim+'share'+PathDelim+'cqrlog'+PathDelim+'ctyfiles'+PathDelim);
  d := fHomeDir+'ctyfiles'+PathDelim;

  if not FileExistsUTF8(fHomeDir+'ctyfiles'+PathDelim+'AreaOK1RR.tbl') then
  begin
    if fDebugLevel>=1 then
    begin
      Writeln('');
      Writeln('Ctyfiles dir: ',ExpandFileNameUTF8(s));
      Writeln('Local ctyfiles dir: ',d)
    end;

    CopyFile(s+'AreaOK1RR.tbl',d+'AreaOK1RR.tbl',True);
    CopyFile(s+'CallResolution.tbl',d+'CallResolution.tbl',True);
    CopyFile(s+'Country.tab',d+'Country.tab',True);
    CopyFile(s+'CountryDel.tab',d+'CountryDel.tab',True);
    CopyFile(s+'Ambiguous.tbl',d+'Ambiguous.tbl',True);
    CopyFile(s+'Exceptions.tab',d+'Exceptions.tab',True);
    CopyFile(s+'iota.tbl',d+'iota.tbl',True);
    CopyFile(s+'qslmgr.csv',d+'qslmgr.csv',True)
  end;

  //us states
  if not FileExistsUTF8(d+'us_states.tab') then
    CopyFile(s+'us_states.tab',d+'us_states.tab');

  if not FileExistsUTF8(fHomeDir+'lotw1.txt') then
    CopyFile(s+'lotw1.txt',fHomeDir+'lotw1.txt',True);
  if not FileExistsUTF8(fHomeDir+'eqsl.txt') then
    CopyFile(s+'eqsl.txt',fHomeDir+'eqsl.txt',True);
  if not FileExistsUTF8(fHomeDir+'MASTER.SCP') then
    CopyFile(s+'MASTER.SCP',fHomeDir+'MASTER.SCP',True);

  if not FileExistsUTF8(fHomeDir+'sat_name.tab') then
    CopyFile(s+'sat_name.tab', fHomeDir+'sat_name.tab');
  if not FileExistsUTF8(fHomeDir+'prop_mode.tab') then
    CopyFile(s+'prop_mode.tab', fHomeDir+'prop_mode.tab')
end;

procedure TdmData.PrepareDXCCData;
var
  l,ll : TStringList;
begin
  if FileExistsUTF8(fHomeDir+'dxcc_data'+PathDelim+'country.tab') then
    exit;
  l  := TStringList.Create;
  ll := TStringList.Create;
  try
    l.Clear;
    ll.Clear;
    ll.LoadFromFile(fHomeDir+'ctyfiles'+PathDelim+'Country.tab');
    l.AddStrings(ll);
    ll.LoadFromFile(fHomeDir+'ctyfiles'+PathDelim+'CallResolution.tbl');
    l.AddStrings(ll);
    ll.LoadFromFile(fHomeDir+'ctyfiles'+PathDelim+'AreaOK1RR.tbl');
    l.AddStrings(ll);
    l.SaveToFile(fHomeDir+'dxcc_data'+PathDelim+'country.tab');
    CopyFile(fHomeDir+'ctyfiles'+PathDelim+'CountryDel.tab',
             fHomeDir+'dxcc_data'+PathDelim+'country_del.tab');
    CopyFile(fHomeDir+'ctyfiles'+PathDelim+'Exceptions.tab',
             fHomeDir+'dxcc_data'+PathDelim+'exceptions.tab');
    CopyFile(fHomeDir+'ctyfiles'+PathDelim+'Ambiguous.tbl',
             fHomeDir+'dxcc_data'+PathDelim+'ambiguous.tab')
  finally
    l.Free;
    ll.Free
  end
end;

procedure TdmData.PrepareXplanetDir;
var
  s,d : String;
begin
  s := ExpandFileNameUTF8('..'+PathDelim+'share'+PathDelim+'cqrlog'+PathDelim+'xplanet'+PathDelim);
  d := fHomeDir+'xplanet'+PathDelim;
  if not FileExistsUTF8(d+'geoconfig') then
    CopyFile(s+'geoconfig',d+'geoconfig')
end;

procedure TdmData.PrepareVoice_keyerDir;
var
  s,d : String;
begin
  s := ExpandFileNameUTF8('..'+PathDelim+'share'+PathDelim+'cqrlog'+PathDelim+'voice_keyer'+PathDelim);
  d := fHomeDir+'voice_keyer'+PathDelim;
  if not FileExistsUTF8(d+'voice_keyer.sh') then
    CopyFile(s+'voice_keyer.sh',d+'voice_keyer.sh')
end;

function TdmData.FindLib(const Path,LibName : String) : String;
var
  l : TStringList;
begin
  l:= FindAllFiles(Path, LibName, False);
  if (l.Count=0) then
  begin
    Result := ''
  end
  else begin
    Result := l.Strings[0]
  end;
  {
  res := FindFirst(Path + LibName, faAnyFile, SearchRec);
  try
    while Res = 0 do
    begin
      Writeln(Path + SearchRec.Name);
      if FileExistsUTF8(Path + SearchRec.Name) then
      begin
        Result := (Path + SearchRec.Name);
        Break
      end;
      Res := FindNext(SearchRec)
    end
  finally
    FindClose(SearchRec)
  end
 end; }
end;

procedure TdmData.DataModuleCreate(Sender: TObject);
var
  lib    : String;
  i      : Integer;
  c      : TConnectionName;
  MySQLVer : String;
  param    : String;
  AProcess: TProcess;
  AStringList: TStringList;

begin
  cqrini       := nil;
  IsSFilter    := False;
  fDLLSSLName  := '';
  fDLLUtilName := '';
  MySqlLocalRunning :=false;

  FIsCallInLogRCache   := TLastQsoCache.Create;
  FIsCallInLogRCalls   := TIsCallInLogRCache.Create;
  FRbnMonDXCCInfoCache := TRbnMonDXCCInfoCache.Create;
  FRbnWorked           := TRbnWorkedIndex.Create;
  FIsCallWorkedInContestCache := TIsCallInLogRCache.Create;

  fDebugLevel := GetDebugLevel;

  Writeln('**** DEBUG LEVEL ',fDebugLevel,' ****');
  if fDebugLevel=0 then
   Begin
    Writeln('**** CHANGE WITH --debug=NR PARAMETER ****');
    Writeln('*** Parameter -h or --help for details ***');
   end;
  Writeln('');

  Writeln('OS:');
  AProcess := TProcess.Create(nil);
  AStringList := TStringList.Create;
  Try
  AProcess.Executable := 'cat';
  AProcess.Parameters.Add('/proc/version');
  AProcess.Options := AProcess.Options + [poWaitOnExit, poUsePipes];
  AProcess.Execute;
  AStringList.LoadFromStream(AProcess.Output);
  for i:=0 to pred(AStringList.Count) do
    writeln(AStringList[i]);
  except
    writeln('Could not get Linux version! [tried: cat /proc/version]');
  end;
  AStringList.Free;
  AProcess.Free;

  if fDebugLevel>0 then
  begin
    Writeln('SSL libraries:');
    Writeln('   ',DLLSSLName);
    Writeln('   ',DLLUtilName)
  end;

  CreateDBConnections;

  MainCon.KeepConnection := True;  //OH1KH 2025-01 that is set at connection creation already -> TdmData.getNewMySQLConnectionObject!!
  MainCon.Transaction := trmQ;

  //Transactions first, queries second (ok2cqr 98a0e5b). SetDatabase of a query whose own transaction is not on MainCon
  //yet replaces that transaction by MainCon.Transaction (trmQ): every query declared in dData.lfm before its transaction
  //ran on the shared trmQ, so an unrelated trmQ commit/rollback closed it (CreateViews on each upgrade closed
  //qLogList, then File -> Open failed with "index out of bounds") and its own Start/Commit never took effect
  for i:=0 to ComponentCount-1 do
    if Components[i] is TSQLTransaction then
      (Components[i] as TSQLTransaction).DataBase := MainCon;
  for i:=0 to ComponentCount-1 do
    if Components[i] is TSQLQuery then
      (Components[i] as TSQLQuery).DataBase := MainCon;

  //special connections for thread
  BandMapCon.Transaction    := trBandMapFil;
  qBandMapFil.Transaction   := trBandMapFil;
  qBandMapFil.DataBase      := BandMapCon;
  trBandMapFil.DataBase     := BandMapCon;
  // The transaction must get its connection BEFORE the query does, and the query's Transaction is set explicitly:
  // assigning QCallInLogB.DataBase while trQCallInLogB still belonged to MainCon dropped the query's Transaction and
  // fell back to BandMapCon's default (trBandMapFil), which is never ended. IsCallWorkedInContest/IsCallInLogB then
  // read inside one endless REPEATABLE READ transaction: QSOs saved after the first Band Map check were invisible.
  trQCallInLogB.DataBase    := BandMapCon;
  QCallInLogB.DataBase      := BandMapCon;
  QCallInLogB.Transaction   := trQCallInLogB;

  RbnMonCon.Transaction    := trRbnMon;
  qRbnMon.Transaction      := trRbnMon;
  qRbnMon.DataBase         := RbnMonCon;
  trRbnMon.DataBase        := RbnMonCon;
  trQCallInLogR.DataBase   := RbnMonCon;   //transaction first, then the query + explicit Transaction (see QCallInLogB above)
  QCallInLogR.DataBase     := RbnMonCon;
  QCallInLogR.Transaction  := trQCallInLogR;

  //same order as above: each transaction gets WGMWCon first, then its query + explicit Transaction (W1, Qstate and CQ
  //used to fall back to WGMWCon's default trW here)
  WGMWCon.Transaction      := trW;
  trW.DataBase             := WGMWCon;
  W.DataBase               := WGMWCon;
  W.Transaction            := trW;
  trW1.DataBase            := WGMWCon;
  W1.DataBase              := WGMWCon;
  W1.Transaction           := trW1;
  trQstate.DataBase        := WGMWCon;
  Qstate.DataBase          := WGMWCon;
  Qstate.Transaction       := trQstate;
  trCQ.DataBase            := WGMWCon;
  CQ.DataBase              := WGMWCon;
  CQ.Transaction           := trCQ;

  UpStatCon.Transaction    := trUpStat;
  UpStat.Transaction       := trUpStat;
  UpStat.DataBase          := UpStatCon;

  FormatSettings.ShortDateFormat := 'yyyy-mm-dd';

  reg := TRegExpr.Create;
  fVersionString := cVERSION;
  fOrderBy := 'qsodate,time_on';

  fHomeDir    := GetAppConfigDir(False);
  fDataDir    := fHomeDir+'database/';
  fUsrHomeDir := copy(fHomeDir,1,Pos('.config',fHomeDir)-1);

  PrepareDirectories;
  PrepareCtyData;
  PrepareDXCCData;
  PrepareXplanetDir;
  PrepareVoice_keyerDir;
  LoadLoTWCalls;
  LoadeQSLCalls;
  LoadMasterSCP;

  cqrini := TMyIni.Create(fHomeDir+'cqrlog.cfg',fHomeDir+'local.cfg');

  //Mysql still may be running, so we must close it first
  KillMySQL;

  if fDebugLevel>=1 then
  begin
    Writeln('*');
    Writeln('User home directory:    ',fUsrHomeDir);
    Writeln('Program home directory: ',fHomeDir);
    Writeln('Data directory:         ',fDataDir);
    Writeln('Memebers directory:     ',fMembersDir);
    Writeln('ZIP code directory:     ',fZipCodeDir);
    Writeln('Binary dir:             ',ExtractFilePath(Paramstr(0)));
    Writeln('Share dir:              ',fShareDir);
    Writeln('*')
  end;

  tmrDBPing.Interval := CDB_PING_INT*1000;
  tmrDBPing.Enabled  := True;
end;

procedure TdmData.DataModuleDestroy(Sender: TObject);
begin
  FreeAndNil(FIsCallInLogRCache);
  FreeAndNil(FIsCallInLogRCalls);
  FreeAndNil(FIsCallWorkedInContestCache);
  FreeAndNil(FRbnMonDXCCInfoCache);
  FreeAndNil(FRbnWorked);
  DeleteOldConfigFiles;
  if dmData.DebugLevel>=1 then Writeln('Closing dData');
  qCQRLOG.Close;
  reg.Free;
  DeleteFile(dmData.HomeDir + 'xplanet'+PathDelim+'marker');
  LogUploadCon.Connected:=False;
  RbnMonCon.Connected:=False;
  WGMWCon.Connected:=False;
  UpStatCon.Connected:=False;
  BandMapCon.Connected := False;
  MainCon.Connected := False;
  KillMySQL(False);
  // LCL does not clear the global reference on destroy: make Assigned(dmData) reliable
  OnUserListsLoaded := nil;
  if dmData = Self then
    dmData := nil
end;

procedure TdmData.Q1BeforeOpen(DataSet: TDataSet);
begin
  if fDebugLevel >=1 then Writeln(Q1.SQL.Text)
end;

procedure TdmData.Q2BeforeOpen(DataSet: TDataSet);
begin
   if fDebugLevel >=1 then Writeln(Q2.SQL.Text)
end;

procedure TdmData.qBandsBeforeOpen(DataSet: TDataSet);
begin
  if fDebugLevel>=1 then Writeln(qBands.SQL.Text)
end;

procedure TdmData.QBeforeOpen(DataSet: TDataSet);
begin
  if fDebugLevel >=1 then Writeln(Q.SQL.Text)
end;

procedure TdmData.mQBeforeOpen(DataSet: TDataSet);
begin
  if fDebugLevel>=1 then Writeln(mQ.SQL.Text)
end;

procedure TdmData.qCQRLOGBeforeOpen(DataSet: TDataSet);
begin
  if fDebugLevel>=1 then Writeln(qCQRLOG.SQL.Text)
end;

procedure TdmData.qLogListBeforeOpen(DataSet: TDataSet);
begin
  if fDebugLevel>=1 then Writeln(qLogList.SQL.Text)
end;

procedure TdmData.qLongNoteBeforeOpen(DataSet: TDataSet);
begin
  if fDebugLevel >=1 then Writeln(qLongNote.SQL.Text)
end;
procedure TdmData.W1BeforeOpen(DataSet: TDataSet);
begin
   if fDebugLevel >=1 then Writeln(W1.SQL.Text)
end;
procedure TdmData.WBeforeOpen(DataSet: TDataSet);
begin
   if fDebugLevel >=1 then Writeln(W.SQL.Text)
end;

procedure TdmData.scLogException(Sender: TObject; Statement: TStrings;
  TheException: Exception; var Continue: boolean);
begin
  {
  Writeln('Statement:',Statement.Text);
  Writeln('Exception:',TheException.Message);
  Continue := False
  }
end;

procedure TdmData.scViewsException(Sender: TObject; Statement: TStrings;
  TheException: Exception; var Continue: boolean);
begin
  {
  Writeln('Statement:',Statement.Text);
  Writeln('Exception:',TheException.Message);
  Continue := False
  }
end;

procedure TdmData.tmrDBPingTimer(Sender: TObject);

begin
  mysql_ping(MainCon.Handle);
  mysql_ping(BandMapCon.Handle);
  mysql_ping(RbnMonCon.Handle);
  //not while an upload thread uses this connection (libmysql handles are not thread-safe)
  if not (Assigned(frmLogUploadStatus) and frmLogUploadStatus.thRunning) then
    mysql_ping(LogUploadCon.Handle);
  mysql_ping(dbDXC.Handle);
  mysql_ping(WGMWCon.Handle);
  mysql_ping(UpStatCon.Handle);
end;


procedure TdmData.SaveQSO(date : TDateTime; time_on,time_off,call : String; freq : Currency;mode,rst_s,
                 rst_r, stn_name,qth,qsl_s,qsl_r,qsl_via,iota,pwr : String; itu,waz : Integer;
                 loc, my_loc,county,award,pota,sota,remarks : String; adif : Integer;
                 idcall,state,dok,cont : String; qso_dxcc : Boolean; profile : Integer;
                 nclub1,nclub2,nclub3,nclub4,nclub5, PropMode, Satellite : String;
                 RxFreq : Currency;srx : String;stx : String;srx_string : String;stx_string : String;
                 contestname : String; runsp : String; Op : String);
var
  qsodate : String;
  band    : String;
  changed : Integer;
  sWAZ, sITU : String;
  rx_freq : String;
begin
  Q.Close;
  if dmData.trQ.Active then
    dmData.trQ.Rollback;
  band := dmUtils.GetBandFromFreq(CurrToStr(freq));
  if qso_dxcc then
    changed := 1
  else
    changed := 0;
  sWAZ := IntToStr(waz);
  sITU := IntToStr(itu);
  if waz = 0 then
    sWAZ := 'null';
  if itu = 0 then
    sITU := 'null';
  rx_freq := FloatToStr(RxFreq);
  if (rx_freq = '0') then
    rx_freq := 'null';
  trQ.StartTransaction;
  qsodate := (FormatDateTime('YYYY-MM-DD',date));
  Q.SQL.Text :=  'insert into cqrlog_main (qsodate,time_on,time_off,callsign,freq,mode,'+
                 'rst_s,rst_r,name,qth,qsl_s,qsl_r,qsl_via,iota,pwr,itu,waz,loc,my_loc,'+
                 'county,award,pota,sota,remarks,adif,idcall,state,qso_dxcc,band,profile,cont,club_nr1,'+
                 'club_nr2,club_nr3,club_nr4,club_nr5, prop_mode, satellite, rxfreq, srx, stx,'+
                 'srx_string, stx_string, contestname, runsp, dok, operator) values('+QuotedSqlStr(qsodate) +
                 ','+QuotedSqlStr(time_on)+','+QuotedSqlStr(time_off)+
                 ','+QuotedSqlStr(call)+','+FloatToStr(freq)+
                 ','+QuotedSqlStr(mode)+','+QuotedSqlStr(rst_s)+
                 ','+QuotedSqlStr(rst_r)+','+QuotedSqlStr(trim(stn_name))+
                 ','+QuotedSqlStr(trim(qth))+','+QuotedSqlStr(qsl_s)+
                 ','+QuotedSqlStr(qsl_r)+','+QuotedSqlStr(qsl_via)+
                 ','+QuotedSqlStr(iota)+','+QuotedSqlStr(pwr)+
                 ','+sITU+','+sWAZ+
                    //here we make final check that for now on locator writing format is by std in database
                 ','+QuotedSqlStr(dmUtils.StdFormatLocator(loc))+','+QuotedSqlStr(dmUtils.StdFormatLocator(my_loc))+
                 ','+QuotedSqlStr(trim(county))+',' + QuotedSqlStr(trim(award)) + ',' + QuotedSqlStr(trim(pota)) + ',' + QuotedSqlStr(trim(sota)) + ','+QuotedSqlStr(trim(remarks))+
                 ','+IntToStr(adif)+','+ QuotedSqlStr(idcall) + ','+ QuotedSqlStr(state) +','+IntToStr(changed)+
                 ','+QuotedSqlStr(band)+','+ IntToStr(profile) +','+QuotedSqlStr(cont)+
                 ','+QuotedSqlStr(nclub1)+','+QuotedSqlStr(nclub2)+','+QuotedSqlStr(nclub3)+
                 ','+QuotedSqlStr(nclub4)+','+QuotedSqlStr(nclub5)+','+QuotedSqlStr(PropMode)+','+QuotedSqlStr(Satellite)+','+rx_freq+
                 ','+QuotedSqlStr(srx)+','+QuotedSqlStr(stx)+','+QuotedSqlStr(srx_string)+','+QuotedSqlStr(stx_string)+','+QuotedSqlStr(contestname)+
                 ','+QuotedSqlStr(runsp)+','+QuotedSqlStr(dok);
  if (Op <> '') then
     Q.SQL.Text := Q.SQL.Text+','+QuotedSqlStr(Op)+')'
  else
     Q.SQL.Text := Q.SQL.Text+', NULL)';
  if fDebugLevel >=1 then
    Writeln(Q.SQL.Text);
  Q.ExecSQL;
  trQ.Commit;
  NoteQsoAdded(call, band, mode, adif, qsl_r = 'Q', contestname); // new QSO may change IsCallInLogR/RbnMonDXCCInfo results (+ contest worked cache)
  dmDXCluster.ClearDXCCInfoCache;
  if Assigned(frmBandMap) and (frmContest <> nil) and frmContest.Showing
     and frmContest.QsoCountsForStar(contestname, date) then
    frmBandMap.MarkCallWorkedInContest(call, band, mode, frmContest.chkDupeBand.Checked, frmContest.chkDupeMode.Checked);
end;

procedure TdmData.EditQSO(date : TDateTime; time_on,time_off,call : String; freq : Currency;mode,rst_s,
                 rst_r, stn_name,qth,qsl_s,qsl_r,qsl_via,iota,pwr : String; itu,waz : Integer;
                 loc, my_loc,county,award,pota,sota,remarks : String; adif : Word; idcall,state,dok,cont : String;
                 qso_dxcc : Boolean; profile : Integer; PropMode, Satellite : String;
                 RxFreq : Currency; idx : LongInt;srx : String;stx : String;srx_string : String;stx_string : String;
                 contestname : String; runsp : String; Op : String);
var
  qsodate : String;
  band    : String;
  changed : Integer;
  sWAZ, sITU : String;
  rx_freq : String;
  QRbefore : String;
begin
  Q.Close;
  if trQ.Active then trQ.Rollback;

  {
  OH1KH fix:
   Check first if old qsl_r has been "" or "!"
   and if it is now something else ("Q") user has edited qsl received
   Then we need to add also qslr_date here.

   It does not happen here but if it is done via QSOlist/Group edit
   the date is added as should
  }
  Q.SQL.Text := 'select qsl_r, current_date from cqrlog_main where id_cqrlog_main = ' + IntToStr(idx);
  trQ.StartTransaction;
  Q.Open;
  QRbefore:=Q.Fields[0].AsString;
  Q.Close;
  if trQ.Active then trQ.Rollback;
  if (((QRbefore='') or (QRbefore='!')) and (qsl_r='Q')) then
     Begin
      // 【バグ修正】WHERE句が欠落しており、全QSOのqslr_dateが書き換わっていた
      Q.SQL.Text :='UPDATE cqrlog_main set qslr_date=current_date where id_cqrlog_main = ' + IntToStr(idx);
      trQ.StartTransaction;
      Q.ExecSQL;
      trQ.Commit;
      Q.Close;
     end;


  if trQ.Active then trQ.Rollback;
  band  := dmUtils.GetBandFromFreq(CurrToStr(freq));
  state := copy(state,1,4);
  if qso_dxcc then
    changed := 1
  else
    changed := 0;
  sWAZ := IntToStr(waz);
  sITU := IntToStr(itu);
  if waz = 0 then
    sWAZ := 'null';
  if itu = 0 then
    sITU := 'null';
  rx_freq := FloatToStr(RxFreq);
  if (rx_freq = '0') then
    rx_freq := 'null';

  dok  := UpperCase(copy(dok,1,12));
  cont := UpperCase(copy(cont,1,2));
  qth  := UTF8Copy(qth,1,60);
  qsodate := (FormatDateTime('YYYY-MM-DD',date));
  Q.SQL.Text := 'UPDATE cqrlog_main set qsodate = '+ QuotedSqlStr(qsodate) +', time_on = '+QuotedSqlStr(time_on) +
           ', time_off = ' + QuotedSqlStr(time_off) + ', callsign = '+QuotedSqlStr(call) +
           ', freq = ' + FloatToStr(freq) + ', mode = ' + QuotedSqlStr(mode) +
           ', rst_s = ' + QuotedSqlStr(rst_s) + ', rst_r = ' + QuotedSqlStr(rst_r)+ ', qsl_s = '+QuotedSqlStr(qsl_s)+
           ', qsl_r =' + QuotedSqlStr(qsl_r) + ', qsl_via = ' + QuotedSqlStr(qsl_via) + ', iota = ' + QuotedSqlStr(iota)+
           ', pwr = ' + QuotedSqlStr(pwr) + ', waz = ' + sWAZ +
           ', itu = ' + sITU + ', loc = ' + QuotedSqlStr(loc) +
           ', my_loc = ' + QuotedSqlStr(my_loc) + ', county = ' + QuotedSqlStr(county) +
           ', remarks = ' + QuotedSqlStr(Trim(remarks)) + ', adif = ' + IntToStr(adif) +
           ', qso_dxcc = '+ IntToStr(changed) + ', name = ' +QuotedSqlStr(Trim(stn_name)) +
           ', qth = ' + QuotedSqlStr(Trim(qth)) + ', award = ' + QuotedSqlStr(award) + ', pota = ' + QuotedSqlStr(Trim(pota)) + ', sota = ' + QuotedSqlStr(Trim(sota)) +', band = ' + QuotedSqlStr(band) +
           ', profile = ' + IntToStr(profile) + ', idcall = ' + QuotedSqlStr(idcall) + ', state=' + QuotedSqlStr(state) +
           ', cont = ' + QuotedSqlStr(cont)+ ', prop_mode = ' + QuotedSqlStr(PropMode) + ', satellite = ' + QuotedSqlStr(Satellite)+
           ', rxfreq = ' + rx_freq + ', stx = ' + QuotedSqlStr(stx)+ ', stx_string = ' + QuotedSqlStr(stx_string) + ', srx = ' + QuotedSqlStr(srx)+
           ', srx_string = ' + QuotedSqlStr(srx_string) + ', contestname = ' + QuotedSqlStr(contestname) + ', runsp = ' + QuotedSqlStr(runsp) + ', dok = ' + QuotedSqlStr(dok);
  if (Op <> '') then
    Q.SQL.Text := Q.SQL.Text+', operator = ' + QuotedSqlStr(Op)
  else
    Q.SQL.Text := Q.SQL.Text+', operator = NULL';
  Q.SQL.Text := Q.SQL.Text+' where id_cqrlog_main = ' + IntToStr(idx);
  if fDebugLevel >=1 then
    Writeln(Q.SQL.Text);
  trQ.StartTransaction;
  Q.ExecSQL;
  trQ.Commit;
  Q.Close;
  InvalidateWorkedCaches; // 20260820: edited QSO may change IsCallInLogR/RbnMonDXCCInfo results (+ contest worked cache)
  dmDXCluster.ClearDXCCInfoCache;
  if Assigned(frmBandMap) and (frmContest <> nil) and frmContest.Showing
     and frmContest.QsoCountsForStar(contestname, date) then
    frmBandMap.MarkCallWorkedInContest(call, band, mode, frmContest.chkDupeBand.Checked, frmContest.chkDupeMode.Checked);
end;

procedure TdmData.SaveComment(call,text : String);
const
  C_SEL = 'select id_notes from notes where callsign = %s limit 1';
  C_DEL = 'delete from notes where callsign = %s';
  C_INS = 'insert into notes (callsign, longremarks) values (%s, %s)';
  C_UPD = 'update notes set longremarks = %s where callsign = %s';
begin
  text := UTF8Copy(Trim(text),1,256);   //notes.longremarks is varchar(256) characters; TMemo.MaxLength is not enforced on Qt6
  if fDebugLevel >=1 then Writeln('Note:',text);
  qComment.Close;
  if trComment.Active then trComment.Rollback;

  try try
    trComment.StartTransaction;
    qComment.SQL.Text := Format(C_SEL, [QuotedStr(call)]);
    qComment.Open;

    if (text = '') and (qComment.Fields[0].IsNull) then
      exit; //nothing to save

    if (text = '') and (not qComment.Fields[0].IsNull) then
    begin                //user deleted the note
      qComment.Close;
      qComment.SQL.Text := Format(C_DEL, [QuotedStr(call)]);
      qComment.ExecSQL;
      exit
    end;

    if qComment.Fields[0].IsNull then
    begin
      qComment.Close;
      qComment.SQL.Text := Format(C_INS, [QuotedSqlStr(call), QuotedSqlStr(text)]);
      qComment.ExecSQL
    end
    else begin
      qComment.Close;
      qComment.SQL.Text := Format(C_UPD, [QuotedSqlStr(text), QuotedSqlStr(call)]);
      qComment.ExecSQL
    end
  except
    on E : Exception do
    begin
      ShowMessage('Error saving comment to QSO.'+LineEnding+E.Message);
      trComment.Rollback
    end
  end
  finally
    if trComment.Active then
      trComment.Commit;
    qComment.Close
  end
end;

function TdmData.GetComment(call : String) : String;
begin
  qComment.Close;
  trComment.StartTransaction;
  qComment.SQL.Text := 'SELECT longremarks FROM notes WHERE callsign = ' + QuotedStr(call);
  qComment.Open;
  Result := qComment.Fields[0].AsString;
  qComment.Close;
  trComment.Rollback
end;

procedure TdmData.DeleteComment(id : Integer);
const
  C_DEL = 'delete from notes where id_notes = %d';

begin
  qComment.Close;
  if trComment.Active then
    trComment.Rollback;

  trComment.StartTransaction;
  try try
    qComment.SQL.Text := Format(C_DEL,[id]);
    qComment.ExecSQL
  except
    on E : Exception do
    begin
      Writeln(E.Message);
      trComment.Rollback
    end
  end
  finally
    if trComment.Active then
      trComment.Commit
  end
end;

function TdmData.CallNoteExists(Callsign : String) : Boolean;
const
  C_SEL = 'select id_notes from notes where callsign=%s';
begin
  Result := False;
  if dmData.trQ.Active then
    dmData.trQ.Rollback;
  dmData.trQ.StartTransaction;
  try
    dmData.Q.SQL.Text := Format(C_SEL,[QuotedStr(Callsign)]);
    dmData.Q.Open;
    Result := dmData.Q.RecordCount > 0
  finally
    dmData.Q.Close;
    dmData.trQ.Rollback
  end
end;

procedure TdmData.PrepareImport;
var
  i : Integer;
begin
  if dmData.trQ.Active then
    dmData.trQ.Rollback;
  dmData.trQ.StartTransaction;
  dmData.Q.SQL.Text := 'DROP INDEX main_index ON cqrlog_main';
  dmData.Q.ExecSQL;
  dmData.Q.SQL.Text := 'DROP INDEX callsign ON cqrlog_main;';
  dmData.Q.ExecSQL;
  dmData.Q.SQL.Text := 'DROP INDEX name ON cqrlog_main;';
  dmData.Q.ExecSQL;
  dmData.Q.SQL.Text := 'DROP INDEX qth ON cqrlog_main;';
  dmData.Q.ExecSQL;
  dmData.Q.SQL.Text := 'DROP INDEX adif ON cqrlog_main;';
  dmData.Q.ExecSQL;
  dmData.Q.SQL.Text := 'DROP INDEX idcall ON cqrlog_main';
  dmData.Q.ExecSQL;
  dmData.Q.SQL.Text := 'DROP INDEX band ON cqrlog_main';
  dmData.Q.ExecSQL;
  dmData.Q.SQL.Text := 'DROP INDEX IF EXISTS callsign_qsodate_band ON cqrlog_main';
  dmData.Q.ExecSQL;
  for i := 0 to C_ZONE_IDX_COUNT-1 do
  begin
    dmData.Q.SQL.Text := 'DROP INDEX IF EXISTS ' + C_ZONE_IDX_NAMES[i] + ' ON cqrlog_main';
    dmData.Q.ExecSQL
  end;
  {
  dmData.Q.SQL.Text := 'DROP INDEX club_nr1 ON cqrlog_main';
  dmData.Q.ExecSQL;
  dmData.Q.SQL.Text := 'DROP INDEX club_nr2 ON cqrlog_main';
  dmData.Q.ExecSQL;
  dmData.Q.SQL.Text := 'DROP INDEX club_nr3 ON cqrlog_main';
  dmData.Q.ExecSQL;
  dmData.Q.SQL.Text := 'DROP INDEX club_nr4 ON cqrlog_main';
  dmData.Q.ExecSQL;
  dmData.Q.SQL.Text := 'DROP INDEX club_nr5 ON cqrlog_main';
  dmData.Q.ExecSQL;
  }
  dmData.trQ.Commit
end;

procedure TdmData.DoAfterImport;
var
  i : Integer;
begin
  InvalidateWorkedCaches;
  if dmData.trQ.Active then
    dmData.trQ.Rollback;
  dmData.trQ.StartTransaction;
  dmData.Q.SQL.Text := 'CREATE INDEX main_index ON cqrlog_main(qsodate DESC,time_on DESC);';
  dmData.Q.ExecSQL;
  dmData.Q.SQL.Text := 'CREATE INDEX callsign ON cqrlog_main(callsign);';
  dmData.Q.ExecSQL;
  dmData.Q.SQL.Text := 'CREATE INDEX name ON cqrlog_main(name);';
  dmData.Q.ExecSQL;
  dmData.Q.SQL.Text := 'CREATE INDEX qth ON cqrlog_main(QTH);';
  dmData.Q.ExecSQL;
  dmData.Q.SQL.Text := 'CREATE INDEX adif ON cqrlog_main(adif);';
  dmData.Q.ExecSQL;
  dmData.Q.SQL.Text := 'CREATE INDEX idcall ON cqrlog_main(idcall);';
  dmData.Q.ExecSQL;
  dmData.Q.SQL.Text := 'CREATE INDEX band ON cqrlog_main(band);';
  dmData.Q.ExecSQL;
  dmData.Q.SQL.Text := 'CREATE INDEX IF NOT EXISTS callsign_qsodate_band ON cqrlog_main(callsign,qsodate,band);';
  dmData.Q.ExecSQL;
  for i := 0 to C_ZONE_IDX_COUNT-1 do
  begin
    dmData.Q.SQL.Text := 'CREATE INDEX IF NOT EXISTS ' + C_ZONE_IDX_NAMES[i] + ' ON cqrlog_main(' + C_ZONE_IDX_COLS[i] + ')';
    dmData.Q.ExecSQL
  end;
  {
  dmData.Q.SQL.Text := 'CREATE INDEX club_nr1 ON cqrlog_main(club_nr1);';
  dmData.Q.ExecSQL;
  dmData.Q.SQL.Text := 'CREATE INDEX club_nr2 ON cqrlog_main(club_nr2);';
  dmData.Q.ExecSQL;
  dmData.Q.SQL.Text := 'CREATE INDEX club_nr3 ON cqrlog_main(club_nr3);';
  dmData.Q.ExecSQL;
  dmData.Q.SQL.Text := 'CREATE INDEX club_nr4 ON cqrlog_main(club_nr4);';
  dmData.Q.ExecSQL;
  dmData.Q.SQL.Text := 'CREATE INDEX club_nr5 ON cqrlog_main(club_nr5);';
  dmData.Q.ExecSQL;
  }
  dmData.trQ.Commit
end;

procedure TdmData.PrepareBandDatabase;
  procedure  insband(s:string);
     Begin
        Q.SQL.Text :=s;
        Q.ExecSQL;
     end;
// Column names:
// (old)      'Band_id' 'Band', 'Begin', 'End', 'CW', 'Data', 'SSB', 'RX offset', 'TX offset',
// (new added)'CW Begin', 'CW End', 'Data Begin', 'Data End', 'SSB Begin', 'SSB End', 'AM Begin', 'AM End', 'FM Begin', 'FM End'
// Columns SQL:
// id_bands band b_begin b_end cw rtty ssb rx_offset tx_offset b_cw  e_cw b_data e_data b_ssb e_ssb b_am e_am b_fm e_fm
begin
  trQ.StartTransaction;
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                 QuotedStr('2190M')+',0.135,0.139,0.135,0.139,0.139)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                 QuotedStr('630M')+',0.472,0.480,0.472,0.472,0.480)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('160M')+',1.80,2.0,1.838,1.839,1.843)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('80M')+',3.5,3.8,3.580,3.580,3.620)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('60M')+',5.0,5.9,5.2,5.2,5.3)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('40M')+',7.0,7.200,7.035,7.035,7.043)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('30M')+',10.100,10.150,10.140,10.142,10.150)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('20M')+',14.000,14.350,14.070,14.070,14.112)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('17M')+',18.068,18.168,18.095,18.095,18.111)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('15M')+',21.000,21.450,21.070,21.070,21.120)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('12M')+',24.890,24.990,24.915,24.915,24.931)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('10M')+',28.000,30.000,28.070,28.070,28.300)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                         QuotedStr('8M')+',40.0000,45.0000,40.3000,40.3000,40.6800)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('6M')+',50.000,52.000,50.110,50.110,50.120)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                       QuotedStr('5M')+',54.0000,69.9000,59.5000,59.6000,59.6000)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('4M')+',70.000,71.000,70.150,70.150,70.150)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('2M')+',144.00,146.00,144.110,144.110,144.150)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('1.25M')+',219.00,225.00,221.0,221.0,222.0)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('70CM')+',430.000,440.000,432.100,432.100,433.600)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('33CM')+',902.000,928.000,903.000,903.000,910.000)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('23CM')+',1240.000,1300.000,1245.000,1250.000,1260.000)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('13CM')+',2300,2450,2310,2310,2320)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('9CM')+',3400,3475,3400,3400,3420)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('6CM')+',5650,5850,5670,5670,5675)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('3CM')+',10000,10500,10500,10500,10500)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('1.25CM')+',24000,24250,24240,24250,24250)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('6MM')+',47000,47200,47100,47100,47200)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('4MM')+',75500,81500,75500,81500,81500)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('2.5MM')+',122250,123000,122250,123000,123000)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('2MM')+',134000,141000,141000,141000,141000)');
  insband('INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                QuotedStr('1MM')+',241000,248000,241000,248000,248000)');
  trQ.Commit;
  Q.Close
           //band,begin,end,cw,rtty,ssb - cw to, rtty from, ssb from

end;

function TdmData.QueryLocate(qry : TSQLQuery; Column : String; Value : Variant; DisableGrid : Boolean; exatly : Boolean = True) : Boolean;
//
// Workaround for bug http://mantis.freepascal.org/bug_view_page.php?bug_id=17624
//
begin
  Result := False;
  if DisableGrid then
    qry.DisableControls;
  qry.First;
  try
    while not qry.EOF do
    begin
      if exatly then
      begin
        if UTF8UpperCase(qry.FieldByName(Column).AsVariant) = UTF8UpperCase(Value) then
        begin
          Result := True;
          break
        end
        else
          qry.Next
      end
      else begin
        if Pos(UTF8UpperCase(Value),UTF8UpperCase(qry.FieldByName(Column).AsVariant))>0 then
        begin
          Result := True;
          break
        end
        else
          qry.Next
      end
    end
  finally
    if DisableGrid then
      qry.EnableControls
  end
end;


procedure TdmData.InsertProfiles(cmbProfile : TComboBox; ShowAll : Boolean);
var
  loc, qth, rig : Boolean;
begin
  loc := cqrini.ReadBool('Profiles','Locator',True);
  qth := cqrini.ReadBool('Profiles','QTH',True);
  rig := cqrini.ReadBool('Profiles','RIG',False);
  InsertProfiles(cmbProfile,ShowAll,loc,qth,rig)
end;

procedure TdmData.InsertProfiles(cmbProfile : TComboBox; ShowAll,loc,qth,rig : Boolean);
var
  tmp : String;
begin
  cmbProfile.Clear;
  cmbProfile.Items.Add('');
  qProfiles.Close;
  if ShowAll then
    qProfiles.SQL.Text := 'SELECT * FROM profiles ORDER BY nr'
  else
    qProfiles.SQL.Text := 'SELECT * FROM profiles WHERE visible > 0 ORDER BY nr';
  if fDebugLevel >= 1 then Writeln(qProfiles.SQL.Text);
  if trProfiles.Active then
    trProfiles.Rollback;
  trProfiles.StartTransaction;
  qProfiles.Open;
  qProfiles.First;
  while not dmData.qProfiles.EOF do
  begin
    tmp := IntToStr(qProfiles.Fields[1].AsInteger)+'-';
    if loc then
      tmp := tmp + trim(qProfiles.Fields[2].AsString)+';';
    if qth then
      tmp := tmp + trim(qProfiles.Fields[3].AsString)+';';
    if rig then
      tmp := tmp + trim(qProfiles.Fields[4].AsString)+';';
    cmbProfile.Items.Add(tmp);
    qProfiles.Next
  end
end;

function TdmData.GetProfileText(nr : Integer) : String;
var
  loc, qth, rig : Boolean;
  tmp : String;
begin
  Result := '';
  if nr = 0 then
    exit;

  loc := cqrini.ReadBool('Profiles','Locator',True);
  qth := cqrini.ReadBool('Profiles','QTH',True);
  rig := cqrini.ReadBool('Profiles','RIG',False);

  qProfiles.Close;
  qProfiles.SQL.Text := 'SELECT * FROM profiles WHERE nr = '+IntToStr(nr);
  if fDebugLevel >=1 then Writeln(qProfiles.SQL.Text);
  if trProfiles.Active then
    trProfiles.Rollback;
  trProfiles.StartTransaction;
  try
    qProfiles.Open;
    if qProfiles.RecordCount > 0 then
    begin
      tmp := IntToStr(qProfiles.Fields[1].AsInteger)+'-';
      if loc then
        tmp := tmp + trim(qProfiles.Fields[2].AsString)+';';
      if qth then
        tmp := tmp + trim(qProfiles.Fields[3].AsString)+';';
      if rig then
        tmp := tmp + trim(qProfiles.Fields[4].AsString)+';';
      Result := tmp
    end
    else
      Result := ''
  finally
    qProfiles.Close;
    trProfiles.Rollback
  end
end;

function TdmData.GetCompleteProfileText(nr : Integer) : String;
var
  tmp : String;
begin
  Result := '0|';
  if nr = 0 then
    exit;
  qProfiles.Close;
  qProfiles.SQL.Text := 'SELECT * FROM profiles WHERE nr = '+IntToStr(nr);
  if fDebugLevel >=1 then Writeln(qProfiles.SQL.Text);
  if trProfiles.Active then
    trProfiles.Rollback;
  trProfiles.StartTransaction;
  try
    qProfiles.Open;
    if qProfiles.RecordCount > 0 then
    begin
      tmp := IntToStr(qProfiles.Fields[1].AsInteger)+'|';
      tmp := tmp + trim(qProfiles.Fields[2].AsString)+'|';
      tmp := tmp + trim(qProfiles.Fields[3].AsString)+'|';
      tmp := tmp + trim(qProfiles.Fields[4].AsString)+'|';
      Result := tmp
    end
  finally
     qProfiles.Close;
     trProfiles.Rollback
  end
end;

function TdmData.GetNRFromProfile(text : String) : Integer;
var
  tmp : String;
begin
  if text = '' then
    Result := -1
  else
    tmp := copy(text,1,Pos('-',text)-1);
  if NOT TryStrToInt(tmp, Result) then
    Result := -1
end;

function TdmData.GetDefaultProfileText : String;
var
  p : Integer;
begin
  p := cqrini.ReadInteger('Profiles','Selected',0);
  Result := GetProfileText(p)
end;

procedure TdmData.PrepareDXClusterDatabase;
begin
  Q.Close;
  trQ.StartTransaction;
  Q.SQL.Text := 'INSERT INTO dxclusters (description,address,port) ' +
                'VALUES ('+QuotedStr('OK0DXH') + ',' + QuotedStr('194.213.40.187') +
                ','+QuotedStr('41112')+')';
  if fDebugLevel >=1 then
    Writeln(Q.SQL.Text);
  Q.ExecSQL;

  Q.SQL.Text := 'INSERT INTO dxclusters (description,address,port) ' +
                'VALUES ('+QuotedStr('OZ2DXC') + ',' + QuotedStr('80.198.77.12') +
                ','+QuotedStr('8000')+')';
  if fDebugLevel >=1 then
    Writeln(Q.SQL.Text);
  Q.ExecSQL;

  Q.SQL.Text := 'INSERT INTO dxclusters (description,address,port) ' +
                'VALUES ('+QuotedStr('HamQTH') + ',' + QuotedStr('hamqth.com') +
                ','+QuotedStr('7300')+')';
  if fDebugLevel >=1 then
    Writeln(Q.SQL.Text);
  Q.ExecSQL;

  trQ.Commit
end;

procedure TdmData.RefreshMainDatabase(id : Integer = 0; ACountLater : Boolean = False);
begin
  with TfrmWorking.Create(frmMain) do
  try
    idx := id;
    CountLater := ACountLater;
    ShowModal
  finally
    Free
  end
end;

function TdmData.QSLMgrFound(call,date : String; var qsl_via : String) : Boolean;
begin
   // dmData.QSLMgrFound() needs date. if not set causes mysterious
   // "'' is not valid date error" sometimes. (usually at first logged qso)
   // So cheking both exist is needed.
  if (call = '') or (date = '') then
   Begin
     Result := False;
     Exit;
   end;

  qsl_via := '';
  if trQSLMgr.Active then
    trQSLMgr.Rollback;
  trQSLMgr.StartTransaction;
  qQSLMgr.SQL.Text := 'select * from cqrlog_common.qslmgr where (callsign = '+QuotedStr(call)+
                      ') and (fromDate <= '+QuotedStr(date)+') order by fromDate';
  if fDebugLevel >=1 then Writeln(qQSLMgr.SQL.Text);
  qQSLMgr.Open();
  qQSLMgr.Last;
  if trim(qQSLMgr.Fields[1].AsString) <> '' then
  begin
    Result  := True;
    qsl_via := Trim(qQSLMgr.Fields[2].AsString)
  end
  else
    Result := False;
  qQSLMgr.Close();
  if trQSLMgr.Active then
    trQSLMgr.RollBack
end;

function TdmData.GetWAZInfoIndex(waz,freq : String) : Integer;
var
  iwaz : Integer=0;
  band : String='';
begin
  Result := 0;
  if (waz = '') then
    exit;
  if not TryStrToInt(waz,iwaz) then
    exit;
  if not ((iwaz > 0) and (iwaz < 41)) then
    exit;
  band := dmUtils.GetBandFromFreq(freq);
  Q.Close();
  Q.SQL.Text := 'select id_cqrlog_main FROM cqrlog_main WHERE waz = ' + waz +
                ' AND band = ' + QuotedStr(band) +
                ' AND ( QSL_R = ' + QuotedStr('Q')+ ' OR lotw_qslr= ' + QuotedStr('L')+
                ' OR eqsl_qsl_rcvd= ' + QuotedStr('E')+
                ') LIMIT 1';
  trQ.StartTransaction;
  Q.Open();
  if Q.Fields[0].AsInteger > 0 then
    Result := 4 //waz already confirmed
  else begin
    Q.Close();
    Q.SQL.Text := 'select id_cqrlog_main FROM cqrlog_main WHERE waz = ' + waz +
                  ' AND band = ' + QuotedStr(band) + ' LIMIT 1';
    Q.Open();
    if Q.Fields[0].AsInteger > 0 then
      Result := 3 //qsl needed
    else begin
      Q.Close();
      Q.SQL.Text := 'select id_cqrlog_main FROM cqrlog_main WHERE waz = ' + waz+
                    ' LIMIT 1';
      Q.Open();
      if Q.Fields[0].AsInteger > 0 then
        Result := 2 //new band waz zone
      else
        Result := 1 //new zone
    end
  end;
  trQ.RollBack;
  Q.Close()
end;

function TdmData.GetWAZInfoString(Index : Integer) : String;
begin
  Result := '';
  case Index of
    1 : Result := 'New WAZ zone!';
    2 : Result := 'New band WAZ zone!';
    3 : Result := 'QSL needed for WAZ!';
    4 : Result := 'WAZ zone already confirmed'
  end
end;

function TdmData.GetITUInfoIndex(itu,freq : String) : Integer;
var
  iitu : Integer=0;
  band : String='';
begin
  Result := 0;
  if (itu = '') then
    exit;
  if not TryStrToInt(itu,iitu) then
    exit;
  if not ((iitu > 0) and (iitu < 76)) then
    exit;
  band := dmUtils.GetBandFromFreq(freq);
  Q.Close();
  Q.SQL.Text := 'select id_cqrlog_main FROM cqrlog_main WHERE itu = ' + itu +
                ' AND band = ' + QuotedStr(band) +
                ' AND ( QSL_R = ' + QuotedStr('Q')+ ' OR lotw_qslr= ' + QuotedStr('L')+
                ' ) LIMIT 1';
  trQ.StartTransaction;
  Q.Open();
  if Q.Fields[0].AsInteger > 0 then
    Result := 4 //itu already confirmed
  else begin
    Q.Close();
    Q.SQL.Text := 'select id_cqrlog_main FROM cqrlog_main WHERE itu = ' + itu +
                  ' AND band = ' + QuotedStr(band)+' LIMIT 1';
    Q.Open();
    if Q.Fields[0].AsInteger > 0 then
      Result := 3 //qsl needed
    else begin
      Q.Close();
      Q.SQL.Text := 'select id_cqrlog_main FROM cqrlog_main WHERE itu = ' + itu+
                    ' LIMIT 1';
      Q.Open();
      if Q.Fields[0].AsInteger > 0 then
        Result := 2 //new band itu zone
      else
        Result := 1 //new zone
    end
  end;
  trQ.RollBack;
  Q.Close()
end;

function TdmData.GetITUInfoString(Index : Integer) : String;
begin
  Result := '';
  case Index of
    1 : Result := 'New ITU zone!';
    2 : Result := 'New band ITU zone!';
    3 : Result := 'QSL needed for ITU!';
    4 : Result := 'ITU zone already confirmed';
  end
end;

function TdmData.GetIOTAInfoIndex(iota : String) : Integer;
begin
  Result := 0;
  if not dmUtils.IsIOTAOK(iota) then
    exit;
  Q.Close();
  Q.SQL.Text := 'SELECT MAX(id_cqrlog_main) FROM cqrlog_main WHERE iota = ' + QuotedStr(iota) +
                ' AND QSL_R = ' + QuotedStr('Q');
  if fDebugLevel >= 1 then Writeln(Q.SQL.Text);
  trQ.StartTransaction;
  Q.Open();
  if Q.Fields[0].AsInteger > 0 then
    Result := 3 //iota already confirmed
  else begin
    Q.Close();
    Q.SQL.Text := 'SELECT MAX(id_cqrlog_main) FROM cqrlog_main WHERE iota = ' +
                  QuotedStr(iota);
    if fDebugLevel >= 1 then Writeln(Q.SQL.Text);
    Q.Open();
    if Q.Fields[0].AsInteger > 0 then
      Result := 2 //qsl needed
    else
      Result := 1 //new iota
  end;
  trQ.RollBack;
  Q.Close()
end;

function TdmData.GetIOTAInfoString(Index : Integer) : String;
begin
  Result := '';
  case Index of
    1 : Result := 'New IOTA!';
    2 : Result := 'QSL needed for IOTA!';
    3 : Result := 'IOTA already confirmed';
  end
end;

function TdmData.GetIOTAName(iota : String) : String;
begin
  Result := '';
  if not dmUtils.IsIOTAOK(iota) then
    exit;
  Q.Close;
  Q.SQL.Text := 'SELECT island_name FROM cqrlog_common.iota_list WHERE iota_nr = ' +
                       QuotedStr(iota);
  trQ.StartTransaction;
  Q.Open();
  Result := Q.Fields[0].AsString;
  trQ.RollBack;
  Q.Close()
end;

function TdmData.GetIOTAForDXCC(call,pref : String;cmbIOTA : TComboBox; date : TDateTime) : Boolean;
var
  tmp  : String = '';
begin
  if fDebugLevel>=1 then Writeln('GetIOTAForDXCC');
  Result := False;
  tmp := cmbIOTA.Text;
  cmbIOTA.Items.Clear;
  if (pref = '') or (pref='!') or (pref='#') or (pref = '?') then
   exit;
  Q.Close();
  if trQ.Active then trQ.Rollback;
  Q.SQL.Text := 'SELECT iota_nr,pref FROM cqrlog_common.iota_list WHERE dxcc_ref = ' + QuotedStr(pref) +
                ' ORDER BY iota_nr';
  trQ.StartTransaction;
  Q.Open();
  Q.First;
  while not Q.Eof do
  begin
    cmbIOTA.Items.Add(Q.Fields[0].AsString);
    if Q.Fields[1].AsString <> '' then
    begin
      reg.Expression  := Q.Fields[1].AsString;
      reg.InputString := call;
      if reg.ExecPos(1) then
      begin
        tmp := Q.Fields[0].AsString;
      end;
    end;
    Q.Next;
  end;
  trQ.RollBack;
  Q.Close();
  Result := cmbIOTA.Items.Count > 0;
  cmbIOTA.Text := tmp
end;

procedure TdmData.LoadClubsSettings;
begin
  dmMembership.LoadClubSettings(1, dmMembership.Club1);
  dmMembership.LoadClubSettings(2, dmMembership.Club2);
  dmMembership.LoadClubSettings(3, dmMembership.Club3);
  dmMembership.LoadClubSettings(4, dmMembership.Club4);
  dmMembership.LoadClubSettings(5, dmMembership.Club5);

  if dmMembership.Club1.MainFieled = 'call' then
    dmMembership.Club1.MainFieled := 'idcall';
  if dmMembership.Club2.MainFieled = 'call' then
    dmMembership.Club2.MainFieled := 'idcall';
  if dmMembership.Club3.MainFieled = 'call' then
    dmMembership.Club3.MainFieled := 'idcall';
  if dmMembership.Club4.MainFieled = 'call' then
    dmMembership.Club4.MainFieled := 'idcall';
  if dmMembership.Club5.MainFieled = 'call' then
    dmMembership.Club5.MainFieled := 'idcall'
end;

procedure TdmData.LoadZipSettings;
var
  tmp    : String;
begin
  tmp := cqrini.ReadString('ZipCode','First','');
  Zip1.Name       := copy(tmp,1,Pos(';',tmp)-1);
  Zip1.LongName   := copy(tmp,Pos(';',tmp)+1,Length(tmp)-Pos(';',tmp)+1);
  Zip1.StoreField := cqrini.ReadString('ZipCode','FirstSaveTo','');
  Zip1.ZipPos     := cqrini.ReadInteger('ZipCode','FirstPos',0);
  Zip1.DXCC       := cqrini.ReadString('ZipCode','FirstDXCC','')+';';

  tmp := cqrini.ReadString('ZipCode','Second','');
  Zip2.Name       := copy(tmp,1,Pos(';',tmp)-1);
  Zip2.LongName   := copy(tmp,Pos(';',tmp)+1,Length(tmp)-Pos(';',tmp)+1);
  Zip2.StoreField := cqrini.ReadString('ZipCode','SecondSaveTo','');
  Zip2.ZipPos     := cqrini.ReadInteger('ZipCode','SecondPos',0);
  Zip2.DXCC       := cqrini.ReadString('ZipCode','SecondDXCC','')+';';

  tmp := cqrini.ReadString('ZipCode','Third','');
  Zip3.Name       := copy(tmp,1,Pos(';',tmp)-1);
  Zip3.LongName   := copy(tmp,Pos(';',tmp)+1,Length(tmp)-Pos(';',tmp)+1);
  Zip3.StoreField := cqrini.ReadString('ZipCode','ThirdSaveTo','');
  Zip3.ZipPos     := cqrini.ReadInteger('ZipCode','ThirdPos',0);
  Zip3.DXCC       := cqrini.ReadString('ZipCode','ThirdDXCC','')+';';
end;

function TdmData.FindCounty1(qth,pfx : String; var StoreTo : String) : String;
var
  ZipCode : String;
begin
  Result := '';
  if (Zip1.StoreField <> '') and (Zip1.Name<>'') and (Pos(pfx+';',Zip1.DXCC) > 0) then
  begin
    ZipCode  := dmUtils.ExtractZipCode(qth,Zip1.ZipPos);
    if fDebugLevel>=1 then Writeln('ZipCode: ',ZipCode);
    if trQ.Active then trQ.Rollback;
    Q.Close;
    Q.SQL.Text := 'SELECT county from zipcode1 where zip = '+QuotedStr(ZipCode);
    trQ.StartTransaction;
    Q.Open();
    Result  := Trim(Q.Fields[0].AsString);
    StoreTo := Zip1.StoreField;
    trQ.RollBack;
    Q.Close
  end
end;

function TdmData.FindCounty2(qth,pfx : String; var StoreTo : String) : String;
var
  ZipCode : String;
begin
  Result := '';
  if (Zip2.StoreField <> '') and (Zip2.Name<>'') and (Pos(pfx+';',Zip2.DXCC) > 0) then
  begin
    ZipCode    := dmUtils.ExtractZipCode(qth,Zip2.ZipPos);
    if trQ.Active then trQ.Rollback;
    Q.Close;
    Q.SQL.Text := 'SELECT county from zipcode2 where zip = '+QuotedStr(ZipCode);
    trQ.StartTransaction;
    Q.Open();
    Result  := Trim(Q.Fields[0].AsString);
    StoreTo := Zip2.StoreField;
    trQ.RollBack;
    Q.Close
  end
end;

function TdmData.FindCounty3(qth,pfx : String; var StoreTo : String) : String;
var
  ZipCode : String;
begin
  Result := '';
  if (Zip3.StoreField <> '') and (Zip3.Name<>'') and (Pos(pfx+';',Zip3.DXCC) > 0) then
  begin
    ZipCode    := dmUtils.ExtractZipCode(qth,Zip3.ZipPos);
    if trQ.Active then trQ.Rollback;
    Q.Close;
    Q.SQL.Text := 'SELECT county from zipcode3 where zip = '+QuotedStr(ZipCode);
    trQ.StartTransaction;
    Q.Open();
    Result  := Trim(Q.Fields[0].AsString);
    StoreTo := Zip3.StoreField;
    trQ.RollBack;
    Q.Close
  end
end;

function TdmData.GetMyLocFromProfile(profile : String) : String;
var
  nr : Integer;
begin
  nr := GetNRFromProfile(Profile);
  Q.Close;
  Q.SQL.Text := 'select locator from profiles where nr = '+IntToStr(nr);
  if fDebugLevel >= 1 then Writeln(Q.SQL.Text);
  trQ.StartTransaction;
  Q.Open();
  Result := Q.Fields[0].AsString;
  trQ.RollBack;
  Q.Close()
end;

function TdmData.SendQSL(call,mode,freq : String; adif : Word) : String;
begin
  Result := '';
  if cqrini.ReadBool('NewQSO','AutoQSLS',True) and (cqrini.ReadString('NewQSO','QSL_S','') <> '') then
  begin
    Result := cqrini.ReadString('NewQSO','QSL_S','');

    if cqrini.ReadBool('NewQSO','AutoDQSLS',False) or cqrini.ReadBool('NewQSO','AutoQQSLS',False) then
    begin
      Q.Close();
      trQ.StartTransaction;
      try
        Q.SQL.Text := 'select id_cqrlog_main from cqrlog_main where adif = '+
                      IntToStr(adif)+' and mode='+QuotedStr(mode)+' and qsl_s<>'+QuotedStr('');
        if not cqrini.ReadBool('NewQSO','AutoDQSLS',False) then
          Q.SQL.Text := Q.SQL.Text +  ' and callsign='+QuotedStr(call);
        Q.SQL.Text := Q.SQL.Text + ' LIMIT 1';
        Q.Open();
        if Q.Fields[0].AsInteger = 0 then
          Result := cqrini.ReadString('NewQSO','QSL_S','')
        else
          Result := ''
      finally
        Q.Close();
        trQ.Rollback
      end
    end
  end
end;

procedure TdmData.LoadLoTWCalls;

  procedure GrowArray(NextIndex: integer);
  begin
    if NextIndex >= Length(CallArray) then
      SetLength(CallArray, Length(CallArray) * 2);
  end;

var
  i : Integer;
  f : TextFile;
  a : String;
begin
  SetLength(CallArray, 1);
  i := 0;
  if FileExists(fHomeDir+'lotw1.txt') then
  begin
    AssignFile(f,fHomeDir+'lotw1.txt');
    Reset(f);
    while not Eof(f) do
    begin
      GrowArray(i);
      Readln(f,a);
      CallArray[i] := a;
      inc(i)
    end;
    if fDebugLevel>=1 then Writeln('Loaded ',i,' LoTW users');
    CloseFile(f)
  end;
  SetLength(CallArray, i); //Shrink the array
  SortLoTWCalls;
  if Assigned(FOnUserListsLoaded) then
    FOnUserListsLoaded(Self)
end;

procedure TdmData.LoadMasterSCP;
var
  i   : LongInt=1;
  f   : TextFile;
  l   : LongInt;
  tmp : String;
begin
  if FileExists(fHomeDir+'MASTER.SCP') then
  begin
    l := Length(aSCP);
    if fDebugLevel>=1 then WriteLn('loading master.scp into aSCP[',l,']');
    AssignFile(f,fHomeDir+'MASTER.SCP');
    Reset(f);
    while not eof(f) do
    begin
      Readln(f,tmp);
      tmp := trim(tmp);
      if tmp = '' then
        Continue;
      if tmp[1]='#' then //skip comments
        Continue;

      if i>l then  // avoid buffer overflow - check before you write!
      begin
        l := l + 1000; // increment array size by 1k
        //if fDebugLevel>=1 then WriteLn('incrementing array to size ',l);
        SetLength(aSCP, l);
      end;

      aSCP[i-1] := tmp;
      inc(i);
    end;
    CloseFile(f);
    SetLength(aSCP,i);  // truncate the array to the actual length we read
    if fDebugLevel>=1 then Writeln('Loaded ',i,' SCP calls')
  end
end;

function TdmData.GetSCPCalls(call : String) : String;
var
  s : String = '';
  i : LongInt;
begin
  if call = '' then
    exit;
  for i:=0 to Length(aSCP)-1 do
  begin
   if Pos(call,aSCP[i]) > 0 then
      s := s + ' ' + aSCP[i]
    {else if Pos(aSCP[i],call) > 0 then
      s := s + ' ' + aSCP[i]}
  end;
  Result := s
end;


function CompareLoTWCalls(List : TStringList; Index1, Index2 : Integer) : Integer;
begin
  Result := CompareStr(List[Index1], List[Index2])
end;

//UsesLotw does a binary search: lotw1.txt is sorted as the ARRL file is, but a hand made or damaged file must not
//silently give wrong answers, so check and sort when needed (plain byte order, the order of the = and < used there)
procedure TdmData.SortLoTWCalls;
var
  i : Integer;
  Sorted : Boolean = True;
  List : TStringList;
begin
  for i := 1 to High(CallArray) do
    if CallArray[i-1] > CallArray[i] then
    begin
      Sorted := False;
      Break
    end;
  if Sorted then
    exit;
  if fDebugLevel >= 1 then Writeln('lotw1.txt is not sorted, sorting ',Length(CallArray),' entries');
  List := TStringList.Create;
  try
    for i := 0 to High(CallArray) do
      List.Add(CallArray[i]);
    List.CustomSort(@CompareLoTWCalls);
    for i := 0 to List.Count - 1 do
      CallArray[i] := List[i]
  finally
    List.Free
  end
end;

function TdmData.UsesLotw(call : String) : Boolean;
var
  l, r, m : Integer;
begin
  Result := False;
  if call = '' then
    exit;
  call := dmUtils.GetIDCall(UpperCase(call));
  //CallArray is sorted (LoadLoTWCalls makes sure): binary search instead of a scan from the top of 130 000 entries,
  //which was a quarter of the RBN monitor's CPU time on a cache miss
  l := 0;
  r := High(CallArray);
  while l <= r do
  begin
    m := (l + r) shr 1;
    if CallArray[m] = call then
    begin
      Result := True;
      exit
    end;
    if CallArray[m] < call then
      l := m + 1
    else
      r := m - 1
  end
end;

procedure TdmData.LoadeQSLCalls;
var
  i : Integer;
  f : TextFile;
  a : String;
begin
  SetLength(eQSLUsers,0);
  SetLength(eQSLUsers,1000000);
  if FileExists(fHomeDir+'eqsl.txt') then
  begin
    AssignFile(f,fHomeDir+'eqsl.txt');
    Reset(f);
    i := 0;
    while not Eof(f) do
    begin
      Readln(f,a);
      eQSLUsers[i] := UpperCase(Trim(a));
      inc(i)
    end;
    if fDebugLevel>=1 then Writeln('Loaded ',i,' eQSL users');
    SetLength(eQSLUsers,i+1);
    CloseFile(f);
    dmUtils.SortArray(0,i)
  end;
  if Assigned(FOnUserListsLoaded) then
    FOnUserListsLoaded(Self)
end;


function TdmData.UseseQSL(call : String) : Boolean;
var
  l : Integer;
  r : Integer;
  i : Integer;
begin
  Result := False;
  l := 0;
  r := Length(eQSLUsers);
  repeat
    i := (l+r) div 2;
    if call < eQSLUsers[i] then
      r := i-1
    else
      l := i+1;
  until (call = eQSLUsers[i]) or (r<l);
  if call = eQSLUsers[i] then
    Result := True
end;
procedure TdmData.GetQSODistanceSum(var SumDist:int64; var LongestDist:integer;var MainLocCount:Integer);

var
   qrb,
   qrc,
   Myloc,
   loc :String;

  procedure HandleRecord;
   Begin
        qrb:='';
        Myloc := dmUtils.CompleteLoc( Q.Fields[0].AsString);
        loc := dmUtils.CompleteLoc( Q.Fields[1].AsString);
        if ((dmUtils.IsLocOK(Myloc)) and (dmUtils.IsLocOK(loc))) then
            dmUtils.DistanceFromLocator(dmUtils.CompleteLoc(Myloc),loc,qrb,qrc);
        if StrToIntDef(qrb,0) > LongestDist then
            LongestDist := StrToIntDef(qrb,0);
        SumDist:= SumDist + StrToIntDef(qrb,0);
  end;

begin
  SumDist :=0;
  LongestDist :=0;
  MainLocCount := 0;

  Q.Close;
  if trQ.Active then
    trQ.RollBack;

  if IsFilter then
  begin
    Q.SQL.Text := StringReplace(dmData.qCQRLOG.SQL.Text,'*','my_loc,loc',[]);
    trQ.StartTransaction;
    try
      Q.Open;
      while not Q.Eof do
       begin
        HandleRecord;
        Q.Next;
       end
    finally
      Q.Close;
      trQ.RollBack
    end
  end
  else begin
    Q.SQL.Text := 'SELECT my_loc,loc FROM cqrlog_main';
    trQ.StartTransaction;
    try
      Q.Open;
      while not Q.Eof do
       begin
        HandleRecord;
        Q.Next;
       end
    finally
      Q.Close;
      trQ.RollBack
    end
  end;
  if pos('WHERE', Q.SQL.Text) > 0 then
       Q.SQL.Text := 'SELECT COUNT(DISTINCT(LEFT(loc,4))) FROM view_cqrlog_main_by_qsodate WHERE left(loc,4) <> "" AND '
      + copy(Q.SQL.Text, pos('WHERE', Q.SQL.Text)+5, length(Q.SQL.Text))
   else
    Q.SQL.Text := 'SELECT COUNT(DISTINCT(LEFT(loc,4))) FROM cqrlog_main WHERE left(loc,4) <> "" ';
   trQ.StartTransaction;
    try
      Q.Open;
      MainLocCount := Q.Fields[0].AsInteger
    finally
      Q.Close;
      trQ.RollBack
    end
end;

const
  C_CONTEST_FILTER_SQL = 'SELECT * FROM view_cqrlog_main_by_qsodate WHERE contestname=';   // see TfrmContest.chkSetFilterClick

// the text is exactly one single-quoted SQL string literal ('' and \x escapes inside, nothing after the closing quote)
function IsSqlStringLiteral(const S: String): Boolean;
var
  i : Integer;
begin
  Result := False;
  if (Length(S) < 2) or (S[1] <> '''') then exit;
  i := 2;
  while i <= Length(S) do
  begin
    if S[i] = '\' then
      Inc(i, 2)
    else if S[i] = '''' then
    begin
      if (i < Length(S)) and (S[i + 1] = '''') then
        Inc(i, 2)
      else
      begin
        Result := (i = Length(S));
        exit
      end
    end
    else
      Inc(i)
  end
end;

function TdmData.GetQSOCount : Integer;
var
  sel  : String;
  Done : Boolean = False;
begin
  Result := 0;
  Q.Close;
  if trQ.Active then
    trQ.RollBack;

  if IsFilter then
  begin
    Q.SQL.Text := dmData.qCQRLOG.SQL.Text;
    sel := Trim(Q.SQL.Text);
    // the filter of the contest window ("this contest": SELECT * FROM <view> WHERE contestname='<name>'): the rows are
    // those of the contest (every QSO has a dxcc_id row, like the unfiltered count below), so the plain table is
    // counted with the contestname index instead of joining and ordering the view (~10x faster, 3 ms vs 29 ms on 21k QSOs)
    if (Copy(sel, 1, Length(C_CONTEST_FILTER_SQL)) = C_CONTEST_FILTER_SQL) and
       IsSqlStringLiteral(Copy(sel, Length(C_CONTEST_FILTER_SQL) + 1, MaxInt)) then
    begin
      Q.SQL.Text := 'select count(*) from cqrlog_main where contestname=' + Copy(sel, Length(C_CONTEST_FILTER_SQL) + 1, MaxInt);
      trQ.StartTransaction;
      try
        try
          Q.Open;
          Result := Q.Fields[0].AsInteger;
          Done   := True
        except
          Done := False
        end
      finally
        Q.Close;
        trQ.RollBack
      end
    end;
    // let the server count the rows instead of fetching all of them: the number of rows of
    // "select count(*) from (<filter select>)" is the number of rows of the filter select.
    // Only for a single plain SELECT (no ';'); anything else, or any error, uses the old way.
    if (not Done) and (UpperCase(Copy(sel,1,6)) = 'SELECT') and (Pos(';',sel) = 0) then
    begin
      Q.SQL.Text := 'select count(*) from (' + sel + ') as foo';
      trQ.StartTransaction;
      try
        try
          Q.Open;
          Result := Q.Fields[0].AsInteger;
          Done   := True
        except
          Done := False
        end
      finally
        Q.Close;
        trQ.RollBack
      end
    end;
    if not Done then
    begin
      Q.SQL.Text := dmData.qCQRLOG.SQL.Text;
      trQ.StartTransaction;
      try
        Q.Open;
        Q.Last;
        Result := dmData.Q.RecordCount
        //Q.First;
      finally
        Q.Close;
        trQ.RollBack
      end
    end
  end
  else begin
    Q.SQL.Text := 'SELECT COUNT(*) FROM cqrlog_main';
    trQ.StartTransaction;
    try
      Q.Open;
      Result := Q.Fields[0].AsInteger
    finally
      Q.Close;
      trQ.RollBack
    end
  end
end;

procedure TdmData.TruncateTables(nr : Word; all:Boolean=True); //all or just qsos
var
  lQ  : TSQLQuery;
  lTr : TSQLTransaction;
begin
  InvalidateCountCache;
  Q.Close;
  lQ  := TSQLQuery.Create(nil);
  lTr := TSQLTransaction.Create(nil);
  try
    lQ.DataBase  := MainCon;
    lTr.DataBase := MainCon;
    lQ.Transaction := lTr;

    lQ.SQL.Text := 'use '+ GetProperDBName(nr);
    lQ.ExecSQL;
    lTr.Commit;

    lTr.StartTransaction;

    lQ.SQL.Text := 'delete from cqrlog_main;';
    lQ.ExecSQL;
    lQ.SQL.Text := 'delete from upload_status';
    lQ.ExecSQL;
    lQ.SQL.Text := 'delete from log_changes';
    lQ.ExecSQL;
    // upload_status needs its rows again (one per online log), otherwise no upload is ever marked as done
    PrepareEmptyLogUploadStatusTables(lQ);
    lQ.SQL.Text := 'TRUNCATE long_note;';
    lQ.ExecSQL;
    lQ.SQL.Text := 'TRUNCATE notes;';
    lQ.ExecSQL;
    lQ.SQL.Text := 'TRUNCATE id_store';
    lQ.ExecSQL;
    // Club Log REST qsoids belong to the ids of the wiped QSOs; ids start again, so stale rows would hit other QSOs
    lQ.SQL.Text := 'drop table if exists clublog_qsoid';
    lQ.ExecSQL;
    lQ.SQL.Text := 'drop table if exists upload_olddel';   //old upload path: ids of log_changes, see above
    lQ.ExecSQL;

    if all then
     begin
      lQ.SQL.Text := 'TRUNCATE cqrlog_config;';
      lQ.ExecSQL;
      //a fresh log has this empty row (scLog); without it a config import
      //right after clearing updated nothing (ok2cqr #527)
      lQ.SQL.Text := 'INSERT INTO cqrlog_config (config_file) VALUES ('''');';
      lQ.ExecSQL;
      lQ.SQL.Text := 'TRUNCATE dxcc_id;';
      lQ.ExecSQL;
      lQ.SQL.Text := 'TRUNCATE profiles;';
      lQ.ExecSQL;
      lQ.SQL.Text := 'TRUNCATE version;';
      lQ.ExecSQL;
      lQ.SQL.Text := 'TRUNCATE zipcode1;';
      lQ.ExecSQL;
      lQ.SQL.Text := 'TRUNCATE zipcode2;';
      lQ.ExecSQL;
      lQ.SQL.Text := 'TRUNCATE zipcode3;';
      lQ.ExecSQL;
      lQ.SQL.Text := 'TRUNCATE club1;';
      lQ.ExecSQL;
      lQ.SQL.Text := 'TRUNCATE club2;';
      lQ.ExecSQL;
      lQ.SQL.Text := 'TRUNCATE club3;';
      lQ.ExecSQL;
      lQ.SQL.Text := 'TRUNCATE club4;';
      lQ.ExecSQL;
      lQ.SQL.Text := 'TRUNCATE club5;';
      lQ.ExecSQL;
     end;
    lTr.Commit
  finally
    InvalidateCountCache;
    lQ.Close;
    FreeAndNil(lQ);
    FreeAndNil(lTr)
  end
end;

procedure TdmData.PrepareProfileExport;
var
  tmp : String;
begin
  SetLength(aProf,0);
  qProfiles.Close;
  qProfiles.SQL.Text := 'select * from profiles order by nr';
  if fDebugLevel >=1 then Writeln(qProfiles.SQL.Text);
  if trProfiles.Active then  trProfiles.Rollback;
  trProfiles.StartTransaction;
  try
    qProfiles.Open;
    if qProfiles.RecordCount = 0 then exit;
    qProfiles.Last;
    SetLength(aProf,qProfiles.Fields[1].AsInteger+1);
    qProfiles.First;
    while not qProfiles.Eof do
    begin
      aProf[qProfiles.Fields[1].AsInteger].ProfNr := qProfiles.Fields[1].AsInteger;
      tmp := IntToStr(qProfiles.Fields[1].AsInteger)+'|';
      tmp := tmp + trim(qProfiles.Fields[2].AsString)+'|';
      tmp := tmp + trim(qProfiles.Fields[3].AsString)+'|';
      tmp := tmp + trim(qProfiles.Fields[4].AsString)+'|';
      aProf[qProfiles.Fields[1].AsInteger].text := tmp;
      qProfiles.Next
    end
  finally
     qProfiles.Close;
     trProfiles.Rollback
  end
end;

function TdmData.GetExportProfileText(nr : Integer) : String;
begin
  if nr > Length(aProf) then
    Result := ''
  else
    Result := aProf[nr].text
end;

procedure TdmData.CloseProfileExport;
begin
  SetLength(aProf,0)
end;


procedure TdmData.UpgradeCommonDatabase(old_version : Integer);
var
  err : Boolean = False;
begin
  if old_version < cDB_COMN_VER then
  begin
    if trQ1.Active then trQ1.Rollback;
    trQ1.StartTransaction;
    try try
      if old_version < 3 then
      begin
        Q1.SQL.Text := 'INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                       QuotedStr('2190M')+',0.472,0.480,0.472,0.472,0.480)';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL
      end;

      if (old_version < 4) then
      begin
        Q1.SQL.Text := 'alter table cqrlog_common.bands add rx_offset numeric(10,4) default 0';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;

        Q1.SQL.Text := 'alter table cqrlog_common.bands add tx_offset numeric(10,4) default 0';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL
      end;

      if old_version < 5 then
      begin
        Q1.SQL.Text := 'INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                       QuotedStr('2.5MM')+',122250.0,123000.0,122251.0,122251.0,122251.0)';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        Q1.SQL.Text := 'INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                       QuotedStr('2MM')+',134000.0,141000.0,134930.0,134930.0,134930.0)';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        Q1.SQL.Text := 'INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                        QuotedStr('1MM')+',241000.0,250000.0,248000.0,248000.0,248000.0)';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
      end;

      if old_version < 6 then
      begin
        Q1.SQL.Text := 'INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                       QuotedStr('8M')+',40.0000,45.0000,40.3000,40.3000,40.6800)';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        Q1.SQL.Text := 'INSERT INTO cqrlog_common.bands (band,b_begin,b_end,cw,rtty,ssb) VALUES (' +
                       QuotedStr('5M')+',54.0000,69.9000,59.5000,59.6000,59.6000)';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
      end;

       if old_version < 7 then
      begin
        Q1.SQL.Text := 'DROP TABLE IF EXISTS  cqrlog_common.states';
        if fDebugLevel>=1 then
                              Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        Q1.SQL.Text := 'CREATE TABLE cqrlog_common.states ( id_states INT AUTO_INCREMENT PRIMARY KEY,'
                      +'callsign VARCHAR(20) NOT NULL, call_qth VARCHAR(60)DEFAULT "",'
                      +'call_state VARCHAR(4) DEFAULT "")';
        if fDebugLevel>=1 then
                              Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        Q1.SQL.Text := 'CREATE UNIQUE INDEX callsign ON cqrlog_common.states(callsign)';
        if fDebugLevel>=1 then
                              Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        cqrini.DeleteKey('MonWsjtx', 'FCC_Addr');  //delete old key if exist
      end;

       if old_version < 8 then
      begin
        Q1.SQL.Text := 'ALTER TABLE cqrlog_common.bands '+
                              'ADD COLUMN IF NOT EXISTS b_cw NUMERIC(10,4) DEFAULT 0,'+
                              'ADD COLUMN IF NOT EXISTS e_cw NUMERIC(10,4) DEFAULT 0,'+
                              'ADD COLUMN IF NOT EXISTS b_data NUMERIC(10,4) DEFAULT 0,'+
                              'ADD COLUMN IF NOT EXISTS e_data NUMERIC(10,4) DEFAULT 0,'+
                              'ADD COLUMN IF NOT EXISTS b_ssb NUMERIC(10,4) DEFAULT 0,'+
                              'ADD COLUMN IF NOT EXISTS e_ssb NUMERIC(10,4) DEFAULT 0,'+
                              'ADD COLUMN IF NOT EXISTS b_am NUMERIC(10,4) DEFAULT 0,'+
                              'ADD COLUMN IF NOT EXISTS e_am NUMERIC(10,4) DEFAULT 0, '+
                              'ADD COLUMN IF NOT EXISTS b_fm NUMERIC(10,4) DEFAULT 0,'+
                              'ADD COLUMN IF NOT EXISTS e_fm NUMERIC(10,4) DEFAULT 0';
        if fDebugLevel>=1 then
                              Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
      end;

      Q1.SQL.Text := 'update cqrlog_common.db_version set nr='+IntToStr(cDB_COMN_VER);
      if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
      Q1.ExecSQL;

    except
      on E : Exception do
      begin
        Application.MessageBox(PChar('Database upgrade crashed with this error:'+LineEnding+E.Message),'Error',mb_ok+mb_IconError);
      end
    end
    finally
      if err then
        trQ1.Rollback
      else
        trQ1.Commit
    end
  end
end;

function TdmData.ExtractPotaFromAward(const AwardText : String) : String;
// Picks out POTA-style references (e.g. K-1234, VE-5082@CA-AB) out of free text
// that used to be typed into the 'award' field. SOTA-style references (they always
// contain a '/', e.g. JA/YN-001) are deliberately skipped, so award text that mixes
// both POTA and SOTA references only yields the POTA ones.
var
  i        : Integer;
  tok      : String;
  tokens   : TStringList;
  found    : TStringList;
  potaRegex: TRegExpr;
  s        : String;
begin
  Result := '';
  if Trim(AwardText) = '' then exit;

  tokens    := TStringList.Create;
  found     := TStringList.Create;
  potaRegex := TRegExpr.Create('^[A-Z0-9]{1,4}-[0-9]{3,5}(@[A-Z0-9]{2,4}-[A-Z0-9]{2,4})?$');
  try
    s := StringReplace(AwardText, ',', ' ', [rfReplaceAll]);
    s := StringReplace(s, ';', ' ', [rfReplaceAll]);
    ExtractStrings([' '], [], PChar(s), tokens);
    for i := 0 to tokens.Count-1 do
    begin
      tok := UpperCase(Trim(tokens[i]));
      if tok = '' then continue;
      if Pos('/', tok) > 0 then continue; //SOTA style ref, not POTA
      potaRegex.InputString := tok;
      if potaRegex.Exec then
        if found.IndexOf(tok) < 0 then
          found.Add(tok);
    end;
    for i := 0 to found.Count-1 do
    begin
      if Result <> '' then Result := Result + ',';
      Result := Result + found[i]
    end
  finally
    tokens.Free;
    found.Free;
    potaRegex.Free
  end
end;

procedure TdmData.MigrateAwardToPota;
// One-time data migration (DB version 22): copy POTA-looking references that were
// previously typed into 'award' over to the new dedicated 'pota' column. 'award' is
// left untouched, this only fills 'pota' where it is still empty.
// Rows are buffered into memory first and the SELECT transaction fully closed before
// any UPDATE runs, so only one query/transaction (Q1/trQ1) is ever active at a time.
var
  ids     : TStringList;
  potas   : TStringList;
  potaVal : String;
  i       : Integer;
begin
  ids   := TStringList.Create;
  potas := TStringList.Create;
  try
    if trQ1.Active then trQ1.Rollback;
    Q1.Close;
    Q1.SQL.Text := 'select id_cqrlog_main, award from cqrlog_main where award <> '''' and (pota is null or pota = '''')';
    trQ1.StartTransaction;
    Q1.Open;
    while not Q1.EOF do
    begin
      potaVal := ExtractPotaFromAward(Q1.FieldByName('award').AsString);
      if potaVal <> '' then
      begin
        ids.Add(Q1.FieldByName('id_cqrlog_main').AsString);
        potas.Add(potaVal)
      end;
      Q1.Next
    end;
    Q1.Close;
    trQ1.Commit;

    for i := 0 to ids.Count-1 do
    begin
      trQ1.StartTransaction;
      Q1.SQL.Text := 'update cqrlog_main set pota = '+QuotedStr(potas[i])+
                      ' where id_cqrlog_main = '+ids[i];
      if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
      Q1.ExecSQL;
      trQ1.Commit
    end
  finally
    ids.Free;
    potas.Free
  end
end;

procedure TdmData.UpgradeMainDatabase(old_version : Integer);
var
  err : Boolean = False;
  max : Integer;
begin
  if fDebugLevel>=1 then Writeln('[UpgradeMainDatabase] Old version: ', old_version,  '  cDB_MAIN_VER: ', cDB_MAIN_VER);

  if old_version < cDB_MAIN_VER then
  begin
    if trQ1.Active then trQ1.Rollback;
    try try
      if old_version < 2 then
      begin
        trQ1.StartTransaction;
        Q1.SQL.Text := 'alter table cqrlog_main add eqsl_qsl_sent varchar(1) null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        Q1.SQL.Text := 'alter table cqrlog_main add eqsl_qslsdate date null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        Q1.SQL.Text := 'alter table cqrlog_main add eqsl_qsl_rcvd varchar(1) null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        Q1.SQL.Text := 'alter table cqrlog_main add eqsl_qslrdate date null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        trQ1.Commit
      end;

      if old_version < 4 then
      begin
        trQ1.StartTransaction;
        Q1.SQL.Text := 'update cqrlog_main set eqsl_qsl_sent = '+QuotedStr('')+' where eqsl_qsl_sent is null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        Q1.SQL.Text := 'update cqrlog_main set eqsl_qsl_rcvd = '+QuotedStr('')+' where eqsl_qsl_rcvd is null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;

        Q1.SQL.Text := 'update cqrlog_main set qsl_s = '+QuotedStr('')+' where qsl_s is null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        Q1.SQL.Text := 'update cqrlog_main set qsl_r = '+QuotedStr('')+' where qsl_r is null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;

        Q1.SQL.Text := 'update cqrlog_main set lotw_qsls = '+QuotedStr('')+' where lotw_qsls is null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        Q1.SQL.Text := 'update cqrlog_main set lotw_qslr = '+QuotedStr('')+' where lotw_qslr is null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;

        Q1.SQL.Text := 'alter table cqrlog_main change qsl_s qsl_s varchar(3) default '+QuotedStr('')+ 'not null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        Q1.SQL.Text := 'alter table cqrlog_main change qsl_r qsl_r varchar(3) default '+QuotedStr('')+ 'not null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;

        Q1.SQL.Text := 'alter table cqrlog_main change lotw_qsls lotw_qsls varchar(1) default '+QuotedStr('')+ 'not null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        Q1.SQL.Text := 'alter table cqrlog_main change lotw_qslr lotw_qslr varchar(1) default '+QuotedStr('')+ 'not null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;

        Q1.SQL.Text := 'alter table cqrlog_main change eqsl_qsl_sent eqsl_qsl_sent varchar(1) default '+QuotedStr('')+ 'not null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        Q1.SQL.Text := 'alter table cqrlog_main change eqsl_qsl_rcvd eqsl_qsl_rcvd varchar(1) default '+QuotedStr('')+ 'not null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL ;
        trQ1.Commit
      end;

      if old_version < 5 then
      begin
        trQ1.StartTransaction;
        Q1.SQL.Text := 'alter table cqrlog_main change qsl_s qsl_s varchar(4) default '+QuotedStr('')+ ' not null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        trQ1.Commit
      end;

      if old_version < 6 then
      begin
        trQ1.StartTransaction;
        Q1.SQL.Text := 'alter table cqrlog_main change mode mode varchar(10) not null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        trQ1.Commit
      end;

      if old_version < 7 then
      begin
        if not TableExists('log_changes') then
        begin
          trQ1.StartTransaction;
          Q1.SQL.Clear;
          Q1.SQL.Add('CREATE TABLE log_changes (');
          Q1.SQL.Add('  id int NOT NULL AUTO_INCREMENT PRIMARY KEY,');
          Q1.SQL.Add('  id_cqrlog_main int NULL,');
          Q1.SQL.Add('  cmd varchar(10) NOT NULL,');
          Q1.SQL.Add('  qsodate date NULL,');
          Q1.SQL.Add('  time_on varchar(5) NULL,');
          Q1.SQL.Add('  callsign varchar(20) NULL,');
          Q1.SQL.Add('  mode varchar(10) NULL,');
          Q1.SQL.Add('  freq numeric(10,4) NULL,');
          Q1.SQL.Add('  band varchar(6) NULL,');
          Q1.SQL.Add('  old_qsodate date NULL,');
          Q1.SQL.Add('  old_time_on varchar(5) NULL,');
          Q1.SQL.Add('  old_callsign varchar(20) NULL,');
          Q1.SQL.Add('  old_mode varchar(10) NULL,');
          Q1.SQL.Add('  old_freq numeric(10,4) NULL,');
          Q1.SQL.Add('  old_band varchar(6) NULL');
          Q1.SQL.Add(') COLLATE '+QuotedStr('utf8mb4_bin')+';');
          if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
          Q1.ExecSQL;
          trQ1.Commit;

          trQ1.StartTransaction;
          Q1.SQL.Clear;
          Q1.SQL.Add('ALTER TABLE log_changes');
          Q1.SQL.Add('ADD INDEX id_cqrlog_main (id_cqrlog_main);');
          if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
          Q1.ExecSQL;
          trQ1.Commit;

          { version older than 1.8.0 may have all tables in MyISAM engine
            new version has as default InnoDB. Creating Foreign key between
            tables in two different engines fail with error no 150.

            This happen only when user updates from old version where cqrlog_main was created in
            MyISAM engine. I hope this won't happen so often, cqrlog can live without
            this foreign key

          trQ1.StartTransaction;
          Q1.SQL.Clear;
          Q1.SQL.Add('ALTER TABLE log_changes');
          Q1.SQL.Add('ADD FOREIGN KEY (id_cqrlog_main) REFERENCES cqrlog_main (id_cqrlog_main) ON DELETE SET NULL ON UPDATE CASCADE;');
          if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
          Q1.ExecSQL;
          trQ1.Commit
          }
        end;

        if not TableExists('upload_status') then
        begin
          trQ1.StartTransaction;
          Q1.SQL.Clear;
          Q1.SQL.Add('CREATE TABLE upload_status (');
          Q1.SQL.Add('  id int NOT NULL AUTO_INCREMENT PRIMARY KEY,');
          Q1.SQL.Add('  logname varchar(30) NOT NULL,');
          Q1.SQL.Add('  id_log_changes int(11) NULL,');
          Q1.SQL.Add('  FOREIGN KEY (id_log_changes) REFERENCES log_changes (id) ON DELETE SET NULL');
          Q1.SQL.Add(') COLLATE '+QuotedStr('utf8mb4_bin')+';');
          if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
          Q1.ExecSQL;
          trQ1.Commit
        end
      end;

      if old_version < 8 then
      begin
        PrepareEmptyLogUploadStatusTables(Q1);
        trQ1.Commit
      end;

      if old_version < 9 then
      begin
        trQ1.StartTransaction;
        Q1.SQL.Text := 'alter table log_changes add upddeleted int(1) default 0';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        trQ1.Commit
      end;

      if old_version < 10 then
      begin
        trQ1.StartTransaction;
        Q1.SQL.Clear;
        Q1.SQL.Add('CREATE TABLE call_alert (');
        Q1.SQL.Add('  id int NOT NULL AUTO_INCREMENT PRIMARY KEY,');
        Q1.SQL.Add('  callsign varchar(20) NOT NULL,');
        Q1.SQL.Add('  band varchar(6) NULL,');
        Q1.SQL.Add('  mode varchar(10) NULL');
        Q1.SQL.Add(') COLLATE '+QuotedStr('utf8mb4_bin')+';');
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        trQ1.Commit;

        trQ1.StartTransaction;
        Q1.SQL.Text := 'ALTER TABLE call_alert ADD INDEX (id);';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;

        Q1.SQL.Text := 'ALTER TABLE call_alert ADD INDEX (callsign);';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        trQ1.Commit
      end;

      if old_version < 11 then
      begin
        trQ1.StartTransaction;
        Q1.SQL.Clear;
        Q1.SQL.Add('CREATE TABLE freqmem (');
        Q1.SQL.Add('  id int NOT NULL AUTO_INCREMENT PRIMARY KEY,');
        Q1.SQL.Add('  freq numeric(10,4) NOT NULL,');
        Q1.SQL.Add('  mode varchar(10) NOT NULL,');
        Q1.SQL.Add('  bandwidth int NOT NULL,');
        Q1.SQL.Add('  info varchar(25) NULL');      //null makes log backward compatible with old cqrlogs
        Q1.SQL.Add(') COLLATE '+QuotedStr('utf8mb4_bin')+';');
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        trQ1.Commit
      end;

      if old_version < 12 then
      begin
        trQ1.StartTransaction;
        Q1.SQL.Text := 'alter table cqrlog_main change loc loc varchar(10) default ' + QuotedStr('');
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        Q1.SQL.Text := 'alter table cqrlog_main change my_loc my_loc varchar(10) default ' + QuotedStr('');
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        trQ1.Commit
      end;

      if old_version < 14 then
      begin
        trQ1.StartTransaction;
        Q1.SQL.Text := 'alter table cqrlog_main change mode mode varchar(12) not null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        trQ1.Commit;

        trQ1.StartTransaction;
        Q1.SQL.Text := 'alter table log_changes change mode mode varchar(12) null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        trQ1.Commit;

        trQ1.StartTransaction;
        Q1.SQL.Text := 'alter table log_changes change old_mode old_mode varchar(12) null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        trQ1.Commit;

        trQ1.StartTransaction;
        Q1.SQL.Text := 'alter table call_alert change mode mode varchar(12) null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        trQ1.Commit;

        trQ1.StartTransaction;
        Q1.SQL.Text := 'alter table freqmem change mode mode varchar(12) null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;

        trQ1.Commit
      end;

      if (old_version < 15) then
      begin
        trQ1.StartTransaction;
        Q1.SQL.Text := 'alter table cqrlog_main add rxfreq numeric(10,4) null';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        trQ1.Commit;

        trQ1.StartTransaction;
        Q1.SQL.Text := 'alter table cqrlog_main add satellite varchar(30) default '+QuotedStr('');
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        trQ1.Commit;

        trQ1.StartTransaction;
        Q1.SQL.Text := 'alter table cqrlog_main add prop_mode varchar(30) default '+QuotedStr('');
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        trQ1.Commit
      end;

      if (old_version < 16) then
      begin
        if (not FieldExists('cqrlog_main', 'stx')) then
        begin
          trQ1.StartTransaction;
          Q1.SQL.Text := 'alter table cqrlog_main add stx varchar(6) null';
          if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
          Q1.ExecSQL;
          trQ1.Commit;
        end;

        if (not FieldExists('cqrlog_main', 'srx')) then
        begin
          trQ1.StartTransaction;
          Q1.SQL.Text := 'alter table cqrlog_main add srx varchar(6) null';
          if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
          Q1.ExecSQL;
          trQ1.Commit;
        end;


        if (not FieldExists('cqrlog_main', 'stx_string')) then
        begin
          trQ1.StartTransaction;
          Q1.SQL.Text := 'alter table cqrlog_main add stx_string varchar(50) null';
          if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
          Q1.ExecSQL;
          trQ1.Commit;
        end;

        if (not FieldExists('cqrlog_main', 'srx_string')) then
        begin
          trQ1.StartTransaction;
          Q1.SQL.Text := 'alter table cqrlog_main add srx_string varchar(50) null';
          if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
          Q1.ExecSQL;
          trQ1.Commit;
        end;

        if (not FieldExists('cqrlog_main', 'contestname')) then
        begin
          trQ1.StartTransaction;
          Q1.SQL.Text := 'alter table cqrlog_main add contestname varchar(40) null';
          if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
          Q1.ExecSQL;
          trQ1.Commit;
        end;

        trQ1.StartTransaction;
        Q1.SQL.Text := 'alter table log_changes modify cmd varchar(20)';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        trQ1.Commit;

        if (not FieldExists('freqmem', 'info')) then
        begin
          trQ1.StartTransaction;
          Q1.SQL.Text := 'alter table freqmem add info varchar(25) null';
          Q1.ExecSQL;
          trQ1.Commit
        end;
      end;

      if (old_version < 17) then
            begin
              if (not FieldExists('cqrlog_main', 'dok')) then
              begin
                trQ1.StartTransaction;
                Q1.SQL.Text := 'alter table cqrlog_main add dok varchar(12) null';
                if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
                Q1.ExecSQL;
                trQ1.Commit;
              end;
      end;

      if (old_version < 18) then
            begin
              if (not FieldExists('cqrlog_main', 'operator')) then
              begin
                trQ1.StartTransaction;
                Q1.SQL.Text := 'alter table cqrlog_main add operator varchar(20) null';
                if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
                Q1.ExecSQL;
                trQ1.Commit;
              end;
      end;

      if (old_version < 19) then
            begin
              if (ConstraintExists('log_changes', 'log_changes_ibfk_1')) then
              begin
                trQ1.StartTransaction;
                Q1.SQL.Text := 'ALTER TABLE log_changes DROP FOREIGN KEY log_changes_ibfk_1';
                if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
                Q1.ExecSQL;
                trQ1.Commit;
              end;

              // PrepareEmptyLogUploadStatusTables() would have been called
              // for older versions
              if (old_version >= 8) then
              begin
                trQ1.StartTransaction;
                Q1.SQL.Text := 'select max(id) from log_changes';
                Q1.Open;
                max := Q1.Fields[0].AsInteger;
                Q1.Close;
                trQ1.Rollback;
                if (max=0) then  //there is no log_changes table (tnx Tom:Sp2L)
                   Begin
                     PrepareEmptyLogUploadStatusTables(Q1);
                     trQ1.Commit;
                   end
                else
                 begin
                   Q1.SQL.Text := 'insert into upload_status (logname, id_log_changes) values ('+QuotedStr(C_UDPLOG)+','+IntToStr(max)+')';
                   if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
                   Q1.ExecSQL;
                   trQ1.Commit;
                 end;
              end;
      end;

      if (old_version < 20) then   //changes to current log for QRZlog usage
            begin
              trQ1.StartTransaction;
              Q1.SQL.Text := 'DROP TABLE IF EXISTS  id_store';
              if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
              Q1.ExecSQL;
              Q1.SQL.Clear;
              Q1.SQL.Add('CREATE TABLE id_store (');
              Q1.SQL.Add('  id int NOT NULL AUTO_INCREMENT PRIMARY KEY,');
              Q1.SQL.Add('  id_cqrlog_main int(11) NULL,');
              Q1.SQL.Add('  qrz_logid varchar(20) NULL');
              Q1.SQL.Add(') COLLATE '+QuotedStr('utf8mb4_bin')+';');
              if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
              Q1.ExecSQL;
              Q1.SQL.Text := 'CREATE UNIQUE INDEX id_cqrlog_main ON id_store(id_cqrlog_main)';
              if fDebugLevel>=1 then
                 Writeln(Q1.SQL.Text);
              Q1.ExecSQL;
              trQ1.Commit;

              //check there is rows in table first
              trQ1.StartTransaction;
              Q1.SQL.Text := 'select exists (select 1 from upload_status)';
              Q1.Open;
              max := Q1.Fields[0].AsInteger;
              Q1.Close;
              trQ1.Commit;

              if max=1 then  //there are rows  We can add one for QRZlog
                 Begin
                  //Make sure we do not create duplicate line with logname QRZLog (as we can not use "insert into if not exist")
                  trQ1.StartTransaction;
                  Q1.SQL.Text := 'select count(logname) from upload_status where logname="QRZLog"';
                  Q1.Open;
                  max := Q1.Fields[0].AsInteger;
                  Q1.Close;
                  trQ1.Commit;

                  if max=0 then
                   Begin
                    trQ1.StartTransaction;
                    Q1.SQL.Text := 'select max(id) from log_changes';
                    Q1.Open;
                    max := Q1.Fields[0].AsInteger;
                    Q1.Close;
                    Q1.SQL.Text := 'insert into upload_status (logname, id_log_changes) values ('+QuotedStr(C_QRZLOG)+','+IntToStr(max)+')';
                    if fDebugLevel>=1 then
                       Writeln(Q1.SQL.Text);
                    Q1.ExecSQL;
                    trQ1.Commit;
                   end;
                 end;

              trQ1.StartTransaction;
              Q1.SQL.Text := 'ALTER table db_version ADD COLUMN IF NOT EXISTS stop_trigs SMALLINT DEFAULT 0';
              if fDebugLevel>=1 then
                                Writeln(Q1.SQL.Text);
              Q1.ExecSQL;
              trQ1.Commit;

              Q1.SQL.Text := 'select count(trigger_name) as count from information_schema.triggers where trigger_schema = '+ QuotedStr(dmData.DBName);
               if fDebugLevel>=1 then
                   Writeln(Q1.SQL.Text);
               trQ1.StartTransaction;
               Q1.Open;
               max:=Q1.Fields[0].AsInteger;
               Q1.Close;
               trQ1.Rollback;

               if (max > 0 ) then //recreate triggers
                Begin
                trQ1.StartTransaction;
                Q1.SQL.Text := '';
                for max:=0 to dmData.scOnlineLogTriggers.Script.Count-1 do
                begin
                  if Pos('$', dmData.scOnlineLogTriggers.Script.Strings[max]) = 0 then
                    Q1.SQL.Add(dmData.scOnlineLogTriggers.Script.Strings[max])
                  else begin
                    if fDebugLevel>=1 then
                       Writeln(Q1.SQL.Text);
                    Q1.ExecSQL;
                    Q1.SQL.Text := ''
                  end
                end;
                trQ1.Commit;
                end;
            end;

       if old_version < 21 then    //ignorelog to pass by update on defined log
      begin                        //ignore is binary flag (1) in order
        trQ1.StartTransaction;     //HamQTH,CLublog,Hrdlog,Udplog,Qrzlog -> %11111 (Hamlog is MSB, Qrzlog LSB)
        Q1.SQL.Text := 'alter table log_changes add column if not exists ignorelog int(1) default 0';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        trQ1.Commit
      end;

      if old_version < 22 then    //dedicated POTA reference column, ADIF POTA_REF (award field was used for this before)
      begin
        trQ1.StartTransaction;
        Q1.SQL.Text := 'alter table cqrlog_main add column if not exists pota varchar(100) default ''''';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        trQ1.Commit;
        MigrateAwardToPota
      end;

      if TableExists('view_cqrlog_main_by_callsign') then
      begin
        trQ1.StartTransaction;
        Q1.SQL.Text := 'drop view if exists view_cqrlog_main_by_callsign';
        if fDebugLevel>=1 then  Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        trQ1.Commit
      end;

      if TableExists('view_cqrlog_main_by_qsodate') then
      begin
        trQ1.StartTransaction;
        Q1.SQL.Text := 'drop view if exists view_cqrlog_main_by_qsodate';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        trQ1.Commit
      end;

      if TableExists('view_cqrlog_main_by_qsodate_asc') then
      begin
        trQ1.StartTransaction;
        Q1.SQL.Text := 'drop view if exists view_cqrlog_main_by_qsodate_asc';
        if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
        Q1.ExecSQL;
        trQ1.Commit
      end;

      // the views below list runsp and sota: make sure both columns exist first (idempotent; OpenDatabase checks them again)
      trQ1.StartTransaction;
      Q1.SQL.Text := 'alter table cqrlog_main add column if not exists runsp varchar(1) default ''''';
      Q1.ExecSQL;
      Q1.SQL.Text := 'alter table cqrlog_main add column if not exists sota varchar(100) default ''''';
      Q1.ExecSQL;
      trQ1.Commit;

      CreateViews;

      trQ1.StartTransaction;
      Q1.SQL.Text := 'update db_version set nr='+IntToStr(cDB_MAIN_VER);
      if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
      Q1.ExecSQL;
      trQ1.Commit;
    except
      on E : Exception do
      begin
        Application.MessageBox(PChar('Database upgrade crashed with this error:'+LineEnding+E.Message),'Error',mb_ok+mb_IconError);
      end
    end
    finally
      if trQ1.Active then
        trQ1.Rollback
    end
  end;

  //if user wants to receate triggers this is safe point
   if Application.HasOption('fixtriggers') then
     Begin
      trQ1.StartTransaction;
      Q1.SQL.Text := '';
      for max:=0 to dmData.scOnlineLogTriggers.Script.Count-1 do
      begin
        if Pos('$', dmData.scOnlineLogTriggers.Script.Strings[max]) = 0 then
          Q1.SQL.Add(dmData.scOnlineLogTriggers.Script.Strings[max])
        else begin
          if fDebugLevel>=1 then
             Writeln(Q1.SQL.Text);
          Q1.ExecSQL;
          Q1.SQL.Text := ''
        end
      end;
      trQ1.Commit;
      trQ1.Rollback;
      Application.MessageBox('Triggers recreated','Info',mb_ok);
     end;

end;

procedure TdmData.RepairTables(nr : Word);
var
  db : String;
begin
  db := GetProperDBName(nr);
  Q.Close;
  try
    if trQ.Active then trQ.RollBack;
    trQ.StartTransaction;
    Q.SQL.Text := 'select table_name from information_schema.tables where  table_schema='+QuotedStr(db)+' and table_type ='+ QuotedStr('BASE TABLE');
    Q.Open;
    while not Q.Eof do
    begin
      Q1.Close;
      if trQ1.Active then trQ1.Rollback;

      trQ1.StartTransaction;
      Q1.SQL.Text := 'REPAIR TABLE '+db+'.'+Q.Fields[0].AsString;
      if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
      Q1.ExecSQL;
      trQ1.Commit;

      Q.Next
    end
  finally
    dmData.Q1.Close;
    if trQ1.Active then trQ1.Rollback;
    dmData.Q.Close;
    if trQ.Active then trQ.RollBack
  end
end;

procedure TdmData.CreateQSLTmpTable;
var
  i : Integer;
begin
  Q.Close;
  if trQ.Active then
    trQ.Rollback;
  trQ.StartTransaction;
  try try
     Q.SQL.Text := '';
    for i:=0 to scQSLExport.Script.Count-1 do
    begin
      if Pos(';',scQSLExport.Script.Strings[i]) = 0 then
        Q.SQL.Add(scQSLExport.Script.Strings[i])
      else begin
        Q.SQL.Add(scQSLExport.Script.Strings[i]);
        if fDebugLevel>=1 then Writeln(Q.SQL.Text);
        Q.ExecSQL;
        Q.SQL.Text := ''
      end
    end
  except
    trQ.Rollback
  end
  finally
    if trQ.Active then trQ.Commit
  end
//^^ because of bug in  TSQLSript. For the first time creatreates the database,
//second database - no effect. My workaround works. Semicolon is a delimitter.
end;

procedure TdmData.DropQSLTmpTable;
const
  C_SQL = 'DROP TABLE qslexport';
begin
  trQ.StartTransaction;
  Q.SQL.Text := C_SQL;
  Q.ExecSQL;
  trQ.Commit
end;

function TdmData.GetMysqldPath : String;
var
  l : TStringList;
  info : String;
begin
  Writeln(ExtractFilePath(Paramstr(0))  + 'mysqld');
  if FileExistsUTF8(ExtractFilePath(Paramstr(0))  + 'mysqld') then
    Result := ExtractFilePath(Paramstr(0))  + 'mysqld';
  if FileExistsUTF8('/usr/bin/mysqld') then
    Result := '/usr/bin/mysqld';
  if FileExistsUTF8('/usr/bin/mysqld_safe') then //Fedora
    Result := '/usr/bin/mysqld_safe';
  if FileExistsUTF8('/usr/sbin/mysqld') then //openSUSE
    Result := '/usr/sbin/mysqld';
  if Result = '' then  //don't know where mysqld is, so hopefully will be in  $PATH
    Result := 'mysqld'
end;

procedure TdmData.PrepareMysqlConfigFile;
var
  f : TextFile;
  l : TStringList;
  i : Integer;
begin
  if not FileExistsUTF8(fHomeDir+'database'+DirectorySeparator+'mysql.cnf') then
  begin
    AssignFile(f,fHomeDir+'database'+DirectorySeparator+'mysql.cnf');
    Rewrite(f);
    Writeln(f,scMySQLConfig.Script.Text);
    CloseFile(f)
  end
  else begin
    //innodb_additional_mem_pool_size is deprecated in MySQL >= 5.6.3
    //and MySQL in Ubuntu 16.04 doesn't start with this parameter
    //in mysql.cnf
    //it seems I can remove it in all versions of MySQL used by CQRLOG

    l := TStringList.Create;
    try try
      l.LoadFromFile(fHomeDir+'database'+DirectorySeparator+'mysql.cnf');
      i := l.IndexOf('innodb_additional_mem_pool_size=1M');
      if i > -1 then
      begin
        l.Strings[i] := '#innodb_additional_mem_pool_size=1M';
        l.SaveToFile(fHomeDir+'database'+DirectorySeparator+'mysql.cnf')
      end
    except
      on E : Exception do
        Writeln(E.Message)
    end
    finally
      FreeAndNil(l);
    end
  end
end;

procedure TdmData.StartMysqldProcess;
var
  mysqld    : String;
  Connected : Boolean = False;
  Tryies    : Word = 0;
  index     :integer;
  paramList :TStringList;

begin
  mysqld := GetMysqldPath;
  PrepareMysqlConfigFile;
  MySQLProcess := TProcess.Create(nil);
  MySQLProcess.Executable := mysqld;
  index:=0;
  paramList := TStringList.Create;
  paramList.Delimiter := ' ';
  paramList.DelimitedText := (' --defaults-file='+fHomeDir+'database/'+'mysql.cnf'+
                              ' --datadir='+fHomeDir+'database/'+
                              ' --socket='+fHomeDir+'database/sock'+
                              ' --port=64000');
  MySQLProcess.Parameters.Clear;
  while index < paramList.Count do
  begin
    MySQLProcess.Parameters.Add(paramList[index]);
    inc(index);
  end;
  paramList.Free;

  if dmData.DebugLevel>=1 then Writeln('MySQLProcess.Executable: ',MySQLProcess.Executable,' Parameters: ',MySQLProcess.Parameters.Text);
  MySQLProcess.Execute;

  MySqlLocalRunning:= MySQLProcess.Running;
  if MainCon.Connected then
    MainCon.Connected := False;

  MainCon.HostName     := '127.0.0.1';
  MainCon.Params.Text  := 'Port=64000';
  MainCon.DatabaseName := 'information_schema';
  MainCon.UserName     := 'cqrlog';
  MainCon.Password     := 'cqrlog';

  while true do
  begin
    try try
      Connected := True;
      inc(Tryies);
      MainCon.Connected := True
    except
      on E : Exception do
      begin
        if fDebugLevel>=1 then Writeln('Trying to connect to database');
        Sleep(1000);
        Connected := False;
        if fDebugLevel>=1 then Writeln(E.Message);
        if fDebugLevel>=1 then Writeln('Trying:',Tryies);
	if (Tryies > 7) then
	  Break
	else
          Continue
      end
    end
    finally
      MainCon.Connected := False
    end;
    if Connected or (Tryies>5) then break
  end;
  MainCon.DatabaseName := '';
  if not Connected then
  begin
    with TfrmDbError.Create(nil) do
    try
      ShowModal
    finally
      Free
    end
  end
end;

function TdmData.BandModFromFreq(freq : String;var mode,band : String) : Boolean;
var
  tmp : Extended;
  cw, ssb : Extended;
begin
  Result := False;
  if (freq = '') then
    exit;
  if not TryStrToFloat(freq,tmp) then
    exit;
  tmp := tmp/1000;
  freq := FloatToStr(tmp);

  qBands.Close;
  qBands.SQL.Text := 'SELECT * FROM cqrlog_common.bands where (b_begin <='+freq+' AND b_end >='+
                      freq+') ORDER BY b_begin';
  if dmData.DebugLevel >= 1 then
    Writeln(qBands.SQL.Text);
  if trBands.Active then
    trBands.RollBack;
  trBands.StartTransaction;
  qBands.Open;
  qBands.Last;   //to get proper record count
  if dmData.DebugLevel>=1 then Writeln('qBands.RecorfdCount: ',qBands.RecordCount);
  if qBands.RecordCount = 0 then
    exit;
  qBands.First;
  band := qBands.Fields[1].AsString;
  cw   := qBands.Fields[4].AsFloat;
  ssb  := qBands.Fields[6].AsFloat;

  Result := True;
  if (tmp <= cw) then
    mode := 'CW'
  else begin
    if (tmp >= ssb) then
      mode := 'SSB'
    else
      mode := 'RTTY';
  end;
  if dmData.DebugLevel>=1 then Writeln('TdmData.BandModFromFreq:',Result,' cw ',FloatToStr(cw),' ssb ',FloatToStr(ssb))
end;

function TdmData.TriggersExistsOnCqrlog_main : Boolean;
const
  C_SEL = 'show triggers from %s';
begin
  Q.Close;
  if trQ.Active then trQ.Rollback;
  try
    Q.SQL.Text := Format(C_SEL,[fDBName]);
    Q.Open;
    Result := Q.RecordCount > 0
  finally
    Q.Close;
    trQ.RollBack
  end
end;

procedure TdmData.DeleteCallAlert(const id : Integer);
const
  C_DEL = 'delete from call_alert where id = %d';
begin
  Q1.Close;
  if trQ1.Active then trQ1.Rollback;
  try
    trQ1.StartTransaction;
    Q1.SQL.Text := Format(C_DEL,[id]);
    if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
    Q1.ExecSQL
  finally
    trQ1.Commit;
    Q1.Close
  end
end;

procedure TdmData.AddCallAlert(const callsign, band, mode : String);
const
  C_INS = 'insert into call_alert(callsign,mode,band) values (:callsign,:mode,:band)';
begin
  Q1.Close;
  if trQ1.Active then trQ1.Rollback;
  try
    trQ1.StartTransaction;
    Q1.SQL.Text := C_INS;
    if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
    Q1.Prepare;
    Q1.Params[0].AsString := callsign;
    Q1.Params[1].AsString := mode;
    Q1.Params[2].AsString := band;
    Q1.ExecSQL
  finally
    trQ1.Commit;
    Q1.Close
  end
end;

procedure TdmData.EditCallAlert(const id : Integer; const callsign, band, mode : String);
const
  C_UPD = 'update call_alert set callsign=:callsing,band =:band,mode =:mode where id=:id';
var
  i : Integer;
begin
  Q1.Close;
  if trQ1.Active then trQ1.Rollback;
  try
    trQ1.StartTransaction;
    Q1.SQL.Text := C_UPD;
    if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
    Q1.Prepare;
    Q1.Params[0].AsString  := callsign;
    Q1.Params[1].AsString  := band;
    Q1.Params[2].AsString  := mode;
    Q1.Params[3].AsInteger := id;
    if fDebugLevel>-1 then
    begin
      for i:=0 to Q1.Params.Count-1 do
        Writeln(Q1.Params[i].Name,':',Q1.Params[i].Value)
    end;
    Q1.ExecSQL
  finally
    trQ1.Commit;
    Q1.Close
  end
end;

function TdmData.GetLastAllertCallId(const callsign,band,mode : String) : Integer;
const
  C_SEL = 'select max(id) from call_alert where (callsign=%s) and (band=%s) and (mode=%s)';
begin
  Q1.Close;
  if trQ1.Active then trQ1.Rollback;
  try
    trQ1.StartTransaction;
    Q1.SQL.Text := Format(C_SEL,[QuotedStr(callsign),QuotedStr(band),QuotedStr(mode)]);
    if fDebugLevel>=1 then Writeln(Q1.SQL.Text);
    Q1.Open;
    Result := Q1.Fields[0].AsInteger
  finally
    trQ1.Rollback;
    Q1.Close
  end
end;

procedure TdmData.DeleteOldConfigFiles;
var
  res: byte;
  SearchRec: TSearchRec;
begin
  res := FindFirst(fHomeDir + '*cqrlog.cfg', faAnyFile, SearchRec);
  while Res = 0 do
  begin
    if FileExists(fHomeDir + SearchRec.Name) then
      DeleteFile(fHomeDir + SearchRec.Name);
    if fDebugLevel>=1 then
      Writeln('Deleting config file: ',SearchRec.Name);
    Res := FindNext(SearchRec)
  end;
  FindClose(SearchRec)
end;

procedure TdmData.MarkAllAsUploadedToeQSL;
const
  C_UPD = 'update cqrlog_main set eqsl_qsl_sent = %s,eqsl_qslsdate=%s where (eqsl_qsl_sent="" and eqsl_qslsdate is NULL)';
begin
  Q1.Close;
  if trQ1.Active then
    trQ1.Active := False;
  try try
    Q1.SQL.Text := Format(C_UPD,[QuotedStr('Y'),QuotedStr(dmUtils.DateToSQLIteDate(now))]);
    Q1.ExecSQL
  except
    trQ1.Rollback
  end
  finally
    if trQ1.Active then
      trQ1.Commit;
    InvalidateCountCache;     //upload flags can be part of a filter
    Q.Close
  end
end;
procedure TdmData.MarkAllAsUploadedToLoTW;
const
  C_UPD = 'update cqrlog_main set lotw_qsls = %s, lotw_qslsdate = %s where (lotw_qsls="" and lotw_qslsdate is NULL)';
begin
  Q1.Close;
  if trQ1.Active then
    trQ1.Active := False;
  try try
    Q1.SQL.Text := Format(C_UPD,[QuotedStr('Y'),QuotedStr(dmUtils.DateToSQLIteDate(now))]);
    Q1.ExecSQL
  except
    trQ1.Rollback
  end
  finally
    if trQ1.Active then
      trQ1.Commit;
    InvalidateCountCache;     //upload flags can be part of a filter
    Q.Close
  end
end;

function TdmData.TableExists(TableName : String) : Boolean;
const
  C_SEL = 'select table_name from information_schema.tables where table_schema=%s and table_name=%s';
var
  t  : TSQLQuery;
  tr : TSQLTransaction;
begin
  Result := True;
  t := TSQLQuery.Create(nil);
  tr := TSQLTransaction.Create(nil);
  try
    t.Transaction := tr;
    tr.DataBase   := MainCon;
    t.DataBase    := MainCon;

    t.SQL.Text := Format(C_SEL,[QuotedStr(fDBName),QuotedStr(TableName)]);
    if fDebugLevel>=1 then Writeln(t.SQL.Text);
    t.Open;
    Result := t.RecordCount>0
  finally
    t.Close;
    tr.Rollback;
    FreeAndNil(t);
    FreeAndNil(tr)
  end
end;

function TdmData.FieldExists(TableName, FieldName : String) : Boolean;
const
  C_SEL = 'select column_name from information_schema.columns where table_schema=%s and table_name=%s and column_name=%s';
var
  t  : TSQLQuery;
  tr : TSQLTransaction;
begin
  Result := True;
  t := TSQLQuery.Create(nil);
  tr := TSQLTransaction.Create(nil);
  try
    t.Transaction := tr;
    tr.DataBase   := MainCon;
    t.DataBase    := MainCon;

    t.SQL.Text := Format(C_SEL,[QuotedStr(fDBName),QuotedStr(TableName), QuotedStr(FieldName)]);
    if fDebugLevel>=1 then Writeln(t.SQL.Text);
    t.Open;
    Result := t.RecordCount>0
  finally
    t.Close;
    tr.Rollback;
    FreeAndNil(t);
    FreeAndNil(tr)
  end
end;

function TdmData.ConstraintExists(TableName, ConstraintName : String) : Boolean;
const
  C_SEL = 'select constraint_name from information_schema.table_constraints where table_schema=%s and table_name=%s and constraint_name=%s';
var
  t  : TSQLQuery;
  tr : TSQLTransaction;
begin
  Result := True;
  t := TSQLQuery.Create(nil);
  tr := TSQLTransaction.Create(nil);
  try
    t.Transaction := tr;
    tr.DataBase   := MainCon;
    t.DataBase    := MainCon;

    t.SQL.Text := Format(C_SEL,[QuotedStr(fDBName),QuotedStr(TableName), QuotedStr(ConstraintName)]);
    if fDebugLevel>=1 then
                      Writeln(t.SQL.Text);
    t.Open;
    Result := t.RecordCount>0
  finally
    t.Close;
    tr.Rollback;
    FreeAndNil(t);
    FreeAndNil(tr)
  end
end;


procedure TdmData.PrepareEmptyLogUploadStatusTables(lQ : TSQLQuery);

begin

  lQ.SQL.Text := 'insert into log_changes (id,cmd) values(1,'+QuotedStr(C_ALLDONE)+')';
  if fDebugLevel>=1 then Writeln(lQ.SQL.Text);
  lQ.ExecSQL;

  lQ.SQL.Text := 'insert into upload_status (logname, id_log_changes) values ('+QuotedStr(C_HAMQTH)+',1)';
  if fDebugLevel>=1 then Writeln(lQ.SQL.Text);
  lQ.ExecSQL;

  lQ.SQL.Text := 'insert into upload_status (logname, id_log_changes) values ('+QuotedStr(C_CLUBLOG)+',1)';
  if fDebugLevel>=1 then Writeln(lQ.SQL.Text);
  lQ.ExecSQL;

  lQ.SQL.Text := 'insert into upload_status (logname, id_log_changes) values ('+QuotedStr(C_HRDLOG)+',1)';
  if fDebugLevel>=1 then Writeln(lQ.SQL.Text);
  lQ.ExecSQL;

  lQ.SQL.Text := 'insert into upload_status (logname, id_log_changes) values ('+QuotedStr(C_UDPLOG)+',1)';
  if fDebugLevel>=1 then Writeln(lQ.SQL.Text);
  lQ.ExecSQL;

  lQ.SQL.Text := 'insert into upload_status (logname, id_log_changes) values ('+QuotedStr(C_QRZLOG)+',1)';
  if fDebugLevel>=1 then Writeln(lQ.SQL.Text);
  lQ.ExecSQL;

end;


{
eqsl_qsl_sent varchar(1) default '' not null,
eqsl_qslsdate date default null,
}
procedure TdmData.RemoveeQSLUploadedFlag(id : Integer);
const
  C_UPD = 'update cqrlog_main set eqsl_qsl_sent=%s,eqsl_qslsdate=NULL where id_cqrlog_main=%d';
var
  t  : TSQLQuery;
begin
  t := TSQLQuery.Create(nil);
  try try
    dmLogUpload.DisableOnlineLogSupport;

    t.DataBase    := MainCon;

    t.SQL.Text := Format(C_UPD,[QuotedStr(''),id]);
    if fDebugLevel>=1 then Writeln(t.SQL.Text);
    t.ExecSQL
  except
    on E : Exception do
      Writeln(E.Message);
  end;
  finally

    InvalidateCountCache;     //upload flags can be part of a filter
    if dmLogUpload.LogUploadEnabled then
      dmLogUpload.EnableOnlineLogSupport(False,False); //restore, but do not delete pending
    t.Free;
  end
end;

{
lotw_qslsdate DATE default null,
lotw_qsls VARCHAR(3) DEFAULT '' not null,
}
procedure TdmData.RemoveLoTWUploadedFlag(id : Integer);
const
  C_UPD = 'update cqrlog_main set lotw_qsls=%s,lotw_qslsdate=NULL where id_cqrlog_main=%d';
var
  t  : TSQLQuery;
begin
  t := TSQLQuery.Create(nil);
  try try
    dmLogUpload.DisableOnlineLogSupport;

    t.DataBase    := MainCon;

    t.SQL.Text := Format(C_UPD,[QuotedStr(''),id]);
    if fDebugLevel>=1 then Writeln(t.SQL.Text);
    t.ExecSQL
  except
    on E : Exception do
      Writeln(E.Message);
  end;
  finally
    InvalidateCountCache;     //upload flags can be part of a filter
    if dmLogUpload.LogUploadEnabled then
      dmLogUpload.EnableOnlineLogSupport(False,False); //restore, but do not delete pending
    t.Free;
  end
end;

procedure TdmData.ClearRbnMonCache;
begin
  // 20260820: called whenever a QSO is added/edited so the RBN monitor's
  // "already in log / DXCC status" caches don't return stale results.
  if Assigned(FIsCallInLogRCache) then
    FIsCallInLogRCache.Clear;
  if Assigned(FIsCallInLogRCalls) then
    FIsCallInLogRCalls.Clear;
  if Assigned(FRbnMonDXCCInfoCache) then
    FRbnMonDXCCInfoCache.Clear;
  if Assigned(FRbnWorked) then
    FRbnWorked.Clear;
  FRbnWorkedValid := False;   //filled again by the next look-up (one query)
  InvalidateCountCache;       //called at the same events (QSO saved/edited/deleted/imported, log switch)
end;

// A QSO was INSERTED (SaveQSO). Only the answers it can change are dropped, the rest of the RBN look-up caches stays:
//  - IsCallInLogR: the entries of this call (latest QSO time per band/mode) and its "all combinations known" marker
//  - RbnMonDXCCInfo: the answers of this DXCC entity (adif|...), the new QSO can turn "new country/band/mode" into worked
//  - the worked summary gets the new (adif, band, mode) entry (QSL received = qsl_r 'Q'; a new QSO has no LoTW confirmation)
// Edits, deletes, imports and QSL/LoTW marks still use InvalidateWorkedCaches (everything).
procedure TdmData.NoteQsoAdded(const ACall, ABand, AMode : String; AAdif : Integer; AQslQ : Boolean; const AContest : String = '');
var
  Keys   : TStringList;
  Prefix : String;
  i      : Integer;
  Pair   : specialize TPair<String,String>;
  CountWas : Boolean;
  CountKey : String;
  CountVal : Integer;
begin
  ClearContestWorkedCache;
  CountWas := FCntQsoOk;
  CountKey := FCntQsoKey;
  CountVal := FCntQso;
  InvalidateCountCache;
  // a saved QSO is exactly one more row of the unfiltered log, and of the filter "this contest" (the filter the
  // contest window sets): the known count is carried on instead of counting again (a count over the filtered view
  // costs 0.17 s on 21k QSOs, and it was dropped by every Save). Any other filter is recounted as before.
  if CountWas and ((CountKey = 'N') or
     ((AContest <> '') and (CountKey = 'F|SELECT * FROM view_cqrlog_main_by_qsodate WHERE contestname=' + QuotedSqlStr(AContest)))) then
  begin
    FCntQso    := CountVal + 1;
    FCntQsoKey := CountKey;
    FCntQsoOk  := True
  end;
  Keys := TStringList.Create;
  try
    Prefix := UpperCase(ACall) + '|';
    if Assigned(FIsCallInLogRCalls) then
      FIsCallInLogRCalls.Remove(UpperCase(ACall));
    if Assigned(FIsCallInLogRCache) then
    begin
      for Pair in FIsCallInLogRCache do
        if Copy(Pair.Key, 1, Length(Prefix)) = Prefix then
          Keys.Add(Pair.Key);
      for i := 0 to Keys.Count - 1 do
        FIsCallInLogRCache.Remove(Keys[i])
    end;
    Keys.Clear;
    if Assigned(FRbnMonDXCCInfoCache) then
    begin
      Prefix := IntToStr(AAdif) + '|';
      for Pair in FRbnMonDXCCInfoCache do
        if Copy(Pair.Key, 1, Length(Prefix)) = Prefix then
          Keys.Add(Pair.Key);
      for i := 0 to Keys.Count - 1 do
        FRbnMonDXCCInfoCache.Remove(Keys[i])
    end
  finally
    Keys.Free
  end;
  if FRbnWorkedValid and Assigned(FRbnWorked) and (AAdif <> 0) then
    FRbnWorked.Add(AAdif, ABand, AMode, AQslQ, False)
end;

procedure TdmData.InvalidateWorkedCaches;
begin
  //every cache whose answers depend on the contents of the log (RBN monitor look-ups, count cache,
  //Band map contest-worked stars)
  ClearRbnMonCache;
  ClearContestWorkedCache
end;

function TdmData.DataGeneration : Cardinal;
begin
  Result := FDataGen
end;

procedure TdmData.InvalidateCountCache;
begin
  Inc(FDataGen);
  FCntQsoOk  := False;
  FCntDxccOk := False;
  FCntCmfOk  := False;
  FCntDistOk := False
end;

function TdmData.QSOCountCached : Integer;
var
  key : String;
begin
  // a filter changes the number, so the filter SQL is part of the key
  if IsFilter then
    key := 'F|' + qCQRLOG.SQL.Text
  else
    key := 'N';
  if not (FCntQsoOk and (FCntQsoKey = key)) then
  begin
    FCntQso    := GetQSOCount;
    FCntQsoKey := key;
    FCntQsoOk  := True
  end;
  Result := FCntQso
end;

procedure TdmData.QSODistanceSumCached(var SumDist:int64;var LongestDist:integer;var MainLocCount:Integer);
var
  key : String;
begin
  if IsFilter then
    key := 'F|' + qCQRLOG.SQL.Text
  else
    key := 'N';
  if not (FCntDistOk and (FCntDistKey = key)) then
  begin
    GetQSODistanceSum(FCntDistSum,FCntLongest,FCntLocCount);
    FCntDistKey := key;
    FCntDistOk  := True
  end;
  SumDist      := FCntDistSum;
  LongestDist  := FCntLongest;
  MainLocCount := FCntLocCount
end;

function TdmData.DXCCCountCached : Integer;
var
  key : String;
begin
  // same inputs as TdmDXCC.DXCCCount: ShowDeleted and (when deleted ones are hidden) the deleted-DXCC list
  if cqrini.ReadBool('Program','ShowDeleted',False) then
    key := 'D'
  else
    key := 'H|' + dmDXCC.GetDelDXCCAdifList;
  if not (FCntDxccOk and (FCntDxccKey = key)) then
  begin
    FCntDxcc    := dmDXCC.DXCCCount;
    FCntDxccKey := key;
    FCntDxccOk  := True
  end;
  Result := FCntDxcc
end;

function TdmData.DXCCCmfCountCached : Integer;
var
  key : String;
begin
  // same inputs as TdmDXCC.DXCCCmfCount
  key := BoolToStr(cqrini.ReadBool('Program','ShowDeleted',False),'1','0') +
         BoolToStr(cqrini.ReadBool('LoTW','IncLoTWDXCC',False),'1','0');
  if not (FCntCmfOk and (FCntCmfKey = key)) then
  begin
    FCntCmf    := dmDXCC.DXCCCmfCount;
    FCntCmfKey := key;
    FCntCmfOk  := True
  end;
  Result := FCntCmf
end;

procedure TdmData.ClearContestWorkedCache;
begin
  // called whenever a QSO is added/edited so IsCallWorkedInContest doesn't
  // keep returning a stale "not worked" for a call just logged
  if Assigned(FIsCallWorkedInContestCache) then
    FIsCallWorkedInContestCache.Clear;
end;

//the text of an index of RbnMonDXCCInfo
function RbnDxccText(index : Integer) : String;
begin
  case index of
    0 : Result := 'Confirmed country!!';
    1 : Result := 'New country!!';
    2 : Result := 'New band country!!';
    3 : Result := 'New mode country!!';
    4 : Result := 'QSL needed !!';
    else Result := 'Unknown country'
  end
end;

//One GROUP BY query gives everything the old chain of four "... LIMIT 1" queries asked for every entity/band/mode
//separately: (adif, band, mode) with "any QSL received" and "any LoTW confirmation". The index lives in memory until a
//QSO is saved/edited/deleted/imported or the log is switched (ClearRbnMonCache).
function TdmData.LoadRbnWorked : Boolean;
begin
  Result := False;
  FRbnWorked.Clear;
  if trRbnMon.Active then
    trRbnMon.Rollback;
  try try
    qRbnMon.Close;
    qRbnMon.SQL.Text := 'SELECT adif, band, mode, MAX(qsl_r="Q"), MAX(lotw_qslr="L") FROM '+dmData.DBName+
                        '.cqrlog_main WHERE adif<>0 GROUP BY adif, band, mode';
    trRbnMon.StartTransaction;
    qRbnMon.Open;
    while not qRbnMon.EOF do
    begin
      FRbnWorked.Add(qRbnMon.Fields[0].AsInteger, qRbnMon.Fields[1].AsString, qRbnMon.Fields[2].AsString,
                     qRbnMon.Fields[3].AsInteger <> 0, qRbnMon.Fields[4].AsInteger <> 0);
      qRbnMon.Next
    end;
    Result := True
  except
    on E : Exception do
    begin
      Writeln('RBN monitor: reading the worked summary failed: ',E.Message);
      FRbnWorked.Clear
    end
  end
  finally
    qRbnMon.Close;
    if trRbnMon.Active then
      trRbnMon.Rollback
  end
end;

//The old way, kept as the fallback: the four questions in ONE round trip (UNION ALL of the four LIMIT 1 queries, the
//lowest level that answers wins). Returns the index of RbnMonDXCCInfo.
function TdmData.RbnMonDXCCInfoOneQuery(adif : Word; band, mode : String; DxccWithLoTW : Boolean) : Integer;
var
  sAdif, tbl, cfm : String;
  lvl : Integer;

  function Rank(l : Integer) : Integer;
  begin
    case l of
      0 : Result := 0;
      4 : Result := 1;
      3 : Result := 2;
      2 : Result := 3;
      else Result := 4
    end
  end;

begin
  Result := 1;
  sAdif := IntToStr(adif);
  tbl   := dmData.DBName+'.cqrlog_main WHERE adif='+sAdif;
  if DxccWithLoTW then
    cfm := '((qsl_r="Q") OR (lotw_qslr="L"))'
  else
    cfm := '(qsl_r="Q")';
  if trRbnMon.Active then
    trRbnMon.Rollback;
  try try
    qRbnMon.Close;
    qRbnMon.SQL.Text :=
      '(SELECT 0 FROM '+tbl+' AND band='+QuotedStr(band)+' AND '+cfm+' AND mode='+QuotedStr(mode)+' LIMIT 1) UNION ALL '+
      '(SELECT 4 FROM '+tbl+' AND band='+QuotedStr(band)+' AND mode='+QuotedStr(mode)+' LIMIT 1) UNION ALL '+
      '(SELECT 3 FROM '+tbl+' AND band='+QuotedStr(band)+' LIMIT 1) UNION ALL '+
      '(SELECT 2 FROM '+tbl+' LIMIT 1)';
    trRbnMon.StartTransaction;
    qRbnMon.Open;
    while not qRbnMon.EOF do
    begin
      lvl := qRbnMon.Fields[0].AsInteger;
      //0 confirmed beats 4 QSL needed beats 3 new mode beats 2 new band; no row at all = new country (1)
      if Rank(lvl) < Rank(Result) then
        Result := lvl;
      qRbnMon.Next
    end
  except
    on E : Exception do
      Writeln(E.Message)
  end
  finally
    qRbnMon.Close;
    if trRbnMon.Active then
      trRbnMon.Rollback
  end
end;

function TdmData.RbnMonDXCCInfo(adif : Word; band, mode : String;DxccWithLoTW:Boolean; var index : integer) : String;
var
  cacheKey : String;
  cached   : String;
  sepPos   : Integer;
begin

  // index : 0 - unknown country, no qsl needed   (0 is also "Confirmed country!!")
  // index : 1 - New country
  // index : 2 - New band country
  // index : 3 - New mode country
  // index : 4 - QSL needed
  if (adif = 0) then
  begin
    Result := 'Unknown country';
    index  := 0;
    exit
  end;

  cacheKey := IntToStr(adif)+'|'+band+'|'+mode+'|'+BoolToStr(DxccWithLoTW);
  if Assigned(FRbnMonDXCCInfoCache) and FRbnMonDXCCInfoCache.TryGetValue(cacheKey, cached) then
  begin
    sepPos := Pos('|', cached);
    Result := Copy(cached, 1, sepPos-1);
    index  := StrToIntDef(Copy(cached, sepPos+1, Length(cached)), 1);
    exit
  end;

  if (not FRbnWorkedValid) and LoadRbnWorked then
    FRbnWorkedValid := True;
  if FRbnWorkedValid then
    index := FRbnWorked.Level(adif, band, mode, DxccWithLoTW)
  else
    index := RbnMonDXCCInfoOneQuery(adif, band, mode, DxccWithLoTW);   //no summary: ask the server
  Result := RbnDxccText(index);

  if Assigned(FRbnMonDXCCInfoCache) then
    FRbnMonDXCCInfoCache.AddOrSetValue(cacheKey, Result+'|'+IntToStr(index));
end;

procedure TdmData.RbnBatchBegin;
begin
  FRbnBatch := True
end;

procedure TdmData.RbnBatchEnd;
begin
  FRbnBatch := False;
  if trQCallInLogR.Active then
    trQCallInLogR.Rollback
end;
function TdmData.WsjtMonDXCCInfo(adif : Word; band, mode : String;DxccWithLoTW:Boolean; var index : integer) : String;
var
  sAdif  : String = '';
begin

  // index : 0 - unknown country, no qsl needed
  // index : 1 - New country
  // index : 2 - New band country
  // index : 3 - New mode country
  // index : 4 - QSL needed
  if (adif = 0) then
  begin
    Result := 'Unknown country';
    index  := 0;
    exit
  end;
  index := 1;
  sAdif := IntToStr(adif);

  if trQstate.Active then
    trQstate.Rollback;

  try try
    if DxccWithLoTW then
      Qstate.SQL.Text := 'SELECT id_cqrlog_main FROM '+dmData.DBName+'.cqrlog_main WHERE adif='+sAdif+
                          ' AND band='+QuotedStr(band)+' AND ((qsl_r="Q") OR (lotw_qslr="L")) AND mode='+QuotedStr(mode)+' LIMIT 1'
    else
      Qstate.SQL.Text := 'SELECT id_cqrlog_main FROM '+dmData.DBName+'.cqrlog_main WHERE adif='+sAdif+
                          ' AND band='+QuotedStr(band)+' AND qsl_r="Q" AND mode='+QuotedStr(mode)+' LIMIT 1';
    trQstate.StartTransaction;
    Qstate.Open;
    if Qstate.Fields[0].AsInteger > 0 then
    begin
      Result := 'Confirmed country!!';
      index  := 0
    end
    else begin
      Qstate.Close;
      Qstate.SQL.Text := 'SELECT id_cqrlog_main FROM '+dmData.DBName+'.cqrlog_main WHERE adif='+sAdif+
                          ' AND band='+QuotedStr(band)+' AND mode='+QuotedStr(mode)+' LIMIT 1';
      Qstate.Open;
      if Qstate.Fields[0].AsInteger > 0 then
      begin
        Result := 'QSL needed !!';
        index := 4
      end
      else begin
        Qstate.Close;
        Qstate.SQL.Text := 'SELECT id_cqrlog_main FROM '+dmData.DBName+'.cqrlog_main WHERE adif='+sAdif+
                            ' AND band='+QuotedStr(band)+' LIMIT 1';
        Qstate.Open;
        if Qstate.Fields[0].AsInteger > 0 then
        begin
          Result := 'New mode country!!';
          index  := 3
        end
        else begin
          Qstate.Close;
          Qstate.SQL.Text := 'SELECT id_cqrlog_main FROM '+dmData.DBName+'.cqrlog_main WHERE adif='+sAdif+' LIMIT 1';
          Qstate.Open;
          if Qstate.Fields[0].AsInteger>0 then
          begin
            Result := 'New band country!!';
            index  := 2
          end
          else begin
            Result := 'New country!!';
            index  := 1
          end
        end
      end
    end
  except
    on E : Exception do
      Writeln(E.Message)
  end
  finally
    Qstate.Close;
    trQstate.Rollback
  end;
end;

function TdmData.IsCallInLogB(callsign,band,mode,LastDate,LastTime : String) : Boolean;    //IsCallInLog Bandmap
var
  sql : String;
begin
    Result := False;
    if trQCallInLogB.Active then trQCallInLogB.Rollback;
    QCallInLogB.Close;

    //this ugly query is because I made a stupid mistake when stored qsodate and time_on as Varchar(), now it's probably
    //too late to rewrite it (Petr, OK2CQR)
    sql := 'select id_cqrlog_main from cqrlog_main where (callsign= '+QuotedStr(callsign)+') and (band = '+QuotedStr(band)+') '+
           'and (mode = '+QuotedStr(mode)+') and (str_to_date(concat(qsodate,'+QuotedStr(' ')+',time_on), '+
           QuotedStr('%Y-%m-%d %H:%i')+')) > str_to_date('+QuotedStr(LastDate+' '+LastTime)+', '+QuotedStr('%Y-%m-%d %H:%i')+')';
    QCallInLogB.SQL.Text := sql;
    if fDebugLevel>=1 then
                      Writeln(QCallInLogB.SQL.Text);
    QCallInLogB.Open;
    Result := QCallInLogB.RecordCount > 0 ;
    if fDebugLevel>=1 then
                      writeln ('IsInLog from BandMap call:',callsign,' Band:',band, ' mode:',mode,' LDate:',Lastdate,' Ltime:',LastTime,' ',Result);
    QCallInLogB.Close;
    trQCallInLogB.RollBack;
end;

// Fills the IsCallWorkedInContest cache for many slots with ONE select per 100 calls (instead of one per slot): the
// QSOs of those calls since "Dupe check from" (same contest-name clause as ContestDupeSql) are read and every slot is
// decided in memory by the same rule as the single select (call; band when UseBand; mode CATEGORY when UseMode). The
// answers are stored under the same cache key, so the following IsCallWorkedInContest calls only hit the cache.
procedure TdmData.PrefetchContestWorked(const Calls, Bands, Modes : array of String; UseBand, UseMode : Boolean);
const
  C_CHUNK = 100;
type
  TQso = record Call, Band, Mode : String; ModeNull : Boolean; end;
var
  Keys      : array of String;
  Todo      : array of Integer;
  Qsos      : array of TQso;
  i, j, n, k, c0 : Integer;
  cached, ok : Boolean;
  inList, head, tail, cat : String;
  Seen      : TStringList;

  function ModeFits(const q : TQso; const ACat : String) : Boolean;
  begin
    if q.ModeNull then exit(False);                       // mode [not] in (...) is NULL for a NULL mode
    if ACat = 'CW' then Result := (q.Mode = 'CW') or (q.Mode = 'CWR')
    else if ACat = 'PHONE' then
      Result := (q.Mode = 'SSB') or (q.Mode = 'USB') or (q.Mode = 'LSB') or (q.Mode = 'FM') or (q.Mode = 'AM') or (q.Mode = 'DIGITALVOICE')
    else
      Result := not ((q.Mode = 'CW') or (q.Mode = 'CWR') or (q.Mode = 'SSB') or (q.Mode = 'USB') or (q.Mode = 'LSB') or
                     (q.Mode = 'FM') or (q.Mode = 'AM') or (q.Mode = 'DIGITALVOICE'));
  end;

begin
  if (not Assigned(FIsCallWorkedInContestCache)) or (Length(Calls) = 0) then exit;
  SetLength(Keys, Length(Calls));
  SetLength(Todo, 0);
  for i := 0 to High(Calls) do
  begin
    Keys[i] := dmUtils.ContestDupeSql(Calls[i], Bands[i], Modes[i], UseBand, UseMode);
    if not FIsCallWorkedInContestCache.TryGetValue(Keys[i], cached) then
    begin
      SetLength(Todo, Length(Todo) + 1);
      Todo[High(Todo)] := i;
    end;
  end;
  if Length(Todo) = 0 then exit;

  head := 'select distinct callsign, band, mode from cqrlog_main where callsign in (';
  tail := ') and qsodate >= '+QuotedStr(cqrini.ReadString('frmContest', 'DupeFrom', '1900-01-01'))+
          dmUtils.ContestDupeNameClause;
  Seen := TStringList.Create;
  try
    Seen.Sorted := True; Seen.Duplicates := dupIgnore; Seen.CaseSensitive := True;
    for i := 0 to High(Todo) do
      Seen.Add(Calls[Todo[i]]);
    n := 0;
    SetLength(Qsos, 0);
    c0 := 0;
    while c0 < Seen.Count do
    begin
      inList := '';
      k := c0;
      while (k < Seen.Count) and (k < c0 + C_CHUNK) do
      begin
        if inList <> '' then inList := inList + ',';
        inList := inList + QuotedSqlStr(Seen[k]);
        Inc(k);
      end;
      c0 := k;
      if trQCallInLogB.Active then trQCallInLogB.Rollback;
      QCallInLogB.Close;
      QCallInLogB.SQL.Text := head + inList + tail;
      if fDebugLevel>=1 then
        Writeln(QCallInLogB.SQL.Text);
      QCallInLogB.Open;
      while not QCallInLogB.Eof do
      begin
        if n >= Length(Qsos) then SetLength(Qsos, n * 2 + 64);
        Qsos[n].Call := QCallInLogB.FieldByName('callsign').AsString;
        Qsos[n].Band := QCallInLogB.FieldByName('band').AsString;
        Qsos[n].Mode := QCallInLogB.FieldByName('mode').AsString;
        Qsos[n].ModeNull := QCallInLogB.FieldByName('mode').IsNull;
        Inc(n);
        QCallInLogB.Next;
      end;
      QCallInLogB.Close;
      trQCallInLogB.RollBack;
    end;
  finally
    Seen.Free;
  end;
  for i := 0 to High(Todo) do
  begin
    j := Todo[i];
    cat := dmUtils.ModeCategory(Modes[j]);
    ok := False;
    for k := 0 to n - 1 do
    begin
      if Qsos[k].Call <> Calls[j] then Continue;
      if UseBand and (Qsos[k].Band <> Bands[j]) then Continue;
      if UseMode and (not ModeFits(Qsos[k], cat)) then Continue;
      ok := True;
      Break;
    end;
    FIsCallWorkedInContestCache.AddOrSetValue(Keys[j], ok);
  end;
end;

function TdmData.IsCallWorkedInContest(callsign,band,mode : String; UseBand, UseMode : Boolean) : Boolean;
// Has this call already been worked in the contest, by the Contest window's own dupe rule: same band when UseBand,
// same mode category (CW/PHONE/DIGI) when UseMode (check boxes "Band"/"Mode"), neither = call only?
// The select comes from dmUtils.ContestDupeSql, the same builder the red Call field uses (ContestDupe), so a station
// flagged as a dupe also gets the "*". The select text (call, band/category, DupeFrom, contest name clause) is the
// cache key. Uses the BandMap-dedicated QCallInLogB/trQCallInLogB connection so it never contends with the Contest
// window's own CQ/trCQ queries or the W/trW of the Call field check.
var
  sql      : String;
  cached   : Boolean;
begin
    Result := False;

    sql := dmUtils.ContestDupeSql(callsign, band, mode, UseBand, UseMode);
    if Assigned(FIsCallWorkedInContestCache) and FIsCallWorkedInContestCache.TryGetValue(sql, cached) then
    begin
      Result := cached;
      exit
    end;

    if trQCallInLogB.Active then trQCallInLogB.Rollback;
    QCallInLogB.Close;

    QCallInLogB.SQL.Text := sql;
    if fDebugLevel>=1 then
                      Writeln(QCallInLogB.SQL.Text);
    QCallInLogB.Open;
    Result := not QCallInLogB.Eof;
    if fDebugLevel>=1 then
                      writeln ('IsCallWorkedInContest call:',callsign,' Band:',band,' mode:',mode,
                               ' UseBand:',UseBand,' UseMode:',UseMode,' ',Result);
    QCallInLogB.Close;
    trQCallInLogB.RollBack;

    if Assigned(FIsCallWorkedInContestCache) then
      FIsCallWorkedInContestCache.AddOrSetValue(sql, Result);
end;

//Is there a QSO with this call on this band and mode later than LastDate LastTime? The answer used to be cached together
//with LastDate/LastTime, and that window moves every minute ("ignore worked in the last XX hours"), so every call was asked
//again every minute. Now the TIME OF THE LATEST QSO of call|band|mode is cached (one query per call, until a QSO is
//saved/edited/deleted/imported or the log is switched) and compared in memory.
function TdmData.IsCallInLogR(callsign,band,mode,LastDate,LastTime : String) : Boolean;    //IsCallInLog RBNmonitor
var
  sql : String;
  cacheKey : String;
  latest   : String;
  lastStr  : String;
  Exact    : Boolean;
begin
    Result := False;

    lastStr := LastDate+' '+LastTime;
    Exact   := RbnIsMinuteStamp(lastStr);   //a free form value ("9:05") is left to the server's own date parser

    cacheKey := UpperCase(callsign)+'|'+band+'|'+mode;
    if Exact and Assigned(FIsCallInLogRCache) then
    begin
      if FIsCallInLogRCache.TryGetValue(cacheKey, latest) then
      begin
        Result := (latest <> '') and (latest > lastStr);
        exit
      end;
      //the call was fetched for all its bands/modes before and this combination is not among them: not in the log
      if Assigned(FIsCallInLogRCalls) and FIsCallInLogRCalls.ContainsKey(UpperCase(callsign)) then
        exit
    end;

    //inside a batch (RbnBatchBegin..End) the first Open starts the transaction and the next look-ups reuse it
    if (not FRbnBatch) and trQCallInLogR.Active then trQCallInLogR.Rollback;
    QCallInLogR.Close;

    //callsign/band/mode come from spot text: QuotedSqlStr also escapes the backslash (QuotedStr does not)
    //the qsodate/time_on columns are Varchar() (a mistake of the original author, Petr OK2CQR), hence str_to_date
    //Exact: ONE query gives the latest QSO time of every band/mode of the call (same index look-up on callsign as
    //the old per-combination query); all of them are cached, the other combinations are negative by the call marker
    if Exact then
      sql := 'select band, mode, date_format(max(str_to_date(concat(qsodate,'+QuotedStr(' ')+',time_on), '+QuotedStr('%Y-%m-%d %H:%i')+
             ')), '+QuotedStr('%Y-%m-%d %H:%i')+') from cqrlog_main where (callsign= '+QuotedSqlStr(callsign)+
             ') group by band, mode'
    else
      sql := 'select id_cqrlog_main from cqrlog_main where (callsign= '+QuotedSqlStr(callsign)+') and (band = '+QuotedSqlStr(band)+') '+
             'and (mode = '+QuotedSqlStr(mode)+') and (str_to_date(concat(qsodate,'+QuotedStr(' ')+',time_on), '+
             QuotedStr('%Y-%m-%d %H:%i')+')) > str_to_date('+QuotedStr(LastDate+' '+LastTime)+', '+QuotedStr('%Y-%m-%d %H:%i')+')';
    QCallInLogR.SQL.Text := sql;
    if fDebugLevel>=1 then
                      Writeln(QCallInLogR.SQL.Text);
    //an SQL error must not raise into the RBN receive path: answer "not in the log" (the spot is shown), nothing is
    //cached. The transaction is rolled back also inside a batch: the next look-up's Open starts it again and
    //RbnBatchEnd only rolls back when it is active.
    try
      QCallInLogR.Open;
      if Exact then
      begin
        //limit: a call with an absurd number of band/mode rows must not blow the cache up
        if Assigned(FIsCallInLogRCache) and (FIsCallInLogRCache.Count + QCallInLogR.RecordCount + 1 >= 200000) then
        begin
          FIsCallInLogRCache.Clear;
          if Assigned(FIsCallInLogRCalls) then FIsCallInLogRCalls.Clear
        end;
        latest := '';   //'' = no QSO of this combination (NULL time or no row)
        QCallInLogR.First;
        while not QCallInLogR.EOF do
        begin
          if Assigned(FIsCallInLogRCache) then
            FIsCallInLogRCache.AddOrSetValue(UpperCase(callsign)+'|'+QCallInLogR.Fields[0].AsString+'|'+QCallInLogR.Fields[1].AsString,
                                             QCallInLogR.Fields[2].AsString);
          if (QCallInLogR.Fields[0].AsString = band) and (QCallInLogR.Fields[1].AsString = mode) then
            latest := QCallInLogR.Fields[2].AsString;
          QCallInLogR.Next
        end;
        Result := (latest <> '') and (latest > lastStr)
      end
      else
        Result := QCallInLogR.RecordCount > 0
    except
      on E : Exception do
      begin
        if fDebugLevel>=1 then
                          Writeln('IsCallInLogR query failed: ',E.Message);
        Result := False;
        try
          QCallInLogR.Close;
          if trQCallInLogR.Active then trQCallInLogR.Rollback
        except
        end;
        exit
      end
    end;
    if fDebugLevel>=1 then
                      writeln ('IsInLog from RBNmonitor call:',callsign,' Band:',band, ' mode:',mode,' LDate:',Lastdate,' Ltime:',LastTime,' ',Result);
    QCallInLogR.Close;
    if not FRbnBatch then
      trQCallInLogR.RollBack;

    if Exact and Assigned(FIsCallInLogRCalls) then
    begin
      if FIsCallInLogRCalls.Count >= 100000 then
      begin
        //forget both caches; this call is NOT marked (its rows were just cleared), so it is fetched again next time
        FIsCallInLogRCalls.Clear;
        if Assigned(FIsCallInLogRCache) then FIsCallInLogRCache.Clear
      end
      else
      begin
        FIsCallInLogRCalls.AddOrSetValue(UpperCase(callsign), True);
        //this call's own combination must be a hit next time even when it has no row
        if Assigned(FIsCallInLogRCache) and (not FIsCallInLogRCache.ContainsKey(cacheKey)) then
          FIsCallInLogRCache.AddOrSetValue(cacheKey, '')
      end
    end
end;
procedure TdmData.StoreFreqMemories(grid : TStringGrid);
const
  C_INS = 'insert into freqmem (freq,mode,bandwidth,info) values (:freq,:mode,:bandwidth,:info)';
  C_DEL = 'delete from freqmem';
var
  i : Integer;
begin
  try try
    dmData.qFreqMemGrid.Close;
    if dmData.trFreqMemGrid.Active then  dmData.trFreqMemGrid.Rollback;
    dmData.trFreqMemGrid.StartTransaction;
    dmData.qFreqMemGrid.SQL.Text := C_DEL;
    dmData.qFreqMemGrid.ExecSQL;
    dmData.trFreqMemGrid.Commit;

    dmData.trFreqMemGrid.StartTransaction;
    dmData.qFreqMemGrid.SQL.Text := C_INS;
    for i:= 1 to grid.RowCount-1 do
    begin
      qFreqMemGrid.Prepare;
      qFreqMemGrid.Params[0].AsFloat   := StrToFloat(grid.Cells[0,i]);
      qFreqMemGrid.Params[1].AsString  := grid.Cells[1,i];
      qFreqMemGrid.Params[2].AsInteger := StrToInt(grid.Cells[2,i]);
      qFreqMemGrid.Params[3].AsUTF8String  := grid.Cells[3,i];
      qFreqMemGrid.ExecSQL;
    end
  except
    dmData.trFreqMemGrid.Rollback
  end
  finally
    dmData.qFreqMemGrid.Close;
    if dmData.trFreqMemGrid.Active then
      dmData.trFreqMemGrid.Commit;
    OpenFreqMemories(frmTRXControl.GetRawMode)
  end
end;

procedure TdmData.LoadFreqMemories(grid : TStringGrid);
const
  C_SEL = 'select freq,mode,bandwidth,info from freqmem order by freq';
begin
  try
    grid.clear;
    grid.RowCount := 1;
    dmData.qFreqMemGrid.Close;
    if  dmData.trFreqMemGrid.Active then dmData.trFreqMemGrid.Rollback;
    dmData.trFreqMemGrid.StartTransaction;
    dmData.qFreqMemGrid.SQL.Text := C_SEL;
    dmData.qFreqMemGrid.Open;
    while not dmData.qFreqMemGrid.Eof do
    begin
      grid.RowCount := grid.RowCount + 1;
      grid.Cells[0,grid.RowCount-1] := FloatToStrF(qFreqMemGrid.Fields[0].AsFloat,ffFixed,15,3);
      grid.Cells[1,grid.RowCount-1] := qFreqMemGrid.Fields[1].AsString;
      grid.Cells[2,grid.RowCount-1] := IntToStr(qFreqMemGrid.Fields[2].AsInteger);
      grid.Cells[3,grid.RowCount-1] := qFreqMemGrid.Fields[3].AsUTF8String;
      qFreqMemGrid.Next
    end
  finally
    dmData.qFreqMemGrid.Close;
    dmData.trFreqMemGrid.Rollback
  end

end;

procedure TdmData.OpenFreqMemories(mode : String);
const
  C_SEL = 'select id,freq,mode,bandwidth,info from freqmem';
var
  c : integer;
begin
  qFreqMem.Close;
  if trFreqMem.Active then trFreqMem.Rollback;

  if not cqrini.ReadBool('TRX','MemModeRelated',False) then mode:='';   //use related settings!!

  if (mode='') then qFreqMem.SQL.Text := C_SEL + ' order by id'
  else
   begin
    case mode of
         'LSB','USB','FM','AM'     :qFreqMem.SQL.Text := C_SEL + ' where (mode = ' + QuotedStr('LSB') +') or ' +
                                                           '(mode = ' + QuotedStr('USB') + ') or (mode = ' + QuotedStr('FM') + ') or ' +
                                                           '(mode = ' + QuotedStr('AM')+ ') order by id';
         'RTTY','PKTLSB','PKTUSB',
         'PKTFM','DATA'            :qFreqMem.SQL.Text := C_SEL + ' where (mode = ' + QuotedStr('RTTY') +') or ' +
                                                           '(mode = ' + QuotedStr('PKTLSB') + ') or (mode = ' + QuotedStr('PKTUSB') + ') or ' +
                                                           '(mode = ' + QuotedStr('PKTFM') + ') or (mode = ' + QuotedStr('DATA')+ ') order by id';
     else
      qFreqMem.SQL.Text := C_SEL + ' where (mode = ' + QuotedStr(mode) +') order by id'
    end;
   end;
  if fDebugLevel>=1 then
                    Writeln('FreqmemSql:',qFreqMem.SQL.Text);
  trFreqMem.StartTransaction;
  qFreqMem.Open;
  qFreqMem.Last;  //to get proper record count
  FreqMemCount:=qFreqMem.RecordCount;
  setLength(MemNR,(FreqMemCount)+1);
  qFreqMem.First;
  qFreqMem.prior;
  fFirstMemId := qFreqMem.Fields[0].AsInteger;
  c:=-1;

  repeat
    begin
      inc(c);
       MemNR[c]:= qFreqMem.Fields[0].AsInteger;
       if fDebugLevel>=1 then
          Writeln('FreqmemNR:',c,'=',MemNR[c]);
       qFreqMem.Next;
    end;
   until qFreqMem.Eof;

  qFreqMem.Last;
  fLastMemId := qFreqMem.Fields[0].AsInteger;


  if fDebugLevel>=1 then
     Writeln('FreqmemFirst:',fFirstMemId,'  FreqmemLast:',fLastMemId);
end;

procedure TdmData.GetCurrentFreqFromMem(var freq : Double; var mode : String; var bandwidth : Integer; var info : String);
var
   c: integer;
begin
  if qFreqMem.Active and (FreqMemCount > 0) then
  begin
    freq      := qFreqMem.Fields[1].AsFloat;
    mode      := qFreqMem.Fields[2].AsString;
    bandwidth := qFreqMem.Fields[3].AsInteger;
    info      := qFreqMem.Fields[4].AsString;
    frmTRXControl.edtMemNr.Font.Color:= clDefault; // May be red if previous was "None"
    if info='' then
          begin
            for c:=0 to  FreqMemCount do
                if MemNR[c]= qFreqMem.Fields[0].AsInteger then break;
            frmTRXControl.edtMemNr.Text := IntToStr(c+1)+' of '+ IntToStr(FreqMemCount);
            end
               else frmTRXControl.edtMemNr.Text := info;
  end
  else begin
     freq      := 0;
     mode      := 'CW';
     bandwidth := 0;
     frmTRXControl.edtMemNr.Font.Color:= clRed;
     frmTRXControl.edtMemNr.Text := 'None';
  end;
  if fDebugLevel>=1 then Writeln('Freq:',freq,' mode:',mode,' bandwidth:',bandwidth);
end;
procedure TdmData.GetFreqFromMem(up:boolean);
var
  freq : Double;
  mode : String;
  bandwidth : Integer;
  info : String;
Begin
  if not qFreqMem.Active then
    begin
      OpenFreqMemories(frmTRXControl.GetRawMode);
      if up then
        qFreqMem.First
       else
        qFreqMem.Last
    end
  else
    begin
      //if qFreqMem.Bof then  doesn't work because when it's on the first record, it has to call Prior again to be sure that
      //it's really first - that caused user has to click twice to get on the end of the table
      if up then
       Begin
          if fDebugLevel>=1 then writeln('-----------UP---', qFreqMem.Fields[0].AsInteger,' ',   fFirstMemId);
          if (fFirstMemId = qFreqMem.Fields[0].AsInteger) then
            qFreqMem.Last
          else
            qFreqMem.Prior
       end
      else
       begin
          if fDebugLevel>=1 then writeln('-----------DN---', qFreqMem.Fields[0].AsInteger,' ',   fLastMemId);
          if (fLastMemId = qFreqMem.Fields[0].AsInteger) then
             qFreqMem.First
           else
             qFreqMem.Next
       end;
    end;
   GetCurrentFreqFromMem(freq,mode,bandwidth,info);
   if freq > 0 then
    begin
     frmTRXControl.SetFreqModeBandWidth(freq, mode, bandwidth);
     frmTRXControl.infosetstage :=1;
     frmTRXControl.infosetfreq:=FormatFloat('0.00000',(freq/1000));
    end;
end;

procedure TdmData.SaveBandChanges(band : String; BandBegin, BandEnd, BandCW, BandRTTY, BandSSB, RXOffset, TXOffset,
                                      Bcw, Ecw, Bdata, Edata, Bssb, Essb, Bam, Eam, Bfm, Efm:currency);
const
  C_UPD = 'update cqrlog_common.bands set '+
          'b_begin = :b_begin, b_end = :b_end, cw = :cw, rtty = :rtty, '+
          'ssb = :ssb, rx_offset = :rx_offset, tx_offset = :tx_offset, ' +
          'b_cw = :b_cw ,e_cw = :e_cw ,b_data = :b_data, e_data = :e_data, '+
          'b_ssb = :b_ssb , e_ssb = :e_ssb  , b_am = :b_am , e_am = :e_am, '+
          'b_fm = :b_fm  , e_fm = :e_fm where band = :band';
begin
  qBands.Close;
  if trBands.Active then
    trBands.Rollback;

  trBands.StartTransaction;
  try try
    qBands.SQL.Text := C_UPD;
    qBands.Prepare;
    qBands.Params[0].AsCurrency  := BandBegin;
    qBands.Params[1].AsCurrency  := BandEnd;
    qBands.Params[2].AsCurrency  := BandCW;
    qBands.Params[3].AsCurrency  := BandRTTY;
    qBands.Params[4].AsCurrency  := BandSSB;
    qBands.Params[5].AsCurrency  := RXOffset;
    qBands.Params[6].AsCurrency  := TXOffset;

    qBands.Params[7].AsCurrency  := Bcw;
    qBands.Params[8].AsCurrency  := Ecw;
    qBands.Params[9].AsCurrency  := Bdata;
    qBands.Params[10].AsCurrency := Edata;
    qBands.Params[11].AsCurrency := Bssb;
    qBands.Params[12].AsCurrency := Essb;
    qBands.Params[13].AsCurrency := Bam;
    qBands.Params[14].AsCurrency := Eam;
    qBands.Params[15].AsCurrency := Bfm;
    qBands.Params[16].AsCurrency := Efm;
    qBands.Params[17].AsString   := band;
    qBands.ExecSQL
  except
    on E : Exception do
    begin
      Writeln(E.Message);
      trBands.Rollback
    end
  end
  finally
    if trBands.Active then
      trBands.Commit
  end
end;

procedure TdmData.GetRXTXOffset(Freq : Currency; var RXOffset,TXOffset : Currency);
const
  C_SEL = 'select rx_offset, tx_offset from cqrlog_common.bands where b_begin <= :b_begin '+
          'and b_end >= :b_end';
begin
  RXOffset := 0;
  TXOffset := 0;

  qBands.Close;
  if trBands.Active then
    trBands.Rollback;

  trBands.StartTransaction;
  try try
    qBands.SQL.Text := C_SEL;
    qBands.Prepare;
    qBands.Params[0].AsCurrency := Freq;
    qBands.Params[1].AsCurrency := Freq;
    qBands.Open;

    if qBands.RecordCount > 0 then
    begin
      RXOffset := qBands.Fields[0].AsCurrency;
      TXOffset := qBands.Fields[1].AsCurrency
    end
  except
    on E : Exception do
      Writeln(E.Message)
  end
  finally
    qBands.Close;
    trBands.Rollback
  end
end;

procedure TdmData.CreateDBConnections;
begin
  MainCon      := getNewMySQLConnectionObject();
  BandMapCon   := getNewMySQLConnectionObject();
  RbnMonCon    := getNewMySQLConnectionObject();
  LogUploadCon := getNewMySQLConnectionObject();
  dbDXC        := getNewMySQLConnectionObject();
  WGMWCon      := getNewMySQLConnectionObject();
  UpStatCon    := getNewMySQLConnectionObject();
end;


function TdmData.GetDebugLevel : Integer;
var
  i : Integer;
begin
  Result := 0;
  Application.CaseSensitiveOptions:=False; // this is done at start but to be sure...
  if Application.HasOption('debug') then
     if TryStrToInt(Application.GetOptionValue('debug'),i) then
                                                               Result:=i;
end;

function TdmData.GetNewLogNumber : Integer;
const
  C_SEL = 'select log_nr from cqrlog_common.log_list order by log_nr';
var
  t  : TSQLQuery;
  tr : TSQLTransaction;
  i  : Integer = 1;
begin
  Result := 0;
  t := TSQLQuery.Create(nil);
  tr := TSQLTransaction.Create(nil);
  try
    t.Transaction := tr;
    tr.DataBase   := MainCon;
    t.DataBase    := MainCon;

    t.SQL.Text := C_SEL;
    if fDebugLevel>=1 then Writeln(t.SQL.Text);
    t.Open;

    t.First;
    while not t.EOF do
    begin
      if (i = t.Fields[0].AsInteger) then
      begin
        inc(i)
      end
      else begin
        break
      end;

      t.Next
    end;

    Result := i
  finally
    t.Close;
    tr.Rollback;
    FreeAndNil(t);
    FreeAndNil(tr)
  end
end;

procedure TdmData.LoadQSODateColorSettings;
begin
  UseQSOColor  := cqrini.ReadBool('Program', 'QSODiffColor', False);
  QSOColor     := cqrini.ReadInteger('Program', 'QSOColor', clBlack);

  if UseQSOColor then
  begin
    if dmUtils.IsDateOK(cqrini.ReadString('Program', 'QSOColorDate', '')) then
      QSOColorDate := dmUtils.StrToDateFormat(cqrini.ReadString('Program', 'QSOColorDate', ''))
    else
      QSOColorDate := dmUtils.StrToDateFormat('2050-12-31')
  end
  else
    QSOColorDate := now
end;

function TdmData.getNewMySQLConnectionObject : TMySQL80Connection;
var
  Connection : TMySQL80Connection;
begin
  Connection := TMySQL80Connection.Create(self);
  Connection.SkipLibraryVersionCheck := True;
  Connection.KeepConnection := True;
  Connection.CharSet := 'UTF8mb4';   //4-byte UTF-8 (emoji, rare kanji); DB/tables are utf8mb4_bin
//  mysql_options(Connection.Handle, MYSQL_OPT_RECONNECT, 'true');   //compiles, but causes crash at start. Why?
  result := Connection
end;

function TdmData.NewThreadConnection : TMySQL80Connection;
begin
  Result := TMySQL80Connection.Create(nil);
  try
    Result.SkipLibraryVersionCheck := True;
    Result.CharSet      := 'UTF8mb4';
    Result.HostName     := MainCon.HostName;
    Result.Params.Text  := MainCon.Params.Text;
    Result.UserName     := MainCon.UserName;
    Result.Password     := MainCon.Password;
    Result.DatabaseName := 'information_schema';
    Result.Transaction  := TSQLTransaction.Create(Result);   //default one, ExecuteDirect needs it
    Result.Transaction.DataBase := Result;
    Result.Connected    := True;
    Result.ExecuteDirect(cDBSessionSetupSql);
    Result.ExecuteDirect('use '+fDBName+';')
  except
    Result.Free;
    raise
  end
end;

function TdmData.FindCountyOwnQ(n : Integer; qth,pfx : String; var StoreTo : String; AQ : TSQLQuery; ATr : TSQLTransaction) : String;
var
  Z       : TZipCode;
  ZipCode : String;
begin
  Result := '';
  case n of
    1 : Z := Zip1;
    2 : Z := Zip2;
    else Z := Zip3
  end;
  if (Z.StoreField <> '') and (Z.Name<>'') and (Pos(pfx+';',Z.DXCC) > 0) then
  begin
    ZipCode := dmUtils.ExtractZipCode(qth,Z.ZipPos);
    if ATr.Active then ATr.Rollback;
    AQ.Close;
    AQ.SQL.Text := 'SELECT county from zipcode'+IntToStr(n)+' where zip = '+QuotedStr(ZipCode);
    ATr.StartTransaction;
    AQ.Open();
    Result  := Trim(AQ.Fields[0].AsString);
    StoreTo := Z.StoreField;
    ATr.RollBack;
    AQ.Close
  end
end;

procedure TdmData.GetLogEvent(Sender: TSQLConnection;
   EventType: TDBEventType; const Msg: String);
 var
   Source: string;
 begin
   case EventType of
     detCustom:   Source:=' Custom:  ';
     detPrepare:  Source:=' Prepare: ';
     detExecute:  Source:=' Execute: ';
     detFetch:    Source:=' Fetch:   ';
     detCommit:   Source:=' Commit:  ';
     detRollBack: Source:=' Rollback:';
     else Source:=' Unknown event. Please fix program code.';
   end;
      Writeln(Source + ' ' + Msg);
 end;

procedure TdmData.SyncGridTitles;
var
  i: Integer;
  sKey: String;
  sVal: String;
begin
  // フォームとグリッドの存在、および列が生成されていることを厳密にチェック
  if not (Assigned(frmNewQSO) and Assigned(frmNewQSO.dbGrid1)) then exit;
  
  // 描画のバタつきを抑え、一括処理する
  frmNewQSO.dbGrid1.BeginUpdate;
  try
    // インデックスは必ず 0 から「実際の列数 - 1」までとする
    for i := 0 to frmNewQSO.dbGrid1.Columns.Count - 1 do
    begin
      sKey := 'Title' + IntToStr(i);
      
      // cqriniから値を読み込み、即座に「値コピー」を作成してメモリ汚染を遮断
      sVal := cqrini.ReadString('Grid', sKey, '');
      
      // 設定値が有効（空でもゴミでもない）かチェック
      // 制御文字などの混入を防ぐため、Trim後の長さで判定
      if (Length(Trim(sVal)) > 0) then
      begin
        // 文字列の参照カウントを強制的に切り離し、独自のメモリ領域を確保
        UniqueString(sVal); 
        frmNewQSO.dbGrid1.Columns[i].Title.Caption := sVal;
      end
      else
      begin
        // 設定がない、あるいはゴミの場合は、データベースのフィールド名でクリーニング
        sVal := frmNewQSO.dbGrid1.Columns[i].FieldName;
        UniqueString(sVal);
        frmNewQSO.dbGrid1.Columns[i].Title.Caption := sVal;
      end;
    end;
  finally
    frmNewQSO.dbGrid1.EndUpdate;
    // 画面に強制反映
    frmNewQSO.dbGrid1.Invalidate;
  end;
end;

end.

