{ POTA spot lookup (pota.app).

  The New QSO "POTA" button asks pota.app for the current activator spots (one JSON array, there is
  NO per-callsign endpoint: the pota.app web site itself loads the whole list and filters it), looks
  for the callsign typed in the Call field and returns the park reference and the park name of the
  best matching spot.

  Endpoint: https://api.pota.app/v1/spots is what the pota.app web page uses (its JavaScript never calls
  the older /spot/activator any more, which still answers). The lookup tries /v1/spots first and falls
  back to /spot/activator when that fails or does not answer with a JSON array.

  Matching (as the web page does): the call is compared with `activator` and with every entry of the
  comma separated `operators` list (club/multi operator activations are spotted with the club call).
  An exact match (ignoring case) wins over a match of the main call only (JK1DUL/1 <-> JK1DUL); among
  candidates of the same kind a spot that is not marked QRT (comments match /QRT|\bhunting\b/i, the
  web page's own test) wins over a QRT one, then the newest `spotTime`. Spots with a non-zero `invalid`
  or without `reference` are ignored. Park name = `name` (`parkName` as fallback).

  Speed: the request asks for gzip (`Accept-Encoding: gzip`, decoded here) and the downloaded list is
  kept for 30 s, so a second press for another call costs no download; when the call is not in a
  cached list the list is fetched again once before answering "not found".

  No LCL/DB units here, so tools/pota-tests/potatests.pas can test it:
    fpc -Fu../../src -Fu../../src/synapse -FU/tmp/potat -FE/tmp/potat potatests.pas
}
unit uPotaSpot;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

const
  C_POTA_SPOT_URL        = 'https://api.pota.app/v1/spots';
  C_POTA_SPOT_URL_LEGACY = 'https://api.pota.app/spot/activator';
  C_POTA_CACHE_MS        = 30000;

type
  TPotaSpot = record
    Activator : String;
    Reference : String;   // e.g. JP-2164
    ParkName  : String;   // e.g. Fukui Prefectural Children's Science Museum(Angel Land Fukui)
    SpotTime  : String;
  end;

{ Main callsign of a portable call: the longest part between the slashes
  (JA1/K1ABC/P -> K1ABC, JK1DUL/1 -> JK1DUL). Upper case. }
function PotaMainCall(const Call : String) : String;

{ Looks for Call in the spot list Json (rules in the unit header). ParseOk is False when Json is not
  a JSON array (the caller treats it as a failed download). Result is True when a spot was found. }
function PotaFindSpot(const Json, Call : String; out Spot : TPotaSpot; out ParseOk : Boolean) : Boolean;

{ "JP-2164 Park name" (the park number alone when the name is empty) }
function PotaCommentText(const Spot : TPotaSpot) : String;

{ Decodes a gzip file image (header, deflate data, trailer). False when it is not valid gzip. }
function PotaGunzip(const Data : RawByteString; out Plain : RawByteString) : Boolean;

{ Downloads Url (gzip accepted). Json = the answer body. Err = reason when False (connection, HTTP
  status, bad gzip). MaxCacheAgeMs > 0: an answer of the same Url that is not older is returned
  without a download (FromCache = True); 0 = always download. }
function PotaFetchSpots(const Url, ProxyHost, ProxyPort, ProxyUser, ProxyPass : String;
                        TimeoutMs, MaxCacheAgeMs : Integer;
                        out Json, Err : String; out FromCache : Boolean) : Boolean;

{ same, with the User-Agent chosen by the caller (the SOTA API asks for an identifiable client) }
function PotaFetchSpotsUA(const Url, UserAgent, ProxyHost, ProxyPort, ProxyUser, ProxyPass : String;
                          TimeoutMs, MaxCacheAgeMs : Integer;
                          out Json, Err : String; out FromCache : Boolean) : Boolean;

