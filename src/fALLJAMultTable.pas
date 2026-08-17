unit fALLJAMultTable;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Grids, Graphics;

type

  { TfrmALLJAMultTable }

  TfrmALLJAMultTable = class(TForm)
    sgALLJAMult: TStringGrid;
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure sgALLJAMultDrawCell(Sender: TObject; aCol, aRow: Integer;
      aRect: TRect; aState: TGridDrawState);
  private
    { private declarations }
  public
    ColsPerBlock: Integer; // 【新機能】3分割レイアウトでの1ブロックあたりの列数(Multi列+バンド列)。fContest.pas側から設定
  end;

var
  frmALLJAMultTable: TfrmALLJAMultTable;

implementation

{$R *.lfm}

{ TfrmALLJAMultTable }

procedure TfrmALLJAMultTable.FormClose(Sender: TObject;
  var CloseAction: TCloseAction);
begin
  // フォームインスタンスは破棄せず隠すのみ(トグルボタン側のShowing判定と整合させる)
  CloseAction := caHide;
end;

// 【新機能】セル内容をカスタム描画: Multi(コード)列は右寄せ、ヘッダ行(バンド名+獲得数)は2行センタリング、
// それ以外(獲得マルチの●印)はセンタリング表示する
procedure TfrmALLJAMultTable.sgALLJAMultDrawCell(Sender: TObject; aCol,
  aRow: Integer; aRect: TRect; aState: TGridDrawState);
var
  s, l1, l2: String;
  p: Integer;
  isMultCol: Boolean;
begin
  s := sgALLJAMult.Cells[aCol, aRow];
  isMultCol := (ColsPerBlock > 0) and ((aCol mod ColsPerBlock) = 0);

  // 【新機能】Multi(コード)列を薄緑で着色
  if isMultCol then
    sgALLJAMult.Canvas.Brush.Color := $D9F2D9 // 薄い緑(BGR表記)
  else if gdFixed in aState then
    sgALLJAMult.Canvas.Brush.Color := clBtnFace
  else
    sgALLJAMult.Canvas.Brush.Color := clWindow;
  sgALLJAMult.Canvas.FillRect(aRect);

  if (aRow = 0) and (not isMultCol) and (Pos(#10, s) > 0) then
  begin
    // ヘッダ行(バンド名+獲得マルチ数)を2行センタリング表示
    p := Pos(#10, s);
    l1 := Copy(s, 1, p - 1);
    l2 := Copy(s, p + 1, Length(s));
    sgALLJAMult.Canvas.TextOut(aRect.Left + (aRect.Width - sgALLJAMult.Canvas.TextWidth(l1)) div 2,
      aRect.Top + 2, l1);
    sgALLJAMult.Canvas.TextOut(aRect.Left + (aRect.Width - sgALLJAMult.Canvas.TextWidth(l2)) div 2,
      aRect.Top + 2 + sgALLJAMult.Canvas.TextHeight(l1), l2)
  end
  else if isMultCol then
    // Multi(コード)列は右寄せ
    sgALLJAMult.Canvas.TextOut(aRect.Right - sgALLJAMult.Canvas.TextWidth(s) - 4,
      aRect.Top + (aRect.Height - sgALLJAMult.Canvas.TextHeight(s)) div 2, s)
  else
    // 獲得マルチの●印等はセンタリング
    sgALLJAMult.Canvas.TextOut(aRect.Left + (aRect.Width - sgALLJAMult.Canvas.TextWidth(s)) div 2,
      aRect.Top + (aRect.Height - sgALLJAMult.Canvas.TextHeight(s)) div 2, s);

  if gdFocused in aState then
    sgALLJAMult.Canvas.DrawFocusRect(aRect)
end;

end.

