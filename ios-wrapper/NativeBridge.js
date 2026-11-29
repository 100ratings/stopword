(function(){
'use strict';
const native=window.webkit.messageHandlers.stopword;
const ask=(message)=>native.postMessage(message);
window.__stopwordNative=true;
if(window.__stopwordSupportsHaptics===true){
 const hapticRequest=message=>{try{Promise.resolve(ask(message)).catch(()=>{});}catch(_){}};
 window.__stopwordHaptics=Object.freeze({
  prepare:()=>hapticRequest({op:'hapticPrepare'}),
  play:durationMs=>hapticRequest({op:'hapticPlay',durationMs}),
  stop:()=>hapticRequest({op:'hapticStop'})
 });
}
let ready=false, firstVersion=true, resolveVisible;
const visible=new Promise(resolve=>{resolveVisible=resolve;});
let queued=false, observer=null, insets=null, insetRequest=false;
let logoPending=false,logoDecoded=false;
function sameInsets(a,b){return a&&b&&['top','right','bottom','left'].every(k=>Math.abs(a[k]-b[k])<.25);}
function setInsets(info){
 if(!info||!info.valid)return false;
 const values={top:+info.top,right:+info.right,bottom:+info.bottom,left:+info.left};
 if(!Object.values(values).every(Number.isFinite))return false;
 if(!sameInsets(insets,values)){insets=values;
  for(const k of Object.keys(values))document.documentElement.style.setProperty('--safe-'+k,values[k]+'px');
 }
 signalReady();return true;
}
window.__stopwordSetInsets=setInsets;
function requestInsets(){
 if(ready||insetRequest)return;
 insetRequest=true;
 ask({op:'insets'}).then(info=>{insetRequest=false;if(!setInsets(info))setTimeout(requestInsets,16);},()=>{insetRequest=false;setTimeout(requestInsets,32);});
}
function entryLogoReady(){
 const img=document.querySelector('#entry .markimg');
 if(!img||logoDecoded)return true;
 if(logoPending)return false;
 if(img.complete&&!img.naturalWidth){logoDecoded=true;return true;}
 logoPending=true;
 const finish=()=>{logoPending=false;logoDecoded=true;signalReady();};
 const decode=()=>{if(typeof img.decode==='function')img.decode().then(finish,finish);else finish();};
 if(img.complete){decode();}else{
  img.addEventListener('load',decode,{once:true});img.addEventListener('error',finish,{once:true});
 }
 return false;
}
function geometry(device,clock){
 const selectors=clock?['#device','#cl-time','#cl-controls','#cl-tabs']:['#device','.entry-nav','.entry-body','.entry-foot','.mark','.entry-body button'];
 const metrics=selectors.flatMap(sel=>{const e=document.querySelector(sel);if(!e)return [];const r=e.getBoundingClientRect();return [r.x,r.y,r.width,r.height].map(n=>Math.round(n*4));});
 const v=window.visualViewport;
 if(v)metrics.push(Math.round(v.width*4),Math.round(v.height*4),Math.round(v.offsetTop*4));
 return JSON.stringify([insets,metrics]);
}
function signalReady(){
 if(ready||queued||document.readyState==='loading'||!insets)return;
 const device=document.getElementById('device'), entry=document.getElementById('entry');
 if(!device||!entry||!document.getElementById('stopword-native-layout'))return;
 const clock=device.classList.contains('clock-open');
 if(!clock&&entry.classList.contains('hidden'))return;
 if(!clock&&!entryLogoReady())return;
 queued=true;
 requestAnimationFrame(()=>{
  if(clock&&typeof window.clFit==='function')window.clFit();
  const initial=geometry(device,clock), initialInsets=insets;
  requestAnimationFrame(()=>{
   queued=false;
   if(ready)return;
   const r=device.getBoundingClientRect(), nowClock=device.classList.contains('clock-open');
   if(!r.width||!r.height||nowClock!==clock||!sameInsets(initialInsets,insets)||initial!==geometry(device,nowClock)){signalReady();return;}
   if(!nowClock&&entry.classList.contains('hidden'))return;
   if(nowClock&&typeof window.clFit==='function')window.clFit();
   queued=true;
   ask({op:'ready',insets:initialInsets}).then(result=>{
    queued=false;
    if(!result||!result.accepted){
     if(result?.insets?.valid)setInsets(result.insets);else {insets=null;requestInsets();}
     return;
    }
    ready=true;observer?.disconnect();resolveVisible();
   }).catch(()=>{queued=false;setTimeout(signalReady,32);});
  });
 });
}
window.__stopwordSignalReady=()=>{requestInsets();signalReady();};
function monitorReady(){
 const device=document.getElementById('device'),entry=document.getElementById('entry');
 if(device&&entry){observer=new MutationObserver(signalReady);observer.observe(device,{attributes:true,attributeFilter:['class']});observer.observe(entry,{attributes:true,attributeFilter:['class']});}
 requestInsets();signalReady();
}
document.addEventListener('DOMContentLoaded',monitorReady,{once:true});
window.addEventListener('load',()=>{requestInsets();signalReady();},{once:true});
try { Object.defineProperty(navigator,'standalone',{value:true,configurable:true}); }catch(_){}
const cfg=window.__stopwordSaved||{};
const originalFetch=window.fetch.bind(window);
try {
 const storage=window.localStorage;
 for(const k of Object.keys(cfg))storage.setItem(k,cfg[k]);
 const methods={setItem:Storage.prototype.setItem,removeItem:Storage.prototype.removeItem,clear:Storage.prototype.clear};
 function sync(){ const state={};for(let i=0;i<storage.length;i++){const k=storage.key(i);state[k]=storage.getItem(k);}ask({op:'save',state}).catch(()=>{}); }
 for(const name in methods)Storage.prototype[name]=function(...args){const v=methods[name].apply(this,args);if(this===storage)sync();return v;};
}catch(_){
 const data=Object.assign(Object.create(null),cfg);
 function sync(){ask({op:'save',state:data}).catch(()=>{});}
 const storage={getItem:k=>Object.prototype.hasOwnProperty.call(data,k)?data[k]:null,setItem(k,v){data[k]=String(v);sync();},removeItem(k){delete data[k];sync();},clear(){Object.keys(data).forEach(k=>delete data[k]);sync();},key:i=>Object.keys(data)[i]??null,get length(){return Object.keys(data).length;}};
 try{Object.defineProperty(window,'localStorage',{value:storage,configurable:true});}catch(_){}
}
window.fetch=async function(input,init){
 const url=new URL(typeof input==='string'?input:(input.url||input.href),location.href);
 if((init?.method||input?.method||'GET').toUpperCase()!=='GET')return originalFetch(input,init);
 if(url.protocol==='file:'&&url.pathname.endsWith('/version.json')){
   // Startup update check is not on the critical rendering path; the manual button is unchanged.
   if(firstVersion){firstVersion=false;await Promise.race([visible,new Promise(r=>setTimeout(r,1800))]);await new Promise(r=>setTimeout(r,300));}
   const r=await ask({op:'version'});
   return new Response(r.text,{status:200,headers:{'Content-Type':'application/json'}});
 }
 if(url.protocol==='https:'&&url.host==='11z.co'&&/^\/_w\/[^/]+\/selection$/.test(url.pathname)){
   const r=await ask({op:'inject',url:url.href});
   return new Response(r.text,{status:200,headers:{'Content-Type':'application/json'}});
 }
 if(url.protocol==='file:'){
   const base=new URL('./',location.href);
   if(!url.pathname.startsWith(base.pathname))throw Error('Invalid path');
   const path=decodeURIComponent(url.pathname.slice(base.pathname.length));
   const r=await ask({op:'read',path});
   const data=Uint8Array.from(atob(r.base64),c=>c.charCodeAt(0));
   return new Response(data,{status:200,headers:{'Content-Type':r.mime}});
 }
 return originalFetch(input,init);
};
function installLayout(){
 if(!document.head)return false;
 if(document.getElementById('stopword-native-layout'))return true;
 const style=document.createElement('style');style.id='stopword-native-layout';
 style.textContent=`
 html,body,#device{width:100%;height:100%;margin:0;overflow:hidden}
 #device.ios-latest{--latest-nav-bottom:calc(max(12px, var(--safe-bottom) - 10px) + var(--nav-y,0px)) !important}
 #settings .set-top{background:linear-gradient(180deg,#18191b,#151719);padding-top:calc(var(--safe-top) + 4px)}
 #settings{background:#000}
 #entry .entry-foot{padding-bottom:calc(var(--safe-bottom) + 16px)}
 #device:not(.ios-latest) #cl-tabs{height:calc(58px + var(--safe-bottom));padding-bottom:var(--safe-bottom)}
 #cl-tabs-a{height:calc(64px + var(--safe-bottom));padding-bottom:var(--safe-bottom)}
 #cl-tabs-s{bottom:calc(var(--safe-bottom) + 10px + var(--nav-y,0px))}
 #device.skin-android.android-black #cl-controls{bottom:calc(var(--safe-bottom) + 96px)}
 #cl-kebab{top:calc(var(--safe-top) + 18px)}

 @media(max-width:375px){#settings .row{gap:8px;padding-left:12px;padding-right:12px}#settings .row input,#settings .row select{min-width:0;max-width:100%}#settings .row .rl-wrap{min-width:0}}
 `;
 document.head.appendChild(style);return true;
}
if(!installLayout()){
 const o=new MutationObserver(()=>{if(installLayout())o.disconnect()});
 o.observe(document,{childList:true,subtree:true});
}
})();
