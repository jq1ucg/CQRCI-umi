unit fACAGMultTree;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, ComCtrls, StdCtrls, ExtCtrls, DB;

type

  { TfrmACAGMultTree }

  TfrmACAGMultTree = class(TForm)
    lblJCC: TLabel;
    lblJCG: TLabel;
    lblPref: TLabel;
    lstJCC: TListBox;
    lstJCG: TListBox;
    pnlLeft: TPanel;
    tvArea: TTreeView;
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure tvAreaSelectionChanged(Sender: TObject);
  private
    FSelectedPrefCode: string;
    procedure ShowPrefecture(const APrefCode, APrefLabel: string);
  public
    // 【新機能】現在対象としているコンテスト名。fContest.pas側が選択中コンテスト名を設定する。
    ContestName: string;
    // 【新機能】エリア→都道府県ツリーと、選択中都道府県のリストを再構築する。
    // fContest.pas側から定期的(タイマー)に呼ばれる想定。
    procedure RefreshData;
  end;

var
  frmACAGMultTree: TfrmACAGMultTree;

implementation

{$R *.lfm}

uses dData, dJARLMult;

{ TfrmACAGMultTree }

procedure TfrmACAGMultTree.FormClose(Sender: TObject;
  var CloseAction: TCloseAction);
begin
  CloseAction := caHide
end;

procedure TfrmACAGMultTree.tvAreaSelectionChanged(Sender: TObject);
var
  node: TTreeNode;
begin
  node := tvArea.Selected;
  if (node = nil) or (node.Data = nil) then exit;
  // 都道府県ノードはData(PtrInt経由)にpref_code(2桁数値)を格納している。
  // エリアノード自体(Data=nil扱いにしていない場合)は末尾のGetPrefCodeStrで判定
  if node.Level = 1 then // 0=エリア, 1=都道府県
    ShowPrefecture(Format('%.2d', [PtrInt(node.Data)]),
      Copy(node.Text, 1, Pos('(', node.Text) - 1))
end;

// 選択中コンテストで、指定都道府県(pref_code)に属するJCC/JCG個別コードを
// 市(JCC)・郡(JCG)の2列で一覧表示する。獲得済みは薄緑背景。
procedure TfrmACAGMultTree.ShowPrefecture(const APrefCode, APrefLabel: string);
var
  workedList: string;
  gotCount, totalCount: Integer;
  code, kind, cname: string;
begin
  FSelectedPrefCode := APrefCode;

  // このコンテストで獲得済みのコード一覧(カンマ区切り)を取得
  workedList := ',';
  dmData.CQ.Close;
  dmData.CQ.SQL.Text :=
    'SELECT DISTINCT code FROM (' +
    '  SELECT CASE ' +
    '    WHEN raw_code LIKE "599%" THEN SUBSTRING(raw_code, 4) ' +
    '    WHEN raw_code LIKE "59%" THEN SUBSTRING(raw_code, 3) ' +
    '    ELSE raw_code END as code ' +
    '  FROM (' +
    '    SELECT CASE ' +
    '        WHEN UPPER(RIGHT(REPLACE(srx_string," ",""), 1)) BETWEEN "A" AND "Z" ' +
    '        THEN LEFT(REPLACE(srx_string," ",""), LENGTH(REPLACE(srx_string," ","")) - 1) ' +
    '        ELSE REPLACE(srx_string," ","") ' +
    '      END as raw_code ' +
    '    FROM cqrlog_main ' +
    '    WHERE contestname = ' + QuotedStr(ContestName) +
    '    AND rst_s NOT LIKE "%/Dupe" ' +
    '  ) as t1 ' +
    ') as t2 WHERE code IN (SELECT code FROM cqrlog_common.jarl_mult_master ' +
    '  WHERE pref_code = ' + QuotedStr(APrefCode) + ' AND abolished = 0)';
  dmData.trCQ.StartTransaction;
  try
    dmData.CQ.Open;
    while not dmData.CQ.Eof do
    begin
      workedList := workedList + dmData.CQ.FieldByName('code').AsString + ',';
      dmData.CQ.Next
    end;
    dmData.CQ.Close;

    lstJCC.Items.BeginUpdate;
    lstJCG.Items.BeginUpdate;
    lstJCC.Clear;
    lstJCG.Clear;
    gotCount := 0; totalCount := 0;

    dmData.CQ.SQL.Text :=
      'SELECT code, kind, name_en FROM cqrlog_common.jarl_mult_master ' +
      'WHERE pref_code = ' + QuotedStr(APrefCode) + ' AND abolished = 0 ' +
      'ORDER BY kind, code';
    dmData.CQ.Open;
    while not dmData.CQ.Eof do
    begin
      code := dmData.CQ.FieldByName('code').AsString;
      kind := dmData.CQ.FieldByName('kind').AsString;
      cname := dmData.CQ.FieldByName('name_en').AsString;
      Inc(totalCount);
      if Pos(',' + code + ',', workedList) > 0 then
      begin
        Inc(gotCount);
        code := '● ' + code
      end
      else
        code := '　' + code;
      if kind = 'JCC' then
        lstJCC.Items.Add(code + ' ' + cname)
      else if kind = 'JCG' then
        lstJCG.Items.Add(code + ' ' + cname)
      else // AJA(区)もJCC欄にまとめて表示
        lstJCC.Items.Add(code + ' ' + cname);
      dmData.CQ.Next
    end;
    dmData.CQ.Close;
    dmData.trCQ.Commit;

    lstJCC.Items.EndUpdate;
    lstJCG.Items.EndUpdate;

    lblPref.Caption := Format('%s(%d/%d)', [APrefLabel, gotCount, totalCount])
  except
    if dmData.trCQ.Active then dmData.trCQ.Rollback;
    lstJCC.Items.EndUpdate;
    lstJCG.Items.EndUpdate
  end
