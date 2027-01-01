program FinallyPaths;

{$ifdef FPC}{$mode delphi}{$else}{$APPTYPE CONSOLE}{$endif}
{$inline on}

uses SysUtils;

type
  EBody = class(Exception);
  ECleanup = class(Exception);
  TToken = class(TInterfacedObject)
    destructor Destroy; override;
  end;

var
  Trace, Calls, Freed: Integer;

procedure Mark(Digit: Integer);
begin
  Trace := 10 * Trace + Digit;
end;

destructor TToken.Destroy;
begin
  Inc(Freed);
  Mark(8);
  inherited;
end;

procedure Check(Ok: Boolean; Code: Integer);
begin
  If not Ok then begin
    WriteLn('FAIL ', Code, ' trace=', Trace, ' calls=', Calls, ' freed=', Freed);
    Halt(1);
  end;
  Trace := 0;
end;

function Evaluate(Value: Integer): Integer;
begin
  Inc(Calls);
  Mark(2);
  If Value < 0 then raise EBody.Create('result');
  Result := Value;
end;

function Tail(Mode: Integer): Integer;
begin
  Result := 5;
  try
    Mark(1);
    If Mode = 0 then Exit;
    If Mode < 2 then Exit(Evaluate(Mode));
    Mark(3);
    Result := Mode;
  finally
    Mark(4);
    Inc(Result, 10);
    If Mode = 3 then raise ECleanup.Create('normal');
  end;
end;

function Managed(Mode: Integer): string;
var
  Token: IInterface;
begin
  Token := TToken.Create;
  try
    If Mode = 0 then Exit('early');
    If Mode = 1 then Exit('other');
    Result := 'late';
  finally
    If Token = nil then Halt(2);
    Mark(4);
    Result := Result + '!';
    If Mode = 1 then raise ECleanup.Create('early');
  end;
end;

function NotLast(Early: Boolean): Integer;
begin
  try
    If Early then Exit(7);
    Mark(1);
  finally
    Mark(4);
  end;
  Result := 9;
  Mark(5);
end;

procedure Nested(Early: Boolean);
begin
  try
    try
      If Early then Exit;
      Mark(1);
    finally
      Mark(2);
    end;
    Mark(3);
  finally
    Mark(4);
  end;
end;

function OuterScalar(X: Integer): Integer;
var
  I: Integer;
begin
  I := 10;
  try
    try
      Inc(I, X);
      If X <> 0 then Exit(20);
      Result := 11;
    finally
      Inc(I, 20);
    end;
    Inc(Result, 5);
  finally
    Inc(Result, I);
  end;
end;

function LocalReturn(Early: Boolean): Integer; inline;
begin
  If Early then Exit(3);
  Result := 4;
end;

function Loops(Limit: Integer): Integer;
var
  I: Integer;
begin
  Result := 0;
  try
    for I := 1 to Limit do begin
      If I = 1 then Continue;
      If I = 4 then Break;
      Inc(Result, LocalReturn(I = 2));
      If I = Limit then Exit;
    end;
    Inc(Result, 100);
  finally
    Inc(Trace);
  end;
end;

procedure UpTo(Limit: Integer);
var
  I: Integer;
begin
  for I := 1 to Limit do begin
    try
      If I = 1 then Continue;
      If I = 3 then Break;
      Mark(7);
    finally
      Mark(I);
    end;
    Mark(5);
  end;
end;

procedure Handler;
begin
  try
    try
      raise EBody.Create('caught');
    except
      on E: EBody do begin
        Mark(1);
        Exit;
      end;
    end;
  finally
    Mark(2);
  end;
end;

procedure RaiseInCleanup(Early: Boolean);
begin
  try
    If Early then Exit;
    raise EBody.Create('pending');
  finally
    Mark(2);
    raise ECleanup.Create('replacement');
  end;
end;

function EndsInChoice(X: Integer): Integer;
begin
  If X < 0 then begin
    try
      Exit(-X);
    finally
      Mark(1);
    end;
  end else begin
    try
      try
        If X = 0 then Exit(7);
        Result := X;
        If X = 42 then raise EBody.Create('nested');
      finally
        Mark(2);
        Inc(Result);
      end;
    finally
      Mark(3);
      Inc(Result, 10);
    end;
  end;
