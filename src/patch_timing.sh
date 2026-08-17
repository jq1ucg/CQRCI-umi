#!/bin/bash
set -euo pipefail
cd ~/src/CI/src

F="fNewQSO.pas"
BAK="${F}.timingbak"

if [ -f "$BAK" ]; then
  echo "既にバックアップがあります(先にrevert_timing.shを実行してください): $BAK"
  exit 1
fi
cp "$F" "$BAK"
echo "バックアップ作成: $BAK"

python3 - << 'PY_EOF'
path = 'fNewQSO.pas'
with open(path, 'r', encoding='utf-8') as f:
    content = f.read()

# 開始位置: btnSaveClickの最初の実質行の直前
old_start = """procedure TfrmNewQSO.btnSaveClick(Sender: TObject);
var
  tmp    : Integer;
  myloc  : String;
  id     : LongInt = 0;
  Delete : Boolean = False;
  ShowMain : Boolean = False;
  date     : TDate;
  RxFreq   : Double = 0;
  key      : word = $24; //Home-key
begin
  ShowMain := (fEditQSO or fViewQSO) and (not fromNewQSO);"""

new_start = """procedure TfrmNewQSO.btnSaveClick(Sender: TObject);
var
  tmp    : Integer;
  myloc  : String;
  id     : LongInt = 0;
  Delete : Boolean = False;
  ShowMain : Boolean = False;
  date     : TDate;
  RxFreq   : Double = 0;
  key      : word = $24; //Home-key
begin
  Writeln('### TIMING [btnSaveClick START] ts=', FormatDateTime('hh:nn:ss.zzz', Now));
  ShowMain := (fEditQSO or fViewQSO) and (not fromNewQSO);"""

# 終了位置: procedure本体の最後、btnCancelClickの直前(元のend;を目印にする)
old_end = """  if AnyRemoteOn then
     frmNewQSO.SendToBack
    else
     begin
      if ShowMain and frmMain.Showing then
        begin
          frmMain.BringToFront;
          frmMain.BringToFront;
          frmMain.dbgrdMain.SetFocus
        end
        else
         Begin
          if cbOffline.Checked then edtDate.SetFocus
                               else ReturnToNewQSO;
         end;
     end;

end;

procedure TfrmNewQSO.btnCancelClick(Sender: TObject);"""

new_end = """  if AnyRemoteOn then
     frmNewQSO.SendToBack
    else
     begin
      if ShowMain and frmMain.Showing then
        begin
          frmMain.BringToFront;
          frmMain.BringToFront;
          frmMain.dbgrdMain.SetFocus
        end
        else
         Begin
          if cbOffline.Checked then edtDate.SetFocus
                               else ReturnToNewQSO;
         end;
     end;

  Writeln('### TIMING [btnSaveClick END] ts=', FormatDateTime('hh:nn:ss.zzz', Now));
end;

procedure TfrmNewQSO.btnCancelClick(Sender: TObject);"""

for old, new, label in [(old_start, new_start, 'START'), (old_end, new_end, 'END')]:
    count = content.count(old)
    if count != 1:
        print('エラー: ' + label + ' のパターンが ' + str(count) + ' 箇所にマッチしました。中止します。')
        raise SystemExit(1)
    content = content.replace(old, new)

with open(path, 'w', encoding='utf-8') as f:
    f.write(content)
print('パッチ適用完了: btnSaveClickの開始・終了にタイムスタンプを追加しました')
PY_EOF
