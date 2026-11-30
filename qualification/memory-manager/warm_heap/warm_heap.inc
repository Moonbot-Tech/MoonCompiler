{ Private qualification copy of the allocator. Decode anonymized shapes into
  the normal pool, bin and size-class lists before exercising Compact. }
const
  CapturePage = 4096;
  CaptureFill = $69;
type
  TCaptureMask = array[0..MediumBlockPoolSizeMem div CapturePage div 8 - 1] of byte;
var
  CaptureData: array[0..1024 * 1024 - 1] of byte;
  CaptureSize, CapturePos, CapturePools: integer;
  CaptureBases: array[0..1023] of PByte;
  CaptureLiveSmall, CaptureLiveMedium, CaptureBacked, CaptureLiveBacked: QWord;

procedure CaptureRequire(ok: boolean);
begin
  if not ok then begin
    Writeln(StdErr, 'Invalid heap fixture at byte ', CapturePos);
    Halt(1);
  end;
end;

function CaptureRead(n: integer): PByte;
begin
  CaptureRequire((n >= 0) and (n <= CaptureSize - CapturePos));
  Result := @CaptureData[CapturePos];
  Inc(CapturePos, n);
end;

function CaptureU32: cardinal; inline;
begin
  Result := PCardinal(CaptureRead(4))^;
end;

function CaptureBit(mask: PByte; i: integer): boolean; inline;
begin
  Result := (mask[i shr 3] and (1 shl (i and 7))) <> 0;
end;

procedure CaptureBin(block: pointer; size: cardinal; owner: PMediumBlockInfo); nostackframe; assembler;
asm
  mov r10, rdx
  mov edx, esi
  mov rcx, rdi
  jmp InsertMediumBlockIntoBin
end;

procedure CaptureMaterialize(p: PByte; mask: PByte);
var i: integer;
begin
  for i := 0 to MediumBlockPoolSizeMem div CapturePage - 1 do
    if CaptureBit(mask, i) then FillChar(p[i * CapturePage], CapturePage, CaptureFill);
end;

procedure CapturePayload(p, base, mask: PByte; size: integer; build: boolean);
var i, n, page: integer; expected: byte;
begin
  { Write only to backed pages; check untouched zero pages after measuring.
    The final header belongs to the following allocation. }
  Dec(size, BlockHeaderSize);
  while size > 0 do begin
    page := (PtrUInt(p) - PtrUInt(base)) div CapturePage;
    if CaptureBit(mask, page) then
      expected := 1 + ((PtrUInt(p) - PtrUInt(base)) div 16 + page) mod 251
    else expected := 0;
    n := CapturePage - (PtrUInt(p) and (CapturePage - 1));
    if n > size then n := size;
    if build then begin
      if expected <> 0 then FillChar(p^, n, expected);
    end else
      for i := 0 to n - 1 do CaptureRequire(p[i] = expected);
    Inc(p, n);
    Dec(size, n);
  end;
end;

procedure CaptureSmall(block, base, mask: PByte; size: integer; build: boolean; owner: PMediumBlockInfo);
var
  slot, countFlags, issued, bs, i, used: integer;
  small: PSmallBlockType;
  pool: PSmallBlockPoolHeader;
  freeBits, p: PByte;
