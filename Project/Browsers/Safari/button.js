(() => {
  'use strict';
  const shell = document.createElement('div');
  shell.style.cssText='all:initial;position:fixed!important;z-index:2147483646!important;display:none;pointer-events:none!important;';
  const root=shell.attachShadow({mode:'closed'});
  const style=document.createElement('style');
  style.textContent=`
    .box {display:flex;flex-direction:column;align-items:flex-end;gap:6px;font:13px -apple-system,BlinkMacSystemFont,Arial,sans-serif;color:white}
    button {pointer-events:auto;cursor:pointer;color:inherit;border:0;font:inherit;border-radius:9px;padding:8px 11px;background:#39281f}
    .main {box-sizing:border-box;width:42px;height:42px;padding:0;display:grid;place-items:center;border-radius:14px;
      border:1px solid #ffc08e69;background:linear-gradient(150deg,#533224f5,#1f130ff7 78%);
      box-shadow:0 4px 13px #12070355,inset 0 1px #ffdeb71c;opacity:1;transition:opacity .1s ease-out,transform .16s ease-out}
    .main svg {width:34px;height:34px;pointer-events:none}
    .main:hover,.main:focus-visible {transform:translateY(-1px);border-color:#ffbd80}
    .main.dim:not(:hover):not(:focus-visible) {opacity:.15;transition-duration:260ms}
    @media (prefers-reduced-motion:reduce) {.main {transition:none;transform:none}}
    button:focus-visible {outline:3px solid white} button:hover {filter:brightness(1.1)}
    aside {background:#211710f5;pointer-events:auto;border-radius:10px;padding:9px;box-shadow:0 2px 12px #0005;max-width:220px}
    p {margin:0 0 7px 0;line-height:1.4}
  `;
  const box=document.createElement('div'); box.className='box';
  const main=document.createElement('button'); main.className='main'; main.title='Review this video page in Grabbit';
  main.setAttribute('aria-label','Download with Grabbit');
  const vector=(tag,attrs)=>{
    const element=document.createElementNS('http://www.w3.org/2000/svg',tag);
    for (const [key,value] of Object.entries(attrs)) element.setAttribute(key,value);
    return element;
  };
  const mark=vector('svg',{viewBox:'100 100 824 824','aria-hidden':'true',fill:'none',
    'stroke-linecap':'round','stroke-linejoin':'round'});
  mark.append(vector('path',{d:'M260 560 A256 256 0 0 0 764 560',stroke:'#FF904A','stroke-width':89}),
    vector('path',{d:'M512 234 V568 M393 447 L512 569 L631 447',stroke:'#FFC585','stroke-width':81}));
  for (const [cx,cy,r] of [[241,478,34],[280,360,27],[354,275,20]]) {
    mark.append(vector('circle',{cx,cy,r,fill:'#FF904A'}));
  }
  main.append(mark);
  const note=document.createElement('aside');note.hidden=true;
  const message=document.createElement('p');message.textContent='If Grabbit didn’t open, copy the link and paste it in Add URL.';
  const copy=document.createElement('button');copy.textContent='Copy link';
  const close=document.createElement('button');close.textContent='Close';
  note.append(message,copy,' ',close);box.append(main,note);root.append(style,box);
  let fadeTimer;
  function reveal(){
    clearTimeout(fadeTimer);
    main.classList.remove('dim');
  }
  function fadeLater(){
    reveal();
    fadeTimer=setTimeout(()=>{
      if(note.hidden && !main.matches(':hover,:focus-visible')) main.classList.add('dim');
    },2000);
  }
  main.addEventListener('pointerenter',reveal);
  main.addEventListener('pointerleave',fadeLater);
  main.addEventListener('focus',reveal);
  main.addEventListener('blur',fadeLater);
  let video=null, player=null, current='',frame=0;
  const resize=new ResizeObserver(schedule);
  function schedule(){
    if(!frame) frame=requestAnimationFrame(position);
  }
  function position(){
    frame=0;
    if (!(globalThis.browser || globalThis.chrome)?.runtime?.id) {shell.remove();resize.disconnect();return;}
    if (current!==location.href){current=location.href;note.hidden=true;copy.textContent='Copy link';fadeLater();}
    const yt=location.hostname.endsWith('.youtube.com');
    const fb=location.hostname.endsWith('.facebook.com');
    const eligible=yt ? (location.pathname==='/watch' && new URL(current).searchParams.has('v')) || location.pathname.startsWith('/shorts/') :
      fb ? /^\/(reel\/|watch|[^/]+\/videos\/|videos\/|video\.php)/.test(location.pathname) : /^\/\d+/.test(location.pathname);
    let best=0,pick=null,rect;
    if (eligible && !document.fullscreenElement) {
      for(const el of document.querySelectorAll('video')){
        const b=el.getBoundingClientRect();
        const w=Math.min(b.right,innerWidth)-Math.max(0,b.left);
        const h=Math.min(b.bottom,innerHeight)-Math.max(0,b.top);
        if(w<232 || h<132 || getComputedStyle(el).visibility==='hidden') continue;
        if (w*h>best) {best=w*h;pick=el;rect=b;}
      }
    }
    if (video!==pick) {
      resize.disconnect();video=pick;
      if(video)fadeLater(); else reveal();
      if(video)resize.observe(video);
      player=video?.parentElement;
      if(player)resize.observe(player);
    }
    if(!video){shell.style.setProperty('display','none','important');return;}
    if (!shell.isConnected) document.documentElement.appendChild(shell);
    shell.style.setProperty('display','block','important');
    shell.style.setProperty('top',(Math.max(rect.top,0)+12)+'px','important');
    shell.style.setProperty('right',(Math.max(innerWidth-rect.right,0)+12)+'px','important');
  }
  main.onclick=e=>{
    if(!e.isTrusted)return;
    const url=grabbitPage(location.href);
    if(!url)return;
    reveal();
    note.hidden=false;
    location.assign(grabbitReview(url));
  };
  copy.onclick=async e=>{
    if(!e.isTrusted)return;
    try{await navigator.clipboard.writeText(grabbitPage(location.href));copy.textContent='Copied ✓';}
    catch{message.textContent='Select the address bar with ⌘L, then copy with ⌘C.';}
  };
  close.onclick=()=>{note.hidden=true;fadeLater();};
  for (const type of ['loadedmetadata','play','fullscreenchange','yt-navigate-finish','yt-page-data-updated','scroll']) {
    document.addEventListener(type,schedule,{capture:true,passive:true});
  }
  for(const type of ['resize','popstate','pageshow'])window.addEventListener(type,schedule);
  const changes=new MutationObserver(records=>{
    if(current!==location.href||!video?.isConnected||records.some(r=>Array.from(r.addedNodes).some(n=>n.nodeName==='VIDEO'))) schedule();
  });
  changes.observe(document.documentElement,{childList:true,subtree:true});
  schedule();
})();
