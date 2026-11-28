{ Unit tests of src/uQRZApi.pas (parsing only, no network).
    mkdir -p /tmp/qrzt
    fpc -Fu../../src -FU/tmp/qrzt -FE/tmp/qrzt qrztests.pas
    /tmp/qrzt/qrztests
  Answers from the QRZ XML spec 1.34 and ok2cqr's tests/tQRZApi.pas. }
program qrztests;

{$mode objfpc}{$H+}

uses
  SysUtils, uQRZApi;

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

procedure CheckEq(const Got, Want, Msg : String);
begin
  Check(Got = Want, Msg + ': got "' + Got + '" want "' + Want + '"')
end;

const
  LOGIN_OK =
    '<?xml version="1.0" ?>' +
    '<QRZDatabase version="1.34" xmlns="http://xmldata.qrz.com">' +
    '<Session><Key>2331uf894c4bd29f3923f3bacf02c532d7bd9</Key><Count>123</Count>' +
    '<SubExp>Wed Jan 1 12:34:03 2013</SubExp><GMTime>Sun Aug 16 03:51:47 2012</GMTime></Session>' +
    '</QRZDatabase>';
  AA7BQ =
    '<?xml version="1.0" ?>' +
    '<QRZDatabase version="1.34">' +
    '<Callsign><call>AA7BQ</call><aliases>N6UFT,KJ6RK,DL/AA7BQ</aliases><dxcc>291</dxcc>' +
    '<fname>FRED L</fname><name>LLOYD</name><addr1>8711 E PINNACLE PEAK RD 193</addr1>' +
    '<addr2>SCOTTSDALE</addr2><state>AZ</state><zip>85255</zip><country>United States</country>' +
    '<grid>DM32af</grid><county>Maricopa</county><qslmgr>NONE</qslmgr><cqzone>3</cqzone>' +
    '<ituzone>2</ituzone><nickname>The Boss</nickname></Callsign>' +
    '<Session><Key>2331uf894c4bd29f3923f3bacf02c532d7bd9</Key><Count>123</Count>' +
    '<SubExp>Wed Jan 1 12:34:03 2013</SubExp></Session>' +
    '</QRZDatabase>';

var
  s : TQRZSession;
  cb : String;
  f : Boolean;
begin
  Fails := 0;
  Count := 0;

  //login answer
  Check(ParseQRZResponse(LOGIN_OK, s, cb, f), 'login is QRZ xml');
  CheckEq(s.Key, '2331uf894c4bd29f3923f3bacf02c532d7bd9', 'login key');
  CheckEq(s.SubExp, 'Wed Jan 1 12:34:03 2013', 'subexp');
  Check(not f, 'login has no Callsign');
  Check(QRZLoginLockMinutes(s) = 0, 'no lock with a key');

  //lookup with data
  Check(ParseQRZResponse(AA7BQ, s, cb, f), 'lookup is QRZ xml');
  Check(f, 'Callsign found');
  Check(QRZLookupVerdict(s, f) = qvData, 'verdict data');
  CheckEq(QRZTagValue(cb, '<fname>'), 'FRED L', 'fname');
  CheckEq(QRZTagValue(cb, '<name>'), 'LLOYD', 'name');
  CheckEq(QRZTagValue(cb, '<nickname>'), 'The Boss', 'nickname');
  CheckEq(QRZTagValue(cb, '<grid>'), 'DM32af', 'grid');
  CheckEq(QRZTagValue(cb, '<cqzone>'), '3', 'cqzone');
  CheckEq(QRZTagValue(cb, '<attn>'), '', 'missing tag');
  CheckEq(QRZLookupErrorText(s, qvData), '', 'no error text');

  //entities and UTF-8
  Check(ParseQRZResponse('<?xml version="1.0" ?><QRZDatabase version="1.34"><Callsign>' +
    '<call>OK2CQR</call><fname>Petr</fname><name>Hlo'#$C5#$BE'ek</name>' +
    '<addr1>Sm&amp;th &lt;1&gt; &#39;x&#x27; &#8364;</addr1><addr2>'#$C4#$8C'esk'#$C3#$A9' Bud'#$C4#$9B'jovice</addr2>' +
    '</Callsign><Session><Key>k</Key></Session></QRZDatabase>', s, cb, f), 'utf8 answer');
  CheckEq(QRZTagValue(cb, '<addr1>'), 'Sm&th <1> ''x'' '#$E2#$82#$AC, 'entities');
  CheckEq(QRZTagValue(cb, '<name>'), 'Hlo'#$C5#$BE'ek', 'utf8 name');
  CheckEq(XmlEntitiesDecode('a &bogus; &#0; &amp'), 'a &bogus; &#0; &amp', 'unknown entities kept');
  CheckEq(XmlEntitiesDecode('&#x1F600;'), #$F0#$9F#$98#$80, '4-byte code point');

  //not found (with a key)
  Check(ParseQRZResponse('<?xml version="1.0" ?><QRZDatabase version="1.34"><Session>' +
    '<Error>Not found: g1srdd</Error><Key>1232u4eaf13b8336d61982c1fd1099c9a38ac</Key>' +
    '<GMTime>Sun Nov 16 05:07:14 2003</GMTime></Session></QRZDatabase>', s, cb, f), 'not found xml');
  Check(not f, 'not found: no Callsign');
  Check(IsQRZNotFound(s.Error), 'IsQRZNotFound');
  Check(QRZLookupVerdict(s, f) = qvNotFound, 'verdict not found');
  CheckEq(QRZLookupErrorText(s, qvNotFound), 'Callsign not found', 'not found text');

  //session timeout: no key
  Check(ParseQRZResponse('<?xml version="1.0" ?><QRZDatabase version="1.34"><Session>' +
    '<Error>Session Timeout</Error><GMTime>Sun Nov 16 05:11:58 2003</GMTime>' +
    '</Session></QRZDatabase>', s, cb, f), 'timeout xml');
  Check(QRZLookupVerdict(s, f) = qvSessionLost, 'timeout = session lost');
  CheckEq(QRZLookupErrorText(s, qvSessionLost), 'Session Timeout', 'timeout text');

  //invalid session key, error text not known to us: no key = session lost too
  Check(ParseQRZResponse('<QRZDatabase version="1.34"><Session><Error>Invalid session key</Error>' +
    '</Session></QRZDatabase>', s, cb, f), 'invalid key xml');
  Check(QRZLookupVerdict(s, f) = qvSessionLost, 'invalid key = session lost');
  //Callsign without key: still log in again
  Check(ParseQRZResponse('<QRZDatabase><Callsign><call>X</call></Callsign><Session></Session></QRZDatabase>', s, cb, f), 'no key xml');
  Check(QRZLookupVerdict(s, f) = qvSessionLost, 'callsign without key = session lost');
  s := Default(TQRZSession);
  CheckEq(QRZLookupErrorText(s, qvSessionLost), 'QRZ.com session lost', 'session lost text');

  //other error with a key
  Check(ParseQRZResponse('<QRZDatabase><Session><Key>k</Key><Error>Something else</Error></Session></QRZDatabase>', s, cb, f), 'err xml');
  Check(QRZLookupVerdict(s, f) = qvError, 'verdict error');
  CheckEq(QRZLookupErrorText(s, qvError), 'Something else', 'error text');

  //subscription message, no data
  Check(ParseQRZResponse('<?xml version="1.0" ?><QRZDatabase version="9.99" extra="1">' +
    '<Session><Key>k</Key><Message>A subscription is required to access the complete record.</Message></Session>' +
    '</QRZDatabase>', s, cb, f), 'message xml');
  Check(QRZLookupVerdict(s, f) = qvNotFound, 'message only = no data');
  CheckEq(QRZLookupErrorText(s, qvNotFound), 'A subscription is required to access the complete record.', 'message text');

  //login refused
  Check(ParseQRZResponse('<?xml version="1.0" ?><QRZDatabase version="1.34"><Session>' +
    '<Error>Username/password incorrect </Error><GMTime>Sun Nov 16 05:11:58 2003</GMTime>' +
    '</Session></QRZDatabase>', s, cb, f), 'wrong password xml');
  CheckEq(QRZLoginErrorText(s), 'Username/password incorrect', 'wrong password text');
  Check(QRZLoginLockMinutes(s) = C_QRZ_LOCK_FAILED, 'wrong password lock');
  Check(ParseQRZResponse('<QRZDatabase><Session><Error>Connection refused</Error></Session></QRZDatabase>', s, cb, f), 'refused xml');
  Check(QRZLoginLockMinutes(s) = C_QRZ_LOCK_REFUSED, 'refused lock 24 h');
  Check(ParseQRZResponse('<QRZDatabase><Session></Session></QRZDatabase>', s, cb, f), 'empty session xml');
  CheckEq(QRZLoginErrorText(s), 'QRZ.com login failed, no session key', 'no key text');

  //not QRZ xml
  Check(not ParseQRZResponse('', s, cb, f), 'empty answer');
  Check(not ParseQRZResponse('<html><body>502 Bad Gateway</body></html>', s, cb, f), 'html answer');
  //<Callsigns> must not count as <Callsign>
  Check(ParseQRZResponse('<QRZDatabase><Callsigns>x</Callsigns><Session><Key>k</Key></Session></QRZDatabase>', s, cb, f), 'callsigns xml');
  Check(not f, '<Callsigns> is not <Callsign>');

  Writeln(Count, ' checks, ', Fails, ' failed');
  if Fails > 0 then
    Halt(1)
end.
