type
  TItem=record
    Id: Integer;
    Text: UnicodeString;
    class operator Initialize(out D:TItem);
    class operator Finalize(var D:TItem);
    class operator Assign(var D:TItem; const [ref] S:TItem);
  end;
  TTwo=array [0..1] of TItem;
var
  Source:TItem;
  Pair:TTwo;
  Live:array[1..4096] of Boolean;
  Active:Boolean;
  Made,Done,Caught,Errors,Attempts,Assigns,I,Raised,CaseId,Mode:Integer;

class operator TItem.Initialize(out D:TItem);
begin
  D.Id:=0;
  If not Active then Exit;
  Inc(Attempts);
  If (Mode=1) and (Attempts=1) or (Mode=2) and (Attempts=2) then begin
    Inc(Raised);
    raise EAbort.Create('Init');
  end;
  Inc(Made);
  If Made>High(Live) then Halt(19);
  D.Id:=Made;
  Live[Made]:=True;
end;

class operator TItem.Assign(var D:TItem; const [ref] S:TItem);
begin
  Inc(Assigns);
  If D.Id=0 then Halt(12);
  D.Text:=IntToStr(D.Id);
  If (Mode=3) and (Assigns=1) or (Mode=4) and (Assigns=2) then begin
    Inc(Raised);
    raise EAbort.Create('Assign');
  end;
end;

class operator TItem.Finalize(var D:TItem);
begin
  If not Active then Exit;
  If (D.Id<1) or (D.Id>Made) or not Live[D.Id] then Halt(13);
  If (D.Text<>'') and (D.Text<>IntToStr(D.Id)) then Inc(Errors);
  Live[D.Id]:=False;
  Inc(Done);
end;

procedure Check; noinline;
begin
  If Done<>Made then begin
    Inc(Errors);
    If Errors<3 then WriteLn('outstanding case=',CaseId,' at=',I,' made=',Made,' done=',Done);
  end;
end;

procedure Observe(const X:TItem); noinline;
begin
  If (X.Id<1) or not Live[X.Id] or (X.Text<>IntToStr(X.Id)) then Halt(11);
  If Mode=5 then begin
    Inc(Raised);
    raise EAbort.Create('Body');
  end;
end;

procedure Take(X:TItem); noinline;
begin Observe(X); end;

procedure TakeBoth(X,Y:TItem); noinline;
begin
  Observe(X);
  Observe(Y);
end;

procedure TakeArray(X:TTwo); noinline;
begin
  Observe(X[0]);
  Observe(X[1]);
end;

procedure InlineBoth(X,Y:TItem); inline;
var Tmp:TItem;
begin
  Tmp:=X;
  Observe(X);
  Observe(Y);
  Observe(Tmp);
end;

function Extra:Integer; noinline;
begin
  If Mode=6 then begin
    Inc(Raised);
    raise EAbort.Create('Arg');
  end;
  Result:=1;
end;

procedure WithExtra(X:TItem;Y:Integer); noinline;
begin
  If Y<>1 then Halt(14);
  Observe(X);
end;

procedure WithExtra2(Y:Integer;X:TItem); noinline;
begin
  If Y<>1 then Halt(14);
  Observe(X);
end;

function InnerHandled:Integer; inline;
var Before:Integer;
begin
  Before:=Made-Done;
  try
    raise EAbort.Create('handled');
  except
    on E:EAbort do
      If Before<>Made-Done then Halt(18);
  end;
  Result:=1;
end;

procedure Verify;
begin
  If (Errors<>0) or (Made=0) or (Made<>Done) or (Caught<>90) or (Caught<>Raised) then Halt(1);
  Caught:=0;
  Raised:=0;
end;
