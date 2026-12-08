unit fRbnMonitor;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, FileUtil, LResources, Forms, Controls, Graphics, Dialogs,
  ComCtrls, ActnList, StdCtrls, Grids, lNetComponents, lNet, lclType, ExtCtrls,
  RegExpr, StrUtils, Math, Generics.Collections, uRbnLink;

const
  C_MAX_ROWS = 1500;     //max lines in the list of RBN spots = size of the ring buffer (about 1200 rows shown when scrolling, up to 1500 while paused)
  C_MAX_DUPE_LIST = 300; //max spots for dupe check. Should be enough to filter same spot from different spotters
  C_TRIM_BATCH = 100;    // 20260820-nakajimak: once the grid crosses the trim threshold, remove
                         // this many extra rows in one go instead of trimming a single row every
                         // spot; the grid then grows again for ~C_TRIM_BATCH spots before the next
                         // batch trim, turning an O(rows) DeleteRow shift on every spot into an
                         // amortized/intermittent cost.

const
  C_MAX_SPOT_QUEUE = 5000;   // spots waiting between the socket and the grid; above it the oldest tenth is dropped

type
    TCounter = record
    total    : longint;
    minute   : integer;   //this and below resets every minute, so integer is enough.
    spot     : integer;
    dupe     : integer;
    pass     : integer;
    BandMap  : integer;
    xplanet  : integer;
    fail     : integer;   // 20260506-nakajimak
    drop     : integer;   // spots thrown away because the queue was full (overload)
    end;

type
  TRbnSpot = record
    spotter : String[20];
    dxstn   : String[20];
    freq    : String[20];
    mode    : String[10];
    qsl     : String[2];
    dxinfo  : String[1];
    stren   : String[3];
    LoTW    : String[1];
    eQSL    : String[1];
  end;

type
  //one line of the spot list. The grid is a TDrawGrid that draws these (no TStringGrid cell objects, and the row count
  //is set once per batch of spots, not once per spot)
  TRbnRow = record
    Spotter, Time, Freq, Dx, Mode, Stren, Qsl, Dxcc : String;
  end;

type
  // 20260803-nakajimak: lReceiveで既にParseSpots/OkSource済みのスポットを
  // そのままキューに積むための型。ProcessQueue側での再パース・再判定を廃止する。
  TQueuedSpot = record
    RawText : String;
    Spot    : TRbnSpot;
  end;


type

  { TfrmRbnMonitor }

  TfrmRbnMonitor = class(TForm)
    acRbnMonitor: TActionList;
    acConnect: TAction;
    acDisconnect: TAction;
    acFontSettings: TAction;
    acFilter: TAction;
    acRbnServer: TAction;
    acScrollDown : TAction;
    acHelp : TAction;
    acClear: TAction;
    btnEatFocus: TButton;
    dlgFont: TFontDialog;
    imgRbnMonitor: TImageList;
    lblRate: TLabel;
    pnlTools: TPanel;
    sbRbn: TStatusBar;
    sgRbn: TDrawGrid;
    tbtnClear: TToolButton;
    tbtnConnect: TToolButton;
    tbtnFilter: TToolButton;
    tbtnFont: TToolButton;
    tbtnHelp: TToolButton;
    tbtnLastLine: TToolButton;
    tbtnServer: TToolButton;
    tmrSpotRate: TTimer;
    tmrUnfocus: TTimer;
    ToolBar1: TToolBar;
    ToolButton1: TToolButton;
    ToolButton11: TToolButton;
    ToolButton2: TToolButton;
    ToolButton4: TToolButton;
    ToolButton7: TToolButton;
    procedure acClearExecute(Sender: TObject);
    procedure acConnectExecute(Sender: TObject);
    procedure acDisconnectExecute(Sender: TObject);
    procedure acFilterExecute(Sender: TObject);
    procedure acFontSettingsExecute(Sender: TObject);
    procedure acHelpExecute(Sender : TObject);
    procedure acRbnServerExecute(Sender: TObject);
    procedure acScrollDownExecute(Sender : TObject);
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure FormCreate(Sender: TObject);
    procedure FormDeactivate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyUp(Sender : TObject; var Key : Word; Shift : TShiftState);
    procedure FormShow(Sender: TObject);
    procedure sgRbnDblClick(Sender: TObject);
    procedure sgRbnDrawCell(Sender: TObject; aCol, aRow: Integer; aRect: TRect;
      aState: TGridDrawState);
    procedure sgRbnHeaderSized(Sender: TObject; IsColumn: Boolean;
      Index: Integer);
    procedure sgRbnMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure tmrSpotRateTimer(Sender: TObject);
    procedure tmrUnfocusTimer(Sender: TObject);
  private
    lTelnet        : TLTelnetClientComponent;
    SrcCalls       : TStringlist;
    //SpotCount      : TCounter;
    FSpotCount : TCounter; // グローバルから移動 20260506-nakajimak
    FRbnOp     : String;   // fNewQSO.pasの Op 20260506-nakajimak
    FSpotQueue     : array of TQueuedSpot;  // 20260803-nakajimak: 受信キュー(パース済み). Fixed size, never
                                            // reallocated, so ProcessQueue can hand out its elements by reference
    FQueueCount    : Integer;
    FRows          : array of TRbnRow;   // ring buffer of the shown spots, oldest first from FRowHead
    FRowHead       : Integer;
    FRowCount      : Integer;
    FFramer        : TRbnLineFramer;   // telnet bytes -> complete lines (a cut spot waits for its rest)
    FLines         : TStringList;
    FLogin         : TRbnLogin;        // the call is sent once per connection
    FReconn        : TRbnReconnect;    // 5, 10, 20 ... 300 s, never after the user's own disconnect
    tmrReconnect   : TTimer;
    slDupeCheck    : TStringlist;
    //insertion order of the keys in slDupeCheck (which is sorted): the OLDEST key is evicted, not the smallest one
    FDupeFifo      : array[0..C_MAX_DUPE_LIST-1] of String;
    FDupeHead      : Integer;
    FDupeCnt       : Integer;
    FPanel1Full    : String;     // whole text of status panel 1 (shown cut to fit, see FitStatusPanels)
    DupeFiltUsed   : boolean;
    DupeResolution : integer;
    WaitMe         : boolean;
    FQueueBusy     : boolean; // 20260803-nakajimak: ProcessQueue専用の排他ロック。
                              // WaitMeはSpotChecksAndShow内でも独立して True/False されるため、
                              // ProcessQueueのロックとして共用すると処理途中で解除されてしまう不具合があった。
    NoScroll       : boolean;
    NoSpotsRcvd    : boolean;  //false. Set active if telnet recieved is zero during last minute.
                              //if true and still zero received initiates telnet reconnect
    DxccWithLoTW              : Boolean;
    fil_SrcCont               : String;
    fil_SrcCalls              : TStringList;
    fil_IgnWkdHour            : Boolean;
    fil_IgnHourValue          : Integer;
    fil_IgnDate               : Boolean;
    fil_IgnDateValue          : String;
    fil_IgnTimeValue          : String;
    fil_AllowAllCall          : Boolean;
    fil_AllowOnlyCall         : Boolean;
    fil_AllowOnlyCallValue    : String;
    fil_AllowOnlyPref         : Boolean;
    fil_AllowOnlyPrefValue    : String;
    fil_PrefList              : array of string;
    fil_AllowOnlyCallReg      : Boolean;
    fil_AllowOnlyCallRegValue : String;
    fil_AllowCont             : String;
    fil_AllowBands            : String;
    fil_AllowModes            : String;
    fil_AllowCnty             : String;
    fil_NotCnty               : String;

    // 20260820-nakajimak: AllowedSpotは毎スポット呼ばれるので、','+文字列+'の
    // 結合をLoadConfig時に一度だけ済ませてキャッシュしておく(RIGキーワードを
    // 含むAllowBands/AllowModesのみ、置換後の値が動的に変わるためスポット毎に組み立てる)
    fil_AllowBandsHasRig      : Boolean;
    fil_AllowModesHasRig      : Boolean;
    fil_AllowBandsCSV         : String; // ','+fil_AllowBands+','
    fil_AllowModesCSV         : String; // ','+fil_AllowModes+','
    fil_AllowOnlyCallValueCSV : String; // fil_AllowOnlyCallValue+','
    fil_AllowContCSV          : String; // fil_AllowCont+','
    fil_NotCntyCSV            : String; // fil_NotCnty+','
    fil_AllowCntyCSV          : String; // fil_AllowCnty+','

    fil_LoTWOnly              : Boolean;
    fil_eQSLOnly              : Boolean;
    fil_NewDXCOnly            : Boolean;
    fil_ToBandMap             : Boolean;
    fil_AllToBandMap          : Boolean; // 20260803-nakajimak: コンテスト用「New/Band-new/Mode-new以外も含め全スポットをBandMapへ送る」オプション
    fil_gcfgNewCountryColor   : TColor;
    fil_gcfgNewBandColor      : TColor;
    fil_gcfgNewModeColor      : TColor;
    fil_ThBckColor            : Integer;
    fil_gcfgUseBackColor      : Boolean;
    fil_gcfgeUseBackColor     : Boolean;
    fil_gcfgBckColor          : TColor;
    fil_gcfgeBckColor         : TColor;
    fil_gcfgUseDXCColors      : Boolean;

    DebugThis                 : boolean;

    FGridDirty                : Boolean;   // SyncGridRows has work waiting for tmrGridSync
    FLastGridSync             : QWord;     // GetTickCount64 of the last DoSyncGridRows
    FRowGen                   : QWord;     // bumped whenever FRows gets or loses a row
    FSeenRowGen               : QWord;     // FRowGen when SyncGridRows last scheduled a grid update
    tmrGridSync               : TTimer;    // single shot, 100 ms: coalesces the grid repaints at high spot rates

    FSpotRatePopup            : TForm; // 20260803-nakajimak: Spot rateラベルのクリックで開閉するポップアップ
                                        // (マウスホバーのツールチップが確実に表示されないため、クリック方式に変更)

    procedure lConnect(aSocket: TLSocket);
    procedure lDisconnect(aSocket: TLSocket);
    procedure lReceive(aSocket: TLSocket);
    procedure ProcessQueue;       // ★追加：イベント駆動用手続き
    procedure ClearAllCounters;
    procedure ClearCounters;
    procedure ClearDupeList;                                 // slDupeCheck and its FIFO together
    procedure SetPanel1Text(const s : String);               // status panel 1 text, panel fitted to the free room
    procedure FitStatusPanels;
    procedure sbRbnResizeFit(Sender : TObject);
    procedure sbRbnDrawPanelClip(StatusBar : TStatusBar; Panel : TStatusPanel; const Rect : TRect);
    procedure ParseSpots(spot:String; var InSpot:TRBNSpot);
    procedure SpotChecksAndShow(const tmp:String; var CSpot:TRBNSpot);
    procedure ScheduleReconnect;
    procedure tmrReconnectTimer(Sender : TObject);
    procedure QueueSpot(const ARaw : String; const ASpot : TRbnSpot);
    function  RbnCell(ACol, ARow : Integer) : String;       // text of a grid cell, row 0 = header
    procedure AddRbnRow(const ASpotter, ATime, AFreq, ADx, AMode, AStren, AQsl, ADxcc : String);
    procedure DropOldestRows(N : Integer);
    procedure ClearRbnRows;
    procedure SyncGridRows;                                  // grid row count follows FRowCount: at once, or after at most 100 ms
    procedure DoSyncGridRows;
    procedure GridSyncTimer(Sender : TObject);
    procedure WorkedCachesCleared(Sender : TObject);        // lists reloaded, dxcc_ref reloaded, new connection: per-call LoTW/eQSL + coordinate caches
    procedure SendLogin;
    procedure lError(const msg: AnsiString; aSocket: TLSocket);
    procedure LoadConfig;
    procedure lblRateClick(Sender: TObject);       // 20260803-nakajimak
    procedure SpotRatePopupClick(Sender: TObject);  // 20260803-nakajimak

    function OkSource(var ASpot:TRBNSpot) : Boolean;
    function AllowedSpot(var ASpot:TRBNSpot) : Boolean;

  public
    procedure ApplyRowHeight;      // compact rows: text height + 1 px
  	property SpotCount: TCounter read FSpotCount write FSpotCount;
  end;

