unit uHintGuard;

{ Guard against an LCL Qt6 hint window crash (Access violation).

  LCL (3.0 and main) creates the Qt widget of the hint window with the
  active modal widget as its parent. When the first hint after a start
  (or after a release) is shown while a Qt message box (ShowMessage,
  MessageDlg, Application.MessageBox = QMessageBox, also Qt file dialogs) is
  open, the message box becomes the parent; closing the box deletes the hint
  widget and frees LCL's TQtHintWindow, but THintWindow keeps the old Handle
  and the next hint crashes in TQtWSWinControl.SetText. LCL guards only its
  own modal forms (issue #36773: ShowModal/CloseModal release the hints).

  1. No hint is shown while a modal widget that is not an LCL form is open
     (the other windows cannot be used then anyway).
  2. Safety net: a hint window whose handle is no longer a valid Qt hint
     handle forgets that handle and gets a new one. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Forms, Controls;

type
  TCqrHintWindow = class(THintWindow)
  private
    procedure DropStaleHandle;
  public
    function CalcHintRect(MaxWidth: Integer; const AHint: string;
                          AData: pointer): TRect; override;
    procedure ActivateHint(ARect: TRect; const AHint: string); override;
  end;

procedure InstallHintGuard;

implementation

{$IF defined(LCLQt6) and defined(UNIX) and not defined(DARWIN)}
  {$DEFINE CQR_HINTGUARD}
{$ENDIF}

{$IFDEF CQR_HINTGUARD}
uses
  qt6, qtint, qtwidgets;
{$ENDIF}

type
  THintGuard = class
    procedure ShowHint(var HintStr: string; var CanShow: Boolean;
                       var HintInfo: THintInfo);
  end;

var
  GHintGuard : THintGuard = nil;

function ForeignModalOpen : Boolean;
{$IFDEF CQR_HINTGUARD}
var
  m : QWidgetH;
  i : Integer;
  f : TCustomForm;
{$ENDIF}
begin
  Result := False;
  {$IFDEF CQR_HINTGUARD}
  m := QApplication_activeModalWidget();
  if m = nil then
    exit;
  for i := 0 to Screen.CustomFormCount-1 do
  begin
    f := Screen.CustomForms[i];
    if f.HandleAllocated and (TQtWidget(f.Handle).Widget = m) then
      exit  //LCL modal form, LCL releases its hints itself
  end;
  Result := True
  {$ENDIF}
end;

procedure THintGuard.ShowHint(var HintStr: string; var CanShow: Boolean;
                              var HintInfo: THintInfo);
begin
  if CanShow and ForeignModalOpen then
    CanShow := False
end;

procedure TCqrHintWindow.DropStaleHandle;
begin
  {$IFDEF CQR_HINTGUARD}
  if HandleAllocated and not QtWidgetSet.IsValidHintHandle(TObject(Handle)) then
  begin
    TControlCanvas(Canvas).FreeHandle;
    Handle := 0  //the Qt widget is gone already, a new one is created when needed
  end
  {$ENDIF}
end;

function TCqrHintWindow.CalcHintRect(MaxWidth: Integer; const AHint: string;
                                     AData: pointer): TRect;
begin
  DropStaleHandle;
  Result := inherited CalcHintRect(MaxWidth, AHint, AData)
end;

procedure TCqrHintWindow.ActivateHint(ARect: TRect; const AHint: string);
begin
  DropStaleHandle;
  inherited ActivateHint(ARect, AHint)
end;

procedure InstallHintGuard;
begin
  {$IFDEF CQR_HINTGUARD}
  HintWindowClass := TCqrHintWindow;
  if GHintGuard = nil then
  begin
    GHintGuard := THintGuard.Create;
    Application.AddOnShowHintHandler(@GHintGuard.ShowHint)
  end
  {$ENDIF}
end;

finalization
  if Assigned(GHintGuard) and Assigned(Application) then
    Application.RemoveOnShowHintHandler(@GHintGuard.ShowHint);
  FreeAndNil(GHintGuard)

end.
