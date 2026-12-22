library exit_stdio_dll;

begin
  Assign(Output, 'loader.txt');
  Rewrite(Output);
  Write(Output, 'LOADER_BUFFER');
end.
