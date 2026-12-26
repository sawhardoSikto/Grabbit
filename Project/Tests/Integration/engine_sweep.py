"""Measure actual concurrent requests and connections, including the initial probe."""
from server import Server, SIZE, FIXTURE
from pathlib import Path
import sys,tempfile,time,subprocess,hashlib
sha=hashlib.sha256(FIXTURE).hexdigest()
print('workers,peak_requests,distinct_ports_including_probe,elapsed_ms,sha256_match')
with Server() as s,tempfile.TemporaryDirectory() as tmp:
    for n in [1,2,4,8,16]:
        key='bench_engine_'+str(n)
        out=Path(tmp)/key
        t=time.monotonic()
        result=subprocess.run([sys.argv[1],'get',s.url+'/'+key,'--connections',str(n),'--sha256',sha,
                        '-o',str(out),'--state',tmp+'/state'],capture_output=True,text=True,timeout=30)
        assert result.returncode==0,result.stderr
        assert out.read_bytes()==FIXTURE
        print(n,s.peak[key],len(s.ports[key]),round(1000*(time.monotonic()-t)),True,sep=',',flush=True)
