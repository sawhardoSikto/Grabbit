import subprocess,sys,shutil,time,concurrent.futures
from server import Server,SIZE
probe=sys.argv[1]
print('transport,workers,peak_requests,distinct_client_ports,elapsed_ms')
with Server() as s:
    for n in [1,2,4,8,16]:
        for mode in ['URLSession','curl']:
            key='bench'+mode+str(n)
            url=s.url+'/'+key
            t=time.monotonic()
            if mode=='URLSession':
                subprocess.run([probe,url,str(n),str(SIZE)],check=True)
            else:
                def part(i):
                    r='%d-%d'%(SIZE*i//n,SIZE*(i+1)//n-1)
                    subprocess.run(['curl','-q','-fsS','--noproxy','*','-r',r,url,'-o','/dev/null'],check=True)
                with concurrent.futures.ThreadPoolExecutor(n) as pool: list(pool.map(part,range(n)))
            print(mode,n,s.peak[key],len(s.ports[key]),round((time.monotonic()-t)*1000),sep=',',flush=True)
