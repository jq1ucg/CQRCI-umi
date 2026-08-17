unit dJARLMult;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, DB, SQLdb, httpsend, LConvEncoding;

type

  { TdmJARLMult }



  TdmJARLMult = class(TDataModule)
  private
    // 都道府県コード(2桁)→JARL運用エリア(0〜9)の対応表。
    // 北海道は101〜114地域だが、JCC/JCG/AJAコードは先頭2桁が'01'に統一されるため
    // pref_codeとしては'01'を用い、area=8を割り当てる。
    function PrefToArea(const APrefCode: string): Integer;
    procedure EnsureTable;
    // 1行を解析し、コード・名称・廃止フラグを返す。コード行でなければFalseを返す。
    function ParseCodeLine(const ALine: string; ACodeLen: Integer;
      out ACode, ACodeName: string; out AAbolished: Boolean): Boolean;
    procedure ImportOneList(const AUrl: string; const AKind: string; ACodeLen: Integer);
  public
   constructor Create(AOwner: TComponent); override; // 【追加】コンストラクタの宣言
    // 【新機能】JCC/JCG/AJAマスタデータの初回取込。既にデータがあれば何もしない(冪等)。
    // 実行にはネットワーク接続が必要(www.jarl.org)。呼び出し元でエラーメッセージ表示等を行うこと。
    procedure ImportIfNeeded;
    function IsImported: Boolean;
  end;

var
  dmJARLMult: TdmJARLMult;

implementation

{$R *.lfm}

uses dData;

{ TdmJARLMult }
constructor TdmJARLMult.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  // 【4エージェント解析に基づく根本修正】生成時に確実にトランザクションとデータベースを紐付ける
  if Assigned(dmData) then
  begin
    if Assigned(dmData.QJARLMult) then
    begin
      dmData.QJARLMult.Database := dmData.dbCqrlog; // 必要に応じてDB接続も明示
      dmData.QJARLMult.Transaction := dmData.trQJARLMult;
    end;
  end;
end;
// JARL運用エリア(0〜9)対応表。会話内で確定した対応関係。
// 北海道(pref_code='01')は特別扱いでarea=8。
function TdmJARLMult.PrefToArea(const APrefCode: string): Integer;
const
  // pref_code(2桁, 01始まり)→area。インデックス0は未使用。
  cAreaMap: array[1..50] of Integer = (
    8, 7,7,7,7,7,7,           // 01北海道(特別) 02青森 03岩手 04秋田 05山形 06宮城 07福島
    0,0,                      // 08新潟 09長野
    1,1,1,1,1,1,1,1,          // 10東京 11神奈川 12千葉 13埼玉 14茨城 15栃木 16群馬 17山梨
    2,2,2,2,                  // 18静岡 19岐阜 20愛知 21三重
    3,3,3,3,3,3,              // 22京都 23滋賀 24奈良 25大阪 26和歌山 27兵庫
    9,9,9,                    // 28富山 29福井 30石川
    4,4,4,4,4,                // 31岡山 32島根 33山口 34鳥取 35広島
    5,5,5,5,                  // 36香川 37徳島 38愛媛 39高知
    6,6,6,6,6,6,6,6,          // 40福岡 41佐賀 42長崎 43熊本 44大分 45宮崎 46鹿児島 47沖縄
    -1,-1,-1                  // 48小笠原 49沖ノ鳥島 50南鳥島(エリア対応外)
  );
var
  p: Integer;
begin
  Result := -1;
  if TryStrToInt(APrefCode, p) and (p >= 1) and (p <= 50) then
    Result := cAreaMap[p]
end;

