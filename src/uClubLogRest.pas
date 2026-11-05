(* Club Log REST API (the "latest API") for real-time QSO upload.

  Source: https://clublog.org/support/knowledgebase/rest-api/uploads-and-adif/how-to-upload-qsos-in-real-time/
  (the legacy realtime.php/putlogs.php API is "not available for new projects").

  - POST <base>/qso          JSON body {"call": "<own callsign>", "adif": "<exactly one ADIF record>"}
                             (the contact can also be given as dxcall/datetime/band/mode; the program
                             already holds the contact as ADIF, so the adif form is used)
  - POST <base>/qso/batch    JSON body {"qsos":[ {...}, ... ]}, 1..100 contacts, counts as ONE request
  - Authorization: Bearer cl_...   (token made in the Club Log settings; a test-mode token runs all the
                             checks but stores nothing and returns a null qsoid)
  - Replies: 201 + status "created" + qsoid (new), 200 + "duplicate" / "updated", 422 + message (rejected,
    nothing stored; "Read the message field in every case"), a "warning" field may accompany "created".
    A batch gives every contact its own result (status, qsoid); a contact that cannot be accepted is
    "rejected" without undoing the others.

  Confirmed against the Club Log knowledge base (REST API, "for LLMs" page, 2026-11-04):
  401 = missing/invalid/revoked token (stop, do not retry); 403 = callsign not on the account (or a
  test-mode header misuse) - both stop; 404 unknown path/qsoid; 422 rejected; 429 = allowance used up
  (60 requests/minute, 1000/UTC day; wait Retry-After seconds); error bodies are
  {"error":{"code","message","details"}}; batch reply = 200 + {"results":[...]}, one entry per contact;
  test-mode token = status "created" with qsoid null. After a 5xx on a write, do not resend at once.
  Delete: DELETE <base>/qso/{qsoid} (no body) -> 200 status "deleted", or 404 when the id is not in a log of
  this account; POST <base>/qso/deletions {"qsoids":[...]} (1..100 integers, one request) -> every id comes
  back "deleted" or "not_found", an empty list or more than 100 is 422. The qsoid from the 201 reply is the
  only identifier: CQRLOG keeps it in the table clublog_qsoid of the log (see dLogUpload).
  429 = "rate_limited": wait the seconds of the Retry-After header (also error.details.retry_after).

  No LCL/DB units here, so tools/clublog-tests/clrtests.pas can test it:
    fpc -Fu../../src -Fu../../src/synapse -FU/tmp/clrt -FE/tmp/clrt clrtests.pas
*)
unit uClubLogRest;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

const
  C_CLREST_URL       = 'https://clublog.org/api/v1';
  C_CLREST_MAX_BATCH = 100;

type
  TClRestKind = (crkOk,        // created / duplicate / updated (a duplicate is a success)
                 crkRejected,  // 422 or status "rejected": this contact will never be accepted, go on
                 crkAuth,      // 401 / 403: bad token - STOP and do not retry with the same token
                 crkLimit,     // 429: allowance used up - stop, try again later
                 crkServer,    // 5xx - stop, try again later
                 crkOther);    // anything else (unknown status, 400, 404, ...) - stop

  TClRestResult = record
    Kind    : TClRestKind;
    Status  : String;     // created / duplicate / updated / rejected / ''
    QsoId   : String;     // '' when null (test-mode token) or absent
    Message : String;
    Warning : String;
    RetryAfter : Integer; // seconds from error.details.retry_after (429), 0 = not given
  end;

  TClRestResults = array of TClRestResult;

// body {"call":"G7VJR","adif":"<...>"}
function ClRestSingleBody(const Call, Adif : String) : String;

// body {"qsos":[{"call":..,"adif":..}, ...]} (Adifs.Count must be 1..C_CLREST_MAX_BATCH)
function ClRestBatchBody(const Call : String; Adifs : TStrings) : String;

{ Classifies the reply of POST /qso }
function ClRestParseSingle(HttpCode : Integer; const Body : String) : TClRestResult;

{ Classifies the reply of POST /qso of the upload thread: as ClRestParseSingle, but an HTTP 400 that carries
  Club Log's own JSON error (member "error" with a "code") is crkRejected for this one contact (see the
  comment in the implementation). }
function ClRestParseQso(HttpCode : Integer; const Body : String) : TClRestResult;

