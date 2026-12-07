program acagbench;

{ Benchmark of the ACAG multiplier process: model build, marking of worked codes, the counts the two ACAG tabs
  draw (areas, prefectures, prefecture x band).  The scenario (scale = copies of the JARL master list,
  workedPercent, iterations) comes from the "acag.benchmark" part of contests/jarl-acag.layout.json, so the
  screens, the process and the benchmark are all described by the JSON file.

  mkdir -p /tmp/acagb; fpc -Mobjfpc -Sh -O2 -Fu../../src -FU/tmp/acagb -FE/tmp/acagb acagbench.pas
  /tmp/acagb/acagbench ../../contests/jarl-acag.layout.json jcc-list.u8 jcg-list.u8 ku-list.u8 [scale]
  (the three lists = JARL jcc/jcg/ku lists converted to UTF-8, as for tools/acag-tests) }

{$mode objfpc}{$H+}

uses
  Classes, SysUtils, DateUtils, uAcagMult, uMultLayout;

function Rd(const f: String): String;
var L: TStringList;
begin
  L := TStringList.Create;
  try L.LoadFromFile(f); Result := L.Text finally L.Free end;
end;

function Ms(const T0: TDateTime): Double;
begin
  Result := MilliSecondsBetween(Now, T0);
end;

var
  Lay: TMultLayout;
  Base, A: TAcagItems;
  M: TAcagModel;
  scale, it, i, k, p, a_, t, w, n, tot, sink: Integer;
  T0, T1: TDateTime;
  tBuild, tMark, tArea, tPref, tBand, tCnt: Double;
  P_: TIntArray;
  bands: array of String;
  tmp: TAcagItems;
begin
  if ParamCount < 4 then begin Writeln('usage: acagbench layout.json jcc.u8 jcg.u8 ku.u8 [scale]'); Halt(2) end;
  MultLayoutLoad(ParamStr(1), Lay);
  if not Lay.Valid then begin Writeln('layout not usable'); Halt(1) end;
  scale := Lay.BenchScale;
  if ParamCount >= 5 then scale := StrToIntDef(ParamStr(5), scale);
  SetLength(Base, 0);
  AcagParseList(Rd(ParamStr(2)), akCity, 4, Base);
  AcagParseList(Rd(ParamStr(3)), akGun, 5, Base);
  AcagParseList(Rd(ParamStr(4)), akAja, 6, Base);
  // scale copies (codes get a prefix so that they stay unique; prefecture / area are kept)
  SetLength(A, Length(Base) * scale);
  for k := 0 to scale - 1 do
    for i := 0 to High(Base) do
    begin
      A[k * Length(Base) + i] := Base[i];
      if k > 0 then A[k * Length(Base) + i].Code := 'S' + IntToStr(k) + '_' + Base[i].Code;
    end;
  SetLength(bands, 4); bands[0] := '160M'; bands[1] := '80M'; bands[2] := '40M'; bands[3] := '20M';
  Writeln('{');
  Writeln('  "items": ', Length(A), ', "scale": ', scale, ', "workedPercent": ', Lay.BenchWorkedPct, ', "iterations": ', Lay.BenchIterations, ',');
  M := TAcagModel.Create;
  try
    T0 := Now; for it := 1 to Lay.BenchIterations do begin M.SetItems(A) end; tBuild := Ms(T0);
    RandSeed := 7;
    sink := 0;
    tMark := 0; tArea := 0; tPref := 0; tBand := 0; tCnt := 0;
    for it := 1 to Lay.BenchIterations do
    begin
      T0 := Now;
      M.ClearWorked;
      for i := 0 to M.Count - 1 do
        if Random(100) < Lay.BenchWorkedPct then M.MarkCode(A[i].Code, bands[Random(4)]);
      tMark := tMark + Ms(T0);
      T0 := Now;
      for a_ := 0 to 9 do begin M.AreaCounts(a_, t, w); sink := sink + t + w end;
      M.AllCounts(t, w); sink := sink + t + w;
      tArea := tArea + Ms(T0);
      T0 := Now;
      for p := 1 to 47 do begin M.PrefCounts(p, t, w); sink := sink + t + w; P_ := M.PrefItems(p); sink := sink + Length(P_) end;
      tPref := tPref + Ms(T0);
      T0 := Now;
      for p := 1 to 47 do for k := 0 to 3 do sink := sink + M.PrefBandWorked(p, bands[k]);
      tBand := tBand + Ms(T0);
    end;
    Writeln('  "buildMsTotal": ', FloatToStr(tBuild), ', "buildMsPerRun": ', FormatFloat('0.00', tBuild / Lay.BenchIterations), ',');
    Writeln('  "markMsPerRun": ', FormatFloat('0.00', tMark / Lay.BenchIterations), ',');
    Writeln('  "areaCountsMsPerRun": ', FormatFloat('0.00', tArea / Lay.BenchIterations), ',');
    Writeln('  "prefCountsAndItemsMsPerRun": ', FormatFloat('0.00', tPref / Lay.BenchIterations), ',');
    Writeln('  "prefBandMsPerRun": ', FormatFloat('0.00', tBand / Lay.BenchIterations), ',');
    Writeln('  "checksum": ', sink);
    Writeln('}');
  finally
    M.Free;
  end;
end.
