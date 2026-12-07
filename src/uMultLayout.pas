unit uMultLayout;

{ Layout files (contests/*.layout.json) of the multiplier tables: read, check, fill in the defaults.
  No LCL. The keys and rules are in contests/README.md ("Layout files"). A bad file never stops the program:
  the result has Valid=False and Problems, and the built-in layout (the former look) is used.

  Colours are "#RRGGBB" in the file; here they are TColor values (BGR) so the views can use them directly. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, jsonparser;

type
  TMultGroup = record
    Title, Codes: String;         // codes: "101-114,02" (numbers, ranges)
  end;

  TMultLayout = record
    Valid: Boolean;               // False = file missing or not usable (defaults are in the other fields anyway)
    FileTime: LongInt;
    Kind: String;                 // flat / hierarchy / matrix
    // flat table (Mult Table window: Area / Band tabs)
    Mark: String;                 // text of the "done" cell
    GotBg, GotFg, NoneBg, NoneFg, HeadBg, HeadFg, GroupBg: LongInt;
    FontSize: Integer;            // 0 = the window's font
    Blocks: Integer;              // Area tab: area columns side by side (1..6)
    Groups: array of TMultGroup;  // own row groups; empty = the Area column of the CSV
    BandsAll: Boolean;            // Band tab: False = only bands with QSOs ('auto'), True = every band of the CSV
    SplitMode: Boolean;           // 'mode' accepted, not applied yet (the CSV has no mode)
    BandWidth: Integer;           // Band tab: width of a band column
    HeadFormat: String;           // Band tab header, {band} {mult} {multtotal}, #10 = new line; '' = band name
    RecentMin: Integer;           // accepted, not applied yet (the CSV has no time)
    RecentBg: LongInt;
    CodeBg: LongInt;              // background of the code column; -1 = as the other cells
    CodeRight: Boolean;
    TotalsShow: Boolean;          // Band tab: last row with the totals per band
    // ACAG tabs
    WkdBg, WkdFg, MisBg, MisFg, SelBg: LongInt;
    WorkedOnly, MissingOnly: Boolean;     // initial state of the two check boxes
    InitArea, InitPref: Integer;          // initial selection of ACAG-Band (area number, prefecture number)
    // benchmark scenario (tools/acag-bench)
    BenchScale, BenchWorkedPct, BenchIterations: Integer;
    Problems: TStringList;        // "key: reason"; owned by the caller (Free) - nil when none
  end;

function MultGroupHas(const Codes, No: String): Boolean;

type
  // a group's code list parsed once (MultGroupHas parses the text on every call)
  TMultGroupSet = record
    RLo, RHi: array of Integer;          // ranges "101-114"
    PTxt: array of String;               // single codes (upper case)
    PNum: array of Integer;              // their numeric value, -1 = not a number
  end;

procedure MultGroupCompile(const Codes: String; out G: TMultGroupSet);
function MultGroupHit(const G: TMultGroupSet; const No: String): Boolean;      // same answer as MultGroupHas(Codes, No)
procedure MultLayoutDefault(out L: TMultLayout);
procedure MultLayoutLoad(const FileName: String; out L: TMultLayout);
function MultLayoutColor(const S: String; out C: LongInt): Boolean;

implementation

function MultLayoutColor(const S: String; out C: LongInt): Boolean;
var
  r, g, b: LongInt;
  i: Integer;
begin
  Result := False;
  C := 0;
  if (Length(S) <> 7) or (S[1] <> '#') then exit;
  for i := 2 to 7 do
    if not (S[i] in ['0'..'9', 'A'..'F', 'a'..'f']) then exit;
  r := StrToInt('$' + Copy(S, 2, 2));
  g := StrToInt('$' + Copy(S, 4, 2));
  b := StrToInt('$' + Copy(S, 6, 2));
  C := (b shl 16) or (g shl 8) or r;
  Result := True;
end;

function CodeNum(const S: String; out N: Integer): Boolean;
var i: Integer;
begin
  Result := (S <> '') and (Length(S) <= 6);
  for i := 1 to Length(S) do if not (S[i] in ['0'..'9']) then Result := False;
  if Result then N := StrToInt(S) else N := 0;
end;

function MultGroupHas(const Codes, No: String): Boolean;
var
  SL: TStringList;
  i, p, a, b, n: Integer;
  t: String;
begin
  Result := False;
  SL := TStringList.Create;
  try
    SL.Delimiter := ',';
    SL.StrictDelimiter := True;
    SL.DelimitedText := Codes;
    for i := 0 to SL.Count - 1 do
    begin
      t := Trim(SL[i]);
      if t = '' then continue;
      p := Pos('-', t);
      if (p > 1) and CodeNum(Copy(t, 1, p - 1), a) and CodeNum(Copy(t, p + 1, 20), b) then
      begin
        if CodeNum(No, n) and (n >= a) and (n <= b) then exit(True);
      end
      else if UpperCase(t) = UpperCase(No) then exit(True)
      else if CodeNum(t, a) and CodeNum(No, n) and (a = n) then exit(True);
    end;
  finally
    SL.Free;
  end;
end;

procedure MultGroupCompile(const Codes: String; out G: TMultGroupSet);
var
  SL: TStringList;
  i, p, a, b, n: Integer;
  t: String;
begin
  SetLength(G.RLo, 0); SetLength(G.RHi, 0); SetLength(G.PTxt, 0); SetLength(G.PNum, 0);
  SL := TStringList.Create;
  try
    SL.Delimiter := ',';
    SL.StrictDelimiter := True;
    SL.DelimitedText := Codes;
    for i := 0 to SL.Count - 1 do
    begin
      t := Trim(SL[i]);
      if t = '' then continue;
      p := Pos('-', t);
      if (p > 1) and CodeNum(Copy(t, 1, p - 1), a) and CodeNum(Copy(t, p + 1, 20), b) then
      begin
        SetLength(G.RLo, Length(G.RLo) + 1); G.RLo[High(G.RLo)] := a;
        SetLength(G.RHi, Length(G.RHi) + 1); G.RHi[High(G.RHi)] := b;
      end
      else
      begin
        SetLength(G.PTxt, Length(G.PTxt) + 1); G.PTxt[High(G.PTxt)] := UpperCase(t);
        SetLength(G.PNum, Length(G.PNum) + 1);
        if CodeNum(t, n) then G.PNum[High(G.PNum)] := n else G.PNum[High(G.PNum)] := -1;
      end;
    end;
  finally
    SL.Free;
  end;
end;

function MultGroupHit(const G: TMultGroupSet; const No: String): Boolean;
var
  i, n: Integer;
  nn: Boolean;
  u: String;
begin
  Result := False;
  nn := CodeNum(No, n);
  u := UpperCase(No);
  for i := 0 to High(G.RLo) do
    if nn and (n >= G.RLo[i]) and (n <= G.RHi[i]) then exit(True);
  for i := 0 to High(G.PTxt) do
    if (G.PTxt[i] = u) or (nn and (G.PNum[i] = n)) then exit(True);
end;

procedure MultLayoutDefault(out L: TMultLayout);
begin
  L.Blocks := 4;  SetLength(L.Groups, 0);
  L.BandsAll := False; L.SplitMode := False; L.BandWidth := 48;
  L.HeadFormat := ''; L.RecentMin := 10; L.RecentBg := $C7F3FE;
  L.CodeBg := -1; L.CodeRight := False; L.TotalsShow := False;
  L.Valid := False;
  L.FileTime := 0;
  L.Kind := 'flat';
  L.Mark := '*';
  L.GotBg := $D9F2D9;  L.GotFg := 0;
  L.NoneBg := $FFFFFF; L.NoneFg := 0;
  L.HeadBg := $F0F0F0; L.HeadFg := 0;
  L.GroupBg := $E8D8C0;
  L.FontSize := 0;
  L.WkdBg := $5B9E2E;  L.WkdFg := $FFFFFF;     // RGB(46,158,91) / white
  L.MisBg := $40A0F0;  L.MisFg := $001A2A;     // RGB(240,160,64) / dark
  L.SelBg := $F7E0CF;
  L.WorkedOnly := False; L.MissingOnly := False;
  L.InitArea := 1; L.InitPref := 11;
  L.BenchScale := 1; L.BenchWorkedPct := 30; L.BenchIterations := 50;
  L.Problems := nil;
end;

procedure MultLayoutLoad(const FileName: String; out L: TMultLayout);
var
  F: TStringList;
  D: TJSONData;
  O, S: TJSONObject;
  G: TJSONArray;
  Probs: TStringList;

  procedure Bad(const Key, Why: String);
  begin
    Probs.Add(Key + ': ' + Why);
  end;
  function Sub(P: TJSONObject; const Key: String): TJSONObject;
  var k: Integer;
  begin
    Result := nil;
    k := P.IndexOfName(Key);
    if k < 0 then exit;
    if P.Items[k].JSONType = jtObject then Result := TJSONObject(P.Items[k])
    else Bad(Key, 'must be an object');
  end;
  procedure GetColor(P: TJSONObject; const Key, Path: String; var C: LongInt);
  var k: Integer; v: LongInt;
  begin
    k := P.IndexOfName(Key);
    if k < 0 then exit;
    if (P.Items[k].JSONType = jtString) and MultLayoutColor(P.Items[k].AsString, v) then C := v
    else Bad(Path + Key, 'colour must be "#RRGGBB"');
  end;
  procedure GetInt(P: TJSONObject; const Key, Path: String; var V: Integer; Lo, Hi: Integer);
  var k, n: Integer;
  begin
    k := P.IndexOfName(Key);
    if k < 0 then exit;
    if P.Items[k].JSONType <> jtNumber then begin Bad(Path + Key, 'must be a number'); exit end;
    n := P.Items[k].AsInteger;
    if (n < Lo) or (n > Hi) then Bad(Path + Key, 'must be ' + IntToStr(Lo) + '..' + IntToStr(Hi))
    else V := n;
  end;
  procedure GetBool(P: TJSONObject; const Key, Path: String; var V: Boolean);
  var k: Integer;
  begin
    k := P.IndexOfName(Key);
    if k < 0 then exit;
    if P.Items[k].JSONType = jtBoolean then V := P.Items[k].AsBoolean else Bad(Path + Key, 'must be true or false');
  end;
  procedure Unknown(P: TJSONObject; const Path: String; const Known: array of String);
  var i, j: Integer; ok: Boolean;
  begin
    for i := 0 to P.Count - 1 do
    begin
      ok := False;
      for j := 0 to High(Known) do if Known[j] = P.Names[i] then ok := True;
      if not ok then Bad(Path + P.Names[i], 'unknown key (ignored)');
    end;
  end;
  procedure Pair(P: TJSONObject; const Key: String; var Bg, Fg: LongInt);
  var Q: TJSONObject;
  begin
    Q := Sub(P, Key);
    if Q = nil then exit;
    GetColor(Q, 'bg', Key + '.', Bg);
    GetColor(Q, 'fg', Key + '.', Fg);
    Unknown(Q, Key + '.', ['bg', 'fg']);
  end;

var
  v: Integer;
begin
  MultLayoutDefault(L);
  Probs := TStringList.Create;
  F := TStringList.Create;
  D := nil;
  try
    try
      L.FileTime := FileAge(FileName);
      F.LoadFromFile(FileName);
      D := GetJSON(F.Text);
    except
      on E: Exception do
      begin
        Probs.Add('file: ' + E.Message);
        L.Problems := Probs; Probs := nil;
        exit;
      end;
    end;
    if D.JSONType <> jtObject then
    begin
      Probs.Add('file: the top level must be an object');
      L.Problems := Probs; Probs := nil;
      exit;
    end;
    O := TJSONObject(D);
    v := 0;
    GetInt(O, 'version', '', v, 1, 1);
    if O.IndexOfName('version') < 0 then Bad('version', 'missing (1)');
    if O.IndexOfName('type') >= 0 then
    begin
      if (O.Items[O.IndexOfName('type')].JSONType = jtString) and
         ((O.Strings['type'] = 'flat') or (O.Strings['type'] = 'hierarchy') or (O.Strings['type'] = 'matrix')) then
        L.Kind := O.Strings['type']
      else Bad('type', 'must be flat, hierarchy or matrix');
    end;
    S := Sub(O, 'cell');
    if S <> nil then
    begin
      if S.IndexOfName('mark') >= 0 then
      begin
        if (S.Items[S.IndexOfName('mark')].JSONType = jtString) and (Length(S.Strings['mark']) <= 4) then L.Mark := S.Strings['mark']
        else Bad('cell.mark', 'text of at most 4 characters');
      end;
      GetColor(S, 'bgGot', 'cell.', L.GotBg);
      GetColor(S, 'colorGot', 'cell.', L.GotFg);
      GetColor(S, 'bgNone', 'cell.', L.NoneBg);
      GetColor(S, 'colorNone', 'cell.', L.NoneFg);
      GetInt(S, 'recentMinutes', 'cell.', L.RecentMin, 0, 1440);
      GetColor(S, 'bgRecent', 'cell.', L.RecentBg);
      Unknown(S, 'cell.', ['mark', 'bgGot', 'colorGot', 'bgNone', 'colorNone', 'recentMinutes', 'bgRecent']);
    end;
    S := Sub(O, 'header');
    if S <> nil then
    begin
      GetColor(S, 'bg', 'header.', L.HeadBg);
      GetColor(S, 'fg', 'header.', L.HeadFg);
      GetColor(S, 'groupBg', 'header.', L.GroupBg);
      if S.IndexOfName('format') >= 0 then
      begin
        if (S.Items[S.IndexOfName('format')].JSONType = jtString) and (Length(S.Strings['format']) <= 80) then
          L.HeadFormat := StringReplace(S.Strings['format'], #10, #10, [rfReplaceAll])
        else Bad('header.format', 'text of at most 80 characters');
      end;
      Unknown(S, 'header.', ['bg', 'fg', 'groupBg', 'format', 'lines']);
    end;
    S := Sub(O, 'rows');
    if S <> nil then
    begin
      GetInt(S, 'blocks', 'rows.', L.Blocks, 1, 6);
      if S.IndexOfName('groups') >= 0 then
      begin
        if S.Items[S.IndexOfName('groups')].JSONType <> jtArray then Bad('rows.groups', 'must be an array')
        else
        begin
          G := TJSONArray(S.Items[S.IndexOfName('groups')]);
          for v := 0 to G.Count - 1 do
            if (G.Items[v].JSONType = jtObject) and (TJSONObject(G.Items[v]).IndexOfName('title') >= 0) and
               (TJSONObject(G.Items[v]).IndexOfName('codes') >= 0) and
               (TJSONObject(G.Items[v]).Items[TJSONObject(G.Items[v]).IndexOfName('title')].JSONType = jtString) and
               (TJSONObject(G.Items[v]).Items[TJSONObject(G.Items[v]).IndexOfName('codes')].JSONType = jtString) then
            begin
              SetLength(L.Groups, Length(L.Groups) + 1);
              L.Groups[High(L.Groups)].Title := TJSONObject(G.Items[v]).Strings['title'];
              L.Groups[High(L.Groups)].Codes := TJSONObject(G.Items[v]).Strings['codes'];
            end
            else Bad('rows.groups[' + IntToStr(v) + ']', 'needs string "title" and "codes"');
        end;
      end;
      Unknown(S, 'rows.', ['blocks', 'groups', 'order']);
    end;
    S := Sub(O, 'columns');
    if S <> nil then
    begin
      if S.IndexOfName('bands') >= 0 then
      begin
        if (S.Items[S.IndexOfName('bands')].JSONType = jtString) and ((S.Strings['bands'] = 'auto') or (S.Strings['bands'] = 'all')) then
          L.BandsAll := S.Strings['bands'] = 'all'
        else Bad('columns.bands', 'must be auto or all');
      end;
      if S.IndexOfName('split') >= 0 then
      begin
        if (S.Items[S.IndexOfName('split')].JSONType = jtString) and ((S.Strings['split'] = 'none') or (S.Strings['split'] = 'mode')) then
          L.SplitMode := S.Strings['split'] = 'mode'
        else Bad('columns.split', 'must be none or mode');
      end;
      GetInt(S, 'width', 'columns.', L.BandWidth, 24, 200);
      Unknown(S, 'columns.', ['bands', 'split', 'width']);
    end;
    S := Sub(O, 'codeColumn');
    if S <> nil then
    begin
      GetColor(S, 'bg', 'codeColumn.', L.CodeBg);
      if S.IndexOfName('align') >= 0 then
      begin
        if (S.Items[S.IndexOfName('align')].JSONType = jtString) and ((S.Strings['align'] = 'left') or (S.Strings['align'] = 'right')) then
          L.CodeRight := S.Strings['align'] = 'right'
        else Bad('codeColumn.align', 'must be left or right');
      end;
      Unknown(S, 'codeColumn.', ['bg', 'align']);
    end;
    S := Sub(O, 'totals');
    if S <> nil then
    begin
      GetBool(S, 'show', 'totals.', L.TotalsShow);
      Unknown(S, 'totals.', ['show']);
    end;
    S := Sub(O, 'font');
    if S <> nil then
    begin
      GetInt(S, 'size', 'font.', L.FontSize, 0, 48);
      Unknown(S, 'font.', ['size']);
    end;
    S := Sub(O, 'acag');
    if S <> nil then
    begin
      Pair(S, 'worked', L.WkdBg, L.WkdFg);
      Pair(S, 'missing', L.MisBg, L.MisFg);
      GetColor(S, 'selected', 'acag.', L.SelBg);
      GetBool(S, 'workedOnly', 'acag.', L.WorkedOnly);
      GetBool(S, 'missingOnly', 'acag.', L.MissingOnly);
      Unknown(S, 'acag.', ['worked', 'missing', 'selected', 'workedOnly',
                           'missingOnly', 'initial', 'benchmark']);
      if Sub(S, 'initial') <> nil then
      begin
        GetInt(Sub(S, 'initial'), 'area', 'acag.initial.', L.InitArea, 0, 9);
        GetInt(Sub(S, 'initial'), 'pref', 'acag.initial.', L.InitPref, 0, 99);
      end;
      if Sub(S, 'benchmark') <> nil then
      begin
        GetInt(Sub(S, 'benchmark'), 'scale', 'acag.benchmark.', L.BenchScale, 1, 100);
        GetInt(Sub(S, 'benchmark'), 'workedPercent', 'acag.benchmark.', L.BenchWorkedPct, 0, 100);
        GetInt(Sub(S, 'benchmark'), 'iterations', 'acag.benchmark.', L.BenchIterations, 1, 100000);
      end;
    end;
    Unknown(O, '', ['version', 'type', 'cell', 'header', 'font', 'acag', 'comment', 'rows', 'columns', 'codeColumn', 'totals']);
    L.Valid := True;   // unknown keys / bad values are reported but the rest of the file is used
    if Probs.Count > 0 then begin L.Problems := Probs; Probs := nil end;
  finally
    D.Free;
    F.Free;
    Probs.Free;
  end;
end;

end.
