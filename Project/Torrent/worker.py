"""One private stdio channel per job. No HTTP control port or external commands from peers."""
import os, sys, time, json, shutil, hashlib, tempfile, platform, zipfile, subprocess
from pathlib import Path
from urllib.parse import urlsplit
import threading, queue

def load_binding():
    major=int(platform.mac_ver()[0].split('.')[0])
    tag=str(min(major,15))+platform.machine()+'cp%d%d'%sys.version_info[:2]
    bundled=Path(__file__).with_name('Bindings')
    if bundled.is_dir():
        location=bundled/tag
        if not location.is_dir(): raise ValueError('Unsupported system or missing torrent helper')
        sys.path.insert(0,str(location))
        try:
            import libtorrent
            return libtorrent
        finally:
            sys.path.pop(0)
    pins=json.loads(Path(__file__).with_name('wheels.json').read_text())
    if tag not in pins:
        raise ValueError('Unsupported Python')
    url,expected=pins[tag]
    base=Path.home()/'Library/Application Support/Grabbit/Torrent'
    base.mkdir(mode=0o700,parents=True,exist_ok=True)
    archive=base/(expected+'.whl')
    if not archive.exists():
        with tempfile.NamedTemporaryFile(dir=base,delete=False) as f:
            tmp=Path(f.name)
        try:
            subprocess.run(['/usr/bin/curl','--disable','-fsSL','--proto','=https','--proto-redir','=https',
                            '--max-time','120','--retry','2','-o',str(tmp),url],check=True)
            if hashlib.sha256(tmp.read_bytes()).hexdigest()!=expected: raise ValueError()
            tmp.replace(archive)
        finally:
            tmp.unlink(missing_ok=True)
    import io
    data=archive.read_bytes()
    if hashlib.sha256(data).hexdigest()!=expected: raise ValueError()
    with tempfile.TemporaryDirectory() as stage:
        with zipfile.ZipFile(io.BytesIO(data)) as z: z.extractall(stage)
        sys.path.insert(0,stage)
        import libtorrent
        sys.path.pop(0)
        return libtorrent

def inventory(ti,root):
    fs=ti.files()
    if not 0 < fs.num_files() <= 5000: raise ValueError()
    rows=[]; names=set()
    for i in range(fs.num_files()):
        flags=fs.file_flags(i)
        name=fs.file_path(i)
        if flags & fs.flag_symlink or len(name)>1024 or name.casefold() in names: raise ValueError()
        names.add(name.casefold())
        p=root
        for c in name.split('/'):
            if c in ('','.','..') or any(ord(a)<32 or a in ':\\' for a in c): raise ValueError()
            p=p/c
            if p.is_symlink(): raise ValueError()
        if p.exists() and (not p.is_file() or p.stat().st_nlink!=1): raise ValueError()
        if not flags & fs.flag_pad_file: rows.append(dict(id=i,name=name,size=fs.file_size(i)))
    if not rows: raise ValueError()
    return rows

def quarantine(path):
    if sys.platform!='darwin': return
    if path.is_symlink() or not path.is_file(): raise ValueError()
    os.setxattr(path,'com.apple.quarantine',('0081;%x;Grabbit;'%int(time.time())).encode(),follow_symlinks=False)

def send(**data):
    print(json.dumps(data,separators=(',',':')),flush=True)

