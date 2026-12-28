program OpenCleanup;
{$mode delphiunicode}
uses SysUtils;

type
  TLeaf = record
    Value: UnicodeString;
    class operator Assign(var Dest: TLeaf; const [ref] Source: TLeaf);
    class operator Finalize(var Item: TLeaf);
  end;
  TBranch = record
    Prefix: array[1..16] of UnicodeString;
    Leaves: array[1..2] of TLeaf;
  end;
  TEnvelope = record
    Name: UnicodeString;
    Branch: TBranch;
    Last: TLeaf;
  end;
var
  Inputs: array[1..2] of TEnvelope;
  Active: Boolean;
  Seen, Cases, FailAt, SecondAt: Integer;

class operator TLeaf.Assign(var Dest:TLeaf; const [ref] Source:TLeaf);
begin
  Dest.Value:=Source.Value;
end;

class operator TLeaf.Finalize(var Item:TLeaf);
begin
  If not Active then Exit;
  Inc(Seen);
  If Item.Value<>IntToStr(Seen) then Halt(2);
  If Seen=FailAt then raise EAbort.Create('first');
  If Seen=SecondAt then raise EAbort.Create('second');
end;

procedure Take(Items:array of TEnvelope); noinline;
begin
  If (Length(Items)<>2) or (Items[1].Branch.Leaves[2].Value<>'6') then Halt(3);
end;

procedure TakeOne(Item:TEnvelope); noinline;
begin
  If Item.Branch.Leaves[2].Value<>'3' then Halt(7);
end;

procedure Check(const Item:TEnvelope);
begin
  If (StringRefCount(Item.Name)<>1) or (StringRefCount(Item.Last.Value)<>1) or
     (StringRefCount(Item.Branch.Prefix[1])<>1) or
     (StringRefCount(Item.Branch.Leaves[1].Value)<>1) or
     (StringRefCount(Item.Branch.Leaves[2].Value)<>1) then Halt(4);
end;

procedure Setup(var Item:TEnvelope; Start:Integer);
begin
  Item.Name:=IntToStr(Start+10);
  Item.Branch.Prefix[1]:=IntToStr(Start+20);
  Item.Last.Value:=IntToStr(Start);
  Item.Branch.Leaves[1].Value:=IntToStr(Start+1);
  Item.Branch.Leaves[2].Value:=IntToStr(Start+2);
end;

var
  Failed: Boolean;
begin
  Setup(Inputs[1],1);
  Setup(Inputs[2],4);
  Active:=True;
  for FailAt:=0 to 6 do
    for SecondAt:=1 to 7 do begin
      If ((FailAt=0) and (SecondAt<>7)) or (SecondAt<=FailAt) then Continue;
      Seen:=0;
      Failed:=False;
      try
        Take(Inputs);
      except
        on E:EAbort do begin
          If E.Message<>'first' then Halt(5);
          Failed:=True;
        end;
      end;
      If (Failed<>(FailAt>0)) or (Seen<>6) then Halt(6);
      Check(Inputs[1]);
      Check(Inputs[2]);
      Inc(Cases);
    end;
  for FailAt:=0 to 3 do begin
    SecondAt:=FailAt+1;
    If FailAt=0 then SecondAt:=4;
    Seen:=0;
    Failed:=False;
    try
      TakeOne(Inputs[1]);
    except
      on E:EAbort do begin
        If E.Message<>'first' then Halt(8);
        Failed:=True;
      end;
    end;
    If (Failed<>(FailAt>0)) or (Seen<>3) then Halt(9);
    Check(Inputs[1]);
    Inc(Cases);
  end;
  Active:=False;
  WriteLn('OPEN_CLEANUP_PASS ',Cases);
end.
