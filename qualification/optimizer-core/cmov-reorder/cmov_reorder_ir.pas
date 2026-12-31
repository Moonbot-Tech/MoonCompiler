program cmov_reorder_ir;
{$mode objfpc}
uses cclasses, procinfo, cgbase, cgutils, globtype, globals, cpubase, aasmbase, aasmtai,
  aasmcpu, aasmdata, aoptobj, aoptcpu, cpuinfo;
type
  TProbeProc = class(tprocinfo)
    constructor Create(ParentInfo: tprocinfo); override;
  end;
  TProbe = class(TCpuAsmOptimizer)
    function Run1(var P: tai): Boolean;
    function Run2(var P: tai): Boolean;
    function RunWidth(P, Skipped: tai): Boolean;
    function RunOpposed(var P, First: tai): Boolean;
    function RunJcc(var P: tai): Boolean;
  end;
var Failures: Integer;
constructor TProbeProc.Create(ParentInfo: tprocinfo);
begin
  framepointer:=NR_FRAME_POINTER_REG;
end;
function TProbe.Run1(var P: tai): Boolean;
begin
  Result:=OptPass1CMOVcc(P);
end;
function TProbe.Run2(var P: tai): Boolean;
begin
  Result:=OptPass2CMOVcc(P);
end;
function TProbe.RunJcc(var P: tai): Boolean;
begin
  Result:=OptPass2Jcc(P);
end;
function TProbe.RunOpposed(var P, First: tai): Boolean;
begin
  Result:=TryCmpCMovOpts(P, First);
end;
function TProbe.RunWidth(P, Skipped: tai): Boolean;
begin
  Result:=CanDrop32BitZeroExtend(P,NR_RAX,Skipped);
end;
procedure Check(Ok: Boolean; const Name: string);
begin
  If not Ok then begin
    WriteLn('FAIL: ',Name);
    Inc(Failures);
  end;
end;
procedure Pass1(WithReport, StoreReport: Boolean);
var L:TAsmList; O:TProbe; P:tai; CMov,Report,CopyBack:taicpu; Ref:treference;
begin
  L:=TAsmList.Create;
  CMov:=taicpu.op_reg_reg(A_CMOVcc,S_L,NR_EAX,NR_EBX);
  CMov.SetCondition(C_E);
  L.Concat(CMov);
  If WithReport then begin
    If StoreReport then begin
      reference_reset(Ref,4,[]);
      Ref.base:=NR_RDX;
      Report:=taicpu.op_reg_ref(A_MOV,S_L,NR_EAX,Ref);
    end else Report:=taicpu.op_reg_reg(A_MOV,S_L,NR_EAX,NR_ECX);
    L.Concat(Report);
  end;
  CopyBack:=taicpu.op_reg_reg(A_MOV,S_L,NR_EBX,NR_EAX);
  L.Concat(CopyBack);
  L.Concat(tai_regalloc.DeAlloc(NR_EBX,nil));
  O:=TProbe.Create(L);
  P:=CMov;
  O.Run1(P);
  If WithReport then begin
    Check(CMov.oper[0]^.reg=NR_EAX,'pass1 source kept');
    Check(CMov.condition=C_E,'pass1 condition kept');
    Check(Report.opcode=A_MOV,'pass1 intermediate read kept');
    Check(CopyBack.opcode=A_MOV,'pass1 copy kept');
  end else begin
    Check(CMov.oper[0]^.reg=NR_EBX,'pass1 control source swapped');
    Check(CMov.condition=C_NE,'pass1 control condition inverted');
  end;
  O.Free;
  L.Free;
end;
procedure Pass2(WithReport, StoreReport: Boolean);
var L:TAsmList; O:TProbe; P:tai; CMov,Report,Jump,Overwrite:taicpu;
    Target:TAsmLabel; Symbols:TFPHashObjectList; Ref:treference;
