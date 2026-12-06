unit fBandMap;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, FileUtil, Forms, Controls, Graphics, Dialogs, ExtCtrls,
  uColorMemo,lclproc, Math, lcltype, ComCtrls, ActnList, StdCtrls, Generics.Collections;

type
  TBandMapClick = procedure(Sender:TObject;Call: AnsiString; Mode : AnsiString; Freq : System.Currency) of object;

type
  TDateFilterType = (dftShowAll, dftShowLastHours, dftShowLastDateTime);

const
  MAX_ITEMS = 200;
  // DELTA_FREQ = 0.3; //freq (kHz) tolerance between radio freq and freq in bandmap
  DELTA_FREQ = 0.5; //freq (kHz) tolerance between radio freq and freq in bandmap
  CURRENT_STATION_CHAR = '|'; //this character will be placed before the bandmap item when the radio freq is close enough
  ITEM_SEP = '|'; //separator used with bandmap items stored in a file
  // 20260820-nakajimak: AddToBandMapArr/DeleteFromBandMapArrの容量成長単位。
  // 1件ごとのSetLength(Arr,Length(Arr)+1)によるバースト着信時のO(n^2)的な再アロケーションを避けるため、
  // このチャンク単位で先読み確保する(実件数は別途 *ArrCount で管理)。
  ARR_GROW_CHUNK = 32;

type
  TBandMapItem =  record
    Freq      : Double;
    Call      : String[30];
    Mode      : String[10];
    Band      : String[10];
    SplitInfo : String[20];
    Lat       : Double;
    Long      : Double;
    Color     : LongInt;
    BgColor   : LongInt;
    TimeStamp : TDateTime;
    Flag      : String[1];
    TextValue : String[80];
    FrmNewQSO : Boolean;
    Position  : Word;
    isLoTW    : Boolean;
    isEQSL    : Boolean;
    Source	  : String[3];
    ContestWorked : Boolean; // true = already worked on this band/mode in the currently running contest
  end;

type
  // 20260803-nakajimak: Call+Band+Modeをキーとした索引。ItemExistsのO(MAX_ITEMS)線形探索を
  // 平均O(1)に高速化するためのハッシュキャッシュ(値は BandMapItems の配列スロット番号)
  TBandMapIndexDict = specialize TDictionary<String, Integer>;

  TBandMapThread = class(TThread)
  private
    DelArray : Array of TBandMapItem;
    AddArray : Array of TBandMapItem;
    NewAdded : Boolean;

    FIndex        : TBandMapIndexDict; // Call+Band+Mode → 配列スロット の高速索引

    procedure DeleteFromArray(index : Integer);

    function ItemExists(const call, band, mode: String; const freq: Double) : Integer;
    function FindFirstEmptyPos : Word;
    function FindOldestPos : Word;      // slot with the oldest TimeStamp (0 = map empty)
    procedure RebuildIndex;             // FIndex + Position from the slots as they are now (after a sort)
    function MakeIndexKey(const ACall, ABand, AMode: String) : String; inline;
  protected
    function  IncColor(AColor: TColor; AQuantity: Byte) : TColor;
    procedure Execute; override;
  public
    constructor Create(CreateSuspended: Boolean);
    destructor Destroy; override;
    procedure ClearIndex; // acClearExecute等、外部から全消去された際に索引も同期して空にする
end;

