/// Fast Memory Manager for Free Pascal on Apple Silicon
// - Darwin AArch64 port of Arnaud Bouchez's mormot.core.fpcx64mm,
//   based on Pierre le Riche's FastMM4, with the MoonORMot MoonShard profile.
// - this unit is a part of the Open Source Synopse mORMot framework 2,
// licensed under a MPL/GPL/LGPL three license - see LICENSE.md

unit mormot.core.fpcx64mm;

{$mode Delphi}
{$inline on}
{$R-}{$Q-}{$S-}{$B-}
{$if not defined(CPUAARCH64) or not defined(DARWIN)}
  {$fatal This memory manager requires Darwin AArch64}
{$endif}
{$if defined(FPCMM_DISABLE) or defined(FPCMM_STANDALONE)}
  {$fatal Darwin AArch64 requires an installed memory manager}
{$endif}
{$ifdef MOONBOT_MM_PROFILE_REQUIRED}
  {$ifndef FPCMM_BOOSTER}
    {$fatal MoonBot MM profile requires FPCMM_BOOSTER}
  {$endif}
  {$ifndef FPCMM_MOONSHARD}
    {$fatal MoonBot MM profile requires FPCMM_MOONSHARD}
  {$endif}
{$endif}

interface

type
  /// Arena (middle/large) heap information as returned by CurrentHeapStatus
  TMMStatusArena = record
    /// bytes in active OS mappings, excluding standby slots
    CurrentBytes: PtrUInt;
    /// bytes acquired since initialization
    CumulativeBytes: PtrUInt;
    /// OS sleeps while waiting for an arena lock
    SleepCount: PtrUInt;
  end;

  /// heap information as returned by CurrentHeapStatus
  TMMStatus = record
    /// how many tiny/small memory blocks (<=2600 bytes) are currently allocated
    // - excludes blocks already accepted by FreeMem and awaiting deferred reuse
    SmallBlocks: PtrUInt;
    /// how many bytes of tiny/small memory blocks are currently allocated
    // - included in Medium.CurrentBytes
    SmallBlocksSize: PtrUInt;
    /// information about blocks up to 256KB (tiny, small and medium)
    // - includes also the memory needed for tiny/small blocks
    Medium: TMMStatusArena;
    /// information about direct mappings above the medium size limit
    // - those blocks are directly handled by the Operating System
    Large: TMMStatusArena;
    /// how many times the Operating System Sleep/nanosleep API was called
    // - should be as small as possible - 0 is perfect
    SleepCount: PtrUInt;
    /// how many times GetMem() did block and wait for a tiny/small block
    // - see also GetSmallBlockContention() for more detailed information
    SmallGetmemSleepCount: PtrUInt;
    /// standby medium-pool bytes retained by prefetch
    MediumStandbyBytes: PtrUInt;
    /// memory currently held from the Operating System
    OsHeldBytes: PtrUInt;
    /// bounded direct mappings held for GetMem, included in OsHeldBytes
    LargeStandbyBytes: PtrUInt;
  end;
  PMMStatus = ^TMMStatus;

  /// detailed allocator topology returned by CurrentHeapFragmentationStatus
  // - unlike CurrentHeapStatus, gathering this record is an explicit heavy
  // operation: allocation arenas are paused and their physical blocks scanned
  TMMFragmentationStatus = record
    /// active and retained standby medium-pool counts
    MediumPools: PtrUInt;
    MediumPrefetches: PtrUInt;
    /// live capacity split by allocation kind
    LiveSmallBytes: PtrUInt;
    LiveMediumBytes: PtrUInt;
    LiveLargeBytes: PtrUInt;
    /// physical medium-arena layout
    SmallPoolBytes: PtrUInt;
    EmptySmallPoolBytes: PtrUInt;
    FreeMediumBytes: PtrUInt;
    DeferredFreeBytes: PtrUInt;
    UnfedBytes: PtrUInt;
    LargestFreeMediumBlock: PtrUInt;
    /// memory retained from the Operating System
    MediumReservedBytes: PtrUInt;
    MediumStandbyBytes: PtrUInt;
    LargeReservedBytes: PtrUInt;
    /// non-zero means an arena contained inconsistent block or deferred-list data
    Errors: PtrUInt;
  end;

/// allocate a new memory buffer
// - as FPC default heap, _Getmem(0) returns _Getmem(1)
function _GetMem(size: PtrUInt): pointer;

/// allocate a new zeroed memory buffer
function _AllocMem(Size: PtrUInt): pointer;

/// release a memory buffer
// - returns the allocated size of the supplied pointer (as FPC default heap)
function _FreeMem(P: pointer): PtrUInt;

/// change the size of a memory buffer
// - won't move any data if in-place reallocation is possible
// - as FPC default heap, _ReallocMem(P=nil,Size) maps P := _getmem(Size) and
// _ReallocMem(P,0) maps _Freemem(P)
function _ReallocMem(var P: pointer; Size: PtrUInt): pointer;

/// retrieve the allocated size of a memory buffer
// - equal or greater to the size supplied to _GetMem(), due to MM granularity
function _MemSize(P: pointer): PtrUInt; inline;

{$ifdef FPCX64MM_DIAGNOSTIC}
    {$define FPCX64MM_DIAGNOSTIC_ACTIVE}
{$endif FPCX64MM_DIAGNOSTIC}
{$ifdef FPCX64MM_DIAGNOSTIC_ACTIVE}
/// set the diagnostic context captured with the first allocator invariant failure
procedure Fpcx64mmDebugSetContext(Context: PAnsiChar);
/// validate all records, deferred-free lists and large links at a quiescent point
procedure Fpcx64mmDebugVerifyHeap;
/// number of releases whose payload was filled with the diagnostic free pattern
function Fpcx64mmDebugFreedPoisonCount: QWord;
{$endif FPCX64MM_DIAGNOSTIC_ACTIVE}

{$ifdef FPCMM_SMALLLASTFREE_TEST}
procedure Fpcx64mmTestLockSmallBlockType(P: pointer; Locked: boolean);
/// lock the selected request class and its allocation fallbacks in all arenas
procedure Fpcx64mmTestLockSmallRequestClasses(Size: PtrUInt;
  ClassCount: cardinal; Locked: boolean);
/// total number of allocator sleeps across all small request sizes
function Fpcx64mmTestSmallGetmemSleepCount: cardinal;
function Fpcx64mmTestSmallLastFreeCount(P: pointer): cardinal;
procedure Fpcx64mmTestCorruptSmallLastFreeHead(P: pointer);
{$endif FPCMM_SMALLLASTFREE_TEST}

{$ifdef FPCMM_SMALLPOOL_REUSE_TEST}
function Fpcx64mmTestSmallBlockType(P: pointer): pointer;
function Fpcx64mmTestSmallEmptyPoolReuseScore(BlockType: pointer): cardinal;
function Fpcx64mmTestSmallRetainedPool(BlockType: pointer): pointer;
function Fpcx64mmTestSmallMediumArenaCount: integer;
function Fpcx64mmTestSmallMediumArenaForSlot(Slot: integer): pointer;
{$endif FPCMM_SMALLPOOL_REUSE_TEST}

{$ifdef FPCMM_MEDIUMLASTFREE_TEST}
procedure Fpcx64mmTestLockMedium(P: pointer; Locked: boolean);
function Fpcx64mmTestMediumLastFree(P: pointer): pointer;
procedure Fpcx64mmTestCorruptMediumLastFree(P: pointer);
function Fpcx64mmTestSmallPool(P: pointer): pointer;
function Fpcx64mmTestSmallMediumInfo(P: pointer): pointer;
procedure Fpcx64mmTestLockMediumInfo(Info: pointer; Locked: boolean);
function Fpcx64mmTestMediumInfoLastFree(Info: pointer): pointer;
function Fpcx64mmTestBlockFlags(P: pointer): PtrUInt;
{$endif FPCMM_MEDIUMLASTFREE_TEST}

/// retrieve high-level statistics about the current memory manager state
// - see also GetSmallBlockContention for detailed small blocks information
// - standard GetHeapStatus and GetFPCHeapStatus gives less accurate information
// (only CurrHeapSize and MaxHeapSize are set), since we don't track "free" heap
// bytes: I can't figure how "free" memory is relevant nowadays - on 21th century
// Operating Systems, memory is virtual, and reserved/mapped by the OS but
// physically hosted in the HW RAM chips only when written the first time -
// GetHeapStatus information made sense on MSDOS with fixed 640KB of RAM
// - note that FPC GetHeapStatus and GetFPCHeapStatus is only about the
// current thread (irrelevant for sure) whereas CurrentHeapStatus is global
function CurrentHeapStatus: TMMStatus;

/// scan the allocator topology for fragmentation and retained-memory analysis
// - this is intentionally not a hot-path API: it pauses all allocator arenas
// while walking physical medium pools, then returns one consistent snapshot
function CurrentHeapFragmentationStatus: TMMFragmentationStatus;

/// use smaller refill batches and reclaim unused heap pages in this executable
// Call from the main thread before starting application workers. Existing
// allocations keep their address and owner. Once enabled, Compact is idempotent.
// Returns false in a library or if the maintenance thread cannot be created.
function Compact: boolean;
type
  /// one GetSmallBlockContention info about unexpected multi-thread waiting
  TSmallBlockContention = packed record
    /// how many times a small block GetMem() has been waiting for unlock
    GetmemSleepCount: PtrUInt;
    /// the small block size on which GetMem() has been blocked
    GetmemBlockSize: PtrUInt;
    /// not used in GetSmallBlockContention() context - reserved for future use
    Reserved: PtrUInt;
  end;

  /// small blocks detailed information as returned GetSmallBlockContention
  TSmallBlockContentionDynArray = array of TSmallBlockContention;

  /// one GetSmallBlockStatus information
  TSmallBlockStatus = packed record
    /// how many times a memory block of this size has been allocated
    Total: PtrUInt;
    /// how many memory blocks of this size are currently allocated
    Current: PtrUInt;
    /// the standard size of the small memory block
    BlockSize: PtrUInt;
  end;

  /// small blocks detailed information as returned GetSmallBlockStatus
  TSmallBlockStatusDynArray = array of TSmallBlockStatus;

  /// sort order of detailed information as returned GetSmallBlockStatus
  TSmallBlockOrderBy = (
    obTotal,
    obCurrent,
    obBlockSize);

/// retrieve the use counts of allocated small blocks
// - returns maxcount biggest results, sorted by "orderby" field occurrence
function GetSmallBlockStatus(maxcount: integer = 10;
  orderby: TSmallBlockOrderBy = obTotal; count: PPtrUInt = nil; bytes: PPtrUInt = nil;
  small: PCardinal = nil; tiny: PCardinal = nil): TSmallBlockStatusDynArray;

/// retrieve all small blocks which suffered from blocking during multi-thread
// - returns maxcount biggest results, sorted by SleepCount Occurrence
function GetSmallBlockContention(
  maxcount: integer = 10): TSmallBlockContentionDynArray;

/// convenient debugging function into the console
// - if smallblockcontentioncount > 0, includes GetSmallBlockContention() info
// up to the smallblockcontentioncount biggest occurrences
// - see also RetrieveMemoryManagerInfo from mormot.core.log for runtime call
procedure WriteHeapStatus(const context: ShortString = '';
  smallblockstatuscount: integer = 8; smallblockcontentioncount: integer = 8;
  compilationflags: boolean = false);

/// convenient debugging function of the heap details into a text buffer
// - if smallblockcontentioncount > 0, includes GetSmallBlockContention() info
// up to the smallblockcontentioncount biggest occurrences
// - see also RetrieveMemoryManagerInfo from mormot.core.log for more details
// - warning: this function is not thread-safe, and return a global static buffer
function GetHeapStatus(const context: ShortString; smallblockstatuscount,
  smallblockcontentioncount: integer; compilationflags, onsameline: boolean): PAnsiChar;

const
  FPCMM_FLAGS = ' BOOSTER  assumulthrd smallpools perthrd medarena moonshard arm64'
    {$ifdef FPCMM_REPORTMEMORYLEAKS} + ' repmemleak' {$endif};

implementation

const
  MediumBlockAlignment = 1 shl 21;
  MediumBlockAlignmentMask = MediumBlockAlignment - 1;
  DisabledPrefetch = 1; // Compact disables both consumption and retention

  NumTinyBlockTypesPO2  = 6; // 44 classes in a 64-slot arena row
  NumTinyBlockArenasPO2 = 5; // 32 arenas

  // Keep the proven FastMM/mORMot 44-class table up to 2608 bytes.  Each
  // sharded arena still occupies 64 slots, so selecting an arena
  // remains a shift-only 4096-byte stride on the GetMem hot path.  The 20
  // trailing slots are initialized but no GetmemLookup entry points to them.
  // In arena 0 the first two retain the allocator's cold same-size fallback
  // for the largest class.  No tail slot in any row is addressable by lookup;
  // all other tail records are pure physical padding.
  NumSmallBlockClasses     = 44;
  NumSmallBlockTypeSlots   = 64;
  NumSmallBlockTypes       = NumSmallBlockTypeSlots;
  MaximumSmallBlockSize    = 2608;
  NumTinyBlockTypes        = 1 shl NumTinyBlockTypesPO2;
  NumTinyBlockArenas       =
     (1 shl NumTinyBlockArenasPO2) - 1; // -1 = main Small[]
  NumSmallInfoBlock        =
    NumSmallBlockTypes + NumTinyBlockArenas * NumTinyBlockTypes;
  // Keep all addressable classes distinct within one row and, with the existing
  // first-row unused-slot skip plus the 64-slot stride, one class distinct
  // across all 32 rows.  Different (row, class) pairs may deliberately share
  // an owner: 45 is the product profile's memory/parallelism trade-off, not a
  // globally collision-free mapping.
  NumSmallMediumArenas     = NumSmallBlockClasses + 1; // 45
  SmallBlockSizes: array[0..NumSmallBlockClasses - 1] of word = (
    16, 32, 48, 64, 80, 96, 112, 128, 144, 160, 176, 192, 208, 224, 240, 256,
    272, 288, 304, 320, 352, 384, 416, 448, 480, 528, 576, 624, 672, 736, 800,
     880, 960, 1056, 1152, 1264, 1376, 1504, 1648, 1808, 1984, 2176, 2384,
     MaximumSmallBlockSize);

  SmallBlockGranularity        = 16;
  NumSmallBlockGranularitySlots =
    (MaximumSmallBlockSize + SmallBlockGranularity - 1) div
      SmallBlockGranularity;
  TargetSmallBlocksPerPool     = 48;
  MinimumSmallBlocksPerPool    = 12;
  SmallBlockDownsizeCheckAdder = 64;
  SmallBlockUpsizeAdder        = 32;
  SmallBlockTypePO2            = 6;  // SizeOf(TSmallBlockType)=64
  SmallBlockHotPoolThreshold   = 8;

  MediumBlockPoolSizeMem       = 20 * 64 * 1024;
  MediumBlockPoolSize          = MediumBlockPoolSizeMem - 16;
  {$if MediumBlockPoolSizeMem > MediumBlockAlignment}
    {$error MediumBlockAlignment must cover a complete medium pool}
  {$ifend}
  NumMediumBlockArenasPO2      = 2; // 4 arenas
  NumMediumBlockArenas         = 1 shl NumMediumBlockArenasPO2;
  MediumBlockSizeOffset        = 48;
  MinimumMediumBlockSize       = 11 * 256 + MediumBlockSizeOffset;
  MediumBlockBinsPerGroup      = 32;
  MediumBlockBinGroupCount     = 32;
  MediumBlockBinCount = MediumBlockBinGroupCount * MediumBlockBinsPerGroup;
  MediumBlockGranularity       = 256;
  MaximumMediumBlockSize       =
    MinimumMediumBlockSize + (MediumBlockBinCount - 1) * MediumBlockGranularity;
  OptimalSmallBlockPoolSizeLowerLimit =
    29 * 1024 - MediumBlockGranularity + MediumBlockSizeOffset;
  OptimalSmallBlockPoolSizeUpperLimit =
    // TSmallBlockType.OptimalBlockPoolSize and MinimumBlockPoolSize are words
    // when splitting a medium block into a small pool. Raising this limit
    // above 65535 truncates the split size and corrupts the medium free
    // list (crash in RemoveMediumFreeBlock) - verified by fuzzing.
    64 * 1024 - MediumBlockGranularity + MediumBlockSizeOffset;
  MaximumSmallBlockPoolSize   =
    OptimalSmallBlockPoolSizeUpperLimit + MinimumMediumBlockSize;
  MediumInPlaceDownsizeLimit  = MinimumMediumBlockSize div 4;

  SpinMediumLockCount        = pred(6 shl 5); // with exponential pause backoff
  SpinLargeLockCount         = 1000;          // linear backoff is enough here

  IsFreeBlockFlag                = 1;
  IsMediumBlockFlag              = 2;
  IsSmallBlockPoolInUseFlag      = 4;
  IsLargeBlockFlag               = 4;
  PreviousMediumBlockIsFreeFlag  = 8;
  DropSmallFlagsMask             = -8;
  ExtractSmallFlagsMask          = 7;
  DropMediumAndLargeFlagsMask    = -16;
  ExtractMediumAndLargeFlagsMask = 15;

type
  PSmallBlockPoolHeader = ^TSmallBlockPoolHeader;

  // Power-of-two class stride. Adjacent classes share an Apple cache line.
  TSmallBlockType = packed record
    Locked: boolean;
    Reserved: byte;
    BlockSize: Word;
    MinimumBlockPoolSize: Word;
    OptimalBlockPoolSize: Word;
    NextPartiallyFreePool: PSmallBlockPoolHeader;
    PreviousPartiallyFreePool: PSmallBlockPoolHeader;
    NextSequentialFeedBlockAddress: pointer;
    MaxSequentialFeedBlockAddress: pointer;
    CurrentSequentialFeedPool: PSmallBlockPoolHeader;
    GetmemCount: cardinal;
    FreememCount: cardinal;
    LastFreeLocked: boolean;
    EmptyPoolReuseScore: byte;
    Padding: array[1 .. 2] of byte;
    LastFreeCount: cardinal;
  end;
  PSmallBlockType = ^TSmallBlockType;

  TSmallBlockTypes = array[0..NumSmallBlockTypes - 1] of TSmallBlockType;
  TTinyBlockTypes  = array[0..NumTinyBlockTypes - 1]  of TSmallBlockType;
  TSmallBlockInfo = record
    Small: TSmallBlockTypes;
    Tiny: array[0..NumTinyBlockArenas - 1] of TTinyBlockTypes;
    GetmemLookup: array[0..NumSmallBlockGranularitySlots - 1] of byte;
    { Assembly indexes this counter by requested-size granularity, not by
      logical class ordinal. }
    GetmemSleepCount: array[0..NumSmallBlockGranularitySlots - 1] of cardinal;
    SmallMediumBlockInfo: array[0..NumSmallInfoBlock - 1] of pointer;
    SmallLastFree: array[0 .. NumSmallInfoBlock - 1] of pointer;
  end;

  TSmallBlockPoolHeader = record
    BlockType: PSmallBlockType;
    NextPartiallyFreePool: PSmallBlockPoolHeader;
    PreviousPartiallyFreePool: PSmallBlockPoolHeader;
    FirstFreeBlock: pointer;
    BlocksInUse: cardinal;
    SmallBlockPoolSignature: cardinal;
    FirstBlockPoolPointerAndFlags: PtrUInt;
  end;

  PMediumBlockPoolHeader = ^TMediumBlockPoolHeader;
  TMediumBlockPoolHeader = record
    PreviousMediumBlockPoolHeader: PMediumBlockPoolHeader;
    NextMediumBlockPoolHeader: PMediumBlockPoolHeader;
    Reserved1: PtrUInt;
    FirstMediumBlockSizeAndFlags: PtrUInt;
  end;

  PMediumFreeBlock = ^TMediumFreeBlock;
  TMediumFreeBlock = record
    PreviousFreeBlock: PMediumFreeBlock;
    NextFreeBlock: PMediumFreeBlock;
  end;

  PMediumBlockInfo = ^TMediumBlockInfo;
  TMediumBlockInfo = record
    Locked: boolean;
    PrefetchLocked: boolean;
    LastFreeLocked: boolean;
    PoolsCircularList: TMediumBlockPoolHeader;
    LastSequentiallyFed: pointer;
    SequentialFeedBytesLeft: cardinal;
    BinGroupBitmap: cardinal;
    Prefetch: pointer;
    LastFree: pointer;
    BinBitmaps: array[0..MediumBlockBinGroupCount - 1] of cardinal;
    Bins: array[0..MediumBlockBinCount - 1] of TMediumFreeBlock;
  end;

  PLargeBlockHeader = ^TLargeBlockHeader;
  TLargeBlockHeader = record
    PreviousLargeBlockHeader: PLargeBlockHeader;
    NextLargeBlockHeader: PLargeBlockHeader;
    Reserved: PtrUInt;
    BlockSizeAndFlags: PtrUInt;
  end;

