program custom_variant_simplistic_copy;

{$APPTYPE CONSOLE}
{$ifdef FPC}{$mode delphi}{$endif}

uses
  SysUtils, Variants;

type
  TNumberVariant = class(TCustomVariantType)
    procedure Clear(var V: TVarData); override;
    procedure Copy(var Dest: TVarData; const Source: TVarData; const Indirect: Boolean); override;
  end;

procedure TNumberVariant.Clear(var V: TVarData);
begin
  V.VType := varEmpty;
end;

procedure TNumberVariant.Copy(var Dest: TVarData; const Source: TVarData; const Indirect: Boolean);
begin
  SimplisticCopy(Dest, Source, Indirect);
end;

var
  Kind: TNumberVariant;
  Source, Dest: Variant;
  Ref: TVarData;
  Number: Int64;
begin
  Kind := TNumberVariant.Create;
  try
    TVarData(Source).VType := Kind.VarType;
    TVarData(Source).VInt64 := 78000000059;
    Dest := Source;
    If (VarType(Dest) <> Kind.VarType) or (TVarData(Dest).VInt64 <> 78000000059) then
      Halt(1);
    Kind.Copy(TVarData(Dest), TVarData(Dest), True);
    If (VarType(Dest) <> Kind.VarType) or (TVarData(Dest).VInt64 <> 78000000059) then
      Halt(2);

    FillChar(Ref, SizeOf(Ref), 0);
    Number := -123456789001;
    Ref.VType := varInt64 or varByRef;
    Ref.VPointer := @Number;
    Kind.Copy(TVarData(Dest), Ref, False);
    If (VarType(Dest) <> Ref.VType) or (TVarData(Dest).VPointer <> @Number) then
      Halt(3);
    Kind.Copy(TVarData(Dest), Ref, True);
    Number := 17;
    If (VarType(Dest) <> varInt64) or (Int64(Dest) <> -123456789001) then
      Halt(4);

    Ref.VType := varVariant or varByRef;
    Ref.VPointer := @Source;
    Kind.Copy(TVarData(Dest), Ref, True);
    If (VarType(Dest) <> Kind.VarType) or (TVarData(Dest).VInt64 <> 78000000059) then
      Halt(5);
    Ref.VType := Kind.VarType or varByRef;
    try
      Kind.Copy(TVarData(Dest), Ref, True);
      Halt(6);
    except
      on EVariantInvalidArgError do ;
    end;
    WriteLn('CUSTOM_VARIANT_COPY_OK');
  finally
    VarClear(Dest);
    VarClear(Source);
    Kind.Free;
  end;
end.