def run(lt,request,commands,loopback=None):
    source=request['source']
    root=Path(request['folder'])
    if not root.is_absolute() or root.is_symlink(): raise ValueError()
    if root.exists() and not request.get('restore',False):raise ValueError()
    if not root.exists(): root.mkdir(mode=0o700)
    magnet=source.startswith('magnet:?')
    if magnet:
        if len(source)>16384: raise ValueError()
        p=lt.parse_magnet_uri(source)
        p.peers=[]; p.url_seeds=[]; p.http_seeds=[]
    else:
        file=Path(source)
        if file.suffix.lower()!='.torrent' or not file.is_file() or file.stat().st_size>16000000: raise ValueError()
        p=lt.add_torrent_params()
        p.ti=lt.torrent_info(str(file))
        inventory(p.ti,root)
    p.save_path=str(root)
    flags=lt.torrent_flags
    p.flags &= ~flags.auto_managed
    p.flags |= flags.upload_mode | flags.paused
    settings={'enable_upnp':False,'enable_natpmp':False,'enable_lsd':False,'enable_dht':not bool(loopback),
              'listen_interfaces':'127.0.0.1:0' if loopback else '0.0.0.0:0','user_agent':'Grabbit/0.8',
              'ssrf_mitigation':True,'validate_https_trackers':True}
    if loopback: settings['enable_ip_notifier']=False
    ses=lt.session(settings)
    h=ses.add_torrent(p)
    if magnet:
        h.resume()
        if loopback: h.connect_peer(loopback)
        deadline=time.monotonic()+180
        while not h.status().has_metadata:
            if time.monotonic()>deadline: raise TimeoutError()
            try:
                cmd=commands.get(timeout=.25)
                if cmd['op']=='close':return
            except queue.Empty: pass
        h.pause()
    ti=h.torrent_file()
    rows=inventory(ti,root)
    trackers=sorted(set(urlsplit(a['url']).hostname or '' for a in h.trackers()))[:20]
    send(state='Choose files',files=rows,trackers=trackers,title=ti.name())
    last_activity=time.monotonic()
    running=False; seeding=False; wanted=[]; finished=False
    while True:
        try:
            cmd=commands.get(timeout=0.7 if running else None)
            op=cmd['op']
            if op=='close': h.pause(); return
            if op=='pause':
                h.pause();running=False;send(state='Paused');continue
            if op=='start':
                ids=set(cmd['ids'])
                wanted=[x for x in rows if x['id'] in ids]
                if not wanted: raise ValueError()
                inventory(ti,root)
                needed=sum(max(0,x['size']-((root/x['name']).stat().st_size if (root/x['name']).exists() else 0)) for x in wanted)
                if needed>shutil.disk_usage(root).free:
                    send(state='Insufficient disk space');continue
                h.prioritize_files([4 if i in ids else 0 for i in range(ti.num_files())])
                h.unset_flags(flags.upload_mode)
                running=True;finished=False;last_activity=time.monotonic()
            if op in ('start','limits'):
                h.set_download_limit(min(1000000,max(0,int(cmd['down'])))*1024)
                h.set_upload_limit(min(1000000,max(0,int(cmd['up'])))*1024)
                seeding=cmd['seed']
                if op=='start':
                    h.resume()
                    if loopback:h.connect_peer(loopback)
                    time.sleep(.15)
        except queue.Empty: pass
        if not running: continue
        s=h.status()
        if s.errc.value(): raise OSError()
        state='Checking' if s.state in (s.checking_files,s.checking_resume_data) else 'Downloading'
        total=sum(x['size'] for x in wanted)
        progress=h.file_progress()
        done=sum(progress[x['id']] for x in wanted)
        if s.is_finished and done>=total and state!='Checking':
            if not finished:
                for x in rows:
                    path=root/x['name']
                    if path.exists():quarantine(path)
                finished=True
            state='Seeding' if seeding else 'Complete'
            if not seeding: h.pause();running=False
        if s.download_payload_rate or s.upload_payload_rate or state=="Checking":
            last_activity=time.monotonic()
        send(state=state,done=done,total=total,peers=s.num_peers,seeds=s.num_seeds,
             uploaded=s.total_payload_upload,received=s.total_payload_download,
             stalled=running and time.monotonic()-last_activity>=30,
             down=s.download_payload_rate,up=s.upload_payload_rate)

def main():
    os.umask(0o077)
    sys.stdin=open(0,'rb',buffering=0,closefd=False)
    request=json.loads(sys.stdin.readline())
    commands=queue.Queue()
    def reader():
        try:
            for line in sys.stdin: commands.put(json.loads(line))
        finally:commands.put({'op':'close'})
    threading.Thread(target=reader,daemon=True).start()
    try:lt=load_binding()
    except Exception:
        send(state='Setup failed. Reinstall Grabbit from the disk image.' if Path(__file__).with_name('Bindings').is_dir()
             else 'Setup failed. Check internet and Apple Python 3.9–3.13.')
        return
    try:run(lt,request,commands)
    except TimeoutError: send(state='No magnet metadata within 3 minutes. Retry with active peers.')
    except Exception: send(state='Torrent failed. Check the source, file paths and free space.')
if __name__=='__main__': main()
