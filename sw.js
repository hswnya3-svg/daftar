// keeps a copy of the app on the phone, so it opens on a tower network with no internet
const C='netpro-1.0',FILES=['./','manifest.json','icon-192.png',
'https://cdnjs.cloudflare.com/ajax/libs/jspdf/2.5.1/jspdf.umd.min.js',
'https://cdnjs.cloudflare.com/ajax/libs/crypto-js/4.2.0/crypto-js.min.js',
'https://cdnjs.cloudflare.com/ajax/libs/xlsx/0.18.5/xlsx.full.min.js'];
self.addEventListener('install',e=>{self.skipWaiting();e.waitUntil(caches.open(C).then(c=>Promise.allSettled(FILES.map(f=>c.add(f)))))});
self.addEventListener('activate',e=>e.waitUntil(caches.keys().then(k=>Promise.all(k.filter(n=>n!==C).map(n=>caches.delete(n)))).then(()=>clients.claim())));
self.addEventListener('fetch',e=>{const u=new URL(e.request.url);
if(e.request.method!=='GET'||(u.origin!==location.origin&&u.host!=='cdnjs.cloudflare.com'))return;
const saved=()=>caches.match(e.request,{ignoreSearch:e.request.mode==='navigate'});
// newest version first; after 4 seconds of waiting, open with the saved copy
const net=fetch(e.request).then(r=>{if(r.ok){const c=r.clone();caches.open(C).then(x=>x.put(e.request,c))}return r});
const slow=new Promise(done=>setTimeout(done,4000)).then(saved).then(m=>m||net);
e.respondWith(Promise.race([net,slow]).catch(()=>saved().then(m=>m||Response.error())))});