begin
  slot := CaptureU32;
  countFlags := CaptureU32;
  CaptureRequire(cardinal(slot) < NumSmallInfoBlock);
  small := @SmallBlockInfo;
  Inc(small, slot);
  CaptureRequire(SmallBlockInfo.SmallMediumBlockInfo[slot] = owner);
  bs := small^.BlockSize;
  issued := countFlags shr 1;
  CaptureRequire((bs >= 16) and (issued <= (size - SmallBlockPoolHeaderSize) div bs));
  freeBits := CaptureRead((issued + 7) div 8);
  pool := pointer(block);
  if build then begin
    pool^.BlockType := small;
    pool^.FirstFreeBlock := nil;
    if Odd(countFlags) then begin
      CaptureRequire(small^.CurrentSequentialFeedPool = nil);
      small^.CurrentSequentialFeedPool := pool;
      small^.NextSequentialFeedBlockAddress := block + SmallBlockPoolHeaderSize + issued * bs;
      small^.MaxSequentialFeedBlockAddress := block + size - bs;
    end;
  end;
  used := 0;
  for i := 0 to issued - 1 do begin
    p := block + SmallBlockPoolHeaderSize + i * bs;
    if CaptureBit(freeBits, i) then begin
      if build then begin
        PPtrUInt(p - BlockHeaderSize)^ := PtrUInt(pool^.FirstFreeBlock) or IsFreeBlockFlag;
        pool^.FirstFreeBlock := p;
      end;
    end else begin
      Inc(used);
      if build then PPointer(p - BlockHeaderSize)^ := pool;
      CapturePayload(p, base, mask, bs, build);
    end;
  end;
  if build then begin
    pool^.BlocksInUse := used;
    Inc(small^.GetmemCount, used);
    if pool^.FirstFreeBlock <> nil then begin
      pool^.NextPartiallyFreePool := small^.NextPartiallyFreePool;
      pool^.PreviousPartiallyFreePool := pointer(small);
      small^.NextPartiallyFreePool^.PreviousPartiallyFreePool := pool;
      small^.NextPartiallyFreePool := pool;
    end;
  end;
end;

procedure CaptureOwner(var info: TMediumBlockInfo; build: boolean; var index: integer);
var
  tail, total, i, size, kind, previous: integer;
  mask, base, block, limit: PByte;
  pool, head: PMediumBlockPoolHeader;
begin
  if CaptureU32 <> 0 then begin
    mask := CaptureRead(SizeOf(TCaptureMask));
    if build then begin
      CaptureRequire(info.Prefetch <> nil);
      CaptureMaterialize(info.Prefetch, mask);
    end;
  end else if build and (info.Prefetch <> nil) then begin
    OsFreeMedium(info.Prefetch, MediumBlockPoolSizeMem);
    info.Prefetch := nil;
  end;
  total := CaptureU32;
  for i := 1 to total do begin
    tail := CaptureU32;
    mask := CaptureRead(SizeOf(TCaptureMask));
    CaptureRequire((tail >= 0) and (tail <= MediumBlockPoolSize - MediumBlockPoolHeaderSize));
    CaptureRequire(index <= High(CaptureBases));
    if build then begin
      base := OsAllocMedium(MediumBlockPoolSizeMem);
      CaptureRequire(base <> nil);
      CaptureBases[index] := base;
      CaptureMaterialize(base, mask);
      NotifyArenaAlloc(HeapStatus.Medium, MediumBlockPoolSizeMem);
      pool := pointer(base);
      head := @info.PoolsCircularList;
      pool^.Reserved1 := PtrUInt(@info);
      pool^.PreviousMediumBlockPoolHeader := head;
      pool^.NextMediumBlockPoolHeader := head^.NextMediumBlockPoolHeader;
      head^.NextMediumBlockPoolHeader^.PreviousMediumBlockPoolHeader := pool;
      head^.NextMediumBlockPoolHeader := pool;
    end else base := CaptureBases[index];
    Inc(index);
    block := base + MediumBlockPoolHeaderSize + tail;
    limit := base + MediumBlockPoolSize;
    if build and (tail <> 0) then begin
      CaptureRequire(info.SequentialFeedBytesLeft = 0);
      info.SequentialFeedBytesLeft := tail;
      info.LastSequentiallyFed := block;
    end;
    previous := 0;
    while block < limit do begin
      size := CaptureU32;
      kind := size and 15;
      size := size and -16;
      CaptureRequire((size >= 16) and (size <= limit - block) and (kind <= 2));
      if build then begin
        PPtrUInt(block - BlockHeaderSize)^ := size or IsMediumBlockFlag or previous;
        previous := 0;
        case kind of
          0: begin
            PPtrUInt(block - BlockHeaderSize)^ := size or IsFreeBlockFlag or IsMediumBlockFlag;
            PPtrUInt(block + size - 2 * BlockHeaderSize)^ := size;
            if size >= MinimumMediumBlockSize then CaptureBin(block, size, @info);
            previous := PreviousMediumBlockIsFreeFlag;
          end;
          2: PPtrUInt(block - BlockHeaderSize)^ := PPtrUInt(block - BlockHeaderSize)^ or IsSmallBlockPoolInUseFlag;
        end;
      end;
      case kind of
        1: CapturePayload(block, base, mask, size, build);
        2: CaptureSmall(block, base, mask, size, build, @info);
      end;
      Inc(block, size);
    end;
    if build then PPtrUInt(limit - BlockHeaderSize)^ := IsMediumBlockFlag or previous;
  end;
