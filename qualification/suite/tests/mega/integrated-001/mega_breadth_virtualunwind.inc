{ The interface maps a method name to a virtual slot. Both the inherited
  implementation and the override receive the original object as Self. }

type
  TBreadthReportValue = record
    Code: Int64;
    Text: UnicodeString;
  end;

  IBreadthReportView = interface
    ['{8EC5D2EB-0E57-4B0E-A04C-E9805321A08C}']
    function Select(Key: Int64; Weight: SmallInt; const Text: UnicodeString; Scale: Double): TBreadthReportValue;
  end;

  TBreadthReportBase = class(TInterfacedObject, IBreadthReportView)
  protected
    function Build(Key: Int64; Weight: SmallInt; const Text: UnicodeString; Scale: Double): TBreadthReportValue; virtual;
    function IBreadthReportView.Select = Build;
  public
    Trace: Integer;
    class var Released: Integer;
    destructor Destroy; override;
  end;

  TBreadthReportOverride = class(TBreadthReportBase)
  protected
    function Build(Key: Int64; Weight: SmallInt; const Text: UnicodeString; Scale: Double): TBreadthReportValue; override;
  end;

function TBreadthReportBase.Build(Key: Int64; Weight: SmallInt; const Text: UnicodeString;
  Scale: Double): TBreadthReportValue;
begin
  Trace := Trace * 10 + 2;
  Result.Code := Key - Int64(Weight) * 3 + Trunc(Scale * 8.0);
  Result.Text := Text + ':base';
end;

function TBreadthReportOverride.Build(Key: Int64; Weight: SmallInt; const Text: UnicodeString;
  Scale: Double): TBreadthReportValue;
begin
  Trace := Trace * 10 + 1;
  Result := inherited Build(Key + 17, Weight, Text, Scale - 0.875);
  Inc(Result.Code, 31);
  Result.Text := Result.Text + ':derived';
  Trace := Trace * 10 + 3;
end;

destructor TBreadthReportBase.Destroy;
begin
  Inc(Released);
  inherited;
end;

