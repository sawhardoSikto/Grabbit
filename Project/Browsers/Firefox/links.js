'use strict';
function grabbitPage(raw) {
  try {
    if (!raw || raw.length > 16384) return '';
    const url = new URL(raw);
    if (url.username || url.password || !['http:', 'https:'].includes(url.protocol)) return '';
    if (['www.youtube.com','m.youtube.com'].includes(url.hostname)) {
      const id = url.pathname === '/watch' ? url.searchParams.get('v') :
        url.pathname.match(/^\/shorts\/([\w-]+)/)?.[1];
      if (id && /^[\w-]+$/.test(id)) return 'https://www.youtube.com/watch?v=' + id;
    }
    return url.href;
  } catch { return ''; }
}
function grabbitReview(page) {
  return 'grabbit://review?url=' + encodeURIComponent(page);
}
