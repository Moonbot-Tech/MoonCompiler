program OpenArrayOwnership;
{$mode delphiunicode}
uses SysUtils;
type
  TCounter=class(TObject,IInterface)
    Refs:Integer;
    function QueryInterface(constref IID:TGUID;out Obj):HResult; {$ifdef MSWINDOWS}stdcall{$else}cdecl{$endif};
    function _AddRef:Integer; {$ifdef MSWINDOWS}stdcall{$else}cdecl{$endif};
    function _Release:Integer; {$ifdef MSWINDOWS}stdcall{$else}cdecl{$endif};
  end;
  TItem=record
    Owned:Boolean;
    Ref:IInterface;
    class operator Initialize(out Dest: TItem);
    class operator Assign(var Dest: TItem; const [ref] Source: TItem);
    class operator Finalize(var Dest: TItem);
  end;
  TPair=array[0..1] of TItem;
var
  A:array[0..1] of TItem;
  Pairs:array[0..1] of TPair;
  V:array[0..0] of IInterface;
  O:TCounter;
  Mode,Added,Released,BeforeZero,Body:Integer;
  Caught:Boolean;
  function TCounter.QueryInterface(constref IID:TGUID;out Obj):HResult; {$ifdef MSWINDOWS}stdcall{$else}cdecl{$endif};
  begin Result:=E_NOINTERFACE; end;
  function TCounter._AddRef:Integer; {$ifdef MSWINDOWS}stdcall{$else}cdecl{$endif};
  begin
    if Mode=2 then raise Exception.Create('ref');
    if (Mode=1) and (Refs=0) then Inc(BeforeZero);
    Inc(Refs); Result:=Refs;
  end;
  function TCounter._Release:Integer; {$ifdef MSWINDOWS}stdcall{$else}cdecl{$endif};
  begin Dec(Refs); Result:=Refs; end;
class operator TItem.Initialize(out Dest: TItem);
begin Dest.Owned:=False; end;
class operator TItem.Assign(var Dest: TItem; const [ref] Source: TItem);
begin
  if Mode=1 then V[0]:=nil;
  Dest.Owned:=True;
  if Mode=4 then Dest.Ref:=Source.Ref;
  Inc(Added);
end;
class operator TItem.Finalize(var Dest: TItem);
begin
  if Dest.Owned then begin
    Inc(Released); Dest.Owned:=False;
    If (Mode>=3) and (Released=1) then raise Exception.Create('final');
  end;
end;
procedure Mixed(X: array of IInterface; Y: array of TItem); noinline;
begin
 if Assigned(X[0]) and Y[0].Owned then Inc(Body);
end;
procedure Scalar(X: IInterface; Y,Z: array of TItem); noinline;
begin
  If Assigned(X) and Y[0].Owned and Z[0].Owned then Inc(Body);
  X:=nil;
end;
procedure LastScalar(Y: array of TItem; X: IInterface); noinline;
begin
  If Assigned(X) and Y[0].Owned then Inc(Body);
end;
procedure Nested(X: array of TPair); noinline;
begin
 if X[1][1].Owned then Inc(Body);
end;
procedure Plain(X: array of TItem); noinline;
begin
 if X[0].Owned then Inc(Body);
end;
procedure Test(I:Integer);
begin
 Mode:=0;Body:=0;Added:=0;Released:=0;BeforeZero:=0;O:=TCounter.Create;
 if (I<3) or (I>4) then V[0]:=O else if I=4 then A[0].Ref:=O;
 Mode:=I;
 If I>4 then Mode:=(I-5) mod 2+1;
 try
  Caught:=False;
  case I of
   1,2:Mixed(V,A);
   3:Nested(Pairs);
   4:Plain(A);
   5,6:Scalar(V[0],A,A);
   7,8:LastScalar(A,V[0]);
  end;
 except
   on E:Exception do begin
     Caught:=True;
     If (Mode=2) and (E.Message<>'ref') then raise;
     If (Mode>=3) and (E.Message<>'final') then raise;
   end;
 end;
 V[0]:=nil;A[0].Ref:=nil;
 WriteLn('case=',I,' body=',Body,' copied=',Added,' final=',Released,' refs=',O.Refs,' dead_calls=',BeforeZero);
 If (O.Refs<>0) or (BeforeZero<>0) or (Added<>Released) then Halt(10+I);
 If (Caught<>(Mode>1)) or (Body<>Ord(Mode<>2)) then Halt(20+I);
 O.Free;
end;
begin
 Test(1);Test(2);Test(3);Test(4);Test(5);Test(6);Test(7);Test(8);
end.
