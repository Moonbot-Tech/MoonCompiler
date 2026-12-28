program OpenArrayLifetime;
{$mode delphi}{$H+}
uses SysUtils;
type
  TItem = record
    Owned: Boolean;
    Text: UnicodeString;
    class operator Initialize(out Dest: TItem);
    class operator Assign(var Dest: TItem; const [ref] Source: TItem);
    class operator Finalize(var Dest: TItem);
  end;

var
  Calls, Finished, Acquired, Released, Entered, FailAt, FailFinal: Integer;
  A, B: array[1..3] of TItem;
  Text: array[1..2] of UnicodeString;

class operator TItem.Initialize(out Dest: TItem);
begin
  Dest.Owned:=False;
end;

class operator TItem.Assign(var Dest: TItem; const [ref] Source: TItem);
begin
  Inc(Calls);
  If Calls=FailAt then raise Exception.Create('assign');
  Dest.Text:=Source.Text;
  Dest.Owned:=True;
  Inc(Acquired);
end;

class operator TItem.Finalize(var Dest: TItem);
begin
  If Dest.Owned then begin
    Inc(Released);
    Dest.Owned:=False;
    Dest.Text:='';
    If Released=FailFinal then raise Exception.Create('finalize');
  end;
end;

procedure Receive(X, Y: array of TItem; Z: array of UnicodeString; BodyFails: Boolean); noinline;
begin
  Inc(Entered);
  If (Length(X)<>3) or (Length(Y)<>3) or (Length(Z)<>2) then Halt(10);
  If not X[1].Owned or not Y[0].Owned or (Y[2].Text<>'B3') or (Z[0]<>'text1') then Halt(11);
  X[0].Text:='local';
  Z[0]:='local';
  If BodyFails then raise Exception.Create('body');
end;

procedure AliasPair(X,Y: array of TItem); cdecl; noinline;
begin
  Inc(Entered);
  If (Length(X)<>1) or (Length(Y)<>1) then Halt(12);
  X[0].Text:='changed';
  If Y[0].Text<>'A2' then Halt(13);
end;

procedure EmptyPair(X,Y: array of TItem); noinline;
begin
  If (Length(X)<>0) or (Length(Y)<>1) or not Y[0].Owned then Halt(14);
end;

procedure Single(X: array of TItem); noinline;
begin
  If not X[0].Owned then Halt(27);
end;

procedure Run(AssignAt, FinalAt: Integer; BodyFails: Boolean);
var
  Caught: UnicodeString;
begin
  Calls:=0; Acquired:=0; Released:=0; Entered:=0;
  FailAt:=AssignAt; FailFinal:=FinalAt;
  Caught:='';
  try
    Receive(A,B,Text,BodyFails);
  except
    on E:Exception do Caught:=E.Message;
  end;
  If (Acquired<>Released) or (A[1].Text<>'A1') or (Text[1]<>'text1') then begin
    WriteLn('assignment=',AssignAt,' final=',FinalAt,' acquired=',Acquired,' released=',Released);
    Halt(20);
  end;
  If AssignAt>0 then begin
    If (Entered<>0) or (Calls<>AssignAt) then Halt(21);
    // The current array owns its cleanup. On the first assignment of the
    // next array no owned elements can throw until the group rolls back.
    If (FinalAt>0) and (AssignAt<>4) then begin
      If Caught<>'finalize' then Halt(30);
    end else If Caught<>'assign' then Halt(31);
  end else begin
    If (Entered<>1) or (Calls<>6) then Halt(22);
    If BodyFails then begin
      If Caught<>'body' then Halt(23);
    end else If FinalAt>0 then begin
      If Caught<>'finalize' then Halt(24);
    end else If Caught<>'' then Halt(25);
  end;
  Inc(Finished);
end;

var I: Integer;
begin
  for I:=1 to 3 do begin
    A[I].Text:='A'+IntToStr(I);
    B[I].Text:='B'+IntToStr(I);
  end;
  for I:=1 to 2 do Text[I]:='text'+IntToStr(I);
  for I:=0 to 6 do Run(I,0,False);
  for I:=2 to 6 do Run(I,1,False);
  Run(0,0,True);
  for I:=1 to 6 do Run(0,I,False);
  FailAt:=0;
  for I:=1 to 3 do begin
    Acquired:=0;
    Released:=0;
    FailFinal:=I;
    try
      Single(A);
      Halt(28);
    except
      on E:Exception do If E.Message<>'finalize' then raise;
    end;
    If (Acquired<>3) or (Released<>3) then Halt(29);
    Inc(Finished);
  end;
  FailFinal:=0;
  AliasPair(A[2..2],A[2..2]);
  EmptyPair([],B[1..1]);
  If (Acquired<>Released) or (A[2].Text<>'A2') then Halt(26);
  WriteLn('OPEN_ARRAY_LIFETIME_PASS cases=',Finished);
end.