{ The whole lookup of the button: Url '' or C_POTA_SPOT_URL = /v1/spots with the /spot/activator
  fallback, any other Url is used alone. Result False = the spot list could not be obtained (Err says
  why); True = answered, Found tells whether Call has a spot. ForceFresh = ignore the cached list
  (use it for "Retry"). }
function PotaLookup(const Url, ProxyHost, ProxyPort, ProxyUser, ProxyPass, Call : String;
                    TimeoutMs : Integer; ForceFresh : Boolean;
                    out Spot : TPotaSpot; out Found : Boolean; out Err : String) : Boolean;

{ same, with an explicit list of URLs tried in this order (tests) }
function PotaLookupUrls(const Urls : array of String; const ProxyHost, ProxyPort, ProxyUser, ProxyPass,
                        Call : String; TimeoutMs : Integer; ForceFresh : Boolean;
                        out Spot : TPotaSpot; out Found : Boolean; out Err : String) : Boolean;

{ forget the cached list (tests) }
procedure PotaClearCache;

implementation

uses
  httpsend, blcksock, ssl_openssl, ssl_openssl_lib, fpjson, jsonparser, zstream, StrUtils;

const
  C_CACHE_SLOTS = 4;

var
  GCacheUrl  : array[0..C_CACHE_SLOTS - 1] of String;
  GCacheJson : array[0..C_CACHE_SLOTS - 1] of String;
  GCacheTick : array[0..C_CACHE_SLOTS - 1] of QWord;
  GCacheNext : Integer = 0;

procedure PotaClearCache;
var
  i : Integer;
begin
  for i := 0 to C_CACHE_SLOTS - 1 do
  begin
    GCacheUrl[i] := '';
    GCacheJson[i] := '';
    GCacheTick[i] := 0
  end;
  GCacheNext := 0
end;

function CacheFind(const Url : String) : Integer;
var
  i : Integer;
begin
  Result := -1;
  for i := 0 to C_CACHE_SLOTS - 1 do
    if (GCacheUrl[i] = Url) and (GCacheJson[i] <> '') then
    begin
      Result := i;
      exit
    end
end;

procedure CacheStore(const Url, Json : String);
var
  i : Integer;
begin
  i := CacheFind(Url);
  if i < 0 then
  begin
    i := GCacheNext;
    GCacheNext := (GCacheNext + 1) mod C_CACHE_SLOTS
  end;
  GCacheUrl[i] := Url;
  GCacheJson[i] := Json;
  GCacheTick[i] := GetTickCount64
end;

function PotaMainCall(const Call : String) : String;
var
  s, part : String;
  p : Integer;
begin
  s := UpperCase(Trim(Call));
  Result := s;
  if Pos('/', s) = 0 then
    exit;
  Result := '';
  while s <> '' do
  begin
    p := Pos('/', s);
    if p = 0 then
    begin
      part := s;
      s := ''
    end
    else
    begin
      part := Copy(s, 1, p - 1);
      Delete(s, 1, p)
    end;
    if Length(part) > Length(Result) then
      Result := part
  end
end;

function JStr(O : TJSONObject; const Name : String) : String;
var
  i : Integer;
begin
  Result := '';
  i := O.IndexOfName(Name);
  if i < 0 then
    exit;
  case O.Items[i].JSONType of
    jtString, jtNumber : Result := Trim(O.Items[i].AsString)
  end
end;

function JInvalid(O : TJSONObject) : Boolean;
var
  i : Integer;
begin
  Result := False;
  i := O.IndexOfName('invalid');
  if i < 0 then
    exit;
  case O.Items[i].JSONType of
    jtNumber  : Result := O.Items[i].AsFloat <> 0;
    jtBoolean : Result := O.Items[i].AsBoolean
  end
end;

function IsWordChar(c : Char) : Boolean;
begin
  Result := c in ['A'..'Z', 'a'..'z', '0'..'9', '_']
end;

