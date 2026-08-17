#!/bin/bash
set -euo pipefail
cd ~/src/CI/src

for f in fMain.pas fSearch.pas fContestFilter.pas; do
  if [ ! -f "$f.debugbak" ]; then
    cp "$f" "$f.debugbak"
    echo "バックアップ作成: $f.debugbak"
  else
    echo "既にバックアップあり(再適用はスキップ): $f.debugbak"
    continue
  fi
done

python3 - << 'PY_EOF'
def patch_target(path, tag):
    with open(path, 'r', encoding='utf-8') as f:
        lines = f.readlines()
    out = []
    count = 0
    for line in lines:
        stripped = line.strip()
        # 呼び出し行のみ対象: RefreshQSODXCCCountを含み、宣言/実装ヘッダ(procedureを含む行)は除外
        if 'RefreshQSODXCCCount' in line and 'procedure' not in line:
            indent = line[:len(line) - len(line.lstrip())]
            out.append(
                indent
                + "Writeln('### DEBUG [" + tag + "] RefreshQSODXCCCount call, ts=', "
                + "FormatDateTime('hh:nn:ss.zzz', Now));\n"
            )
            count += 1
        out.append(line)
    with open(path, 'w', encoding='utf-8') as f:
        f.writelines(out)
    print(path + ': ' + str(count) + ' marker(s) inserted')

patch_target('fMain.pas', 'fMain')
patch_target('fSearch.pas', 'fSearch')
patch_target('fContestFilter.pas', 'fContestFilter')
PY_EOF

echo ""
echo "パッチ適用完了。Lazarusでリビルドしてください。"
