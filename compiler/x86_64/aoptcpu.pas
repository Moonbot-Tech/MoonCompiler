{
    Copyright (c) 1998-2004 by Jonas Maebe

    This unit calls the optimization procedures to optimize the assembler
    code for sparc

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
    GNU General Public License for more details.

    You should have received a copy of the GNU General Public License
    along with this program; if not, write to the Free Software
    Foundation, Inc., 675 Mass Ave, Cambridge, MA 02139, USA.

 ****************************************************************************
}

unit aoptcpu;

{$i fpcdefs.inc}

interface

uses cpubase, aasmtai, cgbase, aopt, aoptx86;

type
  TCpuAsmOptimizer = class(TX86AsmOptimizer)
  private
    function OptPass1DIV(var p: tai): Boolean;
    function PostPeepholeOptLoopAddress(p: tai): Boolean;
    function PostFloatParity(var p: tai): Boolean;
    function PostSelectWidth(var p: tai): Boolean;
    function PostPeepholeOptImm64(var p: tai): Boolean;
  public
    function PrePeepHoleOptsCpu(var p: tai): boolean; override;
    function PeepHoleOptPass1Cpu(var p: tai): boolean; override;
    function PeepHoleOptPass2Cpu(var p: tai): boolean; override;
    function PostPeepHoleOptsCpu(var p : tai) : boolean; override;
  end;

implementation

