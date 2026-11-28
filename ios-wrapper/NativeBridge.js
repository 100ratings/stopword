(function(){
'use strict';
const native=window.webkit.messageHandlers.stopword;
const ask=(message)=>native.postMessage(message);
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
 @media(max-width:375px){#settings .row{gap:8px;padding-left:12px;padding-right:12px}#settings .row input,#settings .row select{min-width:0;max-width:100%}#settings .row .rl-wrap{min-width:0}}
 `;
 document.head.appendChild(style);return true;
}
if(!installLayout()){
 const o=new MutationObserver(()=>{if(installLayout())o.disconnect()});
 o.observe(document,{childList:true,subtree:true});
}
})();
