program postindex_semantic;

{$mode delphi}
{$pointermath on}
{$inline off}

type
  TPair = record
    A, B: UInt64;
  end;
  PPair = ^TPair;

function ReadUp(P: PByte; out B: Byte): PByte;
begin
  B := P^;
  Inc(P, 4096);
  Result := P;
end;

function ReadDown(P: PByte; out B: Byte): PByte;
begin
  B := P^;
  Dec(P, 8192);
  Result := P;
end;

function WriteUp(P: PByte; B: Byte): PByte;
begin
  P^ := B;
  Inc(P, 12288);
  Result := P;
end;

function WriteDown(P: PByte; B: Byte): PByte;
begin
  P^ := B;
  Dec(P, 4096);
  Result := P;
end;

function WriteShort(P: PByte; B: Byte): PByte;
begin
  P^ := B;
  Dec(P, 16);
  Result := P;
end;

function CopyPair(S, D: PPair; Count: LongInt): UInt64;
var
  I: LongInt;
begin
  for I := 1 to Count do
  begin
    D^ := S^;
    Inc(S, 256);
    Dec(D, 512);
  end;
  Result := S^.A + D^.B;
end;

function StackPage(Count: LongInt): UInt64;
var
  Data: array[0..4095] of Byte;
  I: LongInt;
begin
  for I := 1 to Count do
    FillChar(Data, SizeOf(Data), I);
  Result := Data[0] + (UInt64(Data[High(Data)]) shl 8);
end;

var
  Buffer: array[0..4096] of TPair;
  P: PByte;
  B: Byte;
begin
  P := @Buffer[1024];
  P^ := 37;
  If (ReadUp(P, B) <> P + 4096) or (B <> 37) then
    Halt(1);
  If (ReadDown(P, B) <> P - 8192) or (B <> 37) then
    Halt(2);
  If (WriteUp(P, 84) <> P + 12288) or (P^ <> 84) then
    Halt(3);
  If (WriteDown(P, 29) <> P - 4096) or (P^ <> 29) then
    Halt(4);
  If (WriteShort(P, 42) <> P - 16) or (P^ <> 42) then
    Halt(5);
  Buffer[0].A := 101;
  Buffer[0].B := 102;
  Buffer[256].A := 201;
  Buffer[256].B := 202;
  Buffer[512].A := 301;
  Buffer[3072].B := 302;
  If (CopyPair(@Buffer[0], @Buffer[4096], 2) <> 603) or
     (Buffer[4096].A <> 101) or (Buffer[4096].B <> 102) or
     (Buffer[3584].A <> 201) or (Buffer[3584].B <> 202) then
    Halt(6);
  If StackPage(255) <> 65535 then
    Halt(7);
  WriteLn('POSTINDEX_SEMANTIC_PASS');
end.
