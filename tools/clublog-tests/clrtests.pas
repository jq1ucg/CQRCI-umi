{ Tests of src/uClubLogRest.pas.
    mkdir -p /tmp/clrt; cd tools/clublog-tests
    fpc -Fu../../src -Fu../../src/synapse -FU/tmp/clrt -FE/tmp/clrt clrtests.pas
    python3 ../mock_clublog_rest.py 8765 &      # without the server only the parser tests run
    /tmp/clrt/clrtests 8765 }
program clrtests;

{$mode objfpc}{$H+}

uses
  Classes, SysUtils, fpjson, jsonparser, uClubLogRest;

var
  Fails, Total : Integer;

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
  Check('200 with a non-json body is still ok', r.Kind = crkOk);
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
  Check('batch http 422 = all rejected', ClRestParseBatch(422, '{"message":"between 1 and 100"}', 3, rs) and (Length(rs) = 3) and (rs[2].Kind = crkRejected));

  // Retry-After (429)
  r := ClRestParseSingle(429, '{"error":{"code":"rate_limited","message":"slow down","details":{"retry_after":300}}}');
  Check('429 retry_after from details', (r.Kind = crkLimit) and (r.RetryAfter = 300) and (r.Message = 'slow down'));
  r := ClRestParseSingle(429, '{"message":"slow down"}');
  Check('429 without retry_after = 0', r.RetryAfter = 0);
  Check('Retry-After header seconds', ClRestRetryAfterSecs(' 120 ') = 120);
  Check('Retry-After http-date = 0', ClRestRetryAfterSecs('Wed, 21 Oct 2026 07:28:00 GMT') = 0);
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
      t.LoadFromFile('/tmp/clrest_conns');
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
  if ParamCount >= 1 then
  begin
    NetTests(ParamStr(1));
    PaceTests(ParamStr(1))
  end
  else
    Writeln('(no port given: network tests skipped)');
  if ParamCount >= 4 then
    KeepAliveTests(ParamStr(2), ParamStr(3), ParamStr(4))
  else
    Writeln('(keep-alive tests need 4 ports: rest keepalive dropper silent)');
  Writeln(Total - Fails, '/', Total, ' checks passed');
  if Fails > 0 then
    Halt(1)
end.
