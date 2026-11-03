{ Unit tests of src/uSotaSpot.pas (with real entries of https://api-db2.sota.org.uk/api/spots/60/all/all, 2026-11-03).
    mkdir -p /tmp/sotat
    fpc -Fu../../src -Fu../../src/synapse -FU/tmp/sotat -FE/tmp/sotat sotatests.pas
    /tmp/sotat/sotatests                (parser/matching only)
    /tmp/sotat/sotatests <port>         (also the download against tools/mock_pota_spots.py <port>) }
program sotatests;

{$mode objfpc}{$H+}

uses
  Classes, SysUtils, uPotaSpot, uSotaSpot;

var
  Fails, Count : Integer;

procedure Check(Cond : Boolean; const Msg : String);
begin
  Inc(Count);
  if not Cond then
  begin
    Inc(Fails);
    Writeln('FAIL: ', Msg)
  end
end;

const
  // real entries (newest first, as the API sends them); unused fields (latitude, userID ...) left out
  J_REAL =
    '[' +
    '{"id":420435,"timeStamp":"2026-11-03T03:16:54.610263Z","activatorCallsign":"7K3LXA/1","activatorName":"Arata","callsign":"7K3LXA","comments":"","frequency":21.059,"mode":"CW","summitCode":"JA/KN-020","summitName":"Gongendaira","AltM":569,"AltFt":1867,"points":2,"type":"NORMAL"},' +
    '{"id":420434,"timeStamp":"2026-11-03T03:10:11.610190Z","activatorCallsign":"JI3BAP/3","activatorName":"Aki","callsign":"JI3BAP","comments":"Pse send me ur Grid Locator [sotl.as]","frequency":144.09,"mode":"CW","summitCode":"JA/SI-004","summitName":"Bunagadake","AltM":1214,"AltFt":3983,"points":8,"type":"NORMAL"},' +
    '{"id":420433,"timeStamp":"2026-11-03T03:09:56.955660Z","activatorCallsign":"VK3XE","activatorName":"Alan","callsign":"VK3XE","comments":"Qrt","frequency":14.309,"mode":"SSB","summitCode":"VK3/VN-027","summitName":"Mt Gordon","AltM":764,"AltFt":2507,"points":4,"type":"QRT"},' +
    '{"id":420432,"timeStamp":"2026-11-03T03:03:59.553148Z","activatorCallsign":"VK3PXS","activatorName":"Peter","callsign":"VK3PXS","comments":null,"frequency":7.09,"mode":"SSB","summitCode":"VK3/VW-022","summitName":"Mt Arapiles","AltM":369,"AltFt":1211,"points":1,"type":"NORMAL"},' +
    '{"id":420431,"timeStamp":"2026-11-03T03:01:45.842386Z","activatorCallsign":"VK3XE","activatorName":"Alan","callsign":"VK3XE","comments":"","frequency":14.309,"mode":"SSB","summitCode":"VK3/VN-027","summitName":"Mt Gordon","AltM":764,"AltFt":2507,"points":4,"type":"NORMAL"},' +
    '{"id":420429,"timeStamp":"2026-11-03T02:58:54.378360Z","activatorCallsign":"JQ3AJX/3","activatorName":"Atsushi","callsign":"JQ3AJX","comments":"JCC#2603 [sotl.as]","frequency":null,"mode":"","summitCode":"JA/WK-136","summitName":"Takakurayama","AltM":248,"AltFt":814,"points":1,"type":"QRT"},' +
    '{"id":420426,"timeStamp":"2026-11-03T02:53:01.570623Z","activatorCallsign":"7K3LXA/1","activatorName":"Arata","callsign":"RBNHOLE","comments":"[RBNHole] at JA1CCA 23 WPM 15 dB SNR","frequency":14.039,"mode":"CW","summitCode":"JA/KN-020","summitName":"Gongendaira","AltM":569,"AltFt":1867,"points":2,"type":null},' +
    '{"id":420424,"timeStamp":"2026-11-03T02:47:53.215151Z","activatorCallsign":"JQ3AJX/3","activatorName":"Atsushi","callsign":"JQ3AJX","comments":"JCC#2603 [sotl.as]","frequency":144.175,"mode":"SSB","summitCode":"JA/WK-136","summitName":"Takakurayama","AltM":248,"AltFt":814,"points":1,"type":"NORMAL"},' +
    '{"id":420414,"timeStamp":"2026-11-03T02:01:42.694971Z","activatorCallsign":"JR8MHA/3","activatorName":"Katsu","callsign":"JR8MHA","comments":null,"frequency":0.0,"mode":"CW","summitCode":"JA/HG-057","summitName":"Jyousenkitamine","AltM":723,"AltFt":2372,"points":4,"type":"QRT"},' +
    '{"id":420412,"timeStamp":"2026-11-03T01:44:42.865966Z","activatorCallsign":"JR8MHA/3","activatorName":"Katsu","callsign":"JR8MHA","comments":null,"frequency":7.015,"mode":"CW","summitCode":"JA/HG-057","summitName":"Jyousenkitamine","AltM":723,"AltFt":2372,"points":4,"type":"NORMAL"},' +
    '{"id":420402,"timeStamp":"2026-11-03T01:10:04.064708Z","activatorCallsign":"JA1BJT","activatorName":"Toshiro","callsign":"JP1XRI","comments":null,"frequency":430.21,"mode":"SSB","summitCode":"JA/YN-059","summitName":"Ougiyama","AltM":1138,"AltFt":3734,"points":8,"type":null},' +
    '{"id":420400,"timeStamp":"2026-11-03T01:03:33.622630Z","activatorCallsign":"JR8MHA","activatorName":"Katsu","callsign":"JR8MHA","comments":null,"frequency":18.09,"mode":"CW","summitCode":"JA/HG-057","summitName":"Jyousenkitamine","AltM":723,"AltFt":2372,"points":4,"type":"NORMAL"},' +
    '{"id":420396,"timeStamp":"2026-11-03T00:52:43.645931Z","activatorCallsign":"JR8MHA","activatorName":"Katsu","callsign":"APRS2SOTA","comments":"[APRS2SOTA] w","frequency":21.063,"mode":"CW","summitCode":"JA/HG-057","summitName":"Jyousenkitamine","AltM":723,"AltFt":2372,"points":4,"type":"NORMAL"},' +
    '{"id":420395,"timeStamp":"2026-11-03T00:51:20.724147Z","activatorCallsign":"VK3PF","activatorName":"Peter","callsign":"VK3PF","comments":"Peter also AU-8301 listening 2 m","frequency":7.032,"mode":"CW","summitCode":"VK3/VE-241","summitName":"VK3/VE-241","AltM":926,"AltFt":3038,"points":6,"type":"NORMAL"}' +
    ']';

  // what the retired endpoints answer
  J_DEPRECATED =
    '[{"id":null,"userID":null,"timeStamp":"2026-11-03T02:53:54","comments":"This API endpoint is deprecated.","callsign":null,"associationCode":"DEPRECATED","summitCode":"DEPRECATED","activatorCallsign":"DEPRECATED","activatorName":null,"frequency":"","mode":"","summitDetails":"DEPRECATED","highlightColor":null}]';

procedure TestFind;
var
  S : TSotaSpot;
  st : Integer;
  ok : Boolean;
begin
  // the example of the request
  ok := SotaFindSpot(J_REAL, '7K3LXA/1', S, st);
  Check(ok and (st = C_SOTA_LIST_OK), 'exact call found');
  Check(S.SummitCode = 'JA/KN-020', 'summit code: ' + S.SummitCode);
  Check(SotaCommentText(S) = 'JA/KN-020, Gongendaira - 569m', 'comment text: ' + SotaCommentText(S));
  Check(S.TimeStamp = '2026-11-03T03:16:54', 'newest of the 7K3LXA/1 spots (the RBNHOLE one is older): ' + S.TimeStamp);
  Check(SotaFindSpot(J_REAL, '7k3lxa', S, st) and (S.SummitCode = 'JA/KN-020'), 'main call (lower case) finds 7K3LXA/1');

  // QRT: the newer QRT spot loses against the older active one
  Check(SotaFindSpot(J_REAL, 'VK3XE', S, st) and (S.TimeStamp = '2026-11-03T03:01:45'), 'VK3XE: active spot beats the newer QRT one: ' + S.TimeStamp);
  Check(SotaFindSpot(J_REAL, 'JQ3AJX', S, st) and (S.TimeStamp = '2026-11-03T02:47:53') and (S.SummitCode = 'JA/WK-136'), 'JQ3AJX/3: null frequency, QRT skipped: ' + S.TimeStamp);
  Check(SotaFindSpot(J_REAL, 'JR8MHA/3', S, st) and (S.TimeStamp = '2026-11-03T01:44:42'), 'JR8MHA/3: exact, QRT skipped: ' + S.TimeStamp);

  // exact beats main-call match even when older
  Check(SotaFindSpot(J_REAL, 'JR8MHA', S, st) and (S.Activator = 'JR8MHA') and (S.TimeStamp = '2026-11-03T01:03:33'), 'JR8MHA: exact beats the newer JR8MHA/3: ' + S.Activator + ' ' + S.TimeStamp);

  // `callsign` is the poster of the spot, not the operator
  Check(not SotaFindSpot(J_REAL, 'JP1XRI', S, st) and (st = C_SOTA_LIST_OK), 'a spotter is not the activator');
  Check(not SotaFindSpot(J_REAL, 'RBNHOLE', S, st) and (st = C_SOTA_LIST_OK), 'RBNHOLE is not an activator');
  Check(SotaFindSpot(J_REAL, 'JA1BJT', S, st) and (S.SummitCode = 'JA/YN-059'), 'JA1BJT spotted by JP1XRI');
  Check(not SotaFindSpot(J_REAL, 'JA1XYZ', S, st) and (st = C_SOTA_LIST_OK), 'unknown call: list parsed, no spot');
  Check(not SotaFindSpot(J_REAL, '', S, st) and (st = C_SOTA_LIST_OK), 'empty call finds nothing');
  Check(SotaFindSpot(J_REAL, 'VK3PF', S, st) and (SotaCommentText(S) = 'VK3/VE-241, VK3/VE-241 - 926m'), 'summit name equal to the code: ' + SotaCommentText(S))
end;

procedure TestStatus;
var
  S : TSotaSpot;
  st : Integer;
begin
  Check(not SotaFindSpot(J_DEPRECATED, 'JA1AA', S, st) and (st = C_SOTA_DEPRECATED), 'DEPRECATED stub is detected');
  Check(not SotaFindSpot('{"error":"x"}', 'JA1AA', S, st) and (st = C_SOTA_NOT_A_LIST), 'object is not a list');
  Check(not SotaFindSpot('<html>502</html>', 'JA1AA', S, st) and (st = C_SOTA_NOT_A_LIST), 'html is not a list');
  Check(not SotaFindSpot('', 'JA1AA', S, st) and (st = C_SOTA_NOT_A_LIST), 'empty body is not a list');
  Check(not SotaFindSpot('[]', 'JA1AA', S, st) and (st = C_SOTA_LIST_OK), 'empty list is a list');
  Check(not SotaFindSpot('[1,"a",null,{"x":1}]', 'JA1AA', S, st) and (st = C_SOTA_LIST_OK), 'odd elements do not crash')
end;

procedure TestText;
var
  S : TSotaSpot;
begin
  S.Activator := 'X';
  S.SummitCode := 'JA/KN-020';
  S.SummitName := 'Gongendaira';
  S.AltM := 569;
  S.TimeStamp := '';
  Check(SotaCommentText(S) = 'JA/KN-020, Gongendaira - 569m', 'text full');
  S.AltM := -1;
  Check(SotaCommentText(S) = 'JA/KN-020, Gongendaira', 'text without altitude');
  S.SummitName := '';
  Check(SotaCommentText(S) = 'JA/KN-020', 'text code only');
  S.AltM := 100;
  Check(SotaCommentText(S) = 'JA/KN-020, 100m', 'text without name')
end;

procedure TestFetch(const Port : String);
var
  S : TSotaSpot;
  found : Boolean;
  err : String;
  base : String;
begin
  base := 'http://127.0.0.1:' + Port;
  PotaClearCache;
  Check(SotaLookup(base + '/sota/spots', 'CqrlogTest/1', '', '', '', '', '7K3LXA/1', 5000, False, S, found, err) and found, 'lookup finds the spot: ' + err);
  Check(SotaCommentText(S) = 'JA/KN-020, Gongendaira - 569m', 'lookup text: ' + SotaCommentText(S));
  Check(SotaLookup(base + '/sota/spots', 'CqrlogTest/1', '', '', '', '', 'JA1XYZ', 5000, False, S, found, err) and (not found), 'unknown call: answered, no spot');
  Check(not SotaLookup(base + '/sota/deprecated', 'CqrlogTest/1', '', '', '', '', 'JA1AA', 5000, False, S, found, err), 'deprecated endpoint is an error');
  Check(Pos('deprecated', err) > 0, 'deprecated message: ' + err);
  Check(not SotaLookup(base + '/err500', 'CqrlogTest/1', '', '', '', '', 'JA1AA', 5000, False, S, found, err) and (Pos('500', err) > 0), 'HTTP 500: ' + err);
  Check(not SotaLookup('http://127.0.0.1:1/x', 'CqrlogTest/1', '', '', '', '', 'JA1AA', 3000, False, S, found, err) and (err <> ''), 'refused: ' + err);
  Check(not SotaLookup(base + '/html', 'CqrlogTest/1', '', '', '', '', 'JA1AA', 5000, False, S, found, err) and (Pos('Unexpected', err) > 0), 'html answer: ' + err);
  // the POTA and SOTA lists live side by side in the cache
  PotaClearCache;
  Check(SotaLookup(base + '/sota/spots', 'CqrlogTest/1', '', '', '', '', '7K3LXA/1', 5000, False, S, found, err) and found, 'cache: first');
  Check(SotaLookup(base + '/sota/spots', 'CqrlogTest/1', '', '', '', '', 'VK3XE', 5000, False, S, found, err) and found, 'cache: second call, other call');
end;

begin
  SetMultiByteConversionCodePage(CP_UTF8);
  DefaultSystemCodePage := CP_UTF8;
  Fails := 0;
  Count := 0;
  TestFind;
  TestStatus;
  TestText;
  if ParamCount >= 1 then
    TestFetch(ParamStr(1));
  Writeln(Count, ' checks, ', Fails, ' failed');
  if Fails > 0 then
    Halt(1)
end.
