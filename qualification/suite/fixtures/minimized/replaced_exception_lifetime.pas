program replaced_exception_lifetime;

{$APPTYPE CONSOLE}
{$ifdef FPC}{$mode delphi}{$endif}

uses
  SysUtils;

type
  TOperationFault = class(Exception)
    class var Released: Integer;
    destructor Destroy; override;
  end;

  TCleanupFault = class(Exception)
    class var Released: Integer;
    destructor Destroy; override;
  end;

destructor TOperationFault.Destroy;
begin
  Inc(Released);
  inherited;
end;

destructor TCleanupFault.Destroy;
begin
  Inc(Released);
  inherited;
end;

procedure RaiseFaults(Mode: Integer);
begin
  try
    If Odd(Mode) then
      raise TOperationFault.Create('operation');
  finally
    If Mode >= 2 then
      raise TCleanupFault.Create('cleanup');
  end;
end;

function Observe(Mode: Integer): Integer;
begin
  Result := 0;
  try
    RaiseFaults(Mode);
  except
    on TOperationFault do Result := 1;
    on TCleanupFault do Result := 2;
  end;
end;

const
  ExpectedCaught: array[1..3] of Integer = (1, 2, 2);
var
  Mode, Caught: Integer;
  Valid: Boolean;
  Active: TObject;
  ActiveName: string;
begin
  Valid := True;
  for Mode := Low(ExpectedCaught) to High(ExpectedCaught) do begin
    TOperationFault.Released := 0;
    TCleanupFault.Released := 0;
    Caught := Observe(Mode);
    Active := ExceptObject;
    If Active = nil then
      ActiveName := 'none'
    else
      ActiveName := Active.ClassName;
    WriteLn('mode=', Mode, ' caught=', Caught, ' operation=', TOperationFault.Released, ' cleanup=', TCleanupFault.Released,
      ' active=', ActiveName);
    If (Caught <> ExpectedCaught[Mode]) or (TOperationFault.Released <> Ord(Odd(Mode)))
      or (TCleanupFault.Released <> Ord(Mode >= 2)) or (Active <> nil) then
      Valid := False;
  end;
  If not Valid then
    Halt(1);
end.
