#!/usr/bin/env python3
"""Verify the helper belonging to this exact installed SDK, never PATH."""
from pathlib import Path
import argparse,hashlib,json,os,subprocess,shutil,sys,tempfile

def verify_paths(compiler: Path, helper: Path) -> dict:
    win=os.name=='nt'
    objcopy=str(compiler.parent/'objcopy.exe') if win else shutil.which('objcopy')
    assert objcopy,'objcopy missing'
    def argument(path):
        text=str(path)
        return '\\\\?\\'+text if win and not text.startswith('\\\\?\\') else text
    with tempfile.TemporaryDirectory(prefix='mccompact-gate-',dir=argument(tempfile.gettempdir())) as temporary:
        work=Path(temporary[4:] if win else temporary)  # cmd/ppas require an ordinary build cwd
        def run(args, expected=0, env=None):
            p=subprocess.run([str(x) for x in args],cwd=work,capture_output=True,timeout=60,env=env)
            assert p.returncode==expected,(args,p.returncode,p.stdout,p.stderr)
            return (p.stdout+p.stderr).decode('utf-8')
        # Link the compiler's emitted script ourselves: obtain real compact-form
        # DWARF before the compiler would automatically invoke this helper.
        # As an objcopy proxy the same probe records each pass. With no tool
        # configured it deliberately reports success without writing anything.
        (work/'Probe.pas').write_text("""program Probe;
uses SysUtils;
var Tool: UnicodeString; Args: array of UnicodeString; I: Integer; Log: Text;
begin
  if ParamCount=0 then begin Writeln('HELPER_RUNTIME_PASS'); Halt(0) end;
  Assign(Log, '../calls');
  if FileExists('../calls') then Append(Log) else Rewrite(Log);
  Writeln(Log, ParamStr(1));
  Close(Log);
  Tool:=GetEnvironmentVariable('MC_GATE_OBJCOPY');
  if Tool='' then Halt(0);
  SetLength(Args, ParamCount);
  for I:=1 to ParamCount do Args[I-1]:=ParamStr(I);
  Halt(ExecuteProcess(Tool, Args));
end.""")
        run([compiler,'-dRELEASE','-dMOONCOMPILER_VANILLA_RUNTIME','-Cn','-Xe','-Xs-','-FU.','-FE.','Probe.pas'])
        run(['cmd.exe','/d','/c','ppas.bat'] if win else ['sh','ppas.sh'])
        image=work/('Probe.exe' if win else 'Probe')
        assert run([image]).strip()=='HELPER_RUNTIME_PASS'
        if not win: image.chmod(0o751)
        original=image.read_bytes()
        if win:
            pe=int.from_bytes(original[0x3c:0x40],'little')
            stamp=pe+8
            original=original[:stamp]+b'RPRO'+original[stamp+4:]
            image.write_bytes(original)
        result={}
        raw=image
        if not win:
            raw=work/'plain'
            run([objcopy,'--decompress-debug-sections',image,raw])
        inputs=[(raw,['--update-section'])]
        if not win:
            packed=work/'packed'
            run([objcopy,'--compress-debug-sections=zlib',raw,packed])
            inputs.append((packed,['--decompress-debug-sections','--update-section','--compress-debug-sections=zlib']))
        calls=work/'calls'
        for source,expected in inputs:
            output=work/(source.name+'.compact')
            message=run([helper,source,output,image],env=dict(os.environ,MC_GATE_OBJCOPY=objcopy))
            assert message.startswith('COMPACT '),message
            steps=calls.read_text().splitlines()
            assert steps==expected,steps
            calls.unlink()
            assert run([output]).strip()=='HELPER_RUNTIME_PASS'
            if win:
                compacted=output.read_bytes()
                pe=int.from_bytes(compacted[0x3c:0x40],'little')
                assert compacted[pe+8:pe+12]==b'RPRO','PE timestamp changed'
            result[source.name+'-passes']=steps
        output=work/'noop'
        message=run([helper,raw,output,image],env=dict(os.environ,MC_GATE_OBJCOPY=''))
        assert message.startswith('UNCHANGED: objcopy section mismatch') and output.read_bytes()==raw.read_bytes(),message
        assert calls.read_text().splitlines()==['--update-section']
        calls.unlink()
        for name,mutation,reason in [
            ('missing','--remove-section=.debug_abbrev','required DWARF section missing'),
            ('duplicate','--rename-section=.debug_abbrev=.debug_info','duplicate DWARF section')]:
            damaged=work/name
            run([objcopy,mutation,raw,damaged])
            output=work/(name+'.copy')
            message=run([helper,damaged,output,image],env=dict(os.environ,MC_GATE_OBJCOPY=''))
            assert message.strip()=='UNCHANGED: '+reason and output.read_bytes()==damaged.read_bytes(),message
            assert not calls.exists(),'invalid section table reached objcopy'
        assert image.read_bytes()==original
        long_parent=work/('\u6f22\U0001f680-каталог-'+'п'*20)/'destination-output'
        long_parent=Path(argument(long_parent))
        long_parent.mkdir(parents=True)
        unicode_tool=work/'tool-\u6f22\U0001f680-кириллица'/'objcopy.exe'
        if win:
            unicode_tool.parent.mkdir()
            shutil.copy2(objcopy,unicode_tool)
        for parent_label,parent in [('short',work),('unicode-parent',long_parent)]:
            parent=Path(argument(parent))
            current_objcopy=str(unicode_tool) if win and parent_label=='unicode-parent' else objcopy
            foreign=parent/'.mccompact-foreign'
            foreign.mkdir();(foreign/'sentinel').write_bytes(b'foreign data')
            for leaf_label,leaf in [('short','input'),('unicode-leaf','я'*(130 if win else 80)),('unrepresentable-leaf','\u6f22\U0001f680'*20)]:
                source=parent/(leaf+'.exe');source.write_bytes(original)
                if not win: source.chmod(0o751)
                key=parent_label+'-'+leaf_label
                for label,tool in [('compact',current_objcopy),('fallback',sys.executable)]:
                    output=parent/(leaf+'.exe.mccompact-new')
                    message=run([helper,argument(source),argument(output),tool])
                    assert source.read_bytes()==original,'input changed'
                    assert win or output.stat().st_mode&0o777==source.stat().st_mode&0o777,'output mode changed'
                    if label=='compact':
                        assert message.startswith('COMPACT '),message
                        assert output.read_bytes()!=original,'no actual transformation'
                    else:
                        assert message.startswith('UNCHANGED:'),message
                        assert output.read_bytes()==original,'fallback changed bytes'
                    executable=work/(key+'-'+label+('.exe' if win else ''))
                    output.rename(executable)
                    assert run([executable]).strip()=='HELPER_RUNTIME_PASS'
                    assert set(parent.glob('.mccompact-*'))=={foreign},'owned workspace leaked'
                    assert (foreign/'sentinel').read_bytes()==b'foreign data'
                    result[key+'-'+label]=message.strip()
            # Distinct outputs in one directory must not share a workspace.
            processes=[]
            for index in range(3):
                output=parent/('parallel-'+str(index)+'.exe')
                processes.append((output,subprocess.Popen([str(helper),argument(source),argument(output),current_objcopy],cwd=work,stdout=subprocess.PIPE,stderr=subprocess.PIPE)))
            for output,process in processes:
                stdout,stderr=process.communicate(timeout=60)
                assert process.returncode==0 and stdout.decode('utf-8').startswith('COMPACT '),(stdout,stderr)
                assert run([output]).strip()=='HELPER_RUNTIME_PASS'
                assert win or output.stat().st_mode&0o777==source.stat().st_mode&0o777
            assert set(parent.glob('.mccompact-*'))=={foreign},'parallel workspace leaked'
            result[parent_label+'-parallel']=len(processes)
        # Existing output is never ours; reject without changing its contents.
        output=work/'occupied-file';output.write_bytes(b'foreign data')
        p=subprocess.run([str(helper),str(source),str(output),objcopy],cwd=work,capture_output=True,timeout=60)
        assert p.returncode!=0 and output.read_bytes()==b'foreign data'
        if not win:
            # Arrange an exact PID collision before exec, without a timing race.
            for directory in (False,True):
                def occupy():
                    path=work/('.mccompact-'+str(os.getpid()))
                    if directory:
                        path.mkdir();path=path/'sentinel'
                    path.write_bytes(b'foreign data')
                output=work/('collision-dir' if directory else 'collision-file')
                p=subprocess.Popen([str(helper),str(source),str(output),objcopy],cwd=work,stdout=subprocess.PIPE,stderr=subprocess.PIPE,preexec_fn=occupy)
                stdout,stderr=p.communicate(timeout=60)
                foreign=work/('.mccompact-'+str(p.pid))
                sentinel=foreign/'sentinel' if directory else foreign
                assert p.returncode==0 and b'UNCHANGED: cannot create temporary directory' in stdout,(stdout,stderr)
                assert sentinel.read_bytes()==b'foreign data'
                assert output.read_bytes()==original and output.stat().st_mode&0o777==0o751
            result['collision-file-and-directory']='preserved'
        assert source.read_bytes()==original

        return result

