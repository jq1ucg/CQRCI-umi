{ Unit tests of src/uPotaSpot.pas.
    mkdir -p /tmp/potat
    fpc -Fu../../src -Fu../../src/synapse -FU/tmp/potat -FE/tmp/potat potatests.pas
    /tmp/potat/potatests                (parser/matching only)
    /tmp/potat/potatests <port>         (also the download against tools/mock_pota_spots.py <port>) }
program potatests;

{$mode objfpc}{$H+}

uses
  Classes, SysUtils, uPotaSpot;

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
  // shape of https://api.pota.app/spot/activator (field names as sent by pota.app)
  J_SPOTS =
    '[' +
    '{"spotId":1,"activator":"JK1DUL/1","frequency":"7005","mode":"CW","reference":"JP-1309","parkName":null,' +
      '"spotTime":"2026-11-03T00:25:10","spotter":"X1ABC","comments":"","source":"RBN","invalid":null,' +
      '"name":"Hadano Tokawa Prefectural Park","locationDesc":"JP-14","grid4":"PM95","count":2},' +
    '{"spotId":2,"activator":"JF4IQS/4","frequency":"7020","mode":"CW","reference":"JP-0023","parkName":null,' +
      '"spotTime":"2026-11-03T00:01:00","name":"Setonaikai National Park","invalid":null},' +
    '{"spotId":3,"activator":"JF4IQS/4","frequency":"7146","mode":"SSB","reference":"JP-2125","parkName":null,' +
      '"spotTime":"2026-11-03T00:35:00","name":"Shizen Kankyo Taiken Park","invalid":null},' +
    '{"spotId":4,"activator":"JR9SLB/9","reference":"JP-2164","spotTime":"2026-11-03T00:50:00","invalid":null,' +
      '"name":"Fukui Prefectural Children’s Science Museum(Angel Land Fukui)"},' +
    '{"spotId":5,"activator":"K1ABC","reference":"K-1234","parkName":"Old Name Only","name":null,' +
      '"spotTime":"2026-11-03T00:10:00","invalid":0},' +
    '{"spotId":6,"activator":"W9XYZ","reference":"K-0001","name":"Bad Spot","spotTime":"2026-11-03T00:55:00","invalid":1},' +
    '{"spotId":7,"activator":"N0REF","reference":"","name":"No ref","spotTime":"2026-11-03T00:56:00"},' +
    '{"spotId":8,"activator":"JK1DUL","reference":"JP-9999","name":"Newer base-call spot","spotTime":"2026-11-03T00:40:00"},' +
    '{"spotId":9,"activator":"DL1NOP","reference":"DL-0001","name":null,"parkName":null,"spotTime":"2026-11-03T00:20:00"},' +
    '"junk",12,null' +
    ']';

function Find(const J, C : String; out S : TPotaSpot) : Boolean;
var
  ok : Boolean;
begin
  Result := PotaFindSpot(J, C, S, ok)
end;

const
  // two entries copied from the real https://api.pota.app/spot/activator answer (2026-11-03, pasted by the user;
  // the second one was cut off in the paste, so only its first fields are real)
  J_REAL =
    '[{"spotId": 60008685, "activator": "N6HU", "frequency": "7049", "mode": "CW", "reference": "US-0640", ' +
    '"parkName": null, "spotTime": "2026-11-03T01:26:31", "spotter": "N6HU", "comments": "Qrv", "source": "Web", ' +
    '"invalid": null, "name": "Pinnacles National Park", "locationDesc": "US-CA", "grid4": "CM96", "grid6": "CM96kl", ' +
    '"latitude": 36.4945, "longitude": -121.146, "count": 6, "expire": 1749}, ' +
    '{"spotId": 60008288, "activator": "JI1IZS/2", "frequency": "7001", "mode": "CW", "reference": "JP-0131", ' +
    '"parkName": null, "spotTime": "2026-11-03T00:57:44", "spotter": "JI1IZS/2", "comments": "QRX", "invalid": null, ' +
    '"name": "Test Park", "count": 1}]';

procedure TestRealSample;
var
  S : TPotaSpot;
  ok : Boolean;
begin
  Check(PotaFindSpot(J_REAL, 'N6HU', S, ok) and ok, 'real sample: N6HU found');
  Check(S.Reference = 'US-0640', 'real sample: reference');
  Check(S.ParkName = 'Pinnacles National Park', 'real sample: name (parkName is null)');
  Check(PotaCommentText(S) = 'US-0640 Pinnacles National Park', 'real sample: comment text');
  Check(PotaFindSpot(J_REAL, 'ji1izs/2', S, ok) and (S.Reference = 'JP-0131'), 'real sample: portable call, lower case');
  Check(PotaFindSpot(J_REAL, 'JI1IZS', S, ok) and (S.Reference = 'JP-0131'), 'real sample: main call finds JI1IZS/2')