var
  frmRbnMonitor: TfrmRbnMonitor;

implementation
{$R *.lfm}

uses dUtils, uMyIni, dData, fRbnServer, dDXCluster, fRbnFilter, fNewQSO, fGrayline,fBandMap, fTRXControl, fMain;

{ TfrmRbnMonitor }

type
  // 20260803-nakajimak: LoTW/eQSLキャッシュ用の型。
  // 旧: Sorted TStringList → Find(検索)はO(log n)だが AddObject(挿入)は配列シフトでO(n)。
  //     長時間セッションでユニークコール数K局蓄積すると全体でO(K^2)になる懸念があった。
  // 新: TDictionary(ハッシュマップ) → 挿入・検索とも平均O(1)。全体構築はO(K)。
  TDBCache = specialize TDictionary<String, Byte>;

  TCoordByCall = specialize TDictionary<String, TCoordPair>;   // TCoordPair: dUtils

  // build 111: dmDXCluster.id_country results per call (everything AllowedSpot / OkSource read)
  TCountryRes = record
    adif    : Word;
    pfx     : String;
    country : String;
    waz     : String;
    itu     : String;
    cont    : String;
  end;
  TCountryByCall = specialize TDictionary<String, TCountryRes>;

var
  g_CoordByCall : TCoordByCall = nil;   // DX call -> Band map coordinates (GetPfx + GetCoordinate result)
  g_HoursSec    : QWord = High(QWord);  // second (GetTickCount64 div 1000) of g_HoursDate/g_HoursTime
  g_HoursVal    : Integer = -1;
  g_HoursDate   : String = '';
  g_HoursTime   : String = '';
  g_DBCache: TDBCache = nil; // コールサインごとのLoTW/eQSL結果を保持する高速キャッシュ
  g_CountryCache : TCountryByCall = nil;   // call -> id_country answer (cleared: DXCC reload, prefix table reload, every hour)
  g_CountryGen   : LongWord = 0;           // dmDXCluster.DataGeneration the cache was filled under
  g_CountryTick  : QWord = 0;              // GetTickCount64 of the last clear / first fill

const
  C_COUNTRY_CACHE_MAX = 20000;
  C_COUNTRY_CACHE_MS  = 3600000;           // prefix validity dates: look again at least once an hour

// same answer as dmDXCluster.id_country(call, now, ...), without the prefix search for a call seen before
function CachedCountry(const call : String; var pfx, country, waz, itu, cont : String) : Word;
var
  r : TCountryRes;
begin
  if (g_CountryCache = nil) or (call = '') then
  begin
    Result := dmDXCluster.id_country(call,now,pfx,country,waz,itu,cont);
    exit
  end;
  if (g_CountryGen <> dmDXCluster.DataGeneration) or (GetTickCount64 - g_CountryTick >= C_COUNTRY_CACHE_MS) then
  begin
    g_CountryCache.Clear;
    g_CountryGen  := dmDXCluster.DataGeneration;
    g_CountryTick := GetTickCount64
  end;
  if g_CountryCache.TryGetValue(call, r) then
  begin
    pfx := r.pfx; country := r.country; waz := r.waz; itu := r.itu; cont := r.cont;
    Result := r.adif;
    exit
  end;
  Result := dmDXCluster.id_country(call,now,pfx,country,waz,itu,cont);
  if g_CountryCache.Count >= C_COUNTRY_CACHE_MAX then
    g_CountryCache.Clear;
  r.adif := Result; r.pfx := pfx; r.country := country; r.waz := waz; r.itu := itu; r.cont := cont;
  g_CountryCache.AddOrSetValue(call, r)
end;

procedure InitDBCache;
begin
  g_DBCache := TDBCache.Create;
end;

procedure FreeDBCache;
begin
  g_DBCache.Free;
  g_DBCache := nil;
end;

procedure TfrmRbnMonitor.ClearAllCounters;
Begin
   FSpotCount.total:=0;        //total received from telnet during connection
   ClearCounters;
end;

//panel 1 holds the reconnect countdown and the server's "Spot rate" line. Its width is the room left between
//panel 0 (status) and panel 2 ("Fail:"), so the panels never overlap (the three design widths are 385 px, more
//than the default window width: Qt then drew panel 1's text under "Fail:"). A long text is cut at its panel.
procedure TfrmRbnMonitor.SetPanel1Text(const s : String);
begin
  if sbRbn.Panels.Count < 3 then exit;
  FPanel1Full := s;
  FitStatusPanels
end;

//Panel 1 is drawn by sbRbnDrawPanel with TextRect, which clips at the panel: Qt did not clip a plain panel's text,
//so a long "Spot rate" line ran under "Fail:". The whole text is in the status bar hint when it does not fit.
procedure TfrmRbnMonitor.FitStatusPanels;
var
  w : Integer;
  panelChanged : Boolean = False;
begin
  if sbRbn.Panels.Count < 3 then exit;
  //C_QT_PANEL_GAP: Qt puts spacing between the panels and the size grip at the right end, so the real panels end
  //about 30 px further right than the plain sum (measured: the clipped text ran 31 px under "Fail:")
  w := Max(40, sbRbn.Width - sbRbn.Panels[0].Width - sbRbn.Panels[2].Width - 40);
  if sbRbn.Panels[1].Width <> w then
  begin
    sbRbn.Panels[1].Width := w;
    panelChanged := True
  end;
  if sbRbn.Panels[1].Text <> FPanel1Full then
  begin
    sbRbn.Panels[1].Text := FPanel1Full;
    panelChanged := True
  end;
  if (FPanel1Full <> '') and (sbRbn.Canvas.TextWidth(FPanel1Full) > w - 8) then
    sbRbn.Hint := FPanel1Full
  else
    sbRbn.Hint := '';
  //the owner drawn panel needs a repaint only when its width or text changed (the server repeats the same
  //"Spot rate" line, and a resize repaints the status bar by itself)
  if panelChanged then
    sbRbn.Invalidate
end;

procedure TfrmRbnMonitor.sbRbnDrawPanelClip(StatusBar : TStatusBar; Panel : TStatusPanel; const Rect : TRect);
var
  y : Integer;
begin
  y := Rect.Top + (Rect.Bottom - Rect.Top - StatusBar.Canvas.TextHeight('Wg')) div 2;
  StatusBar.Canvas.TextRect(Rect, Rect.Left + 4, y, Panel.Text)   //clipped at the panel
end;

procedure TfrmRbnMonitor.sbRbnResizeFit(Sender : TObject);
begin
  FitStatusPanels
end;

//slDupeCheck and the FIFO that remembers its insertion order always go together
procedure TfrmRbnMonitor.ClearDupeList;
var
  i : Integer;
begin
  slDupeCheck.Clear;
  for i := 0 to C_MAX_DUPE_LIST - 1 do
    FDupeFifo[i] := '';
  FDupeHead := 0;
  FDupeCnt  := 0
end;

