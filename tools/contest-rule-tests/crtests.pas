program crtests;

{ Unit tests of uContestRule against contests/tests.json (shared with contest-def-editor.html) and
  a regression against the former hard coded ALL JA algorithm of fContest.pas.

  mkdir -p /tmp/crt; cd tools/contest-rule-tests
  fpc -Mobjfpc -Sh -Fu../../src -FU/tmp/crt -FE/tmp/crt crtests.pas
  /tmp/crt/crtests ../../contests }

{$mode objfpc}{$H+}

uses
  Classes, SysUtils, fpjson, jsonparser, uContestRule, uMultLayout;

var
  Dir: String;
  Pass, Fail: Integer;

procedure Check(Cond: Boolean; const What: String);
begin
  if Cond then Inc(Pass) else begin Inc(Fail); Writeln('FAIL: ', What) end;
end;

function LoadJson: TJSONObject;
var
  F: TStringList;
  D: TJSONData;
begin
  F := TStringList.Create;
  try
    F.LoadFromFile(Dir + 'tests.json');
    D := GetJSON(F.Text);
    Result := D as TJSONObject;
  finally
    F.Free;
  end;
end;

function Rule(const N: String): TContestRule;
begin
  Result := TContestRule.Create;
  Result.LoadFromFile(Dir + N);
end;

// ---- the former ALLJAStatus extraction (fContest.pas, build 121) ----
function OldCode(const Srx: String; out Code: String): Boolean;
const
  Valid = ',02,03,04,05,06,07,08,09,10,11,12,13,14,15,16,17,18,19,20,' +
          '21,22,23,24,25,26,27,28,29,30,31,32,33,34,35,36,37,38,39,40,' +
          '41,42,43,44,45,46,47,48,49,50,101,102,103,104,105,106,107,108,109,110,111,112,113,114,';
var
  raw: String;
begin
  raw := StringReplace(Srx, ' ', '', [rfReplaceAll]);
  if (raw <> '') and (raw[Length(raw)] in ['A'..'Z', 'a'..'z']) then Delete(raw, Length(raw), 1);
  if Copy(raw, 1, 3) = '599' then Code := Copy(raw, 4, MaxInt)
  else if Copy(raw, 1, 2) = '59' then Code := Copy(raw, 3, MaxInt)
  else Code := raw;
  Result := (Code <> '') and (Pos(',' + Code + ',', Valid) > 0);
end;

procedure TestExtract(J: TJSONObject);
var
  A: TJSONArray;
  i: Integer;
  O: TJSONObject;
  R: TContestRule;
  Code: String;
  ok, want: Boolean;
begin
  A := J.Arrays['extract'];
  for i := 0 to A.Count - 1 do
  begin
    O := A.Objects[i];
    R := Rule(O.Strings['ini']);
    try
      ok := R.ExtractCode(O.Strings['value'], Code);
      want := not O.Elements['code'].IsNull;
      Check(ok = want, 'extract "' + O.Strings['value'] + '" valid=' + BoolToStr(ok, True));
      if want and ok then Check(Code = O.Strings['code'], 'extract "' + O.Strings['value'] + '" = ' + Code);
    finally
      R.Free;
    end;
  end;
end;

procedure TestRegex(J: TJSONObject);
var
  A: TJSONArray;
  i: Integer;
  O: TJSONObject;
  err: String;
begin
  A := J.Arrays['regex'];
  for i := 0 to A.Count - 1 do
  begin
    O := A.Objects[i];
    Check(CRCheckRegex(O.Strings['pattern'], err) = O.Booleans['ok'], 'regex ' + O.Strings['pattern'] + ' ' + err);
  end;
end;

procedure TestFormula(J: TJSONObject);
var
  A: TJSONArray;
  i: Integer;
  O: TJSONObject;
  E: TCRExpr;
  err: String;
  v: array[0..3] of Double;
  k: Integer;
  V_: TJSONObject;