uses
  globals,
  globtype,
  aasmcpu,
  aasmbase,
  cgutils,
  paramgr,
  procinfo;

    function TCpuAsmOptimizer.PostFloatParity(var p: tai): Boolean;
      const
        Metadata = [ait_comment,ait_regalloc,ait_tempalloc,ait_force_line];
      var
        Compare, NextJump, Store: tai;
      begin
        Result:=False;
        if (taicpu(p).condition<>C_P) or
           (taicpu(p).ops<>1) or
           (taicpu(p).oper[0]^.typ<>top_ref) or
           not (taicpu(p).oper[0]^.ref^.symbol is TAsmLabel) or
           Assigned(taicpu(p).oper[0]^.ref^.relsymbol) then
          Exit;
        Compare:=tai(p.Previous);
        while Assigned(Compare) and (Compare.typ in Metadata) do
          Compare:=tai(Compare.Previous);
        NextJump:=tai(p.Next);
        while Assigned(NextJump) and (NextJump.typ in Metadata) do
          NextJump:=tai(NextJump.Next);
        if not Assigned(Compare) or not Assigned(NextJump) or
           not MatchInstruction(Compare,A_COMISD,[]) or
           (taicpu(Compare).ops<>2) or
           (taicpu(Compare).oper[0]^.typ<>top_ref) or
           (taicpu(Compare).oper[1]^.typ<>top_reg) or
           not MatchInstruction(NextJump,A_Jcc,[]) or
           (taicpu(NextJump).ops<>1) or
           (taicpu(NextJump).oper[0]^.typ<>top_ref) or
           not (taicpu(NextJump).condition in [C_BE,C_NA]) or
           not MatchOperand(taicpu(p).oper[0]^,taicpu(NextJump).oper[0]^) then
          Exit;
        Store:=tai(NextJump.Next);
        while Assigned(Store) and
          ((Store.typ in Metadata) or
           ((Store.typ=ait_label) and
            (tai_label(Store).labsym.labeltype=alt_jump) and
            (tai_label(Store).labsym.bind=AB_LOCAL) and
            (tai_label(Store).labsym.getrefs=0))) do
          Store:=tai(Store.Next);
        if not Assigned(Store) or
           not MatchInstruction(Store,A_MOVSD,[]) or
           (taicpu(Store).ops<>2) or
           (taicpu(Store).oper[0]^.typ<>top_reg) or
           (taicpu(Store).oper[1]^.typ<>top_ref) or
           not MatchOperand(taicpu(Compare).oper[0]^,taicpu(Store).oper[1]^) or
           not MatchOperand(taicpu(Compare).oper[1]^,taicpu(Store).oper[0]^) then
          Exit;
        { COMISD sets CF=PF=ZF=1 for NaN, so JBE covers JP. }
        TAsmLabel(taicpu(p).oper[0]^.ref^.symbol).DecRefs;
        RemoveCurrentP(p,NextJump);
        Result:=True;
      end;

    function TCpuAsmOptimizer.PostSelectWidth(var p: tai): Boolean;
      const
        Metadata = [ait_comment,ait_regalloc,ait_tempalloc,ait_force_line];
      var
        First, Last, Target, TestOp, Load: tai;
        Source, TempReg, DestReg, WideReg: TRegister;

      function NextLocal(Node: tai): tai;
        begin
          Result:=tai(Node.Next);
          while Assigned(Result) and
            ((Result.typ in Metadata) or
             ((Result.typ=ait_align) and
              (tai_align_abstract(Result).aligntype=1) and
              (tai_align_abstract(Result).purpose=ap_none) and
              not tai_align_abstract(Result).fixedfill) or
             ((Result.typ=ait_label) and
              (tai_label(Result).labsym.labeltype=alt_jump) and
              (tai_label(Result).labsym.bind=AB_LOCAL) and
              (tai_label(Result).labsym.getrefs=0))) do
            Result:=tai(Result.Next);
        end;

      function PreviousLocal(Node: tai): tai;
        begin
          Result:=tai(Node.Previous);
          while Assigned(Result) and (Result.typ in Metadata) do
            Result:=tai(Result.Previous);
        end;

      function RegisterMove(Node: tai; Size: topsize): Boolean;
        begin
          Result:=Assigned(Node) and MatchInstruction(Node,A_MOV,[Size]) and
            (taicpu(Node).ops=2) and
            (taicpu(Node).oper[0]^.typ=top_reg) and
            (taicpu(Node).oper[1]^.typ=top_reg) and
            (getregtype(taicpu(Node).oper[0]^.reg)=R_INTREGISTER) and
            (getregtype(taicpu(Node).oper[1]^.reg)=R_INTREGISTER);
        end;

      { Both arms leave the same low half. A 32-bit IMUL replaces the high
        half and flags; MOVSXD replaces the high half if flags are dead. }
      function DropDeadWidthChoice: Boolean;
        var
          Next: tai;
        begin
          Next:=NextLocal(Target);
          Result:=Assigned(Next) and
            ((MatchInstruction(Next,A_IMUL,[S_L]) and
              (taicpu(Next).ops=2) and
              (taicpu(Next).oper[0]^.typ=top_reg) and
              MatchOperand(taicpu(Next).oper[1]^,DestReg)) or
             (MatchInstruction(Next,A_MOVSXD,[S_LQ]) and
              (taicpu(Next).ops=2) and
              (taicpu(Next).oper[0]^.typ=top_reg) and
              (taicpu(Next).oper[1]^.typ=top_reg) and
              MatchOperand(taicpu(Next).oper[0]^,DestReg) and
              SuperRegistersEqual(taicpu(Next).oper[1]^.reg,DestReg) and
              Assigned(FindRegDeAlloc(NR_DEFAULTFLAGS,tai(p.Next)))));
          if not Result then Exit;
          if MatchInstruction(Next,A_MOVSXD,[S_LQ]) and RegisterMove(Load,S_L) and
             SuperRegistersEqual(taicpu(Load).oper[1]^.reg,DestReg) then
            begin
              taicpu(Load).opcode:=A_MOVSXD;
              taicpu(Load).changeopsize(S_LQ);
              setsubreg(taicpu(Load).oper[1]^.reg,R_SUBQ);
              RemoveInstruction(Next);
            end;
          tai_label(Target).labsym.decrefs;
          RemoveInstruction(TestOp);
          RemoveInstruction(First);
          RemoveInstruction(Last);
          RemoveCurrentP(p,Target);
        end;

      begin
        Result:=False;
        if not (cs_opt_level2 in current_settings.optimizerswitches) or
           (taicpu(p).oper[0]^.typ<>top_ref) or
           (taicpu(p).oper[0]^.ref^.offset<>0) then Exit;
        First:=NextLocal(p);
        if not RegisterMove(First,S_L) then Exit;
        Last:=NextLocal(First);
        if not RegisterMove(Last,S_L) then Exit;
        Target:=NextLocal(Last);
        if not Assigned(Target) or (Target.typ<>ait_label) or
           (taicpu(p).oper[0]^.ref^.symbol<>tai_label(Target).labsym) or
           (tai_label(Target).labsym.labeltype<>alt_jump) or
           (tai_label(Target).labsym.bind<>AB_LOCAL) or
           (tai_label(Target).labsym.getrefs<>1) then Exit;

        Source:=taicpu(First).oper[0]^.reg;
        TempReg:=taicpu(First).oper[1]^.reg;
        DestReg:=taicpu(Last).oper[1]^.reg;
        if SuperRegistersEqual(TempReg,DestReg) or
           (getsupreg(TempReg) in [RS_ESP,RS_EBP]) or
           (getsupreg(DestReg) in [RS_ESP,RS_EBP]) or
           not Assigned(FindRegAlloc(TempReg,tai(p.Next))) or
           not Assigned(FindRegDeAlloc(TempReg,tai(Last.Next))) then Exit;

        TestOp:=PreviousLocal(p);
        if not Assigned(TestOp) or
           not MatchInstruction(TestOp,A_TEST,A_CMP,[]) or
           (taicpu(TestOp).ops<>2) or
           not (taicpu(TestOp).oper[0]^.typ in [top_reg,top_const]) or
           (taicpu(TestOp).oper[1]^.typ<>top_reg) then Exit;
        Load:=PreviousLocal(TestOp);
        if RegisterMove(Load,S_Q) and
           SuperRegistersEqual(taicpu(Load).oper[1]^.reg,DestReg) and
           not RegInInstruction(DestReg,TestOp) then
          begin
            WideReg:=taicpu(Load).oper[0]^.reg;
            if not SuperRegistersEqual(WideReg,DestReg) and
               not SuperRegistersEqual(WideReg,TempReg) and
               (SuperRegistersEqual(Source,WideReg) or
                SuperRegistersEqual(Source,DestReg)) and
               (SuperRegistersEqual(taicpu(Last).oper[0]^.reg,WideReg) or
                SuperRegistersEqual(taicpu(Last).oper[0]^.reg,DestReg) or
                SuperRegistersEqual(taicpu(Last).oper[0]^.reg,TempReg)) then
              begin
                { The skipped path needs the full value from a separate register. }
                taicpu(Load).changeopsize(S_L);
                setsubreg(taicpu(Load).oper[0]^.reg,R_SUBD);
                setsubreg(taicpu(Load).oper[1]^.reg,R_SUBD);
                if DropDeadWidthChoice then Exit(True);
                tai_label(Target).labsym.decrefs;
                taicpu(p).opcode:=A_CMOVcc;
                taicpu(p).is_jmp:=False;
                taicpu(p).changeopsize(S_Q);
                taicpu(p).ops:=2;
                taicpu(p).loadreg(0,WideReg);
                taicpu(p).loadreg(1,newreg(R_INTREGISTER,getsupreg(DestReg),R_SUBQ));
                RemoveInstruction(First);
                RemoveInstruction(Last);
                Exit(True);
              end;
          end;

        { The branch already allocates a private temporary for the low value. }
        if not (SuperRegistersEqual(taicpu(Last).oper[0]^.reg,Source) or
                SuperRegistersEqual(taicpu(Last).oper[0]^.reg,TempReg)) or
           SuperRegistersEqual(TempReg,Source) or
           RegInUsedRegs(TempReg,UsedRegs) or
           not Assigned(FindRegDeAlloc(NR_DEFAULTFLAGS,tai(p.Next))) then Exit;
        if (Source=DestReg) and DropDeadWidthChoice then Exit(True);
        AllocRegBetween(NR_DEFAULTFLAGS,p,Last,UsedRegs);
        taicpu(Last).opcode:=A_CMOVcc;
        taicpu(Last).condition:=inverse_cond(taicpu(p).condition);
        taicpu(Last).changeopsize(S_Q);
        taicpu(Last).loadreg(0,newreg(R_INTREGISTER,getsupreg(TempReg),R_SUBQ));
        taicpu(Last).loadreg(1,newreg(R_INTREGISTER,getsupreg(DestReg),R_SUBQ));
        tai_label(Target).labsym.decrefs;
        RemoveCurrentP(p,First);
        Result:=True;
      end;

    function TCpuAsmOptimizer.PostPeepholeOptImm64(var p: tai): Boolean;
      const
        MaxMaterializations = 16;
        MaxInstructions = 64;
        Metadata = [ait_comment,ait_regalloc,ait_tempalloc,ait_force_line];
      var
        Loads, Consumers: array[0..MaxMaterializations-1] of tai;
        Count, Insns, I, SuperReg: Integer;
        Scan, Consumer, Start, Previous, NewLoad: tai;
        Value: TCGInt;
        SharedReg: TRegister;
        RegSet: TCPURegisterSet;
        FreeRange: Boolean;

      function NextLocalInstruction(Current: tai): tai;
        begin
          Result:=tai(Current.Next);
          while Assigned(Result) and (Result.typ in Metadata) do
            Result:=tai(Result.Next);
          if not Assigned(Result) or (Result.typ<>ait_instruction) then
            Result:=nil;
        end;

      function IsMaterialization(Current: tai; out Use: tai): Boolean;
        begin
          Result:=False;
          Use:=nil;
          if not MatchInstruction(Current,A_MOV,[S_Q]) or
            (taicpu(Current).ops<>2) or
            (taicpu(Current).oper[0]^.typ<>top_const) or
            (taicpu(Current).oper[1]^.typ<>top_reg) or
            (taicpu(Current).oper[0]^.val<>Value) then
            exit;
          Use:=NextLocalInstruction(Current);
          { A two-operand IMUL reads the constant and writes only the other
            register. }
          Result:=Assigned(Use) and MatchInstruction(Use,A_IMUL,[S_Q]) and
            (taicpu(Use).ops=2) and
            MatchOperand(taicpu(Use).oper[0]^,taicpu(Current).oper[1]^) and
            (taicpu(Use).oper[1]^.typ=top_reg) and
            not SuperRegistersEqual(taicpu(Use).oper[0]^.reg,taicpu(Use).oper[1]^.reg) and
            RegEndOfLife(taicpu(Current).oper[1]^.reg,taicpu(Use));
        end;

      begin
        Result:=False;
        if not MatchInstruction(p,A_MOV,[S_Q]) or
          (taicpu(p).ops<>2) or
          (taicpu(p).oper[0]^.typ<>top_const) or
          (taicpu(p).oper[1]^.typ<>top_reg) then
          exit;
        Value:=taicpu(p).oper[0]^.val;
        { Keep encodable 32-bit constants on the existing lowering. }
        if (Value>=-2147483648) and (Value<=Int64($FFFFFFFF)) then
          exit;
        if not IsMaterialization(p,Consumer) then
          exit;
        Count:=1;
        Consumers[0]:=Consumer;
        Insns:=0;
        Scan:=Consumer;
        while (Count<MaxMaterializations) and (Insns<MaxInstructions) do
          begin
            Scan:=NextLocalInstruction(Scan);
            if not Assigned(Scan) or
              not MatchInstruction(Scan,[A_MOV,A_LEA,A_ADD,A_SUB,A_XOR,A_AND,A_OR,
                A_SHL,A_SHR,A_SAR,A_IMUL,A_CMP,A_TEST],[]) then
              break;
            Inc(Insns);
            if IsMaterialization(Scan,Consumer) then
              begin
                Loads[Count]:=Scan;
                Consumers[Count]:=Consumer;
                Inc(Count);
              end;
          end;
        if Count<2 then
          exit;

        { An already free volatile physical register cannot introduce a spill
          or a save/restore.  Inspect raw allocation nodes and both endpoints. }
        SharedReg:=NR_NO;
        RegSet:=paramanager.get_volatile_registers_int(current_procinfo.procdef.proccalloption);
        for SuperReg in RegSet do
          begin
            SharedReg:=newreg(R_INTREGISTER,TSuperRegister(SuperReg),R_SUBQ);
            if RegInUsedRegs(SharedReg,UsedRegs) then
              continue;
            FreeRange:=True;
            Scan:=p;
            repeat
              if ((Scan.typ=ait_instruction) and RegInInstruction(SharedReg,Scan)) or
                ((Scan.typ=ait_regalloc) and
                 (tai_regalloc(Scan).ratype<>ra_dealloc) and
                 SuperRegistersEqual(SharedReg,tai_regalloc(Scan).reg)) then
                begin
                  FreeRange:=False;
                  break;
                end;
              if Scan=Consumers[Count-1] then
                break;
              Scan:=tai(Scan.Next);
            until not Assigned(Scan);
            if FreeRange and Assigned(Scan) then
              break;
            SharedReg:=NR_NO;
          end;
        if (SharedReg=NR_NO) or RegInUsedRegs(SharedReg,UsedRegs) then
          exit;

        { Move only a pure immediate load, never an arithmetic operation or a
          memory access.  Stop at every label, boundary and register lifetime. }
        Start:=p;
        Previous:=tai(Start.Previous);
        Insns:=0;
        while Assigned(Previous) and (Insns<MaxInstructions) do
          begin
            if Previous.typ in Metadata then
              begin
                if (Previous.typ=ait_regalloc) and
                  SuperRegistersEqual(SharedReg,tai_regalloc(Previous).reg) then
                  break;
              end
            else if (Previous.typ=ait_instruction) and
              MatchInstruction(Previous,[A_MOV,A_LEA,A_ADD,A_SUB,A_XOR,A_AND,A_OR,
                A_SHL,A_SHR,A_SAR,A_IMUL],[]) and
              not RegInInstruction(SharedReg,Previous) and
              not RegInInstruction(NR_STACK_POINTER_REG,Previous) then
              begin
                Start:=Previous;
                Inc(Insns);
              end
            else
              break;
            Previous:=tai(Previous.Previous);
          end;

        NewLoad:=taicpu.op_const_reg(A_MOV,S_Q,Value,SharedReg);
        taicpu(NewLoad).fileinfo:=taicpu(p).fileinfo;
        AsmL.InsertBefore(NewLoad,Start);
        AllocRegBetween(SharedReg,NewLoad,Consumers[Count-1],UsedRegs);
        for I:=0 to Count-1 do
          begin
            taicpu(Consumers[I]).loadreg(0,SharedReg);
            if I>0 then
              RemoveInstruction(Loads[I]);
          end;
        RemoveCurrentP(p,Consumers[0]);
        Result:=True;
      end;

    function TCpuAsmOptimizer.PostPeepholeOptLoopAddress(p: tai): Boolean;
      const
        MaxInstructions = 128;
        Metadata = [ait_comment,ait_regalloc,ait_tempalloc,ait_force_line,ait_varloc];
      var
        Align, Scan, Latch, Load, AllocNode, DeallocNode, LastUse, Previous: tai;
        BaseReg: TRegister;
        Insns, UseCount, Op: Integer;
        Valid, SeenLoad: Boolean;

      function IsStaticAddress(Current: tai): Boolean;
        begin
          Result:=MatchInstruction(Current,A_LEA,[S_Q]) and
            (taicpu(Current).ops=2) and
            (taicpu(Current).oper[0]^.typ=top_ref) and
            (taicpu(Current).oper[1]^.typ=top_reg);
          if Result then
            with taicpu(Current).oper[0]^.ref^ do
              Result:=(base=NR_RIP) and (index=NR_NO) and (segment=NR_NO) and
                Assigned(symbol) and not Assigned(relsymbol) and (refaddr=addr_pic_no_got);
        end;

      begin
        Result:=False;
        if tai_label(p).labsym.getrefs<>1 then
          exit;
        Align:=tai(p.Previous);
        while Assigned(Align) and (Align.typ in Metadata) do
          Align:=tai(Align.Previous);
        if not Assigned(Align) or (Align.typ<>ait_align) or
          (tai_align_abstract(Align).purpose<>ap_loop) then
          exit;

        { The only entrance is fallthrough from an actual preheader.  A jump
          over the body to its condition needs CFG analysis and is left alone. }
        Previous:=tai(Align.Previous);
        while Assigned(Previous) and (Previous.typ in Metadata) do
          Previous:=tai(Previous.Previous);
        if not Assigned(Previous) or (Previous.typ<>ait_instruction) or
          is_calljmp(taicpu(Previous).opcode) or
          is_calljmpuncondret(taicpu(Previous).opcode) then
          exit;

        Latch:=nil;
        Scan:=tai(p.Next);
        Insns:=0;
        while Assigned(Scan) and (Insns<MaxInstructions) do
          begin
            if Scan.typ=ait_instruction then
              begin
                Inc(Insns);
                if MatchInstruction(Scan,A_Jcc,[]) and
                  (taicpu(Scan).ops=1) and (taicpu(Scan).oper[0]^.typ=top_ref) and
                  (taicpu(Scan).oper[0]^.ref^.symbol=tai_label(p).labsym) then
                  begin
                    Latch:=Scan;
                    break;
                  end;
                if is_calljmp(taicpu(Scan).opcode) or
                  is_calljmpuncondret(taicpu(Scan).opcode) then
                  exit;
                { Restrict this profitability rule to explicit operands and a
                  fixed stack; implicit string/stack stores stay untouched. }
                if (taicpu(Scan).ops=0) or RegModifiedByInstruction(NR_STACK_POINTER_REG,Scan) then
                  exit;
                { Keep loops with memory writes on their existing schedule and
                  placement. Their store addresses need not limit throughput. }
                for Op:=0 to taicpu(Scan).ops-1 do
                  if (taicpu(Scan).oper[Op]^.typ=top_ref) and
                    (taicpu(Scan).spilling_get_operation_type(Op) in [operand_write,operand_readwrite]) then
                    exit;
              end
            else if not (Scan.typ in Metadata) then
              if (Scan.typ<>ait_label) or
                (tai_label(Scan).labsym.labeltype<>alt_jump) or
                (tai_label(Scan).labsym.getrefs<>0) then
                exit;
            Scan:=tai(Scan.Next);
          end;
        if not Assigned(Latch) then
          exit;

        Load:=tai(p.Next);
        while Load<>Latch do
          begin
            if (Load.typ=ait_instruction) and IsStaticAddress(Load) then
              begin
                BaseReg:=taicpu(Load).oper[1]^.reg;
                if not RegInUsedRegs(BaseReg,UsedRegs) and
                  (BaseReg<>NR_STACK_POINTER_REG) and (BaseReg<>current_procinfo.framepointer) then
                  begin
                    UseCount:=0;
                    Valid:=True;
                    SeenLoad:=False;
                    AllocNode:=nil;
                    DeallocNode:=nil;
                    LastUse:=nil;
                    Scan:=tai(p.Next);
                    while Scan<>Latch do
                      begin
                        if Scan=Load then
                          SeenLoad:=True
                        else if (Scan.typ=ait_instruction) and RegInInstruction(BaseReg,Scan) then
                          begin
                            if not SeenLoad or Assigned(DeallocNode) or RegModifiedByInstruction(BaseReg,Scan) then
                              Valid:=False;
                            for Op:=0 to taicpu(Scan).ops-1 do
                              with taicpu(Scan).oper[Op]^ do
                                case typ of
                                  top_reg:
                                    if SuperRegistersEqual(BaseReg,reg) then
                                      Valid:=False;
                                  top_ref:
                                    begin
                                      if SuperRegistersEqual(BaseReg,ref^.index) then
                                        Valid:=False;
                                      if SuperRegistersEqual(BaseReg,ref^.base) then
                                        begin
                                          if taicpu(Scan).opcode=A_LEA then
                                            Valid:=False
                                          else
                                            Inc(UseCount);
                                          LastUse:=Scan;
                                        end;
                                    end;
                                  else
                                    ;
                                end;
                          end
                        else if (Scan.typ=ait_regalloc) and
                          SuperRegistersEqual(BaseReg,tai_regalloc(Scan).reg) then
                          case tai_regalloc(Scan).ratype of
                            ra_alloc:
                              if Assigned(AllocNode) or SeenLoad then
                                Valid:=False
                              else
                                AllocNode:=Scan;
                            ra_dealloc:
                              if Assigned(DeallocNode) or not SeenLoad then
                                Valid:=False
                              else
                                DeallocNode:=Scan;
                            else
                              Valid:=False;
                          end;
                        if not Valid then
                          break;
                        Scan:=tai(Scan.Next);
                      end;
                    if Valid and (UseCount>=2) and Assigned(AllocNode) and Assigned(DeallocNode) and
                      not RegInInstruction(BaseReg,Latch) and RegEndOfLife(BaseReg,taicpu(LastUse)) then
                      begin
                        { Keep the same physical register and every consumer.
                          Extend its single lifetime through the backedge. }
                        AsmL.Remove(AllocNode);
                        AsmL.InsertBefore(AllocNode,Align);
                        AsmL.Remove(Load);
                        AsmL.InsertBefore(Load,Align);
                        AsmL.Remove(DeallocNode);
                        AsmL.InsertAfter(DeallocNode,Latch);
                        IncludeRegInUsedRegs(BaseReg,UsedRegs);
                        Result:=True;
                        exit;
                      end;
                  end;
              end;
            Load:=tai(Load.Next);
          end;
      end;

    function TCpuAsmOptimizer.OptPass1DIV(var p: tai): Boolean;
      var
        FirstSetup,
        FirstExtend,
        FirstCopy,
        SecondSetup,
        SecondExtend,
        SecondDiv,
        SecondCopy: tai;
        NumeratorReg,
        DivisorReg,
        FirstResultReg,
        OtherResultReg: TRegister;

      function MatchExtend(const First, Second: tai): Boolean;
        begin
          Result:=MatchInstruction(Second,taicpu(First).opcode,
            [taicpu(First).opsize]);
          if not Result then
            exit;
          case taicpu(First).opcode of
            A_CDQ,A_CQO:
              Result:=(taicpu(First).ops=0) and
                (taicpu(Second).ops=0);
            A_XOR:
              Result:=(taicpu(First).ops=2) and
                (taicpu(Second).ops=2) and
                MatchOperand(taicpu(First).oper[0]^,
                  taicpu(Second).oper[0]^) and
                MatchOperand(taicpu(First).oper[1]^,
                  taicpu(Second).oper[1]^);
            else
              Result:=False;
          end;
        end;

      function IsExpectedExtend(const Instr: tai): Boolean;
        begin
          if taicpu(p).opcode=A_IDIV then
            if taicpu(p).opsize=S_Q then
              exit(MatchInstruction(Instr,A_CQO,[S_NO]))
            else
              exit(MatchInstruction(Instr,A_CDQ,[S_NO]));
          Result:=MatchInstruction(Instr,A_XOR,[taicpu(p).opsize]) and
            (taicpu(Instr).ops=2) and
            (taicpu(Instr).oper[0]^.typ=top_reg) and
            (taicpu(Instr).oper[1]^.typ=top_reg) and
            (getsupreg(taicpu(Instr).oper[0]^.reg)=RS_EDX) and
            MatchOperand(taicpu(Instr).oper[0]^,
              taicpu(Instr).oper[1]^);
        end;

      begin
        Result:=False;

        { A hardware DIV/IDIV produces quotient and remainder together.  The
          generic lowering historically discarded one projection and repeated
          the same division for an immediately following complementary use.
          Reuse is deliberately recognized after register allocation: only an
          exact uninterrupted register-input sequence is accepted, so no load,
          aliasing store, call or second operand evaluation is removed. }
        if not MatchInstruction(p,A_DIV,A_IDIV,[S_L,S_Q]) or
           (taicpu(p).ops<>1) or
           (taicpu(p).oper[0]^.typ<>top_reg) or
           (getsupreg(taicpu(p).oper[0]^.reg) in [RS_EAX,RS_EDX]) or
           not GetLastInstruction(p,FirstExtend) or
           not IsExpectedExtend(FirstExtend) or
           not GetLastInstruction(FirstExtend,FirstSetup) or
           not MatchInstruction(FirstSetup,A_MOV,[taicpu(p).opsize]) or
           (taicpu(FirstSetup).ops<>2) or
           (taicpu(FirstSetup).oper[0]^.typ<>top_reg) or
           (taicpu(FirstSetup).oper[1]^.typ<>top_reg) or
           (getsupreg(taicpu(FirstSetup).oper[0]^.reg) in [RS_EAX,RS_EDX]) or
           (getsupreg(taicpu(FirstSetup).oper[1]^.reg)<>RS_EAX) or
           not GetNextInstruction(p,FirstCopy) or
           not MatchInstruction(FirstCopy,A_MOV,[taicpu(p).opsize]) or
           (taicpu(FirstCopy).ops<>2) or
           (taicpu(FirstCopy).oper[0]^.typ<>top_reg) or
           not GetNextInstruction(FirstCopy,SecondSetup) or
           not MatchInstruction(SecondSetup,A_MOV,[taicpu(p).opsize]) or
           (taicpu(SecondSetup).ops<>2) or
           not MatchOperand(taicpu(FirstSetup).oper[0]^,
             taicpu(SecondSetup).oper[0]^) or
           not MatchOperand(taicpu(FirstSetup).oper[1]^,
             taicpu(SecondSetup).oper[1]^) or
           not GetNextInstruction(SecondSetup,SecondExtend) or
           not MatchExtend(FirstExtend,SecondExtend) or
           not GetNextInstruction(SecondExtend,SecondDiv) or
           not MatchInstruction(SecondDiv,taicpu(p).opcode,
             [taicpu(p).opsize]) or
           (taicpu(SecondDiv).ops<>1) or
           not MatchOperand(taicpu(p).oper[0]^,
             taicpu(SecondDiv).oper[0]^) or
           not GetNextInstruction(SecondDiv,SecondCopy) or
           not MatchInstruction(SecondCopy,A_MOV,[taicpu(p).opsize]) or
           (taicpu(SecondCopy).ops<>2) or
           (taicpu(SecondCopy).oper[0]^.typ<>top_reg) then
          exit;

        NumeratorReg:=taicpu(FirstSetup).oper[0]^.reg;
        DivisorReg:=taicpu(p).oper[0]^.reg;
        FirstResultReg:=taicpu(FirstCopy).oper[0]^.reg;
        if getsupreg(FirstResultReg)=RS_EAX then
          OtherResultReg:=NR_RDX
        else if getsupreg(FirstResultReg)=RS_EDX then
          OtherResultReg:=NR_RAX
        else
          exit;
        setsubreg(OtherResultReg,getsubreg(FirstResultReg));

        if not MatchOperand(taicpu(SecondCopy).oper[0]^,OtherResultReg) or
           RegModifiedByInstruction(NumeratorReg,FirstCopy) or
           RegModifiedByInstruction(DivisorReg,FirstCopy) or
           RegModifiedByInstruction(OtherResultReg,FirstCopy) then
          exit;

        DebugMsg('DivMod pair reuses quotient/remainder',SecondDiv);
        RemoveInstruction(SecondSetup);
        RemoveInstruction(SecondExtend);
        RemoveInstruction(SecondDiv);
        Result:=True;
      end;

    function TCpuAsmOptimizer.PrePeepHoleOptsCpu(var p : tai) : boolean;
      begin
        result := false;
        case p.typ of
          ait_instruction:
            begin
              case taicpu(p).opcode of
                A_IMUL:
                  result:=PrePeepholeOptIMUL(p);
                A_SAR,A_SHR:
                  result:=PrePeepholeOptSxx(p);
                A_AND:
                  Result:=PrePeepholeOptAND(p);
                else
                  ;
              end;
            end;
          else
            ;
        end;

        { If this flag is set, something was optimised ahead of p, so move
          ahead by 1 instruction but treat as if Result was set to True }
        if aoc_ForceNewIteration in OptsToCheck then
          begin
            Exclude(OptsToCheck, aoc_ForceNewIteration);

            if not Result then
              begin
                if (p.typ in SkipInstr) then
                  UpdateUsedRegs(p);

                p := tai(p.Next);
                Result := True;
              end;
          end;
      end;


    function TCpuAsmOptimizer.PeepHoleOptPass1Cpu(var p: tai): boolean;
      begin
        result:=False;
        case p.typ of
          ait_instruction:
            begin
              case taicpu(p).opcode of
                A_ADD:
                  Result:=OptPass1ADD(p);
                A_AND:
                  Result:=OptPass1AND(p);
                A_CMOVcc:
                  Result:=OptPass1CMOVcc(p);
                A_IMUL:
                  Result:=OptPass1Imul(p);
                A_DIV,
                A_IDIV:
                  Result:=OptPass1DIV(p);
                A_MOV:
                  Result:=OptPass1MOV(p);
                A_MOVD,
                A_MOVQ,
                A_VMOVD,
                A_VMOVQ:
                  Result:=OptPass1MOVD(p);
                A_MOVSX,
                A_MOVSXD,
                A_MOVZX:
                  Result:=OptPass1Movx(p);
                A_NOT:
                  Result:=OptPass1NOT(p);
                A_MOVDQA,
                A_MOVAPD,
                A_MOVAPS,
                A_MOVUPD,
                A_MOVUPS,
                A_VMOVAPS,
                A_VMOVAPD,
                A_VMOVUPS,
                A_VMOVUPD:
                  result:=OptPass1_V_MOVAP(p);
                A_VMINSS,
                A_VMINSD,
                A_VMAXSS,
                A_VMAXSD,
                A_VSQRTSD,
                A_VSQRTSS,
                A_VDIVSD,
                A_VDIVSS,
                A_VSUBSD,
                A_VSUBSS,
                A_VMULSD,
                A_VMULSS,
                A_VADDSD,
                A_VADDSS,
                A_VANDPD,
                A_VANDPS,
                A_VORPD,
                A_VORPS:
                  result:=OptPass1VOP(p);
                A_MULSD,
                A_MULSS,
                A_ADDSD,
                A_ADDSS:
                  result:=OptPass1OP(p);
                A_VMOVSD,
                A_VMOVSS,
                A_MOVSD,
                A_MOVSS:
                  result:=OptPass1MOVXX(p);
                A_LEA:
                  result:=OptPass1LEA(p);
                A_SUB:
                  result:=OptPass1Sub(p);
                A_SHL,A_SAL:
                  result:=OptPass1SHLSAL(p);
                A_SHR:
                  result:=OptPass1SHR(p);
                A_FSTP,A_FISTP:
                  result:=OptPass1FSTP(p);
                A_FLD:
                  result:=OptPass1FLD(p);
                A_CMP:
                  result:=OptPass1Cmp(p);
                A_VPXORD,
                A_VPXORQ,
                A_VXORPS,
                A_VXORPD,
                A_VPXOR:
                  Result:=OptPass1VPXor(p);
                A_VMOVDQA,
                A_VMOVDQU:
                  Result:=OptPass1VMOVDQ(p);
                A_XORPS,
                A_XORPD,
                A_PXOR:
                  Result:=OptPass1PXor(p);
                A_TEST:
                  Result:=OptPass1Test(p);
                A_Jcc:
                  Result:=OptPass1Jcc(p);
                A_SHRX,
                A_SHLX:
                  Result:=OptPass1SHXX(p);
                A_VCVTSS2SD,
                A_CVTSS2SD:
                  Result:=OptPass1_V_Cvtss2sd(p);
                A_CLC,
                A_STC:
                  Result:=OptPass1STCCLC(p);
                else
                  ;
              end;
            end;
          else
            ;
        end;
        { If this flag is set, force another run of pass 1 even if p wasn't
          changed }
        if aoc_ForceNewIteration in OptsToCheck then
          begin
            Exclude(OptsToCheck, aoc_ForceNewIteration);

            if not Result then
              begin
                if (p.typ in SkipInstr) then
                  begin
                    UpdateUsedRegs(p);
                    p := tai(p.Next);
                  end
                else
                  begin
                    p := tai(p.Next);
                    UpdateUsedRegs(p);
                  end;
                Result := True;
              end;
          end;
      end;


    function TCpuAsmOptimizer.PeepHoleOptPass2Cpu(var p : tai) : boolean;
      begin
        Result := False;
        case p.typ of
          ait_instruction:
            begin
              case taicpu(p).opcode of
                A_MOV:
                  Result:=OptPass2MOV(p);
                A_MOVZX:
                  Result:=OptPass2Movx(p);
                A_IMUL:
                  Result:=OptPass2Imul(p);
                A_JMP:
                  Result:=OptPass2Jmp(p);
                A_Jcc:
                  Result:=OptPass2Jcc(p);
                A_Lea:
                  Result:=OptPass2Lea(p);
                A_SUB:
                  Result:=OptPass2SUB(p);
                A_ADD:
                  Result:=OptPass2ADD(p);
                A_CMOVcc:
                  Result:=OptPass2CMOVcc(p);
                A_SETcc:
                  result:=OptPass2SETcc(p);
                A_CMP:
                  Result:=OptPass2CMP(p);
                A_TEST:
                  Result:=OptPass2TEST(p);
                A_CLC,
                A_STC:
                  Result:=OptPass2STCCLC(p);
                else
                  ;
              end;
            end;
          else
            ;
        end;
        { If this flag is set, force another run of pass 2 even if p wasn't
          changed (-O3 only), but otherwise move p ahead by 1 instruction
          and treat as if Result was set to True }
        if aoc_ForceNewIteration in OptsToCheck then
          begin
            Exclude(OptsToCheck, aoc_ForceNewIteration);

            if not Result then
              begin
                if (p.typ in SkipInstr) then
                  begin
                    UpdateUsedRegs(p);
                    p := tai(p.Next);
                  end
                else
                  begin
                    p := tai(p.Next);
                    UpdateUsedRegs(p);
                  end;
                Result := True;
              end;
          end;
      end;


    function TCpuAsmOptimizer.PostPeepHoleOptsCpu(var p: tai): boolean;

      { X := Min/Max(V,X). The snapshot may cross only a register copy of V.
        Keep the operand order for NaN and signed zero. MatchOperand rejects
        volatile references even if the load and store addresses are equal. }
      procedure FoldMinMaxLoad(Op: taicpu; MovOp: TAsmOp);
        const
          Metadata = TransparentInstr-[ait_marker];
        var
          Load, Store: tai;
          Temp: TRegister;

        function Previous(Node: tai): tai;
          begin
            Result:=tai(Node.Previous);
            while Assigned(Result) and (Result.typ in Metadata) do
              Result:=tai(Result.Previous);
          end;

        begin
          if Op.oper[0]^.typ<>top_reg then Exit;
          Temp:=Op.oper[0]^.reg;
          if SuperRegistersEqual(Temp,Op.oper[1]^.reg) then Exit;
          Load:=Previous(Op);
          if Assigned(Load) and MatchInstruction(Load,A_MOVAPD,A_MOVAPS,[]) and
             (taicpu(Load).oper[0]^.typ=top_reg) and MatchOperand(taicpu(Load).oper[1]^,Op.oper[1]^) and
             not SuperRegistersEqual(Temp,taicpu(Load).oper[0]^.reg) then
            Load:=Previous(Load);
          if not Assigned(Load) or not MatchInstruction(Load,MovOp,[]) or
             (taicpu(Load).ops<>2) or (taicpu(Load).oper[0]^.typ<>top_ref) or
             not MatchOperand(taicpu(Load).oper[1]^,Temp) then Exit;
          { AVX can overwrite the snapshot register with the result. }
          if not MatchOperand(Op.oper[Op.ops-1]^,Temp) and not Assigned(FindRegDeAlloc(Temp,tai(Op.Next))) then Exit;
          Store:=tai(Op.Next);
          while Assigned(Store) and (Store.typ in Metadata) do
            Store:=tai(Store.Next);
          if not Assigned(Store) or not MatchInstruction(Store,MovOp,[]) or
             (taicpu(Store).ops<>2) or not MatchOperand(taicpu(Store).oper[0]^,Op.oper[Op.ops-1]^) or
             not MatchOperand(taicpu(Store).oper[1]^,taicpu(Load).oper[0]^) then Exit;
          Op.loadoper(0,taicpu(Load).oper[0]^);
          RemoveInstruction(Load);
        end;

      begin
        result := false;
        case p.typ of
          ait_label:
            Result:=PostPeepholeOptLoopAddress(p);
          ait_instruction:
            begin
              case taicpu(p).opcode of
                A_MOV:
                  begin
                    Result:=PostPeepholeOptImm64(p);
                    if not Result then
                      Result:=PostPeepholeOptMov(p);
                  end;
                A_MINSD,A_MAXSD: FoldMinMaxLoad(taicpu(p),A_MOVSD);
                A_MINSS,A_MAXSS: FoldMinMaxLoad(taicpu(p),A_MOVSS);
                A_VMINSD,A_VMAXSD: FoldMinMaxLoad(taicpu(p),A_VMOVSD);
                A_VMINSS,A_VMAXSS: FoldMinMaxLoad(taicpu(p),A_VMOVSS);
                A_Jcc:
                  begin
                    Result:=PostFloatParity(p);
                    if not Result then
                      Result:=PostSelectWidth(p);
                  end;
                A_AND:
                  Result:=PostPeepholeOptAnd(p);
                A_MOVSX,
                A_MOVSXD:
                  Result:=PostPeepholeOptMOVSX(p);
                A_MOVZX:
                  Result:=PostPeepholeOptMovzx(p);
                A_CMP:
                  Result:=PostPeepholeOptCmp(p);
                A_OR,
                A_TEST:
                  Result:=PostPeepholeOptTestOr(p);
                A_XOR:
                  Result:=PostPeepholeOptXor(p);
                A_CALL:
                  Result:=PostPeepholeOptCall(p);
                A_LEA:
                  Result:=PostPeepholeOptLea(p);
                A_PUSH:
                  Result:=PostPeepholeOptPush(p);
                A_SHR:
                  Result:=PostPeepholeOptShr(p);
                A_ADD,
                A_SUB:
                  Result:=PostPeepholeOptADDSUB(p);
                A_RET:
                  Result:=PostPeepholeOptRET(p);
                A_VPXOR:
                  Result:=PostPeepholeOptVPXOR(p);
                A_SARX,
                A_SHLX,
                A_SHRX:
                  Result:=PostPeepholeOptSARXSHLXSHRX(p);
                A_RORX:
                  Result:=PostPeepholeOptRORX(p);
                else
                  ;
              end;

              { Optimise any reference-type operands (if Result is True, the
                instruction will be checked on the next iteration) }
              if not Result then
                OptimizeRefs(taicpu(p));

            end;
          else
            ;
        end;
        { If this flag is set, something was optimised ahead of p, so move
          ahead by 1 instruction but treat as if Result was set to True }
        if aoc_ForceNewIteration in OptsToCheck then
          begin
            Exclude(OptsToCheck, aoc_ForceNewIteration);

            if not Result then
              begin
                if (p.typ in SkipInstr) then
                  UpdateUsedRegs(p);

                p := tai(p.Next);
                Result := True;
              end;
          end;
      end;


begin
  casmoptimizer := TCpuAsmOptimizer;
end.

