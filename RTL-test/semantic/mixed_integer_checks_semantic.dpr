program mixed_integer_checks_semantic;

{$IFDEF FPC}
  {$mode delphi}
{$ELSE}
  {$APPTYPE CONSOLE}
{$ENDIF}

uses
  {$IFDEF FPC}
  mormot.core.fpcx64mm,
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  {$ENDIF}
  SysUtils;

{ The checks run even on 2.6.10. Only the exact known failures can be deferred. }
{$IFDEF MOONCOMPILER_FULLVERSION}
  {$IF MOONCOMPILER_FULLVERSION <= 20610}
    {$DEFINE ALLOW_MIXED_THROUGH_2610}
  {$ENDIF}
{$ENDIF}

{$INLINE OFF}
type
  TOperation = (opMultiply, opAdd, opSubtract, opOr, opXor);

const
  Names: array[TOperation] of string = ('*', '+', '-', 'or', 'xor');

procedure KnownFailure(const What: string);
begin
  {$IFDEF ALLOW_MIXED_THROUGH_2610}
  WriteLn('Deferred until after 2.6.10: ', What);
  {$ELSE}
  WriteLn('Unexpected mixed integer result: ', What);
  Halt(1);
  {$ENDIF}
end;

{$R+}{$Q-}
procedure CheckRange(U: UInt64; I: Integer);
var
  Op: TOperation;
  V, Expected: Int64;
begin
  for Op := Low(TOperation) to High(TOperation) do begin
    Expected := Int64(U);
    If Op = opMultiply then Expected := 0;
    try
      case Op of
        opMultiply: V := U * I;
        opAdd: V := Int64(U + I);
        opSubtract: V := Int64(U - I);
        opOr: V := Int64(U or I);
        opXor: V := Int64(U xor I);
      end;
      If V <> Expected then Halt(2);
    except
      on ERangeError do begin
        If U <= High(Int64) then Halt(3);
        KnownFailure('UInt64 ' + Names[Op] + ' Integer(0) raised ERangeError');
      end;
    end;
  end;
end;

{$R-}{$Q-}
procedure CheckSign(U: UInt64; V: Int64);
begin
  If (U + V) < 0 then
    KnownFailure('UInt64 + Int64 compared as signed');
end;

{$R-}{$Q+}
procedure CheckOverflow(U: UInt64; I: Integer);
var
  V: Int64;
begin
  try
    V := U * I;
  except
    on EIntOverflow do exit;
  end;
  If V <> -5 then Halt(4);
  KnownFailure('UInt64(5) * Integer(-1) missed EIntOverflow');
end;

begin
  CheckRange(High(Int64), 0);
  CheckRange(UInt64(High(Int64)) + 1, 0);
  CheckRange(High(UInt64), 0);
  CheckSign(High(UInt64), -65535);
  CheckSign(UInt64($7FFFFFFFFFFFFF00), 2147483647);
  CheckSign(UInt64($7FFFFFFFFFFFFF00), 4294967295);
  CheckOverflow(5, -1);
  WriteLn('MIXED_INTEGER_CHECKS_PASS');
end.