begin
  A := J.Arrays['formula'];
  for i := 0 to A.Count - 1 do
  begin
    O := A.Objects[i];
    E := TCRExpr.Create;
    try
      if O.IndexOfName('error') >= 0 then
        Check(not E.Compile(O.Strings['expr'], err), 'formula must fail: ' + O.Strings['expr'])
      else
      begin
        Check(E.Compile(O.Strings['expr'], err), 'formula compile ' + O.Strings['expr'] + ' ' + err);
        for k := 0 to 3 do v[k] := 0;
        V_ := O.Objects['vars'];
        for k := 0 to 3 do
          if V_.IndexOfName(CR_VARS[k]) >= 0 then v[k] := V_.Floats[CR_VARS[k]];
        Check(Abs(E.Eval(v) - O.Floats['expect']) < 1e-9, 'formula value ' + O.Strings['expr'] + ' = ' + FloatToStr(E.Eval(v)));
      end;
    finally
      E.Free;
    end;
  end;
end;

procedure TestFormat(J: TJSONObject);
var
  A: TJSONArray;
  i, k: Integer;
  O, V: TJSONObject;
  names, vals: array of String;
begin
  A := J.Arrays['format'];
  for i := 0 to A.Count - 1 do
  begin
    O := A.Objects[i];
    V := O.Objects['values'];
    SetLength(names, V.Count); SetLength(vals, V.Count);
    for k := 0 to V.Count - 1 do begin names[k] := V.Names[k]; vals[k] := V.Items[k].AsString end;
    Check(CRFormat(O.Strings['tpl'], names, vals) = O.Strings['expect'], 'format ' + O.Strings['tpl'] + ' -> ' + CRFormat(O.Strings['tpl'], names, vals));
  end;
end;

function WriteTmp(O: TJSONObject; const Key: String): String;
var
  L: TStringList;
  i: Integer;
begin
  L := TStringList.Create;
  try
    for i := 0 to O.Arrays[Key].Count - 1 do L.Add(O.Arrays[Key].Strings[i]);
    Result := IncludeTrailingPathDelimiter(GetTempDir) + 'crtests_points.ini';
    L.SaveToFile(Result);
  finally
    L.Free;
  end;
end;

procedure TestPoints(J: TJSONObject);
var
  A, RR: TJSONArray;
  i, k: Integer;
  O: TJSONObject;
  R: TContestRule;
  Rows: TCRRows;
  Res: TCRResult;
  fn: String;
begin
  A := J.Arrays['points'];
  for i := 0 to A.Count - 1 do
  begin
    O := A.Objects[i];
    fn := WriteTmp(O, 'ini');
    R := TContestRule.Create;
    try
      Check(R.LoadFromFile(fn), 'points load: ' + O.Strings['name']);
      RR := O.Arrays['rows'];
      SetLength(Rows, RR.Count);
      for k := 0 to RR.Count - 1 do
      begin
        Rows[k].Band := RR.Arrays[k].Strings[0];
        Rows[k].Mode := RR.Arrays[k].Strings[1];
        Rows[k].Value := RR.Arrays[k].Strings[2];
        Rows[k].Cnt := RR.Arrays[k].Integers[3];
      end;
      Res := R.Compute(Rows, 0);
      try
        Check(Res.Points = O.Integers['points'], 'points ' + O.Strings['name'] + ': ' + IntToStr(Res.Points));
      finally
        Res.Free;
      end;
    finally
      R.Free;
    end;
    DeleteFile(fn);
  end;
  A := J.Arrays['pointsProblems'];
  for i := 0 to A.Count - 1 do
  begin
    O := A.Objects[i];
    fn := WriteTmp(O, 'ini');
    R := TContestRule.Create;
    try
      R.LoadFromFile(fn);
      Check(R.ProblemCount = O.Integers['problems'], 'points problems ' + O.Strings['name'] + ': ' + IntToStr(R.ProblemCount));
    finally
      R.Free;
    end;
    DeleteFile(fn);
  end;
end;

