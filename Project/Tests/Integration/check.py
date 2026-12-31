import hashlib, os, signal, subprocess, sys, tempfile, time, sqlite3, json
from pathlib import Path
from server import Server, SIZE, FIXTURE

binpath = str(Path(sys.argv[1]).resolve())
sha = hashlib.sha256(FIXTURE).hexdigest()
count=0
def ok(label):
    global count
    count+=1
    print('PASS',label,flush=True)
def command(link,name,*more):
    return [binpath,'get',s.url+'/'+link,'-o',str(root/name),'--state',str(root/'state'),*more]
def call(link,name,*args,fail=None,env=None):
    p=subprocess.run(command(link,name,*args),capture_output=True,text=True,timeout=35,env=env)
    if fail:
        assert p.returncode==1 and fail.lower() in p.stderr.lower(),(p.returncode,p.stderr)
    else:
        assert p.returncode==0,(link,p.stderr)
        path=root/name
        assert path.read_bytes()==(b'' if link=='empty' else FIXTURE),name
        assert not (root/(name+'.grabbit')).exists()
        if sys.platform=='darwin': assert os.getxattr(path,'com.apple.quarantine')
    return p
def start(name):
    p=subprocess.Popen(command('kill',name,'--connections','1','--sha256',sha),
                       stderr=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
    while True:
        line=p.stderr.readline()
        assert line,('failed to start',p.wait())
        if line.startswith('downloading'): break
    return p
def cursor():
    with sqlite3.connect(root/'state'/'grabbit.sqlite') as db:
        data=db.execute('SELECT state FROM jobs WHERE id=?',(hashlib.sha256(str(root/'recover').encode()).hexdigest(),)).fetchone()
        return json.loads(data[0])['spans'][0]['cursor'] if data else 0

with Server() as s, tempfile.TemporaryDirectory() as folder:
    root=Path(folder).resolve()
    info=subprocess.check_output([binpath,'inspect',s.url+'/ok','--state',folder+'/state'],text=True)
    assert 'Demo file.bin' in info and 'resumable' in info and str(SIZE) in info,info
    ok('preview and UTF-8 filename')
    for mode in ['ok','plain','unknown','weak','date','empty','redirect','drop']:
        call(mode,mode,'--sha256',sha if mode!='empty' else hashlib.sha256(b'').hexdigest())
        if mode in ['plain','unknown','weak']: assert s.calls[mode][-1][0]==''
        if mode=='date': assert '1994' in s.calls[mode][-1][2]
        if mode=='drop': assert len(s.calls[mode])>9
        ok(mode+' • byte equality')
    call('drop96','drop96','--connections','1','--sha256',sha)
    assert len(s.calls['drop96'])==3,s.calls['drop96']
    assert s.calls['drop96'][2][0].startswith('bytes='+str(61*65536)+'-'),s.calls['drop96']
    ok('resume exactly at 95.31% with matching file digest')
    for code in ['429','503']:
        call(code,code)
        assert s.calls[code][1][1]-s.calls[code][0][1]>=0.98
        ok('Retry-After '+code)
    for path,err in [('bad','invalid range'),('change','changed'),('ignored','range'),('html','login page'),
                     ('login','403'),('hls','playlist')]:
        call(path,path,fail=err)
        assert not (root/path).exists()
        ok('refusal • '+path)
    env=dict(os.environ,GRABBIT_AUTHORIZATION='Bearer test')
    call('private','authorized',env=env)
    with Server() as other:
        s.target=other.url+'/ok'
        call('cross','cross',env=env)
        assert all(v[3] is None for v in other.calls['ok'])
    ok('credentials and cross-origin stripping')
    call('ok','md5','--md5',hashlib.md5(FIXTURE).hexdigest())
    call('ok','digest','--sha256','0'*64,fail='checksum mismatch')
    assert not (root/'digest').exists() and (root/'digest.grabbit').exists()
    ok('MD5 compatibility, mismatched SHA-256 blocked')
    (root/'existing').write_text('keep')
    call('ok','existing',fail='exists')
    assert (root/'existing').read_text()=='keep'
    (root/'symlink.grabbit').symlink_to(root/'existing')
    call('ok','symlink',fail='partial')
    assert (root/'existing').read_text()=='keep'
    ok('collision and symlink protection')
    call('skew','skew','--connections','2')
    assert len(s.calls['skew'])>3 and s.peak['skew']>=2
    ranges=sorted(tuple(map(int,row[0].removeprefix("bytes=").split("-"))) for row in s.calls["skew"][1:])
    assert ranges[0][0]==0 and ranges[-1][1]==SIZE-1 and all(a[1]+1==b[0] for a,b in zip(ranges,ranges[1:])),ranges
    ok('live tail reassignment with no overlapping requests')
    t=time.monotonic()
    call('ok','rate','--global-limit',str(SIZE),'--limit',str(SIZE*2))
    assert time.monotonic()-t>=.96
    ok('shared rate limit')
    for sig in [signal.SIGINT,signal.SIGKILL,signal.SIGKILL]:
        prev=cursor()
        p=start('recover')
        try:
            if sig==signal.SIGINT:
                time.sleep(.16)
                call('kill','recover',fail='active')
            else:
                deadline=time.monotonic()+5
                while cursor()<=prev and time.monotonic()<deadline: time.sleep(.03)
            p.send_signal(sig)
            p.wait(timeout=5)
            assert p.returncode==(130 if sig==signal.SIGINT else -9)
            assert not (root/'recover').exists()
            assert cursor()>prev
            ok('durable pause/kill at offset '+str(cursor()))
        finally:
            if p.poll() is None: p.kill(); p.wait()
    offset=cursor()
    call('kill','recover','--connections','1')
    assert s.calls['kill'][-1][0].startswith('bytes='+str(offset)+'-')
    ok('resumed three interruptions, exact source SHA-256 '+sha)
    p=start('remote')
    time.sleep(.17)
    p.send_signal(signal.SIGINT); p.wait(timeout=6)
    s.rev=2
    call('kill','remote',fail='source changed')
    call('kill','remote','--restart')
    ok('changed ETag requires restart consent')
    p=start('renew')
    time.sleep(.15)
    p.send_signal(signal.SIGINT); p.wait(timeout=6)
    call('new?token=private-test','renew',fail='new URL')
    call('new?token=private-test','renew','--refresh')
    assert b'private-test' not in (root/'state'/'grabbit.sqlite').read_bytes()
    ok('fresh link, saved SHA-256, secret excluded from store')
    print(count,'integration checks passed')
