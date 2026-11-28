{ The current method keeps its receiver when a callback replaces both
  words of the bound method, then immediately calls the replacement. }

type
  TBreadthRouteCall = function(Amount: Int64): Int64 of object;

  TBreadthRouteReceiver = class
    Base: Int64;
    Visits: Integer;
    Route: TBreadthRouteCall;
    Backup: TBreadthRouteCall;
    function Handoff(Amount: Int64): Int64;
    function Deliver(Amount: Int64): Int64;
  end;

function TBreadthRouteReceiver.Handoff(Amount: Int64): Int64;
var
  Delivered: Int64;
begin
  Inc(Visits);
  Route := Backup;
  Delivered := Route(Amount + 37);
  Result := Base + Delivered;
  Inc(Base, Amount);
end;

function TBreadthRouteReceiver.Deliver(Amount: Int64): Int64;
begin
  Inc(Visits);
  Result := Base - Amount;
  Dec(Base, 71);
end;

procedure RunBreadthRouteReentry;
var
  First, Second: TBreadthRouteReceiver;
  Value: Int64;
begin
  First := TBreadthRouteReceiver.Create;
  try
    Second := TBreadthRouteReceiver.Create;
    try
      First.Base := OpaqueI(81000000011);
      Second.Base := OpaqueI(-49000000007);
      First.Route := First.Handoff;
      First.Backup := Second.Deliver;
      Value := First.Route(OpaqueI(51));
      Check(Value = 31999999916, 'breadth-method-reentry-keeps-original-self-after-rebinding');
      Check((First.Visits = 1) and (First.Base = 81000000062) and (Second.Visits = 1) and (Second.Base = -49000000078),
        'breadth-method-reentry-dispatches-replacement-with-its-own-self');
      Value := First.Route(OpaqueI(-13));
      Check((Value = -49000000065) and (First.Visits = 1) and (Second.Visits = 2),
        'breadth-method-reentry-keeps-replacement-for-next-call');
      Mix(UInt64(Value));
    finally
      Second.Free;
    end;
  finally
    First.Free;
  end;
end;

type
  TBreadthCallReply = record
    Key: UInt64;
    Amount: Double;
  end;

  TBreadthNarrowCall = function(U8: Byte; I8: ShortInt; F32: Single; U16: Word; I16: SmallInt;
    F64: Double; U32: Cardinal; I32: Integer; Tail: UInt64): TBreadthCallReply; cdecl;

function BreadthNarrowReply(U8: Byte; I8: ShortInt; F32: Single; U16: Word; I16: SmallInt;
  F64: Double; U32: Cardinal; I32: Integer; Tail: UInt64): TBreadthCallReply; cdecl;
begin
  Result.Key := Tail xor (UInt64(U8) shl 56) xor (UInt64(U16) shl 40) xor UInt64(U32);
  Result.Amount := I32 + I16 * 4 + I8 * 8 + F64 + F32 * 2;
end;

procedure RunBreadthNarrowCall;
var
  Call: TBreadthNarrowCall;
  Reply: TBreadthCallReply;
begin
  Call := BreadthNarrowReply;
  Reply := Call(Byte(OpaqueI($D3)), ShortInt(OpaqueI(-31)), OpaqueD(1.625), Word(OpaqueI($A96C)),
    SmallInt(OpaqueI(-29183)), OpaqueD(-0.75), Cardinal(OpaqueI($E507192A)), Integer(OpaqueI(-2000000003)),
    OpaqueU($164D97829031AF7D));
  Check(Reply.Key = UInt64($C5E4FB827536B657), 'breadth-cdecl-mixed-width-zero-extends-unsigned-lanes');
  Check(Reply.Amount = -2000116980.5, 'breadth-cdecl-mixed-width-sign-extends-signed-lanes');
  Mix(Reply.Key);
end;

procedure RunBreadthCallStateForms;
begin
  RunBreadthRouteReentry;
  RunBreadthNarrowCall;
end;
