program NestedAccess;

{$mode delphiunicode}

type
  TItem = record
    A, B: Integer;
    Name: UnicodeString;
  end;
  TGroup = record
    Header: UnicodeString;
    Items: array[2..3] of TItem;
  end;
  TGroups = array[-1..0] of TGroup;
  PGroups = ^TGroups;

var
  Global: TGroups;
  Visits: Integer;

function Index(Value: Integer): Integer; noinline;
begin
  Inc(Visits);
  Result:=Value;
end;

procedure Store(var S: UnicodeString);
begin
  S:='updated';
end;

procedure Access(I,J: Integer; const Value: UnicodeString); noinline;
var
  Local: TGroups;
  P: PGroups;
  Offset: NativeInt;
begin
  P:=@Global;
  Offset:=(I+1)*SizeOf(TGroup)+(J-2)*SizeOf(TItem)+16;
  If NativeInt(@Global[Index(I)].Items[Index(J)].Name)-NativeInt(@Global)<>Offset then Halt(1);
  If NativeInt(@Local[Index(I)].Items[Index(J)].Name)-NativeInt(@Local)<>Offset then Halt(2);
  If NativeInt(@P^[Index(I)].Items[Index(J)].Name)-NativeInt(P)<>Offset then Halt(3);
  Local[Index(I)].Items[Index(J)].Name:=Value;
  Global[Index(I)].Items[Index(J)].Name:=Local[Index(I)].Items[Index(J)].Name;
  If Global[Index(I)].Items[Index(J)].Name<>Value then Halt(4);
  Store(P^[Index(I)].Items[Index(J)].Name);
  If Local[I].Items[J].Name<>Value then Halt(5);
end;

{$push}{$Q+}{$R+}
type
  TBytes3 = packed array[0..2] of Byte;
  TSmall = packed record
    Tag: Word;
    Items: array[-2..-1] of TBytes3;
  end;
var
  Small: array[0..1] of TSmall;

procedure Checked(I,J: Integer); noinline;
var Offset: NativeInt;
begin
  Offset:=NativeInt(@Small[Index(I)].Items[Index(J)])-NativeInt(@Small);
  If Offset<>I*8+(J+2)*3+2 then Halt(6);
  Small[Index(I)].Items[Index(J)][0]:=17;
end;
{$pop}

begin
  Global[-1].Header:='header';
  Global[-1].Items[3].Name:='left';
  Global[0].Items[2].Name:='right';
  Access(-1,2,'one');
  Access(0,3,'two');
  Checked(1,-1);
  If (Visits<>36) or (Global[-1].Header<>'header') or
     (Global[-1].Items[2].Name<>'updated') or (Global[-1].Items[3].Name<>'left') or
     (Global[0].Items[2].Name<>'right') or (Global[0].Items[3].Name<>'updated') or
     (Small[1].Items[-1][0]<>17) or (Small[1].Items[-2][0]<>0) then Halt(7);
  WriteLn('NESTED_ACCESS_PASS');
end.
