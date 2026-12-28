program QuoteNumbers;
{$mode delphiunicode}

uses
  mormot.core.base, mormot.core.variants;

var
  Packet: RawUtf8;
  P: PUtf8Char;
  Err: Integer;
  Id: Int64;
  Price: Double;
  V: TVarData;
begin
  Packet := '9007199254740993,12.125",-0.5]';
  P := Pointer(Packet);
  Id := GetNextInt64(P, Err, NUMBER_ENDING_JSON);
  If (Err <> 0) or (Id <> 9007199254740993) or (P^ <> ',') then Halt(1);
  Inc(P);
  Price := GetNextExtended(P, Err, Ord('"'));
  If (Err <> 0) or (Price <> 12.125) or (P^ <> '"') then Halt(2);
  Inc(P, 2);
  P := GetNumericVariantFromJson(P, V, True);
  If (P = nil) or (P^ <> ']') or (V.VType <> varDouble) or (V.VDouble <> -0.5) then Halt(3);

  Packet := '09,22';
  P := Pointer(Packet);
  Id := GetNextInt64(P, Err, NUMBER_ENDING_JSON);
  If Err = 0 then Halt(4);
  P := Pointer(Packet);
  Price := GetNextExtended(P, Err, NUMBER_ENDING_JSON);
  If Err = 0 then Halt(5);

  Packet := '1.25e-2,';
  P := Pointer(Packet);
  Price := GetNextExtended(P, Err, NUMBER_ENDING_JSON);
  If (Err <> 0) or (PUInt64(@Price)^ <> $3F8999999999999A) or (P^ <> ',') then Halt(6);
  If GetNumericVariantFromJson(Pointer(Packet), V, False) <> nil then Halt(7);
  WriteLn('QUOTE_NUMBERS_PASS');
end.
