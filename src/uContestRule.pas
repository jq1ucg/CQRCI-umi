unit uContestRule;

{ Contest tally rules read from definition files (contests/*.ini): no LCL, no database.
  The format and every rule of it are defined in contests/README.md (that file is the reference;
  contest-def-editor.html follows the same rules).

  TContestRule         one .ini file: match / bands / multiplier extraction / points / score / status text
  TContestRuleManager  all rules of a directory, re-read when a file changes, FindRule(contest name)
  TCRResult            result of one tally (per band QSOs, points, multiplier codes, totals, score) }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, RegExpr;

const
  CR_FORMAT_VERSION = 1;
  CR_MAX_CODES = 100000;

type
  TCRScope = (crsBand, crsBandMode, crsTotal);
  TCRCodeOrder = (croFile, croAsc);

  // one grouped row of the query: band, mode ('' when the rule does not need it), source value, QSO count
  TCRRow = record
    Band, Mode, Value: String;
    Cnt: Integer;
  end;
  TCRRows = array of TCRRow;

  TCRBandResult = record
    Band, Lbl: String;       // band name as in the log ('40M') and its display label ('7M')
    Qso, Points: Integer;
    Codes: TStringList;      // multipliers of this band (sorted as the rule says), owned by the result
  end;

  TCRResult = class
  public
    Bands: array of TCRBandResult;
    Qso, Points, Mults, MultTotal, Dupes: Integer;
    Score: Double;
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
  end;

  TCRProblem = record
    FileName: String;
    Line: Integer;
    Msg: String;
  end;

  // expression: + - * / ( ) numbers and the variables QSO, QSOPOINTS, MULTS, DUPES
  TCRExpr = class
  private
    FTok: array of record Kind: Char; Num: Double; Idx: Integer end;  // postfix: 'n' number, 'v' variable, operator char, 'u' unary minus
  public
    function Compile(const S: String; out Err: String): Boolean;
    function Eval(const Vars: array of Double): Double;
    function UsesVar(Idx: Integer): Boolean;
  end;

  TCRDbCodesEvent = function(const Kinds: String): TStringList of object;

  // [Points] Rule.N.*: points of a QSO group by band / mode / multiplier code / source value (all given conditions must match)
  TCRPointRule = record
    Codes, Modes, Bands: TStringList;     // nil = condition not used
    ValueRe: TRegExpr;                    // nil = condition not used
    Pts: Integer;
    IsAdd: Boolean;                       // "+n": added to the points; otherwise it sets them (first matching rule wins)
  end;

  TContestRule = class
  private
    FProblems: array of TCRProblem;
    FFileName: String;
    procedure AddProblem(Line: Integer; const Msg: String);
    procedure ParsePointRules(Seen, P2: TStringList);
  public
    Name, MatchStr: String;
    Match: TRegExpr;
    Priority: Integer;
    BandNames, BandLabels: TStringList;
    Source: String;
    NormNoSpace, NormUpper: Boolean;
    ExtractStr: String;
    Extract: TRegExpr;
    Scope: TCRScope;
    Order: TCRCodeOrder;
    Codes: TStringList;          // valid codes in file order; empty = every extracted value counts
    CodeSet: TStringList;        // the same, sorted (lookup)
    CodesFromDb: String;         // 'JCC,JCG,AJA' when Codes=db:...
    PointsDefault: Integer;
    ModePoints: TStringList;     // MODE=points
    BandPoints: TStringList;     // BAND=points
    PointRules: array of TCRPointRule;
    Formula: TCRExpr;
    FormulaStr: String;
    DisplayType, Layout: String;
    FmtHeader, FmtLine, FmtSeparator, FmtTotal, FmtTotal2: String;
    Valid: Boolean;
    FileTime: LongInt;
    constructor Create;
    destructor Destroy; override;
    function LoadFromFile(const AFile: String): Boolean;
    procedure PrepareCodes;
    function ProblemCount: Integer;
    function ProblemText(I: Integer): String;
    function NeedMode: Boolean;
    function NeedDupes: Boolean;
    function BandIndex(const B: String): Integer;
    function ExtractCode(const Raw: String; out Code: String): Boolean;
    function PointsFor(const Mode: String): Integer;
    function PointsForRow(const Band, Mode, Raw: String): Integer;
    function PointsForCode(const Band, Mode, Raw, Code: String): Integer;
    function NormValue(const Raw: String): String;
    function Compute(const Rows: TCRRows; ADupes: Integer): TCRResult;
    function BuildSql(const QuotedContest: String): String;
    function FormatHeader: String;
    function FormatBandLine(const B: TCRBandResult; Mults: Integer): String;
    function FormatTotal(R: TCRResult; Second: Boolean): String;
    function FileName: String;
  end;

  TContestRuleManager = class
  private
    FDir: String;
    FRules: TList;
    FProblems: array of TCRProblem;
    FLastCheck: QWord;
    FOnDbCodes: TCRDbCodesEvent;
    FHaveSig: Boolean;
    FSig: String;              // signature of the directory at the last read
    procedure ClearRules;
    function  DirSignature: String;
    function  GetRule(I: Integer): TContestRule;
  public
    constructor Create(const ADir: String);
    destructor Destroy; override;
    procedure Reload;
    function  CheckReload(MinIntervalMs: Integer): Boolean;   // re-read only when a file changed
    function  FindRule(const ContestName: String): TContestRule;
    function  Count: Integer;
    function  ValidCount: Integer;
    function  ProblemCount: Integer;
    function  ProblemText(I: Integer): String;
    property  Rules[I: Integer]: TContestRule read GetRule;
    property  Dir: String read FDir;
    property  OnDbCodes: TCRDbCodesEvent read FOnDbCodes write FOnDbCodes;
  end;

const
  CR_SOURCES: array[0..9] of String =
    ('srx_string', 'srx', 'stx_string', 'stx', 'state', 'qth', 'remarks', 'loc', 'iota', 'county');
  CR_VARS: array[0..3] of String = ('QSO', 'QSOPOINTS', 'MULTS', 'DUPES');

function CRCheckRegex(const P: String; out Err: String): Boolean;
function CRFormat(const Tpl: String; const Names: array of String; const Values: array of String): String;
function CRNumToStr(D: Double): String;
procedure CREnsureDefaultFiles(const Dir: String);
function CRCompareStr(List: TStringList; I, J: Integer): Integer;

implementation

uses
  uContestRuleDefaults;

{ ---------- helpers ---------- }

// A-Z only (same as the editor: non-ASCII letters are left as they are)
function AsciiUpper(const S: String): String;
var i: Integer;
begin
  Result := S;
  for i := 1 to Length(Result) do
    if Result[i] in ['a'..'z'] then Dec(Result[i], 32);
end;

function CRCompareIdx(List: TStringList; I, J: Integer): Integer;
begin
  Result := PtrInt(List.Objects[I]) - PtrInt(List.Objects[J]);
end;

function CRCompareStr(List: TStringList; I, J: Integer): Integer;
begin
  Result := CompareStr(List[I], List[J]);
end;

function CRNumToStr(D: Double): String;
begin
  if Abs(D - Round(D)) < 1e-9 then
    Result := IntToStr(Round(D))
  else
  begin
    Result := FormatFloat('0.##', D, DefaultFormatSettings);
  end;
end;

// {name} or {name:width}; width < 0 = left aligned, > 0 = right aligned; a missing name is kept as it is
function CRFormat(const Tpl: String; const Names: array of String; const Values: array of String): String;
var
  i, j, k, w, p: Integer;
  nm, wd, v: String;
begin
  Result := '';
  i := 1;
  while i <= Length(Tpl) do
  begin
    if Tpl[i] = '{' then
    begin
      j := i + 1;
      while (j <= Length(Tpl)) and (Tpl[j] <> '}') do Inc(j);
      if j > Length(Tpl) then begin Result := Result + Copy(Tpl, i, MaxInt); Break end;
      nm := Copy(Tpl, i + 1, j - i - 1);
      wd := '';
      p := Pos(':', nm);
      if p > 0 then begin wd := Copy(nm, p + 1, MaxInt); nm := Copy(nm, 1, p - 1) end;
      k := -1;
      for p := 0 to High(Names) do
        if SameText(Names[p], nm) then begin k := p; Break end;
      if k < 0 then
        Result := Result + Copy(Tpl, i, j - i + 1)
      else
      begin
        v := Values[k];
        w := StrToIntDef(wd, 0);
        if w > 0 then
          while Length(v) < w do v := ' ' + v
        else if w < 0 then
          while Length(v) < -w do v := v + ' ';
        Result := Result + v;
      end;
      i := j + 1;
    end
    else
    begin
      Result := Result + Tpl[i];
      Inc(i);
    end;
  end;
end;

// the regular expression subset shared with contest-def-editor.html (see README)
function CRCheckRegex(const P: String; out Err: String): Boolean;
var
  i, depth, caps: Integer;
  c, nx: Char;
  prevQuant: Boolean;
begin
  Result := False;
  Err := '';
  i := 1; depth := 0; caps := 0; prevQuant := False;
  if P = '' then begin Err := 'empty pattern'; exit end;
  while i <= Length(P) do
  begin
    c := P[i];
    case c of
      '\':
        begin
          if i = Length(P) then begin Err := 'dangling backslash'; exit end;
          nx := P[i + 1];
          if not (nx in ['d','D','s','S','w','W']) and (nx in ['a'..'z','A'..'Z','0'..'9']) then
          begin Err := 'unsupported escape \' + nx; exit end;
          Inc(i, 2); prevQuant := False; Continue;
        end;
      '[':
        begin
          Inc(i);
          if (i <= Length(P)) and (P[i] = '^') then Inc(i);
          if (i <= Length(P)) and (P[i] = ']') then begin Err := 'empty character class'; exit end;
          while (i <= Length(P)) and (P[i] <> ']') do
          begin
            if P[i] = '\' then
            begin
              if i = Length(P) then begin Err := 'dangling backslash'; exit end;
              nx := P[i + 1];
              if not (nx in ['d','D','s','S','w','W']) and (nx in ['a'..'z','A'..'Z','0'..'9']) then
              begin Err := 'unsupported escape \' + nx; exit end;
              Inc(i, 2); Continue;
            end;
            if (P[i] = '[') and (i < Length(P)) and (P[i + 1] = ':') then
            begin Err := 'POSIX class not supported'; exit end;
            Inc(i);
          end;
          if i > Length(P) then begin Err := 'unterminated character class'; exit end;
          Inc(i); prevQuant := False; Continue;
        end;
      '(':
        begin
          if (i < Length(P)) and (P[i + 1] = '?') then
          begin
            if (i + 2 <= Length(P)) and (P[i + 2] = ':') then Inc(i, 3)
            else begin Err := 'only (?: ) is supported (no lookaround / named groups / flags)'; exit end;
          end
          else
          begin
            Inc(caps); Inc(i);
          end;
          Inc(depth); prevQuant := False; Continue;
        end;
      ')':
        begin
          if depth = 0 then begin Err := 'unbalanced )'; exit end;
          Dec(depth); Inc(i); prevQuant := False; Continue;
        end;
      '{':
        begin
          nx := #0;
          Inc(i);
          if (i > Length(P)) or not (P[i] in ['0'..'9']) then begin Err := 'bad {n,m} quantifier'; exit end;
          while (i <= Length(P)) and (P[i] in ['0'..'9']) do Inc(i);
          if (i <= Length(P)) and (P[i] = ',') then
          begin
            Inc(i);
            while (i <= Length(P)) and (P[i] in ['0'..'9']) do Inc(i);
          end;
          if (i > Length(P)) or (P[i] <> '}') then begin Err := 'bad {n,m} quantifier'; exit end;
          Inc(i);
          if (i <= Length(P)) and (P[i] in ['?','+']) then begin Err := 'lazy / possessive quantifiers are not supported'; exit end;
          prevQuant := True; Continue;
        end;
      '*', '+', '?':
        begin
          Inc(i);
          if (i <= Length(P)) and (P[i] in ['?','+']) then begin Err := 'lazy / possessive quantifiers are not supported'; exit end;
          prevQuant := True; Continue;
        end;
      '}', ']': begin Err := 'unescaped ' + c; exit end;
    end;
    Inc(i);
    prevQuant := False;
  end;
  if depth <> 0 then begin Err := 'unbalanced ('; exit end;
  if caps < 1 then begin Err := 'the first capture group (the multiplier code) is missing'; exit end;
  Result := True;
end;

procedure CREnsureDefaultFiles(const Dir: String);
var
  i: Integer;
  fn: String;
  S: TStringList;
begin
  if not DirectoryExists(Dir) then
    if not ForceDirectories(Dir) then exit;
  for i := 0 to CR_DEFAULT_COUNT - 1 do
  begin
    fn := IncludeTrailingPathDelimiter(Dir) + CRDefaultName(i);
    if FileExists(fn) then Continue;
    S := TStringList.Create;
    try
      S.Text := CRDefaultText(i);
      try S.SaveToFile(fn) except end;
    finally
      S.Free;
    end;
  end;
end;

{ ---------- TCRResult ---------- }

constructor TCRResult.Create;
begin
  inherited Create;
  SetLength(Bands, 0);
end;

destructor TCRResult.Destroy;
begin
  Clear;
  inherited Destroy;
end;

procedure TCRResult.Clear;
var
  i: Integer;
begin
  for i := 0 to High(Bands) do Bands[i].Codes.Free;
  SetLength(Bands, 0);
  Qso := 0; Points := 0; Mults := 0; MultTotal := 0; Dupes := 0; Score := 0;
end;

{ ---------- TCRExpr ---------- }

function TCRExpr.Compile(const S: String; out Err: String): Boolean;
var
  i, n, op, k: Integer;
  out_: array of record Kind: Char; Num: Double; Idx: Integer end;
  stack: array of Char;
  expectOperand: Boolean;
  c: Char;
  id, numS: String;
  d: Double;

  procedure Emit(K: Char; N: Double; I: Integer);
  begin
    SetLength(out_, Length(out_) + 1);
    out_[High(out_)].Kind := K; out_[High(out_)].Num := N; out_[High(out_)].Idx := I;
  end;
  function Prec(O: Char): Integer;
  begin
    case O of
      '+', '-': Result := 1;
      '*', '/': Result := 2;
      'u': Result := 3;
      else Result := 0;
    end;
  end;
  procedure PopWhile(O: Char);
  begin
    while (Length(stack) > 0) and (stack[High(stack)] <> '(') and
          ((Prec(stack[High(stack)]) > Prec(O)) or ((Prec(stack[High(stack)]) = Prec(O)) and (O <> 'u'))) do
    begin
      Emit(stack[High(stack)], 0, 0);
      SetLength(stack, Length(stack) - 1);
    end;
  end;
  procedure Push(O: Char);
  begin
    SetLength(stack, Length(stack) + 1);
    stack[High(stack)] := O;
  end;

begin
  Result := False;
  Err := '';
  SetLength(out_, 0); SetLength(stack, 0);
  expectOperand := True;
  i := 1; n := Length(S);
  while i <= n do
  begin
    c := S[i];
    if c in [' ', #9] then begin Inc(i); Continue end;
    if c in ['0'..'9', '.'] then
    begin
      if not expectOperand then begin Err := 'operator expected at ' + IntToStr(i); exit end;
      numS := '';
      while (i <= n) and (S[i] in ['0'..'9', '.']) do begin numS := numS + S[i]; Inc(i) end;
      if (numS = '.') or (Pos('.', numS) <> LastDelimiter('.', numS)) then begin Err := 'bad number ' + numS; exit end;
      d := StrToFloatDef(StringReplace(numS, '.', DefaultFormatSettings.DecimalSeparator, []), -1);
      if d < 0 then begin Err := 'bad number ' + numS; exit end;
      Emit('n', d, 0);
      expectOperand := False;
      Continue;
    end;
    if c in ['A'..'Z', 'a'..'z', '_'] then
    begin
      if not expectOperand then begin Err := 'operator expected at ' + IntToStr(i); exit end;
      id := '';
      while (i <= n) and (S[i] in ['A'..'Z', 'a'..'z', '_', '0'..'9']) do begin id := id + S[i]; Inc(i) end;
      k := -1;
      for op := 0 to High(CR_VARS) do
        if SameText(CR_VARS[op], id) then k := op;
      if k < 0 then begin Err := 'unknown variable ' + id; exit end;
      Emit('v', 0, k);
      expectOperand := False;
      Continue;
    end;
    case c of
      '+', '-', '*', '/':
        begin
          if expectOperand then
          begin
            if c = '-' then begin PopWhile('u'); Push('u') end   // unary minus
            else begin Err := 'operand expected at ' + IntToStr(i); exit end;
          end
          else
          begin
            PopWhile(c); Push(c); expectOperand := True;
          end;
        end;
      '(':
        begin
          if not expectOperand then begin Err := 'operator expected at ' + IntToStr(i); exit end;
          Push('(');
        end;
      ')':
        begin
          if expectOperand then begin Err := 'operand expected at ' + IntToStr(i); exit end;
          while (Length(stack) > 0) and (stack[High(stack)] <> '(') do
          begin Emit(stack[High(stack)], 0, 0); SetLength(stack, Length(stack) - 1) end;
          if Length(stack) = 0 then begin Err := 'unbalanced )'; exit end;
          SetLength(stack, Length(stack) - 1);
        end;
      else begin Err := 'character not allowed: ' + c; exit end;
    end;
    Inc(i);
  end;
  if expectOperand then begin Err := 'expression ends too early'; exit end;
  while Length(stack) > 0 do
  begin
    if stack[High(stack)] = '(' then begin Err := 'unbalanced ('; exit end;
    Emit(stack[High(stack)], 0, 0);
    SetLength(stack, Length(stack) - 1);
  end;
  SetLength(FTok, Length(out_));
  for i := 0 to High(out_) do
  begin
    FTok[i].Kind := out_[i].Kind; FTok[i].Num := out_[i].Num; FTok[i].Idx := out_[i].Idx;
  end;
  Result := True;
end;

function TCRExpr.Eval(const Vars: array of Double): Double;
var
  st: array of Double;
  sp, i: Integer;
  a, b: Double;
begin
  SetLength(st, Length(FTok) + 1);
  sp := 0;
  for i := 0 to High(FTok) do
    case FTok[i].Kind of
      'n': begin st[sp] := FTok[i].Num; Inc(sp) end;
      'v': begin
             if FTok[i].Idx <= High(Vars) then st[sp] := Vars[FTok[i].Idx] else st[sp] := 0;
             Inc(sp);
           end;
      'u': st[sp - 1] := -st[sp - 1];
      else
        begin
          b := st[sp - 1]; a := st[sp - 2]; Dec(sp);
          case FTok[i].Kind of
            '+': st[sp - 1] := a + b;
            '-': st[sp - 1] := a - b;
            '*': st[sp - 1] := a * b;
            '/': if b = 0 then st[sp - 1] := 0 else st[sp - 1] := a / b;   // division by zero = 0
          end;
        end;
    end;
  if sp = 1 then Result := st[0] else Result := 0;
end;

function TCRExpr.UsesVar(Idx: Integer): Boolean;
var
  i: Integer;
begin
  Result := False;
  for i := 0 to High(FTok) do
    if (FTok[i].Kind = 'v') and (FTok[i].Idx = Idx) then Result := True;
end;

{ ---------- TContestRule ---------- }

constructor TContestRule.Create;
begin
  inherited Create;
  BandNames := TStringList.Create;
  BandLabels := TStringList.Create;
  Codes := TStringList.Create;
  CodeSet := TStringList.Create;
  CodeSet.Sorted := True; CodeSet.CaseSensitive := True; CodeSet.Duplicates := dupIgnore;
  ModePoints := TStringList.Create;
  BandPoints := TStringList.Create;
  Formula := TCRExpr.Create;
  Scope := crsBand;
  Order := croFile;
  PointsDefault := 1;
  Priority := 0;
  FormulaStr := 'QSOPOINTS*MULTS';
  DisplayType := 'flat';
  FmtHeader := ''; FmtLine := '{label:-5}: {qso:3} QSO / {mult:2} Mult [{codes}]';
  FmtSeparator := '----------------------------------';
  FmtTotal := 'Total Score: {qso} QSO x {mult} Mult = {score}';
  FmtTotal2 := '';
  NormNoSpace := False; NormUpper := False;
  Valid := False;
end;

destructor TContestRule.Destroy;
var
  q: Integer;
begin
  for q := 0 to High(PointRules) do
  begin
    PointRules[q].Codes.Free; PointRules[q].Modes.Free; PointRules[q].Bands.Free; PointRules[q].ValueRe.Free;
  end;
  BandPoints.Free;
  Match.Free; Extract.Free; BandNames.Free; BandLabels.Free; Codes.Free; CodeSet.Free; ModePoints.Free; Formula.Free;
  inherited Destroy;
end;

procedure TContestRule.AddProblem(Line: Integer; const Msg: String);
begin
  SetLength(FProblems, Length(FProblems) + 1);
  FProblems[High(FProblems)].FileName := ExtractFileName(FFileName);
  FProblems[High(FProblems)].Line := Line;
  FProblems[High(FProblems)].Msg := Msg;
end;

function TContestRule.ProblemCount: Integer;
begin
  Result := Length(FProblems);
end;

function TContestRule.ProblemText(I: Integer): String;
begin
  Result := FProblems[I].FileName + ':' + IntToStr(FProblems[I].Line) + ': ' + FProblems[I].Msg;
end;

function TContestRule.FileName: String;
begin
  Result := FFileName;
end;

function TContestRule.NeedMode: Boolean;
var
  q: Integer;
begin
  Result := (Scope = crsBandMode) or (ModePoints.Count > 0);
  for q := 0 to High(PointRules) do
    if PointRules[q].Modes <> nil then Result := True;
end;

function TContestRule.NeedDupes: Boolean;
begin
  Result := Formula.UsesVar(3) or (Pos('{dupes', LowerCase(FmtTotal + FmtTotal2 + FmtHeader)) > 0);
end;

function TContestRule.BandIndex(const B: String): Integer;
var
  i: Integer;
begin
  Result := -1;
  for i := 0 to BandNames.Count - 1 do
    if BandNames[i] = B then begin Result := i; exit end;
end;

function TContestRule.LoadFromFile(const AFile: String): Boolean;
var
  L: TStringList;
  i, p, code0: Integer;
  line, sec, key, val, err, cdir, s: String;
  seen: TStringList;
  P2: TStringList;
  j: Integer;
  SeenC: TStringList;          // codes added so far (sorted: duplicate test without a linear search)

  procedure AddCode(const T: String);
  var q: Integer;
  begin
    if SeenC.Find(T, q) then exit;
    SeenC.Add(T);
    Codes.Add(T);
  end;
  function Get(const K: String; out V: String): Boolean;
  begin
    Result := seen.IndexOfName(LowerCase(K)) >= 0;
    if Result then V := seen.Values[LowerCase(K)] else V := '';
  end;
  function Line_(const K: String): Integer;
  var q: Integer;
  begin
    Result := 0;
    q := P2.IndexOfName(LowerCase(K));
    if q >= 0 then Result := StrToIntDef(P2.ValueFromIndex[q], 0);
  end;
  function ReadCodesFile(const FN: String): Boolean;
  var
    F: TStringList;
    k, q: Integer;
    t: String;
  begin
    Result := False;
    F := TStringList.Create;
    try
      try
        F.LoadFromFile(cdir + FN);
      except
        AddProblem(Line_('mults.codes'), 'cannot read codes file ' + FN);
        exit;
      end;
      for k := 0 to F.Count - 1 do
      begin
        t := F[k];
        if (k = 0) and (Copy(t, 1, 3) = #$EF#$BB#$BF) then Delete(t, 1, 3);
        q := Pos('#', t); if q > 0 then t := Copy(t, 1, q - 1);
        t := Trim(t);
        if t = '' then Continue;
        q := Pos(',', t); if q > 0 then t := Trim(Copy(t, 1, q - 1));   // "code,name,group": only the code
        AddCode(t);
        if Codes.Count > CR_MAX_CODES then begin AddProblem(Line_('mults.codes'), 'too many codes'); exit end;
      end;
      Result := True;
    finally
      F.Free;
    end;
  end;
  function ValidSource(const S: String): Boolean;
  var k: Integer;
  begin
    Result := False;
    for k := 0 to High(CR_SOURCES) do if CR_SOURCES[k] = S then Result := True;
  end;

begin
  Result := False;
  FFileName := AFile;
  SetLength(FProblems, 0);
  Valid := False;
  FileTime := FileAge(AFile);
  cdir := ExtractFilePath(AFile);
  L := TStringList.Create;
  SeenC := TStringList.Create;
  SeenC.Sorted := True; SeenC.CaseSensitive := True;
  seen := TStringList.Create;      // "section.key=value"
  P2 := TStringList.Create;        // "section.key=line number"
  try
    try
      L.LoadFromFile(AFile);
    except
      AddProblem(0, 'cannot read the file');
      exit;
    end;
    sec := '';
    for i := 0 to L.Count - 1 do
    begin
      line := L[i];
      if (i = 0) and (Copy(line, 1, 3) = #$EF#$BB#$BF) then Delete(line, 1, 3);
      line := Trim(line);
      if (line = '') or (line[1] in [';', '#']) then Continue;
      if line[1] = '[' then
      begin
        p := Pos(']', line);
        if p = 0 then begin AddProblem(i + 1, 'section header without ]'); Continue end;
        sec := LowerCase(Trim(Copy(line, 2, p - 2)));
        Continue;
      end;
      p := Pos('=', line);
      if p = 0 then begin AddProblem(i + 1, 'line without ='); Continue end;
      key := LowerCase(Trim(Copy(line, 1, p - 1)));
      val := Trim(Copy(line, p + 1, MaxInt));
      // trailing "  ; comment" (a ; that follows a space) - patterns may contain ; only without a space before it
      p := Pos(' ;', val);
      if p > 0 then val := Trim(Copy(val, 1, p - 1));
      if sec = '' then begin AddProblem(i + 1, 'key outside a section'); Continue end;
      seen.Values[sec + '.' + key] := val;
      P2.Values[sec + '.' + key] := IntToStr(i + 1);
    end;

    // [Contest]
    if not Get('contest.name', Name) or (Name = '') then AddProblem(Line_('contest.name'), '[Contest] Name is required');
    if not Get('contest.match', MatchStr) or (MatchStr = '') then
      AddProblem(Line_('contest.match'), '[Contest] Match is required')
    else
    begin
      if CRCheckRegex('(' + MatchStr + ')', err) then
      begin
        Match := TRegExpr.Create;
        Match.ModifierI := True;
        try
          Match.Expression := MatchStr;
          Match.Compile;
        except
          on E: Exception do begin AddProblem(Line_('contest.match'), 'Match: ' + E.Message); FreeAndNil(Match) end;
        end;
      end
      else AddProblem(Line_('contest.match'), 'Match: ' + err);
    end;
    if Get('contest.priority', val) then
    begin
      System.Val(val, Priority, code0);
      if code0 <> 0 then AddProblem(Line_('contest.priority'), 'Priority must be an integer');
    end;

    // [Bands]
    if not Get('bands.list', val) or (val = '') then AddProblem(Line_('bands.list'), '[Bands] List is required')
    else
    begin
      s := val;
      while s <> '' do
      begin
        p := Pos(',', s);
        if p = 0 then begin key := Trim(s); s := '' end else begin key := Trim(Copy(s, 1, p - 1)); s := Copy(s, p + 1, MaxInt) end;
        if key = '' then Continue;
        p := Pos('/', key);
        if p > 0 then begin BandNames.Add(Trim(Copy(key, 1, p - 1))); BandLabels.Add(Trim(Copy(key, p + 1, MaxInt))) end
        else begin BandNames.Add(key); BandLabels.Add(key) end;
      end;
      if BandNames.Count = 0 then AddProblem(Line_('bands.list'), '[Bands] List is empty');
    end;

    // [Mults]
    if not Get('mults.source', Source) then Source := 'srx_string';
    Source := LowerCase(Source);
    if not ValidSource(Source) then AddProblem(Line_('mults.source'), 'Source not allowed: ' + Source);
    if Get('mults.normalize', val) then
    begin
      P2.Add('');   // keep the index stable (unused)
      s := LowerCase(val);
      NormNoSpace := Pos('nospace', s) > 0;
      NormUpper := Pos('upper', s) > 0;
      s := StringReplace(StringReplace(s, 'nospace', '', []), 'upper', '', []);
      s := StringReplace(s, ',', '', [rfReplaceAll]);
      if Trim(s) <> '' then AddProblem(Line_('mults.normalize'), 'Normalize: only nospace and upper are allowed');
    end;
    if not Get('mults.extract', ExtractStr) or (ExtractStr = '') then
      AddProblem(Line_('mults.extract'), '[Mults] Extract is required')
    else if not CRCheckRegex(ExtractStr, err) then
      AddProblem(Line_('mults.extract'), 'Extract: ' + err)
    else
    begin
      Extract := TRegExpr.Create;
      try
        Extract.Expression := ExtractStr;
        Extract.Compile;
      except
        on E: Exception do begin AddProblem(Line_('mults.extract'), 'Extract: ' + E.Message); FreeAndNil(Extract) end;
      end;
    end;
    if Get('mults.scope', val) then
    begin
      val := LowerCase(val);
      if val = 'band' then Scope := crsBand
      else if val = 'bandmode' then Scope := crsBandMode
      else if val = 'total' then Scope := crsTotal
      else AddProblem(Line_('mults.scope'), 'Scope must be band, bandmode or total');
    end;
    if Get('mults.order', val) then
    begin
      val := LowerCase(val);
      if val = 'file' then Order := croFile
      else if val = 'asc' then Order := croAsc
      else AddProblem(Line_('mults.order'), 'Order must be file or asc');
    end;
    if Get('mults.codes', val) and (val <> '') then
    begin
      if val[1] = '@' then
      begin
        if (Pos('/', val) > 0) or (Pos('\', val) > 0) or (Pos('..', val) > 0) then
          AddProblem(Line_('mults.codes'), 'Codes file must be in the same folder')
        else ReadCodesFile(Copy(val, 2, MaxInt));
      end
      else if LowerCase(Copy(val, 1, 3)) = 'db:' then
        CodesFromDb := UpperCase(Trim(Copy(val, 4, MaxInt)))
      else
      begin
        s := val;
        while s <> '' do
        begin
          p := Pos(',', s);
          if p = 0 then begin key := Trim(s); s := '' end else begin key := Trim(Copy(s, 1, p - 1)); s := Copy(s, p + 1, MaxInt) end;
          if key <> '' then AddCode(key);
        end;
      end;
    end;

    // [Points]
    if Get('points.default', val) then
    begin
      System.Val(val, PointsDefault, code0);
      if code0 <> 0 then AddProblem(Line_('points.default'), 'Default must be an integer');
    end;
    for j := 0 to seen.Count - 1 do
      if Copy(seen.Names[j], 1, 12) = 'points.mode.' then
      begin
        val := seen.ValueFromIndex[j];
        if StrToIntDef(val, MaxInt) = MaxInt then
          AddProblem(StrToIntDef(P2.Values[seen.Names[j]], 0), 'mode points must be an integer')
        else
          ModePoints.Values[UpperCase(Copy(seen.Names[j], 13, MaxInt))] := val;
      end;
    for j := 0 to seen.Count - 1 do
      if Copy(seen.Names[j], 1, 12) = 'points.band.' then
      begin
        val := seen.ValueFromIndex[j];
        if StrToIntDef(val, MaxInt) = MaxInt then
          AddProblem(StrToIntDef(P2.Values[seen.Names[j]], 0), 'band points must be an integer')
        else
          BandPoints.Values[UpperCase(Copy(seen.Names[j], 13, MaxInt))] := val;
      end;
    ParsePointRules(seen, P2);

    // [Score]
    if Get('score.formula', val) and (val <> '') then FormulaStr := val;
    if not Formula.Compile(FormulaStr, err) then AddProblem(Line_('score.formula'), 'Formula: ' + err);

    // [Display]
    if Get('display.type', val) then DisplayType := LowerCase(val);
    if not ((DisplayType = 'flat') or (DisplayType = 'hierarchy') or (DisplayType = 'matrix') or (DisplayType = 'none')) then
      AddProblem(Line_('display.type'), 'Type must be flat, hierarchy, matrix or none');
    if Get('display.layout', Layout) then
      if (Pos('/', Layout) > 0) or (Pos('\', Layout) > 0) or (Pos('..', Layout) > 0) then
      begin AddProblem(Line_('display.layout'), 'Layout file must be in the same folder'); Layout := '' end;
    if Get('display.header', val) then FmtHeader := val;
    if Get('display.line', val) then FmtLine := val;
    if Get('display.separator', val) then FmtSeparator := val;
    if Get('display.total', val) then FmtTotal := val;
    if Get('display.total2', val) then FmtTotal2 := val;

    PrepareCodes;
    Valid := (Length(FProblems) = 0) and (Match <> nil) and (Extract <> nil);
    Result := Valid;
  finally
    L.Free; seen.Free; P2.Free; SeenC.Free;
  end;
end;

procedure TContestRule.PrepareCodes;
var
  i: Integer;
begin
  CodeSet.Clear;
  for i := 0 to Codes.Count - 1 do
    CodeSet.AddObject(Codes[i], TObject(PtrInt(i)));      // Objects = position in the file order (SortCodes)
end;

function TContestRule.NormValue(const Raw: String): String;
begin
  Result := Raw;
  if NormNoSpace then Result := StringReplace(Result, ' ', '', [rfReplaceAll]);
  if NormUpper then Result := AsciiUpper(Result);
end;

function TContestRule.ExtractCode(const Raw: String; out Code: String): Boolean;
var
  v: String;
  k: Integer;
begin
  Result := False;
  Code := '';
  v := NormValue(Raw);
  if (v = '') or (Extract = nil) or (not Extract.Exec(v)) then exit;
  Code := Extract.Match[1];
  if Code = '' then exit;
  if CodeSet.Count > 0 then
    if not CodeSet.Find(Code, k) then begin Code := ''; exit end;
  Result := True;
end;

function TContestRule.PointsFor(const Mode: String): Integer;
var
  p: Integer;
begin
  p := ModePoints.IndexOfName(UpperCase(Mode));
  if p >= 0 then Result := StrToIntDef(ModePoints.ValueFromIndex[p], PointsDefault)
  else Result := PointsDefault;
end;

procedure TContestRule.ParsePointRules(Seen, P2: TStringList);
const
  PFX = 'points.rule.';
var
  nums: TStringList;
  j, q, n, ln: Integer;
  key, rest, fld, val, err, base: String;
  R: TCRPointRule;
  hasCond: Boolean;

  function Field(const F: String; out V: String): Boolean;
  begin
    Result := Seen.IndexOfName(base + F) >= 0;
    if Result then V := Seen.Values[base + F] else V := '';
  end;
  function LineOf(const F: String): Integer;
  begin
    Result := StrToIntDef(P2.Values[base + F], ln);
  end;
  function MakeList(const V: String; Up: Boolean): TStringList;
  var s2, k: String; p: Integer;
  begin
    Result := TStringList.Create;
    Result.CaseSensitive := True; Result.Sorted := True; Result.Duplicates := dupIgnore;
    s2 := V;
    while s2 <> '' do
    begin
      p := Pos(',', s2);
      if p = 0 then begin k := Trim(s2); s2 := '' end else begin k := Trim(Copy(s2, 1, p - 1)); s2 := Copy(s2, p + 1, MaxInt) end;
      if k <> '' then
      begin
        if Up then k := UpperCase(k);
        Result.Add(k);
      end;
    end;
  end;

begin
  nums := TStringList.Create;
  try
    nums.Sorted := True; nums.Duplicates := dupIgnore;
    for j := 0 to Seen.Count - 1 do
    begin
      key := Seen.Names[j];
      if Copy(key, 1, Length(PFX)) <> PFX then Continue;
      rest := Copy(key, Length(PFX) + 1, MaxInt);
      q := Pos('.', rest);
      if q = 0 then begin AddProblem(StrToIntDef(P2.Values[key], 0), 'Rule keys are Rule.N.Code / Value / Mode / Band / Points'); Continue end;
      n := StrToIntDef(Copy(rest, 1, q - 1), -1);
      fld := Copy(rest, q + 1, MaxInt);
      if (n < 1) or (n > 999) then begin AddProblem(StrToIntDef(P2.Values[key], 0), 'Rule number must be 1..999'); Continue end;
      if (fld <> 'code') and (fld <> 'value') and (fld <> 'mode') and (fld <> 'band') and (fld <> 'points') then
        AddProblem(StrToIntDef(P2.Values[key], 0), 'unknown key Rule.' + IntToStr(n) + '.' + fld + ' (Code, Value, Mode, Band, Points)')
      else
        nums.Add(Format('%.4d', [n]));
    end;
    for j := 0 to nums.Count - 1 do
    begin
      n := StrToInt(nums[j]);
      base := PFX + IntToStr(n) + '.';
      ln := 0;
      FillChar(R, SizeOf(R), 0);
      hasCond := False;
      if Field('points', val) then
      begin
        ln := LineOf('points');
        if (val <> '') and (val[1] = '+') then begin R.IsAdd := True; Delete(val, 1, 1) end;
        if StrToIntDef(val, MaxInt) = MaxInt then AddProblem(ln, 'Rule.' + IntToStr(n) + '.Points must be an integer (+n adds)')
        else R.Pts := StrToInt(val);
      end
      else AddProblem(0, 'Rule.' + IntToStr(n) + '.Points is required');
      if Field('code', val) and (val <> '') then begin R.Codes := MakeList(val, False); hasCond := True end;
      if Field('mode', val) and (val <> '') then begin R.Modes := MakeList(val, True); hasCond := True end;
      if Field('band', val) and (val <> '') then begin R.Bands := MakeList(val, True); hasCond := True end;
      if Field('value', val) and (val <> '') then
      begin
        hasCond := True;
        if not CRCheckRegex('(' + val + ')', err) then AddProblem(LineOf('value'), 'Rule.' + IntToStr(n) + '.Value: ' + err)
        else
        begin
          R.ValueRe := TRegExpr.Create;
          try
            R.ValueRe.Expression := val;
            R.ValueRe.Compile;
          except
            on E: Exception do begin AddProblem(LineOf('value'), 'Rule.' + IntToStr(n) + '.Value: ' + E.Message); FreeAndNil(R.ValueRe) end;
          end;
        end;
      end;
      if not hasCond then AddProblem(ln, 'Rule.' + IntToStr(n) + ' needs at least one of Code, Value, Mode, Band');
      SetLength(PointRules, Length(PointRules) + 1);
      PointRules[High(PointRules)] := R;
    end;
  finally
    nums.Free;
  end;
end;

function TContestRule.PointsForRow(const Band, Mode, Raw: String): Integer;
var
  code: String;
begin
  if Length(PointRules) > 0 then ExtractCode(Raw, code) else code := '';
  Result := PointsForCode(Band, Mode, Raw, code);
end;

// Code = the multiplier code of Raw ('' = none), already found by ExtractCode (Compute extracts once per value)
function TContestRule.PointsForCode(const Band, Mode, Raw, Code: String): Integer;
var
  q, p, addSum: Integer;
  ub, um, vn: String;
  setDone, haveVn: Boolean;
begin
  ub := UpperCase(Band); um := UpperCase(Mode);
  Result := PointsDefault;
  p := BandPoints.IndexOfName(ub);
  if p >= 0 then Result := StrToIntDef(BandPoints.ValueFromIndex[p], Result);
  p := ModePoints.IndexOfName(um);
  if p >= 0 then Result := StrToIntDef(ModePoints.ValueFromIndex[p], Result);
  if Length(PointRules) = 0 then exit;
  addSum := 0;
  setDone := False;
  haveVn := False;
  vn := '';
  for q := 0 to High(PointRules) do
    with PointRules[q] do
    begin
      if (not IsAdd) and setDone then Continue;
      if (Modes <> nil) and (Modes.IndexOf(um) < 0) then Continue;
      if (Bands <> nil) and (Bands.IndexOf(ub) < 0) then Continue;
      if Codes <> nil then
        if (Code = '') or (Codes.IndexOf(Code) < 0) then Continue;
      if ValueRe <> nil then
      begin
        if not haveVn then begin vn := NormValue(Raw); haveVn := True end;
        if not ValueRe.Exec(vn) then Continue;
      end;
      if IsAdd then Inc(addSum, Pts) else begin Result := Pts; setDone := True end;
    end;
  Inc(Result, addSum);
end;

function TContestRule.BuildSql(const QuotedContest: String): String;
var
  m: String;
begin
  if NeedMode then m := 'mode, ' else m := '';
  Result := 'SELECT band, ' + m + Source + ' AS v, COUNT(*) AS c FROM cqrlog_main WHERE (contestname = ' +
    QuotedContest + ') AND rst_s NOT LIKE "%/Dupe" GROUP BY band, ' + m + Source;
end;

function TContestRule.Compute(const Rows: TCRRows; ADupes: Integer): TCRResult;
var
  i, b, k, pts: Integer;
  code: String;
  bandSets: array of TStringList;       // per band (Scope=band)
  modeSets: TStringList;                // band|mode -> object = TStringList (Scope=bandmode)
  allSet: TStringList;
  sset: TStringList;
  vars: array[0..3] of Double;
  mCount: Integer;
  keyS: String;
  memo, memoCodes: TStringList;         // value -> code (the same value comes once per band and mode)
  mq: Integer;

  procedure SortCodes(L: TStringList);
  var q, k: Integer; T: TStringList;
  begin
    if (Order = croFile) and (Codes.Count > 0) then
    begin
      // by the position in the code list: k log N lookups instead of (codes x k) comparisons
      T := TStringList.Create;
      try
        for q := 0 to L.Count - 1 do
          if CodeSet.Find(L[q], k) then T.AddObject(L[q], CodeSet.Objects[k]);
        T.CustomSort(@CRCompareIdx);
        L.Clear;
        for q := 0 to T.Count - 1 do L.Add(T[q]);
      finally T.Free end;
    end
    else
    begin
      L.Sorted := False; L.CustomSort(@CRCompareStr);
    end;
  end;

begin
  Result := TCRResult.Create;
  SetLength(Result.Bands, BandNames.Count);
  SetLength(bandSets, BandNames.Count);
  modeSets := TStringList.Create;
  modeSets.Sorted := True; modeSets.OwnsObjects := True;
  allSet := TStringList.Create;
  allSet.Sorted := True; allSet.Duplicates := dupIgnore; allSet.CaseSensitive := True;
  memo := TStringList.Create;
  memo.Sorted := True; memo.CaseSensitive := True;
  memoCodes := TStringList.Create;
  try
    for i := 0 to BandNames.Count - 1 do
    begin
      Result.Bands[i].Band := BandNames[i];
      Result.Bands[i].Lbl := BandLabels[i];
      Result.Bands[i].Qso := 0;
      Result.Bands[i].Points := 0;
      Result.Bands[i].Codes := TStringList.Create;
      bandSets[i] := TStringList.Create;
      bandSets[i].Sorted := True; bandSets[i].Duplicates := dupIgnore; bandSets[i].CaseSensitive := True;
    end;
    for i := 0 to High(Rows) do
    begin
      b := BandIndex(Rows[i].Band);
      if b < 0 then Continue;
      Inc(Result.Bands[b].Qso, Rows[i].Cnt);
      if memo.Find(Rows[i].Value, mq) then code := memoCodes[PtrInt(memo.Objects[mq])]
      else
      begin
        if not ExtractCode(Rows[i].Value, code) then code := '';
        memoCodes.Add(code);
        memo.AddObject(Rows[i].Value, TObject(PtrInt(memoCodes.Count - 1)));
      end;
      pts := PointsForCode(Rows[i].Band, Rows[i].Mode, Rows[i].Value, code);
      Inc(Result.Bands[b].Points, pts * Rows[i].Cnt);
      if code <> '' then
      begin
        bandSets[b].Add(code);
        allSet.Add(code);
        if Scope = crsBandMode then
        begin
          keyS := IntToStr(b) + '|' + Rows[i].Mode;
          k := modeSets.IndexOf(keyS);
          if k < 0 then
          begin
            sset := TStringList.Create;
            sset.Sorted := True; sset.Duplicates := dupIgnore; sset.CaseSensitive := True;
            modeSets.AddObject(keyS, sset);
          end
          else sset := TStringList(modeSets.Objects[k]);
          sset.Add(code);
        end;
      end;
    end;
    for i := 0 to BandNames.Count - 1 do
    begin
      Result.Bands[i].Codes.AddStrings(bandSets[i]);
      SortCodes(Result.Bands[i].Codes);
      if Result.Bands[i].Qso > 0 then
      begin
        Inc(Result.Qso, Result.Bands[i].Qso);
        Inc(Result.Points, Result.Bands[i].Points);
      end;
    end;
    case Scope of
      crsBand:
        for i := 0 to BandNames.Count - 1 do
          if Result.Bands[i].Qso > 0 then Inc(Result.Mults, Result.Bands[i].Codes.Count);
      crsBandMode:
        for i := 0 to modeSets.Count - 1 do
          Inc(Result.Mults, TStringList(modeSets.Objects[i]).Count);
      crsTotal:
        Result.Mults := allSet.Count;
    end;
    if CodeSet.Count > 0 then Result.MultTotal := CodeSet.Count else Result.MultTotal := allSet.Count;
    Result.Dupes := ADupes;
    vars[0] := Result.Qso; vars[1] := Result.Points; vars[2] := Result.Mults; vars[3] := ADupes;
    Result.Score := Formula.Eval(vars);
  finally
    for i := 0 to High(bandSets) do bandSets[i].Free;
    modeSets.Free;
    allSet.Free;
    memo.Free;
    memoCodes.Free;
  end;
end;

function TContestRule.FormatHeader: String;
begin
  Result := FmtHeader;
end;

function TContestRule.FormatBandLine(const B: TCRBandResult; Mults: Integer): String;
begin
  Result := CRFormat(FmtLine,
    ['band', 'label', 'qso', 'points', 'mult', 'codes'],
    [B.Band, B.Lbl, IntToStr(B.Qso), IntToStr(B.Points), IntToStr(Mults), B.Codes.CommaText]);
end;

function TContestRule.FormatTotal(R: TCRResult; Second: Boolean): String;
var
  t: String;
begin
  if Second then t := FmtTotal2 else t := FmtTotal;
  Result := CRFormat(t,
    ['qso', 'points', 'mult', 'multtotal', 'score', 'dupes'],
    [IntToStr(R.Qso), IntToStr(R.Points), IntToStr(R.Mults), IntToStr(R.MultTotal), CRNumToStr(R.Score), IntToStr(R.Dupes)]);
end;

{ ---------- TContestRuleManager ---------- }

constructor TContestRuleManager.Create(const ADir: String);
begin
  inherited Create;
  FDir := IncludeTrailingPathDelimiter(ADir);
  FRules := TList.Create;
end;

destructor TContestRuleManager.Destroy;
begin
  ClearRules;
  FRules.Free;
  inherited Destroy;
end;

procedure TContestRuleManager.ClearRules;
var
  i: Integer;
begin
  for i := 0 to FRules.Count - 1 do TContestRule(FRules[i]).Free;
  FRules.Clear;
  SetLength(FProblems, 0);
end;

function TContestRuleManager.GetRule(I: Integer): TContestRule;
begin
  Result := TContestRule(FRules[I]);
end;

function TContestRuleManager.DirSignature: String;
var
  SR: TSearchRec;
  L: TStringList;
  i: Integer;
begin
  L := TStringList.Create;
  try
    L.Sorted := True;
    if FindFirst(FDir + '*', faAnyFile and not faDirectory, SR) = 0 then
    begin
      repeat
        if (LowerCase(ExtractFileExt(SR.Name)) = '.ini') or (LowerCase(ExtractFileExt(SR.Name)) = '.txt') then
          L.Add(SR.Name + ':' + IntToStr(SR.Time) + ':' + IntToStr(SR.Size));
      until FindNext(SR) <> 0;
      FindClose(SR);
    end;
    Result := '';
    for i := 0 to L.Count - 1 do Result := Result + L[i] + '|';
  finally
    L.Free;
  end;
end;

procedure TContestRuleManager.Reload;
var
  SR: TSearchRec;
  R: TContestRule;
  i, j: Integer;
  names: TStringList;
begin
  ClearRules;
  names := TStringList.Create;
  try
    names.Sorted := True;
    if FindFirst(FDir + '*.ini', faAnyFile and not faDirectory, SR) = 0 then
    begin
      repeat names.Add(SR.Name) until FindNext(SR) <> 0;
      FindClose(SR);
    end;
    for i := 0 to names.Count - 1 do
    begin
      R := TContestRule.Create;
      try
        R.LoadFromFile(FDir + names[i]);
      except
        on E: Exception do
        begin
          R.Valid := False;
          SetLength(FProblems, Length(FProblems) + 1);
          FProblems[High(FProblems)].FileName := names[i];
          FProblems[High(FProblems)].Line := 0;
          FProblems[High(FProblems)].Msg := 'unexpected error: ' + E.Message;   // was swallowed silently
        end;
      end;
      for j := 0 to R.ProblemCount - 1 do
      begin
        SetLength(FProblems, Length(FProblems) + 1);
        FProblems[High(FProblems)].FileName := names[i];
        FProblems[High(FProblems)].Line := 0;
        FProblems[High(FProblems)].Msg := R.ProblemText(j);
      end;
      if R.Valid and (R.CodesFromDb <> '') and Assigned(FOnDbCodes) then
      begin
        // Codes=db:...: the host program supplies the codes (JARL master list)
        R.Codes.Free;
        R.Codes := FOnDbCodes(R.CodesFromDb);
        if R.Codes = nil then R.Codes := TStringList.Create;
        R.PrepareCodes;
      end;
      FRules.Add(R);
    end;
  finally
    names.Free;
  end;
  FSig := DirSignature;
  FHaveSig := True;
end;

function TContestRuleManager.CheckReload(MinIntervalMs: Integer): Boolean;
var
  now_: QWord;
begin
  Result := False;
  now_ := GetTickCount64;
  if (FLastCheck <> 0) and (now_ - FLastCheck < QWord(MinIntervalMs)) then exit;
  FLastCheck := now_;
  if (not FHaveSig) or (FSig <> DirSignature) then
  begin
    Reload;
    Result := True;
  end;
end;

function TContestRuleManager.FindRule(const ContestName: String): TContestRule;
var
  i: Integer;
  R: TContestRule;
begin
  Result := nil;
  for i := 0 to FRules.Count - 1 do
  begin
    R := TContestRule(FRules[i]);
    if not R.Valid then Continue;
    if R.Match.Exec(ContestName) then
      if (Result = nil) or (R.Priority > Result.Priority) then Result := R;
  end;
end;

function TContestRuleManager.Count: Integer;
begin
  Result := FRules.Count;
end;

function TContestRuleManager.ValidCount: Integer;
var
  i: Integer;
begin
  Result := 0;
  for i := 0 to FRules.Count - 1 do if TContestRule(FRules[i]).Valid then Inc(Result);
end;

function TContestRuleManager.ProblemCount: Integer;
begin
  Result := Length(FProblems);
end;

function TContestRuleManager.ProblemText(I: Integer): String;
begin
  Result := FProblems[I].Msg;
end;

end.
