program CopyArrayField;
{$mode delphiunicode}
uses SysUtils;

type
  TLeaf=record
    Id:Integer;
    Name:UnicodeString;
    class operator Finalize(var D:TLeaf);
  end;
  TGroup=array of TLeaf;
  TTrigger=record
    Active:Boolean;
    class operator Assign(var D:TTrigger; const [ref] S:TTrigger);
    class operator Finalize(var D:TTrigger);
  end;
  TPacket=record
    A:array of TGroup;
    Data:array of Byte;
    class operator Assign(var D:TPacket; const [ref] S:TPacket);
  end;

var
  Packet:TPacket;
  Text:UnicodeString;
  Mode,Freed,Entered,Released:Integer;
  Trigger:array[0..0] of TTrigger;
  Leaves:TGroup;

class operator TTrigger.Assign(var D:TTrigger;const [ref] S:TTrigger);
begin
  D.Active:=True;
end;

class operator TTrigger.Finalize(var D:TTrigger);
begin
  If not D.Active then Exit;
  Inc(Released);
  If Mode=2 then raise EInvalidOp.Create('trigger');
end;

class operator TLeaf.Finalize(var D:TLeaf);
begin
  Inc(Freed);
  If D.Id<>Freed then Halt(13);
  If (Mode>0) and (Freed=1) then raise EAbort.Create('first');
  If (Mode>0) and (Freed=3) then raise EAbort.Create('last');
end;

class operator TPacket.Assign(var D:TPacket;const [ref] S:TPacket);
var I,J:Integer;
begin
  If Mode<0 then begin
    D.A:=S.A;
    D.Data:=S.Data;
    exit;
  end;
  SetLength(D.Data,32);
  SetLength(D.A,2);
  for I:=0 to 1 do begin
    SetLength(D.A[I],2);
    for J:=0 to 1 do begin
      D.A[I,J].Id:=2*I+J+1;
      D.A[I,J].Name:=Text;
    end;
  end;
  If Mode=2 then raise EInvalidOp.Create('copy');
end;

procedure Take(P:TPacket); noinline;
begin
  If (Length(P.A)=0) or (Length(P.Data)<>32) then Halt(1);
  Inc(Entered);
end;

procedure TakeGroup(Y:array of TTrigger; X:TGroup); noinline;
var I:Integer;
begin
  If not Y[0].Active then Halt(8);
  Inc(Entered);
  SetLength(X,3);
  for I:=0 to 2 do begin
    X[I].Id:=I+1;
    X[I].Name:=Text;
  end;
end;

procedure TryGroup;
begin
  Released:=0;
  Freed:=0;
  Entered:=0;
  try
    TakeGroup(Trigger,Leaves);
    If Mode<>0 then Halt(9);
  except
    on E:Exception do begin
      If Mode=2 then begin
        If not (E is EInvalidOp) or (E.Message<>'trigger') then Halt(10);
      end else If (Mode<>1) or not (E is EAbort) or (E.Message<>'first') then Halt(11);
    end;
  end;
  If (Freed<>3) or (Entered<>1) or (Released<>1) or (StringRefCount(Text)<>1) then Halt(12);
end;

procedure TryOne;
var I:Integer;
begin
  for I:=1 to 2 do begin
    Freed:=0;
    Entered:=0;
    try
      Take(Packet);
      If Mode<>0 then Halt(2);
    except
      on E:Exception do begin
        If Mode=2 then begin
          If not (E is EInvalidOp) or (E.Message<>'copy') then Halt(3);
        end else If (Mode<>1) or not (E is EAbort) or (E.Message<>'first') then Halt(4);
      end;
    end;
    If (Freed<>4) or (Entered<>Ord(Mode<>2)) or (StringRefCount(Text)<>1) then Halt(5);
  end;
end;

begin
  Text:='entry';
  UniqueString(Text);
  for Mode:=0 to 2 do begin
    TryOne;
    TryGroup;
  end;
  Mode:=-1;
  SetLength(Packet.A,1);
  SetLength(Packet.A[0],1);
  SetLength(Packet.Data,32);
  Packet.A[0,0].Id:=1;
  Packet.A[0,0].Name:=Text;
  Freed:=0;
  Take(Packet);
  If (Freed<>0) or (StringRefCount(Text)<>2) then Halt(6);
  Packet.A:=nil;
  If (Freed<>1) or (StringRefCount(Text)<>1) then Halt(7);
  WriteLn('COPY_ARRAY_FIELD_PASS');
end.