end;

const
  J_REAL_V1 =
    '[{"spotId": 60008989, "activator": "WR3G", "operators": null, "activatorLastSpotTime": null, ' +
    '"activatorLastComments": null, "hunterLastSpotTime": "2026-11-03T01:52:52", "hunterLastSpotter": "KJ5KON", ' +
    '"hunterLastComments": "FT8  Sent: -17  Rcvd: -04", "frequency": "7074", "mode": "FT8", "reference": "US-0691", ' +
    '"parkName": null, "spotTime": "2026-11-03T01:53:53", "spotter": "K9IMM-#", "comments": "RBN -22 dB via K9IMM-#", ' +
    '"source": "RBN", "invalid": null, "name": "Prince William Forest Park", "locationDesc": "US-VA", "grid4": "FM18"},' +
    '{"spotId": 60008991, "activator": "JO1ZUS/P", "operators": null, "activatorLastSpotTime": null, ' +
    '"activatorLastComments": null, "hunterLastSpotTime": "2026-11-03T01:49:15", "hunterLastSpotter": "JI1IKC", ' +
    '"hunterLastComments": "FT8  Sent: -15  Rcvd: -02  Distance: 42 km", "frequency": "430512", "mode": "FT8", ' +
    '"reference": "JP-1256", "parkName": null, "spotTime": "2026-11-03T01:54:07", "spotter": "JE1HMS", "comments": "", ' +
    '"source": "GT", "invalid": null, "name": "Rinshinomori Prefectural Park", "locationDesc": "JP-TK", "grid4": "PM95"}]';

procedure TestRealV1;
var
  S : TPotaSpot;
  ok : Boolean;
begin
  Check(PotaFindSpot(J_REAL_V1, 'WR3G', S, ok) and ok and (S.Reference = 'US-0691'), 'real v1: WR3G (operators/invalid are null)');
  Check(S.ParkName = 'Prince William Forest Park', 'real v1: name');
  Check(PotaFindSpot(J_REAL_V1, 'JO1ZUS/P', S, ok) and (S.Reference = 'JP-1256'), 'real v1: JO1ZUS/P exact');
  Check(PotaFindSpot(J_REAL_V1, 'JO1ZUS', S, ok) and (S.Reference = 'JP-1256'), 'real v1: JO1ZUS finds JO1ZUS/P');
  Check(PotaCommentText(S) = 'JP-1256 Rinshinomori Prefectural Park', 'real v1: comment text');
  Check(not PotaFindSpot(J_REAL_V1, 'JA1XYZ', S, ok) and ok, 'real v1: unknown call, list parsed')
end;

procedure TestMainCall;
begin
  Check(PotaMainCall('JK1DUL/1') = 'JK1DUL', 'main call JK1DUL/1');
  Check(PotaMainCall('ja1/k1abc/p') = 'K1ABC', 'main call JA1/K1ABC/P');
  Check(PotaMainCall('K1ABC') = 'K1ABC', 'main call without slash');
  Check(PotaMainCall(' dl1nop/qrp ') = 'DL1NOP', 'main call trimmed, qrp suffix');
  Check(PotaMainCall('') = '', 'main call empty')
end;

procedure TestFind;
var
  S : TPotaSpot;
  ok : Boolean;
