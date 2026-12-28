program SafeArgs;
{$mode delphi}
uses SysUtils;
function AddMix(A,B: Int64; X,Y: Double):Int64; safecall; assembler;
asm
  add x2,x0,x1
  fadd d2,d0,d1
  fcvtzs x3,d2
  add x2,x2,x3
  str x2,[x8]
end;
function Add9(A,B,C,D,E,F,G,H,I:Int64):Int64; safecall;
begin
  Result:=A+B+C+D+E+F+G+H+I;
end;
function AddGroup(const S: UnicodeString; I: Integer):UnicodeString; safecall;
begin
  Result:=S+IntToStr(I);
end;
begin
  If AddMix(40,30,1.5,3.5)<>75 then Halt(2);
  If Add9(1,2,3,4,5,6,7,8,9)<>45 then Halt(3);
  If AddGroup('log',43)<>'log43' then Halt(4);
  WriteLn('SAFEARGS_OK');
end.