procedure RunBreadthVirtualInterfaceBinding;
const
  Codes: array[0..1] of Int64 = (81000000120, 81000000161);
  Texts: array[0..1] of UnicodeString = ('id'#0#$03BB':base', 'id'#0#$03BB':base:derived');
  Traces: array[0..1] of Integer = (2, 123);
var
  Receiver: TBreadthReportBase;
  View: IBreadthReportView;
  Value: TBreadthReportValue;
  I: Integer;
begin
  TBreadthReportBase.Released := 0;
  for I := Low(Codes) to High(Codes) do begin
    If OpaqueI(I) = 0 then
      Receiver := TBreadthReportBase.Create
    else
      Receiver := TBreadthReportOverride.Create;
    View := Receiver;
    Value := View.Select(OpaqueI(81000000091), SmallInt(OpaqueI(-13)), 'id'#0#$03BB, OpaqueD(-1.25));
    Check((Value.Code = Codes[I]) and (Value.Text = Texts[I]), 'breadth-mapped-interface-returns-virtual-managed-result');
    Check(Receiver.Trace = Traces[I], 'breadth-mapped-interface-runs-virtual-and-inherited-bodies');
    View := nil;
    Check(TBreadthReportBase.Released = I + 1, 'breadth-mapped-interface-destroys-actual-object-on-last-release');
    Mix(UInt64(Value.Code));
  end;
end;

{ The handler and finally block are in the same frame. The cross-frame
  lifecycle is exercised separately by replaced_exception_lifetime. }

type
  TBreadthOperationFault = class(Exception)
    class var Released: Integer;
    destructor Destroy; override;
  end;

  TBreadthCleanupFault = class(Exception)
    class var Released: Integer;
    destructor Destroy; override;
  end;

destructor TBreadthOperationFault.Destroy;
begin
  Inc(Released);
  inherited;
end;

destructor TBreadthCleanupFault.Destroy;
begin
  Inc(Released);
  inherited;
end;

procedure RunBreadthReplacementException;
const
  CaughtTrace: array[0..3] of Integer = (12, 123, 124, 124);
  OperationReleases: array[0..3] of Integer = (0, 1, 0, 1);
  CleanupReleases: array[0..3] of Integer = (0, 0, 1, 1);
var
  I, Mode, Trace: Integer;
  MessageSeen: UnicodeString;
begin
  for I := Low(CaughtTrace) to High(CaughtTrace) do begin
    TBreadthOperationFault.Released := 0;
    TBreadthCleanupFault.Released := 0;
    Trace := 0;
    MessageSeen := '';
    Mode := Integer(OpaqueI(I));
    try
      try
        Trace := Trace * 10 + 1;
        If Odd(Mode) then
          raise TBreadthOperationFault.Create('operation');
      finally
        Trace := Trace * 10 + 2;
        If Mode >= 2 then
          raise TBreadthCleanupFault.Create('cleanup');
      end;
    except
      on E: TBreadthOperationFault do begin
        Trace := Trace * 10 + 3;
        MessageSeen := E.Message;
      end;
      on E: TBreadthCleanupFault do begin
        Trace := Trace * 10 + 4;
        MessageSeen := E.Message;
      end;
    end;
    Check(Trace = CaughtTrace[I], 'breadth-local-cleanup-exception-replaces-in-flight-operation-exception');
    Check((TBreadthOperationFault.Released = OperationReleases[I]) and (TBreadthCleanupFault.Released = CleanupReleases[I])
      and (ExceptObject = nil), 'breadth-local-replacement-releases-objects-and-clears-exception-state');
    case I of
      0: Check(MessageSeen = '', 'breadth-no-exception-message-on-normal-cleanup');
      1: Check(MessageSeen = 'operation', 'breadth-normal-cleanup-keeps-operation-exception-message');
      2, 3: Check(MessageSeen = 'cleanup', 'breadth-cleanup-exception-keeps-own-message');
    end;
    Mix(UInt64(Trace));
  end;
end;

{ The cast either publishes a new reference or leaves its destination alone.
  The virtual class method and inherited code use different class variables. }

type
  TBreadthCastBase = class
    class var Visits: Integer;
    class procedure Stamp(Delta: Integer); virtual;
  end;

  TBreadthCastDerived = class(TBreadthCastBase)
    class var Visits: Integer;
    class procedure Stamp(Delta: Integer); override;
  end;

class procedure TBreadthCastBase.Stamp(Delta: Integer);
begin
  Visits := Visits * 3 + Delta;
end;

class procedure TBreadthCastDerived.Stamp(Delta: Integer);
begin
  Visits := Visits * 5 + Delta;
  inherited Stamp(Delta + 1);
end;

function BreadthReadCastSource(Value: TObject; var Reads: Integer): TObject;
begin
  Inc(Reads);
  Result := Value;
end;

procedure RunBreadthClassCast;
var
  Base, Child: TBreadthCastBase;
  Selected: TBreadthCastDerived;
  Reads: Integer;
  Caught: Boolean;
begin
  TBreadthCastBase.Visits := 7;
  TBreadthCastDerived.Visits := 13;
  Base := TBreadthCastBase.Create;
  try
    Child := TBreadthCastDerived.Create;
    try
      Reads := 0;
      Selected := BreadthReadCastSource(Child, Reads) as TBreadthCastDerived;
      Check((Selected = Child) and (Reads = 1), 'breadth-class-cast-publishes-actual-derived-object');
      Child.Stamp(Integer(OpaqueI(4)));
      Check((TBreadthCastBase.Visits = 26) and (TBreadthCastDerived.Visits = 69),
        'breadth-virtual-class-call-keeps-inherited-and-hidden-class-variable-distinct');
      Caught := False;
      try
        Selected := BreadthReadCastSource(Base, Reads) as TBreadthCastDerived;
      except
        on EInvalidCast do Caught := True;
      end;
      Check(Caught and (Selected = Child) and (Reads = 2), 'breadth-class-cast-failure-keeps-previous-destination');
      Selected := BreadthReadCastSource(nil, Reads) as TBreadthCastDerived;
      Check((Selected = nil) and (Reads = 3), 'breadth-class-cast-nil-clears-previous-destination');
      Mix(UInt64(TBreadthCastBase.Visits + TBreadthCastDerived.Visits));
    finally
      Child.Free;
    end;
  finally
    Base.Free;
  end;
end;

procedure RunBreadthVirtualUnwindForms;
begin
  RunBreadthVirtualInterfaceBinding;
  RunBreadthReplacementException;
  RunBreadthClassCast;
end;
