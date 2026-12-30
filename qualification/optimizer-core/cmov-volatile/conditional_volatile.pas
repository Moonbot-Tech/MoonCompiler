program conditional_volatile;
{$mode delphi}

var G: QWord;

function VolRead(Take: Boolean): QWord; noinline;
begin
  Result := 7;
  If Take then Result := Volatile(G);
end;

function PlainRead(Take: Boolean): QWord; noinline;
begin
  Result := 7;
  If Take then Result := G;
end;

procedure Touch(P: PQWord); noinline;
begin
  If P^ = 0 then P^ := 1;
end;

function VolLocal(Take: Boolean; Value: QWord): QWord; noinline;
var Local: QWord;
begin
  Local := Value;
  Touch(@Local);
  Result := 7;
  If Take then Result := Volatile(Local);
end;

function PlainLocal(Take: Boolean; Value: QWord): QWord; noinline;
var Local: QWord;
begin
  Local := Value;
  Touch(@Local);
  Result := 7;
  If Take then Result := Local;
end;

begin
  G := 1234567890123;
  Writeln(VolRead(False), ' ', VolRead(True), ' ', PlainRead(False), ' ', PlainRead(True),
    ' ', VolLocal(False, G), ' ', VolLocal(True, G), ' ', PlainLocal(False, G), ' ', PlainLocal(True, G));
end.
