#!/bin/bash
set -euo pipefail
cd ~/src/CI/src

F="fMain.pas"
BAK="${F}.beforefix.bak"

if [ -f "$BAK" ]; then
  echo "既にバックアップがあります(再適用はスキップ): $BAK"
  exit 1
fi
cp "$F" "$BAK"
echo "バックアップ作成: $BAK"

python3 - << 'PY_EOF'
path = 'fMain.pas'
with open(path, 'r', encoding='utf-8') as f:
    content = f.read()

old = """    dmData.RefreshMainDatabase(idx);
    RefreshQSODXCCCount
  finally
    InRefresh := False;"""

new = """    dmData.RefreshMainDatabase(idx);
    // RefreshQSODXCCCount  // 2026-07-28 削除: RefreshMainDatabase内のReloadGridで既に実行済みのため重複だった
  finally
    InRefresh := False;"""

count = content.count(old)
if count == 0:
    print("エラー: 対象パターンが見つかりませんでした。ソースが想定と異なる可能性があります。手動確認してください。")
    raise SystemExit(1)
elif count > 1:
    print("エラー: パターンが複数箇所(" + str(count) + "箇所)にマッチしました。安全のため中止します。")
    raise SystemExit(1)

content = content.replace(old, new)
with open(path, 'w', encoding='utf-8') as f:
    f.write(content)
print("パッチ適用完了: acRefreshExecute内の重複RefreshQSODXCCCountをコメントアウトしました")
PY_EOF
