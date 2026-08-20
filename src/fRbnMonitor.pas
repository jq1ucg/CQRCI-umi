unit fRbnMonitor;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, FileUtil, LResources, Forms, Controls, Graphics, Dialogs,
  ComCtrls, ActnList, StdCtrls, Grids, lNetComponents, lNet, lclType, ExtCtrls,
  RegExpr, StrUtils, Generics.Collections;

const
  C_MAX_ROWS = 1250;     //max lines in the list of RBN spots (800 rows + 200 rows overhead for pausing)
  C_MAX_DUPE_LIST = 300; //max spots for dupe check. Should be enough to filter same spot from different spotters
  C_TRIM_BATCH = 100;    // 20260820-nakajimak: once the grid crosses the trim threshold, remove
                         // this many extra rows in one go instead of trimming a single row every
                         // spot; the grid then grows again for ~C_TRIM_BATCH spots before the next
                         // batch trim, turning an O(rows) DeleteRow shift on every spot into an
                         // amortized/intermittent cost.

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
    sgRbn: TStringGrid;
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
    FSpotQueue     : specialize TList<TQueuedSpot>; // 20260803-nakajimak: 受信キュー(パース済み)
    slDupeCheck    : TStringlist;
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

    FSpotRatePopup            : TForm; // 20260803-nakajimak: Spot rateラベルのクリックで開閉するポップアップ
                                        // (マウスホバーのツールチップが確実に表示されないため、クリック方式に変更)

    procedure lConnect(aSocket: TLSocket);
    procedure lDisconnect(aSocket: TLSocket);
    procedure lReceive(aSocket: TLSocket);
    procedure ProcessQueue;       // ★追加：イベント駆動用手続き
    procedure ClearAllCounters;
    procedure ClearCounters;
    procedure ParseSpots(spot:String; var InSpot:TRBNSpot);
    procedure SpotChecksAndShow(const tmp:String;CSpot:TRBNSpot);
    procedure Reconnect;
    procedure lError(const msg: AnsiString; aSocket: TLSocket);
    procedure LoadConfig;
    procedure lblRateClick(Sender: TObject);       // 20260803-nakajimak
    procedure SpotRatePopupClick(Sender: TObject);  // 20260803-nakajimak

    function OkSource(var ASpot:TRBNSpot) : Boolean;
    function AllowedSpot(var ASpot:TRBNSpot) : Boolean;

  public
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

var
  g_DBCache: TDBCache = nil; // コールサインごとのLoTW/eQSL結果を保持する高速キャッシュ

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

procedure TfrmRbnMonitor.ClearCounters;
begin
  FSpotCount.minute   := 0;   // total received from telnet during one minute
  FSpotCount.dupe     := 0;   // duplicates filtered with pre-dupe-filtering
  FSpotCount.pass     := 0;   // passed to RBN filter section
  FSpotCount.spot     := 0;   // added to RBN grid table
  FSpotCount.BandMap  := 0;   // passed to BandMap
  FSpotCount.xplanet  := 0;   // passed to xplanet
  FSpotCount.fail     := 0;   // ★累積失敗数をリセット
  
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
  tbtnConnect.Action := acConnect;
  sbRbn.Panels[0].Text := 'Disconected';
  sbRbn.Panels[1].Text :=  '';
  tmrSpotRate.Enabled:=False;
  lblRate.Hint:='';
  lblRate.Caption:= '';
  lblRate.Repaint;
end;

procedure TfrmRbnMonitor.Reconnect;
var i:integer;
Begin
  acDisconnectExecute(nil);
  sbRbn.Panels[1].Text :=  'Reconneting in 20secs';
  for i:=1 to 200 do
   Begin
    sleep(100);
    Application.ProcessMessages;
   end;
  sbRbn.Panels[1].Text :=  '';
  acConnectExecute(nil);
end;

procedure TfrmRbnMonitor.lError(const msg: AnsiString; aSocket: TLSocket);
begin
  //if dmData.DebugLevel >=1  then
     Writeln('Connect RBN FAILED: '+msg);
end;

procedure TfrmRbnMonitor.lReceive(aSocket: TLSocket);
const
  CR = #13; LF = #10;
var
  TheSpot       : TRbnSpot;
  sStart, sStop : Integer;
  tmp, buffer   : String;
  UserName, s   : String;
  dupStr        : String;
  i, idx        : Integer; // idx: 二分探索用
  localBuf      : String;
  qSpot         : TQueuedSpot; // 20260803-nakajimak
