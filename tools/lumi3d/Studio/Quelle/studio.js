'use strict';
const $=id=>document.getElementById(id);
const paths={
 hop:'M2 19h4m12 0h4M4 15C6-1 18-1 20 15m-4-3 4 3 2-4',
 lead:'M10 19c-6 2-9-3-6-6 3-3 5 1 4 2 M15 3c0 4 2 6 6 7-4 0-6 2-7 6 0-4-2-6-6-7 4 0 6-2 7-6Z M18 17v4m-2-2h4',
 stars:'M10 3c0 5 2 7 7 8-5 1-7 3-7 9-1-6-3-8-8-9 5-1 7-3 8-8Z M19 2v5m-2.5-2.5h5 M19 15v6m-3-3h6',
 route:'M4 20c0-6 15-3 15-10S9 4 9 9c0 3 2 4 4 4 M2 20a2 2 0 1 0 4 0 2 2 0 1 0-4 0 M16 3l4 2-1 4',
 eight:'M12 12C-1 28-1 -4 12 12S25 -4 12 12Z',sine:'M2 12Q7 -1 12 12T22 12',ring:'M20 12a8 8 0 1 1-16 0 8 8 0 1 1 16 0',
 lamp:'M9 18h6 M10 21h4 M9 15c0-3-4-3-4-8a7 7 0 0 1 14 0c0 5-4 5-4 8Z M12 14V9m-2-2 2 2 2-2',
 zoom:'M16 16l5 5 M18 10.5a7.5 7.5 0 1 1-15 0 7.5 7.5 0 1 1 15 0 M7 10.5h7m-3.5-3.5v7',
 reset:'M3 11a9 9 0 1 1 2.5 7 M3 4v7h7',
 orbit:'M9 8C5 8 2 10 2 13s4 5 10 5 10-2 10-5c0-2-2-4-6-5 M7 5l3 3-3 3 M12 15v6',
 move:'M2 12h20M12 2v20M9 5l3-3 3 3M5 9l-3 3 3 3m14-6 3 3-3 3m-10 4 3 3 3-3',
 settings:'M3 6h3m5 0h10 M3 17h10m5 0h3 M11 6a2.5 2.5 0 1 1-5 0 2.5 2.5 0 0 1 5 0 M18 17a2.5 2.5 0 1 1-5 0 2.5 2.5 0 0 1 5 0',
 play:'M7 4 20 12 7 20Z',stop:'M5 5h14v14H5Z',
 up:'m6 15 6-6 6 6',down:'m6 9 6 6 6-6',left:'m15 6-6 6 6 6',right:'m9 6 6 6-6 6',
 feather:'M4 17C3 6 14 3 21 3c0 4-1 8-4 11h-5l2 2q-4 3-10 1Zm-2 4L15 9',
 moon:'M21 14A9 9 0 1 1 10 3a8.6 8.6 0 0 0 11 11ZM17 2v6m-3-3h6',
 wave:'M8 13 4 7q-1-3 2-2l5 6-4-8q0-2 2-1l5 8-2-6q1-2 2-1l4 8 1-3q1-2 2 0c1 6-1 12-6 13-5 2-9-3-12-7q-1-3 2-2l4 3 M2 18l3 4M18 2l3 2',
 nod:'M19 11a7 7 0 1 1-14 0 7 7 0 0 1 14 0 M9 10h.2M15 10h.2 M9 13q3 3 6 0 M8 21h8',
 ear:'M4 10C3 2 15 0 17 7c2 6-5 7-5 11 0 5-7 5-7 0 M8 10c0-5 6-4 5 0-.5 2-4 2-3 5 M20 4q3 4 0 9',
 chat:'M3 20l1.5-5a9 9 0 1 1 5 4Z M8 11h.2m3.8 0h.2m3.8 0h.2'
};
function icon(k){return '<svg aria-hidden="true" viewBox="0 0 24 24" fill="'+(['play','stop'].includes(k)?'currentColor':'none')+'" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="'+paths[k]+'"/></svg>'}
document.querySelectorAll('[data-icon]').forEach(e=>e.innerHTML=icon(e.dataset.icon));
for(let i=0;i<101;i++){
 const a=document.createElement('span'),size=(i+1)%6?Math.random()*2.18+.53:5+Math.random()*6.4;
 a.style.cssText='width:'+size+'px;height:'+size+'px;left:'+Math.random()*100+'%;top:'+Math.random()*100+'%;animation-delay:-'+Math.random()*11+'s';$('sky').append(a)
}
function studio(){
 const T=THREE,canvas=$('owl'),scene=new T.Scene(),camera=new T.OrthographicCamera(-1,1,1,-1,1,4000),r=new T.WebGLRenderer({canvas,alpha:true,antialias:true,powerPreference:'high-performance'});
 let shaderFault=false;r.debug.onShaderError=(gl,p,vs,fs)=>{shaderFault=true;console.error(gl.getShaderInfoLog(vs),gl.getShaderInfoLog(fs));$('loading').hidden=false;$('loading').textContent='Die 3D-Darstellung konnte nicht geladen werden. Bitte in einem aktuellen Browser öffnen.'};
 let owl=makeOwl(T);const c=controller(),pivot=new T.Group();scene.add(pivot);pivot.add(owl.root);owl.root.position.y=-169;camera.position.z=1400;
 let width,height,scale=0,fixed=false,zoom=false,drag=null,busy=false,last='',demo=false;
 let pilot=false, finger=null, guide=[.69,.68], pilotReturn=null, hintDelay=0, touchdown=-1, fade=-1;
 const stage=$('scene'),star=$('star'),bar=$('livebar'),cue=bar.firstElementChild;
 const reduce=window.matchMedia?.('(prefers-reduced-motion: reduce)');
 const motes=Array.from({length:24},()=>{
  const e=document.createElement('i');$('dust').append(e);return {e,age:10}
 });
 let emit=0,index=0;const xyz=new T.Vector3();
 // Emit behind the current 3D wingtip. An opening or folding wing stays clear.
 function sparkle(dt,p){
  emit-=dt;
  if(!reduce?.matches&&p.night>.24&&p.spread>.86&&p.lightLevel>.12&&emit<0){
   emit=.078;
   for(const w of owl.wings){
    const o=w.o,geo=o.geometry;
    if(w.outer===undefined){
     const attr=geo.morphAttributes.position[0];w.outer=0;
     for(let i=1;i<attr.count;i++)if(Math.abs(attr.getX(i))>Math.abs(attr.getX(w.outer)))w.outer=i
    }
    o.getVertexPosition(w.outer,xyz);o.localToWorld(xyz);
    const m=motes[index++%motes.length];
    Object.assign(m,{x:width/2+xyz.x-7,y:height/2-xyz.y-7,age:0,dx:(8+Math.random()*14)*w.dir,
     k:.32+.62*Math.random(),opacity:p.lightLevel*p.night,angle:Math.random()*.9});
   }
  }
  for(const m of motes){
   if(m.age>=.83)continue;
   m.age+=dt;const a=Math.min(1,m.age/.83),b=Math.sin(a*Math.PI);
   m.e.style.opacity=a===1?0:.91*m.opacity*b;
   m.e.style.transform='translate3d('+(m.x+m.dx*a)+'px,'+(m.y+34*a*a)+'px,0) rotate('+(m.angle+a)+'rad) scale('+(m.k*(1-.65*a))+')'
  }
 }
 function resize(){
  width=canvas.clientWidth;height=canvas.clientHeight;if(!height||!width)return;
  r.setPixelRatio(Math.min(window.devicePixelRatio||1,owl.compact?1.64:2.25,Math.sqrt((owl.compact?1210000:2350000)/(width*height))));r.setSize(width,height,false);
  Object.assign(camera,{top:height/2,bottom:-height/2,left:-width/2,right:width/2});camera.updateProjectionMatrix();scale=0
 }
 // Rebuild only on explicit quality changes. The controller and pose persist.
 $('compact').onchange=e=>{
  const compact=e.target.checked;
  if(owl.compact===compact)return;
  const previous=owl, next=makeOwl(T,{compact});
  pivot.remove(previous.root);pivot.add(next.root);next.root.position.y=-169;owl=next;
  const materials=new Set();
  previous.root.traverse(m=>{if(m.isMesh){m.geometry.dispose();materials.add(m.material)}});
  materials.forEach(m=>m.dispose());resize();then=performance.now()
 };
 new ResizeObserver(resize).observe($('scene'));resize();
 const sliders=[
 ['look','Kopf drehen',-48,48,0,'°',Math.PI/180],['tilt','Kopf neigen',-24,24,0,'°',-Math.PI/180],['blink','Lider',0,100,0,'%',.01],
 ['talk','Schnabel',0,100,0,'%',.01],['spread','Flügel',0,100,0,'%',.01],['flapAngle','Flügelhöhe',-36,53,0,'°',Math.PI/180],
 ['lamp','Laterne',0,100,100,'%',.01],['speed','Tempo',35,160,100,'%',.01]];
 for(let [key,title,lo,hi,val,unit,f] of sliders){
  let row=document.createElement('div');row.className='adjust';
  row.innerHTML='<label for="sl-'+key+'">'+title+'</label><input id="sl-'+key+'" type="range" min="'+lo+'" max="'+hi+'" value="'+val+'"><output id="out-'+key+'">'+val+unit+'</output>';
  $('sliders').append(row);
  $('sl-'+key).oninput=e=>{
   let n=+e.target.value;$('out-'+key).textContent=n+unit;
   if(key==='lamp'||key==='speed'){c[key]=n*f;return}
   if(key==='spread'||key==='flapAngle'){
    if(key==='flapAngle'&&+$('sl-spread').value===0){$('sl-spread').value=100;$('out-spread').textContent='100%'}
    c.manual.spread=+$('sl-spread').value*.01;c.manual.flapAngle=+$('sl-flapAngle').value*Math.PI/180;c.manual.wrist=0
   }else c.manual[key]=n*f
  }
 }
 function updateSliders(){for(let [k,,lo,hi,val,unit] of sliders){
  let n=k=='lamp'||k=='speed'?Math.round(100*c[k]):val;$('sl-'+k).value=n;$('out-'+k).textContent=n+unit}}
 const tabs={moves:'play',moodtab:'feelings',routes:'plot',fine:'tune'};
 for(const id of Object.keys(tabs)){
  $(id).onclick=()=>{
   drag=null;
   $('dragHint').textContent=id==='fine'?'Zum stufenlosen Drehen ziehen':'Zum Drehen ziehen';
   for(const key of Object.keys(tabs)){
   $(key).setAttribute('aria-pressed',id===key);$(tabs[key]).hidden=id!==key
  }}
 }
 // Hand-drawn previews use the same brow and beak shapes as the 3D figure.
 const moods={
  sad:['#e8f1f8','#455876','M10 15l7-3m6 0 7 3','M10 20q4-6 8-2m4 0q4-4 8 2','M17 28q3-4 6 0','<path d="M30 23q-4 6 0 6t0-6" fill="#85baca" stroke="none"/>'],
  joy:['#fff0c8','#76522f','M10 14q4-4 7-1m6 0q3-3 7 1','M10 21q4-6 8 0m4 0q4-6 8 0','M15 25q5 9 10 0Q20 28 15 25',''],
  wonder:['#f3edfd','#595075','M10 13q4-6 8-1m4 0q4-5 8 1','','M17.5 26.5a2.5 3 0 1 0 5 0 2.5 3 0 1 0-5 0',''],
  mad:['#fce5d8','#864334','M9 13l9 5m4 0 9-5','M11 18q3 8 6 3m6 0q3 5 6-3','M16 28q4-5 8 0',''],
  fear:['#e4f2e9','#3a6258','M10 14q4 0 7-4m6 0q3 4 7 4','','M15 28l2-2 2 2 2-2 2 2 2-2',''],
  love:['#ffe6e4','#904d4f','M10 14q4-3 7-1m6 0q3-2 7 1','M10 19q4 5 8 0m4 0q4 5 8 0','M17 25q3 4 6 0','<path d="M32 13C20 6 30 1 32 6c2-5 12 0 0 7" fill="#d97874" stroke="#fff" stroke-width="1"/>']
 };
 const choices=Array.from(document.querySelectorAll('[data-mood]'));
 let latest='',keep=false;
 function selectMood(k){
  if(pilot)closePilot();
  demo=showPath=followSketch=false;
  latest=k;c.feel(k,keep);
  $('feedback').textContent='';updateSliders()
 }
 for(const button of choices){
  const k=button.dataset.mood;
  const [bg,ink,brows,eyes,bill,extra]=moods[k];
  button.style.cssText='--base:'+bg+';--tone:'+ink;
  const circles='<circle cx="14" cy="19" r="2.7" fill="currentColor"/><circle cx="26" cy="19" r="2.7" fill="currentColor"/>';
  button.innerHTML='<svg aria-hidden="true" viewBox="0 0 40 40" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path fill="var(--base)" stroke="none" d="M20 5C11 1 4 5 3 16 1 31 10 36 20 36S39 31 37 16C36 5 29 1 20 5Z"/><path d="'+brows+' '+bill+'"/>'+(eyes?'<path d="'+eyes+'"/>':circles)+extra+'</svg>'+button.textContent;
  button.onclick=()=>selectMood(k)
 }
 $('hold').onchange=e=>{
  keep=e.target.checked;
  const current=c.active.startsWith('say_')?c.active.slice(4):moods[c.active]?c.active:latest;
  c.setEmotion(keep?current:'');
  if(keep&&!current)$('moodtext').textContent='Wähle jetzt ein Gefühl aus, das die Eule beibehalten soll.'
 };
 $('strength').oninput=e=>{
  c.setEmotion(c.emotion,Number(e.target.value)/100);
  if(!c.busy&&!c.emotion&&latest)selectMood(latest)
 };
 function clearFeeling(){
  keep=false;latest='';$('hold').checked=false;
  c.relax();last=''
 }
 $('neutral').onclick=clearFeeling;
 function syncFeelings(){
  if(c.active==='neutral'){keep=false;latest='';$('hold').checked=false}
  const chosen=c.active.startsWith('say_')?c.active.slice(4):moods[c.active]?c.active:c.active==='comfort'?'sad':c.active==='cuddle'?'love':c.emotion;
  for(let button of choices)button.setAttribute('aria-pressed',String(chosen===button.dataset.mood));
  const pct=Math.round(c.intensity*100);$('strength').value=pct;$('amount').textContent=pct+'%';
  $('moodtext').textContent=!pct?'Bei 0 % ist der Ausdruck neutral. Schiebe den Regler nach rechts, um ihn zu verstärken.':c.emotion?
   'Die Eule behält das Gefühl „'+labels[c.emotion]+'“ auch beim Sprechen und Fliegen bei.':
   keep?'Wähle jetzt ein Gefühl aus, das die Eule beibehalten soll.':
   'Tippe auf ein Gefühl. Mit „Gefühl beibehalten“ bleibt der Ausdruck auch beim Sprechen und Fliegen erhalten.'
 }
 function setEmotion(name,strength=1){
  if(!c.setEmotion(name,strength))return false;
  latest=c.emotion;keep=!!latest;$('hold').checked=keep;
  last='';return true
 }
 const map=$('map'),curves=Array.from(document.querySelectorAll('[data-curve]'));
 let points=[],pen=null,showPath=false,fit=0,followSketch=false;
 const mapX=x=>180+162*x,mapY=y=>155-138*(y-.17)/.83;
 function marker(x,y){$('cursor').setAttribute('transform','translate('+mapX(x)+' '+mapY(y)+')')}
 function trace(){
  if(!points.length)return;
  $('trail').setAttribute('d',points.map(([x,y],i)=>(i?'L':'M')+mapX(x).toFixed(1)+' '+mapY(y).toFixed(1)).join(' '));
  const tail=points[points.length-1];
  $('finish').setAttribute('cx',mapX(tail[0]));$('finish').setAttribute('cy',mapY(tail[1]));
  marker(...points[0])
 }
 function preset(type){
  showPath=false;pen=null;
  for(let button of curves)button.setAttribute('aria-pressed',button.dataset.curve===type);
  points=[];
  if(!type)return;
  for(let i=0;i<=128;i++){
   let f=i/128,t=2*Math.PI*f;
   points.push(type==='wave'?[1.92*f-.96,.58+.343*Math.sin(2*t)]:type==='circle'?[.39*Math.cos(t),.585+.38*Math.sin(t)]:[.915*Math.sin(t),.59+.362*Math.sin(2*t)])
  }
  trace()
 }
 for(let btn of curves)btn.onclick=()=>preset(btn.dataset.curve);
 preset('eight');
 function addPoint(e){
  let b=map.getBoundingClientRect();if(!b.width||!b.height)return;
  const x=Math.min(1,Math.max(-1,((e.clientX-b.left)/b.width*360-180)/162));
  const y=Math.min(1,Math.max(.17,.17+(155-(e.clientY-b.top)/b.height*172)*.83/138));
  let prev=points[points.length-1];
  if(prev&&Math.hypot(x-prev[0],y-prev[1])<.018)return;
  if(points.length>=1200)points=points.filter((_,i)=>!(i%2));
  points.push([x,y]);trace()
 }
 map.onpointerdown=e=>{
  if(pen!==null||e.button>0)return;
  preset(null);pen=e.pointerId;map.setPointerCapture(pen);addPoint(e)
 };
 map.onpointermove=e=>{if(pen===e.pointerId)addPoint(e)};
 map.onpointerup=e=>{if(pen===e.pointerId){addPoint(e);pen=null}};
 map.onpointercancel=map.onlostpointercapture=e=>{if(pen===e.pointerId)pen=null};
 function launch(path){
  if(pilot)closePilot();
  if(!c.flyPath(path))return false;
  demo=false;toggleZoom(false);updateSliders();$('feedback').textContent='';
  followSketch=showPath=path===points;
  if(showPath)marker(...points[0]);
  return true
 }
 $('launch').onclick=()=>launch(points);
 $('land').onclick=()=>act('land');
 $('release').onclick=()=>{c.manual={};updateSliders()};
 $('idle').onchange=e=>c.auto=e.target.checked;
 $('fixed').onchange=e=>{fixed=e.target.checked;scale=0;toggleZoom(false)};
 function toggleZoom(value){zoom=value;$('zoom').setAttribute('aria-pressed',zoom)}
 $('zoom').onclick=()=>{fixed=false;$('fixed').checked=false;toggleZoom(!zoom)};
 $('moon').onclick=()=>{c.night=!c.night};
 $('lamp').onclick=()=>{if(c.asleep){c.lamp=1;act('wake')}else c.lamp=c.lamp?0:1;$('sl-lamp').value=c.lamp*100;$('out-lamp').textContent=c.lamp*100+'%'};
 $('reset').onclick=()=>{if(pilot)closePilot();clearFeeling();c.reset();demo=false;preset('eight');fit=0;followSketch=false;toggleZoom(false);$('feedback').textContent='';$('command').value='';$('idle').checked=true;fixed=false;$('fixed').checked=false;updateSliders()};
 function act(seq,isDemo=false){
  followSketch=showPath=false;demo=isDemo;toggleZoom(false);
  if(pilot)closePilot();
  if(isDemo)c.demo(seq);else c.run(seq);updateSliders();$('idle').checked=c.auto;$('feedback').textContent=''
 }
 $('now').onclick=()=>{demo=false;c.stop();$('feedback').textContent=''};
 $('air').onclick=()=>act(c.airborne?'land':'fly');
 $('nap').onclick=()=>act(c.asleep?'wake':'sleep');
 $('demo').onclick=()=>act(flightDemo,true);
 function premiere(){
  c.lamp=1;c.night=true;
  act(['night','wonder',...flightDemo,'joy','sleep'],true)
 }
 $('premiere').onclick=premiere;
 function hear(text){
  let steps=interpretation(text);if(!steps.length)return false;
  act(steps);$('feedback').textContent=steps.map(k=>labels[k]).join(' · ');
  return true
 }
 document.querySelectorAll('.say button').forEach(button=>button.onclick=()=>{
  $('command').value=button.textContent;hear(button.textContent)
 });
 function tapMove(k){
  if(!['hop','hopLeft','hopRight'].includes(k))return act(k);
  if(pilot)closePilot();
  demo=showPath=followSketch=false;toggleZoom(false);
  c.hopSide(k==='hopLeft'?-1:k==='hopRight'?1:0);
  updateSliders();$('feedback').textContent=''
 }
 document.querySelectorAll('[data-go]').forEach(e=>e.onclick=()=>tapMove(e.dataset.go));
 document.querySelector('form').onsubmit=e=>{
  e.preventDefault();if(!hear($('command').value)){$('feedback').textContent='Kein Befehl erkannt. Probiere „winken, hoch, landen“.';return}
  $('command').blur()
 };
 // Live guidance shares the flight controller with scripted actions.
 function projectGuide(){
  const top=Math.max(70,.119*height),bottom=Math.max(top+34,height-.205*height-36);
  star.style.left=(29+(width-58)*guide[0])+'px';star.style.top=(bottom-(bottom-top)*guide[1])+'px'
 }
 function setGuide(e){
  if(touchdown>=0)return;
  const b=canvas.getBoundingClientRect(),clamp=x=>Math.min(1,Math.max(0,x));
  const top=Math.max(70,.119*height),bottom=Math.max(top+34,height-.205*height-36);
  guide=[clamp((e.clientX-b.left-29)/Math.max(1,width-58)),clamp((bottom-e.clientY+b.top)/(bottom-top))];
  cue.style.opacity=0;star.style.opacity=1;fade=-1;projectGuide();
  c.follow(2*guide[0]-1,.2+.8*guide[1])
 }
 function closePilot(){
  touchdown=-1;pilot=false;finger=null;star.hidden=bar.hidden=true;drag=null;
  document.body.classList.remove('pilot');$('follow').setAttribute('aria-pressed',false);
  canvas.setAttribute('aria-label','Eule drehen durch Ziehen. Antippen lenkt ihren Blick.');
  if(pilotReturn){fixed=pilotReturn.fixed;pilotReturn=null}
  $('follow').focus?.({preventScroll:true});resize()
 }
 function openPilot(){
  if(pilot)return;
  pilotReturn={fixed};pilot=true;finger=null;fixed=false;drag=null;toggleZoom(false);
  demo=false;showPath=followSketch=false;
  $('follow').setAttribute('aria-pressed',true);$('feedback').textContent='';
  document.body.classList.add('pilot');star.hidden=bar.hidden=false;
  canvas.setAttribute('aria-label','Zieh den Stern über den Himmel. Die Eule folgt ihm.');
  touchdown=-1;fade=2.86;star.style.opacity=1;$('leave').lastElementChild.textContent='Landen';guide=[.69,.68];cue.style.opacity=1;hintDelay=5;
  resize();projectGuide();$('leave').focus?.({preventScroll:true});
  c.follow(.38,.744);c.faceFront();updateSliders()
 }
 $('follow').onclick=openPilot;
 $('leave').onclick=()=>{
  if(touchdown>=0){closePilot();return}
  finger=null;cue.style.opacity=0;star.hidden=true;
  $('leave').lastElementChild.textContent='Zurück';touchdown=0;
  c.run('land')
 };
 canvas.onpointerdown=e=>{
  if(pilot){if(finger!==null||e.button>0)return;finger=e.pointerId;canvas.setPointerCapture(finger);setGuide(e);return}
  if(drag||e.button>0)return;
  drag={id:e.pointerId,x:e.clientX,y:e.clientY,last:e.clientX,moved:false};canvas.setPointerCapture(e.pointerId)
 };
 function dragTurn(e){
  if(!drag||drag.id!==e.pointerId||!width)return;
  if(!drag.moved&&Math.abs(e.clientX-drag.x)<5)return;
  const delta=(e.clientX-drag.last)*5/width;
  drag.last=e.clientX;drag.moved=true;
  if(!delta)return;
  // Inspection stays precise, even with pose sliders engaged. Ordinary
  // ground gestures steer short jumps, with no free-spinning inertia.
  if(!$('tune').hidden||c.airborne)c.angle+=delta;
  else{
   if(c.active!=='turn'&&!c.remaining.includes('turn')){
    demo=showPath=followSketch=false;toggleZoom(false);$('feedback').textContent='';updateSliders()
   }
   c.turnBy(delta)
  }
 }
 canvas.onpointermove=e=>{if(pilot){if(finger===e.pointerId)setGuide(e);return}dragTurn(e)};
 canvas.onpointerup=e=>{
  if(pilot){if(finger===e.pointerId){setGuide(e);finger=null;fade=.38}return}
  if(!drag||e.pointerId!==drag.id)return;
  dragTurn(e);
  const tap=!drag.moved&&Math.hypot(e.clientX-drag.x,e.clientY-drag.y)<6;drag=null;
  if(tap){
  const b=canvas.getBoundingClientRect();
  if(c.asleep)act('wake');else {
   const x=e.clientX-b.left,y=e.clientY-b.top;
   // Hit-test in current projected 3D space so zoom and a turned head work.
   if(!c.busy&&!c.airborne&&!Object.keys(c.manual).length){
    const pt=owl.neck.localToWorld(new T.Vector3(0,86,17));
    const dx=(x-width/2-pt.x)/scale,dy=(y-height/2+pt.y)/scale;
    const L=owl.lampPos.value;
    if((dx/104)**2+(dy/82)**2<=1){
     c.pet(dx);$('feedback').textContent='';return
    }
    if(Math.cos(pivot.rotation.y)>.68&&Math.hypot(x-width/2-L.x,y-height/2+L.y)<52*scale){
     $('lamp').click();return
    }
   }
   c.point((x/width-.5)*2.8,(.5-y/height)*2.6);
   const star=$('spark');star.style.left=x+'px';star.style.top=y+'px';
   star.animate?.([{opacity:0,transform:'translate(-50%,-50%) scale(.1)'},{opacity:1,transform:'translate(-50%,-50%) scale(1)',offset:.18},{opacity:0,transform:'translate(-50%,-115%) scale(.32)'}],{duration:1380})
  }
  }
 };
 canvas.onpointercancel=()=>{drag=null;finger=null};
 canvas.onlostpointercapture=e=>{if(drag?.id===e.pointerId)drag=null;if(finger===e.pointerId){finger=null;fade=.38}};
 document.addEventListener('keydown',e=>{
  if(pilot){
   if(e.key==='Escape'){e.preventDefault();act('land');return}
   const d={ArrowLeft:[-.088,0],ArrowRight:[.088,0],ArrowUp:[0,.09],ArrowDown:[0,-.09]}[e.key];
   if(d&&touchdown<0){e.preventDefault();star.style.opacity=1;fade=.71;guide=guide.map((x,i)=>Math.min(1,Math.max(0,x+d[i])));cue.style.opacity=0;star.style.opacity=1;fade=-1;projectGuide();c.follow(2*guide[0]-1,.2+.8*guide[1])}
   return
  }
  if(['INPUT','BUTTON','SUMMARY'].includes(e.target.tagName))return;
  if(e.shiftKey&&['ArrowLeft','ArrowRight'].includes(e.key)){
   e.preventDefault();if(!e.repeat)tapMove(e.key==='ArrowLeft'?'hopLeft':'hopRight');return
  }
  let k={ArrowLeft:'left',ArrowRight:'right',ArrowUp:'up',ArrowDown:'down',' ':c.airborne?'land':'fly',Escape:'stop'}[e.key];if(k){e.preventDefault();if(!e.repeat)act(k)}});
 function ground(id,w,h,u,v,alpha){let style=$(id).style;
  style.width=w+'px';style.height=h+'px';style.left=u+'px';style.top=v+'px';style.opacity=alpha}
 let then=performance.now();
 function frame(now){
  const dt=Math.max(.001,Math.min(.08,(now-then)/1000));then=now;
  if(pilot){
   projectGuide();hintDelay-=dt;
   if(hintDelay<=0)cue.style.opacity=0;
   if(fade>=0&&(fade-=dt)<0)star.style.opacity=.12;
   if(touchdown>=0&&!c.busy&&(touchdown+=dt)>.46)closePilot()
  }

  const f=c.step(dt),p=f.pose;
  let mode=c.active+'/'+c.airborne+'/'+c.asleep+'/'+c.lamp+'/'+demo+'/'+c.night+'/'+c.emotion+'/'+c.intensity+'/'+keep;
  if(showPath&&f.action==='route')marker(f.x,f.y);
  if(last!=mode){
   last=mode;syncFeelings();$('air').lastElementChild.textContent=c.airborne?'Landen':'Abheben';$('nap').lastElementChild.textContent=c.asleep?'Wecken':'Schlafen';
   $('hint').hidden=c.busy;$('now').hidden=!c.busy;$('status').textContent=labels[c.active]||'';
   $('moon').setAttribute('aria-pressed',c.night);
   $('scene').classList.toggle('night',c.night);
   $('lamp').setAttribute('aria-pressed',c.lamp>0&&!c.asleep);
   $('sl-lamp').value=Math.round(c.lamp*100);$('out-lamp').textContent=Math.round(c.lamp*100)+'%';
   document.querySelectorAll('[data-go]').forEach(el=>el.classList.toggle('live',el.dataset.go==c.active))
  }
  const usable=height-Math.min(128,height*.245),base=Math.min(usable/466,width/464);
  const flying=Math.min(usable/701,width/(pilot?967:900)),expand=Math.min(1,Math.max(p.wave,p.spread));
  const wide=Math.min(base,width/650);
  const leaving=['fly','up','left','right','down','center'].includes(f.action);
  const anticipate=leaving?Math.min(1,f.progress*5.9):0;
  const room=Math.max(anticipate,Math.sqrt(expand));
  const rest=base+(wide-base)*room;
  // Spin at the same focal length. Reserve the full span only during takeoff.
  const away=Math.min(1,Math.max(f.cam,Math.abs(f.x),f.y));
  const target=fixed?flying:zoom?Math.min(usable/350,width/386):rest+(flying-rest)*away;
  scale=scale?scale+(target-scale)*(1-Math.exp(-dt*(target<scale?15:10))):target;
  if(!zoom)scale=Math.min(scale,width/(348+290*expand));
  const bottom=pilot?Math.min(height*.875,height-70):Math.min(height*.888,height*.521+base*207);
  const travel=Math.max(0,Math.min(width*.29,width*.477-scale*303));
  // Match the horizontal and vertical units of the sketch on differently shaped screens.
  // Leave the camera at the last waypoint until another command takes over.
  if(f.action==='route'&&followSketch)fit=1-(1-fit)*Math.exp(-dt*9);
  else if(!followSketch||!c.airborne)fit*=Math.exp(-dt*8);
  // The feet rise as the camera moves back, so the head does not drop at liftoff.
  const ceiling=Math.max(0,bottom-Math.max(49,height*.149)-scale*431);
  const shoulder=fixed?0:pilot?Math.min(ceiling*.22,Math.max(0,(base-scale)*133))*f.air:Math.min(.59*ceiling,Math.max(0,(base-scale)*202))*f.air;
  const halfSpan=Math.min(travel,ceiling*.83*162/138);
  // Ground travel is independent of the flight framing. Keep room for
  // the pompom even at the outermost landing point on a narrow phone.
  const floorRoom=Math.max(0,Math.min(width*.235,base*144,width*.486-scale*(194+116*expand)));
  const x=f.x*(travel+(halfSpan-travel)*fit)+floorRoom*f.groundX;
  const freeHeight=.55*ceiling+(f.y-.55)*halfSpan*138/(162*.83);
  const lift=(shoulder+f.y*(ceiling-shoulder))*(1-fit)+freeHeight*fit;
  const h=lift+Math.min(f.hop*76*scale,Math.max(0,ceiling-lift+Math.max(0,Math.min(37,height*.082))));
  const baseline=bottom+(zoom?(scale-base)*220:0);
  pivot.position.set(x,height*.5-baseline+169*scale+h+f.dy*scale,0);pivot.rotation.set(0,f.spin,f.bank,'ZYX');pivot.scale.setScalar(scale);
  owl.pose(p);
  const L=owl.lampPos.value;
  const facing=Math.max(0,Math.cos(f.spin));
  sparkle(dt,p);
  ground('halo',scale*424,scale*391,width/2+L.x,height/2-L.y,p.lightLevel*(.48+.49*p.night)*(.24+.76*facing));
  ground('floor',scale*(421+100*f.y+92*f.hop),scale*(79+32*f.y+34*f.hop),width/2+x,baseline-4*scale,.78-.42*Math.max(f.air,Math.min(1,f.hop*1.72)));
  ground('footshadow',scale*228,scale*27,width/2+x,baseline-scale*1.32,Math.exp(-16*f.hop)*Math.max(0,1-2*f.air));
  r.render(scene,camera);if(!shaderFault)$('loading').hidden=true;
  requestAnimationFrame(frame)
 }
 window.Lumi=window.federlicht={get owl(){return owl},controller:c,setEmotion,run:act,flyPath:launch,hear,premiere,setVoice:c.setVoice,
  follow:(x,y)=>{
   if(!Number.isFinite(x)||!Number.isFinite(y))return false;
   if(pilot)closePilot();
   followSketch=showPath=false;toggleZoom(false);return c.follow(x,y)
  },finishFollow:c.finishFollow};frame(then)
}
try{studio()}catch(e){$('loading').hidden=false;$('loading').textContent='Die 3D-Ansicht braucht WebGL. Öffne das Studio in Safari, Chrome oder Firefox mit aktiver Hardwarebeschleunigung.';console.error(e)}
