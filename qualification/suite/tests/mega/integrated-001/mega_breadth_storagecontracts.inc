{ Copying a typed range into an already initialized destination must assign
  its managed fields and preserve the neighboring ranges. }

type
  TBreadthDescriptorCell = packed record
    Tag: Byte;
    Code: Int64;
    Lease: IInterface;
    Bytes: TBytes;
    Text: UnicodeString;
  end;

procedure RunBreadthCopyArrayDescriptor;
var
  Source, Dest: array[-2..1] of TBreadthDescriptorCell;
begin
  TBreadthRetiredLease.Released := 0;
  Source[-1].Tag := $C7;
  Source[-1].Code := OpaqueI(73000000037);
  Source[-1].Lease := TBreadthRetiredLease.Create;
  Source[-1].Text := 'first' + WideChar(OpaqueI($03BB));
  SetLength(Source[-1].Bytes, 2);
  Source[-1].Bytes[0] := 51;
  Source[-1].Bytes[1] := 193;
  Source[0].Tag := $87;
  Source[0].Code := OpaqueI(-54000000071);
  Source[0].Lease := TBreadthRetiredLease.Create;
  Source[0].Text := 'second'#0'end';
  Dest[-1].Lease := TBreadthRetiredLease.Create;
  Dest[0].Lease := TBreadthRetiredLease.Create;
  Dest[-2].Text := 'leading guard';
  Dest[1].Text := 'trailing guard';
  Dest[0].Text := 'old destination';
  System.CopyArray(@Dest[0], @Source[0], TypeInfo(TBreadthDescriptorCell), Integer(OpaqueI(0)));
  Check((Dest[0].Text = 'old destination') and (TBreadthRetiredLease.Released = 0),
    'breadth-rtti-array-copy-zero-count-keeps-initialized-destination');

  System.CopyArray(@Dest[-1], @Source[-1], TypeInfo(TBreadthDescriptorCell), Integer(OpaqueI(2)));
  Check((Dest[-1].Tag = $C7) and (Dest[-1].Code = 73000000037) and (Dest[-1].Text = 'first'#$03BB),
    'breadth-rtti-array-copy-first-packed-cell');
  Check((Dest[0].Tag = $87) and (Dest[0].Code = -54000000071) and (Dest[0].Text = 'second'#0'end'),
    'breadth-rtti-array-copy-second-packed-cell');
  Check((Dest[-2].Text = 'leading guard') and (Dest[1].Text = 'trailing guard'),
    'breadth-rtti-array-copy-leaves-adjacent-cells');
  Check(TBreadthRetiredLease.Released = 2, 'breadth-rtti-array-copy-releases-overwritten-interfaces');
  Check((Length(Dest[-1].Bytes) = 2) and (Dest[-1].Bytes[1] = 193), 'breadth-rtti-array-copy-retains-dynamic-field');
  Dest[-1].Bytes[0] := 149;
  Check(Source[-1].Bytes[0] = 149, 'breadth-rtti-array-copy-shares-dynamic-field-by-assignment');

  Source[-1].Lease := nil;
  Source[0].Lease := nil;
  Source[-1].Bytes := nil;
  Check((TBreadthRetiredLease.Released = 2) and (Dest[-1].Lease <> nil) and (Dest[0].Lease <> nil)
    and (Dest[-1].Bytes[0] = 149), 'breadth-rtti-array-copy-keeps-owners-after-clearing-source');
  Dest[-1].Lease := nil;
  Dest[0].Lease := nil;
  Check(TBreadthRetiredLease.Released = 4, 'breadth-rtti-array-copy-releases-copied-owners-once');
  Mix(UInt64(Dest[0].Code));
end;

{ The counted string span includes a NUL, a BMP unit and a surrogate pair.
  A nonzero destination index exercises both capacity checks and write bounds. }

procedure RunBreadthEncodeIntoWindow;
const
  Expected: array[0..11] of Byte = ($A7, $A7, $A7, 0, $CE, $BB, $F0, $9F, $98, $83, $A7, $A7);
var
  Data: TBytes;
  Text: UnicodeString;
  Written: Integer;
  Rejected: Boolean;
begin
  Text := 'x' + WideChar(OpaqueI(0)) + #$03BB#$D83D#$DE03'y';
  SetLength(Data, Length(Expected));
  FillChar(Data[0], Length(Data), $A7);
  Written := TEncoding.UTF8.GetBytes(Text, Integer(OpaqueI(2)), Integer(OpaqueI(4)), Data, Integer(OpaqueI(3)));
  Check(Written = 7, 'breadth-utf8-buffer-returns-count-for-selected-units');
  Check(CompareMem(@Data[0], @Expected[0], Length(Expected)), 'breadth-utf8-buffer-writes-only-selected-output-window');

  Written := TEncoding.UTF8.GetBytes(Text, Length(Text) + 1, Integer(OpaqueI(0)), Data, Length(Data));
  Check((Written = 0) and CompareMem(@Data[0], @Expected[0], Length(Expected)),
    'breadth-utf8-buffer-empty-span-at-end-keeps-destination');
  Rejected := False;
  try
    TEncoding.UTF8.GetBytes(Text, Integer(OpaqueI(2)), Integer(OpaqueI(4)), Data, Integer(OpaqueI(6)));
  except
    on EEncodingError do Rejected := True;
  end;
  Check(Rejected, 'breadth-utf8-buffer-rejects-insufficient-tail-capacity');
  Check(CompareMem(@Data[0], @Expected[0], Length(Expected)), 'breadth-utf8-buffer-rejects-before-changing-destination');
  Mix(UInt64(Data[9]));
end;

{ Typed and untyped @ select different overloads for the same packed field. }

function BreadthAddressPick(Address: Pointer): Int64; overload;
begin
  Result := -PInt64(Address)^;
end;

function BreadthAddressPick(Address: PInt64): Int64; overload;
begin
  Result := Address^;
end;

type
  TBreadthAddressPacket = packed record
    Tag: Byte;
    Data: Int64;
  end;

{$T+}
function BreadthTypedFieldAddress(var Packet: TBreadthAddressPacket): Int64;
begin
  Result := BreadthAddressPick(@Packet.Data) + Packet.Tag;
end;
{$T-}

function BreadthUntypedFieldAddress(var Packet: TBreadthAddressPacket): Int64;
begin
  Result := BreadthAddressPick(@Packet.Data) + Packet.Tag;
end;

procedure RunBreadthAddressOverloads;
var
  Packet: TBreadthAddressPacket;
  Actual: Int64;
begin
  Packet.Tag := Byte(OpaqueI(43));
  Packet.Data := OpaqueI(64000000029);
  Check(BreadthTypedFieldAddress(Packet) = 64000000072, 'breadth-typed-address-prefers-exact-pointer-overload');
  Actual := BreadthUntypedFieldAddress(Packet);
  Check(Actual = -63999999986, 'breadth-untyped-address-prefers-untyped-pointer-overload');
  Mix(UInt64(Actual));
end;

procedure RunBreadthDescriptorAndBufferForms;
begin
  RunBreadthCopyArrayDescriptor;
  RunBreadthEncodeIntoWindow;
  RunBreadthAddressOverloads;
end;
