"""Build standalone Mac helpers. Invoked on the builder Mac only."""
import hashlib, json, os, platform, plistlib, shutil, subprocess, sys, tarfile, tempfile, zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CACHE = ROOT / 'Build' / 'Cache'
CPUS = {'arm64':'aarch64', 'x86_64':'x86_64'}
signed = any(os.environ.get(k)=='1' for k in ('GRABBIT_SPARKLE','GRABBIT_SIGN'))
tools = ('yt-dlp','deno','ffmpeg','ffprobe')

def run(*args, **kw):
    subprocess.run(list(map(str,args)), check=True, **kw)

def digest(path):
    h = hashlib.sha256()
    with path.open('rb') as f:
        for block in iter(lambda: f.read(1024*1024), b''):
            h.update(block)
    return h.hexdigest()

def fetch(url, expected):
    CACHE.mkdir(exist_ok=True,parents=True)
    output = CACHE / expected
    if output.is_file() and digest(output)==expected: return output
    print('Downloading',url.rsplit('/',1)[-1],flush=True)
    with tempfile.TemporaryDirectory(dir=CACHE) as d:
        f = Path(d)/'download'
        run('/usr/bin/curl','--disable','--fail','--show-error','--location','--proto','=https',
            '--proto-redir','=https','--retry','3','--connect-timeout','30','--max-time','900','-o',f,url)
        if digest(f)!=expected: raise ValueError('Checksum failure: '+url)
        f.replace(output)
    return output

def pins():
    p = json.loads((ROOT/'Mac/python.json').read_text())
    p.update({k:v for k,v in json.loads((ROOT/'Torrent/wheels.json').read_text()).items() if k.endswith('cp312')})
    p['yt-dlp'] = ['https://github.com/yt-dlp/yt-dlp/releases/download/2026.12.12/yt-dlp_macos',
                   '1f5896e8d8f6a29c97ce1b9831923284cbe852d086a52b9d7286065e5bbed619']
    p['ffmpeg'] = ['https://ffmpeg.org/releases/ffmpeg-8.1.4.tar.xz',
                   '8155bdaf6640bfcec206d543a152832d1737a225eb64edf7d9e4f912f0f04bac']
    for arch,h in [('aarch64','ca251cc3a3e5372d6e3e45fe897f618b85b810996d23397d5c07c2581e7d0b85'),
                   ('x86_64','23cf3f22b41bed39eb3b417f75420125241a6813f82d2e13c582b3d7da54f26c')]:
        p['deno-'+arch]=['https://github.com/denoland/deno/releases/download/v2.9.10/deno-'+arch+'-apple-darwin.zip',h]
    return p

def runtime(files,res,cpu):
    dest = res/('Runtime-'+cpu)
    with tarfile.open(files[CPUS[cpu]],'r:gz') as src:
        for m in src:
            if not m.isfile() or not m.name.startswith('python/'): continue
            rel = Path(m.name[7:])
            if rel.is_absolute() or '..' in rel.parts: raise ValueError(m.name)
            if str(rel) not in ('bin/python3.12','lib/libpython3.12.dylib'):
                if not str(rel).startswith('lib/python3.12/'): continue
                if any(part in ('site-packages','__pycache__','test','idlelib','tkinter','turtledemo')
                       for part in rel.parts) or rel.name.startswith('_tkinter'): continue
                if rel.suffix not in ('.py','.so','.txt','.pem','.pickle','.json','.dat'): continue
            out = dest/rel
            out.parent.mkdir(parents=True,exist_ok=True)
            with src.extractfile(m) as f, out.open('wb') as target: shutil.copyfileobj(f,target)
            out.chmod(0o755 if rel.name=='python3.12' or rel.suffix in ('.so','.dylib') else 0o644)
    for major in ('14','15'):
        tag=major+cpu+'cp312'
        with zipfile.ZipFile(files[tag]) as archive: archive.extractall(res/'Bindings'/tag)
    return dest/'bin/python3.12'

