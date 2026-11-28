{ Unit tests of src/uSunPosition.pas (subsolar point for the grayline map).
  Same reference values as ok2cqr's src/core/tests/tSunPosition.pas (68a79ef):
  Meeus, Astronomical Algorithms (2nd ed.) examples 12.a and 25.b, the 2026
  equinox and solstice and the equation of time extremes.
    mkdir -p /tmp/sunt
    fpc -Mobjfpc -Fu../../src -Fi../../src -FU/tmp/sunt -FE/tmp/sunt suntests.pas
    /tmp/sunt/suntests }
program suntests;

{$mode objfpc}{$H+}

uses
  SysUtils, DateUtils, uSunPosition;

var
  Fails, Count : Integer;

procedure Near(Got, Want, Tol : Extended; const Msg : String);
begin
  Inc(Count);
  if Abs(Got - Want) > Tol then
  begin
    Inc(Fails);
    Writeln('FAIL: ', Msg, ': got ', Got:0:6, ' want ', Want:0:6, ' +-', Tol:0:4)
  end
end;

function Utc(y, mo, d, h, mi : Word) : TDateTime;
begin
  Result := EncodeDateTime(y, mo, d, h, mi, 0, 0)
end;

var
  ra, dec, lat, lon, lon2, worst : Extended;
  d : Integer;
begin
  Fails := 0;
  Count := 0;

  Near(JulianDate(Utc(2000, 1, 1, 12, 0)), 2451545.0, 1e-9, 'Julian date of J2000');
  //1987 April 10, 0h UT: apparent sidereal time 13h10m46.1351s
  Near(SiderealTime(Utc(1987, 4, 10, 0, 0)), 197.692230, 0.0001, 'sidereal time Meeus 12.a');
  //1992 October 13.0: RA 198.378178, declination -7.783871 (example 25.b)
  SunEquatorial(Utc(1992, 10, 13, 0, 0), ra, dec);
  Near(ra, 198.378178, 0.002, 'RA Meeus 25.b');
  Near(dec, -7.783871, 0.002, 'declination Meeus 25.b');

  //March equinox 2026-03-20 14:46 UTC
  SubsolarPoint(Utc(2026, 3, 20, 14, 46), lat, lon);
  Near(lat, 0.0, 0.01, 'declination at the March equinox');
  //June solstice 2026-06-21 08:24 UTC, obliquity 23.436 deg
  SubsolarPoint(Utc(2026, 6, 21, 8, 24), lat, lon);
  Near(lat, 23.436, 0.01, 'declination at the June solstice');
  //December solstice 2026-12-21 20:50 UTC
  SubsolarPoint(Utc(2026, 12, 21, 20, 50), lat, lon);
  Near(lat, -23.436, 0.01, 'declination at the December solstice');

  //12:00 UTC: the subsolar longitude is the equation of time (15 deg per hour)
  //equation of time -14m13s: the Sun crosses Greenwich at 12:14 UTC -> 3.55 deg east
  SubsolarPoint(Utc(2026, 2, 11, 12, 0), lat, lon);
  Near(lon, 3.55, 0.1, 'longitude 2026-02-11 12:00');
  //equation of time +16m26s -> 4.11 deg west
  SubsolarPoint(Utc(2026, 11, 3, 12, 0), lat, lon);
  Near(lon, -4.11, 0.1, 'longitude 2026-11-03 12:00');
  //equinox / solstice dates at 12:00 UTC
  SubsolarPoint(Utc(2026, 3, 20, 12, 0), lat, lon);
  Near(lat, -0.046, 0.01, 'declination 2026-03-20 12:00 (2 h 46 min before the equinox)');
  Near(lon, 1.85, 0.1, 'longitude 2026-03-20 12:00 (EoT -7m24s)');
  SubsolarPoint(Utc(2026, 6, 21, 12, 0), lat, lon);
  Near(lat, 23.43, 0.02, 'declination 2026-06-21 12:00');
  Near(lon, 0.42, 0.1, 'longitude 2026-06-21 12:00 (EoT -1m41s)');

  //the old gline2 code was 11 to 26 deg off at noon, depending on the season
  worst := 0;
  for d := 0 to 364 do
  begin
    SubsolarPoint(IncDay(Utc(2026, 1, 1, 12, 0), d), lat, lon);
    if Abs(lon) > worst then worst := Abs(lon)
  end;
  Near(worst, 0, 4.2, 'max |longitude| at 12:00 UTC over 2026');

  SubsolarPoint(Utc(2026, 10, 21, 12, 0), lat, lon);
  SubsolarPoint(Utc(2026, 10, 21, 13, 0), lat, lon2);
  Near(lon2 - lon, -15.0, 0.01, 'Sun moves 15 deg west per hour');

  Writeln(Count, ' checks, ', Fails, ' failed');
  if Fails > 0 then
    Halt(1)
end.
