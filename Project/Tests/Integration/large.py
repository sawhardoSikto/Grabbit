"""Optional real 10 GiB + 64 KiB loopback transfer with independent SHA-256."""
import hashlib,os,tempfile,subprocess,sys,time,shutil
from server import Server,BLOCK
from pathlib import Path
size=10*1024**3+len(BLOCK)
if shutil.disk_usage('.').free < size+512*1024**2: sys.exit('Need at least 11 GiB of free space')
with Server() as server,tempfile.TemporaryDirectory(dir='.') as work:
    out=Path(work)/'big.bin'
    h=hashlib.sha256()
    for i in range(size//len(BLOCK)): h.update(BLOCK)
    print('fixture bytes',size,'sha256',h.hexdigest(),flush=True)
    t=time.monotonic()
    proc=subprocess.Popen([sys.argv[1],'get',server.url+'/huge','--state',work+'/state','-o',str(out),
                           '--sha256',h.hexdigest()],stdout=subprocess.DEVNULL,stderr=subprocess.PIPE,text=True)
    peak=0
    sampled=set()
    for line in proc.stderr:
        if line.startswith('downloading'):
            done=int(line.split()[1].split('/')[0])
            bucket=done//(1024**3)
            try: rss=int(subprocess.check_output(['ps','-o','rss=','-p',str(proc.pid)],stderr=subprocess.DEVNULL))
            except (subprocess.CalledProcessError,ValueError): continue
            peak=max(peak,rss)
            if bucket not in sampled:
                print('bytes',done,'rss_KiB',rss,flush=True)
                sampled.add(bucket)
        else: print(line.strip(),flush=True)
    assert proc.wait()==0 and out.stat().st_size==size
    print('verified, peak sampled RSS KiB',peak,'seconds',round(time.monotonic()-t,2))
