{ The parts of the RBN telnet link that need no LCL and no sockets, so they can be tested on their own
  (tools/rbn-tests/rbntests.pas). Modelled on the CQRLOG 3.3.0 units uRbnLineFramer, uRbnLogin and uRbnReconnect
  and on the spot parser, but small and keeping the fork's single pass parsing.
    - TRbnLineFramer  : bytes of a telnet read -> complete lines; the unfinished tail waits for the next read
    - TRbnLogin       : answer the login prompt once per connection
    - TRbnReconnect   : reconnect delay 5, 10, 20 ... 300 s, never against the user's will
    - RbnParseSpotLine: "DX de SPOTTER-#:  freq  call  mode  nn dB ..." incl. the 6 digit VHF frequency that leaves
                        no space after the colon }
unit uRbnLink;

{$mode objfpc}{$H+}{$modeswitch advancedrecords}

interface

uses
  Classes, SysUtils, Generics.Collections;

const
  //a spot is about 80 characters; anything this long without a line end is not an RBN server
  RBN_MAX_LINE_LENGTH     = 1024;
  RBN_RECONNECT_FIRST_SEC = 5;
  RBN_RECONNECT_MAX_SEC   = 300;

type
  { TRbnLineFramer }
  //TLTelnetClient.GetMessage returns whatever has arrived: a spot can be cut anywhere, CR and LF can come in two reads,
  //one read can carry a dozen spots. Not thread safe, it belongs to the owner of the socket.
  TRbnLineFramer = class
  private
    FBuf : String;
  public
    //appends Chunk and adds every finished (CR or LF terminated, non empty) line to Lines
    procedure Feed(const Chunk : String; Lines : TStrings);
    //the unfinished tail: a login prompt does not end with a line end
    function  Pending : String;
    procedure Clear;
  end;

  { TRbnLogin }
  TRbnLogin = record
  private
    FAnswered : Boolean;
  public
    procedure Reset;     //on every connect
    //True once per connection: for the first text that is a prompt ("login:" or "Please enter your call:")
    function  WantsAnswer(const Text : String) : Boolean;
  end;

  { TRbnReconnect }
  TRbnReconnect = record
  private
    FWanted : Boolean;
    FDelay  : Integer;
  public
    procedure Init;
    procedure SetWanted(AWanted : Boolean);   //the user connects / disconnects
    function  Wanted : Boolean;
    function  NextDelaySec : Integer;         //delay to wait now; the one after it is twice as long, capped
    procedure Reset;                          //a connection that delivered data: start from the short delay again
  end;

  { TRbnWorkedIndex }
  //What the current log says about every DXCC entity, kept in memory so the RBN monitor needs no SQL per spot: one
  //GROUP BY query fills it (adif, band, mode, any QSL received, any LoTW confirmation), Level() answers like the four
  //"... LIMIT 1" queries RbnMonDXCCInfo used to run one after the other.
  TRbnWorkedIndex = class
  private
    FCountry : specialize TDictionary<String, Byte>;   //adif            -> 1
    FBand    : specialize TDictionary<String, Byte>;   //adif|band       -> 1
    FMode    : specialize TDictionary<String, Byte>;   //adif|band|mode  -> bit 1 worked, 2 QSL received, 4 LoTW
  public
    constructor Create;
    destructor  Destroy; override;
    procedure Clear;
    procedure Add(Adif : Integer; const Band, Mode : String; Qsl, Lotw : Boolean);
    //0 confirmed, 1 new country, 2 new band country, 3 new mode country, 4 QSL needed (the numbers of RbnMonDXCCInfo)
    function  Level(Adif : Integer; const Band, Mode : String; WithLoTW : Boolean) : Integer;
  end;

//True for "yyyy-mm-dd hh:nn" written exactly like that (digits only): such strings compare like the times they stand for
function RbnIsMinuteStamp(const S : String) : Boolean;

//False when Line is not a spot. Spotter has the skimmer suffix cut (DK9IP-#, W3LPL-2-# -> DK9IP, W3LPL)
function RbnParseSpotLine(const Line : String; out Spotter, Freq, Dx, Mode, Stren : String) : Boolean;

implementation

{ TRbnLineFramer }

procedure TRbnLineFramer.Feed(const Chunk : String; Lines : TStrings);
var
  i, st, len : Integer;
  work       : String;
