program timpfuncspez38;

{$mode Delphi}

uses
  uimpfuncspez38b,
  uimpfuncspez38a;

var
  Nested: TArray<TArray<Integer>>;
  C: TCallback<Integer>;
  CByte: TCallback<Byte>;
  Other: procedure(Value: Byte; const Tags: array of Integer);
  F: TMapper<Integer>;
  S: RawByteString;
  A: TArray<Integer>;
  B: TBox<Integer>;
  N: TBox<TBox<Integer>>;
  AliasArray: TInts;
  DistinctArray: TArray<TNew>;
begin
  S:='';
  A:=nil;
  B.Value:=1;
  N.Value:=B;
  AliasArray:=nil;
  DistinctArray:=nil;
  if Test(S)<>1 then
    Halt(1);
  if Test(A)<>2 then
    Halt(2);
  if Pick(B)<>4 then
    Halt(3);
  if PickTwo(B.Value,B)<>6 then
    Halt(4);
  if Pick<Integer>(N)<>3 then
    Halt(5);
  if PickTwo<Integer,Integer>(B.Value,N)<>5 then
    Halt(6);
  if Prefer(A)<>8 then
    Halt(7);
  if Prefer(AliasArray)<>8 then
    Halt(8);
  if Prefer(DistinctArray)<>7 then
    Halt(9);
  if Prefer<Integer>(A)<>7 then
    Halt(10);
  Nested:=nil;
  C:=nil;
  CByte:=nil;
  F:=nil;
  if TDispatch.Select(Nested)<>2 then
    Halt(11);
  if TDispatch.Callback(C)<>-1 then
    Halt(12);
  if TDispatch.Callback(CByte)<>1 then
    Halt(13);
  if TDispatch.Map(F)<>2 then
    Halt(14);
  Other:=nil;
  if TDispatch.Callback(Other)<>1 then
    Halt(15);
end.
