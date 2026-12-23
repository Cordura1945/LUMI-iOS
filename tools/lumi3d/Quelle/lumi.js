/* Lumi | V8. Self-contained transparent WebGL actor. */
(function(){
'use strict';
const byId=id=>document.getElementById(id);
function emit(name,detail={}){
 window.dispatchEvent(new CustomEvent('lumi:'+name,{detail}));
 const host=window.webkit?.messageHandlers?.lumi;
 if(host)host.postMessage({type:name,...detail})
}
function fail(reason){
 const message=byId('message');message.hidden=false;message.textContent=reason;
 emit('error',{message:reason})
}
function start(){
 const T=window.THREE,canvas=byId('owl'),scene=new T.Scene();
 const camera=new T.OrthographicCamera(-1,1,1,-1,1,4000);
 camera.position.z=1400;
 const options=new URLSearchParams(location.search);
 const compact=options.get('quality')==='mobile';
 const renderer=new T.WebGLRenderer({canvas,alpha:true,antialias:true,powerPreference:'high-performance'});
 renderer.setClearColor(0,0);
 let shaderError=false;
 renderer.debug.onShaderError=(gl,p,vs,fs)=>{
  console.error(gl.getShaderInfoLog(vs),gl.getShaderInfoLog(fs));
  shaderError=true;fail('Lumi konnte das 3D-Modell nicht darstellen.')
 };
 const owl=makeOwl(T,{compact}),c=controller(),pivot=new T.Group();
 scene.add(pivot);pivot.add(owl.root);owl.root.position.y=-169;
 let w=0,h=0,scale=0,raf=0,paused=false,lost=false,then=0,previous='',drag=null;
 let shadow=options.get('shadow')!=='0',interactive=options.get('touch')!=='0';
 // Festmützen: gleiche Strickmütze, andere Wolle. Bund und Bommel sind eigene Farbflächen.
 const hats={
  weihnacht:{cap:[0xb4262d],hem:0xf4ecdc,bob:0xf7f1e4},
  silvester:{cap:[0x26325c],hem:0xe3b34c,bob:0xf0c65e},
  fasching:{cap:[0xd9604f,0xe9b04a,0x7fae6d,0x5b93b8,0x9a77b5],hem:0xf4ecdc,bob:0xe9b04a},
  fruehling:{cap:[0x7fa671],hem:0xf4ecdc,bob:0xf0cf6a}
 };
 const wool=[];
 owl.root.getObjectByName('Cap').traverse(m=>{
  const color=m.isMesh&&m.geometry.attributes.color;if(!color)return;
  const uv=m.geometry.attributes.uv,n=color.count;let hemFrom=n;
  if(m.name==='RibbedKnit')for(let i=1;i<n;i++)if(uv.getY(i)<uv.getY(i-1)-.5){hemFrom=i;break}
  let sum=0;const light=new Float32Array(n);
  for(let i=0;i<n;i++)sum+=light[i]=.2126*color.getX(i)+.7152*color.getY(i)+.0722*color.getZ(i);
  wool.push({m,color,uv,hemFrom,light,mean:sum/n,own:color.array.slice(),bob:['Knot','Fluff'].includes(m.name)})
 });
 let hat='';
 function setHat(kind){
  const look=hats[kind];if(kind&&!look)return false;
  hat=kind;
  for(const w of wool){
   if(!look){w.color.array.set(w.own);w.color.needsUpdate=true;continue}
   const cap=look.cap.map(h=>new T.Color(h)),hem=new T.Color(look.hem),bob=new T.Color(look.bob);
   for(let i=0;i<w.color.count;i++){
    const base=w.bob?bob:i>=w.hemFrom?hem:cap[Math.floor(w.uv.getX(i)*cap.length*2)%cap.length],k=Math.min(1.35,(w.light[i]/w.mean)**.8);
    w.color.setXYZ(i,Math.min(1,base.r*k),Math.min(1,base.g*k),Math.min(1,base.b*k))
   }
   w.color.needsUpdate=true
  }
  return true
 }
 const actions=new Set(Object.keys(labels).filter(k=>!['turn','route','pursue','approach'].includes(k)));
 const status=()=>({version:8,ready:!lost&&!shaderError,active:c.active,busy:c.busy,
  emotion:c.emotion,blend:c.blend,intensity:c.intensity,airborne:c.airborne,asleep:c.asleep,lamp:c.lamp,paused,compact});
 function plan(items){
  if(typeof items==='string')items=[items];
  if(!Array.isArray(items)||!items.length||items.length>64||!items.every(k=>actions.has(k)))return false;
  c.run(items);return true
 }
 function runLoop(){
  if(!paused&&!lost&&!document.hidden&&w>0&&h>0&&!raf){
   then=performance.now();raf=requestAnimationFrame(frame)
  }
 }
 function halt(){cancelAnimationFrame(raf);raf=0}
 function resize(){
  w=canvas.clientWidth;h=canvas.clientHeight;
  if(w<=0||h<=0){halt();return}
  renderer.setPixelRatio(Math.min(window.devicePixelRatio||1,compact?1.6:2.25,Math.sqrt((compact?1100000:2260000)/(w*h))));
  renderer.setSize(w,h,false);
  Object.assign(camera,{top:h/2,bottom:-h/2,left:-w/2,right:w/2});camera.updateProjectionMatrix();scale=0;
  runLoop()
 }
 function paint(el,x,y,width,height,opacity){
  Object.assign(el.style,{left:x+'px',top:y+'px',width:width+'px',height:height+'px',opacity:String(opacity)})
 }
 function frame(now){
  raf=0;if(paused||lost||document.hidden||!(w&&h))return;
  const dt=Math.max(.001,Math.min(.08,(now-then)/1000));then=now;
  const f=c.step(dt),p=f.pose;
  const base=Math.min(h/526,w/456);
  const expanded=Math.max(p.wave,p.spread);
  const wingFit=Math.min(base,w/667);
  const takeoff=['fly','up','left','right','down','center'].includes(f.action)?Math.min(1,f.progress*6):0;
  const rest=base+(wingFit-base)*Math.max(Math.sqrt(expanded),takeoff);
  const inFlight=Math.min(1,Math.max(f.cam,Math.abs(f.x),f.y));
  const target=rest+(Math.min(h/756,w/964)-rest)*inFlight;
  scale=scale?scale+(target-scale)*(1-Math.exp(-dt*(target<scale?15:10))):target;
  scale=Math.min(scale,w/(371+292*expanded));
  const ground=Math.min(h*.934,h*.49+base*209);
  const floorRoom=Math.max(0,Math.min(w*.265,base*145,w*.485-scale*(191+121*expanded)));
  const travel=Math.max(0,Math.min(w*.29,w*.478-scale*314));
  const x=f.x*travel+floorRoom*f.groundX;
  const room=Math.max(0,ground-.04*h-scale*447);
  const lift=f.y*room+(1-f.y)*Math.min(room*.35,Math.max(0,base-scale)*190)*f.air;
  const height=lift+Math.min(room+12*scale,76*f.hop*scale)+f.dy*scale;
  pivot.position.set(x,h*.5-ground+169*scale+height,0);
  pivot.rotation.set(0,f.spin,f.bank,'ZYX');pivot.scale.setScalar(scale);
  owl.pose(p);
  const l=owl.lampPos.value;
  paint(byId('glow'),w/2+l.x,h/2-l.y,scale*373,scale*357,p.lightLevel*(.45+.35*p.night)*(.24+.76*Math.max(0,Math.cos(f.spin))));
  paint(byId('shadow'),w/2+x,ground-3*scale,scale*(362+100*f.y+92*f.hop),scale*(42+32*f.y+38*f.hop),shadow?.86-.51*Math.max(f.air,Math.min(1,f.hop*1.72)):0);
  renderer.render(scene,camera);
  if(shaderError)return;
  if(previous!==c.active){
   previous=c.active;emit(previous?'action':'idle',status())
  }
  if(!paused&&!lost&&!raf)raf=requestAnimationFrame(frame)
 }
 // Berührungen: Position relativ zur Bildmitte (y nach oben) und welcher Teil von Lumi getroffen ist
 function local(e){const r=canvas.getBoundingClientRect();return [e.clientX-r.left-w/2,h/2-e.clientY+r.top]}
 function zoneAt(x,y){
  const head=owl.neck.localToWorld(new T.Vector3(0,62,20)),lamp=owl.lampPos.value,front=Math.cos(pivot.rotation.y)>.68;
  const ground=h/2-Math.min(h*.934,h*.49+Math.min(h/526,w/456)*209),body=pivot.position;
  if(((x-head.x+20*scale)/(150*scale))**2+((y-head.y-92*scale)/(62*scale))**2<=1)return 'hat';
  if(((x-head.x)/(110*scale))**2+((y-head.y)/(90*scale))**2<=1)return 'head';
  if(front&&Math.hypot(x-lamp.x,y-lamp.y)<62*scale)return 'belly';
  if(((x-body.x)/(200*scale))**2+((y-body.y-41*scale)/(240*scale))**2<=1)return 'body';
  if(y<ground+18*scale)return 'floor';
  if(y>head.y+150*scale)return 'sky';
  return 'air'
 }
 function touched(zone,extra={}){emit('touch',{zone,...extra,...status()})}
 // Diese Zustände darf eine Berührung unterbrechen (Gefühle, Plaudern, Lauschen)
 const gentle=new Set(['','joy','wonder','love','sad','neutral','speak','listen','blink','cuddle','nod']);
 let outside=null;
 // Zum Fenster fliegen, hinausschauen, zurückkommen
 function lookOutside(){
  if(outside||c.asleep)return;
  const steps=[[()=>c.run(['fly','up']),()=>!c.busy],[()=>c.turnBy(Math.PI),1300],[null,3200],[()=>c.turnBy(-Math.PI),1300],[()=>c.run(['center','land']),()=>!c.busy]];
  let i=0,since=performance.now();
  const tick=()=>{
   if(c.asleep||i>=steps.length){outside=null;return}
   const [act,done]=steps[i];
   if(act&&!steps[i].started){act();steps[i].started=true;since=performance.now()}
   const ready=typeof done==='number'?performance.now()-since>=done:(performance.now()-since>250&&done());
   if(ready)i++;
   outside=setTimeout(tick,100)
  };
  tick()
 }
 function move(e){
  if(!drag||drag.id!==e.pointerId||!w)return;
  if(!drag.moved&&Math.hypot(e.clientX-drag.x,e.clientY-drag.y)<5)return;
  drag.moved=true;
  const [x,y]=local(e);
  if(drag.zone==='head'||drag.zone==='hat'){
   // Streicheln über den Kopf
   if(!drag.petted&&!c.busy&&!c.airborne){drag.petted=true;c.pet(x<drag.lx?-1:1);touched('head',{stroke:true})}
   drag.lx=x;return
  }
  if(drag.zone==='body'||drag.zone==='belly'){
   const d=(e.clientX-drag.last)*5/w;drag.last=e.clientX;
   if(d)c.turnBy(d);return
  }
  // Finger neben Lumi: Augen und Kopf folgen ihm
  c.point(x/w*2.7,y/h*2.5);drag.last=e.clientX
 }
 canvas.onpointerdown=e=>{
  if(paused||!interactive||drag||e.button>0)return;
  const [x,y]=local(e);
  drag={id:e.pointerId,x:e.clientX,y:e.clientY,last:e.clientX,lx:x,moved:false,zone:scale?zoneAt(x,y):'air'};if(!e.forwarded)try{canvas.setPointerCapture(e.pointerId)}catch(_){}
 };
 canvas.onpointermove=move;
 canvas.onpointerup=e=>{
  if(!drag||e.pointerId!==drag.id)return;
  move(e);const tap=!drag.moved&&Math.hypot(e.clientX-drag.x,e.clientY-drag.y)<6;drag=null;
  if(!tap||!scale||!interactive)return;
  if(c.asleep){c.run('wake');return}
  const [x,y]=local(e),zone=zoneAt(x,y),calm=!c.airborne&&(!c.busy||gentle.has(c.active));
  if(zone==='head'&&calm){c.pet(x<pivot.position.x?-1:1);touched('head');return}
  if(zone==='hat'&&calm){c.point(0,1.25);c.feel('wonder',false,.8);touched('hat');return}
  if(zone==='belly'&&calm){c.feel('joy',false,1);touched('belly');return}
  if(zone==='floor'&&calm){const dx=x-pivot.position.x;c.hopSide(Math.abs(dx)<45*scale?0:Math.sign(dx));touched('floor');return}
  if(zone==='sky'&&calm){lookOutside();touched('sky');return}
  c.point(x/w*2.7,y/h*2.5);touched(zone)
 };
 canvas.onpointercancel=canvas.onlostpointercapture=()=>{drag=null};
 canvas.onkeydown=e=>{
  if(!interactive||paused||e.repeat)return;
  const act={Enter:'wave',' ':c.airborne?'land':'fly',ArrowLeft:'hopLeft',ArrowRight:'hopRight',ArrowUp:'up',ArrowDown:'down',Escape:'stop'}[e.key];
  if(act){e.preventDefault();plan(act)}
 };
 const api={
  version:8,status,run:plan,hear:text=>plan(interpretation(text)),
  feel:(name,level=1)=>c.feel(name,false,level),
  setEmotion:(name,level=1)=>c.setEmotion(name,level),
  blend:map=>c.setBlend(map),
  look:(x,y)=>{if(!Number.isFinite(x)||!Number.isFinite(y))return false;c.point(Math.max(-1,Math.min(1,x))*1.35,Math.max(-1,Math.min(1,y))*1.25);return true},
  setVoice:level=>{if(!Number.isFinite(level))return false;c.setVoice(level);return true},
  lamp:level=>{if(!Number.isFinite(level))return false;c.lamp=Math.max(0,Math.min(1,level));return true},
  night:on=>{c.night=Boolean(on);return true},
  shadow:on=>{shadow=Boolean(on);return true},
  hat:kind=>setHat(typeof kind==='string'?kind:''),
  interactive:on=>{interactive=Boolean(on);drag=null;return true},
  // Berührung von der App (die WebView selbst nimmt keine Touches an): phase down|move|up|cancel, x/y in CSS-Pixeln
  touch:(phase,x,y)=>{if(phase==='cancel'){drag=null;return true}const f={down:canvas.onpointerdown,move:canvas.onpointermove,up:canvas.onpointerup}[phase];if(!f||!Number.isFinite(x)||!Number.isFinite(y))return false;f({clientX:x,clientY:y,pointerId:1,button:0,forwarded:true});return true},
  speed:value=>{if(!Number.isFinite(value))return false;c.speed=Math.max(.35,Math.min(1.6,value));return true},
  turnBy:c.turnBy,flyPath:c.flyPath,follow:c.follow,
  finishFollow:()=>{c.finishFollow();return true},
  hop:side=>{if(![-1,0,1].includes(side))return false;c.hopSide(side);return true},
  pause:()=>{halt();drag=null;paused=true;return true},
  resume:()=>{paused=false;runLoop();return true},
  reset:()=>{c.reset();scale=0;drag=null;return true},
  stop:()=>{clearTimeout(outside);outside=null;c.stop();return true},
  lookOutside:()=>{lookOutside();return true}
 };
 window.Lumi=Object.freeze(api);
 window.federlicht=window.Lumi;
 canvas.addEventListener('webglcontextlost',e=>{e.preventDefault();lost=true;halt();emit('lost')});
 canvas.addEventListener('webglcontextrestored',()=>{lost=false;resize();emit('ready',status())});
 document.addEventListener('visibilitychange',()=>document.hidden?halt():runLoop());
 window.addEventListener('pagehide',halt);window.addEventListener('pageshow',runLoop);
 new ResizeObserver(resize).observe(canvas);
 resize();emit('ready',status())
}
try{start()}catch(e){console.error(e);fail('Für Lumi wird ein Browser mit WebGL benötigt. Bitte die Datei im Browser öffnen.')}
})();
