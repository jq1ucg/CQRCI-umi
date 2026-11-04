# テスト用 DB (サンドボックス用 / 合成データのみ)

`cqrlog_testdb.sql.gz` = MariaDB の `cqrlog_common` + `cqrlog001` + `cqrlog002` のダンプ (約 100 KB)。
GUI テスト (Xvfb) 用の基準状態で、実在の QSO やパスワードは入っていない。

## 内容 (基準状態 = 2026-11-04 ビルド73 時点)
- `cqrlog_common`: 設定、バンド、DXCC 参照 (`dxcc_ref` 403 行) など。`log_list` に Log 001 / Log 002。
- `cqrlog001`: テスト QSO 57 件 (JA7DNO、JE6DND、DL1AA、PY2BB など)、`db_version` = 22、`stop_trigs` = 1 (**トリガーなし**)、`log_changes` 空、`upload_status` の `id_log_changes` は全て NULL。
- `cqrlog_config` の行: `[Station]` に `Call=JQ1TST` だけ。
- `cqrlog002`: 空のログ (QSO 0 件)。

## 復元
```
service mariadb start
# DB ユーザーは tools/setup-qt6-headless-devenv.sh が作る (cqrlog / cqrlog, ALL PRIVILEGES)
zcat tools/testdb/cqrlog_testdb.sql.gz | mysql          # 同名の DB は上書きされる
```
復元後、`src/cqrlog` を起動して Connect (602,299) → Open log (933,397)。

## オンラインログ送信 (Club Log など) をテストするとき
1. `update cqrlog001.db_version set stop_trigs=0;` のあと `./cqrlog --fixtriggers` を 1 回起動 (トリガー `cqrlog_main_ai/_bu/_bd` が作られ「Triggers recreated」が出るので OK を押す)。
2. 設定は DB の行 `cqrlog001.cqrlog_config.config_file` を書き換える (真偽値は 1/0)。
   例 (REST モード、モック向け):
   `[Station]\nCall=JQ1TST\n[OnlineLog]\nClUP=1\nClUpOnline=1\nClRest=1\nClToken=cl_good\nClUserName=jq1tst\nClRestUrl=http://127.0.0.1:8765/api/v1\n`
3. モック: `python3 tools/mock_clublog_rest.py 8765 &` (clublog.org には接続しない。受けた要求は `/tmp/clrest_requests.log`)。

## 基準状態に戻す
```
update cqrlog001.db_version set stop_trigs=1;
drop trigger if exists cqrlog001.cqrlog_main_ai;
drop trigger if exists cqrlog001.cqrlog_main_bu;
drop trigger if exists cqrlog001.cqrlog_main_bd;
delete from cqrlog001.log_changes;
```
追加したテスト QSO は `cqrlog_main` から ID 指定で消す (LIKE での一括削除はしない: 元からある行を消した事故がある)。
手っ取り早いのは、上の復元コマンドでダンプを入れ直すこと。

## ダンプの作り直し
```
mysqldump --databases cqrlog_common cqrlog001 cqrlog002 --single-transaction --routines --triggers \
  --default-character-set=utf8mb4 --skip-comments | gzip -9 > tools/testdb/cqrlog_testdb.sql.gz
```