def verify_helper(toolchain: Path) -> dict:
    toolchain=toolchain.resolve()
    win=os.name=='nt'
    relative=Path('bin/x86_64-win64' if win else 'bin')
    filename='mccompact.exe' if win else 'mccompact'
    compilername='ppcx64.exe' if win else 'ppcx64'
    record=dict(line.split('=',1) for line in (toolchain/'profile.txt').read_text().splitlines() if '=' in line)
    expected=record['compact_helper_sha256']
    result={}
    for profile in ('product','ide'):
        base=toolchain if profile=='product' else toolchain/'ide'
        compiler=(base/relative/compilername).resolve(strict=True)
        helper=(compiler.parent/filename).resolve(strict=True)
        assert helper.is_relative_to(base.resolve()),(profile,'helper escaped the SDK',helper)
        digest=hashlib.sha256(helper.read_bytes()).hexdigest()
        assert digest==expected,(profile,'installed helper does not match profile record',digest,expected)
        output=subprocess.check_output([str(helper),'--version'],text=True,timeout=10).strip()
        assert output=='MoonCompiler compact DWARF helper 1',(profile,output)
        result[profile]=dict(compiler=str(compiler),helper=str(helper),sha256=digest,version=output)
    result['paths']=verify_paths(Path(result['product']['compiler']),Path(result['product']['helper']))
    return result

if __name__=='__main__':
    ap=argparse.ArgumentParser(__doc__);ap.add_argument('--toolchain',type=Path,required=True)
    args=ap.parse_args();print(json.dumps(verify_helper(args.toolchain),indent=2))
