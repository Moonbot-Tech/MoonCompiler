{
    Copyright (c) 1998-2002 by Florian Klaempfl

    Common x86 support for call nodes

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
unit nx86cal;

{$i fpcdefs.inc}

interface

{ $define AnsiStrRef}

    uses
      symdef,
      cgutils,
      ncgcal,parabase;

    type

       { tx86callnode }

       tx86callnode = class(tcgcallnode)
        protected
         procedure do_release_unused_return_value;override;
{$ifdef x86_64}
         procedure extra_post_call_code;override;
{$endif x86_64}
         procedure set_result_location(realresdef: tstoreddef);override;
         function can_call_ref(var ref: treference):boolean;override;
         function do_call_ref(ref: treference): tcgpara;override;
       end;


implementation

    uses
      globtype,cgobj,symconst,
      cgbase,cpubase,cgx86,cga,aasmdata,aasmcpu,
      hlcgobj,aasmtai,paramgr,ncal;


{*****************************************************************************
                             TX86CALLNODE
*****************************************************************************}

{$ifdef x86_64}
    procedure tx86callnode.extra_post_call_code;
      var
        ins: taicpu;
        i: longint;
        loc: pcgparalocation;
      begin
        inherited;
        if (cnf_uses_varargs in callnodeflags) or
           (procdefinition.procoptions*[po_varargs,po_assembler]<>[]) or
           not assigned(current_asmdata.CurrAsmList.last) or
           (tai(current_asmdata.CurrAsmList.last).typ<>ait_instruction) then
          exit;
        ins:=taicpu(current_asmdata.CurrAsmList.last);
        if ins.opcode<>A_CALL then
          exit;
        ins.call_int_reads:=[0..first_int_imreg-1]-
          paramanager.get_volatile_registers_int(procdefinition.proccalloption);
        ins.call_int_arg_wide_reads:=[];
        for i:=0 to high(paralocs) do
          begin
            loc:=paralocs[i]^.location;
            while assigned(loc) do
              begin
                if (loc^.loc in [LOC_REGISTER,LOC_CREGISTER]) and
                   (getregtype(loc^.register)=R_INTREGISTER) then
                  begin
                    include(ins.call_int_reads,getsupreg(loc^.register));
                    if (getsubreg(loc^.register)=R_SUBQ) or
                      (getsubreg(loc^.register)=R_SUBWHOLE) then
                      include(ins.call_int_arg_wide_reads,getsupreg(loc^.register));
                  end;
                loc:=loc^.next;
              end;
          end;
        ins.call_int_reads_known:=true;
      end;
{$endif x86_64}


    procedure tx86callnode.do_release_unused_return_value;
      begin
        case location.loc of
          LOC_FPUREGISTER :
             begin
               { release FPU stack }
               emit_reg(A_FSTP,S_NO,NR_FPU_RESULT_REG);
               tcgx86(cg).dec_fpu_stack;
             end
          else
            inherited do_release_unused_return_value;
        end;
      end;


  procedure tx86callnode.set_result_location(realresdef: tstoreddef);
    begin
      if (retloc.location^.loc=LOC_FPUREGISTER) then
        begin
          tcgx86(cg).inc_fpu_stack;
          location_reset(location,LOC_FPUREGISTER,retloc.location^.size);
          location.register:=retloc.location^.register;
        end
      else
        inherited set_result_location(realresdef);
    end;


  function tx86callnode.can_call_ref(var ref: treference): boolean;
    const
{$if defined(i386)}
      save_all_regs=[pocall_far16,pocall_oldfpccall];
{$else}
      save_all_regs=[];
{$endif}
    begin
      tcgx86(cg).make_simple_ref(current_asmdata.CurrAsmList,ref);
      { do not use a ref. for calling conventions which allocate all registers, the reg. allocator cannot handle this, see
        also issue #28639, I were not able to create a simple example though to cause the resulting endless spilling }
      result:=((getsupreg(ref.base)<first_int_imreg) and (getsupreg(ref.index)<first_int_imreg)) or
              not(procdefinition.proccalloption in save_all_regs);
    end;


  function tx86callnode.do_call_ref(ref: treference): tcgpara;
    begin
      current_asmdata.CurrAsmList.concat(taicpu.op_ref(A_CALL,S_NO,ref));
      result:=hlcg.get_call_result_cgpara(procdefinition,typedef)
    end;

end.