{ pota.app's own QRT test: /QRT|\bhunting\b/i on the comments }
function IsQrt(const Comments : String) : Boolean;
var
  u : String;
  p, from : Integer;
begin
  Result := False;
  u := UpperCase(Comments);
  if Pos('QRT', u) > 0 then
  begin
    Result := True;
    exit
  end;
  from := 1;
  repeat
    p := PosEx('HUNTING', u, from);
    if p = 0 then
      exit;
    if ((p = 1) or not IsWordChar(u[p - 1])) and
       ((p + 7 > Length(u)) or not IsWordChar(u[p + 7])) then
    begin
      Result := True;
      exit
    end;
    from := p + 1
  until False
end;

{ match level of Call against the activator and the operators of one spot:
  0 none, 1 exact, 2 main call only }
function MatchLevel(const Call, Main : String; O : TJSONObject; const Act : String) : Integer;
var
  ops, one : String;
  p, best : Integer;

  procedure Test(const C : String);
  begin
    if C = '' then
      exit;
    if C = Call then
      best := 1
    else if (best > 2) and (PotaMainCall(C) = Main) then
      best := 2
  end;

begin
  best := 3;
  Test(Act);
  ops := JStr(O, 'operators');
  while (ops <> '') and (best > 1) do
  begin
    p := Pos(',', ops);
    if p = 0 then
    begin
      one := ops;
      ops := ''
    end
    else
    begin
      one := Copy(ops, 1, p - 1);
      Delete(ops, 1, p)
    end;
    Test(UpperCase(Trim(one)))
  end;
  if best = 3 then
    Result := 0
  else
    Result := best
end;

function PotaFindSpot(const Json, Call : String; out Spot : TPotaSpot; out ParseOk : Boolean) : Boolean;
var
  D : TJSONData;
  A : TJSONArray;
  O : TJSONObject;
  i, lvl, bestLvl : Integer;
  cl, cm, act : String;
  cand : TPotaSpot;
  qrt, bestQrt, have : Boolean;
begin
  Result := False;
  ParseOk := False;
  Spot.Activator := '';
  Spot.Reference := '';
  Spot.ParkName := '';
  Spot.SpotTime := '';
  cand := Spot;
  have := False;
  bestLvl := 9;
  bestQrt := True;
  cl := UpperCase(Trim(Call));
  D := nil;
  try
    D := GetJSON(Json);
  except
    exit
  end;
  try
    if (D = nil) or (D.JSONType <> jtArray) then
      exit;
    ParseOk := True;
    if cl = '' then
      exit;
    cm := PotaMainCall(cl);
    A := TJSONArray(D);
    for i := 0 to A.Count - 1 do
    begin
      if A.Items[i].JSONType <> jtObject then
        continue;
      O := TJSONObject(A.Items[i]);
      if JInvalid(O) then
        continue;
      act := UpperCase(JStr(O, 'activator'));
      cand.Reference := JStr(O, 'reference');
      if (act = '') or (cand.Reference = '') then
        continue;
      lvl := MatchLevel(cl, cm, O, act);
      if lvl = 0 then
        continue;
      qrt := IsQrt(JStr(O, 'comments'));
      cand.Activator := act;
      cand.ParkName := JStr(O, 'name');
      if cand.ParkName = '' then
        cand.ParkName := JStr(O, 'parkName');
      cand.SpotTime := JStr(O, 'spotTime');
      // better = lower match level, then not QRT, then newer
      if (not have) or (lvl < bestLvl) or
         ((lvl = bestLvl) and bestQrt and (not qrt)) or
         ((lvl = bestLvl) and (qrt = bestQrt) and (cand.SpotTime > Spot.SpotTime)) then
      begin
        Spot := cand;
        bestLvl := lvl;
        bestQrt := qrt;
        have := True
      end
    end
  finally
    D.Free
  end;
  Result := have
end;

function PotaCommentText(const Spot : TPotaSpot) : String;
begin
  Result := Trim(Spot.Reference + ' ' + Spot.ParkName)
end;

function PotaGunzip(const Data : RawByteString; out Plain : RawByteString) : Boolean;
var
  pos, n, xlen : Integer;
  flg : Byte;
  src, dst : TMemoryStream;
  ds : TDecompressionStream;
  buf : array[0..8191] of Byte;
  got : Integer;
begin
  Result := False;
  Plain := '';
  n := Length(Data);
  if (n < 18) or (Data[1] <> #$1F) or (Data[2] <> #$8B) or (Data[3] <> #8) then
    exit;
  flg := Ord(Data[4]);
  pos := 11;                                   // first byte after the fixed 10 byte header
  if (flg and 4) <> 0 then                     // FEXTRA
  begin
    if pos + 1 > n then
      exit;
    xlen := Ord(Data[pos]) + 256 * Ord(Data[pos + 1]);
    pos := pos + 2 + xlen
  end;
  if (flg and 8) <> 0 then                     // FNAME
  begin
    while (pos <= n) and (Data[pos] <> #0) do
      Inc(pos);
    Inc(pos)
  end;
  if (flg and 16) <> 0 then                    // FCOMMENT
  begin
    while (pos <= n) and (Data[pos] <> #0) do
      Inc(pos);
    Inc(pos)
  end;
  if (flg and 2) <> 0 then                     // FHCRC
    Inc(pos, 2);
  if pos > n - 8 then
    exit;
  src := TMemoryStream.Create;
  dst := TMemoryStream.Create;
  try
    src.WriteBuffer(Data[pos], n - 8 - pos + 1);  // deflate data, without the 8 byte trailer
    src.Position := 0;
    try
      ds := TDecompressionStream.Create(src, True);
      try
        repeat
          got := ds.Read(buf, SizeOf(buf));
          if got > 0 then
            dst.WriteBuffer(buf, got)
        until got <= 0
      finally
        ds.Free
      end
    except
      exit
    end;
    if dst.Size = 0 then
      exit;
    SetLength(Plain, dst.Size);
    dst.Position := 0;
    dst.ReadBuffer(Plain[1], dst.Size);
    Result := True
  finally
    src.Free;
    dst.Free
  end
end;

function PotaFetchSpotsUA(const Url, UserAgent, ProxyHost, ProxyPort, ProxyUser, ProxyPass : String;
                          TimeoutMs, MaxCacheAgeMs : Integer;
                          out Json, Err : String; out FromCache : Boolean) : Boolean;
var
  http : THTTPSend;
  n : Int64;
  raw, plain : RawByteString;
  i, slot : Integer;
  gz : Boolean;
begin
  Result := False;
  FromCache := False;
  Json := '';
  Err := '';
  slot := CacheFind(Url);
  if (MaxCacheAgeMs > 0) and (slot >= 0) and
     (GetTickCount64 - GCacheTick[slot] < QWord(MaxCacheAgeMs)) then
  begin
    Json := GCacheJson[slot];
    FromCache := True;
    Result := True;
    exit
  end;
  http := THTTPSend.Create;
  try
    http.Timeout := TimeoutMs;
    http.UserAgent := UserAgent;
    http.Headers.Add('Accept: application/json');
    http.Headers.Add('Accept-Encoding: gzip');
    http.ProxyHost := ProxyHost;
    http.ProxyPort := ProxyPort;
    http.ProxyUser := ProxyUser;
    http.ProxyPass := ProxyPass;
    if not http.HTTPMethod('GET', Url) then
    begin
      if http.Sock.LastError <> 0 then
        Err := http.Sock.LastErrorDesc + ' (' + IntToStr(http.Sock.LastError) + ')'
      else
        Err := 'HTTP ' + IntToStr(http.ResultCode) + ' ' + http.ResultString;
      exit
    end;
    if (http.ResultCode < 200) or (http.ResultCode >= 300) then
    begin
      Err := 'HTTP ' + IntToStr(http.ResultCode) + ' ' + http.ResultString;
      exit
    end;
    gz := False;
    for i := 0 to http.Headers.Count - 1 do
      if (Pos('CONTENT-ENCODING:', UpperCase(http.Headers[i])) = 1) and
         (Pos('GZIP', UpperCase(http.Headers[i])) > 0) then
        gz := True;
    n := http.Document.Size;
    SetLength(raw, n);
    if n > 0 then
    begin
      http.Document.Position := 0;
      http.Document.ReadBuffer(raw[1], n)
    end;
    if gz then
    begin
      if not PotaGunzip(raw, plain) then
      begin
        Err := 'Bad gzip data from the server';
        exit
      end;
      Json := plain
    end
    else
      Json := raw;
    Result := True
  finally
    http.Free
  end;
  if Result and (MaxCacheAgeMs > 0) then
    CacheStore(Url, Json)
end;

function PotaFetchSpots(const Url, ProxyHost, ProxyPort, ProxyUser, ProxyPass : String;
                        TimeoutMs, MaxCacheAgeMs : Integer;
                        out Json, Err : String; out FromCache : Boolean) : Boolean;
begin
  Result := PotaFetchSpotsUA(Url, 'Mozilla/5.0 (compatible; Cqrlog)', ProxyHost, ProxyPort, ProxyUser, ProxyPass,
                             TimeoutMs, MaxCacheAgeMs, Json, Err, FromCache)
end;

function PotaLookupUrls(const Urls : array of String; const ProxyHost, ProxyPort, ProxyUser, ProxyPass,
                        Call : String; TimeoutMs : Integer; ForceFresh : Boolean;
                        out Spot : TPotaSpot; out Found : Boolean; out Err : String) : Boolean;
var
  i, age : Integer;
  json, e : String;
  cached, parsed : Boolean;
begin
  Result := False;
  Found := False;
  Err := '';
  Spot.Activator := '';
  Spot.Reference := '';
  Spot.ParkName := '';
  Spot.SpotTime := '';
  for i := Low(Urls) to High(Urls) do
  begin
    if ForceFresh then
      age := 0
    else
      age := C_POTA_CACHE_MS;
    if not PotaFetchSpots(Urls[i], ProxyHost, ProxyPort, ProxyUser, ProxyPass, TimeoutMs, age,
                          json, e, cached) then
    begin
      Err := e;
      continue
    end;
    Found := PotaFindSpot(json, Call, Spot, parsed);
    if parsed and (not Found) and cached then
    begin
      // the cached list may be older than the spot: look again in a fresh list before saying "no"
      if PotaFetchSpots(Urls[i], ProxyHost, ProxyPort, ProxyUser, ProxyPass, TimeoutMs, 0,
                        json, e, cached) then
        Found := PotaFindSpot(json, Call, Spot, parsed)
    end;
    if parsed then
    begin
      Result := True;
      Err := '';
      exit
    end;
    Err := 'Unexpected answer from pota.app';
    PotaClearCache                          // do not keep a list that is not a spot list
  end
end;

function PotaLookup(const Url, ProxyHost, ProxyPort, ProxyUser, ProxyPass, Call : String;
                    TimeoutMs : Integer; ForceFresh : Boolean;
                    out Spot : TPotaSpot; out Found : Boolean; out Err : String) : Boolean;
begin
  if (Url = '') or (Url = C_POTA_SPOT_URL) then
    Result := PotaLookupUrls([C_POTA_SPOT_URL, C_POTA_SPOT_URL_LEGACY], ProxyHost, ProxyPort, ProxyUser,
                             ProxyPass, Call, TimeoutMs, ForceFresh, Spot, Found, Err)
  else
    Result := PotaLookupUrls([Url], ProxyHost, ProxyPort, ProxyUser, ProxyPass, Call, TimeoutMs,
                             ForceFresh, Spot, Found, Err)
end;

end.
