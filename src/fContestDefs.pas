unit fContestDefs;

{ "Contest definitions" dialog: folder, number of files read / valid, the list of problems (file, line, reason) and
  the buttons Reload / Open folder / Open definition editor. No editing here: the browser tool
  contest-def-editor.html does that. The form is built in code (no .lfm). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, uContestRule;

type
  TfrmContestDefs = class(TForm)
  private
    FMgr: TContestRuleManager;
    FInfo: TLabel;
    FList: TMemo;
    procedure FillInfo;
    procedure DoReload(Sender: TObject);
    procedure DoFolder(Sender: TObject);
    procedure DoEditor(Sender: TObject);
    procedure DoLayoutEditor(Sender: TObject);
    procedure OpenTool(const AName: String);
  public
    constructor CreateDlg(AOwner: TComponent; AMgr: TContestRuleManager);
  end;

procedure ShowContestDefs(AMgr: TContestRuleManager);

implementation

uses
  dData, dUtils, uContestRuleDefaults;

var
  GDlg: TfrmContestDefs = nil;

procedure ShowContestDefs(AMgr: TContestRuleManager);
begin
  if GDlg = nil then
    GDlg := TfrmContestDefs.CreateDlg(Application, AMgr);
  GDlg.FillInfo;
  GDlg.Show;
  GDlg.BringToFront;
end;

constructor TfrmContestDefs.CreateDlg(AOwner: TComponent; AMgr: TContestRuleManager);
var
  pnl: TPanel;
  b: TButton;
  procedure AddBtn(const Cap: String; Ev: TNotifyEvent; W: Integer);
  begin
    b := TButton.Create(Self);
    b.Parent := pnl;
    b.Caption := Cap;
    b.Width := W;
    b.Align := alLeft;
    b.BorderSpacing.Around := 4;
    b.OnClick := Ev;
  end;
begin
  inherited CreateNew(AOwner);
  FMgr := AMgr;
  Caption := 'Contest definitions';
  Position := poScreenCenter;
  Width := 640;
  Height := 420;
  FInfo := TLabel.Create(Self);
  FInfo.Parent := Self;
  FInfo.Align := alTop;
  FInfo.BorderSpacing.Around := 8;
  FInfo.WordWrap := True;
  pnl := TPanel.Create(Self);
  pnl.Parent := Self;
  pnl.Align := alBottom;
  pnl.Height := 40;
  pnl.BevelOuter := bvNone;
  AddBtn('Layout editor', @DoLayoutEditor, 130);
  AddBtn('Definition editor', @DoEditor, 150);
  AddBtn('Open folder', @DoFolder, 110);
  AddBtn('Reload', @DoReload, 90);
  FList := TMemo.Create(Self);
  FList.Parent := Self;
  FList.Align := alClient;
  FList.ReadOnly := True;
  FList.ScrollBars := ssAutoBoth;
  FList.BorderSpacing.Around := 8;
  FillInfo;
end;

procedure TfrmContestDefs.FillInfo;
var
  i: Integer;
begin
  FInfo.Caption := 'Folder: ' + FMgr.Dir + LineEnding +
    'Files read: ' + IntToStr(FMgr.Count) + '   valid: ' + IntToStr(FMgr.ValidCount) +
    '   problems: ' + IntToStr(FMgr.ProblemCount) + LineEnding +
    'Changed files are read again within a few seconds.';
  FList.Lines.BeginUpdate;
  try
    FList.Clear;
    for i := 0 to FMgr.Count - 1 do
      if FMgr.Rules[i].Valid then
        FList.Lines.Add('OK   ' + ExtractFileName(FMgr.Rules[i].FileName) + '  =  ' + FMgr.Rules[i].Name +
          '  (match: ' + FMgr.Rules[i].MatchStr + ')');
    for i := 0 to FMgr.ProblemCount - 1 do
      FList.Lines.Add('ERR  ' + FMgr.ProblemText(i));
  finally
    FList.Lines.EndUpdate;
  end;
end;

procedure TfrmContestDefs.DoReload(Sender: TObject);
begin
  FMgr.Reload;
  FillInfo;
end;

procedure TfrmContestDefs.DoFolder(Sender: TObject);
begin
  dmUtils.OpenInApp(ExcludeTrailingPathDelimiter(FMgr.Dir));
end;

// the browser tools are written to <config dir>/tools/ (always the version of this program) and opened
procedure TfrmContestDefs.OpenTool(const AName: String);
var
  i: Integer;
  d, fn: String;
  S: TStringList;
begin
  d := dmData.HomeDir + 'tools' + PathDelim;
  ForceDirectories(d);
  for i := 0 to CR_TOOL_COUNT - 1 do
    if CRToolName(i) = AName then
    begin
      fn := d + AName;
      S := TStringList.Create;
      try
        S.Text := CRToolText(i);
        S.SaveToFile(fn);
      finally
        S.Free;
      end;
      dmUtils.OpenInApp(fn);
      exit;
    end;
  Application.MessageBox(PChar(AName + ' is not part of this build.'), 'Contest definitions', 0);
end;

procedure TfrmContestDefs.DoEditor(Sender: TObject);
begin
  OpenTool('contest-def-editor.html');
end;

procedure TfrmContestDefs.DoLayoutEditor(Sender: TObject);
begin
  OpenTool('multi-layout-editor.html');
end;

end.