const
  BlockHeaderSize            = SizeOf(pointer);
  SmallLookupPages           = (NumSmallInfoBlock * SizeOf(TSmallBlockType)) shr 12;
  SmallBlockPoolHeaderSize   = SizeOf(TSmallBlockPoolHeader);
  MediumBlockPoolHeaderSize  = SizeOf(TMediumBlockPoolHeader);
  LargeBlockHeaderSize       = SizeOf(TLargeBlockHeader);
  // One slot per residue of the 64 KiB granule count. Four slots can
  // retain at most 3.625 MiB (13 + 14 + 15 + 16 granules) in the process.
  LargeSlotCount = 4;
  LargeStandbyLimit = 1 shl 20;
  LargeBlockGranularityAnd   = (1 shl 16) - 1; // 64KB minimum for large blocks

type
  TLargeStandby = array[0..LargeSlotCount - 1] of PLargeBlockHeader;

{$CODEALIGN VARMIN=64}
var
  SmallBlockInfo: TSmallBlockInfo;
  MediumBlockInfo: TMediumBlockInfo;
  MediumBlockInfoExtra: array[1..NumMediumBlockArenas - 1] of TMediumBlockInfo;
  MediumBlockInfoLookup: array[0..NumMediumBlockArenas - 1] of PMediumBlockInfo;
  SmallMediumBlockInfo: array[0..NumSmallMediumArenas - 1] of TMediumBlockInfo;
  LargeStandby: TLargeStandby;
  LargeStandbyDisabled: boolean;
  LargeBlocksLocked: boolean;
  LargeBlocksCircularList: TLargeBlockHeader;

  HeapStatus: TMMStatus;
  PageMask: PtrUInt;

// No Pascal dependencies before cthreads initializes. Anonymous mappings are
// lazy. Only pools need alignment, so a block's original owner is one mask away.
const
  MAP_PRIVATE = $2;
  MAP_ANON = $1000;
  MADV_FREE = 5;
  PROT_READ_WRITE = 3;

function mmap(P: pointer; Size: PtrUInt; Prot, Flags, FD: longint; Offset: int64): pointer; cdecl; external 'c';
function munmap(P: pointer; Size: PtrUInt): longint; cdecl; external 'c';
function madvise(P: pointer; Size: PtrUInt; Advice: longint): longint; cdecl; external 'c';
function getpagesize: longint; cdecl; external 'c';
function usleep(Micros: cardinal): longint; cdecl; external 'c';
function WriteFd(FD: longint; P: pointer; Size: PtrUInt): PtrInt; cdecl; external 'c' name 'write';

function DropLargeStandby(Disable: boolean): boolean; forward;

function OsMap(Size: PtrUInt): pointer;
begin
  result := mmap(nil, Size, PROT_READ_WRITE, MAP_PRIVATE or MAP_ANON, -1, 0);
  if result <> pointer(-1) then
    exit;
  // No owner holds the large list lock across an OS call. A failed map
  // first gives back any optional direct mappings, then retries once.
  if DropLargeStandby(false) then
    result := mmap(nil, Size, PROT_READ_WRITE, MAP_PRIVATE or MAP_ANON, -1, 0);
  if result = pointer(-1) then
    result := nil;
end;

procedure OsUnmap(P: pointer; Size: PtrUInt); inline;
begin
  munmap(P, Size);
end;

function OsAllocMedium(Size: PtrUInt): pointer;
var
  Raw: pointer;
  Prefix: PtrUInt;
begin
  Raw := OsMap(Size + MediumBlockAlignment);
  if Raw = nil then
    exit(nil);
  Prefix := (-PtrUInt(Raw)) and MediumBlockAlignmentMask;
  result := PByte(Raw) + Prefix;
  if Prefix <> 0 then
    OsUnmap(Raw, Prefix);
  OsUnmap(PByte(result) + Size, MediumBlockAlignment - Prefix);
end;

// All class, owner, list and scan locks use acquire/release, including
// uncontended exits. LSE is part of Apple's arm64 deployment baseline.
// The FPC reader does not yet recognize CASAB and TPIDRRO_EL0, so the
// fixed register instructions are encoded in place next to their mnemonics.
function TryLock(var Locked: boolean): boolean; nostackframe; assembler;
asm
  mov w2, #1
  mov w1, #0
  .long 0x08e17c02             // casab w1, w2, [x0]
  cmp w1, #0
  cset w0, eq
end;

procedure Unlock(var Locked: boolean); nostackframe; assembler;
asm
  stlrb wzr, [x0]
end;

procedure SpinPause; nostackframe; assembler;
asm
  yield
end;

procedure LockSpin(var Locked: boolean);
begin
  while not TryLock(Locked) do
    SpinPause;
end;

procedure NotifyArenaAlloc(var Arena: TMMStatusArena; Size: PtrUInt); inline;
begin
  InterlockedExchangeAdd64(PInt64(@Arena.CurrentBytes)^, Size);
  InterlockedExchangeAdd64(PInt64(@Arena.CumulativeBytes)^, Size);
end;

procedure NotifyMediumLargeFree(var Arena: TMMStatusArena; Size: PtrUInt); inline;
begin
  InterlockedExchangeAdd64(PInt64(@Arena.CurrentBytes)^, -PtrInt(Size));
end;

procedure WaitForArena(var Count: PtrUInt);
begin
  InterlockedIncrement64(PInt64(@Count)^);
  InterlockedIncrement64(PInt64(@HeapStatus.SleepCount)^);
  usleep(1);
end;

{$ifdef FPCX64MM_DIAGNOSTIC_ACTIVE}
procedure LockLargeBlocks; forward;
function _FreeMemSize(P: pointer; Size: PtrUInt): PtrInt; forward;

const
  // Kept out of release builds: the registry must never allocate through the MM
  // it checks, and a fixed capacity makes exhaustion a reported invariant.
  // The registry is split into independently locked segments so this layer
  // does not re-serialize the arena-sharded allocator it observes; a probe
  // never leaves its segment, which also bounds the worst-case miss scan.
  {$ifdef FPCX64MM_DIAGNOSTIC_LARGE}
  // 4M-record registry (~328MiB); a full VerifyHeap scan makes all pages
  // resident. It is intended only for short, allocation-heavy diagnostics
  // workloads holding millions of live blocks at once (memory_chaos peaks
  // above 1M: 32 workers x 512 slots x up to hundreds of nested RTL strings
  // per slot) - the default 128K records latch 'registry-full' there
  DiagRegistryBits = 22;
  {$else}
  DiagRegistryBits = 17;
  {$endif FPCX64MM_DIAGNOSTIC_LARGE}
  DiagRegistrySize = 1 shl DiagRegistryBits;
  DiagRegistryMask = DiagRegistrySize - 1;
  DiagSegmentBits = 6;
  DiagSegmentCount = 1 shl DiagSegmentBits;
  DiagSlotBits = DiagRegistryBits - DiagSegmentBits;
  DiagSlotMask = (1 shl DiagSlotBits) - 1;
  DiagBusySpinLimit = 10000000;
  DiagContextLength = 31;
  DiagNewFill = $A5;
  DiagFreeFill = $DE;
  DiagLive = 1;
  DiagFreed = 2;
  DiagBusy = 3;
  DiagSmall = 1;
  DiagMedium = 2;
  DiagLarge = 3;

type
  TDiagContext = array[0..DiagContextLength] of AnsiChar;
  TDiagRecord = packed record
    P: pointer;
    Requested: PtrUInt;
    Actual: PtrUInt;
    Header: PtrUInt;
    Owner: PtrUInt;
    Sequence: QWord;
    Context: TDiagContext;
    State: byte;
    Kind: byte;
  end;
  TDiagSegmentLock = record
    Locked: boolean;
    Pad: array[0..126] of byte; // one cache line per lock
  end;

var
  DiagRegistry: array[0..DiagRegistrySize - 1] of TDiagRecord;
  DiagSegLocks: array[0..DiagSegmentCount - 1] of TDiagSegmentLock;
  DiagFailLock: boolean;
  DiagSequence: int64;
  DiagFreedPoisoned: int64;
  DiagFailed: boolean;
  DiagFailureReported: boolean;
  DiagFailureOperation: TDiagContext;
  DiagFailureContext: TDiagContext;
  DiagFailureAllocationContext: TDiagContext;
  DiagFailurePointer: pointer;
  DiagFailureSequence: QWord;
  DiagFailureState: byte;

threadvar
  DiagThreadContext: TDiagContext;

procedure DiagRaiseIfFailed; forward;

procedure DiagOsExit(Code: longint); cdecl; external 'c' name '_exit';

// checked on the way out of every Debug* entry point: a violation latched by
// any thread stops the process on the very next allocator call instead of
// running corrupted until the next explicit VerifyHeap
procedure DiagCheckFailed; inline;
begin
  if DiagFailed then
    DiagRaiseIfFailed;
end;

procedure DiagCopyContext(var Dest: TDiagContext; Source: PAnsiChar);
var
  i: integer;
