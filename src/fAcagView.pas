unit fAcagView;

{ Panels of the ACAG and ACAG-Band tabs of the multi table window.
  ACAG tab      : left = areas (Total / Worked / Missing); right = the prefectures of the
                  selected area; a click on a prefecture opens its cities / guns / ku
                  (3 groups x 2 columns), Worked only / Missing only filters.
  ACAG-Band tab : left = areas > prefectures (tree); right = rows = city / gun / ku (or
                  prefectures for an area), columns = bands, W (worked) / M (missing).
  The data and the view state live in TAcagModel (uAcagMult). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Controls, Grids, StdCtrls, ExtCtrls, Graphics, uAcagMult, uMultLayout;

type
  TRRow = record
    Kind: Integer;                 // 0 prefecture, 1 group header, 2 cells
    Pref: Integer;
    Txt: String;
    I: array[0..5] of Integer;     // item index per cell (-1 = empty)
  end;

  TLRow = record
    Kind: Integer;                 // 0 area, 1 prefecture
    Id: Integer;                   // area or prefecture number
  end;

  { TAcagView }

  TAcagView = class(TPanel)
  private
    FModel: TAcagModel;
    FBandMode: Boolean;
    FLeft: TDrawGrid;
    FSplit: TSplitter;
    FRight: TPanel;
    FHead: TPanel;
    FTitle: TLabel;
    FTot, FWkd, FMis: TLabel;
    FChkW, FChkM: TCheckBox;
    FHint: TLabel;
    FGrid: TDrawGrid;
    FLRows: array of TLRow;
    FRRows: array of TRRow;
    FOnChanged: TNotifyEvent;
    FLay: TMultLayout;
    FBusy: Boolean;
    procedure BuildLeft;
    procedure BuildRight;
    procedure BuildRightWorked;
    procedure BuildRightBand;
    procedure AddCityRows(Pref: Integer);
    procedure FillHead(const Title: String; T, W: Integer);
    procedure LeftMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure RightMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure LeftDraw(Sender: TObject; aCol, aRow: Integer; aRect: TRect; aState: TGridDrawState);
    procedure RightDraw(Sender: TObject; aCol, aRow: Integer; aRect: TRect; aState: TGridDrawState);
    procedure FilterClick(Sender: TObject);
    procedure GridResize(Sender: TObject);
    procedure Changed;
    function  ItemShown(I: Integer): Boolean;
    procedure PutText(R: TRect; const S: String; Al: TAlignment);
    function  ItemName(I: Integer): String;
  public
    constructor Create(AOwner: TComponent; AModel: TAcagModel; ABandMode: Boolean); reintroduce;
    procedure RefreshView;
    procedure ApplyLayout(const L: TMultLayout);   // colours / pane width of a layout file (uMultLayout)
    property  OnChanged: TNotifyEvent read FOnChanged write FOnChanged;
  end;

implementation

procedure TAcagView.ApplyLayout(const L: TMultLayout);
begin
  FLay := L;
  FWkd.Color := FLay.WkdBg;
  FWkd.Font.Color := FLay.WkdFg;
  FMis.Color := FLay.MisBg;
  FMis.Font.Color := FLay.MisFg;
  FLeft.Invalidate;
  FGrid.Invalidate;
end;

constructor TAcagView.Create(AOwner: TComponent; AModel: TAcagModel; ABandMode: Boolean);
begin
  inherited Create(AOwner);
  MultLayoutDefault(FLay);
  FModel := AModel;
  FBandMode := ABandMode;
  BevelOuter := bvNone;
  Align := alClient;

  FLeft := TDrawGrid.Create(Self);
  FLeft.Parent := Self;
  FLeft.Align := alLeft;
  FLeft.Width := 330;
  FLeft.FocusRectVisible := False;
  FLeft.FixedCols := 0;
  FLeft.FixedRows := 1;
  FLeft.DefaultRowHeight := 22;
  FLeft.Options := [goFixedHorzLine, goHorzLine];
  FLeft.ScrollBars := ssAutoVertical;
  FLeft.OnDrawCell := @LeftDraw;
  FLeft.OnMouseDown := @LeftMouseDown;
  if FBandMode then
  begin
    FLeft.ColCount := 2;
    FLeft.ColWidths[0] := 230;
    FLeft.ColWidths[1] := 80;
  end
  else
  begin
    FLeft.ColCount := 4;
    FLeft.ColWidths[0] := 120;
    FLeft.ColWidths[1] := 62;
    FLeft.ColWidths[2] := 62;
    FLeft.ColWidths[3] := 62;
  end;

  FSplit := TSplitter.Create(Self);
  FSplit.Parent := Self;
  FSplit.Align := alLeft;
  FSplit.Left := 335;

  FRight := TPanel.Create(Self);
  FRight.Parent := Self;
  FRight.Align := alClient;
  FRight.BevelOuter := bvNone;

  FHead := TPanel.Create(Self);
  FHead.Parent := FRight;
  FHead.Align := alTop;
  if FBandMode then FHead.Height := 30 else FHead.Height := 54;
  FHead.BevelOuter := bvNone;

  FTitle := TLabel.Create(Self);
  FTitle.Parent := FHead;
  FTitle.Left := 6;
  FTitle.Top := 7;
  FTitle.Font.Style := [fsBold];

  FTot := TLabel.Create(Self);
  FTot.Parent := FHead;
  FTot.Top := 7;
  FTot.AutoSize := True;
  FWkd := TLabel.Create(Self);
  FWkd.Parent := FHead;
  FWkd.Top := 7;
  FWkd.AutoSize := True;
  FWkd.Color := FLay.WkdBg;
  FWkd.Transparent := False;
  FWkd.Font.Color := FLay.WkdFg;
  FMis := TLabel.Create(Self);
  FMis.Parent := FHead;
  FMis.Top := 7;
  FMis.AutoSize := True;
  FMis.Color := FLay.MisBg;
  FMis.Transparent := False;

  if not FBandMode then
  begin
    FChkW := TCheckBox.Create(Self);
    FChkW.Parent := FHead;
    FChkW.Caption := 'Worked only';
    FChkW.Top := 29;
    FChkW.OnClick := @FilterClick;
    FChkM := TCheckBox.Create(Self);
    FChkM.Parent := FHead;
    FChkM.Caption := 'Missing only';
    FChkM.Top := 29;
    FChkM.OnClick := @FilterClick;
  end;

  FHint := TLabel.Create(Self);
  FHint.Parent := FRight;
  FHint.Align := alBottom;
  FHint.BorderSpacing.Around := 4;
  FHint.Font.Color := clGrayText;
  if FBandMode then
    FHint.Caption := 'W = Worked (green) / M = Missing (orange)'
  else
    FHint.Caption := 'Click a prefecture to open its cities / guns / ku';

  FGrid := TDrawGrid.Create(Self);
  FGrid.Parent := FRight;
  FGrid.Align := alClient;
  FGrid.FocusRectVisible := False;
  FGrid.FixedCols := 0;
  FGrid.FixedRows := 1;
  FGrid.DefaultRowHeight := 20;
  FGrid.Options := [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine];
  FGrid.ScrollBars := ssAutoBoth;
  FGrid.OnDrawCell := @RightDraw;
  FGrid.OnMouseDown := @RightMouseDown;
  FGrid.OnResize := @GridResize;
  if FBandMode then
    FGrid.ColCount := 1 + ACAG_BANDS
  else
    FGrid.ColCount := 6;
end;

procedure TAcagView.Changed;
begin
  if (not FBusy) and Assigned(FOnChanged) then
    FOnChanged(Self);
end;

function TAcagView.ItemName(I: Integer): String;
begin
  Result := FModel.Items[I].Name;
  if Result = '' then Result := FModel.Items[I].Roma;
end;

procedure TAcagView.PutText(R: TRect; const S: String; Al: TAlignment);
var
  x: Integer;
begin
  if S = '' then exit;
  case Al of
    taRightJustify: x := R.Right - 4 - FGrid.Canvas.TextWidth(S);
    taCenter:       x := R.Left + (R.Right - R.Left - FGrid.Canvas.TextWidth(S)) div 2;
  else
    x := R.Left + 4;
  end;
  if x < R.Left + 2 then x := R.Left + 2;
  FGrid.Canvas.TextRect(R, x, R.Top + 2, S);
end;

function TAcagView.ItemShown(I: Integer): Boolean;
begin
  if FModel.WorkedOnly then Result := FModel.IsWorked(I)
  else if FModel.MissingOnly then Result := not FModel.IsWorked(I)
  else Result := True;
end;

procedure TAcagView.RefreshView;
begin
  FBusy := True;
  try
    if FChkW <> nil then
    begin
      FChkW.Checked := FModel.WorkedOnly;
      FChkM.Checked := FModel.MissingOnly;
    end;
    BuildLeft;
    BuildRight;
  finally
    FBusy := False;
  end;
end;

procedure TAcagView.BuildLeft;
var
  a, k, p, n: Integer;
  pr: TIntArray;
begin
  SetLength(FLRows, 0);
  n := 0;
  if FBandMode then
  begin
    for k := 0 to 9 do
    begin
      a := AcagAreaOrder(k);
      SetLength(FLRows, n + 1);
      FLRows[n].Kind := 0; FLRows[n].Id := a; Inc(n);
      if AcagInSet(FModel.BOpenAreas, a) then
      begin
        pr := FModel.AreaPrefs(a);
        for p := 0 to High(pr) do
        begin
          SetLength(FLRows, n + 1);
          FLRows[n].Kind := 1; FLRows[n].Id := pr[p]; Inc(n);
        end;
      end;
    end;
  end
  else
    for k := 0 to 9 do
    begin
      SetLength(FLRows, n + 1);
      FLRows[n].Kind := 0; FLRows[n].Id := AcagAreaOrder(k); Inc(n);
    end;
  FLeft.RowCount := Length(FLRows) + 1;
  FLeft.Invalidate;
end;

procedure TAcagView.FillHead(const Title: String; T, W: Integer);
var
  x: Integer;
begin
  FTitle.Caption := Title;
  FTot.Caption := ' Total ' + IntToStr(T) + ' ';
  FWkd.Caption := ' Worked ' + IntToStr(W) + ' ';
  FMis.Caption := ' Missing ' + IntToStr(T - W) + ' ';
  FTot.Visible := T > 0; FWkd.Visible := T > 0; FMis.Visible := T > 0;
  x := FTitle.Left + FTitle.Width + 12;
  FTot.Left := x; Inc(x, FTot.Width + 6);
  FWkd.Left := x; Inc(x, FWkd.Width + 6);
  FMis.Left := x; Inc(x, FMis.Width + 12);
  if FChkW <> nil then
  begin
    FChkW.Left := 6; FChkW.Top := 29;
    FChkM.Left := FChkW.Left + FChkW.Width + 14; FChkM.Top := 29;
  end;
end;

procedure TAcagView.BuildRight;
begin
  if FBandMode then BuildRightBand else BuildRightWorked;
  FGrid.RowCount := Length(FRRows) + 1;
  GridResize(nil);
  FGrid.Invalidate;
end;

procedure TAcagView.AddCityRows(Pref: Integer);
var
  groups: array[0..2] of array of Integer;
  cnt: array[0..2] of Integer;
  pr: TIntArray;
  i, g, h, r, n, base, c, rows: Integer;
  names: array[0..2] of String;
begin
  names[0] := 'City (JCC)'; names[1] := 'Gun (JCG)'; names[2] := 'Ku (AJA)';
  pr := FModel.PrefItems(Pref);
  for g := 0 to 2 do begin SetLength(groups[g], 0); cnt[g] := 0 end;
  for i := 0 to High(pr) do
  begin
    if not ItemShown(pr[i]) then continue;
    g := Ord(FModel.Items[pr[i]].Kind);
    SetLength(groups[g], cnt[g] + 1);
    groups[g][cnt[g]] := pr[i];
    Inc(cnt[g]);
  end;
  n := Length(FRRows);
  SetLength(FRRows, n + 1);
  FRRows[n].Kind := 1; FRRows[n].Pref := Pref;
  FRRows[n].Txt := Format('%s (%d)|%s (%d)|%s (%d)', [names[0], cnt[0], names[1], cnt[1], names[2], cnt[2]]);
  Inc(n);
  rows := 0;
  for g := 0 to 2 do
  begin
    h := (cnt[g] + 1) div 2;
    if h > rows then rows := h;
  end;
  base := n;
  SetLength(FRRows, n + rows);
  for r := 0 to rows - 1 do
  begin
    FRRows[base + r].Kind := 2; FRRows[base + r].Pref := Pref;
    for c := 0 to 5 do FRRows[base + r].I[c] := -1;
  end;
  for g := 0 to 2 do
  begin
    h := (cnt[g] + 1) div 2;
    for r := 0 to rows - 1 do
      if r < h then
      begin
        FRRows[base + r].I[g * 2] := groups[g][r];                      // left column: first half
        if h + r < cnt[g] then FRRows[base + r].I[g * 2 + 1] := groups[g][h + r];  // right column: second half
      end;
  end;
end;

procedure TAcagView.BuildRightWorked;
var
  a, t, w, p, pt, pw, n: Integer;
  pr: TIntArray;
begin
  SetLength(FRRows, 0);
  a := FModel.SelArea;
  if a < 0 then
  begin
    FillHead('', 0, 0);
    FTitle.Caption := 'Select an area on the left';
    exit;
  end;
  FModel.AreaCounts(a, t, w);
  FillHead(AcagAreaName(a) + ' area', t, w);
  pr := FModel.AreaPrefs(a);
  for p := 0 to High(pr) do
  begin
    FModel.PrefCounts(pr[p], pt, pw);
    if FModel.WorkedOnly and (pw = 0) then continue;
    if FModel.MissingOnly and (pt - pw = 0) then continue;
    n := Length(FRRows);
    SetLength(FRRows, n + 1);
    FRRows[n].Kind := 0; FRRows[n].Pref := pr[p];
    if AcagInSet(FModel.OpenPrefs, pr[p]) then AddCityRows(pr[p]);
  end;
end;

procedure TAcagView.BuildRightBand;
var
  a, t, w, p, i, n, g, cnt: Integer;
  pr, items: TIntArray;
  kn: array[0..2] of String;
begin
  SetLength(FRRows, 0);
  kn[0] := 'City (JCC)'; kn[1] := 'Gun (JCG)'; kn[2] := 'Ku (AJA)';
  if FModel.BSelPref >= 1 then
  begin
    FModel.PrefCounts(FModel.BSelPref, t, w);
    FillHead(AcagAreaName(AcagPrefToArea(FModel.BSelPref)) + ' / ' + AcagPrefName(FModel.BSelPref), t, w);
    items := FModel.PrefItems(FModel.BSelPref);
    for g := 0 to 2 do
    begin
      cnt := 0;
      for i := 0 to High(items) do
        if Ord(FModel.Items[items[i]].Kind) = g then Inc(cnt);
      n := Length(FRRows);
      SetLength(FRRows, n + 1);
      FRRows[n].Kind := 1; FRRows[n].Txt := Format('%s (%d)', [kn[g], cnt]);
      for i := 0 to High(items) do
        if Ord(FModel.Items[items[i]].Kind) = g then
        begin
          n := Length(FRRows);
          SetLength(FRRows, n + 1);
          FRRows[n].Kind := 2; FRRows[n].I[0] := items[i];
        end;
    end;
  end
  else if FModel.BSelArea >= 0 then
  begin
    a := FModel.BSelArea;
    FModel.AreaCounts(a, t, w);
    FillHead(AcagAreaName(a) + ' area', t, w);
    pr := FModel.AreaPrefs(a);
    for p := 0 to High(pr) do
    begin
      n := Length(FRRows);
      SetLength(FRRows, n + 1);
      FRRows[n].Kind := 0; FRRows[n].Pref := pr[p];
    end;
  end
  else
  begin
    FillHead('', 0, 0);
    FTitle.Caption := 'Select an area or a prefecture on the left';
  end;
end;

procedure TAcagView.GridResize(Sender: TObject);
var
  w, i, cw: Integer;
begin
  w := FGrid.ClientWidth - 4;
  if FGrid.RowCount * FGrid.DefaultRowHeight > FGrid.ClientHeight then
    Dec(w, 18);
  if w < 200 then w := 200;
  if FBandMode then
  begin
    FGrid.ColWidths[0] := 110;
    cw := (w - 110) div ACAG_BANDS;
    if cw < 30 then cw := 30;
    for i := 1 to ACAG_BANDS do FGrid.ColWidths[i] := cw;
  end
  else
  begin
    cw := w div 6;
    for i := 0 to 5 do FGrid.ColWidths[i] := cw;
  end;
end;

procedure TAcagView.LeftDraw(Sender: TObject; aCol, aRow: Integer; aRect: TRect; aState: TGridDrawState);
var
  C: TCanvas;
  r: TLRow;
  t, w, a, p: Integer;
  txt: String;
  sel: Boolean;
  al: TAlignment;
begin
  C := FLeft.Canvas;
  C.Font.Style := [];
  C.Font.Color := clWindowText;
  if aRow = 0 then
  begin
    C.Brush.Color := clBtnFace;
    C.FillRect(aRect);
    C.Font.Style := [fsBold];
    case aCol of
      0: txt := 'Area / Prefecture';
    else
      txt := '';
    end;
    if FBandMode then
    begin
      if aCol = 1 then txt := 'Wkd/Tot';
    end
    else
      case aCol of
        1: txt := 'Total';
        2: txt := 'Worked';
        3: txt := 'Missing';
      end;
    if aCol = 0 then al := taLeftJustify else al := taRightJustify;
    if txt <> '' then
      if al = taRightJustify then
        C.TextRect(aRect, aRect.Right - 4 - C.TextWidth(txt), aRect.Top + 3, txt)
      else
        C.TextRect(aRect, aRect.Left + 4, aRect.Top + 3, txt);
    exit;
  end;
  r := FLRows[aRow - 1];
  if r.Kind = 0 then
  begin
    a := r.Id;
    FModel.AreaCounts(a, t, w);
    if FBandMode then sel := (FModel.BSelPref < 1) and (FModel.BSelArea = a)
    else sel := FModel.SelArea = a;
    txt := AcagAreaName(a);
    if FBandMode then
    begin
      if AcagInSet(FModel.BOpenAreas, a) then txt := #$E2#$96#$BC' ' + txt else txt := #$E2#$96#$B6' ' + txt;
    end;
  end
  else
  begin
    p := r.Id;
    FModel.PrefCounts(p, t, w);
    sel := FModel.BSelPref = p;
    txt := '      ' + #$E2#$96#$B6' ' + AcagPrefName(p);
  end;
  if sel then C.Brush.Color := FLay.SelBg else C.Brush.Color := clWindow;
  C.FillRect(aRect);
  if (aCol = 0) then
  begin
    if (r.Kind = 0) then C.Font.Style := [fsBold];
    C.TextRect(aRect, aRect.Left + 4, aRect.Top + 3, txt);
    exit;
  end;
  if FBandMode then
    txt := IntToStr(w) + '/' + IntToStr(t)
  else
    case aCol of
      1: txt := IntToStr(t);
      2: begin txt := IntToStr(w); C.Font.Color := TColor($2E7A1E); end;
      3: begin txt := IntToStr(t - w); C.Font.Color := TColor($0060C0); end;
    end;
  C.TextRect(aRect, aRect.Right - 4 - C.TextWidth(txt), aRect.Top + 3, txt);
end;

procedure TAcagView.RightDraw(Sender: TObject; aCol, aRow: Integer; aRect: TRect; aState: TGridDrawState);
var
  C: TCanvas;
  r: TRRow;
  t, w, b, g, i: Integer;
  txt, nm: String;
  parts: TStringList;
  open: Boolean;
begin
  C := FGrid.Canvas;
  C.Font.Style := [];
  C.Font.Color := clWindowText;
  if aRow = 0 then
  begin
    C.Brush.Color := clBtnFace;
    C.FillRect(aRect);
    C.Font.Style := [fsBold];
    if FBandMode then
    begin
      if aCol = 0 then PutText(aRect, 'City / Gun / Ku', taLeftJustify)
      else PutText(aRect, AcagBandLabels[aCol - 1], taCenter);
    end
    else
      case aCol of
        0: PutText(aRect, 'Prefecture', taLeftJustify);
        2: PutText(aRect, 'Total', taRightJustify);
        3: PutText(aRect, 'Worked', taRightJustify);
        4: PutText(aRect, 'Missing', taRightJustify);
      end;
    exit;
  end;
  r := FRRows[aRow - 1];
  if FBandMode then
  begin
    if r.Kind = 1 then
    begin
      C.Brush.Color := clBtnFace; C.FillRect(aRect);
      if aCol = 0 then begin C.Font.Style := [fsBold]; PutText(aRect, r.Txt, taLeftJustify) end;
      exit;
    end;
    if r.Kind = 0 then
    begin
      C.Brush.Color := clWindow; C.FillRect(aRect);
      if aCol = 0 then PutText(aRect, AcagPrefName(r.Pref), taLeftJustify)
      else
      begin
        b := FModel.PrefBandWorked(r.Pref, AcagBandNames[aCol - 1]);
        if b > 0 then C.Brush.Color := FLay.WkdBg else C.Brush.Color := FLay.MisBg;
        C.FillRect(aRect);
        if b > 0 then C.Font.Color := FLay.WkdFg else C.Font.Color := FLay.MisFg;
        PutText(aRect, IntToStr(b), taCenter);
      end;
      exit;
    end;
    // item row
    if aCol = 0 then
    begin
      C.Brush.Color := clWindow; C.FillRect(aRect);
      PutText(aRect, ItemName(r.I[0]), taLeftJustify);
    end
    else
    begin
      if FModel.IsWorkedOn(r.I[0], AcagBandNames[aCol - 1]) then
      begin C.Brush.Color := FLay.WkdBg; C.Font.Color := FLay.WkdFg; txt := 'W' end
      else begin C.Brush.Color := FLay.MisBg; C.Font.Color := FLay.MisFg; txt := 'M' end;
      C.FillRect(aRect);
      PutText(aRect, txt, taCenter);
    end;
    exit;
  end;
  // ACAG tab
  case r.Kind of
    0: begin
         FModel.PrefCounts(r.Pref, t, w);
         open := AcagInSet(FModel.OpenPrefs, r.Pref);
         C.Brush.Color := clWindow;
         if open then C.Brush.Color := FLay.SelBg;
         C.FillRect(aRect);
         case aCol of
           0: begin
                if open then nm := #$E2#$96#$BC' ' else nm := #$E2#$96#$B6' ';
                C.Font.Style := [fsBold];
                PutText(aRect, nm + AcagPrefName(r.Pref), taLeftJustify);
              end;
           2: PutText(aRect, IntToStr(t), taRightJustify);
           3: begin C.Font.Color := TColor($2E7A1E); PutText(aRect, IntToStr(w), taRightJustify) end;
           4: begin C.Font.Color := TColor($0060C0); PutText(aRect, IntToStr(t - w), taRightJustify) end;
         end;
       end;
    1: begin
         C.Brush.Color := clBtnFace; C.FillRect(aRect);
         parts := TStringList.Create;
         try
           parts.Delimiter := '|'; parts.StrictDelimiter := True;
           parts.DelimitedText := r.Txt;
           g := aCol div 2;
           if g < parts.Count then
           begin
             C.Font.Style := [fsBold];
             if aCol mod 2 = 0 then
               PutText(aRect, parts[g], taLeftJustify)
             else
             begin
               // the group title runs over both columns: draw it again, shifted by the left column
               aRect.Left := aRect.Left;
               C.TextRect(aRect, aRect.Left - FGrid.ColWidths[aCol - 1] + 4, aRect.Top + 2, parts[g]);
             end;
           end;
         finally
           parts.Free;
         end;
       end;
    2: begin
         i := r.I[aCol];
         if i < 0 then
         begin C.Brush.Color := clWindow; C.FillRect(aRect) end
         else
         begin
           if FModel.IsWorked(i) then begin C.Brush.Color := FLay.WkdBg; C.Font.Color := FLay.WkdFg end
           else begin C.Brush.Color := FLay.MisBg; C.Font.Color := FLay.MisFg end;
           C.FillRect(aRect);
           PutText(aRect, ItemName(i), taLeftJustify);
         end;
       end;
  end;
end;

procedure TAcagView.LeftMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  c, r, a: Integer;
  row: TLRow;
begin
  FLeft.MouseToCell(X, Y, c, r);
  if (r < 1) or (r > Length(FLRows)) then exit;
  row := FLRows[r - 1];
  if FBandMode then
  begin
    if row.Kind = 0 then
    begin
      a := row.Id;
      if AcagInSet(FModel.BOpenAreas, a) then
        FModel.BOpenAreas := StringReplace(FModel.BOpenAreas, ',' + IntToStr(a) + ',', ',', [])
      else
        FModel.BOpenAreas := FModel.BOpenAreas + IntToStr(a) + ',';
      FModel.BSelArea := a;
      FModel.BSelPref := -1;
    end
    else
    begin
      FModel.BSelPref := row.Id;
      FModel.BSelArea := AcagPrefToArea(row.Id);
    end;
  end
  else
  begin
    FModel.SelArea := row.Id;
    FModel.SelPref := -1;
    FModel.OpenPrefs := ',';
  end;
  RefreshView;
  Changed;
end;

procedure TAcagView.RightMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  c, r, p: Integer;
begin
  if FBandMode then exit;
  FGrid.MouseToCell(X, Y, c, r);
  if (r < 1) or (r > Length(FRRows)) then exit;
  if FRRows[r - 1].Kind <> 0 then exit;
  p := FRRows[r - 1].Pref;
  if AcagInSet(FModel.OpenPrefs, p) then
    FModel.OpenPrefs := StringReplace(FModel.OpenPrefs, ',' + IntToStr(p) + ',', ',', [])
  else
    FModel.OpenPrefs := FModel.OpenPrefs + IntToStr(p) + ',';
  FModel.SelPref := p;
  RefreshView;
  Changed;
end;

procedure TAcagView.FilterClick(Sender: TObject);
begin
  if FBusy then exit;
  if Sender = FChkW then
  begin
    FModel.WorkedOnly := FChkW.Checked;
    if FChkW.Checked then FModel.MissingOnly := False;
  end
  else
  begin
    FModel.MissingOnly := FChkM.Checked;
    if FChkM.Checked then FModel.WorkedOnly := False;
  end;
  RefreshView;
  Changed;
end;

end.
