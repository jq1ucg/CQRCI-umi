unit uVersion;

{$mode objfpc}
interface

uses SysUtils;

const

  cVersionBase     ='CI_(143)_KN_';

  {$IFDEF LCLGtk2}
  cVERSION    = cVersionBase+'Gtk2';
  {$ENDIF}
  {$IFDEF LCLGtk3}
  cVERSION    = cVersionBase+'Gtk3';
  {$ENDIF}
  {$IFDEF LCLQt5}
  cVERSION    = cVersionBase+'QT5';
  {$ENDIF}
  {$IFDEF LCLQt6}
  cVERSION    = cVersionBase+'QT6';
  {$ENDIF}

  cMAJOR      = 2;
  cMINOR      = 6;
  cRELEAS     = 0;
  cBUILD      = 120;
  cBUILD_DATE = '2026-12-06';
  cBUILD_SUFFIX = 'zzzzr';   //the letters of the newest changelog entry: keep in step with cBUILD and changelog.html

function BuildTag : String;   //'#41/zq Build:41'

implementation

function BuildTag : String;
begin
  Result := '#' + IntToStr(cBUILD) + '/' + cBUILD_SUFFIX + ' Build:' + IntToStr(cBUILD)
end;

end.