begin
  Check(Find(J_SPOTS, 'JR9SLB/9', S), 'exact hit');
  Check(S.Reference = 'JP-2164', 'exact reference');
  Check(S.ParkName = 'Fukui Prefectural Children' + #$E2#$80#$99 + 's Science Museum(Angel Land Fukui)',
        'name with ’ decoded to UTF-8: ' + S.ParkName);
  Check(PotaCommentText(S) = 'JP-2164 Fukui Prefectural Children' + #$E2#$80#$99 + 's Science Museum(Angel Land Fukui)',
        'comment text = reference + space + name');

  Check(Find(J_SPOTS, 'jr9slb/9', S), 'case-insensitive');
  Check(S.Reference = 'JP-2164', 'case-insensitive reference');

  Check(Find(J_SPOTS, 'JF4IQS/4', S), 'two spots of one activator');
  Check(S.Reference = 'JP-2125', 'newest spotTime wins (JP-2125 00:35 over JP-0023 00:01)');

  Check(Find(J_SPOTS, 'JK1DUL/1', S), 'exact preferred');
  Check(S.Reference = 'JP-1309', 'exact JK1DUL/1 beats the newer plain JK1DUL spot');
  Check(Find(J_SPOTS, 'JK1DUL', S), 'plain JK1DUL exact');
  Check(S.Reference = 'JP-9999', 'plain JK1DUL exact reference');

  Check(Find(J_SPOTS, 'JK1DUL/P', S), 'main-call fallback JK1DUL/P');
  Check(S.Reference = 'JP-9999', 'fallback takes the newest main-call spot (plain JK1DUL 00:40 over JK1DUL/1 00:25)');

  Check(Find(J_SPOTS, 'K1ABC', S), 'parkName used when name is null');
  Check(S.ParkName = 'Old Name Only', 'parkName fallback value');
  Check(Find(J_SPOTS, 'DL1NOP', S), 'spot without any name');
  Check(PotaCommentText(S) = 'DL-0001', 'comment is the reference only when no name');

  Check(not Find(J_SPOTS, 'W9XYZ', S), 'invalid spot skipped');
  Check(not Find(J_SPOTS, 'N0REF', S), 'spot without reference skipped');
  Check(not Find(J_SPOTS, 'VK2BBB', S), 'no hit');
  Check(not Find(J_SPOTS, '', S), 'empty call');
  Check(not Find(J_SPOTS, '   ', S), 'blank call');

  Check(not PotaFindSpot('[]', 'JA1AA', S, ok), 'empty array: not found');
  Check(ok, 'empty array: parse ok');
  Check(not PotaFindSpot('not json at all', 'JA1AA', S, ok), 'garbage: not found');
  Check(not ok, 'garbage: parse not ok');
  Check(not PotaFindSpot('{"error":"x"}', 'JA1AA', S, ok), 'object instead of array: not found');
  Check(not ok, 'object instead of array: parse not ok');
  Check(not PotaFindSpot('', 'JA1AA', S, ok), 'empty body: not found');
  Check(not ok, 'empty body: parse not ok');
  Check(not PotaFindSpot('<html>502 Bad Gateway</html>', 'JA1AA', S, ok), 'html error page: not found');
  Check(not ok, 'html error page: parse not ok')
end;

const
  J_RULES =
    '[' +
    '{"spotId":1,"activator":"JA0CLUB","operators":"JA0AAA, ja0bbb","reference":"JP-0500","name":"Club Test Park",' +
      '"spotTime":"2026-11-03T00:40:00","comments":""},' +
    '{"spotId":2,"activator":"JA9QRT","reference":"JP-0600","name":"Gone QRT Park","spotTime":"2026-11-03T01:00:00",' +
      '"comments":"QRT, thanks for the contacts"},' +
    '{"spotId":3,"activator":"JA9QRT","reference":"JP-0601","name":"Still Active Park","spotTime":"2026-11-03T00:30:00",' +
      '"comments":"CQ POTA"},' +
    '{"spotId":4,"activator":"JA8HUNT","reference":"JP-0700","name":"Hunting Park","spotTime":"2026-11-03T00:10:00",' +
      '"comments":"hunting for the 40m dxcc"},' +
    '{"spotId":5,"activator":"JA8HUNT","reference":"JP-0701","name":"Shunting Park","spotTime":"2026-11-03T00:05:00",' +
      '"comments":"shunting yard visit"},' +
    '{"spotId":6,"activator":"JA7ONLY","reference":"JP-0800","name":"Only Qrt Park","spotTime":"2026-11-03T00:20:00",' +
      '"comments":"qrt"},' +
    '{"spotId":7,"activator":"  JA6SP  ","reference":" JP-0900 ","name":" Spaces Park ","spotTime":"2026-11-03T00:21:00"}' +
    ']';

procedure TestRules;
var
  S : TPotaSpot;
  ok : Boolean;
