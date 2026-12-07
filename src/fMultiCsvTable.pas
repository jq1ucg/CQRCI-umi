unit fMultiCsvTable;

{ Multiplier table loaded from a CSV file (area,multiplier number,display name).
  Tab "Area": area blocks side by side, all bands together.
  Tab "Band": one row per multiplier, one column per band of the contest.
  A multiplier is "worked" when its number is found in the NR r / MSG r /
  comment (selectable) of a saved QSO.  The QSO rows are supplied by
  TfrmContest.RefreshMultiCsv through SetData. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Grids, Graphics, StdCtrls, ExtCtrls,
  ComCtrls, Dialogs, Math, LConvEncoding, LazUTF8, uAcagMult, fAcagView, uMultLayout;

const
  BLOCKS_PER_BAND = 6;   // array size = maximum of the layout's rows.blocks
  COLS_PER_BLOCK  = 3;

type
  TMultiEntry = record
    Area, No, Name: String;
    Bands: String;          // ',40M,20M,' bands where it was worked
    Worked: Boolean;
  end;

  TCell = record
    Valid: Boolean;
    E: Integer;          // index into FEntries
  end;

  TGridRow = record
    IsHeader: Boolean;
    Areas: array[0..BLOCKS_PER_BAND-1] of String; // header row text
    Cells: array[0..BLOCKS_PER_BAND-1] of TCell;
  end;

  { TfrmMultiCsv }

  TfrmMultiCsv = class(TForm)
    btnLoad: TButton;
    btnClear: TButton;
    chkMissing: TCheckBox;
    chkNR: TCheckBox;
    chkMSG: TCheckBox;
    chkCmt: TCheckBox;
    lblInfo: TLabel;
    lblBy: TLabel;
    pnlTop: TPanel;
    pcMode: TPageControl;
    tsArea: TTabSheet;
    tsBand: TTabSheet;
    dgMulti: TDrawGrid;
    dgBand: TDrawGrid;
    procedure btnClearClick(Sender: TObject);
    procedure btnLoadClick(Sender: TObject);
    procedure chkMissingChange(Sender: TObject);
    procedure chkSourceChange(Sender: TObject);
    procedure dgBandDrawCell(Sender: TObject; aCol, aRow: Integer;
      aRect: TRect; aState: TGridDrawState);
    procedure dgMultiDrawCell(Sender: TObject; aCol, aRow: Integer;
      aRect: TRect; aState: TGridDrawState);
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
  private
    FEntries: array of TMultiEntry;
    FRows: array of TGridRow;
    FBandRows: array of Integer;     // entry index per row of the band tab
    FBandArea: array of String;      // area text per entry of the band tab (own group title or the CSV's area)
    FBandNames: TStringList;
    FRaw: TStringList;               // band TAB srx TAB srx_string TAB remarks
    FFile: String;
    FOnLoaded, FOnOptions: TNotifyEvent;
    FLoading: Boolean;
    FModel: TAcagModel;
    FLay: TMultLayout;
    FAcagItemsOk: Boolean;
    FViewA, FViewB: TAcagView;
    FTsAcag, FTsAcagB: TTabSheet;
    FChkAcag: TCheckBox;
    FOnNeedData: TNotifyEvent;
    FGrpOf: array of Integer;        // per entry: index of the own group (rows.groups) it belongs to, -1 = the CSV's area column
    FGrpUsed: array of Boolean;      // per group: at least one entry belongs to it
    FGrpValid: Boolean;              // FGrpOf / FGrpUsed match the current entries and layout
    FBandTotals: array of Integer;   // worked entries per band column (footer row of the band tab), counted once per rebuild
    FComputed: Boolean;              // the tables show the result of Recompute for the current FRaw / entries / layout / ACAG state
    procedure PrepareGroups;
    procedure BuildAcagUi;
    procedure AcagToggle(Sender: TObject);
    procedure AcagViewChanged(Sender: TObject);
    procedure PageChanged(Sender: TObject);
    function  EnsureAcagItems: Boolean;
    procedure ApplyAcagVisibility;
    procedure RecomputeAcag;
    procedure RefreshAcagViews;
    function  GetAcagState: String;
    procedure SetAcagState(const S: String);
    function  GetAcagOn: Boolean;
    procedure Recompute;
    procedure Rebuild;
    procedure RebuildArea;
    procedure RebuildBand;
    function  BandHeader(const Band: String): String;
    procedure DrawText(C: TCanvas; const R: TRect; const T: String; Right: Boolean);
    procedure UpdateInfo;
    procedure AddToken(const Tok, Band: String; Idx: TStringList);
    function  GetUseNR: Boolean;  procedure SetUseNR(V: Boolean);
    function  GetUseMSG: Boolean; procedure SetUseMSG(V: Boolean);
    function  GetUseCmt: Boolean; procedure SetUseCmt(V: Boolean);
  public
    ContestKey: String;     // used by the caller to store the file name
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function  LoadFromFile(const AFile: String): Boolean;
    procedure ClearTable;
    procedure SetData(Raw: TStringList);   // unchanged data (same rows as the last computation) is not recomputed
    procedure SetLayout(const L: TMultLayout);   // look of the tables from a layout file
    function  HasTable: Boolean;
    property  FileName: String read FFile;
    property  OnLoaded: TNotifyEvent read FOnLoaded write FOnLoaded;
    property  OnOptions: TNotifyEvent read FOnOptions write FOnOptions;
    property  OnNeedData: TNotifyEvent read FOnNeedData write FOnNeedData;
    property  AcagState: String read GetAcagState write SetAcagState;
    property  AcagOn: Boolean read GetAcagOn;
    property  UseNR: Boolean read GetUseNR write SetUseNR;
    property  UseMSG: Boolean read GetUseMSG write SetUseMSG;
    property  UseCmt: Boolean read GetUseCmt write SetUseCmt;
    class function NormNo(const S: String): String;
  end;

var
  frmMultiCsv: TfrmMultiCsv;

implementation

uses uAcagDb;

{$R *.lfm}

const
  BandOrder: array[0..14] of String = ('160M','80M','60M','40M','30M','20M',
    '17M','15M','12M','10M','6M','4M','2M','70CM','23CM');

function BandRank(const B: String): Integer;
var
  i: Integer;
begin
  for i := 0 to High(BandOrder) do
    if BandOrder[i] = B then
      exit(i);
  Result := 100;
end;

function CmpBands(List: TStringList; I, J: Integer): Integer;
begin
  Result := BandRank(List[I]) - BandRank(List[J]);
  if Result = 0 then
    Result := CompareStr(List[I], List[J]);
end;

constructor TfrmMultiCsv.Create(AOwner: TComponent);
begin
  MultLayoutDefault(FLay);
  inherited Create(AOwner);
  FBandNames := TStringList.Create;
  FRaw := TStringList.Create;
  FModel := TAcagModel.Create;
  BuildAcagUi;
end;

destructor TfrmMultiCsv.Destroy;
begin
  FBandNames.Free;
  FRaw.Free;
  FModel.Free;
  inherited Destroy;
end;

function TfrmMultiCsv.GetUseNR: Boolean;  begin Result := chkNR.Checked;  end;
function TfrmMultiCsv.GetUseMSG: Boolean; begin Result := chkMSG.Checked; end;
function TfrmMultiCsv.GetUseCmt: Boolean; begin Result := chkCmt.Checked; end;

procedure TfrmMultiCsv.SetUseNR(V: Boolean);
begin FLoading := True; try chkNR.Checked := V; finally FLoading := False; end; end;
procedure TfrmMultiCsv.SetUseMSG(V: Boolean);
begin FLoading := True; try chkMSG.Checked := V; finally FLoading := False; end; end;
procedure TfrmMultiCsv.SetUseCmt(V: Boolean);
begin FLoading := True; try chkCmt.Checked := V; finally FLoading := False; end; end;

class function TfrmMultiCsv.NormNo(const S: String): String;
var
  i: Integer;
  allDigit: Boolean;
begin
  Result := UpperCase(Trim(S));
  allDigit := Result <> '';
  for i := 1 to Length(Result) do
    if not (Result[i] in ['0'..'9']) then
      allDigit := False;
  if allDigit then
  begin
    i := 1;
    while (i < Length(Result)) and (Result[i] = '0') do
      Inc(i);
    Result := Copy(Result, i, Length(Result));
  end;
end;

procedure SplitCsvLine(const Line: String; Parts: TStringList);
var
  i: Integer;
  cur: String;
  q: Boolean;
begin
  Parts.Clear;
  cur := '';
  q := False;
  i := 1;
  while i <= Length(Line) do
  begin
    if q then
    begin
      if Line[i] = '"' then
      begin
        if (i < Length(Line)) and (Line[i+1] = '"') then
        begin
          cur := cur + '"';
          Inc(i);
        end
        else
          q := False;
      end
      else
        cur := cur + Line[i];
    end
    else if Line[i] = '"' then
      q := True
    else if Line[i] = ',' then
    begin
      Parts.Add(cur);
      cur := '';
    end
    else
      cur := cur + Line[i];
    Inc(i);
  end;
  Parts.Add(cur);
end;

function TfrmMultiCsv.LoadFromFile(const AFile: String): Boolean;
var
  fs: TFileStream;
  raw: String;
  L, P: TStringList;
  i, n: Integer;
  a, no, nm: String;
begin
  Result := False;
  if not FileExists(AFile) then
    exit;
  L := TStringList.Create;
  P := TStringList.Create;
  try
    try
      fs := TFileStream.Create(AFile, fmOpenRead or fmShareDenyNone);
      try
        SetLength(raw, fs.Size);
        if fs.Size > 0 then
          fs.ReadBuffer(raw[1], fs.Size);
      finally
        fs.Free;
      end;
    except
      exit;
    end;
    // valid UTF-8 stays; anything else is taken as Shift_JIS (CP932), e.g. a CSV saved by Excel
    if (raw <> '') and (FindInvalidUTF8Codepoint(PChar(raw), Length(raw), False) >= 0) then
      raw := ConvertEncoding(raw, 'cp932', EncodingUTF8);
    if Copy(raw, 1, 3) = #$EF#$BB#$BF then
      Delete(raw, 1, 3);
    L.Text := raw;
    SetLength(FEntries, 0);
    n := 0;
    for i := 0 to L.Count - 1 do
    begin
      if Trim(L[i]) = '' then
        continue;
      SplitCsvLine(L[i], P);
      if P.Count < 3 then
        continue;
      a  := Trim(P[0]);
      no := Trim(P[1]);
      nm := Trim(P[2]);
      if (n = 0) and (SameText(a, 'area') or (a = 'エリア')) then
        continue;                       // header line
      if no = '' then
        continue;
      SetLength(FEntries, n + 1);
      FEntries[n].Area := a;
      FEntries[n].No := no;
      FEntries[n].Name := nm;
      FEntries[n].Bands := '';
      FEntries[n].Worked := False;
      Inc(n);
    end;
  finally
    L.Free;
    P.Free;
  end;
  FFile := AFile;
  Result := Length(FEntries) > 0;
  FGrpValid := False;
  Recompute;
  if Assigned(FOnLoaded) then
    FOnLoaded(Self);
end;

procedure TfrmMultiCsv.ClearTable;
begin
  SetLength(FEntries, 0);
  FFile := '';
  FGrpValid := False;
  Recompute;
end;

function TfrmMultiCsv.HasTable: Boolean;
begin
  Result := Length(FEntries) > 0;
end;

procedure TfrmMultiCsv.SetLayout(const L: TMultLayout);
begin
  FLay := L;
  FGrpValid := False;
  FComputed := False;
  if L.FontSize > 0 then
  begin
    dgMulti.Font.Size := L.FontSize;
    dgBand.Font.Size := L.FontSize;
  end;
  if FViewA <> nil then FViewA.ApplyLayout(L);
  if FViewB <> nil then FViewB.ApplyLayout(L);
  dgBand.DefaultColWidth := L.BandWidth;
  if Length(FEntries) > 0 then Recompute
  else begin dgMulti.Invalidate; dgBand.Invalidate; end;
end;

procedure TfrmMultiCsv.SetData(Raw: TStringList);
begin
  // same rows, entries, layout, options and ACAG state as the last Recompute: the tables already show the result
  if FComputed and FRaw.Equals(Raw) then
    exit;
  FRaw.Assign(Raw);
  Recompute;
end;

procedure TfrmMultiCsv.AddToken(const Tok, Band: String; Idx: TStringList);
var
  k, e: Integer;
  n: String;
begin
  n := NormNo(Tok);
  if n = '' then
    exit;
  k := Idx.IndexOf(n);
  if k < 0 then
    exit;
  e := PtrInt(Idx.Objects[k]);
  if Pos(',' + Band + ',', FEntries[e].Bands) = 0 then
  begin
    if FEntries[e].Bands = '' then
      FEntries[e].Bands := ',';
    FEntries[e].Bands := FEntries[e].Bands + Band + ',';
  end;
  FEntries[e].Worked := True;
end;

procedure TfrmMultiCsv.Recompute;
var
  Idx: TStringList;
  i, j: Integer;
  F: TStringList;
  band, cmt, tok: String;
begin
  for i := 0 to High(FEntries) do
  begin
    FEntries[i].Bands := '';
    FEntries[i].Worked := False;
  end;
  FBandNames.Clear;
  Idx := TStringList.Create;
  F := TStringList.Create;
  try
    Idx.Sorted := True;
    Idx.Duplicates := dupIgnore;
    for i := 0 to High(FEntries) do
      Idx.AddObject(NormNo(FEntries[i].No), TObject(PtrInt(i)));
    F.Delimiter := #9;
    F.StrictDelimiter := True;
    for i := 0 to FRaw.Count - 1 do
    begin
      F.DelimitedText := FRaw[i];
      while F.Count < 4 do F.Add('');
      band := UpperCase(Trim(F[0]));
      if band = '' then
        band := '?';
      if FBandNames.IndexOf(band) < 0 then
        FBandNames.Add(band);
      if chkNR.Checked then
        AddToken(F[1], band, Idx);
      if chkMSG.Checked then
        AddToken(F[2], band, Idx);
      if chkCmt.Checked then
      begin
        cmt := F[3];
        tok := '';
        for j := 1 to Length(cmt) + 1 do
          if (j <= Length(cmt)) and (cmt[j] in ['0'..'9','A'..'Z','a'..'z']) then
            tok := tok + cmt[j]
          else
          begin
            // only words typed in capitals count (a code like IS / IT / ON is also an English word)
            if (tok <> '') and (tok = UpperCase(tok)) then
              AddToken(tok, band, Idx);
            tok := '';
          end;
      end;
    end;
  finally
    Idx.Free;
    F.Free;
  end;
  if FLay.BandsAll and (Length(FEntries) > 0) then
    for i := 0 to High(BandOrder) do
      if FBandNames.IndexOf(BandOrder[i]) < 0 then FBandNames.Add(BandOrder[i]);
  FBandNames.CustomSort(@CmpBands);
  RecomputeAcag;
  Rebuild;
  FComputed := True;
end;

procedure TfrmMultiCsv.Rebuild;
begin
  RebuildArea;
  RebuildBand;
  UpdateInfo;
end;

function TfrmMultiCsv.BandHeader(const Band: String): String;
var
  i, n: Integer;
begin
  if FLay.HeadFormat = '' then exit(Band);
  n := 0;
  for i := 0 to High(FEntries) do
    if Pos(',' + Band + ',', FEntries[i].Bands) > 0 then Inc(n);
  Result := StringReplace(FLay.HeadFormat, '{band}', Band, [rfReplaceAll]);
  Result := StringReplace(Result, '{mult}', IntToStr(n), [rfReplaceAll]);
  Result := StringReplace(Result, '{multtotal}', IntToStr(Length(FEntries)), [rfReplaceAll]);
end;

procedure TfrmMultiCsv.DrawText(C: TCanvas; const R: TRect; const T: String; Right: Boolean);
var
  st: TTextStyle;
  parts: TStringList;
  i, h: Integer;
  rr: TRect;
begin
  if T = '' then exit;
  if Pos(#10, T) > 0 then
  begin
    parts := TStringList.Create;
    try
      parts.Text := T;
      h := (R.Bottom - R.Top) div parts.Count;
      for i := 0 to parts.Count - 1 do
      begin
        rr := Rect(R.Left, R.Top + i * h, R.Right, R.Top + (i + 1) * h);
        st := C.TextStyle; st.Alignment := taCenter; st.Layout := tlCenter; st.Clipping := True;
        C.TextRect(rr, rr.Left, rr.Top, parts[i], st);
      end;
    finally
      parts.Free;
    end;
    exit;
  end;
  if Right then
  begin
    st := C.TextStyle; st.Alignment := taRightJustify; st.Clipping := True;
    rr := R; Dec(rr.Right, 3);
    C.TextRect(rr, rr.Left, rr.Top + 2, T, st);
  end
  else
    C.TextRect(R, R.Left + 3, R.Top + 2, T);
end;

// Every entry is assigned to its own group (layout rows.groups) once per entries / layout, not per rebuild and tab.
procedure TfrmMultiCsv.PrepareGroups;
var
  gm: array of TMultGroupSet;
  g, i: Integer;
  nn: String;
begin
  if FGrpValid and (Length(FGrpOf) = Length(FEntries)) and (Length(FGrpUsed) = Length(FLay.Groups)) then
    exit;
  SetLength(gm, Length(FLay.Groups));
  for g := 0 to High(gm) do MultGroupCompile(FLay.Groups[g].Codes, gm[g]);
  SetLength(FGrpUsed, Length(gm));
  for g := 0 to High(FGrpUsed) do FGrpUsed[g] := False;
  SetLength(FGrpOf, Length(FEntries));
  for i := 0 to High(FEntries) do
  begin
    FGrpOf[i] := -1;
    if Length(gm) = 0 then continue;
    nn := NormNo(FEntries[i].No);
    for g := 0 to High(gm) do
      if MultGroupHit(gm[g], FEntries[i].No) or MultGroupHit(gm[g], nn) then
      begin
        FGrpOf[i] := g; FGrpUsed[g] := True; break;
      end;
  end;
  FGrpValid := True;
end;

procedure TfrmMultiCsv.RebuildArea;
var
  areas: TStringList;
  idx: array of TList;
  areaIx, grpOf: array of Integer;      // per entry: position in areas, own group (-1 = the CSV's area column)
  usedGrp: array of Boolean;
  a, g, i, band, blk, r, maxr, baseRow, nb: Integer;
  topRow, lastIx: Integer;
  nm, lastNm: String;
begin
  areas := TStringList.Create;
  try
    PrepareGroups;
    grpOf := FGrpOf;
    usedGrp := FGrpUsed;
    for g := 0 to High(usedGrp) do                     // own groups first, in file order, only when used
      if usedGrp[g] and (areas.IndexOf(FLay.Groups[g].Title) < 0) then areas.Add(FLay.Groups[g].Title);
    SetLength(areaIx, Length(FEntries));
    lastNm := ''; lastIx := -1;
    for i := 0 to High(FEntries) do
    begin
      if grpOf[i] >= 0 then nm := FLay.Groups[grpOf[i]].Title else nm := FEntries[i].Area;
      if (lastIx >= 0) and (nm = lastNm) then      // consecutive entries of one area: no list search
        areaIx[i] := lastIx
      else
      begin
        areaIx[i] := areas.IndexOf(nm);
        if areaIx[i] < 0 then areaIx[i] := areas.Add(nm);
        lastNm := nm; lastIx := areaIx[i];
      end;
    end;
    SetLength(FRows, 0);
    SetLength(idx, areas.Count);
    for a := 0 to areas.Count - 1 do
      idx[a] := TList.Create;
    try
      for i := 0 to High(FEntries) do
        if not (chkMissing.Checked and FEntries[i].Worked) then
          idx[areaIx[i]].Add(Pointer(PtrInt(i)));
      nb := (areas.Count + FLay.Blocks - 1) div FLay.Blocks;
      for band := 0 to nb - 1 do
      begin
        maxr := 0;
        for blk := 0 to FLay.Blocks - 1 do
        begin
          a := band * FLay.Blocks + blk;
          if (a < areas.Count) and (idx[a].Count > maxr) then
            maxr := idx[a].Count;
        end;
        baseRow := Length(FRows);
        SetLength(FRows, baseRow + 1 + maxr);
        FillChar(FRows[baseRow], SizeOf(TGridRow), 0);
        FRows[baseRow].IsHeader := True;
        for blk := 0 to FLay.Blocks - 1 do
        begin
          a := band * FLay.Blocks + blk;
          if a < areas.Count then
            if Length(FLay.Groups) > 0 then
              FRows[baseRow].Areas[blk] := areas[a]
            else
              FRows[baseRow].Areas[blk] := 'Area ' + areas[a];
        end;
        for r := 0 to maxr - 1 do
        begin
          FillChar(FRows[baseRow + 1 + r], SizeOf(TGridRow), 0);
          for blk := 0 to FLay.Blocks - 1 do
          begin
            a := band * FLay.Blocks + blk;
            if (a < areas.Count) and (r < idx[a].Count) then
            begin
              FRows[baseRow + 1 + r].Cells[blk].Valid := True;
              FRows[baseRow + 1 + r].Cells[blk].E := PtrInt(idx[a][r]);
            end;
          end;
        end;
      end;
    finally
      for a := 0 to High(idx) do
        idx[a].Free;
    end;
  finally
    areas.Free;
  end;
  topRow := dgMulti.TopRow;
  dgMulti.ColCount := FLay.Blocks * COLS_PER_BLOCK;
  dgMulti.RowCount := 1 + Length(FRows);
  for i := 0 to dgMulti.ColCount - 1 do
    case i mod COLS_PER_BLOCK of
      0: dgMulti.ColWidths[i] := 48;
      1: dgMulti.ColWidths[i] := 100;
      2: dgMulti.ColWidths[i] := 40;
    end;
  if (topRow >= 1) and (topRow < dgMulti.RowCount) then
    dgMulti.TopRow := topRow;
  dgMulti.Invalidate;
end;

procedure TfrmMultiCsv.RebuildBand;
var
  i, g, n, a, topRow, lastIx: Integer;
  areas: TStringList;
  areaOf, cnt, fillAt: array of Integer;     // per entry: position in areas; per area: rows, next free row
  skip: Boolean;
  lastNm: String;
begin
  PrepareGroups;
  SetLength(FBandArea, Length(FEntries));
  for i := 0 to High(FEntries) do          // own groups (rows.groups) like the Area tab, else the CSV's area column
    if FGrpOf[i] >= 0 then FBandArea[i] := FLay.Groups[FGrpOf[i]].Title else FBandArea[i] := FEntries[i].Area;
  areas := TStringList.Create;
  try
    if Length(FLay.Groups) > 0 then        // same order as the Area tab: used groups first (file order), then the CSV areas
    begin
      for g := 0 to High(FGrpUsed) do
        if FGrpUsed[g] and (areas.IndexOf(FLay.Groups[g].Title) < 0) then areas.Add(FLay.Groups[g].Title);
      for i := 0 to High(FEntries) do
        if areas.IndexOf(FBandArea[i]) < 0 then areas.Add(FBandArea[i]);
    end
    else
      areas.Add('');
    // rows of an area in entry order, areas in list order: counted per area, then placed (no per-row SetLength)
    SetLength(areaOf, Length(FEntries));
    SetLength(cnt, areas.Count);
    SetLength(fillAt, areas.Count);
    lastNm := ''; lastIx := -1;
    for i := 0 to High(FEntries) do
    begin
      if Length(FLay.Groups) = 0 then a := 0
      else if (lastIx >= 0) and (FBandArea[i] = lastNm) then a := lastIx
      else
      begin
        a := areas.IndexOf(FBandArea[i]);
        lastNm := FBandArea[i]; lastIx := a;
      end;
      areaOf[i] := a;
      if not (chkMissing.Checked and FEntries[i].Worked) then Inc(cnt[a]);
    end;
    n := 0;
    for a := 0 to areas.Count - 1 do
    begin
      fillAt[a] := n;
      Inc(n, cnt[a]);
    end;
    SetLength(FBandRows, n);
    for i := 0 to High(FEntries) do
    begin
      skip := chkMissing.Checked and FEntries[i].Worked;
      if not skip then
      begin
        FBandRows[fillAt[areaOf[i]]] := i;
        Inc(fillAt[areaOf[i]]);
      end;
    end;
  finally
    areas.Free;
  end;
  SetLength(FBandTotals, FBandNames.Count);
  for g := 0 to FBandNames.Count - 1 do
  begin
    n := 0;
    for i := 0 to High(FEntries) do
      if Pos(',' + FBandNames[g] + ',', FEntries[i].Bands) > 0 then Inc(n);
    FBandTotals[g] := n;
  end;
  topRow := dgBand.TopRow;
  dgBand.ColCount := 3 + FBandNames.Count;
  dgBand.RowCount := 1 + n;
  if FLay.TotalsShow then dgBand.RowCount := dgBand.RowCount + 1;
  dgBand.RowHeights[0] := dgBand.DefaultRowHeight;
  if FLay.HeadFormat <> '' then
    dgBand.RowHeights[0] := dgBand.DefaultRowHeight * Max(1, 1 + Length(FLay.HeadFormat) - Length(StringReplace(FLay.HeadFormat, #10, '', [rfReplaceAll])));
  dgBand.ColWidths[0] := 70;
  dgBand.ColWidths[1] := 55;
  dgBand.ColWidths[2] := 130;
  for i := 3 to dgBand.ColCount - 1 do
    dgBand.ColWidths[i] := FLay.BandWidth;
  if (topRow >= 1) and (topRow < dgBand.RowCount) then
    dgBand.TopRow := topRow;
  dgBand.Invalidate;
end;

procedure TfrmMultiCsv.UpdateInfo;
var
  i, w: Integer;
begin
  w := 0;
  if FModel.AcagOn and FAcagItemsOk and ((pcMode.ActivePage = FTsAcag) or (pcMode.ActivePage = FTsAcagB) or
     (Length(FEntries) = 0)) then
  begin
    FModel.AllCounts(i, w);
    lblInfo.Caption := Format('ACAG   Total %d   Worked %d   Missing %d', [i, w, i - w]);
    exit;
  end;
  for i := 0 to High(FEntries) do
    if FEntries[i].Worked then
      Inc(w);
  if Length(FEntries) = 0 then
    lblInfo.Caption := 'No table loaded. Press "Load CSV..." (area,number,name).'
  else
    lblInfo.Caption := Format('%s   Total %d   Worked %d   Missing %d',
      [ExtractFileName(FFile), Length(FEntries), w, Length(FEntries) - w]);
end;

procedure TfrmMultiCsv.dgMultiDrawCell(Sender: TObject; aCol, aRow: Integer;
  aRect: TRect; aState: TGridDrawState);
var
  blk, sub: Integer;
  txt: String;
  R: TGridRow;
  C: TCanvas;
  e: Integer;
  bold: Boolean;
begin
  C := dgMulti.Canvas;
  blk := aCol div COLS_PER_BLOCK;
  sub := aCol mod COLS_PER_BLOCK;
  txt := '';
  bold := False;
  if aRow = 0 then
  begin
    C.Brush.Color := FLay.HeadBg;
    case sub of
      0: txt := 'No.';
      1: txt := 'Name';
      2: txt := 'Done';
    end;
    bold := True;
  end
  else
  begin
    R := FRows[aRow - 1];
    if R.IsHeader then
    begin
      C.Brush.Color := FLay.GroupBg;
      if sub = 0 then
        txt := R.Areas[blk];
      bold := True;
      if R.Areas[blk] = '' then
        C.Brush.Color := FLay.HeadBg;
    end
    else if R.Cells[blk].Valid then
    begin
      e := R.Cells[blk].E;
      if FEntries[e].Worked then
        C.Brush.Color := FLay.GotBg
      else if (sub = 0) and (FLay.CodeBg >= 0) then
        C.Brush.Color := FLay.CodeBg
      else
        C.Brush.Color := FLay.NoneBg;
      case sub of
        0: txt := FEntries[e].No;
        1: txt := FEntries[e].Name;
        2: if FEntries[e].Worked then txt := FLay.Mark;
      end;
    end
    else
      C.Brush.Color := FLay.NoneBg;
  end;
  C.FillRect(aRect);
  if bold then
    C.Font.Style := [fsBold]
  else
    C.Font.Style := [];
  if (aRow > 0) and (not FRows[aRow - 1].IsHeader) and FRows[aRow - 1].Cells[blk].Valid and FEntries[FRows[aRow - 1].Cells[blk].E].Worked then
    C.Font.Color := FLay.GotFg
  else if aRow = 0 then
    C.Font.Color := FLay.HeadFg
  else
    C.Font.Color := FLay.NoneFg;
  DrawText(C, aRect, txt, FLay.CodeRight and (sub = 0) and (aRow > 0) and not FRows[aRow - 1].IsHeader);
end;

procedure TfrmMultiCsv.dgBandDrawCell(Sender: TObject; aCol, aRow: Integer;
  aRect: TRect; aState: TGridDrawState);
var
  txt: String;
  C: TCanvas;
  e: Integer;
  bold, green: Boolean;
begin
  C := dgBand.Canvas;
  txt := '';
  bold := False;
  green := False;
  if aRow = 0 then
  begin
    C.Brush.Color := FLay.HeadBg;
    bold := True;
    case aCol of
      0: txt := 'Area';
      1: txt := 'No.';
      2: txt := 'Name';
    else
      txt := BandHeader(FBandNames[aCol - 3]);
    end;
  end
  else if FLay.TotalsShow and (aRow = dgBand.RowCount - 1) then
  begin
    C.Brush.Color := FLay.HeadBg;
    bold := True;
    case aCol of
      0, 1: ;
      2: txt := 'Total';
    else
      begin
        if aCol - 3 < Length(FBandTotals) then e := FBandTotals[aCol - 3] else e := 0;
        txt := IntToStr(e) + '/' + IntToStr(Length(FEntries));
      end;
    end;
  end
  else
  begin
    e := FBandRows[aRow - 1];
    C.Brush.Color := FLay.NoneBg;
    case aCol of
      0: if (aRow = 1) or (FBandArea[FBandRows[aRow - 2]] <> FBandArea[e]) then
         begin
           txt := FBandArea[e];
           bold := True;
         end;
      1: begin txt := FEntries[e].No;   green := FEntries[e].Worked; end;
      2: begin txt := FEntries[e].Name; green := FEntries[e].Worked; end;
    else
      if Pos(',' + FBandNames[aCol - 3] + ',', FEntries[e].Bands) > 0 then
      begin
        txt := FLay.Mark;
        green := True;
      end;
    end;
    if green then
      C.Brush.Color := FLay.GotBg
    else if bold and (aCol = 0) then
      C.Brush.Color := FLay.GroupBg           // area / group name cell: header.groupBg like the Area tab's heading rows
    else if (aCol = 1) and (FLay.CodeBg >= 0) then
      C.Brush.Color := FLay.CodeBg;
  end;
  C.FillRect(aRect);
  if bold then
    C.Font.Style := [fsBold]
  else
    C.Font.Style := [];
  if green then C.Font.Color := FLay.GotFg
  else if aRow = 0 then C.Font.Color := FLay.HeadFg
  else C.Font.Color := FLay.NoneFg;
  DrawText(C, aRect, txt, FLay.CodeRight and (aCol = 1) and (aRow > 0) and not (FLay.TotalsShow and (aRow = dgBand.RowCount - 1)));
end;

procedure TfrmMultiCsv.btnLoadClick(Sender: TObject);
var
  d: TOpenDialog;
begin
  d := TOpenDialog.Create(nil);
  try
    d.Title := 'Load multiplier table (area,number,name)';
    d.Filter := 'CSV (*.csv)|*.csv|All files|*';
    if FFile <> '' then
      d.InitialDir := ExtractFilePath(FFile);
    if d.Execute then
      if not LoadFromFile(d.FileName) then
        MessageDlg('No usable lines in the file (need: area,number,name).',
          mtWarning, [mbOK], 0);
  finally
    d.Free;
  end;
end;

procedure TfrmMultiCsv.btnClearClick(Sender: TObject);
begin
  ClearTable;
  if Assigned(FOnLoaded) then
    FOnLoaded(Self);
end;

procedure TfrmMultiCsv.chkMissingChange(Sender: TObject);
begin
  Rebuild;
end;

procedure TfrmMultiCsv.chkSourceChange(Sender: TObject);
begin
  if FLoading then
    exit;
  Recompute;
  if Assigned(FOnOptions) then
    FOnOptions(Self);
end;

procedure TfrmMultiCsv.BuildAcagUi;
begin
  FChkAcag := TCheckBox.Create(Self);
  FChkAcag.Parent := pnlTop;
  FChkAcag.Caption := 'ACAG';
  FChkAcag.Left := 280;
  FChkAcag.Top := 7;
  FChkAcag.Width := 64;
  FChkAcag.OnChange := @AcagToggle;
  lblInfo.Left := 360;
  FTsAcag := TTabSheet.Create(pcMode);
  FTsAcag.PageControl := pcMode;
  FTsAcag.Caption := 'ACAG';
  FTsAcagB := TTabSheet.Create(pcMode);
  FTsAcagB.PageControl := pcMode;
  FTsAcagB.Caption := 'ACAG-Band';
  FViewA := TAcagView.Create(FTsAcag, FModel, False);
  FViewA.Parent := FTsAcag;
  FViewA.OnChanged := @AcagViewChanged;
  FViewB := TAcagView.Create(FTsAcagB, FModel, True);
  FViewB.Parent := FTsAcagB;
  FViewB.OnChanged := @AcagViewChanged;
  FTsAcag.TabVisible := False;
  FTsAcagB.TabVisible := False;
  pcMode.OnChange := @PageChanged;
end;

function TfrmMultiCsv.GetAcagOn: Boolean;
begin
  Result := FModel.AcagOn;
end;

function TfrmMultiCsv.EnsureAcagItems: Boolean;
var
  A: TAcagItems;
  Err: String;
begin
  if FAcagItemsOk then
    exit(True);
  Screen.Cursor := crHourGlass;
  try
    Result := AcagLoadMaster(A, Err);
  finally
    Screen.Cursor := crDefault;
  end;
  if not Result then
  begin
    MessageDlg('ACAG list: ' + Err, mtError, [mbOK], 0);
    exit;
  end;
  FModel.SetItems(A);
  FAcagItemsOk := True;
end;

procedure TfrmMultiCsv.ApplyAcagVisibility;
var
  on, wasAcag: Boolean;
begin
  on := FModel.AcagOn and FAcagItemsOk;
  wasAcag := (pcMode.ActivePage = FTsAcag) or (pcMode.ActivePage = FTsAcagB);
  if (not on) and wasAcag then
    pcMode.ActivePage := tsArea;    // before the tab disappears (LCL would pick the previous tab)
  FTsAcag.TabVisible := on;
  FTsAcagB.TabVisible := on;
  if on and (Width < 980) then
    Width := 980;                 // room for the 6 name columns of the ACAG tab
  if (not on) and ((pcMode.ActivePage = FTsAcag) or (pcMode.ActivePage = FTsAcagB)) then
    pcMode.ActivePage := tsArea;
end;

procedure TfrmMultiCsv.RefreshAcagViews;
begin
  if FModel.AcagOn and FAcagItemsOk then
  begin
    FViewA.RefreshView;
    FViewB.RefreshView;
  end;
end;

procedure TfrmMultiCsv.RecomputeAcag;
var
  i, j: Integer;
  F: TStringList;
  band, cmt, tok: String;
begin
  if not (FModel.AcagOn and FAcagItemsOk) then
    exit;
  FModel.ClearWorked;
  F := TStringList.Create;
  try
    F.Delimiter := #9;
    F.StrictDelimiter := True;
    for i := 0 to FRaw.Count - 1 do
    begin
      F.DelimitedText := FRaw[i];
      while F.Count < 4 do F.Add('');
      band := UpperCase(Trim(F[0]));
      if band = '' then band := '?';
      if chkNR.Checked then FModel.MarkToken(F[1], band);
      if chkMSG.Checked then FModel.MarkToken(F[2], band);
      if chkCmt.Checked then
      begin
        cmt := F[3];
        tok := '';
        for j := 1 to Length(cmt) + 1 do
          if (j <= Length(cmt)) and (cmt[j] in ['0'..'9','A'..'Z','a'..'z']) then
            tok := tok + cmt[j]
          else
          begin
            if (tok <> '') and (tok = UpperCase(tok)) then
              FModel.MarkToken(tok, band);
            tok := '';
          end;
      end;
    end;
  finally
    F.Free;
  end;
  RefreshAcagViews;
end;

function TfrmMultiCsv.GetAcagState: String;
begin
  if pcMode.ActivePage = tsBand then FModel.PageIndex := 1
  else if pcMode.ActivePage = FTsAcag then FModel.PageIndex := 2
  else if pcMode.ActivePage = FTsAcagB then FModel.PageIndex := 3
  else FModel.PageIndex := 0;
  Result := FModel.StateToStr;
end;

procedure TfrmMultiCsv.SetAcagState(const S: String);
begin
  FComputed := False;
  FLoading := True;
  try
    FModel.StateFromStr(S);
    if Trim(S) = '' then   // no saved state of this contest: initial selection / filters from the layout file
    begin
      FModel.BSelArea := FLay.InitArea;
      FModel.BSelPref := FLay.InitPref;
      FModel.BOpenAreas := ',' + IntToStr(FLay.InitArea) + ',';
      FModel.WorkedOnly := FLay.WorkedOnly;
      FModel.MissingOnly := FLay.MissingOnly;
    end;
    FChkAcag.Checked := FModel.AcagOn;
    if FModel.AcagOn and not EnsureAcagItems then
    begin
      FModel.AcagOn := False;
      FChkAcag.Checked := False;
    end;
    ApplyAcagVisibility;
    if FModel.AcagOn then
    begin
      case FModel.PageIndex of
        1: pcMode.ActivePage := tsBand;
        2: pcMode.ActivePage := FTsAcag;
        3: pcMode.ActivePage := FTsAcagB;
      else
        pcMode.ActivePage := tsArea;
      end;
      RecomputeAcag;
    end
    else
      pcMode.ActivePage := tsArea;
    UpdateInfo;
  finally
    FLoading := False;
  end;
end;

procedure TfrmMultiCsv.AcagToggle(Sender: TObject);
begin
  if FLoading then
    exit;
  FComputed := False;
  FModel.AcagOn := FChkAcag.Checked;
  if FModel.AcagOn and not EnsureAcagItems then
  begin
    FModel.AcagOn := False;
    FLoading := True;
    try FChkAcag.Checked := False; finally FLoading := False; end;
  end;
  ApplyAcagVisibility;
  if FModel.AcagOn then
  begin
    pcMode.ActivePage := FTsAcag;
    if Assigned(FOnNeedData) then FOnNeedData(Self) else RecomputeAcag;
  end;
  UpdateInfo;
  AcagViewChanged(Self);
end;

procedure TfrmMultiCsv.AcagViewChanged(Sender: TObject);
begin
  UpdateInfo;
  if Assigned(FOnOptions) then FOnOptions(Self);
end;

procedure TfrmMultiCsv.PageChanged(Sender: TObject);
begin
  if FLoading then exit;
  UpdateInfo;
  if FModel.AcagOn and Assigned(FOnOptions) then FOnOptions(Self);
end;

procedure TfrmMultiCsv.FormClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  CloseAction := caHide;
end;

end.
