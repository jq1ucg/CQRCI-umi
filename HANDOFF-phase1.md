# CQRLOG フェーズ1 引き継ぎ（コンテスト窓の高速化と ACAG Mult Table）

作成: 2026-12-07 / 対象: build 117〜122 `(143)zzzzp`〜`(143)zzzzt` 前後 / 完了時点 `main` = `95485e9`（PR #103）
詳細な経緯は `CLAUDE.md` の STATUS SNAPSHOT と各節にある。ここは要点のみ。

## 1. 範囲と決定
- フェーズ1 = コンテスト窓（Status / マルチ表 / Band map 連携）の高速化と、Mult Table への ACAG タブ追加。
- マージ実績: PR #99（build 117）、#100（118）、#101（119-120）、#102（121）、#103（122）。いずれも AO の「マージせよ」で squash。
- フェーズ2（定義の外だし）は `HANDOFF-phase2.md` を参照。

## 2. 高速化（build 117〜121）
- 計測前提: 15万 QSO のログ、MariaDB 10.11。100k QSO では Status 全体が約 100 ms で、効果が大きいのは下記の項目のみ。
- インデックス `contestname_band` を追加（idempotent チェック、`cDB_MAIN_VER` は上げない）。
- 共通 Status（CommonStatus）: `GROUP BY band WITH ROLLUP` の1クエリ + プレフィックス1クエリ（旧: 97クエリ）。
- 静岡・山口・三重・QRP・ALL JA・Field Day: `band, srx_string, COUNT(*)` の1クエリ（`LoadBandSrx`）。ルールは Pascal に再実装。旧実装との差: 厳密な非ワイルドカードコード一致、同数マルチの順序。MWC は DISTINCT、NAC は GROUP BY。
- Rates: 1つのグループクエリ（RunSpRatio にも供給）。
- Status 更新の入口を `RunContestStatus` / `ContestStatusKind` に一本化。
- `tmrScoreTimer` は `FStatKey`（contest|DataGeneration）が不変かつ 30 秒未満ならスキップ。CSV の Mult Table 更新はスキップ内で実施。外部からの SQL 変更は 30 秒の安全網で反映。Save 後は tmrScore を 300 ms にして更新を速める。
- Band map の `RefreshContestWorked`: `TdmData.PrefetchContestWorked`（100コールごとに1クエリ、ContestDupeSql と同じキャッシュキー）。
- build 121: Save 時のカウンタを 1 秒遅延（`ReloadGridDeferred` / `FCountTimer` / `FCountDeferred`）、統計グリッドは表示中タブのみ（`ShowStatLazy` / `RunPendingStat`）、Save 経路の `Sleep(25)` 削除、`ClearGrayLineMapLine` は Grayline 表示中のみ、`TdmData.NoteQsoAdded` で RBN / Band map キャッシュを差分更新（編集・削除・インポートは従来どおり全消去）。
- 検証: build 119 と 9種のコンテストで画素一致、Band map の星が Contest チェックボックス 5状態で一致（SQL 235 → 4 文）、Save 後 約1秒で CSV 表 / Status / RUN-S&P / レート表示が更新。build 121 は カウント +1.1 s、統計クエリ 1+1、RBN マークは再起動後と一致。
- 実施しないと決定（AO「非推奨で整合」）: `ClearAll` の各リスト再構築の最小化、末尾 `Application.ProcessMessages` の削除。

## 3. ACAG Mult Table（build 122）
- Contest「Mult Table」窓にチェックボックス「ACAG」（既定 OFF、コンテストごとに状態保存）。タブ「ACAG」（地域 → 県 → 市郡区の表、Worked 緑 / Missing 橙、Worked only / Missing only）と「ACAG-Band」（左に地域・県ツリー、右に市区町村×バンドの W/M）。モックは AO 承認済み（artifact 2Kew8VNsQiatPaFMVGap8K）。
- 新ユニット: `uAcagMult.pas`（LCL 非依存のモデル・パーサ・集計・状態文字列）、`uAcagDb.pas`（`cqrlog_common.jarl_mult_master`、name_ja 付き、JARL の JCC/JCG/AJA リストを初回に Shift_JIS でインポート、URL 上書き `[ACAG] UrlJcc/UrlJcg/UrlAja` はテスト用）、`fAcagView.pas`（`TAcagView`、オーナードロー）。
- 配線: `fMultiCsvTable.pas`（`BuildAcagUi`、`ApplyAcagVisibility`、窓幅 980）、`fContest.pas`（`<KEY>_ACAG` を `[MultiCsv]` に保存）。
- Worked = CSV 行（他タブと同じ取得元、NR r / MSG r / Comment の共有フラグ）の候補コード一致。
- 旧 `dJARLMult` / `fACAGMultTree` は未使用のまま（lpi 対象外）。
- テスト: `tools/acag-tests/acagtests.pas` 80 件（先頭に実行方法あり）。Xvfb で再起動後の状態保持を含め GUI 確認、修正3ラウンド。

## 4. 未実施の候補（AO 判断待ち）
- C: フィルタ ON 時の全ビュー再オープン（0.41 s）と件数取得の改善。
- E: ContestDupe のメモ化、`InitInput` の無駄な `callsign=''` SELECT。
- F: 静的な `iota_list` / `qslmgr` 参照のキャッシュ。
- H: ALL JA / FD / 静岡 / 山口 / 三重 / QRP の「1クエリ」Status 共通枠（保守性）。
- I: メモリ集計 + Save ごとの差分更新（DB 負荷ほぼゼロ、整合性リスク大）。
- J: バックグラウンド集計スレッド（`NewThreadConnection` と UI 同期が必要）。
- 副産物で見つけた既知の問題: Contest の `FormKeyDown` に F キー自動リピートの抑止がない（New QSO には `LastFKey` あり）、赤い重複表示は Call の入力・Exit 時のみ再判定（QSY / モード変更では再判定しない）、ContestDupe が共有 `dmData.W` を閉じる。

## 5. 未検証
- AO の ARM / Wayland 機での実スポット、実 JARL サイトからのダウンロード（サンドボックスの HTTPS プロキシのためローカル HTTP サーバで確認）、実際の Save 経路と実コンテストデータ。

## 6. テスト手順（再現用）
- 環境: `service mariadb start; rm -f /tmp/.X99-lock; Xvfb :99 -screen 0 1400x900x24 &`。ビルドは `export PATH=/opt/lazarus:$PATH; cd src; lazbuild --ws=qt6 -B cqrlog.lpi`（ビルド後 `git checkout -- src/cqrlog.res`）。
- Band map は `bandmap.csv` の text 列（index 11）が「freq  call」で `[BandMap] Save=1`、時刻は現在値（Delphi 日付）が必要。
- Mult Table の CSV は Load CSV ダイアログにパスを入力して Return。Contest Save の前に「No keyer」モーダルの OK（801,424）が必要。
- `pkill -f` は使わない。テスト QSO は ID 指定で削除。
