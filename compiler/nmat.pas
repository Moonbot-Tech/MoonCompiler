{
    Copyright (c) 2000-2005 by Florian Klaempfl

    Type checking and register allocation for math nodes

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
unit nmat;

{$i fpcdefs.inc}

interface

    uses
       node,symtype;

    type
       TModDivNodeFlag = (
         mdnf_isomod,
         mdnf_narrowed_u32
       );

       TModDivNodeFlags = set of TModDivNodeFlag;

       tmoddivnode = class(tbinopnode)
          moddivnodeflags : TModDivNodeFlags;
          constructor create(t:tnodetype;l,r : tnode); override;
          constructor ppuload(t:tnodetype;ppufile:tcompilerppufile);override;
          procedure ppuwrite(ppufile:tcompilerppufile);override;
          function pass_1 : tnode;override;
          function pass_typecheck:tnode;override;
          function simplify(forinline : boolean) : tnode;override;
          function dogetcopy : tnode;override;
    {$ifdef DEBUG_NODE_XML}
          procedure XMLPrintNodeInfo(var T: Text); override;
    {$endif DEBUG_NODE_XML}
         protected
          { override the following if you want to implement }
          { parts explicitely in the code generator (JM)    }
          function use_moddiv64bitint_helper: boolean; virtual;
          function first_moddiv64bitint: tnode; virtual;
          { lowers 128 bit div/mod to helper calls }
          function first_moddiv128bitint: tnode; virtual;
          function firstoptimize: tnode; virtual;
          function first_moddivint: tnode; virtual;
       end;
       tmoddivnodeclass = class of tmoddivnode;

       tshlshrnode = class(tbinopnode)
          function pass_1 : tnode;override;
          function pass_typecheck:tnode;override;
          function simplify(forinline : boolean) : tnode;override;
{$if not defined(cpu64bitalu) and not defined(cpuhighleveltarget)}
          { override the following if you want to implement }
          { parts explicitely in the code generator (CEC)
            Should return nil, if everything will be handled
            in the code generator
          }
          function first_shlshr64bitint: tnode; virtual;
{$endif not cpu64bitalu and not cpuhighleveltarget}
          { override and return false if the code generator inlines
            128 bit shifts }
          function use_generic_int128ops: boolean; virtual;
       end;
       tshlshrnodeclass = class of tshlshrnode;

       tunaryminusnode = class(tunarynode)
          unparenthesizedsign : boolean;
          constructor create(expr : tnode);virtual;
          constructor ppuload(t:tnodetype;ppufile:tcompilerppufile);override;
          procedure ppuwrite(ppufile:tcompilerppufile);override;
          function dogetcopy : tnode;override;
          function docompare(p: tnode) : boolean;override;
          function pass_1 : tnode;override;
          function pass_typecheck:tnode;override;
          function simplify(forinline : boolean) : tnode;override;
          { override and return false if the code generator inlines
            128 bit negation }
          function use_generic_int128ops: boolean; virtual;
       end;
       tunaryminusnodeclass = class of tunaryminusnode;

       tunaryplusnode = class(tunarynode)
         constructor create(expr : tnode);virtual;
         function pass_1 : tnode;override;
         function pass_typecheck:tnode;override;
       end;
       tunaryplusnodeclass = class of tunaryplusnode;

       tnotnode = class(tunarynode)
          constructor create(expr : tnode);virtual;
          function pass_1 : tnode;override;
          function pass_typecheck:tnode;override;
          function simplify(forinline : boolean) : tnode;override;
          { override and return false if the code generator inlines
            128 bit bitwise not }
          function use_generic_int128ops: boolean; virtual;
       {$ifdef state_tracking}
          function track_state_pass(exec_known:boolean):boolean;override;
       {$endif}
       end;
       tnotnodeclass = class of tnotnode;

    var
       cmoddivnode : tmoddivnodeclass = tmoddivnode;
       cshlshrnode : tshlshrnodeclass = tshlshrnode;
       cunaryminusnode : tunaryminusnodeclass = tunaryminusnode;
       cunaryplusnode : tunaryplusnodeclass = tunaryplusnode;
       cnotnode : tnotnodeclass = tnotnode;

    { Mixed Delphi operations expose Int64 for overloads but can feed
      unsigned arithmetic until a cast or a store selects the final type. }
    function is_mixed_u64_result(n: tnode): boolean;
    function signed_complement(n: tnode): tnode;

implementation

    uses
      systems,
      verbose,globals,cutils,compinnr,
      globtype,constexp,
      symconst,symdef,symcpu,
      defcmp,defutil,
      htypechk,pass_1,
      cgbase,
      ncon,ncnv,ncal,nadd,nld,nbas,nflw,ninl,
      nutils,ppu;

{****************************************************************************
                              TMODDIVNODE
 ****************************************************************************}


    function is_mixed_u64_result(n: tnode): boolean;
      begin
        if not is_s64bitint(n.resultdef) then
          exit(false);
        if n.nodetype=typeconvn then
          exit(tcnf_unsigned_eval in ttypeconvnode(n).convnodeflags);
        if nf_explicit in n.flags then
          exit(false);
        case n.nodetype of
          modn,divn:
            result:=is_u64bitint(tmoddivnode(n).left.resultdef);
          shln,shrn,notn:
            result:=is_mixed_u64_result(tunarynode(n).left);
          else
            result:=false;
        end;
      end;

    constructor tmoddivnode.create(t:tnodetype;l,r : tnode);
      begin
        inherited create(t, l, r);
        moddivnodeflags:=[];
      end;


    constructor tmoddivnode.ppuload(t:tnodetype;ppufile:tcompilerppufile);
      begin
        inherited ppuload(t, ppufile);
        ppufile.getset(tppuset1(moddivnodeflags));
      end;


    procedure tmoddivnode.ppuwrite(ppufile:tcompilerppufile);
      begin
        inherited ppuwrite(ppufile);
        ppufile.putset(tppuset1(moddivnodeflags));
      end;


    function tmoddivnode.simplify(forinline : boolean):tnode;
      var
        rv,lv,lowvalue,highvalue : tconstexprint;
        hp: tnode;
      begin
        result:=nil;

        if is_constintnode(right) then
          begin
            rv:=tordconstnode(right).value;
            if rv = 1 then
              begin
                { Reducing X mod 1 to zero removes X completely.  Calls,
                  volatile accesses and runtime checks are observable even
                  though the numeric result is known. }
                if (nodetype=modn) and
                   might_have_sideeffects(left,[mhs_exceptions]) then
                  exit;
                { Delphi chooses the promoted operation type below. Keep the
                  live identity node until that type has been selected. }
                if (m_delphi in current_settings.modeswitches) and not forinline and not is_constintnode(left) and
                   (not assigned(resultdef) or (tnf_unsigned_subset in transientflags) or
                    (is_u64bitint(left.resultdef) and is_s64bitint(resultdef)) or
                    (nodetype=modn)) then
                  exit;
                case nodetype of
                  modn:
                    result := cordconstnode.create(0,left.resultdef,true);
                  divn:
                    begin
                      result:=left.getcopy;
                      if result.nodetype=ordconstn then
                        tordconstnode(result).delphisign:=ds_none;
                    end;
                  else
                    internalerror(2019050518);
                end;
                if assigned(resultdef) and (result.resultdef<>resultdef) then
                  inserttypeconv_explicit(result,resultdef)
                else if assigned(resultdef) and not (tnf_unsigned_subset in transientflags) then
                  exclude(result.transientflags,tnf_unsigned_subset);
                exit;
              end;
            if rv = 0 then
              begin
                { if the node is derived from a generic const parameter
                  then don't issue an error }
                if not (nf_generic_para in flags) then
                  Message(parser_e_division_by_zero);
                { recover }
                tordconstnode(right).value := 1;
              end;
            { For a live UInt64 dividend Delphi interprets -1 as High(UInt64).
              Leave literal expressions to the source constant evaluator. }
            if (rv=-1) and (m_delphi in current_settings.modeswitches) and not assigned(resultdef) and
               (is_u64bitint(left.resultdef) or is_mixed_u64_result(left)) and not is_constintnode(left) then
              exit;
            { the following simplification is also required for correctness
              on x86, as its transformation of divisions by constants to
              multiplications and shifts does not handle -1 correctly }
            if (rv=-1) and
               (nodetype=divn) then
              begin
                result:=cunaryminusnode.create(left);
                left:=nil;
                exit;
              end;
            if (mdnf_isomod in moddivnodeflags) and
              (rv<=0) then
               begin
                 Message(cg_e_mod_only_defined_for_pos_quotient);
                 { recover }
                 tordconstnode(right).value := 1;
               end
            else if (rv=-1) and
              (nodetype=modn) and
              not might_have_sideeffects(left,[mhs_exceptions]) then
              begin
                if not forinline and (m_delphi in current_settings.modeswitches) and not is_constintnode(left) then
                  exit;
                result:=cordconstnode.create(0,left.resultdef,true);
                exit;
              end;
            if (nodetype=divn) and (left.nodetype=divn) and is_constintnode(tmoddivnode(left).right) and
              { we need a type and the types must be consistent }
              assigned(resultdef) and
              (compare_defs(resultdef,left.resultdef,nothingn)=te_exact) and
              (is_signed(tmoddivnode(left).left.resultdef)=is_signed(left.resultdef)) then
              begin
                { Combining nested constant divisors is valid only when their
                  product is representable in the division domain.  Building
                  a synthetic multiply node first can overflow, wrap to zero
                  and even diagnose division by zero for a valid source tree. }
                lv:=rv*tordconstnode(tmoddivnode(left).right).value;
                getrange(resultdef,lowvalue,highvalue);
                if not lv.overflow and (lv>=lowvalue) and (lv<=highvalue) then
                  begin
                    right.free;
                    right:=cordconstnode.create(lv,resultdef,false);
                    hp:=tmoddivnode(left).left.getcopy;
                    left.Free;
                    left:=hp;
                    Result:=getcopy;
                    Result.resultdef:=nil;
                    Result:=ctypeconvnode.create_internal(Result,resultdef);
                    exit;
                  end;
              end;

            { pointer subtractions generate nodes dividing pointer (constants) }
            if is_constintnode(left) or is_constpointernode(left) then
              begin
                { load values }
                lv:=get_int_value(left);
                rv:=get_int_value(right);

                case nodetype of
                  modn:
                    if mdnf_isomod in moddivnodeflags then
                      begin
                        if lv>=0 then
                          result:=create_simplified_ord_const(lv mod rv,resultdef,forinline,false)
                        else
                          if ((-lv) mod rv)=0 then
                            result:=create_simplified_ord_const((-lv) mod rv,resultdef,forinline,false)
                          else
                            result:=create_simplified_ord_const(rv-((-lv) mod rv),resultdef,forinline,false);
                      end
                    else
                      result:=create_simplified_ord_const(lv mod rv,resultdef,forinline,false);
                  divn:
                    result:=create_simplified_ord_const(lv div rv,resultdef,forinline,cs_check_overflow in localswitches);
                  else
                    internalerror(2019050519);
                end;
             end;
          end;
      end;


    function tmoddivnode.dogetcopy: tnode;
      var
        n: tmoddivnode;
      begin
        n:=tmoddivnode(inherited dogetcopy);
        n.moddivnodeflags:=moddivnodeflags;
        result:=n;
      end;


    function tmoddivnode.use_moddiv64bitint_helper: boolean;
      begin
        { not with an ifdef around the call to this routine, because e.g. the
          Java VM has a signed 64 bit division opcode, but not an unsigned
          one }
{$if defined(cpu64bitalu) or defined(cpuhighleveltarget)}
        result:=false;
{$else cpu64bitalu or cpuhighleveltarget}
        result:=
          (left.resultdef.typ=orddef) and
          (right.resultdef.typ=orddef) and
          { include currency as well }
          (is_64bit(left.resultdef) or is_64bit(right.resultdef));
{$endif cpu64bitalu or cpuhighleveltarget}
      end;


    function tmoddivnode.pass_typecheck:tnode;
      var
        else_block,
        hp,t : tnode;
        rd,ld : torddef;
        else_statements,
        statements : tstatementnode;
        result_data : ttempcreatenode;
        nd : torddef;
      begin
         result:=nil;
         typecheckpass(left);
         typecheckpass(right);

         { avoid any problems with type parameters later on }
         if is_typeparam(left.resultdef) or is_typeparam(right.resultdef) then
           begin
             resultdef:=cundefinedtype;
             exit;
           end;

         set_varstate(left,vs_read,[vsf_must_be_valid]);
         set_varstate(right,vs_read,[vsf_must_be_valid]);
         if codegenerror then
           exit;

         { tp procvar support }
         maybe_call_procvar(left,true);
         maybe_call_procvar(right,true);

         { allow operator overloading }
         t:=self;
         if isbinaryoverloaded(t,[]) then
           begin
              result:=t;
              exit;
           end;

         { we need 2 orddefs always }
         if (left.resultdef.typ<>orddef) then
           inserttypeconv(left,sinttype);
         if (right.resultdef.typ<>orddef) then
           inserttypeconv(right,sinttype);
         if codegenerror then
           exit;

         { Try only now to simply constant
           as otherwise you might create
           tconstnode with return type that are
           not compatible with tconst node
           as in bug report 21566 PM }

         { The 128-bit result definition must be selected below before a
           constant result is simplified to a value that fits a smaller type. }
         if not (is_128bitint(left.resultdef) or
                 is_128bitint(right.resultdef)) then
           begin
             result:=simplify(false);
             if assigned(result) then
               exit;
           end;

         rd:=torddef(right.resultdef);
         ld:=torddef(left.resultdef);

         { if one operand is a cardinal and the other is a positive constant, convert the }
         { constant to a cardinal as well so we don't have to do a 64bit division (JM)    }
         { Do the same for qwords and positive constants as well, otherwise things like   }
         { "qword mod 10" are evaluated with int64 as result, which is wrong if the       }
         { "qword" was > high(int64) (JM)                                                 }
         { Additionally, do the same for cardinal/qwords and other positive types, but    }
         { always in a way that a smaller type is converted to a bigger type              }
         { (webtbs/tw8870)                                                                }
         if (m_delphi in current_settings.modeswitches) and
            ((left.transientflags+right.transientflags)*[tnf_unsigned_subset,tnf_unsigned_ordinal]<>[]) and
            (ld.size<=4) and (rd.size<=4) and
            not (tnf_pasbool_ord in (left.transientflags+right.transientflags)) and
            (not is_signed(ld) or (left.transientflags*[tnf_unsigned_subset,tnf_unsigned_ordinal]<>[]) or is_delphi_uint64_adopting_const(left)) and
            (not is_signed(rd) or (right.transientflags*[tnf_unsigned_subset,tnf_unsigned_ordinal]<>[]) or is_delphi_uint64_adopting_const(right)) then
           begin
             if (ld.ordtype=u32bit) or (rd.ordtype=u32bit) then
               resultdef:=u32inttype
             else
               begin
                 resultdef:=s32inttype;
                 include(transientflags,tnf_unsigned_subset);
               end;
             inserttypeconv_explicit(left,u32inttype);
             inserttypeconv_explicit(right,u32inttype);
           end
         else
         { Delphi evaluates div/mod with a UInt64 operand in the UInt64
           domain, even when the other ordinary integer operand is signed. }
         if (m_delphi in current_settings.modeswitches) and
            ((ld.ordtype=u64bit) or (rd.ordtype=u64bit) or
             is_mixed_u64_result(left) or is_mixed_u64_result(right)) and
            not is_128bitint(left.resultdef) and
            not is_128bitint(right.resultdef) then
           begin
              { DCC performs an unsigned operation but exposes Int64 as the
                expression type for genuinely typed mixed signed/UInt64
                operands.  A positive sub-64-bit untyped constant adopts the
                UInt64 operand instead. }
              if (is_signed(ld) and
                  not ((rd.ordtype=u64bit) and
                    is_delphi_uint64_adopting_const(left))) or
                 (is_signed(rd) and
                  not ((ld.ordtype=u64bit) and
                    is_delphi_uint64_adopting_const(right))) then
                resultdef:=s64inttype
              else
                resultdef:=u64inttype;
              { This conversion reinterprets the operand bits, also under R+. }
              inserttypeconv_explicit(left,u64inttype);
              inserttypeconv_explicit(right,u64inttype);
           end
         else if (rd.ordtype in [u8bit,u16bit,u32bit,u64bit,u128bit]) and
            ((is_constintnode(left) and
              (tordconstnode(left).value >= 0) and
              (tordconstnode(left).value <= get_max_value(rd))) or
             (not is_signed(ld) and
              (rd.size >= ld.size))) then
           begin
             if (m_delphi in current_settings.modeswitches) and
               (rd.size<=u32inttype.size) then
               begin
                 if rd.size<u32inttype.size then
                   nd:=torddef(s32inttype)
                 else
                   nd:=rd;
                 inserttypeconv(left,nd);
                 inserttypeconv(right,nd);
               end
             else if rd.size<uinttype.size then
               begin
                 inserttypeconv(left,uinttype);
                 inserttypeconv(right,uinttype);
               end
             else
               inserttypeconv(left,rd);
             resultdef:=right.resultdef;
           end
         else if (ld.ordtype in [u8bit,u16bit,u32bit,u64bit,u128bit]) and
            ((is_constintnode(right) and
              (tordconstnode(right).value >= 0) and
              (tordconstnode(right).value <= get_max_value(ld))) or
             (not is_signed(rd) and
              (ld.size >= rd.size))) then
           begin
             if (m_delphi in current_settings.modeswitches) and
               (ld.size<=u32inttype.size) then
               begin
                 if ld.size<u32inttype.size then
                   nd:=torddef(s32inttype)
                 else
                   nd:=ld;
                 inserttypeconv(left,nd);
                 inserttypeconv(right,nd);
               end
             else if ld.size<uinttype.size then
               begin
                 inserttypeconv(left,uinttype);
                 inserttypeconv(right,uinttype);
               end
             else
               inserttypeconv(right,ld);
             resultdef:=left.resultdef;
           end
         else

         { when there is one currency value, everything is done
           using currency }
         if (ld.ordtype=scurrency) or
            (rd.ordtype=scurrency) then
           begin
             if (ld.ordtype<>scurrency) then
              inserttypeconv(left,s64currencytype);
             if (rd.ordtype<>scurrency) then
              inserttypeconv(right,s64currencytype);
             resultdef:=left.resultdef;
           end
         else
          { when there is one 128bit value, everything is done
            in 128bit }
          if (is_128bitint(left.resultdef) or
              is_128bitint(right.resultdef)) then
           begin
             if is_signed(rd) or is_signed(ld) then
               begin
                  if (ld.ordtype<>s128bit) then
                    inserttypeconv(left,s128inttype);
                  if (rd.ordtype<>s128bit) then
                    inserttypeconv(right,s128inttype);
               end
             else
               begin
                  if (ld.ordtype<>u128bit) then
                    inserttypeconv(left,u128inttype);
                  if (rd.ordtype<>u128bit) then
                    inserttypeconv(right,u128inttype);
               end;
             resultdef:=left.resultdef;
           end
         else
          { when there is one 64bit value, everything is done
            in 64bit }
          if (is_64bitint(left.resultdef) or
              is_64bitint(right.resultdef)) then
           begin
             if is_signed(rd) or is_signed(ld) then
               begin
                  if (ld.ordtype<>s64bit) then
                    inserttypeconv(left,s64inttype);
                  if (rd.ordtype<>s64bit) then
                    inserttypeconv(right,s64inttype);
               end
             else
               begin
                  if (ld.ordtype<>u64bit) then
                    inserttypeconv(left,u64inttype);
                  if (rd.ordtype<>u64bit) then
                    inserttypeconv(right,u64inttype);
               end;
             resultdef:=left.resultdef;
           end
         else
          { is there a larger than the native int? }
          if is_oversizedint(ld) or is_oversizedint(rd) then
           begin
             nd:=get_common_intdef(ld,rd,false);
             if (ld.ordtype<>nd.ordtype) then
               inserttypeconv(left,nd);
             if (rd.ordtype<>nd.ordtype) then
               inserttypeconv(right,nd);
             resultdef:=left.resultdef;
           end
         else
          { when mixing unsigned and signed native ints, convert everything to a larger signed type (JM) }
          if (is_nativeuint(rd) and
              is_signed(ld)) or
             (is_nativeuint(ld) and
              is_signed(rd)) then
           begin
              CGMessage(type_h_mixed_signed_unsigned);
              { get a signed int, larger than the native int }
              nd:=get_common_intdef(torddef(sinttype),torddef(uinttype),false);
              if (ld.ordtype<>nd.ordtype) then
                inserttypeconv(left,nd);
              if (rd.ordtype<>nd.ordtype) then
                inserttypeconv(right,nd);
              resultdef:=left.resultdef;
           end
         else
           begin
              if m_delphi in current_settings.modeswitches then
                begin
                  nd:=get_delphi_int_arithmetic_def(ld,rd);
                  inserttypeconv(right,nd);
                  inserttypeconv(left,nd);
                end
              else
                begin
                  { Make everything always default signed int }
                  if not(rd.ordtype in [torddef(sinttype).ordtype,torddef(uinttype).ordtype]) then
                    inserttypeconv(right,sinttype);
                  if not(ld.ordtype in [torddef(sinttype).ordtype,torddef(uinttype).ordtype]) then
                    inserttypeconv(left,sinttype);
                end;
              resultdef:=right.resultdef;
           end;

         result:=simplify(false);
         if assigned(result) then
           exit;

         { when the result is currency we need some extra code for
           division. this should not be done when the divn node is
           created internally }
         if (nodetype=divn) and
            not(nf_is_currency in flags) and
            is_currency(resultdef) then
          begin
            hp:=caddnode.create(muln,getcopy,cordconstnode.create(10000,s64currencytype,false));
            include(hp.flags,nf_is_currency);
            result:=hp;
          end;

         if (nodetype=modn) and (mdnf_isomod in moddivnodeflags) then
           begin
             result:=internalstatements(statements);
             else_block:=internalstatements(else_statements);
             result_data:=ctempcreatenode.create(resultdef,resultdef.size,tt_persistent,true);

             { right <=0? }
             addstatement(statements,cifnode.create_internal(caddnode.create_internal(lten,right.getcopy,cordconstnode.create(0,resultdef,false)),
               { then: result:=left mod right }
               ccallnode.createintern('fpc_divbyzero',nil),
               nil
               ));

             { prepare else block }
             { result:=(-left) mod right }
             addstatement(else_statements,cassignmentnode.create(ctemprefnode.create(result_data),cmoddivnode.create(modn,cunaryminusnode.create(left.getcopy),right.getcopy)));
             { result<>0? }
             addstatement(else_statements,cifnode.create_internal(caddnode.create_internal(unequaln,ctemprefnode.create(result_data),cordconstnode.create(0,resultdef,false)),
               { then: result:=right-result }
               cassignmentnode.create_internal(ctemprefnode.create(result_data),caddnode.create_internal(subn,right.getcopy,ctemprefnode.create(result_data))),
               nil
               ));

             addstatement(statements,result_data);
             { if left>=0 }
             addstatement(statements,cifnode.create_internal(caddnode.create_internal(gten,left.getcopy,cordconstnode.create(0,resultdef,false)),
               { then: result:=left mod right }
               cassignmentnode.create_internal(ctemprefnode.create(result_data),cmoddivnode.create(modn,left.getcopy,right.getcopy)),
               { else block }
               else_block
               ));

             addstatement(statements,ctempdeletenode.create_normal_temp(result_data));
             addstatement(statements,ctemprefnode.create(result_data));
           end;
      end;


    function tmoddivnode.first_moddivint: tnode;
{$ifdef cpuneedsdivhelper}
      var
        procname: string[31];
      begin
        result := nil;

        { otherwise create a call to a helper }
        if nodetype = divn then
          procname := 'fpc_div_'
        else
          procname := 'fpc_mod_';

        { only qword needs the unsigned code, the
          signed code is also used for currency }
        case torddef(resultdef).ordtype of
          u8bit:
            procname := procname + 'byte';
          s8bit:
            procname := procname + 'shortint';
          u16bit:
            procname := procname + 'word';
          s16bit:
            procname := procname + 'smallint';
          u32bit:
            procname := procname + 'dword';
          s32bit:
            procname := procname + 'longint';
          scurrency:
            procname := procname + 'currency';
          else
            internalerror(2015070501);
        end;

        result := ccallnode.createintern(procname,ccallparanode.create(left,
          ccallparanode.create(right,nil)));
        left := nil;
        right := nil;
        firstpass(result);

        if result.resultdef.typ<>orddef then
          internalerror(2013031701);
        if resultdef.typ<>orddef then
          internalerror(2013031702);
        if torddef(result.resultdef).ordtype <> torddef(resultdef).ordtype then
          inserttypeconv(result,resultdef);
      end;
{$else cpuneedsdivhelper}
      begin
        result:=nil;
      end;
{$endif cpuneedsdiv32helper}


    function tmoddivnode.first_moddiv64bitint: tnode;
      var
        procname: string[31];
      begin
        result := nil;

        { when currency is used set the result of the
          parameters to s64bit, so they are not converted }
        if nf_is_currency in flags then
          begin
            left.resultdef:=s64inttype;
            right.resultdef:=s64inttype;
          end;

        { otherwise create a call to a helper }
        if nodetype = divn then
          procname := 'fpc_div_'
        else
          procname := 'fpc_mod_';
        { only qword needs the unsigned code, the
          signed code is also used for currency }
        if is_signed(resultdef) then
          procname := procname + 'int64'
        else
          procname := procname + 'qword';

        result := ccallnode.createintern(procname,ccallparanode.create(left,
          ccallparanode.create(right,nil)));
        left := nil;
        right := nil;
        firstpass(result);
      end;


    function tmoddivnode.first_moddiv128bitint: tnode;
      var
        procname: string[31];
      begin
        if nodetype = divn then
          procname := 'fpc_div_'
        else
          procname := 'fpc_mod_';
        if is_signed(resultdef) then
          begin
            procname := procname + 'int128';
            inserttypeconv_internal(left,s128inttype);
            inserttypeconv_internal(right,s128inttype);
          end
        else
          begin
            procname := procname + 'uint128';
            inserttypeconv_internal(left,u128inttype);
            inserttypeconv_internal(right,u128inttype);
          end;

        result := ccallnode.createintern(procname,ccallparanode.create(left,
          ccallparanode.create(right,nil)));
        left := nil;
        right := nil;
        firstpass(result);
        if result.resultdef.typ<>orddef then
          internalerror(2026070707);
        if torddef(result.resultdef).ordtype<>torddef(resultdef).ordtype then
          begin
            result:=ctypeconvnode.create_internal(result,resultdef);
            firstpass(result);
          end;
      end;


    function tmoddivnode.firstoptimize: tnode;
      var
        power,shiftval : longint;
        statements : tstatementnode;
        temp,resulttemp : ttempcreatenode;
        hp,
        masknode : tnode;
        invertsign: Boolean;

        function is_u32_to_u64_conversion(n: tnode): boolean;
          begin
            result:=(n.nodetype=typeconvn) and
              (ttypeconvnode(n).convtype=tc_int_2_int) and
              (n.resultdef.typ=orddef) and
              (torddef(n.resultdef).ordtype=u64bit) and
              (ttypeconvnode(n).left.resultdef.typ=orddef) and
              (torddef(ttypeconvnode(n).left.resultdef).ordtype=u32bit);
          end;

      begin
        result := nil;

        { Division and remainder of two zero-extended 32-bit unsigned
          values have a 32-bit result. Keep the public UInt64 type, but sink
          the extensions below the operation after type checking has
          stabilised the tree. Rewriting during type checking allows the
          surrounding conversion simplifier to rebuild the original shape. }
        if (resultdef.typ=orddef) and
          (torddef(resultdef).ordtype=u64bit) and
          not(mdnf_narrowed_u32 in moddivnodeflags) and
          is_u32_to_u64_conversion(left) and
          is_u32_to_u64_conversion(right) then
          begin
            include(moddivnodeflags,mdnf_narrowed_u32);
            hp:=cmoddivnode.create(nodetype,
              ttypeconvnode(left).left.getcopy,
              ttypeconvnode(right).left.getcopy);
            tmoddivnode(hp).moddivnodeflags:=moddivnodeflags;
            result:=ctypeconvnode.create_internal(hp,resultdef);
            firstpass(result);
            exit;
          end;

        { divide/mod a number by a constant which is a power of 2? }
        { 128 bit is handled by helpers, the masks below are 64 bit only }
        if (right.nodetype = ordconstn) and
          not is_128bit(resultdef) and
          isabspowerof2(tordconstnode(right).value,power) and
{$if defined(cpu64bitalu) or defined(cpuhighleveltarget)}
          { for 64 bit, we leave the optimization to the cg - except the
            signed modulus: no cg handles it, it would fall back to idiv }
            (((nodetype=modn) and not(mdnf_isomod in moddivnodeflags)) or
             not is_signed(resultdef)) then
{$else cpu64bitalu or cpuhighleveltarget}
           (((nodetype=divn) and is_oversizedord(resultdef)) or
            (nodetype=modn) or
            not is_signed(resultdef)) then
{$endif cpu64bitalu or cpuhighleveltarget}
          begin
            if nodetype=divn then
              begin
                if is_signed(resultdef) then
                  begin
                    invertsign:=tordconstnode(right).value<0;
                    if is_64bitint(left.resultdef) then
                      if not (cs_opt_size in current_settings.optimizerswitches) then
                        shiftval:=63
                      else
                        { the shift code is a lot bigger than the call to }
                        { the divide helper                               }
                        exit
                    else
                      shiftval:=left.resultdef.size*8-1;

                    result:=internalstatements(statements);
                    temp:=ctempcreatenode.create(left.resultdef,left.resultdef.size,tt_persistent,true);
                    resulttemp:=ctempcreatenode.create(resultdef,resultdef.size,tt_persistent,true);
                    addstatement(statements,resulttemp);
                    addstatement(statements,temp);
                    addstatement(statements,cassignmentnode.create(ctemprefnode.create(temp),
                     left));
                    left:=nil;

                    { masknode is (sar(temp,shiftval) and ((1 shl power)-1))
                      for power=1 (i.e. division by 2), masknode is simply (temp shr shiftval)}
                    if power=1 then
                      masknode:=
                        cshlshrnode.create(shrn,
                          ctemprefnode.create(temp),
                          cordconstnode.create(shiftval,u8inttype,false)
                        )
                    else
                      masknode:=
                        caddnode.create(andn,
                          cinlinenode.create(in_sar_x_y,false,
                            ccallparanode.create(cordconstnode.create(shiftval,u8inttype,false),
                            ccallparanode.create(ctemprefnode.create(temp),nil))
                          ),
                          cordconstnode.create(tcgint((qword(1) shl power)-1),
                            right.resultdef,false)
                        );

                    if invertsign then
                      addstatement(statements,cassignmentnode.create(ctemprefnode.create(resulttemp),
                        cunaryminusnode.create(
                          cinlinenode.create(in_sar_x_y,false,
                            ccallparanode.create(cordconstnode.create(power,u8inttype,false),
                            ccallparanode.create(caddnode.create(addn,ctemprefnode.create(temp),
                              masknode),nil
                            )))))
                      )
                    else
                      addstatement(statements,cassignmentnode.create(ctemprefnode.create(resulttemp),
                        cinlinenode.create(in_sar_x_y,false,
                          ccallparanode.create(cordconstnode.create(power,u8inttype,false),
                          ccallparanode.create(caddnode.create(addn,ctemprefnode.create(temp),
                            masknode),nil
                          ))))
                      );
                    addstatement(statements,ctempdeletenode.create(temp));
                    addstatement(statements,ctempdeletenode.create_normal_temp(resulttemp));
                    addstatement(statements,ctemprefnode.create(resulttemp));
                    right.Free;
                    right := nil;
                  end
                else
                  begin
                    tordconstnode(right).value:=power;
                    result:=cshlshrnode.create(shrn,left,right)
                  end;
              end
            else if is_signed(left.resultdef) then    { signed modulus }
              begin
                if (cs_opt_size in current_settings.optimizerswitches) then
                  exit;

                shiftval:=left.resultdef.size*8-1;
                tordconstnode(right).value.uvalue:=qword((qword(1) shl power)-1);

                result:=internalstatements(statements);
                temp:=ctempcreatenode.create(left.resultdef,left.resultdef.size,tt_persistent,true);
                resulttemp:=ctempcreatenode.create(resultdef,resultdef.size,tt_persistent,true);
                addstatement(statements,resulttemp);
                addstatement(statements,temp);
                addstatement(statements,cassignmentnode.create(ctemprefnode.create(temp),left));
                { mask:=sar(left,sizeof(left)*8-1) and ((1 shl power)-1); }
                if power=1 then
                  masknode:=
                    cshlshrnode.create(shrn,
                      ctemprefnode.create(temp),
                      cordconstnode.create(shiftval,u8inttype,false)
                    )
                else
                  masknode:=
                    caddnode.create(andn,
                      cinlinenode.create(in_sar_x_y,false,
                        ccallparanode.create(cordconstnode.create(shiftval,u8inttype,false),
                        ccallparanode.create(ctemprefnode.create(temp),nil))
                      ),
                      cordconstnode.create(tcgint((qword(1) shl power)-1),
                        right.resultdef,false)
                    );
                addstatement(statements,cassignmentnode.create(ctemprefnode.create(resulttemp),masknode));

                { result:=((left+mask) and right)-mask; }
                addstatement(statements,cassignmentnode.create(ctemprefnode.create(resulttemp),
                  caddnode.create(subn,
                    caddnode.create(andn,
                      right,
                      caddnode.create(addn,
                        ctemprefnode.create(temp),
                        ctemprefnode.create(resulttemp))),
                  ctemprefnode.create(resulttemp))
                ));

                addstatement(statements,ctempdeletenode.create(temp));
                addstatement(statements,ctempdeletenode.create_normal_temp(resulttemp));
                addstatement(statements,ctemprefnode.create(resulttemp));
              end
            else
              begin
                tordconstnode(right).value.uvalue:=qword((qword(1) shl power)-1);
                result := caddnode.create(andn,left,right);
                if is_signed(resultdef) then
                  result:=ctypeconvnode.create_internal(result,resultdef);
              end;
            { left and right are reused }
            left := nil;
            right := nil;
            firstpass(result);
            exit;
          end;

        { signed modulus by any other constant: no direct reduction exists,
          so rewrite x mod C into x - (x div C) * C - the division then
          takes the reciprocal (magic multiply) path instead of idiv.
          q*C = x - r never overflows, |r| < |C|.  Values 0, 1 and -1 are
          already folded by simplify. }
        if (right.nodetype = ordconstn) and
          (nodetype=modn) and
          is_signed(left.resultdef) and
          not(mdnf_isomod in moddivnodeflags) and
          not is_128bit(resultdef) and
          not use_moddiv64bitint_helper and
          not(cs_opt_size in current_settings.optimizerswitches) then
          begin
            { a dividend with a read through memory, a division or a check
              goes through the temp: common subexpression elimination does
              not share such a subtree with a 'x div C' of another statement,
              and the copy only repeats it }
            if not might_have_sideeffects(left,[mhs_exceptions,mhs_memory_reads]) then
              begin
                { build the division from a plain copy of the dividend: the
                  subtree then matches a neighbouring 'x div C' textually and
                  CSE folds the two divisions into one }
                result:=caddnode.create_internal(subn,
                  left,
                  caddnode.create_internal(muln,
                    cmoddivnode.create(divn,left.getcopy,right),
                    right.getcopy));
              end
            else
              begin
                result:=internalstatements(statements);
                temp:=ctempcreatenode.create(left.resultdef,left.resultdef.size,tt_persistent,true);
                resulttemp:=ctempcreatenode.create(resultdef,resultdef.size,tt_persistent,true);
                addstatement(statements,resulttemp);
                addstatement(statements,temp);
                addstatement(statements,cassignmentnode.create(ctemprefnode.create(temp),left));
                addstatement(statements,cassignmentnode.create(ctemprefnode.create(resulttemp),
                  caddnode.create_internal(subn,
                    ctemprefnode.create(temp),
                    caddnode.create_internal(muln,
                      cmoddivnode.create(divn,ctemprefnode.create(temp),right),
                      right.getcopy))));
                addstatement(statements,ctempdeletenode.create(temp));
                addstatement(statements,ctempdeletenode.create_normal_temp(resulttemp));
                addstatement(statements,ctemprefnode.create(resulttemp));
              end;
            left := nil;
            right := nil;
            firstpass(result);
            exit;
          end;
      end;


    function tmoddivnode.pass_1 : tnode;
      begin
         result:=order_checked_operands(self);
         if assigned(result) then
           exit;
         firstpass(left);
         firstpass(right);
         if codegenerror then
           exit;

         { Try to optimize mod/div }
         result := firstoptimize;
         if assigned(result) then
           exit;

         { 128bit }
         if is_128bit(resultdef) then
           begin
             result := first_moddiv128bitint;
             if not assigned(result) then
               internalerror(2026070708);
             exit;
           end;

         { 64bit }
         if use_moddiv64bitint_helper then
           begin
             result := first_moddiv64bitint;
             if assigned(result) then
               exit;
             expectloc:=LOC_REGISTER;
           end
         else
           begin
             result := first_moddivint;
             if assigned(result) then
               exit;
           end;
         expectloc:=LOC_REGISTER;
      end;

{$ifdef DEBUG_NODE_XML}
    procedure TModDivNode.XMLPrintNodeInfo(var T: Text);
      var
        i: TModDivNodeFlag;
        First: Boolean;
      begin
        inherited XMLPrintNodeInfo(T);
        First := True;
        for i in moddivnodeflags do
          begin
            if First then
              begin
                Write(T, ' moddivnodeflags="', i);
                First := False;
              end
            else
              Write(T, ',', i)
          end;
        if not First then
          Write(T, '"');
      end;
{$endif DEBUG_NODE_XML}

{****************************************************************************
                              TSHLSHRNODE
 ****************************************************************************}

    function tshlshrnode.simplify(forinline : boolean):tnode;
      var
        lvalue, rvalue, mask : Tconstexprint;
        rangedef: tdef;
        size: longint;
        targetshift: boolean;
      begin
        result:=nil;
        targetshift:=forinline or
          ((m_delphi in current_settings.modeswitches) and
           ({$ifdef aarch64}(target_info.system=system_aarch64_darwin) or {$endif}
            (target_info.cpu in [cpu_i386,cpu_x86_64])));
        { constant folding }
        if is_constintnode(right) then
          begin
            if targetshift then
              begin
                case resultdef.size of
                  1,2,4:
                    rvalue:=tordconstnode(right).value and byte($1f);
                  8:
                    rvalue:=tordconstnode(right).value and byte($3f);
                  16:
                    rvalue:=tordconstnode(right).value and byte($7f);
                  else
                    internalerror(2013122302);
                end;
              end
            else
              rvalue:=tordconstnode(right).value;
            if is_constintnode(left) then
               begin
                 lvalue:=tordconstnode(left).value;
                 getrangedefmasksize(resultdef, rangedef, mask, size);
                 { shr is an unsigned operation, so cut off upper bits }
                 if targetshift then
                   lvalue:=lvalue and mask;
                 { 128 bit types shift over the full payload, the operators
                   keep the historical 64 bit window }
                 case nodetype of
                    shrn:
                      if is_128bitint(resultdef) then
                        lvalue:=shr128(lvalue,rvalue)
                      else
                        lvalue:=lvalue shr rvalue;
                    shln:
                      if is_128bitint(resultdef) then
                        lvalue:=shl128(lvalue,rvalue)
                      else
                        lvalue:=lvalue shl rvalue;
                    else
                      internalerror(2019050517);
                 end;
                 { discard shifted-out bits (shl never triggers overflow/range errors) }
                 if targetshift and
                    (nodetype=shln) then
                   lvalue:=lvalue and mask;
                 result:=create_simplified_ord_const(lvalue,resultdef,targetshift,false);
               end
            else if rvalue=0 then
              begin
                result:=left;
                left:=nil;
              end
            { optimize "a shl n1 shl n2" and "a shr n1 shr n2" }
            else if (nodetype=left.nodetype) and is_constintnode(tshlshrnode(left).right) and
              { do not overflow the variable being shifted }
              (tordconstnode(right).value+tordconstnode(tshlshrnode(left).right).value<tshlshrnode(left).left.resultdef.size*8) then
              begin
                result:=left;
                left:=nil;
                tordconstnode(tshlshrnode(result).right).value:=tordconstnode(tshlshrnode(result).right).value+tordconstnode(right).value;
              end;
          end
        else if is_constintnode(left) then
          begin
            lvalue:=tordconstnode(left).value;
            if forinline then
              begin
                getrangedefmasksize(resultdef, rangedef, mask, size);
                lvalue:=lvalue and mask;
              end;
            { '0 shl x' and '0 shr x' are 0 }
            if (lvalue=0) and (forinline or not (m_delphi in current_settings.modeswitches)) and
               not might_have_sideeffects(right,[mhs_exceptions]) then
              result:=cordconstnode.create(0,resultdef,true);
          end;
      end;


    function tshlshrnode.pass_typecheck:tnode;
      var
         t : tnode;
      begin
         result:=nil;
         typecheckpass(left);
         typecheckpass(right);

         { avoid any problems with type parameters later on }
         if is_typeparam(left.resultdef) or is_typeparam(right.resultdef) then
           begin
             resultdef:=cundefinedtype;
             exit;
           end;

         set_varstate(right,vs_read,[vsf_must_be_valid]);
         set_varstate(left,vs_read,[vsf_must_be_valid]);
         if codegenerror then
           exit;

         { tp procvar support }
         maybe_call_procvar(left,true);
         maybe_call_procvar(right,true);

         { allow operator overloading }
         t:=self;
         if isbinaryoverloaded(t,[]) then
           begin
              result:=t;
              exit;
           end;

{$ifdef SUPPORT_MMX}
         if (cs_mmx in current_settings.localswitches) and
           is_mmx_able_array(left.resultdef) and
           ((is_mmx_able_array(right.resultdef) and
             equal_defs(left.resultdef,right.resultdef)
            ) or is_constintnode(right)) then
           begin
             if not(mmx_type(left.resultdef) in [mmxu16bit,mmxs16bit,mmxfixed16,mmxu32bit,mmxs32bit,mmxu64bit,mmxs64bit]) then
               CGMessage3(type_e_operator_not_supported_for_types,node2opstr(nodetype),left.resultdef.typename,right.resultdef.typename);
             if not(is_mmx_able_array(right.resultdef)) then
               inserttypeconv(right,sinttype);
           end
         else
{$endif SUPPORT_MMX}
           begin
             { calculations for ordinals < 32 bit have to be done in
               32 bit for backwards compatibility. That way 'shl 33' is
               the same as 'shl 1'. It's ugly but compatible with delphi/tp/gcc }
             if (not is_64bit(left.resultdef)) and
                (not is_128bit(left.resultdef)) and
                (torddef(left.resultdef).ordtype<>u32bit) then
               begin
                 { keep signedness of original type }
                 if (m_delphi in current_settings.modeswitches) and is_integer(left.resultdef) and
                    (((left.resultdef.size<4) and not is_signed(left.resultdef)) or
                     (not is_constintnode(right) and is_delphi_uint64_adopting_const(left)) or
                     (tnf_unsigned_subset in left.transientflags)) then
                   include(transientflags,tnf_unsigned_subset);
                 if is_signed(left.resultdef) or (tnf_unsigned_subset in transientflags) then
                   begin
{$if defined(cpu64bitalu) or defined(cpu32bitalu)}
                     inserttypeconv(left,s32inttype)
{$elseif defined(cpu16bitalu) or defined(cpu8bitalu)}
                     inserttypeconv(left,get_common_intdef(torddef(left.resultdef),torddef(sinttype),true));
{$else}
                     internalerror(2013031301);
{$endif}
                   end
                 else
                   begin
{$if defined(cpu64bitalu) or defined(cpu32bitalu)}
                     inserttypeconv(left,u32inttype);
{$elseif defined(cpu16bitalu) or defined(cpu8bitalu)}
                     inserttypeconv(left,get_common_intdef(torddef(left.resultdef),torddef(uinttype),true));
{$else}
                     internalerror(2013031302);
{$endif}
                   end
               end;

             { The shift count only supplies low bits. A runtime UInt64 is
               not an assignment to NativeInt and must not trap under R+. }
             if (m_delphi in current_settings.modeswitches) and is_64bitint(sinttype) and
                is_u64bitint(right.resultdef) and not is_constintnode(right) then
               inserttypeconv_explicit(right,sinttype)
             else
               inserttypeconv(right,sinttype);
           end;

         resultdef:=left.resultdef;

         result:=simplify(false);
         if assigned(result) then
           exit;
      end;


{$if not defined(cpu64bitalu) and not defined(cpuhighleveltarget)}
    function tshlshrnode.first_shlshr64bitint: tnode;
      var
        procname: string[31];
      begin
        result := nil;
        { Normally already done below, but called again,
          just in case it is called directly }
        firstpass(left);
        { otherwise create a call to a helper }
        if is_signed(left.resultdef) then
          procname:='int64'
        else
          procname:='qword';
        if nodetype = shln then
          procname := 'fpc_shl_'+procname
        else
          procname := 'fpc_shr_'+procname;
        { this order of parameters works at least for the arm,
          however it should work for any calling conventions (FK) }
        result := ccallnode.createintern(procname,ccallparanode.create(right,
          ccallparanode.create(left,nil)));
        left := nil;
        right := nil;
        firstpass(result);
      end;
{$endif not cpu64bitalu and not cpuhighleveltarget}


    function tshlshrnode.use_generic_int128ops: boolean;
      begin
{$if defined(cpu64bitalu) and not defined(cpuhighleveltarget)}
        result:=false;
{$else}
        result:=true;
{$endif}
      end;


    function tshlshrnode.pass_1 : tnode;
      var
        procname: string[31];
      begin
         result:=order_checked_operands(self);
         if assigned(result) then
           exit;
         firstpass(left);
         firstpass(right);
         if codegenerror then
           exit;

         { 128 bit shifts become helper calls; shl/shr work on the raw
           payload so the signed entry points serve both signednesses }
         if is_128bit(left.resultdef) then
           begin
             if not use_generic_int128ops then
               begin
                 { native codegen reads the count from a 64 bit register }
                 inserttypeconv(right,s64inttype);
                 firstpass(right);
                 expectloc:=LOC_REGISTER;
                 exit;
               end;
             if nodetype=shln then
               procname:='fpc_shl_int128'
             else
               procname:='fpc_shr_int128';
             inserttypeconv_internal(left,s128inttype);
             inserttypeconv(right,s64inttype);
             result:=ccallnode.createintern(procname,ccallparanode.create(right,
               ccallparanode.create(left,nil)));
             left:=nil;
             right:=nil;
             firstpass(result);
             if result.resultdef.typ<>orddef then
               internalerror(2026070709);
             if torddef(result.resultdef).ordtype<>torddef(resultdef).ordtype then
               begin
                 result:=ctypeconvnode.create_internal(result,resultdef);
                 firstpass(result);
               end;
             exit;
           end;

         expectloc:=LOC_REGISTER;
{$if not defined(cpu64bitalu) and not defined(cpuhighleveltarget)}
         { 64 bit ints have their own shift handling }
         if is_64bit(left.resultdef) then
           result := first_shlshr64bitint;
{$endif not cpu64bitalu and not cpuhighleveltarget}
      end;


{****************************************************************************
                            TUNARYMINUSNODE
 ****************************************************************************}

    constructor tunaryminusnode.create(expr : tnode);
      begin
        inherited create(unaryminusn,expr);
        unparenthesizedsign:=false;
      end;


    constructor tunaryminusnode.ppuload(t:tnodetype;ppufile:tcompilerppufile);
      begin
        inherited ppuload(t,ppufile);
        unparenthesizedsign:=ppufile.getbyte<>0;
      end;


    procedure tunaryminusnode.ppuwrite(ppufile:tcompilerppufile);
      begin
        inherited ppuwrite(ppufile);
        ppufile.putbyte(byte(unparenthesizedsign));
      end;


    function tunaryminusnode.dogetcopy : tnode;
      begin
        result:=inherited dogetcopy;
        tunaryminusnode(result).unparenthesizedsign:=unparenthesizedsign;
      end;


    function tunaryminusnode.docompare(p: tnode) : boolean;
      begin
        result:=inherited docompare(p) and
          (unparenthesizedsign=tunaryminusnode(p).unparenthesizedsign);
      end;


    function tunaryminusnode.simplify(forinline : boolean):tnode;
      var
        v : tconstexprint;
        folddef : torddef;
        foldbasedef : tdef;
        wrapped : boolean;
      begin
        result:=nil;
        { constant folding }
        if is_constintnode(left) then
          begin
             v:=-tordconstnode(left).value;
             folddef:=torddef(resultdef);
             { Delphi accepts exactly -UInt64(2^63) as Low(Int64). Other
               negative UInt64 constants written in source are rejected even
               with Q-. Constants introduced by inlining must retain the live
               expression's checked or wrapping behaviour. }
             if (m_delphi in current_settings.modeswitches) and
                (folddef.ordtype=u64bit) and (v<0) then
               begin
                 if forinline and
                    (cs_check_overflow in localswitches) then
                   exit;
                 if not forinline and
                    (v<>torddef(s64inttype).low) then
                   begin
                     Message(parser_e_arithmetic_operation_overflow);
                     result:=genintconstnode(0);
                     exit;
                   end;
                 if not forinline then
                   folddef:=torddef(s64inttype);
               end;
             wrapped:=v.overflow or (v<folddef.low) or (v>folddef.high);
             if wrapped and (cs_check_overflow in localswitches) then
               begin
                 if forinline then
                   exit;
                 Message(parser_e_arithmetic_operation_overflow);
                 { Recover }
                 result:=genintconstnode(0);
                 exit;
               end;
             if wrapped then
               begin
                 { Match unchecked runtime negation by retaining only the
                   result type's low bits. }
                 v.overflow:=false;
                 result:=cordconstnode.create(v,folddef,false);
               end
             else if not forinline and (m_delphi in current_settings.modeswitches) and
                     not is_128bitint(folddef) then
               begin
                 range_to_type(v,v,foldbasedef);
                 folddef:=torddef(foldbasedef);
                 result:=cordconstnode.create(v,folddef,
                   cs_check_overflow in localswitches);
               end
             else
               result:=create_simplified_ord_const(v,resultdef,forinline,cs_check_overflow in localswitches);
             if assigned(result) and (result.nodetype=ordconstn) then
               begin
                 if unparenthesizedsign then
                   tordconstnode(result).delphisign:=ds_negative;
               end;
             exit;
          end;
        if is_constrealnode(left) then
          begin
             trealconstnode(left).value_real:=-trealconstnode(left).value_real;
             { Avoid integer overflow on x86_64 CPU for currency value }
             { i386 uses fildll/fchs/fistll instructions which never seem
               to raise any coprocessor flags .. }
             {$push}{$Q-}
             trealconstnode(left).value_currency:=-trealconstnode(left).value_currency;
             result:=left;
             {$pop}
             left:=nil;
             exit;
          end;
        if is_real(left.resultdef) then
          begin
            {
              -(left-right) => right-left

              As this result in -(1.0-1.0)=0.0 instead of 0.0, this is only valid in fastmath mode
            }
            if (cs_opt_fastmath in current_settings.optimizerswitches) and (left.nodetype=subn) then
              begin
                result:=caddnode.create(subn,taddnode(left).right.getcopy,taddnode(left).left.getcopy);
                exit;
              end;

            {
              -(-left*right) or -(left*-right) => right*left

              this operation is always valid as reals do not use a two's complement representation for negative
              numbers, -real means just flip the sign bit
            }
            if (left.nodetype=muln) and ((taddnode(left).left.nodetype=unaryminusn)) then
              begin
                result:=caddnode.create(muln,tunaryminusnode(taddnode(left).left).left.getcopy,taddnode(left).right.getcopy);
                exit;
              end;
            if (left.nodetype=muln) and ((taddnode(left).right.nodetype=unaryminusn)) then
              begin
                result:=caddnode.create(muln,taddnode(left).left.getcopy,tunaryminusnode(taddnode(left).right).left.getcopy);
                exit;
              end;

            {
              -(-left/right) or -(left/-right) => right/left

              this operation is always valid as reals do not use a two's complement representation for negative
              numbers, -real means just flip the sign bit
            }
            if (left.nodetype=slashn) and ((taddnode(left).left.nodetype=unaryminusn)) then
              begin
                result:=caddnode.create(slashn,tunaryminusnode(taddnode(left).left).left.getcopy,taddnode(left).right.getcopy);
                exit;
              end;
            if (left.nodetype=slashn) and ((taddnode(left).right.nodetype=unaryminusn)) then
              begin
                result:=caddnode.create(slashn,taddnode(left).left.getcopy,tunaryminusnode(taddnode(left).right).left.getcopy);
                exit;
              end;

            { --node => node
              this operation is always valid as reals do not use a two's complement representation for negative
              numbers, -real means just flip the sign bit
            }
            if left.nodetype=unaryminusn then
              begin
                result:=tunarynode(left).left.getcopy;
                exit;
              end;
          end
        { transform -(x+1) or -(1+x) into not(x) }
        else if is_integer(left.resultdef) and is_signed(left.resultdef) and (left.nodetype=addn) and ((localswitches*[cs_check_overflow,cs_check_range])=[]) then
          begin
            if is_constintnode(taddnode(left).right) and (tordconstnode(taddnode(left).right).value=1) then
              begin
                result:=signed_complement(taddnode(left).left);
                exit;
              end
            else if is_constintnode(taddnode(left).left) and (tordconstnode(taddnode(left).left).value=1) then
              begin
                result:=signed_complement(taddnode(left).right);
                exit;
              end;
          end;
      end;


    function tunaryminusnode.pass_typecheck : tnode;
      var
         t : tnode;
      begin
         result:=nil;
         typecheckpass(left);

         { avoid any problems with type parameters later on }
         if is_typeparam(left.resultdef) then
           begin
             resultdef:=cundefinedtype;
             exit;
           end;

         set_varstate(left,vs_read,[vsf_must_be_valid]);
         if codegenerror then
           exit;

         { Delphi promotes a live narrow operand to Integer. Select the
           operation type before constant folding too. }
         if is_currency(left.resultdef) then
           resultdef:=left.resultdef
         else if is_128bitint(left.resultdef) then
           resultdef:=s128inttype
         else if left.resultdef.typ=orddef then
           begin
             if m_delphi in current_settings.modeswitches then
               case torddef(left.resultdef).ordtype of
                 u32bit:
                   resultdef:=s64inttype;
                 u64bit:
                   resultdef:=u64inttype;
                 else
                   begin
                     resultdef:=get_signed_inttype(left.resultdef);
                     if resultdef.size<s32inttype.size then
                       resultdef:=s32inttype;
                   end;
               end
             else
               begin
                 resultdef:=get_signed_inttype(left.resultdef);
                 if resultdef.size<sinttype.size then
                   resultdef:=torddef(sinttype);
               end;
           end;
         if (m_delphi in current_settings.modeswitches) and is_mixed_u64_result(left) then
           begin
             inserttypeconv_explicit(left,u64inttype);
             result:=ctypeconvnode.create_internal(caddnode.create(subn,cordconstnode.create(0,u64inttype,true),left),s64inttype);
             include(ttypeconvnode(result).convnodeflags,tcnf_unsigned_eval);
             left:=nil;
             exit;
           end;
         result:=simplify(false);
         if assigned(result) then
           exit;

         if left.resultdef.typ<>orddef then
           resultdef:=left.resultdef;
         if is_currency(left.resultdef) then
           begin
           end
         else if left.resultdef.typ=floatdef then
           begin
             if not(tfloatdef(left.resultdef).floattype in [s64comp,s64currency]) and
               (cs_excessprecision in current_settings.localswitches) then
               begin
                 { an operator computes in the widest type of the target
                   while excess precision is on }
                 inserttypeconv(left,widerrealdef(left.resultdef,excesspromotiondef));
                 resultdef:=left.resultdef
               end;
           end
{$ifdef SUPPORT_MMX}
         else if (cs_mmx in current_settings.localswitches) and
           is_mmx_able_array(left.resultdef) then
             begin
               { if saturation is on, left.resultdef isn't
                 "mmx able" (FK)
               if (cs_mmx_saturation in current_settings.localswitches^) and
                 (torddef(tarraydef(resultdef).definition).typ in
                 [s32bit,u32bit]) then
                 CGMessage(type_e_mismatch);
               }
             end
{$endif SUPPORT_MMX}
         else if is_128bit(left.resultdef) then
           begin
             if not(m_delphi in current_settings.modeswitches) then
               begin
                 { Preserve the checked conversion semantics of other modes. }
                 result:=caddnode.create(subn,
                   cordconstnode.create(0,s128inttype,false),left);
                 left:=nil;
                 typecheckpass(result);
                 exit;
               end;
           end
         else if is_oversizedord(left.resultdef) then
           begin
             if is_64bit(left.resultdef) then
               inserttypeconv(left,s64inttype)
             else if is_32bit(left.resultdef) then
               inserttypeconv(left,s32inttype)
             else if is_16bit(left.resultdef) then
               inserttypeconv(left,s16inttype)
             else
               internalerror(2013040701);
             resultdef:=left.resultdef;
           end
         else if (left.resultdef.typ=orddef) then
           begin
             { Keep same-width unsigned operands identifiable so checked
               code generation can validate the signed result domain. }
             if (left.resultdef.size<resultdef.size) or
                not(m_delphi in current_settings.modeswitches) then
               inserttypeconv(left,resultdef);
           end
         else
           begin
             { allow operator overloading }
             t:=self;
             if isunaryoverloaded(t,[]) then
               begin
                  result:=t;
                  exit;
               end;

             CGMessage(type_e_mismatch);
           end;
      end;

    function tunaryminusnode.use_generic_int128ops: boolean;
      begin
{$if defined(cpu64bitalu) and not defined(cpuhighleveltarget)}
        { overflow-checked negation keeps the RTL helper }
        result:=cs_check_overflow in current_settings.localswitches;
{$else}
        result:=true;
{$endif}
      end;


    { generic code     }
    { overridden by:   }
    {   i386           }
    function tunaryminusnode.pass_1 : tnode;
      var
        procname: string[31];
      begin
        result:=nil;
        firstpass(left);
        if codegenerror then
          exit;

        if is_128bit(left.resultdef) then
          begin
            if not use_generic_int128ops then
              begin
                expectloc:=LOC_REGISTER;
                exit;
              end;
            if cs_check_overflow in current_settings.localswitches then
              begin
                if is_signed(left.resultdef) then
                  procname:='fpc_neg_int128_checkoverflow'
                else
                  procname:='fpc_neg_uint128_checkoverflow';
              end
            else
              procname:='fpc_neg_int128';
            inserttypeconv_internal(left,s128inttype);
            result:=ccallnode.createintern(procname,ccallparanode.create(left,nil));
            left:=nil;
            firstpass(result);
            if torddef(result.resultdef).ordtype<>torddef(resultdef).ordtype then
              begin
                result:=ctypeconvnode.create_internal(result,resultdef);
                firstpass(result);
              end;
            exit;
          end;

        if (cs_fp_emulation in current_settings.moduleswitches) and (left.resultdef.typ=floatdef) then
          begin
            if not(target_info.system in systems_wince) then
              begin
                expectloc:=LOC_REGISTER;
                exit;
              end
            else
              begin
                case tfloatdef(resultdef).floattype of
                  s32real:
                    procname:='negs';
                  s64real:
                    procname:='negd';
                  {!!! not yet implemented
                  s128real:
                  }
                  else
                    internalerror(2005082802);
                end;
                result:=ccallnode.createintern(procname,ccallparanode.create(left,nil));
              end;

            left:=nil;
          end
        else
          begin
            if (left.resultdef.typ=floatdef) then
              expectloc:=LOC_FPUREGISTER
{$ifdef SUPPORT_MMX}
             else if (cs_mmx in current_settings.localswitches) and
               is_mmx_able_array(left.resultdef) then
              expectloc:=LOC_MMXREGISTER
{$endif SUPPORT_MMX}
             else if (left.resultdef.typ=orddef) then
               expectloc:=LOC_REGISTER;
          end;
      end;

{****************************************************************************
                             TUNARYPLUSNODE
 ****************************************************************************}

    constructor tunaryplusnode.create(expr: tnode);
      begin
        inherited create(unaryplusn,expr);
      end;

    function tunaryplusnode.pass_1: tnode;
      begin
        result:=nil;
        { can never happen because all the conversions happen
          in pass_typecheck }
        internalerror(201012250);
      end;

    function tunaryplusnode.pass_typecheck: tnode;
      var
        t:tnode;
      begin
        result:=nil;
        typecheckpass(left);

        { avoid any problems with type parameters later on }
        if is_typeparam(left.resultdef) then
          begin
            resultdef:=cundefinedtype;
            exit;
          end;

        set_varstate(left,vs_read,[vsf_must_be_valid]);
        if codegenerror then
          exit;

        if is_constintnode(left) or
           is_constrealnode(left) or
           (left.resultdef.typ=floatdef) or
           is_currency(left.resultdef)
{$ifdef SUPPORT_MMX}
           or ((cs_mmx in current_settings.localswitches) and
                is_mmx_able_array(left.resultdef))
{$endif SUPPORT_MMX}
        then
          begin
            if (m_delphi in current_settings.modeswitches) and
               (left.nodetype=ordconstn) and (tordconstnode(left).delphisign<>ds_typed) then
              tordconstnode(left).delphisign:=ds_positive;
            result:=left;
            left:=nil;
          end
        else if (m_delphi in current_settings.modeswitches) and
                (left.resultdef.typ=orddef) then
          begin
            if left.resultdef.size<s32inttype.size then
              inserttypeconv(left,s32inttype);
            result:=left;
            left:=nil;
          end
        else if is_oversizedord(left.resultdef) then
          begin
            if is_64bit(left.resultdef) then
              inserttypeconv(left,s64inttype)
            else if is_32bit(left.resultdef) then
              inserttypeconv(left,s32inttype)
            else if is_16bit(left.resultdef) then
              inserttypeconv(left,s16inttype)
            else
              internalerror(2013040702);
            result:=left;
            left:=nil;
          end
        else if (left.resultdef.typ=orddef) then
          begin
            inserttypeconv(left,sinttype);
            result:=left;
            left:=nil;
          end
        else
          begin
            { allow operator overloading }
            t:=self;
            if isunaryoverloaded(t,[]) then
              begin
                result:=t;
                exit;
             end;

             CGMessage(type_e_mismatch);
           end;
      end;


{****************************************************************************
                               TNOTNODE
 ****************************************************************************}

    const
      boolean_reverse:array[ltn..unequaln] of Tnodetype=(
        gten,gtn,lten,ltn,unequaln,equaln
      );

    { -1-x and -(x+1) have signed results even if the equivalent
      source NOT would preserve the unsigned domain of x. }
    function signed_complement(n: tnode): tnode;
      begin
        result:=cnotnode.create(n.getcopy);
        exclude(tnotnode(result).left.transientflags,tnf_unsigned_subset);
      end;


    constructor tnotnode.create(expr : tnode);
      begin
         inherited create(notn,expr);
      end;


    function tnotnode.simplify(forinline : boolean):tnode;
      var
        v : tconstexprint;
        def : tdef;
      begin
        result:=nil;
        { Try optimizing ourself away }
        if left.nodetype=notn then
          begin
            { Double not. Remove both }
            result:=Tnotnode(left).left;
            { A cast or signed subtraction can have ended the unsigned
              domain on the inner NOT. Do not recreate it here. }
            if not (tnf_unsigned_subset in left.transientflags) then
              exclude(result.transientflags,tnf_unsigned_subset);
            tnotnode(left).left:=nil;
            exit;
          end;

        if (left.nodetype in [ltn,lten,equaln,unequaln,gtn,gten]) then
         begin
           { Not of boolean expression. Turn around the operator and remove
             the not. This is not allowed for sets with the gten/lten,
             because there is no ltn/gtn support }
           if (taddnode(left).left.resultdef.typ<>setdef) or
              (left.nodetype in [equaln,unequaln]) then
            begin
              result:=left;
              left.nodetype:=boolean_reverse[left.nodetype];
              left:=nil;
              exit;
            end;
         end;

        { constant folding }
        if (left.nodetype=ordconstn) and
          (left.resultdef.typ=orddef) then
          begin
             v:=tordconstnode(left).value;
             def:=left.resultdef;
             if not calc_not_ordvalue(v,def) then
               CGMessage(type_e_mismatch);
             { A source Boolean constant takes its type from the folded value.
               Late constants keep the type chosen for the runtime operation. }
             if forinline then
               def:=resultdef
             else if (tnf_signed_bool_op in left.transientflags) and is_integer(left.resultdef) and (left.resultdef.size<4) then
               int_to_type(v,def);
             result:=cordconstnode.create(v,def,false);
             { Remember a folded Delphi NOT for Ord(ByteBool/WordBool).
               Other integer consumers retain the original type and value. }
             if not forinline and (m_delphi in current_settings.modeswitches) and
                is_integer(left.resultdef) and (left.resultdef.size<=4) and (def.size>4) then
               begin
                 def:=left.resultdef;
                 if is_signed(def) and ((tordconstnode(left).delphisign=ds_typed) or
                    not is_delphi_uint64_adopting_const(left)) then
                   begin
                     if (def.size=4) or (tordconstnode(left).delphisign=ds_positive) then
                       tordconstnode(result).delphisign:=ds_notsigned32
                     else
                       tordconstnode(result).delphisign:=ds_notsigned16;
                   end
                 else
                   begin
                     if is_delphi_uint64_adopting_const(left) and
                        (is_signed(def) or (tordconstnode(left).value<>0)) then
                       int_to_type(tordconstnode(left).value,def);
                     if is_u32bitint(def) then
                       tordconstnode(result).delphisign:=ds_notcardinal
                     else if tordconstnode(left).delphisign=ds_positive then
                       tordconstnode(result).delphisign:=ds_notplus
                     else if (def.size=2) and not is_signed(def) then
                       tordconstnode(result).delphisign:=ds_notword
                     else
                       tordconstnode(result).delphisign:=ds_rankednot;
                   end;
               end;
             if tnf_signed_bool_op in left.transientflags then
               include(result.transientflags,tnf_signed_bool_op);
             exit;
          end;
      end;


    function tnotnode.pass_typecheck : tnode;
      var
         t : tnode;
      begin
         result:=nil;
         typecheckpass(left);

         { avoid any problems with type parameters later on }
         if is_typeparam(left.resultdef) then
           begin
             resultdef:=cundefinedtype;
             exit;
           end;

         set_varstate(left,vs_read,[vsf_must_be_valid]);
         if codegenerror then
           exit;

         { tp procvar support }
         maybe_call_procvar(left,true);

         if (tnf_pasbool_ord in left.transientflags) and (left.resultdef=u8inttype) then
           inserttypeconv_explicit(left,s8inttype);
         if tnf_unsigned_ordinal in left.transientflags then
           inserttypeconv_explicit(left,get_unsigned_inttype(left.resultdef));
         if tnf_unsigned_subset in left.transientflags then
           include(transientflags,tnf_unsigned_subset);
         resultdef:=left.resultdef;

         result:=simplify(false);
         if assigned(result) then
           exit;

         if is_boolean(resultdef) then
           begin
           end
         else
{$ifdef SUPPORT_MMX}
           if (cs_mmx in current_settings.localswitches) and
             is_mmx_able_array(left.resultdef) then
             begin
             end
         else
{$endif SUPPORT_MMX}
{$ifndef cpu64bitaddr}
           if is_64bitint(left.resultdef) then
             begin
             end
         else
{$endif not cpu64bitaddr}
           if is_integer(left.resultdef) then
             begin
             end
         else
           begin
             { allow operator overloading }
             t:=self;
             if isunaryoverloaded(t,[]) then
               begin
                  result:=t;
                  exit;
               end;

             CGMessage(type_e_mismatch);
           end;
      end;


    function tnotnode.use_generic_int128ops: boolean;
      begin
{$if defined(cpu64bitalu) and not defined(cpuhighleveltarget)}
        result:=false;
{$else}
        result:=true;
{$endif}
      end;


    function tnotnode.pass_1 : tnode;
      begin
         result:=nil;
         firstpass(left);
         if codegenerror then
           exit;

         if is_128bit(left.resultdef) then
           begin
             if not use_generic_int128ops then
               begin
                 expectloc:=LOC_REGISTER;
                 exit;
               end;
             inserttypeconv_internal(left,s128inttype);
             result:=ccallnode.createintern('fpc_not_int128',ccallparanode.create(left,nil));
             left:=nil;
             firstpass(result);
             if torddef(result.resultdef).ordtype<>torddef(resultdef).ordtype then
               begin
                 result:=ctypeconvnode.create_internal(result,resultdef);
                 firstpass(result);
               end;
             exit;
           end;

         expectloc:=left.expectloc;
         if is_boolean(resultdef) then
           begin
             if (expectloc in [LOC_REFERENCE,LOC_CREFERENCE,LOC_CREGISTER]) then
               expectloc:=LOC_REGISTER;
             { xtensa has boolean registers which are treated as flags but they
               are not used for boolean expressions }
{$if defined(cpuflags) and not(defined(xtensa))}
             if left.expectloc<>LOC_JUMP then
               expectloc:=LOC_FLAGS;
{$endif defined(cpuflags) and not(defined(xtensa)}
           end
         else
{$ifdef SUPPORT_MMX}
           if (cs_mmx in current_settings.localswitches) and
             is_mmx_able_array(left.resultdef) then
             expectloc:=LOC_MMXREGISTER
         else
{$endif SUPPORT_MMX}
{$if not defined(cpu64bitalu) and not defined(cpuhighleveltarget)}
           if is_64bit(left.resultdef) then
             begin
                if (expectloc in [LOC_REFERENCE,LOC_CREFERENCE,LOC_CREGISTER]) then
                  expectloc:=LOC_REGISTER;
             end
         else
{$endif not cpu64bitalu and not cpuhighleveltarget}
           if is_integer(left.resultdef) then
             expectloc:=LOC_REGISTER;
      end;

{$ifdef state_tracking}
    function Tnotnode.track_state_pass(exec_known:boolean):boolean;
      begin
        track_state_pass:=true;
        if left.track_state_pass(exec_known) then
          begin
            left.resultdef:=nil;
            do_typecheckpass(left);
          end;
      end;
{$endif}

end.
