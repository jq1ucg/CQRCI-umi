# CQRLOG 引き継ぎ（フェーズ2 仕上げ: builds 126〜134）

作成: 2026-12-07 / 対象: build 126〜134 `(143)2d`〜`(143)2l` / 完了時点 `main` = `dde64c1`（PR #114）
詳細な経緯は `git log --grep` と `HISTORY-archive.md`、STATUS は `CLAUDE.md`。ここは新セッション開始用の要点と環境情報のみ。

## 1. 現在の状態
- リポジトリ: `jq1ucg/CQRCI`（GitHub。旧名 pota-qsl-workflow ではない）。作業ブランチ `claude/contest-opt-4` は `main` と同一（`dde64c1`）、未マージの作業なし。
- 次のビルド: `cBUILD` 135 / 接尾辞 `2m`（`src/uVersion.pas`、`src/changelog.html`、CLAUDE.md の STATUS を同時に更新）。
- マージ履歴（アーカイブ規則「5 マージごとに STATUS を HISTORY-archive.md へ」）: #108〜#112 で整理済み。以後 #113、#114。**次の整理は #117（5 回目）のマージ後**。
- マージは AO の明示的な「マージせよ」のときだけ。マージは単独コマンドで実行（連結すると自動モード判定に拒否されたことがある）。

## 2. このセッションで完了したこと（すべて main）
| build | 内容 |
|---|---|
| 126〜129 (`2d`〜`2g`) | 両エディタの Help 画面、定義エディタ V0.2.0「Import UDC…」（N1MM+ UDC/SEC → INI + コード一覧）、[Points] の `Band.x` と `Rule.N.*`（条件付き得点、README に仕様） |
| 130 (`2h`) | Phase 2 高速化: コード一覧読込の O(n²) 解消（48 規則 Reload 8 秒超 → 約 35 ms）、`Order=file` を添字ソート、値→コード抽出のメモ化、`PointsForCode`、Mult Table の `MultGroupHit`、Reload の例外を黙殺しない |
| 131 (`2i`) | 定義エディタ V0.3.1: コードファイルのパース結果キャッシュ（validate 2.87 → 0.04 ms） |
| 132〜133 (`2j`,`2k`) | Mult Table の Band タブが `rows.groups` を使う（Area タブと同順）、グループ名セルに `header.groupBg` |
| 134 (`2l`) | 定義エディタ V0.3.2: Help 第 8 節「得点の指定（[Points]）と条件付きルール」 |
- テスト: `crtests` 153 件、定義エディタ self test 93 件、Mult Table は Xvfb で Area / Band タブを QSO 付きで確認済み。

## 3. 環境（この引き継ぎ作成時点の実測。新セッションでは再確認すること）
- コンテナは Linux x86_64 のクラウドサンドボックス。コンテナ再起動で `/tmp`、MariaDB、Xvfb、`share/` が消える（スクラッチパッドも消えうる）。
- ツール: `lazbuild` と `fpc` は **`/usr/bin`**（fpc 3.2.2、lazbuild 3.0）。以前のセッションで使った `/opt/lazarus` は **この環境には存在しない**。`export PATH=/opt/lazarus:$PATH` は不要（あっても無害）。
- ビルド確認済み: `cd src && lazbuild --ws=qt6 -B cqrlog.lpi` → エラー 0（約 33 秒、199197 行）。**ビルド後は必ず `git checkout -- src/cqrlog.res`**（`-B` で追跡ファイルが書き換わる）。警告数の目安は 51。
- 動作確認用: `Xvfb`、`xdotool`、`import`（ImageMagick）は `/usr/bin`、`mariadbd` は `/usr/sbin`。Node は `/opt/node22/bin/node`、Playwright は `$(npm root -g)`（= `/opt/node22/lib/node_modules`）、実行は `NODE_PATH=$(npm root -g) node script.js`。Chromium は `/opt/pw-browsers`。
- 再起動後の復旧: `service mariadb start; rm -f /tmp/.X99-lock; Xvfb :99 -screen 0 1400x900x24 &`（`DISPLAY=:99`）。足りないものがあれば `tools/setup-qt6-headless-devenv.sh`（冪等、root）。DB は `cqrlog001`（ログ）と `cqrlog_common`。テスト QSO は ID またはコールサイン指定で削除（`pkill -f` は使わず `pkill -x cqrlog`）。
- GitHub: **`gh` は使用可（`gh api` の REST のみ。GraphQL は拒否される。`gh pr` 系は不可）**。PR 作成は JSON を作って `gh api repos/jq1ucg/CQRCI/pulls --input file.json`、マージは `gh api -X PUT repos/jq1ucg/CQRCI/pulls/N/merge -f merge_method=squash`。MCP の `mcp__github__*` は使えない。
- ネットワーク許可: `n1mmwp.hamdocs.com` を環境に追加済み（UDC ドキュメント参照用。UDC ファイル本体の配布はログイン制）。
- **自動モードの安全判定が一時エラーを返すことがあり、`git reset --hard`、`gh api … merge`、複合コマンドが拒否されたことが複数回あった。** 対処: 同じコマンドを 1 回だけ再試行、複合コマンドは分割、繰り返さない。回避策で禁止操作を迂回しない（`rm` のワイルドカードは拒否されるので新しいディレクトリ名を使う）。
- ファイル作業の制約: ユーザーが開けるのはプライマリ作業ディレクトリ配下（`/home/user/cqrci` 配下）とスクラッチパッドのみ。

