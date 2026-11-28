{ QRZ.com XML Logbook Data interface (https://www.qrz.com/docs/xml/current_spec.html):
  parsing of the login and callsign lookup answers and the decisions taken on them.

  Port of ok2cqr/cqrlog 3.4.0 src/core/uQRZApi.pas (commit 0ae6ba2), adapted to the fork:
  the HTTP calls, the cached session key, the request URLs (CbQRZAddr, proxy) and the field
  mapping (NFname option, nickname) stay in TdmUtils.GetQRZSession/GetQRZInfo; this unit only
  reads the XML. Tags are read as text (no DOM parser, like the fork always did), values are
  trimmed and their entities decoded (XmlEntitiesDecode, also used by TdmUtils.GetTagValue).

  Rules (QRZ spec 1.34):
    - an answer without <Session><Key> means there is no valid session (timeout, other IP
      address, invalid key ...): log in again, once;
    - <Error>Not found: CALL</Error> (with a Key) = the call is not in the database;
    - a login answered without a Key failed; "Connection refused" = the service is refused for
      that user and a login will not succeed for at least 24 hours.

  No LCL/DB units here, so tools/qrz-tests/qrztests.pas can test it:
    fpc -Fu../../src -FU/tmp/qrzt -FE/tmp/qrzt qrztests.pas
}
unit uQRZApi;

{$mode objfpc}{$H+}

interface

const
  //service refused for the user, a login will not succeed for at least 24 hours
  C_QRZ_REFUSED = 'Connection refused';
  //minutes a failed login is not tried again with the same user/password/address
  C_QRZ_LOCK_REFUSED = 24*60;
  C_QRZ_LOCK_FAILED  = 10;

type
  //<Session> node; no Key = no valid session
  TQRZSession = record
    Key, Error, Message, SubExp : String;
  end;

  TQRZVerdict = (qvData, qvNotFound, qvSessionLost, qvError);

//decodes &lt; &gt; &quot; &apos; &amp; and numeric entities (&#nnn; &#xhh;)
function XmlEntitiesDecode(const S : String) : String;
//value of the first <Tag>..</Tag> in Data (Tag given with the brackets: '<fname>'), trimmed and decoded
function QRZTagValue(const Data, Tag : String) : String;
//False when Xml is not a QRZ answer at all (HTML error page of a proxy, empty ...);
//CallBlock = text inside <Callsign>..</Callsign>, Found = that node exists
function ParseQRZResponse(const Xml : String; out Session : TQRZSession;
  out CallBlock : String; out Found : Boolean) : Boolean;
//"Not found: OK2XYZ"
function IsQRZNotFound(const Error : String) : Boolean;
//what a lookup answer means
function QRZLookupVerdict(const Session : TQRZSession; Found : Boolean) : TQRZVerdict;
//text for the user when a lookup gives no data
function QRZLookupErrorText(const Session : TQRZSession; Verdict : TQRZVerdict) : String;
//text for the user when a login answer has no Key
function QRZLoginErrorText(const Session : TQRZSession) : String;
//minutes the same login must not be tried again after an answer without Key
function QRZLoginLockMinutes(const Session : TQRZSession) : Integer;

implementation

uses
  SysUtils;

function CodePointToUTF8(c : Cardinal) : String;
begin
  if c < $80 then
    Result := Chr(c)
  else if c < $800 then
    Result := Chr($C0 or (c shr 6)) + Chr($80 or (c and $3F))
  else if c < $10000 then
    Result := Chr($E0 or (c shr 12)) + Chr($80 or ((c shr 6) and $3F)) + Chr($80 or (c and $3F))
  else
    Result := Chr($F0 or (c shr 18)) + Chr($80 or ((c shr 12) and $3F)) +
              Chr($80 or ((c shr 6) and $3F)) + Chr($80 or (c and $3F))
end;

function XmlEntitiesDecode(const S : String) : String;
var
  i, j, code : Integer;
  ent : String;
begin
  if Pos('&', S) = 0 then
    exit(S);
  Result := '';
  i := 1;
  while i <= Length(S) do
  begin
    if S[i] = '&' then
    begin
      j := i + 1;
      while (j <= Length(S)) and (j - i <= 10) and (S[j] <> ';') do
        Inc(j);
      if (j <= Length(S)) and (S[j] = ';') then
      begin
        ent := Copy(S, i + 1, j - i - 1);
        code := -1;
        if ent = 'lt' then Result := Result + '<'
        else if ent = 'gt' then Result := Result + '>'
        else if ent = 'quot' then Result := Result + '"'
        else if ent = 'apos' then Result := Result + ''''
        else if ent = 'amp' then Result := Result + '&'
        else if (Length(ent) > 1) and (ent[1] = '#') then
        begin
          if (ent[2] = 'x') or (ent[2] = 'X') then
            code := StrToIntDef('$' + Copy(ent, 3, MaxInt), -1)
          else
            code := StrToIntDef(Copy(ent, 2, MaxInt), -1);
          if (code > 0) and (code <= $10FFFF) then
            Result := Result + CodePointToUTF8(code)
          else
            code := -2;
        end
        else
          code := -2;
        if code <> -2 then
        begin
          i := j + 1;
          Continue;
        end;
      end;
    end;
    Result := Result + S[i];
    Inc(i);
  end;
end;

//byte positions are fine for UTF-8: tags are ASCII
function QRZTagValue(const Data, Tag : String) : String;
var
  EndTag : String;
  p, e   : SizeInt;
begin
  Result := '';
  p := Pos(Tag, Data);
  if p = 0 then exit;
  EndTag := '</' + Copy(Tag, 2, Length(Tag) - 1);
  e := Pos(EndTag, Data, p + Length(Tag));
  if e = 0 then exit;
  Result := XmlEntitiesDecode(Trim(Copy(Data, p + Length(Tag), e - p - Length(Tag))))
end;

//text between <Name> (or <Name attr..>) and </Name>; False when there is no such node
function NodeText(const Xml, Name : String; out Inner : String) : Boolean;
var
  p, q, e : SizeInt;
begin
  Inner := '';
  Result := False;
  p := Pos('<' + Name, Xml);
  while p > 0 do
  begin
    q := p + Length(Name) + 1;
    if (q <= Length(Xml)) and (Xml[q] in ['>', ' ', #9, #10, #13, '/']) then
      break;
    p := Pos('<' + Name, Xml, q)
  end;
  if p = 0 then exit;
  q := Pos('>', Xml, p);
  if q = 0 then exit;
  Result := True;
  if Xml[q-1] = '/' then exit; //<Name/>
  e := Pos('</' + Name + '>', Xml, q);
  if e = 0 then
    e := Length(Xml) + 1;
  Inner := Copy(Xml, q + 1, e - q - 1)
end;

function ParseQRZResponse(const Xml : String; out Session : TQRZSession;
  out CallBlock : String; out Found : Boolean) : Boolean;
var
  s : String;
begin
  Session := Default(TQRZSession);
  CallBlock := '';
  Found := False;
  Result := Pos('<QRZDatabase', Xml) > 0;
  if not Result then exit;
  if NodeText(Xml, 'Session', s) then
  begin
    Session.Key     := QRZTagValue(s, '<Key>');
    Session.Error   := QRZTagValue(s, '<Error>');
    Session.Message := QRZTagValue(s, '<Message>');
    Session.SubExp  := QRZTagValue(s, '<SubExp>')
  end;
  Found := NodeText(Xml, 'Callsign', CallBlock)
end;

function IsQRZNotFound(const Error : String) : Boolean;
begin
  Result := Pos('not found', LowerCase(Trim(Error))) = 1
end;

function QRZLookupVerdict(const Session : TQRZSession; Found : Boolean) : TQRZVerdict;
begin
  if Session.Key = '' then
    Result := qvSessionLost
  else if Found then
    Result := qvData
  else if (Session.Error = '') or IsQRZNotFound(Session.Error) then
    Result := qvNotFound
  else
    Result := qvError
end;

function QRZLookupErrorText(const Session : TQRZSession; Verdict : TQRZVerdict) : String;
begin
  case Verdict of
    qvData        : Result := '';
    qvNotFound    : if (Session.Error = '') and (Session.Message <> '') then
                      Result := Session.Message
                    else
                      Result := 'Callsign not found';
    qvSessionLost : begin
                      Result := Session.Error;
                      if Result = '' then
                        Result := 'QRZ.com session lost'
                    end;
  else
    Result := Session.Error
  end
end;

function QRZLoginErrorText(const Session : TQRZSession) : String;
begin
  Result := Session.Error;
  if Result = '' then
    Result := Session.Message;
  if Result = '' then
    Result := 'QRZ.com login failed, no session key'
end;

function QRZLoginLockMinutes(const Session : TQRZSession) : Integer;
begin
  if Session.Key <> '' then
    Result := 0
  else if SameText(Trim(Session.Error), C_QRZ_REFUSED) then
    Result := C_QRZ_LOCK_REFUSED
  else
    Result := C_QRZ_LOCK_FAILED
end;

end.
