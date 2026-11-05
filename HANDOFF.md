# 引き継ぎリスト (2026-11-05 / ビルド79 まで main にマージ済み)

orangepi5pro (`~/src/CQRCI`) の Claude Code が続きの作業をするための最新の状態です。2 節より下は 2026-11-04 時点の旧版で、経緯として残しています。詳しい記録はリポジトリの `CLAUDE.md`（STATUS SNAPSHOT と各節）にあります。

## A. 現在の状態
- `main` = ビルド 79 `(143)zzzc`（作業ブランチ `claude/project-thread-8gvkqf` を squash マージ）。作業ブランチを `main` に合わせる処理は、AO の「実行せよ」を待っています。
- New QSO のステータスバーに `#79/zzzc Build:79` と出れば最新です。

## B. Club Log 関係の PR (#64〜#67) の要点
- **#64 ビルド 74 `(143)zzx`**: Club Log REST API モード（Preferences > Online log upload > ClubLog の「Use REST API (token)」）。`src/uClubLogRest.pas`。qsoid は log DB の `clublog_qsoid` 表に保存し、削除や呼出符号の変更に使います。
- **#65 ビルド 75 `(143)zzy`**: High-RealtimeUpload（メニュー Online log > ClubLog (LiveStream)）。ステータスバーの `HIGH unsent:n ok/total`。毎分 50 件までの送信間隔の制御。リアルタイム送信の高速化。
- **#66 ビルド 76 `(143)zzz`**: `HIGH unsent:n n/n` が減らない不具合の修正と、監査 19 項目（TLS 検証、停止処理、ログ切替など）の修正。
- **#67 ビルド 77〜78 `(143)zzza`/`zzzb`**:
  - オンラインログを有効にするときは、先にアップロードを止めてから古い変更を消します。
  - 記録の失敗はすべての経路で表示します。
  - Preferences の ClubLog に「Verify TLS」(`[OnlineLog] ClRestVerifyTls`、既定 1) を追加しました。
  - レビューの 10 件 (H1〜L5) を修正しました。内容は `CLAUDE.md` の Build 78 の行と `/mnt/project-files/review/build76-77-review.md` にあります。

- **ビルド 79 `(143)zzzc`**:
  - 本物の clublog.org が REST の `DELETE /api/v1/qso/<qsoid>` に nginx の `405 Not Allowed` を返し、キューが止まって `HIGH unsent:2` が続きました。削除は `POST /qso/deletions {"qsoids":[id]}` で送るように変えました（1 件でも同じ）。
  - 400/405/410/501 で削除を断られたら、その QSO は「clublog.org で手で削除してください (qsoid n)」と表示して送信を続けます。止まり続けることはありません。
  - A: モードの変更も、呼出符号・日時・バンドの変更と同じく「旧 QSO を消してから送る」対象にしました。
  - B: Preferences の Ignore（Edit など）で送らなかった変更は、そのことをはっきり表示します。
  - D: Mode 欄が空のままでは保存できません（"You must enter a mode!"）。
  - 軽微 a: qsoid 不明のメッセージに mode を入れました。
  - 軽微 b: モードのない Band map スポットは、周波数のバンドプランからモードを決めます（LSB/USB は SSB にします）。
  - 軽微 c: Contest 画面で保存が拒否されたときは、送信番号を進めず、入力も消しません。
  - AO の編集が送られていなかった原因は、Preferences の ClubLog「Ignore: Edit」にチェックが入っていた (`ignorelog`=8) ことでした。

### upload_status が空になる問題 (ビルド 76) の背景
- 送信済みの位置は `upload_status`（サービスごとに 1 行、`id_log_changes`）に記録します。
- AO の cqrlog001 ではこの表が空でした。そのため「送信済み」の UPDATE が 0 行になり、毎回全件を送り直していました。カウンタは `n/n` のまま減りませんでした。
- 対策として `dLogUpload.EnsureUploadStatusRow` を追加しました。記録の前に毎回、行がなければ作ります。`EnableOnlineLogSupport`（古い変更の削除）と `TruncateTables` も行を書き直します。