begin
  i := 0;
  if Source <> nil then
    while (i < high(Dest)) and (Source[i] <> #0) do
    begin
      Dest[i] := Source[i];
      inc(i);
    end;
  Dest[i] := #0;
  inc(i);
  while i <= high(Dest) do
  begin
    Dest[i] := #0;
    inc(i);
  end;
end;

procedure Fpcx64mmDebugSetContext(Context: PAnsiChar);
begin
  DiagCopyContext(DiagThreadContext, Context);
end;

function DiagHash(P: pointer): PtrUInt; inline;
var
  n: PtrUInt;
begin
  n := PtrUInt(P) shr 4;
  n := n xor (n shr 17);
  result := n and DiagRegistryMask;
end;

function DiagSegmentOf(P: pointer): PtrUInt; inline;
begin
  result := DiagHash(P) shr DiagSlotBits;
end;

function DiagFind(P: pointer; out Slot: PtrUInt): boolean;
// the caller must hold the segment lock of P; probing never leaves the segment
var
  base, start, i, firstfreed: PtrUInt;
begin
  i := DiagHash(P);
  base := i and not PtrUInt(DiagSlotMask);
  start := i and DiagSlotMask;
  i := start;
  firstfreed := PtrUInt(-1);
  repeat
    Slot := base + i;
    if DiagRegistry[Slot].P = P then
      exit(true);
    if DiagRegistry[Slot].P = nil then
    begin
      if firstfreed <> PtrUInt(-1) then
        Slot := firstfreed;
      exit(false);
    end;
    if (DiagRegistry[Slot].State = DiagFreed) and (firstfreed = PtrUInt(-1)) then
      firstfreed := Slot;
    i := (i + 1) and DiagSlotMask;
  until i = start;
  Slot := firstfreed;
  result := false;
end;

procedure DiagLatchLocked(Operation: PAnsiChar; P: pointer;
  const RecordInfo: TDiagRecord; HasRecord: boolean);
begin
  if DiagFailed then
    exit;
  DiagFailed := true;
  DiagCopyContext(DiagFailureOperation, Operation);
  DiagFailureContext := DiagThreadContext;
  DiagFailurePointer := P;
  if HasRecord then
  begin
    DiagFailureSequence := RecordInfo.Sequence;
    DiagFailureState := RecordInfo.State;
    DiagFailureAllocationContext := RecordInfo.Context;
  end
  else
  begin
    DiagFailureSequence := 0;
    DiagFailureState := 0;
    FillChar(DiagFailureAllocationContext, SizeOf(DiagFailureAllocationContext), 0);
  end;
end;

function DiagKnownMediumInfo(Info: PMediumBlockInfo): boolean;
var
  i: integer;
begin
  result := Info = @MediumBlockInfo;
  if not result then
    for i := 1 to high(MediumBlockInfoExtra) do
      if Info = @MediumBlockInfoExtra[i] then
        exit(true);
end;

function DiagKnownSmallType(BlockType: PSmallBlockType): boolean;
var
  classindex, offset: PtrUInt;
begin
  offset := PtrUInt(BlockType) - PtrUInt(@SmallBlockInfo.Small[0]);
  if (offset >= NumSmallInfoBlock * SizeOf(TSmallBlockType)) or
     (offset and (SizeOf(TSmallBlockType) - 1) <> 0) then
    exit(false);
  classindex := (offset shr SmallBlockTypePO2) and (NumSmallBlockTypes - 1);
  if classindex >= NumSmallBlockClasses then
    exit(BlockType^.BlockSize = MaximumSmallBlockSize);
  result := BlockType^.BlockSize = SmallBlockSizes[classindex];
end;

function DiagInspect(P: pointer; out Kind: byte; out Actual, Header,
  Owner: PtrUInt): boolean;
var
  small: PSmallBlockPoolHeader;
  blocktype: PSmallBlockType;
  medium: PMediumBlockPoolHeader;
  large: PLargeBlockHeader;
begin
  result := false;
  Kind := 0;
  Actual := 0;
  Header := 0;
  Owner := 0;
  if P = nil then
    exit;
  try
    Header := PPtrUInt(PByte(P) - BlockHeaderSize)^;
    if Header and IsMediumBlockFlag <> 0 then
    begin
      if Header and IsFreeBlockFlag <> 0 then
        exit;
      Kind := DiagMedium;
      Actual := Header and DropMediumAndLargeFlagsMask;
      if Actual <= BlockHeaderSize then
        exit;
      dec(Actual, BlockHeaderSize);
      Header := Header and DropMediumAndLargeFlagsMask;
      medium := pointer(PtrUInt(P) and not MediumBlockAlignmentMask);
      Owner := PtrUInt(medium^.Reserved1);
      if not DiagKnownMediumInfo(pointer(Owner)) then
        exit;
    end
    else if Header and IsLargeBlockFlag <> 0 then
    begin
      if Header and IsFreeBlockFlag <> 0 then
        exit;
      Kind := DiagLarge;
      large := pointer(PByte(P) - LargeBlockHeaderSize);
      if (large^.PreviousLargeBlockHeader = nil) or
         (large^.NextLargeBlockHeader = nil) then
        exit;
      Actual := Header and DropMediumAndLargeFlagsMask;
      if Actual <= LargeBlockHeaderSize + BlockHeaderSize then
        exit;
      dec(Actual, LargeBlockHeaderSize + BlockHeaderSize);
      Header := Header and DropMediumAndLargeFlagsMask;
      Owner := PtrUInt(large);
    end
    else
    begin
      if Header and IsFreeBlockFlag <> 0 then
        exit;
      Header := Header and DropSmallFlagsMask;
      small := pointer(Header);
      blocktype := small^.BlockType;
      if not DiagKnownSmallType(blocktype) then
        exit;
      Kind := DiagSmall;
      Actual := blocktype^.BlockSize - BlockHeaderSize;
      Owner := PtrUInt(blocktype);
    end;
    result := Actual <> 0;
  except
    result := false;
  end;
end;

procedure DiagLatch(Operation: PAnsiChar; P: pointer;
  const RecordInfo: TDiagRecord; HasRecord: boolean);
begin
  LockSpin(DiagFailLock);
  DiagLatchLocked(Operation, P, RecordInfo, HasRecord);
  Unlock(DiagFailLock);
end;

procedure DiagLatchLarge(Operation: PAnsiChar; Failed: pointer;
  Header: PLargeBlockHeader);
var
  slot, seg: PtrUInt;
  recordinfo: TDiagRecord;
  found: boolean;
begin
  FillChar(recordinfo, SizeOf(recordinfo), 0);
  found := false;
  if Header <> @LargeBlocksCircularList then
  begin
    seg := DiagSegmentOf(PByte(Header) + LargeBlockHeaderSize);
    LockSpin(DiagSegLocks[seg].Locked);
    found := DiagFind(PByte(Header) + LargeBlockHeaderSize, slot);
    if found then
      recordinfo := DiagRegistry[slot];
    Unlock(DiagSegLocks[seg].Locked);
  end;
  DiagLatch(Operation, Failed, recordinfo, found);
end;

procedure DiagLatchPointer(Operation: PAnsiChar; Failed: pointer);
var
  slot, seg: PtrUInt;
  recordinfo: TDiagRecord;
  found: boolean;
begin
  FillChar(recordinfo, SizeOf(recordinfo), 0);
  found := false;
  if Failed <> nil then
  begin
    seg := DiagSegmentOf(Failed);
    LockSpin(DiagSegLocks[seg].Locked);
    found := DiagFind(Failed, slot);
    if found then
      recordinfo := DiagRegistry[slot];
    Unlock(DiagSegLocks[seg].Locked);
  end;
  DiagLatch(Operation, Failed, recordinfo, found);
end;

function DiagLargeNodeLinkedLocked(Header: PLargeBlockHeader): boolean;
var
  prev, next, peer: PLargeBlockHeader;
begin
  result := false;
  try
    prev := Header^.PreviousLargeBlockHeader;
    next := Header^.NextLargeBlockHeader;
    if (Header <> @LargeBlocksCircularList) and
       (Header^.BlockSizeAndFlags and IsLargeBlockFlag = 0) then
    begin
      DiagLatchLarge('large-list-header', Header, Header);
      exit;
    end;
  except
    DiagLatchLarge('large-list-header-access', Header, Header);
    exit;
  end;
  if (prev = nil) or (next = nil) then
  begin
    DiagLatchLarge('large-list-null-link', Header, Header);
    exit;
  end;
  try
    peer := prev^.NextLargeBlockHeader;
  except
    DiagLatchLarge('large-list-prev-access', prev, Header);
    exit;
  end;
  if peer <> Header then
  begin
    DiagLatchLarge('large-list-prev-link', prev, Header);
    exit;
  end;
  try
    peer := next^.PreviousLargeBlockHeader;
  except
    DiagLatchLarge('large-list-next-access', next, Header);
    exit;
  end;
  if peer <> Header then
  begin
    DiagLatchLarge('large-list-next-link', next, Header);
    exit;
  end;
  result := true;
end;

procedure DiagCountPoison; inline;
begin
  InterLockedIncrement64(DiagFreedPoisoned);
end;

function DiagMatches(P: pointer; const RecordInfo: TDiagRecord): boolean;
var
  kind: byte;
  actual, header, owner: PtrUInt;
begin
  result := DiagInspect(P, kind, actual, header, owner) and
    (kind = RecordInfo.Kind) and (actual = RecordInfo.Actual) and
    (header = RecordInfo.Header) and (owner = RecordInfo.Owner) and
    (actual >= RecordInfo.Requested);
end;

procedure DiagReportMismatch(P: pointer; const RecordInfo: TDiagRecord);
var
  kind: byte;
  actual, header, owner: PtrUInt;
begin
  if DiagInspect(P, kind, actual, header, owner) then
    writeln('FPCX64MM_DIAGNOSTIC header expected-actual=', RecordInfo.Actual,
      '-', actual, ' expected-header=', RecordInfo.Header,
      ' actual-header=', header, ' expected-owner=', RecordInfo.Owner,
      ' actual-owner=', owner, ' expected-kind=', RecordInfo.Kind,
      ' actual-kind=', kind)
  else
    writeln('FPCX64MM_DIAGNOSTIC header unreadable pointer=', PtrUInt(P));
end;

procedure DiagRestoreLive(Slot: PtrUInt);
var
  seg: PtrUInt;
begin
  seg := Slot shr DiagSlotBits;
  LockSpin(DiagSegLocks[seg].Locked);
  if DiagRegistry[Slot].State = DiagBusy then
    DiagRegistry[Slot].State := DiagLive;
  Unlock(DiagSegLocks[seg].Locked);
end;

procedure DiagRestoreFreedToLive(Slot: PtrUInt);
var
  seg: PtrUInt;
begin
  seg := Slot shr DiagSlotBits;
  LockSpin(DiagSegLocks[seg].Locked);
  if DiagRegistry[Slot].State = DiagFreed then
    DiagRegistry[Slot].State := DiagLive;
  Unlock(DiagSegLocks[seg].Locked);
end;

procedure DiagRelease(Slot: PtrUInt);
var
  seg: PtrUInt;
begin
  seg := Slot shr DiagSlotBits;
  LockSpin(DiagSegLocks[seg].Locked);
  if DiagRegistry[Slot].State = DiagBusy then
    DiagRegistry[Slot].State := DiagFreed;
  Unlock(DiagSegLocks[seg].Locked);
end;

function DiagPrepare(P: pointer; Operation: PAnsiChar; out Slot: PtrUInt;
  out RecordInfo: TDiagRecord): boolean;
var
  found: boolean;
  seg: PtrUInt;
begin
  FillChar(RecordInfo, SizeOf(RecordInfo), 0);
  seg := DiagSegmentOf(P);
  LockSpin(DiagSegLocks[seg].Locked);
  found := DiagFind(P, Slot);
  if found then
    RecordInfo := DiagRegistry[Slot];
  if found and (RecordInfo.State = DiagLive) then
    DiagRegistry[Slot].State := DiagBusy;
  Unlock(DiagSegLocks[seg].Locked);
  if (not found) or (RecordInfo.State <> DiagLive) then
  begin
    DiagLatch(Operation, P, RecordInfo, found);
    exit(false);
  end;
  if DiagMatches(P, RecordInfo) then
    exit(true);
  DiagRestoreLive(Slot);
  DiagLatch(Operation, P, RecordInfo, true);
  DiagReportMismatch(P, RecordInfo);
  result := false;
end;

function DiagPrepareRelease(P: pointer; Operation: PAnsiChar;
  out Slot: PtrUInt; out RecordInfo: TDiagRecord): boolean;
var
  found: boolean;
  seg: PtrUInt;
begin
  FillChar(RecordInfo, SizeOf(RecordInfo), 0);
  seg := DiagSegmentOf(P);
  LockSpin(DiagSegLocks[seg].Locked);
  found := DiagFind(P, Slot);
  if found then
    RecordInfo := DiagRegistry[Slot];
  if found and (RecordInfo.State = DiagLive) then
    DiagRegistry[Slot].State := DiagFreed;
  Unlock(DiagSegLocks[seg].Locked);
  if (not found) or (RecordInfo.State <> DiagLive) then
  begin
    DiagLatch(Operation, P, RecordInfo, found);
    exit(false);
  end;
  if DiagMatches(P, RecordInfo) then
    exit(true);
  DiagRestoreFreedToLive(Slot);
  DiagLatch(Operation, P, RecordInfo, true);
  DiagReportMismatch(P, RecordInfo);
  result := false;
end;

procedure DiagRegister(P: pointer; Requested: PtrUInt; FillNew: boolean);
var
  slot, seg: PtrUInt;
  kind: byte;
  actual, header, owner: PtrUInt;
  recordinfo, busyrecord: TDiagRecord;
  found: boolean;
  spins: cardinal;
begin
  if P = nil then
    exit;
  if (not DiagInspect(P, kind, actual, header, owner)) or (actual < Requested) then
  begin
    FillChar(recordinfo, SizeOf(recordinfo), 0);
    DiagLatch('allocation-header', P, recordinfo, false);
    exit;
  end;
  seg := DiagSegmentOf(P);
  spins := 0;
  repeat
    LockSpin(DiagSegLocks[seg].Locked);
    found := DiagFind(P, slot);
    if found and (DiagRegistry[slot].State = DiagBusy) then
    begin
      busyrecord := DiagRegistry[slot];
      Unlock(DiagSegLocks[seg].Locked);
      inc(spins);
      if spins > DiagBusySpinLimit then
      begin
        DiagLatch('allocation-registry-busy', P, busyrecord, true);
        exit;
      end;
      if spins and 1023 = 0 then
        usleep(1)
      else
        SpinPause;
      continue;
    end;
    if found and (DiagRegistry[slot].State = DiagLive) then
    begin
      busyrecord := DiagRegistry[slot];
      Unlock(DiagSegLocks[seg].Locked);
      DiagLatch('allocation-live', P, busyrecord, true);
      exit;
    end;
    if (not found) and (slot = PtrUInt(-1)) then
    begin
      Unlock(DiagSegLocks[seg].Locked);
      FillChar(recordinfo, SizeOf(recordinfo), 0);
      DiagLatch('registry-full', P, recordinfo, false);
      exit;
    end;
    recordinfo.P := P;
    recordinfo.Requested := Requested;
    recordinfo.Actual := actual;
    recordinfo.Header := header;
    recordinfo.Owner := owner;
    recordinfo.Sequence := QWord(InterLockedIncrement64(DiagSequence));
    recordinfo.Context := DiagThreadContext;
    recordinfo.State := DiagLive;
    recordinfo.Kind := kind;
    DiagRegistry[slot] := recordinfo;
    Unlock(DiagSegLocks[seg].Locked);
    break;
  until false;
  if FillNew then
    FillChar(P^, actual, DiagNewFill);
end;

function DebugGetMem(Size: PtrUInt): pointer;
begin
  result := _GetMem(Size);
  DiagRegister(result, Size, true);
  DiagCheckFailed;
end;

function DebugAllocMem(Size: PtrUInt): pointer;
begin
  result := _AllocMem(Size);
  // AllocMem retains its public zero-fill contract.
  DiagRegister(result, Size, false);
  DiagCheckFailed;
end;

function DebugFreeMem(P: pointer): PtrUInt;
var
  slot: PtrUInt;
  recordinfo: TDiagRecord;
begin
  if P = nil then
    exit(_FreeMem(nil));
  if not DiagPrepareRelease(P, 'free-owner', slot, recordinfo) then
  begin
    DiagCheckFailed;
    exit(0);
  end;
  FillChar(P^, recordinfo.Actual, DiagFreeFill);
  DiagCountPoison;
  result := _FreeMem(P);
  DiagCheckFailed;
end;

function DebugFreeMemSize(P: pointer; Size: PtrUInt): PtrInt;
var
  slot: PtrUInt;
  recordinfo: TDiagRecord;
begin
  if P = nil then
    exit(_FreeMemSize(nil, Size));
  if not DiagPrepareRelease(P, 'freememsize-owner', slot, recordinfo) then
  begin
    DiagCheckFailed;
    exit(0);
  end;
  if Size > recordinfo.Actual then
  begin
    // freeing with a size above the block capacity means the caller lost
    // track of what it allocated, even though the block itself is intact
    DiagRestoreFreedToLive(slot);
    DiagLatch('freememsize-size', P, recordinfo, true);
    DiagCheckFailed;
    exit(0);
  end;
  FillChar(P^, recordinfo.Actual, DiagFreeFill);
  DiagCountPoison;
  result := _FreeMemSize(P, Size);
  DiagCheckFailed;
end;

function DebugMemSize(P: pointer): PtrUInt;
var
  slot: PtrUInt;
  recordinfo: TDiagRecord;
begin
  if P = nil then
    exit(0);
  if not DiagPrepare(P, 'memsize-owner', slot, recordinfo) then
  begin
    DiagCheckFailed;
    exit(0);
  end;
  result := _MemSize(P);
  DiagRestoreLive(slot);
  DiagCheckFailed;
end;

function DebugReallocMem(var P: pointer; Size: PtrUInt): pointer;
var
  old: pointer;
  slot, seg: PtrUInt;
  recordinfo: TDiagRecord;
  kind: byte;
  actual, header, owner: PtrUInt;
begin
  old := P;
  if old = nil then
  begin
    result := _ReallocMem(P, Size);
    if Size <> 0 then
      DiagRegister(P, Size, true);
    DiagCheckFailed;
    exit;
  end;
  if not DiagPrepare(old, 'realloc-owner', slot, recordinfo) then
  begin
    DiagCheckFailed;
    exit(P);
  end;
  if Size = 0 then
  begin
    DiagRestoreLive(slot);
    if not DiagPrepareRelease(old, 'realloc-free-owner', slot, recordinfo) then
    begin
      DiagCheckFailed;
      exit(P);
    end;
    FillChar(old^, recordinfo.Actual, DiagFreeFill);
    DiagCountPoison;
    result := _ReallocMem(P, Size);
    DiagCheckFailed;
    exit;
  end;
  try
    result := _ReallocMem(P, Size);
  except
    { The throwing OOM contract preserves the caller's old allocation. }
    DiagRestoreLive(slot);
    raise;
  end;
  if result = nil then
  begin
    DiagRestoreLive(slot);
    DiagCheckFailed;
    exit;
  end;
  if not DiagInspect(P, kind, actual, header, owner) or (actual < Size) then
  begin
    DiagLatch('realloc-result-header', P, recordinfo, true);
    DiagRelease(slot);
    DiagCheckFailed;
    exit;
  end;
  if P = old then
  begin
    if actual > recordinfo.Actual then
      FillChar(PByte(P)[recordinfo.Actual], actual - recordinfo.Actual, DiagNewFill);
    seg := slot shr DiagSlotBits;
    LockSpin(DiagSegLocks[seg].Locked);
    DiagRegistry[slot].Requested := Size;
    DiagRegistry[slot].Actual := actual;
    DiagRegistry[slot].Header := header;
    DiagRegistry[slot].Owner := owner;
    DiagRegistry[slot].Kind := kind;
    DiagRegistry[slot].State := DiagLive;
    Unlock(DiagSegLocks[seg].Locked);
  end
  else
  begin
    // The source must remain intact until _ReallocMem copies it, so a moved
    // realloc cannot be poisoned without violating the realloc contract.
    if actual > recordinfo.Actual then
      FillChar(PByte(P)[recordinfo.Actual], actual - recordinfo.Actual,
        DiagNewFill);
    DiagRelease(slot);
    DiagRegister(P, Size, false);
  end;
  DiagCheckFailed;
end;

procedure DiagVerifyLargeList(out Count: PtrUInt);
var
  current, previous: PLargeBlockHeader;
  slot, seg: PtrUInt;
  payload: pointer;
  ok: boolean;
  recordinfo: TDiagRecord;
begin
  Count := 0;
  LockLargeBlocks;
  try
    try
      previous := @LargeBlocksCircularList;
      current := LargeBlocksCircularList.NextLargeBlockHeader;
      while current <> @LargeBlocksCircularList do
      begin
        if (current = nil) or
           (current^.PreviousLargeBlockHeader <> previous) or
           (current^.NextLargeBlockHeader = nil) or
           (current^.BlockSizeAndFlags and IsLargeBlockFlag = 0) then
        begin
          FillChar(recordinfo, SizeOf(recordinfo), 0);
          DiagLatch('large-list-link', current, recordinfo, false);
          exit;
        end;
        payload := PByte(current) + LargeBlockHeaderSize;
        seg := DiagSegmentOf(payload);
        LockSpin(DiagSegLocks[seg].Locked);
        ok := DiagFind(payload, slot) and
              (DiagRegistry[slot].State = DiagLive) and
              (DiagRegistry[slot].Kind = DiagLarge);
        Unlock(DiagSegLocks[seg].Locked);
        if not ok then
        begin
          FillChar(recordinfo, SizeOf(recordinfo), 0);
          DiagLatch('large-list-owner', current, recordinfo, false);
          exit;
        end;
        inc(Count);
        if Count > DiagRegistrySize then
        begin
          FillChar(recordinfo, SizeOf(recordinfo), 0);
          DiagLatch('large-list-cycle', current, recordinfo, false);
          exit;
        end;
        previous := current;
        current := current^.NextLargeBlockHeader;
      end;
      if LargeBlocksCircularList.PreviousLargeBlockHeader <> previous then
      begin
        FillChar(recordinfo, SizeOf(recordinfo), 0);
        DiagLatch('large-list-tail', previous, recordinfo, false);
      end;
    except
      FillChar(recordinfo, SizeOf(recordinfo), 0);
      DiagLatch('large-list-access', current, recordinfo, false);
    end;
  finally
    Unlock(LargeBlocksLocked);
  end;
end;

procedure DiagRaiseIfFailed;
var
  operation, context, allocationcontext: TDiagContext;
  p: pointer;
  sequence: QWord;
  state: byte;
  failed, report: boolean;
begin
  p := nil;
  sequence := 0;
  state := 0;
  LockSpin(DiagFailLock);
  failed := DiagFailed;
  report := failed and not DiagFailureReported;
  if report then
    DiagFailureReported := true;
  if failed then
  begin
    operation := DiagFailureOperation;
    context := DiagFailureContext;
    allocationcontext := DiagFailureAllocationContext;
    p := DiagFailurePointer;
    sequence := DiagFailureSequence;
    state := DiagFailureState;
  end;
  Unlock(DiagFailLock);
  if report then
  begin
    writeln('FPCX64MM_DIAGNOSTIC first-violation operation=',
      PAnsiChar(@operation[0]), ' pointer=', PtrUInt(p),
      ' allocation=', sequence, ' state=', state,
      ' context=', PAnsiChar(@context[0]),
      ' allocated-context=', PAnsiChar(@allocationcontext[0]));
  end;
  if failed then
  begin
    // Only the elected reporter may terminate the process. Otherwise another
    // worker could call _exit after DiagFailureReported was claimed but
    // before the first-violation line above was written and flushed.
    if not report then
      repeat
        SpinPause;
      until false;
    // exit straight through the OS: the heap is compromised, so neither the
    // remaining finalizations may run on it, nor may Halt() be trusted - a
    // call to Halt() from a worker can lose the process exit status
    Flush(Output);
    DiagOsExit(218);
  end;
end;

procedure DiagVerifySmallLastFree(out Count: PtrUInt);
var
  blocktype: PSmallBlockType;
  pool: PSmallBlockPoolHeader;
  node, next, head: PPointer;
  i, expected, traversed, blocksize, poolsize, first, finish: PtrUInt;
begin
  Count := 0;
  blocktype := @SmallBlockInfo;
  for i := 0 to high(SmallBlockInfo.SmallLastFree) do
  begin
    expected := blocktype^.LastFreeCount;
    head := SmallBlockInfo.SmallLastFree[i];
    if blocktype^.LastFreeLocked then
    begin
      DiagLatchPointer('small-last-free-lock', head);
      DiagRaiseIfFailed;
    end;
    node := head;
    traversed := 0;
    while node <> nil do
    begin
      if traversed >= expected then
      begin
        DiagLatchPointer('small-last-free-count', node);
        DiagRaiseIfFailed;
      end;
      if PtrUInt(node) and (SmallBlockGranularity - 1) <> 0 then
      begin
        DiagLatchPointer('small-last-free-access', node);
        DiagRaiseIfFailed;
      end;
      try
        next := node^;
        if PPtrUInt(PByte(node) - BlockHeaderSize)^ and
             ExtractSmallFlagsMask <> 0 then
        begin
          DiagLatchPointer('small-last-free-marker', node);
          DiagRaiseIfFailed;
        end;
        pool := PSmallBlockPoolHeader(
          PPtrUInt(PByte(node) - BlockHeaderSize)^);
        if pool^.BlockType <> blocktype then
        begin
          DiagLatchPointer('small-last-free-owner', node);
          DiagRaiseIfFailed;
        end;
        blocksize := blocktype^.BlockSize;
        poolsize := PPtrUInt(PByte(pool) - BlockHeaderSize)^ and
          DropMediumAndLargeFlagsMask;
        first := PtrUInt(pool) + SmallBlockPoolHeaderSize;
        finish := PtrUInt(pool) + poolsize;
        if (blocksize = 0) or
           (PtrUInt(node) < first) or
           (PtrUInt(node) > finish) or
           (finish < first) or
           (blocksize > finish - PtrUInt(node)) or
           ((PtrUInt(node) - first) mod blocksize <> 0) then
        begin
          DiagLatchPointer('small-last-free-geometry', node);
          DiagRaiseIfFailed;
        end;
      except
        DiagLatchPointer('small-last-free-access', node);
        DiagRaiseIfFailed;
      end;
      inc(traversed);
      inc(Count);
      node := next;
    end;
    if traversed <> expected then
    begin
      DiagLatchPointer('small-last-free-count', head);
      DiagRaiseIfFailed;
    end;
    inc(blocktype);
  end;
end;

function DiagPendingBlock(P: pointer; Info: PMediumBlockInfo; SmallPool: boolean): boolean;
var
  pool: PMediumBlockPoolHeader;
  block, limit: PByte;
  count, poollimit, header, size: PtrUInt;
begin
  result := false;
  try
    count := 0;
    poollimit := HeapStatus.Medium.CurrentBytes div MediumBlockPoolSizeMem + 1;
    pool := Info^.PoolsCircularList.NextMediumBlockPoolHeader;
    while pool <> @Info^.PoolsCircularList do
    begin
      inc(count);
      if count > poollimit then
        exit;
      limit := PByte(pool) + MediumBlockPoolSize;
      if (PtrUInt(P) >= PtrUInt(pool) + MediumBlockPoolHeaderSize) and
         (PtrUInt(P) < PtrUInt(limit)) then
      begin
        if pool^.Reserved1 <> PtrUInt(Info) then
          exit;
        // Internal small pools have no registry entry. A freed medium
        // record can be reused by another allocation before queue drain.
        if (Info^.SequentialFeedBytesLeft <> 0) and
           (PtrUInt(Info^.LastSequentiallyFed) >= PtrUInt(pool)) and
           (PtrUInt(Info^.LastSequentiallyFed) <= PtrUInt(limit)) then
          block := Info^.LastSequentiallyFed
        else
          block := PByte(pool) + MediumBlockPoolHeaderSize;
        while (PtrUInt(block) >= PtrUInt(pool) + MediumBlockPoolHeaderSize) and
              (PtrUInt(block) <= PtrUInt(P)) do
        begin
          header := PPtrUInt(block - BlockHeaderSize)^;
          size := header and DropMediumAndLargeFlagsMask;
          if (header and IsMediumBlockFlag = 0) or (size < 16) or
             (size > PtrUInt(limit - block)) then
            exit;
          if block = P then
          begin
            if not SmallPool then
              exit(header and ExtractSmallFlagsMask = IsMediumBlockFlag);
            exit((header and ExtractSmallFlagsMask =
                    IsMediumBlockFlag or IsSmallBlockPoolInUseFlag) and
                 (size >= SmallBlockPoolHeaderSize) and
                 (PSmallBlockPoolHeader(P)^.BlocksInUse = 0));
          end;
          inc(block, size);
        end;
        exit;
      end;
      pool := pool^.NextMediumBlockPoolHeader;
    end;
  except
    result := false;
  end;
end;

procedure DiagVerifyOneMediumLastFree(Info: PMediumBlockInfo;
  var Count: PtrUInt; SmallPoolsOnly: boolean = false);
var
  node, next: PPointer;
  traversed, slot, seg, actual, header, owner: PtrUInt;
  recordinfo: TDiagRecord;
  found, smallpool: boolean;
  kind: byte;
begin
  node := Info^.LastFree;
  if Info^.LastFreeLocked then
  begin
    DiagLatchPointer('medium-last-free-lock', node);
    DiagRaiseIfFailed;
  end;
  traversed := 0;
  while node <> nil do
  begin
    if traversed >= DiagRegistrySize then
    begin
      DiagLatchPointer('medium-last-free-cycle', node);
      DiagRaiseIfFailed;
    end;
    try
      next := node^;
      header := PPtrUInt(PByte(node) - BlockHeaderSize)^;
    except
      DiagLatchPointer('medium-last-free-access', node);
      DiagRaiseIfFailed;
    end;
    smallpool := header and IsSmallBlockPoolInUseFlag <> 0;
    if smallpool <> SmallPoolsOnly then
    begin
      DiagLatchPointer('medium-last-free-owner', node);
      DiagRaiseIfFailed;
    end;
    if smallpool then
    begin
      if not DiagPendingBlock(node, Info, true) then
      begin
        DiagLatchPointer('medium-last-free-small-pool', node);
        DiagRaiseIfFailed;
      end;
    end
    else
    begin
      if not DiagInspect(node, kind, actual, header, owner) or
         (kind <> DiagMedium) or
         (owner <> PtrUInt(Info)) then
      begin
        DiagLatchPointer('medium-last-free-owner', node);
        DiagRaiseIfFailed;
      end;
      FillChar(recordinfo, SizeOf(recordinfo), 0);
      seg := DiagSegmentOf(node);
      LockSpin(DiagSegLocks[seg].Locked);
      found := DiagFind(node, slot);
      if found then
        recordinfo := DiagRegistry[slot];
      Unlock(DiagSegLocks[seg].Locked);
      if (not found and not DiagPendingBlock(node, Info, false)) or
         (found and ((recordinfo.State <> DiagFreed) or
         (recordinfo.Kind <> DiagMedium) or
         (recordinfo.Owner <> PtrUInt(Info)))) then
      begin
        DiagLatch('medium-last-free-registry', node, recordinfo, found);
        DiagRaiseIfFailed;
      end;
    end;
    inc(traversed);
    inc(Count);
    node := next;
  end;
end;

procedure DiagVerifyMediumLastFree(out Count: PtrUInt);
var
  i: PtrUInt;
begin
  Count := 0;
  DiagVerifyOneMediumLastFree(@MediumBlockInfo, Count);
  for i := 1 to high(MediumBlockInfoExtra) do
    DiagVerifyOneMediumLastFree(@MediumBlockInfoExtra[i], Count);
  for i := 0 to high(SmallMediumBlockInfo) do
    DiagVerifyOneMediumLastFree(@SmallMediumBlockInfo[i], Count, true);
end;

procedure DiagVerifyHeap;
var
  i, seg, live, larges, listlarges, smallpending, mediumpending: PtrUInt;
  recordinfo: TDiagRecord;
begin
  DiagRaiseIfFailed;
  live := 0;
  larges := 0;
  for i := 0 to DiagRegistrySize - 1 do
  begin
    // snapshot each record under its segment lock, validate the copy outside:
    // DiagInspect may fault on corrupted headers and the handler must never
    // run while a registry lock is held
    seg := i shr DiagSlotBits;
    LockSpin(DiagSegLocks[seg].Locked);
    recordinfo := DiagRegistry[i];
    Unlock(DiagSegLocks[seg].Locked);
    if recordinfo.State = DiagLive then
    begin
      inc(live);
      if recordinfo.Kind = DiagLarge then
        inc(larges);
      if not DiagMatches(recordinfo.P, recordinfo) then
        DiagLatch('verify-header', recordinfo.P, recordinfo, true);
    end;
  end;
  DiagVerifySmallLastFree(smallpending);
  DiagVerifyMediumLastFree(mediumpending);
  DiagVerifyLargeList(listlarges);
  if listlarges <> larges then
  begin
    FillChar(recordinfo, SizeOf(recordinfo), 0);
    DiagLatch('large-list-membership', nil, recordinfo, false);
  end;
  DiagRaiseIfFailed;
  writeln('FPCX64MM_DIAGNOSTIC verify live=', live,
    ' large=', listlarges, ' small-pending=', smallpending,
    ' medium-pending=', mediumpending,
    ' poisoned-free=', DiagFreedPoisoned,
    ' context=', PAnsiChar(@DiagThreadContext[0]));
end;

function Fpcx64mmDebugFreedPoisonCount: QWord;
begin
  result := QWord(DiagFreedPoisoned);
end;

procedure DiagReportLeaks;
var
  i, seg, count, tagged, taggedshown, untaggedshown: PtrUInt;
  recordinfo: TDiagRecord;
  taggedrecords, untaggedrecords: array[0..7] of TDiagRecord;
begin
  count := 0;
  tagged := 0;
  taggedshown := 0;
  untaggedshown := 0;
  for i := 0 to DiagRegistrySize - 1 do
  begin
    seg := i shr DiagSlotBits;
    LockSpin(DiagSegLocks[seg].Locked);
    recordinfo := DiagRegistry[i];
    Unlock(DiagSegLocks[seg].Locked);
    if recordinfo.State = DiagLive then
    begin
      inc(count);
      // Keep tagged and untagged samples separate: a missing context must not
      // hide a real leak, while startup/runtime allocations remain identifiable.
      if recordinfo.Context[0] <> #0 then
      begin
        inc(tagged);
        if taggedshown <= high(taggedrecords) then
        begin
          taggedrecords[taggedshown] := recordinfo;
          inc(taggedshown);
        end;
      end
      else if untaggedshown <= high(untaggedrecords) then
      begin
        untaggedrecords[untaggedshown] := recordinfo;
        inc(untaggedshown);
      end;
    end;
  end;
  if taggedshown <> 0 then
    for i := 0 to taggedshown - 1 do
      writeln('FPCX64MM_DIAGNOSTIC tagged-live pointer=',
        PtrUInt(taggedrecords[i].P), ' requested=', taggedrecords[i].Requested,
        ' kind=', taggedrecords[i].Kind, ' allocation=',
        taggedrecords[i].Sequence, ' context=',
        PAnsiChar(@taggedrecords[i].Context[0]));
  if untaggedshown <> 0 then
    for i := 0 to untaggedshown - 1 do
      writeln('FPCX64MM_DIAGNOSTIC untagged-live pointer=',
        PtrUInt(untaggedrecords[i].P), ' requested=',
        untaggedrecords[i].Requested, ' kind=', untaggedrecords[i].Kind,
        ' allocation=', untaggedrecords[i].Sequence);
  writeln('FPCX64MM_DIAGNOSTIC live-blocks=', count, ' tagged=', tagged,
    ' untagged=', count - tagged, ' reported-tagged=', taggedshown,
    ' reported-untagged=', untaggedshown);
end;
{$endif FPCX64MM_DIAGNOSTIC_ACTIVE}
procedure LockLargeBlocks;
var
  Spins: integer;
begin
  Spins := SpinLargeLockCount;
  while not TryLock(LargeBlocksLocked) do
  begin
    if Spins = 0 then
    begin
      WaitForArena(HeapStatus.Large.SleepCount);
      Spins := SpinLargeLockCount;
    end;
    dec(Spins);
    SpinPause;
  end;
end;

// Prefetch is a separate slot. Never hold its lock while mapping or
// acquiring the main arena lock. Compact disables the slot permanently.
function TrySaveMediumPrefetch(var Info: TMediumBlockInfo; P: pointer): pointer;
begin
  result := P;
  if (Info.Prefetch <> nil) or not TryLock(Info.PrefetchLocked) then
    exit;
  if Info.Prefetch = nil then
  begin
    Info.Prefetch := P;
    result := nil;
  end;
  Unlock(Info.PrefetchLocked);
end;

function TryAllocMediumPrefetch(var Info: TMediumBlockInfo): pointer;
begin
  result := nil;
  if (PtrUInt(Info.Prefetch) <= DisabledPrefetch) or not TryLock(Info.PrefetchLocked) then
    exit;
  if PtrUInt(Info.Prefetch) > DisabledPrefetch then
  begin
    result := Info.Prefetch;
    Info.Prefetch := nil;
  end;
  Unlock(Info.PrefetchLocked);
end;

procedure WaitForMedium(var Info: TMediumBlockInfo);
var
  Spins: integer;
  P: pointer;
begin
  Spins := SpinMediumLockCount;
  repeat
    SpinPause;
    if not Info.Locked and TryLock(Info.Locked) then
      exit;
    dec(Spins);
    if Spins <> 0 then
      continue;
    if Info.Prefetch = nil then
    begin
      P := OsAllocMedium(MediumBlockPoolSizeMem);
      if (P <> nil) and (TrySaveMediumPrefetch(Info, P) <> nil) then
        OsUnmap(P, MediumBlockPoolSizeMem);
      if TryLock(Info.Locked) then
        exit;
    end;
    WaitForArena(HeapStatus.Medium.SleepCount);
    Spins := SpinMediumLockCount;
  until false;
end;

function Owner(P: pointer): PMediumBlockInfo; inline;
begin
  result := pointer(PMediumBlockPoolHeader(PtrUInt(P) and not MediumBlockAlignmentMask)^.Reserved1);
end;

function Header(P: pointer): PPtrUInt; inline;
begin
  result := PPtrUInt(PByte(P) - BlockHeaderSize);
end;

function BlockBytes(P: pointer): PtrUInt; inline;
begin
  result := Header(P)^ and DropMediumAndLargeFlagsMask;
end;

procedure Unbin(var Info: TMediumBlockInfo; Block: PMediumFreeBlock);
var
  Prev, Next: PMediumFreeBlock;
  Index, Group: cardinal;
begin
  Prev := Block^.PreviousFreeBlock;
  Next := Block^.NextFreeBlock;
  Prev^.NextFreeBlock := Next;
  Next^.PreviousFreeBlock := Prev;
  if Prev <> Next then
    exit;
  Index := (PtrUInt(Prev) - PtrUInt(@Info.Bins)) div SizeOf(TMediumFreeBlock);
  Group := Index shr 5;
  Info.BinBitmaps[Group] := Info.BinBitmaps[Group] and not (cardinal(1) shl (Index and 31));
  if Info.BinBitmaps[Group] = 0 then
    Info.BinGroupBitmap := Info.BinGroupBitmap and not (cardinal(1) shl Group);
end;

procedure Bin(var Info: TMediumBlockInfo; Block: PMediumFreeBlock; Size: cardinal);
var
  Root, Next: PMediumFreeBlock;
  Index, Group: cardinal;
begin
  Header(Block)^ := Size or IsMediumBlockFlag or IsFreeBlockFlag;
  PPtrUInt(PByte(Block) + Size - 2 * BlockHeaderSize)^ := Size;
  if Size < MinimumMediumBlockSize then
    exit; // enough for the two boundary tags, not a selectable bin
  Index := (Size - MinimumMediumBlockSize) div MediumBlockGranularity;
  if Index >= MediumBlockBinCount then
    Index := MediumBlockBinCount - 1;
  Root := @Info.Bins[Index];
  Next := Root^.NextFreeBlock;
  Block^.PreviousFreeBlock := Root;
  Block^.NextFreeBlock := Next;
  Next^.PreviousFreeBlock := Block;
  Root^.NextFreeBlock := Block;
  if Next <> Root then
    exit;
  Group := Index shr 5;
  Info.BinBitmaps[Group] := Info.BinBitmaps[Group] or (cardinal(1) shl (Index and 31));
  Info.BinGroupBitmap := Info.BinGroupBitmap or (cardinal(1) shl Group);
end;

// Adjacent free blocks are always coalesced. A following free block
// already has its own successor marked as following a hole.
function MergeNext(var Info: TMediumBlockInfo; Next: PByte): cardinal; inline;
begin
  if Header(Next)^ and IsFreeBlockFlag = 0 then
  begin
    Header(Next)^ := Header(Next)^ or PreviousMediumBlockIsFreeFlag;
    exit(0);
  end;
  result := BlockBytes(Next);
  if result >= MinimumMediumBlockSize then
    Unbin(Info, pointer(Next));
end;

procedure BinMediumSequentialFeedRemainder(var Info: TMediumBlockInfo);
var
  Size: cardinal;
  Next: PByte;
begin
  Size := Info.SequentialFeedBytesLeft;
  if Size = 0 then
    exit;
  Next := Info.LastSequentiallyFed;
  Bin(Info, pointer(Next - Size), Size + MergeNext(Info, Next));
end;

procedure FreeMedium(ptr: PMediumBlockPoolHeader; var info: TMediumBlockInfo);
begin
  ptr := TrySaveMediumPrefetch(info, ptr);
  if ptr <> nil then
    OsUnmap(ptr, MediumBlockPoolSizeMem);
  NotifyMediumLargeFree(HeapStatus.Medium, MediumBlockPoolSizeMem);
end;

function AllocNewSequentialFeedMediumPool(BlockSize: cardinal;
  var Info: TMediumBlockInfo): pointer;
var
  old: PMediumBlockPoolHeader;
  new: pointer;
begin
  BinMediumSequentialFeedRemainder(Info);
  new := TryAllocMediumPrefetch(Info);
  if new = nil then
    new := OsAllocMedium(MediumBlockPoolSizeMem);
  if new <> nil then
  begin
    // Written once before the pool becomes reachable from any shared list.
    PMediumBlockPoolHeader(new).Reserved1 := PtrUInt(@Info);
    old := Info.PoolsCircularList.NextMediumBlockPoolHeader;
    PMediumBlockPoolHeader(new).PreviousMediumBlockPoolHeader := @Info.PoolsCircularList;
    Info.PoolsCircularList.NextMediumBlockPoolHeader := new;
    PMediumBlockPoolHeader(new).NextMediumBlockPoolHeader := old;
    old.PreviousMediumBlockPoolHeader := new;
    PPtrUInt(PByte(new) + MediumBlockPoolSize - BlockHeaderSize)^ := IsMediumBlockFlag;
    Info.SequentialFeedBytesLeft :=
      (MediumBlockPoolSize - MediumBlockPoolHeaderSize) - BlockSize;
    result := pointer(PByte(new) + MediumBlockPoolSize - BlockSize);
    Info.LastSequentiallyFed := result;
    NotifyArenaAlloc(HeapStatus.Medium, MediumBlockPoolSizeMem);
  end
  else
  begin
    Info.SequentialFeedBytesLeft := 0; // remainder was already binned
    result := nil;
  end;
end;

function ComputeLargeBlockSize(size: PtrUInt): PtrUInt; inline;
begin
  // Refuse a request whose header and rounding would wrap to a small mapping.
  if size > High(PtrUInt) - PtrUInt(LargeBlockHeaderSize + BlockHeaderSize + LargeBlockGranularityAnd) then
    exit(0);
  inc(size, LargeBlockHeaderSize + BlockHeaderSize);
  result := (size + LargeBlockGranularityAnd) and not LargeBlockGranularityAnd;
end;

function DropLargeStandby(Disable: boolean): boolean;
var
  Old: TLargeStandby;
  P: PLargeBlockHeader;
begin
  LockLargeBlocks;
  if Disable then
    LargeStandbyDisabled := true;
  result := HeapStatus.LargeStandbyBytes <> 0;
  Old := LargeStandby;
  FillChar(LargeStandby, SizeOf(LargeStandby), 0);
  HeapStatus.LargeStandbyBytes := 0;
  Unlock(LargeBlocksLocked);
  for P in Old do
    if P <> nil then
      OsUnmap(P, P^.BlockSizeAndFlags and DropMediumAndLargeFlagsMask);
end;

procedure FpcHandleError(Errno: LongInt);
  external name 'FPC_HANDLEERROR';

function AllocationFailed: pointer; noinline;
begin
  if not ReturnNilIfGrowHeapFails then
    FpcHandleError(203);
  result := nil;
end;

function AllocateLargeBlock(Size: PtrUInt; Reuse: boolean): pointer;
var
  New, Old: PLargeBlockHeader;
  Slot: cardinal;
begin
  Size := ComputeLargeBlockSize(Size);
  if Size = 0 then
    exit(AllocationFailed);
  New := nil;
  // Only inspect a slot's contents under the list lock. AllocMem needs
  // lazy zero pages, and must not expose data from a previous owner.
  Slot := (Size shr 16) and (LargeSlotCount - 1);
  if Reuse and (Size <= LargeStandbyLimit) and (LargeStandby[Slot] <> nil) then
  begin
    LockLargeBlocks;
    New := LargeStandby[Slot];
    if (New <> nil) and (New^.BlockSizeAndFlags and DropMediumAndLargeFlagsMask = Size) then
    begin
      LargeStandby[Slot] := nil;
      dec(HeapStatus.LargeStandbyBytes, Size);
    end
    else
    begin
      New := nil;
      Unlock(LargeBlocksLocked);
    end;
  end;
  if New = nil then
  begin
    New := OsMap(Size);
    if New = nil then
      exit(AllocationFailed);
    LockLargeBlocks;
    inc(HeapStatus.Large.CumulativeBytes, Size);
  end;
  New^.BlockSizeAndFlags := Size or IsLargeBlockFlag;
  inc(HeapStatus.Large.CurrentBytes, Size);
  {$ifdef FPCX64MM_DIAGNOSTIC_ACTIVE}
  if not DiagLargeNodeLinkedLocked(@LargeBlocksCircularList) then
  begin
    Unlock(LargeBlocksLocked);
    DiagRaiseIfFailed;
    result := nil;
    exit;
  end;
  {$endif FPCX64MM_DIAGNOSTIC_ACTIVE}
  old := LargeBlocksCircularList.NextLargeBlockHeader;
  new.PreviousLargeBlockHeader := @LargeBlocksCircularList;
  LargeBlocksCircularList.NextLargeBlockHeader := new;
  new.NextLargeBlockHeader := old;
  old.PreviousLargeBlockHeader := new;
  {$ifdef FPCX64MM_DIAGNOSTIC_ACTIVE}
  if not DiagLargeNodeLinkedLocked(new) then
  begin
    Unlock(LargeBlocksLocked);
    DiagRaiseIfFailed;
    result := nil;
    exit;
  end;
  {$endif FPCX64MM_DIAGNOSTIC_ACTIVE}
  Unlock(LargeBlocksLocked);
  inc(new);
  result := new;
end;

function FreeLargeBlock(p: pointer): PtrInt;
var
  header, prev, next, old: PLargeBlockHeader;
  Slot: cardinal;
begin
  header := pointer(PByte(p) - LargeBlockHeaderSize);
  LockLargeBlocks;
  {$ifdef FPCX64MM_DIAGNOSTIC_ACTIVE}
  if not DiagLargeNodeLinkedLocked(header) then
  begin
    Unlock(LargeBlocksLocked);
    DiagRaiseIfFailed;
    result := 0;
    exit;
  end;
  {$endif FPCX64MM_DIAGNOSTIC_ACTIVE}
  prev := header.PreviousLargeBlockHeader;
  next := header.NextLargeBlockHeader;
  next.PreviousLargeBlockHeader := prev;
  prev.NextLargeBlockHeader := next;
  result := DropMediumAndLargeFlagsMask and header.BlockSizeAndFlags;
  dec(HeapStatus.Large.CurrentBytes, result);
  Old := Header;
  if (result <= LargeStandbyLimit) and not LargeStandbyDisabled then
  begin
    Slot := (result shr 16) and (LargeSlotCount - 1);
    Old := LargeStandby[Slot];
    Header^.BlockSizeAndFlags := result or IsLargeBlockFlag or IsFreeBlockFlag;
    LargeStandby[Slot] := Header;
    inc(HeapStatus.LargeStandbyBytes, result);
    if Old <> nil then
      dec(HeapStatus.LargeStandbyBytes, Old^.BlockSizeAndFlags and DropMediumAndLargeFlagsMask);
  end;
  Unlock(LargeBlocksLocked);
  if Old <> nil then
    OsUnmap(Old, Old^.BlockSizeAndFlags and DropMediumAndLargeFlagsMask);
end;

// A pool remembers its owner even when another thread releases or resizes
// a block. The caller must never substitute its own preferred arena.
function FreeMediumBlock(P: pointer): PtrUInt;
const
  Whole = MediumBlockPoolSize - MediumBlockPoolHeaderSize;
var
  Info: PMediumBlockInfo;
  Pool: PMediumBlockPoolHeader;
  Size, Prev: cardinal;
begin
  Info := Owner(P);
  result := BlockBytes(P);
  if not TryLock(Info^.Locked) then
  begin
    LockSpin(Info^.LastFreeLocked);
    PPointer(P)^ := Info^.LastFree;
    Info^.LastFree := P;
    Unlock(Info^.LastFreeLocked);
    exit;
  end;
  repeat
    Size := BlockBytes(P);
    inc(Size, MergeNext(Info^, PByte(P) + Size));
    if Header(P)^ and PreviousMediumBlockIsFreeFlag <> 0 then
    begin
      Prev := PPtrUInt(PByte(P) - 2 * BlockHeaderSize)^;
      P := PByte(P) - Prev;
      if Prev >= MinimumMediumBlockSize then
        Unbin(Info^, P);
      inc(Size, Prev);
    end;
    if Size = Whole then
    begin
      if Info^.SequentialFeedBytesLeft = Whole then
      begin
        Pool := pointer(PByte(P) - MediumBlockPoolHeaderSize);
        Pool^.PreviousMediumBlockPoolHeader^.NextMediumBlockPoolHeader := Pool^.NextMediumBlockPoolHeader;
        Pool^.NextMediumBlockPoolHeader^.PreviousMediumBlockPoolHeader := Pool^.PreviousMediumBlockPoolHeader;
        Unlock(Info^.Locked);
        FreeMedium(Pool, Info^);
        exit;
      end;
      BinMediumSequentialFeedRemainder(Info^);
      Info^.LastSequentiallyFed := PByte(P) + Size;
      Header(Info^.LastSequentiallyFed)^ := IsMediumBlockFlag;
      Info^.SequentialFeedBytesLeft := Whole;
    end
    else
      Bin(Info^, P, Size);
    if Info^.LastFree = nil then
      break;
    LockSpin(Info^.LastFreeLocked);
    P := Info^.LastFree;
    Info^.LastFree := PPointer(P)^;
    Unlock(Info^.LastFreeLocked);
  until false;
  Unlock(Info^.Locked);
end;

function RoundMedium(Size: cardinal): cardinal; inline;
begin
  result := ((Size + BlockHeaderSize + MediumBlockGranularity - 1 - MediumBlockSizeOffset)
    and -MediumBlockGranularity) + MediumBlockSizeOffset;
end;

function FindBin(var Info: TMediumBlockInfo; Size: cardinal): PMediumFreeBlock; inline;
var
  Group, Index, Bits: cardinal;
begin
  Index := (Size - MinimumMediumBlockSize) div MediumBlockGranularity;
  Group := Index shr 5;
  Bits := Info.BinBitmaps[Group] and (high(cardinal) shl (Index and 31));
  if Bits = 0 then
  begin
    Bits := Info.BinGroupBitmap and ((high(cardinal) - 1) shl Group);
    if Bits = 0 then
      exit(nil);
    Group := BsfDWord(Bits);
    Bits := Info.BinBitmaps[Group];
  end;
  Index := Group * MediumBlockBinsPerGroup + BsfDWord(Bits);
  result := Info.Bins[Index].NextFreeBlock;
end;

// Consume the front of a previously free block. If a tail remains its
// successor already carries PreviousMediumBlockIsFreeFlag.
procedure Split(var Info: TMediumBlockInfo; P: PByte; Size, Total: cardinal); inline;
begin
  if Total > Size then
    Bin(Info, pointer(P + Size), Total - Size)
  else
    Header(P + Size)^ := Header(P + Size)^ and not PreviousMediumBlockIsFreeFlag;
end;

function TakeMedium(var Info: TMediumBlockInfo; Min, Size: cardinal; SmallPool: boolean): pointer; inline;
var
  Total: cardinal;
begin
  result := FindBin(Info, Min);
  if result <> nil then
  begin
    Total := BlockBytes(result);
    Unbin(Info, result);
    if SmallPool and (Total < MaximumSmallBlockPoolSize) then
      Size := Total;
    Split(Info, result, Size, Total);
  end
  else if Info.SequentialFeedBytesLeft >= Min then
  begin
    if SmallPool and (Info.SequentialFeedBytesLeft < Size + MinimumMediumBlockSize) then
      Size := Info.SequentialFeedBytesLeft;
    dec(Info.SequentialFeedBytesLeft, Size);
    result := PByte(Info.LastSequentiallyFed) - Size;
    Info.LastSequentiallyFed := result;
  end
  else
  begin
    result := AllocNewSequentialFeedMediumPool(Size, Info);
    if result = nil then
      exit;
  end;
  Header(result)^ := Size or IsMediumBlockFlag or (ord(SmallPool) * IsSmallBlockPoolInUseFlag);
end;

function ThreadHash: cardinal; nostackframe; assembler;
asm
  .long 0xd53bd060             // mrs x0, TPIDRRO_EL0
  movz w1, #0x79b1
  movk w1, #0x9e37, lsl #16
  mul w0, w0, w1
end;

function GetMedium(Size: PtrUInt): pointer;
var
  Info: PMediumBlockInfo;
  Slot, TryNo: cardinal;
begin
  if Size > MaximumMediumBlockSize - BlockHeaderSize then
    exit(AllocateLargeBlock(Size, true));
  Slot := ThreadHash shr (32 - NumMediumBlockArenasPO2);
  for TryNo := 1 to NumMediumBlockArenas do
  begin
    Info := MediumBlockInfoLookup[Slot];
    if TryLock(Info^.Locked) then
      break;
    if TryNo = NumMediumBlockArenas then
      WaitForMedium(Info^);
    Slot := (Slot + 1) and (NumMediumBlockArenas - 1);
  end;
  // The first non-small request (2601) rounds to MinimumMediumBlockSize.
  Size := RoundMedium(Size);
  result := TakeMedium(Info^, Size, Size, false);
  Unlock(Info^.Locked);
  if result = nil then
    result := AllocationFailed;
end;

function SlotIndex(Small: PSmallBlockType): cardinal; inline;
begin
  result := (PtrUInt(Small) - PtrUInt(@SmallBlockInfo)) shr SmallBlockTypePO2;
end;

// Called with the class lock held. Publish a complete pool or release both
// locks before raising. Failed refills do not count as allocations.
function RefillSmall(Small: PSmallBlockType): pointer;
var
  Info: PMediumBlockInfo;
  Pool: PSmallBlockPoolHeader;
  Total: cardinal;
begin
  Info := SmallBlockInfo.SmallMediumBlockInfo[SlotIndex(Small)];
  if not TryLock(Info^.Locked) then
    WaitForMedium(Info^);
  Pool := TakeMedium(Info^, Small^.MinimumBlockPoolSize, Small^.OptimalBlockPoolSize, true);
  Unlock(Info^.Locked);
  if Pool = nil then
  begin
    Unlock(Small^.Locked);
    exit(AllocationFailed);
  end;
  Total := BlockBytes(Pool);
  Pool^.BlockType := Small;
  Pool^.FirstFreeBlock := nil;
  Pool^.BlocksInUse := 1;
  result := PByte(Pool) + SmallBlockPoolHeaderSize;
  Small^.CurrentSequentialFeedPool := Pool;
  Small^.NextSequentialFeedBlockAddress := PByte(result) + Small^.BlockSize;
  Small^.MaxSequentialFeedBlockAddress := PByte(Pool) + Total - Small^.BlockSize;
  Header(result)^ := PtrUInt(Pool);
  inc(Small^.GetmemCount);
  Unlock(Small^.Locked);
end;

function PopPending(Small: PSmallBlockType): pointer;
var
  Head: PPointer;
begin
  result := nil;
  if not TryLock(Small^.LastFreeLocked) then
    exit;
  Head := @SmallBlockInfo.SmallLastFree[SlotIndex(Small)];
  result := Head^;
  if result <> nil then
  begin
    Head^ := PPointer(result)^;
    dec(Small^.LastFreeCount);
  end;
  Unlock(Small^.LastFreeLocked);
end;

procedure Unlink(Pool: PSmallBlockPoolHeader); inline;
begin
  Pool^.PreviousPartiallyFreePool^.NextPartiallyFreePool := Pool^.NextPartiallyFreePool;
  Pool^.NextPartiallyFreePool^.PreviousPartiallyFreePool := Pool^.PreviousPartiallyFreePool;
end;

// Both primary and contended allocations arrive holding this class lock.
function TakeSmall(Small: PSmallBlockType): pointer; nostackframe; assembler;
asm
  mov x3, x0
  ldr x2, [x3, #TSmallBlockType.NextPartiallyFreePool]
  ldr w4, [x3, #TSmallBlockType.GetmemCount]
  cmp x2, x3
  b.eq .Lfeed
  ldr x0, [x2, #TSmallBlockPoolHeader.FirstFreeBlock]
  ldur x5, [x0, #-8]
  and x5, x5, #-8
  str x5, [x2, #TSmallBlockPoolHeader.FirstFreeBlock]
  cbnz x5, .Lgot
  ldr x5, [x2, #TSmallBlockPoolHeader.NextPartiallyFreePool]
  str x5, [x3, #TSmallBlockType.NextPartiallyFreePool]
  str x3, [x5, #TSmallBlockPoolHeader.PreviousPartiallyFreePool]
.Lgot:
  ldr w5, [x2, #TSmallBlockPoolHeader.BlocksInUse]
  add w4, w4, #1
  add w5, w5, #1
  stur x2, [x0, #-8]
  str w4, [x3, #TSmallBlockType.GetmemCount]
  str w5, [x2, #TSmallBlockPoolHeader.BlocksInUse]
  stlrb wzr, [x3]
  ret
.Lfeed:
  ldp x0, x5, [x3, #TSmallBlockType.NextSequentialFeedBlockAddress]
  cmp x0, x5
  b.hi .Lrefill
  ldrh w5, [x3, #TSmallBlockType.BlockSize]
  ldr x2, [x3, #TSmallBlockType.CurrentSequentialFeedPool]
  add x5, x0, x5
  str x5, [x3, #TSmallBlockType.NextSequentialFeedBlockAddress]
  b .Lgot
.Lrefill:
  mov x0, x3
  b RefillSmall
end;

function GetSmallContended(Size, Slot: PtrUInt): pointer;
var
  Small: PSmallBlockType;
  TryNo, Base: cardinal;
begin
  Base := Slot and (NumSmallBlockTypes - 1);
  repeat
    for TryNo := 0 to NumTinyBlockArenas + 2 do
    begin
      if TryNo > NumTinyBlockArenas then
        Slot := Base + TryNo - NumTinyBlockArenas;
      Small := pointer(PByte(@SmallBlockInfo) + Slot * SizeOf(TSmallBlockType));
      if Small^.LastFreeCount <> 0 then
      begin
        result := PopPending(Small);
        if result <> nil then
          exit;
      end;
      if not Small^.Locked and TryLock(Small^.Locked) then
        exit(TakeSmall(Small));
      Slot := (Slot + NumSmallBlockTypes) and (NumSmallInfoBlock - 1);
    end;
    InterlockedIncrement(PLongInt(@SmallBlockInfo.GetmemSleepCount[(Size + BlockHeaderSize - 1) shr 4])^);
    InterlockedIncrement64(PInt64(@HeapStatus.SleepCount)^);
    usleep(1);
    Slot := Base;
  until false;
end;

// The thread register is an affinity hint only. Never dereference it or
// derive ownership from it. A collision just selects another lock.
// All leaf paths use volatile registers only. A cold branch tail-calls
// a normal Pascal function with the original caller's stack and LR.
function _GetMem(Size: PtrUInt): pointer; nostackframe; assembler;
asm
  cmp x0, #MaximumSmallBlockSize-BlockHeaderSize
  b.hi .Lmedium
  .long 0xd53bd062             // mrs x2, TPIDRRO_EL0
  adrp x3, SmallBlockInfo@PAGE
  add x3, x3, SmallBlockInfo@PAGEOFF
  add x4, x0, #7
  movz w5, #0x79b1
  movk w5, #0x9e37, lsl #16
  mul w2, w2, w5
  lsr x4, x4, #4
  add x5, x3, #SmallLookupPages, lsl #12
  ldrb w1, [x5, x4]
  lsr w2, w2, #32-NumTinyBlockArenasPO2
  add w1, w1, w2, lsl #NumTinyBlockTypesPO2
  add x3, x3, x1, lsl #SmallBlockTypePO2
  ldr w4, [x3, #TSmallBlockType.LastFreeCount]
  cbnz w4, .Lpending
  mov w5, #1
  mov w4, #0
  .long 0x08e47c65             // casab w4, w5, [x3]
  cbnz w4, .Lpending
  mov x0, x3
  b TakeSmall
.Lpending:
  b GetSmallContended
.Lmedium:
  b GetMedium
end;

function FreeSmallLocked(P: pointer; Pool: PSmallBlockPoolHeader; Small: PSmallBlockType): PtrUInt;
var
  First: pointer;
  Next: PSmallBlockPoolHeader;
begin
  result := Small^.BlockSize;
  repeat
    inc(Small^.FreememCount);
    dec(Pool^.BlocksInUse);
    First := Pool^.FirstFreeBlock;
    if (Pool^.BlocksInUse = 0) and ((First <> nil) or ((Small^.BlockSize > 256) and
       (Small^.EmptyPoolReuseScore < SmallBlockHotPoolThreshold))) then
    begin
      if First <> nil then
      begin
        Unlink(Pool);
        if Pool = Small^.CurrentSequentialFeedPool then
          Small^.EmptyPoolReuseScore := 0;
      end
      else
        inc(Small^.EmptyPoolReuseScore);
      if Pool = Small^.CurrentSequentialFeedPool then
      begin
        Small^.MaxSequentialFeedBlockAddress := nil;
        Small^.CurrentSequentialFeedPool := nil;
      end;
      Unlock(Small^.Locked);
      FreeMediumBlock(Pool);
      exit;
    end;
    Header(P)^ := PtrUInt(First) or IsFreeBlockFlag;
    Pool^.FirstFreeBlock := P;
    if First = nil then
    begin
      Next := Small^.NextPartiallyFreePool;
      Pool^.PreviousPartiallyFreePool := pointer(Small);
      Pool^.NextPartiallyFreePool := Next;
      Next^.PreviousPartiallyFreePool := Pool;
      Small^.NextPartiallyFreePool := Pool;
    end;
    if Small^.LastFreeCount = 0 then
      break;
    P := PopPending(Small);
    if P = nil then
      break;
    Pool := pointer(Header(P)^);
  until false;
  Unlock(Small^.Locked);
end;

function DeferSmall(P: pointer; Small: PSmallBlockType): PtrUInt;
var
  Head: PPointer;
begin
  result := Small^.BlockSize;
  Head := @SmallBlockInfo.SmallLastFree[SlotIndex(Small)];
  LockSpin(Small^.LastFreeLocked);
  PPointer(P)^ := Head^;
  Head^ := P;
  inc(Small^.LastFreeCount);
  Unlock(Small^.LastFreeLocked);
end;

function _FreeMem(P: pointer): PtrUInt; nostackframe; assembler;
asm
  cbz x0, .Lnil
  ldur x1, [x0, #-8]
  tst x1, #7
  b.ne .Lother
  ldr x2, [x1]                 // original class, independent of this thread
  mov w4, #1
  mov w3, #0
  .long 0x08e37c44             // casab w3, w4, [x2]
  cbnz w3, .Ldefer
  ldr w3, [x2, #TSmallBlockType.LastFreeCount]
  cbnz w3, .Lslow
  ldr x3, [x1, #TSmallBlockPoolHeader.FirstFreeBlock]
  ldr w4, [x1, #TSmallBlockPoolHeader.BlocksInUse]
  ldrh w5, [x2, #TSmallBlockType.BlockSize]
  subs w4, w4, #1
  b.ne .Lkeep
  cbnz x3, .Lslow              // drained multi-block pool
  cmp w5, #256
  b.ls .Lkeep
  ldrb w6, [x2, #TSmallBlockType.EmptyPoolReuseScore]
  cmp w6, #SmallBlockHotPoolThreshold
  b.lo .Lslow
.Lkeep:
  ldr w6, [x2, #TSmallBlockType.FreememCount]
  orr x7, x3, #1
  add w6, w6, #1
  str w4, [x1, #TSmallBlockPoolHeader.BlocksInUse]
  stur x7, [x0, #-8]
  str x0, [x1, #TSmallBlockPoolHeader.FirstFreeBlock]
  str w6, [x2, #TSmallBlockType.FreememCount]
  cbnz x3, .Ldone
  ldr x6, [x2, #TSmallBlockType.NextPartiallyFreePool]
  stp x6, x2, [x1, #TSmallBlockPoolHeader.NextPartiallyFreePool]
  str x1, [x6, #TSmallBlockPoolHeader.PreviousPartiallyFreePool]
  str x1, [x2, #TSmallBlockType.NextPartiallyFreePool]
.Ldone:
  stlrb wzr, [x2]
  mov w0, w5
  ret
.Lslow:
  b FreeSmallLocked
.Ldefer:
  mov x1, x2
  b DeferSmall
.Lother:
  tbnz x1, #0, .Lnil
  tbnz x1, #1, .Lmedium
  b FreeLargeBlock
.Lmedium:
  b FreeMediumBlock
.Lnil:
  mov x0, #0
end;

function ResizeMedium(P: PByte; Total, Size: PtrUInt): boolean;
var
  Info: PMediumBlockInfo;
  Next: PByte;
  NewSize, Available: cardinal;
begin
  result := false;
  if Size < MediumInPlaceDownsizeLimit then
    exit;
  Next := P + Total;
  if Size > Total - BlockHeaderSize then
  begin
    if (Header(Next)^ and IsFreeBlockFlag = 0) or
       (Size > Total + BlockBytes(Next) - BlockHeaderSize) then
      exit;
  end;
  NewSize := RoundMedium(Size);
  if NewSize < MinimumMediumBlockSize then
    NewSize := MinimumMediumBlockSize;
  if NewSize = Total then
    exit(true);
  Info := Owner(P);
  if not TryLock(Info^.Locked) then
    WaitForMedium(Info^);
  if NewSize < Total then
  begin
    Available := Total + MergeNext(Info^, Next);
    Bin(Info^, pointer(P + NewSize), Available - NewSize);
  end
  else
  begin
    // Both the next block and the previous-free bit can change before locking.
    Available := Total + BlockBytes(Next);
    if (Header(Next)^ and IsFreeBlockFlag = 0) or (Size > Available - BlockHeaderSize) then
    begin
      Unlock(Info^.Locked);
      exit;
    end;
    if Available - Total >= MinimumMediumBlockSize then
      Unbin(Info^, pointer(Next));
    if Size < (Total - BlockHeaderSize) * 5 div 4 then
      NewSize := RoundMedium((Total - BlockHeaderSize) * 5 div 4);
    if NewSize > Available then
      NewSize := Available;
    Split(Info^, P, NewSize, Available);
  end;
  Header(P)^ := NewSize or (Header(P)^ and ExtractMediumAndLargeFlagsMask);
  Unlock(Info^.Locked);
  result := true;
end;

function _ReallocMem(var P: pointer; Size: PtrUInt): pointer;
var
  Tag, Capacity, Wanted, MinGrowth: PtrUInt;
begin
  if Size = 0 then
  begin
    _FreeMem(P);
    P := nil;
    exit(nil);
  end;
  if P = nil then
  begin
    P := _GetMem(Size);
    exit(P);
  end;
  Tag := Header(P)^;
  Wanted := Size;
  if Tag and ExtractSmallFlagsMask = 0 then
  begin
    Capacity := PSmallBlockPoolHeader(Tag)^.BlockType^.BlockSize - BlockHeaderSize;
    if Size > Capacity then
    begin
      MinGrowth := Capacity * 2 + SmallBlockUpsizeAdder;
      if Wanted < MinGrowth then
        Wanted := MinGrowth;
    end
    else if Size * 4 + SmallBlockDownsizeCheckAdder >= Capacity then
      exit(P);
  end
  else
  begin
    Capacity := (Tag and DropMediumAndLargeFlagsMask) - BlockHeaderSize;
    if Tag and IsMediumBlockFlag = 0 then
      dec(Capacity, LargeBlockHeaderSize);
    if (Size <= Capacity) and (Size >= Capacity shr 1) then
      exit(P);
    if (Tag and IsMediumBlockFlag <> 0) and ResizeMedium(P, Capacity + BlockHeaderSize, Size) then
      exit(P);
    if Size > Capacity then
    begin
      if Capacity > 128 shl 20 then
        MinGrowth := Capacity + Capacity shr 3
      else
        MinGrowth := Capacity + Capacity shr 2;
      if Wanted < MinGrowth then
        Wanted := MinGrowth;
    end;
  end;
  // Darwin has no mremap. Keep the original linked until allocation succeeds.
  result := _GetMem(Wanted);
  if result = nil then
    exit;
  if Capacity > Size then
    Capacity := Size;
  Move(P^, result^, Capacity);
  _FreeMem(P);
  P := result;
end;

function _AllocMem(Size: PtrUInt): pointer;
begin
  if Size > MaximumMediumBlockSize - BlockHeaderSize then
    exit(AllocateLargeBlock(Size, false));
  result := _GetMem(Size);
  if result <> nil then
    FillChar(result^, Size, 0);
end;

function _MemSize(P: pointer): PtrUInt;
begin
  if P = nil then
    exit(0);
  P := PPointer(PByte(P) - BlockHeaderSize)^;
  if (PtrUInt(P) and (IsMediumBlockFlag or IsLargeBlockFlag)) = 0 then
    result := PSmallBlockPoolHeader(PtrUInt(P) and DropSmallFlagsMask).
      BlockType.BlockSize - BlockHeaderSize
  else
  begin
    result := (PtrUInt(P) and DropMediumAndLargeFlagsMask) - BlockHeaderSize;
    if (PtrUInt(P) and IsMediumBlockFlag) = 0 then
      dec(result, LargeBlockHeaderSize);
  end;
end;

function _FreeMemSize(P: pointer; size: PtrUInt): PtrInt;
begin
  // size = 0 needs to call _FreeMem() because GetMem(P,0) returned something
  result := _FreeMem(P); // P=nil will return 0
  // returns the chunk size - only used by heaptrc AFAIK
end;

{ ********* Information Gathering }
function _GetFPCHeapStatus: TFPCHeapStatus;
var
  mm: PMMStatus;
begin
  mm := @HeapStatus;
  result.MaxHeapSize := 0;
  result.MaxHeapUsed := result.MaxHeapSize;
  result.CurrHeapSize := mm^.Medium.CurrentBytes + mm^.Large.CurrentBytes;
  result.CurrHeapUsed := result.CurrHeapSize;
  result.CurrHeapFree := 0;
end;

function _GetHeapInfo: Utf8String;
begin
  // RetrieveMemoryManagerInfo from mormot.core.log expects RawUtf8 as result
  result := GetHeapStatus(' - fpcx64mm: ', 16, 16, {flags=}true, {sameline=}true);
end;

function _GetHeapStatus: THeapStatus;
begin
  // use this deprecated 32-bit structure to return hidden information
  FillChar(result, sizeof(result), 0);
  PShortString(@result.TotalAddrSpace)^ := 'fpcx64mm'; // mormot.core.log discovery key
  PPointer(@result.Unused)^ := @_GetHeapInfo;
end;

type
  // match both TSmallBlockStatus and TSmallBlockContention
  TRes = array[0..2] of PtrUInt;
  // details are allocated on the stack, not the heap
  // One aggregate per small class or one entry per granularity slot.
  TResArray = array[0..NumSmallBlockGranularitySlots - 1] of TRes;

procedure QuickSortRes(var Res: TResArray; L, R, Level: PtrInt);
var
  I, J, P: PtrInt;
  pivot: PtrUInt;
  tmp: TRes;
begin
  if L < R then
    repeat
      I := L;
      J := R;
      P := (L + R) shr 1;
      repeat
        pivot := Res[P, Level]; // Level is 0..2
        while Res[I, Level] > pivot do
          inc(I);
        while Res[J, Level] < pivot do
          dec(J);
        if I <= J then
        begin
          tmp := Res[J];
          Res[J] := Res[I];
          Res[I] := tmp;
          if P = I then
            P := J
          else if P = J then
            P := I;
          inc(I);
          dec(J);
        end;
      until I > J;
      if J - L < R - I then
      begin
        // use recursion only for smaller range
        if L < J then
          QuickSortRes(Res, L, J, Level);
        L := I;
      end
      else
      begin
        if I < R then
          QuickSortRes(Res, I, R, Level);
        R := J;
      end;
    until L >= R;
end;

// The two aligned adjacent counters fit one native load. Reading them
// separately while another core allocates and frees could report 2^32
// live blocks instead of zero. Their difference is modulo 2^32.
function LiveSmallBlocks(P: PSmallBlockType): cardinal; inline;
var
  Counts: QWord;
  Pending: cardinal;
begin
  Counts := PQWord(@P^.GetmemCount)^;
  result := cardinal(Counts - (Counts shr 32));
  Pending := P^.LastFreeCount;
  if Pending < result then
    dec(result, Pending)
  else
    result := 0;
end;

procedure SetSmallBlockStatus(var res: TResArray; out small, tiny: cardinal);
var
  i, a: integer;
  p: PSmallBlockType;
  d: ^TSmallBlockStatus;
begin
  small := 0;
  tiny := 0;
  d := @res;
  p := @SmallBlockInfo;
  // gather TSmallBlockInfo.Small[] info
  for i := 1 to NumSmallBlockTypes do
  begin
    inc(small, ord(p^.GetmemCount <> 0));
    d^.Total := p^.GetmemCount;
    d^.Current := LiveSmallBlocks(p);
    d^.BlockSize := p^.BlockSize;
    inc(d);
    inc(p);
  end;
  // gather TSmallBlockInfo.Tiny[] info
  for a := 1 to NumTinyBlockArenas do
  begin
    d := @res; // aggregate counters
    for i := 1 to NumTinyBlockTypes do
    begin
      inc(tiny, ord(p^.GetmemCount <> 0));
      inc(d^.Total, p^.GetmemCount);
      inc(d^.Current, LiveSmallBlocks(p));
      inc(d);
      inc(p);
    end;
  end;
  assert(p = @SmallBlockInfo.GetmemLookup);
end;

function SortSmallBlockStatus(var res: TResArray; maxcount, orderby: PtrInt;
  count, bytes: PPtrUInt): PtrInt;
var
  i: PtrInt;
begin
  QuickSortRes(res, 0, NumSmallBlockTypes - 1, orderby);
  if count <> nil then
  begin
    count^ := 0;
    for i := 0 to NumSmallBlockTypes - 1 do
      inc(count^, res[i, orderby]);
  end;
  if bytes <> nil then
  begin
    bytes^ := 0;
    for i := 0 to NumSmallBlockTypes - 1 do
      inc(bytes^, res[i, orderby] * res[i, ord(obBlockSize)]);
  end;
  result := maxcount;
  if result > NumSmallBlockTypes then
    result := NumSmallBlockTypes;
  while (result > 0) and
        (res[result - 1, orderby] = 0) do
    dec(result);
end;

function SetSmallBlockContention(var res: TResArray; maxcount: integer): integer;
var
  i: integer;
  siz: cardinal;
  p: PCardinal;
  d: ^TSmallBlockContention;
begin
  result := 0;
  d := @res;
  p := @SmallBlockInfo.GetmemSleepCount;
  siz := 0;
  for i := 1 to length(SmallBlockInfo.GetmemSleepCount) do
  begin
    inc(siz, SmallBlockGranularity);
    if p^ <> 0 then
    begin
      d^.GetmemSleepCount := p^;
      d^.GetmemBlockSize := siz;
      d^.Reserved := 0;
      inc(d);
      inc(result);
    end;
    inc(p);
  end;
  if result = 0 then
    exit;
  QuickSortRes(res, 0, result - 1, 0); // sort by Level=0=GetmemSleepCount
  if result > maxcount then
    result := maxcount;
end;

var // use a pre-allocated buffer to avoid any heap usage during status output
  WrStrBuf: array[0 .. 1023] of AnsiChar; // typically less than 600 bytes
  WrStrPos: PtrInt;
  WrStrOnSameLine: boolean;

procedure W(const txt: ShortString);
var
  p, n: PtrInt;
begin
  n := ord(txt[0]);
  if n = 0 then
    exit;
  p := WrStrPos;
  inc(n, p);
  if n >= high(WrStrBuf) then
    exit; // paranoid
  Move(txt[1], WrStrBuf[p], ord(txt[0]));
  WrStrPos := n;
end;

const
  K_: array[0..4] of string[1] = (
    'P', 'T', 'G', 'M', 'K');

procedure K(const txt: ShortString; i: PtrUInt);
var
  j, n: PtrUInt;
  kk: PShortString;
  tmp: ShortString;
begin
  W(txt);
  kk := nil;
  n := PtrUInt(1) shl 50;
  for j := 0 to high(K_) do
    if i >= n then
    begin
      i := i div n;
      kk := @K_[j];
      break;
    end
    else
      n := n shr 10;
  str(i, tmp);
  W(tmp);
  if kk <> nil then
    W(kk^);
end;

procedure S(const txt: ShortString; i: PtrUInt);
var
  tmp: ShortString;
begin
  W(txt);
  str(i, tmp);
  W(tmp);
end;

procedure LF(const txt: ShortString = '');
begin
  if txt[0] <> #0 then
    W(txt);
  if WrStrOnSameLine then
    W(' ')
  else
    W(#10);
end;

procedure WriteHeapStatusDetail(const arena: TMMStatusArena;
  const name: ShortString);
begin
  K(name, arena.CurrentBytes);
  K('B/', arena.CumulativeBytes);
  W('B ');
  K(' sleep=', arena.SleepCount);
  LF;
end;

function GetHeapStatus(const context: ShortString; smallblockstatuscount,
  smallblockcontentioncount: integer; compilationflags, onsameline: boolean): PAnsiChar;
var
  res: TResArray; // no heap allocation involved
  i, n: PtrInt;
  t, b: PtrUInt;
  small, tiny: cardinal;
begin
  WrStrOnSameLine := onsameline;
  WrStrPos := 0;
  if context[0] <> #0 then
    LF(context);
  if compilationflags then
    LF(' Flags:' + FPCMM_FLAGS);
  with CurrentHeapStatus do
  begin
    K(' Small:  ', SmallBlocks);
    K('/', SmallBlocksSize);
    K('B  classes=', NumSmallBlockClasses);
    S(' arenas=', NumTinyBlockArenas + 1);
    S(' pools=', length(SmallMediumBlockInfo));
    LF;
    WriteHeapStatusDetail(Medium, ' Medium: ');
    WriteHeapStatusDetail(Large,  ' Large:  ');
    if LargeStandbyBytes <> 0 then
    begin
      K(' Large standby: ', LargeStandbyBytes);
      LF('B');
    end;
    if SleepCount <> 0 then
    begin
      K(' Total Sleep: count=', SleepCount);
      LF;
    end;
    if SmallGetmemSleepCount <> 0 then
    begin
      K(' Small GetMem Sleep: count=', SmallGetmemSleepCount);
      LF;
    end;
  end;
  if (smallblockcontentioncount > 0) and
     (CurrentHeapStatus.SmallGetmemSleepCount <> 0) then
  begin
    n := SetSmallBlockContention(res, smallblockcontentioncount);
    for i := 0 to n - 1 do
      with TSmallBlockContention(res[i]) do
      begin
        S(' ', GetmemBlockSize);
        K('=' , GetmemSleepCount);
        if (i and 7 = 7) or
           (i = n - 1) then
          LF;
      end;
  end;
  if smallblockstatuscount > 0 then
  begin
    SetSmallBlockStatus(res, small, tiny);
    n := SortSmallBlockStatus(res, smallblockstatuscount, ord(obTotal), @t, @b) - 1;
    K(' Small Blocks since beginning: ', t);
    K('/', b);
    K('B (as small=', small);
    S('/', NumSmallBlockTypes);
    K(' tiny=', tiny);
    S('/', NumTinyBlockArenas * NumTinyBlockTypes);
    LF(')');
    for i := 0 to n do
      with TSmallBlockStatus(res[i]) do
      begin
        S('  ', BlockSize);
        K('=', Total);
        if (i and 7 = 7) or
           (i = n) then
          LF;
      end;
    n := SortSmallBlockStatus(res, smallblockstatuscount, ord(obCurrent), @t, @b) - 1;
    K(' Small Blocks current: ', t);
    K('/', b);
    LF('B');
    for i := 0 to n do
      with TSmallBlockStatus(res[i]) do
      begin
        S('  ', BlockSize);
        K('=', Current);
        if (i and 7 = 7) or
           (i = n) then
          LF;
      end;
  end;
  LF;
  WrStrBuf[WrStrPos] := #0; // makes PAnsiChar
  result := @WrStrBuf;
end;

procedure WriteHeapStatus(const context: ShortString; smallblockstatuscount,
  smallblockcontentioncount: integer; compilationflags: boolean);
begin
  GetHeapStatus(context,  smallblockstatuscount, smallblockcontentioncount,
    compilationflags, {onsameline=}false);
  WriteFd(StdOutputHandle, @WrStrBuf, WrStrPos); // POSIX
end;

function GetSmallBlockStatus(maxcount: integer; orderby: TSmallBlockOrderBy;
  count, bytes: PPtrUInt; small, tiny: PCardinal): TSmallBlockStatusDynArray;
var
  res: TResArray;
  sm, ti: cardinal;
begin
  assert(SizeOf(TRes) = SizeOf(TSmallBlockStatus));
  result := nil;
  if maxcount <= 0 then
    exit;
  SetSmallBlockStatus(res, sm, ti);
  if small <> nil then
    small^ := sm;
  if tiny <> nil then
    tiny^ := ti;
  maxcount := SortSmallBlockStatus(res, maxcount, ord(orderby), count, bytes);
  if maxcount = 0 then
    exit;
  SetLength(result, maxcount);
  Move(res[0], result[0], maxcount * SizeOf(res[0]));
end;

function GetSmallBlockContention(maxcount: integer): TSmallBlockContentionDynArray;
var
  n: integer;
  res: TResArray;
begin
  result := nil;
  if maxcount <= 0 then
    exit;
  n := SetSmallBlockContention(res, maxcount);
  if n = 0 then
    exit;
  SetLength(result, n);
  Move(res[0], result[0], n * SizeOf(res[0]));
end;

procedure SampleMediumStandby(const Info: TMediumBlockInfo;
  var StandbyBytes: PtrUInt);
begin
  if PtrUInt(Info.Prefetch) > DisabledPrefetch then
    inc(StandbyBytes, MediumBlockPoolSizeMem);
end;

function CurrentHeapStatus: TMMStatus;
var
  i: PtrInt;
  small, standby: PtrUInt;
  p: PSmallBlockType;
begin
  result := HeapStatus;
  small := 0;
  for i := 0 to high(SmallBlockInfo.GetmemSleepCount) do
    inc(small, SmallBlockInfo.GetmemSleepCount[i]);
  result.SmallGetmemSleepCount := small;
  p := @SmallBlockInfo;
  for i := 1 to NumSmallInfoBlock do
  begin
    small := LiveSmallBlocks(p);
    if small <> 0 then
    begin
      inc(result.SmallBlocks, small);
      inc(result.SmallBlocksSize, small * p^.BlockSize);
    end;
    inc(p);
  end;
  standby := 0;
  SampleMediumStandby(MediumBlockInfo, standby);
  for i := 1 to high(MediumBlockInfoExtra) do
    SampleMediumStandby(MediumBlockInfoExtra[i], standby);
  for i := 0 to high(SmallMediumBlockInfo) do
    SampleMediumStandby(SmallMediumBlockInfo[i], standby);
  result.MediumStandbyBytes := standby;
  result.OsHeldBytes := result.Medium.CurrentBytes +
    result.Large.CurrentBytes + standby + result.LargeStandbyBytes;
end;

var
  CompactEvent: PRTLEvent;
  CompactScanLocked: boolean; // excludes explicit heap scans while the worker drains detached free lists

procedure FragmentationLockMedium(var Info: TMediumBlockInfo);
begin
  LockSpin(Info.Locked);
  LockSpin(Info.LastFreeLocked);
  LockSpin(Info.PrefetchLocked);
end;

procedure FragmentationUnlockMedium(var Info: TMediumBlockInfo); inline;
begin
  Unlock(Info.PrefetchLocked);
  Unlock(Info.LastFreeLocked);
  Unlock(Info.Locked);
end;

function MediumPointerBelongsToInfo(P: pointer;
  var Info: TMediumBlockInfo; PoolLimit: PtrUInt): boolean;
var
  pool: PMediumBlockPoolHeader;
  address, count: PtrUInt;
begin
  result := false;
  address := PtrUInt(P);
  count := 0;
  pool := Info.PoolsCircularList.NextMediumBlockPoolHeader;
  while pool <> @Info.PoolsCircularList do
  begin
    inc(count);
    if count > PoolLimit then
      exit;
    if (address >= PtrUInt(pool) + MediumBlockPoolHeaderSize) and
       (address < PtrUInt(pool) + MediumBlockPoolSize) then
    begin
      result := true;
      exit;
    end;
    pool := pool^.NextMediumBlockPoolHeader;
  end;
end;

procedure ScanMediumFragmentation(var Info: TMediumBlockInfo;
  var Status: TMMFragmentationStatus);
var
  pool: PMediumBlockPoolHeader;
  block, limit: PByte;
  blocktype: PSmallBlockType;
  pending: PPointer;
  header, size, offset, smalllive, livemedium, pendingmedium,
  pendingcount, pendinglimit, poolcount, poollimit: PtrUInt;
begin
  if PtrUInt(Info.Prefetch) > DisabledPrefetch then
  begin
    inc(Status.MediumPrefetches);
    inc(Status.MediumStandbyBytes, MediumBlockPoolSizeMem);
  end;
  livemedium := 0;
  poolcount := 0;
  poollimit := HeapStatus.Medium.CurrentBytes div MediumBlockPoolSizeMem + 1;
  pool := Info.PoolsCircularList.NextMediumBlockPoolHeader;
  while pool <> @Info.PoolsCircularList do
  begin
    inc(poolcount);
    if poolcount > poollimit then
    begin
      inc(Status.Errors);
      break;
    end;
    inc(Status.MediumPools);
    inc(Status.MediumReservedBytes, MediumBlockPoolSizeMem);
    limit := PByte(pool) + MediumBlockPoolSize;
    if (Info.SequentialFeedBytesLeft <> 0) and
       (PtrUInt(Info.LastSequentiallyFed) >= PtrUInt(pool)) and
       (PtrUInt(Info.LastSequentiallyFed) <= PtrUInt(limit)) then
    begin
      inc(Status.UnfedBytes, Info.SequentialFeedBytesLeft);
      if Info.SequentialFeedBytesLeft =
          MediumBlockPoolSize - MediumBlockPoolHeaderSize then
        block := nil
      else
        block := Info.LastSequentiallyFed;
    end
    else
      block := PByte(pool) + MediumBlockPoolHeaderSize;
    while block <> nil do
    begin
      header := PPtrUInt(block - BlockHeaderSize)^;
      size := header and DropMediumAndLargeFlagsMask;
      if size = 0 then
        break;
      if (block < PByte(pool) + MediumBlockPoolHeaderSize) or
         (block >= limit) or
         (size < 16) or
         (size > PtrUInt(limit - block)) then
      begin
        inc(Status.Errors);
        break;
      end;
      if header and IsFreeBlockFlag <> 0 then
      begin
        inc(Status.FreeMediumBytes, size);
        if size > Status.LargestFreeMediumBlock then
          Status.LargestFreeMediumBlock := size;
      end
      else if header and IsSmallBlockPoolInUseFlag <> 0 then
      begin
        inc(Status.SmallPoolBytes, size);
        if PSmallBlockPoolHeader(block)^.BlocksInUse = 0 then
          inc(Status.EmptySmallPoolBytes, size)
        else
        begin
          blocktype := PSmallBlockPoolHeader(block)^.BlockType;
          offset := PtrUInt(blocktype) - PtrUInt(@SmallBlockInfo);
          if (offset >= NumSmallInfoBlock * SizeOf(TSmallBlockType)) or
             (offset and (SizeOf(TSmallBlockType) - 1) <> 0) or
             (blocktype^.BlockSize = 0) then
          begin
            inc(Status.Errors);
            break;
          end;
          smalllive := PtrUInt(PSmallBlockPoolHeader(block)^.BlocksInUse) *
            blocktype^.BlockSize;
          if smalllive > size then
          begin
            inc(Status.Errors);
            break;
          end;
          inc(Status.LiveSmallBytes, smalllive);
        end;
      end
      else
        inc(livemedium, size);
      inc(block, size);
    end;
    pool := pool^.NextMediumBlockPoolHeader;
  end;
  pendingmedium := 0;
  pendingcount := 0;
  pendinglimit := poolcount * (MediumBlockPoolSizeMem div MinimumMediumBlockSize + 1);
  pending := Info.LastFree;
  while pending <> nil do
  begin
    inc(pendingcount);
    if (pendingcount > pendinglimit) or
       not MediumPointerBelongsToInfo(pending, Info, poollimit) then
    begin
      inc(Status.Errors);
      break;
    end;
    header := PPtrUInt(PByte(pending) - BlockHeaderSize)^;
    if header and IsSmallBlockPoolInUseFlag = 0 then
      inc(pendingmedium, header and DropMediumAndLargeFlagsMask);
    pending := pending^;
  end;
  inc(Status.DeferredFreeBytes, pendingmedium);
  if pendingmedium <= livemedium then
    dec(livemedium, pendingmedium)
  else
  begin
    livemedium := 0;
    inc(Status.Errors);
  end;
  inc(Status.LiveMediumBytes, livemedium);
end;

function CurrentHeapFragmentationStatus: TMMFragmentationStatus;
var
  i: PtrInt;
  p: PSmallBlockType;
  pending: PtrUInt;
  guardSweep: boolean;
begin
  guardSweep := CompactEvent <> nil;
  if guardSweep then LockSpin(CompactScanLocked);
  FillChar(result, SizeOf(result), 0);
  p := @SmallBlockInfo;
  for i := 1 to NumSmallInfoBlock do
  begin
    LockSpin(p^.Locked);
    LockSpin(p^.LastFreeLocked);
    inc(p);
  end;
  FragmentationLockMedium(MediumBlockInfo);
  for i := 1 to high(MediumBlockInfoExtra) do
    FragmentationLockMedium(MediumBlockInfoExtra[i]);
  for i := 0 to high(SmallMediumBlockInfo) do
    FragmentationLockMedium(SmallMediumBlockInfo[i]);
  LockLargeBlocks;
  try
    ScanMediumFragmentation(MediumBlockInfo, result);
    for i := 1 to high(MediumBlockInfoExtra) do
      ScanMediumFragmentation(MediumBlockInfoExtra[i], result);
    for i := 0 to high(SmallMediumBlockInfo) do
      ScanMediumFragmentation(SmallMediumBlockInfo[i], result);
    p := @SmallBlockInfo;
    pending := 0;
    for i := 1 to NumSmallInfoBlock do
    begin
      inc(pending, PtrUInt(p^.LastFreeCount) * p^.BlockSize);
      inc(p);
    end;
    inc(result.DeferredFreeBytes, pending);
    if pending <= result.LiveSmallBytes then
      dec(result.LiveSmallBytes, pending)
    else
    begin
      result.LiveSmallBytes := 0;
      inc(result.Errors);
    end;
    result.LiveLargeBytes := HeapStatus.Large.CurrentBytes;
    result.LargeReservedBytes := result.LiveLargeBytes + HeapStatus.LargeStandbyBytes;
  finally
    Unlock(LargeBlocksLocked);
    for i := high(SmallMediumBlockInfo) downto 0 do
      FragmentationUnlockMedium(SmallMediumBlockInfo[i]);
    for i := high(MediumBlockInfoExtra) downto 1 do
      FragmentationUnlockMedium(MediumBlockInfoExtra[i]);
    FragmentationUnlockMedium(MediumBlockInfo);
    p := PSmallBlockType(PByte(@SmallBlockInfo) +
      (NumSmallInfoBlock - 1) * SizeOf(TSmallBlockType));
    for i := NumSmallInfoBlock downto 1 do
    begin
      Unlock(p^.LastFreeLocked);
      Unlock(p^.Locked);
      dec(p);
    end;
    if guardSweep then Unlock(CompactScanLocked);
  end;
end;

{ ********* Initialization and Finalization }
procedure InitializeMediumPool(var Info: TMediumBlockInfo);
var
  i: PtrInt;
  medium: PMediumFreeBlock;
begin
  Info.PoolsCircularList.PreviousMediumBlockPoolHeader := @Info.PoolsCircularList;
  Info.PoolsCircularList.NextMediumBlockPoolHeader := @Info.PoolsCircularList;
  for i := 0 to MediumBlockBinCount - 1 do
  begin
    medium := @Info.Bins[i];
    medium.PreviousFreeBlock := medium;
    medium.NextFreeBlock := medium;
  end;
  Info.Prefetch := OsAllocMedium(MediumBlockPoolSizeMem);
end;

procedure ConfigureSmallPool(Small: PSmallBlockType; Size, MinBlocks, TargetBlocks, LowerLimit, UpperLimit: PtrInt); inline;
var
  min, poolsize, num, perpool: PtrInt;
begin
  min := ((size * MinBlocks +
     (SmallBlockPoolHeaderSize + MediumBlockGranularity - 1 - MediumBlockSizeOffset))
     and -MediumBlockGranularity) + MediumBlockSizeOffset;
  if min < MinimumMediumBlockSize then
    min := MinimumMediumBlockSize;
  num := (min + (- MinimumMediumBlockSize +
    MediumBlockBinsPerGroup * MediumBlockGranularity div 2)) div
    (MediumBlockBinsPerGroup * MediumBlockGranularity);
  if num > 7 then
    num := 7;
  small^.MinimumBlockPoolSize := MinimumMediumBlockSize +
    num * (MediumBlockBinsPerGroup * MediumBlockGranularity);
  poolsize := ((size * TargetBlocks +
    (SmallBlockPoolHeaderSize + MediumBlockGranularity - 1 - MediumBlockSizeOffset))
    and -MediumBlockGranularity) + MediumBlockSizeOffset;
  if poolsize < LowerLimit then
    poolsize := LowerLimit;
  if poolsize > UpperLimit then
    poolsize := UpperLimit;
  perpool := (poolsize - SmallBlockPoolHeaderSize) div size;
  small^.OptimalBlockPoolSize := ((perpool * size +
     (SmallBlockPoolHeaderSize + MediumBlockGranularity - 1 - MediumBlockSizeOffset))
      and -MediumBlockGranularity) + MediumBlockSizeOffset;
end;

procedure InitializeMemoryManager;
var
  small: PSmallBlockType;
  a, i, num, size, start, next: PtrInt;
begin
  MediumBlockInfoLookup[0] := @MediumBlockInfo;
  for i := 1 to high(MediumBlockInfoLookup) do
    MediumBlockInfoLookup[i] := @MediumBlockInfoExtra[i];
  InitializeMediumPool(MediumBlockInfo);
  for i := 1 to high(MediumBlockInfoExtra) do
    InitializeMediumPool(MediumBlockInfoExtra[i]);
  for i := 0 to high(SmallMediumBlockInfo) do
    InitializeMediumPool(SmallMediumBlockInfo[i]);
  PageMask := getpagesize - 1;
  small := @SmallBlockInfo;
  assert(SizeOf(small^) = 1 shl SmallBlockTypePO2);  // exactly 64 bytes
  assert(NumSmallBlockTypeSlots = NumTinyBlockTypes); // 64 slots = 4096B
  assert(NumSmallBlockTypes = NumSmallBlockTypeSlots);
  assert(NumSmallBlockClasses = 44);
  assert(length(SmallBlockInfo.GetmemSleepCount) =
    length(SmallBlockInfo.GetmemLookup));
  for a := 0 to NumTinyBlockArenas do
    for i := 0 to NumSmallBlockTypes - 1 do
    begin
      if i < NumSmallBlockClasses then
        size := SmallBlockSizes[i]
      else
        size := MaximumSmallBlockSize;
      assert(size and 15 = 0);
      small^.BlockSize := size;
      small^.PreviousPartiallyFreePool := pointer(small);
      small^.NextPartiallyFreePool := pointer(small);
      small^.MaxSequentialFeedBlockAddress := pointer(0);
      small^.NextSequentialFeedBlockAddress := pointer(1);
      ConfigureSmallPool(small, size, MinimumSmallBlocksPerPool, TargetSmallBlocksPerPool,
        OptimalSmallBlockPoolSizeLowerLimit, OptimalSmallBlockPoolSizeUpperLimit);
      inc(small);
    end;
  assert(small = @SmallBlockInfo.GetmemLookup);
  assert(PtrUInt(small) - PtrUInt(@SmallBlockInfo) = SmallLookupPages shl 12);
  start := 0;
  with SmallBlockInfo do
    for i := 0 to NumSmallBlockClasses - 1 do
    begin
      next := PtrUInt(SmallBlockSizes[i]) div SmallBlockGranularity;
      while start < next do
      begin
        GetmemLookup[start] := i;
        inc(start);
      end;
    end;
  num := 0;
  for i := 0 to high(SmallBlockInfo.SmallMediumBlockInfo) do
  begin
    SmallBlockInfo.SmallMediumBlockInfo[i] := @SmallMediumBlockInfo[num];
    if num = high(SmallMediumBlockInfo) then
      num := 0
    else if i = NumSmallBlockTypes - 1 then
      dec(num) // last Small[] slot is unused: skip for better distribution
    else
      inc(num);
  end;
  LargeBlocksCircularList.PreviousLargeBlockHeader := @LargeBlocksCircularList;
  LargeBlocksCircularList.NextLargeBlockHeader := @LargeBlocksCircularList;
end;

{$I-} // no console output error check in write/writeln below

{$ifdef FPCMM_REPORTMEMORYLEAKS}

var
  MemoryLeakReported: boolean;

procedure StartReport;
begin
  if MemoryLeakReported then
    exit;
  writeln(#27'[1;31m');
  WriteHeapStatus('WARNING! THIS PROGRAM LEAKS MEMORY!'#13#10'Memory Status:');
  writeln('Leaks Identified:'#27'[1;37m');
  MemoryLeakReported := true;
end;

procedure MediumMemoryLeakReport(
  var Info: TMediumBlockInfo; p: PMediumBlockPoolHeader);
var
  block: PByte;
  header, size: PtrUInt;
begin
  if (Info.SequentialFeedBytesLeft = 0) or
     (PtrUInt(Info.LastSequentiallyFed) < PtrUInt(p)) or
     (PtrUInt(Info.LastSequentiallyFed) > PtrUInt(p) + MediumBlockPoolSize) then
    block := Pointer(PByte(p) + MediumBlockPoolHeaderSize)
  else if Info.SequentialFeedBytesLeft <>
            MediumBlockPoolSize - MediumBlockPoolHeaderSize then
      block := Info.LastSequentiallyFed
    else
      exit;
  repeat
    header := PPtrUInt(block - BlockHeaderSize)^;
    size := header and DropMediumAndLargeFlagsMask;
    if size = 0 then
      exit;
    if header and (IsFreeBlockFlag or IsSmallBlockPoolInUseFlag) = 0 then
    begin
      StartReport;
      writeln(' medium block leak of ', size, ' bytes');
    end;
    inc(block, size);
  until false;
end;

{$endif FPCMM_REPORTMEMORYLEAKS}

procedure FreeMediumPool(var Info: TMediumBlockInfo);
var
  medium, nextmedium: PMediumBlockPoolHeader;
  {$ifdef FPCMM_REPORTMEMORYLEAKS}
  list, next: PPointer;
  {$endif FPCMM_REPORTMEMORYLEAKS}
begin
  // Both user blocks and retired small pools may still be queued.
  // Exclude them from the census before releasing the complete mappings.
  {$ifdef FPCMM_REPORTMEMORYLEAKS}
  list := Info.LastFree;
  while list <> nil do
  begin
    next := list^;
    PPtrUInt(PByte(list) - BlockHeaderSize)^ :=
      PPtrUInt(PByte(list) - BlockHeaderSize)^ or IsFreeBlockFlag;
    list := next;
  end;
  {$endif FPCMM_REPORTMEMORYLEAKS}
  medium := Info.PoolsCircularList.NextMediumBlockPoolHeader;
  while medium <> @Info.PoolsCircularList do
  begin
    {$ifdef FPCMM_REPORTMEMORYLEAKS}
    MediumMemoryLeakReport(Info, medium);
    {$endif FPCMM_REPORTMEMORYLEAKS}
    nextmedium := medium.NextMediumBlockPoolHeader;
    OsUnmap(medium, MediumBlockPoolSizeMem);
    medium := nextmedium;
  end;
  if PtrUInt(Info.Prefetch) > DisabledPrefetch then
    OsUnmap(Info.Prefetch, MediumBlockPoolSizeMem);
end;

{$if defined(FPCMM_SMALLLASTFREE_TEST) or defined(FPCMM_MEDIUMLASTFREE_TEST)}
procedure SetTestLock(var Flag: boolean; Value: boolean); nostackframe; assembler;
asm
  stlrb w1, [x0]
end;
{$endif}

{$ifdef FPCMM_SMALLLASTFREE_TEST}
procedure Fpcx64mmTestLockSmallBlockType(P: pointer; Locked: boolean);
var
  pool: PSmallBlockPoolHeader;
begin
  pool := PSmallBlockPoolHeader(
    PPtrUInt(PByte(P) - BlockHeaderSize)^ and DropSmallFlagsMask);
  SetTestLock(pool^.BlockType^.Locked, Locked);
end;

procedure Fpcx64mmTestLockSmallRequestClasses(Size: PtrUInt;
  ClassCount: cardinal; Locked: boolean);
var
  arena, classindex, offset: cardinal;
  blocktype: PSmallBlockType;
begin
  if (ClassCount = 0) or
     (Size > MaximumSmallBlockSize - BlockHeaderSize) then
    exit;
  classindex := SmallBlockInfo.GetmemLookup[
    (Size + BlockHeaderSize - 1) div SmallBlockGranularity];
  if classindex + ClassCount > NumSmallBlockTypes then
    ClassCount := NumSmallBlockTypes - classindex;
  for arena := 0 to NumTinyBlockArenas do
  begin
    blocktype := pointer(PByte(@SmallBlockInfo) +
      (arena * NumSmallBlockTypes + classindex) * SizeOf(TSmallBlockType));
    for offset := 0 to ClassCount - 1 do
    begin
      SetTestLock(blocktype^.Locked, Locked);
      inc(blocktype);
    end;
  end;
end;

function Fpcx64mmTestSmallGetmemSleepCount: cardinal;
var
  i: cardinal;
begin
  result := 0;
  for i := 0 to high(SmallBlockInfo.GetmemSleepCount) do
    inc(result, SmallBlockInfo.GetmemSleepCount[i]);
end;

function Fpcx64mmTestSmallLastFreeCount(P: pointer): cardinal;
var
  pool: PSmallBlockPoolHeader;
begin
  pool := PSmallBlockPoolHeader(
    PPtrUInt(PByte(P) - BlockHeaderSize)^ and DropSmallFlagsMask);
  result := pool^.BlockType^.LastFreeCount;
end;

procedure Fpcx64mmTestCorruptSmallLastFreeHead(P: pointer);
var
  blocktype: PSmallBlockType;
  index: PtrUInt;
begin
  blocktype := PSmallBlockPoolHeader(
    PPtrUInt(PByte(P) - BlockHeaderSize)^ and DropSmallFlagsMask)^.BlockType;
  index := (PtrUInt(blocktype) - PtrUInt(@SmallBlockInfo)) div
    SizeOf(TSmallBlockType);
  SmallBlockInfo.SmallLastFree[index] := Pointer(1);
end;
{$endif FPCMM_SMALLLASTFREE_TEST}

{$ifdef FPCMM_SMALLPOOL_REUSE_TEST}
function Fpcx64mmTestSmallBlockType(P: pointer): pointer;
begin
  result := PSmallBlockPoolHeader(
    PPtrUInt(PByte(P) - BlockHeaderSize)^ and DropSmallFlagsMask)^.BlockType;
end;

function Fpcx64mmTestSmallEmptyPoolReuseScore(BlockType: pointer): cardinal;
begin
  result := PSmallBlockType(BlockType)^.EmptyPoolReuseScore;
end;

function Fpcx64mmTestSmallRetainedPool(BlockType: pointer): pointer;
begin
  if PSmallBlockType(BlockType)^.MaxSequentialFeedBlockAddress <> nil then
    result := PSmallBlockType(BlockType)^.CurrentSequentialFeedPool
  else
    result := nil;
end;

function Fpcx64mmTestSmallMediumArenaCount: integer;
begin
  result := length(SmallMediumBlockInfo);
end;

function Fpcx64mmTestSmallMediumArenaForSlot(Slot: integer): pointer;
begin
  if (Slot < 0) or (Slot >= NumSmallInfoBlock) then
    exit(nil);
  result := SmallBlockInfo.SmallMediumBlockInfo[Slot];
end;
{$endif FPCMM_SMALLPOOL_REUSE_TEST}

{$ifdef FPCMM_MEDIUMLASTFREE_TEST}
function TestMediumInfo(P: pointer): PMediumBlockInfo;
begin
  result := pointer(PMediumBlockPoolHeader(
    PtrUInt(P) and not MediumBlockAlignmentMask)^.Reserved1);
end;

procedure Fpcx64mmTestLockMedium(P: pointer; Locked: boolean);
begin
  SetTestLock(TestMediumInfo(P)^.Locked, Locked);
end;

function Fpcx64mmTestMediumLastFree(P: pointer): pointer;
begin
  result := TestMediumInfo(P)^.LastFree;
end;

procedure Fpcx64mmTestCorruptMediumLastFree(P: pointer);
begin
  TestMediumInfo(P)^.LastFree := Pointer(1);
end;

function Fpcx64mmTestSmallPool(P: pointer): pointer;
begin
  result := pointer(PPtrUInt(PByte(P) - BlockHeaderSize)^ and
    DropSmallFlagsMask);
end;

function Fpcx64mmTestSmallMediumInfo(P: pointer): pointer;
var
  blocktype: PSmallBlockType;
  index: PtrUInt;
begin
  blocktype := PSmallBlockPoolHeader(Fpcx64mmTestSmallPool(P))^.BlockType;
  index := (PtrUInt(blocktype) - PtrUInt(@SmallBlockInfo)) shr
    SmallBlockTypePO2;
  result := SmallBlockInfo.SmallMediumBlockInfo[index];
end;

procedure Fpcx64mmTestLockMediumInfo(Info: pointer; Locked: boolean);
begin
  SetTestLock(PMediumBlockInfo(Info)^.Locked, Locked);
end;

function Fpcx64mmTestMediumInfoLastFree(Info: pointer): pointer;
begin
  result := PMediumBlockInfo(Info)^.LastFree;
end;

function Fpcx64mmTestBlockFlags(P: pointer): PtrUInt;
begin
  result := PPtrUInt(PByte(P) - BlockHeaderSize)^ and
    ExtractMediumAndLargeFlagsMask;
end;
{$endif FPCMM_MEDIUMLASTFREE_TEST}

procedure FreeAllMemory;
var
  large, nextlarge: PLargeBlockHeader;
  p: PSmallBlockType;
  i, size: PtrUInt;
  list, next: PPointer;
  {$ifdef FPCMM_REPORTMEMORYLEAKS}
  leak, leaks: PtrUInt;
  {$endif FPCMM_REPORTMEMORYLEAKS}
begin
  {$ifdef FPCMM_REPORTMEMORYLEAKS}
  leaks := 0;
  writeln('FPCMM_REPORTMEMORYLEAKS_BEGIN');
  {$endif FPCMM_REPORTMEMORYLEAKS}
  p := @SmallBlockInfo;
  for i := 0 to high(SmallBlockInfo.SmallLastFree) do
  begin
    list := SmallBlockInfo.SmallLastFree[i];
    SmallBlockInfo.SmallLastFree[i] := nil;
    p^.LastFreeCount := 0;
    while list <> nil do
    begin
      next := list^;
      _FreeMem(list); // not a leak, just an unexpected context
      list := next;
    end;
    inc(p);
  end;
  {$ifdef FPCMM_REPORTMEMORYLEAKS}
  p := @SmallBlockInfo;
  for i := 1 to NumSmallInfoBlock do
  begin
    leak := cardinal(p^.GetmemCount - p^.FreememCount);
    if leak <> 0 then
    begin
      StartReport;
      inc(leaks, leak);
      writeln(' small block leak x', leak, ' of size=', p^.BlockSize,
        '  (GetMem=', p^.GetmemCount, ' FreeMem=', p^.FreememCount, ')');
    end;
    inc(p);
  end;
  if leaks <> 0 then
    writeln(' Total small block leaks = ', leaks);
  {$endif FPCMM_REPORTMEMORYLEAKS}
  for i := 0 to high(SmallMediumBlockInfo) do
    FreeMediumPool(SmallMediumBlockInfo[i]);
  for i := 1 to high(MediumBlockInfoExtra) do
    FreeMediumPool(MediumBlockInfoExtra[i]);
  FreeMediumPool(MediumBlockInfo);
  DropLargeStandby(true);
  large := LargeBlocksCircularList.NextLargeBlockHeader;
  while large <> @LargeBlocksCircularList do
  begin
    size := large.BlockSizeAndFlags and DropMediumAndLargeFlagsMask;
    {$ifdef FPCMM_REPORTMEMORYLEAKS}
    StartReport;
    writeln(' large block leak of ', size, ' bytes');
    {$endif FPCMM_REPORTMEMORYLEAKS}
    nextlarge := large.NextLargeBlockHeader;
    OsUnmap(large, size);
    large := nextlarge;
  end;
  {$ifdef FPCMM_REPORTMEMORYLEAKS}
  writeln('FPCMM_REPORTMEMORYLEAKS_DONE');
  {$endif FPCMM_REPORTMEMORYLEAKS}
end;

{$I+}

const
  NewMM: TMemoryManager = (
    NeedLock:         false;
    {$ifdef FPCX64MM_DIAGNOSTIC_ACTIVE}
    GetMem:           @DebugGetMem;
    FreeMem:          @DebugFreeMem;
    FreememSize:      @DebugFreeMemSize;
    AllocMem:         @DebugAllocMem;
    ReallocMem:       @DebugReallocMem;
    MemSize:          @DebugMemSize;
    {$else}
    GetMem:           @_Getmem;
    FreeMem:          @_FreeMem;
    FreememSize:      @_FreememSize;
    AllocMem:         @_AllocMem;
    ReallocMem:       @_ReAllocMem;
    MemSize:          @_MemSize;
    {$endif FPCX64MM_DIAGNOSTIC_ACTIVE}
    InitThread:       nil;
    DoneThread:       nil;
    RelocateHeap:     nil;
    GetHeapStatus:    @_GetHeapStatus;
    GetFPCHeapStatus: @_GetFPCHeapStatus);

var
  OldMM: TMemoryManager;

const
  CompactSweepMs = 8000;
var
  CompactThread: TThreadID;
  CompactStopping: LongInt;

procedure CompactDiscard(First, Limit: PtrUInt); inline;
begin
  First := (First + PageMask) and not PtrUInt(PageMask);
  Limit := Limit and not PtrUInt(PageMask);
  if First >= Limit then exit;
  madvise(pointer(First), Limit - First, MADV_FREE);
end;

// Detached nodes still count as physically in use. Read each next pointer
// before handing the block to the ordinary physical free routine. Both user
// medium blocks and retired small pools go through the medium entry directly.
procedure CompactDrain(Node: PPointer; Medium: boolean);
var
  Next: PPointer;
begin
  while Node <> nil do
  begin
    Next := Node^;
    if Medium then
      FreeMediumBlock(Node)
    else
      _FreeMem(Node);
    Node := Next;
  end;
end;

procedure CompactSmall(Small: PSmallBlockType; Slot: integer);
var
  Pool, Next: PSmallBlockPoolHeader;
  Pending: PPointer;
begin
  // Unused slots need no lock. If one becomes active now, the next pass sees it.
  if (Small^.NextPartiallyFreePool = pointer(Small)) and
     (Small^.MaxSequentialFeedBlockAddress = nil) and (Small^.LastFreeCount = 0) then exit;
  if not TryLock(Small^.Locked) then exit;
  Pending := nil;
  if (Small^.LastFreeCount <> 0) and TryLock(Small^.LastFreeLocked) then
  begin
    Pending := SmallBlockInfo.SmallLastFree[Slot];
    SmallBlockInfo.SmallLastFree[Slot] := nil;
    Small^.LastFreeCount := 0;
    Unlock(Small^.LastFreeLocked);
  end;
  Pool := Small^.NextPartiallyFreePool;
  while Pool <> pointer(Small) do
  begin
    Next := Pool^.NextPartiallyFreePool;
    if Pool^.BlocksInUse = 0 then
    begin
      Unlink(Pool);
      if Pool = Small^.CurrentSequentialFeedPool then
      begin
        Small^.MaxSequentialFeedBlockAddress := nil;
        Small^.NextSequentialFeedBlockAddress := pointer(1);
        Small^.CurrentSequentialFeedPool := nil;
      end;
      FreeMediumBlock(Pool);
    end;
    Pool := Next;
  end;
  if (Small^.MaxSequentialFeedBlockAddress <> nil) and
     (Small^.NextSequentialFeedBlockAddress <= Small^.MaxSequentialFeedBlockAddress) then
    CompactDiscard(PtrUInt(Small^.NextSequentialFeedBlockAddress),
      PtrUInt(Small^.MaxSequentialFeedBlockAddress) + Small^.BlockSize - BlockHeaderSize);
  Unlock(Small^.Locked);
  CompactDrain(Pending, false);
end;

procedure CompactMedium(var Info: TMediumBlockInfo);
var
  Pool, Empty: PMediumBlockPoolHeader;
  Node, Bin: PMediumFreeBlock;
  Pending: PPointer;
  Group, Index: integer;
  Bits, Groups: cardinal;
  Fed, Limit, Size: PtrUInt;
begin
  if Info.PoolsCircularList.NextMediumBlockPoolHeader = @Info.PoolsCircularList then exit;
  if not TryLock(Info.Locked) then exit;
  Pending := nil;
  if (Info.LastFree <> nil) and TryLock(Info.LastFreeLocked) then
  begin
    Pending := Info.LastFree;
    Info.LastFree := nil;
    Unlock(Info.LastFreeLocked);
  end;
  Empty := nil;
  if Info.SequentialFeedBytesLeft <> 0 then
  begin
    Fed := PtrUInt(Info.LastSequentiallyFed);
    Pool := pointer(Fed and not PtrUInt(MediumBlockAlignmentMask));
    Limit := PtrUInt(Pool) + MediumBlockPoolSize;
    if Fed = Limit then
      Empty := Pool
    else
    begin
      // A single coalesced free block up to the end marker makes the
      // entire feed pool releasable, including its never-issued prefix.
      Size := PPtrUInt(Fed - BlockHeaderSize)^;
      if (Size and IsFreeBlockFlag <> 0) and
         (Size and DropMediumAndLargeFlagsMask = Limit - Fed) then
      begin
        if Limit - Fed >= MinimumMediumBlockSize then
          Unbin(Info, pointer(Fed));
        Empty := Pool;
      end;
    end;
    if Empty <> nil then
    begin
      Empty^.PreviousMediumBlockPoolHeader^.NextMediumBlockPoolHeader := Empty^.NextMediumBlockPoolHeader;
      Empty^.NextMediumBlockPoolHeader^.PreviousMediumBlockPoolHeader := Empty^.PreviousMediumBlockPoolHeader;
      Info.SequentialFeedBytesLeft := 0;
      Info.LastSequentiallyFed := nil;
    end
    else
      CompactDiscard(PtrUInt(Pool) + MediumBlockPoolHeaderSize, Fed - BlockHeaderSize);
  end;
  Groups := Info.BinGroupBitmap;
  while Groups <> 0 do
  begin
    Group := BsfDWord(Groups);
    Groups := Groups and (Groups - 1);
    Bits := Info.BinBitmaps[Group];
    while Bits <> 0 do
    begin
      Index := Group * MediumBlockBinsPerGroup + BsfDWord(Bits);
      Bits := Bits and (Bits - 1);
      Bin := @Info.Bins[Index];
      Node := Bin^.NextFreeBlock;
      while Node <> Bin do
      begin
        Size := PPtrUInt(PtrUInt(Node) - BlockHeaderSize)^ and DropMediumAndLargeFlagsMask;
        // Keep list links, trailing size and the following block's header.
        CompactDiscard(PtrUInt(Node) + SizeOf(Node^), PtrUInt(Node) + Size - 2 * BlockHeaderSize);
        Node := Node^.NextFreeBlock;
      end;
    end;
  end;
  Unlock(Info.Locked);
  if Empty <> nil then
    FreeMedium(Empty, Info);
  CompactDrain(Pending, true);
end;

procedure CompactSweep;
var
  I: integer;
  Small: PSmallBlockType;
begin
  Small := @SmallBlockInfo;
  for I := 0 to NumSmallInfoBlock - 1 do
  begin
    CompactSmall(Small, I);
    inc(Small);
  end;
  CompactMedium(MediumBlockInfo);
  for I := 1 to high(MediumBlockInfoExtra) do
    CompactMedium(MediumBlockInfoExtra[I]);
  for I := 0 to high(SmallMediumBlockInfo) do
    CompactMedium(SmallMediumBlockInfo[I]);
end;

procedure StopCompactWorker; inline;
begin
  if CompactThread = nil then exit;
  InterlockedExchange(CompactStopping, 1);
  RTLEventSetEvent(CompactEvent);
  WaitForThreadTerminate(CompactThread, 0);
  CloseThread(CompactThread);
  RTLEventDestroy(CompactEvent);
  CompactEvent := nil;
  CompactThread := nil;
end;

procedure CompactDisablePrefetch(var Info: TMediumBlockInfo);
var
  Old: pointer;
begin
  LockSpin(Info.Locked);
  LockSpin(Info.PrefetchLocked);
  Old := Info.Prefetch;
  Info.Prefetch := pointer(DisabledPrefetch);
  Unlock(Info.PrefetchLocked);
  Unlock(Info.Locked);
  if Old <> nil then
    OsUnmap(Old, MediumBlockPoolSizeMem);
end;

procedure CompactConfigureSmall;
var
  Slot: integer;
  Small: PSmallBlockType;
begin
  Small := @SmallBlockInfo;
  for Slot := 0 to NumSmallInfoBlock - 1 do
  begin
    LockSpin(Small^.Locked);
    ConfigureSmallPool(Small, Small^.BlockSize, 6, 24, 8 * 1024, 32 * 1024);
    Unlock(Small^.Locked);
    inc(Small);
  end;
end;

function CompactWorker(Ready: pointer): PtrInt;
var
  I: integer;
begin
  DropLargeStandby(true);
  CompactConfigureSmall;
  CompactDisablePrefetch(MediumBlockInfo);
  for I := 1 to high(MediumBlockInfoExtra) do
    CompactDisablePrefetch(MediumBlockInfoExtra[I]);
  for I := 0 to high(SmallMediumBlockInfo) do
    CompactDisablePrefetch(SmallMediumBlockInfo[I]);
  RTLEventSetEvent(Ready);
  while InterlockedExchangeAdd(CompactStopping, 0) = 0 do
  begin
    // A busy diagnostic reader takes precedence; revisit the arenas next interval.
    if TryLock(CompactScanLocked) then
      try
        CompactSweep;
      finally
        Unlock(CompactScanLocked);
      end;
    RTLEventWaitFor(CompactEvent, CompactSweepMs);
  end;
  result := 0;
end;

function Compact: boolean;
var
  Ready: PRTLEvent;
  Tid: TThreadID;
begin
  if IsLibrary then exit(false);
  if CompactThread <> nil then exit(true);
  CompactEvent := RTLEventCreate;
  if CompactEvent = nil then exit(false);
  try
    Ready := RTLEventCreate;
    if Ready = nil then exit(false);
    try
      CompactThread := BeginThread(@CompactWorker, Ready, Tid, 256 * 1024);
      result := CompactThread <> nil;
      if result then
        RTLEventWaitFor(Ready);
    finally
      RTLEventDestroy(Ready);
    end;
  finally
    if CompactThread = nil then
    begin
      RTLEventDestroy(CompactEvent);
      CompactEvent := nil;
    end;
  end;
end;

{$ifdef FPCX64MM_DIAGNOSTIC_ACTIVE}
procedure Fpcx64mmDebugVerifyHeap;
begin
  if CompactEvent <> nil then
  begin
    LockSpin(CompactScanLocked);
    try
      DiagVerifyHeap;
    finally
      Unlock(CompactScanLocked);
    end;
    exit;
  end;
  DiagVerifyHeap;
end;
{$endif}

procedure FinalizeInstalledMemoryManager;
begin
  {$ifdef FPCX64MM_DIAGNOSTIC_ACTIVE}
  Fpcx64mmDebugVerifyHeap;
  DiagReportLeaks;
  {$endif FPCX64MM_DIAGNOSTIC_ACTIVE}
  SetMemoryManager(OldMM);
  FreeAllMemory;
  {$if defined(FPCX64MM_DIAGNOSTIC_ACTIVE) or
      defined(FPCMM_REPORTMEMORYLEAKS)}
  Flush(Output);
  {$endif}
end;

initialization
  InitializeMemoryManager;
  OldMM := Default(TMemoryManager);
  GetMemoryManager(OldMM);
  SetMemoryManager(NewMM);
  {$ifndef FPCMM_UNINSTALL_AT_EXIT}
  SetMemoryManagerFinalizeProc(@FinalizeInstalledMemoryManager);
  {$endif FPCMM_UNINSTALL_AT_EXIT}

finalization
  StopCompactWorker;
  { Units pulled in while this MM is initialized finalize after this unit.
    They must keep releasing managed values through the still-live manager;
    production teardown is therefore registered with System and runs only
    after all unit finalizers.  Keep the historical early teardown only for
    controlled allocator diagnostics. }
  {$ifdef FPCMM_UNINSTALL_AT_EXIT}
  FinalizeInstalledMemoryManager;
  {$endif FPCMM_UNINSTALL_AT_EXIT}

end.
