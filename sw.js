// keeps a copy of the app on the phone, so it opens on a tower network with no internet
const C='netpro-1.1',FILES=['./','manifest.json','icon-192.png',
'jspdf.umd.min.js','crypto-js.min.js','xlsx.full.min.js'];
self.addEventListener('install',e=>{self.skipWaiting();e.waitUntil(caches.open(C).then(c=>Promise.allSettled(FILES.map(f=>c.add(f)))))});
self.addEventListener('activate',e=>e.waitUntil(caches.keys().then(k=>Promise.all(k.filter(n=>n!==C).map(n=>caches.delete(n)))).then(()=>clients.claim())));
self.addEventListener('fetch',e=>{const u=new URL(e.request.url);
if(e.request.method!=='GET'||u.origin!==location.origin)return;
const saved=()=>caches.match(e.request,{ignoreSearch:e.request.mode==='navigate'});
const net=()=>fetch(e.request).then(r=>{if(r.ok){const c=r.clone();caches.open(C).then(x=>x.put(e.request,c))}return r});
// the libraries never change under the same cache name, so the saved copy is used at once
if(u.pathname.endsWith('.min.js'))return e.respondWith(saved().then(m=>m||net()));
// newest version first; after 4 seconds of waiting, open with the saved copy
const fresh=net();
const slow=new Promise(done=>setTimeout(done,4000)).then(saved).then(m=>m||fresh);
e.respondWith(Promise.race([fresh,slow]).catch(()=>saved().then(m=>m||Response.error())))});
