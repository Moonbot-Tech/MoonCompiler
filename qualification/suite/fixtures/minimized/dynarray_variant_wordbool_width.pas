program dynarray_variant_wordbool_width;

{$APPTYPE CONSOLE}
{$ifdef FPC}{$mode delphi}{$endif}

uses
  SysUtils, Variants;

type
  TFlags = array of WordBool;

var
  Flags: TFlags;
  Wire: Variant;
  First, Second, Valid: Boolean;
begin
  SetLength(Flags, 2);
  PWord(@Flags[0])^ := $0100;
  PWord(@Flags[1])^ := $0001;
  DynArrayToVariant(Wire, Pointer(Flags), TypeInfo(TFlags));
  First := Boolean(Wire[0]);
  Second := Boolean(Wire[1]);
  WriteLn('encoded=', BoolToStr(First, True), ',', BoolToStr(Second, True));
  Valid := (VarType(Wire) = (varArray or varBoolean)) and First and Second;

  Wire[0] := False;
  Wire[1] := True;
  DynArrayFromVariant(Pointer(Flags), Wire, TypeInfo(TFlags));
  WriteLn('decoded=', BoolToStr(Flags[0], True), ',', BoolToStr(Flags[1], True), ' raw0=', PWord(@Flags[0])^);
  If not Valid or Flags[0] or not Flags[1] or (PWord(@Flags[0])^ <> 0) then
    Halt(1);
end.
