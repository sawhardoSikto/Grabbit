const assert=require('node:assert/strict'), fs=require('node:fs'),vm=require('node:vm');
(async()=>{
  for (const dir of ['Chromium','Firefox','Safari']){
    let click,link,installed,created,requests=[];
    const m=JSON.parse(fs.readFileSync('Browsers/'+dir+'/manifest.json'));
    assert.equal(m.manifest_version,3);
    const api={runtime:{onInstalled:{addListener:f=>installed=f},
      sendNativeMessage:async(name,data)=>{requests.push([name,data.url]);return {ok:true}}},
      action:{onClicked:{addListener:f=>click=f},setTitle:async()=>{},setBadgeText:async()=>{}},
      contextMenus:{removeAll:f=>f(),create:v=>created=v,onClicked:{addListener:f=>link=f}}};
    vm.runInNewContext(fs.readFileSync('Browsers/'+dir+'/background.js','utf8'),dir==='Chromium'?{chrome:api,URL}:{browser:api,URL});
    assert.equal(m.action.default_popup,'popup.html');
    const links={URL};
    vm.createContext(links);
    vm.runInContext(fs.readFileSync('Browsers/'+dir+'/links.js','utf8'),links);
    assert.equal(links.grabbitPage('https://www.youtube.com/watch?v=demo&list=mix'),'https://www.youtube.com/watch?v=demo');
    assert.equal(links.grabbitPage('file:///test'),'');
    assert.equal(links.grabbitPage('https://user:p@example.org'),'');
    assert.equal(links.grabbitReview('https://example.org/a?x=1&y=2'),'grabbit://review?url=https%3A%2F%2Fexample.org%2Fa%3Fx%3D1%26y%3D2');
    installed();assert.equal(created.id,'grabbit');
    const sendLink=raw=>link({menuItemId:'grabbit',linkUrl:raw.url},{id:1});
    await sendLink({url:'https://example.com/',id:1});
    await sendLink({url:'file:///bad',id:2});
    await sendLink({url:'https://user:pass@example.com/',id:3});
    link({menuItemId:'grabbit',linkUrl:'magnet:?xt=abc'},{id:1});
    assert.deepEqual(requests,[['com.grabbit.desktop','https://example.com/'],['com.grabbit.desktop','magnet:?xt=abc']]);
    console.log('PASS simulated browser events',dir);
  }
})().catch(e=>{console.error(e);process.exit(1)});
