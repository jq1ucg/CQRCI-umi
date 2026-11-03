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

procedure TestFetch(const Port : String);
var
  json, err : String;
  S : TPotaSpot;
  ok : Boolean;
  t : QWord;
begin
  Check(PotaFetchSpots('http://127.0.0.1:' + Port + '/spot/activator', '', '', '', '', 5000, json, err),
        'fetch ok: ' + err);
  Check(PotaFindSpot(json, 'JR9SLB/9', S, ok) and ok and (S.Reference = 'JP-2164'), 'fetched body is usable');

  Check(not PotaFetchSpots('http://127.0.0.1:' + Port + '/err500', '', '', '', '', 5000, json, err), 'HTTP 500 fails');
  Check(Pos('500', err) > 0, 'HTTP 500 message: ' + err);

  Check(not PotaFetchSpots('http://127.0.0.1:1/spot/activator', '', '', '', '', 3000, json, err), 'refused fails');
  Check(err <> '', 'refused has a reason: ' + err);

  t := GetTickCount64;
  Check(not PotaFetchSpots('http://127.0.0.1:' + Port + '/slow', '', '', '', '', 1500, json, err), 'timeout fails');
  Check(GetTickCount64 - t < 4500, 'timeout returns within the limit');
  Check(err <> '', 'timeout has a reason: ' + err);

  Check(PotaFetchSpots('http://127.0.0.1:' + Port + '/html', '', '', '', '', 5000, json, err), 'html page downloads');
  Check(not (PotaFindSpot(json, 'JA1AA', S, ok) or ok), 'html page is not accepted as spot list')
end;

begin
  // a Lazarus/LCL program works with UTF-8 strings (the default code page is UTF-8)
  SetMultiByteConversionCodePage(CP_UTF8);
  DefaultSystemCodePage := CP_UTF8;
  Fails := 0;
  Count := 0;
  TestMainCall;
  TestFind;
  if ParamCount >= 1 then
    TestFetch(ParamStr(1));
  Writeln(Count, ' checks, ', Fails, ' failed');
  if Fails > 0 then
    Halt(1)
end.
