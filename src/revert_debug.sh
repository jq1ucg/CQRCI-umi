#!/bin/bash
set -euo pipefail
cd ~/src/CI/src

for f in fMain.pas fSearch.pas fContestFilter.pas; do
  if [ -f "$f.debugbak" ]; then
    cp "$f.debugbak" "$f"
    rm "$f.debugbak"
    echo "復元しました: $f"
  else
    echo "バックアップが見つかりません(既に復元済み?): $f"
  fi
done

echo "復元完了。デバッグ用ビルドから元のソースに戻りました。再ビルドしてください。"