end;

procedure WalkCapturedHeap(build: boolean);
var i, index: integer;
begin
  CapturePos := 0;
  CaptureRequire(CaptureU32 = $3148434D); { MCH1 }
  index := 0;
  CaptureOwner(MediumBlockInfo, build, index);
  for i := Low(MediumBlockInfoExtra) to High(MediumBlockInfoExtra) do CaptureOwner(MediumBlockInfoExtra[i], build, index);
  for i := Low(SmallMediumBlockInfo) to High(SmallMediumBlockInfo) do CaptureOwner(SmallMediumBlockInfo[i], build, index);
  CapturePools := index;
  CaptureLiveSmall := PQWord(CaptureRead(8))^;
  CaptureLiveMedium := PQWord(CaptureRead(8))^;
  CaptureBacked := PQWord(CaptureRead(8))^;
  CaptureLiveBacked := PQWord(CaptureRead(8))^;
  CaptureRequire(CapturePos = CaptureSize);
end;

procedure SeedCapturedHeap;
var f: file; n: longint;
begin
  Assign(f, ParamStr(1)); Reset(f, 1); CaptureRequire(IOResult = 0);
  CaptureSize := FileSize(f);
  CaptureRequire((CaptureSize >= 40) and (CaptureSize <= SizeOf(CaptureData)));
  BlockRead(f, CaptureData[0], CaptureSize, n); Close(f); CaptureRequire(n = CaptureSize);
  WalkCapturedHeap(true);
  Writeln('CAPTURE ', CaptureBacked, ' ', CaptureLiveBacked, ' ', CapturePools);
end;

procedure SampleCapturedHeap(const phase: shortstring);
var
  st: TMMFragmentationStatus;
  owners: array[0..High(SmallMediumBlockInfo) + High(MediumBlockInfoExtra) + 1] of PMediumBlockInfo;
  i: integer;
  info: PMediumBlockInfo;
  pool: PMediumBlockPoolHeader;
begin
  st := CurrentHeapFragmentationStatus;
  CaptureRequire((st.Errors = 0) and (st.LiveSmallBytes = CaptureLiveSmall) and (st.LiveMediumBytes = CaptureLiveMedium));
  owners[0] := @MediumBlockInfo;
  for i := Low(MediumBlockInfoExtra) to High(MediumBlockInfoExtra) do owners[i] := @MediumBlockInfoExtra[i];
  for i := Low(SmallMediumBlockInfo) to High(SmallMediumBlockInfo) do
    owners[High(MediumBlockInfoExtra) + 1 + i] := @SmallMediumBlockInfo[i];
  { Keep the mapping inventory stable until the parent has read smaps. The
    harness uses the independent RTL heap for its own output and threads. }
  for info in owners do FragmentationLockMedium(info^);
  try
    for info in owners do begin
      if PtrUInt(info^.Prefetch) > DisabledPrefetch then Writeln('REGION ', PtrUInt(info^.Prefetch));
      pool := info^.PoolsCircularList.NextMediumBlockPoolHeader;
      while pool <> @info^.PoolsCircularList do begin
        Writeln('REGION ', PtrUInt(pool));
        pool := pool^.NextMediumBlockPoolHeader;
      end;
    end;
    Writeln('SAMPLE ', phase, ' ', InterlockedExchangeAdd(CaptureSweeps, 0));
    Flush(Output);
    ReadLn;
  finally
    for i := High(owners) downto Low(owners) do FragmentationUnlockMedium(owners[i]^);
  end;
end;

procedure CheckCapturedPayload;
begin
  WalkCapturedHeap(false);
end;
