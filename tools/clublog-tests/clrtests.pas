{ Tests of src/uClubLogRest.pas.
    mkdir -p /tmp/clrt; cd tools/clublog-tests
    fpc -Fu../../src -Fu../../src/synapse -FU/tmp/clrt -FE/tmp/clrt clrtests.pas
    python3 ../mock_clublog_rest.py 8765 &      # without the server only the parser tests run
    /tmp/clrt/clrtests 8765
  Full run (control files of the mock in $CLREST_CTL, see tools/mock_clublog_rest.py):
    export CLREST_CTL=/tmp/clrt_ctl; mkdir -p $CLREST_CTL
    python3 ../mock_clublog_rest.py 8765 & python3 ../mock_clublog_rest.py 8766 keepalive &
    python3 ../mock_clublog_rest.py 8767 dropper & (silent TCP listener on 8768)
    python3 ../mock_clublog_rest.py 8769 noreply2 &
    CLREST_TLS_CERT=cert.pem CLREST_TLS_KEY=key.pem python3 ../mock_clublog_rest.py 8770 keepalive &
      (self-signed certificate for DNS:localhost only)
    /tmp/clrt/clrtests 8765 8766 8767 8768 8769 8770 cert.pem }
program clrtests;

{$mode objfpc}{$H+}

uses
  Classes, SysUtils, DateUtils, fpjson, jsonparser, uClubLogRest;

var
  Fails, Total : Integer;

{ control files of the mock (CLREST_CTL dir, else /tmp/clrest_<name>) }
function CtlPath(const Name : String) : String;
var
  d : String;
begin
  d := GetEnvironmentVariable('CLREST_CTL');
  if d <> '' then
    Result := IncludeTrailingPathDelimiter(d) + Name
  else
    Result := '/tmp/clrest_' + Name
end;

procedure SetCtl(const Name, Value : String);
var
  t : TStringList;
begin
  if Value = '' then
  begin
    DeleteFile(CtlPath(Name));
    exit
  end;
  t := TStringList.Create;
  try
    t.Text := Value;
    t.SaveToFile(CtlPath(Name))
  finally
    t.Free
  end
end;