procedure TdmJARLMult.EnsureTable;
begin
  dmData.QJARLMult.Close;
  dmData.QJARLMult.Transaction := dmData.trQJARLMult; // 【追加】トランザクションを明示的に設定
  dmData.QJARLMult.SQL.Text :=
    'CREATE TABLE IF NOT EXISTS cqrlog_common.jarl_mult_master (' +
    '  code VARCHAR(10) NOT NULL PRIMARY KEY,' +
    '  kind ENUM(''JCC'',''JCG'',''AJA'') NOT NULL,' +
    '  name_en VARCHAR(60),' +
    '  pref_code VARCHAR(3) NOT NULL,' +
    '  area TINYINT NOT NULL,' +
    '  abolished TINYINT(1) NOT NULL DEFAULT 0,' +
    '  INDEX idx_pref (pref_code), INDEX idx_area (area)' +
    ')';
  dmData.trQJARLMult.StartTransaction;
  try
    dmData.QJARLMult.ExecSQL;
    dmData.trQJARLMult.Commit
  except
    if dmData.trQJARLMult.Active then dmData.trQJARLMult.Rollback;
    raise
  end
end;

function TdmJARLMult.IsImported: Boolean;
begin
  Result := False;
  dmData.QJARLMult.Close;
  dmData.QJARLMult.Transaction := dmData.trQJARLMult; // 【追加】トランザクションを明示的に設定
  dmData.QJARLMult.SQL.Text := 'SELECT COUNT(*) as cnt FROM cqrlog_common.jarl_mult_master';
  dmData.trQJARLMult.StartTransaction;
  try
    dmData.QJARLMult.Open;
    Result := dmData.QJARLMult.FieldByName('cnt').AsInteger > 0;
    dmData.QJARLMult.Close;
    dmData.trQJARLMult.Commit
  except
    if dmData.trQJARLMult.Active then dmData.trQJARLMult.Rollback;
    dmData.QJARLMult.Close;
    raise; // または適切なエラーハンドリング
  end
end;

// 1行がコード行か判定してパースする。
// 想定書式: 先頭に空白・廃止マーカー('*'等の記号1文字)、続けて数字コード(ACodeLen桁)、
// 空白、英語名。行中に引用符付き日付があれば廃止行とみなす。
function TdmJARLMult.ParseCodeLine(const ALine: string; ACodeLen: Integer;
  out ACode, ACodeName: string; out AAbolished: Boolean): Boolean;
var
  s: string;
  i, codeStart, codeEnd: Integer;
