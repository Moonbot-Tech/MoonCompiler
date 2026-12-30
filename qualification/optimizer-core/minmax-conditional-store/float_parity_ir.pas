program float_parity_ir;
{$mode objfpc}
uses cclasses, procinfo, cgbase, cgutils, globtype, globals, cpubase, aasmbase,
  aasmtai, aasmcpu, aasmdata, aoptobj, aoptcpu;
type
  TProbeProc=class(tprocinfo)
    constructor Create(ParentInfo:tprocinfo); override;
  end;
  TProbe=class(TCpuAsmOptimizer)
    function Run(var P:tai):Boolean;
  end;
var Failures:Integer;
constructor TProbeProc.Create(ParentInfo:tprocinfo);
begin
  framepointer:=NR_FRAME_POINTER_REG;
end;
function TProbe.Run(var P:tai):Boolean;
begin
  Result:=PostPeepHoleOptsCpu(P);
end;
procedure Check(Ok:Boolean;const Name:string);
begin
  If not Ok then begin
    WriteLn('FAIL: ',Name);
    Inc(Failures);
  end;
end;
function Contains(L:TAsmList;Node:tai):Boolean;
var P:tai;
begin
  P:=tai(L.First);
  while Assigned(P) do begin
    If P=Node then Exit(True);
    P:=tai(P.Next);
  end;
  Result:=False;
end;
procedure Probe(Kind:Integer;const Name:string;ShouldRemove:Boolean);
var L:TAsmList; O:TProbe; P,Parity:tai; Symbols:TFPHashObjectList;
  Target,Other,Dead:TAsmLabel; Ref:TReference; Compare,Jump,Store:taicpu;
  BeforeRefs:Integer;
begin
  L:=TAsmList.Create;
  Symbols:=TFPHashObjectList.Create(True);
  Target:=TAsmLabel.CreateLocal(Symbols,1,alt_jump);
  Other:=TAsmLabel.CreateLocal(Symbols,2,alt_jump);
  Dead:=TAsmLabel.CreateLocal(Symbols,3,alt_jump);
  reference_reset(Ref,8,[]);
  Ref.base:=NR_RAX;
  Compare:=taicpu.op_ref_reg(A_COMISD,S_NO,Ref,NR_XMM0);
  L.Concat(Compare);
  If Kind=1 then L.Concat(taicpu.op_const_reg(A_ADD,S_L,1,NR_ECX));
  Parity:=taicpu.op_cond_sym(A_Jcc,C_P,S_NO,Target);
  taicpu(Parity).is_jmp:=True;
  L.Concat(Parity);
  If Kind=6 then L.Concat(tai_regalloc.DeAlloc(NR_R11,nil));
  If Kind=2 then begin
    L.Concat(tai_marker.Create(mark_NoPropInfoStart));
    L.Concat(taicpu.op_const_reg(A_ADD,S_L,1,NR_ECX));
    L.Concat(tai_marker.Create(mark_NoPropInfoEnd));
  end;
  If Kind=4 then Jump:=taicpu.op_cond_sym(A_Jcc,C_NA,S_NO,Other)
  else Jump:=taicpu.op_cond_sym(A_Jcc,C_NA,S_NO,Target);
  Jump.is_jmp:=True;
  L.Concat(Jump);
  If Kind=6 then L.Concat(tai_regalloc.DeAlloc(NR_R10,nil));
  If Kind=3 then begin
    L.Concat(tai_marker.Create(mark_NoPropInfoStart));
    L.Concat(taicpu.op_const_reg(A_ADD,S_L,1,NR_ECX));
    L.Concat(tai_marker.Create(mark_NoPropInfoEnd));
  end;
  If Kind=5 then begin
    Dead.IncRefs;
    L.Concat(tai_label.Create(Dead));
  end else If Kind=6 then L.Concat(tai_label.Create(Dead));
  If Kind=7 then Store:=taicpu.op_none(A_MOVSD,S_NO)
  else Store:=taicpu.op_reg_ref(A_MOVSD,S_NO,NR_XMM0,Ref);
  L.Concat(Store);
  L.Concat(tai_label.Create(Target));
  If Kind=4 then L.Concat(tai_label.Create(Other));
  BeforeRefs:=Target.getrefs;
  O:=TProbe.Create(L);
  P:=Parity;
  O.Run(P);
  Check(Contains(L,Parity)<>ShouldRemove,Name+' parity');
  Check(Target.getrefs=BeforeRefs-Ord(ShouldRemove),Name+' refs');
  O.Free;
  L.Free;
  Symbols.Free;
end;
procedure ProbeLoad(Kind:Integer;const Name:string;ShouldFold:Boolean);
var L:TAsmList; O:TProbe; P,Load:tai; Ref:TReference;
begin
  L:=TAsmList.Create;
  reference_reset(Ref,8,[]);
  Ref.base:=NR_RAX;
  If Kind=1 then Include(Ref.volatility,vol_read);
  Load:=taicpu.op_ref_reg(A_MOVSD,S_NO,Ref,NR_XMM1);
  L.Concat(Load);
  case Kind of
    2: L.Concat(taicpu.op_reg_reg(A_MOVAPD,S_NO,NR_XMM1,NR_XMM0));
    3: L.Concat(taicpu.op_const_reg(A_ADD,S_Q,8,NR_RAX));
    4: L.Concat(tai_marker.Create(mark_NoPropInfoStart));
    else L.Concat(taicpu.op_reg_reg(A_MOVAPD,S_NO,NR_XMM2,NR_XMM0));
  end;
  P:=taicpu.op_reg_reg(A_MINSD,S_NO,NR_XMM1,NR_XMM0);
  L.Concat(P);
  If Kind<>5 then L.Concat(tai_regalloc.DeAlloc(NR_XMM1,nil));
  If Kind=6 then Inc(Ref.offset,8);
  L.Concat(taicpu.op_reg_ref(A_MOVSD,S_NO,NR_XMM0,Ref));
  O:=TProbe.Create(L);
  O.Run(P);
  Check(Contains(L,Load)<>ShouldFold,Name+' load');
  Check((taicpu(P).oper[0]^.typ=top_ref)=ShouldFold,Name+' operand');
  O.Free;
  L.Free;
end;

begin
  current_procinfo:=TProbeProc.Create(nil);
  current_settings.optimizerswitches:=[cs_opt_level3,cs_opt_peephole];
  Probe(0,'positive',True);
  Probe(1,'changed flags before parity',False);
  Probe(2,'opaque instruction',False);
  Probe(3,'opaque before store',False);
  Probe(4,'different target',False);
  Probe(5,'live label',False);
  Probe(6,'dead local label',True);
  Probe(7,'string MOVSD',False);
  ProbeLoad(0,'independent copy',True);
  ProbeLoad(1,'volatile read',False);
  ProbeLoad(2,'copy uses snapshot',False);
  ProbeLoad(3,'address changed',False);
  ProbeLoad(4,'opaque block',False);
  ProbeLoad(5,'snapshot still live',False);
  ProbeLoad(6,'different destination',False);
  If Failures<>0 then Halt(1);
  WriteLn('FLOAT_PARITY_IR_PASS');
end.