## C. ビルドと更新の手順 (orangepi5pro)
```
cd ~/src/CQRCI
git fetch origin
git checkout main
git reset --hard origin/main     # ブランチは force-push されることがあるので git pull は使わない
cd src && lazbuild --ws=qt6 -B cqrlog.lpi
git checkout -- cqrlog.res; rm -f cqrlog.reslst   # ビルドで書き換わる生成物を元に戻す
```
- 期待される結果は 0 エラー、警告 38 件です。
- 作業ブランチを使う場合は `git checkout <branch>` と `git reset --hard origin/<branch>` を使います。

## D. テストの実行方法
- 単体テストは `tools/clublog-tests/` にあります。
  - `clrtests.pas`: 179 項目。
  - `clrabort.pas`: 10 項目、中止処理。
  - ビルドと実行のコマンド、モックの起動方法（ポート 8765〜8770、TLS 用の証明書）は各ファイルの先頭に書いてあります。
  - 例: `mkdir -p /tmp/clrt; cd tools/clublog-tests; fpc -Fu../../src -Fu../../src/synapse -FU/tmp/clrt -FE/tmp/clrt clrtests.pas; python3 ../mock_clublog_rest.py 8765 & /tmp/clrt/clrtests 8765`（モック 1 つの場合）。
- REST のモックは `tools/mock_clublog_rest.py` です。
  - 制御ファイルの場所は環境変数 `CLREST_CTL` で指定します（応答の種類、遅延、停止など。使い方はファイルの先頭）。
  - 受けた要求は `requests.log` に記録されます。
  - `CLREST_TLS_CERT`/`CLREST_TLS_KEY` を指定すると https で動きます。
- 旧経路 (realtime.php / putlogs.php / delete.php) の確認には、使い捨ての小さな HTTP モックを使いました（リポジトリには入っていません）。
  - 中身は、要求を記録して 200 を返し、遅延を設定できるだけのものです。
  - Preferences の ClubLog の 3 つの URL を `http://127.0.0.1:<port>/realtime.php` などに向けて使います。
- 記録の失敗を起こすには、次のトリガーを付けます。終わったら必ず `drop trigger` してください。
  `create trigger cqrlog001.t_markfail before update on cqrlog001.upload_status for each row signal sqlstate '45000' set message_text='TEST mark fail'`
- 設定はアプリの起動中に DB の行 `cqrlog001.cqrlog_config.config_file` で書き換えます。ログを開くときにこの行がファイルを上書きするためです。真偽値は 1/0 で書きます。
- テスト用 DB は `tools/testdb/` です（6 節）。

## E. 未修正の項目 (分かっていて残しているもの)
- OpenSSL 3 では synapse が証明書情報（`SSL_get_peer_certificate`）を取れません。AO の指示により、同梱ライブラリ側の対応に任せています。
- 旧経路 (realtime.php など) は TLS 証明書を検証しません。REST を使えば検証されます。
- ADIF インポートが失敗しても、インポート画面に「Complete!」と表示されます。見た目だけの問題です。
- 停止がタイムアウトしたとき（ログ切替や有効化で 35 s を超えた場合）、送信中だった 1 件が次の実行でもう一度送られることがあります。Club Log 側では重複として扱われ、データは失われません。

- 旧経路 (realtime.php) で delete.php が「QSO details not matched」を返すと、その実行は止まり、毎回同じところで止まります。ビルド 79 からはモードだけの変更でもここを通ります。
- バンドプランの DATA 区間にあるモードなしスポットは `RTTY` になります。PKTUSB のようなリグ側のモード名は使いません。
- Contest 画面で S&P を外していると、F4（TU）は保存の前に送られます。保存が拒否されても送出済みで、もう一度保存すると F4 がもう一度送られます。
- スポットからリグへのモード設定: `NewQSOFromSpot` はリグに周波数を kHz で渡したまま `GetModeFromFreq`（MHz を期待）を呼ぶので、リグのモードはスポットに合わせて変わりません。以前からの動作です。