// Order=file: the codes of a band come in the order of the code list (many codes: must stay fast)
procedure TestGroupHit;
const
  GS: array[0..5] of String = ('101-114,02', '1-9,20,A1', '', '10-12, 7 ,ab', '5', '100-200,100-101');
  NS: array[0..13] of String = ('101','114','02','2','8','A1','a1','ab','7','07','115','x','','12');
var
  g, k: Integer;
  S: TMultGroupSet;
  ok: Boolean;
begin
  ok := True;
  for g := 0 to High(GS) do
  begin
    MultGroupCompile(GS[g], S);
    for k := 0 to High(NS) do
      if MultGroupHit(S, NS[k]) <> MultGroupHas(GS[g], NS[k]) then
      begin
        ok := False;
        Writeln('GroupHit mismatch: ', GS[g], ' / ', NS[k]);
      end;
  end;
  Check(ok, 'MultGroupHit == MultGroupHas');
end;

procedure TestOrderFile;
var
  L: TStringList;
  R: TContestRule;
  Rows: TCRRows;
  Res: TCRResult;
  fn: String;
  i, n: Integer;
  t0: QWord;
begin
  fn := IncludeTrailingPathDelimiter(GetTempDir) + 'crtests_order.ini';
  L := TStringList.Create;
  try
    L.Add('[Contest]'); L.Add('Name=T'); L.Add('Match=T');
    L.Add('[Bands]'); L.Add('List=40M');
    L.Add('[Mults]'); L.Add('Extract=^(.+)$'); L.Add('Codes=c,b,a,z'); L.Add('Order=file');
    L.SaveToFile(fn);
  finally
    L.Free;
  end;
  R := TContestRule.Create;
  try
    Check(R.LoadFromFile(fn), 'order file loads');
    SetLength(Rows, 4);
    Rows[0].Band := '40M'; Rows[0].Value := 'a'; Rows[0].Cnt := 1;
    Rows[1].Band := '40M'; Rows[1].Value := 'z'; Rows[1].Cnt := 1;
    Rows[2].Band := '40M'; Rows[2].Value := 'b'; Rows[2].Cnt := 1;
    Rows[3].Band := '40M'; Rows[3].Value := 'q'; Rows[3].Cnt := 1;      // not in the list
    Res := R.Compute(Rows, 0);
    try
      Check(Res.Bands[0].Codes.CommaText = 'b,a,z', 'Order=file gives ' + Res.Bands[0].Codes.CommaText);
      Check(Res.Mults = 3, 'order file mults');
    finally
      Res.Free;
    end;
  finally
    R.Free;
  end;
  DeleteFile(fn);
  // 30000 codes in the list, 3000 worked: a quadratic search took seconds
  n := 30000;
  L := TStringList.Create;
  try
    L.Add('[Contest]'); L.Add('Name=T'); L.Add('Match=T');
    L.Add('[Bands]'); L.Add('List=40M');
    L.Add('[Mults]'); L.Add('Extract=^(.+)$'); L.Add('Codes=@big.txt'); L.Add('Order=file');
    L.SaveToFile(IncludeTrailingPathDelimiter(GetTempDir) + 'crtests_big.ini');
    L.Clear;
    for i := 1 to n do L.Add('C' + IntToStr(i));
    L.SaveToFile(IncludeTrailingPathDelimiter(GetTempDir) + 'big.txt');
  finally
    L.Free;
  end;
  R := TContestRule.Create;
  try
    t0 := GetTickCount64;
    Check(R.LoadFromFile(IncludeTrailingPathDelimiter(GetTempDir) + 'crtests_big.ini'), 'big list loads');
    Check(R.Codes.Count = n, 'big list codes ' + IntToStr(R.Codes.Count));
    SetLength(Rows, 3000);
    for i := 0 to 2999 do begin Rows[i].Band := '40M'; Rows[i].Value := 'C' + IntToStr(n - i * 9); Rows[i].Cnt := 1 end;
    Res := R.Compute(Rows, 0);
    try
      Check(Res.Mults = 3000, 'big list mults ' + IntToStr(Res.Mults));
      Check(Res.Bands[0].Codes[0] = 'C' + IntToStr(n - 2999 * 9), 'big list first code ' + Res.Bands[0].Codes[0]);
    finally
      Res.Free;
    end;
    Check(GetTickCount64 - t0 < 1500, 'big list load + tally took ' + IntToStr(GetTickCount64 - t0) + ' ms');
  finally
    R.Free;
  end;
  DeleteFile(IncludeTrailingPathDelimiter(GetTempDir) + 'crtests_big.ini');
  DeleteFile(IncludeTrailingPathDelimiter(GetTempDir) + 'big.txt');
