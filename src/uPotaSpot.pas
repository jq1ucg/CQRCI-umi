{ POTA spot lookup (pota.app).

  The New QSO "POTA" button asks https://api.pota.app/spot/activator (a JSON array of the
  current activator spots), looks for the callsign typed in the Call field and returns the
  park reference and the park name of the newest matching spot.

  No LCL/DB units here, so tools/pota-tests/potatests.pas can test it:
    fpc -Fu../../src -Fu../../src/synapse -FU/tmp/potat -FE/tmp/potat potatests.pas

  Fields of a spot used (names as sent by the pota.app API): activator, reference, name,
  parkName (fallback of name), spotTime (ISO 8601, newest wins), invalid (non-zero = skipped).
}
unit uPotaSpot;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

const
  C_POTA_SPOT_URL = 'https://api.pota.app/spot/activator';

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

{ Looks for Call in the spot list Json. Exact match of the activator (ignoring case) wins over a
  match of the main call only (JK1DUL/1 <-> JK1DUL); among the candidates of the same kind the newest
  spotTime wins. ParseOk is False when Json is not a JSON array (the caller treats it as a
  failed download). Result is True when a spot was found. }
function PotaFindSpot(const Json, Call : String; out Spot : TPotaSpot; out ParseOk : Boolean) : Boolean;

{ "JP-2164 Park name" (the park number alone when the name is empty) }
function PotaCommentText(const Spot : TPotaSpot) : String;

{ Downloads Url. Json = the answer body. Err = reason when False (connection, HTTP status). }
function PotaFetchSpots(const Url, ProxyHost, ProxyPort, ProxyUser, ProxyPass : String;
                        TimeoutMs : Integer; out Json, Err : String) : Boolean;

implementation

uses
  httpsend, blcksock, ssl_openssl, ssl_openssl_lib, fpjson, jsonparser;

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

function PotaFindSpot(const Json, Call : String; out Spot : TPotaSpot; out ParseOk : Boolean) : Boolean;
var
  D : TJSONData;
  A : TJSONArray;
  O : TJSONObject;
  i : Integer;
  cl, cm, act : String;
  exact, base, cand : TPotaSpot;
  haveExact, haveBase : Boolean;
begin
  Result := False;
  ParseOk := False;
  Spot.Activator := '';
  Spot.Reference := '';
  Spot.ParkName := '';
  Spot.SpotTime := '';
  haveExact := False;
  haveBase := False;
  exact := Spot;
  base := Spot;
  cand := Spot;
  cl := UpperCase(Trim(Call));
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
      cand.Activator := act;
      cand.ParkName := JStr(O, 'name');
      if cand.ParkName = '' then
        cand.ParkName := JStr(O, 'parkName');
      cand.SpotTime := JStr(O, 'spotTime');
      if act = cl then
      begin
        if (not haveExact) or (cand.SpotTime > exact.SpotTime) then
        begin
          exact := cand;
          haveExact := True
        end
      end
      else if PotaMainCall(act) = cm then
      begin
        if (not haveBase) or (cand.SpotTime > base.SpotTime) then
        begin
          base := cand;
          haveBase := True
        end
      end
    end
  finally
    D.Free
  end;
  if haveExact then
  begin
    Spot := exact;
    Result := True
  end
  else if haveBase then
  begin
    Spot := base;
    Result := True
  end
end;

function PotaCommentText(const Spot : TPotaSpot) : String;
begin
  Result := Trim(Spot.Reference + ' ' + Spot.ParkName)
end;

function PotaFetchSpots(const Url, ProxyHost, ProxyPort, ProxyUser, ProxyPass : String;
                        TimeoutMs : Integer; out Json, Err : String) : Boolean;
var
  http : THTTPSend;
  n : Int64;
begin
  Result := False;
  Json := '';
  Err := '';
  http := THTTPSend.Create;
  try
    http.Timeout := TimeoutMs;
    http.UserAgent := 'Mozilla/5.0 (compatible; Cqrlog)';
    http.Headers.Add('Accept: application/json');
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
    n := http.Document.Size;
    SetLength(Json, n);
    if n > 0 then
    begin
      http.Document.Position := 0;
      http.Document.ReadBuffer(Json[1], n)
    end;
    Result := True
  finally
    http.Free
  end
end;

end.
