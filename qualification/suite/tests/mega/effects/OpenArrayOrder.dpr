program OpenArrayOrder;
{$mode delphiunicode}
uses SysUtils;
var Data: String; N, Alive, FailAt: Integer;
type
 TVal=record
  Id: Integer;
  Intf: IInterface;
  class operator Initialize(out Value:TVal);
  class operator Assign(var Dest:TVal; const [ref] Src:TVal);
  class operator Finalize(var Value:TVal);
 end;
 TTracked=class(TInterfacedObject)
  destructor Destroy;override;
 end;
 TSub = array[1..2] of TVal;
destructor TTracked.Destroy;begin Dec(Alive);inherited;end;
class operator TVal.Initialize(out Value:TVal);begin Value.Id:=0;end;
class operator TVal.Assign(var Dest:TVal; const [ref] Src:TVal);
begin Dest.Id:=Src.Id;Dest.Intf:=TTracked.Create;Inc(Alive);end;
class operator TVal.Finalize(var Value:TVal);
begin
 if Assigned(Value.Intf) then begin
   Inc(N);
   Data:=Data+IntToStr(Value.Id);
   if N=FailAt then raise Exception.Create('final');
 end;
end;
procedure Mixed(A:array of TVal; B:TVal; C:array of TVal); noinline;
begin WriteLn(A[0].Id,B.Id,C[0].Id);end;
procedure Unused(A:array of TVal; B:TVal; C:array of TVal); noinline;
begin
  If A[0].Id+C[0].Id<>4 then Halt(11);
end;
procedure Nested(A:array of TSub); noinline;
begin WriteLn(A[0][1].Id,A[0][2].Id); end;
var
 A,B,C: array[1..1] of TVal;
 X:array[1..2] of TSub;
begin
 A[1].Id:=1;B[1].Id:=2;C[1].Id:=3;
 Mixed(A,B[1],C);
 WriteLn('normal order=',Data,' alive=',Alive);
 If (Data<>'123') or (Alive<>0) then Halt(1);
 Data:='';
 Unused(A,B[1],C);
 If (Data<>'123') or (Alive<>0) then Halt(10);
 X[1][1].Id:=4;X[1][2].Id:=5;X[2][1].Id:=6;X[2][2].Id:=7;
 N:=0;Data:='';FailAt:=1;
 try Nested(X);except on E:Exception do WriteLn(E.Message);end;
 WriteLn('nested order=',Data,' alive=',Alive);
 If (Data<>'4567') or (Alive<>0) then Halt(2);
 for FailAt:=1 to 3 do begin
   N:=0;
   Data:='';
   try
     Mixed(A,B[1],C);
     Halt(3);
   except
     on E:Exception do If E.Message<>'final' then raise;
   end;
   WriteLn('mixed order=',Data,' alive=',Alive);
   If (Data<>'123') or (Alive<>0) then Halt(4);
 end;
end.