procedure TfrmRbnMonitor.ClearCounters;
begin
  FSpotCount.minute   := 0;   // total received from telnet during one minute
  FSpotCount.dupe     := 0;   // duplicates filtered with pre-dupe-filtering
  FSpotCount.pass     := 0;   // passed to RBN filter section
  FSpotCount.spot     := 0;   // added to RBN grid table
  FSpotCount.BandMap  := 0;   // passed to BandMap
  FSpotCount.xplanet  := 0;   // passed to xplanet
  FSpotCount.fail     := 0;   // ★累積失敗数をリセット
  FSpotCount.drop     := 0;   // dropped because of a full queue
  
  // ステータスバー表示のリセット(Panels[0]の接続状態表示はlConnect/lDisconnect側の管轄のため、
  // ここでは触らない。20260803-nakajimak: 以前はここで毎回''にクリアしており、
  // 接続直後にlConnectが設定した'Connected to RBN'が即座に消えるバグの原因になっていた)
  if sbRbn.Panels.Count > 2 then
    sbRbn.Panels[2].Text := 'Fail: 0';

  tmrSpotRate.Enabled := True; // timer to freeze counts from one minute period
end;

// 20260803-nakajimak: マウスホバーのツールチップ(lblRate.Hint)が確実に表示されない問題への対応。
// ホバー方式に頼らず、クリックで開き、もう一度クリック(ラベル or ポップアップ自身)で閉じる方式にする。
procedure TfrmRbnMonitor.lblRateClick(Sender: TObject);
var
  lbl : TLabel;
  pt  : TPoint;
begin
  if Assigned(FSpotRatePopup) then
  begin
    SpotRatePopupClick(nil); // 20260803-nakajimak: 閉じる処理を共通化(Releaseで安全に解放)
    Exit;
  end;

  FSpotRatePopup := TForm.CreateNew(nil);
  FSpotRatePopup.BorderStyle := bsNone;
  FSpotRatePopup.BorderIcons := [];
  FSpotRatePopup.Color       := clInfoBk;
  FSpotRatePopup.OnClick     := @SpotRatePopupClick;

  lbl := TLabel.Create(FSpotRatePopup);
  lbl.Parent     := FSpotRatePopup;
  lbl.AutoSize   := True; // 20260803-nakajimak: 独自のTextHeight見積もりは実際の行間(リーディング)より
                          // 小さく出て末尾行が見切れるバグの原因だったため撤回。AutoSizeによる
                          // ウィジェット自身の計算に戻す(ただし実サイズはShow後に読み直す)
  lbl.WordWrap   := False;
  lbl.Left       := 8;
  lbl.Top        := 8;
  lbl.Font.Color := clInfoText;
  lbl.Cursor     := crHandPoint;
  lbl.OnClick    := @SpotRatePopupClick;
  lbl.Caption    := lblRate.Hint;

  // 20260803-nakajimak: Show前はネイティブウィジェットが未実体化でlbl.Width/Heightが不正確なため、
  // 仮の位置・サイズでいったんShowしてから、実体化後の正しいサイズで組み直す(2段階方式)。
  FSpotRatePopup.SetBounds(0, 0, 100, 100);
  FSpotRatePopup.Show;

  FSpotRatePopup.ClientWidth  := lbl.Width  + 16;
  FSpotRatePopup.ClientHeight := lbl.Height + 16;

  pt.X := 0;
  pt.Y := lblRate.Height;
  pt := lblRate.ClientToScreen(pt);
  FSpotRatePopup.Left := pt.X;
  FSpotRatePopup.Top  := pt.Y;

  FSpotRatePopup.Show;
end;

procedure TfrmRbnMonitor.SpotRatePopupClick(Sender: TObject);
var
  frm : TForm;
begin
  // 20260803-nakajimak: このハンドラはFSpotRatePopup自身(またはその子ラベル)のOnClickから
  // 呼ばれる。「処理中のイベントの発生元であるフォーム自身」をFreeAndNilで即時破棄すると、
  // まさにそのクリックイベント処理の途中でウィジェットが破棄されることになり、Access Violation
  // の原因になっていた(QT6ウィジェットセットで顕在化)。TCustomForm.Releaseは現在のイベント
  // 処理が完全に終わった後に安全に破棄する標準APIのため、こちらに変更する。
  if not Assigned(FSpotRatePopup) then Exit;
  frm := FSpotRatePopup;
  FSpotRatePopup := nil; // 先にnil化し、以後のlblRateClickでは「閉じている」状態として扱う
  frm.Release;
end;

procedure TfrmRbnMonitor.lConnect(aSocket: TLSocket);
begin
  //a connection that completes after the user's Disconnect or after the window was closed is not wanted any more
  if not FReconn.Wanted then
  begin
    lTelnet.Disconnect(True);
    exit
  end;
  FFramer.Clear;
  FLogin.Reset;
  SetPanel1Text('');    //"Reconnecting in n s" of the attempt that has just succeeded
  tbtnConnect.Action   := acDisconnect;
  sbRbn.Panels[0].Text := 'Connected to RBN';
  ClearAllCounters;
  WaitMe:=false;
  NoScroll:=false;
  NoSpotsRcvd:=false;
  lblRate.Hint:='Spot rate in minute:'+LineEnding+
                 ' Please wait. Counting...'+LineEnding+
                 '.'+LineEnding+
                 'Grid MAX rows: '+IntToStr(C_MAX_ROWS);
  lblRate.Caption:= 'Counting...';
  lblRate.Repaint;
  Application.ActivateHint(Mouse.CursorPos); // 20260803-nakajimak: 上記と同じ理由
end;

procedure TfrmRbnMonitor.lDisconnect(aSocket: TLSocket);
begin
  //a late event of an old socket must not reset the button/timers of the connection that is up now
  if lTelnet.Connected then
    exit;
  tbtnConnect.Action := acConnect;
  sbRbn.Panels[0].Text := 'Disconected';
  SetPanel1Text('');
  tmrSpotRate.Enabled:=False;
  lblRate.Hint:='';
  lblRate.Caption:= '';
  lblRate.Repaint;
  ScheduleReconnect          //only when the user still wants the link
end;

//Timer driven, never blocks the GUI. The delay grows 5, 10, 20 ... 300 s and starts again after a connection that
//delivered spots. Nothing is scheduled after the user's own Disconnect or when the window is closed.
procedure TfrmRbnMonitor.ScheduleReconnect;
var
  d : Integer;
begin
  if (not FReconn.Wanted) or tmrReconnect.Enabled then
    exit;
  d := FReconn.NextDelaySec;
  tmrReconnect.Interval := d * 1000;
  tmrReconnect.Enabled  := True;
  SetPanel1Text('Retry in ' + IntToStr(d) + ' s')   //short: fits the panel also in a narrow window
end;

procedure TfrmRbnMonitor.tmrReconnectTimer(Sender : TObject);
begin
  tmrReconnect.Enabled := False;
  if FReconn.Wanted and (not lTelnet.Connected) then
  begin
    SetPanel1Text('');
    acConnectExecute(nil)
  end
end;

procedure TfrmRbnMonitor.lError(const msg: AnsiString; aSocket: TLSocket);
begin
  //if dmData.DebugLevel >=1  then
     Writeln('Connect RBN FAILED: '+msg);
  if not lTelnet.Connected then
    ScheduleReconnect
end;

procedure TfrmRbnMonitor.SendLogin;
var
  UserName : String;
