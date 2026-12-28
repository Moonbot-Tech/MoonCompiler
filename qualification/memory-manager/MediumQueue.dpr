program MediumQueue;
{$mode delphi}
uses mormot.core.fpcx64mm, {$ifdef UNIX}cthreads,{$endif} SysUtils;
var
  A: array[1..512] of Pointer;
  B: array[1..2048] of Pointer;
  I: Integer;
begin
  for I:=Low(A) to High(A) do GetMem(A[I],4096);
  Fpcx64mmTestLockMedium(A[1],True);
  try
    for I:=2 to High(A) do FreeMem(A[I]);
  finally
    Fpcx64mmTestLockMedium(A[1],False);
  end;
  Fpcx64mmDebugVerifyHeap;
  for I:=Low(B) to High(B) do GetMem(B[I],16+I mod 2048);
  Fpcx64mmDebugVerifyHeap;
  FreeMem(A[1]);
  for I:=Low(B) to High(B) do FreeMem(B[I]);
  Fpcx64mmDebugVerifyHeap;
  WriteLn('MEDIUM_QUEUE_PASS');
end.
