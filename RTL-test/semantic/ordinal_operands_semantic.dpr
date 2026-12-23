program ordinal_operands_semantic;

{$IFDEF FPC}{$mode delphi}{$ELSE}{$APPTYPE CONSOLE}{$ENDIF}
{$INLINE OFF}{$Q+}{$R+}

uses
  {$IFDEF FPC}
  mormot.core.fpcx64mm,
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  {$ENDIF}
  SysUtils;

type
  TShort = string[8];
  TValues = array of UInt64;
  TRec = record
    Values: TValues;
    U: UInt64;
  end;
  TRef = ^UInt64;
  TSource = class
    U: UInt64;
    function ReadValue: UInt64;
  end;
var
  A: array[0..1] of UInt64;
  D, Other: TValues;
  G: TRec;
  P: TRef;
  Trace, Idx: Integer;
  Obj: TSource;
  Payload: string;

function TSource.ReadValue: UInt64;
begin
  Trace := Trace * 10 + 1;
  Result := U;
end;

function GetP: TRef;
begin
  Trace := Trace * 10 + 2;
  Result := P;
end;

function GetIndex: Integer;
begin
  Trace := Trace * 10 + 3;
  Result := Idx;
end;

function Fail: Integer;
begin
  Trace := Trace * 10 + 4;
  raise EArgumentException.Create('operand');
end;

function Change: Integer;
begin
  Trace := Trace * 10 + 5;
  Idx := 1;
  A[0] := 11;
  P := @A[1];
  G.U := 12;
  Obj.U := 13;
  D := Other;
  G.Values := Other;
  Result := 1;
end;

procedure Reset(K: Integer);
begin
  Trace := 0;
  Idx := K;
  A[0] := 1;
  A[1] := 14;
  G.U := 1;
  P := @A[0];
  Obj.U := 1;
  D := nil;
  SetLength(D, 2);
  D[0] := 1;
  G.Values := D;
end;

function FailText: string;
begin
  Trace := Trace * 10 + 6;
  raise EArgumentException.Create('text operand');
end;

function ShortValue: TShort;
begin
  Inc(Trace);
  Result := 'A';
end;

function Lower: Integer;
begin
  Trace := Trace * 10 + 3;
  Result := -1;
end;

procedure CheckShort(U: UInt64; K: Integer);
var
  Less: Boolean;
begin
  Trace := 0;
  Less := UInt64(U + Ord(ShortValue()[K])) < Lower;
  If Less or (Trace <> 13) then Halt(23);
end;

function ReplaceText: Integer;
begin
  Inc(Trace);
  Payload := 'C';
  Result := 72;
end;

procedure CheckText(U: UInt64; K: Integer);
begin
  { Check K first. The call can replace the string before the character load. }
  Trace := 0;
  Payload := 'A';
  If UInt64(U + Ord(Payload[K])) < ReplaceText then Halt(18);
  If Trace <> 1 then Halt(19);
  try
    If UInt64(U + Succ(Ord(Payload[K + 1]))) < ReplaceText then Halt(20);
    Halt(21);
  except
    on ERangeError do If Trace <> 1 then Halt(22);
  end;
end;

procedure CheckWrapped(U: UInt64; I: Integer);
var
  V: Int64;
begin
  Trace := 0;
  try
    V := Int64((U - I) + Succ(Fail));
    raise Exception.Create(IntToStr(V));
  except
    on EArgumentException do If Trace <> 4 then Halt(14);
  end;
  Trace := 0;
  try
    V := Int64((U - I) + Length(FailText));
    raise Exception.Create(IntToStr(V));
  except
    on EArgumentException do If Trace <> 6 then Halt(15);
  end;
end;

procedure Check(I, L: Integer);
var
  V: Int64;
begin
  Reset(0);
  If UInt64(G.U - I) < L then Halt(1);
  try
    V := Int64((Obj.ReadValue - I) + Fail);
    raise Exception.Create(IntToStr(V));
  except
    on EArgumentException do If Trace <> 14 then Halt(2);
  end;
  Reset(0);
  If Int64((G.U - I) + Change) <> 10 then Halt(3);
  Reset(0);
  If Int64((P^ - I) + Change) <> 12 then Halt(4);
  Reset(0);
  If Int64((GetP^ - I) + Change) <> 9 then Halt(5);
  If Trace <> 25 then Halt(6);
  Reset(0);
  If Int64((A[Idx] - I) + Change) <> 9 then Halt(7);
  Reset(0);
  If Int64((D[GetIndex] - I) + Change) <> 13 then Halt(8);
  If Trace <> 35 then Halt(9);
  Reset(0);
  If Int64((G.Values[GetIndex] - I) + Change) <> 13 then Halt(16);
  If Trace <> 35 then Halt(17);
  Reset(2);
  try
    V := Int64((A[GetIndex] - I) + Fail);
    raise Exception.Create(IntToStr(V));
  except
    on ERangeError do If Trace <> 3 then Halt(10);
  end;
  Reset(2);
  try
    If UInt64(D[GetIndex] - I) < L then Halt(11);
    Halt(12);
  except
    on ERangeError do If Trace <> 3 then Halt(13);
  end;
end;

begin
  Obj := TSource.Create;
  try
    SetLength(Other, 2);
    Other[0] := 15;
    Other[1] := 16;
    CheckShort(High(UInt64), 1);
    CheckText(5, 1);
    CheckWrapped(1, 3);
    Check(3, -1);
  finally
    FreeAndNil(Obj);
  end;
  WriteLn('ORDINAL_OPERANDS_PASS');
end.
