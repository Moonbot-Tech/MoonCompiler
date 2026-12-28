"""A resource may be visible through multiple names in the unit output directory."""
import argparse
import os
from pathlib import Path
import subprocess
import tempfile


def check(compiler, tool, work, case, flags):
    src = work / case
    src.mkdir()
    out = src / 'out'
    out.mkdir()
    target = out / 'example.res'
    data = bytes.fromhex('78 56 34 12')
    (src / 'example.bin').write_bytes(data)
    (src / 'example.rc').write_text('101 RCDATA "example.bin"\n')
    source = src / 'ResourceAlias.dpr'
    source.write_text('''program ResourceAlias;
{$mode delphiunicode}
uses {$ifdef MSWINDOWS}Windows,{$endif} Classes, SysUtils;
{$R example.res}
var
  R: TResourceStream;
  Value: Cardinal;
begin
  R:=TResourceStream.CreateFromID(HInstance,101,RT_RCDATA);
  try
    R.ReadBuffer(Value,SizeOf(Value));
    If (R.Size<>4) or (Value<>$12345678) then Halt(1);
  finally
    R.Free;
  end;
  WriteLn('RESOURCE_PASS');
end.
''')
    subprocess.run([tool, '-of', 'res', 'example.rc', '-o', 'example.res'], cwd=src, check=True)
    resource = src / 'example.res'
    expected = resource.read_bytes()
    if data not in expected:
        raise SystemExit(case + ' missing binary payload')
    if case == 'hardlink':
        os.link(resource, target)
    elif case == 'directory-link':
        out.rmdir()
        out.symlink_to(src, target_is_directory=True)
    elif case == 'file-link':
        target.symlink_to(resource)
    elif case == 'overwrite':
        target.write_bytes(bytes(len(expected)))
    result = subprocess.run([compiler, *flags, '-B', '-vew', '-dRELEASE', '-FU' + str(out), '-FE' + str(out), source],
                            cwd=src, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=60)
    if resource.read_bytes() != expected:
        raise SystemExit(case + ' corrupted the input resource')
    if result.returncode:
        raise SystemExit(result.stdout.decode(errors='replace')[-800:])
    if target.read_bytes() != expected:
        raise SystemExit(case + ' corrupted the output resource')
    run = subprocess.check_output([out / (source.stem + compiler.suffix)], cwd=src, timeout=30)
    if run.strip() != b'RESOURCE_PASS':
        raise SystemExit(case + ' wrong resource')
    print('RESOURCE_PASS', case)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--compiler', type=Path, required=True)
    parser.add_argument('--config', type=Path, required=True)
    parser.add_argument('--bindir', type=Path)
    args = parser.parse_args()
    compiler = args.compiler.resolve()
    tools = (args.bindir or compiler.parent).resolve()
    flags = ['-n', '@' + str(args.config.resolve()), '-FD' + str(tools)]
    tool = tools / ('fpcres' + ('.exe' if os.name == 'nt' else ''))
    with tempfile.TemporaryDirectory() as temp:
        for case in ['copy', 'overwrite', 'hardlink'] + (['file-link', 'directory-link'] if os.name != 'nt' else []):
            check(compiler, tool, Path(temp), case, flags)
