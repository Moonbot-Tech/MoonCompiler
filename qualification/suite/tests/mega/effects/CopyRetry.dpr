program CopyRetry;
{$mode delphiunicode}
uses SysUtils;

type
  TItem = record
    Id: Integer;
    class operator Initialize(out D: TItem);
    class operator Assign(var D: TItem; const [ref] S: TItem);
    class operator Finalize(var D: TItem);
  end;
var
  Source: TItem;
  Live: array[1..5] of Boolean;
  Made, Released, Caught, Invalid, Bodies: Integer;
  Active, FailCopy, FailBody: Boolean;
  Errors: Integer;

class operator TItem.Initialize(out D: TItem);
begin
  D.Id:=0;
  If not Active then Exit;
  If Made<>Released then Inc(Errors);
  Inc(Made);
  If Made>5 then Halt(2);
  D.Id:=Made;
  Live[Made]:=True;
end;

class operator TItem.Assign(var D: TItem; const [ref] S: TItem);
begin
  If FailCopy then raise EAbort.Create('copy');
end;

class operator TItem.Finalize(var D: TItem);
begin
  If not Active then Exit;
  If (D.Id<1) or (D.Id>5) or not Live[D.Id] then begin
    Inc(Invalid);
    Exit;
  end;
  Live[D.Id]:=False;
  Inc(Released);
end;

procedure Take(X: TItem); noinline;
begin
  Inc(Bodies);
  If X.Id<1 then Halt(3);
  If FailBody then raise EAbort.Create('body');
end;

procedure SeparateFrame; noinline;
begin
  Take(Source);
end;

procedure RepeatCall(Separate: Boolean); noinline;
var I: Integer;
begin
  for I:=1 to 5 do
    try
      If Separate then SeparateFrame else Take(Source);
    except
      on E:EAbort do Inc(Caught);
    end;
end;

procedure Inspect(Separate, Fail, RaiseBody: Boolean);
begin
  Made:=0;
  Released:=0;
  Caught:=0;
  Invalid:=0;
  Bodies:=0;
  FailCopy:=Fail;
  FailBody:=RaiseBody;
  FillChar(Live,SizeOf(Live),0);
  Active:=True;
  RepeatCall(Separate);
  Active:=False;
  If (Made<>5) or (Released<>5) or (Invalid<>0) or (Caught<>5*Ord(Fail or RaiseBody)) or
     (Bodies<>5*Ord(not Fail)) then Inc(Errors);
  WriteLn('frame=',Ord(Separate),' copy=',Ord(Fail),' bodyfail=',Ord(RaiseBody),
          ' made=',Made,' released=',Released,' invalid=',Invalid,' caught=',Caught,' body=',Bodies);
end;

begin
  Inspect(False,False,False);
  Inspect(True,True,False);
  Inspect(True,False,True);
  If ParamStr(1)<>'controls' then begin
    Inspect(False,True,False);
    Inspect(False,False,True);
  end;
  If Errors<>0 then Halt(1);
  WriteLn('COPY_RETRY_PASS');
end.
