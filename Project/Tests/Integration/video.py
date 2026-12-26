"""Serve generated color bars with digital silence over local HTTP."""
import os, sys, threading, functools, pathlib, subprocess
from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler
folder=pathlib.Path(__file__).parent/'media'
class Quiet(SimpleHTTPRequestHandler):
    def log_message(self,*args): pass
with ThreadingHTTPServer(('127.0.0.1',0),functools.partial(Quiet,directory=str(folder))) as srv:
    threading.Thread(target=srv.serve_forever,daemon=True).start()
    env=dict(os.environ, GRABBIT_MEDIA_URL='http://127.0.0.1:%d/'%srv.server_port)
    command=sys.argv[1:] or ['swift','test','--filter','MediaFlow']
    subprocess.run(command,check=True,env=env,timeout=300)
    srv.shutdown()