## 4. 開発フロー（CLAUDE.md が正）
1. 実装 → `lazbuild`（エラー 0）→ Xvfb / Playwright / `crtests` で確認 → `src/uVersion.pas`（cBUILD / cBUILD_SUFFIX）と `src/changelog.html`（新しい順、`(143)2m`…）更新。
2. `contests/` か `tools/*-editor.html` を変更したら **`python3 tools/gen-contest-defaults.py`**（リポジトリ直下）で `src/uContestRuleDefaults.pas` を再生成。
3. `git checkout -- src/cqrlog.res` → コミット（メッセージに build 番号・原因・結論。末尾に Co-Authored-By と Claude-Session 行）→ `git push origin claude/contest-opt-4`。
4. PR は「マージせよ」の指示時のみ作成し squash マージ。その後 `git fetch origin main && git reset --hard origin/main && git push --force-with-lease origin claude/contest-opt-4`。
5. 返答は日本語・簡潔・数値で。設計判断は表で提示して AO の選択を待つ。
- テストの実行（`crtests`）: `cd tools/contest-rule-tests && mkdir -p /tmp/crt && fpc -Mobjfpc -Sh -Fu../../src -FU/tmp/crt -FE/tmp/crt crtests.pas && /tmp/crt/crtests ../../contests`（153 passed が期待値）。定義エディタの self test は `contests/` の全ファイルを読み込んだページで `selfTest()`（93 passed）。
- Mult Table の GUI 確認手順: `~/.config/cqrlog/contests/` にテスト用 INI（`Match=`、`Layout=`）とレイアウト JSON を置き、`cqrlog001.cqrlog_main` に `contestname` 付きテスト QSO（remarks にコード）を入れて起動。確認後はテスト行とテスト用ファイルを必ず削除。

## 5. 未実施・未確認
- Mult Table のモード分割と直近獲得ハイライト（キーは読むが未適用）、Makefile への `contests/` と `tools/` のインストール、レイアウトの HTTP 配布。
- 静岡・山口・三重・QRP・MWC・NAC・SRAL の Status は従来どおりハードコード（定義ファイルへの移行は未着手）。
- Phase 1 の未実施候補 C, E, F, H, I, J（`HANDOFF-phase1.md` §4）。
- 実機（AO の Orange Pi 5 Pro、ARM / Wayland）と実コンテストデータでの確認は全て未検証。
- 保留中: CW Messages 上書き時の Qt Wayland SIGSEGV（`QT_QPA_PLATFORM=xcb` で回避。案 A/B/C/D は CLAUDE.md、AO の選択待ち）。
- 「built-in の定義を読み込まない」案は測定の結果、効果なしと提示済み（サンプル書き出し 1 ms、通常時 10 µs、Reload 0.64 ms、バイナリ増約 98 KB）。

## 6. AO の機械での反映（ao@orangepi5pro、~/src/CQRCI、Orange Pi 5 Pro / aarch64 / Armbian / LXQt Wayland labwc / Qt 6.10）
```bash
cd ~/src/CQRCI
git fetch origin main
git checkout main
git reset --hard origin/main      # ローカルの未 push 変更は消える
cd src
lazbuild --ws=qt6 -B cqrlog.lpi   # make ではなく lazbuild
git checkout -- cqrlog.res
strip cqrlog
sudo install cqrlog /usr/local/bin/cqrlog
```
- 作業ブランチを取るときは `git fetch origin claude/contest-opt-4` → `git checkout claude/contest-opt-4` → `git reset --hard origin/claude/contest-opt-4`（通常の `git pull` は使わない。force-push する）。
- 初回起動で `~/.config/cqrlog/contests/` にサンプルが作られる（既存ファイルは上書きしない）。Rules ダイアログからフォルダとエディタを開ける。
- AO の `main` が過去に分岐した（23 対 2 コミット）ことがある。頼まれずに触らない。
- 注意: AO がローカルで `git checkout -B claude/contest-opt-4 origin/main` 後に cherry-pick した実績がある（`/home/user/...` はサンドボックスのパスで AO の機械には無い。AO に渡すコマンドは `~/src/CQRCI` 基準で書く）。

## 7. 新セッション開始時の最初の確認
1. `git status -sb` と `git log --oneline | head -3`（`dde64c1` か、それ以降か）。`git fetch origin main claude/contest-opt-4`。
2. `which lazbuild fpc gh node`、必要なら MariaDB / Xvfb を起動、`lazbuild` が通ること。
3. CLAUDE.md の STATUS が build 134 / 次 135 になっていること。
