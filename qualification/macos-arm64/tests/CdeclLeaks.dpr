program CdeclLeaks;
{$mode delphi}
uses SysUtils;
var
 OldMM,TestMM:TMemoryManager;
 A:array[0..36] of Integer;
 Watch:Pointer;
 N,Released,Calls:LongInt;
function HookGetMem(Size:PtrUInt):Pointer;
begin
 Result:=OldMM.GetMem(Size);
 if Size=SizeOf(A) then begin Watch:=Result;Inc(N);end;
end;
function HookFreeMem(P:Pointer):PtrUInt;
begin
 if (Watch<>nil) and (Watch=P) then begin Inc(Released);Watch:=nil;end;
 Result:=OldMM.FreeMem(P);
end;
procedure Fail; noinline;
begin
 raise Exception.Create('error');
end;
procedure TakePas(X:array of Integer);noinline;
begin
 X[0]:=1;
 if (@X[0]=Watch) and (Length(X)=37) then Inc(Calls);
 Fail;
end;
procedure TakeCdecl(X:array of Integer);cdecl;noinline;
begin
 X[0]:=1;
 if (@X[0]=Watch) and (Length(X)=37) then Inc(Calls);
 Fail;
end;
var I:Integer;
begin
 GetMemoryManager(OldMM);
 TestMM:=OldMM;TestMM.GetMem:=@HookGetMem;TestMM.FreeMem:=@HookFreeMem;
 for I:=0 to 1 do begin
   N:=0;Released:=0;Calls:=0;Watch:=nil;
   SetMemoryManager(TestMM);
   try
     try
       If I=0 then TakePas(A) else TakeCdecl(A);
       Halt(3);
     except
       on E:Exception do If E.Message<>'error' then raise;
     end;
   finally
     SetMemoryManager(OldMM);
   end;
   WriteLn('cdecl=',I,' alloc=',N,' calls=',Calls,' freed=',Released,' original=',A[0]);
   If (N<>1) or (Calls<>1) or (Released<>1) or (A[0]<>0) or (Watch<>nil) then Halt(4);
 end;
end.
