program CheckAtomic;
{$mode delphi}
var
  Calls, Target, Operand, Returned: LongInt;
  Succeeded: Boolean;
  P: Pointer;
function Next: LongInt; noinline;
begin
  Inc(Calls);
  Result:=Calls+1;
end;
begin
  Target:=11;
  Operand:=7;
  Returned:=AtomicIncrement(Target,AtomicIncrement(Operand,2));
  WriteLn('nested ',Target,' ',Operand,' ',Returned);
  If (Target<>20) or (Operand<>9) or (Returned<>20) then Halt(1);
  Returned:=AtomicIncrement(Target,Target);
  If (Target<>40) or (Returned<>40) then Halt(2);
  Calls:=0;
  Returned:=AtomicDecrement(Target,Next);
  If (Target<>38) or (Returned<>38) or (Calls<>1) then Halt(3);
  Calls:=0;
  Target:=2;
  Returned:=AtomicCmpExchange(Target,7,Next,Succeeded);
  If (Target<>7) or (Returned<>2) or (Calls<>1) or not Succeeded then Halt(4);
  Returned:=AtomicCmpExchange(Target,8,Next,Succeeded);
  If (Target<>7) or (Returned<>7) or (Calls<>2) or Succeeded then Halt(5);
  P:=@Calls;
  If (AtomicCmpExchange(P,@Target,P,Succeeded)<>@Calls) or (P<>@Target) or not Succeeded then Halt(6);
  WriteLn('ATOMIC_OK');
end.
