program tforstep10;

{ a runtime step <= 0 is a range error, raised after the single step
  evaluation and before the bound and the counter are touched }

{$mode unleashed}
{$inline on}

uses
  sysutils;

var
  i, boundcalls, stepcalls, count : integer;
  caught : boolean;

function zerostep : integer;
begin
  inc(stepcalls);
  result:=0;
end;

function negstep : integer;
begin
  inc(stepcalls);
  result:=-3;
end;

function bound : integer;
begin
  inc(boundcalls);
  result:=10;
end;

procedure inline_empty_step(aStep: integer); inline;
begin
  for i:=10 to 1 step aStep do
    inc(count);
end;

procedure inline_folded_step(aStep: integer); inline;
begin
  for i:=10 to 1 step aStep*2-1 do
    inc(count);
end;

begin
  { runtime zero: range error before bound evaluation and counter update }
  i:=77;
  stepcalls:=0;
  boundcalls:=0;
  count:=0;
  caught:=false;
  try
    for i:=1 to bound step zerostep do
      inc(count);
  except
    on ERangeError do
      caught:=true;
  end;
  if not caught then
    halt(1);
  if count<>0 then
    halt(2);
  if stepcalls<>1 then
    halt(3);
  if boundcalls<>0 then
    halt(4);
  if i<>77 then
    halt(5);

  { runtime negative on a downto loop }
  i:=77;
  stepcalls:=0;
  count:=0;
  caught:=false;
  try
    for i:=10 downto 1 step negstep do
      inc(count);
  except
    on ERangeError do
      caught:=true;
  end;
  if not caught then
    halt(6);
  if count<>0 then
    halt(7);
  if stepcalls<>1 then
    halt(8);
  if i<>77 then
    halt(9);

  { a positive runtime step still works and is evaluated exactly once }
  stepcalls:=0;
  count:=0;
  for i:=1 to 10 step abs(negstep) do
    inc(count);
  if count<>4 then
    halt(10);
  if stepcalls<>1 then
    halt(11);

  { even a constant empty range must evaluate and validate a runtime step }
  i:=77;
  stepcalls:=0;
  count:=0;
  caught:=false;
  try
    for i:=10 to 1 step zerostep do
      inc(count);
  except
    on ERangeError do
      caught:=true;
  end;
  if not caught or (stepcalls<>1) or (count<>0) or (i<>77) then
    halt(12);

  i:=77;
  stepcalls:=0;
  count:=0;
  caught:=false;
  try
    for i:=1 downto 10 step negstep do
      inc(count);
  except
    on ERangeError do
      caught:=true;
  end;
  if not caught or (stepcalls<>1) or (count<>0) or (i<>77) then
    halt(13);

  stepcalls:=0;
  count:=0;
  for i:=10 to 1 step abs(negstep) do
    inc(count);
  if (stepcalls<>1) or (count<>0) then
    halt(14);

  { inline can turn a runtime step into a constant after the parser check }
  i:=77;
  count:=0;
  caught:=false;
  try
    inline_empty_step(0);
  except
    on ERangeError do
      caught:=true;
  end;
  if not caught or (count<>0) or (i<>77) then
    halt(15);

  i:=77;
  count:=0;
  inline_empty_step(1);
  if (count<>0) or (i<>10) then
    halt(16);

  i:=77;
  count:=0;
  inline_empty_step(2);
  if (count<>0) or (i<>10) then
    halt(17);

  { a source literal step 1 keeps the regular empty-for behavior }
  i:=77;
  count:=0;
  for i:=10 to 1 step 1 do
    inc(count);
  if (count<>0) or (i<>77) then
    halt(18);

  i:=77;
  count:=0;
  for i:=10 to 1 step 2 do
    inc(count);
  if (count<>0) or (i<>10) then
    halt(19);

  { folding arithmetic after inline must retain the runtime step path }
  i:=77;
  count:=0;
  inline_folded_step(1);
  if (count<>0) or (i<>10) then
    halt(20);
end.
