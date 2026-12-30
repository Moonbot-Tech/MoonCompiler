program prefill_width;
{$mode delphi}

function BothConst(Mode: Boolean): LongWord; noinline;
var Stub, Opt: LongWord;
begin
  if Mode then begin
    Stub:=132;
    Opt:=240;
  end else begin
    Stub:=2048;
    Opt:=28;
  end;
  Result:=Stub+20+Opt;
end;

begin
  if BothConst(True)<>392 then Halt(1);
  if BothConst(False)<>2096 then Halt(2);
  Writeln('PREFILL_PASS');
end.
