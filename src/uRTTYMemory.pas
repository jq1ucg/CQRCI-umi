unit uRTTYMemory;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

// Character set and command format per the IC-7610 CI-V Reference Guide,
// "Memory keyer character entries"/"Memory keyer content" (command 1A 02):
// 0-9, A-Z, space, / ? , . @ ^ *

// Builds the CI-V hex frame (as a contiguous hex string, no spaces/prefix,
// ready to pass to TCWHamLib.SendRawCIV) that WRITES Text into memory
// channel Channel (1..8). Returns '' and sets ErrMsg on invalid input.
function BuildRTTYMemoryFrame(CIVAddr : String; Channel : Integer; Text : String;
                               out ErrMsg : String) : String;

// Builds the CI-V hex frame that QUERIES (reads) the current contents of
// memory channel Channel (1..8) - same command with no data area appended.
function BuildRTTYMemoryReadFrame(CIVAddr : String; Channel : Integer;
                                   out ErrMsg : String) : String;

// Parses a raw reply string from TCWHamLib.SendRawCIV (rigctld hex-escapes
// binary replies as consecutive "\0xNN" tokens - confirmed against Hamlib's
// rigctl_parse.c send_cmd binary-reply path) for command 1A 02, extracting
// the memory channel's text content. Only a "1A 02 <ExpectedChannel>" header
// is accepted, so a reply that happens to echo a different channel (or a
// stray "1A 02" byte sequence inside unrelated data) is rejected rather than
// misread. IsNG is set if the rig returned an NG (FA) response. Returns
// False if the reply could not be parsed at all (too short, or no header
// for ExpectedChannel was found).
function ParseRTTYMemoryReply(const Reply : String; ExpectedChannel : Integer;
                               out Text : String; out IsNG : Boolean) : Boolean;

implementation

function EncodeRTTYMemChar(c : Char; out Code : Byte) : Boolean;
begin
  Result := True;
  case c of
    '0'..'9', 'A'..'Z' : Code := Ord(c);
    ' '                : Code := $20;
    '/'                : Code := $2F;
    '?'                : Code := $3F;
    ','                : Code := $2C;
    '.'                : Code := $2E;
    '@'                : Code := $40;
    '^'                : Code := $5E;
    '*'                : Code := $2A;
  else
    Result := False;
    Code   := 0
  end
end;

function ValidateAddrChannel(CIVAddr : String; Channel : Integer;
                              out addrHex : String; out ErrMsg : String) : Boolean;
var
  dummy : Integer;
begin
  Result := False;
  ErrMsg := '';
  if (Channel < 1) or (Channel > 8) then
  begin
    ErrMsg := 'Invalid memory channel (must be M1-M8)';
    exit
  end;
  addrHex := UpperCase(Trim(CIVAddr));
  if (Length(addrHex) <> 2) or (not TryStrToInt('$'+addrHex, dummy)) then
  begin
    ErrMsg := 'CI-V address must be 2 hex digits (e.g. 98)';
    addrHex := '';
    exit
  end;
  Result := True
end;

// rigctld's "w"/send_cmd (tests/rigctl_parse.c) only recognizes a command as
// an Icom CI-V frame - and therefore reads the reply up to the terminating
// FD byte - if the literal substring "xfd" (lowercase) appears in the raw
// text sent as arg1 (see the `strstr(arg1, "xfd")` check, done BEFORE any
// case-folding). A single concatenated hex blob like "xFEFE...FD" never
// contains that substring (one leading 'x', uppercase hex, no 'x' directly
// before the trailing FD), so rigctld falls back to a plain buffered read
// with no byte terminator and the "w" call times out completely - even
// though decode_binary_command() itself is lenient enough to accept and
// correctly decode that blob. Sending one lowercase "x"+hex token per byte,
// space separated, keeps decode_binary_command happy AND makes the trailing
// "xfd" token match literally so rigctld terminates the read on the CI-V FD
// byte as intended.
function BytesToCIVCmd(const Bytes : array of Byte) : String;
var
  i : Integer;
