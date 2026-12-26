'use strict';
const api=globalThis.browser||chrome;
const url=document.getElementById('url'), send=document.getElementById('send');
const copy=document.getElementById('copy'), help=document.getElementById('help');
api.tabs.query({active:true,currentWindow:true}).then(([tab])=>{
  const link=grabbitPage(tab?.url);
  if(!link)return;
  url.value=link;send.href=grabbitReview(link);send.hidden=false;copy.disabled=false;
  help.textContent='If Grabbit doesn’t open, copy this address and paste it in Grabbit → Add URL.';
  copy.onclick=async()=>{
    url.select();
    try{await navigator.clipboard.writeText(link);copy.textContent='Copied ✓';}
    catch{help.textContent='Press ⌘C to copy the selected address.';}
  };
});