type

  { TfrmBandMap }

  TfrmBandMap = class(TForm)
    acBandMap: TActionList;
    acFilter: TAction;
    acFilterSettings: TAction;
    acClear: TAction;
    acFont: TAction;
    acHelp: TAction;
    acBand: TAction;
    acMode: TAction;
    btnEatFocus: TButton;
    dlgFont: TFontDialog;
    imglBandMap: TImageList;
    Panel1: TPanel;
    pnlBandMap: TPanel;
    toolBandMap: TToolBar;
    tbtnFilter: TToolButton;
    tbtnTools: TToolButton;
    tbBand: TToolButton;
    ToolButton2: TToolButton;
    tbtnFont: TToolButton;
    ToolButton4: TToolButton;
    tbtnClear: TToolButton;
    tbMode: TToolButton;
    ToolButton6: TToolButton;
    tbtnHelp: TToolButton;
    procedure acClearExecute(Sender: TObject);
    procedure acFilterExecute(Sender: TObject);
    procedure acFontExecute(Sender: TObject);
    procedure acHelpExecute(Sender: TObject);
    procedure acBandExecute(Sender: TObject);
    procedure acModeExecute(Sender: TObject);
    procedure FormActivate(Sender: TObject);
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure FormCreate(Sender: TObject);
    procedure FormDeactivate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyUp(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormShow(Sender: TObject);
  private
    BandMap  : TColorMemo;
    BandMapItemsCount : Word;
    BandMapCrit : TRTLCriticalSection;
    RunXplanetExport : Integer;
    BmPause          :Boolean;

    FFirstInterval  : Word;
    FSecondInterval : Word;
    FDeleteAfter    : Word;
    FBandFilter     : String;
    FModeFilter     : String;
    FCurrentFreq    : Currency;
    FCurrentMode    : String;
    FCurrentBand    : String;
    FBandMapClick   : TBandMapClick;
    FOnlyCurrMode   : Boolean;
    FOnlyCurrBand   : Boolean;
    FxplanetFile    : String;
    FxplanetExport  : Boolean;
    FDateFilterType : TDateFilterType;
    FLastHours      : Word;
    FSinceDate      : String;
    FSinceTime      : String;
    FOnlyLoTW       : Boolean;
    FOnlyEQSL       : Boolean;

    // 20260820-nakajimak: SyncBandMapColors(色/エージングのみの部分更新)を安全に使うための、
    // 直近のフル同期(SyncBandMap)時点でのフィルタ条件のスナップショット。
    // 現在のフィルタ条件と一致しない場合は表示行との対応が保証できないため、フル再構築にフォールバックする。
    FLastDrawnFreq         : Currency; // FCurrentFreq of the last list that was really drawn (not skipped by the pause); -1 = draw again
    FLastSyncBandFilterOn  : Boolean;
    FLastSyncBandFilterVal : String;
    FLastSyncModeFilterOn  : Boolean;
    FLastSyncModeFilterVal : String;

    procedure SortBandMapArray(l,r : Integer; Rev:boolean);
    procedure BandMapDbClick(where:longint;mb:TmouseButton;ms:TShiftState);
    procedure EmitBandMapClick(Sender:TObject; Call: AnsiString; Mode: AnsiString; Freq: System.Currency);
    procedure ClearAll;
    procedure xplanetExport;
    procedure ReleasePaused;

    function FormatItem(freq : Double; Call, SplitInfo : String; fromNewQSO : Boolean) : String;
    function SetSizeLeft(const Value : String; Len : Integer) : String;
    function GetIndexFromPosition(ItemPos : Word) : Integer;
  public
    BandMapItems  : Array [1..MAX_ITEMS] of TBandMapItem;
    BandMapThread : TBandMapThread;

    AddToBandMapArr      : Array of TBandMapItem;
    AddToBandMapArrCount : Integer; // 20260820-nakajimak: AddToBandMapArrの実件数。配列長(Length)は容量として別管理し、1件ずつのSetLengthを避ける
    DeleteFromBandMapArr : Array of TBandMapItem;
    DeleteFromBandMapArrCount : Integer; // 同上。DeleteFromBandMapArr版

    //after XX seconds items get older
    //property FirstInterval  : Word write FFirstInterval;
    //property SecondInterval : Word Write FSecondInterval;
    //property DeleteAfter    : Word write FDeleteAfter;
    property FirstInterval  : Word read FFirstInterval write FFirstInterval;
    property SecondInterval : Word read FSecondInterval write FSecondInterval;
    property DeleteAfter    : Word read FDeleteAfter write FDeleteAfter;
    property BandFilter     : String write FBandFilter;
    property ModeFilter     : String write FModeFilter;
    property CurrentFreq    : Currency write FCurrentFreq;
    property CurrentBand    : String write FCurrentBand;
    property CurrentMode    : String write FCurrentMode;
    property OnlyCurrMode   : Boolean write FOnlyCurrMode;
    property OnlyCurrBand   : Boolean write FOnlyCurrBand;
    property xplanetFile    : String write FxplanetFile;
    property DoXplanetExport: Boolean write FxplanetExport;
    property DateFilterType : TDateFilterType write FDateFilterType;
    property LastHours      : Word write FLastHours;
    property SinceDate      : String write FSinceDate;
    property SinceTime      : String write FSinceTime;
    property OnlyLoTW       : Boolean write FOnlyLoTW;
    property OnlyEQSL       : Boolean write FOnlyEQSL;
    property OnBandMapClick : TBandMapClick read FBandMapClick write FBandMapClick;
                            //Freq in kHz
    procedure AddToBandMap(Freq : Double; Call, Mode, Band, SplitInfo : String; Lat,Long : Double; ItemColor, BgColor : LongInt;
                           fromNewQSO : Boolean=False;isLoTW : Boolean=False;isEQSL : Boolean = False; Source : String = 'DXC');
    procedure DeleteFromBandMap(const call, mode, band : String);
    procedure MarkCallWorkedInContest(const ACall, ABand, AMode : String; UseBand, UseMode : Boolean);
    procedure RefreshContestWorked;   //recompute the contest-worked "*" of the slots on the map (Contest window rule/name changed)
    procedure SyncBandMap;
    procedure SyncBandMapColors;
    procedure SyncIfChanged;   // full redraw when the rig's frequency / band / mode or the filters differ from what is drawn
    procedure LoadFonts;
    procedure LoadSettings;
    procedure SaveBandMapItemsToFile(FileName : String);
    procedure LoadBandMapItemsFromFile(FileName : String);
  end; 

var
  frmBandMap: TfrmBandMap;

function IsModeMatch(const ItemMode, CurrentMode: String): Boolean; inline;

implementation
{$R *.lfm}

uses dUtils, uMyIni, dData, fNewQSO, fBandMapFilter, fContest;

{ TfrmBandMap }

function IsModeMatch(const ItemMode, CurrentMode: String): Boolean; inline;
begin
  case CurrentMode of
    'LSB', 'USB': Result := (ItemMode = 'SSB');
    'CW', 'CWR' : Result := (ItemMode = 'CW') or (ItemMode = 'CWR');
    else          Result := (ItemMode = CurrentMode);
  end;
end;

procedure TfrmBandMap.AddToBandMap(Freq : Double; Call, Mode, Band, SplitInfo : String; Lat,Long : Double; ItemColor, BgColor : LongInt;
                                   fromNewQSO : Boolean=False;isLoTW : Boolean=False;isEQSL : Boolean = False; Source : String = 'DXC');
var
  i : Integer;
  ContestWorked : Boolean;
begin
  // an empty call would be shown as a bare "*" (New QSO entries get a "*" prefix)
  if (Trim(Call) = '') or (Trim(Call) = '*') then
    exit;
  // frequency 0 marks an empty slot (and would be shown as "0.00 CALL")
  if Freq <= 0 then
    exit;
  // Contest window's own dupe-rule (check boxes Band / Mode, mode = CW/PHONE/DIGI
  // category) decides what counts as "already worked" here too, so the Band
  // Map marking always agrees with what the operator configured for this
  // contest. Done before taking BandMapCrit so a DB round-trip never holds
  // up the BandMap worker thread.
  ContestWorked := False;
  // "Ignore dupes" only switches the red Call field off; the "*" still follows the Band / Mode check boxes
  if (frmContest <> nil) and frmContest.Showing and (frmContest.cmbContestName.Text <> '') then
    ContestWorked := dmData.IsCallWorkedInContest(Call, Band, Mode, frmContest.chkDupeBand.Checked, frmContest.chkDupeMode.Checked);

  EnterCriticalSection(BandMapCrit);
  try
    i := AddToBandMapArrCount;
    // 20260820-nakajimak: 容量が足りない時だけチャンク単位で拡張する成長戦略に変更(旧: 1件ごとにSetLength)
    if i >= Length(AddToBandMapArr) then
      SetLength(AddToBandMapArr, Length(AddToBandMapArr) + ARR_GROW_CHUNK);
    AddToBandMapArr[i].frmNewQSO := fromNewQSO;
    AddToBandMapArr[i].Freq      := Freq+Random(100)*0.000000001;
    AddToBandMapArr[i].Call      := Call;
    AddToBandMapArr[i].Mode      := Mode;
    AddToBandMapArr[i].Band      := Band;
    AddToBandMapArr[i].SplitInfo := SplitInfo;
    AddToBandMapArr[i].Lat       := Lat;
    AddToBandMapArr[i].Long      := Long;
    AddToBandMapArr[i].Color     := ItemColor;
    AddToBandMapArr[i].BgColor   := BgColor;
    AddToBandMapArr[i].TimeStamp := now;
    AddToBandMapArr[i].TextValue := FormatItem(Freq, Call, SplitInfo,fromNewQSO);
    AddToBandMapArr[i].isLoTW    := isLoTW;
    AddToBandMapArr[i].isEQSL    := isEQSL;
    AddToBandMapArr[i].Source := Source; // ★代入を追加
    AddToBandMapArr[i].ContestWorked := ContestWorked;
    Inc(AddToBandMapArrCount);

    if dmData.DebugLevel>=1 then
      Writeln(DateTimeToStr(now), ' add to bandmap ', AddToBandMapArr[i].Call)
  finally
    LeaveCriticalSection(BandMapCrit)
  end
end;

procedure TfrmBandMap.DeleteFromBandMap(const call, mode, band : String);
var
  i : integer;
begin
  EnterCriticalSection(BandMapCrit);
  try
    i := DeleteFromBandMapArrCount;
    // 20260820-nakajimak: 容量が足りない時だけチャンク単位で拡張する成長戦略に変更(旧: 1件ごとにSetLength)
    if i >= Length(DeleteFromBandMapArr) then
      SetLength(DeleteFromBandMapArr, Length(DeleteFromBandMapArr) + ARR_GROW_CHUNK);
    DeleteFromBandMapArr[i].Call := call;
    DeleteFromBandMapArr[i].Band := band;
    DeleteFromBandMapArr[i].Mode := mode;
    // time of the request: the worker keeps a New QSO ("*CALL") entry that was queued just before it
    DeleteFromBandMapArr[i].TimeStamp := now;
    Inc(DeleteFromBandMapArrCount);
  finally
    LeaveCriticalSection(BandMapCrit)
  end
end;

// Called right after a QSO is saved/edited (dData.pas InsertQSO/EditQSO) so a
// station already sitting in the Band Map gets its "*" as soon as it's
// logged, instead of waiting for another spot to arrive for it. Unlike
// AddToBandMap/ItemExists' hash index (one slot per Call+Band+Mode, keyed by
// the spot's own frequency), a logged QSO has no spot frequency to match
// against and there can be more than one live slot for the same call/band/
// mode at different frequencies, so this scans BandMapItems directly -- fine
// since it only runs once per logged QSO, not per spot.
//
// Also patches any same call/band/mode entries still sitting in the
// AddToBandMapArr queue (not yet promoted into BandMapItems by
// TBandMapThread). This matters when "Add station to bandmap after saving
// QSO" is on: that queues the just-worked station's own-tx entry with
// ContestWorked computed BEFORE this save (still False) right before
// SaveQSO runs; if left alone, the background thread would later promote
// that stale queued entry over the slot we just marked here, silently
// reverting the "*" a few hundred ms after it appeared.
procedure TfrmBandMap.MarkCallWorkedInContest(const ACall, ABand, AMode : String; UseBand, UseMode : Boolean);
var
  i : Integer;
  AnyMarked : Boolean;
  AModeCat  : String;
begin
  AnyMarked := False;
  AModeCat := dmUtils.ModeCategory(AMode);
  EnterCriticalSection(BandMapCrit);
  try
    for i := 1 to MAX_ITEMS do
    begin
      if BandMapItems[i].Freq = 0 then Continue;
      if BandMapItems[i].Call <> ACall then Continue;
      if UseBand and (BandMapItems[i].Band <> ABand) then Continue;
      if UseMode and (dmUtils.ModeCategory(BandMapItems[i].Mode) <> AModeCat) then Continue;
      if BandMapItems[i].ContestWorked then Continue;
      BandMapItems[i].ContestWorked := True;
      AnyMarked := True;
    end;
    for i := 0 to AddToBandMapArrCount - 1 do
    begin
      if AddToBandMapArr[i].Call <> ACall then Continue;
      if UseBand and (AddToBandMapArr[i].Band <> ABand) then Continue;
      if UseMode and (dmUtils.ModeCategory(AddToBandMapArr[i].Mode) <> AModeCat) then Continue;
      AddToBandMapArr[i].ContestWorked := True;
    end;
  finally
    LeaveCriticalSection(BandMapCrit)
  end;
  if AnyMarked then
    SyncBandMapColors;
end;

// Recompute the "*" of every slot already on the map. Needed when something the rule depends on changes while spots are
// on the map (dupe radio buttons, "Name" check box, contest name, "Dupe check from"). The DB answers are fetched
// OUTSIDE BandMapCrit (one cached query per call/band/mode) and applied afterwards to slots that are still the same.
procedure TfrmBandMap.RefreshContestWorked;
type
  TSnap = record
    Idx  : Integer;
    Freq : Double;
    Call, Band, Mode : String;
    Worked : Boolean;
  end;
var
  Snap    : array of TSnap;
  PfCalls, PfBands, PfModes : array of String;
  i, n, k : Integer;
  UseB, UseM : Boolean;
  AnyChange : Boolean;
begin
  if (frmContest = nil) or (not frmContest.Showing) or (frmContest.cmbContestName.Text = '') then exit;
  UseB := frmContest.chkDupeBand.Checked;
  UseM := frmContest.chkDupeMode.Checked;
  SetLength(Snap, 0);
  n := 0;
  EnterCriticalSection(BandMapCrit);
  try
    for i := 1 to MAX_ITEMS do
    begin
      if BandMapItems[i].Freq = 0 then Continue;
      SetLength(Snap, n + 1);
      Snap[n].Idx  := i;
      Snap[n].Freq := BandMapItems[i].Freq;
      Snap[n].Call := BandMapItems[i].Call;
      Snap[n].Band := BandMapItems[i].Band;
      Snap[n].Mode := BandMapItems[i].Mode;
      inc(n);
    end;
  finally
    LeaveCriticalSection(BandMapCrit)
  end;
  // one select for all slots fills the cache; the per-slot calls below then only read it
  if n > 1 then
  begin
    SetLength(PfCalls, n); SetLength(PfBands, n); SetLength(PfModes, n);
    for i := 0 to n - 1 do
    begin
      PfCalls[i] := Snap[i].Call; PfBands[i] := Snap[i].Band; PfModes[i] := Snap[i].Mode;
    end;
    dmData.PrefetchContestWorked(PfCalls, PfBands, PfModes, UseB, UseM);
  end;
  for i := 0 to n - 1 do
    Snap[i].Worked := dmData.IsCallWorkedInContest(Snap[i].Call, Snap[i].Band, Snap[i].Mode, UseB, UseM);
  AnyChange := False;
  EnterCriticalSection(BandMapCrit);
  try
    // applied by content, not by slot number: a sort between the two phases moves the records
    for i := 0 to n - 1 do
      for k := 1 to MAX_ITEMS do
      begin
        if BandMapItems[k].Freq <> Snap[i].Freq then Continue;
        if (BandMapItems[k].Call <> Snap[i].Call) or (BandMapItems[k].Band <> Snap[i].Band) or
           (BandMapItems[k].Mode <> Snap[i].Mode) then Continue;
        if BandMapItems[k].ContestWorked <> Snap[i].Worked then
        begin
          BandMapItems[k].ContestWorked := Snap[i].Worked;
          AnyChange := True;
        end;
        Break;
      end;
  finally
    LeaveCriticalSection(BandMapCrit)
  end;
  if AnyChange then
    SyncBandMapColors;
end;

procedure TfrmBandMap.ClearAll;
begin
  BandMap.RemoveAllLines;
end;

function TfrmBandMap.FormatItem(freq : Double; Call, SplitInfo : String; fromNewQSO : Boolean) : String;
begin
  if fromNewQSO then call := '*'+call;
  Result := SetSizeLeft(FloatToStrF(freq,ffFixed,8,2),cqrini.ReadInteger('BandMapFilter','FreqWidth',12))+
            SetSizeLeft(call,cqrini.ReadInteger('BandMapFilter','CallWidth',12))+' '+
            SplitInfo
end;

procedure TfrmBandMap.SyncBandMap;
var
  i: Integer;
  s: String;
  TimeStr: String;
begin
  if BmPause then exit; // Pause中は描画をスキップ

  EnterCriticalSection(BandMapCrit);
  try
    BandMap.DisableAutoRepaint(True);
    try
      BandMap.RemoveAllLines;

      // 20260820-nakajimak: SyncBandMapColors(部分更新)がこの表示内容と対応関係を検証できるように、
      // このフル再構築時点のフィルタ条件をスナップショットしておく
      FLastDrawnFreq         := FCurrentFreq;
      FLastSyncBandFilterOn  := FOnlyCurrBand;
      FLastSyncBandFilterVal := FCurrentBand;
      FLastSyncModeFilterOn  := FOnlyCurrMode;
      FLastSyncModeFilterVal := FCurrentMode;

      for i := 1 to MAX_ITEMS do
      begin
        if (BandMapItems[i].Freq = 0) then Continue;

        // フィルタリング
        if FOnlyCurrBand and (FCurrentBand <> '') and (BandMapItems[i].Band <> FCurrentBand) then Continue;
        if FOnlyCurrMode and (FCurrentMode <> '') and (not IsModeMatch(BandMapItems[i].Mode, FCurrentMode)) then Continue;

        // 表示文字列生成
        if abs(FCurrentFreq - BandMapItems[i].Freq) <= DELTA_FREQ then
          s := CURRENT_STATION_CHAR + BandMapItems[i].TextValue
        else
          s := ' ' + BandMapItems[i].TextValue;

        TimeStr := FormatDateTime('HH:NN', BandMapItems[i].TimeStamp);
        s := s + '  [ ' + TimeStr + ' ' + BandMapItems[i].Source + ' ]';
        if BandMapItems[i].ContestWorked then
          s := s + ' *';

        BandMap.AddLine(s, BandMapItems[i].Color, BandMapItems[i].BgColor, BandMapItems[i].Position);
      end;

      // 定期エクスポート
      if RunXplanetExport > 10 then
      begin
        if FxplanetExport then xplanetExport;
        RunXplanetExport := 0;
      end;
      inc(RunXplanetExport);

    finally
      BandMap.DisableAutoRepaint(False);
    end;
  finally
    LeaveCriticalSection(BandMapCrit);
  end;
end;

// 20260820-nakajimak: 追加/削除/並び替えを伴わない「色・エージングのみの変化」用の軽量同期経路。
// SyncBandMapのRemoveAllLines(全破棄)+AddLine(全再生成、1件ごとにdispose/new+aktualizujpoziciが走る)の
// 代わりに、既存のBandMap行をReplaceLine(dispose/new・再配置計算なし)でテキスト/文字色だけその場更新する。
// 直近のフル同期(SyncBandMap)からフィルタ条件が変わっていない場合に限り安全に使えるため、
// 一致しない場合や表示行数が想定と食い違う場合はSyncBandMap(フル再構築)にフォールバックする。
procedure TfrmBandMap.SyncBandMapColors;
var
  i, pos: Integer;
  s, TimeStr: String;
  NeedFullSync: Boolean;
begin
  if BmPause then exit; // Pause中は描画をスキップ

  NeedFullSync := False;

  EnterCriticalSection(BandMapCrit);
  try
    if (FOnlyCurrBand <> FLastSyncBandFilterOn) or (FCurrentBand <> FLastSyncBandFilterVal) or
       (FOnlyCurrMode <> FLastSyncModeFilterOn) or (FCurrentMode <> FLastSyncModeFilterVal) then
    begin
      // フィルタ条件が直近のフル同期時と異なる場合、表示行との対応が保証できないためフル再構築へ
      NeedFullSync := True;
    end
    else
    begin
      BandMap.DisableAutoRepaint(True);
      try
        pos := 0;
        for i := 1 to MAX_ITEMS do
        begin
          if (BandMapItems[i].Freq = 0) then Continue;

          if FOnlyCurrBand and (FCurrentBand <> '') and (BandMapItems[i].Band <> FCurrentBand) then Continue;
          if FOnlyCurrMode and (FCurrentMode <> '') and (not IsModeMatch(BandMapItems[i].Mode, FCurrentMode)) then Continue;

          if pos > BandMap.LastLineNumber then
          begin
            // 想定より表示対象件数が多い(何らかの理由で行数不一致) => 安全のためフル再構築へ
            NeedFullSync := True;
            Break;
          end;

          if abs(FCurrentFreq - BandMapItems[i].Freq) <= DELTA_FREQ then
            s := CURRENT_STATION_CHAR + BandMapItems[i].TextValue
          else
            s := ' ' + BandMapItems[i].TextValue;

          TimeStr := FormatDateTime('HH:NN', BandMapItems[i].TimeStamp);
          s := s + '  [ ' + TimeStr + ' ' + BandMapItems[i].Source + ' ]';
          if BandMapItems[i].ContestWorked then
            s := s + ' *';

          // BgColorは追加/読込時以降に変化しないため、テキスト(msk=0)と文字色(msk=1)だけ更新すれば十分
          BandMap.ReplaceLine(s, BandMapItems[i].Color, 0, BandMapItems[i].Position, pos, 0);
          BandMap.ReplaceLine('', BandMapItems[i].Color, 0, 0, pos, 1);
          Inc(pos);
        end;

        if (not NeedFullSync) and (pos <> (BandMap.LastLineNumber + 1)) then
          NeedFullSync := True // 表示行数が想定と食い違う => 安全のためフル再構築へ
        else
          FLastDrawnFreq := FCurrentFreq;   // the "|" marker of this list follows the current frequency
      finally
        BandMap.DisableAutoRepaint(False);
      end;
    end;
  finally
    LeaveCriticalSection(BandMapCrit);
  end;

  if NeedFullSync then
    SyncBandMap;
end;

procedure TfrmBandMap.SyncIfChanged;
var
  Differs : Boolean;
begin
  if BmPause then exit;   // nothing is drawn while paused: ReleasePaused asks for a redraw
  EnterCriticalSection(BandMapCrit);
  try
    Differs := (FCurrentFreq <> FLastDrawnFreq) or
               (FCurrentBand <> FLastSyncBandFilterVal) or (FCurrentMode <> FLastSyncModeFilterVal) or
               (FOnlyCurrBand <> FLastSyncBandFilterOn) or (FOnlyCurrMode <> FLastSyncModeFilterOn);
  finally
    LeaveCriticalSection(BandMapCrit)
  end;
  if Differs then
    SyncBandMap
end;

procedure TfrmBandMap.EmitBandMapClick(Sender:TObject; Call: AnsiString; Mode: AnsiString; Freq: System.Currency);
begin
  if Assigned(FBandMapClick) then
    FBandMapClick(Self, Call, Mode, Freq);
end;

procedure TfrmBandMap.BandMapDbClick(where:longint;mb:TmouseButton;ms:TShiftState);
var
  i : Integer=0;
  SavedMethod : TMethod; // メソッドポインタ安全退避用の構造体を追加
  // copies of the clicked item, taken under BandMapCrit (the worker thread sorts / replaces the slots)
  cCall, cMode : String;
  cFreq : Double;
begin
  if (where>=0) and (where <= MAX_ITEMS-1) then
  begin
    if dmData.DebugLevel>=1 then Writeln('Clicked to:',where);
    cCall := '';
    cMode := '';
    cFreq := 0;
    EnterCriticalSection(BandMapCrit);
    try
      i := GetIndexFromPosition(where);
      if i > 0 then
      begin
        cCall := BandMapItems[i].Call;
        cMode := BandMapItems[i].Mode;
        cFreq := BandMapItems[i].Freq;
      end;
    finally
      LeaveCriticalSection(BandMapCrit)
    end;
    if dmData.DebugLevel>=1 then Writeln('Array pos: ',i);
    if i=0 then exit;
    
    // 【実行時エラー（ポインタ破損）の根本解決】
    // 既に FormCreate 等で正常にアタッチされている正しいメソッドポインタ（Code, Dataのペア）をそのまま退避
    SavedMethod := TMethod(BandMap.oncDblClick);
    
    // イベントを一時的にデタッチして多重イベントを遮断
    BandMap.oncDblClick := nil;
    // 描画のチャタリングを抑制
    BandMap.DisableAutoRepaint(True);
    try
      // the lock is not held here: the click handler calls into other forms
      EmitBandMapClick(Self,cCall,cMode,cFreq);
    finally
      // 描画抑制を解除
      BandMap.DisableAutoRepaint(False);
      // 退避しておいた正常なメソッドポインタをそのままビットコピーで完全復元
      TMethod(BandMap.oncDblClick) := SavedMethod;
    end;
  end;

  if dmData.DebugLevel>=1 then
  begin
    EnterCriticalSection(BandMapCrit);   // debug dump: read the slots under the lock too
    try
      for i:=1 to MAX_ITEMS do
      begin
        if BandMapItems[i].Freq<>0 then
        begin
          Writeln('BandMapItems[',i,'].Freq:',BandMapItems[i].Freq);
          Writeln('BandMapItems[',i,'].Call:',BandMapItems[i].Call);
          Writeln('BandMapItems[',i,'].Position:',BandMapItems[i].Position)
        end
      end
    finally
      LeaveCriticalSection(BandMapCrit)
    end
  end;

  // NewQSOのリストのタイトル行に不正な文字列が交じる現象を回避するためのリフレッシュ処理
  if Assigned(frmNewQSO) and frmNewQSO.dbgrdQSOBefore.Visible then begin
    frmNewQSO.acShowRecentQSOsExecute(nil); // 一旦リフレッシュ（非表示化）
    frmNewQSO.acShowRecentQSOsExecute(nil); // 正規55カラムのみで安全に再描画
  end;

  ReleasePaused;
end;

procedure TfrmBandMap.SortBandMapArray(l,r : integer; Rev:boolean);
var
  i,j,h : Integer;
  w     : TbandMapItem;
  x     : Double;

procedure SwapItems;
  begin
    BandMapItems[j] := BandMapItems[j-h];
    j := j - h;
  end;

begin
  h := l;
  repeat
   h := 3*h + 1
  until h > r;
  repeat
   h := h div 3;
   for i := h + 1 to r do
      begin
       x := BandMapItems[i].Freq;
       w := BandMapItems[i];
       j := i;
       if not Rev then
          while (j > h) AND (BandMapItems[j-h].Freq > x) do SwapItems
        else
          while (j > h) AND (BandMapItems[j-h].Freq < x) do SwapItems;
       BandMapItems[j] := w;
      end
  until h = 1;
end;

// The caller must hold BandMapCrit: the returned slot number is only valid while the worker cannot sort.
function TfrmBandMap.GetIndexFromPosition(ItemPos : Word) : Integer;
var
  i : Integer;
  k : Integer; // ループ用に安全な別変数を確保
  s : String;
  c : TColor;
begin
  Result := 0;
  // ReadLineを実行。第4引数の i にはアイテムの位置情報等が返る（既存仕様を維持）
  if BandMap.ReadLine(s, c, c, i, ItemPos) then
  begin
    s := copy(s, 2, Length(s) - 1);
    if dmData.DebugLevel >= 1 then 
      Writeln('GetIndexFromPosition, looking for:', s);
    
    // MAX_ITEMS（200）から逆順で走査
    for k := MAX_ITEMS downto 1 do
    begin
      // 1. 周波数が有効（空データでない）
      // 2. 画面から取得した文字列 s の先頭に TextValue が位置している（前方一致）
      // 数値比較を先に行うことで、空データ時の Pos 関数の実行をスキップ（高速化）
      if (BandMapItems[k].Freq <> 0) and (Pos(BandMapItems[k].TextValue, s) = 1) then
      begin
        Result := k;
        Break; // 見つかった時点で即座にループを終了（最適化）
      end;
    end;
  end;
end;

function TfrmBandMap.SetSizeLeft(const Value : String; Len : Integer) : String;
var
  L: Integer;
begin
  L := Length(Value);
  if L >= Len then
    Result := Value
  else
    Result := StringOfChar(' ', Len - L) + Value;
end;

procedure TfrmBandMap.FormCreate(Sender: TObject);
var
  i : Integer;
begin
  InitCriticalSection(BandMapCrit);
  FLastDrawnFreq      := -1;
  RunXplanetExport    := 1;
  BandMap             := TColorMemo.Create(pnlBandMap);
  BandMap.parent      := pnlBandMap;
  BandMap.AutoScroll  := True;
  BandMap.Align       := alClient;
  BandMap.oncDblClick := @BandMapDbClick;
  BandMap.CopyInfoOnDblClick := False;   //a Band map line has no spot comment: do not overwrite the clipboard
  BandMap.setLanguage(1);
  for i:=1 to MAX_ITEMS do
      BandMapItems[i].Freq:=0;
  BandMapItemsCount := 0;
  AddToBandMapArrCount := 0;
  DeleteFromBandMapArrCount := 0;
  Randomize;
  ClearAll;
  BandMapThread := TBandMapThread.Create(True);
  // 20260803-nakajimak: FreeOnTerminate=Trueのままだと、FormCloseでWaitForしつつ
  // 安全に解放することができない(自己解放とのレースになる)。スレッドの生成・停止・解放を
  // FormShow/FormCloseで明示的に管理する方式に変更したため、ここでは付けない。
  BandMapThread.Start
end;

procedure TfrmBandMap.FormDeactivate(Sender: TObject);
begin
  ReleasePaused;
end;

procedure TfrmBandMap.FormClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  dmUtils.SaveWindowPos(Self);
  // 20260803-nakajimak: 以前はTerminateを呼ぶだけで停止を待たずにウィンドウが閉じて(隠れて)いた。
  // このフォームはApplication.CreateFormで1度だけ生成されるシングルトンで、閉じても実際には
  // 破棄されず隠れるだけ(Close→既定でcaHide)なので、バックグラウンドスレッドがまだ
  // frmBandMapのフィールド(BandMapItems/BandMapCrit等)を参照している間にフォームが
  // 破棄されるケースは通常ないが、念のためWaitForで完全停止を確認してから解放する。
  // 再度Showされた際はFormShowで新しいスレッドを作り直す。
  // Assigned: OnClose also comes for a form that is already hidden (thread already freed)
  if Assigned(BandMapThread) then
  begin
    BandMapThread.Terminate;
    BandMapThread.WaitFor;
    FreeAndNil(BandMapThread);
  end;
  // saved only after the worker stopped: it must not change BandMapItems while the file is written
  if cqrini.ReadBool('BandMap', 'Save', False) then
     frmBandMap.SaveBandMapItemsToFile(dmData.HomeDir+'bandmap.csv');
end;

procedure TfrmBandMap.acFilterExecute(Sender: TObject);
var
  f : TfrmBandMapFilter;
begin
  f := TfrmBandMapFilter.Create(nil);
  try
    if f.ShowModal = mrOK then
      LoadSettings
  finally
    FreeAndNil(f)
  end ;
  ReleasePaused;
  end;

procedure TfrmBandMap.acHelpExecute(Sender: TObject);
begin
   //point to special html reload file because '#bh19' cannot be passed as OpenInApp link parameter (why?)
   //dmUtils.OpenInApp(dmData.HelpDir+'h21bh19.html') ;

   //Later: Found out that it is xdg-open issue and depends how browser is registred. Some systems work some not.
   //xdg-open may strip hashtag away then we need to use real bowser call, not xdg.open call
   // /usr/bin/opera %s does work, xdg-open %s does not (even calls opera). So we should use preferences/program/browser
   // to init Lazarus help viewer.
   ShowHelp;
   ReleasePaused;
end;

procedure TfrmBandMap.acBandExecute(Sender: TObject);
begin
   cqrini.WriteBool('BandMap', 'OnlyActiveBand', not(cqrini.ReadBool('BandMap', 'OnlyActiveBand', False)));
   LoadSettings;
   ReleasePaused;
end;

procedure TfrmBandMap.acModeExecute(Sender: TObject);
begin
   cqrini.WriteBool('BandMap', 'OnlyActiveMode', not(cqrini.ReadBool('BandMap', 'OnlyActiveMode', False)));
   LoadSettings;
   ReleasePaused;
end;

procedure TfrmBandMap.FormActivate(Sender: TObject);
begin
  BmPause:=true;
  Self.Caption:='BM PAUSED!';
end;

procedure TfrmBandMap.ReleasePaused;
Begin
  BmPause:=false;
  FLastDrawnFreq := -1;   // whatever changed while paused (rig band, new spots, aging) was not drawn: redraw at the next cycle
  Self.Caption:= 'Band map';
  frmNewQso.ReturnToNewQSO;
end;
procedure TfrmBandMap.acClearExecute(Sender: TObject);
var
   i: word;
begin
  ClearAll;
  // one lock for the whole clearing (was one Enter/Leave per item)
  EnterCriticalSection(BandMapCrit);
  try
    for i:=1 to MAX_ITEMS do
    begin
      frmBandMap.BandMapItems[i].Freq := 0;
      frmBandMap.BandMapItems[i].Call := '';
      frmBandMap.BandMapItems[i].Mode := '';
      frmBandMap.BandMapItems[i].Band := '';
      frmBandMap.BandMapItems[i].Flag := ''
    end;
    BandMapItemsCount := 0;
    // spots / delete requests still waiting in the queues belong to the cleared list too
    AddToBandMapArrCount := 0;
    DeleteFromBandMapArrCount := 0;
    // 20260803-nakajimak: BandMapItemsを直接全消去したため、ItemExists用の索引(FIndex)も同期して空にする
    // the thread is nil while the window is closed (FormClose frees it; log switch calls this right after)
    if Assigned(BandMapThread) then
      BandMapThread.ClearIndex;
  finally
    LeaveCriticalSection(BandMapCrit);
  end;
  ReleasePaused;
end;
procedure TfrmBandMap.LoadFonts;
var
  f      : TFont;
begin
  dmUtils.LoadFontSettings(self);
  f := TFont.Create;
  try
    f.Name := cqrini.ReadString('BandMap','BandFont','Monospace');
    f.Size := cqrini.ReadInteger('BandMap','FontSize',8);
    BandMap.SetFont(f)
  finally
    f.Free
  end
end;

procedure TfrmBandMap.acFontExecute(Sender: TObject);
var
  f      : TFont;
begin
  dmUtils.LoadFontSettings(self);
  f := TFont.Create;
    f.Name := cqrini.ReadString('BandMap','BandFont','Monospace');
    f.Size := cqrini.ReadInteger('BandMap','FontSize',8);
  dlgFont.Font :=(f);
  if dlgFont.Execute then
  begin
    cqrini.WriteString('BandMap','BandFont',dlgFont.Font.Name);
    cqrini.WriteInteger('BandMap','FontSize',dlgFont.Font.Size);
    LoadFonts;
  end;
  ReleasePaused;
end;

procedure TfrmBandMap.FormDestroy(Sender: TObject);
begin
  // 20260803-nakajimak: 通常はFormCloseで既に停止・解放済みだが、
  // 正規のClose経路を通らずにアプリが終了した場合の安全網として、
  // 万一スレッドが残っていればここで確実に停止・解放する。
  if Assigned(BandMapThread) then
  begin
    BandMapThread.Terminate;
    BandMapThread.WaitFor;
    FreeAndNil(BandMapThread);
  end;
  DoneCriticalsection(BandMapCrit)
end;

procedure TfrmBandMap.FormKeyUp(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if (key= VK_ESCAPE) then
  begin
    frmNewQSO.ReturnToNewQSO;
    key := 0
  end
end;


procedure TfrmBandMap.FormShow(Sender: TObject);
begin
  dmUtils.LoadWindowPos(Self);
  // 20260803-nakajimak: FormCloseでTerminate+解放したスレッドを、再表示時に作り直す。
  // (このフォームはシングルトンで、閉じても破棄されず隠れるだけのため再作成が必要)
  // a thread that ended by itself (Finished) is replaced too, otherwise the map would stay frozen
  if Assigned(BandMapThread) and BandMapThread.Finished then
  begin
    BandMapThread.WaitFor;
    FreeAndNil(BandMapThread);
  end;
  if not Assigned(BandMapThread) then
  begin
    BandMapThread := TBandMapThread.Create(True);
    BandMapThread.Start;
  end;
  ReleasePaused;
end;

procedure TfrmBandMap.SaveBandMapItemsToFile(FileName : String);
var
  f : TextFile;
  i : Integer;
begin
  AssignFile(f,FileName);
  try
    Rewrite(f);
    for i:=1 to MAX_ITEMS do
      Writeln(f,
        BandMapItems[i].frmNewQSO,ITEM_SEP,
        BandMapItems[i].Freq,ITEM_SEP,
        BandMapItems[i].Call,ITEM_SEP,
        BandMapItems[i].Mode,ITEM_SEP,
        BandMapItems[i].Band,ITEM_SEP,
        BandMapItems[i].SplitInfo,ITEM_SEP,
        BandMapItems[i].Lat,ITEM_SEP,
        BandMapItems[i].Long,ITEM_SEP,
        BandMapItems[i].Color,ITEM_SEP,
        BandMapItems[i].BgColor,ITEM_SEP,
        BandMapItems[i].TimeStamp,ITEM_SEP,
        BandMapItems[i].TextValue,ITEM_SEP,
        BandMapItems[i].Position,ITEM_SEP,
        BandMapItems[i].isLoTW,ITEM_SEP,
        BandMapItems[i].isEQSL,ITEM_SEP
      )
  finally
    CloseFile(f)
  end
end;

procedure TfrmBandMap.LoadBandMapItemsFromFile(FileName : String);
var
  f : TextFile;
  i : Integer=0;
  a : TExplodeArray;
  s : String;
  bNew, bLoTW, bEQSL : Boolean;
  dFreq, dLat, dLong, dTime : Double;
  nColor, nBgColor : LongInt;
begin
  if not FileExists(FileName) then exit;
  BandMap.DisableAutoRepaint(True);
  AssignFile(f,FileName);
  EnterCriticalSection(BandMapCrit);
  try
    ClearAll;
    AddToBandMapArrCount := 0; // 20260820-nakajimak: 容量/実件数を分離した成長戦略に合わせ、追加前に件数をリセット
    Reset(f);
    while not Eof(f) do
    begin
      ReadLn(f,s);
      a := dmUtils.Explode(ITEM_SEP,s);
      if Length(a)<12 then Continue; //probably corrupted line
      if (Trim(a[2]) = '') or (Trim(a[2]) = '*') then Continue; //line without a callsign (saved by an older build)
      if (i>MAX_ITEMS-1) then Continue;
      if i >= Length(AddToBandMapArr) then
        SetLength(AddToBandMapArr, Length(AddToBandMapArr) + ARR_GROW_CHUNK);
      // a line that cannot be converted is skipped (it used to raise and end the whole load)
      if not TryStrToBool(Trim(a[0]), bNew) then Continue;
      if not TryStrToFloat(Trim(a[1]), dFreq) then Continue;
      if dFreq <= 0 then Continue;
      if not TryStrToFloat(Trim(a[6]), dLat) then dLat := 0;
      if not TryStrToFloat(Trim(a[7]), dLong) then dLong := 0;
      if not TryStrToInt(Trim(a[8]), nColor) then Continue;
      if not TryStrToInt(Trim(a[9]), nBgColor) then Continue;
      if not TryStrToFloat(Trim(a[10]), dTime) then Continue;
      // columns (SaveBandMapItemsToFile): ... 11 TextValue, 12 Position, 13 isLoTW, 14 isEQSL (+ an empty one
      // after the trailing separator); the old test "i<14" looked at the record counter and read 12/13
      bLoTW := False;
      bEQSL := False;
      if Length(a) >= 15 then
      begin
        if not TryStrToBool(Trim(a[13]), bLoTW) then bLoTW := False;
        if not TryStrToBool(Trim(a[14]), bEQSL) then bEQSL := False;
      end;
      AddToBandMapArr[i].frmNewQSO := bNew;
      AddToBandMapArr[i].Freq      := dFreq;
      AddToBandMapArr[i].Call      := a[2];
      AddToBandMapArr[i].Mode      := a[3];
      AddToBandMapArr[i].Band      := a[4];
      AddToBandMapArr[i].SplitInfo := a[5];
      AddToBandMapArr[i].Lat       := dLat;
      AddToBandMapArr[i].Long      := dLong;
      AddToBandMapArr[i].Color     := nColor;
      AddToBandMapArr[i].BgColor   := nBgColor;
      AddToBandMapArr[i].TimeStamp := dTime;
      AddToBandMapArr[i].TextValue := a[11];
      AddToBandMapArr[i].Position  := i;
      AddToBandMapArr[i].isLoTW    := bLoTW;
      AddToBandMapArr[i].isEQSL    := bEQSL;
      // not in the file: the queue entry may still hold the values of an earlier spot
      AddToBandMapArr[i].Flag          := '';
      AddToBandMapArr[i].Source        := '';
      AddToBandMapArr[i].ContestWorked := False;
      inc(i)
    end;
    AddToBandMapArrCount := i; // 20260820-nakajimak: 読み込んだ実件数をArrCountに反映(スレッド側はこの件数のみを処理する)
  finally
    CloseFile(f);
    BandMap.DisableAutoRepaint(False);
    LeaveCriticalSection(BandMapCrit)
  end
end;

procedure TfrmBandMap.xplanetExport;
var
  i : Integer;
  l : TStringList;
  xColor : String;
  UseDefaultColor : Boolean;
  DefaultColor    : Integer;
  MaxXplanetSpots : Integer;
begin
  UseDefaultColor := cqrini.ReadBool('xplanet','UseDefColor',True);
  DefaultColor    := cqrini.ReadInteger('xplanet','color',clWhite);
  MaxXplanetSpots := cqrini.ReadInteger('xplanet','LastSpots',20);

  DeleteFile(FxplanetFile);

  l := TStringList.Create;
  dmUtils.XplanetShowOwn(l);

  try
    for i:=1 to MAX_ITEMS do
    begin
      if (BandMapItems[i].Freq = 0) or (MaxXplanetSpots=0) then
                                                               Continue;
      if (FOnlyCurrBand) and (FCurrentBand<>'') then
      begin
        if BandMapItems[i].Band<>FCurrentBand then
                                                  Continue
      end;
      if (FOnlyCurrMode) and (FCurrentMode<>'') then
      begin
         case  FCurrentMode of
           'LSB','USB' :  if BandMapItems[i].Mode<>'SSB' then
                                                             Continue;
           'CW','CWR'  :  if (BandMapItems[i].Mode<>'CW') and (BandMapItems[i].Mode<>'CWR') then
                                                                                                Continue;
         else
             if BandMapItems[i].Mode<>FCurrentMode then
                                                       Continue
         end; // case の end
      end; // 【修正】if文を閉じるための end を追加

      if UseDefaultColor then
        xColor := IntToHex(DefaultColor,8)
      else
        xColor := IntToHex(BandMapItems[i].Color,8);
      xColor := '0x'+Copy(xColor,3,Length(xColor)-2);

      l.Add(CurrToStr(BandMapItems[i].Lat)+' '+CurrToStr(BandMapItems[i].Long)+' "'+BandMapItems[i].Call+
                      '" color='+xColor);
      dec(MaxXplanetSpots)
    end;
    l.SaveToFile(FxplanetFile)
  finally
    FreeAndNil(l)
  end
end;

procedure TfrmBandMap.LoadSettings;
begin
  frmBandMap.FirstInterval   := cqrini.ReadInteger('BandMap', 'FirstAging', 5)*60;
  frmBandMap.SecondInterval  := cqrini.ReadInteger('BandMap', 'SecondAging', 8)*60;
  frmBandMap.DeleteAfter     := cqrini.ReadInteger('BandMap', 'Disep', 12)*60;
  frmBandMap.xplanetFile     := dmData.HomeDir+'xplanet/marker';
  frmBandMap.OnlyCurrBand    := cqrini.ReadBool('BandMap', 'OnlyActiveBand', False);
  frmBandMap.OnlyCurrMode    := cqrini.ReadBool('BandMap', 'OnlyActiveMode', False);
  if  cqrini.ReadBool('BandMap', 'OnlyActiveBand', False) then
        tbBand.ImageIndex:=5
   else
        tbBand.ImageIndex:=6;
  if  cqrini.ReadBool('BandMap', 'OnlyActiveMode', False) then
        tbMode.ImageIndex:=7
   else
       tbMode.ImageIndex:=8;

  frmBandMap.DoXplanetExport := (cqrini.ReadInteger('xplanet','ShowFrom',0) = 1); //dxclust =0, wsjt=2

  if cqrini.ReadBool('BandMapFilter','ShowAll',True) then
    frmBandMap.DateFilterType := dftShowAll;
  if cqrini.ReadBool('BandMapFilter','NoWkdHour',False) then
    frmBandMap.DateFilterType := dftShowLastHours;
  if cqrini.ReadBool('BandMapFilter','NoWkdDate',False) then
    frmBandMap.DateFilterType := dftShowLastDateTime;

  frmBandMap.LastHours := cqrini.ReadInteger('BandMapFilter','LastHours',48);
  frmBandMap.SinceDate := cqrini.ReadString('BandMapFilter','LastDate','');
  frmBandMap.SinceTime := cqrini.ReadString('BandMapFilter','LastTime','');

  frmBandMap.OnlyLoTW := cqrini.ReadBool('BandMapFilter','OnlyLoTW',False);
  frmBandMap.OnlyEQSL := cqrini.ReadBool('BandMapFilter','OnlyeQSL',False)
end;

function TBandMapThread.MakeIndexKey(const ACall, ABand, AMode: String) : String; inline;
begin
  // #1 は Call/Band/Mode に通常含まれない制御文字のため、結合時の曖昧さを避ける区切りに使用
  Result := ACall + #1 + ABand + #1 + AMode;
end;

constructor TBandMapThread.Create(CreateSuspended: Boolean);
begin
  inherited Create(CreateSuspended);
  FIndex := TBandMapIndexDict.Create;
end;

destructor TBandMapThread.Destroy;
begin
  FIndex.Free;
  inherited Destroy;
end;

procedure TBandMapThread.ClearIndex;
begin
  FIndex.Clear;
end;

function TBandMapThread.ItemExists(const call, band, mode: String; const freq: Double): Integer;
var
  i, cand: Integer;
  key: String;
begin
  Result := 0;

  // 20260803-nakajimak: 【高速パス】まずCall+Band+Modeキーでハッシュ索引を引く(平均O(1))。
  // 索引が指すスロットが実際にcall/band/mode/freq(許容差内)すべて一致していれば、
  // それが従来のO(MAX_ITEMS)線形探索と同じ結果になるため、そのまま採用して即return。
  key := MakeIndexKey(call, band, mode);
  if FIndex.TryGetValue(key, cand) then
  begin
    if (cand >= 1) and (cand <= MAX_ITEMS) and
       (frmBandMap.BandMapItems[cand].call = call) and
       (frmBandMap.BandMapItems[cand].band = band) and
       (frmBandMap.BandMapItems[cand].mode = mode) and
       (Abs(frmBandMap.BandMapItems[cand].Freq - freq) < DELTA_FREQ) then
    begin
      Result := cand;
      Exit;
    end;
  end;

  // 【フォールバック】索引未登録、または周波数が許容差を超えて不一致だった場合
  // (同一Call/Band/Modeで周波数が大きく離れた複数エントリが共存するごく稀なケースを含む)は、
  // 従来通りの全件線形探索で正確性を保証する。
  for i := 1 to MAX_ITEMS do
  begin
    // コールサイン、バンド、モードが一致する場合
    if (frmBandMap.BandMapItems[i].call = call) and 
       (frmBandMap.BandMapItems[i].band = band) and 
       (frmBandMap.BandMapItems[i].mode = mode) then
    begin
      // 【修正点】周波数差が DELTA_FREQ (0.3kHz) 以内であるか確認する
      // この条件を満たせば「同一のスポット」としてインデックスを返す
      if Abs(frmBandMap.BandMapItems[i].Freq - freq) < DELTA_FREQ then
      begin
        if dmData.DebugLevel >= 1 then
        begin
          Writeln('Ex:BandMapItems[', i, '].Freq:', frmBandMap.BandMapItems[i].Freq);
          Writeln('Ex:BandMapItems[', i, '].Call:', frmBandMap.BandMapItems[i].Call);
          Writeln('Ex:BandMapItems[', i, '].Position:', frmBandMap.BandMapItems[i].Position);
        end;
        Result := i;
        Break;
      end;
    end;
  end;
end;

procedure TBandMapThread.DeleteFromArray(index : Integer);
var
  oldKey : String;
begin
  // 20260803-nakajimak: フィールドを空にする前に索引からも取り除く(索引の値がこのindexの場合のみ)
  oldKey := MakeIndexKey(frmBandMap.BandMapItems[index].Call, frmBandMap.BandMapItems[index].Band, frmBandMap.BandMapItems[index].Mode);
  if FIndex.ContainsKey(oldKey) and (FIndex[oldKey] = index) then
    FIndex.Remove(oldKey);

  frmBandMap.BandMapItems[index].Freq := 0;
  frmBandMap.BandMapItems[index].Call := '';
  frmBandMap.BandMapItems[index].Mode := '';
  frmBandMap.BandMapItems[index].Band := '';
  frmBandMap.BandMapItems[index].Flag := ''
end;

function TBandMapThread.FindFirstEmptyPos : Word;
var
  i : Integer;
begin
  Result := 0;
  for i:=MAX_ITEMS downto 1 do
  begin
    if frmBandMap.BandMapItems[i].Freq = 0 then
    begin
      Result := i;
      Break
    end
  end
end;

// used when all MAX_ITEMS slots are taken: the oldest spot makes room for a new one
function TBandMapThread.FindOldestPos : Word;
var
  i : Integer;
begin
  Result := 0;
  for i:=1 to MAX_ITEMS do
  begin
    if frmBandMap.BandMapItems[i].Freq = 0 then Continue;
    if (Result = 0) or (frmBandMap.BandMapItems[i].TimeStamp < frmBandMap.BandMapItems[Result].TimeStamp) then
      Result := i
  end
end;

// SortBandMapArray moves the records, so the slot numbers in FIndex (and Position) are wrong after it and the
// keys of deleted items would stay for ever. Caller holds BandMapCrit.
procedure TBandMapThread.RebuildIndex;
var
  i : Integer;
begin
  FIndex.Clear;
  for i:=1 to MAX_ITEMS do
  begin
    if frmBandMap.BandMapItems[i].Freq = 0 then Continue;
    FIndex.AddOrSetValue(MakeIndexKey(frmBandMap.BandMapItems[i].Call, frmBandMap.BandMapItems[i].Band, frmBandMap.BandMapItems[i].Mode), i);
    frmBandMap.BandMapItems[i].Position := i
  end
end;

procedure TBandMapThread.Execute;
var
  y, i: Integer;
  Changed: Boolean;
  StructuralChanged: Boolean; // 20260820-nakajimak: 追加/削除/並び替えが発生した場合のみtrue。falseならSyncBandMapColorsで十分
  When: TDateTime;
  Hit: Boolean;
  PureRespot: Boolean;
  OldFreq: Double;
begin
  while not Terminated do
  begin
    // try/except per cycle: one exception (also one re-raised from a Synchronize'd method) must not end the
    // thread for good (the map would freeze). BandMapCrit is always left by the finally blocks below.
    try
      Changed := False;
      StructuralChanged := False;
      When := Now;

      EnterCriticalSection(frmBandMap.BandMapCrit);
      try
        // --- 1+4統合: エージング削除 と 色/フラグ更新を1回のスキャンで実施 ---
        // 20260803-nakajimak: 以前は同じ目的でMAX_ITEMS件の全件走査を2回(削除判定用/色更新用)
        // 行っていたが、削除されたスロットは色更新の対象外(Freq=0でContinueされる)なので
        // 安全に1回のループへ統合できる。1サイクルあたりの全件スキャン回数が2回→1回になる。
        for y := 1 to MAX_ITEMS do
        begin
          if (frmBandMap.BandMapItems[y].Freq = 0) then Continue;

          if (When > (frmBandMap.BandMapItems[y].TimeStamp + (frmBandMap.DeleteAfter / 86400))) then
          begin
            DeleteFromArray(y);
            NewAdded := True;
            Changed := True;
            StructuralChanged := True;
            Continue; // 削除済みなので、この後の色/フラグ判定は不要
          end;

          if (When > (frmBandMap.BandMapItems[y].TimeStamp + (frmBandMap.SecondInterval / 86400))) and (frmBandMap.BandMapItems[y].Flag = 'S') then
          begin
            frmBandMap.BandMapItems[y].Color := IncColor(frmBandMap.BandMapItems[y].Color, 40);
            frmBandMap.BandMapItems[y].Flag := 'X';
            Changed := True;
          end
          else if (When > (frmBandMap.BandMapItems[y].TimeStamp + (frmBandMap.FirstInterval / 86400))) and (frmBandMap.BandMapItems[y].Flag = '') then
          begin
            frmBandMap.BandMapItems[y].Color := IncColor(frmBandMap.BandMapItems[y].Color, 60);
            frmBandMap.BandMapItems[y].Flag := 'S';
            Changed := True;
          end;
        end;

        // --- 3. キュー処理：削除リクエスト ---
        // Runs BEFORE the add queue: with [BandMap] AddAfterQSO New QSO queues its own "*CALL" entry and then
        // this delete request (same Call/Band/Mode); delete first, add second lets that entry survive.
        // The request carries no frequency, so EVERY slot with the same Call, Band and Mode is deleted
        // (ItemExists with Freq = 0 never matched anything).
        if frmBandMap.DeleteFromBandMapArrCount > 0 then
        begin
          for i := 0 to frmBandMap.DeleteFromBandMapArrCount - 1 do
          begin
            Hit := False;
            for y := 1 to MAX_ITEMS do
            begin
              if frmBandMap.BandMapItems[y].Freq = 0 then Continue;
              if (frmBandMap.BandMapItems[y].Call <> frmBandMap.DeleteFromBandMapArr[i].Call) or
                 (frmBandMap.BandMapItems[y].Band <> frmBandMap.DeleteFromBandMapArr[i].Band) or
                 (frmBandMap.BandMapItems[y].Mode <> frmBandMap.DeleteFromBandMapArr[i].Mode) then Continue;
              // New QSO's own entry queued just before this request and already promoted by the previous
              // cycle (the worker ran between the two queue calls): keep it
              if frmBandMap.BandMapItems[y].FrmNewQSO and
                 (frmBandMap.BandMapItems[y].TimeStamp > frmBandMap.DeleteFromBandMapArr[i].TimeStamp - 1/86400) then Continue;
              DeleteFromArray(y);
              Hit := True;
            end;
            if Hit then
            begin
              NewAdded := True;
              Changed := True;
              StructuralChanged := True;
            end;
          end;
          frmBandMap.DeleteFromBandMapArrCount := 0; // 20260820-nakajimak: 容量(Length)は保持したまま件数のみリセット
        end;

        // --- 2. キュー処理：追加リクエスト ---
        if frmBandMap.AddToBandMapArrCount > 0 then
        begin
          for i := 0 to frmBandMap.AddToBandMapArrCount - 1 do
          begin
            PureRespot := False;
			y := ItemExists(frmBandMap.AddToBandMapArr[i].Call, 
                            frmBandMap.AddToBandMapArr[i].Band, 
                            frmBandMap.AddToBandMapArr[i].Mode,
                            frmBandMap.AddToBandMapArr[i].Freq);
            
            if y > 0 then
            begin
              // build 111: a re-spot of an existing slot that leaves everything the list draws unchanged
              // (same text = frequency to 0.01 kHz + call + split info, same source, same background, same
              // New QSO flag) is NOT structural: no sort, no RebuildIndex, no RemoveAllLines/AddLine rebuild, only
              // the colour-only path refreshes time stamp / colour / worked star in place. The slot keeps its old
              // Freq (the queued one carries the Random jitter of AddToBandMap), so the sort order cannot change.
              PureRespot := (frmBandMap.BandMapItems[y].TextValue = frmBandMap.AddToBandMapArr[i].TextValue) and
                            (frmBandMap.BandMapItems[y].Source = frmBandMap.AddToBandMapArr[i].Source) and
                            (frmBandMap.BandMapItems[y].BgColor = frmBandMap.AddToBandMapArr[i].BgColor) and
                            (frmBandMap.BandMapItems[y].FrmNewQSO = frmBandMap.AddToBandMapArr[i].FrmNewQSO) and
                            (frmBandMap.BandMapItems[y].Position = y);
              OldFreq := frmBandMap.BandMapItems[y].Freq;
              frmBandMap.BandMapItems[y] := frmBandMap.AddToBandMapArr[i];
              if PureRespot then
                frmBandMap.BandMapItems[y].Freq := OldFreq;
              frmBandMap.BandMapItems[y].Position := y;
              // TimeStamp stays as queued (AddToBandMap: now; LoadBandMapItemsFromFile: the saved time)
              // 20260803-nakajimak: 索引を最新スロットに同期(キー自体は変わらないためAddOrSetValueで上書き)
              FIndex.AddOrSetValue(MakeIndexKey(frmBandMap.BandMapItems[y].Call, frmBandMap.BandMapItems[y].Band, frmBandMap.BandMapItems[y].Mode), y);
            end
            else
            begin
              y := FindFirstEmptyPos;
              if y = 0 then
              begin
                // all MAX_ITEMS slots are used: the oldest spot gives its slot (the new one was dropped silently)
                y := FindOldestPos;
                if y > 0 then
                  DeleteFromArray(y);
              end;
              if y > 0 then
              begin
                frmBandMap.BandMapItems[y] := frmBandMap.AddToBandMapArr[i];
                frmBandMap.BandMapItems[y].Position := y;
                // TimeStamp stays as queued (see above): a spot loaded from bandmap.csv keeps its saved time
                // 20260803-nakajimak: 新規スロットを索引に登録
                FIndex.AddOrSetValue(MakeIndexKey(frmBandMap.BandMapItems[y].Call, frmBandMap.BandMapItems[y].Band, frmBandMap.BandMapItems[y].Mode), y);
              end;
            end;
            // new slot / changed re-spot: sort and full rebuild as before; a pure re-spot only needs the colour path
            if PureRespot then
              Changed := True
            else
            begin
              NewAdded := True;
              Changed := True;
              StructuralChanged := True
            end;
          end;
          frmBandMap.AddToBandMapArrCount := 0; // 20260820-nakajimak: 容量(Length)は保持したまま件数のみリセットし、次回以降の再アロケーションを抑制
        end;
      finally
        LeaveCriticalSection(frmBandMap.BandMapCrit);
      end;

      // --- 5. ソート処理 (データの並び替え) ---
      if NewAdded then
      begin
        EnterCriticalSection(frmBandMap.BandMapCrit);
        try
          frmBandMap.SortBandMapArray(1, MAX_ITEMS, cqrini.ReadBool('BandMap', 'ReverseOrder', False));
          RebuildIndex; // the sort moved the records: slot numbers in FIndex / Position are renewed
          NewAdded := False;
          Changed := True;
          StructuralChanged := True; // 並び替えで表示順序が変わるため構造変化扱い
        finally
          LeaveCriticalSection(frmBandMap.BandMapCrit);
        end;
      end;

      // --- 6. 描画同期 (画面への反映) ---
      // 20260803-nakajimak: 以前はChangedでなくても約2.5秒ごとに無条件でフル再描画していた
      // (現在同調中の周波数マーカー"|"を反映させるため)。データもラジオ周波数も変化していなければ
      // 表示結果は前回と完全に同一になるため、周波数が実際に動いた場合のみ同期するよう変更。
      // 20260820-nakajimak: 追加/削除/並び替え(StructuralChanged)や周波数移動を伴う場合のみ
      // 全消去→全追加のSyncBandMap(フル再構築)を使い、色/エージングのみの変化はSyncBandMapColors
      // (既存行のReplaceLineによるその場更新)で済ませ、無駄なdispose/new/再配置計算を避ける。
      // The rig's frequency / band / mode are compared with the drawn list in every cycle (SyncIfChanged, a few
      // comparisons on the main thread), not only every 5th: a band change on the rig shows within one cycle.
      // What was really drawn is remembered by the form (FLastDrawnFreq...), not here: a redraw skipped by the
      // pause must not count as done.
      if StructuralChanged then
        Synchronize(@frmBandMap.SyncBandMap)
      else if Changed then
        Synchronize(@frmBandMap.SyncBandMapColors);
      Synchronize(@frmBandMap.SyncIfChanged);
      Changed := False;
    except
      on E: Exception do
        if dmData.DebugLevel >= 1 then
          Writeln('Bandmap thread error: ', E.ClassName, ': ', E.Message);
    end;

    Sleep(500);
  end;
end;



function TBandMapThread.IncColor(AColor: TColor; AQuantity: Byte) : TColor;
var
  R, G, B : Byte;
begin
  RedGreenBlue(ColorToRGB(AColor), R, G, B);
  // Min(255,..): a sum above 255 wrapped around when it was assigned back to the Byte
  R := Min(255, Integer(R) + AQuantity);
  G := Min(255, Integer(G) + AQuantity);
  B := Min(255, Integer(B) + AQuantity);
  Result := RGBToColor(R, G, B);
end;

end.
