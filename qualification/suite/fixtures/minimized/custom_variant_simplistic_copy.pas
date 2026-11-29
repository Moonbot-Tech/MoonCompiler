program custom_variant_simplistic_copy;

{$APPTYPE CONSOLE}
{$ifdef FPC}{$mode delphi}{$endif}

{ Assignment of a scalar custom variant must copy its tag and payload.
  RAW_COPY is a control for the copy hook and variant manager. }

uses
  Variants;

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
  {$ifdef RAW_COPY}
  Dest := Source;
  {$else}
  SimplisticCopy(Dest, Source, Indirect);
  {$endif}
end;

var
  Kind: TNumberVariant;
  Source, Dest: Variant;
begin
  Kind := TNumberVariant.Create;
  try
    TVarData(Source).VType := Kind.VarType;
    TVarData(Source).VInt64 := 78000000059;
    Dest := Source;
    If (VarType(Dest) <> Kind.VarType) or (TVarData(Dest).VInt64 <> 78000000059) then
      Halt(1);
    WriteLn('CUSTOM_VARIANT_COPY_OK');
  finally
    VarClear(Dest);
    VarClear(Source);
    Kind.Free;
  end;
end.