end;

procedure TestScore(J: TJSONObject);
var
  A, RR: TJSONArray;
  i, k: Integer;
  O: TJSONObject;
  R: TContestRule;
  Rows: TCRRows;
  Res: TCRResult;
begin
  A := J.Arrays['score'];
  for i := 0 to A.Count - 1 do
  begin
    O := A.Objects[i];
    R := Rule(O.Strings['ini']);
    try
      RR := O.Arrays['rows'];
      SetLength(Rows, RR.Count);
      for k := 0 to RR.Count - 1 do
      begin
        Rows[k].Band := RR.Arrays[k].Strings[0];
        Rows[k].Mode := RR.Arrays[k].Strings[1];
        Rows[k].Value := RR.Arrays[k].Strings[2];
        Rows[k].Cnt := RR.Arrays[k].Integers[3];
      end;
      Res := R.Compute(Rows, 0);
      try
        Check(Res.Qso = O.Integers['qso'], 'score qso ' + IntToStr(Res.Qso));
        Check(Res.Mults = O.Integers['mults'], 'score mults ' + IntToStr(Res.Mults));
        Check(Abs(Res.Score - O.Floats['score']) < 1e-9, 'score ' + FloatToStr(Res.Score));
      finally
        Res.Free;
      end;
    finally
      R.Free;
    end;
  end;
end;

function RandSrx: String;
const
  Pre: array[0..3] of String = ('', '59', '599', '5 9');
  Suf: array[0..3] of String = ('', 'A', 'm', ' ');
var
  n: Integer;
begin
  case Random(8) of
    0: Result := '';
    1: Result := Chr(65 + Random(26)) + Chr(65 + Random(26));
    2: Result := IntToStr(Random(200));
    3: Result := Format('%.2d', [Random(60)]);
    else
      begin
        n := Random(160);
        if n >= 51 then n := 101 + (n mod 14);
        Result := Pre[Random(4)] + Format('%.2d', [n]) + Suf[Random(4)];
        if Random(10) = 0 then Result := StringReplace(Result, '0', '5', []);
      end;
  end;
end;

// the same rows through the old algorithm and through the rule: QSO count, codes per band, mult total
procedure TestRegression;
const
  Bands: array[0..11] of String = ('160M','80M','40M','20M','15M','10M','6M','2M','70CM','23CM','13CM','6CM');
var
  R: TContestRule;
  Rows: TCRRows;
  n, it, i, b: Integer;
  Res: TCRResult;
  Old: array[0..11] of TStringList;
  oq: array[0..11] of Integer;
  code, oldList, tot: String;
  mism, oldMult, oldQso: Integer;
