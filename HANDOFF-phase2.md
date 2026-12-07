# CQRLOG フェーズ2 引き継ぎ（コンテスト定義の外だし）

作成: 2026-12-07 / 対象: build 123〜125 `(143)2a`〜`(143)2c` / `main` = `c8528e4`（PR #104, #105 マージ済み）

## 1. 経緯と決定事項
- フェーズ1（〜build 122 `zzzzt`、ACAG Mult Table）は PR #103 で完了。
- フェーズ2 = コンテスト集計（Status / マルチ）の定義を Pascal コードから外部定義ファイルへ移す。
- 版番号: ビルド接尾辞は `2a`..`2z`、次は `2ba`..`2bz`、`2ca`…（`2az` の次が `2ba`）。`cBUILD` は連番（現在 125、接尾辞 `2c`）。
- 設計の元: Opus 作成の引き継ぎ md（INI 定義・エンジン・エディタ・レイアウト JSON）。AO の追加指示: ACAG 部分はフェーズ1最終実装に沿ってマルチ表示を実現可能にし、ACAG 画面と処理を JSON 化してベンチマークとして扱う。
- マージは AO の明示的な「マージせよ」のみ（今回は #104, #105 とも指示済み）。

## 2. ビルド別の内容
| build | 接尾辞 | 内容 |
|---|---|---|
| 123 | 2a | ルールエンジン、サンプル定義4種、Rules ダイアログ、レイアウト JSON v1、2つのエディタ、テスト、ACAG ベンチマーク |
| 124 | 2b | レイアウト JSON の追加キー（rows/columns/header.format/codeColumn/totals/recent）と Mult Table 描画への反映、レイアウトエディタ対応 |
| 125 | 2c | 定義エディタのモック風調整、レイアウトエディタのプレビューが新キーを反映 |

## 3. 構成（ファイル）
- `src/uContestRule.pas`（LCL 非依存）: INI 読込・検証、独自の正規表現サブセット検査、RPN 式（`+ - * / ( )`、単項マイナス、変数 `QSO` `QSOPOINTS` `MULTS` `DUPES`、0除算=0）、`TContestRuleManager`（更新時刻で再読込、壊れたファイルは読み飛ばして一覧表示、`Priority` 最大を採用、`OnDbCodes`）。
- `src/uContestRuleDefaults.pas`: **生成物**。`python3 tools/gen-contest-defaults.py`（リポジトリ直下で実行）。`contests/` と `tools/*-editor.html` を変更したら必ず再生成。初回起動時に `<config>/contests/` へ、ダイアログから `<config>/tools/` へ書き出す（AO は make でなく lazbuild のため、share に依存しない埋め込み方式）。
- `src/fContestDefs.pas`: Rules ダイアログ（フォルダ、件数、問題一覧、Reload / Open folder / エディタ起動）。
- `src/uMultLayout.pas`（LCL 非依存）: レイアウト JSON v1 の読込・検証・既定値。不明キーは報告して無視、壊れたファイルは既定値。
- `src/fContest.pas`: `ContestRules`、`RuleStatus` / `RuleStatusByName`、`ContestStatusKind`（ルールがあれば `cskMultTable`）、`ApplyMultiLayoutFor`、ボタン `btnRules`。ルール駆動コンテストは UseStatus 15。
- `src/fMultiCsvTable.pas`: Area / Band タブの描画にレイアウトを適用（`AreaOf`、`BandHeader`、`DrawText`、合計行）。`SetLayout` はデータがあれば再計算。
- `src/fAcagView.pas`: 色を `FLay` から取得、`ApplyLayout`。
- `contests/`: `jarl-allja.ini` `jarl-fieldday.ini` `jarl-6manddown.ini` `jarl-acag.ini`、`jarl_pref.txt`（63コード）、`jarl-allja.layout.json`、`jarl-acag.layout.json`、`README.md`（仕様、Layout files 節含む）、`tests.json`。
- `tools/contest-def-editor.html`（V0.1.0）、`tools/multi-layout-editor.html`（V0.1.0）: 単一 HTML、File System Access API（非対応ブラウザはダウンロード）、Pascal と同じ規則。
- `tools/contest-rule-tests/crtests.pas`、`tools/acag-bench/acagbench.pas`。
- `cqrlog.lpi`: Unit137 uContestRule、138 uContestRuleDefaults、139 fContestDefs、140 uMultLayout（Units Count 141）。

## 4. 定義ファイルの要点（詳細は `contests/README.md`）
- INI セクション: `[Contest]` `[Bands]` `[Mults]` `[Points]` `[Score]` `[Display]`。
- 正規表現サブセット（Pascal / JS 共通）: `^ $ . \d \D \s \S \w \W [] [^] ( ) (?: ) | ? * + {n,m}` とエスケープ記号。先読み・名前付きグループ・フラグ・後方参照・`\b`・`\p`・POSIX クラス・lazy/possessive は不可。`Extract` は捕捉グループ1つ以上必須。
- 取得列（Source ホワイトリスト）: srx_string / srx / stx_string / stx / state / qth / remarks / loc / iota / county。
- `Codes`: `@ファイル` / `a,b,c` / `db:JCC,JCG,AJA`（`cqrlog_common.jarl_mult_master` 1365件）。`Order=asc` はバイト順（`10 < 101 < 11`、旧 ALLJA 出力に合わせる）、`file` は Codes の順。
- 集計 SQL: `SELECT band,[mode,] <Source> AS v, COUNT(*) FROM cqrlog_main WHERE contestname=X AND rst_s NOT LIKE '%/Dupe' GROUP BY band[,mode],<Source>`。
- テンプレート: `{name}` / `{name:幅}`（負=左寄せ）。
- スコープ: band / bandmode / total。

