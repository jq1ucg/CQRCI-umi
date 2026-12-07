unit uAcagMult;

{ ACAG multiplier model (JCC city / JCG gun / AJA ku).  No LCL, no database:
  list parsing, code matching, per band / per prefecture counts and the view
  state string.  Used by fMultiCsvTable (ACAG and ACAG-Band tabs). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

const
  ACAG_BANDS = 12;
  AcagBandNames: array[0..ACAG_BANDS-1] of String = ('160M','80M','40M','30M',
    '20M','17M','15M','12M','10M','6M','2M','70CM');
  AcagBandLabels: array[0..ACAG_BANDS-1] of String = ('1.9','3.5','7','10',
    '14','18','21','24','28','50','144','430');

type
  TAcagKind = (akCity, akGun, akAja);

  TAcagItem = record
    Code, Roma, Name: String;
    Kind: TAcagKind;
    Pref: Integer;        // 1..47 (JARL prefecture number)
    Area: Integer;        // call area 0..9
  end;

  TAcagItems = array of TAcagItem;
  TIntArray = array of Integer;

  { TAcagModel }

  TAcagModel = class
  private
    FIdx: TStringList;                 // code -> item index (sorted)
    FPrefItems: array[1..47] of TIntArray;
    function PrefOfIndex(i: Integer): Integer;
  public
    Items: TAcagItems;
    Bands: array of String;            // per item ',40M,20M,'
    // view state (stored per contest)
    AcagOn: Boolean;
    PageIndex: Integer;                // last open tab of the multi window
    SelArea, SelPref: Integer;         // ACAG tab (-1 none)
    OpenPrefs: String;                 // ',18,19,' expanded prefectures of the ACAG tab
    BOpenAreas: String;                // ',1,2,' expanded areas of the ACAG-Band tab
    BSelArea, BSelPref: Integer;       // ACAG-Band tab selection
    WorkedOnly, MissingOnly: Boolean;
    constructor Create;
    destructor Destroy; override;
    procedure SetItems(const A: TAcagItems);
    procedure ClearWorked;
    procedure MarkCode(const Code, Band: String);
    procedure MarkToken(const Tok, Band: String);
    function  Count: Integer;
    function  IsWorked(i: Integer): Boolean;
    function  IsWorkedOn(i: Integer; const Band: String): Boolean;
    function  PrefItems(Pref: Integer): TIntArray;
    procedure PrefCounts(Pref: Integer; out Total, Worked: Integer);
    procedure AreaCounts(Area: Integer; out Total, Worked: Integer);
    procedure AllCounts(out Total, Worked: Integer);
    function  PrefBandWorked(Pref: Integer; const Band: String): Integer;
    function  AreaPrefs(Area: Integer): TIntArray;   // prefectures that have items
    function  StateToStr: String;
    procedure StateFromStr(const S: String);
    procedure ResetState;
    function  FindCode(const Code: String): Integer;
  end;

function AcagPrefToArea(Pref: Integer): Integer;
function AcagPrefName(Pref: Integer): String;
function AcagAreaName(Area: Integer): String;
function AcagAreaOrder(Pos: Integer): Integer;       // display order 1..9,0 -> area
function AcagKindName(K: TAcagKind): String;
function AcagKindFromStr(const S: String): TAcagKind;
// One line of a JARL list.  Returns True for a code line of ACodeLen digits.
function AcagParseLine(const Line: String; ACodeLen: Integer;
  out Code, Roma, Name: String; out Abolished: Boolean): Boolean;
// Parses a whole (UTF-8) list; abolished entries are skipped.
procedure AcagParseList(const Text: String; AKind: TAcagKind; ACodeLen: Integer;
  var A: TAcagItems);
// Candidate codes of one received exchange token ("59" / "599" prefix and the
// trailing power letter are optional).
procedure AcagCandidates(const Tok: String; Cand: TStrings);
function AcagInSet(const S: String; V: Integer): Boolean;

implementation

const
  PrefNames: array[1..47] of String = (
    '北海道','青森県','岩手県','秋田県','山形県','宮城県','福島県','新潟県','長野県',
    '東京都','神奈川県','千葉県','埼玉県','茨城県','栃木県','群馬県','山梨県',
    '静岡県','岐阜県','愛知県','三重県',
    '京都府','滋賀県','奈良県','大阪府','和歌山県','兵庫県',
    '富山県','福井県','石川県',
    '岡山県','島根県','山口県','鳥取県','広島県',
    '香川県','徳島県','愛媛県','高知県',
    '福岡県','佐賀県','長崎県','熊本県','大分県','宮崎県','鹿児島県','沖縄県');
  PrefAreas: array[1..47] of Integer = (
    8, 7,7,7,7,7,7, 0,0, 1,1,1,1,1,1,1,1, 2,2,2,2, 3,3,3,3,3,3,
    9,9,9, 4,4,4,4,4, 5,5,5,5, 6,6,6,6,6,6,6,6);
  AreaNames: array[0..9] of String = ('0 信越','1 関東','2 東海','3 近畿',
    '4 中国','5 四国','6 九州','7 東北','8 北海道','9 北陸');

function AcagPrefToArea(Pref: Integer): Integer;
begin
  if (Pref >= 1) and (Pref <= 47) then Result := PrefAreas[Pref] else Result := -1;
end;

function AcagPrefName(Pref: Integer): String;
begin
  if (Pref >= 1) and (Pref <= 47) then Result := PrefNames[Pref] else Result := '';
end;

function AcagAreaName(Area: Integer): String;
begin
  if (Area >= 0) and (Area <= 9) then Result := AreaNames[Area] else Result := '';
end;

function AcagAreaOrder(Pos: Integer): Integer;
begin
  Result := (Pos + 1) mod 10;         // 0..9 -> 1,2,..9,0
end;

function AcagKindName(K: TAcagKind): String;
begin
  case K of
    akCity: Result := 'JCC';
    akGun:  Result := 'JCG';
  else
    Result := 'AJA';
  end;
end;

function AcagKindFromStr(const S: String): TAcagKind;
begin
  if S = 'JCC' then Result := akCity
  else if S = 'JCG' then Result := akGun
  else Result := akAja;
end;

function AcagInSet(const S: String; V: Integer): Boolean;
begin
  Result := Pos(',' + IntToStr(V) + ',', S) > 0;
end;

function AcagParseLine(const Line: String; ACodeLen: Integer;
  out Code, Roma, Name: String; out Abolished: Boolean): Boolean;
var
  s, rest: String;
  i, e: Integer;
begin
  Result := False;
  Code := ''; Roma := ''; Name := ''; Abolished := False;
  s := Line;
  // leading tabs/blanks, optional '*' marker (abolished)
  i := 1;
  while (i <= Length(s)) and (s[i] in [' ', #9]) do Inc(i);
  if (i <= Length(s)) and (s[i] = '*') then
  begin
    Abolished := True;
    Inc(i);
    while (i <= Length(s)) and (s[i] in [' ', #9]) do Inc(i);
  end;
  e := i;
  while (e <= Length(s)) and (s[e] in ['0'..'9']) do Inc(e);
  if e - i <> ACodeLen then exit;
  if (e <= Length(s)) and not (s[e] in [' ', #9]) then exit;
  Code := Copy(s, i, ACodeLen);
  rest := Trim(Copy(s, e, Length(s)));
  if Pos('"', rest) > 0 then
  begin
    Abolished := True;
    rest := Trim(Copy(rest, 1, Pos('"', rest) - 1));
  end;
  // roman name, then kanji name (separated by tab or 2+ blanks)
  i := 1;
  while (i <= Length(rest)) and (rest[i] <> #9) and
        not ((rest[i] = ' ') and (i < Length(rest)) and (rest[i+1] = ' ')) do
    Inc(i);
  Roma := Trim(Copy(rest, 1, i - 1));
  Name := Trim(Copy(rest, i, Length(rest)));
  if Roma = '' then exit;
  if Name = '' then Name := Roma;
  Result := True;
end;

procedure AcagParseList(const Text: String; AKind: TAcagKind; ACodeLen: Integer;
  var A: TAcagItems);
var
  L: TStringList;
  i, n, pref, p1, p2: Integer;
  code, roma, nm, head, ln: String;
  ab: Boolean;

  function EndsWith(const S, Suf: String): Boolean;
  begin
    Result := (Length(S) >= Length(Suf)) and (Copy(S, Length(S) - Length(Suf) + 1, Length(Suf)) = Suf);
  end;

begin
  head := '';
  L := TStringList.Create;
  try
    L.Text := Text;
    n := Length(A);
    for i := 0 to L.Count - 1 do
    begin
      if AKind = akAja then
      begin
        // "札幌市(0101)": the city a following block of ku belongs to
        ln := Trim(L[i]);
        p1 := Pos('(', ln);
        p2 := Pos(')', ln);
        if (ln <> '') and not (ln[1] in ['0'..'9']) and (p1 > 1) and (p2 = p1 + 5) then
        begin
          head := Copy(ln, 1, p1 - 1);
          continue;
        end;
      end;
      if not AcagParseLine(L[i], ACodeLen, code, roma, nm, ab) then
      begin
        // the JCC list also carries the 23 Tokyo special wards with 6 digit numbers
        if (AKind <> akCity) or not AcagParseLine(L[i], 6, code, roma, nm, ab) then continue;
      end;
      if ab then continue;
      // display name: the lists carry the bare name (札幌), add the kind suffix (札幌市 / 阿寒郡 / 札幌市中央区)
      case AKind of
        akCity: if Length(code) = 6 then begin if not EndsWith(nm, '区') then nm := nm + '区' end
                else if not EndsWith(nm, '市') then nm := nm + '市';
        akGun:  if not (EndsWith(nm, '郡') or EndsWith(nm, '庁')) then nm := nm + '郡';
        akAja:  begin
                  if not EndsWith(nm, '区') then nm := nm + '区';
                  nm := head + nm;
                end;
      end;
      pref := StrToIntDef(Copy(code, 1, 2), 0);
      if AcagPrefToArea(pref) < 0 then continue;
      if n >= Length(A) then SetLength(A, n + 256);
      A[n].Code := code; A[n].Roma := roma; A[n].Name := nm;
      A[n].Kind := AKind; A[n].Pref := pref; A[n].Area := AcagPrefToArea(pref);
      Inc(n);
    end;
    SetLength(A, n);
  finally
    L.Free;
  end;
end;

procedure AcagCandidates(const Tok: String; Cand: TStrings);
var
  t, u: String;
  k: Integer;

  procedure AddC(const S: String);
  begin
    if (S <> '') and (Cand.IndexOf(S) < 0) then Cand.Add(S);
  end;

  procedure AddPrefixVariants(const S: String);
  begin
    AddC(S);
    if Copy(S, 1, 3) = '599' then AddC(Copy(S, 4, Length(S)));
    if Copy(S, 1, 2) = '59' then AddC(Copy(S, 3, Length(S)));
  end;

begin
  Cand.Clear;
  t := '';
  for k := 1 to Length(Tok) do
    if Tok[k] <> ' ' then t := t + UpCase(Tok[k]);
  if t = '' then exit;
  AddPrefixVariants(t);
  u := t;
  if (Length(u) > 1) and (u[Length(u)] in ['A'..'Z']) then
  begin
    SetLength(u, Length(u) - 1);
    AddPrefixVariants(u);
  end;
end;

{ TAcagModel }

constructor TAcagModel.Create;
begin
  FIdx := TStringList.Create;
  FIdx.Sorted := True;
  FIdx.Duplicates := dupIgnore;
  ResetState;
end;

destructor TAcagModel.Destroy;
begin
  FIdx.Free;
  inherited Destroy;
end;

procedure TAcagModel.ResetState;
begin
  PageIndex := 0;
  SelArea := -1; SelPref := -1;
  OpenPrefs := ',';
  BOpenAreas := ',1,';                 // ACAG-Band starts on Kanagawa
  BSelArea := 1; BSelPref := 11;
  WorkedOnly := False; MissingOnly := False;
end;

function TAcagModel.PrefOfIndex(i: Integer): Integer;
begin
  Result := Items[i].Pref;
end;

procedure TAcagModel.SetItems(const A: TAcagItems);
var
  i, p: Integer;
  cnt: array[1..47] of Integer;
begin
  Items := A;
  SetLength(Bands, Length(Items));
  FIdx.Clear;
  for p := 1 to 47 do SetLength(FPrefItems[p], 0);
  FillChar(cnt, SizeOf(cnt), 0);
  for i := 0 to High(Items) do
  begin
    FIdx.AddObject(Items[i].Code, TObject(PtrInt(i)));
    p := Items[i].Pref;
    if (p >= 1) and (p <= 47) then
    begin
      if cnt[p] >= Length(FPrefItems[p]) then SetLength(FPrefItems[p], cnt[p] + 64);
      FPrefItems[p][cnt[p]] := i;
      Inc(cnt[p]);
    end;
  end;
  for p := 1 to 47 do SetLength(FPrefItems[p], cnt[p]);
  ClearWorked;
end;

procedure TAcagModel.ClearWorked;
var
  i: Integer;
begin
  for i := 0 to High(Bands) do Bands[i] := '';
end;

function TAcagModel.Count: Integer;
begin
  Result := Length(Items);
end;

function TAcagModel.FindCode(const Code: String): Integer;
var
  k: Integer;
begin
  k := FIdx.IndexOf(Code);
  if k < 0 then Result := -1 else Result := PtrInt(FIdx.Objects[k]);
end;

procedure TAcagModel.MarkCode(const Code, Band: String);
var
  i: Integer;
begin
  i := FindCode(Code);
  if i < 0 then exit;
  if Bands[i] = '' then Bands[i] := ',';
  if Pos(',' + Band + ',', Bands[i]) = 0 then Bands[i] := Bands[i] + Band + ',';
end;

procedure TAcagModel.MarkToken(const Tok, Band: String);
var
  C: TStringList;
  k: Integer;
begin
  C := TStringList.Create;
  try
    AcagCandidates(Tok, C);
    for k := 0 to C.Count - 1 do
      if FindCode(C[k]) >= 0 then
      begin
        MarkCode(C[k], Band);
        exit;
      end;
  finally
    C.Free;
  end;
end;

function TAcagModel.IsWorked(i: Integer): Boolean;
begin
  Result := (i >= 0) and (i < Length(Bands)) and (Bands[i] <> '');
end;

function TAcagModel.IsWorkedOn(i: Integer; const Band: String): Boolean;
begin
  Result := IsWorked(i) and (Pos(',' + Band + ',', Bands[i]) > 0);
end;

function TAcagModel.PrefItems(Pref: Integer): TIntArray;
begin
  if (Pref >= 1) and (Pref <= 47) then Result := FPrefItems[Pref]
  else SetLength(Result, 0);
end;

procedure TAcagModel.PrefCounts(Pref: Integer; out Total, Worked: Integer);
var
  a: TIntArray;
  i: Integer;
begin
  a := PrefItems(Pref);
  Total := Length(a);
  Worked := 0;
  for i := 0 to High(a) do
    if IsWorked(a[i]) then Inc(Worked);
end;

procedure TAcagModel.AreaCounts(Area: Integer; out Total, Worked: Integer);
var
  p, t, w: Integer;
begin
  Total := 0; Worked := 0;
  for p := 1 to 47 do
    if AcagPrefToArea(p) = Area then
    begin
      PrefCounts(p, t, w);
      Inc(Total, t); Inc(Worked, w);
    end;
end;

procedure TAcagModel.AllCounts(out Total, Worked: Integer);
var
  p, t, w: Integer;
begin
  Total := 0; Worked := 0;
  for p := 1 to 47 do
  begin
    PrefCounts(p, t, w);
    Inc(Total, t); Inc(Worked, w);
  end;
end;

function TAcagModel.PrefBandWorked(Pref: Integer; const Band: String): Integer;
var
  a: TIntArray;
  i: Integer;
begin
  a := PrefItems(Pref);
  Result := 0;
  for i := 0 to High(a) do
    if IsWorkedOn(a[i], Band) then Inc(Result);
end;

function TAcagModel.AreaPrefs(Area: Integer): TIntArray;
var
  p, n: Integer;
begin
  SetLength(Result, 47);
  n := 0;
  for p := 1 to 47 do
    if (AcagPrefToArea(p) = Area) and (Length(FPrefItems[p]) > 0) then
    begin
      Result[n] := p;
      Inc(n);
    end;
  SetLength(Result, n);
end;

function TAcagModel.StateToStr: String;
begin
  Result := Format('on=%d;tab=%d;area=%d;pref=%d;open=%s;bopen=%s;barea=%d;bpref=%d;wo=%d;mo=%d',
    [Ord(AcagOn), PageIndex, SelArea, SelPref, OpenPrefs, BOpenAreas, BSelArea, BSelPref,
     Ord(WorkedOnly), Ord(MissingOnly)]);
end;

procedure TAcagModel.StateFromStr(const S: String);
var
  L: TStringList;
  i, p: Integer;
  k, v: String;
  function IV(const x: String; d, lo, hi: Integer): Integer;
  begin
    Result := StrToIntDef(x, d);
    if (Result < lo) or (Result > hi) then Result := d;
  end;
  function SetStr(const x: String): String;
  var
    j: Integer;
    c: Char;
  begin
    // keep only digits and commas, always framed by commas
    Result := ',';
    for j := 1 to Length(x) do
    begin
      c := x[j];
      if c in ['0'..'9'] then Result := Result + c
      else if (c = ',') and (Result[Length(Result)] <> ',') then Result := Result + c;
    end;
    if Result[Length(Result)] <> ',' then Result := Result + ',';
  end;
begin
  ResetState;
  AcagOn := False;
  if S = '' then exit;
  L := TStringList.Create;
  try
    L.Delimiter := ';';
    L.StrictDelimiter := True;
    L.DelimitedText := S;
    for i := 0 to L.Count - 1 do
    begin
      p := Pos('=', L[i]);
      if p < 2 then continue;
      k := Copy(L[i], 1, p - 1);
      v := Copy(L[i], p + 1, Length(L[i]));
      if k = 'on' then AcagOn := v = '1'
      else if k = 'tab' then PageIndex := IV(v, 0, 0, 3)
      else if k = 'area' then SelArea := IV(v, -1, -1, 9)
      else if k = 'pref' then SelPref := IV(v, -1, -1, 47)
      else if k = 'open' then OpenPrefs := SetStr(v)
      else if k = 'bopen' then BOpenAreas := SetStr(v)
      else if k = 'barea' then BSelArea := IV(v, -1, -1, 9)
      else if k = 'bpref' then BSelPref := IV(v, -1, -1, 47)
      else if k = 'wo' then WorkedOnly := v = '1'
      else if k = 'mo' then MissingOnly := v = '1';
    end;
    if WorkedOnly and MissingOnly then MissingOnly := False;
  finally
    L.Free;
  end;
end;

end.
