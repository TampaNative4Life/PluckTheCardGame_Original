// Lines: 0 -> 74.
// FILE: certification/task21/stress.cjs | 2026-12-29 ET | New certification harness; production scripts unchanged.
// Task 21 independent, isolated stress harness. Loads the approved engine,
// journal and session scripts byte-for-byte. Simulated DOM, clock and storage;
// actual engine event handlers, scheduled actions, journal and archive code.
const fs=require('fs'),vm=require('vm'),assert=require('node:assert/strict'),crypto=require('crypto'),path=require('path'),{performance}=require('perf_hooks');
const root=path.resolve(__dirname,'../../docs');
const outputRoot=path.resolve(process.env.PLUCK_CERT_OUTPUT||path.join(require('os').tmpdir(),'pluck-cert21'));fs.mkdirSync(outputRoot,{recursive:true});
const html=fs.readFileSync(path.join(root,'demo2.html'),'utf8');
const scripts=['game-stats.js','game-session.js','demo2.js'].map(n=>new vm.Script(fs.readFileSync(path.join(root,'js',n),'utf8'),{filename:n}));
const args=process.argv.slice(2);const mode=args[0]||'CLASSIC', first=Number(args[1]||0),count=Number(args[2]||10),label=args[3]||'pilot';
const outfile=path.join(outputRoot,label+'.jsonl');const fd=fs.openSync(outfile,'w');
function match(seed,mode){
 let rng=seed>>>0, time=0, serial=0, errors=[],timers=new Map(),store=new Map(),idMap=new Map(),docEvents={};
 const random=()=>((rng=(Math.imul(rng,1664525)+1013904223)>>>0)/4294967296);
 function schedule(fn,delay,repeat=0){const id=++serial;timers.set(id,{id,fn,due:time+Math.max(0,Number(delay)||0),repeat});return id;}
 function nextTimer(){if(!timers.size)return false;let e;for(const v of timers.values())if(!e||v.due<e.due||v.due===e.due&&v.id<e.id)e=v;time=e.due; if(e.repeat)e.due+=e.repeat;else timers.delete(e.id);e.fn();return true;}
 class El{
  constructor(tag='div'){this.tagName=tag.toUpperCase();this.children=[];this.style={};this.dataset={};this.attributes={};this.disabled=false;this.hidden=false;this.open=false;this.events={};this._text='';this._class='';this.parentElement=null;
   this.classList={add:(...xs)=>{this.className=[...new Set([...this.className.split(/\s+/).filter(Boolean),...xs])].join(' ')},remove:(...xs)=>{this.className=this.className.split(/\s+/).filter(x=>!xs.includes(x)).join(' ')},toggle:(x,on)=>{const old=this.classList.contains(x);const yes=on===undefined?!old:!!on;if(yes)this.classList.add(x);else this.classList.remove(x);return yes},contains:x=>this.className.split(/\s+/).includes(x)};}
  set id(v){this._id=v;idMap.set(v,this)} get id(){return this._id}
  set className(v){this._class=v} get className(){return this._class}
  set textContent(v){this._text=String(v??'');this.children=[]} get textContent(){return this._text}
  set innerHTML(v){this._text='';for(const e of this.children)e.parentElement=null;this.children=[]} get innerHTML(){return ''}
  appendChild(e){e.parentElement=this;this.children.push(e);return e} append(...xs){for(const x of xs)this.appendChild(x)}
  insertAdjacentElement(pos,e){if(this.parentElement)this.parentElement.appendChild(e);else this.appendChild(e);return e}
  setAttribute(k,v){this.attributes[k]=String(v)} getAttribute(k){return this.attributes[k]??null}
  contains(e){return e===this||this.children.some(c=>c.contains(e))}
  addEventListener(k,fn,opt={}){(this.events[k]??=[]).push({fn,once:!!opt?.once})}
  click(){if(this.disabled)return;for(const x of [...(this.events.click??[])]){if(x.once)this.events.click=this.events.click.filter(y=>y!==x);x.fn({preventDefault(){}})}}
  querySelectorAll(q){return q==='button[data-trump]'?[...this.children].filter(e=>e.attributes['data-trump']):[]}
  showModal(){this.open=true} close(){this.open=false}
 }
 for(const m of html.matchAll(/<([a-zA-Z]+)\b[^>]*\bid="([^"]+)"[^>]*>/g)){const e=new El(m[1]);e.id=m[2];const cl=m[0].match(/class="([^"]+)"/),t=m[0].match(/data-threshold="([^"]+)"/);if(cl)e.className=cl[1];if(t)e.dataset.threshold=t[1];}
 const get=id=>idMap.get(id)||null;
 for(const s of ['S','H','D','C']){const el=new El('button');el.setAttribute('data-trump',s);get('trumpPanel').appendChild(el);}
 const document={body:new El('body'),visibilityState:'visible',hasFocus:()=>true,getElementById:get,createElement:t=>new El(t),querySelectorAll:q=>q==='.gameLengthBtn'?[...idMap.values()].filter(e=>e.classList.contains('gameLengthBtn')):[],addEventListener:(k,f)=>{(docEvents[k]??=[]).push(f)}};
 const localStorage={get length(){return store.size},getItem:k=>store.get(k)??null,setItem:(k,v)=>store.set(k,String(v)),removeItem:k=>store.delete(k),key:i=>[...store.keys()][i]??null};
 // Distinct deterministic session identifiers, virtual monotonic active clock.
 const RealDate=Date,epoch=Date.UTC(2026,11,29)+seed*864000;
 class VirtualDate extends RealDate{constructor(...a){super(...(a.length?a:[epoch+time]))}static now(){return epoch+time}}
 const math=Object.create(Math);math.random=random;
 const sandbox={document,location:{pathname:'/test/demo2.html'},localStorage,Math:math,Date:VirtualDate,performance:{now:()=>time},crypto:{randomUUID:()=>crypto.createHash('sha256').update(mode+':'+seed).digest('hex').slice(0,32)},console:{log(){},warn(...a){errors.push(a.join(' '))},error(...a){errors.push(a.join(' '))}},addEventListener(){},setTimeout:(f,d)=>schedule(f,d),clearTimeout:id=>timers.delete(id),setInterval:(f,d)=>schedule(f,d,Math.max(1,d)),clearInterval:id=>timers.delete(id)};
 sandbox.window=sandbox;const ctx=vm.createContext(sandbox);for(const s of scripts)s.runInContext(ctx);for(const f of docEvents.DOMContentLoaded||[])f();
 // Vary threshold and difficulty, and exercise all four trump suits and diverse human choices.
 const thresholds=[8,10,12],threshold=thresholds[seed%3];const difficulty=['EASY','NORMAL','HARD'][Math.floor(seed/3)%3];
 const diff=get('aiDifficultyWrap').children[1].children.find(x=>x.dataset.aiDifficulty===difficulty);diff.click();
 if(mode==='HIGH_STAKES')get('quotaHighStakesBtn').click();get('gameLen'+threshold).click();
 for(let i=0;i<100&&get('pickOkBtn').disabled;i++)get('pickBtn').click();
 assert(!get('pickOkBtn').disabled,'dealer pick stalled');get('pickOkBtn').click();
 let events=0,human=0, maxStorage=0;
 while(document.body.dataset.arenaPhase!=='GAME_OVER'){
  if(++events>500000)throw Error('stalled '+get('msg').textContent+' at '+document.body.dataset.arenaPhase);
  const phase=document.body.dataset.arenaPhase;
  let acted=false;
  if(phase==='TRUMP_PICK'&&get('dealerVal').textContent==='YOU'&&get('trumpLabel').textContent==='(not set)'){
   get('trumpPanel').children[Math.floor(random()*4)].click();acted=true;
  }else if(phase==='PLUCK'&&get('pluckChoices').children.length){const a=get('pluckChoices').children;a[Math.floor(random()*a.length)].click();acted=true;}
  else if(phase==='PLAY'){const legal=get('youHand').children.filter(x=>!x.disabled);if(legal.length){legal[Math.floor(random()*legal.length)].click();human++;acted=true;}}
  if(!acted){if(!nextTimer())throw Error('no pending action '+phase+' '+get('msg').textContent);}
  if(errors.length)throw Error(errors.join('; '));
  if(events%100===0){const save=store.get('pluck.session.v1.arena');if(save)maxStorage=Math.max(maxStorage,save.length);}
 }
 const list=sandbox.PluckGameStats.list();assert.equal(list.length,1,'exactly one saved match');const j=list[0];assert.equal(j.GameStatus,'completed');assert.equal(j.GameMode,mode);assert.equal(j.GameThreshold,threshold);assert.equal(j.RankEligible,false);assert.equal(store.has('pluck.session.v1.arena'),false);assert.equal(timers.size,0,'scheduled jobs leaked');assert.equal(errors.length,0);
 const result={journal:j,seed,threshold,difficulty,events,human,maxStorage,virtualMs:time};
 // The terminal archive must ignore an exact retry and preserve original bytes.
 const before=JSON.stringify(list[0]);sandbox.PluckGameStats.persist(j);assert.equal(JSON.stringify(sandbox.PluckGameStats.list()[0]),before);
 for(const p of j.Players){const score=['Earned','Against','Net'].map(k=>Number(get('matchScore'+k+p.SeatID).textContent));assert.deepEqual(score,[p.PlucksEarned,p.PlucksAgainst,p.PlucksEarned-p.PlucksAgainst]);}
 return result;
}
const begin=performance.now();let hands=0,tricks=0,plays=0,maxMs=0,maxHeap=0,maxStorage=0,completed=0;
try{for(let i=0;i<count;i++){const seed=first+i+1;const tick=performance.now();const r=match(seed,mode);const elapsed=performance.now()-tick;maxMs=Math.max(maxMs,elapsed);maxHeap=Math.max(maxHeap,process.memoryUsage().heapUsed);maxStorage=Math.max(maxStorage,r.maxStorage);hands+=r.journal.TotalHands;tricks+=r.journal.TotalTricks;plays+=r.journal.TotalTricks*3;completed++;fs.writeSync(fd,JSON.stringify(r)+'\n');if(completed%25===0||completed===count)console.log(JSON.stringify({mode,completed,count,hands,tricks,seconds:((performance.now()-begin)/1000).toFixed(1),heapMB:Math.round(process.memoryUsage().heapUsed/1024/1024)}));}
 console.log(JSON.stringify({pass:true,mode,first,count,completed,hands,tricks,plays,elapsedMs:performance.now()-begin,maxMs,maxHeap,maxStorage}));
}catch(e){console.error(JSON.stringify({pass:false,mode,seed:first+completed+1,completed,error:e.stack}));process.exitCode=1;}finally{fs.closeSync(fd)}