begin
  L:=TAsmList.Create;
  Symbols:=TFPHashObjectList.Create(true);
  CMov:=taicpu.op_reg_reg(A_CMOVcc,S_L,NR_EAX,NR_EBX);
  CMov.SetCondition(C_E);
  L.Concat(CMov);
  If WithReport then begin
    If StoreReport then begin
      reference_reset(Ref,4,[]);
      Ref.base:=NR_RBX;
      Report:=taicpu.op_reg_ref(A_MOV,S_L,NR_ESI,Ref);
    end else Report:=taicpu.op_reg_reg(A_MOV,S_L,NR_EBX,NR_ECX);
    L.Concat(Report);
  end;
  Target:=TAsmLabel.CreateLocal(Symbols,1,alt_jump);
  Jump:=taicpu.op_cond_sym(A_Jcc,C_E,S_NO,Target);
  Jump.is_jmp:=true;
  L.Concat(Jump);
  Overwrite:=taicpu.op_const_reg(A_MOV,S_L,11,NR_EBX);
  L.Concat(Overwrite);
  L.Concat(tai_label.Create(Target));
  L.Concat(tai_regalloc.DeAlloc(NR_EBX,nil));
  O:=TProbe.Create(L);
  P:=CMov;
  O.Run2(P);
  If WithReport then begin
    Check(CMov.opcode=A_CMOVcc,'pass2 conditional kept');
    Check(Report.opcode=A_MOV,'pass2 report kept');
  end else Check(CMov.opcode=A_MOV,'pass2 control becomes MOV');
  O.Free;
  L.Free;
  Symbols.Free;
end;
procedure DifferentExits;
var L:TAsmList; O:TProbe; P:tai; A,CopyA,B,ElseCopy,J0,J1,J2:taicpu;
    L1,M,N:TAsmLabel; Symbols:TFPHashObjectList;
begin
  L:=TAsmList.Create;
  Symbols:=TFPHashObjectList.Create(True);
  L1:=TAsmLabel.CreateLocal(Symbols,1,alt_jump);
  M:=TAsmLabel.CreateLocal(Symbols,2,alt_jump);
  N:=TAsmLabel.CreateLocal(Symbols,3,alt_jump);
  L.Concat(taicpu.op_reg_reg(A_TEST,S_B,NR_CL,NR_CL));
  J0:=taicpu.op_cond_sym(A_Jcc,C_NE,S_NO,L1);
  J0.is_jmp:=True;
  L.Concat(J0);
  A:=taicpu.op_reg_reg(A_MOV,S_Q,NR_RDI,NR_RAX);
  CopyA:=taicpu.op_reg_reg(A_MOV,S_Q,NR_RAX,NR_R8);
  B:=taicpu.op_reg_reg(A_MOV,S_Q,NR_RSI,NR_RAX);
  L.Concat(A);
  L.Concat(CopyA);
  L.Concat(B);
  J1:=taicpu.op_sym(A_JMP,S_NO,M);
  J1.is_jmp:=True;
  L.Concat(J1);
  L.Concat(tai_label.Create(L1));
  ElseCopy:=taicpu.op_reg_reg(A_MOV,S_Q,NR_RAX,NR_RDX);
  L.Concat(ElseCopy);
  J2:=taicpu.op_sym(A_JMP,S_NO,N);
  J2.is_jmp:=True;
  L.Concat(J2);
  L.Concat(tai_label.Create(N));
  L.Concat(tai_label.Create(M));
  O:=TProbe.Create(L);
  P:=J0;
  Check(O.RunJcc(P),'different exits optimized');
  Check((A.opcode=A_CMOVcc) and (CopyA.opcode=A_CMOVcc) and
    (B.opcode=A_CMOVcc),'first-arm writes remain conditional');
  Check((J1.opcode=A_Jcc) and (ElseCopy.opcode=A_MOV),
    'other exit keeps the old value');
  O.Free;
  L.Free;
  Symbols.Free;
end;
procedure SourceMotion(Mode: Integer);
var L:TAsmList; O:TProbe; P,First:tai; Initial,Middle,Last:taicpu;
begin
  L:=TAsmList.Create;
  P:=taicpu.op_reg_reg(A_TEST,S_Q,NR_RCX,NR_RCX);
  Initial:=taicpu.op_reg_reg(A_CMOVcc,S_Q,NR_RDI,NR_RAX);
  Initial.condition:=C_E;
  Last:=taicpu.op_reg_reg(A_CMOVcc,S_Q,NR_RSI,NR_RAX);
  Last.condition:=C_NE;
  L.Concat(P);
  L.Concat(Initial);
  If Mode<>0 then begin
    If Mode=2 then begin
      Middle:=taicpu.op_reg_reg(A_CMOVcc,S_Q,NR_R8,NR_RSI);
      Middle.condition:=C_NE;
    end else begin
      Middle:=taicpu.op_reg_reg(A_CMOVcc,S_Q,NR_RSI,NR_RBX);
      Middle.condition:=C_E;
    end;
    L.Concat(Middle);
  end;
  L.Concat(Last);
  O:=TProbe.Create(L);
  First:=Initial;
  Check(O.RunOpposed(P,First)=(Mode<>2),'CMOV source motion');
  Check((Last.opcode=A_MOV)=(Mode<>2),'CMOV source condition');
  If Mode<>0 then Check(Middle.opcode=A_CMOVcc,'middle CMOV kept');
  O.Free;
  L.Free;
