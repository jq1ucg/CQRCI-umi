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

{ Classifies the reply of POST /qso/batch for Count contacts. For a non-2xx HTTP code every entry gets the
  classification of that code and the result is True. For a 2xx reply the per-contact results are read
  from the JSON; False = they could not be read (the caller should send the contacts one by one). }
function ClRestParseBatch(HttpCode : Integer; const Body : String; Count : Integer;
                          out Results : TClRestResults) : Boolean;

// body {"qsoids":[123,456]} (QsoIds.Count must be 1..C_CLREST_MAX_BATCH; numeric ids are sent as numbers)
function ClRestDeletionsBody(QsoIds : TStrings) : String;

{ Classifies the reply of DELETE /qso/<qsoid>: "deleted" and 404 (not in this account any more) are both
  crkOk (Status 'deleted' / 'not_found'), the other codes as for POST /qso. }
function ClRestParseDelete(HttpCode : Integer; const Body : String) : TClRestResult;

{ Classifies the reply of POST /qso/deletions for the ids in QsoIds, like ClRestParseBatch: entries are
  matched by their "qsoid" member when they carry one, by position otherwise. False = not readable. }
function ClRestParseDeletions(HttpCode : Integer; const Body : String; QsoIds : TStrings;
                              out Results : TClRestResults) : Boolean;

{ A qsoid is put into the URL path of DELETE /qso/<qsoid>: only 1..20 digits are accepted }
function ClRestValidQsoId(const QsoId : String) : Boolean;

{ Seconds of a Retry-After header value (delta-seconds form only; 0 = none / not a number) }
function ClRestRetryAfterSecs(const HeaderValue : String) : Integer;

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

implementation

uses
  httpsend, blcksock, ssl_openssl, ssl_openssl_lib, fpjson, jsonparser;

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
  else if st = '' then
    R.Kind := KindOfCode(HttpCode)
  else
    R.Kind := crkOther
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
      Result.Message := TrimBody(Body)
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
begin
  Result := ClRestParseSingle(HttpCode, Body);
  if HttpCode = 404 then
  begin
    Result.Kind := crkOk;
    Result.Status := 'not_found'
  end
  else if HttpCode in [200, 201, 204] then
  begin
    if Result.Status = '' then
      Result.Status := 'deleted';
    Result.Kind := crkOther;   // "created" etc. make no sense here
    FillDeleteKind(Result)
  end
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

function ClRestRetryAfterSecs(const HeaderValue : String) : Integer;
begin
  Result := StrToIntDef(Trim(HeaderValue), 0);
  if Result < 0 then
    Result := 0
end;

var
  //one HTTP/1.1 connection that is kept open between requests (keep-alive): a new TCP + TLS handshake costs
  //1-3 round trips (0.5-0.75 s to clublog.org from Japan). Only the upload thread uses it (one run at a time).
  GHttp     : THTTPSend = nil;
  GHttpKey  : String = '';      //proxy settings the connection was made with
  GHttpUsed : Boolean = False;  //at least one request went over it (the server may have closed it since)

const
  C_CLREST_CONNECT_TIMEOUT = 10000;   //ms for TCP connect + TLS handshake (synapse default 0 = wait for ever)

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
  now, oldest : QWord;
begin
  if Length(GPaceTimes) <> GPaceMax then
  begin
    SetLength(GPaceTimes, GPaceMax);
    GPaceNext  := 0;
    GPaceCount := 0
  end;
  if GPaceCount >= GPaceMax then
  begin
    oldest := GPaceTimes[GPaceNext];   //the ring is full: the slot to be reused holds the oldest time
    now := GetTickCount64;
    if now - oldest < QWord(GPaceWindow) then
      Sleep(GPaceWindow - (now - oldest) + 20)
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
  ok : Boolean;
begin
  Result := False;
  Code := 0;
  Resp := '';
  Err := '';
  RetryAfter := 0;
  key := ProxyHost + '|' + ProxyPort + '|' + ProxyUser + '|' + ProxyPass;
  if (GHttp <> nil) and (GHttpKey <> key) then
    ClRestHttpReset;
  ok := False;
  PaceRequest;   //a large backlog never goes over Club Log's 60 requests per minute
  for attempt := 1 to 2 do
  begin
    if GHttp = nil then
    begin
      GHttp := THTTPSend.Create;
      GHttp.Protocol  := '1.1';   //HTTP/1.0 closes the socket after every answer
      GHttp.ProxyHost := ProxyHost;
      GHttp.ProxyPort := ProxyPort;
      GHttp.ProxyUser := ProxyUser;
      GHttp.ProxyPass := ProxyPass;
      GHttp.Sock.ConnectionTimeout := C_CLREST_CONNECT_TIMEOUT;
      GHttpKey  := key;
      GHttpUsed := False
    end;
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
    if GHttp.Sock.LastError <> 0 then
      Err := GHttp.Sock.LastErrorDesc + ' (' + IntToStr(GHttp.Sock.LastError) + ')'
    else
      Err := 'no answer from the server';
    //a kept connection may have been closed by the server just now: try once more on a new one
    //(a repeated POST is answered as "duplicate", a repeated DELETE as 404 = not_found)
    if not GHttpUsed then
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


finalization
  ClRestHttpReset;

end.