end;

function InlineBranch(X: Integer): Integer; inline;
var
  Token: IInterface;
begin
  Token := TToken.Create;
  If X = 1 then begin
    Mark(1);
    Exit(7);
  end;
  Mark(4);
  Result := X;
end;

function Caller(X: Integer): Integer;
begin
  try
    Result := InlineBranch(X);
    Mark(2);
    Inc(Result);
  finally
    Mark(3);
  end;
end;

procedure InnerCleanupRaises;
begin
  try
    try
      Exit;
    finally
      Mark(1);
      raise ECleanup.Create('inner');
    end;
    Mark(2);
  finally
    Mark(3);
  end;
end;

procedure Exercise;
var
  I: Integer;
begin
  Check((Tail(0) = 15) and (Calls = 0) and (Trace = 14), 10);
  Check((Tail(1) = 11) and (Calls = 1) and (Trace = 124), 11);
  Check((Tail(2) = 12) and (Trace = 134), 12);
  try
    Tail(-1);
    Halt(13);
  except
    on E: EBody do Check((Trace = 124) and (Calls = 2), 14);
  end;
  try
    Tail(3);
    Halt(15);
  except
    on E: ECleanup do Check((Trace = 134) and (E.Message = 'normal'), 16);
  end;
  Check((Managed(0) = 'early!') and (Trace = 48) and (Freed = 1), 20);
  Check((Managed(2) = 'late!') and (Trace = 48) and (Freed = 2), 21);
  try
    Managed(1);
    Halt(22);
  except
    on E: ECleanup do Check((Trace = 48) and (Freed = 3) and (E.Message = 'early'), 23);
  end;
  Check((NotLast(True) = 7) and (Trace = 4), 30);
  Check((NotLast(False) = 9) and (Trace = 145), 31);
  Nested(True);
  Check(Trace = 24, 32);
  Nested(False);
  Check(Trace = 1234, 33);
  Check(OuterScalar(5) = 55, 34);
  Check(OuterScalar(0) = 46, 35);
  Check((Loops(2) = 3) and (Trace = 1), 40);
  Check((Loops(3) = 7) and (Trace = 1), 41);
  Check((Loops(6) = 107) and (Trace = 1), 42);
  UpTo(5);
  Check(Trace = 17253, 43);
  Check((EndsInChoice(-4) = 4) and (Trace = 1), 44);
  Check((EndsInChoice(0) = 18) and (Trace = 23), 45);
  Check((EndsInChoice(9) = 20) and (Trace = 23), 46);
  try
    EndsInChoice(42);
    Halt(57);
  except
    on E: EBody do Check((Trace = 23) and (E.Message = 'nested'), 58);
  end;
  Check((Caller(1) = 8) and (Trace = 1823) and (Freed = 4), 47);
  Check((Caller(5) = 6) and (Trace = 4823) and (Freed = 5), 59);
  try
    InnerCleanupRaises;
    Halt(48);
  except
    on E: ECleanup do Check((Trace = 13) and (E.Message = 'inner'), 49);
  end;
  Handler;
  Check((Trace = 12) and (ExceptObject = nil), 50);
  for I := 0 to 1 do begin
    try
      RaiseInCleanup(I = 1);
      Halt(51);
    except
      on E: ECleanup do Check((Trace = 2) and (E.Message = 'replacement'), 52);
    end;
    Check(ExceptObject = nil, 53);
  end;
  try
    raise EBody.Create('outer');
  except
    on Outer: EBody do begin
      try
        RaiseInCleanup(True);
      except
        on Inner: ECleanup do Check((Trace = 2) and (ExceptObject = Inner), 54);
      end;
      Check((ExceptObject = Outer) and (Outer.Message = 'outer'), 55);
    end;
  end;
  Check(ExceptObject = nil, 56);
end;

begin
  Exercise;
  WriteLn('FINALLY_PATHS_PASS');
end.
