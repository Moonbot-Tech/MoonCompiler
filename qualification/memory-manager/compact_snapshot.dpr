program compact_snapshot;
{$mode delphi}
uses mormot.core.fpcx64mm, {$ifdef UNIX}cthreads,{$endif} SysUtils;
var
  blocks: array[0..63] of pointer;
  i, size: integer;
  queued, sample, drained: TMMFragmentationStatus;

procedure WaitStage(expected: integer);
var deadline: QWord;
begin
  deadline := GetTickCount64 + 15000;
  while InterlockedExchangeAdd(SnapshotStage, 0) <> expected do begin
    if GetTickCount64 >= deadline then Halt(2);
    Sleep(1);
  end;
end;

begin
  SnapshotMedium := ParamStr(1) = 'medium';
  if SnapshotMedium then size := 54000 else size := 800;
  for i := Low(blocks) to High(blocks) do GetMem(blocks[i], size);
  for i := Low(blocks) to High(blocks) do begin
    if SnapshotMedium then Fpcx64mmTestLockMedium(blocks[i], true)
    else Fpcx64mmTestLockSmallBlockType(blocks[i], true);
    FreeMem(blocks[i]);
    if SnapshotMedium then Fpcx64mmTestLockMedium(blocks[i], false)
    else Fpcx64mmTestLockSmallBlockType(blocks[i], false);
  end;
  queued := CurrentHeapFragmentationStatus;
  if (queued.Errors <> 0) or (queued.DeferredFreeBytes < PtrUInt(size) * Length(blocks)) then Halt(3);
  { Let Compact dispose of Ready before the worker can lock its size class
    and turn that unrelated free into an extra pending block. }
  SnapshotStage := -1;
  if not Compact then Halt(4);
  InterlockedExchange(SnapshotStage, 0);
  WaitStage(1);
  sample := CurrentHeapFragmentationStatus;
  InterlockedCompareExchange(SnapshotStage, 2, 1);
  WaitStage(3);
  drained := CurrentHeapFragmentationStatus;
  if (sample.Errors <> 0) or (drained.Errors <> 0) or (sample.DeferredFreeBytes <> 0) or
     (drained.DeferredFreeBytes <> 0) or (sample.LiveSmallBytes <> drained.LiveSmallBytes) or
     (sample.LiveMediumBytes <> drained.LiveMediumBytes) then begin
    Writeln('errors ', sample.Errors, '/', drained.Errors,
            ' pending ', sample.DeferredFreeBytes, '/', drained.DeferredFreeBytes,
            ' overlap small/medium ', sample.LiveSmallBytes, ' ', sample.LiveMediumBytes,
            ' drained ', drained.LiveSmallBytes, ' ', drained.LiveMediumBytes);
    Halt(5);
  end;
  Writeln('COMPACT_SNAPSHOT_PASS');
end.