begin
  Result := False;
  ACode := ''; ACodeName := ''; AAbolished := False;
  s := TrimLeft(ALine);
  if s = '' then exit;

  // 先頭の廃止マーカー(非数字・非空白の1文字)をスキップ
  i := 1;
  if (i <= Length(s)) and not (s[i] in ['0'..'9']) then
  begin
    AAbolished := True;
    Inc(i);
    while (i <= Length(s)) and (s[i] = ' ') do Inc(i);
  end;

  codeStart := i;
  codeEnd := i;
  while (codeEnd <= Length(s)) and (s[codeEnd] in ['0'..'9']) do Inc(codeEnd);
  if (codeEnd - codeStart) <> ACodeLen then exit; // コード行ではない(桁数不一致)

  ACode := Copy(s, codeStart, ACodeLen);
  s := Trim(Copy(s, codeEnd, Length(s)));
  // 先頭の英語名部分だけを取り出す(タブ/2スペース以上/日本語名の手前まで)
  i := 1;
  while (i <= Length(s)) and (s[i] <> #9) and
        not ((s[i] = ' ') and (i+1 <= Length(s)) and (s[i+1] = ' ')) do
    Inc(i);
  ACodeName := Trim(Copy(s, 1, i-1));
  if ACodeName = '' then exit;

  // 行末に引用符付き日付があれば廃止行
  if Pos('"', s) > 0 then
    AAbolished := True;

  Result := True
end;

procedure TdmJARLMult.ImportOneList(const AUrl: string; const AKind: string; ACodeLen: Integer);
var
  http: THTTPSend;
  raw, utf8text: string;
  lines: TStringList;
  i, parsedCount, insertedCount: Integer;
  code, codeName, prefCode: string;
  area: Integer;
  abolished: Boolean;
  ms: TMemoryStream;
begin
  http := THTTPSend.Create;
  lines := TStringList.Create;
  ms := TMemoryStream.Create;
  try
    if not http.HTTPMethod('GET', AUrl) then
    begin
      raise Exception.Create('JARLマスタ取得失敗(' + AKind + '): ' +
        IntToStr(http.ResultCode) + ' ' + http.ResultString)
    end;
    ms.LoadFromStream(http.Document);
    SetLength(raw, ms.Size);
    ms.Position := 0;
    ms.ReadBuffer(raw[1], ms.Size);
    if dmData.DebugLevel >= 1 then
      Writeln('JARLMult(', AKind, '): HTTP取得 ', ms.Size, ' bytes, ResultCode=', http.ResultCode);
    // JARLの公開テキストはShift-JIS(CP932)想定
    utf8text := ConvertEncoding(raw, 'cp932', 'utf8');
    lines.Text := utf8text;
    if dmData.DebugLevel >= 1 then
      Writeln('JARLMult(', AKind, '): デコード後 ', lines.Count, ' 行, 先頭100文字=[',
        Copy(utf8text, 1, 100), ']');

    parsedCount := 0; insertedCount := 0;
    dmData.trQJARLMult.StartTransaction;
    try
      for i := 0 to lines.Count - 1 do
      begin
        if not ParseCodeLine(lines[i], ACodeLen, code, codeName, abolished) then
          continue;
        Inc(parsedCount);
        prefCode := Copy(code, 1, 2);
        area := PrefToArea(prefCode);
        if area < 0 then continue; // エリア対応表に無いコード(小笠原等)はスキップ

        dmData.QJARLMult.Close;
        dmData.QJARLMult.Transaction := dmData.trQJARLMult; // 【追加】トランザクションを明示的に設定
        dmData.QJARLMult.SQL.Text :=
          'INSERT INTO cqrlog_common.jarl_mult_master (code, kind, name_en, pref_code, area, abolished) ' +
          'VALUES (' + QuotedStr(code) + ',' + QuotedStr(AKind) + ',' + QuotedStr(codeName) + ',' +
          QuotedStr(prefCode) + ',' + IntToStr(area) + ',' + IntToStr(Ord(abolished)) + ') ' +
          'ON DUPLICATE KEY UPDATE name_en=' + QuotedStr(codeName) + ', abolished=' + IntToStr(Ord(abolished));
        dmData.QJARLMult.ExecSQL;
        Inc(insertedCount)
      end;
      dmData.trQJARLMult.Commit;
      if dmData.DebugLevel >= 1 then
        Writeln('JARLMult(', AKind, '): パース ', parsedCount, ' 行 / 投入 ', insertedCount, ' 件');
      // 1件もパースできなかった場合はフォーマット不一致等の可能性が高いため明示的に警告する
      if parsedCount = 0 then
        raise Exception.Create('JARLマスタ(' + AKind + ')を1件もパースできませんでした。' +
          'デバッグログを有効にして取得内容をご確認ください。')
    except
      if dmData.trQJARLMult.Active then dmData.trQJARLMult.Rollback;
      raise
    end
  finally
    ms.Free;
    lines.Free;
    http.Free
  end
end;

procedure TdmJARLMult.ImportIfNeeded;
begin
  EnsureTable;
  if IsImported then exit; // 冪等: 既にデータがあれば何もしない

  // AJA(ku-list)は同一コード帯にJCCと重複が無いため独立して投入可能。
  // 実行順はJCC→JCG→AJA(依存関係なし)。
  ImportOneList('https://www.jarl.org/Japanese/A_Shiryo/A-2_jcc-jcg/jcc-list.txt', 'JCC', 4);
  ImportOneList('https://www.jarl.org/Japanese/A_Shiryo/A-2_jcc-jcg/jcg-list.txt', 'JCG', 5);
  ImportOneList('https://www.jarl.org/Japanese/A_Shiryo/A-2_jcc-jcg/ku-list.txt', 'AJA', 6)
end;

end.