begin
  if Chunk = '' then
    exit;
  work := FBuf + Chunk;
  len  := Length(work);
  st   := 1;
  for i := 1 to len do
    if (work[i] = #13) or (work[i] = #10) then
    begin
      if i > st then
        Lines.Add(Copy(work, st, i - st));
      st := i + 1
    end;
  if st > len then
    FBuf := ''
  else
    FBuf := Copy(work, st, len - st + 1);
  if Length(FBuf) > RBN_MAX_LINE_LENGTH then
    FBuf := ''
end;

function TRbnLineFramer.Pending : String;
begin
  Result := FBuf
end;

procedure TRbnLineFramer.Clear;
begin
  FBuf := ''
end;

{ TRbnLogin }

procedure TRbnLogin.Reset;
begin
  FAnswered := False
end;

function TRbnLogin.WantsAnswer(const Text : String) : Boolean;
var
  s : String;
begin
  Result := False;
  if FAnswered then
    exit;
  s := LowerCase(Text);
  if (Pos('please enter your call', s) > 0) or (Pos('login', s) > 0) then
  begin
    FAnswered := True;
    Result := True
  end
end;

{ TRbnReconnect }

procedure TRbnReconnect.Init;
begin
  FWanted := False;
  FDelay  := RBN_RECONNECT_FIRST_SEC
end;

procedure TRbnReconnect.SetWanted(AWanted : Boolean);
begin
  if AWanted and (not FWanted) then   //a new wish of the user starts with the short delay; repeating it changes nothing
    FDelay := RBN_RECONNECT_FIRST_SEC;
  FWanted := AWanted
end;

function TRbnReconnect.Wanted : Boolean;
begin
  Result := FWanted
end;

function TRbnReconnect.NextDelaySec : Integer;
begin
  Result := FDelay;
  FDelay := FDelay * 2;
  if FDelay > RBN_RECONNECT_MAX_SEC then
    FDelay := RBN_RECONNECT_MAX_SEC
end;

procedure TRbnReconnect.Reset;
begin
  FDelay := RBN_RECONNECT_FIRST_SEC
end;

{ TRbnWorkedIndex }

constructor TRbnWorkedIndex.Create;
begin
  FCountry := specialize TDictionary<String, Byte>.Create;
  FBand    := specialize TDictionary<String, Byte>.Create;
  FMode    := specialize TDictionary<String, Byte>.Create
end;

destructor TRbnWorkedIndex.Destroy;
begin
  FCountry.Free;
  FBand.Free;
  FMode.Free;
  inherited Destroy
end;

procedure TRbnWorkedIndex.Clear;
begin
  FCountry.Clear;
  FBand.Clear;
  FMode.Clear
end;

procedure TRbnWorkedIndex.Add(Adif : Integer; const Band, Mode : String; Qsl, Lotw : Boolean);
var
  a, k : String;
  f, o : Byte;
begin
  a := IntToStr(Adif);
  FCountry.AddOrSetValue(a, 1);
  FBand.AddOrSetValue(a + '|' + Band, 1);
  k := a + '|' + Band + '|' + Mode;
  f := 1;
  if Qsl then f := f or 2;
  if Lotw then f := f or 4;
  if FMode.TryGetValue(k, o) then
    f := f or o;
  FMode.AddOrSetValue(k, f)
end;

function TRbnWorkedIndex.Level(Adif : Integer; const Band, Mode : String; WithLoTW : Boolean) : Integer;
var
  a : String;
  f : Byte;
begin
  a := IntToStr(Adif);
  if FMode.TryGetValue(a + '|' + Band + '|' + Mode, f) then
  begin
    if ((f and 2) <> 0) or (WithLoTW and ((f and 4) <> 0)) then
      Result := 0
    else
      Result := 4
  end
  else if FBand.ContainsKey(a + '|' + Band) then
    Result := 3
  else if FCountry.ContainsKey(a) then
    Result := 2
  else
    Result := 1
end;

{ RbnIsMinuteStamp }

function RbnIsMinuteStamp(const S : String) : Boolean;
var
  i : Integer;
begin
  Result := False;
  if Length(S) <> 16 then
    exit;
  for i := 1 to 16 do
    case i of
      5, 8  : if S[i] <> '-' then exit;
      11    : if S[i] <> ' ' then exit;
      14    : if S[i] <> ':' then exit;
      else    if not (S[i] in ['0'..'9']) then exit
    end;
  Result := True
end;

{ RbnParseSpotLine }

function RbnParseSpotLine(const Line : String; out Spotter, Freq, Dx, Mode, Stren : String) : Boolean;
var
  i, Len, p, cp, o : Integer;
  wStart, wLen     : array[0..10] of Integer;
  w2               : String;
begin
  Result  := False;
  Spotter := ''; Freq := ''; Dx := ''; Mode := ''; Stren := '';
  Len := Length(Line);
  if Len < 10 then
    exit;
  //single pass word scan: "DX" "de" "SPOTTER-#:" ["freq"] "call" "mode" "nn" "dB" ...
  p := 0;
  i := 1;
  while (i <= Len) and (p < 10) do
  begin
    while (i <= Len) and (Line[i] <= ' ') do Inc(i);
    if i > Len then Break;
    wStart[p] := i;
    while (i <= Len) and (Line[i] > ' ') do Inc(i);
    wLen[p] := i - wStart[p];
    Inc(p)
  end;
  if p < 6 then
    exit;
  w2 := Copy(Line, wStart[2], wLen[2]);
  cp := Pos(':', w2);
  if (cp > 0) and (cp < Length(w2)) then
  begin
    //"HA1VHF-#:144433.50": a six digit frequency fills the column, there is no space after the colon
    Freq := Copy(w2, cp + 1, Length(w2) - cp);
    w2   := Copy(w2, 1, cp - 1);
    o    := 0                      //call, mode and strength are one word earlier than usual
  end
  else
    o := 1;
  if p < 6 + o then                //the last word used is number 5 + o
    exit;
  i := Pos('-', w2);
  if i > 0 then
    w2 := Copy(w2, 1, i - 1);
  if (w2 <> '') and (w2[Length(w2)] = ':') then
    SetLength(w2, Length(w2) - 1);
  Spotter := w2;
  if o = 1 then
    Freq := Copy(Line, wStart[3], wLen[3]);
  Dx    := Copy(Line, wStart[3 + o], wLen[3 + o]);
  Mode  := Copy(Line, wStart[4 + o], wLen[4 + o]);
  Stren := Copy(Line, wStart[5 + o], wLen[5 + o]);
  Result := (Spotter <> '') and (Freq <> '') and (Dx <> '')
end;

end.
