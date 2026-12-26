import sys,base64,hashlib,json,os
from pathlib import Path
base=Path(__file__).resolve().parent
pub=base64.b64decode(json.loads((base/'Chromium/manifest.json').read_text())['key'])
ext=''.join(chr(97+int(c,16)) for c in hashlib.sha256(pub).hexdigest()[:32])
name='com.grabbit.desktop'
def register(home,binary,chrome_only=False):
    assert binary.is_absolute() and binary.exists()
    for root in ['Google/Chrome','Microsoft Edge','BraveSoftware/Brave-Browser','Mozilla']:
        if chrome_only and root != 'Google/Chrome': continue
        folder=home/'Library/Application Support'/root/'NativeMessagingHosts'
        folder.mkdir(parents=True,exist_ok=True)
        p=folder/(name+'.json')
        m=dict(name=name,description='Review a link in Grabbit',type='stdio',path=str(binary))
        if root=='Mozilla':m.update(allowed_extensions=['grabbit@grabbit.local'])
        else:m.update(allowed_origins=['chrome-extension://'+ext+'/'])
        if p.is_symlink(): raise ValueError('Cannot register on a symlink')
        if p.exists() and json.loads(p.read_text()).get('name')!=name:raise ValueError('Host conflict')
        p.write_text(json.dumps(m,indent=2))
    print('Chromium extension ID',ext)
if __name__=='__main__':
    os.umask(0o077)
    register(Path.home(),Path(sys.argv[1]),'--chrome-only' in sys.argv[2:])