## F. 未確認の項目
- 本物の clublog.org での動作（応答の形、keep-alive、TLS、送信間隔の制限）。ここまでの確認はすべてモックです。
- 本物の clublog.org が `POST /qso/deletions` にどう答えるか（ビルド 79 の削除方法）。404 や HTML が返ると、断念するコードの一覧 (400/405/410/501) に入っていないので、また止まります。
- ARM 実機 (orangepi5pro) での動作と時間。
- Wayland（labwc）上での動作。

## G. AO の作業ルール
- 返答は日本語で、短く書きます。
- コードや設定の変更、push、PR の作成は、事前に確認を取ります。
- マージは「マージせよ」という明示の指示があったときだけ行います。マージ後に作業ブランチを main に合わせる処理も、AO の承認を得てから行います。
- 設計上の選択肢は、日本語の表で示して AO に選んでもらいます。
- テスト環境の注意点:
  - `pkill -f cqrlog` は使わず、`pkill -x cqrlog` を使います。
  - モックはポートから PID を調べて kill します。
  - テストデータは id を指定して消します。

---

# (旧版) 引き継ぎリスト (2026-11-04 / ビルド73 の次の作業: Club Log REST API モード)

## 0. 状態
- リポジトリ: `jq1ucg/CQRCI`、作業ブランチ `claude/cqrlog-improved-devel-sync-3jikux`
- `main` = `da9fdde` (ビルド73、PR #63 マージ済み)
- ブランチ先頭 = `259672d` **WIP: Club Log REST API upload mode** (push 済み、作業ツリーはクリーン)
- テスト用 DB は `tools/testdb/` にある (6 節)。
- ビルド番号は未更新 (次は 74 `(143)zzx`)。changelog.html と CLAUDE.md も未更新。
- **このブランチには別セッションも push している** (`eab4e69`)。push が拒否されたら `git fetch` して `git rebase origin/<branch>` してから push する (force は使わない)。
- PR は未作成。ユーザーが「マージ」と言うまで作らない。

## 1. ユーザーの依頼
「最新のAPIを利用するモードを追加せよ」(Club Log のリアルタイムアップロードを REST API で行うモード)

根拠の資料 (ユーザーが PDF で提示。`pdftotext -layout` で読める):
- REST API ページ: `/root/.claude/uploads/b39b81e5-9190-5a19-8e3f-1d7c441b9232/9d58c86b-Club_Log__How_To_Upload_QSOs_In_Real-Time2.pdf`
- 旧 API ページ: `/root/.claude/uploads/b39b81e5-9190-5a19-8e3f-1d7c441b9232/536f05d1-Club_Log__How_To_Upload_QSOs_In_Real-Time.pdf`

要点:
- 旧 API (`realtime.php`) は新規プロジェクトでは使えない。
- 新 API: `POST https://clublog.org/api/v1/qso`、JSON、`Authorization: Bearer cl_...`
  - 本文 `{"call":"<自局>","adif":"<ADIF 1 件>"}` (`dxcall`/`datetime`/`band`/`mode` でも可)
  - 一括: `POST /api/v1/qso/batch` に `{"qsos":[...]}`。1〜100 件で、リクエスト 1 回と数える。
  - 応答: 201 `created` (qsoid 付き)、200 `duplicate`/`updated`、422 は拒否 (message を読む)。テストモードのトークンは qsoid が null。

## 2. 実装内容 (コミット `259672d`)
| ファイル | 内容 |
|---|---|
| `src/uClubLogRest.pas` (新規) | JSON 本文の生成、応答の分類 (`crkOk`/`crkRejected`/`crkAuth`/`crkLimit`/`crkServer`/`crkOther`)、バッチ応答の読み取り、Synapse による POST (Bearer ヘッダ付き) |
| `src/fLogUploadStatus.pas` | `TUploadThread.ClubLogRestUpload`。ini `ClRest=1` かつ ClubLog のときだけ、従来処理の前で分岐する。 |
| `src/dLogUpload.pas` | `CheckUserUploadSettings`: REST のときはコールサインとトークンだけを必須にする。 |
| `src/fPreferences.pas/.lfm` | ClubLog グループに `chkClRest` (Use REST API (token)) と `edtClToken` を追加。グループ高さ 218→254。REST のときは E メール、パスワード、URL 3 つを無効にする。「Show Pwd」はトークンも対象。 |
| `src/fNewQSO.pas` | 「未設定」ダイアログと LiveStream メニューの未送信確認ダイアログの文言を REST 向けに調整 |
| `src/cqrlog.lpi` | Unit130 として登録 (Units Count 131) |
| `tools/mock_clublog_rest.py` | ローカルのモック (clublog.org には接続しない) |
| `tools/clublog-tests/clrtests.pas` | 37 件のテスト |

ini キー (`[OnlineLog]`): `ClRest` (1/0)、`ClToken`、`ClRestUrl` (ini のみ、既定 `https://clublog.org/api/v1`)

動作:
- 未送信 1 件 → 単発 `POST /qso`。2 件以上 → `/qso/batch` (100 件ごと、間隔 1 秒)。
- `duplicate` は成功扱い。
- 拒否 (`rejected`/422) は理由を表示して送信済みにし、後続は止めない。
- 401/403 → そのトークンでは以後送信しない (トークンを変えると再開)。
- 429 / 5xx / 通信失敗 → 中断し、未送信のまま残す。
- バッチ応答が読めない → 1 件ずつ送り直す。
- 件ごとに `MarkOneAsUploaded` で進捗を記録する。
- **DELETE は未対応**: メッセージを出して送信済み扱いにする。
- UPDATE は新しい ADIF を再送する。コール/日時/バンドが変わった場合は「古い QSO は手で削除」と警告する。

## 3. 検証済み (ビルド 0 エラー / 38 警告)
- ユニットテスト 37/37:
  ```
  mkdir -p /tmp/clrt; cd tools/clublog-tests
  fpc -Fu../../src -Fu../../src/synapse -FU/tmp/clrt -FE/tmp/clrt clrtests.pas
  python3 ../mock_clublog_rest.py 8765 &
  /tmp/clrt/clrtests 8765
  ```
- GUI (Xvfb + モック):
  - 保存 1 件 → Bearer ヘッダと自局コール付きの `POST /api/v1/qso` が 1 回だけ飛ぶ。
  - リアルタイム OFF で 4 件保存し、ON にして 1 件保存 → バッチ 1 回に 5 件。拒否の `BADQSO` は理由付きで表示され、続行する。
  - 未送信 231 件 → 100 / 100 / 31 の 3 回で全件送信済み。

## 3b. 2026-11-04 (2 回目のセッション) の結果
- 4 節の 1〜3 (GUI 確認) はすべて期待どおり: 403 で 2 回目の POST なし・Preferences でトークン変更すると再開 / 429・503 は中断して未送信のまま / バッチ応答が読めないと 1 件ずつ送り直し / テストトークン (qsoid null) は成功扱い / 旧モード (`ClRest=0`) は realtime.php に multipart で送信 / Preferences の ClubLog グループは HRDLog と重ならない。
- ユーザーの選択で **削除と Retry-After を実装** (5 節の課題を解消):
  - qsoid は新しい表 `clublog_qsoid` (`id_cqrlog_main` 主キー、`qsoid`、`saved`) に保存。アップロード時に `create table if not exists` で作る (db_version、cqrlog_main、トリガー、ビューは変更なし)。201/200 の応答に qsoid があれば保存。
  - DELETE: qsoid が分かれば 1 件は `DELETE /qso/<id>`、2 件以上は `POST /qso/deletions` (100 件ごと)。`deleted`/`not_found`(404) は完了扱いで表の行を消す。応答が読めなければ 1 件ずつ。qsoid が無い QSO (REST 以前に送ったもの) は従来どおり「手で削除」と表示。
  - コール/日時/バンドが変わった UPDATE: qsoid があれば古い QSO を先に削除してから再送。
  - 429: `Retry-After` ヘッダ (無ければ `error.details.retry_after`、それも無ければ 60 秒) が過ぎるまで送らない。5xx は 60 秒送らない (メモリ上の待ち時刻 `GClRestWaitUntil`)。
  - ユニットテスト 66/66。モックに DELETE / deletions / 429 の Retry-After を追加 (`/tmp/clrest_retry_after`、`/tmp/clrest_del_mode`)。GUI でも上記をすべて確認。
- 環境の注意: git 版 Hamlib は /usr/local/bin に入るので `/usr/bin/rigctld` へリンクする。初回起動の SQL ウィザードは「local machine's SQL server」。`share/cqrlog` と `~/.config/cqrlog/ctyfiles` へのコピーが要る (setup スクリプトの 5 節)。`pkill -f mock...` は自分のシェルも殺すので使わない。

### 3b 追補 (レビュー後の補強)
- qsoid は URL パスに入るため、数字だけ (1〜20 桁) を受け付ける `ClRestValidQsoId` を追加。`ClQsoIdSave` は不正な値を保存せず、`ClQsoIdGet` は不正な値を「不明」として返す。
- `TdmData.TruncateTables` (ログ全消去。`id_store` も TRUNCATE するので id が 1 から振り直される) は `clublog_qsoid` を drop する。そのまま残すと、再利用された id の別 QSO が古い qsoid を持ち、誤って Club Log の別 QSO を削除しうる。判断: ADIF インポート (`PrepareImport`/重複削除は id を保持、削除された行の id は再利用されない)、`EnableOnlineLogSupport(RemoveOldChanges)` と `MarkAsUploaded` (log_changes だけ消す) は cqrlog_main の id に触れないので対象外。
- モックのテストトークン (`cl_test`) はバッチでも qsoid を返さないようにした (実サーバーの仕様どおり)。
- GUI 確認 (モック): INSERT→DELETE を同じ未送信分で処理 (POST, DELETE, POST の順、表に残らない) / 101 件の削除は deletions 100 件 + 単発 DELETE 1 件 / 削除経路の 403 は 1 回だけで止まり、同じトークンでは再送しない / 429 (Retry-After 25 秒) は待ち時間中は何も送らず、過ぎると再送 / 503 は 60 秒待つ / qsoid あり・なしが混ざった削除は順序どおりで upload_status が最大値まで進む / テストトークンで送った QSO の削除は「qsoid 不明」と表示して進む / コール変更の UPDATE は古い QSO を先に削除してから送る。
- 未確認: `TruncateTables` の drop (コードのみ、GUI の「ログ全消去」は未実行)、実際の Club Log サーバー。

## 4. 未確認 (次にやること)
1. 403 トークン、429、503、バッチ応答不能 (1 件ずつ送り直し)、テストモードのトークン (qsoid が null) の GUI 確認
   - 同じトークンで 2 回目の POST が出ないこと、トークンを変えると再開すること。
2. 旧モード (`ClRest=0`) が壊れていないことの確認 (モックの `realtime.php` に 1 回送る)
3. Preferences の見た目の確認 (ClubLog グループを 254 px に伸ばした影響。HRDLog グループとの重なり、ページのスクロール)
4. 仕上げ: `uVersion.pas` を 74 `(143)zzx` にし、changelog.html と CLAUDE.md を更新してコミット・push
5. 2 つの PDF の要点を CLAUDE.md の「ClubLog Live Stream menu」節に追記する。

## 5. 仕様上の未解決事項
**更新 (別セッションの `eab4e69`)**: 別のセッション (`session_01Q1cpdqzPMJG3b8rdHqYaWM`) が、Club Log のナレッジベース (REST API の「for LLMs」ページ) で次を確認し、`src/uClubLogRest.pas` の冒頭コメントと `FillFromObject` に反映しました。
- 401 = トークンが無い/無効/失効。403 = コールサインがアカウントに属していない (またはテストモードのヘッダの誤用)。どちらも**停止**して再試行しない。404 = 不明なパスまたは qsoid。422 = 拒否。
- 429 = 割り当て超過 (**1 分あたり 60 リクエスト、UTC 1 日あたり 1000 リクエスト**)。`Retry-After` 秒待つ。
- エラー本文は `{"error":{"code","message","details"}}` (`eab4e69` で読み取りを追加)。
- バッチ応答 = 200 + `{"results":[...]}` (1 件ごとに 1 エントリ)。テストモードのトークンは `status` が `created` で `qsoid` が null。
- 書き込みで 5xx が返ったら、すぐには再送しない。
- **削除**: `DELETE <base>/qso/{qsoid}`、または `POST <base>/qso/deletions` に `{"qsoids":[...]}` (1〜100 件)。201 の応答に入る qsoid が唯一の識別子で、CQRLOG はまだ保存していない。

このため、前の版の「推測で実装している点」は解消しました。残る課題は次のとおりです。
- **削除の実装**: qsoid を保存する場所 (`id_store` に列を足すなど) の設計が要ります。実装するか、削除未対応のままにするかは、ユーザーに確認してください。
- **429 の `Retry-After` に従った待ち時間**: 現状は 429 で中断し、次の保存で再試行するだけです。待ち時間は使っていません。
- **5xx のあとはすぐ再送しない**: 現状は中断のみで、次の保存で再送します。間隔の制御はありません。
- 旧 API の注意点 (REST とは無関係で現状は未対応): 403 が来たら即停止しないと IP がブロックされる / パスワードにはアプリケーションパスワードを使う / Content-Type は `application/x-www-form-urlencoded` (現行は multipart)。対応するかはユーザーに確認する。

## 6. テスト用 DB (リポジトリに入れた)
- `tools/testdb/cqrlog_testdb.sql.gz` (基準状態のダンプ) と `tools/testdb/README.md` (復元手順、REST テスト用の設定例、基準状態への戻し方)。
- ダンプの中身は合成データのみです (QSO 57 件、トリガーなし、`log_changes` 空)。パスワードやトークンは入っていません。
- このセッションでは、REST テストで増やしたデータ (テスト QSO 8 件、`log_changes`、トリガー) を消して基準状態に戻し、その状態をダンプしました。ダンプは別名の DB に復元して確認済みです (57 QSO、24 テーブル)。
- 復元: `zcat tools/testdb/cqrlog_testdb.sql.gz | mysql` (DB ユーザーは `tools/setup-qt6-headless-devenv.sh` が作る)。
- 残りの後始末: モックを動かしたら PID を `ss -ltnp | grep :8765` で調べて kill (`pkill -f` は使わない)。`cqrlog` は `pkill -x cqrlog`。`/tmp/clrest_*` はテスト用の一時ファイル。

## 7. テスト手順メモ
- 起動直後 (クリック位置): Connect (602,299) → Open log (933,397)。その後 `xdotool windowmove 0 0 windowsize 1000 620`。
- 保存: Call 欄 (73,183) にコールを入力して Return。保存後、約 0.5 秒で自動送信が始まる。
- メニュー: Online log (240,28) → ClubLog (LiveStream) (300,97) → 1 番目の項目 (520,97)。確認ダイアログの Yes (913,465)。
- 状態ウィンドウ (Status of log upload) は `windowsize` で広げると全文が読める。
- 設定は DB の行 `cqrlog001.cqrlog_config.config_file` で書き換える。真偽値は 1/0。
- モックは受けた要求を `/tmp/clrest_requests.log` に 1 行ずつ記録する。
- ビルド: `cd src && lazbuild --ws=qt6 -B cqrlog.lpi` のあと `git checkout -- cqrlog.res; rm -f cqrlog.reslst`
- MariaDB と Xvfb が止まっていたら: `service mariadb start; rm -f /tmp/.X99-lock; Xvfb :99 -screen 0 1600x900x24 &`、続けて `openbox`

## 8. 保留中の既存論点 (CLAUDE.md の STATUS SNAPSHOT どおり、今回は触れていない)
- Wayland の CW Messages クラッシュ
- コンテスト画面のステータス更新遅延
- upstream の見送りコミット
- ok2cqr の取り込み候補
