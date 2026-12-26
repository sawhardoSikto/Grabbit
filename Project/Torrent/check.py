"""Local synthetic two-peer integration check. No tracker or DHT."""
import tempfile, time, threading, queue, os, hashlib
from pathlib import Path
import worker
try: import libtorrent as lt
except ImportError: lt=worker.load_binding()
def check(root,magnet):
    src=root/'source';src.mkdir()
    data=os.urandom(1024*1024)
    (src/'one.bin').write_bytes(data)
    (src/'two.bin').write_bytes(os.urandom(65536))
    fs=lt.file_storage()
    lt.add_files(fs,str(src))
    torrent=lt.create_torrent(fs,16384)
    lt.set_piece_hashes(torrent,str(root))
    raw=lt.bencode(torrent.generate())
    meta=root/'test.torrent';meta.write_bytes(raw)
    seed=lt.session({'enable_ip_notifier':False,'enable_dht':False,'enable_upnp':False,'enable_natpmp':False,'enable_lsd':False,
                     'listen_interfaces':'127.0.0.1:0'})
    info=lt.torrent_info(str(meta))
    p=lt.add_torrent_params();p.ti=info;p.save_path=str(root)
    p.flags=lt.torrent_flags.seed_mode
    h=seed.add_torrent(p)
    h.unset_flags(lt.torrent_flags.auto_managed);h.resume()
    for _ in range(150):
        if h.status().is_seeding:break
        time.sleep(.05)
    assert h.status().is_seeding,(h.status().state,h.status().errc.message(),h.status().paused,h.status().progress)
    target=root/'target'
    commands=queue.Queue()
    events=queue.Queue()
    worker.send=lambda **event: events.put(event)
    req={'source':lt.make_magnet_uri(info) if magnet else str(meta),'folder':str(target)}
    t=threading.Thread(target=worker.run,args=(lt,req,commands,('127.0.0.1',seed.listen_port())),daemon=True)
    t.start()
    try:
        event=events.get(timeout=25)
        assert len(event['files'])==2
        i=next(row['id'] for row in event['files'] if row['name'].endswith('one.bin'))
        start={'op':'start','ids':[i],'up':40,'down':128,'seed':False}
        commands.put(start)
        paused=False
        for _ in range(75):
            ev=events.get(timeout=12); print(ev,flush=True)
            if ev['state']=='Complete':break
            if ev['state']=='Paused':
                commands.put(dict(start,down=0,seed=True))
            elif ev['state']=='Seeding':
                commands.put(dict(start,op='limits'))
            elif ev.get('done',0)>0 and not paused:
                commands.put({'op':'pause'});paused=True
        assert (target/'source/one.bin').read_bytes()==data
        assert not (target/'source/two.bin').exists()
        assert ev['state']=='Complete'
        print('PASS', 'magnet' if magnet else 'torrent',hashlib.sha256(data).hexdigest())
    finally:
        commands.put({'op':'close'});t.join(timeout=6)
    assert not t.is_alive()
    if not magnet:
        events=queue.Queue()
        commands=queue.Queue()
        req['restore']=True
        t=threading.Thread(target=worker.run,args=(lt,req,commands,('127.0.0.1',seed.listen_port())),daemon=True)
        t.start()
        try:
            assert events.get(timeout=15)['state']=='Choose files'
            commands.put(start)
            for _ in range(30):
                if events.get(timeout=8)['state']=='Complete':break
            else: raise AssertionError('Recheck did not finish')
            assert (target/'source/one.bin').read_bytes()==data
            print('PASS reopened torrent rechecked without overwriting selected file')
        finally:
            commands.put({'op':'close'});t.join(timeout=6)
for mode in (False,True):
    with tempfile.TemporaryDirectory() as d:check(Path(d),mode)
