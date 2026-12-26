import subprocess,os,sys
from server import Server
with Server() as s:
    command=sys.argv[1:] or ['swift','test']
    subprocess.run(command,check=True,env=dict(os.environ,GRABBIT_FIXTURE=s.url))
