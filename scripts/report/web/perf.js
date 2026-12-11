const DATA=JSON.parse(document.getElementById('report-data').textContent);
const ESC={'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'};
const esc=s=>String(s).replace(/[&<>\"']/g,c=>ESC[c]);
const initialScenario=Math.max(0,DATA.scenarios.findIndex(s=>/_active$/.test(s.id)));
const state={scenario:initialScenario,bucket:0,mode:location.hash==='#by-root'?'root':'detail',hidden:new Set(),hiddenRoot:new Set(),windowHidden:new Set(),spike:-1};
const COLORS=DATA.palette;
const $=(id)=>document.getElementById(id);
function activeRoots(s){
  const ro=s.root_rollup;
  if(state.mode==='root'&&ro&&ro.keys&&ro.keys.length)
    return {keys:ro.keys,of:ro.of,mean:ro.mean,p95:ro.p95,max:ro.max,hidden:state.hiddenRoot};
  return {keys:s.root_keys,of:s.root_keys.map((_,i)=>i),mean:s.root_mean,p95:s.root_p95,max:s.root_max,hidden:state.hidden};
}
function foldRoots(roots,active){
  if(active.of.length===active.keys.length&&active.of.every((value,index)=>value===index))return roots;
  const out=new Array(active.keys.length).fill(0);
  active.of.forEach((group,index)=>{out[group]+=(roots[index]||0)});
  return out;
}
function fmt(n,d=2){return (Math.round(n*Math.pow(10,d))/Math.pow(10,d)).toFixed(d)}
function pct(n){return n.toFixed(1)+'%'}
function heat(el,text,bad){el.textContent=text;el.className=bad?'bad':''}
function draw(){
  const s=DATA.scenarios[state.scenario];
  if(!s){
    for(const id of ['frames','windows']){const {ctx,w,h}=fitCanvas($(id));ctx.clearRect(0,0,w,h);}
    $('title').textContent='No scenarios';
    $('frameHint').textContent=(DATA.errors&&DATA.errors.length)?DATA.errors[0]:'This run has no scenarios.';
    return;
  }
  $('title').textContent=(s.label||'')+' · timeline';
  $('frameHint').textContent=(s.note||'')+' · '+(s.state_start||'')+' → '+(s.state_end||'');
  drawFrames(s);drawWindows(s);
}
function buckets(s,max=1100){
  const n=s.frames.length;const size=Math.max(1,Math.ceil(n/max));const out=[];
  for(let i=0;i<n;i+=size){const end=Math.min(n,i+size);const rows=s.frames.slice(i,end);
    let t=0,wall=0,wmax=0,process=0,physics=0,rcpu=0,rgpu=0,mod=0,mmax=0;
    const roots=new Array(s.root_keys.length).fill(0);
    for(const f of rows){t+=f.t;wall+=f.wall;wmax=Math.max(wmax,f.wall);process+=f.process;physics+=f.physics;rcpu+=f.render_cpu;rgpu+=f.render_gpu;mod+=f.mod;mmax=Math.max(mmax,f.mod);
      for(let k=0;k<roots.length;k++){roots[k]+=((f.root_ms||[])[k]||0)}}
    const c=rows.length;out.push({t:t/c,wall:wall/c,wmax,process:process/c,physics:physics/c,rcpu:rcpu/c,rgpu:rgpu/c,mod:mod/c,mmax,roots:roots.map(v=>v/c),first:i,count:c});}
  return out;
}
function fitCanvas(c){
  const rect=c.getBoundingClientRect();
  const dpr=window.devicePixelRatio||1;
  const w=Math.max(1,rect.width),h=Math.max(1,rect.height);
  const bw=Math.max(1,Math.round(w*dpr)),bh=Math.max(1,Math.round(h*dpr));
  if(c.width!==bw||c.height!==bh){c.width=bw;c.height=bh;}
  const ctx=c.getContext('2d');
  ctx.setTransform(dpr,0,0,dpr,0,0);
  return {ctx,w,h};
}
function drawFrames(s){
  const {ctx,w,h}=fitCanvas($('frames'));
  ctx.clearRect(0,0,w,h);const b=buckets(s);if(!b.length)return;
  const active=activeRoots(s);
  for(const row of b)row.roots=foldRoots(row.roots,active);
  const topH=Math.round(h*0.40),gap=18,botY=topH+gap,botH=h-botY-22;
  const tMax=Math.max(0.001,b[b.length-1].t);
  const target=DATA.targets.mod_ms_per_frame;
  const wallMax=Math.max(1,...b.map(x=>x.wmax),...b.map(x=>x.process));
  const modMax=Math.max(0.01,target*1.12,...b.map(x=>x.mmax),...b.map(x=>x.mod));
  const x=(i)=>18+(w-36)*(i/(b.length-1||1));
  const yTop=(v)=>topH-8-(topH-18)*(v/wallMax);
  const yBot=(v)=>h-14-(botH-6)*(v/modMax);
  // axes
  ctx.strokeStyle='#2d2740';ctx.fillStyle='#a79fbe';ctx.font='11px ui-monospace,monospace';
  for(let g=0;g<=4;g++){const y=yTop(wallMax*g/4);ctx.beginPath();ctx.moveTo(18,y);ctx.lineTo(w-18,y);ctx.stroke();ctx.fillText(fmt(wallMax*g/4,1),20,y-2);}
  for(let g=0;g<=4;g++){const y=yBot(modMax*g/4);ctx.beginPath();ctx.moveTo(18,y);ctx.lineTo(w-18,y);ctx.stroke();ctx.fillText(fmt(modMax*g/4,2),20,y-2);}
  // wall max / mean and process
  const line=(arr,ys,color,width)=>{ctx.strokeStyle=color;ctx.lineWidth=width;ctx.beginPath();arr.forEach((v,i)=>{const px=x(i),py=ys(v);i?ctx.lineTo(px,py):ctx.moveTo(px,py)});ctx.stroke();};
  line(b.map(x=>x.wmax),yTop,'#ff6b8144',1);line(b.map(x=>x.wall),yTop,'#f4f1ff',1.6);line(b.map(x=>x.process),yTop,'#70a1ff',1.1);line(b.map(x=>x.physics),yTop,'#7ee08a',1.1);
  // the soft target zone sits behind the stack, then a dashed line and a label on top
  const ty=yBot(target);
  ctx.fillStyle='rgba(199,146,234,0.09)';ctx.fillRect(18,ty,w-36,(h-14)-ty);
  // stacked roots
  for(let i=0;i<b.length;i++){const bx=x(i);const bw=Math.max(1,(w-36)/b.length-0.4);
    let y=h-14;const vis=active.keys.map((k,idx)=>idx).filter(idx=>!active.hidden.has(active.keys[idx]));
    for(const idx of vis){const v=b[i].roots[idx];if(v<=0)continue;const bh=(botH-6)*(v/modMax);y-=bh;ctx.fillStyle=COLORS[idx%COLORS.length];ctx.fillRect(bx-bw/2,y,bw,bh);}
  }
  line(b.map(x=>x.mmax),yBot,'#ffd166',1.2);
  // the soft target: a dashed marker, never a failure
  ctx.save();ctx.setLineDash([6,5]);ctx.strokeStyle='#e0b0ff';ctx.lineWidth=1.3;
  ctx.beginPath();ctx.moveTo(18,ty);ctx.lineTo(w-18,ty);ctx.stroke();ctx.restore();
  const tLabel='target '+fmt(target,2)+' ms/f';
  const tWidth=ctx.measureText(tLabel).width;
  ctx.fillStyle='rgba(18,16,26,0.86)';ctx.fillRect(w-24-tWidth,ty-13,tWidth+6,13);
  ctx.fillStyle='#e0b0ff';ctx.fillText(tLabel,w-21-tWidth,ty-3);
  // time axis under the stack
  const firstT=s.frames.length?s.frames[0].t:0,lastT=s.frames.length?s.frames[s.frames.length-1].t:0;
  for(let g=0;g<=4;g++){const px=x(Math.round((b.length-1)*g/4));const t=firstT+(lastT-firstT)*g/4;ctx.fillStyle='#a79fbe';ctx.fillText(fmt(t,1)+'s',px-8,h-2);}
  // spike marker
  if(state.spike>=0&&state.spike<s.root_ms.length){const t=s.frames[state.spike].t;const i=Math.min(b.length-1,Math.round(t/tMax*(b.length-1)));const px=x(i);ctx.strokeStyle='#ffa8c7';ctx.lineWidth=1.5;ctx.beginPath();ctx.moveTo(px,8);ctx.lineTo(px,h-8);ctx.stroke();}
  const splitY=topH+gap/2;
  ctx.strokeStyle='#3a4152';ctx.lineWidth=1;
  ctx.beginPath();ctx.moveTo(18,splitY);ctx.lineTo(w-18,splitY);ctx.stroke();
  ctx.fillStyle='#5b6478';ctx.fillRect(w/2-24,splitY-2,48,4);
  ctx.fillStyle='#f4f1ff';ctx.fillText('frame ms',w-90,14);ctx.fillText('unfplap ms',w-90,botY+12);
}
function windowKeys(s){
  const keys=[];
  for(const win of s.windows){for(const k in win.roots){if(!keys.includes(k))keys.push(k);}}
  return keys;
}
function windowColor(s,keys,k){
  const i=s.root_keys.indexOf(k);
  return COLORS[(i>=0?i:keys.indexOf(k)+s.root_keys.length)%COLORS.length];
}
function windowLegend(s,keys){
  const box=$('windowLegend');if(!box)return;
  box.innerHTML='';
  const totals=keys.map(k=>[k,s.windows.reduce((sum,win)=>sum+(win.roots[k]||0),0)]);
  totals.sort((a,b)=>b[1]-a[1]);
  for(const [k] of totals){
    const span=document.createElement('span');
    span.style.color=windowColor(s,keys,k);
    span.className=state.windowHidden.has(k)?'off':'';
    span.textContent=k;
    span.onclick=()=>{if(state.windowHidden.has(k))state.windowHidden.delete(k);else state.windowHidden.add(k);draw();};
    box.appendChild(span);
  }
}
function drawWindows(s){
  const {ctx,w,h}=fitCanvas($('windows'));
  ctx.clearRect(0,0,w,h);const ws=s.windows;
  const legend=$('windowLegend');if(legend)legend.innerHTML='';
  if(!ws.length)return;
  const keys=windowKeys(s);
  const colorOf=(k)=>windowColor(s,keys,k);
  let max=0.001;
  for(const win of ws){let total=0;for(const k of keys){if(state.windowHidden.has(k))continue;total+=win.roots[k]||0;}max=Math.max(max,total);}
  const pad=28,bar=(w-pad-12)/Math.max(1,ws.length);
  ctx.font='11px ui-monospace,monospace';ctx.fillStyle='#a79fbe';
  for(let g=0;g<=4;g++){const y=h-20-(h-36)*g/4;ctx.strokeStyle='#2d2740';ctx.beginPath();ctx.moveTo(pad,y);ctx.lineTo(w-8,y);ctx.stroke();ctx.fillText(fmt(max*g/4,2),2,y-2);}
  ws.forEach((win,i)=>{let y=h-20;const bx=pad+i*bar+bar*0.12;const bw=bar*0.76;
    for(const k of keys){if(state.windowHidden.has(k))continue;const v=win.roots[k]||0;if(v<=0)continue;const bh=(h-36)*(v/max);y-=bh;ctx.fillStyle=colorOf(k);ctx.fillRect(bx,y,bw,bh);}
    ctx.fillStyle='#a79fbe';ctx.fillText(fmt(win.at,1)+'s',bx-2,h-4);
  });
  windowLegend(s,keys);
}
function video(){
  const run=DATA.run||{}, box=$('videoSection'), el=$('runVideo'), log=$('runLog');
  if(!box) return;
  const base=DATA.media||'media/';
  const hasVideo=!!run.video, hasLog=!!run.log;
  box.hidden=!(hasVideo||hasLog);
  if(el){
    if(hasVideo){el.hidden=false;el.src=base+run.video;}
    else {el.hidden=true;el.removeAttribute('src');}
  }
  if(log){
    if(hasLog){log.hidden=false;log.href=base+run.log;}
    else log.hidden=true;
  }
}

function summary(){
  const body=$('summary');body.innerHTML='';
  if(!DATA.scenarios.length){
    const tr=document.createElement('tr');
    tr.innerHTML=`<td colspan="10" class="sub">No scenarios in this run.${DATA.errors&&DATA.errors.length?' '+esc(DATA.errors[0]):''}</td>`;
    body.appendChild(tr);return;
  }
  DATA.scenarios.forEach((s,i)=>{const st=s.stats;const tr=document.createElement('tr');tr.className='click'+(i===state.scenario?' sel':'');
    tr.onclick=()=>{state.scenario=i;state.spike=-1;summary();detail();draw();};
    const modClass=s.within_target===null?'sub':(s.within_target?'good':'warn');
    tr.innerHTML=`<td>${esc(s.label)}${s.ok?'':' <span class="bad">!</span>'}</td><td>${st.frames}</td><td>${fmt(st.fps,0)}</td><td>${fmt(st.wall.p50)}</td><td>${fmt(st.wall.p95)}</td><td>${fmt(st.wall.p99)}</td><td>${fmt(st.wall.max)}</td><td class="${modClass}">${fmt(st.mod.mean,3)}</td><td>${pct(st.mod_share)}</td><td class="sub">${esc(s.state_end)}</td>`;
    body.appendChild(tr);});
}
function runFacts(){
  const errors=$('errors');
  if(errors)errors.innerHTML=(DATA.errors||[]).length?DATA.errors.map(e=>`<div>${esc(e)}</div>`).join(''):'<span class="good">none</span>';
  const covData=DATA.coverage||{seen:0,expected:0,missing:[]};
  const cov=$('coverage');
  if(cov)cov.innerHTML=`<div>${covData.seen} of ${covData.expected} profiler keys seen.</div>`+(covData.missing.length?`<div class="warn">missing: ${covData.missing.join(', ')}</div>`:'<div class="good">every shipped key was seen.</div>');
  const base=$('baseline');
  if(base)base.innerHTML=DATA.baseline?baselineTable(DATA.baseline):'<span class="sub">No earlier run in this directory; the first run is its own baseline.</span>';
}
function clearScenario(){
  const cards=$('cards');if(cards){cards.innerHTML='';cards.style.display='none';}
  const title=$('cardsTitle');if(title)title.hidden=true;
  const toggle=$('metricMode');if(toggle)toggle.hidden=true;
  for(const id of ['legend','windowLegend','chunks','roots','spikes']){const el=$(id);if(el)el.innerHTML='';}
}
function detail(){
  const s=DATA.scenarios[state.scenario];
  runFacts();
  if(!s){
    clearScenario();
    $('title').textContent='No scenarios';
    $('frameHint').textContent=(DATA.errors&&DATA.errors.length)?DATA.errors[0]:'This run has no scenarios.';
    return;
  }
  const cards=$('cards');if(cards){cards.style.display='';cards.innerHTML='';}
  const cardsTitle=$('cardsTitle');if(cardsTitle)cardsTitle.hidden=false;
  const toggle=$('metricMode');if(toggle)toggle.hidden=false;
  const active=activeRoots(s);
  const total=DATA.act_total;
  const st=total&&total.stats?total.stats:s.stats;
  const within=total?total.within_target:s.within_target;
  const add=(label,value,cls='')=>{const d=document.createElement('div');d.className='card';d.innerHTML=`<div class="label">${label}</div><div class="metric ${cls}">${value}</div>`;cards.appendChild(d);};
  const target=DATA.targets.mod_ms_per_frame;
  const measured=within!==null&&within!==undefined;
  const targetClass=measured?(within?'good':'warn'):'';
  const modValue=measured?`${fmt(st.mod.mean,3)} <span class="sub">/ ${fmt(target,2)} ms/f</span>`:`<span class="sub">n/a / ${fmt(target,2)} ms/f</span>`;
  if($('cardsTitle'))$('cardsTitle').textContent=total?`${total.label||'All acts'} · total`:'Selected scenario';
  add('frames',st.frames);add('mean wall',fmt(st.wall.mean,2)+' ms');add('p95 wall',fmt(st.wall.p95,2)+' ms');add('p99 wall',fmt(st.wall.p99,2)+' ms');add('mod share',pct(st.mod_share));add('mod mean / target',modValue,targetClass);
  const legends=$('legend');legends.innerHTML='';
  const legendOrder=active.keys.map((k,i)=>i).filter(i=>active.keys[i]!=='other')
    .sort((a,b)=>(active.mean[b]||0)-(active.mean[a]||0));
  const other=active.keys.indexOf('other');if(other>=0)legendOrder.push(other);
  legendOrder.forEach((i)=>{const k=active.keys[i];const sp=document.createElement('span');sp.className=active.hidden.has(k)?'off':'';sp.style.color=COLORS[i%COLORS.length];sp.textContent=k;
    sp.onclick=()=>{if(active.hidden.has(k))active.hidden.delete(k);else active.hidden.add(k);detail();draw();};legends.appendChild(sp);});
  const chunks=$('chunks');chunks.innerHTML='';
  const rows=state.mode==='root'?s.chunks.filter(row=>row.depth===0):s.chunks.slice(0,60);
  const maxMs=Math.max(0.001,...rows.map(x=>x.ms_per_s));
  rows.forEach((row,idx)=>{const tr=document.createElement('tr');
    const src=(DATA.chunk_sources||{})[row.key];
    const label=esc(row.ident||((row.prefix||'')+row.key));
    const name=src?`<a href="${DATA.map_href||'/map'}?select=${encodeURIComponent(src)}" title="open ${esc(src)} in the class map">${label}</a>`:label;
    tr.innerHTML=`<td>${name}</td><td>${fmt(row.ms_per_s,3)}</td><td>${fmt(row.ms_per_frame,3)}</td><td>${fmt(row.peak_ms,2)}</td><td>${fmt(row.calls_per_frame,2)}</td><td>${pct(row.share)}</td>`;chunks.appendChild(tr);});
  const roots=$('roots');roots.innerHTML='';
  active.keys.forEach((k,i)=>{const tr=document.createElement('tr');tr.innerHTML=`<td>${k}</td><td>${fmt(active.mean[i],3)}</td><td>${fmt(active.p95[i],3)}</td><td>${fmt(active.max[i],3)}</td>`;roots.appendChild(tr);});
  const spikes=$('spikes');spikes.innerHTML='';
  s.spikes.forEach((sp)=>{const folded=foldRoots(sp.roots||[],active);const top=folded.map((v,i)=>[v,i]).filter(([v,i])=>active.keys[i]!=='other').sort((a,b)=>b[0]-a[0])[0];const tr=document.createElement('tr');tr.className='click';
    tr.onclick=()=>{state.spike=sp.index;draw();};
    tr.innerHTML=`<td>${fmt(sp.t,2)}</td><td>${fmt(sp.wall,2)}</td><td>${fmt(sp.process,2)}</td><td>${fmt(sp.physics,2)}</td><td>${fmt(sp.mod,3)}</td><td>${top&&top[0]>0?active.keys[top[1]]:'—'}</td>`;spikes.appendChild(tr);});
}
function baselineTable(base){
  let html='<div class="sub">'+base.when+'</div><table><thead><tr><th>scenario</th><th>p95</th><th>old</th><th>delta</th><th>mod ms/f</th><th>old</th><th>delta</th></tr></thead><tbody>';
  for(const row of base.scenarios){const c=v=>v>=0?'good':'bad';html+=`<tr><td>${row.id}</td><td>${fmt(row.p95,2)}</td><td>${fmt(row.old_p95,2)}</td><td class="${c(row.p95_delta)}">${fmt(row.p95_delta,1)}%</td><td>${fmt(row.mod,3)}</td><td>${fmt(row.old_mod,3)}</td><td class="${c(row.mod_delta)}">${fmt(row.mod_delta,1)}%</td></tr>`;}
  html+='</tbody></table><h3>Largest chunk moves</h3><table><thead><tr><th>scenario</th><th>chunk</th><th>ms/s</th><th>old</th><th>delta</th></tr></thead><tbody>';
  for(const row of base.chunks){const c=v=>v>=0?'bad':'good';html+=`<tr><td>${row.scenario||''}</td><td>${row.key}</td><td>${fmt(row.ms_per_s,3)}</td><td>${fmt(row.old_ms_per_s,3)}</td><td class="${c(row.delta)}">${fmt(row.delta,1)}%</td></tr>`;}
  return html+'</tbody></table>';
}
function runBar(){
  const box=$('runs');box.innerHTML='';
  const runs=(DATA.runs||[]).slice().sort((a,b)=>{
    const ka=String(a.label||a.stem), kb=String(b.label||b.stem);
    return ka<kb?1:(ka>kb?-1:0);
  });
  if(!runs.length){box.hidden=true;return;}
  runs.forEach(r=>{const a=document.createElement('a');a.href=r.href||'#';a.textContent=r.when||r.label||r.stem;if(r.active)a.className='on';box.appendChild(a);});
}
function vsyncText(run){
  const requested=run.vsync_requested,effective=run.vsync||'?';
  return requested&&requested!==effective?`${requested} → ${effective}`:effective;
}
function pantiesLabel(run){
  const n=(run.panties||[]).length;
  if(!n)return 'off';
  const kind=(run.panty_kind||'').replace(/^panties-/,'');
  return `${n} test mares${kind?` · ${kind}`:''}`;
}
function header(){
  const run=DATA.run;
  const settings=run.settings||{};
  const osBase=run.os||run.display||'?';
  const osParts=[osBase];
  if(run.os_version&&!osBase.includes(run.os_version))osParts.push(run.os_version);
  if(run.os_alias&&run.os_alias!==run.os_version&&!osBase.includes(run.os_alias))osParts.push(`(${run.os_alias})`);
  if(run.os_session)osParts.push(`· ${run.os_session}`);
  const os=osParts.join(' ');
  const machine=[
    ['CPU',`${run.processor||'?'}${run.cores?` (${run.cores} threads)`:''}`],
    ['RAM',run.ram_gb?`${run.ram_gb} GB`:'— (not captured)'],
    ['GPU',run.gpu||'?'],
    ['OS',os],
    ['Display',run.display||'?'],
    ['Window',(run.window||[]).join(' × ')||'?'],
    ['Engine',(run.engine||{}).string||'?'],
  ];
  const lab=[
    ['Version',`Game ${run.game_version||'?'} · Mod ${run.mod_version||'?'}`],
    ['Population',`${run.population??0} live · ${run.test_population??run.population??0} test`],
    ['Panties',pantiesLabel(run)],
    ['Anatomy',settings.anatomy_mode||'?'],
    ['Estrus',settings.estrus_cycle?'on':'off'],
    ['Quality / Vsync / max fps',`${run.quality_preset>=0?`preset ${run.quality_preset}`:'?'} · ${vsyncText(run)}${run.refresh_hz>0?` · ${Math.round(run.refresh_hz)} Hz`:''} · ${run.max_fps??'?'}`],
    ['Disabled in lab',(run.disabled||[]).join(', ')||'nothing'],
  ];
  const column=(title,rows)=>`<div class="spec-col"><h3>${esc(title)}</h3>`+rows.map(([key,value])=>`<div class="spec-row"><span class="spec-k">${esc(key)}</span><span class="spec-v">${esc(value)}</span></div>`).join('')+'</div>';
  $('specs').innerHTML=column('machine',machine)+column('lab',lab);
  $('method').innerHTML=`<p>Per-frame wall, process, physics, viewport render CPU/GPU and object counters are read once per rendered frame. The profiler's panel is on (Show) so its window rows exist without the console print; its window boundary adds a small spike about once a second.</p><p>The stacked chart is a partition of the mod's per-frame cost. Each row is one outer callback the mod owns; the act's callback roots are split one level into their direct children and a self residual, so the stack shows the act's functional parts. Nested parts below that level are in the chunk tree, summed over the capture's profiler windows. <strong>as-is / by root</strong> shows either every printed chunk and split root, or those metrics folded into their outermost callback; the profiler-windows chart is always outer-root stacked. The cheapest roots are folded into <span class="mono">other</span> until they reach ${fmt((DATA.targets.other_share??0.05)*100,0)}% of the stack; <span class="mono">--other-share</span> changes it. Frame timing is measured with V-Sync requested off and <span class="mono">max_fps=0</span>. The run header shows the requested and effective mode: when the engine fell back to enabled, the fps column is the display cap, not capacity; with V-Sync off it is capacity.</p><p><strong>Soft target:</strong> mod mean ≤ ${fmt(DATA.targets.mod_ms_per_frame,2)} ms/frame. It is a marker only; a scenario over it is coloured, never failed. <span class="mono">--target-mod-ms</span> changes it.</p><p>Runs and this page are on demand: no test gate or CI job builds it.</p>`;
}
function syncModeButtons(){
  const toggle=$('metricMode');if(!toggle)return;
  for(const button of toggle.querySelectorAll('button')){
    const on=button.dataset.mode===state.mode;
    button.classList.toggle('on',on);
    button.setAttribute('aria-pressed',on?'true':'false');
  }
}
function setMode(mode,updateHash=true){
  state.mode=mode==='root'?'root':'detail';
  syncModeButtons();
  if(updateHash){
    const hash=state.mode==='root'?'#by-root':'';
    if((location.hash||'')!==hash){
      try{history.replaceState(null,'',hash||location.pathname+location.search);}catch(error){}
    }
  }
  if(DATA.scenarios.length){detail();draw();}
}
function bindMode(){
  const toggle=$('metricMode');if(!toggle)return;
  for(const button of toggle.querySelectorAll('button'))button.onclick=()=>setMode(button.dataset.mode);
  window.addEventListener('hashchange',()=>{const mode=location.hash==='#by-root'?'root':'detail';if(mode!==state.mode)setMode(mode,false);});
}
runBar();header();video();summary();syncModeButtons();bindMode();detail();draw();
let resizeTick=0;
window.addEventListener('resize',()=>{cancelAnimationFrame(resizeTick);resizeTick=requestAnimationFrame(draw);});
