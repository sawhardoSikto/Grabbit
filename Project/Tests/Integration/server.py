"""Local-only, generated fixtures. No network dependency, accounts or external data."""
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
import hashlib
import threading, time, re, contextlib, collections

BLOCK = bytes(range(256))*256
SIZE = 4*1024*1024
FIXTURE = hashlib.shake_256(b'grabbit-nonrepeating').digest(SIZE)
class Server(ThreadingHTTPServer):
    request_queue_size = 64
    daemon_threads = True
    def __init__(self):
        super().__init__(('127.0.0.1',0), Handler)
        self.url='http://127.0.0.1:'+str(self.server_port)
        self.lock=threading.Lock()
        self.rev=1
        self.calls=collections.defaultdict(list)
        self.active=collections.Counter()
        self.peak=collections.Counter()
        self.ports=collections.defaultdict(set)
    def __enter__(self):
        threading.Thread(target=self.serve_forever, daemon=True).start()
        return self
    def __exit__(self,*args):
        self.shutdown()
        self.server_close()
    def handle_error(self,*args):
        import sys
        if not isinstance(sys.exc_info()[1],ConnectionError): super().handle_error(*args)
class Handler(BaseHTTPRequestHandler):
    protocol_version='HTTP/1.1'
    def log_message(self,*args): pass
    def reply(self,status,headers):
        self.send_response(status)
        for k,v in headers.items(): self.send_header(k,str(v))
        self.end_headers()
    def do_GET(self):
        s=self.server
        p=self.path.split('?')[0].strip('/')
        rng=self.headers.get('Range','')
        with s.lock:
            s.calls[p].append((rng,time.monotonic(),self.headers.get('If-Range'),self.headers.get('Authorization')))
            call=len(s.calls[p])
        if p=='cross': return self.reply(302,{'Location':s.target,'Content-Length':0})
        if p=='redirect': return self.reply(302,{'Location':'/ok','Content-Length':0})
        if p in ('429','503') and call==1: return self.reply(int(p),{'Retry-After':'1','Content-Length':0})
        if p=='login' or (p=='private' and self.headers.get('Authorization')!='Bearer test'):
            return self.reply(403,{'Content-Length':0})
        if p=='html': return self.reply(200,{'Content-Type':'text/html','Content-Length':0})
        if p=='hls': return self.reply(200,{'Content-Type':'application/vnd.apple.mpegurl','Content-Length':0})
        size=0 if p=='empty' else 10*1024**3+65536 if p=='huge' else SIZE
        if rng and not size: return self.reply(416,{'Content-Range':'bytes */0','Content-Length':0})
        start,end=0,size
        tag='"v%d"'%s.rev
        h={'Content-Type':'application/octet-stream','Content-Disposition':"attachment; filename*=UTF-8''Demo%20file.bin",'ETag':tag}
        if p=='weak': h['ETag']='W/'+tag
        if p=='date':
            del h['ETag']
            h['Last-Modified']='Sun, 06 Nov 1994 08:49:37 GMT'
        status=200
        if rng and p not in ('plain','unknown') and not (p=='ignored' and call>1):
            m=re.fullmatch(r'bytes=(\d+)-(\d*)',rng)
            if not m: return self.reply(400,{'Content-Length':0})
            start=int(m[1]); end=min(size,int(m[2])+1 if m[2] else size)
            status=206
            h['Content-Range']='bytes %d-%d/%d'%(start+int(p=='bad' and call>1),end-1,size)
        if p=='unknown': h['Connection']='close'; self.close_connection=True
        else: h['Content-Length']=end-start
        if p=='change' and call>1: h['ETag']='"other"'
        with s.lock:
            s.active[p]+=1
            s.peak[p]=max(s.peak[p],s.active[p])
            s.ports[p].add(self.client_address[1])
        try:
            if p.startswith('bench'): time.sleep(.075)
            self.reply(status,h)
            drop=p=='drop' and call==2
            sent=0
            while start<end:
                if p in ('slow','new','kill'): time.sleep(.035)
                if p=='skew' and start<SIZE//2: time.sleep(.025)
                if p.startswith('bench'): time.sleep(.002)
                at=start%len(BLOCK)
                data=BLOCK[at:at+min(end-start,len(BLOCK))] if p=="huge" else FIXTURE[start:min(end,start+len(BLOCK))]
                self.wfile.write(data)
                start+=len(data)
                sent+=len(data)
                if (drop and sent>=65536) or (p=='drop96' and call==2 and sent>=SIZE*0.95):
                    self.close_connection=True
                    return
        finally:
            with s.lock: s.active[p]-=1