begin
  Result := '';
  for i := 0 to High(Bytes) do
    Result := Result + 'x' + LowerCase(IntToHex(Bytes[i],2)) + ' ';
  Result := TrimRight(Result)
end;

function BuildRTTYMemoryFrame(CIVAddr : String; Channel : Integer; Text : String;
                               out ErrMsg : String) : String;
var
  i        : Integer;
  c        : Char;
  code     : Byte;
  bytes    : array of Byte;
  addrHex  : String;
  n        : Integer;
begin
  Result := '';
  if not ValidateAddrChannel(CIVAddr, Channel, addrHex, ErrMsg) then
    exit;

  Text := UpperCase(Text);
  // FE FE <rig addr> <controller addr E0> 1A 02 <channel 01-08> <text bytes> FD
  SetLength(bytes, 8+Length(Text));
  bytes[0] := $FE; bytes[1] := $FE;
  bytes[2] := StrToInt('$'+addrHex);
  bytes[3] := $E0;
  bytes[4] := $1A; bytes[5] := $02;
  bytes[6] := Byte(Channel);
  n := 7;
  for i := 1 to Length(Text) do
  begin
    c := Text[i];
    if not EncodeRTTYMemChar(c, code) then
    begin
      ErrMsg := 'Unsupported character "'+c+'" - allowed: 0-9 A-Z space / ? , . @ ^ *';
      exit
    end;
    bytes[n] := code; inc(n)
  end;
  bytes[n] := $FD;

  Result := BytesToCIVCmd(bytes)
end;

function BuildRTTYMemoryReadFrame(CIVAddr : String; Channel : Integer;
                                   out ErrMsg : String) : String;
var
  addrHex : String;
begin
  Result := '';
  if not ValidateAddrChannel(CIVAddr, Channel, addrHex, ErrMsg) then
    exit;
  // same command, no data area = read request
  Result := BytesToCIVCmd([$FE, $FE, Byte(StrToInt('$'+addrHex)), $E0, $1A, $02, Byte(Channel), $FD])
end;

function ExtractCIVBytes(const Raw : String) : TBytes;
var
  i, n, cnt : Integer;
  b : TBytes;
begin
  SetLength(b, Length(Raw));
  cnt := 0;
  i := 1;
  while i <= Length(Raw)-4 do
  begin
    if (Raw[i]='\') and (Raw[i+1]='0') and ((Raw[i+2]='x') or (Raw[i+2]='X'))
       and TryStrToInt('$'+Copy(Raw,i+3,2), n) then
    begin
      b[cnt] := Byte(n);
      inc(cnt);
      i := i + 5
    end
    else
      inc(i)
  end;
  SetLength(b, cnt);
  Result := b
end;

function ParseRTTYMemoryReply(const Reply : String; ExpectedChannel : Integer;
                               out Text : String; out IsNG : Boolean) : Boolean;
var
  bytes     : TBytes;
  i         : Integer;
  dataStart : Integer;
begin
  Text   := '';
  IsNG   := False;
  Result := False;

  bytes := ExtractCIVBytes(Reply);
  if Length(bytes) < 6 then
    exit;

  for i := 0 to Length(bytes)-1 do
    if bytes[i] = $FA then
    begin
      IsNG := True;
      exit
    end;

  dataStart := -1;
  for i := 0 to Length(bytes)-4 do
    if (bytes[i] = $1A) and (bytes[i+1] = $02) and (bytes[i+2] = Byte(ExpectedChannel)) then
    begin
      dataStart := i+3; // skip 1A, 02, channel byte
      break
    end;
  if dataStart < 0 then
    exit;

  for i := dataStart to Length(bytes)-1 do
  begin
    if bytes[i] = $FD then
      break;
    if (bytes[i] >= 32) and (bytes[i] <= 126) then
      Text := Text + Chr(bytes[i])
  end;
  Result := True
end;

end.
