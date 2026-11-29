program copyarray_plain_record;
{$APPTYPE CONSOLE}
{$ifdef FPC}{$mode delphi}{$endif}
{ System.CopyArray supports tkRecord. Both packed cells are unmanaged. }
type
  TCell = packed record
    Tag: Byte;
    Code: Int64;
  end;
  TRow = array[0..2] of TCell;
  TManaged = record
    Text: UnicodeString;
    Tag: Integer;
  end;
var
  Source, Dest: array[0..2] of TCell;
  Rows, CopiedRows: array[0..1] of TRow;
  A, B: array[0..1] of TManaged;
begin
  System.CopyArray(nil, nil, nil, 0);
  Source[0].Tag := 17;
  Source[0].Code := 64000000029;
  Source[1].Tag := 193;
  Source[1].Code := -53000000071;
  Dest[0].Tag := 91;
  Dest[0].Code := -7;
  Dest[1].Tag := 43;
  Dest[1].Code := 79;
  System.CopyArray(@Dest[0], @Source[0], TypeInfo(TCell), 2);
  WriteLn(Dest[0].Tag, ' ', Dest[0].Code, ' ', Dest[1].Tag, ' ', Dest[1].Code);
  If (Dest[0].Tag <> 17) or (Dest[0].Code <> 64000000029)
    or (Dest[1].Tag <> 193) or (Dest[1].Code <> -53000000071) then
    Halt(1);

  Source[2].Tag := 47;
  Dest[2].Tag := 97;
  System.CopyArray(@Dest[2], @Source[2], TypeInfo(TCell), 0);
  If Dest[2].Tag <> 97 then Halt(2);
  {$ifdef FPC}
  System.CopyArray(@Dest[1], @Dest[0], TypeInfo(TCell), 2);
  If (Dest[1].Code <> Source[0].Code) or (Dest[2].Code <> Source[1].Code) then Halt(3);
  System.CopyArray(@Dest[0], @Dest[1], TypeInfo(TCell), 2);
  If (Dest[0].Code <> Source[0].Code) or (Dest[1].Code <> Source[1].Code) then Halt(4);
  {$endif}

  Rows[0, 2].Code := 64001;
  Rows[1, 0].Code := 32769;
  System.CopyArray(@CopiedRows[0], @Rows[0], TypeInfo(TRow), 2);
  If (CopiedRows[0, 2].Code <> 64001) or (CopiedRows[1, 0].Code <> 32769) then Halt(5);

  SetLength(A[0].Text, 57);
  A[0].Text[1] := 'A';
  A[1].Tag := 91;
  B[1].Text := 'previous value';
  System.CopyArray(@B[0], @A[0], TypeInfo(TManaged), 2);
  A[0].Text := '';
  If (Length(B[0].Text) <> 57) or (B[0].Text[1] <> 'A') or (B[1].Tag <> 91) or (B[1].Text <> '') then Halt(6);
  WriteLn('COPYARRAY_RECORD_OK');
end.
