import json,struct,subprocess,sys,tempfile
from pathlib import Path
from register import register
with tempfile.TemporaryDirectory() as tmp:
    home=Path(tmp)
    host=home/'Host'
    subprocess.run(['swiftc','-DHOST_TEST','-parse-as-library','Browsers/Host.swift','-o',str(host)],check=True)
    register(home,host)
    assert len(list(home.rglob('*.json')))==4
    for url,expected in [('https://example.org/a?q=a&b=3#h',True),('magnet:?xt=urn:btih:test',True),('file:///private',False),('javascript:alert(1)',False),('https://name:pass@example.org',False),('http://example.org/\n',False),('https://example.org/'+'x'*20000,False)]:
        data=json.dumps(dict(url=url)).encode()
        out=subprocess.check_output([host],input=struct.pack('=I',len(data))+data)
        assert struct.unpack('=I',out[:4])[0]==len(out)-4 and json.loads(out[4:])['ok']==expected
    print('PASS native message framing, routing, rejection, registration')
