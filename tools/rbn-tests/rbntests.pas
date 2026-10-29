{ Unit tests of src/uRbnLink.pas.   fpc -Fu../../src rbntests.pas && ./rbntests }
program rbntests;

{$mode objfpc}{$H+}

uses
  Classes, SysUtils, uRbnLink;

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

procedure TestFramer;
var
  f : TRbnLineFramer;
  l : TStringList;
begin
  f := TRbnLineFramer.Create;
  l := TStringList.Create;
  try
    f.Feed('DX de A-#:  7016.00  B   CW  10 dB  28 WPM  CQ  1845Z'#13#10'DX de C-#:  7017.00  D   CW  11 dB', l);
    Check(l.Count = 1, 'one finished line, one pending');
    Check(f.Pending = 'DX de C-#:  7017.00  D   CW  11 dB', 'pending tail kept');
    l.Clear;
    f.Feed('  28 WPM  CQ  1846Z'#13, l);
    Check((l.Count = 1) and (l[0] = 'DX de C-#:  7017.00  D   CW  11 dB  28 WPM  CQ  1846Z'), 'line completed by next read');
    Check(f.Pending = '', 'nothing pending after CR');
    l.Clear;
    f.Feed(#10, l);                       //LF of a CRLF that came in two reads
    Check((l.Count = 0) and (f.Pending = ''), 'lone LF gives no line');
    f.Feed('a'#13#10'b'#13#10'c'#13#10, l);
    Check(l.Count = 3, 'three lines in one read');
    l.Clear;
    f.Feed('Please enter your call: ', l);
    Check((l.Count = 0) and (f.Pending = 'Please enter your call: '), 'prompt without line end stays pending');
    f.Clear;
    f.Feed(StringOfChar('x', RBN_MAX_LINE_LENGTH + 10), l);
    Check(f.Pending = '', 'overlong junk without line end is dropped');
  finally
    l.Free;
    f.Free
  end
end;

procedure TestLogin;
var
  g : TRbnLogin;
begin
  g.Reset;
  Check(not g.WantsAnswer('Welcome to the RBN'), 'greeting is no prompt');
  Check(g.WantsAnswer('Please enter your call: '), 'prompt answered');
  Check(not g.WantsAnswer('Hello DL1ABC, you can login again'), 'only once');
  g.Reset;
  Check(g.WantsAnswer('login: '), 'login: answered after Reset')
end;

procedure TestReconnect;
var
  r : TRbnReconnect;
  i, d : Integer;
begin
  r.Init;
  Check(not r.Wanted, 'not wanted at start');
  r.SetWanted(True);
  Check(r.NextDelaySec = 5, 'first delay 5');
  Check(r.NextDelaySec = 10, 'second delay 10');
  Check(r.NextDelaySec = 20, 'third delay 20');
  d := 0;
  for i := 1 to 20 do d := r.NextDelaySec;
  Check(d = RBN_RECONNECT_MAX_SEC, 'capped at 300');
  r.Reset;
  Check(r.NextDelaySec = 5, 'Reset starts over');
  r.SetWanted(True);                    //a reconnect attempt calls connect again: the delay must keep growing
  Check(r.NextDelaySec = 10, 'SetWanted(True) again does not restart the delay');
  r.SetWanted(False);
  Check(not r.Wanted, 'user disconnect: not wanted');
  r.SetWanted(True);
  Check(r.NextDelaySec = 5, 'a new connect by the user starts with 5')
end;

procedure TestSpot(const Line, ESpotter, EFreq, EDx, EMode, EStren : String; EOk : Boolean);
var
  s, f, d, m, g : String;
  ok : Boolean;
begin
  ok := RbnParseSpotLine(Line, s, f, d, m, g);
  Check(ok = EOk, 'ok for: ' + Line);
  if EOk and ok then
    Check((s = ESpotter) and (f = EFreq) and (d = EDx) and (m = EMode) and (g = EStren),
          'fields for: ' + Line + ' -> [' + s + '][' + f + '][' + d + '][' + m + '][' + g + ']')
end;

procedure TestParser;
begin
  TestSpot('DX de DK9IP-#:   7016.00  IZ4IYK         CW    10 dB  28 WPM  CQ      1845Z', 'DK9IP', '7016.00', 'IZ4IYK', 'CW', '10', True);
  TestSpot('DX de HA1VHF-#:144433.50  9A0BVH         CW    15 dB  13 WPM  DX      1850Z', 'HA1VHF', '144433.50', '9A0BVH', 'CW', '15', True);
  TestSpot('DX de W3LPL-2-#:  14033.0  JA1ABC         CW    20 dB  25 WPM  CQ      1851Z', 'W3LPL', '14033.0', 'JA1ABC', 'CW', '20', True);
  TestSpot('DX de OH1KH:  7016.00  IZ4IYK  CW  10 dB', 'OH1KH', '7016.00', 'IZ4IYK', 'CW', '10', True);
  TestSpot('Welcome to the Reverse Beacon Network', '', '', '', '', '', False);
  TestSpot('DX de DK9IP-#:   7016.00  IZ4IYK', '', '', '', '', '', False);
  TestSpot('DX de', '', '', '', '', '', False)
end;

procedure TestWorked;
var
  w : TRbnWorkedIndex;
begin
  w := TRbnWorkedIndex.Create;
  try
    Check(w.Level(339, '40M', 'CW', False) = 1, 'empty log: new country');
    w.Add(339, '20M', 'SSB', False, False);
    Check(w.Level(339, '40M', 'CW', False) = 2, 'country worked, other band: new band country');
    Check(w.Level(291, '20M', 'SSB', False) = 1, 'other country still new');
    w.Add(339, '40M', 'SSB', False, False);
    Check(w.Level(339, '40M', 'CW', False) = 3, 'band worked, other mode: new mode country');
    w.Add(339, '40M', 'CW', False, False);
    Check(w.Level(339, '40M', 'CW', False) = 4, 'worked, no QSL: QSL needed');
    Check(w.Level(339, '40M', 'CW', True) = 4, 'worked, no QSL, with LoTW: QSL needed');
    w.Add(339, '40M', 'CW', False, True);
    Check(w.Level(339, '40M', 'CW', False) = 4, 'LoTW only, LoTW not counted: QSL needed');
    Check(w.Level(339, '40M', 'CW', True) = 0, 'LoTW only, LoTW counted: confirmed');
    w.Add(339, '15M', 'CW', True, False);
    Check(w.Level(339, '15M', 'CW', False) = 0, 'QSL received: confirmed');
    Check(w.Level(339, '40M', 'CW', False) = 4, 'flags of another band are not mixed in');
    w.Clear;
    Check(w.Level(339, '15M', 'CW', False) = 1, 'Clear forgets everything')
  finally
    w.Free
  end
end;

procedure TestStamp;
begin
  Check(RbnIsMinuteStamp('2026-10-29 09:05'), 'normal stamp');
  Check(not RbnIsMinuteStamp('2026-10-29 9:05'), 'one digit hour: not exact');
  Check(not RbnIsMinuteStamp('2026-10-29 '), 'empty time');
  Check(not RbnIsMinuteStamp('29.10.2026 09:05'), 'other date format');
  Check(not RbnIsMinuteStamp(''), 'empty');
  Check('2026-10-29 10:00' > '2026-10-29 09:59', 'stamps compare like times');
  Check('2026-11-01 00:00' > '2026-10-31 23:59', 'also across days')
end;

begin
  Fails := 0; Count := 0;
  TestStamp;
  TestWorked;
  TestFramer;
  TestLogin;
  TestReconnect;
  TestParser;
  Writeln(Count, ' checks, ', Fails, ' failed');
  if Fails > 0 then Halt(1)
end.
