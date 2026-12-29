// Task 16A | 2026-12-29 ET | Security gates, verified registration, recovery and lockout | Lines: 164 -> 218. Gameplay engines and CSS unchanged.
// Old lines: 0; new lines: 164 (new module).
// Task 16 | 2026-12-29 EST | New automatic, authenticated local synchronization.
// Only the loopback-hosted prototype opts in; GitHub Pages remains standalone.
// Immutable game archives remain the source of truth. IndexedDB tracks durable
// revisions and acknowledgements, without changing the engine or active clock.
(function () {
  "use strict";
  if (!["127.0.0.1","localhost"].includes(location.hostname) ||
      !["5178","5179"].includes(location.port) ||
      !["/real/demo2.html","/real/game.html"].includes(location.pathname)) return;
  const principal=Number(document.querySelector('meta[name="pluck-player-id"]')?.content);
  if(!Number.isSafeInteger(principal)||principal<=0) return;
  const kind=location.pathname.endsWith("demo2.html")?"arena":"practice";
  const signed=id=>typeof id==="string"&&/^a16a-[a-f0-9]{32}-[a-f0-9]{64}$/.test(id);
  const PREFIX = "pluck.sync16a.owner.";
  let lastVerified=Date.now(),revoked=false,admission=null,preparing=null,checking=null;
  const accessValid=()=>!revoked && Date.now()-lastVerified<6000;
  function publishAccess(){window.dispatchEvent(new Event("pluck-sync-status"));}
  function revoke(){revoked=true;lastVerified=0;publishAccess();location.replace("/account.html");}
  async function check(){
    if(revoked)return false;
    if(checking)return checking;
    checking=(async()=>{
      try{
        const r=await fetch("/api/v1/auth/me",{cache:"no-store",credentials:"same-origin",signal:AbortSignal.timeout(4000)});
        if(r.status===401){revoke();return false;}
        if(!r.ok){lastVerified=0;return false;}
        const result=await r.json();
        if(result.playerId!==principal){revoke();return false;}
        lastVerified=Date.now();return true;
      }catch(_){lastVerified=0;return false;}
      finally{checking=null;publishAccess();}
    })();
    return checking;
  }
  async function admissionRequest(action,gameId){
    if(revoked)return null;
    try{
      const r=await fetch("/api/v1/play/"+action,{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({gameType:kind,...(gameId?{gameId}:{})}),cache:"no-store",signal:AbortSignal.timeout(4000)});
      if(r.status===401){revoke();return null;}
      if(!r.ok){lastVerified=0;return null;}
      const data=await r.json();
      if(data.playerId!==principal){revoke();return null;}
      lastVerified=Date.now();return data;
    }catch(_){lastVerified=0;return null;}
    finally{publishAccess();}
  }
  function prepare(){
    if(admission||revoked)return Promise.resolve(!!admission);
    if(preparing)return preparing;
    preparing=(async()=>{try{
      const data=await admissionRequest("admit");
      if(data&&signed(data.gameId))admission=data.gameId;
      return !!admission;
    }finally{preparing=null;publishAccess();}})();
    return preparing;
  }
  async function authorize(mode,id){
    return mode===kind&&owns(mode,id)&&!!await admissionRequest("check",id);
  }
  const STATS = "pluck.stats.v1.";
  const DB = "pluck.sync16";
  const MAX = 9_500_000;
  const idKey = (kind,id) => kind + "." + id;
  let identity = principal, running = false, again = false, fault = "", dbPromise, nextAttempt = 0, delay = 2000;
  const states = new Map();
  function owner(key) {
    try { const value = Number(localStorage.getItem(PREFIX+key));
      return value===principal && signed(key.slice(key.indexOf(".")+1)) ? value : null; }
    catch (_) { fault = "Sync storage unavailable."; return null; }
  }
  function database() {
    if (!dbPromise) dbPromise = new Promise((resolve,reject)=>{
      const r = indexedDB.open(DB,1);
      r.onupgradeneeded = () => r.result.createObjectStore("outbox",{keyPath:"key"});
      r.onsuccess = () => { r.result.onversionchange=()=>{r.result.close();dbPromise=null;};resolve(r.result); };
      r.onerror = () => {dbPromise=null;reject(r.error);};
      r.onblocked = () => {dbPromise=null;reject(new Error("Sync database blocked"));};
    });
    return dbPromise;
  }
  async function transaction(mode, action) {
    const db = await database();
    return new Promise((resolve,reject)=>{
      const t = db.transaction("outbox",mode);
      const store = t.objectStore("outbox");
      let value;
      t.oncomplete = () => resolve(value);
      t.onabort = t.onerror = () => reject(t.error || new Error("Sync storage error"));
      action(store,v=>{value=v;});
    });
  }
  async function stage(key) {
    const bound = owner(key);
    if (!bound) return;
    await transaction("readwrite",(store,done)=>{
      const get=store.get(key);
      get.onsuccess=()=>{
        try {
          // Read the latest canonical archive inside the serialized transaction.
          const body=localStorage.getItem(STATS+key);
          if (!body) {done();return;}
          const journal=JSON.parse(body);
          if (journal.SchemaVersion!==2 || key!==idKey(journal.GameType,journal.GameID) ||
              body.length>MAX) {states.set(key,"blocked");done();return;}
          const old=get.result;
          if (old && old.owner!==bound) {states.set(key,"blocked");done();return;}
          if (old?.body===body) {states.set(key,old.state);done();return;}
          if (old && (old.terminal || old.revision>=2147483647)) {states.set(key,"blocked");done();return;}
          const item={key,owner:bound,revision:(old?.revision||0)+1,body,
            terminal:journal.GameStatus!=="in_progress",state:"pending"};
          store.put(item);states.set(key,item.state);done();
        } catch (_) {fault="Game history cannot be synchronized.";done();}
      };
    });
  }
  async function entries() {
    return transaction("readonly",(s,done)=>{const r=s.getAll();r.onsuccess=()=>done(r.result);});
  }
  async function setState(item,state) {
    await transaction("readwrite",(s,done)=>{
      const r=s.get(item.key);r.onsuccess=()=>{
        const current=r.result;
        // An older in-flight response cannot acknowledge a newer revision.
        if (current && current.revision===item.revision && current.body===item.body) {
          current.state=state;s.put(current);
          states.set(item.key,localStorage.getItem(STATS+item.key)===item.body?state:"pending");
        }
        done();
      };
    });
  }
  function keys() {
    const found=[];
    for(let i=0;i<localStorage.length;i++){
      const k=localStorage.key(i);
      if(k?.startsWith(PREFIX)&&owner(k.slice(PREFIX.length))===principal) found.push(k.slice(PREFIX.length));
    }
    return found;
  }
  async function request(url,options={}) {
    return fetch(url,{...options,cache:"no-store",credentials:"same-origin",signal:AbortSignal.timeout(45000)});
  }
  function backoff() {
    nextAttempt=Date.now()+delay;delay=Math.min(delay*2,60000);
  }
  async function drain() {
    if(running){again=true;return;}
    running=true;
    try {
      // Rebuild missing outbox revisions from durable archives on every open.
      for(const key of keys()) await stage(key);
      if(Date.now()<nextAttempt || navigator.onLine===false) return;
      const auth=await request("/api/v1/auth/me");
      if(auth.status===401){revoke();backoff();return;}
      if(!auth.ok){identity=null;backoff();return;}
      const player=await auth.json();
      if(player.playerId!==principal){revoke();return;}
      identity=principal;lastVerified=Date.now();
      if(!identity){backoff();return;}
      for(const item of await entries()){
        states.set(item.key,item.state);
        if(item.owner!==identity || item.state!=="pending") continue;
        // The expected ID is a guard against account switches, not authority.
        // The server independently derives PlayerID from the authenticated cookie.
        const body='{"revision":'+item.revision+',"expectedPlayerId":'+item.owner+',"journal":'+item.body+'}';
        const response=await request("/api/v1/sync/matches",{method:"POST",headers:{"Content-Type":"application/json"},body});
        if(response.status===401){await check();backoff();return;}
        if(response.status===403){await setState(item,"blocked");continue;}
        if(response.status===409 || response.status===422 || response.status===413 || response.status===400){
          await setState(item,"blocked");continue;
        }
        if(!response.ok){backoff();return;}
        const result=await response.json();
        if(!["SYNCED","DUPLICATE"].includes(result.status) || result.revision!==item.revision ||
            result.gameId!==JSON.parse(item.body).GameID) {backoff();return;}
        await setState(item,"synced");
      }
      delay=2000;nextAttempt=0;fault="";
    } catch (_) {identity=null;backoff();fault="Sync pending; retrying automatically.";}
    finally {running=false;window.dispatchEvent(new Event("pluck-sync-status"));if(again){again=false;setTimeout(drain,0);}}
  }
  function kick(){if(running)again=true;else setTimeout(drain,0);}
  function takeAdmission(mode){
    if(mode!==kind||!accessValid()||!admission){void prepare();return null;}
    const id=admission,key=idKey(mode,id);
    try{
      localStorage.setItem(PREFIX+key,String(principal));
      if(owner(key)!==principal)return null;
      admission=null;states.set(key,"pending");return id;
    }catch(_){fault="Sync storage unavailable.";return null;}
  }
  function owns(kind,id){return !!id&&!!owner(idKey(kind,id));}
  function status(kind,id) {
    if(!accessValid())return "Account access unavailable. Game paused."
    if(!id){return admission?"Signed in for local synchronization.":"Preparing verified game access.";}
    const key=idKey(kind,id),bound=owner(key);
    if(!bound)return "Guest game: history stays in this browser.";
    if(fault)return fault;
    if(bound!==identity)return "Sync pending: sign in as the original player.";
    const state=states.get(key);
    return state==="synced"?"Statistics synchronized.":state==="blocked"?"Sync rejected; local history preserved.":"Statistics awaiting synchronization.";
  }
  function notify(kind,id) {
    if(owns(kind,id))states.set(idKey(kind,id),"pending");
    kick();
  }
  window.PluckGameSync=Object.freeze({takeAdmission,owns,notify,status,accessValid,authorize,playerId:principal,ready:()=>!!admission&&accessValid()});
  window.addEventListener("online",()=>{nextAttempt=0;void check();void prepare();kick();});
  window.addEventListener("focus",()=>{nextAttempt=0;void check();void prepare();kick();});
  window.addEventListener("storage",e=>{if(e.key==="pluck.auth.changed")void check();if(e.key?.startsWith(STATS)||e.key?.startsWith(PREFIX))kick();});
  window.addEventListener("pageshow",kick);
  setInterval(kick,5000);
  setInterval(()=>{void check();if(!admission&&!revoked)void prepare();},2500);
  void check();void prepare();
  kick();
})();
