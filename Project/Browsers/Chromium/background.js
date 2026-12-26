'use strict';
const api = globalThis.browser || chrome;
const menus = api.contextMenus || api.menus;
const host = 'com.grabbit.desktop';
async function send(raw, tab) {
  let ok = false;
  try {
    if (typeof raw !== 'string' || raw.length > 16384) throw new Error();
    const u = new URL(raw);
    if (!['http:', 'https:', 'magnet:'].includes(u.protocol) || u.username || u.password) throw new Error();
    ok = (await api.runtime.sendNativeMessage(host, {url:raw})).ok === true;
  } catch {}
  if (tab && Number.isInteger(tab.id)) {
    await api.action.setTitle({tabId:tab.id, title:ok ? 'Sent for review' : 'Click Grabbit to open the link manually'});
    if (api.action.setBadgeText) await api.action.setBadgeText({tabId:tab.id, text:ok?'OK':'!'});
  }
}

if (menus) {
  api.runtime.onInstalled.addListener(() => {
    menus.create({id:'grabbit',title:'Send to Grabbit',contexts:['link','image','video','audio','page']});
  });
  menus.onClicked.addListener((info,tab) => {
    if (info.menuItemId==='grabbit') send(info.linkUrl||(info.srcUrl?.startsWith("blob:") ? info.pageUrl : info.srcUrl)||info.pageUrl,tab);
  });
}