{ True = Body is Club Log's JSON error object: member "error" = object with a non-empty "code" }
function ClRestIsClubLogError(const Body : String) : Boolean;

{ Classifies the reply of POST /qso/batch for Count contacts. For a non-2xx HTTP code every entry gets the
  classification of that code and the result is True - except 400 and 422: a refusal of the request as a
  whole says nothing about the single contacts, so the result is False and the caller sends them one by one
  (each POST /qso then gets its own verdict). For a 2xx reply the per-contact results are read
  from the JSON; False = they could not be read (the caller should send the contacts one by one). }
function ClRestParseBatch(HttpCode : Integer; const Body : String; Count : Integer;
                          out Results : TClRestResults) : Boolean;

// body {"qsoids":[123,456]} (QsoIds.Count must be 1..C_CLREST_MAX_BATCH; numeric ids are sent as numbers)
function ClRestDeletionsBody(QsoIds : TStrings) : String;

{ Classifies the reply of DELETE /qso/<qsoid>: "deleted" and 404 (not in this account any more) are both
  crkOk (Status 'deleted' / 'not_found'), the other codes as for POST /qso. }
function ClRestParseDelete(HttpCode : Integer; const Body : String) : TClRestResult;

{ Classifies the reply of POST /qso/deletions for the ids in QsoIds, like ClRestParseBatch: entries are
  matched by their "qsoid" member when they carry one, by position otherwise. False = not readable, and
  also for a 400/422 of the request as a whole (the caller deletes the QSOs one by one). }
function ClRestParseDeletions(HttpCode : Integer; const Body : String; QsoIds : TStrings;
                              out Results : TClRestResults) : Boolean;

{ HTTP codes of a delete request that will never succeed when sent again unchanged (the method or the request
  is refused: e.g. 405 Not Allowed from the web server in front of the API). The QSO is then left to be deleted
  by hand instead of stopping every later upload. }
function ClRestDeleteGiveUp(HttpCode : Integer) : Boolean;

{ A qsoid is put into the URL path of DELETE /qso/<qsoid>: only 1..20 digits are accepted }
function ClRestValidQsoId(const QsoId : String) : Boolean;

{ Seconds of a Retry-After header value: delta-seconds or an HTTP-date (RFC 7231 IMF-fixdate,
  "Sun, 06 Nov 1994 08:49:37 GMT"); 0 = none / not readable, a date in the past gives 1 }
function ClRestRetryAfterSecs(const HeaderValue : String) : Integer;
{ the same against a given UTC time (tests) }
function ClRestRetryAfterSecsAt(const HeaderValue : String; NowUtc : TDateTime) : Integer;

{ how long to wait after a 429 / 5xx: the Retry-After header, else error.details.retry_after, else 60 s;
  always 1..3600 s }
function ClRestWaitSecs(HeaderSecs, BodySecs : Integer) : Integer;

{ 401/403 block: requests are not made again with the same token + own callsign + REST URL. Any change of
  one of them, or ClRestClearBlock (Preferences OK), lets the uploads run again. Thread safe. }
function  ClRestBlockKey(const Token, Call, Url : String) : String;
procedure ClRestBlock(const Key : String);
function  ClRestIsBlocked(const Key : String) : Boolean;
procedure ClRestClearBlock;

{ REST base URL as the upload uses it: trimmed, without a trailing '/', default C_CLREST_URL }
function ClRestNormUrl(const Url : String) : String;

{ TLS certificate check of the https requests (default: on, CA bundle searched in the usual places).
  CaFile <> '' = use this PEM file instead of searching. With Verify on and no CA bundle nothing is sent
  (the token would go to an unchecked server). }
procedure ClRestSetTls(Verify : Boolean; const CaFile : String);
{ the CA bundle that is used ('' = none found) }
function ClRestCaBundle : String;

{ HTTP request (Method = POST / DELETE) with an optional JSON body. Result False = no HTTP answer (Err says
  why), True = Code/Resp are valid; RetryAfter = seconds of a Retry-After header, 0 when there is none.
  The token is only sent in the Authorization header. }
function ClRestHttp(const Method, Url, Token, UserAgent, ProxyHost, ProxyPort, ProxyUser, ProxyPass : String;
                    TimeoutMs : Integer; const Body : String;
                    out Code : Integer; out Resp, Err : String; out RetryAfter : Integer) : Boolean;

{ closes the kept HTTP connection (a new one is made by the next request) }
procedure ClRestHttpReset;

{ request pacing (Club Log: 60 requests per minute): at most MaxReq requests in any WindowMs;
  ClRestHttp waits before a request that would go over it. Default 50 per 60000 ms. }
procedure ClRestSetPace(MaxReq, WindowMs : Integer);

{ HTTP POST of a JSON body. Result False = no HTTP answer (Err says why), True = Code/Resp are valid.
  The token is only sent in the Authorization header. }
function ClRestPost(const Url, Token, UserAgent, ProxyHost, ProxyPort, ProxyUser, ProxyPass : String;
                    TimeoutMs : Integer; const Body : String;
                    out Code : Integer; out Resp, Err : String) : Boolean;

type
  { raised by the request pacing when ClRestAbort(True) was called (program exit / log switch) }
  EClRestAborted = class(Exception);

{ ask a running upload to stop: the pacing wait (up to 60 s) ends at once with EClRestAborted.
  Set from the main thread, read by the upload thread; ClRestAbort(False) after the thread ended. }
procedure ClRestAbort(Value : Boolean);
function  ClRestAbortRequested : Boolean;

implementation

uses
  httpsend, blcksock, synsock, synautil, synaip, ssl_openssl, ssl_openssl_lib, dynlibs, StrUtils, fpjson, jsonparser;

function ClRestSingleBody(const Call, Adif : String) : String;
var
  o : TJSONObject;
begin
  o := TJSONObject.Create;
  try
    o.Add('call', Call);
    o.Add('adif', Adif);
    Result := o.AsJSON
  finally
    o.Free
  end
end;

function ClRestBatchBody(const Call : String; Adifs : TStrings) : String;
var
  root, q : TJSONObject;
  arr : TJSONArray;
  i : Integer;
begin
  root := TJSONObject.Create;
  try
    arr := TJSONArray.Create;
    root.Add('qsos', arr);
    for i := 0 to Adifs.Count - 1 do
    begin
      q := TJSONObject.Create;
      q.Add('call', Call);
      q.Add('adif', Adifs[i]);
      arr.Add(q)
    end;
    Result := root.AsJSON
  finally
    root.Free
  end
end;

function JsonStr(o : TJSONObject; const Key : String) : String;
var
  d : TJSONData;
begin
  Result := '';
  if o = nil then
    exit;
  d := o.Find(Key);
  if (d = nil) or (d.JSONType = jtNull) then
    exit;
  if d.JSONType in [jtString, jtNumber, jtBoolean] then
    Result := d.AsString
end;

function TrimBody(const Body : String) : String;
begin
  Result := Trim(Body);
  if Length(Result) > 300 then
    Result := Copy(Result, 1, 300) + '...'
end;

{ classification by the HTTP code alone (no JSON needed) }
function KindOfCode(HttpCode : Integer) : TClRestKind;
begin
  case HttpCode of
    200, 201 : Result := crkOk;
    422      : Result := crkRejected;
    401, 403 : Result := crkAuth;
    429      : Result := crkLimit;
  else
    if HttpCode >= 500 then
      Result := crkServer
    else
      Result := crkOther
  end
end;

{ result of one contact object (single reply or one entry of a batch) }
procedure FillFromObject(o : TJSONObject; HttpCode : Integer; var R : TClRestResult);
var
  st : String;
  d  : TJSONData;
begin
  st := LowerCase(JsonStr(o, 'status'));
  R.Status  := st;
  R.QsoId   := JsonStr(o, 'qsoid');
  R.Message := JsonStr(o, 'message');
  if R.Message = '' then
    begin
      // error replies are {"error":{"code":"...","message":"...","details":...}}
      d := o.Find('error');
      if (d <> nil) and (d.JSONType = jtObject) then
      begin
        R.Message := JsonStr(TJSONObject(d), 'message');
        d := TJSONObject(d).Find('details');
        if (d <> nil) and (d.JSONType = jtObject) then
          R.RetryAfter := StrToIntDef(JsonStr(TJSONObject(d), 'retry_after'), 0)
      end
      else
        R.Message := JsonStr(o, 'error')
    end;
  R.Warning := JsonStr(o, 'warning');
  if (st = 'created') or (st = 'duplicate') or (st = 'updated') then
    R.Kind := crkOk
  else if st = 'rejected' then
    R.Kind := crkRejected
  else if (st = '') and not ((HttpCode >= 200) and (HttpCode <= 299)) then
    R.Kind := KindOfCode(HttpCode)
  else
    R.Kind := crkOther   //unknown status, or a 2xx without any status: not a success (item 13)
end;

{ Body parsed as a JSON object (caller frees D); nil = not a JSON object }
function JsonObjOf(const Body : String; out D : TJSONData) : TJSONObject;
begin
  Result := nil;
  D := nil;
  try
    D := GetJSON(Body)
  except
    D := nil
  end;
  if (D <> nil) and (D.JSONType = jtObject) then
    Result := TJSONObject(D)
end;

function ClRestIsClubLogError(const Body : String) : Boolean;
var
  d, e : TJSONData;
  o : TJSONObject;
begin
  Result := False;
  o := JsonObjOf(Body, d);
  try
    if o = nil then
      exit;
    e := o.Find('error');
    Result := (e <> nil) and (e.JSONType = jtObject) and (JsonStr(TJSONObject(e), 'code') <> '')
  finally
    d.Free
  end
end;

function ClRestParseSingle(HttpCode : Integer; const Body : String) : TClRestResult;
var
  d : TJSONData;
begin
  Result.Kind    := KindOfCode(HttpCode);
  Result.Status  := '';
  Result.QsoId   := '';
  Result.Message := '';
  Result.Warning := '';
  Result.RetryAfter := 0;
  d := nil;
  try
    try
      d := GetJSON(Body)
    except
      d := nil
    end;
    if (d <> nil) and (d.JSONType = jtObject) then
    begin
      FillFromObject(TJSONObject(d), HttpCode, Result);
      // a non-2xx code always wins over a friendly status field
      if not (HttpCode in [200, 201]) then
        Result.Kind := KindOfCode(HttpCode)
    end
    else
    begin
      Result.Message := TrimBody(Body);
      //200/201 without the JSON of the API (e.g. a web page because ClRestUrl is wrong): NOT a success
      if Result.Kind = crkOk then
      begin
        Result.Kind := crkOther;
        Result.Message := 'Unexpected answer (HTTP ' + IntToStr(HttpCode) + ', not the JSON of the Club Log API' +
                          ' - check the REST URL)' + IfThen(Result.Message <> '', ': ' + Result.Message, '')
      end
    end
  finally
    d.Free
  end;
  if Result.Message = '' then
    case Result.Kind of
      crkAuth     : Result.Message := 'Access denied (HTTP ' + IntToStr(HttpCode) + ')';
      crkLimit    : Result.Message := 'Request allowance used up (HTTP 429)';
      crkServer   : Result.Message := 'Club Log server error (HTTP ' + IntToStr(HttpCode) + ')';
      crkRejected : Result.Message := 'QSO rejected (HTTP ' + IntToStr(HttpCode) + ')';
      crkOther    : Result.Message := 'Unexpected answer (HTTP ' + IntToStr(HttpCode) + ')'
    end
end;

{ POST /qso answered 400 with Club Log's JSON error: the server read our request and refused THIS contact
  (e.g. a field it cannot parse). Before, every crkOther stopped the run and the same contact was sent
  again after each back-off for ever, so no later QSO was ever uploaded. Now such a contact is treated
  like a 422 (reported, marked, the rest goes on). Only for a single POST /qso and only with the API's own
  JSON error body: a 400 of a batch (whole request), an HTML/empty 400 (proxy, wrong URL), 404/405/415
  (wrong URL or request format = all contacts) and transport errors still stop the run with back-off. }
function ClRestParseQso(HttpCode : Integer; const Body : String) : TClRestResult;
begin
  Result := ClRestParseSingle(HttpCode, Body);
  if (HttpCode = 400) and ClRestIsClubLogError(Body) then
  begin
    Result.Kind := crkRejected;
    Result.Message := Result.Message + ' (HTTP 400)'
  end
end;

function ClRestParseBatch(HttpCode : Integer; const Body : String; Count : Integer;
                          out Results : TClRestResults) : Boolean;
var
  d, m : TJSONData;
  arr : TJSONArray;
  i : Integer;
  one : TClRestResult;
begin
  Result := False;
  SetLength(Results, Count);
  if not (HttpCode in [200, 201]) then
  begin
    one := ClRestParseSingle(HttpCode, Body);
    for i := 0 to Count - 1 do
      Results[i] := one;
    //the request as a whole was refused (bad body, too many contacts ...): the contacts are not rejected,
    //they are sent one by one (False) - single rejections come back in results[] with HTTP 200
    if (HttpCode = 400) or (HttpCode = 422) then
    begin
      for i := 0 to Count - 1 do
        Results[i].Kind := crkOther;
      exit
    end;
    Result := True;
    exit
  end;
  for i := 0 to Count - 1 do
  begin
    Results[i].Kind := crkOther;
    Results[i].Status := '';
    Results[i].QsoId := '';
    Results[i].Message := '';
    Results[i].Warning := '';
    Results[i].RetryAfter := 0
  end;
  d := nil;
  try
    try
      d := GetJSON(Body)
    except
      d := nil
    end;
    arr := nil;
    if d <> nil then
    begin
      if d.JSONType = jtArray then
        arr := TJSONArray(d)
      else if d.JSONType = jtObject then
      begin
        m := TJSONObject(d).Find('results');
        if (m <> nil) and (m.JSONType = jtArray) then
          arr := TJSONArray(m)
        else
          for i := 0 to TJSONObject(d).Count - 1 do
            if TJSONObject(d).Items[i].JSONType = jtArray then
            begin
              arr := TJSONArray(TJSONObject(d).Items[i]);
              break
            end
      end
    end;
    if (arr = nil) or (arr.Count <> Count) then
      exit;
    for i := 0 to Count - 1 do
    begin
      if arr.Items[i].JSONType <> jtObject then
        exit;
      Results[i].Kind := crkOther;
      FillFromObject(TJSONObject(arr.Items[i]), HttpCode, Results[i])
    end;
    Result := True
  finally
    d.Free
  end
end;

function ClRestDeletionsBody(QsoIds : TStrings) : String;
var
  root : TJSONObject;
  arr : TJSONArray;
  i : Integer;
  n : Int64;
begin
  root := TJSONObject.Create;
  try
    arr := TJSONArray.Create;
    root.Add('qsoids', arr);
    for i := 0 to QsoIds.Count - 1 do
      if TryStrToInt64(Trim(QsoIds[i]), n) then
        arr.Add(n)
      else
        arr.Add(Trim(QsoIds[i]));
    Result := root.AsJSON
  finally
    root.Free
  end
end;

{ "deleted" / "not_found" are both done (the QSO is not in the account any more) }
procedure FillDeleteKind(var R : TClRestResult);
begin
  if (R.Status = 'deleted') or (R.Status = 'not_found') then
    R.Kind := crkOk
  else if R.Status = 'rejected' then
    R.Kind := crkRejected
end;

function ClRestParseDelete(HttpCode : Integer; const Body : String) : TClRestResult;
var
  d, e : TJSONData;
  o : TJSONObject;
begin
  Result := ClRestParseSingle(HttpCode, Body);
  if HttpCode = 404 then
  begin
    //"not in this account any more" only when Club Log itself says so; a 404 page of a wrong REST URL
    //(HTML, empty, other JSON) must not mark the delete as done
    Result.Kind := crkOther;
    o := JsonObjOf(Body, d);
    try
      if o <> nil then
      begin
        e := o.Find('error');
        if (LowerCase(JsonStr(o, 'status')) = 'not_found') or
           ((e <> nil) and (e.JSONType = jtObject) and (LowerCase(JsonStr(TJSONObject(e), 'code')) = 'not_found')) then
        begin
          Result.Kind := crkOk;
          Result.Status := 'not_found'
        end
      end
    finally
      d.Free
    end;
    if Result.Kind = crkOther then
      Result.Message := 'Unexpected answer (HTTP 404 without the not_found error of the Club Log API - check the REST URL)'
  end
  else if HttpCode in [200, 201, 204] then
  begin
    Result.Kind := crkOther;   // "created", no status, not JSON etc. make no sense here
    if (HttpCode = 204) and (Trim(Body) = '') then
      Result.Status := 'deleted'   //No Content: the plain HTTP way to say "done"
    else
    begin
      o := JsonObjOf(Body, d);
      d.Free;
      if o = nil then
        Result.Status := '';       //HTML page etc.: not an answer of the API
    end;
    FillDeleteKind(Result);
    if (Result.Kind = crkOther) and (Result.Message = '') then
      Result.Message := 'Unexpected answer (HTTP ' + IntToStr(HttpCode) + ')'
  end
end;

function ClRestDeleteGiveUp(HttpCode : Integer) : Boolean;
begin
  Result := (HttpCode = 400) or (HttpCode = 405) or (HttpCode = 410) or (HttpCode = 501)
end;

function ClRestParseDeletions(HttpCode : Integer; const Body : String; QsoIds : TStrings;
                              out Results : TClRestResults) : Boolean;
var
  d, m : TJSONData;
  arr : TJSONArray;
  i, k, Count : Integer;
  one : TClRestResult;
  byId : Boolean;
  id : String;
begin
  Result := False;
  Count := QsoIds.Count;
  SetLength(Results, Count);
  if not (HttpCode in [200, 201]) then
  begin
    one := ClRestParseSingle(HttpCode, Body);
    for i := 0 to Count - 1 do
      Results[i] := one;
    if (HttpCode = 400) or (HttpCode = 422) then
    begin
      //the request as a whole was refused: delete them one by one (False), every DELETE gets its own answer
      for i := 0 to Count - 1 do
        Results[i].Kind := crkOther;
      exit
    end;
    Result := True;
    exit
  end;
  for i := 0 to Count - 1 do
  begin
    Results[i].Kind := crkOther;
    Results[i].Status := '';
    Results[i].QsoId := '';
    Results[i].Message := '';
    Results[i].Warning := '';
    Results[i].RetryAfter := 0
  end;
  d := nil;
  try
    try
      d := GetJSON(Body)
    except
      d := nil
    end;
    arr := nil;
    if d <> nil then
    begin
      if d.JSONType = jtArray then
        arr := TJSONArray(d)
      else if d.JSONType = jtObject then
      begin
        m := TJSONObject(d).Find('results');
        if (m <> nil) and (m.JSONType = jtArray) then
          arr := TJSONArray(m)
        else
          for i := 0 to TJSONObject(d).Count - 1 do
            if TJSONObject(d).Items[i].JSONType = jtArray then
            begin
              arr := TJSONArray(TJSONObject(d).Items[i]);
              break
            end
      end
    end;
    if arr = nil then
      exit;
    for i := 0 to arr.Count - 1 do
      if arr.Items[i].JSONType <> jtObject then
        exit;
    // entries that name their qsoid are matched by it; otherwise one entry per id, in order
    byId := arr.Count > 0;
    for i := 0 to arr.Count - 1 do
      if JsonStr(TJSONObject(arr.Items[i]), 'qsoid') = '' then
        byId := False;
    if byId then
    begin
      for i := 0 to arr.Count - 1 do
      begin
        id := JsonStr(TJSONObject(arr.Items[i]), 'qsoid');
        for k := 0 to Count - 1 do
          if Trim(QsoIds[k]) = id then
          begin
            FillFromObject(TJSONObject(arr.Items[i]), HttpCode, Results[k]);
            FillDeleteKind(Results[k])
          end
      end;
      for k := 0 to Count - 1 do
        if Results[k].Status = '' then
          exit   // an id without an answer
    end
    else
    begin
      if arr.Count <> Count then
        exit;
      for i := 0 to Count - 1 do
      begin
        FillFromObject(TJSONObject(arr.Items[i]), HttpCode, Results[i]);
        FillDeleteKind(Results[i])
      end
    end;
    for k := 0 to Count - 1 do
      if (Results[k].Kind = crkOk) and (Results[k].Status <> 'deleted') and (Results[k].Status <> 'not_found') then
        Results[k].Kind := crkOther;   // "created" etc. make no sense here
    Result := True
  finally
    d.Free
  end
end;

function ClRestValidQsoId(const QsoId : String) : Boolean;
var
  i : Integer;
begin
  Result := (Length(QsoId) >= 1) and (Length(QsoId) <= 20);
  if Result then
    for i := 1 to Length(QsoId) do
      if not (QsoId[i] in ['0'..'9']) then
      begin
        Result := False;
        exit
      end
end;

function ClRestRetryAfterSecsAt(const HeaderValue : String; NowUtc : TDateTime) : Integer;
const
  C_MON : array[1..12] of String = ('jan','feb','mar','apr','may','jun','jul','aug','sep','oct','nov','dec');
var
  s, w : String;
  parts : TStringList;
  i, p, d, m, y, hh, nn, ss : Integer;
  dt : TDateTime;
  secs : Int64;
begin
  Result := 0;
  s := Trim(HeaderValue);
  if s = '' then
    exit;
  p := 0;
  for i := 1 to Length(s) do
    if not (s[i] in ['0'..'9']) then
      p := i;
  if p = 0 then
  begin
    //delta-seconds
    if Length(s) > 9 then
      Result := 999999999
    else
      Result := StrToIntDef(s, 0);
    exit
  end;
  //IMF-fixdate: "Sun, 06 Nov 1994 08:49:37 GMT" (the day name is optional here)
  p := Pos(',', s);
  if p > 0 then
    s := Trim(Copy(s, p + 1, MaxInt));
  parts := TStringList.Create;
  try
    parts.Delimiter := ' ';
    parts.StrictDelimiter := True;
    parts.DelimitedText := s;
    for i := parts.Count - 1 downto 0 do
      if parts[i] = '' then
        parts.Delete(i);
    if (parts.Count <> 5) or (UpperCase(parts[4]) <> 'GMT') then
      exit;
    d := StrToIntDef(parts[0], 0);
    m := 0;
    w := LowerCase(parts[1]);
    for i := 1 to 12 do
      if w = C_MON[i] then
        m := i;
    y := StrToIntDef(parts[2], 0);
    w := parts[3];
    if (Length(w) <> 8) or (w[3] <> ':') or (w[6] <> ':') then
      exit;
    hh := StrToIntDef(Copy(w, 1, 2), -1);
    nn := StrToIntDef(Copy(w, 4, 2), -1);
    ss := StrToIntDef(Copy(w, 7, 2), -1);
    if (m = 0) or (y < 1970) or (hh < 0) or (hh > 23) or (nn < 0) or (nn > 59) or (ss < 0) or (ss > 60) then
      exit;
    if not TryEncodeDate(y, m, d, dt) then
      exit;
    if ss = 60 then
      ss := 59;
    dt := dt + EncodeTime(hh, nn, ss, 0);
    secs := Round((dt - NowUtc) * SecsPerDay);
    if secs < 1 then
      Result := 1          //the moment has passed: try at once (the caller keeps a minimum)
    else if secs > 999999999 then
      Result := 999999999
    else
      Result := secs
  finally
    parts.Free
  end
end;

function ClRestRetryAfterSecs(const HeaderValue : String) : Integer;
begin
  Result := ClRestRetryAfterSecsAt(HeaderValue, Now + GetLocalTimeOffset / MinsPerDay)   //UTC = local + offset
end;

function ClRestWaitSecs(HeaderSecs, BodySecs : Integer) : Integer;
begin
  Result := HeaderSecs;
  if Result <= 0 then
    Result := BodySecs;
  if Result <= 0 then
    Result := 60;
  if Result < 1 then
    Result := 1;
  if Result > 3600 then
    Result := 3600
end;

var
  GBlockCS  : TRTLCriticalSection;
  GBlockKey : String = '';

function ClRestNormUrl(const Url : String) : String;
begin
  Result := Trim(Url);
  while (Length(Result) > 0) and (Result[Length(Result)] = '/') do
    Delete(Result, Length(Result), 1);
  if Result = '' then
    Result := C_CLREST_URL
end;

function ClRestBlockKey(const Token, Call, Url : String) : String;
begin
  Result := Token + #1 + UpperCase(Trim(Call)) + #1 + ClRestNormUrl(Url)
end;

procedure ClRestBlock(const Key : String);
begin
  EnterCriticalSection(GBlockCS);
  try
    GBlockKey := Key;
    UniqueString(GBlockKey)
  finally
    LeaveCriticalSection(GBlockCS)
  end
end;

function ClRestIsBlocked(const Key : String) : Boolean;
begin
  EnterCriticalSection(GBlockCS);
  try
    Result := (GBlockKey <> '') and (GBlockKey = Key)
  finally
    LeaveCriticalSection(GBlockCS)
  end
end;

procedure ClRestClearBlock;
begin
  ClRestBlock('')
end;

var
  //one HTTP/1.1 connection that is kept open between requests (keep-alive): a new TCP + TLS handshake costs
  //1-3 round trips (0.5-0.75 s to clublog.org from Japan). Only the upload thread uses it (one run at a time).
  GHttp     : THTTPSend = nil;
  GHttpKey  : String = '';      //proxy + TLS settings the connection was made with
  GHttpUsed : Boolean = False;  //at least one request went over it (the server may have closed it since)

const
  C_CLREST_CONNECT_TIMEOUT = 10000;   //ms for TCP connect + TLS handshake (synapse default 0 = wait for ever)
  C_CA_BUNDLES : array[0..7] of String = (
    '/etc/ssl/certs/ca-certificates.crt',                 //Debian, Ubuntu, Armbian, Arch, Gentoo
    '/etc/pki/tls/certs/ca-bundle.crt',                   //Fedora, RHEL
    '/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem',  //Fedora, RHEL (new layout)
    '/etc/ssl/ca-bundle.pem',                             //openSUSE
    '/var/lib/ca-certificates/ca-bundle.pem',             //openSUSE
    '/etc/ssl/cert.pem',                                  //Alpine, macOS, BSD
    '/usr/local/share/certs/ca-root-nss.crt',             //FreeBSD
    '/usr/local/etc/ssl/cert.pem');                       //Homebrew

var
  GTlsVerify : Boolean = True;
  GTlsCaFile : String = '';     //given by the user ('' = search C_CA_BUNDLES)

type
  //event handlers for the kept connection (synapse wants methods)
  TClRestHooks = class
    Host       : String;    //host name of the URL: the certificate must be made out for it
    Mismatch   : Boolean;   //the certificate did not match Host
    HostErr    : String;
    GotBytes   : Boolean;   //something of the reply arrived during the current attempt
    function  VerifyHost(Sender : TObject) : Boolean;
    procedure SockStatus(Sender : TObject; Reason : THookSocketReason; const Value : String);
  end;

  TSslAccess = class(TSSLOpenSSL);   //gives access to the protected PSSL handle

  TFnGetPeer   = function(ssl : PSSL) : PX509; cdecl;
  TFnCheckHost = function(x : PX509; chk : PAnsiChar; chklen : PtrUInt; flags : Cardinal; peername : Pointer) : Integer; cdecl;
  TFnCheckIp   = function(x : PX509; ipasc : PAnsiChar; flags : Cardinal) : Integer; cdecl;
  TFnX509Free  = procedure(x : PX509); cdecl;
  TFnVerifyStr = function(n : LongInt) : PAnsiChar; cdecl;

var
  GHooks : TClRestHooks = nil;

procedure ClRestSetTls(Verify : Boolean; const CaFile : String);
begin
  GTlsVerify := Verify;
  GTlsCaFile := Trim(CaFile)
end;

function ClRestCaBundle : String;
var
  i : Integer;
  e : String;
begin
  Result := '';
  if GTlsCaFile <> '' then
  begin
    if FileExists(GTlsCaFile) then
      Result := GTlsCaFile;
    exit
  end;
  e := GetEnvironmentVariable('SSL_CERT_FILE');
  if (e <> '') and FileExists(e) then
  begin
    Result := e;
    exit
  end;
  for i := Low(C_CA_BUNDLES) to High(C_CA_BUNDLES) do
    if FileExists(C_CA_BUNDLES[i]) then
    begin
      Result := C_CA_BUNDLES[i];
      exit
    end
end;

{ OpenSSL checks the chain (SSL_VERIFY_PEER + CA bundle); the host name is checked here with
  X509_check_host / X509_check_ip_asc (OpenSSL >= 1.0.2) - without it any valid certificate of any site
  would be accepted }
function TClRestHooks.VerifyHost(Sender : TObject) : Boolean;
var
  getPeer : TFnGetPeer;
  chkHost : TFnCheckHost;
  chkIp   : TFnCheckIp;
  xFree   : TFnX509Free;
  ssl     : PSSL;
  cert    : PX509;
  h       : AnsiString;
begin
  Result := False;
  Mismatch := True;
  HostErr := 'the certificate does not match the host name ' + Host;
  if not (Sender is TSSLOpenSSL) then
  begin
    HostErr := 'TLS library is not OpenSSL, the host name cannot be checked';
    exit
  end;
  getPeer := TFnGetPeer(GetProcedureAddress(SSLLibHandle, 'SSL_get1_peer_certificate'));   //OpenSSL 3
  if not Assigned(getPeer) then
    getPeer := TFnGetPeer(GetProcedureAddress(SSLLibHandle, 'SSL_get_peer_certificate'));
  chkHost := TFnCheckHost(GetProcedureAddress(SSLUtilHandle, 'X509_check_host'));
  chkIp   := TFnCheckIp(GetProcedureAddress(SSLUtilHandle, 'X509_check_ip_asc'));
  xFree   := TFnX509Free(GetProcedureAddress(SSLUtilHandle, 'X509_free'));
  if not (Assigned(getPeer) and Assigned(chkHost) and Assigned(chkIp) and Assigned(xFree)) then
  begin
    HostErr := 'OpenSSL too old to check the host name of the certificate (needs X509_check_host)';
    exit
  end;
  ssl := TSslAccess(Sender).FSsl;
  if ssl = nil then
    exit;
  cert := getPeer(ssl);
  if cert = nil then
  begin
    HostErr := 'the server sent no certificate';
    exit
  end;
  try
    h := Host;
    if IsIP(h) or IsIP6(h) then
      Result := chkIp(cert, PAnsiChar(h), 0) = 1
    else
      Result := chkHost(cert, PAnsiChar(h), Length(h), 0, nil) = 1
  finally
    xFree(cert)
  end;
  Mismatch := not Result;
  if Result then
    HostErr := ''
end;

procedure TClRestHooks.SockStatus(Sender : TObject; Reason : THookSocketReason; const Value : String);
begin
  if (Reason = HR_ReadCount) and (StrToIntDef(Value, 0) > 0) then
    GotBytes := True
end;

{ text of an X509 verification error code (OpenSSL), '' when unknown }
function VerifyErrText(n : Integer) : String;
var
  f : TFnVerifyStr;
  p : PAnsiChar;
begin
  Result := '';
  f := TFnVerifyStr(GetProcedureAddress(SSLUtilHandle, 'X509_verify_cert_error_string'));
  if Assigned(f) then
  begin
    p := f(n);
    if p <> nil then
      Result := String(p)
  end
end;

var
  GPaceMax    : Integer = 50;
  GPaceWindow : Integer = 60000;
  GPaceTimes  : array of QWord;   //ring of the start times of the last GPaceMax requests
  GPaceNext   : Integer = 0;
  GPaceCount  : Integer = 0;

procedure ClRestSetPace(MaxReq, WindowMs : Integer);
begin
  if MaxReq < 1 then MaxReq := 1;
  GPaceMax    := MaxReq;
  GPaceWindow := WindowMs;
  SetLength(GPaceTimes, 0);
  GPaceNext  := 0;
  GPaceCount := 0
end;

{ wait until one more request fits into the window, then record it }
procedure PaceRequest;
var
  oldest : QWord;
begin
  if Length(GPaceTimes) <> GPaceMax then
  begin
    SetLength(GPaceTimes, GPaceMax);
    GPaceNext  := 0;
    GPaceCount := 0
  end;
  if ClRestAbortRequested then
    raise EClRestAborted.Create('upload stopped (program exit or log switch)');
  if GPaceCount >= GPaceMax then
  begin
    oldest := GPaceTimes[GPaceNext];   //the ring is full: the slot to be reused holds the oldest time
    //short steps: an abort request (exit / log switch) must not wait for the whole window
    while (GetTickCount64 - oldest < QWord(GPaceWindow) + 20) do
    begin
      if ClRestAbortRequested then
        raise EClRestAborted.Create('upload stopped (program exit or log switch)');
      Sleep(100)
    end
  end;
  GPaceTimes[GPaceNext] := GetTickCount64;
  GPaceNext := (GPaceNext + 1) mod GPaceMax;
  if GPaceCount < GPaceMax then
    Inc(GPaceCount)
end;

procedure ClRestHttpReset;
begin
  FreeAndNil(GHttp);
  GHttpKey  := '';
  GHttpUsed := False
end;

function ClRestHttp(const Method, Url, Token, UserAgent, ProxyHost, ProxyPort, ProxyUser, ProxyPass : String;
                    TimeoutMs : Integer; const Body : String;
                    out Code : Integer; out Resp, Err : String; out RetryAfter : Integer) : Boolean;
var
  n : Int64;
  i : Integer;
  h,
  key : String;
  attempt : Integer;
  ok,
  isHttps,
  tlsFail,
  timedOut : Boolean;
  ca,
  uProt, uUser, uPass, uHost, uPort, uPath, uPara : String;
  vr : Integer;
begin
  Result := False;
  Code := 0;
  Resp := '';
  Err := '';
  RetryAfter := 0;
  isHttps := LowerCase(Copy(Trim(Url), 1, 8)) = 'https://';
  ca := '';
  if isHttps and GTlsVerify then
  begin
    ca := ClRestCaBundle;
    if ca = '' then
    begin
      //without a CA bundle the server cannot be checked: do not hand the token to whoever answers
      if GTlsCaFile <> '' then
        Err := 'CA certificate file ' + GTlsCaFile + ' not found'
      else
        Err := 'no CA certificate bundle found (install ca-certificates)';
      Err := Err + ' - the TLS certificate of the server cannot be checked, so the API token was NOT sent' +
             ' (switch the check off with Preferences > Online log upload > ClubLog > "Verify TLS" at your own risk)';
      exit
    end
  end;
  ParseURL(Url, uProt, uUser, uPass, uHost, uPort, uPath, uPara);
  if GHooks = nil then
    GHooks := TClRestHooks.Create;
  GHooks.Host := uHost;
  key := ProxyHost + '|' + ProxyPort + '|' + ProxyUser + '|' + ProxyPass + '|' + BoolToStr(GTlsVerify, True) + '|' + ca;
  if (GHttp <> nil) and (GHttpKey <> key) then
    ClRestHttpReset;
  ok := False;
  for attempt := 1 to 2 do
  begin
    PaceRequest;   //every attempt counts: never more than Club Log's 60 requests per minute
    if GHttp = nil then
    begin
      GHttp := THTTPSend.Create;
      GHttp.Protocol  := '1.1';   //HTTP/1.0 closes the socket after every answer
      GHttp.ProxyHost := ProxyHost;
      GHttp.ProxyPort := ProxyPort;
      GHttp.ProxyUser := ProxyUser;
      GHttp.ProxyPass := ProxyPass;
      GHttp.Sock.ConnectionTimeout := C_CLREST_CONNECT_TIMEOUT;
      GHttp.Sock.OnStatus := @GHooks.SockStatus;
      if GTlsVerify then
      begin
        GHttp.Sock.SSL.VerifyCert := True;
        GHttp.Sock.SSL.CertCAFile := ca;
        GHttp.Sock.SSL.OnVerifyCert := @GHooks.VerifyHost
      end;
      GHttpKey  := key;
      GHttpUsed := False
    end;
    GHooks.GotBytes := False;
    GHooks.Mismatch := False;
    GHttp.Clear;
    GHttp.Timeout := TimeoutMs;
    GHttp.UserAgent := UserAgent;
    GHttp.Headers.Add('Accept: application/json');
    GHttp.Headers.Add('Authorization: Bearer ' + Token);
    if Length(Body) > 0 then
    begin
      GHttp.MimeType := 'application/json';
      GHttp.Document.Write(Body[1], Length(Body))
    end;
    ok := GHttp.HTTPMethod(Method, Url) and (GHttp.ResultCode > 0);
    if ok then
      break;
    timedOut := GHttp.Sock.LastError = WSAETIMEDOUT;
    tlsFail := False;
    if GHooks.Mismatch then
    begin
      tlsFail := True;
      Err := 'TLS certificate check failed: ' + GHooks.HostErr + ' - nothing was sent'
    end
    else if isHttps and GTlsVerify and (not GHooks.GotBytes) and (not GHttp.Sock.SSL.SSLEnabled) and (GHttp.Sock.LastError = WSASYSNOTREADY) and
            (GHttp.Sock.SSL.GetVerifyCert <> 0) and (GHttp.Sock.SSL.LastErrorDesc <> '') then
    begin
      tlsFail := True;
      vr := GHttp.Sock.SSL.GetVerifyCert;
      Err := 'TLS certificate check failed: ' + VerifyErrText(vr) + ' (' + IntToStr(vr) + '; ' +
             GHttp.Sock.SSL.LastErrorDesc + ') - nothing was sent'
    end
    else if GHttp.Sock.LastError <> 0 then
      Err := GHttp.Sock.LastErrorDesc + ' (' + IntToStr(GHttp.Sock.LastError) + ')'
    else
      Err := 'no answer from the server';
    //A kept connection may have been closed by the server just before our request: try once more on a new
    //one, but ONLY when nothing of a reply came back and it was no response timeout. After a timeout the
    //server has most likely got the request already; sending it again would store/delete twice.
    if (not GHttpUsed) or GHooks.GotBytes or timedOut or tlsFail then
    begin
      ClRestHttpReset;
      exit
    end;
    ClRestHttpReset
  end;
  if not ok then
    exit;
  Err := '';
  GHttpUsed := True;
  Code := GHttp.ResultCode;
  for i := 0 to GHttp.Headers.Count - 1 do
  begin
    h := GHttp.Headers[i];
    if LowerCase(Copy(h, 1, 12)) = 'retry-after:' then
      RetryAfter := ClRestRetryAfterSecs(Copy(h, 13, MaxInt))
  end;
  n := GHttp.Document.Size;
  SetLength(Resp, n);
  if n > 0 then
  begin
    GHttp.Document.Position := 0;
    GHttp.Document.Read(Resp[1], n)
  end;
  Result := True
end;

function ClRestPost(const Url, Token, UserAgent, ProxyHost, ProxyPort, ProxyUser, ProxyPass : String;
                    TimeoutMs : Integer; const Body : String;
                    out Code : Integer; out Resp, Err : String) : Boolean;
var
  ra : Integer;
begin
  Result := ClRestHttp('POST', Url, Token, UserAgent, ProxyHost, ProxyPort, ProxyUser, ProxyPass,
                       TimeoutMs, Body, Code, Resp, Err, ra)
end;


var
  GClRestAbort : LongInt = 0;

procedure ClRestAbort(Value : Boolean);
begin
  if Value then
    InterLockedExchange(GClRestAbort, 1)
  else
    InterLockedExchange(GClRestAbort, 0)
end;

function ClRestAbortRequested : Boolean;
begin
  Result := InterLockedCompareExchange(GClRestAbort, 0, 0) <> 0
end;

initialization
  InitCriticalSection(GBlockCS);

finalization
  ClRestHttpReset;
  FreeAndNil(GHooks);
  DoneCriticalSection(GBlockCS);

end.
