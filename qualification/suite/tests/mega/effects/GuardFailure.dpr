program GuardFailure;
{$mode delphiunicode}
uses SysUtils;
type
  TItem = record
    S: UnicodeString;
    class operator Initialize(out D:TItem);
    class operator Assign(var D:TItem; const [ref] S:TItem);
    class operator Finalize(var D:TItem);
  end;
  TPlain = record
    N: Integer;
    class operator Initialize(out D:TPlain);
    class operator Finalize(var D:TPlain);
  end;
  TTriple = array[1..3] of TItem;
  TBundle = record A,B,C:TItem; end;
  TBase = class A,B:TItem; end;
  TChild = class(TBase) C:TItem; end;
var
  X: TItem;
  Triple: TTriple;
  Bundle: TBundle;
  Made, Freed, Caught, FinallyRuns: Integer;
  Active, BreakCopy, BreakInit, FailPlain: Boolean;
  Other:TPlain;
  Starts,Stops:Integer;

class operator TPlain.Initialize(out D:TPlain);
begin
  If Active then Inc(Starts);
  If FailPlain then raise EAbort.Create('plain');
end;
class operator TPlain.Finalize(var D:TPlain);
begin
  If Active then Inc(Stops);
end;
procedure Inspect(P:TPlain); inline;
begin
  If P.N<>11 then Halt(16);
end;

procedure Ignore(P:TPlain;var Count:Integer); inline;
begin
  Inc(Count);
end;

procedure ReadOnlyCopy;
var
  L:TPlain;
  I,Skipped:Integer;
begin
  L.N:=11;
  Other.N:=11;
  Starts:=0;
  Stops:=0;
  Skipped:=0;
  FailPlain:=True;
  Ignore(L,Skipped);
  If (Skipped<>1) or (Starts<>0) or (Stops<>0) then Halt(21);
  for I:=0 to 1 do begin
    FailPlain:=True;
    try
      If I=0 then Inspect(L) else Inspect(Other);
      Halt(17);
    except
      on E:EAbort do If E.Message<>'plain' then Halt(18);
    end;
    FailPlain:=False;
    If (Starts<>2*I+1) or (Stops<>I) then Halt(19);
    If I=0 then Inspect(L) else Inspect(Other);
    If (Starts<>2*I+2) or (Stops<>I+1) then Halt(20);
  end;
end;

procedure Mixed(A:TPlain; S:UnicodeString; B:TItem); inline;
begin
  A.N:=Length(B.S);
  S:=B.S;
  If (A.N<>0) or (S='') then Halt(12);
end;
procedure Reverse(B:TItem; S:UnicodeString; A:TPlain); inline;
begin
  A.N:=Length(B.S);
  S:=B.S;
  If (A.N<>0) or (S='') then Halt(13);
end;
class operator TItem.Initialize(out D:TItem);
begin
  If not Active then Exit;
  If BreakInit then begin
    If Made=2 then raise EAbort.Create('init');
    D.S:=X.S;
  end;
  Inc(Made);
end;
class operator TItem.Assign(var D:TItem; const [ref] S:TItem);
begin
  D.S:=S.S;
  If BreakCopy then raise EAbort.Create('copy');
end;
class operator TItem.Finalize(var D:TItem);
begin
  If Active then begin
    Inc(Freed);
    raise EInvalidOp.Create('destroy');
  end;
end;
procedure TakeArray(A:array of TItem); noinline;
begin
  Halt(7);
end;
procedure TakeStatic(A:TTriple); noinline;
begin
  Halt(8);
end;
procedure TakeBundle(A:TBundle); noinline;
begin
  Halt(9);
end;
procedure Partial;
var I:Integer;
begin
  BreakInit:=True;
  for I:=1 to 6 do begin
    Made:=0;
    Freed:=0;
    If I>4 then Made:=2;
    try
      case I of
        1: TakeArray(Triple);
        2: TakeStatic(Triple);
        3: TakeBundle(Bundle);
        4: TChild.Create.Free;
        5: Mixed(Other,X.S,X);
        6: Reverse(X,X.S,Other);
      end;
      Halt(10);
    except
      on E:EAbort do
        If (E.Message<>'init') or (Made<>2) or (Freed<>2*Ord(I<=4)) or
           (Starts<>Ord(I=6)) or (Stops<>Starts) or (StringRefCount(X.S)<>1) then Halt(11);
    end;
  end;
end;

procedure Take(A:TItem); noinline;
begin
  If BreakCopy or (A.S<>'one') then Halt(1);
end;
procedure TakeInline(A,B:TItem); inline;
begin
  If (A.S<>'one') or (B.S<>'one') then Halt(4);
end;
procedure Test;
var I:Integer;
begin
  BreakCopy:=True;
  for I:=1 to 3 do
    try
      If I=3 then
        TakeInline(X,X)
      else If I=1 then
        try
          Take(X);
        finally
          Inc(FinallyRuns);
        end
      else
        Take(X);
    except
      on E:EAbort do begin
        If (E.Message<>'copy') or (Made<>Freed) or (StringRefCount(X.S)<>1) then Halt(2);
        Inc(Caught);
      end;
    end;
  BreakCopy:=False;
  for I:=1 to 3 do
    try
      try
        If I=1 then Take(X) else TakeInline(X,X);
      finally
        If (Made<>Freed) or (StringRefCount(X.S)<>1) then Halt(5);
        Inc(FinallyRuns);
      end;
    except
      on E:EInvalidOp do begin
        If E.Message<>'destroy' then Halt(6);
        Inc(Caught);
      end;
    end;
end;
begin
  X.S:='one';
  UniqueString(X.S);
  Active:=True;
  Test;
  If (Made<>9) or (Freed<>9) or (Caught<>6) or (FinallyRuns<>4) then Halt(3);
  Partial;
  ReadOnlyCopy;
  Active:=False;
  WriteLn('GUARD_FAILURE_PASS');
end.
