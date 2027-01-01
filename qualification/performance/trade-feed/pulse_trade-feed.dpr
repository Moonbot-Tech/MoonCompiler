program pulse_trade_feed;

{ Deterministic replay from an uncompressed aggregate-trade message to the
  market's buffers. One operation is one incoming trade, including merges.
  The two decoded cases start at the same reader's output. }

{$ifndef FPC}
  {$APPTYPE CONSOLE}
{$else}
  {$mode delphi}{$H+}
{$endif}
{$Q-}{$R-}

uses
  {$if defined(FPC) and not defined(PULSE_DEFAULT_MM)}
  mormot.core.fpcx64mm,
  {$ifend}
  {$I ../common/pulse_placement_uses.inc}
  {$if defined(FPC) and defined(UNIX) and not defined(PULSE_DEFAULT_MM)}
  cthreads,
  {$ifend}
  SysUtils, Math, Generics.Collections,
  {$ifndef PULSE_DARWIN_ARM64}JsonReader, JsonReaderScan,{$endif}
  mormot.core.base, mormot.core.os, mormot.core.unicode,
  perf_clock in '..\common\perf_clock.pas',
  pulse_process_metrics in '..\common\pulse_process_metrics.pas',
  pulse_harness in '..\common\pulse_harness.pas',
  pulse_product_model;

{$I ../common/pulse_program_prefix.inc}

const
  Active = 8;
  Catalog = 512;
  Batch = 2048;
  StepMS = 16;
  StartMS = Int64(1750000000000);
  DayMS = 86400000;
  MergeWindow = 200 / DayMS;
  PendingSize = 1200;
  HistorySize = 7500;

type
  TRow = record
    Price, Size: Double;
    Time: TDateTime;
    Side: Byte;
  end;

  TFrame = record
    Json, Key: RawUtf8;
    Name: string;
    Row: TRow;
  end;

  TQueue = record
    Rows: array[0..PendingSize - 1] of TTrade;
    Head, Tail: Integer;
    procedure Push(const Tick: TTrade; Step: Double);
  end;

  TBotMarket = class(TMarket)
    Pending, Outgoing: TQueue;
    Fast, Slow, Mean, GapLow, GapHigh, Low, High, Step: Double;
    LastMean: Int64;
    Joined: Integer;
    Volume: array[0..29, TOrderType] of Double;
    Slot: Int64;
    procedure Reset;
    procedure Accept(const Order: THOrder; Clock: Int64);
    procedure Drain;
  end;

  TBar = record
    FirstTime: TDateTime;
    Bottom, Top, Bought, Sold: Single;
    Count: Integer;
  end;

  TArbMarket = class
    Guard: TLightLock;
    Stream: array[0..1023] of TTrade;
    History: array of TTrade;
    Bars: array[0..3749] of TBar;
    Partial: TBar;
    Minute: array[0..4] of Int64;
    Count: array[0..4] of Integer;
    Last: array[Boolean] of Integer;
    Totals: array[Boolean] of Double;
    Seen, Written, Head, Oldest, Closed, Small, Sampled: Integer;
    Refresh, LastFrame: Int64;
    Cutoff: Double;
    Price, Step, Bottom, Top: Single;
    procedure Reset;
    procedure Accept(const Tick: TTrade; Clock: Int64; EarlyExit: Boolean);
    procedure Retire;
  end;

  TFeed = class
    Bot: TDictionary<string, TBotMarket>;
    Venues: array[0..Active - 1] of TBotMarket;
    {$ifndef PULSE_DARWIN_ARM64}
    BotReader: TJsonReader<THOrder>;
    ArbReader: TJsonReader<TRow>;
    ReadName: string;
    Stamp, Maker: Int64;
    Symbol, Kind: TJsonSlice;
    {$endif}
    Arb: TDictionary<RawUtf8, TArbMarket>;
    Subscribers: array[0..Active - 1] of TArbMarket;
    Frames: array[0..Batch - 1] of TFrame;
    constructor Create;
    destructor Destroy; override;
    function RunBot(Iterations: Integer; Decode: Boolean): UInt64;
    function MarketBySlice(Start: PUtf8Char; Len: Integer; var Key: RawUtf8): TArbMarket;
    function RunArb(Iterations: Integer; Decode, EarlyExit: Boolean): UInt64;
  end;

var
  Feed: TFeed;

procedure Require(OK: Boolean; const Msg: string);
begin
  If not OK then raise Exception.Create(Msg);
end;

function Fold(H: UInt64; V: Double): UInt64;
var
  Bits: UInt64;
begin
  Bits := 0;
  Move(V, Bits, SizeOf(Bits));
  Result := (H xor Bits) * UInt64($100000001B3);
end;

function AsDate(Value: Int64): TDateTime;
begin
  Result := 25569 + Value * (1 / DayMS);
end;

procedure TQueue.Push(const Tick: TTrade; Step: Double);
var
  I, Back, Next: Integer;
begin
  Next := (Tail + 1) mod PendingSize;
  If Next = Head then raise Exception.Create('feed overflow');
  I := Tail;
  for Back := 1 to 2 do begin
    If I = Head then Break;
    I := (I + PendingSize - 1) mod PendingSize;
    If ((Rows[I].Qty < 0) = (Tick.Qty < 0)) and (Abs(Rows[I].Price - Tick.Price) < Step)
      and (Abs(Tick.Time - Rows[I].Time) < MergeWindow) then begin
      Rows[I].Qty := Rows[I].Qty + Tick.Qty;
      Exit;
    end;
  end;
  Rows[Tail] := Tick;
  Tail := Next;
end;

procedure TBotMarket.Reset;
begin
  ResetRecentPrice;
  Pending.Head := PendingSize - 3;
  Pending.Tail := Pending.Head;
  Outgoing.Head := 0;
  Outgoing.Tail := 0;
  Fast := 0;
  Slow := 0;
  Mean := 0;
  LastMean := 0;
  Low := MaxDouble;
  High := 0;
  Joined := 0;
  Slot := -1;
  FillChar(Volume, SizeOf(Volume), 0);
end;

procedure TBotMarket.Accept(const Order: THOrder; Clock: Int64);
var
  Tick: TTrade;
  FloorPrice, CeilingPrice: Double;
begin
  Tick.Time := Order.Time;
  Tick.Price := Order.Price;
  Tick.Qty := Order.Quantity;
  If Order.OrderType = O_SELL then Tick.Qty := -Tick.Qty;
  Outgoing.Push(Tick, Step);
  If Clock - LastMean > 100 then begin
    LastMean := Clock;
    If Mean = 0 then Mean := Order.Price
    else Mean := (Mean * 5 + Order.Price) / 6;
  end;
  FloorPrice := Min(Min(LastBid, LastAsk), Min(Mean, Order.Price));
  CeilingPrice := Max(Max(LastBid, LastAsk), Max(Mean, Order.Price));
  GapLow := (FloorPrice - 1) * 100 / FloorPrice;
  GapHigh := (500 - CeilingPrice) * 100 / CeilingPrice;
  UpdateRecentPrice(Order, Order.Time, Clock);
  If Fast = 0 then begin
    Fast := Order.Price;
    Slow := Order.Price;
  end;
  Fast := (5 * Fast + Order.Price) / 6;
  Slow := (15 * Slow + Order.Price) / 16;
  LastTradePrice := Order.Price;
  Low := Min(Low, Order.Price);
  High := Max(High, Order.Price);
  Pending.Push(Tick, Step);
end;

{ In-order consumer. Work is charged to the same replay, without thread scheduling. }
procedure TBotMarket.Drain;
var
  N, First, I, Bucket: Integer;
  Epoch: Int64;
  Side: TOrderType;
begin
  Outgoing.Head := Outgoing.Tail;
  N := (PendingSize + Pending.Tail - Pending.Head) mod PendingSize;
  If N = 0 then Exit;
  OrdersHLock.Acquire;
  try
    First := Min(N, PendingSize - Pending.Head);
    Move(Pending.Rows[Pending.Head], OrdersH[0], First * SizeOf(TTrade));
    If First < N then Move(Pending.Rows[0], OrdersH[First], (N - First) * SizeOf(TTrade));
    for I := 0 to N - 1 do begin
      Epoch := Trunc(OrdersH[I].Time * 8640);
      Bucket := Epoch mod Length(Volume);
      If Epoch <> Slot then begin
        Volume[Bucket, O_BUY] := 0;
        Volume[Bucket, O_SELL] := 0;
        Slot := Epoch;
      end;
      Side := OrdersH[I].OrderType;
      Volume[Bucket, Side] := Volume[Bucket, Side] + OrdersH[I].Price * OrdersH[I].Quantity;
    end;
    Inc(Joined, N);
    Pending.Head := Pending.Tail;
  finally
    OrdersHLock.Release;
  end;
end;

procedure TArbMarket.Reset;
begin
  Seen := 0;
  Written := 0;
  Head := 0;
  Oldest := 0;
  Closed := 0;
  Small := 0;
  Sampled := 0;
  Cutoff := 0;
  Refresh := 0;
  Last[False] := -1;
  Last[True] := -1;
  Totals[False] := 0;
  Totals[True] := 0;
  Bottom := MaxSingle;
  Top := 0;
  Partial := Default(TBar);
  FillChar(Minute, SizeOf(Minute), 0);
  FillChar(Count, SizeOf(Count), 0);
end;

procedure TArbMarket.Retire;
var
  I: Integer;
  Amount: Single;
begin
  for I := 1 to HistorySize div 10 do begin
    with History[Oldest] do begin
      If (Partial.Count > 0) and (Time - Partial.FirstTime > 5 / 86400) then begin
        Bars[Closed mod Length(Bars)] := Partial;
        Inc(Closed);
        Partial := Default(TBar);
      end;
      If Partial.Count = 0 then begin
        Partial.FirstTime := Time;
        Partial.Top := Price;
        Partial.Bottom := Price;
      end;
      Partial.Top := Max(Partial.Top, Price);
      Partial.Bottom := Min(Partial.Bottom, Price);
      Amount := Price * Abs(Qty);
      If Qty < 0 then Partial.Sold := Partial.Sold + Amount
      else Partial.Bought := Partial.Bought + Amount;
      Inc(Partial.Count);
    end;
    Oldest := (Oldest + 1) mod HistorySize;
  end;
end;

procedure TArbMarket.Accept(const Tick: TTrade; Clock: Int64; EarlyExit: Boolean);
var
  MinuteNo: Int64;
  Bucket, Previous: Integer;
  Buy, Merge: Boolean;
  Size, Amount: Single;
begin
  Guard.Lock;
  try
    MinuteNo := Clock div 60000;
    Bucket := MinuteNo mod 5;
    If Minute[Bucket] <> MinuteNo then begin
      Minute[Bucket] := MinuteNo;
      Count[Bucket] := 0;
    end;
    Inc(Count[Bucket]);
    Stream[Seen and High(Stream)] := Tick;
    Inc(Seen);
    If Clock - Refresh > 1000 then begin
      Refresh := Clock;
      Step := Tick.Price * 0.0002;
      If Cutoff = 0 then Cutoff := 5 / Tick.Price
      else If Sampled > 0 then Cutoff := Min(100 / Tick.Price, Cutoff * (1 + 0.05 * (Small / Sampled - 0.3)));
      Sampled := 0;
      Small := 0;
    end;
    Size := Abs(Tick.Qty);
    Inc(Sampled);
    If Size < Cutoff then Inc(Small);
    Buy := Tick.Qty > 0;
    Amount := Tick.Price * Size;
    Totals[Buy] := Totals[Buy] + Amount;
    LastFrame := Clock;
    Price := Tick.Price;
    Previous := Last[Buy];
    Merge := Previous >= 0;
    If Merge then
      with History[Previous] do
        Merge := (Abs(Time - Tick.Time) < MergeWindow) and
          ((Abs(Price - Tick.Price) < Step) or ((Size < Cutoff) and (Abs(Price - Tick.Price) < Tick.Price * 0.005)));
    If Merge then begin
      History[Previous].Qty := History[Previous].Qty + Tick.Qty;
      { The paired control reaches the same finally through normal flow.
        Both variants execute this exact procedure at the same address. }
      If EarlyExit then Exit;
    end else begin
      If (Written >= HistorySize) and (Head = Oldest) then Retire;
      History[Head] := Tick;
      Last[Buy] := Head;
      Head := (Head + 1) mod HistorySize;
      Inc(Written);
      Top := Max(Top, Tick.Price);
      Bottom := Min(Bottom, Tick.Price);
    end;
  finally
    Guard.UnLock;
  end;
end;

function TFeed.RunBot(Iterations: Integer; Decode: Boolean): UInt64;
var
  Order: THOrder;
  Name: string;
  M: TBotMarket;
  Base, Clock: Int64;
  Pass, I, J: Integer;
begin
  M := nil;
  for J := 0 to Active - 1 do Venues[J].Reset;
  Base := 0;
  Order := Default(THOrder);
  for Pass := 1 to Iterations do begin
    for I := 0 to High(Frames) do begin
      {$ifndef PULSE_DARWIN_ARM64}
      If Decode then begin
        Maker := 0;
        If not BotReader.Read(Frames[I].Json, Order) or (Order.Price <= 0) or (Order.Quantity <= 0)
          or (Stamp <= 0) or (ReadName = '') then raise Exception.Create('bot message');
        Order.Time := AsDate(Stamp);
        Name := ReadName;
      end else
      {$endif}
      begin
        Name := Frames[I].Name;
        Order.Time := Frames[I].Row.Time;
        Order.Price := Frames[I].Row.Price;
        Order.Quantity := Frames[I].Row.Size;
        If Frames[I].Row.Side <> 0 then Order.OrderType := O_SELL else Order.OrderType := O_BUY;
      end;
      If not Bot.TryGetValue(Name, M) then raise Exception.Create('missing unicode key');
      Clock := Base + 55000 + I * StepMS;
      Order.Time := Order.Time + Base / DayMS;
      M.Accept(Order, Clock);
      If (I and 63) = 63 then
        for J := 0 to Active - 1 do Venues[J].Drain;
    end;
    Inc(Base, Batch * StepMS);
  end;
  Result := 0;
  for J := 0 to Active - 1 do begin
    M := Venues[J];
    Result := Fold(Result, M.RecentDigest);
    Result := Fold(Result, M.Fast + M.Slow + M.Low + M.High + M.GapHigh + M.GapLow);
    Result := Fold(Result, M.Joined + M.Outgoing.Tail);
    Result := Fold(Result, M.Outgoing.Rows[(M.Outgoing.Tail + PendingSize - 1) mod PendingSize].Qty);
    for I := 0 to High(M.Volume) do
      Result := Fold(Result, M.Volume[I, O_BUY] - M.Volume[I, O_SELL]);
  end;
end;

function TFeed.MarketBySlice(Start: PUtf8Char; Len: Integer; var Key: RawUtf8): TArbMarket;
begin
  If Len > Length(Key) then FastSetString(Key, Len);
  FakeLength(Key, Len);
  MoveFast(Start^, Pointer(Key)^, Len);
  If not Arb.TryGetValue(Key, Result) then raise Exception.Create('missing UTF-8 key');
end;

function TFeed.RunArb(Iterations: Integer; Decode, EarlyExit: Boolean): UInt64;
var
  Tick: TTrade;
  Row: TRow;
  Key: RawUtf8;
  KeyStart: PUtf8Char;
  KeySize: Integer;
  M: TArbMarket;
  Base: Int64;
  Pass, I: Integer;
begin
  Key := '';
  for I := 0 to Active - 1 do Subscribers[I].Reset;
  Base := 0;
  for Pass := 1 to Iterations do begin
    for I := 0 to High(Frames) do begin
      {$ifndef PULSE_DARWIN_ARM64}
      If Decode then begin
        Kind.Len := 0;
        If not ArbReader.Read(Frames[I].Json, Row) or (Row.Price <= 0) or (Row.Size <= 0)
          or (Row.Time <= 0) or (Symbol.Len = 0) or ((Kind.Len > 0) and (Kind.Text^ in ['I', 'A'])) then
          raise Exception.Create('arb message');
        KeyStart := Symbol.Text;
        KeySize := Symbol.Len;
      end else
      {$endif}
      begin
        Row := Frames[I].Row;
        KeyStart := Pointer(Frames[I].Key);
        KeySize := Length(Frames[I].Key);
      end;
      M := MarketBySlice(KeyStart, KeySize, Key);
      Tick.Time := Row.Time + Base / DayMS;
      Tick.Price := Row.Price;
      Tick.Qty := Row.Size;
      If Row.Side <> 0 then Tick.Qty := -Tick.Qty;
      M.Accept(Tick, Base + 55000 + I * StepMS, EarlyExit);
    end;
    Inc(Base, Batch * StepMS);
  end;
  Result := 0;
  for I := 0 to Active - 1 do begin
    M := Subscribers[I];
    Result := Fold(Result, M.Seen + M.Written + M.LastFrame + M.Closed);
    Result := Fold(Result, M.Totals[True] - M.Totals[False]);
    Result := Fold(Result, M.Top + M.Bottom + M.Price + M.Cutoff);
    Result := Fold(Result, M.Stream[(M.Seen - 1) and High(M.Stream)].Qty);
    Result := Fold(Result, M.History[(M.Head + HistorySize - 1) mod HistorySize].Qty);
    Result := Fold(Result, M.Partial.Bought - M.Partial.Sold);
    If M.Closed > 0 then
      with M.Bars[(M.Closed - 1) mod Length(M.Bars)] do begin
        Result := Fold(Result, Count + Top - Bottom);
        Result := Fold(Result, Bought - Sold);
      end;
  end;
end;

function KeyFor(Index: Integer): RawUtf8;
begin
  Result := StringToUtf8('M' + IntToStr(7 + Index) + 'USDT');
end;

constructor TFeed.Create;
const
  Flag: array[Boolean] of string = ('false', 'true');
var
  I, Index, Cents, Units: Integer;
  Seed: Cardinal;
  Venue: TBotMarket;
  Book: TArbMarket;
  ExchangeMS: Int64;
begin
  inherited Create;
  {$ifndef PULSE_DARWIN_ARM64}
  BotReader := TJsonReader<THOrder>.Create('data');
  BotReader.Num('p', 'Price');
  BotReader.Num('q', 'Quantity');
  BotReader.MapBool('m', 'OrderType', Ord(O_BUY), Ord(O_SELL));
  BotReader.Fields.Str('s', ReadName);
  BotReader.Fields.I64('T', Stamp);
  BotReader.Fields.I64('a', Maker, False);
  ArbReader := TJsonReader<TRow>.Create('data');
  ArbReader.Num('p', 'Price');
  ArbReader.Num('q', 'Size');
  ArbReader.Int64As('T', 'Time', AsDate);
  ArbReader.MapBool('m', 'Side', 0, 1);
  ArbReader.Fields.Slice('s', Symbol);
  ArbReader.Fields.Slice('X', Kind, False);
  {$endif}
  Bot := TDictionary<string, TBotMarket>.Create;
  Arb := TDictionary<RawUtf8, TArbMarket>.Create;
  for I := 0 to Catalog - 1 do begin
    Venue := nil;
    Book := nil;
    If I < Active then begin
      Venue := TBotMarket.Create(string(KeyFor(I)));
      Venues[I] := Venue;
      Venue.LastBid := 80 + I - 0.01;
      Venue.LastAsk := 80 + I + 0.01;
      Venue.Step := Venue.LastAsk * 0.0002;
      SetLength(Venue.OrdersH, 64);
      Book := TArbMarket.Create;
      Subscribers[I] := Book;
      Book.Guard.Init;
      SetLength(Book.History, HistorySize);
    end;
    Bot.Add(string(KeyFor(I)), Venue);
    Arb.Add(KeyFor(I), Book);
  end;
  Seed := 19;
  for I := 0 to High(Frames) do
    with Frames[I] do begin
      Seed := Seed * 1664525 + 1013904223;
      Index := Integer(Seed shr 20) mod (Active - 1) + 1;
      If I mod 4 < 2 then Index := 0;
      Key := KeyFor(Index);
      Cents := ((I div 12) mod 5) * 5 + Integer(Seed shr 15) mod 3;
      Units := Integer(Seed shr 10) mod 16 + 1;
      Name := string(Key);
      Row.Price := 80 + Index + Cents / 100;
      Row.Size := Units / 100;
      Row.Side := Byte(Seed shr 31);
      ExchangeMS := StartMS + I * StepMS - Integer(Seed and 7);
      Row.Time := AsDate(ExchangeMS);
      Json := StringToUtf8(Format('{"stream":"%s@aggTrade","data":{"e":"aggTrade","E":%d,"s":"%s",' +
        '"a":%d,"p":"%d.%.2d","q":"0.%.2d","f":%d,"l":%d,"T":%d,"m":%s,"M":true}}',
        [SysUtils.LowerCase(Name), ExchangeMS + 3, Name, 100000 + I, 80 + Index, Cents, Units,
         200000 + I * 2, 200001 + I * 2, ExchangeMS, Flag[Row.Side <> 0]]));
    end;
end;

destructor TFeed.Destroy;
var
  I: Integer;
begin
  for I := 0 to Active - 1 do
    If Subscribers[I] <> nil then begin
      Subscribers[I].Guard.Done;
      Subscribers[I].Free;
    end;
  for I := 0 to Active - 1 do Venues[I].Free;
  Arb.Free;
  Bot.Free;
  {$ifndef PULSE_DARWIN_ARM64}
  BotReader.Free;
  ArbReader.Free;
  {$endif}
  inherited Destroy;
end;

function BotJson(Iterations: Integer): UInt64;
begin
  Result := Feed.RunBot(Iterations, True);
end;

function BotDecoded(Iterations: Integer): UInt64;
begin
  Result := Feed.RunBot(Iterations, False);
end;

function ArbJson(Iterations: Integer): UInt64;
begin
  Result := Feed.RunArb(Iterations, True, True);
end;

function ArbFallthrough(Iterations: Integer): UInt64;
begin
  Result := Feed.RunArb(Iterations, True, False);
end;

function ArbDecoded(Iterations: Integer): UInt64;
begin
  Result := Feed.RunArb(Iterations, False, True);
end;

procedure CheckReplay;
const
  { Independent replay of the generated integer inputs, with a Single
    conversion on entry to the two history rings. }
  BotRows: array[0..Active - 1] of Integer = (507, 125, 131, 125, 125, 129, 142, 133);
  ArbRows: array[0..Active - 1] of Integer = (407, 114, 125, 112, 118, 121, 122, 122);
var
  I, Seen: Integer;
  {$ifndef PULSE_DARWIN_ARM64}ArbDigest: UInt64;{$endif}
  Market: TArbMarket;
  Bought, Sold: Double;
begin
  Require(SizeOf(TTrade) = 16, 'trade width');
  {$ifndef PULSE_DARWIN_ARM64}
  Require(BotJson(1) = BotDecoded(1), 'bot replay');
  ArbDigest := ArbJson(1);
  Require(ArbDigest = ArbDecoded(1), 'arb replay');
  Require(ArbDigest = ArbFallthrough(1), 'finally path');
  {$else}
  BotDecoded(1);
  ArbDecoded(1);
  {$endif}
  Seen := 0;
  Bought := 0;
  Sold := 0;
  for I := 0 to Active - 1 do begin
    Market := Feed.Subscribers[I];
    Inc(Seen, Market.Seen);
    Require((Market.Written = ArbRows[I]) and (Feed.Venues[I].Joined = BotRows[I]), 'merged history');
    Require(Feed.Venues[I].Outgoing.Tail = BotRows[I], 'published history');
    Bought := Bought + Market.Totals[True];
    Sold := Sold + Market.Totals[False];
    Require((Market.Count[0] > 0) and (Market.Count[1] > 0) and (Market.Count[0] + Market.Count[1] = Market.Seen), 'minute boundary');
  end;
  Require(Seen = Batch, 'raw count');
  Require((Abs(Bought - 7208.737666785717) < 1e-7) and
    (Abs(Sold - 7213.425404906273) < 1e-7), 'single-precision turnover');
  { Force a full ring outside timing. The first two trades form one bar. }
  Market := Feed.Subscribers[0];
  Market.Reset;
  Market.Written := HistorySize;
  for I := 0 to HistorySize div 10 - 1 do
    with Market.History[I] do begin
      Time := 1 + I * (3 / 86400);
      Price := 80 + I;
      If Odd(I) then Qty := 2 else Qty := -1;
    end;
  Market.Accept(Market.History[2], 60000, True);
  Require((Market.Oldest = HistorySize div 10) and (Market.Closed = 374), 'sweep');
  with Market.Bars[0] do
    Require((Count = 2) and (Bottom = 80) and (Top = 81) and (Bought = 162) and (Sold = 80), 'bar');
end;

var
  Profile: TPulseProfile;
  SelectedCase: string;
  Found: Boolean;
begin
  {$ifdef PULSE_PROGRAM_PREFIX}PulseProgramPrefix;{$endif}
  PulseInitialize('pulse_trade_feed', Profile, SelectedCase);
  Feed := TFeed.Create;
  try
    CheckReplay;
    Found := False;
    {$ifndef PULSE_DARWIN_ARM64}
    PulseRunCase('pulse_trade_feed', 'bot-json', 'compiler+rtl', 'trade-feed', @BotJson, Batch,
      Profile, SelectedCase, Found, @TFeed.RunBot);
    {$endif}
    PulseRunCase('pulse_trade_feed', 'bot-decoded', 'compiler+rtl', 'trade-feed', @BotDecoded, Batch,
      Profile, SelectedCase, Found, @TFeed.RunBot);
    {$ifndef PULSE_DARWIN_ARM64}
    PulseRunCase('pulse_trade_feed', 'arb-json', 'compiler+rtl', 'trade-feed', @ArbJson, Batch,
      Profile, SelectedCase, Found, @TFeed.RunArb);
    PulseRunCase('pulse_trade_feed', 'arb-fallthrough', 'compiler+rtl', 'trade-feed', @ArbFallthrough, Batch,
      Profile, SelectedCase, Found, @TFeed.RunArb);
    {$endif}
    PulseRunCase('pulse_trade_feed', 'arb-decoded', 'compiler+rtl', 'trade-feed', @ArbDecoded, Batch,
      Profile, SelectedCase, Found, @TFeed.RunArb);
    PulseFinish('pulse_trade_feed', SelectedCase, Found);
  finally
    Feed.Free;
  end;
end.
