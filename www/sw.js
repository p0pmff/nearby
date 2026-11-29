const CACHE="nearby-v3",TILES="nearby-tiles-v1",MAX=2500;
// On Android the app is registered as sw.js?tiles=1: it only caches map tiles, the app files come from the APK/bundle.
const tilesOnly=new URL(self.location.href).searchParams.has("tiles");
let n=0;
self.addEventListener("install",()=>self.skipWaiting());
self.addEventListener("activate",e=>{e.waitUntil(caches.keys().then(k=>Promise.all(k.filter(x=>x!==CACHE&&x!==TILES).map(x=>caches.delete(x)))).then(()=>self.clients.claim()))});
async function trim(c){
if(++n%50)return;
const k=await c.keys();
if(k.length>MAX)await Promise.all(k.slice(0,k.length-MAX).map(x=>c.delete(x)));
}
async function tile(req){
const c=await caches.open(TILES),hit=await c.match(req.url);
if(hit)return hit;
try{
// CORS request so the stored copy is a normal small response, not an opaque one
const r=await fetch(req.url,{mode:"cors"});
if(r.ok){c.put(req.url,r.clone());trim(c)}
return r;
}catch(x){
return fetch(req);
}
}
self.addEventListener("fetch",e=>{
const r=e.request,u=r.url;
if(r.method!=="GET")return;
if(u.startsWith("https://server.arcgisonline.com/")){e.respondWith(tile(r));return}
if(tilesOnly||!u.startsWith(self.location.origin))return;
e.respondWith(fetch(r).then(x=>{const c=x.clone();caches.open(CACHE).then(y=>y.put(r,c));return x}).catch(()=>caches.match(r)));
});