end;
function NextInstruction(Node: tai): tai;
begin
  Result:=tai(Node.Next);
  while Assigned(Result) and (Result.typ<>ait_instruction) do
    Result:=tai(Result.Next);
end;
procedure ConstantOrder(ReadTarget,TwoWrites: Boolean);
var L:TAsmList; O:TProbe; P,First:tai; Initial,Load1,Load2,Last:taicpu;
begin
  L:=TAsmList.Create;
  If ReadTarget then P:=taicpu.op_reg_reg(A_TEST,S_Q,NR_RAX,NR_RAX)
  else P:=taicpu.op_reg_reg(A_TEST,S_Q,NR_RCX,NR_RCX);
  Initial:=taicpu.op_reg_reg(A_CMOVcc,S_Q,NR_RDI,NR_RAX);
  Initial.condition:=C_E;
  Load1:=taicpu.op_const_reg(A_MOV,S_Q,1,NR_RSI);
  Last:=taicpu.op_reg_reg(A_CMOVcc,S_Q,NR_RSI,NR_RAX);
  Last.condition:=C_NE;
  L.Concat(P);
  L.Concat(Initial);
  L.Concat(Load1);
  If TwoWrites then begin
    Load2:=taicpu.op_const_reg(A_MOV,S_Q,2,NR_RSI);
    L.Concat(Load2);
  end;
  L.Concat(Last);
  L.Concat(tai_regalloc.DeAlloc(NR_RSI,nil));
  O:=TProbe.Create(L);
  First:=Initial;
  Check(O.RunOpposed(P,First),'constant CMOV rewrite');
  If TwoWrites then Check(NextInstruction(Load1)=Load2,'constant writes retain order');
  If ReadTarget then Check(NextInstruction(P)=Load1,'writes follow comparison of target')
  else If TwoWrites then Check(NextInstruction(Load2)=P,'writes precede independent comparison')
  else Check(NextInstruction(Load1)=P,'write precedes independent comparison');
  Check(Load1.oper[1]^.reg=NR_RAX,'constant writes fill destination');
  O.Free;
  L.Free;
end;
procedure WidthRead(WideBefore: Boolean);
var L:TAsmList; O:TProbe; P:tai; S:TAsmLabel; Symbols:TFPHashObjectList;
begin
  L:=TAsmList.Create;
  Symbols:=TFPHashObjectList.Create(True);
  S:=TAsmLabel.CreateLocal(Symbols,1,alt_jump);
  P:=taicpu.op_reg_reg(A_TEST,S_B,NR_CL,NR_CL);
  L.Concat(P);
  L.Concat(tai_label.Create(S));
  If WideBefore then L.Concat(taicpu.op_reg_reg(A_MOV,S_Q,NR_RAX,NR_RDX));
  L.Concat(taicpu.op_reg_reg(A_MOVSXD,S_LQ,NR_EAX,NR_RAX));
  L.Concat(tai_regalloc.DeAlloc(NR_RAX,nil));
  O:=TProbe.Create(L);
  Check(O.RunWidth(P,tai(P.Next))=not WideBefore,
    'MOVSXD reads low EAX but not old high RAX');
  O.Free;
  L.Free;
  Symbols.Free;
end;
begin
  current_procinfo:=TProbeProc.Create(nil);
  current_settings.cputype:=cpu_x86_64;
  current_settings.optimizerswitches:=[cs_opt_level3,cs_opt_peephole];
  Pass1(False,False);
  Pass1(True,False);
  Pass1(True,True);
  Pass2(False,False);
  Pass2(True,False);
  Pass2(True,True);
  DifferentExits;
  SourceMotion(0);
  SourceMotion(1);
  SourceMotion(2);
  ConstantOrder(True,True);
  ConstantOrder(False,True);
  ConstantOrder(True,False);
  WidthRead(False);
  WidthRead(True);
  If Failures<>0 then Halt(1);
  WriteLn('CMOV_REORDER_IR_PASS');
end.
