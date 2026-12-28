unit uimpfuncspez38b;

{$mode Delphi}

interface

type
  TInts = TArray<Integer>;
  TNew = type Integer;
  TCallback<Arg> = procedure(Value: Arg; const Tags: array of Integer);
  TMapper<Arg> = reference to function(Value: Arg): Integer;
  TDispatch = class
    class function Select<T>(const A: TArray<T>): Integer; overload; static;
    class function Select(A: TArray<TArray<Integer>>; Extra: Integer = 0): Integer; overload; static;
    class function Callback<T>(const A: TCallback<T>): Integer; overload; static;
    class function Callback(const A: TCallback<Integer>): Integer; overload; static;
    class function Map<T>(const A: TMapper<T>): Integer; overload; static;
    class function Map(const A: TMapper<Integer>): Integer; overload; static;
  end;
  TBox<T> = record
    Value: T;
  end;

function Prefer<T>(const A: TArray<T>): Integer; overload;
function Prefer(const A: TArray<Integer>): Integer; overload;
function Pick<T>(const A: TBox<TBox<T>>): Integer; overload;
function Pick(const A: TBox<Integer>): Integer; overload;
function PickTwo<T,U>(const A: T; const B: TBox<TBox<U>>): Integer; overload;
function PickTwo(const A: Integer; const B: TBox<Integer>): Integer; overload;

function Test<T>(const A: TArray<T>): Integer; overload;

implementation

class function TDispatch.Select<T>(const A: TArray<T>): Integer;
begin
  Result:=1;
end;

class function TDispatch.Select(A: TArray<TArray<Integer>>; Extra: Integer): Integer;
begin
  Result:=2+Extra;
end;

class function TDispatch.Callback<T>(const A: TCallback<T>): Integer;
begin
  Result:=SizeOf(T);
end;

class function TDispatch.Callback(const A: TCallback<Integer>): Integer;
begin
  Result:=-1;
end;

class function TDispatch.Map<T>(const A: TMapper<T>): Integer;
begin
  Result:=1;
end;

class function TDispatch.Map(const A: TMapper<Integer>): Integer;
begin
  Result:=2;
end;

function Prefer<T>(const A: TArray<T>): Integer;
begin
  Result:=7;
end;

function Prefer(const A: TArray<Integer>): Integer;
begin
  Result:=8;
end;

function Pick<T>(const A: TBox<TBox<T>>): Integer;
begin
  Result:=3;
end;

function Pick(const A: TBox<Integer>): Integer;
begin
  Result:=4;
end;

function PickTwo<T,U>(const A: T; const B: TBox<TBox<U>>): Integer;
begin
  Result:=5;
end;

function PickTwo(const A: Integer; const B: TBox<Integer>): Integer;
begin
  Result:=6;
end;

function Test<T>(const A: TArray<T>): Integer;
begin
  Result:=2;
end;

end.