{ lines of the mock's request log that contain Marker }
function LogCount(const Marker : String) : Integer;
var
  t : TStringList;
  i : Integer;
begin
  Result := 0;
  if not FileExists(CtlPath('requests.log')) then
    exit;
  t := TStringList.Create;
  try
    t.LoadFromFile(CtlPath('requests.log'));
    for i := 0 to t.Count - 1 do
      if Pos(Marker, t[i]) > 0 then
        Inc(Result)
  finally
    t.Free
  end
end;

procedure Check(const Name : String; Cond : Boolean);
begin
  Inc(Total);
  if not Cond then
  begin
    Inc(Fails);
    Writeln('FAIL: ', Name)
  end
end;

procedure ParserTests;
var
  r : TClRestResult;
  rs : TClRestResults;
  sl : TStringList;
  b, u : String;
  j : TJSONData;
begin
  b := ClRestSingleBody('G7VJR', '<QSO_DATE:8>20260102<CALL:5>VK0IR<EOR>');
  j := GetJSON(b);
  Check('single body call', TJSONObject(j).Get('call', '') = 'G7VJR');
  Check('single body adif', TJSONObject(j).Get('adif', '') = '<QSO_DATE:8>20260102<CALL:5>VK0IR<EOR>');
  j.Free;
  sl := TStringList.Create;
  try
    sl.Add('<CALL:3>AAA<EOR>');
    sl.Add('<CALL:3>BBB<EOR>');
    b := ClRestBatchBody('G7VJR', sl);
    j := GetJSON(b);
    Check('batch body 2 items', (TJSONObject(j).Arrays['qsos'].Count = 2) and
          (TJSONObject(TJSONObject(j).Arrays['qsos'][1]).Get('adif', '') = '<CALL:3>BBB<EOR>') and
          (TJSONObject(TJSONObject(j).Arrays['qsos'][0]).Get('call', '') = 'G7VJR'));
    j.Free
  finally
    sl.Free
  end;
  // utf-8 text survives the JSON round trip unchanged
  u := UTF8Encode(WideString(#$5C71#$7530));
  b := ClRestSingleBody('G7VJR', '<NAME:6>' + u + '<EOR>');
  j := GetJSON(b);
  Check('utf8 round trip', TJSONObject(j).Get('adif', '') = '<NAME:6>' + u + '<EOR>');
  j.Free;

  r := ClRestParseSingle(201, '{"status":"created","qsoid":12345}');
  Check('created', (r.Kind = crkOk) and (r.Status = 'created') and (r.QsoId = '12345'));
  r := ClRestParseSingle(201, '{"status":"created","qsoid":null}');
  Check('created, null qsoid (test token)', (r.Kind = crkOk) and (r.QsoId = ''));
  r := ClRestParseSingle(401, '{"error":{"code":"unauthorized","message":"bad token","details":null}}');
  Check('401 nested error message', (r.Kind = crkAuth) and (r.Message = 'bad token'));
  r := ClRestParseSingle(200, '{"status":"duplicate","qsoid":7}');
  Check('duplicate is ok', (r.Kind = crkOk) and (r.Status = 'duplicate'));
  r := ClRestParseSingle(200, '{"status":"updated","qsoid":7,"message":"QSL updated"}');
  Check('updated is ok', (r.Kind = crkOk) and (r.Status = 'updated') and (r.Message = 'QSL updated'));
  r := ClRestParseSingle(201, '{"status":"created","qsoid":9,"warning":"Band adjusted"}');
  Check('warning kept', (r.Kind = crkOk) and (r.Warning = 'Band adjusted'));
  r := ClRestParseSingle(422, '{"message":"invalid band"}');
  Check('422 rejected', (r.Kind = crkRejected) and (r.Message = 'invalid band'));
  r := ClRestParseSingle(403, '{"message":"Invalid token"}');
  Check('403 auth', (r.Kind = crkAuth) and (r.Message = 'Invalid token'));
  r := ClRestParseSingle(401, '');
  Check('401 auth default text', (r.Kind = crkAuth) and (r.Message <> ''));
  r := ClRestParseSingle(429, '{"message":"slow down"}');
  Check('429 limit', r.Kind = crkLimit);
  r := ClRestParseSingle(503, 'upstream down');
  Check('503 server, non-json body kept', (r.Kind = crkServer) and (r.Message = 'upstream down'));
  r := ClRestParseSingle(404, '{"message":"not found"}');
  Check('404 other', r.Kind = crkOther);
  r := ClRestParseSingle(200, 'not json at all');
  Check('13: 200 with a non-json body is NOT a success', (r.Kind = crkOther) and (Pos('REST URL', r.Message) > 0));
  r := ClRestParseSingle(200, '{"status":"weird"}');
  Check('unknown status = other', r.Kind = crkOther);
  r := ClRestParseSingle(500, '{"status":"created"}');
  Check('http error code wins over status field', r.Kind = crkServer);

  Check('batch results object',
        ClRestParseBatch(200, '{"results":[{"status":"created","qsoid":1},{"status":"rejected","message":"bad"},{"status":"duplicate"}]}', 3, rs)
        and (rs[0].Kind = crkOk) and (rs[1].Kind = crkRejected) and (rs[1].Message = 'bad') and (rs[2].Kind = crkOk));
  Check('batch top-level array',
        ClRestParseBatch(200, '[{"status":"created"},{"status":"updated"}]', 2, rs) and (rs[1].Status = 'updated'));
  Check('batch first array member of another name',
        ClRestParseBatch(200, '{"count":2,"qsos":[{"status":"created"},{"status":"created"}]}', 2, rs) and (rs[0].Kind = crkOk));
  Check('batch wrong count = not readable', not ClRestParseBatch(200, '{"results":[{"status":"created"}]}', 2, rs));
  Check('batch no array = not readable', not ClRestParseBatch(200, '{"ok":true}', 2, rs));
  Check('batch not json = not readable', not ClRestParseBatch(200, 'OK', 2, rs));
  Check('batch http 403 = all auth',
        ClRestParseBatch(403, '{"message":"Invalid token"}', 2, rs) and (rs[0].Kind = crkAuth) and (rs[1].Kind = crkAuth));
  Check('3: batch http 422 = not readable (send one by one), nothing rejected',
        (not ClRestParseBatch(422, '{"message":"between 1 and 100"}', 3, rs)) and (Length(rs) = 3) and
        (rs[0].Kind <> crkRejected) and (rs[2].Kind <> crkRejected));

  // Retry-After (429)
  r := ClRestParseSingle(429, '{"error":{"code":"rate_limited","message":"slow down","details":{"retry_after":300}}}');
  Check('429 retry_after from details', (r.Kind = crkLimit) and (r.RetryAfter = 300) and (r.Message = 'slow down'));
  r := ClRestParseSingle(429, '{"message":"slow down"}');
  Check('429 without retry_after = 0', r.RetryAfter = 0);
  Check('Retry-After header seconds', ClRestRetryAfterSecs(' 120 ') = 120);
  Check('14: Retry-After http-date in the past = 1', ClRestRetryAfterSecs('Wed, 21 Oct 2015 07:28:00 GMT') = 1);
  Check('batch 429 keeps retry_after',
        ClRestParseBatch(429, '{"error":{"code":"rate_limited","message":"x","details":{"retry_after":60}}}', 2, rs)
        and (rs[1].Kind = crkLimit) and (rs[1].RetryAfter = 60));

  // qsoid used in a URL path
  Check('qsoid digits ok', ClRestValidQsoId('123456789') and ClRestValidQsoId('0') and ClRestValidQsoId('12345678901234567890'));
  Check('qsoid empty refused', not ClRestValidQsoId(''));
  Check('qsoid too long refused', not ClRestValidQsoId('123456789012345678901'));
  Check('qsoid path chars refused', not ClRestValidQsoId('12/34') and not ClRestValidQsoId('../1') and not ClRestValidQsoId('12?x=1'));
  Check('qsoid sign/space/letters refused', not ClRestValidQsoId('-5') and not ClRestValidQsoId('1 2') and not ClRestValidQsoId('12a') and not ClRestValidQsoId('1.5'));

  // delete
  r := ClRestParseDelete(200, '{"status":"deleted","qsoid":123}');
  Check('delete 200 deleted', (r.Kind = crkOk) and (r.Status = 'deleted'));
  r := ClRestParseDelete(404, '{"error":{"code":"not_found","message":"No such QSO","details":null}}');
  Check('delete 404 = not_found, done', (r.Kind = crkOk) and (r.Status = 'not_found'));
  r := ClRestParseDelete(204, '');
  Check('delete 204 empty = deleted', (r.Kind = crkOk) and (r.Status = 'deleted'));
  r := ClRestParseDelete(401, '{"error":{"code":"unauthorized","message":"bad token","details":null}}');
  Check('delete 401 auth', r.Kind = crkAuth);
  r := ClRestParseDelete(429, '{"error":{"code":"rate_limited","message":"x","details":{"retry_after":60}}}');
  Check('delete 429 limit', (r.Kind = crkLimit) and (r.RetryAfter = 60));
  r := ClRestParseDelete(503, 'down');
  Check('delete 503 server', r.Kind = crkServer);
  r := ClRestParseDelete(200, '{"status":"created"}');
  Check('delete 200 with an odd status = other', r.Kind = crkOther);
  sl := TStringList.Create;
  try
    sl.Add('11');
    sl.Add('22');
    sl.Add('abc');
    b := ClRestDeletionsBody(sl);
    j := GetJSON(b);
    Check('deletions body numbers', (TJSONObject(j).Arrays['qsoids'].Count = 3) and
          (TJSONObject(j).Arrays['qsoids'][0].JSONType = jtNumber) and
          (TJSONObject(j).Arrays['qsoids'][1].AsInt64 = 22) and
          (TJSONObject(j).Arrays['qsoids'][2].AsString = 'abc'));
    j.Free;
    sl.Delete(2);
    Check('deletions matched by qsoid (any order)',
          ClRestParseDeletions(200, '{"results":[{"qsoid":22,"status":"not_found"},{"qsoid":11,"status":"deleted"}]}', sl, rs)
          and (rs[0].Status = 'deleted') and (rs[1].Status = 'not_found') and (rs[0].Kind = crkOk) and (rs[1].Kind = crkOk));
    Check('deletions without qsoid matched by position',
          ClRestParseDeletions(200, '[{"status":"deleted"},{"status":"deleted"}]', sl, rs) and (rs[1].Kind = crkOk));
    Check('deletions id missing in answer = not readable',
          not ClRestParseDeletions(200, '{"results":[{"qsoid":11,"status":"deleted"}]}', sl, rs));
    Check('deletions wrong count = not readable',
          not ClRestParseDeletions(200, '{"results":[{"status":"deleted"}]}', sl, rs));
    Check('deletions not json = not readable', not ClRestParseDeletions(200, 'OK', sl, rs));
    Check('deletions odd status = other',
          ClRestParseDeletions(200, '[{"status":"deleted"},{"status":"pending"}]', sl, rs) and (rs[1].Kind = crkOther));
    Check('deletions http 401 = all auth',
          ClRestParseDeletions(401, '{"message":"bad"}', sl, rs) and (rs[0].Kind = crkAuth) and (rs[1].Kind = crkAuth))
  finally
    sl.Free
  end
end;

{ items 3, 9, 13, 14, 15 of the build-75 audit: parser level }
procedure AuditParserTests;
var
  r : TClRestResult;
  rs : TClRestResults;
  sl, sl0 : TStringList;
  t : TDateTime;
  hd : String;
  k : Integer;
const
  C_ERR400 = '{"error":{"code":"invalid_adif","message":"ADIF record could not be parsed","details":null}}';
  C_MON : array[1..12] of String = ('Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec');
begin
  // 3: a batch / deletions request refused as a whole is not a verdict on the single contacts
  Check('3: batch http 400 = not readable', not ClRestParseBatch(400, C_ERR400, 2, rs));
  Check('3: batch http 422 with Club Log error = not readable',
        not ClRestParseBatch(422, '{"error":{"code":"invalid_request","message":"x","details":null}}', 2, rs));
  Check('3: batch http 429 still read as limit for all', ClRestParseBatch(429, '{}', 2, rs) and (rs[1].Kind = crkLimit));
  Check('3: batch http 503 still read as server for all', ClRestParseBatch(503, 'down', 2, rs) and (rs[0].Kind = crkServer));
  Check('3: batch 200 with a rejected entry is still per contact',
        ClRestParseBatch(200, '{"results":[{"status":"rejected","message":"bad band"},{"status":"created","qsoid":5}]}', 2, rs)
        and (rs[0].Kind = crkRejected) and (rs[1].Kind = crkOk));
  sl := TStringList.Create;
  try
    sl.Add('11');
    sl.Add('22');
    Check('3: deletions http 422 = not readable (delete one by one)',
          (not ClRestParseDeletions(422, '{"message":"between 1 and 100 qsoids"}', sl, rs)) and (rs[0].Kind <> crkRejected));
    Check('3: deletions http 400 = not readable', not ClRestParseDeletions(400, C_ERR400, sl, rs));
    // 13: 2xx without the expected JSON
    Check('13: deletions 200 html = not readable', not ClRestParseDeletions(200, '<html>OK</html>', sl, rs));
    Check('13: deletions 200 entries without status = other',
          ClRestParseDeletions(200, '[{},{}]', sl, rs) and (rs[0].Kind = crkOther) and (rs[1].Kind = crkOther))
  finally
    sl.Free
  end;
  // 13
  r := ClRestParseSingle(200, '{}');
  Check('13: 200 {} (no status) = other', r.Kind = crkOther);
  r := ClRestParseSingle(201, '');
  Check('13: 201 empty body = other', r.Kind = crkOther);
  r := ClRestParseSingle(200, '<html><body>Club Log</body></html>');
  Check('13: 200 html page = other, body in the message', (r.Kind = crkOther) and (Pos('Club Log', r.Message) > 0));
  r := ClRestParseSingle(200, '[{"status":"created"}]');
  Check('13: 200 array instead of object = other', r.Kind = crkOther);
  Check('13: batch 200 html = not readable', not ClRestParseBatch(200, '<html>OK</html>', 2, rs));
  Check('13: batch entries without status = other',
        ClRestParseBatch(200, '{"results":[{"qsoid":1},{"qsoid":2}]}', 2, rs) and (rs[0].Kind = crkOther) and (rs[1].Kind = crkOther));
  r := ClRestParseDelete(200, '<html>Welcome</html>');
  Check('13: delete 200 html = other', r.Kind = crkOther);
  r := ClRestParseDelete(200, '');
  Check('13: delete 200 empty = other', r.Kind = crkOther);
  r := ClRestParseDelete(200, '{}');
  Check('13: delete 200 {} = other', r.Kind = crkOther);
  r := ClRestParseDelete(204, '');
  Check('13: delete 204 empty = deleted', (r.Kind = crkOk) and (r.Status = 'deleted'));
  r := ClRestParseDelete(404, '<html>404 Not Found</html>');
  Check('13: delete 404 html = other (wrong URL), not not_found', (r.Kind = crkOther) and (r.Status <> 'not_found'));
  r := ClRestParseDelete(404, '');
  Check('13: delete 404 empty = other', r.Kind = crkOther);
  r := ClRestParseDelete(404, '{"message":"route not found"}');
  Check('13: delete 404 json without not_found = other', r.Kind = crkOther);
  r := ClRestParseDelete(404, '{"error":{"code":"route_missing","message":"x"}}');
  Check('13: delete 404 json other error code = other', r.Kind = crkOther);
  r := ClRestParseDelete(404, '{"status":"not_found","qsoid":5}');
  Check('13: delete 404 status not_found = done', (r.Kind = crkOk) and (r.Status = 'not_found'));
  r := ClRestParseDelete(404, '{"error":{"code":"NOT_FOUND","message":"No such QSO"}}');
  Check('13: delete 404 error code not_found (any case) = done', (r.Kind = crkOk) and (r.Status = 'not_found'));
  // build 79: delete codes that are given up (the request itself is refused, e.g. nginx 405)
  Check('79: give up delete on 405/400/410/501', ClRestDeleteGiveUp(405) and ClRestDeleteGiveUp(400) and
        ClRestDeleteGiveUp(410) and ClRestDeleteGiveUp(501));
  Check('79: no give up on 200/404/422/429/5xx/401/403', not (ClRestDeleteGiveUp(200) or ClRestDeleteGiveUp(404) or
        ClRestDeleteGiveUp(422) or ClRestDeleteGiveUp(429) or ClRestDeleteGiveUp(500) or ClRestDeleteGiveUp(503) or
        ClRestDeleteGiveUp(401) or ClRestDeleteGiveUp(403)));
  sl0 := TStringList.Create;
  try
    sl0.Add('3277164102');
    Check('79: deletions 405 html = readable, entry other',
          ClRestParseDeletions(405, '<html><head><title>405 Not Allowed</title></head></html>', sl0, rs) and
          (rs[0].Kind = crkOther));
    Check('79: deletions body for one id', ClRestDeletionsBody(sl0) = '{ "qsoids" : [3277164102] }')
  finally
    sl0.Free
  end;
  // 15: a 400 with Club Log's JSON error is a verdict on this one contact
  Check('15: Club Log error body recognised', ClRestIsClubLogError(C_ERR400));
  Check('15: other bodies are not Club Log errors', (not ClRestIsClubLogError('{"message":"bad"}')) and
        (not ClRestIsClubLogError('<html>400</html>')) and (not ClRestIsClubLogError('')) and
        (not ClRestIsClubLogError('{"error":"text"}')) and (not ClRestIsClubLogError('{"error":{"message":"no code"}}')));
  r := ClRestParseQso(400, C_ERR400);
  Check('15: single POST 400 + Club Log error = rejected', (r.Kind = crkRejected) and (Pos('ADIF record could not be parsed', r.Message) > 0));
  r := ClRestParseQso(400, '<html>400 Bad Request</html>');
  Check('15: single POST 400 html (proxy) = other, stops', r.Kind = crkOther);
  r := ClRestParseQso(400, '{"message":"bad json"}');
  Check('15: single POST 400 json without error.code = other', r.Kind = crkOther);
  r := ClRestParseQso(404, '{"error":{"code":"not_found","message":"x"}}');
  Check('15: single POST 404 = other (wrong URL)', r.Kind = crkOther);
  r := ClRestParseQso(415, C_ERR400);
  Check('15: single POST 415 = other', r.Kind = crkOther);
  r := ClRestParseQso(201, '{"status":"created","qsoid":3}');
  Check('15: ParseQso created = ok', (r.Kind = crkOk) and (r.QsoId = '3'));
  r := ClRestParseQso(422, '{"status":"rejected","message":"m"}');
  Check('15: ParseQso 422 = rejected', r.Kind = crkRejected);
  r := ClRestParseSingle(400, C_ERR400);
  Check('15: ParseSingle (batch/delete paths) keeps 400 as other', r.Kind = crkOther);
  // 14: Retry-After
  t := EncodeDateTime(2026, 10, 21, 7, 27, 0, 0);
  Check('14: http-date 60 s ahead', ClRestRetryAfterSecsAt('Wed, 21 Oct 2026 07:28:00 GMT', t) = 60);
  Check('14: http-date without day name', ClRestRetryAfterSecsAt('21 Oct 2026 07:28:00 GMT', t) = 60);
  Check('14: http-date next day', ClRestRetryAfterSecsAt('Thu, 22 Oct 2026 07:27:00 GMT', t) = 86400);
  Check('14: http-date in the past = 1', ClRestRetryAfterSecsAt('Wed, 21 Oct 2026 07:00:00 GMT', t) = 1);
  Check('14: not GMT = 0', ClRestRetryAfterSecsAt('Wed, 21 Oct 2026 07:28:00 PST', t) = 0);
  Check('14: garbage = 0', (ClRestRetryAfterSecsAt('soon', t) = 0) and (ClRestRetryAfterSecsAt('Wed, 32 Oct 2026 07:28:00 GMT', t) = 0) and
        (ClRestRetryAfterSecsAt('Wed, 21 Foo 2026 07:28:00 GMT', t) = 0) and (ClRestRetryAfterSecsAt('', t) = 0));
  Check('14: seconds', (ClRestRetryAfterSecsAt('120', t) = 120) and (ClRestRetryAfterSecs(' 5 ') = 5));
  Check('14: negative / mixed = 0', (ClRestRetryAfterSecs('-5') = 0) and (ClRestRetryAfterSecs('12a') = 0));
  // the real clock: a date 120 s from now (UTC)
  t := IncSecond(Now + GetLocalTimeOffset / MinsPerDay, 120);
  hd := 'Mon, ' + FormatDateTime('dd', t) + ' ' + C_MON[MonthOf(t)] + ' ' + FormatDateTime('yyyy hh":"nn":"ss', t) + ' GMT';
  k := ClRestRetryAfterSecs(hd);
  Check('14: http-date 120 s from now (UTC) = 118..121 s', (k >= 118) and (k <= 121));
  Writeln('  Retry-After ', hd, ' -> ', k, ' s');
  Check('14: wait = header first', ClRestWaitSecs(20, 99) = 20);
  Check('14: wait = body when no header', ClRestWaitSecs(0, 45) = 45);
  Check('14: wait = 60 s without both', (ClRestWaitSecs(0, 0) = 60) and (ClRestWaitSecs(-1, -3) = 60));
  Check('14: wait clamped to 3600', (ClRestWaitSecs(99999, 0) = 3600) and (ClRestWaitSecs(0, 7200) = 3600));
  Check('14: wait at least 1', ClRestWaitSecs(1, 0) = 1);
  // 9: 401/403 block key = token + callsign + URL
  ClRestClearBlock;
  Check('9: nothing blocked at start', not ClRestIsBlocked(ClRestBlockKey('cl_x', 'JQ1TST', '')));
  ClRestBlock(ClRestBlockKey('cl_x', 'jq1tst ', 'https://clublog.org/api/v1/'));
  Check('9: same token/call/url blocked (normalised)', ClRestIsBlocked(ClRestBlockKey('cl_x', 'JQ1TST', 'https://clublog.org/api/v1')));
  Check('9: empty url = default url', ClRestIsBlocked(ClRestBlockKey('cl_x', 'JQ1TST', '')));
  Check('9: other callsign resumes', not ClRestIsBlocked(ClRestBlockKey('cl_x', 'JQ1TSU', '')));
  Check('9: other token resumes', not ClRestIsBlocked(ClRestBlockKey('cl_y', 'JQ1TST', '')));
  Check('9: other url resumes', not ClRestIsBlocked(ClRestBlockKey('cl_x', 'JQ1TST', 'http://127.0.0.1:8770/api/v1')));
  ClRestClearBlock;
  Check('9: ClRestClearBlock (Preferences OK) resumes', not ClRestIsBlocked(ClRestBlockKey('cl_x', 'JQ1TST', '')));
  Check('9: NormUrl', (ClRestNormUrl(' https://a/b// ') = 'https://a/b') and (ClRestNormUrl('') = C_CLREST_URL))
end;

{ items 3, 13, 14, 15 against the plain mock }
procedure AuditNetTests(const Port : String);
var
  url, resp, err : String;
  code, ra, k : Integer;
  r : TClRestResult;
  rs : TClRestResults;
  sl : TStringList;
  qid : String;
begin
  ClRestHttpReset;
  url := 'http://127.0.0.1:' + Port + '/api/v1';
  // 13
  SetCtl('single_mode', 'text200');
  ClRestHttp('POST', url + '/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
             ClRestSingleBody('G7VJR', '<CALL:5>A13X1<EOR>'), code, resp, err, ra);
  r := ClRestParseQso(code, resp);
  Check('net 13: POST answered 200 + html = other (not marked)', (code = 200) and (r.Kind = crkOther));
  SetCtl('single_mode', 'empty200');
  ClRestHttp('POST', url + '/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
             ClRestSingleBody('G7VJR', '<CALL:5>A13X2<EOR>'), code, resp, err, ra);
  Check('net 13: POST answered 200 + empty body = other', (code = 200) and (ClRestParseQso(code, resp).Kind = crkOther));
  // 15
  SetCtl('single_mode', 'json400');
  ClRestHttp('POST', url + '/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
             ClRestSingleBody('G7VJR', '<CALL:5>A15X1<EOR>'), code, resp, err, ra);
  r := ClRestParseQso(code, resp);
  Check('net 15: POST 400 + Club Log error = rejected (queue goes on)', (code = 400) and (r.Kind = crkRejected));
  SetCtl('single_mode', 'html400');
  ClRestHttp('POST', url + '/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
             ClRestSingleBody('G7VJR', '<CALL:5>A15X2<EOR>'), code, resp, err, ra);
  Check('net 15: POST 400 + html = other (run stops)', (code = 400) and (ClRestParseQso(code, resp).Kind = crkOther));
  SetCtl('single_mode', '');
  // 3: batch refused as a whole -> one by one, each contact gets its own verdict
  sl := TStringList.Create;
  try
    sl.Add('<CALL:5>A3OK1<EOR>');
    sl.Add('<CALL:7>BADQSO3<EOR>');
    SetCtl('batch_mode', 'whole422');
    ClRestHttp('POST', url + '/qso/batch', 'cl_good', 'clrtests', '', '', '', '', 5000,
               ClRestBatchBody('G7VJR', sl), code, resp, err, ra);
    Check('net 3: batch 422 as a whole = not readable', (code = 422) and not ClRestParseBatch(code, resp, 2, rs));
    SetCtl('batch_mode', '');
    ClRestHttp('POST', url + '/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
               ClRestSingleBody('G7VJR', sl[0]), code, resp, err, ra);
    r := ClRestParseQso(code, resp);
    Check('net 3: one by one: first contact created', (r.Kind = crkOk) and (r.Status = 'created'));
    ClRestHttp('POST', url + '/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
               ClRestSingleBody('G7VJR', sl[1]), code, resp, err, ra);
    Check('net 3: one by one: second contact rejected on its own', ClRestParseQso(code, resp).Kind = crkRejected);
    SetCtl('batch_mode', 'whole400');
    ClRestHttp('POST', url + '/qso/batch', 'cl_good', 'clrtests', '', '', '', '', 5000,
               ClRestBatchBody('G7VJR', sl), code, resp, err, ra);
    Check('net 3: batch 400 as a whole = not readable', (code = 400) and not ClRestParseBatch(code, resp, 2, rs));
    SetCtl('batch_mode', 'text200');
    ClRestHttp('POST', url + '/qso/batch', 'cl_good', 'clrtests', '', '', '', '', 5000,
               ClRestBatchBody('G7VJR', sl), code, resp, err, ra);
    Check('net 13: batch 200 html = not readable', (code = 200) and not ClRestParseBatch(code, resp, 2, rs));
    SetCtl('batch_mode', '');
    // deletions refused as a whole
    sl.Clear;
    for k := 1 to 2 do
    begin
      ClRestHttp('POST', url + '/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
                 ClRestSingleBody('G7VJR', '<CALL:6>A3DEL' + IntToStr(k) + '<EOR>'), code, resp, err, ra);
      sl.Add(ClRestParseSingle(code, resp).QsoId)
    end;
    SetCtl('del_mode', 'whole422');
    ClRestHttp('POST', url + '/qso/deletions', 'cl_good', 'clrtests', '', '', '', '', 5000,
               ClRestDeletionsBody(sl), code, resp, err, ra);
    Check('net 3: deletions 422 as a whole = not readable', (code = 422) and not ClRestParseDeletions(code, resp, sl, rs));
    SetCtl('del_mode', 'text200');
    ClRestHttp('POST', url + '/qso/deletions', 'cl_good', 'clrtests', '', '', '', '', 5000,
               ClRestDeletionsBody(sl), code, resp, err, ra);
    Check('net 13: deletions 200 html = not readable', (code = 200) and not ClRestParseDeletions(code, resp, sl, rs));
    SetCtl('del_mode', '');
    ClRestHttp('DELETE', url + '/qso/' + sl[0], 'cl_good', 'clrtests', '', '', '', '', 5000, '', code, resp, err, ra);
    Check('net 3: one by one: delete 1 deleted', ClRestParseDelete(code, resp).Status = 'deleted');
    ClRestHttp('DELETE', url + '/qso/' + sl[1], 'cl_good', 'clrtests', '', '', '', '', 5000, '', code, resp, err, ra);
    Check('net 3: one by one: delete 2 deleted', ClRestParseDelete(code, resp).Status = 'deleted');
    // 13: 404 of a wrong REST URL / html
    qid := sl[0];
    ClRestHttp('DELETE', 'http://127.0.0.1:' + Port + '/wrong/qso/' + qid, 'cl_good', 'clrtests', '', '', '', '', 5000, '',
               code, resp, err, ra);
    Check('net 13: DELETE on a wrong URL (404 json, no not_found) = other', (code = 404) and (ClRestParseDelete(code, resp).Kind = crkOther));
    SetCtl('delete_mode', 'html404');
    ClRestHttp('DELETE', url + '/qso/' + qid, 'cl_good', 'clrtests', '', '', '', '', 5000, '', code, resp, err, ra);
    Check('net 13: DELETE 404 html = other', (code = 404) and (ClRestParseDelete(code, resp).Kind = crkOther));
    SetCtl('delete_mode', 'text200');
    ClRestHttp('DELETE', url + '/qso/' + qid, 'cl_good', 'clrtests', '', '', '', '', 5000, '', code, resp, err, ra);
    Check('net 13: DELETE 200 html = other', (code = 200) and (ClRestParseDelete(code, resp).Kind = crkOther));
    SetCtl('delete_mode', 'nginx405');
    ClRestHttp('DELETE', url + '/qso/' + qid, 'cl_good', 'clrtests', '', '', '', '', 5000, '', code, resp, err, ra);
    Check('net 79: mock DELETE nginx405 = 405 html, other, given up', (code = 405) and
          (ClRestParseDelete(code, resp).Kind = crkOther) and ClRestDeleteGiveUp(code));
    SetCtl('delete_mode', '');
    ClRestHttp('DELETE', url + '/qso/' + qid, 'cl_good', 'clrtests', '', '', '', '', 5000, '', code, resp, err, ra);
    r := ClRestParseDelete(code, resp);
    Check('net 13: DELETE of a gone qsoid (Club Log not_found error) = done', (code = 404) and (r.Kind = crkOk) and (r.Status = 'not_found'))
  finally
    sl.Free
  end;
  // 14: 5xx Retry-After
  SetCtl('srv_retry_after', '120');
  ClRestHttp('POST', url + '/qso', 'cl_srv', 'clrtests', '', '', '', '', 5000,
             ClRestSingleBody('G7VJR', '<CALL:5>A14X1<EOR>'), code, resp, err, ra);
  r := ClRestParseQso(code, resp);
  Check('net 14: 503 Retry-After 120 -> wait 120 s', (code = 503) and (r.Kind = crkServer) and (ClRestWaitSecs(ra, r.RetryAfter) = 120));
  SetCtl('srv_retry_after', 'Wed, 21 Oct 2015 07:28:00 GMT');
  ClRestHttp('POST', url + '/qso', 'cl_srv', 'clrtests', '', '', '', '', 5000,
             ClRestSingleBody('G7VJR', '<CALL:5>A14X2<EOR>'), code, resp, err, ra);
  Check('net 14: 503 Retry-After http-date in the past -> 1 s', (ra = 1) and (ClRestWaitSecs(ra, 0) = 1));
  SetCtl('srv_retry_after', '86400');
  ClRestHttp('POST', url + '/qso', 'cl_srv', 'clrtests', '', '', '', '', 5000,
             ClRestSingleBody('G7VJR', '<CALL:5>A14X3<EOR>'), code, resp, err, ra);
  Check('net 14: 503 Retry-After one day -> clamped to 3600 s', (ra = 86400) and (ClRestWaitSecs(ra, 0) = 3600));
  SetCtl('srv_retry_after', '');
  ClRestHttp('POST', url + '/qso', 'cl_srv', 'clrtests', '', '', '', '', 5000,
             ClRestSingleBody('G7VJR', '<CALL:5>A14X4<EOR>'), code, resp, err, ra);
  Check('net 14: 503 without Retry-After -> 60 s', (ra = 0) and (ClRestWaitSecs(ra, ClRestParseQso(code, resp).RetryAfter) = 60))
end;

{ item 8: retry only when nothing of the reply came back, every attempt is paced }
procedure RetryTests(const PortNoReply, PortKeep : String);
var
  url, resp, err : String;
  code, ra, before : Integer;
  ok : Boolean;
  t0, t1 : QWord;
begin
  ClRestHttpReset;
  ClRestSetPace(2, 2000);
  url := 'http://127.0.0.1:' + PortNoReply + '/api/v1';
  t0 := GetTickCount64;
  ok := ClRestHttp('POST', url + '/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
                   ClRestSingleBody('G7VJR', '<CALL:6>R8NR1X<EOR>'), code, resp, err, ra);
  Check('8: first request on the noreply2 server answered', ok and (code = 201));
  // the kept connection dies under the second request without a byte of answer: one retry on a new one
  ok := ClRestHttp('POST', url + '/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
                   ClRestSingleBody('G7VJR', '<CALL:6>R8NR2X<EOR>'), code, resp, err, ra);
  t1 := GetTickCount64;
  Check('8: zero bytes back on a kept connection -> retried on a new one, answered', ok and (code = 201));
  Check('8: the server saw the request twice (first one unanswered)', LogCount('R8NR2X') = 2);
  Writeln('  noreply2: 2 calls = 3 attempts in ', t1 - t0, ' ms (pace 2 per 2 s)');
  Check('8: the retry went through the pacing (3rd attempt waited for the 2 s window)', t1 - t0 >= 1900);
  ClRestSetPace(50, 60000);
  // response timeout on a kept connection: no second request
  ClRestHttpReset;
  url := 'http://127.0.0.1:' + PortKeep + '/api/v1';
  ok := ClRestHttp('POST', url + '/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
                   ClRestSingleBody('G7VJR', '<CALL:6>R8TO1X<EOR>'), code, resp, err, ra);
  Check('8: keep-alive first request answered', ok);
  SetCtl('delay', '2500');
  before := LogCount('R8TO2X');
  t0 := GetTickCount64;
  ok := ClRestHttp('POST', url + '/qso', 'cl_good', 'clrtests', '', '', '', '', 1000,
                   ClRestSingleBody('G7VJR', '<CALL:6>R8TO2X<EOR>'), code, resp, err, ra);
  t1 := GetTickCount64;
  SetCtl('delay', '');
  Writeln('  response timeout: failed after ', t1 - t0, ' ms: ', err);
  Check('8: response timeout = failure', not ok);
  Check('8: response timeout = NOT sent again', LogCount('R8TO2X') - before = 1);
  Check('8: response timeout gives up after one timeout (< 2.4 s)', t1 - t0 < 2400);
  Sleep(1700);   //let the mock finish its late answer
  ok := ClRestHttp('POST', url + '/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
                   ClRestSingleBody('G7VJR', '<CALL:6>R8TO3X<EOR>'), code, resp, err, ra);
  Check('8: next request after a timeout works (new connection)', ok and (code = 201))
end;

{ item 10: certificate check (mock with a self-signed certificate for DNS:localhost) }
procedure TlsTests(const Port, CertFile : String);
var
  resp, err : String;
  code, ra, before : Integer;
  ok : Boolean;
begin
  ClRestHttpReset;
  ClRestSetTls(True, '');
  Check('10: a system CA bundle is found here', ClRestCaBundle <> '');
  Writeln('  CA bundle: ', ClRestCaBundle);
  before := LogCount('T10');
  ok := ClRestHttp('POST', 'https://localhost:' + Port + '/api/v1/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
                   ClRestSingleBody('G7VJR', '<CALL:6>T10A1X<EOR>'), code, resp, err, ra);
  Writeln('  unknown certificate: ', err);
  Check('10: verification on + unknown (self-signed) certificate = refused', not ok);
  Check('10: the refusal names the certificate', Pos('certificate', LowerCase(err)) > 0);
  Check('10: nothing (no token) reached the server', LogCount('T10') = before);
  ClRestSetTls(True, CertFile);
  ok := ClRestHttp('POST', 'https://localhost:' + Port + '/api/v1/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
                   ClRestSingleBody('G7VJR', '<CALL:6>T10A2X<EOR>'), code, resp, err, ra);
  Check('10: CA file = that certificate -> accepted', ok and (code = 201));
  if not ok then Writeln('  ', err);
  ok := ClRestHttp('POST', 'https://127.0.0.1:' + Port + '/api/v1/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
                   ClRestSingleBody('G7VJR', '<CALL:6>T10A3X<EOR>'), code, resp, err, ra);
  Writeln('  host name mismatch: ', err);
  Check('10: trusted certificate but another host name (127.0.0.1) = refused', not ok);
  Check('10: the refusal names the host name', Pos('host name', err) > 0);
  Check('10: nothing of the mismatch request reached the server', LogCount('T10A3X') = 0);
  ClRestSetTls(False, '');
  ok := ClRestHttp('POST', 'https://127.0.0.1:' + Port + '/api/v1/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
                   ClRestSingleBody('G7VJR', '<CALL:6>T10A4X<EOR>'), code, resp, err, ra);
  Check('10: verification off -> self-signed accepted', ok and (code = 201));
  ClRestSetTls(True, '/nonexistent/ca-bundle.pem');
  before := LogCount('T10');
  ok := ClRestHttp('POST', 'https://localhost:' + Port + '/api/v1/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
                   ClRestSingleBody('G7VJR', '<CALL:6>T10A5X<EOR>'), code, resp, err, ra);
  Writeln('  no CA bundle: ', err);
  Check('10: no CA bundle + verification on = not sent', (not ok) and (Pos('NOT sent', err) > 0));
  Check('10: no CA bundle: the server saw nothing', LogCount('T10') = before);
  ClRestSetTls(False, '/nonexistent/ca-bundle.pem');
  ok := ClRestHttp('POST', 'https://localhost:' + Port + '/api/v1/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
                   ClRestSingleBody('G7VJR', '<CALL:6>T10A6X<EOR>'), code, resp, err, ra);
  Check('10: no CA bundle but verification off = sent', ok and (code = 201));
  ClRestSetTls(True, '');
  ClRestHttpReset
end;

procedure NetTests(Port : String);
var
  url, resp, err : String;
  code : Integer;
  r : TClRestResult;
  rs : TClRestResults;
  sl : TStringList;
  i, ra : Integer;
  qid : String;
begin
  url := 'http://127.0.0.1:' + Port + '/api/v1';
  Check('post created',
        ClRestPost(url + '/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
                   ClRestSingleBody('G7VJR', '<CALL:6>NETONE<EOR>'), code, resp, err));
  r := ClRestParseSingle(code, resp);
  Check('net created', (code = 201) and (r.Kind = crkOk) and (r.Status = 'created') and (r.QsoId <> ''));
  ClRestPost(url + '/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
             ClRestSingleBody('G7VJR', '<CALL:6>NETONE<EOR>'), code, resp, err);
  r := ClRestParseSingle(code, resp);
  Check('net duplicate', (code = 200) and (r.Status = 'duplicate') and (r.Kind = crkOk));
  ClRestPost(url + '/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
             ClRestSingleBody('G7VJR', '<CALL:7>BADQSO1<EOR>'), code, resp, err);
  r := ClRestParseSingle(code, resp);
  Check('net 422', (code = 422) and (r.Kind = crkRejected) and (r.Message <> ''));
  ClRestPost(url + '/qso', 'cl_bad', 'clrtests', '', '', '', '', 5000,
             ClRestSingleBody('G7VJR', '<CALL:6>NETTWO<EOR>'), code, resp, err);
  r := ClRestParseSingle(code, resp);
  Check('net 403', (code = 403) and (r.Kind = crkAuth) and (r.Message = 'Invalid token'));
  ClRestPost(url + '/qso', 'cl_limit', 'clrtests', '', '', '', '', 5000,
             ClRestSingleBody('G7VJR', '<CALL:6>NETTWO<EOR>'), code, resp, err);
  Check('net 429', ClRestParseSingle(code, resp).Kind = crkLimit);
  ClRestPost(url + '/qso', 'cl_test', 'clrtests', '', '', '', '', 5000,
             ClRestSingleBody('G7VJR', '<CALL:8>NETTEST1<EOR>'), code, resp, err);
  r := ClRestParseSingle(code, resp);
  Check('net test-mode token: null qsoid', (r.Kind = crkOk) and (r.QsoId = ''));
  sl := TStringList.Create;
  try
    for i := 1 to 5 do
      sl.Add('<CALL:6>BATCH' + IntToStr(i) + '<EOR>');
    sl.Add('<CALL:7>BADQSO2<EOR>');
    ClRestPost(url + '/qso/batch', 'cl_good', 'clrtests', '', '', '', '', 5000,
               ClRestBatchBody('G7VJR', sl), code, resp, err);
    Check('net batch parsed', ClRestParseBatch(code, resp, sl.Count, rs));
    Check('net batch results', (Length(rs) = 6) and (rs[0].Status = 'created') and (rs[5].Kind = crkRejected))
  finally
    sl.Free
  end;
  // 429 with a Retry-After header
  ClRestHttp('POST', url + '/qso', 'cl_limit', 'clrtests', '', '', '', '', 5000,
             ClRestSingleBody('G7VJR', '<CALL:6>NETTWO<EOR>'), code, resp, err, ra);
  r := ClRestParseSingle(code, resp);
  Check('net 429 Retry-After header', (code = 429) and (ra > 0) and (r.RetryAfter = ra));
  // delete one: created -> DELETE -> deleted, again -> 404 = not_found
  ClRestPost(url + '/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
             ClRestSingleBody('G7VJR', '<CALL:6>NETDEL<EOR>'), code, resp, err);
  qid := ClRestParseSingle(code, resp).QsoId;
  Check('net delete: has qsoid', qid <> '');
  Check('net delete request',
        ClRestHttp('DELETE', url + '/qso/' + qid, 'cl_good', 'clrtests', '', '', '', '', 5000, '', code, resp, err, ra));
  r := ClRestParseDelete(code, resp);
  Check('net deleted', (code = 200) and (r.Kind = crkOk) and (r.Status = 'deleted'));
  ClRestHttp('DELETE', url + '/qso/' + qid, 'cl_good', 'clrtests', '', '', '', '', 5000, '', code, resp, err, ra);
  r := ClRestParseDelete(code, resp);
  Check('net delete again = not_found', (code = 404) and (r.Kind = crkOk) and (r.Status = 'not_found'));
  ClRestHttp('DELETE', url + '/qso/1', 'cl_bad', 'clrtests', '', '', '', '', 5000, '', code, resp, err, ra);
  Check('net delete bad token', ClRestParseDelete(code, resp).Kind = crkAuth);
  // delete many
  sl := TStringList.Create;
  try
    for i := 1 to 2 do
    begin
      ClRestPost(url + '/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
                 ClRestSingleBody('G7VJR', '<CALL:7>NETDEL' + IntToStr(i) + '<EOR>'), code, resp, err);
      sl.Add(ClRestParseSingle(code, resp).QsoId)
    end;
    sl.Add('999999');
    ClRestHttp('POST', url + '/qso/deletions', 'cl_good', 'clrtests', '', '', '', '', 5000,
               ClRestDeletionsBody(sl), code, resp, err, ra);
    Check('net deletions parsed', ClRestParseDeletions(code, resp, sl, rs));
    Check('net deletions results', (Length(rs) = 3) and (rs[0].Status = 'deleted') and (rs[1].Status = 'deleted') and
          (rs[2].Status = 'not_found') and (rs[2].Kind = crkOk))
  finally
    sl.Free
  end;
  // refused connection
  Check('refused port gives no answer',
        not ClRestPost('http://127.0.0.1:1/api/v1/qso', 'cl_good', 'clrtests', '', '', '', '', 2000, '{}', code, resp, err));
  Check('refused port gives a reason', err <> '')
end;

function ConnCount : Integer;
var
  t : TStringList;
begin
  Result := -1;
  t := TStringList.Create;
  try
    try
      t.LoadFromFile(CtlPath('conns'));
      Result := StrToIntDef(Trim(t.Text), -1)
    except
    end
  finally
    t.Free
  end
end;

{ keep-alive mock (port), dropper mock (port2), silent TCP server (port3) }
procedure KeepAliveTests(const Port, Port2, Port3 : String);
var
  url, resp, err : String;
  code, i, ra, c0 : Integer;
  ok : Boolean;
  t0 : QWord;
begin
  ClRestHttpReset;
  url := 'http://127.0.0.1:' + Port + '/api/v1';
  c0 := ConnCount;
  if c0 < 0 then c0 := 0;
  ok := True;
  for i := 1 to 5 do
    ok := ok and ClRestHttp('POST', url + '/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
                            ClRestSingleBody('G7VJR', '<CALL:5>KEEP' + IntToStr(i) + '<EOR>'), code, resp, err, ra) and ((code = 201) or (code = 200));
  Check('keep-alive: 5 requests answered', ok);
  Check('keep-alive: one TCP connection for 5 requests', ConnCount - c0 = 1);
  // proxy settings changed -> new connection
  ClRestHttp('POST', url + '/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
             ClRestSingleBody('G7VJR', '<CALL:5>KEEP9<EOR>'), code, resp, err, ra);
  ClRestHttpReset;
  ClRestHttp('POST', url + '/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
             ClRestSingleBody('G7VJR', '<CALL:5>KEEP8<EOR>'), code, resp, err, ra);
  Check('keep-alive: reset makes a new connection', ConnCount - c0 = 2);
  // server closes the kept connection after every answer: every request must still succeed
  url := 'http://127.0.0.1:' + Port2 + '/api/v1';
  ok := True;
  for i := 1 to 4 do
    ok := ok and ClRestHttp('POST', url + '/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
                            ClRestSingleBody('G7VJR', '<CALL:5>DROP' + IntToStr(i) + '<EOR>'), code, resp, err, ra) and ((code = 201) or (code = 200));
  Check('closed keep-alive connection: all 4 requests answered', ok);
  // a server that accepts but never answers the TLS handshake: no hang (10 s connect timeout + 5 s read)
  ClRestHttpReset;
  t0 := GetTickCount64;
  ok := ClRestHttp('POST', 'https://127.0.0.1:' + Port3 + '/api/v1/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
                   '{}', code, resp, err, ra);
  Check('stalled TLS handshake fails', not ok);
  Writeln('  stalled TLS handshake gave up after ', (GetTickCount64 - t0) div 1000, ' s: ', err);
  Check('stalled TLS handshake gives up within 20 s', GetTickCount64 - t0 < 20000)
end;

{ pacing: at most 5 requests per 2 s -> 12 requests need about 4 s, the first 5 go at once }
procedure PaceTests(const Port : String);
var
  url, resp, err : String;
  code, i, ra : Integer;
  t0, t5, t12 : QWord;
begin
  ClRestSetPace(5, 2000);
  url := 'http://127.0.0.1:' + Port + '/api/v1';
  t0 := GetTickCount64;
  t5 := 0;
  for i := 1 to 12 do
  begin
    ClRestHttp('POST', url + '/qso', 'cl_good', 'clrtests', '', '', '', '', 5000,
               ClRestSingleBody('G7VJR', '<CALL:6>PACE' + IntToStr(i) + 'X<EOR>'), code, resp, err, ra);
    if i = 5 then
      t5 := GetTickCount64
  end;
  t12 := GetTickCount64;
  Writeln('  pacing 5/2 s: first 5 in ', t5 - t0, ' ms, 12 in ', t12 - t0, ' ms');
  Check('pacing: the first 5 requests are not delayed', t5 - t0 < 1000);
  Check('pacing: 12 requests take two windows (>= 4 s)', t12 - t0 >= 4000);
  Check('pacing: but not much more (< 6 s)', t12 - t0 < 6000);
  ClRestSetPace(50, 60000)
end;

begin
  DefaultSystemCodePage := CP_UTF8;
  Fails := 0;
  Total := 0;
  ParserTests;
  AuditParserTests;
  if ParamCount >= 1 then
  begin
    NetTests(ParamStr(1));
    AuditNetTests(ParamStr(1));
    PaceTests(ParamStr(1))
  end
  else
    Writeln('(no port given: network tests skipped)');
  if ParamCount >= 4 then
    KeepAliveTests(ParamStr(2), ParamStr(3), ParamStr(4))
  else
    Writeln('(keep-alive tests need 4 ports: rest keepalive dropper silent)');
  if ParamCount >= 5 then
    RetryTests(ParamStr(5), ParamStr(2))
  else
    Writeln('(retry tests need a 5th port: noreply2)');
  if ParamCount >= 7 then
    TlsTests(ParamStr(6), ParamStr(7))
  else
    Writeln('(TLS tests need a 6th port (https mock) and the certificate file)');
  Writeln(Total - Fails, '/', Total, ' checks passed');
  if Fails > 0 then
    Halt(1)
end.