begin
  R := Rule('jarl-allja.ini');
  try
    Check(R.Valid, 'jarl-allja.ini valid');
    Check(R.Codes.Count = 63, 'jarl_pref.txt = 63 codes (' + IntToStr(R.Codes.Count) + ')');
    RandSeed := 20261207;
    mism := 0;
    for it := 1 to 300 do
    begin
      n := 1 + Random(400);
      SetLength(Rows, n);
      for i := 0 to 11 do begin Old[i] := TStringList.Create; Old[i].Sorted := True; Old[i].Duplicates := dupIgnore; oq[i] := 0 end;
      for i := 0 to n - 1 do
      begin
        b := Random(13);   // 12 = a band outside the list
        if b = 12 then Rows[i].Band := '4M' else Rows[i].Band := Bands[b];
        Rows[i].Mode := '';
        Rows[i].Value := RandSrx;
        Rows[i].Cnt := 1 + Random(5);
        if b < 12 then
        begin
          Inc(oq[b], Rows[i].Cnt);
          if OldCode(Rows[i].Value, code) then Old[b].Add(code);
        end;
      end;
      Res := R.Compute(Rows, 0);
      try
        oldMult := 0; oldQso := 0;
        for i := 0 to 11 do
        begin
          if Res.Bands[i].Qso <> oq[i] then Inc(mism);
          if oq[i] > 0 then begin Inc(oldMult, Old[i].Count); Inc(oldQso, oq[i]) end;
          oldList := Old[i].CommaText;
          if Res.Bands[i].Codes.CommaText <> oldList then
          begin
            Inc(mism);
            if mism < 5 then Writeln('  band ', Bands[i], ' new=[', Res.Bands[i].Codes.CommaText, '] old=[', oldList, ']');
          end;
        end;
        if (Res.Mults <> oldMult) or (Res.Qso <> oldQso) or (Abs(Res.Score - oldQso * oldMult) > 1e-9) then Inc(mism);
        // status line text of one band (the old Format('%-5s: %3d QSO / %2d Mult [%s]'))
        for i := 0 to 11 do
          if Res.Bands[i].Qso > 0 then
            if R.FormatBandLine(Res.Bands[i], Res.Bands[i].Codes.Count) <>
               Format('%-5s: %3d QSO / %2d Mult [%s]', [R.BandLabels[i], oq[i], Old[i].Count, Old[i].CommaText]) then Inc(mism);
        tot := R.FormatTotal(Res, False);
        if tot <> Format('Total Score: %d QSO x %d Mult = %d', [oldQso, oldMult, oldQso * oldMult]) then Inc(mism);
      finally
        Res.Free;
        for i := 0 to 11 do Old[i].Free;
      end;
    end;
    Check(mism = 0, 'regression vs the former ALLJAStatus: ' + IntToStr(mism) + ' mismatches in 300 random logs');
  finally
    R.Free;
  end;
end;

procedure TestLayout(J: TJSONObject);
var
  A: TJSONArray;
  i, n: Integer;
  S: TStringList;
  L: TMultLayout;
  fn: String;
begin
  fn := GetTempDir + 'cr_layout.json';
  A := J.Arrays['layout'];
  S := TStringList.Create;
  try
    for i := 0 to A.Count - 1 do
    begin
      S.Text := A.Objects[i].Elements['json'].AsJSON;
      S.SaveToFile(fn);
      MultLayoutLoad(fn, L);
      n := 0;
      if L.Problems <> nil then begin n := L.Problems.Count; L.Problems.Free end;
      Check(n = A.Objects[i].Integers['problems'], 'layout case ' + IntToStr(i) + ': ' + IntToStr(n) + ' problems');
    end;
    // the shipped files
    MultLayoutLoad(Dir + 'jarl-acag.layout.json', L);
    Check(L.Valid and (L.Problems = nil) and (L.Kind = 'hierarchy') and (L.BenchScale = 10), 'jarl-acag.layout.json');
    if L.Problems <> nil then L.Problems.Free;
    MultLayoutLoad(Dir + 'jarl-allja.layout.json', L);
    Check(L.Valid and (L.Problems = nil) and (L.Kind = 'flat'), 'jarl-allja.layout.json');
    if L.Problems <> nil then L.Problems.Free;
    S.Text := '{ not json';
    S.SaveToFile(fn);
    MultLayoutLoad(fn, L);
    Check((not L.Valid) and (L.Problems <> nil) and (L.GotBg = $D9F2D9), 'broken layout file = defaults, no exception');
    if L.Problems <> nil then L.Problems.Free;
    MultLayoutLoad(Dir + 'does-not-exist.json', L);
    Check(not L.Valid, 'missing layout file');
    if L.Problems <> nil then L.Problems.Free;
  finally
    S.Free;
    DeleteFile(fn);
  end;