end;

procedure TfrmACAGMultTree.RefreshData;
const
  cAreaNames: array[0..9] of string = (
    '0 信越', '1 関東', '2 東海', '3 近畿', '4 中国',
    '5 四国', '6 九州', '7 東北', '8 北海道', '9 北陸');
  // pref_code(01〜50)→都道府県名(index1〜50、0は未使用)
  cPrefNames: array[1..50] of string = (
    '北海道','青森県','岩手県','秋田県','山形県','宮城県','福島県','新潟県','長野県',
    '東京都','神奈川県','千葉県','埼玉県','茨城県','栃木県','群馬県','山梨県',
    '静岡県','岐阜県','愛知県','三重県',
    '京都府','滋賀県','奈良県','大阪府','和歌山県','兵庫県',
    '富山県','福井県','石川県',
    '岡山県','島根県','山口県','鳥取県','広島県',
    '香川県','徳島県','愛媛県','高知県',
    '福岡県','佐賀県','長崎県','熊本県','大分県','宮崎県','鹿児島県','沖縄県',
    '小笠原','沖ノ鳥島','南鳥島');
var
  areaNode: array[0..9] of TTreeNode;
  prefNode: TTreeNode;
  i, area, prefCodeInt: Integer;
  prefCode, prefLabel, code, savedPrefCode, savedPrefLabel: string;
  workedList: string;
  totalByPref, gotByPref: array[1..50] of Integer;
  areaOfPref: array[1..50] of Integer;
begin
  savedPrefCode := FSelectedPrefCode;
  savedPrefLabel := lblPref.Caption;

  for i := 1 to 50 do
  begin
    totalByPref[i] := 0; gotByPref[i] := 0; areaOfPref[i] := -1
  end;

  // このコンテストで獲得済みのコード一覧(カンマ区切り)を取得
  workedList := ',';
  dmData.CQ.Close;
  dmData.CQ.SQL.Text :=
    'SELECT DISTINCT code FROM (' +
    '  SELECT CASE ' +
    '    WHEN raw_code LIKE "599%" THEN SUBSTRING(raw_code, 4) ' +
    '    WHEN raw_code LIKE "59%" THEN SUBSTRING(raw_code, 3) ' +
    '    ELSE raw_code END as code ' +
    '  FROM (' +
    '    SELECT CASE ' +
    '        WHEN UPPER(RIGHT(REPLACE(srx_string," ",""), 1)) BETWEEN "A" AND "Z" ' +
    '        THEN LEFT(REPLACE(srx_string," ",""), LENGTH(REPLACE(srx_string," ","")) - 1) ' +
    '        ELSE REPLACE(srx_string," ","") ' +
    '      END as raw_code ' +
    '    FROM cqrlog_main ' +
    '    WHERE contestname = ' + QuotedStr(ContestName) +
    '    AND rst_s NOT LIKE "%/Dupe" ' +
    '  ) as t1 ' +
    ') as t2 WHERE code IN (SELECT code FROM cqrlog_common.jarl_mult_master WHERE abolished = 0)';
  dmData.trCQ.StartTransaction;
  try
    dmData.CQ.Open;
    while not dmData.CQ.Eof do
    begin
      workedList := workedList + dmData.CQ.FieldByName('code').AsString + ',';
      dmData.CQ.Next
    end;
    dmData.CQ.Close;

    // 全コードを都道府県ごとに集計(全数・獲得数)
    dmData.CQ.SQL.Text :=
      'SELECT code, pref_code, area FROM cqrlog_common.jarl_mult_master WHERE abolished = 0';
    dmData.CQ.Open;
    while not dmData.CQ.Eof do
    begin
      code := dmData.CQ.FieldByName('code').AsString;
      prefCode := dmData.CQ.FieldByName('pref_code').AsString;
      area := dmData.CQ.FieldByName('area').AsInteger;
      if TryStrToInt(prefCode, prefCodeInt) and (prefCodeInt >= 1) and (prefCodeInt <= 50) then
      begin
        Inc(totalByPref[prefCodeInt]);
        areaOfPref[prefCodeInt] := area;
        if Pos(',' + code + ',', workedList) > 0 then
          Inc(gotByPref[prefCodeInt])
      end;
      dmData.CQ.Next
    end;
    dmData.CQ.Close;
    dmData.trCQ.Commit
  except
    if dmData.trCQ.Active then dmData.trCQ.Rollback
  end;

  tvArea.Items.BeginUpdate;
  try
    tvArea.Items.Clear;
    for i := 0 to 9 do
      areaNode[i] := tvArea.Items.Add(nil, cAreaNames[i]);

    for prefCodeInt := 1 to 50 do
    begin
      area := areaOfPref[prefCodeInt];
      if (area < 0) or (totalByPref[prefCodeInt] = 0) then continue;
      prefLabel := Format('%s(%d/%d)', [cPrefNames[prefCodeInt], gotByPref[prefCodeInt], totalByPref[prefCodeInt]]);
      prefNode := tvArea.Items.AddChild(areaNode[area], prefLabel);
      prefNode.Data := Pointer(PtrInt(prefCodeInt))
    end
  finally
    tvArea.Items.EndUpdate
  end;

  // 都道府県選択中であれば内容を最新化
  if savedPrefCode <> '' then
    ShowPrefecture(savedPrefCode, Copy(savedPrefLabel, 1, Pos('(', savedPrefLabel) - 1))
end;

end.
