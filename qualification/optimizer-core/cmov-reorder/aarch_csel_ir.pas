program aarch_csel_ir;
{$mode objfpc}
uses cclasses, procinfo, cgbase, cgutils, globtype, globals, cpubase, cpuinfo,
  aasmbase, aasmtai, aasmcpu, aasmdata, aoptobj, aoptcpu;
type
  TProbeProc = class(tprocinfo)
    constructor Create(ParentInfo: tprocinfo); override;
  end;
  TProbe = class(TCpuAsmOptimizer)
    function Run(var P: tai): Boolean;
    function RunShift(var P: tai): Boolean;
  end;
var BeforeHeap,AfterHeap:THeapStatus; I:LongInt;
constructor TProbeProc.Create(ParentInfo: tprocinfo);
begin
  framepointer:=NR_FRAME_POINTER_REG;
end;
function TProbe.Run(var P: tai): Boolean;
begin
  Result:=PeepHoleOptPass2Cpu(P);
end;
function TProbe.RunShift(var P: tai): Boolean;
begin
  Result:=PeepHoleOptPass1Cpu(P);
end;
procedure CheckShift(Op: TAsmOp; ShiftFirst, ShouldFold: Boolean);
var L:TAsmList; O:TProbe; P:tai; Shift,Use:taicpu;
begin
  L:=TAsmList.Create;
  Shift:=taicpu.op_reg_reg_const(A_LSL,NR_X10,NR_X0,1);
  L.Concat(Shift);
  if ShiftFirst then
    Use:=taicpu.op_reg_reg_reg(Op,NR_X2,NR_X10,NR_X1)
  else
    Use:=taicpu.op_reg_reg_reg(Op,NR_X2,NR_X1,NR_X10);
  L.Concat(Use);
  L.Concat(tai_regalloc.DeAlloc(NR_X10,nil));
  O:=TProbe.Create(L);
  P:=Shift;
  if O.RunShift(P)<>ShouldFold then Halt(7);
  O.Free;
  L.Free;
end;
procedure CheckCase(FirstDuplicate,SecondRead: Boolean);
var L:TAsmList; O:TProbe; P:tai; A,B,J0,J1,J2:taicpu;
    L1,M,N:TAsmLabel; Symbols:TFPHashObjectList;
begin
  L:=TAsmList.Create;
  Symbols:=TFPHashObjectList.Create(True);
  L1:=TAsmLabel.CreateLocal(Symbols,1,alt_jump);
  M:=TAsmLabel.CreateLocal(Symbols,2,alt_jump);
  N:=TAsmLabel.CreateLocal(Symbols,3,alt_jump);
  L.Concat(taicpu.op_reg_reg(A_CMP,NR_X3,NR_X4));
  J0:=taicpu.op_cond_sym(A_B,C_NE,L1);
  J0.is_jmp:=True;
  L.Concat(J0);
  A:=taicpu.op_reg_reg(A_MOV,NR_X0,NR_X1);
  L.Concat(A);
  If FirstDuplicate then begin
    L.Concat(taicpu.op_reg_reg(A_MOV,NR_X8,NR_X0));
    B:=taicpu.op_reg_reg(A_MOV,NR_X0,NR_X2);
    L.Concat(B);
  end;
  J1:=taicpu.op_sym(A_B,M);
  J1.is_jmp:=True;
  L.Concat(J1);
  L.Concat(tai_label.Create(L1));
  If SecondRead or FirstDuplicate then begin
    L.Concat(taicpu.op_reg_reg(A_MOV,NR_X5,NR_X0));
  end;
  If not FirstDuplicate then begin
    B:=taicpu.op_reg_reg(A_MOV,NR_X0,NR_X2);
    L.Concat(B);
  end;
  J2:=taicpu.op_sym(A_B,N);
  J2.is_jmp:=True;
  L.Concat(J2);
  L.Concat(tai_label.Create(N));
  L.Concat(tai_label.Create(M));
  O:=TProbe.Create(L);
  P:=J0;
  If not O.Run(P) then Halt(1);
  If FirstDuplicate or SecondRead then begin
    If A.opcode<>A_CSEL then Halt(2);
  end else If A.opcode<>A_MOV then Halt(3);
  If FirstDuplicate and (B.opcode<>A_CSEL) then Halt(4);
  If (J1.opcode<>A_B) or ((not FirstDuplicate) and (B.opcode<>A_MOV)) then Halt(5);
  O.Free;
  L.Free;
  Symbols.Free;
end;
begin
  current_procinfo:=TProbeProc.Create(nil);
  current_settings.cputype:=cpu_armv8a;
  current_settings.optimizerswitches:=[cs_opt_level3,cs_opt_peephole];
  CheckCase(True,False);
  CheckCase(False,True);
  CheckCase(False,False);
  CheckShift(A_BIC,True,False);
  CheckShift(A_ORN,True,False);
  CheckShift(A_BIC,False,True);
  CheckShift(A_AND,True,True);
  CheckShift(A_EON,True,True);
  BeforeHeap:=GetHeapStatus;
  for I:=1 to 1024 do CheckCase(False,False);
  AfterHeap:=GetHeapStatus;
  If AfterHeap.TotalAllocated>BeforeHeap.TotalAllocated+32768 then Halt(6);
  Writeln('AARCH_CSEL_IR_PASS');
end.