begin
  Check(Find(J_RULES, 'JA0AAA', S) and (S.Reference = 'JP-0500'), 'operator of a club spot is found');
  Check(Find(J_RULES, 'ja0bbb', S) and (S.Reference = 'JP-0500'), 'second operator, other case');
  Check(Find(J_RULES, 'JA0BBB/P', S) and (S.Reference = 'JP-0500'), 'operator portable: main call');
  Check(Find(J_RULES, 'JA0CLUB', S) and (S.Reference = 'JP-0500'), 'activator of the club spot');
  Check(not Find(J_RULES, 'JA0CC', S), 'a call that is only a prefix of an operator is not found');

  Check(Find(J_RULES, 'JA9QRT', S) and (S.Reference = 'JP-0601'), 'an active spot beats a newer QRT spot');
  Check(Find(J_RULES, 'JA7ONLY', S) and (S.Reference = 'JP-0800'), 'a QRT spot is still used when it is the only one');
  Check(Find(J_RULES, 'JA8HUNT', S) and (S.Reference = 'JP-0701'),
        'the word "hunting" marks QRT, "shunting" does not');
  Check(Find(J_RULES, 'JA6SP', S) and (S.Reference = 'JP-0900') and (S.ParkName = 'Spaces Park'),
        'activator/reference/name are trimmed');
  Check(PotaFindSpot('[{"activator":"A1A","reference":"X-1","name":"N","invalid":1}]', 'A1A', S, ok) = False,
        'invalid = 1 skipped')
end;

const
  // gzip of {"activator":"K1ABC","reference":"K-1","name":"A"} as made by gzip.compress (no file name) ...
  GZ_PLAIN =
    #$1F#$8B#$08#$00#$00#$00#$00#$00#$02#$03#$8B#$AE#$56#$4A#$4C#$2E +
    #$C9#$2C#$4B#$2C#$C9#$2F#$52#$B2#$52#$F2#$36#$74#$74#$72#$56#$D2 +
    #$51#$2A#$4A#$4D#$4B#$2D#$4A#$CD#$4B#$4E#$05#$89#$E9#$1A#$02#$45 +
    #$F2#$12#$73#$41#$1C#$47#$A5#$DA#$58#$00#$74#$8D#$F3#$E4#$34#$00 +
    #$00#$00;
  // ... and by GzipFile(filename='spots.json') (header flag FNAME)
  GZ_FNAME =
    #$1F#$8B#$08#$08#$00#$00#$00#$00#$02#$FF#$73#$70#$6F#$74#$73#$2E +
    #$6A#$73#$6F#$6E#$00#$8B#$AE#$56#$4A#$4C#$2E#$C9#$2C#$4B#$2C#$C9 +
    #$2F#$52#$B2#$52#$F2#$36#$74#$74#$72#$56#$D2#$51#$2A#$4A#$4D#$4B +
    #$2D#$4A#$CD#$4B#$4E#$05#$89#$E9#$1A#$02#$45#$F2#$12#$73#$41#$1C +
    #$47#$A5#$DA#$58#$00#$74#$8D#$F3#$E4#$34#$00#$00#$00;
  GZ_JSON = '[{"activator":"K1ABC","reference":"K-1","name":"A"}]';

procedure TestGunzip;
var
  P : RawByteString;