begin
  UserName := cqrini.ReadString('RBNMonitor', 'UserName', cqrini.ReadString('Station', 'Call', ''));
  if UserName <> '' then
    lTelnet.SendMessage(UserName + #13 + #10)
end;

const
  C_RBN_HEADERS : array[0..7] of String = ('Source','Time','Freq','DX','Mode','dB','Qsl','DXCC');

function TfrmRbnMonitor.RbnCell(ACol, ARow : Integer) : String;
var
  i : Integer;
begin
  Result := '';
  if (ACol < 0) or (ACol > 7) then
    exit;
  if ARow = 0 then
  begin
    Result := C_RBN_HEADERS[ACol];
    exit
  end;
  if (ARow < 1) or (ARow > FRowCount) then
    exit;
  i := (FRowHead + ARow - 1) mod Length(FRows);
  with FRows[i] do
    case ACol of
      0 : Result := Spotter;
      1 : Result := Time;
      2 : Result := Freq;
      3 : Result := Dx;
      4 : Result := Mode;
      5 : Result := Stren;
      6 : Result := Qsl;
      7 : Result := Dxcc
    end
end;

procedure TfrmRbnMonitor.AddRbnRow(const ASpotter, ATime, AFreq, ADx, AMode, AStren, AQsl, ADxcc : String);
var
  i : Integer;
begin
  if FRowCount >= Length(FRows) then
    DropOldestRows(1);
  i := (FRowHead + FRowCount) mod Length(FRows);
  with FRows[i] do
  begin
    Spotter := ASpotter; Time := ATime; Freq := AFreq; Dx := ADx;
    Mode := AMode; Stren := AStren; Qsl := AQsl; Dxcc := ADxcc
  end;
  inc(FRowCount);
  inc(FRowGen)
end;

procedure TfrmRbnMonitor.DropOldestRows(N : Integer);
var
  k : Integer;
begin
  if N > FRowCount then
    N := FRowCount;
  if N > 0 then
    inc(FRowGen);
  for k := 1 to N do
  begin
    FRows[FRowHead] := Default(TRbnRow);       // let go of the strings
    FRowHead := (FRowHead + 1) mod Length(FRows)
  end;
  dec(FRowCount, N)
end;

procedure TfrmRbnMonitor.ClearRbnRows;
begin
  DropOldestRows(FRowCount);
  FRowHead := 0
end;

procedure TfrmRbnMonitor.ApplyRowHeight;
begin
  //compact rows (text height + 1 px) whatever the font size and Preferences -> Fonts say: the list was tall
  //at the start and became compact after Preferences OK, and tall again after changing the font here
  sgRbn.Canvas.Font := sgRbn.Font;
  sgRbn.DefaultRowHeight := Max(14, sgRbn.Canvas.TextHeight('Wg') + 1)
end;

procedure TfrmRbnMonitor.DoSyncGridRows;
begin
  tmrGridSync.Enabled := False;
  FGridDirty := False;
  FLastGridSync := GetTickCount64;
  if sgRbn.RowCount <> FRowCount + 1 then
    sgRbn.RowCount := FRowCount + 1;
  if (not NoScroll) and (sgRbn.RowCount > sgRbn.FixedRows) then
    sgRbn.Row := sgRbn.RowCount - 1;
  sgRbn.Invalidate
end;

procedure TfrmRbnMonitor.GridSyncTimer(Sender : TObject);
begin
  tmrGridSync.Enabled := False;
  if FGridDirty then
    DoSyncGridRows
end;

procedure TfrmRbnMonitor.SyncGridRows;
begin
  //at most one RowCount/Row/repaint per 100 ms: a repaint per received chunk was 80 % of the CPU at 100 spots/s.
  //The rows themselves (FRows) are always current, RbnCell answers '' outside of FRowCount.
  //called after every received chunk, also when no spot reached the grid (dupes, filtered, server lines):
  //no new/dropped row and nothing to scroll -> no full grid repaint
  if (FRowGen = FSeenRowGen) and (not FGridDirty) and (sgRbn.RowCount = FRowCount + 1) and
     (NoScroll or (sgRbn.RowCount <= sgRbn.FixedRows) or (sgRbn.Row = sgRbn.RowCount - 1)) then
    exit;
  FSeenRowGen := FRowGen;
  FGridDirty := True;
  if GetTickCount64 - FLastGridSync >= 100 then
    DoSyncGridRows
  else
    tmrGridSync.Enabled := True
end;

procedure TfrmRbnMonitor.WorkedCachesCleared(Sender : TObject);
begin
  if g_DBCache <> nil then
    g_DBCache.Clear;
  if g_CoordByCall <> nil then
    g_CoordByCall.Clear;
  if g_CountryCache <> nil then
    g_CountryCache.Clear
end;

procedure TfrmRbnMonitor.QueueSpot(const ARaw : String; const ASpot : TRbnSpot);
var
  k, d : Integer;
begin
  //bounded: when it is full the OLDEST tenth goes, the newest spots are the ones worth showing
  if FQueueCount >= C_MAX_SPOT_QUEUE then
  begin
    d := C_MAX_SPOT_QUEUE div 10;
    for k := 0 to FQueueCount - d - 1 do
      FSpotQueue[k] := FSpotQueue[k + d];
    dec(FQueueCount, d);
    inc(FSpotCount.drop, d)
  end;
  FSpotQueue[FQueueCount].RawText := ARaw;     //written in place: one copy of the spot
  FSpotQueue[FQueueCount].Spot    := ASpot;
  inc(FQueueCount)
end;

procedure TfrmRbnMonitor.lReceive(aSocket: TLSocket);
var
  TheSpot       : TRbnSpot;
  tmp, buffer   : String;
  s             : String;
  dupStr        : String;
  ucLine        : String;
  i, k, idx     : Integer; // idx: 二分探索用
  j             : Integer;
begin
  if lTelnet.GetMessage(buffer) = 0 then exit;

  //a read can end in the middle of a spot: the unfinished tail waits in the framer for the next read
  FLines.Clear;
  FFramer.Feed(buffer, FLines);

  for k := 0 to FLines.Count - 1 do
  begin
    tmp := Trim(FLines[k]);
    if tmp = '' then
      continue;

    ucLine := UpperCase(tmp);     //once per line
    if (Pos('RATE', ucLine) > 0) then SetPanel1Text(tmp);

    if (Pos('DX DE', ucLine) > 0) then
    begin
      inc(FSpotCount.minute);
      ParseSpots(tmp, TheSpot);
      //the DX call goes into SQL, the Band map and New QSO: letters, digits and '/' only (HL1/JK1MGC, JA1ABC/1).
      //Anything else is counted as a failed line below. The spotter is not checked here.
      for j := 1 to Length(TheSpot.dxstn) do
        if not (TheSpot.dxstn[j] in ['A'..'Z','a'..'z','0'..'9','/']) then
        begin
          TheSpot.dxstn := '';
          break
        end;

      if (TheSpot.dxstn <> '') and OkSource(TheSpot) then
      begin
        FReconn.Reset;       //this connection delivers: the next loss starts with the short delay again
        if DupeFiltUsed then
        begin
          i := Pos('.', TheSpot.freq);
          if i > 0 then s := Trim(Copy(TheSpot.freq, 1, i - DupeResolution))
          else s := Trim(Copy(TheSpot.freq, 1, Length(TheSpot.freq) - (DupeResolution - 1)));
          dupStr := TheSpot.dxstn + s + TheSpot.mode;

          // 二分探索で高速チェック
          if not slDupeCheck.Find(dupStr, idx) then
          begin
            //the list is sorted, so Delete(0) removed the alphabetically smallest key, not the oldest:
            //the FIFO keeps the insertion order and names the key to evict
            if FDupeCnt = C_MAX_DUPE_LIST then
            begin
              if slDupeCheck.Find(FDupeFifo[FDupeHead], j) then
                slDupeCheck.Delete(j);
              FDupeFifo[FDupeHead] := dupStr;
              FDupeHead := (FDupeHead + 1) mod C_MAX_DUPE_LIST
            end
            else begin
              FDupeFifo[(FDupeHead + FDupeCnt) mod C_MAX_DUPE_LIST] := dupStr;
              Inc(FDupeCnt)
            end;
            slDupeCheck.Add(dupStr);
            QueueSpot(tmp, TheSpot);
            inc(FSpotCount.pass);
          end
          else inc(FSpotCount.dupe);
        end
        else
        begin
          QueueSpot(tmp, TheSpot);
          inc(FSpotCount.pass);
        end;
      end
      else if (TheSpot.dxstn = '') then
      begin
        inc(FSpotCount.fail);
        if sbRbn.Panels.Count > 2 then sbRbn.Panels[2].Text := 'Fail: ' + IntToStr(FSpotCount.fail);
      end;
    end
    else // システムメッセージ等
      if FLogin.WantsAnswer(tmp) then
        SendLogin;
  end;

  //"login:" / "Please enter your call:" do not end with a line end: they sit in the framer
  if (FFramer.Pending <> '') and FLogin.WantsAnswer(FFramer.Pending) then
    SendLogin;

  ProcessQueue; // キュー処理をトリガー
  lTelnet.CallAction;
end;

procedure TfrmRbnMonitor.ProcessQueue;
var
  i, n, k: Integer;
begin
  // 20260803-nakajimak: キュー内の項目はlReceiveで既にParseSpots/OkSource/
  // FSpotCount.minuteカウント済み。ここでの再パース・再判定は二重処理(バグ+性能劣化)
  // だったため廃止し、そのままSpotChecksAndShowへ渡す。
  // ロックはFQueueBusy専用フラグを使う(WaitMeはSpotChecksAndShow内で独立に
  // True/Falseされるため、共用すると処理途中でロックが解除されてしまうバグがあった)
  if FQueueBusy then Exit;
  FQueueBusy := True;
  try
    // no BeginUpdate/EndUpdate here: the TDrawGrid draws from FRows and no cell is changed, and inside an update
    // bracket SyncGridRows' RowCount/Row would not recompute the geometry (a lone spot stayed invisible)
    dmData.RbnBatchBegin;   // the log look-ups of this batch share one transaction instead of START/ROLLBACK each
    try
      n := FQueueCount;
      for i := 0 to n - 1 do
        //an exception for one spot must not leave the whole queue in place (spots 0..i-1 were shown again on
        //every receive and it raised again): the spot is dropped, the others are still processed
        try
          SpotChecksAndShow(FSpotQueue[i].RawText, FSpotQueue[i].Spot)   // by reference: no copy of the record
        except
          on E : Exception do
          begin
            WaitMe := False;      //SpotChecksAndShow sets it and did not reach its end
            if DebugThis then Writeln('RBNMonitor: spot dropped, ', E.Message, ' - ', FSpotQueue[i].RawText)
          end
        end;
      //spots that arrived while the batch was running (ProcessMessages inside) stay for the next round
      if FQueueCount < n then
        FQueueCount := 0       //QueueSpot dropped old entries of a full queue meanwhile
      else begin
        for k := 0 to FQueueCount - n - 1 do
          FSpotQueue[k] := FSpotQueue[n + k];
        FQueueCount := FQueueCount - n
      end;
      SyncGridRows;   // the grid learns the new row count once per batch
    finally
      dmData.RbnBatchEnd;
    end;
  finally
    FQueueBusy := False;
  end;
end;

procedure TfrmRbnMonitor.acConnectExecute(Sender: TObject);
var
  port   : Integer;
  server : String;
  user   : String;
begin
  if lTelnet.Connected then exit;

  FReconn.SetWanted(True);   //from now on a lost link is brought back (until the user disconnects)
  ClearAllCounters;
  ClearDupeList;
  //the per-call LoTW/eQSL flag cache grew for the whole session: a new connection starts with an empty one
  WorkedCachesCleared(nil);

  LoadConfig;

  server := cqrini.ReadString('RBNMonitor','ServerName','telnet.reversebeacon.net:7000');
  user   := cqrini.ReadString('RBNMonitor','UserName',cqrini.ReadString('Station', 'Call', ''));

  if (user='') then
  begin
    Application.MessageBox('User name is not defined!','Warning...',mb_ok+mb_IconWarning);
    acRbnServer.Execute;
    exit
  end;

  lTelnet.Host := Copy(server,1,Pos(':',server)-1);
  if not TryStrToInt(Copy(server,Pos(':',server)+1,6),port) then
    port := 7000;
  lTelnet.Port := port;
  if dmData.DebugLevel>=2 then Writeln(server,'   ',port);
  lTelnet.Connect;
  btnEatFocus.SetFocus;

end;

procedure TfrmRbnMonitor.acClearExecute(Sender: TObject);
begin
  WaitMe:=true;
  ClearRbnRows;
  ClearDupeList;
  
  // 行数を1（タイトル行のみ）に設定。ヘッダーはDrawCellがC_RBN_HEADERSから描く
  tmrGridSync.Enabled := False;
  FGridDirty := False;
  sgRbn.RowCount := 1;
  sgRbn.Invalidate;

  WaitMe:=false;
  frmRbnMonitor.Caption:= 'RBN Monitor';
  NoScroll:=false;
end;

procedure TfrmRbnMonitor.acDisconnectExecute(Sender: TObject);
begin
  FReconn.SetWanted(False);   //the user's own disconnect (or the window is closing): no reconnect
  tmrReconnect.Enabled := False;
  if sbRbn.Panels.Count > 1 then
    SetPanel1Text('');   //a pending "Reconnecting in n s" is void now
  //forced and unconditional: a soft disconnect left the old socket waiting for the server (its late OnDisconnect
  //then hit a newer connection) and a connect still in progress was not cancelled. Disconnect(True) closes and
  //frees the socket at once and fires no OnDisconnect, so the UI is set here.
  lTelnet.Disconnect(True);
  tmrUnfocus.Enabled:=false;
  tmrSpotRate.Enabled:=false;
  tbtnConnect.Action := acConnect;
  sbRbn.Panels[0].Text := 'Disconnected'
end;

procedure TfrmRbnMonitor.acFilterExecute(Sender: TObject);
begin
  with TfrmRbnFilter.Create(frmRbnMonitor) do
  try
    if ShowModal = mrOK then
      LoadConfig
  finally
    Free;
  end;
  btnEatFocus.SetFocus
end;

procedure TfrmRbnMonitor.acFontSettingsExecute(Sender: TObject);
begin
  dlgFont.Font := sgRbn.Font;
  if dlgFont.Execute then
  begin
    cqrini.WriteString('RBNMonitor','Font',dlgFont.Font.Name);
    cqrini.WriteInteger('RBNMonitor','FontSize',dlgFont.Font.Size);
    begin
      sgRbn.Font := dlgFont.Font;
      ApplyRowHeight
    end
  end;
  btnEatFocus.SetFocus
end;

procedure TfrmRbnMonitor.acHelpExecute(Sender : TObject);
begin
  dmUtils.OpenInApp(dmData.HelpDir+'h31.html')
end;

procedure TfrmRbnMonitor.acRbnServerExecute(Sender: TObject);
begin
  with TfrmRbnServer.Create(frmRbnMonitor) do
  try
    edtServerName.Text := cqrini.ReadString('RBNMonitor','ServerName','telnet.reversebeacon.net:7000');
    edtUserName.Text   := cqrini.ReadString('RBNMonitor','UserName',cqrini.ReadString('Station', 'Call', ''));
    if ShowModal = mrOK then
    begin
      cqrini.WriteString('RBNMonitor','ServerName',edtServerName.Text);
      cqrini.WriteString('RBNMonitor','UserName',edtUserName.Text)
    end
  finally
    Free
  end;
  btnEatFocus.SetFocus
end;

procedure TfrmRbnMonitor.acScrollDownExecute(Sender : TObject);
begin
  frmRbnMonitor.Caption:= 'RBN Monitor';
  NoScroll:=false;
  if sgRbn.RowCount > sgRbn.FixedRows then
    sgRbn.Row := sgRbn.RowCount - 1;
  btnEatFocus.SetFocus
end;

procedure TfrmRbnMonitor.FormClose(Sender: TObject;
  var CloseAction: TCloseAction);
var
  i : Integer;
begin
  for i:=0 to sgRbn.ColCount-1 do
    cqrini.WriteInteger('WindowSize','RbnCol'+IntToStr(i),sgRbn.ColWidths[i]);
  acDisconnectExecute(nil);
  SrcCalls.Clear;
  ClearDupeList;
  dmUtils.SaveWindowPos(self);
  tmrUnfocus.Enabled:=false;
  tmrGridSync.Enabled := False;
  FreeAndNil(FSpotRatePopup); // 20260803-nakajimak: ウィンドウを隠す際にポップアップが残らないようにする
end;

procedure TfrmRbnMonitor.FormCreate(Sender: TObject);
begin
  sbRbn.OnResize := @sbRbnResizeFit;   //panel 1 always takes the room between the status and "Fail:" panels
  sbRbn.OnDrawPanel := @sbRbnDrawPanelClip;
  if sbRbn.Panels.Count > 1 then
    sbRbn.Panels[1].Style := psOwnerDraw;   //drawn clipped, see FitStatusPanels
  sbRbn.ShowHint := True;
  sgRbn.RowCount := 1;
  SetLength(FRows, C_MAX_ROWS + 2);
  FRowHead := 0;
  FRowCount := 0;
  tmrSpotRate.Enabled := False;

  // 重複調査ロジックを最適化 (二分探索用設定)
  slDupeCheck := TStringList.Create;
  slDupeCheck.Sorted := True;           // ★必須：二分探索を有効化
  slDupeCheck.Duplicates := dupIgnore;  // 重複追加を自動抑制
  slDupeCheck.CaseSensitive := True;    // 必要に応じて調整
  FDupeHead := 0;                       // FIFO of the keys, see lReceive
  FDupeCnt  := 0;
  
  SrcCalls    := TStringList.Create;
  
  // 受信キューの初期化（ポーリング撤廃用、パース済みスポットを保持）
  SetLength(FSpotQueue, C_MAX_SPOT_QUEUE);
  FQueueCount := 0;
  FFramer     := TRbnLineFramer.Create;
  FLines      := TStringList.Create;
  FLogin.Reset;
  FReconn.Init;
  tmrReconnect := TTimer.Create(Self);
  tmrReconnect.Enabled := False;
  tmrReconnect.OnTimer := @tmrReconnectTimer;
  tmrGridSync := TTimer.Create(Self);
  tmrGridSync.Enabled  := False;
  tmrGridSync.Interval := 100;
  tmrGridSync.OnTimer  := @GridSyncTimer;
  FGridDirty    := False;
  FLastGridSync := 0;
  dmData.OnUserListsLoaded := @WorkedCachesCleared;   //lotw1.txt / eqsl.txt reloaded (not on QSO saves: the flags do not depend on the log)
  dmUtils.OnCoordinateCacheCleared := @WorkedCachesCleared;   //dxcc_ref reloaded

  lTelnet     := TLTelnetClientComponent.Create(nil);
  lTelnet.OnConnect    := @lConnect;
  lTelnet.OnDisconnect := @lDisconnect;
  lTelnet.OnReceive    := @lReceive;
  lTelnet.OnError      := @lError;

  // デバッグフラグ計算
  DebugThis := (dmData.DebugLevel >= 1) or ((abs(dmData.DebugLevel) and 32) = 32);

  // 20260803-nakajimak: マウスホバーのツールチップが確実に表示されない問題があったため、
  // lblRateをクリックで開閉するポップアップ方式に変更。クリック可能であることを示すカーソルも設定
  lblRate.Cursor  := crHandPoint;
  lblRate.OnClick := @lblRateClick;
end;


procedure TfrmRbnMonitor.FormDestroy(Sender: TObject);
begin
  if Assigned(dmData) then
    dmData.OnUserListsLoaded := nil;
  if Assigned(dmUtils) then
    dmUtils.OnCoordinateCacheCleared := nil;
  tmrGridSync.Enabled := False;
  FreeAndNil(lTelnet);
  FreeAndNil(SrcCalls);
  FreeAndNil(slDupeCheck);
  SetLength(FSpotQueue, 0); // ★破棄
  SetLength(FRows, 0);
  FreeAndNil(FFramer);
  FreeAndNil(FLines);
  FreeAndNil(FSpotRatePopup); // 20260803-nakajimak: 安全網
end;

procedure TfrmRbnMonitor.FormKeyUp(Sender : TObject; var Key : Word;
  Shift : TShiftState);
begin
  if (key= VK_ESCAPE) then
  begin
    frmNewQSO.ReturnToNewQSO;
    key := 0
  end
end;

procedure TfrmRbnMonitor.FormShow(Sender: TObject);
var
  i : Integer;
begin
  sgRbn.ColCount := 8;
  for i:=0 to sgRbn.ColCount-1 do
    sgRbn.ColWidths[i] := cqrini.ReadInteger('WindowSize','RbnCol'+IntToStr(i),70);

  dmUtils.LoadWindowPos(self);

  sgRbn.Options   := sgRbn.Options + [goColSizing] - [goRowSelect, goRangeSelect];
  sgRbn.Font.Name := cqrini.ReadString('RBNMonitor','Font','DejaVu Sans Mono');
  sgRbn.Font.Size := cqrini.ReadInteger('RBNMonitor','FontSize',10);
  ApplyRowHeight;

  if ( cqrini.ReadBool('RBN','AutoConnectM',False)) then
     acConnectExecute(nil);
end;

procedure TfrmRbnMonitor.sgRbnDblClick(Sender: TObject);
var i:Double;
    f:TFormatSettings;
    sFreq: String;
    sSafeCall: AnsiString; // ★変化点：メモリ干渉を防ぐための安全な AnsiString ローカル変数
    sSafeMode: AnsiString; // ★変化点：メモリ干渉を防ぐための安全な AnsiString ローカル変数
begin
  //if (sgRbn.Cells[1,sgRbn.Row]<>'Freq') then  //easy way, but works only with header
  f := DefaultFormatSettings;
  f.DecimalSeparator := '.';
//  if TryStrToFloat( sgRbn.Cells[1,sgRbn.Row],i,f) then
//    frmNewQSO.NewQSOFromSpot(sgRbn.Cells[2,sgRbn.Row],sgRbn.Cells[1,sgRbn.Row],sgRbn.Cells[3,sgRbn.Row],True);

  sFreq := Trim(RbnCell(2, sgRbn.Row)); // Freq列 = 2
  if (sgRbn.Row >= sgRbn.FixedRows) and TryStrToFloat(sFreq, i, f) then
  begin
    // ★変化点：StringGridのセルバッファから、ローカルの AnsiString 変数へ明示的に文字をコピー
    sSafeCall := AnsiString(Trim(RbnCell(3, sgRbn.Row)));  // DXコールサイン列 = 3
    sSafeMode := AnsiString(Trim(RbnCell(4, sgRbn.Row)));  // Mode列 = 4

    // ★変化点：参照カウンタを切り離し、メモリ空間を完全に物理隔離・一意化する
    UniqueString(sSafeCall);
    UniqueString(sSafeMode);

    // ★変化点：完全に隔離が確定した安全な文字列を引数に指定し、NewQSOウインドウへ転送
    frmNewQSO.NewQSOFromSpot(
      String(sSafeCall),
      sFreq,
      String(sSafeMode),
      True
    );
  end; // ★ if 文の閉じ
		
  frmRbnMonitor.Caption:= 'RBN Monitor';
  NoScroll:=false;
  
 if Assigned(frmNewQSO) and frmNewQSO.dbgrdQSOBefore.Visible then
 begin
   frmNewQSO.acShowRecentQSOsExecute(nil); // 一旦リフレッシュ（非表示化）
   frmNewQSO.acShowRecentQSOsExecute(nil); // 正規55カラムのみで安全に再描画
 end;
  
 // if not frmNewQSO.dbgrdQSOBefore.Visible then
   // frmNewQSO.acShowRecentQSOsExecute(nil);
    
   // if Assigned(frmNewQSO) and frmNewQSO.dbgrdQSOBefore.Visible then
   // frmNewQSO.dbgrdQSOBefore.Invalidate;
  
end;



procedure TfrmRbnMonitor.sgRbnDrawCell(Sender: TObject; aCol, aRow: Integer;
  aRect: TRect; aState: TGridDrawState);
var
  txt  : String;
  clip : TRect;
begin
  //TDrawGrid has painted the background (fixed header colour, selection) before this event
  txt := RbnCell(aCol, aRow);
  if txt = '' then
    exit;
  sgRbn.Canvas.Brush.Style := bsClear;      //colours and font of the cell state are already set by the grid
  clip := aRect;
  Dec(clip.Right, 3);                        //a too long text ends 3 px before the border, as in the TStringGrid
  sgRbn.Canvas.TextRect(clip, aRect.Left + 3, aRect.Top + (aRect.Bottom - aRect.Top - sgRbn.Canvas.TextHeight(txt)) div 2, txt)
end;

procedure TfrmRbnMonitor.sgRbnHeaderSized(Sender: TObject; IsColumn: Boolean;
  Index: Integer);
begin
  btnEatFocus.SetFocus
end;

procedure TfrmRbnMonitor.sgRbnMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
  var
  	tgtCol, tgtRow: Integer;
begin
  frmRbnMonitor.Caption:= 'RBN Monitor  PAUSED!';
  tmrUnfocus.Enabled:=true;
  NoScroll:=True;
  sgRbn.MouseToCell(X, Y, tgtCol, tgtRow);
  if (tgtRow >= sgRbn.FixedRows) and (tgtRow < sgRbn.RowCount) then
  	sgRbn.Row := tgtRow;
end;

procedure TfrmRbnMonitor.tmrSpotRateTimer(Sender: TObject);
begin
  tmrSpotRate.Enabled:=False;
  FSpotCount.total:=FSpotCount.total+FSpotCount.spot;

  lblRate.Caption:=IntToStr(FSpotCount.minute)+'/'+IntToStr(FSpotCount.spot)+'/min';
  lblRate.Hint:='Spot rate during last minute:'+LineEnding+
                 ' Spots received: '+IntToStr(FSpotCount.minute)+LineEnding+
                 ' Duplicates: '+IntToStr(FSpotCount.dupe)+LineEnding+
                 ' Dropped (overload): '+IntToStr(FSpotCount.drop)+LineEnding+
                 ' Passed to RBN filter: '+IntToStr(FSpotCount.pass)+LineEnding+
                 ' Passed by RBN filter settings: '+IntToStr(FSpotCount.spot)+LineEnding+
                 ' From RBNmonitor to xplanet: '+IntToStr(FSpotCount.xplanet)+LineEnding+
                 ' From RBNmonitor to BandMap: '+IntToStr(FSpotCount.BandMap)+LineEnding+
                 '--------------------------------------'+LineEnding+
                 'Total spots since connected: '+IntToStr(FSpotCount.total)+LineEnding+
                 '.'+LineEnding+
                 'Grid MAX rows: '+IntToStr(C_MAX_ROWS);

  // 20260803-nakajimak: マウスが既にlblRate上に乗ったままの状態でHintの中身だけを
  // 書き換えても、LCLはマウス移動がない限りツールチップを再表示しない(既知の挙動)。
  // Application.ActivateHintで明示的に再アクティブ化し、更新後の内容が
  // すぐにツールチップへ反映されるようにする。
  Application.ActivateHint(Mouse.CursorPos);

  // 20260803-nakajimak: 以前はここで毎分Panels[1]を強制的に空にしていたが、
  // RBNサーバーからの次の"Spot rate"行が届くまで直前の値を表示し続けるよう変更。
  // (接続断時はlDisconnectで、再接続シーケンスではReconnectで別途クリアされる)

  if (FSpotCount.minute=0) and NoSpotsRcvd then  //takes two minutes(rounds) to initiate reconnect when zero spots received.
  begin
    //forced: no OnDisconnect follows, so what lDisconnect does is done here (the link is still wanted).
    //lConnect starts the counters and this timer again.
    lTelnet.Disconnect(True);
    tbtnConnect.Action := acConnect;
    sbRbn.Panels[0].Text := 'Disconected';
    SetPanel1Text('');
    lblRate.Hint:='';
    lblRate.Caption:= '';
    lblRate.Repaint;
    NoSpotsRcvd := False;
    tmrSpotRate.Enabled := False;
    ScheduleReconnect;
    exit
  end;
  NoSpotsRcvd:=(FSpotCount.minute=0);
  ClearCounters;
end;

procedure TfrmRbnMonitor.FormDeactivate(Sender: TObject);
begin
  frmRbnMonitor.Caption:= 'RBN Monitor';
  tmrUnfocus.Enabled:=false;
  NoScroll:=false;
end;

procedure TfrmRbnMonitor.tmrUnfocusTimer(Sender: TObject);
begin
  tmrUnfocus.Enabled:=false;
  Self.FormDeactivate(nil);
end;
//-------------------------------------------------
procedure TfrmRbnMonitor.LoadConfig;

begin
    WaitMe:=true;

    fil_SrcCont := cqrini.ReadString('RBNFilter','SrcCont',C_RBN_CONT);

    SrcCalls.Clear;    //we need to do this via another TString list. Direct mods to fil_SrcCalls cause SIGSEGV
    SrcCalls.Delimiter:=',';
    SrcCalls.AddDelimitedtext(cqrini.ReadString('RBNFilter','SrcCall',''));
    fil_SrcCalls := SrcCalls;

    fil_IgnWkdHour    := (cqrini.ReadInteger('RBNFilter','Ignore',0) = 1);
    fil_IgnDate       := (cqrini.ReadInteger('RBNFilter','Ignore',0) = 2);

    fil_IgnHourValue  := cqrini.ReadInteger('RBNFilter','IgnHourValue',48);
    fil_IgnDateValue  := cqrini.ReadString('RBNFilter','IgnDateValue','');
    fil_IgnTimeValue  := cqrini.ReadString('RBNFilter','IgnTimeValue','');

    fil_AllowAllCall          := cqrini.ReadBool('RBNFilter','AllowAllCall',True);
    fil_AllowOnlyCall         := cqrini.ReadBool('RBNFilter','AllowOnlyCall',False);
    fil_AllowOnlyCallValue    := cqrini.ReadString('RBNFilter','AllowOnlyCallValue','');
    fil_AllowOnlyPref         := cqrini.ReadBool('RBNFilter','AllowOnlyPref',False);
    fil_AllowOnlyPrefValue    := cqrini.ReadString('RBNFilter','AllowOnlyPrefValue','');
    if fil_AllowOnlyPref then
     Begin
      if  fil_AllowOnlyPrefValue='' then
       Begin
        fil_AllowOnlyPref:=false;
        fil_AllowAllCall:=true;
       end
       else
       Begin
        fil_PrefList:= SplitString(fil_AllowOnlyPrefValue,',');
       end;
     end;
    fil_AllowOnlyCallReg      := cqrini.ReadBool('RBNFilter','AllowOnlyCallReg',False);
    fil_AllowOnlyCallRegValue := cqrini.ReadString('RBNFilter','AllowOnlyCallRegValue','');
    //an invalid expression (e.g. "*JA") raised at every spot: check it once here and switch the filter off for
    //this session when it does not compile (no dialog, LoadConfig also runs on the reconnect path)
    if fil_AllowOnlyCallReg and (trim(fil_AllowOnlyCallRegValue) <> '') then
    begin
      try
        reg.Expression := fil_AllowOnlyCallRegValue;
        reg.Compile
      except
        on E : Exception do
        begin
          fil_AllowOnlyCallReg := False;
          if DebugThis then Writeln('RBNMonitor: invalid callsign regexp, filter is off - ', E.Message)
        end
      end
    end;

    fil_AllowCont  := cqrini.ReadString('RBNFilter','AllowCont',C_RBN_CONT);
    fil_AllowBands := cqrini.ReadString('RBNFilter','AllowBands',C_RBN_BANDS);
    fil_AllowModes := cqrini.ReadString('RBNFilter','AllowModes',C_RBN_MODES);
    fil_AllowCnty  := cqrini.ReadString('RBNFilter','AllowCnty','');
    fil_NotCnty    := cqrini.ReadString('RBNFilter','NotCnty','');

    // 20260820-nakajimak: 毎スポット行われていたフィルタ文字列の結合をここで一度だけ実行しキャッシュする
    fil_AllowBandsHasRig      := Pos('RIG',UpperCase(fil_AllowBands))>0;
    fil_AllowModesHasRig      := Pos('RIG',UpperCase(fil_AllowModes))>0;
    fil_AllowBandsCSV         := ','+fil_AllowBands+',';
    fil_AllowModesCSV         := ','+fil_AllowModes+',';
    fil_AllowOnlyCallValueCSV := fil_AllowOnlyCallValue+',';
    fil_AllowContCSV          := fil_AllowCont+',';
    fil_NotCntyCSV            := fil_NotCnty+',';
    fil_AllowCntyCSV          := fil_AllowCnty+',';

    fil_LoTWOnly := cqrini.ReadBool('RBNFilter','LoTWOnly',False);
    fil_eQSLOnly := cqrini.ReadBool('RBNFilter','eQSLOnly',False);

    fil_NewDXCOnly := cqrini.ReadBool('RBNFilter','NewDXCOnly',False);
    //note: we can do WriteString and then ReadInteger if parameter has only numbers. No conversion needed.

    //fil_ToBandMap           := cqrini.ReadBool('RBMonitor','ToBandMap',false);
    // 20260803-nakajimak: 書込側(fRbnFilter.pas)は'RBNMonitor'セクションに保存しているが、
    // ここは綴りが異なる'RBMonitor'(Nなし)を参照しており、設定画面のチェックボックスの値が
    // 一切反映されない不整合だった。正しいセクション名に修正。
    fil_ToBandMap           := cqrini.ReadBool('RBNMonitor','ToBandMap',True);
    fil_AllToBandMap        := cqrini.ReadBool('RBNMonitor','AllToBandMap',False);
    fil_gcfgNewCountryColor := cqrini.ReadInteger('DXCluster','NewCountry',0);
    fil_gcfgNewBandColor    := cqrini.ReadInteger('DXCluster','NewBand',0);
    fil_gcfgNewModeColor    := cqrini.ReadInteger('DXCluster','NewMode',0);
    fil_gcfgUseBackColor    := cqrini.ReadBool('LoTW','UseBackColor',True);
    fil_gcfgeUseBackColor   := cqrini.ReadBool('LoTW','eUseBackColor',True);
    fil_gcfgBckColor        := cqrini.ReadInteger('LoTW','BckColor',clMoneyGreen);
    fil_gcfgeBckColor       := cqrini.ReadInteger('LoTW','eBckColor',clSkyBlue);
    fil_gcfgUseDXCColors    := cqrini.ReadBool('BandMap','UseDXCColors',False);

    DupeResolution:=cqrini.ReadInteger('RBNMonitor','DupeRes',1);
    DupeFiltUsed := cqrini.ReadBool('RBNMonitor','DupeFiltUsed', false);

    WaitMe:=false;
    frmRbnMonitor.Caption:= 'RBN Monitor';
    NoScroll:=false;
  end;

procedure TfrmRbnMonitor.ParseSpots(spot : String; var InSpot : TRBNSpot);
var
  sp, fr, dx, md, st : String;
begin
  // 構造体の初期化
  FillChar(InSpot, SizeOf(InSpot), 0);
  //single pass scan in uRbnLink (also reads the six digit VHF frequency that has no space after the colon)
  if RbnParseSpotLine(spot, sp, fr, dx, md, st) then
  begin
    InSpot.spotter := sp;
    InSpot.freq    := fr;
    InSpot.dxstn   := dx;
    InSpot.mode    := md;
    InSpot.stren   := st
  end
end;

function TfrmRbnMonitor.OkSource(var ASpot:TRBNSpot) : Boolean;
var
  i:integer;
  SrcCont  : String;
  Country  : String;
  waz,itu  : String;
  pfx      : String;

begin
 with ASpot do
  begin
   if (fil_SrcCalls.Count>0) then //chk source here before dupe check.
    Begin
     Result:=false;
     for i:=0 to fil_SrcCalls.Count-1 do
      Begin
        if (pos(fil_SrcCalls.Strings[i], spotter)=1) then  //begins with definition
                                   begin
                                     Result := True;
                                     Break;
                                   end;
      end;
     if Not Result then
        Begin
          if DebugThis then
                                  Writeln('RBNMonitor: ','Wrong source callsign - ',Spotter);
          Exit
        end
       else
         if DebugThis then
                                  Writeln('RBNMonitor: ','Source callsign passed - ',Spotter);
    end
   else   //if not source call defined then check continent
    begin
     Result:=true;
     if fil_SrcCont<>C_RBN_CONT then
       begin
        CachedCountry(spotter,pfx,Country,waz,itu,SrcCont);
        if (Pos(SrcCont+',',fil_SrcCont+',') = 0) and (fil_SrcCont<>'') then
        begin
          if DebugThis then Writeln('RBNMonitor: ','Wrong source continent - ',SrcCont);
          Result:=false;
          exit
        end
        else
         if DebugThis then
                                  Writeln('RBNMonitor: ','Source continent passed - ',Spotter);
       end;
    end;
  end;
end;
function TfrmRbnMonitor.AllowedSpot(var ASpot:TRBNSpot) : Boolean;
var
  SrcCont  : String;
  DestCont : String;
  Country  : String;
  waz,itu  : String;
  pfx      : String;
  LastDate : String;
  LastTime : String;
  Band     : String;
  tmp      : String;
  adif     : Word;
  index    : Integer;
  f        : Double;
  i,c      : integer;
  SpotterOk,
  PrefixOk : Boolean;

begin
  Result := False;

 With ASpot do
 Begin

  if fil_IgnWkdHour then
  begin
    //DateHoursAgo has minute resolution: one calculation per second is enough for the whole batch
    if (g_HoursSec <> GetTickCount64 div 1000) or (g_HoursVal <> fil_IgnHourValue) then
    begin
      g_HoursDate := '';
      g_HoursTime := '';
      dmUtils.DateHoursAgo(fil_IgnHourValue,g_HoursDate,g_HoursTime);
      g_HoursSec := GetTickCount64 div 1000;
      g_HoursVal := fil_IgnHourValue
    end;
    LastDate := g_HoursDate;
    LastTime := g_HoursTime;
  end
  else begin
   if  fil_IgnDate then
    begin
    LastDate := fil_IgnDateValue;
    LastTime := fil_IgnTimeValue;
    end  else
     Begin  //IgnNone
       LastDate := Copy(frmMain.sbMain.Panels[4].Text,1,10);
       LastTime := Copy(frmMain.sbMain.Panels[4].Text,13,5);
     end;
  end;

  Band := dmDXCluster.GetBandFromFreq(freq,True);
  if (Band='') then
  begin
    if DebugThis then Writeln('RBNMonitor: ','Wrong band - ',Band);
    exit
  end;
  if fil_AllowOnlyCall then
  begin
    if Pos(dxstn+',',fil_AllowOnlyCallValueCSV) = 0 then
    begin
      if DebugThis then Writeln('RBNMonitor: ','Station is not between allowed callsigns - ',dxstn);
      exit
    end
  end;
  if fil_AllowOnlyPref then
  begin
     for c:=0 to length(fil_PrefList)-1 do
      Begin
         PrefixOk:=pos(fil_PrefList[c],dxstn)=1;
         if PrefixOk then
                       break;
      end;
     if not PrefixOk then
        Begin
           if DebugThis then
                        Writeln('RBNMonitor: ','Station is not in prefix list - ',dxstn);
           exit
        end;
  end;
  if fil_AllowOnlyCallReg then
   begin
   if (trim(fil_AllowOnlyCallRegValue)='') or (trim(dxstn)='') then
    begin    // do not allow empty regexp
      if DebugThis then Writeln('RBNMonitor: ','Station or allowed callsigns - empty ');
      exit
    end;
    reg.Expression  := fil_AllowOnlyCallRegValue;
    reg.InputString := dxstn;
    if not reg.Exec(1) then
    begin
      if DebugThis then Writeln('RBNMonitor: ','Station is not between allowed callsigns - ',dxstn);
      exit
    end
  end;
  if fil_AllowBandsHasRig then
  begin
    tmp := StringReplace(fil_AllowBands,'RIG', dmDXCluster.GetBandFromFreq(FloatToStr(frmTRXControl.GetFreqkHz),True),[rfReplaceAll,rfIgnoreCase]);
    tmp := ','+tmp+',';
  end
  else
    tmp := fil_AllowBandsCSV;
  if (Pos(','+band+',',tmp)=0) and (fil_AllowBands<>'') then
  begin
    if DebugThis then Writeln('RBNMonitor: ','This band is NOT allowed - ',band);
    exit
  end;
  if fil_AllowModesHasRig then
  begin
    tmp := StringReplace(fil_AllowModes,'RIG',frmTRXControl.GetActualMode,[rfReplaceAll,rfIgnoreCase]);
    tmp := ','+tmp+',';
  end
  else
    tmp := fil_AllowModesCSV;
  if DebugThis then Writeln(mode,'->',tmp);
  if (Pos(','+mode+',',tmp)=0) and (fil_AllowModes<>'') then
  begin
    if DebugThis then Writeln('RBNMonitor: ','This mode is NOT allowed - ',mode);
    exit
  end;
  adif := CachedCountry(dxstn,Pfx,Country,waz,itu,DestCont);

  if (Pos(DestCont+',',fil_AllowContCSV) = 0) and (fil_AllowCont<>'') then
  begin
    if DebugThis then Writeln('RBNMonitor: ','Wrong continent - ',DestCont);
    exit
  end;
  if ((fil_NotCnty<>'') and (Pos(pfx+',',fil_NotCntyCSV)>0)) then
  begin
    if DebugThis then Writeln('RBNMonitor: ','This country is not allowed - ',pfx);
    exit
  end;

  if ((fil_AllowCnty<>'') and (Pos(pfx+',',fil_AllowCntyCSV)=0)) then
  begin
    if DebugThis then Writeln('RBNMonitor: ','This country is not allowed - ',pfx);
    exit
  end;
  if fil_LoTWOnly and (LoTW<>'L') then
  begin
    if DebugThis then Writeln('RBNMonitor: ','This station is not LoTW user - ',dxstn);
    exit
  end;
  if fil_eQSLOnly and (eQSL<>'E') then
  begin
    if DebugThis then Writeln('RBNMonitor: ','This station is not eQSL user - ',dxstn);
    exit
  end;
  // build 111: the DB look-up comes after all the cheap filters (every one of them is a plain exit with Result False)
  if dmData.IsCallInLogR(dxstn,Band,mode,LastDate,LastTime) then
  begin
    if DebugThis then Writeln('RBNMonitor: ','Station already exist in the log - ',dxstn);
    exit
  end;
  dmData.RbnMonDXCCInfo(adif,band,mode,DxccWithLoTW,index);
  case index of
    1 : dxinfo := 'N';
    2 : dxinfo := 'B';
    3 : dxinfo := 'M';
    else
     Begin
      dxinfo := '';
      // 20260803-nakajimak: fil_AllToBandMap(コンテスト用「全スポットをBandMapへ送る」)が有効な場合は、
      // New/Band-new/Mode-newでなくてもここでexitせず先へ進める(BandMapへは送るが、
      // RBNモニターのグリッド自体への表示可否はSpotChecksAndShow側で従来通り判定する)
      if fil_NewDXCOnly and (not fil_AllToBandMap) then
                        Begin
                          if DebugThis then Writeln('RBNMonitor: ','Not new one, band or mode - ',dxstn);
                          exit;
                        end;
     end;
  end; //case
  Result := True
 end;
end;

// =======================================================================
// 【最終最適化】手続き外（implementation部）に配置し、毎回の構造体コピーを排除
// =======================================================================
var
  g_RbnFmt: TFormatSettings;
  g_RbnFmtInited: Boolean = False;

procedure TfrmRbnMonitor.SpotChecksAndShow(const tmp:String; var CSpot:TRBNSpot);
var
  i,
  bkCOlor,
  sColor  : Integer;
  band    : String;
  Mfreq   : String;
  dfreq   : extended;
  cLat,
  clon    : Currency;
  rbnTime : String;
  idx     : Integer;
  ucCall  : String;  // 20260803-nakajimak: TDictionaryキー用(大小文字を正規化)
  cFlags  : Byte;
  cPair   : TCoordPair;
  ShowInRbnGrid : Boolean; // 20260803-nakajimak: RBNモニターのグリッドに表示するか(BandMap転送可否とは独立に判定)
begin
  if tmp='' then exit;

  if not g_RbnFmtInited then
  begin
    g_RbnFmt := DefaultFormatSettings;
    g_RbnFmt.DecimalSeparator := '.';
    g_RbnFmtInited := True;
  end;

  rbnTime := '';
  for idx := Length(tmp) downTo 5 do
  begin
    if ((tmp[idx] = 'Z') or (tmp[idx] = 'z')) and
       (tmp[idx-1] >= '0') and (tmp[idx-1] <= '9') and
       (tmp[idx-2] >= '0') and (tmp[idx-2] <= '9') and
       (tmp[idx-3] >= '0') and (tmp[idx-3] <= '9') and
       (tmp[idx-4] >= '0') and (tmp[idx-4] <= '9') then
    begin
      if (idx = 5) or (tmp[idx-5] <= ' ') then
      begin
        SetLength(rbnTime, 5);
        rbnTime[1] := tmp[idx - 4];
        rbnTime[2] := tmp[idx - 3];
        rbnTime[3] := ':';
        rbnTime[4] := tmp[idx - 2];
        rbnTime[5] := tmp[idx - 1];
        Break;
      end;
    end;
  end;

  if rbnTime = '' then
    rbnTime := FormatDateTime('hh:nn', Now);

  with CSpot do
  Begin
    WaitMe:=true;

    if (g_DBCache <> nil) then
    begin
      ucCall := UpperCase(dxstn); // 旧TStringList(CaseSensitive=False)と同じ大小文字非依存の挙動を維持
      if g_DBCache.TryGetValue(ucCall, cFlags) then
      begin
        if (cFlags and 1) <> 0 then LoTW := 'L' else LoTW := '';
        if (cFlags and 2) <> 0 then eQSL := 'E' else eQSL := '';
      end
      else
      begin
        if dmData.UsesLotw(dxstn) then LoTW := 'L' else LoTW := '';
        if dmDXCluster.UseseQSL(dxstn) then eQSL := 'E' else eQSL := '';
        
        cFlags := 0;
        if LoTW = 'L' then cFlags := cFlags or 1;
        if eQSL = 'E' then cFlags := cFlags or 2;
        
        g_DBCache.Add(ucCall, cFlags);
      end;
    end;

    if DebugThis then
       Writeln('RBNMonitor: LotW+eQSL - ',dxstn,' - ',LoTW,eQSL);

    //a frequency that is not a number > 0 gives no row and no Band map entry (it was added at 0 kHz)
    dFreq := 0.0;
    if AllowedSpot(CSpot) and TryStrToFloat(freq, dFreq, g_RbnFmt) and (dFreq > 0) then
    begin
      begin
        // 20260803-nakajimak: 「Newのみ表示」フィルタ(fil_NewDXCOnly)は従来通りRBNモニターの
        // グリッド表示にのみ適用する。fil_AllToBandMapによってAllowedSpotがNew以外も通すように
        // なっても、グリッド自体への表示は本来のNewフィルタ条件のままとする。
        ShowInRbnGrid := (not fil_NewDXCOnly) or (dxinfo <> '');

        if ShowInRbnGrid then
        begin
          //FRowCount rows + the header row = the old sgRbn.RowCount
          if (FRowCount + 1 >= C_MAX_ROWS) and NoScroll then
            DropOldestRows(1);

          AddRbnRow(spotter, rbnTime, freq, dxstn, mode, stren, LoTW+eQSL, dxinfo);
          inc(FSpotCount.spot);

          // 20260820-nakajimak: バッチトリム化。閾値到達の都度1行だけ削除するのではなく、
          // 一度に(C_TRIM_BATCH分の余白を残して)まとめて削除し、以後は再び閾値へ
          // 到達するまで(≒C_TRIM_BATCH件のスポットぶん)トリムを行わない。
          // 表示順(古い行が先頭から消える)は従来どおり維持される。
          if (FRowCount >= C_MAX_ROWS-200) and (not NoScroll) then
            DropOldestRows(FRowCount + 1 - (C_MAX_ROWS-200-C_TRIM_BATCH - 1));

          if frmGrayline.acLinkToRbnMonitor.Checked and frmGrayline.Showing then
            Begin
              frmGrayline.AddSpotToList(tmp);
              inc(FSpotCount.xplanet);
            end;

        end;

        // 20260803-nakajimak: BandMapへの転送はfil_NewDXCOnlyの影響を受けない。
        // (fil_NewDXCOnly=True かつ fil_AllToBandMap=False の場合は、そもそも
        //  AllowedSpotの時点でexitしておりこのブロックには到達しない=従来通りの挙動)
        if fil_ToBandMap and frmBandMap.Showing then
        begin
          Mfreq := FloatToStr(dFreq / 1000, g_RbnFmt);   //dFreq was converted and checked above
          
          bkColor := clWindow;
          sColor  := clDefault;
          
          if fil_gcfgUseDXCColors then
          begin
            case dxinfo of
              'N': sColor := fil_gcfgNewCountryColor;
              'B': sColor := fil_gcfgNewBandColor;
              'M': sColor := fil_gcfgNewModeColor;
            end;

            if fil_gcfgeUseBackColor and (eQSL = 'E') then
              bkColor := fil_gcfgeBckColor;
            if fil_gcfgUseBackColor and (LoTW = 'L') then
              bkColor := fil_gcfgBckColor;
          end;
          
          cLat := 0;
          cLon := 0;
          //GetPfx + GetCoordinate (DXCC engine + dxcc_ref) once per call until the caches are cleared
          if (g_CoordByCall <> nil) and g_CoordByCall.TryGetValue(dxstn, cPair) then
          begin
            cLat := cPair.Lat;
            cLon := cPair.Lon
          end
          else begin
            dmUtils.GetCoordinate(dmUtils.GetPfx(dxstn), cLat, cLon);
            if g_CoordByCall <> nil then
            begin
              if g_CoordByCall.Count > 20000 then
                g_CoordByCall.Clear;
              cPair.Lat := cLat;
              cPair.Lon := cLon;
              g_CoordByCall.AddOrSetValue(dxstn, cPair)
            end
          end;
          
          frmBandMap.AddToBandMap(dFreq, dxstn, mode, dmUtils.GetBandFromFreq(Mfreq), '', cLat, cLon,
                                 sColor, bkColor, False, (LoTW = 'L'), (eQSL = 'E') , 'RBN') ;
          
          inc(FSpotCount.BandMap);
        end;
      end;
    end;
    WaitMe:=False;

    if NoScroll then exit;
  end;
end;

initialization
  g_DBCache := TDBCache.Create;
  g_CoordByCall := TCoordByCall.Create;
  g_CountryCache := TCountryByCall.Create;
finalization
  g_CountryCache.Free;
  g_CountryCache := nil;
  g_DBCache.Free;
  g_DBCache := nil;
  g_CoordByCall.Free;
  g_CoordByCall := nil;
  
end.

