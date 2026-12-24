program tdelphimixeduint641;

{$ifdef FPC}
  {$mode delphi}
{$endif}

uses
  math;

const
  untypedone=1;
  typedintegerone:integer=1;
  typedint64one:int64=1;

var
  i: integer;
  s: int64;
  u, z: uint64;
  p: nativeuint;

function kind(value: integer): byte; overload;
  begin
    result:=3;
end;

function kind(value: cardinal): byte; overload;
  begin
    result:=4;
end;

function kind(value: int64): byte; overload;
  begin
    result:=1;
  end;

function kind(value: uint64): byte; overload;
  begin
    result:=2;
  end;

function pairkind(a,b:int64):byte;overload;
  begin
    result:=1;
  end;

function pairkind(a,b:uint64):byte;overload;
  begin
    result:=2;
  end;

function pairkindreverse(a,b:uint64):byte;overload;
  begin
    result:=2;
  end;

function pairkindreverse(a,b:int64):byte;overload;
  begin
    result:=1;
  end;

function crosskind(a,b:uint64; c,d:int64):byte;overload;
  begin
    result:=1;
  end;

function crosskind(a,b:int64; c,d:uint64):byte;overload;
  begin
    result:=2;
  end;

function swapped(a:uint64; b:int64):byte;overload;
  begin
    result:=1;
  end;

function swapped(a:int64; b:uint64):byte;overload;
  begin
    result:=2;
  end;

function unsignedwidth(a:cardinal):byte;overload;
  begin
    result:=4;
  end;

function unsignedwidth(a:uint64):byte;overload;
  begin
    result:=8;
  end;

type
  TTick=type uint64;
  TDelta=type int64;

function tag(a:int64; b:cardinal):byte;overload;
  begin
    result:=1;
  end;

function tag(a:int64; b:TTick):byte;overload;
  begin
    result:=2;
  end;

function narrow(a:int64; b:integer):uint64;overload;
  begin
    result:=uint64(b);
  end;

function narrow(a:cardinal; b:uint64):uint64;overload;
  begin
    result:=b;
  end;

{$ifdef FPC}{$push}{$q-}{$r-}{$endif}
procedure checkdistance(a,b:uint64; c:cardinal; d:TDelta);
  begin
    if max(abs(a-b),uint64(100))<>140 then
      halt(49);
    if min(low(uint64),abs(a-b))<>0 then
      halt(50);
    if unsignedwidth(abs(c))<>8 then
      halt(51);
    if unsignedwidth(c)<>4 then
      halt(52);
    if tag(abs(uint64(1)),d)<>2 then
      halt(63);
  end;

{$ifdef FPC}{$r+}{$q+}{$endif}
procedure checktick(a:TTick; x:uint64; divisor:integer);
  begin
    if max(abs(uint64(1)),a)<>high(uint64) then
      halt(59);
    if min(abs(uint64(1)),a)<>1 then
      halt(60);
    if narrow(uint64(1),int64(x div divisor))<>uint64(high(int64)) then
      halt(61);
    if narrow(abs(uint64(1)),x)<>high(uint64) then
      halt(62);
  end;
{$ifdef FPC}{$pop}{$endif}

begin
  s:=-1;
  i:=1;
  u:=2;
  z:=0;
  if kind(s+u)<>1 then
    halt(1);
  if kind(s div u)<>1 then
    halt(2);
  if uint64(s div u)<>high(int64) then
    halt(3);
  if not (s<u) then
    halt(4);
  if not ((u<>0) and (z=0)) then
    halt(5);
  u:=41;
  if kind(u+1)<>2 then
    halt(6);
  if kind(1+u)<>2 then
    halt(7);
  if kind(u-1)<>2 then
    halt(8);
  if kind(u*2)<>2 then
    halt(9);
  if kind(u or 1)<>2 then
    halt(10);
  if kind(u xor 1)<>2 then
    halt(11);
  if kind(u and 1)<>2 then
    halt(12);
  if kind(u div 2)<>2 then
    halt(13);
  if kind(u mod 2)<>2 then
    halt(14);
  if kind(u+untypedone)<>2 then
    halt(15);
  if kind(u+typedintegerone)<>1 then
    halt(16);
  if kind(u+typedint64one)<>1 then
    halt(17);
  if kind(u+i)<>1 then
    halt(18);
  if kind(u+int64(1))<>1 then
    halt(19);
  if kind(u+2147483647)<>2 then
    halt(20);
  if kind(u+2147483648)<>2 then
    halt(21);
  if kind(u+4294967295)<>2 then
    halt(22);
  if kind(u+4294967296)<>1 then
    halt(23);
  if max(u,u+1)<>42 then
    halt(24);
  if pairkind(u,u+typedintegerone)<>2 then
    halt(25);
  if pairkind(u+i,u)<>2 then
    halt(26);
  if pairkind(u,u mod 4294967296)<>2 then
    halt(27);
  if pairkindreverse(u,u+typedintegerone)<>2 then
    halt(28);
  if pairkind(u,u*i)<>2 then
    halt(30);
  if pairkindreverse(u-i,u)<>2 then
    halt(31);
  if pairkind(u,u xor i)<>2 then
    halt(32);
  if pairkind(u+i,u+i)<>1 then
    halt(33);
  if pairkind(s,u+i)<>1 then
    halt(34);
  if pairkind(u,(u+i) shl 1)<>2 then
    halt(35);
  if pairkindreverse((u+i) shr 1,u)<>2 then
    halt(36);
  if pairkind(u,not (u+i))<>2 then
    halt(37);
  if pairkind(u,(u div i) shl 1)<>2 then
    halt(38);
  if max(u,(u+i) shr 1)<>41 then
    halt(39);
  if min(u,(u+i) shl 58)<>41 then
    halt(40);
  if max(u,not (u+i))<>high(uint64)-42 then
    halt(41);
  if max(low(uint64),not (u+i))<>0 then
    halt(42);
  if min(not (u+i),low(uint64))<>-43 then
    halt(43);
  if pairkind(uint64(0),not (u+i))<>2 then
    halt(44);
  if pairkindreverse(not (u+i),high(uint64) shr 63)<>1 then
    halt(45);
  if crosskind(u,u+i,(u+i) shl 1,uint64(0))<>1 then
    halt(46);
  if swapped(int64(u div i),(u+i) shl 1)<>2 then
    halt(47);
  if swapped(s,(u+i) shr 1)<>2 then
    halt(48);
  checkdistance(100,240,3,-1);
  checktick(high(TTick),high(uint64),2);
  if pairkind(uint64(0),int64(u div i))<>1 then
    halt(53);
  if pairkindreverse(abs(uint64(1)),u)<>2 then
    halt(54);
  if pairkind(abs(uint64(1)),uint64(0))<>2 then
    halt(55);
  if pairkindreverse(abs(uint64(1)),low(uint64))<>1 then
    halt(56);
  if pairkind(int64(0),high(uint64))<>2 then
    halt(57);
  if pairkind(low(int64),uint64(0))<>1 then
    halt(58);
  p:=65536;
  if (p<65536) or (p>1114111) then
    halt(29);
end.
