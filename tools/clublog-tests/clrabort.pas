{ Tests of the abort request of src/uClubLogRest.pas (ClRestAbort / ClRestAbortRequested, request pacing).
  No server needed: the requests go to a closed local port (connection refused), the pacing still counts them.
    mkdir -p /tmp/clra; cd tools/clublog-tests
    fpc -Fu../../src -Fu../../src/synapse -FU/tmp/clra -FE/tmp/clra clrabort.pas
    /tmp/clra/clrabort }
program clrabort;

{$mode objfpc}{$H+}

uses
  {$ifdef unix}cthreads,{$endif}
  Classes, SysUtils, uClubLogRest;

const
  C_URL = 'http://127.0.0.1:1/api/v1/qso';   //nothing listens on port 1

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

type
  TAbortLater = class(TThread)
  protected
    procedure Execute; override;
  end;

procedure TAbortLater.Execute;
begin
  Sleep(500);
  ClRestAbort(True)
end;

{ one request; returns 'abort' when EClRestAborted was raised, else 'ok'/'noanswer' }
function Req(out Ms : QWord) : String;
var
  Code, ra : Integer;
  Resp, Err : String;
  t0 : QWord;
begin
  t0 := GetTickCount64;
  try
    if ClRestHttp('POST', C_URL, 'tok', 'test', '', '', '', '', 2000, '{}', Code, Resp, Err, ra) then
      Result := 'ok'
    else
      Result := 'noanswer'
  except
    on E : EClRestAborted do
      Result := 'abort'
  end;
  Ms := GetTickCount64 - t0
end;

var
  ms : QWord;
  r  : String;
  th : TAbortLater;
begin
  Fails := 0;
  Total := 0;

  Check('not aborted at start', not ClRestAbortRequested);
  ClRestAbort(True);
  Check('abort requested', ClRestAbortRequested);
  r := Req(ms);
  Check('request refused while aborted (got ' + r + ')', r = 'abort');
  Check('refused at once (' + IntToStr(ms) + ' ms)', ms < 200);
  ClRestAbort(False);
  Check('abort cleared', not ClRestAbortRequested);

  //2 requests per 60 s: the third one has to wait about 60 s
  ClRestSetPace(2, 60000);
  r := Req(ms);
  Check('1st request goes out (' + r + ')', r = 'noanswer');
  r := Req(ms);
  Check('2nd request goes out (' + r + ')', r = 'noanswer');
  th := TAbortLater.Create(False);   //abort 0.5 s later, while the 3rd request waits for the window
  r := Req(ms);
  th.WaitFor;
  th.Free;
  Check('3rd request ends with the abort (got ' + r + ')', r = 'abort');
  Check('pacing wait ended soon after the abort (' + IntToStr(ms) + ' ms)', (ms >= 400) and (ms < 1500));
  ClRestAbort(False);

  //without abort the pacing still waits (short window so the test is quick)
  ClRestSetPace(1, 1500);
  r := Req(ms);
  r := Req(ms);
  Check('paced request waited (' + IntToStr(ms) + ' ms)', ms >= 1300);

  Writeln(Total - Fails, ' of ', Total, ' checks passed');
  if Fails > 0 then
    Halt(1)
end.
