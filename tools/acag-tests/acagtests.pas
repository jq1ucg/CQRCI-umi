program acagtests;
{ Unit tests of uAcagMult.  Usage: acagtests <jcc.txt> <jcg.txt> <ku.txt>  (UTF-8 converted JARL lists)
  fpc -Fu../../src -FU/tmp/acagt -FE/tmp/acagt acagtests.pas }
{$mode objfpc}{$H+}
uses Classes, SysUtils, uAcagMult;
var
  fails, total: Integer;
procedure Chk(const Name: String; Ok: Boolean);
begin
  Inc(total);
  if not Ok then begin Inc(fails); WriteLn('FAIL: ', Name) end;
end;
function Rd(const f: String): String;
var L: TStringList;
begin
  L := TStringList.Create;
  try L.LoadFromFile(f); Result := L.Text finally L.Free end;
end;
var
  A: TAcagItems;
  M: TAcagModel;
  code, roma, nm: String;
  ab: Boolean;
  C: TStringList;
  t, w, i, p: Integer;
  S: String;
begin
  fails := 0; total := 0;
  Chk('line city', AcagParseLine('  0101    Sapporo             札幌', 4, code, roma, nm, ab) and (code = '0101') and (roma = 'Sapporo') and (nm = '札幌') and not ab);
  Chk('line abolished', AcagParseLine('* 0132    Kameda              亀田      "Nov. 30,1973"', 4, code, roma, nm, ab) and ab and (nm = '亀田'));
  Chk('line wrong len', not AcagParseLine('  01001   Akan   阿寒', 4, code, roma, nm, ab));
  Chk('line gun', AcagParseLine('  01006   Abuta(Shiribeshi)   虻田(後志)', 5, code, roma, nm, ab) and (code = '01006') and (nm = '虻田(後志)'));
  Chk('line sub-municipality ignored', not AcagParseLine('          Ozoracho            大空町', 5, code, roma, nm, ab));
  Chk('line ku', AcagParseLine('010101  Chuo            中央', 6, code, roma, nm, ab) and (code = '010101'));
  Chk('line header', not AcagParseLine('  No.     市名(ﾛｰﾏ字)       市名(漢字)  消滅日', 4, code, roma, nm, ab));
  SetLength(A, 0);
  if ParamCount >= 3 then
  begin
    AcagParseList(Rd(ParamStr(1)), akCity, 4, A);
    Chk('JCC count', (Length(A) > 780) and (Length(A) < 830));
    WriteLn('JCC active: ', Length(A));
    i := Length(A);
    AcagParseList(Rd(ParamStr(2)), akGun, 5, A);
    WriteLn('JCG active: ', Length(A) - i);
    Chk('JCG count', (Length(A) - i > 350) and (Length(A) - i < 400));
    i := Length(A);
    AcagParseList(Rd(ParamStr(3)), akAja, 6, A);
    WriteLn('AJA active: ', Length(A) - i);
    Chk('AJA count', Length(A) - i > 150);
  end;
  M := TAcagModel.Create;
  C := TStringList.Create;
  try
    M.SetItems(A);
    Chk('name city', (A[M.FindCode('0101')].Name = '札幌市'));
    Chk('name gun', (A[M.FindCode('01001')].Name = '阿寒郡'));
    Chk('name Tokyo ward', (A[M.FindCode('100101')].Name = '千代田区'));
    Chk('name ku', (A[M.FindCode('010101')].Name = '札幌市中央区'));
    Chk('Tokyo items', M.FindCode('1002') >= 0);
    Chk('no abolished', M.FindCode('0132') < 0);
    AcagCandidates('591002A', C);
    Chk('cand 591001A', (C.IndexOf('1002') >= 0) and (C.IndexOf('591002A') = 0));
    AcagCandidates('599 01001 H', C);
    Chk('cand 599 gun', C.IndexOf('01001') >= 0);
    M.MarkToken('1002A', '40M');
    M.MarkToken('591002H', '20M');
    M.MarkToken('100101', '20M');
    M.MarkToken('5901001H', '20M');
    M.MarkToken('zzz', '20M');
    Chk('worked city 40+20', M.IsWorkedOn(M.FindCode('1002'), '40M') and M.IsWorkedOn(M.FindCode('1002'), '20M'));
    Chk('Tokyo ward 6 digit', M.IsWorkedOn(M.FindCode('100101'), '20M'));
    Chk('worked gun', M.IsWorkedOn(M.FindCode('01001'), '20M'));
    M.PrefCounts(10, t, w);
    Chk('pref counts Tokyo', (t = 54) and (w = 2));
    M.PrefCounts(1, t, w);
    Chk('pref counts Hokkaido worked 1', w = 1);
    M.AreaCounts(1, t, w);
    Chk('area 1 worked 2', w = 2);
    M.AllCounts(t, w);
    Chk('all worked 3', w = 3);
    Chk('pref band worked', (M.PrefBandWorked(10, '40M') = 1) and (M.PrefBandWorked(10, '80M') = 0));
    Chk('area prefs 1', Length(M.AreaPrefs(1)) = 8);
    Chk('area 8 has Hokkaido', (Length(M.AreaPrefs(8)) = 1) and (M.AreaPrefs(8)[0] = 1));
    Chk('area order', (AcagAreaOrder(0) = 1) and (AcagAreaOrder(8) = 9) and (AcagAreaOrder(9) = 0));
    for p := 1 to 47 do Chk('pref has items ' + IntToStr(p), Length(M.PrefItems(p)) > 0);
    M.ClearWorked;
    M.AllCounts(t, w);
    Chk('clear worked', w = 0);
    // state string
    M.AcagOn := True; M.PageIndex := 3; M.SelArea := 2; M.SelPref := 20;
    M.OpenPrefs := ',20,21,'; M.BOpenAreas := ',1,'; M.BSelArea := 1; M.BSelPref := 11;
    M.WorkedOnly := False; M.MissingOnly := True;
    S := M.StateToStr;
    M.ResetState; M.AcagOn := False;
    M.StateFromStr(S);
    Chk('state roundtrip', (M.StateToStr = S) and M.AcagOn and (M.PageIndex = 3) and (M.SelPref = 20) and M.MissingOnly);
    M.StateFromStr('on=1;tab=99;area=77;pref=abc;open=1;2,x;wo=1;mo=1');
    Chk('state bad values', M.AcagOn and (M.PageIndex = 0) and (M.SelArea = -1) and (M.SelPref = -1) and M.WorkedOnly and not M.MissingOnly);
    M.StateFromStr('');
    Chk('state empty', not M.AcagOn and (M.OpenPrefs = ',') and (M.BSelPref = 11) and (M.BSelArea = 1) and AcagInSet(M.BOpenAreas, 1));
  finally
    C.Free; M.Free;
  end;
  WriteLn(total - fails, '/', total, ' checks passed');
  if fails > 0 then Halt(1);
end.