## 5. レイアウト JSON（version 1、追加キーのみで後方互換）
- 基本: `type`（flat/hierarchy/matrix）、`cell.mark`（4文字まで）、`cell.bgGot/colorGot/bgNone/colorNone`、`header.bg/fg/groupBg`、`font.size`（0=ウィンドウ）。色は `#RRGGBB`。
- 2b 追加: `rows.blocks`（1〜6、既定4）、`rows.groups`（`{title,codes:"101-114,02"}`）、`columns.bands`（auto/all）、`columns.width`（24〜200）、`columns.split`、`header.format`（`{band}` `{mult}` `{multtotal}` と `\n`）、`codeColumn{bg,align}`、`totals.show`、`cell.recentMinutes/bgRecent`。
- ACAG: `acag.worked/missing{bg,fg}`、`selected`、`workedOnly/missingOnly`、`initial{area,pref}`、`benchmark{scale,workedPercent,iterations}`。
- ACAG の市/郡/区の列数と分割位置は固定（3グループ×2列）。スキーマに含めていない。

## 6. 検証結果
- `crtests` 126 件合格: `cd tools/contest-rule-tests && fpc -Mobjfpc -Sh -Fu../../src -FU/tmp/crt -FE/tmp/crt crtests.pas && /tmp/crt/crtests ../../contests`（`/tmp/crt` を先に作る）。内容: `tests.json` のベクタ、旧 ALLJA アルゴリズムとの 300 ログ回帰比較、マネージャの優先度、壊れたファイルの拒否、レイアウト検証。
- 定義エディタのセルフテスト 64/64、ページエラーなし（Playwright: `NODE_PATH=$(npm root -g) node …`）。
- ビルド: `export PATH=/opt/lazarus:$PATH; cd src; lazbuild --ws=qt6 -B cqrlog.lpi` → エラー 0、警告 51。ビルド後は `git checkout -- src/cqrlog.res`。
- Xvfb での GUI 確認:
  - ALLJA 回帰: 7M 4QSO/3Mult、14M 3/2、21M 2/1、50M 1/0、Total 10×6=60（旧実装と一致）。
  - ファイルだけで追加した新コンテストが動作。壊れた INI は一覧に ERR 表示、アプリは無影響。
  - ACAG: Status が db コードで動作、レイアウト色の変更が再起動なしで反映。
  - Mult Table: グループ見出し、3ブロック、コード列右寄せ、Band タブの2行ヘッダ・● マーク・合計行。
- ACAG ベンチ（scale 10 = 13650項目）: 構築 3.99 ms、マーク 2.10 ms、area 0.17 ms。scale 1 は 0.35 / 0.15 / 0.01 ms。実行: `/tmp/acagb/acagbench contests/jarl-acag.layout.json <jcc> <jcg> <ku> [scale]`。

## 7. 未対応・未確認
- モード分割と直近獲得ハイライト: キーは読むが未適用（CSV にモード・時刻がない）。
- 静岡・山口・三重・QRP・MWC・NAC・SRAL の Status は従来どおりハードコードのまま。
- Makefile への `contests/` と `tools/` のインストール設定。
- レイアウトの HTTP 配布（Opus md の選択肢B）。
- 条件付き得点とデュープ規則のカスタマイズ（元 md で対象外）。
- 定義エディタの Chromium でのフォルダ直接保存（`showDirectoryPicker`）は未検証。
- Rules 経由の Status の処理時間は、アプリ内で旧実装（約 38 ms）と比較していない。
- AO の実機（ARM / Wayland）、実コンテストデータでの確認。
- ヘッダ既定色は固定 `#F0F0F0`（以前のテーマ色 clBtnFace から変更）。

## 8. 運用メモ
- ブランチ `claude/contest-opt-4`、マージ後は `git fetch origin main && git reset --hard origin/main && git push --force-with-lease origin claude/contest-opt-4`。
- PR は `gh api` の REST のみ（GraphQL 不可）。リポジトリは `jq1ucg/CQRCI`。
- コミット末尾に `Co-Authored-By` と `Claude-Session` の行を付ける。
- テスト QSO の削除は ID 指定のみ。`pkill -f` は使わず `pkill -x cqrlog`。
- テスト補助（`/tmp` にあり再起動で消える）: `start*.sh`、`pw*.js`、`/tmp/acagt/*.u8`、`/tmp/mt.csv`。
- AO の機械での反映: `git fetch` → `main` 取得 → `lazbuild --ws=qt6 -B cqrlog.lpi`。初回起動で `~/.config/cqrlog/contests/` にサンプルが作られる。Rules ボタンから定義フォルダ・エディタを開く。