def build_cpu(files,stage,res,cpu):
    arch=CPUS[cpu]
    d=stage/cpu
    d.mkdir()
    with zipfile.ZipFile(files['deno-'+arch]) as z: z.extract('deno',d)
    run('xcrun','swiftc','-target',cpu+'-apple-macosx14.0','-parse-as-library','-O',
        ROOT/'Browsers/Host.swift','-o',d/'GrabbitHost')
    print('Building FFmpeg for',cpu,'…',flush=True)
    run('/usr/bin/tar','-xf',files['ffmpeg'],'-C',d)
    src=d/'ffmpeg-8.1.4'
    # A relative compiler path also works when the Finder folder contains spaces.
    cc=src/'mac-clang'
    cc.write_text('#!/bin/sh\nexec /usr/bin/xcrun --sdk macosx clang -arch '+cpu+' -mmacosx-version-min=14.0 "$@"\n')
    cc.chmod(0o755)
    log=ROOT/'Build'/('FFmpeg-'+cpu+'.log')
    with log.open('w') as out:
        try:
            run('/bin/bash',ROOT/'Mac/BuildFFmpeg.sh',d,'--cc=./mac-clang','--enable-cross-compile',
                '--target-os=darwin','--arch='+arch,'--disable-asm','--disable-inline-asm',
                cwd=src,stdout=out,stderr=subprocess.STDOUT)
        except subprocess.CalledProcessError:
            print(log.read_text(errors='replace')[-1800:],flush=True)
            raise
    shutil.copyfile(src/'COPYING.LGPLv2.1',res/'FFmpeg-LICENSE.txt')

def sign(path,entitlements=None):
    args=['/usr/bin/codesign','--force']
    if signed:
        args+=['--options','runtime','--timestamp','--sign',os.environ['DEVELOPER_ID']]
        if entitlements: args+=['--entitlements',entitlements]
    else: args+=['--timestamp=none','--sign','-']
    run(*args,path,stdout=subprocess.DEVNULL)

def assemble(app):
    os.umask(0o022)
    res=app/'Contents/Resources'
    helpers=app/'Contents/Helpers'
    helpers.mkdir()
    sources=pins()
    files={k:fetch(*pair) for k,pair in sources.items()}
    (res/'Components.json').write_text(json.dumps(sources,indent=2))
    shutil.copyfile(ROOT/'Mac/BuildFFmpeg.sh',res/'FFmpeg-build.txt')
    shutil.copytree(ROOT/'Mac/Notices',res/'Notices')
    for browser in ('Chromium','Firefox'):
        shutil.copytree(ROOT/'Browsers'/browser,res/'Browsers'/browser,ignore=shutil.ignore_patterns('.*','__pycache__'))
    shutil.copyfile(ROOT/'Browsers/register.py',res/'Browsers/register.py')
    shutil.copyfile(files['yt-dlp'],helpers/'yt-dlp')
    with tempfile.TemporaryDirectory(prefix='grabbit-',dir='/tmp') as tmp:
        stage=Path(tmp)
        for cpu in CPUS:
            py=runtime(files,res,cpu)
            run('lipo','-verify_arch',cpu,py)
            build_cpu(files,stage,res,cpu)
        for tool in ('deno','ffmpeg','ffprobe','GrabbitHost'):
            run('lipo','-create',*(stage/cpu/tool for cpu in CPUS),'-output',helpers/tool)
        jit=stage/'jit.plist'
        jit.write_bytes(plistlib.dumps({'com.apple.security.cs.allow-jit':True}))
        for path in helpers.iterdir():
            run('lipo','-verify_arch',*CPUS,path)
            path.chmod(0o755)
            if path.name=='yt-dlp':
                # Preserve an upstream signature on the self-extracting universal executable.
                desc=subprocess.run(['codesign','-dv',str(path)],capture_output=True)
                if desc.returncode==0 and (not signed or b'Authority=Developer ID Application:' in desc.stderr):
                    run('codesign','--verify','--strict',path)
                    continue
            sign(path,jit if path.name=='deno' else None)
    for path in sorted(res.rglob('*')):
        if path.is_file() and (path.suffix in ('.so','.dylib') or path.name=='python3.12'):
            sign(path)
    (res/'BundledMedia.sha256').write_text(''.join(digest(helpers/k)+'  '+k+'\n' for k in tools))
    print('Checking helpers on the build Mac…',flush=True)
    for tool in tools:
        run(helpers/tool,'--version' if tool in ('yt-dlp','deno') else '-version',stdout=subprocess.DEVNULL)
    py=res/('Runtime-'+platform.machine())/'bin/python3.12'
    run(py,'-I','-B','-c','import runpy,sys; print(runpy.run_path(sys.argv[1])["load_binding"]().version)',res/'worker.py')

if __name__=='__main__':
    if sys.platform!='darwin': sys.exit('This builder runs on macOS.')
    assemble(Path(sys.argv[1]).resolve())