begin
  if lTelnet.GetMessage(buffer) = 0 then exit;

  SetLength(localBuf, Length(buffer));
  if Length(buffer) > 0 then Move(buffer[1], localBuf[1], Length(buffer));

  sStart := 1;
  while sStart <= Length(localBuf) do
  begin
    sStop := PosEx(CR, localBuf, sStart);
    if sStop = 0 then sStop := Length(localBuf) + 1;

    tmp := Trim(Copy(localBuf, sStart, sStop - sStart));
    if tmp <> '' then
    begin
      if (Pos('RATE', UpperCase(tmp)) > 0) then sbRbn.Panels[1].Text := tmp;

      if (Pos('DX DE', UpperCase(tmp)) > 0) then
      begin
        inc(FSpotCount.minute);
        ParseSpots(tmp, TheSpot);

        if (TheSpot.dxstn <> '') and OkSource(TheSpot) then
        begin
          if DupeFiltUsed then
          begin
            i := Pos('.', TheSpot.freq);
            if i > 0 then s := Trim(Copy(TheSpot.freq, 1, i - DupeResolution))
            else s := Trim(Copy(TheSpot.freq, 1, Length(TheSpot.freq) - (DupeResolution - 1)));
            dupStr := TheSpot.dxstn + s + TheSpot.mode;

            // 二分探索で高速チェック
            if not slDupeCheck.Find(dupStr, idx) then
            begin
              slDupeCheck.Add(dupStr);
              if slDupeCheck.Count >= C_MAX_DUPE_LIST then slDupeCheck.Delete(0);
              qSpot.RawText := tmp;
              qSpot.Spot    := TheSpot;
              FSpotQueue.Add(qSpot);
              inc(FSpotCount.pass);
            end
            else inc(FSpotCount.dupe);
          end
          else
          begin
            qSpot.RawText := tmp;
            qSpot.Spot    := TheSpot;
            FSpotQueue.Add(qSpot);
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
      begin
        s := LowerCase(tmp);
        if (Pos('login', s) > 0) or (Pos('please enter your call', s) > 0) then
        begin
          UserName := cqrini.ReadString('RBNMonitor', 'UserName', cqrini.ReadString('Station', 'Call', ''));
          if UserName <> '' then lTelnet.SendMessage(UserName + #13 + #10);
        end;
      end;
    end;
    sStart := sStop + 1;
    if (sStart <= Length(localBuf)) and (localBuf[sStart] = LF) then Inc(sStart);
  end;
  ProcessQueue; // キュー処理をトリガー
  lTelnet.CallAction;
end;

procedure TfrmRbnMonitor.ProcessQueue;
var
  i: Integer;
  qSpot: TQueuedSpot;
begin
  // 20260803-nakajimak: キュー内の項目はlReceiveで既にParseSpots/OkSource/
  // FSpotCount.minuteカウント済み。ここでの再パース・再判定は二重処理(バグ+性能劣化)
  // だったため廃止し、そのままSpotChecksAndShowへ渡す。
  // ロックはFQueueBusy専用フラグを使う(WaitMeはSpotChecksAndShow内で独立に
  // True/Falseされるため、共用すると処理途中でロックが解除されてしまうバグがあった)
  if FQueueBusy then Exit;
  FQueueBusy := True;
  try
    // 20260820-nakajimak: バッチ内の全スポットをグリッド更新1回分にまとめる。
    // TCustomGrid.BeginUpdate/EndUpdateは更新カウンタ方式でネスト対応済みなので、
    // SpotChecksAndShow内側のBeginUpdate/EndUpdateはそのままで安全に外側から囲める。
    sgRbn.BeginUpdate;
    try
      for i := 0 to FSpotQueue.Count - 1 do
      begin
        qSpot := FSpotQueue[i];
        SpotChecksAndShow(qSpot.RawText, qSpot.Spot);
      end;
      FSpotQueue.Clear;
    finally
      sgRbn.EndUpdate;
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

  ClearAllCounters;
  slDupeCheck.Clear;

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
  sgRbn.Clear;
  slDupeCheck.Clear;
  
  // 行数を1（タイトル行のみ）に設定し、固定行0にヘッダーを定義
  sgRbn.RowCount := 1;
  sgRbn.Cells[0,0] := 'Source';
  sgRbn.Cells[1,0] := 'Time';   
  sgRbn.Cells[2,0] := 'Freq';
  sgRbn.Cells[3,0] := 'DX';
  sgRbn.Cells[4,0] := 'Mode';
  sgRbn.Cells[5,0] := 'dB';
  sgRbn.Cells[6,0] := 'Qsl';
  sgRbn.Cells[7,0] := 'DXCC';
  
  WaitMe:=false;
  frmRbnMonitor.Caption:= 'RBN Monitor';
  NoScroll:=false;
end;

procedure TfrmRbnMonitor.acDisconnectExecute(Sender: TObject);
begin
  if lTelnet.Connected then
  begin
    lTelnet.Disconnect;
    tmrUnfocus.Enabled:=false;
    tmrSpotRate.Enabled:=false;
    tbtnConnect.Action := acConnect;
    sbRbn.Panels[0].Text := 'Disconnected'
  end;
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
    sgRbn.Font := dlgFont.Font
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
  sgRbn.Row := sgRbn.RowCount;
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
  slDupeCheck.Clear;
  dmUtils.SaveWindowPos(self);
  tmrUnfocus.Enabled:=false;
  FreeAndNil(FSpotRatePopup); // 20260803-nakajimak: ウィンドウを隠す際にポップアップが残らないようにする
end;

procedure TfrmRbnMonitor.FormCreate(Sender: TObject);
begin
  sgRbn.RowCount := 1;
  tmrSpotRate.Enabled := False;

  // 重複調査ロジックを最適化 (二分探索用設定)
  slDupeCheck := TStringList.Create;
  slDupeCheck.Sorted := True;           // ★必須：二分探索を有効化
  slDupeCheck.Duplicates := dupIgnore;  // 重複追加を自動抑制
  slDupeCheck.CaseSensitive := True;    // 必要に応じて調整
  
  SrcCalls    := TStringList.Create;
  
  // 受信キューの初期化（ポーリング撤廃用、パース済みスポットを保持）
  FSpotQueue  := specialize TList<TQueuedSpot>.Create;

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
  FreeAndNil(lTelnet);
  FreeAndNil(SrcCalls);
  FreeAndNil(slDupeCheck);
  FreeAndNil(FSpotQueue); // ★破棄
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

  sgRbn.Cells[0,0] := 'Source';
  sgRbn.Cells[1,0] := 'Time';   // 20260520-Fix: 列1にTimeを定義
  sgRbn.Cells[2,0] := 'Freq';
  sgRbn.Cells[3,0] := 'DX';
  sgRbn.Cells[4,0] := 'Mode';
  sgRbn.Cells[5,0] := 'dB';
  sgRbn.Cells[6,0] := 'Qsl';
  sgRbn.Cells[7,0] := 'DXCC';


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

  sFreq := Trim(sgRbn.Cells[2, sgRbn.Row]); // Freq列 = 2
  if (sgRbn.Row >= sgRbn.FixedRows) and TryStrToFloat(sFreq, i, f) then
  begin
    // ★変化点：StringGridのセルバッファから、ローカルの AnsiString 変数へ明示的に文字をコピー
    sSafeCall := AnsiString(Trim(sgRbn.Cells[3, sgRbn.Row]));  // DXコールサイン列 = 3
    sSafeMode := AnsiString(Trim(sgRbn.Cells[4, sgRbn.Row]));  // Mode列 = 4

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
begin
  {
  if (aRow>0) then
   begin
     if (Arow mod 2 > 0) then
       sgRbn.Canvas.Brush.Color:= clwhite
     else
       sgRbn.Canvas.Brush.Color:= $00E7FFEB;
     sgRbn.Canvas.FillRect(aRect);
     sgRbn.Canvas.TextOut(aRect.Left, aRect.top + 4, sgRbn.Cells[ACol, ARow])
   end }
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
                                          Reconnect;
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
  i, Len, p : Integer;
  wStart, wLen : array[0..10] of Integer;
  tStr : String; 
begin
  // 構造体の初期化
  FillChar(InSpot, SizeOf(InSpot), 0);
  Len := Length(spot);
  if Len < 10 then Exit;

  p := 0;
  i := 1;
  // ポインタによるシングルパススキャン（超高速）
  while (i <= Len) and (p < 10) do
  begin
    while (i <= Len) and (spot[i] <= ' ') do Inc(i);
    if i > Len then Break;
    
    wStart[p] := i;
    while (i <= Len) and (spot[i] > ' ') do Inc(i);
    wLen[p] := i - wStart[p];
    Inc(p);
  end;

  // カラムの抽出
  if p >= 6 then
  begin
    // Spotter (b[2])
    tStr := Copy(spot, wStart[2], wLen[2]);
    i := Pos('-', tStr);
    if i > 0 then InSpot.spotter := Copy(tStr, 1, i - 1)
             else InSpot.spotter := tStr;
    
    // 他のフィールドを ShortString へ転送（代入によりメモリが固定される）
    InSpot.freq  := Copy(spot, wStart[3], wLen[3]);
    InSpot.dxstn := Copy(spot, wStart[4], wLen[4]);
    InSpot.mode  := Copy(spot, wStart[5], wLen[5]);
    InSpot.stren := Copy(spot, wStart[6], wLen[6]);
  end;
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
        dmDXCluster.id_country(spotter,now,pfx,Country,waz,itu,SrcCont);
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
    dmUtils.DateHoursAgo(fil_IgnHourValue,LastDate,LastTime);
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
  if dmData.IsCallInLogR(dxstn,Band,mode,LastDate,LastTime) then
  begin
    if DebugThis then Writeln('RBNMonitor: ','Station already exist in the log - ',dxstn);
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
  adif := dmDXCluster.id_country(dxstn,now,Pfx,Country,waz,itu,DestCont);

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

procedure TfrmRbnMonitor.SpotChecksAndShow(const tmp:String; CSpot:TRBNSpot);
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

    if AllowedSpot(CSpot) then
    begin
      sgRbn.BeginUpdate;
      try
        // 20260803-nakajimak: 「Newのみ表示」フィルタ(fil_NewDXCOnly)は従来通りRBNモニターの
        // グリッド表示にのみ適用する。fil_AllToBandMapによってAllowedSpotがNew以外も通すように
        // なっても、グリッド自体への表示は本来のNewフィルタ条件のままとする。
        ShowInRbnGrid := (not fil_NewDXCOnly) or (dxinfo <> '');

        if ShowInRbnGrid then
        begin
          if (sgRbn.RowCount>=C_MAX_ROWS) and NoScroll then
            sgRbn.DeleteRow(1);

          i := sgRbn.RowCount;
          sgRbn.RowCount := i+1;

          sgRbn.Cells[0,i] := spotter;
          sgRbn.Cells[1,i] := rbnTime;
          sgRbn.Cells[2,i] := freq;
          sgRbn.Cells[3,i] := dxstn;
          sgRbn.Cells[4,i] := mode;
          sgRbn.Cells[5,i] := stren;
          sgRbn.Cells[6,i] := LoTW+eQSL;
          sgRbn.Cells[7,i] := dxinfo;
          inc(FSpotCount.spot);

          // 20260820-nakajimak: バッチトリム化。閾値到達の都度1行だけ削除するのではなく、
          // 一度に(C_TRIM_BATCH分の余白を残して)まとめて削除し、以後は再び閾値へ
          // 到達するまで(≒C_TRIM_BATCH件のスポットぶん)トリムを行わない。
          // 表示順(古い行が先頭から消える)はDeleteRow(1)の繰り返しのままなので維持される。
          if (i>=C_MAX_ROWS-200) and (not NoScroll) then
            repeat
              sgRbn.DeleteRow(1);
            until (sgRbn.RowCount< C_MAX_ROWS-200-C_TRIM_BATCH);

          if frmGrayline.acLinkToRbnMonitor.Checked and frmGrayline.Showing then
            Begin
              frmGrayline.AddSpotToList(tmp);
              inc(FSpotCount.xplanet);
            end;

          if not NoScroll then
          begin
            sgRbn.Row := sgRbn.RowCount;
          end;
        end;

        // 20260803-nakajimak: BandMapへの転送はfil_NewDXCOnlyの影響を受けない。
        // (fil_NewDXCOnly=True かつ fil_AllToBandMap=False の場合は、そもそも
        //  AllowedSpotの時点でexitしておりこのブロックには到達しない=従来通りの挙動)
        if fil_ToBandMap and frmBandMap.Showing then
        begin
          dFreq := 0.0; 
          MFreq := '0.0';
          if TryStrToFloat(freq, dFreq, g_RbnFmt) then
            Mfreq := FloatToStr(dFreq / 1000, g_RbnFmt);
          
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
          dmUtils.GetCoordinate(dmUtils.GetPfx(dxstn), cLat, cLon);
          
          frmBandMap.AddToBandMap(dFreq, dxstn, mode, dmUtils.GetBandFromFreq(Mfreq), '', cLat, cLon,
                                 sColor, bkColor, False, (LoTW = 'L'), (eQSL = 'E') , 'RBN') ;
          
          inc(FSpotCount.BandMap);
        end;
      finally
        sgRbn.EndUpdate;
      end;
    end;
    WaitMe:=False;

    if NoScroll then exit;
  end;
end;

initialization
  g_DBCache := TDBCache.Create;
finalization
  g_DBCache.Free;
  g_DBCache := nil;
  
end.