begin
  Check(PotaGunzip(GZ_PLAIN, P) and (P = GZ_JSON), 'gunzip plain header');
  Check(PotaGunzip(GZ_FNAME, P) and (P = GZ_JSON), 'gunzip header with file name');
  Check(not PotaGunzip('', P), 'gunzip empty');
  Check(not PotaGunzip('not gzip data, just some plain text here', P), 'gunzip text');
  Check(not PotaGunzip(Copy(GZ_PLAIN, 1, 20), P), 'gunzip truncated');
  Check(not PotaGunzip(#$1F#$8B#$08#$00#$00#$00#$00#$00#$00#$03 + 'garbagegarbagegarbage' + #0#0#0#0#0#0#0#0, P),
        'gunzip garbage deflate data')
end;

procedure TestFetch(const Port : String);
var
  json, err, base : String;
  S : TPotaSpot;
  ok, cached, found : Boolean;
  t : QWord;
begin
  base := 'http://127.0.0.1:' + Port;
  PotaClearCache;
  Check(PotaFetchSpots(base + '/spot/activator', '', '', '', '', 5000, 0, json, err, cached), 'fetch ok: ' + err);
  Check(not cached, 'first fetch is a download');
  Check(PotaFindSpot(json, 'JR9SLB/9', S, ok) and ok and (S.Reference = 'JP-2164'), 'fetched (gzip) body is usable');
  Check(Pos('Children', json) > 0, 'gzip body decoded to the plain text');

  Check(not PotaFetchSpots(base + '/err500', '', '', '', '', 5000, 0, json, err, cached), 'HTTP 500 fails');
  Check(Pos('500', err) > 0, 'HTTP 500 message: ' + err);
  Check(not PotaFetchSpots('http://127.0.0.1:1/v1/spots', '', '', '', '', 3000, 0, json, err, cached), 'refused fails');
  Check(err <> '', 'refused has a reason: ' + err);
  t := GetTickCount64;
  Check(not PotaFetchSpots(base + '/slow', '', '', '', '', 1500, 0, json, err, cached), 'timeout fails');
  Check(GetTickCount64 - t < 4500, 'timeout returns within the limit');
  Check(err <> '', 'timeout has a reason: ' + err);
  Check(PotaFetchSpots(base + '/html', '', '', '', '', 5000, 0, json, err, cached), 'html page downloads');
  Check(not (PotaFindSpot(json, 'JA1AA', S, ok) or ok), 'html page is not accepted as spot list');
  Check(not PotaFetchSpots(base + '/gzipbad', '', '', '', '', 5000, 0, json, err, cached), 'bad gzip fails');
  Check(Pos('gzip', LowerCase(err)) > 0, 'bad gzip message: ' + err);

  // cache: the second call within the age needs no download
  PotaClearCache;
  Check(PotaFetchSpots(base + '/v1/spots', '', '', '', '', 5000, 30000, json, err, cached) and not cached, 'cache: first = download');
  Check(PotaFetchSpots(base + '/v1/spots', '', '', '', '', 5000, 30000, json, err, cached) and cached, 'cache: second = from cache');
  Check(PotaFindSpot(json, 'JF4IQS/4', S, ok) and (S.Reference = 'JP-0023'), 'cached body is usable');
  Check(PotaFetchSpots(base + '/v1/spots', '', '', '', '', 5000, 0, json, err, cached) and not cached, 'cache: age 0 downloads');
  Check(PotaFetchSpots(base + '/spot/activator', '', '', '', '', 5000, 30000, json, err, cached) and not cached,
        'cache: another URL is not served from the cache');

  // lookup: fallback to the second URL, "not a list" answers, not found, refetch of a stale cached list
  PotaClearCache;
  Check(PotaLookupUrls([base + '/v1/broken', base + '/spot/activator'], '', '', '', '', 'JR9SLB/9', 5000, False,
                       S, found, err) and found and (S.Reference = 'JP-2164'), 'lookup: HTTP 500 falls back to the next URL: ' + err);
  PotaClearCache;
  Check(PotaLookupUrls([base + '/v1/notarray', base + '/spot/activator'], '', '', '', '', 'JK1DUL', 5000, False,
                       S, found, err) and found and (S.Reference = 'JP-1309'), 'lookup: a non-list answer falls back to the next URL');
  PotaClearCache;
  Check(not PotaLookupUrls([base + '/v1/broken', base + '/err500'], '', '', '', '', 'JK1DUL', 3000, False,
                           S, found, err) and (err <> ''), 'lookup: all URLs failed -> False with a reason: ' + err);
  PotaClearCache;
  Check(PotaLookupUrls([base + '/v1/spots'], '', '', '', '', 'VK2BBB', 5000, False, S, found, err) and not found,
        'lookup: no spot -> True / not found');
  Check(PotaLookupUrls([base + '/v1/spots'], '', '', '', '', 'JA0AAA', 5000, False, S, found, err) and found and
        (S.Reference = 'JP-0500'), 'lookup: operator of the club spot (cached list)');
  Check(PotaLookupUrls([base + '/v1/spots'], '', '', '', '', 'JA9QRT', 5000, False, S, found, err) and found and
        (S.Reference = 'JP-0601'), 'lookup: the active spot beats the newer QRT spot');

  // the first /mutable answer is an empty list, later ones the sample: a not-found in a CACHED list refetches
  PotaClearCache;
  Check(PotaLookupUrls([base + '/mutable'], '', '', '', '', 'JK1DUL', 5000, False, S, found, err) and not found,
        'stale: the first (empty) list has no spot');
  Check(PotaLookupUrls([base + '/mutable'], '', '', '', '', 'JK1DUL', 5000, False, S, found, err) and found and
        (S.Reference = 'JP-1309'), 'stale: not found in the cached list -> fresh download finds it');
  Check(PotaLookupUrls([base + '/mutable'], '', '', '', '', 'JK1DUL', 5000, True, S, found, err) and found,
        'lookup: ForceFresh')
end;

begin
  // a Lazarus/LCL program works with UTF-8 strings (the default code page is UTF-8)
  SetMultiByteConversionCodePage(CP_UTF8);
  DefaultSystemCodePage := CP_UTF8;
  Fails := 0;
  Count := 0;
  TestMainCall;
  TestFind;
  TestRealSample;
  TestRealV1;
  TestRules;
  TestGunzip;
  if ParamCount >= 1 then
    TestFetch(ParamStr(1));
  Writeln(Count, ' checks, ', Fails, ' failed');
  if Fails > 0 then
    Halt(1)
end.
