{$link moon_diagnostics_darwin.o}

function NativeThreadId: QWord; cdecl; external name 'moon_thread_id';
function NativeTimeNS: QWord; cdecl; external name 'moon_time_ns';
function TaskThreads(out Count: Cardinal): PCardinal; cdecl; external name 'moon_threads';
procedure ReleaseThreads(Ports: PCardinal; Count: Cardinal); cdecl; external name 'moon_release_threads';
function ReadThread(Port: Cardinal; out Id: QWord; Frames: Pointer; Capacity: LongInt;
  var Status: LongInt): LongInt; cdecl; external name 'moon_sample_thread';
function ReadContext(Context, Registers, Stack: Pointer; Capacity: SizeUInt): SizeUInt;
  cdecl; external name 'moon_fault_state';

function NativeProcessId: QWord;
begin
  Result := FpGetPid;
end;

function CreateReportFile(const Name: string): THandle;
var
  Bytes: UTF8String;
begin
  Bytes := UTF8Encode(Name);
  Result := FpOpen(PAnsiChar(Bytes), O_WRONLY or O_CREAT or O_EXCL or $01000000 { O_CLOEXEC }, &600);
end;

procedure NativeClose(Handle: THandle);
begin
  FpClose(Handle);
end;

procedure CaptureNative(Context: Pointer; out Raw: TRawSnapshot; Hardware: Boolean);
begin
  FillChar(Raw, SizeOf(Raw), 0);
  Raw.ThreadId := NativeThreadId;
  Raw.MonotonicNS := NativeTimeNS;
  Raw.Hardware := Hardware;
  If Hardware then begin
    Raw.MemoryCount := ReadContext(Context, @Raw.Registers, @Raw.Memory, SizeOf(Raw.Memory));
    Raw.MemoryStart := Raw.Registers[31];
  end;
end;

function SampleThread(Id: PtrUInt; out Raw: TRawSnapshot): Boolean;
begin
  FillChar(Raw, SizeOf(Raw), 0);
  Raw.MonotonicNS := NativeTimeNS;
  Raw.Count := ReadThread(Cardinal(Id), Raw.ThreadId, @Raw.Frames, MaxFrames, Raw.UnwindStatus);
  Result := Raw.Count > 0;
end;