end;

procedure TestManager;
var
  M: TContestRuleManager;
  R: TContestRule;
  i: Integer;
begin
  M := TContestRuleManager.Create(Dir);
  try
    M.Reload;
    for i := 0 to M.ProblemCount - 1 do Writeln('  problem: ', M.ProblemText(i));
    Check(M.Count >= 4, 'at least 4 definition files');
    Check(M.ValidCount = M.Count, 'all sample files valid');
    R := M.FindRule('JARL-ALLJA 2026');  Check((R <> nil) and (R.Name = 'JARL ALL JA'), 'find ALLJA');
    R := M.FindRule('jarl-fieldday');    Check((R <> nil) and (R.Name = 'JARL Field Day'), 'find FD (case insensitive)');
    R := M.FindRule('JARL-6MANDDOWN');   Check((R <> nil) and (R.Name = 'JARL 6m and Down'), 'find 6D');
    R := M.FindRule('JARL-ACAG');        Check((R <> nil) and (R.DisplayType = 'hierarchy'), 'find ACAG');
    R := M.FindRule('CQ-WW-CW');         Check(R = nil, 'unknown contest = nil');
    Check(not M.CheckReload(0), 'no reload when nothing changed');
  finally
    M.Free;
  end;
end;

procedure TestBadFiles;
var
  S: TStringList;
  R: TContestRule;
  fn: String;
  procedure Try_(const Body, What: String);
  begin
    S.Text := Body;
    S.SaveToFile(fn);
    R := TContestRule.Create;
    try
      R.LoadFromFile(fn);
      Check(not R.Valid, 'bad file rejected: ' + What);
      Check(R.ProblemCount > 0, 'problem reported: ' + What);
    finally
      R.Free;
    end;
  end;
const
  Good = '[Contest]'#10'Name=T'#10'Match=T'#10'[Bands]'#10'List=40M'#10'[Mults]'#10'Extract=^(\d+)$'#10;
begin
  fn := GetTempDir + 'cr_bad.ini';
  S := TStringList.Create;
  try
    S.Text := Good; S.SaveToFile(fn);
    R := TContestRule.Create; R.LoadFromFile(fn); Check(R.Valid, 'minimal good file'); R.Free;
    Try_('garbage', 'garbage');
    Try_(Good + '[Score]'#10'Formula=QSO*', 'formula');
    Try_(StringReplace(Good, '^(\d+)$', '(?=1)(\d)', []), 'lookahead');
    Try_(Good + '[Mults]'#10'Source=password', 'source whitelist');
    Try_(StringReplace(Good, 'Extract=^(\d+)$', 'Extract=^\d+$', []), 'no capture');
    Try_(Good + '[Mults]'#10'Scope=weird', 'scope');
    Try_(Good + '[Mults]'#10'Codes=@../secret.txt', 'codes path');
    Try_(Good + '[Mults]'#10'Codes=@missing.txt', 'codes file missing');
    Try_(Good + '[Display]'#10'Type=circle', 'display type');
  finally
    S.Free;
    DeleteFile(fn);
  end;
end;

var
  J: TJSONObject;
begin
  Dir := IncludeTrailingPathDelimiter(ParamStr(1));
  if ParamCount < 1 then begin Writeln('usage: crtests <contests dir>'); Halt(2) end;
  J := LoadJson;
  try
    TestRegex(J);
    TestFormula(J);
    TestFormat(J);
    TestExtract(J);
    TestScore(J);
    TestPoints(J);
    TestOrderFile;
    TestGroupHit;
    TestLayout(J);
  finally
    J.Free;
  end;
  TestRegression;
  TestManager;
  TestBadFiles;
  Writeln('crtests: ', Pass, ' passed, ', Fail, ' failed');
  if Fail > 0 then Halt(1);
end.
