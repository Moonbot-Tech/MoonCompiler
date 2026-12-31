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
  WidthRead(False);
  WidthRead(True);
  If Failures<>0 then Halt(1);
  WriteLn('CMOV_REORDER_IR_PASS');
end.
