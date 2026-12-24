{
    Copyright (c) 2000-2002 by Florian Klaempfl

    Type checking and register allocation for constants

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
unit ncon;

{$i fpcdefs.inc}

interface

    uses
      globtype,widestr,constexp,
      node,
      aasmbase,aasmcnst,cpuinfo,globals,
      symconst,symtype,symdef,symsym;

    type
       tconstnode = class abstract(tnode)
         { directly emit a node's constant data as a constant and return the
           amount of data written }
         function emit_data(tcb:ttai_typedconstbuilder):sizeint;virtual;abstract;
       end;

       trealconstnode = class(tconstnode)
          typedef : tdef;
          typedefderef : tderef;
          value_real : bestreal;
          value_currency : currency;
          delphi_currency_literal : boolean;
          lab_real : tasmlabel;
          constructor create(v : bestreal;def:tdef);virtual;
          constructor ppuload(t:tnodetype;ppufile:tcompilerppufile);override;
          procedure ppuwrite(ppufile:tcompilerppufile);override;
          procedure buildderefimpl;override;
          procedure derefimpl;override;
          function dogetcopy : tnode;override;
          function pass_1 : tnode;override;
          function pass_typecheck:tnode;override;
          function docompare(p: tnode) : boolean; override;
          procedure printnodedata(var t:text);override;
          function emit_data(tcb:ttai_typedconstbuilder):sizeint; override;
{$ifdef DEBUG_NODE_XML}
          procedure XMLPrintNodeData(var T: Text); override;
{$endif DEBUG_NODE_XML}
       end;
       trealconstnodeclass = class of trealconstnode;

       tdelphisign = (ds_none,ds_negative,ds_positive,ds_typed,ds_mask,ds_notword,ds_rankednot,ds_notplus,
                      ds_notsigned16,ds_notsigned32,ds_notcardinal,ds_cardinalmask);

       tordconstnode = class(tconstnode)
          typedef : tdef;
          typedefderef : tderef;
          value : TConstExprInt;
          rangecheck : boolean;
          delphisign : tdelphisign;
          literalbyte : boolean;
          { create an ordinal constant node of the specified type and value.
            _rangecheck determines if the value of the ordinal should be checked
            against the ranges of the type definition.
          }
          constructor create(const v : tconstexprint;def:tdef; _rangecheck : boolean);virtual;
          procedure changecharactertype(def:tdef);
          constructor ppuload(t:tnodetype;ppufile:tcompilerppufile);override;
          procedure ppuwrite(ppufile:tcompilerppufile);override;
          procedure buildderefimpl;override;
          procedure derefimpl;override;
          function dogetcopy : tnode;override;
          function pass_1 : tnode;override;
          function pass_typecheck:tnode;override;
          function docompare(p: tnode) : boolean; override;
          procedure printnodedata(var t:text);override;
          function emit_data(tcb:ttai_typedconstbuilder):sizeint; override;
{$ifdef DEBUG_NODE_XML}
          procedure XMLPrintNodeInfo(var T: Text); override;
          procedure XMLPrintNodeData(var T: Text); override;
{$endif DEBUG_NODE_XML}
       end;
       tordconstnodeclass = class of tordconstnode;

       tpointerconstnode = class(tconstnode)
          typedef : tdef;
          typedefderef : tderef;
          value   : TConstPtrUInt;
          constructor create(v : TConstPtrUInt;def:tdef);virtual;
          constructor ppuload(t:tnodetype;ppufile:tcompilerppufile);override;
          procedure ppuwrite(ppufile:tcompilerppufile);override;
          procedure buildderefimpl;override;
          procedure derefimpl;override;
          function dogetcopy : tnode;override;
          function pass_1 : tnode;override;
          function pass_typecheck:tnode;override;
          function docompare(p: tnode) : boolean; override;
          procedure printnodedata(var t : text); override;
          function emit_data(tcb:ttai_typedconstbuilder):sizeint; override;
{$ifdef DEBUG_NODE_XML}
          procedure XMLPrintNodeData(var T: Text); override;
{$endif DEBUG_NODE_XML}
       end;
       tpointerconstnodeclass = class of tpointerconstnode;

       tconststringtype = (
         cst_conststring,
         cst_shortstring,
         cst_longstring,
         cst_ansistring,
         cst_widestring,
         cst_unicodestring
       );

       { tstringconstnode }

       tstringconstnode = class(tconstnode)
          valueas : TAnsiCharDynArray;
          valuews : tcompilerwidestring;
          len     : longint;
          lab_str : tasmlabel;
          astringdef : tdef;
          astringdefderef : tderef;
          cst_type : tconststringtype;
          { Exact byte materialization of an otherwise Unicode literal.
            Delphi keeps numeric #$xx fragments byte-exact when an untyped
            literal is later consumed by RawByteString. }
          literalbytes : TAnsiCharDynArray;
          hasliteralbytes : boolean;
          constructor createstr(const s : string);virtual;
          constructor createpchar(s: pansichar; l: longint; def: tdef);virtual;
          constructor createunistr(w : tcompilerwidestring);virtual;
          constructor ppuload(t:tnodetype;ppufile:tcompilerppufile);override;
          procedure ppuwrite(ppufile:tcompilerppufile);override;
          procedure buildderefimpl;override;
          procedure derefimpl;override;
          destructor destroy;override;
          function dogetcopy : tnode;override;
          function pass_1 : tnode;override;
          function pass_typecheck:tnode;override;
          function getpcharcopy : pansichar;
          function docompare(p: tnode) : boolean; override;
          procedure changestringtype(def:tdef);
          procedure setliteralbytes(s:pansichar; l:longint);
          { share the refcounted payload instead of copying the bytes }
          procedure adoptliteralbytes(const b:TAnsiCharDynArray);
          procedure getliteralbytes(out bytes:TAnsiCharDynArray);
          function fullcompare(p: tstringconstnode): longint;
          function emit_data(tcb:ttai_typedconstbuilder):sizeint; override;
          function asrawbytestring: rawbytestring;
          function asconstpchar : pansichar; inline;
          { returns whether this platform uses the nil pointer to represent
            empty dynamic strings }
          class function emptydynstrnil: boolean; virtual;
          procedure printnodedata(var T: Text); override;
{$ifdef DEBUG_NODE_XML}
          procedure XMLPrintNodeData(var T: Text); override;
{$endif DEBUG_NODE_XML}
       end;
       tstringconstnodeclass = class of tstringconstnode;

       tsetconstnode = class(tunarynode)
          typedef : tdef;
          typedefderef : tderef;
          value_set : pconstset;
          lab_set : tasmsymbol;
          constructor create(s : pconstset;def:tdef);virtual;
          destructor destroy;override;
          constructor ppuload(t:tnodetype;ppufile:tcompilerppufile);override;
          procedure ppuwrite(ppufile:tcompilerppufile);override;
          procedure buildderefimpl;override;
          procedure derefimpl;override;
          procedure adjustforsetbase;
          function dogetcopy : tnode;override;
          function pass_1 : tnode;override;
          function pass_typecheck:tnode;override;
          function docompare(p: tnode) : boolean; override;
          function elements : AInt;
          function low : AInt;
          function high : AInt;
          function emit_data(tcb:ttai_typedconstbuilder):sizeint;
       end;
       tsetconstnodeclass = class of tsetconstnode;

       tnilnode = class(tconstnode)
          constructor create;virtual;
          function pass_1 : tnode;override;
          function pass_typecheck:tnode;override;
          function emit_data(tcb:ttai_typedconstbuilder):sizeint; override;
       end;
       tnilnodeclass = class of tnilnode;

       tguidconstnode = class(tconstnode)
          value : tguid;
          lab_set : tasmsymbol;
          constructor create(const g:tguid);virtual;
          constructor ppuload(t:tnodetype;ppufile:tcompilerppufile);override;
          procedure ppuwrite(ppufile:tcompilerppufile);override;
          function dogetcopy : tnode;override;
          function pass_1 : tnode;override;
          function pass_typecheck:tnode;override;
          function docompare(p: tnode) : boolean; override;
          function emit_data(tcb:ttai_typedconstbuilder):sizeint; override;
       end;
       tguidconstnodeclass = class of tguidconstnode;

    var
       crealconstnode : trealconstnodeclass = trealconstnode;
       cordconstnode : tordconstnodeclass = tordconstnode;
       cpointerconstnode : tpointerconstnodeclass = tpointerconstnode;
       cstringconstnode : tstringconstnodeclass = tstringconstnode;
       csetconstnode : tsetconstnodeclass = tsetconstnode;
       cguidconstnode : tguidconstnodeclass = tguidconstnode;
       cnilnode : tnilnodeclass=tnilnode;

    { Creates tordconstnode with the smallest possible int type which can hold v }
    function genintconstnode(const v : TConstExprInt) : tordconstnode; overload;
    { Creates tordconstnode with the preferredinttype type or a bigger type which can hold v }
    function genintconstnode(const v : TConstExprInt; preferredinttype : tdef) : tordconstnode; overload;
    function genenumnode(v : tenumsym) : tordconstnode;

    { some helper routines }
    function get_ordinal_value(p : tnode) : TConstExprInt;
    function get_string_value(p : tnode; def: tstringdef) : tstringconstnode;
    function is_constresourcestringnode(p : tnode) : boolean;
    function is_emptyset(p : tnode):boolean;
    { Delphi lets a positive, naturally sub-64-bit untyped constant adopt a
      neighbouring UInt64 operand.  Typed constants and naturally Int64-sized
      constants deliberately do not match. }
    function is_delphi_uint64_adopting_const(p : tnode):boolean;
    { true when the constant node's value is the all-zero-bytes representation
      (0 ordinal, nil pointer, empty string, empty set), so zeroed storage
      already holds it and no explicit initializer assignment is needed }
    function is_zerobytes_const(p : tnode):boolean;
    function genconstsymtree(p : tconstsym) : tnode;

    function getbooleanvalue(p : tnode) : boolean;

    { A floating-point operation on constants that the program performs at
      run time (constants met after inlining or constant propagation) may be
      computed by the compiler in the FP state every run of the product starts
      with: round to nearest, all exceptions masked, neither DAZ nor FTZ, the
      x87 at full precision.  There the operation raises nothing but inexact
      while its operands and result are zero or normal numbers of their
      format above the smallest one.  Any other operand or result - a NaN, an
      infinity, a subnormal, the smallest normal number (a tiny result rounds
      up to it), a non-zero value rounded to zero - leaves the operation to
      run time, where a program that unmasked an exception still gets it.
      is_ordinary_real: value in the format of def is such a number.
      fold_ordinary_real: l op r (+ - * /) computed in the format of def as
      the target instruction computes it; false when it stays at run time. }
    function is_ordinary_real(const value : bestreal; def : tdef) : boolean;
    function fold_ordinary_real(op : tnodetype; const l, r : bestreal; def : tdef; out value : bestreal) : boolean;

implementation

    uses
      cutils,
      verbose,systems,sysutils,ppu,
      defcmp,defutil,procinfo,
      aasmdata,aasmtai,
      cgbase,
      nld,nbas,ncnv;

    function genintconstnode(const v : TConstExprInt) : tordconstnode;
      var
        htype : tdef;
      begin
         int_to_type(v,htype);
         genintconstnode:=cordconstnode.create(v,htype,true);
      end;


    function genintconstnode(const v : TConstExprInt; preferredinttype : tdef) : tordconstnode;
      var
        htype : tdef;
      begin
        int_to_type(v,htype);
        if htype.size<preferredinttype.size then
          htype:=preferredinttype;
        result:=cordconstnode.create(v,htype,true);
      end;


    function genenumnode(v : tenumsym) : tordconstnode;
      var
        htype : tdef;
      begin
         htype:=v.definition;
         genenumnode:=cordconstnode.create(int64(v.value),htype,true);
      end;


    function is_delphi_uint64_adopting_const(p : tnode):boolean;
      begin
        result:=(p.nodetype=ordconstn) and
          not (nf_explicit in p.flags) and
          (p.resultdef.typ=orddef) and
          (p.resultdef.size<u64inttype.size) and
          (tordconstnode(p).value>=0);
      end;


    function get_ordinal_value(p : tnode) : TConstExprInt;
      begin
        get_ordinal_value:=0;
        if is_constnode(p) then
          begin
            if p.nodetype=ordconstn then
              get_ordinal_value:=tordconstnode(p).value
            else
              Message(type_e_ordinal_expr_expected);
          end
        else
          Message(type_e_constant_expr_expected);
      end;

    function get_string_value(p: tnode; def: tstringdef): tstringconstnode;
      var
        stringVal: string;
        pWideStringVal: tcompilerwidestring;
      begin
        stringVal:='';
        if is_constcharnode(p) then
          begin
            SetLength(stringVal,1);
            stringVal[1]:=char(tordconstnode(p).value.uvalue);
            result:=cstringconstnode.createstr(stringVal);
          end
        else if is_constwidecharnode(p) then
          begin
            initwidestring(pWideStringVal);
            concatwidestringchar(pWideStringVal, tcompilerwidechar(tordconstnode(p).value.uvalue));
            result:=cstringconstnode.createunistr(pWideStringVal);
          end
        else if p.nodetype=stringconstn then
          result:=tstringconstnode(p.getcopy)
        else
          begin
            Message(type_e_string_expr_expected);
            stringVal:='';
            result:=cstringconstnode.createstr(stringVal);
          end;
        result.changestringtype(def);
      end;


    function is_constresourcestringnode(p : tnode) : boolean;
      begin
        is_constresourcestringnode:=(p.nodetype=loadn) and
          (tloadnode(p).symtableentry.typ=constsym) and
          (tconstsym(tloadnode(p).symtableentry).consttyp in [constresourcestring,constwresourcestring]);
      end;


    function is_emptyset(p : tnode):boolean;
      begin
        is_emptyset:=(p.nodetype=setconstn) and
                     (Tsetconstnode(p).value_set^=[]);
      end;


    function is_zerobytes_const(p : tnode):boolean;
      begin
        case p.nodetype of
          niln:
            result:=true;
          ordconstn:
            result:=tordconstnode(p).value=0;
          pointerconstn:
            result:=tpointerconstnode(p).value=0;
          stringconstn:
            result:=tstringconstnode(p).len=0;
          setconstn:
            result:=tsetconstnode(p).value_set^=[];
          else
            result:=false;
        end;
      end;


    function genconstsymtree(p : tconstsym) : tnode;
      var
        p1  : tnode;
        len : longint;
        pc  : pansichar;
        value_set : pconstset;
      begin
        p1:=nil;
        case p.consttyp of
          constord :
            begin
              if p.constdef=nil then
                internalerror(200403232);
              { no range checking; if it has a fixed type, the necessary value
                truncation was already performed at the declaration time }
              p1:=cordconstnode.create(p.value.valueord,p.constdef,false);
              if p.hasliteralbytes and (length(p.literalbytes)=1) then
                tordconstnode(p1).literalbyte:=true;
            end;
          conststring :
            begin
              len:=p.value.len;
              if not(cs_refcountedstrings in current_settings.localswitches) and (len>255) then
                begin
                  message(parser_e_string_const_too_long);
                  len:=255;
                end;
              getmem(pc,len+1);
              move(pchar(p.value.valueptr)^,pc^,len);
              pc[len]:=#0;
              p1:=cstringconstnode.createpchar(pc,len,p.constdef);
              freemem(pc);
            end;
          constwstring :
            begin
              p1:=cstringconstnode.createunistr(p.value.valuews);
              if p.hasliteralbytes then
                tstringconstnode(p1).adoptliteralbytes(p.literalbytes);
            end;
          constreal :
            begin
              if (sp_generic_para in p.symoptions) and not (sp_generic_const in p.symoptions) then
                p1:=crealconstnode.create(default(bestreal),p.constdef)
              else
                p1:=crealconstnode.create(pbestreal(p.value.valueptr)^,p.constdef);
              trealconstnode(p1).delphi_currency_literal:=
                p.delphi_currency_literal;
            end;
          constset :
            begin
              if sp_generic_const in p.symoptions then
                begin
                  new(value_set);
                  value_set^:=pconstset(p.value.valueptr)^;
                  p1:=csetconstnode.create(value_set,p.constdef);
                end
              else if sp_generic_para in p.symoptions then
                begin
                  new(value_set);
                  p1:=csetconstnode.create(value_set,p.constdef);
                end
              else
                p1:=csetconstnode.create(pconstset(p.value.valueptr),p.constdef);
            end;
          constpointer :
            begin
              if sp_generic_para in p.symoptions then
                p1:=cpointerconstnode.create(default(tconstptruint),p.constdef)
              else
                p1:=cpointerconstnode.create(p.value.valueordptr,p.constdef);
            end;
          constnil :
            p1:=cnilnode.create;
          constguid :
            begin
              if sp_generic_para in p.symoptions then
                p1:=cguidconstnode.create(default(tguid))
              else
                p1:=cguidconstnode.create(pguid(p.value.valueptr)^);
            end;
          constnone :
            p1:=cnothingnode.create
          else
            internalerror(200205103);
        end;
        { transfer generic param flag from symbol to node }
        if sp_generic_para in p.symoptions then
          include(p1.flags,nf_generic_para);
        if p.explicitdef and
           (m_delphi in current_settings.modeswitches) then
          include(p1.flags,nf_explicit);
        if (m_delphi in current_settings.modeswitches) and (p1.nodetype=ordconstn) then
          case p.ordinalorigin of
            co_positive: tordconstnode(p1).delphisign:=ds_positive;
            co_typed: tordconstnode(p1).delphisign:=ds_typed;
            co_mask: tordconstnode(p1).delphisign:=ds_mask;
            co_cardinalmask: tordconstnode(p1).delphisign:=ds_cardinalmask;
            else ;
          end;
        genconstsymtree:=p1;
      end;


    function getbooleanvalue(p : tnode) : boolean;
      begin
        if is_constboolnode(p) then
          result:=tordconstnode(p).value<>0
        else
          internalerror(2013111601);
      end;


    function is_ordinary_real(const value : bestreal; def : tdef) : boolean;
      var
        s : single;
        d : double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
        e : extended;
{$endif FPC_HAS_TYPE_EXTENDED}
      begin
        result:=false;
        if def.typ<>floatdef then
          exit;
        { a zero stays a zero; a non-zero value has to be a normal number of
          the format (not rounded to zero, subnormal or infinite) above the
          smallest one: a result below the smallest normal number that rounds
          up to it is tiny all the same (x86 detects tininess after rounding
          with unbounded exponent) and underflows }
        case tfloatdef(def).floattype of
          s32real:
            begin
              s:=single(value);
              result:=(value=0) or
                ((TSingleRec(s).SpecialType in [fsPositive,fsNegative]) and
                 ((TSingleRec(s).Exp>1) or (TSingleRec(s).Frac<>0)));
            end;
          s64real:
            begin
              d:=double(value);
              result:=(value=0) or
                ((TDoubleRec(d).SpecialType in [fsPositive,fsNegative]) and
                 ((TDoubleRec(d).Exp>1) or (TDoubleRec(d).Frac<>0)));
            end;
{$ifdef FPC_HAS_TYPE_EXTENDED}
          { the compiler computes x87 formats only with an x87 of its own }
          s80real,
          sc80real:
            begin
              e:=extended(value);
              result:=(value=0) or
                ((TExtended80Rec(e).SpecialType in [fsPositive,fsNegative]) and
                 ((TExtended80Rec(e).Exp>1) or (TExtended80Rec(e).Frac<>qword($8000000000000000))));
            end;
{$endif FPC_HAS_TYPE_EXTENDED}
          else
            ;
        end;
      end;


    function fold_ordinary_real(op : tnodetype; const l, r : bestreal; def : tdef; out value : bestreal) : boolean;
      var
        s : single;
        d : double;
{$ifdef FPC_HAS_TYPE_EXTENDED}
        e : extended;
{$endif FPC_HAS_TYPE_EXTENDED}
        res : bestreal;
      begin
        result:=false;
        res:=0;
        { x/0 traps with an unmasked zero divide, 0/0 with an unmasked invalid }
        if is_ordinary_real(l,def) and
           is_ordinary_real(r,def) and
           ((op<>slashn) or (r<>0)) then
          begin
            case tfloatdef(def).floattype of
              s32real:
                begin
                  case op of
                    addn:
                      s:=single(l)+single(r);
                    subn:
                      s:=single(l)-single(r);
                    muln:
                      s:=single(l)*single(r);
                    slashn:
                      s:=single(l)/single(r);
                    else
                      internalerror(2026092801);
                  end;
                  res:=s;
                end;
              s64real:
                begin
                  case op of
                    addn:
                      d:=double(l)+double(r);
                    subn:
                      d:=double(l)-double(r);
                    muln:
                      d:=double(l)*double(r);
                    slashn:
                      d:=double(l)/double(r);
                    else
                      internalerror(2026092802);
                  end;
                  res:=d;
                end;
{$ifdef FPC_HAS_TYPE_EXTENDED}
              s80real,
              sc80real:
                begin
                  case op of
                    addn:
                      e:=extended(l)+extended(r);
                    subn:
                      e:=extended(l)-extended(r);
                    muln:
                      e:=extended(l)*extended(r);
                    slashn:
                      e:=extended(l)/extended(r);
                    else
                      internalerror(2026092803);
                  end;
                  res:=e;
                end;
{$endif FPC_HAS_TYPE_EXTENDED}
              else
                internalerror(2026092804);
            end;
            { an overflow gives an infinity, an underflow a subnormal; a
              product or quotient of non-zero numbers that rounds to zero
              underflowed too (a zero sum or difference is exact) }
            result:=is_ordinary_real(res,def) and
              ((res<>0) or (op in [addn,subn]) or (l=0) or ((op=muln) and (r=0)));
          end;
        { last: a caller may pass one variable as an operand and as value }
        value:=res;
      end;

{*****************************************************************************
                             TREALCONSTNODE
*****************************************************************************}

    { generic code     }
    { overridden by:   }
    {   i386           }
    constructor trealconstnode.create(v : bestreal;def:tdef);
      begin
         if current_settings.fputype=fpu_none then
            internalerror(2008022401);
         inherited create(realconstn);
         typedef:=def;
         case tfloatdef(def).floattype of
           s32real:
             v:=single(v);
           s64real:
             v:=double(v);
           s80real,
           sc80real,
           s64comp,
           s64currency:
             v:=extended(v);
           s128real:
             internalerror(2013102701);
         end;
         value_real:=v;
         value_currency:=v;
         delphi_currency_literal:=false;
         lab_real:=nil;
      end;

    constructor trealconstnode.ppuload(t:tnodetype;ppufile:tcompilerppufile);
      var
        i : int64;
      begin
        inherited ppuload(t,ppufile);
        ppufile.getderef(typedefderef);
        value_real:=ppufile.getreal;
        i:=ppufile.getint64;
        value_currency:=PCurrency(@i)^;
        delphi_currency_literal:=ppufile.getboolean;
        lab_real:=tasmlabel(ppufile.getasmsymbol);
      end;


    procedure trealconstnode.ppuwrite(ppufile:tcompilerppufile);
      begin
        inherited ppuwrite(ppufile);
        ppufile.putderef(typedefderef);
        ppufile.putreal(value_real);
        ppufile.putint64(PInt64(@value_currency)^);
        ppufile.putboolean(delphi_currency_literal);
        ppufile.putasmsymbol(lab_real);
      end;


    procedure trealconstnode.buildderefimpl;
      begin
        inherited buildderefimpl;
        typedefderef.build(typedef);
      end;


    procedure trealconstnode.derefimpl;
      begin
        inherited derefimpl;
        typedef:=tdef(typedefderef.resolve);
      end;


    function trealconstnode.dogetcopy : tnode;
      var
         n : trealconstnode;
      begin
         n:=trealconstnode(inherited dogetcopy);
         n.typedef:=typedef;
         n.value_real:=value_real;
         n.value_currency:=value_currency;
         n.delphi_currency_literal:=delphi_currency_literal;
         n.lab_real:=lab_real;
         dogetcopy:=n;
      end;


    function trealconstnode.pass_typecheck:tnode;
      begin
        result:=nil;
        resultdef:=typedef;

        { range checking? }
        if floating_point_range_check_error or
           (tfloatdef(resultdef).floattype in [s64comp,s64currency]) then
          begin
            { use CGMessage so that the resultdef will get set to errordef
              by pass1.typecheckpass_internal if a range error was triggered,
              which in turn will prevent any potential parent type conversion
              node from creating a new realconstnode with this exact same value
              and hence trigger the same error again }
            case tfloatdef(resultdef).floattype of
              s32real :
                begin
                  if ts32real(value_real)=MathInf.Value then
                    CGMessage(parser_e_range_check_error);
                end;
              s64real:
                begin
                  if ts64real(value_real)=MathInf.Value then
                    CGMessage(parser_e_range_check_error);
                end;
              s80real,
              sc80real:
                begin
                  if ts80real(value_real)=MathInf.Value then
                    CGMessage(parser_e_range_check_error);
                end;
              s64comp,
              s64currency:
                begin
                  if (value_real>9223372036854775807.0) or
                     (value_real<-9223372036854775808.0) then
                    CGMessage(parser_e_range_check_error)
                end;
              s128real:
                begin
                  if ts128real(value_real)=MathInf.Value then
                    CGMessage(parser_e_range_check_error);
                end;
            end;
          end;
      end;


    function trealconstnode.pass_1 : tnode;
      begin
         result:=nil;
         expectloc:=LOC_CREFERENCE;
      end;


    function trealconstnode.docompare(p: tnode): boolean;
      begin
        docompare :=
          inherited docompare(p) and
          { this should be always true }
          (trealconstnode(p).typedef.typ=floatdef) and (typedef.typ=floatdef) and
          (tfloatdef(typedef).floattype = tfloatdef(trealconstnode(p).typedef).floattype) and
          (
           (
            (tfloatdef(typedef).floattype=s64currency) and
            (value_currency=trealconstnode(p).value_currency)
           )
           or
           (
             (tfloatdef(typedef).floattype<>s64currency) and
             (value_real = trealconstnode(p).value_real) and
             { IEEE +0.0 and -0.0 compare numerically equal but are not
               interchangeable constants unless fast math is requested. }
             ((cs_opt_fastmath in current_settings.optimizerswitches) or
              (get_real_sign(value_real)=get_real_sign(trealconstnode(p).value_real))) and
             { floating point compares for non-numbers give strange results usually }
             is_number_float(value_real) and
             is_number_float(trealconstnode(p).value_real)
           )
          );
      end;


    procedure trealconstnode.printnodedata(var t: text);
      begin
        inherited printnodedata(t);
        write(t,printnodeindention,'value = ',value_real);
        if is_currency(resultdef) then
          writeln(t,', value_currency = ',value_currency)
        else
          writeln(t);
      end;

    function trealconstnode.emit_data(tcb:ttai_typedconstbuilder):sizeint;
      begin
        case tfloatdef(typedef).floattype of
          s32real:
            tcb.emit_tai(tai_realconst.create_s32real(value_real),typedef);
          s64real:
            tcb.emit_tai(tai_realconst.create_s64real(value_real),typedef);
          s80real:
            tcb.emit_tai(tai_realconst.create_s80real(value_real,s80floattype.size),typedef);
          sc80real:
            tcb.emit_tai(tai_realconst.create_s80real(value_real,sc80floattype.size),typedef);
          s64comp:
            { the round is necessary for native compilers where comp isn't a float }
            tcb.emit_tai(tai_realconst.create_s64compreal(round(value_real)),typedef);
          s64currency:
            { we don't need to multiply by 10000 here }
            tcb.emit_tai(tai_realconst.create_s64compreal(round(value_real)),typedef);
          s128real:
            internalerror(2019070804);
        end;
        result:=resultdef.size;
      end;

{$ifdef DEBUG_NODE_XML}
    procedure TRealConstNode.XMLPrintNodeData(var T: Text);
      begin
        inherited XMLPrintNodeData(T);
        WriteLn(T, printnodeindention, '<value>', value_real, '</value>');
      end;
{$endif DEBUG_NODE_XML}

{*****************************************************************************
                              TORDCONSTNODE
*****************************************************************************}

    constructor tordconstnode.create(const v : tconstexprint;def:tdef;_rangecheck : boolean);

      begin
         inherited create(ordconstn);
         value:=v;
         typedef:=def;
         rangecheck := _rangecheck;
         delphisign:=ds_none;
         literalbyte:=false;
      end;


    procedure tordconstnode.changecharactertype(def:tdef);
      begin
        resultdef:=def;
        typedef:=def;
        value.signed:=false;
        delphisign:=ds_none;
      end;


    constructor tordconstnode.ppuload(t:tnodetype;ppufile:tcompilerppufile);
      begin
        inherited ppuload(t,ppufile);
        ppufile.getderef(typedefderef);
        value:=ppufile.getexprint;
        delphisign:=tdelphisign(ppufile.getbyte);
        literalbyte:=ppufile.getbyte<>0;
        { normally, the value is already compiled, so we don't need
          to do once again a range check
        }
        rangecheck := false;
      end;


    procedure tordconstnode.ppuwrite(ppufile:tcompilerppufile);
      begin
        inherited ppuwrite(ppufile);
        ppufile.putderef(typedefderef);
        ppufile.putexprint(value);
        ppufile.putbyte(byte(delphisign));
        ppufile.putbyte(byte(literalbyte));
      end;


    procedure tordconstnode.buildderefimpl;
      begin
        inherited buildderefimpl;
        typedefderef.build(typedef);
      end;


    procedure tordconstnode.derefimpl;
      begin
        inherited derefimpl;
        typedef:=tdef(typedefderef.resolve);
      end;


    function tordconstnode.dogetcopy : tnode;

      var
         n : tordconstnode;

      begin
         n:=tordconstnode(inherited dogetcopy);
         n.value:=value;
         n.typedef := typedef;
         n.delphisign:=delphisign;
         n.literalbyte:=literalbyte;
         dogetcopy:=n;
      end;

    function tordconstnode.pass_typecheck:tnode;
      begin
        result:=nil;
        resultdef:=typedef;
        { only do range checking when explicitly asked for it
          and if the type can be range checked, see tests/tbs/tb0539.pp }
        if (resultdef.typ in [orddef,enumdef]) and not(nf_generic_para in flags) then
          adaptrange(resultdef,value,nf_internal in flags,not rangecheck,rangecheck)
      end;

    function tordconstnode.pass_1 : tnode;
      begin
         result:=nil;
         expectloc:=LOC_CONSTANT;
      end;

    function tordconstnode.docompare(p: tnode): boolean;
      begin
         docompare :=
          inherited docompare(p) and
          (value = tordconstnode(p).value) and
          (delphisign = tordconstnode(p).delphisign) and
          (literalbyte = tordconstnode(p).literalbyte) and
          equal_defs(typedef,tordconstnode(p).typedef);
      end;


    procedure tordconstnode.printnodedata(var t: text);
      begin
        inherited printnodedata(t);
        writeln(t,printnodeindention,'typedef = "',typedef.GetTypeName,'"');
        writeln(t,printnodeindention,'value = ',tostr(value));
      end;

    function tordconstnode.emit_data(tcb:ttai_typedconstbuilder):sizeint;
      begin
        tcb.emit_ord_const(value,resultdef);
        result:=resultdef.size;
      end;

{$ifdef DEBUG_NODE_XML}
    procedure TOrdConstNode.XMLPrintNodeInfo(var T: Text);
      begin
        inherited XMLPrintNodeInfo(T);
        Write(T, ' rangecheck="', rangecheck, '"');
      end;


    procedure TOrdConstNode.XMLPrintNodeData(var T: Text);
      begin
        inherited XMLPrintNodeData(T);
        WriteLn(T, printnodeindention, '<value>', tostr(value), '</value>');
      end;
{$endif DEBUG_NODE_XML}

{*****************************************************************************
                            TPOINTERCONSTNODE
*****************************************************************************}

    constructor tpointerconstnode.create(v : TConstPtrUInt;def:tdef);
      begin
        inherited create(pointerconstn);
        value:=v;
        typedef:=def;
      end;


    constructor tpointerconstnode.ppuload(t:tnodetype;ppufile:tcompilerppufile);
      begin
        inherited ppuload(t,ppufile);
        ppufile.getderef(typedefderef);
        value:=ppufile.getptruint;
      end;


    procedure tpointerconstnode.ppuwrite(ppufile:tcompilerppufile);
      begin
        inherited ppuwrite(ppufile);
        ppufile.putderef(typedefderef);
        ppufile.putptruint(value);
      end;


    procedure tpointerconstnode.buildderefimpl;
      begin
        inherited buildderefimpl;
        typedefderef.build(typedef);
      end;


    procedure tpointerconstnode.derefimpl;
      begin
        inherited derefimpl;
        typedef:=tdef(typedefderef.resolve);
      end;


    function tpointerconstnode.dogetcopy : tnode;
      var
         n : tpointerconstnode;
      begin
        n:=tpointerconstnode(inherited dogetcopy);
        n.value:=value;
        n.typedef := typedef;
        dogetcopy:=n;
      end;


    function tpointerconstnode.pass_typecheck:tnode;
      begin
        result:=nil;
        resultdef:=typedef;
        if is_voidpointer(resultdef) and (value=0) then
          result:=cnilnode.create;
      end;


    function tpointerconstnode.pass_1 : tnode;
      begin
        result:=nil;
        expectloc:=LOC_CONSTANT;
      end;


    function tpointerconstnode.docompare(p: tnode): boolean;
      begin
        docompare :=
          inherited docompare(p) and
          (value = tpointerconstnode(p).value);
      end;


    procedure tpointerconstnode.printnodedata(var t : text);
      begin
        inherited printnodedata(t);
        writeln(t,printnodeindention,'value = $',hexstr(PUInt(value),sizeof(PUInt)*2));
      end;

    function tpointerconstnode.emit_data(tcb: ttai_typedconstbuilder): sizeint;
      begin
        if tpointerdef(resultdef).compatible_with_pointerdef_size(tpointerdef(voidpointertype)) then
          tcb.emit_tai(tai_const.Create_int_dataptr(value),voidpointertype)
        else
          tcb.emit_tai(tai_const.Create_int_codeptr(value),voidcodepointertype);
        result:=resultdef.size;
      end;

{$ifdef DEBUG_NODE_XML}
    procedure TPointerConstNode.XMLPrintNodeData(var T: Text);
      begin
        inherited XMLPrintNodeData(T);
        WriteLn(T, PrintNodeIndention, '<value>$', hexstr(PUInt(value),sizeof(PUInt)*2), '</value>');
      end;
{$endif DEBUG_NODE_XML}

{*****************************************************************************
                             TSTRINGCONSTNODE
*****************************************************************************}

    constructor tstringconstnode.createstr(const s : string);
      var
         l : longint;
      begin
         inherited create(stringconstn);
         l:=length(s);
         len:=l;
         { stringdup write even past a #0 }
         setlength(valueas,l+1);
         valueas[l]:=#0;
         if l>0 then
           move(s[1],valueas[0],l);
         lab_str:=nil;
         cst_type:=cst_conststring;
         literalbytes:=nil;
         hasliteralbytes:=false;
      end;


    constructor tstringconstnode.createunistr(w : tcompilerwidestring);
      begin
         inherited create(stringconstn);
         len:=getlengthwidestring(w);
         initwidestring(valuews);
         copywidestring(w,valuews);
         lab_str:=nil;
         cst_type:=cst_unicodestring;
         literalbytes:=nil;
         hasliteralbytes:=false;
      end;


    constructor tstringconstnode.createpchar(s: pansichar; l: longint; def: tdef);
      begin
         inherited create(stringconstn);
         len:=l;
         setlength(valueas,l+1);
         valueas[l]:=#0;
         if l>0 then
           move(s[0],valueas[0],l);
         if assigned(def) and
            is_ansistring(def) then
           begin
             cst_type:=cst_ansistring;
             astringdef:=def;
           end
         else
           cst_type:=cst_conststring;
         lab_str:=nil;
         literalbytes:=nil;
         hasliteralbytes:=false;
      end;


    destructor tstringconstnode.destroy;
      begin
        if cst_type in [cst_widestring,cst_unicodestring] then
          donewidestring(valuews)
        else
          valueas:=nil;
        inherited destroy;
      end;


    constructor tstringconstnode.ppuload(t:tnodetype;ppufile:tcompilerppufile);
      var
        i : longint;
      begin
        inherited ppuload(t,ppufile);
        cst_type:=tconststringtype(ppufile.getbyte);
        len:=ppufile.getlongint;
        if cst_type in [cst_widestring,cst_unicodestring] then
          begin
            initwidestring(valuews);
            setlengthwidestring(valuews,len);
            { don't use getdata, because the compilerwidechars may have to
              be byteswapped
            }
{$if sizeof(tcompilerwidechar) = 2}
            for i:=0 to valuews.len-1 do
              valuews.data[i]:=ppufile.getword;
{$elseif sizeof(tcompilerwidechar) = 4}
            for i:=0 to valuews.len-1 do
              valuews.data[i]:=cardinal(ppufile.getlongint);
{$else}
           {$error Unsupported tcompilerwidechar size}
{$endif}
          end
        else
          begin
            setlength(valueas,len+1);
            valueas[len]:=#0;
            if len>0 then
              ppufile.getdata(valueas[0],len);
          end;
        lab_str:=tasmlabel(ppufile.getasmsymbol);
        if cst_type=cst_ansistring then
          ppufile.getderef(astringdefderef);
        hasliteralbytes:=ppufile.getliteralbytes(literalbytes);
      end;


    procedure tstringconstnode.ppuwrite(ppufile:tcompilerppufile);
      begin
        inherited ppuwrite(ppufile);
        ppufile.putbyte(byte(cst_type));
        ppufile.putlongint(len);
        if len>0 then
          if cst_type in [cst_widestring,cst_unicodestring] then
            ppufile.putdata(valuews.data[0],len*sizeof(tcompilerwidechar))
          else
            ppufile.putdata(valueas[0],len);
        ppufile.putasmsymbol(lab_str);
        if cst_type=cst_ansistring then
          ppufile.putderef(astringdefderef);
        ppufile.putliteralbytes(hasliteralbytes,literalbytes);
      end;


    procedure tstringconstnode.buildderefimpl;
      begin
        inherited buildderefimpl;
        if cst_type=cst_ansistring then
          astringdefderef.build(astringdef);
      end;


    procedure tstringconstnode.derefimpl;
      begin
        inherited derefimpl;
        if cst_type=cst_ansistring then
          astringdef:=tdef(astringdefderef.resolve);
      end;


    function tstringconstnode.dogetcopy : tnode;

      var
         n : tstringconstnode;

      begin
         n:=tstringconstnode(inherited dogetcopy);
         n.cst_type:=cst_type;
         n.len:=len;
         n.lab_str:=lab_str;
         if cst_type in [cst_widestring,cst_unicodestring] then
           begin
             initwidestring(n.valuews);
             copywidestring(valuews,n.valuews);
           end
         else
           begin
           setlength(n.valueas,len+1);
           n.valueas[len]:=#0;
           if len>0 then
             move(valueas[0],n.valueas[0],len);
           end;
         n.astringdef:=astringdef;
         if hasliteralbytes then
           n.adoptliteralbytes(literalbytes);
         dogetcopy:=n;
      end;


    function tstringconstnode.pass_typecheck:tnode;
      begin
        result:=nil;
        case cst_type of
          cst_conststring :
            begin
              { handle and store as array[0..len-1] of char }
              resultdef:=carraydef.create(0,len-1,s32inttype);
              tarraydef(resultdef).elementdef:=cansichartype;
              include(tarraydef(resultdef).arrayoptions,ado_IsConstString);
            end;
          cst_shortstring :
            resultdef:=cshortstringtype;
          cst_ansistring :
            if not assigned(astringdef) then
              resultdef:=getansistringdef
            else
              resultdef:=astringdef;
          cst_unicodestring :
            resultdef:=cunicodestringtype;
          cst_widestring :
            resultdef:=cwidestringtype;
          cst_longstring :
            resultdef:=clongstringtype;
        end;
      end;


    function tstringconstnode.pass_1 : tnode;
      begin
        result:=nil;
        if (cst_type in [cst_ansistring,cst_widestring,cst_unicodestring]) then
          begin
            if len=0 then
              expectloc:=LOC_CONSTANT
            else
              expectloc:=LOC_REGISTER
          end
        else
          expectloc:=LOC_CREFERENCE;
      end;


    function tstringconstnode.getpcharcopy : pansichar;
      var
         pc : pansichar;
      begin
         pc:=nil;
         getmem(pc,len+1);
         if pc=nil then
           Message(general_f_no_memory_left);
         pc[len]:=#0;
         if len>0 then
           move(valueas[0],pc^,len);
         getpcharcopy:=pc;
      end;

    function tstringconstnode.docompare(p: tnode): boolean;
      var
        i: SizeInt;
      begin
        result :=
          inherited docompare(p) and
          (len = tstringconstnode(p).len) and
          (lab_str = tstringconstnode(p).lab_str) and
          { This is enough as soon as labels are allocated, otherwise }
          { fall back to content compare.                             }
          (assigned(lab_str) or
            (cst_type = tstringconstnode(p).cst_type) and
            (fullcompare(tstringconstnode(p)) = 0))
          ;
        if not result or
           (hasliteralbytes<>tstringconstnode(p).hasliteralbytes) then
          exit(false);
        if hasliteralbytes then
          begin
            if length(literalbytes)<>length(tstringconstnode(p).literalbytes) then
              exit(false);
            for i:=0 to length(literalbytes)-1 do
              if literalbytes[i]<>tstringconstnode(p).literalbytes[i] then
                exit(false);
          end;
      end;


    procedure tstringconstnode.adoptliteralbytes(const b:TAnsiCharDynArray);
      begin
        hasliteralbytes:=true;
        literalbytes:=b;
      end;


    procedure tstringconstnode.setliteralbytes(s:pansichar; l:longint);
      begin
        hasliteralbytes:=true;
        setlength(literalbytes,l);
        if l>0 then
          move(s^,literalbytes[0],l);
      end;


    procedure tstringconstnode.getliteralbytes(out bytes:TAnsiCharDynArray);
      var
        cp: tstringencoding;
        l,l2: longint;
      begin
        if hasliteralbytes then
          begin
            bytes:=copy(literalbytes,0,length(literalbytes));
            exit;
          end;
        if not(cst_type in [cst_widestring,cst_unicodestring]) then
          begin
            setlength(bytes,len);
            if len>0 then
              move(valueas[0],bytes[0],len);
            exit;
          end;
        cp:=current_settings.sourcecodepage;
        if cp=CP_UTF8 then
          begin
            l2:=len;
            l:=UnicodeToUtf8(nil,0,valuews.asconstpunicodechar,l2);
            setlength(bytes,l);
            if l>0 then
              UnicodeToUtf8(@bytes[0],l,valuews.asconstpunicodechar,l2);
            if l>0 then
              setlength(bytes,l-1);
          end
        else
          begin
            setlength(bytes,len);
            if len>0 then
              unicode2ascii(valuews,pansichar(@bytes[0]),cp);
          end;
      end;


    procedure tstringconstnode.changestringtype(def:tdef);
      const
        st2cst : array[tstringtype] of tconststringtype = (
          cst_shortstring,cst_longstring,cst_ansistring,cst_widestring,cst_unicodestring);
      var
        pw : tcompilerwidestring;
        pc : pansichar;
        cp1 : tstringencoding;
        cp2 : tstringencoding;
        i,l,l2 : longint;
      begin
        if def.typ<>stringdef then
          internalerror(200510011);
        { convert ascii 2 unicode }
        if (tstringdef(def).stringtype in [st_widestring,st_unicodestring]) and
           not(cst_type in [cst_widestring,cst_unicodestring]) then
          begin
            if not hasliteralbytes then
              setliteralbytes(asconstpchar,len);
            initwidestring(valuews);
            if (cst_type=cst_conststring) and
               (current_settings.sourcecodepage=CP_UTF8) then
              begin
                { The scanner already turns quoted UTF-8 source text into a
                  wide token. Bytes still present in an untyped constant are
                  numeric #$xx fragments and denote ordinal code points. }
                setlengthwidestring(valuews,len);
                for i:=0 to len-1 do
                  valuews.data[i]:=byte(valueas[i]);
              end
            else
              ascii2unicode(asconstpchar,len,current_settings.sourcecodepage,valuews);
            valueas:=nil;
          end
        else
          { convert unicode 2 ascii }
          if (cst_type in [cst_widestring,cst_unicodestring]) and
            not(tstringdef(def).stringtype in [st_widestring,st_unicodestring]) then
            begin
              if is_rawbytestring(def) and hasliteralbytes then
                begin
                  len:=length(literalbytes);
                  setlength(valueas,len+1);
                  if len>0 then
                    move(literalbytes[0],valueas[0],len);
                  valueas[len]:=#0;
                  donewidestring(valuews);
                end
              else
                begin
                  cp1:=tstringdef(def).encoding;
                  if (cp1=globals.CP_NONE) or (cp1=0) then
                    cp1:=current_settings.sourcecodepage;
                  if (cp1=CP_UTF8) then
                    begin
                      l2:=len;
                      l:=UnicodeToUtf8(nil,0,valuews.asconstpunicodechar,l2);
                      setlength(valueas,l+1);
                      valueas[l]:=#0;
                      if l>0 then
                        UnicodeToUtf8(asconstpchar,l,valuews.asconstpunicodechar,l2);
                      len:=l-1;
                      donewidestring(valuews);
                    end
                  else
                    begin
                      setlength(valueas,getlengthwidestring(valuews)+1);
                      len:=Length(valueas)-1;
                      unicode2ascii(valuews,asconstpchar,cp1);
                      donewidestring(valuews);
                    end;
                end;
            end
        else
          if (tstringdef(def).stringtype = st_ansistring) and
             not(cst_type in [cst_widestring,cst_unicodestring]) then
            begin
              cp1:=tstringdef(def).encoding;
              if cp1=0 then
                cp1:=current_settings.sourcecodepage;
              if (cst_type = cst_ansistring) then
                begin
                  cp2:=tstringdef(resultdef).encoding;
                  if cp2=0 then
                    cp2:=current_settings.sourcecodepage;
                end
              else if (cst_type in [cst_shortstring,cst_conststring,cst_longstring]) then
                cp2:=current_settings.sourcecodepage
              else
                internalerror(2013112916);
              { don't change string if codepages are equal or string length is 0 }
              if (cp1<>cp2) and (len>0) then
                begin
                  if cpavailable(cp1) and cpavailable(cp2) then
                    changecodepage(asconstpchar,len,cp2,asconstpchar,cp1)
                  else if (cp1 <> globals.CP_NONE) and (cp2 <> globals.CP_NONE) then
                    begin
                      { if source encoding is UTF8 convert using UTF8->UTF16->destination encoding }
                      if (cp2=CP_UTF8) then
                        begin
                          if not cpavailable(cp1) then
                            begin
                              Message1(option_code_page_not_available,IntToStr(cp1));
                              exit;
                            end;
                          initwidestring(pw);
                          setlengthwidestring(pw,len);
                          { returns room for terminating 0 }
                          if len>0 then
                            l:=Utf8ToUnicode(pw.asconstpunicodechar,len,asconstpchar,len)
                          else
                            l:=1;
                          if (l<>getlengthwidestring(pw)) then
                            begin
                              setlengthwidestring(pw,l);
                              setlength(valueas,l);
                              valueas[l-1]:=#0;
                            end;
                          unicode2ascii(pw,valueas,cp1);
                          len:=l-1;
                          donewidestring(pw);
                        end
                      else
                      { if destination encoding is UTF8 convert using source encoding->UTF16->UTF8 }
                      if (cp1=CP_UTF8) then
                        begin
                          if not cpavailable(cp2) then
                            begin
                              Message1(option_code_page_not_available,IntToStr(cp2));
                              exit;
                            end;
                          initwidestring(pw);
                          setlengthwidestring(pw,len);
                          ascii2unicode(asconstpchar,len,cp2,pw);
                          { returns room for terminating 0 }
                          l:=UnicodeToUtf8(nil,0,pw.asconstpunicodechar,len);
                          if l<>len then
                            begin
                            setlength(valueas,l);
                            valueas[l-1]:=#0;
                            end;
                          UnicodeToUtf8(asconstpchar,l,pw.asconstpunicodechar,len);
                          len:=l-1;
                          donewidestring(pw);
                        end
                      else
                        begin
                          { output error message that encoding is not available for the compiler }
                          if not cpavailable(cp1) then
                            Message1(option_code_page_not_available,IntToStr(cp1));
                          if not cpavailable(cp2) then
                            Message1(option_code_page_not_available,IntToStr(cp2));
                        end;
                    end;
                end;
            end;
        cst_type:=st2cst[tstringdef(def).stringtype];
        resultdef:=def;
      end;

    function tstringconstnode.fullcompare(p: tstringconstnode): longint;
      begin
        if cst_type<>p.cst_type then
          InternalError(2009121701);
        if cst_type in [cst_widestring,cst_unicodestring] then
          result:=comparewidestrings(valuews,p.valuews)
        else
          result:=compareansistrings(asconstpchar,p.asconstpchar,len,p.len);
      end;

    function tstringconstnode.emit_data(tcb:ttai_typedconstbuilder):sizeint;
      var
        ss : shortstring;
        labofs : tasmlabofs;
        winlikewidestring : boolean;
      begin
        case tstringdef(resultdef).stringtype of
          st_shortstring:
            begin
              setlength(ss,len);
              if len>0 then
                move(valueas[0],ss[1],len);
              tcb.emit_shortstring_const(ss);
              result:=len+1;
            end;
          st_longstring:
            internalerror(2019070801);
          st_ansistring:
            begin
              labofs:=tcb.emit_ansistring_const(current_asmdata.asmlists[al_typedconsts],asconstpchar,len,tstringdef(resultdef).encoding);
              tcb.emit_string_offset(labofs,len,tstringdef(resultdef).stringtype,false,charpointertype);
              result:=voidpointertype.size;
            end;
          st_widestring,
          st_unicodestring:
            begin
              winlikewidestring:=(cst_type=cst_widestring) and (tf_winlikewidestring in target_info.flags);
              labofs:=tcb.emit_unicodestring_const(current_asmdata.asmlists[al_typedconsts],valuews,tstringdef(resultdef).encoding,winlikewidestring);
              tcb.emit_string_offset(labofs,len,tstringdef(resultdef).stringtype,false,widecharpointertype);
              result:=voidpointertype.size;
            end;
        end;
      end;

    function tstringconstnode.asrawbytestring: rawbytestring;
    begin
      Result:='';
      if Length(valueas)>0 then
        Result:=pansichar(@valueas[0]);
    end;

    var
      cEmptyString : ansichar = #0;

    function tstringconstnode.asconstpchar: pansichar;
    begin
      if length(valueas)>0 then
        Result:=@valueas[0]
      else
        Result:=@cEmptyString;
    end;

    class function tstringconstnode.emptydynstrnil: boolean;
      begin
        result:=true;
      end;

      procedure tstringconstnode.printnodedata(var T: Text);
      var
        u : unicodestring;

      begin
        inherited printnodedata(t);
        if length(valueas)>0 then
          writeln(t,printnodeindention,'value = "',pAnsichar(@valueas[0]),'"')
        else if assigned(valuews) and (valuews.len>0) then
          begin
          setlength(u,valuews.len);
          move(valuews.data[0],u[1],valuews.len*sizeof(unicodechar));
          writeln(t,printnodeindention,'value = "',u,'"');
          end
        else
          writeln(t,printnodeindention,'value = ""');
      end;

{$ifdef DEBUG_NODE_XML}
    procedure TStringConstNode.XMLPrintNodeData(var T: Text);
      var
        OutputStr: ansistring;
      begin
        inherited XMLPrintNodeData(T);
        Write(T, printnodeindention, '<stringtype>');
        case cst_type of
        cst_conststring:
          Write(T, 'conststring');
        cst_shortstring:
          Write(T, 'shortstring');
        cst_longstring:
          Write(T, 'longstring');
        cst_ansistring:
          Write(T, 'ansistring');
        cst_widestring:
          Write(T, 'widestring');
        cst_unicodestring:
          Write(T, 'unicodestring');
        end;
        WriteLn(T, '</stringtype>');
        WriteLn(T, printnodeindention, '<length>', len, '</length>');

        if len = 0 then
          begin
            WriteLn(T, printnodeindention, '<value />');
            Exit;
          end;

        case cst_type of
        cst_widestring, cst_unicodestring:
          begin
            { value_str is of type PCompilerWideString }
            SetLength(OutputStr, len);
            UnicodeToUtf8(PChar(OutputStr), PUnicodeChar(valuews.data), len + 1); { +1 for the null terminator }
          end;
        else
          OutputStr := PAnsichar(@valueas[0]);
          SetLength(OutputStr, len);
        end;

        WriteLn(T, printnodeindention, '<value>', SanitiseXMLString(OutputStr), '</value>');
      end;
{$endif DEBUG_NODE_XML}

{*****************************************************************************
                             TSETCONSTNODE
*****************************************************************************}

    constructor tsetconstnode.create(s : pconstset;def:tdef);

      begin
         inherited create(setconstn,nil);
         typedef:=def;
         if assigned(s) then
           begin
              new(value_set);
              value_set^:=s^;
           end
         else
           value_set:=nil;
      end;


    destructor tsetconstnode.destroy;
      begin
        if assigned(value_set) then
         dispose(value_set);
        inherited destroy;
      end;


    constructor tsetconstnode.ppuload(t:tnodetype;ppufile:tcompilerppufile);
      begin
        inherited ppuload(t,ppufile);
        ppufile.getderef(typedefderef);
        new(value_set);
        ppufile.getset(tppuset32(value_set^));
      end;


    procedure tsetconstnode.ppuwrite(ppufile:tcompilerppufile);
      begin
        inherited ppuwrite(ppufile);
        ppufile.putderef(typedefderef);
        ppufile.putset(tppuset32(value_set^));
      end;


    procedure tsetconstnode.buildderefimpl;
      begin
        inherited buildderefimpl;
        typedefderef.build(typedef);
      end;


    procedure tsetconstnode.derefimpl;
      begin
        inherited derefimpl;
        typedef:=tdef(typedefderef.resolve);
      end;

    type
       setbytes = array[0..31] of byte;
       Psetbytes = ^setbytes;

    procedure tsetconstnode.adjustforsetbase;
      var
        i, diff, databytes: longint;
      begin
        { Internally, the compiler stores all sets with setbase 0, so we have }
        { to convert the set to its actual format in case setbase<>0 when     }
        { writing it out                                                      }
        if (tsetdef(resultdef).setbase<>0) then
          begin
            if (tsetdef(resultdef).setbase and 7)<>0 then
              internalerror(2007091501);
            diff:=tsetdef(resultdef).setbase div 8;
            databytes:=(tsetdef(resultdef).setmax-
              tsetdef(resultdef).setbase) div 8+1;
            { This is endian-neutral in the new set format: in both cases, }
            { the first byte contains the first elements of the set.       }
            { Since the compiler/base rtl cannot contain packed sets before }
            { they work for big endian, it's no problem that the code below }
            { is wrong for the old big endian set format (setbase cannot be }
            { <>0 with non-packed sets).                                    }
            for i:=0 to databytes-1 do
              begin
                Psetbytes(value_set)^[i]:=Psetbytes(value_set)^[i+diff];
                Psetbytes(value_set)^[i+diff]:=0;
              end;
            { Delphi-compatible set storage rounds sizes 5..7 up to 8 bytes.
              Those ABI padding bytes have no source bits and must not read
              beyond the compiler's internal 0..255 set. }
            for i:=databytes to tsetdef(resultdef).size-1 do
              Psetbytes(value_set)^[i]:=0;
          end;
      end;


    function tsetconstnode.dogetcopy : tnode;
      var
         n : tsetconstnode;
      begin
         n:=tsetconstnode(inherited dogetcopy);
         if assigned(value_set) then
           begin
              new(n.value_set);
              n.value_set^:=value_set^
           end
         else
           n.value_set:=nil;
         n.typedef := typedef;
         n.lab_set:=lab_set;
         dogetcopy:=n;
      end;


    function tsetconstnode.pass_typecheck:tnode;
      begin
        result:=nil;
        resultdef:=typedef;
      end;


    function tsetconstnode.pass_1 : tnode;
      begin
         result:=nil;
         if is_smallset(resultdef) then
          expectloc:=LOC_CONSTANT
         else
          expectloc:=LOC_CREFERENCE;
      end;


    function tsetconstnode.docompare(p: tnode): boolean;
      begin
        docompare:=(inherited docompare(p)) and
                   (value_set^=Tsetconstnode(p).value_set^);
      end;


    function tsetconstnode.elements : AInt;
      var
        i : longint;
      begin
        result:=0;
        if not(assigned(value_set)) then
          exit;
        for i:=0 to tsetdef(resultdef).size-1 do
          result:=result+ PopCnt(Psetbytes(value_set)^[i]);
      end;


    function tsetconstnode.low: AInt;
      var
        i: ASizeInt;
      begin
        result:=0;
        if not(assigned(value_set)) then
          exit;
        i:=0;
        while i<=tsetdef(resultdef).setmax do
          begin
            if i in value_set^ then
              begin
                result:=i;
                exit;
              end;
            inc(i);
          end;
      end;


    function tsetconstnode.high: AInt;
      var
        i: ASizeInt;
      begin
        result:=0;
        if not(assigned(value_set)) then
          exit;
        i:=tsetdef(resultdef).setmax;
        while i>=tsetdef(resultdef).setbase do
          begin
            if i in value_set^ then
              begin
                result:=i;
                exit;
              end;
            dec(i);
          end;
      end;


    function tsetconstnode.emit_data(tcb:ttai_typedconstbuilder):sizeint;
      type
        setbytes=array[0..31] of byte;
        Psetbytes=^setbytes;
      var
        setval : aint;
        i : sizeint;
      begin
        if is_smallset(resultdef) then
          begin
            if (source_info.endian=target_info.endian) then
              begin
                { not plongint, because that will "sign extend" the set on 64 bit platforms }
                { if changed to "paword", please also modify "32-resultdef.size*8" and      }
                { cross-endian code below                                                   }
                { Extra aint type cast to avoid range errors                                }
                 setval:=aint(pCardinal(value_set)^)
              end
            else
              begin
                setval:=aint(reverse_longword(Pcardinal(value_set)^));
              end;
            if (target_info.endian=endian_big) then
              setval:=setval shr (32-resultdef.size*8);
            case resultdef.size of
              1:
                tcb.emit_ord_const(byte(setval),u8inttype);
              2:
                tcb.emit_ord_const(word(setval),u16inttype);
              4:
                tcb.emit_ord_const(longword(setval),u32inttype);
              8:
                tcb.emit_ord_const(qword(setval),u64inttype);
              else
                internalerror(2019070802);
            end;
          end
        else
          begin
            if (source_info.endian=target_info.endian) then
              for i:=0 to resultdef.size-1 do
                tcb.emit_tai(tai_const.create_8bit(Psetbytes(value_set)^[i]),u8inttype)
            else
              for i:=0 to resultdef.size-1 do
                tcb.emit_tai(tai_const.create_8bit(reverse_byte(Psetbytes(value_set)^[i])),u8inttype);
          end;
        result:=resultdef.size;
      end;


{*****************************************************************************
                               TNILNODE
*****************************************************************************}

    constructor tnilnode.create;

      begin
        inherited create(niln);
      end;

    function tnilnode.pass_typecheck:tnode;
      begin
        result:=nil;
        resultdef:=voidpointertype;
      end;

    function tnilnode.emit_data(tcb: ttai_typedconstbuilder): sizeint;
      begin
        if tpointerdef(resultdef).compatible_with_pointerdef_size(tpointerdef(voidpointertype)) then
          tcb.emit_tai(tai_const.Create_nil_dataptr,voidpointertype)
        else
          tcb.emit_tai(tai_const.Create_nil_codeptr,voidcodepointertype);
        result:=resultdef.size;
      end;

    function tnilnode.pass_1 : tnode;
      begin
        result:=nil;
        expectloc:=LOC_CONSTANT;
      end;

{*****************************************************************************
                            TGUIDCONSTNODE
*****************************************************************************}

    constructor tguidconstnode.create(const g:tguid);

      begin
         inherited create(guidconstn);
         value:=g;
      end;

    constructor tguidconstnode.ppuload(t:tnodetype;ppufile:tcompilerppufile);
      begin
        inherited ppuload(t,ppufile);
        ppufile.getguid(value);
      end;


    procedure tguidconstnode.ppuwrite(ppufile:tcompilerppufile);
      begin
        inherited ppuwrite(ppufile);
        ppufile.putguid(value);
      end;


    function tguidconstnode.dogetcopy : tnode;
      var
         n : tguidconstnode;
      begin
         n:=tguidconstnode(inherited dogetcopy);
         n.value:=value;
         n.lab_set:=lab_set;
         dogetcopy:=n;
      end;


    function tguidconstnode.pass_typecheck:tnode;
      begin
        result:=nil;
        resultdef:=rec_tguid;
      end;


    function tguidconstnode.pass_1 : tnode;
      begin
         result:=nil;
         expectloc:=LOC_CREFERENCE;
      end;


    function tguidconstnode.docompare(p: tnode): boolean;
      begin
        docompare :=
          inherited docompare(p) and
          (guid2string(value) = guid2string(tguidconstnode(p).value));
      end;

    function tguidconstnode.emit_data(tcb: ttai_typedconstbuilder): sizeint;
      begin
        tcb.emit_guid_const(value);
        result:=resultdef.size;
      end;

end.
