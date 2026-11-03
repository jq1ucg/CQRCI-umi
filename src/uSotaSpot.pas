{ SOTA spot lookup (SOTA API, api-db2.sota.org.uk).

  The New QSO "SOTA" button asks the SOTA API for the latest spots (one JSON array), looks for the callsign typed
  in the Call field and returns the summit of the best matching spot.

  Endpoint (checked with real output 2026-11-03): https://api-db2.sota.org.uk/api/spots/60/all/all
  The number is the COUNT of latest spots (60 spots were about 3.5 hours in the sample), not minutes. The older
  api2.sota.org.uk and /api/spots/N/all answer one record whose fields are "DEPRECATED" -> reported as an error here,
  never as "no spot". The URL is configurable ([SOTA] SpotUrl) because the API may change without notice.

  Terms of service (https://api-db2.sota.org.uk/docs): private API, reasonable usage, no commercial use, the
  developer needs SOTA's approval (the user states it has been obtained). Therefore: the list is requested ONLY when
  the button is pressed (no polling), kept for 30 s, and the request identifies the program (User-Agent).

  Fields used: activatorCallsign (e.g. "7K3LXA/1") = the operator on the summit; `callsign` is whoever posted the
  spot (a spotter, RBNHOLE, APRS2SOTA) and is NOT used. summitCode ("JA/KN-020"), summitName, AltM (metres),
  timeStamp ("2026-11-03T03:16:54.610263Z"), type ("NORMAL", "QRT" or null), comments.

  Matching: exact activatorCallsign (ignoring case) beats a main-call match (JA1BJT <-> JA1BJT/1); among equal matches
  a spot that is not QRT (type QRT or "QRT" in the comments) beats a QRT one, then the newest timeStamp.

  No LCL/DB units here, so tools/sota-tests/sotatests.pas can test it.
}
unit uSotaSpot;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, uPotaSpot;

const
  C_SOTA_SPOT_URL = 'https://api-db2.sota.org.uk/api/spots/60/all/all';

type
  TSotaSpot = record
    Activator  : String;    // 7K3LXA/1
    SummitCode : String;    // JA/KN-020
    SummitName : String;    // Gongendaira
    AltM       : Integer;   // 569, -1 = unknown
    TimeStamp  : String;
  end;

const
  C_SOTA_LIST_OK         = 0;
  C_SOTA_NOT_A_LIST      = 1;
  C_SOTA_DEPRECATED      = 2;

{ Looks for Call in the spot list Json. Status: C_SOTA_LIST_OK (list parsed; result tells whether a spot was found),
  C_SOTA_NOT_A_LIST, or C_SOTA_DEPRECATED (the API answered its "DEPRECATED" stub). }
function SotaFindSpot(const Json, Call : String; out Spot : TSotaSpot; out Status : Integer) : Boolean;

{ "JA/KN-020, Gongendaira - 569m" (parts that are unknown are left out) }
function SotaCommentText(const Spot : TSotaSpot) : String;

{ The whole lookup of the button (one download, 30 s cache, Err says why when False). Url '' = C_SOTA_SPOT_URL.
  ForceFresh = ignore the cached list (use it for "Retry"). }
function SotaLookup(const Url, UserAgent, ProxyHost, ProxyPort, ProxyUser, ProxyPass, Call : String;
                    TimeoutMs : Integer; ForceFresh : Boolean;
                    out Spot : TSotaSpot; out Found : Boolean; out Err : String) : Boolean;

implementation

uses
  fpjson, jsonparser;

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

function JInt(O : TJSONObject; const Name : String; Default : Integer) : Integer;
var
  i : Integer;
begin
  Result := Default;
  i := O.IndexOfName(Name);
  if (i >= 0) and (O.Items[i].JSONType = jtNumber) then
    Result := Round(O.Items[i].AsFloat)
end;

function SotaFindSpot(const Json, Call : String; out Spot : TSotaSpot; out Status : Integer) : Boolean;
var
  D : TJSONData;
  A : TJSONArray;
  O : TJSONObject;
  i, lvl, bestLvl : Integer;
  cl, cm, act, code, stamp : String;
  qrt, bestQrt, have : Boolean;
begin
  Result := False;
  Status := C_SOTA_NOT_A_LIST;
  Spot.Activator := '';
  Spot.SummitCode := '';
  Spot.SummitName := '';
  Spot.AltM := -1;
  Spot.TimeStamp := '';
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
    Status := C_SOTA_LIST_OK;
    A := TJSONArray(D);
    // the API's answer for a retired endpoint: one record with DEPRECATED in its fields
    for i := 0 to A.Count - 1 do
      if (A.Items[i].JSONType = jtObject) and
         (UpperCase(JStr(TJSONObject(A.Items[i]), 'activatorCallsign')) = 'DEPRECATED') then
      begin
        Status := C_SOTA_DEPRECATED;
        exit
      end;
    if cl = '' then
      exit;
    cm := PotaMainCall(cl);
    for i := 0 to A.Count - 1 do
    begin
      if A.Items[i].JSONType <> jtObject then
        continue;
      O := TJSONObject(A.Items[i]);
      act := UpperCase(JStr(O, 'activatorCallsign'));
      code := JStr(O, 'summitCode');
      if (act = '') or (code = '') then
        continue;
      if act = cl then
        lvl := 1
      else if PotaMainCall(act) = cm then
        lvl := 2
      else
        continue;
      qrt := (UpperCase(JStr(O, 'type')) = 'QRT') or (Pos('QRT', UpperCase(JStr(O, 'comments'))) > 0);
      stamp := Copy(JStr(O, 'timeStamp'), 1, 19);       // yyyy-mm-ddThh:nn:ss, fractions ignored
      if (not have) or (lvl < bestLvl) or
         ((lvl = bestLvl) and bestQrt and (not qrt)) or
         ((lvl = bestLvl) and (qrt = bestQrt) and (stamp > Spot.TimeStamp)) then
      begin
        Spot.Activator := act;
        Spot.SummitCode := code;
        Spot.SummitName := JStr(O, 'summitName');
        Spot.AltM := JInt(O, 'AltM', -1);
        Spot.TimeStamp := stamp;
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

function SotaCommentText(const Spot : TSotaSpot) : String;
begin
  Result := Spot.SummitCode;
  if Spot.SummitName <> '' then
    Result := Result + ', ' + Spot.SummitName;
  if Spot.AltM >= 0 then
  begin
    if Spot.SummitName <> '' then
      Result := Result + ' - ' + IntToStr(Spot.AltM) + 'm'
    else
      Result := Result + ', ' + IntToStr(Spot.AltM) + 'm'
  end
end;

function SotaLookup(const Url, UserAgent, ProxyHost, ProxyPort, ProxyUser, ProxyPass, Call : String;
                    TimeoutMs : Integer; ForceFresh : Boolean;
                    out Spot : TSotaSpot; out Found : Boolean; out Err : String) : Boolean;
var
  u, json, e : String;
  age, status : Integer;
  cached : Boolean;
begin
  Result := False;
  Found := False;
  Err := '';
  Spot.Activator := '';
  Spot.SummitCode := '';
  Spot.SummitName := '';
  Spot.AltM := -1;
  Spot.TimeStamp := '';
  u := Trim(Url);
  if u = '' then
    u := C_SOTA_SPOT_URL;
  if ForceFresh then
    age := 0
  else
    age := C_POTA_CACHE_MS;
  if not PotaFetchSpotsUA(u, UserAgent, ProxyHost, ProxyPort, ProxyUser, ProxyPass, TimeoutMs, age,
                          json, e, cached) then
  begin
    Err := e;
    exit
  end;
  Found := SotaFindSpot(json, Call, Spot, status);
  if (status = C_SOTA_LIST_OK) and (not Found) and cached then
  begin
    // the cached list may be older than the spot: look again in a fresh list before saying "no"
    if PotaFetchSpotsUA(u, UserAgent, ProxyHost, ProxyPort, ProxyUser, ProxyPass, TimeoutMs, 0, json, e, cached) then
      Found := SotaFindSpot(json, Call, Spot, status)
  end;
  case status of
    C_SOTA_LIST_OK    : Result := True;
    C_SOTA_DEPRECATED : Err := 'The SOTA API endpoint is deprecated (check [SOTA] SpotUrl)';
  else
    Err := 'Unexpected answer from the SOTA API'
  end;
  if status <> C_SOTA_LIST_OK then
    PotaClearCache                 // do not keep a list that is not a spot list
end;

end.
