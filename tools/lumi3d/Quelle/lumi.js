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
 const actions=new Set(Object.keys(labels).filter(k=>!['turn','route','pursue','approach'].includes(k)));
 const status=()=>({version:8,ready:!lost&&!shaderError,active:c.active,busy:c.busy,
  emotion:c.emotion,intensity:c.intensity,airborne:c.airborne,asleep:c.asleep,lamp:c.lamp,paused,compact});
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
 function move(e){
  if(!drag||drag.id!==e.pointerId||!w)return;
  if(!drag.moved&&Math.abs(e.clientX-drag.x)<5)return;
  const d=(e.clientX-drag.last)*5/w;drag.last=e.clientX;drag.moved=true;
  if(d)c.turnBy(d)
 }
 canvas.onpointerdown=e=>{
  if(paused||!interactive||drag||e.button>0)return;
  drag={id:e.pointerId,x:e.clientX,y:e.clientY,last:e.clientX,moved:false};canvas.setPointerCapture(e.pointerId)
 };
 canvas.onpointermove=move;
 canvas.onpointerup=e=>{
  if(!drag||e.pointerId!==drag.id)return;
  move(e);const tap=!drag.moved&&Math.hypot(e.clientX-drag.x,e.clientY-drag.y)<6;drag=null;
  if(!tap||!scale||!interactive)return;
  if(c.asleep){c.run('wake');return}
  const rect=canvas.getBoundingClientRect(),x=e.clientX-rect.left-w/2,y=h/2-e.clientY+rect.top;
  const head=owl.neck.localToWorld(new T.Vector3(0,62,20)),lamp=owl.lampPos.value;
  if(!c.busy&&!c.airborne){
   if(Math.cos(pivot.rotation.y)>.68&&Math.hypot(x-lamp.x,y-lamp.y)<55*scale){c.lamp=c.lamp?0:1;emit('lamp',status());return}
   if(((x-head.x)/(110*scale))**2+((y-head.y)/(90*scale))**2<=1){c.pet(x<head.x?-1:1);return}
  }
  c.point(x/w*2.7,y/h*2.5)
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
  setVoice:level=>{if(!Number.isFinite(level))return false;c.setVoice(level);return true},
  lamp:level=>{if(!Number.isFinite(level))return false;c.lamp=Math.max(0,Math.min(1,level));return true},
  night:on=>{c.night=Boolean(on);return true},
  shadow:on=>{shadow=Boolean(on);return true},
  interactive:on=>{interactive=Boolean(on);drag=null;return true},
  speed:value=>{if(!Number.isFinite(value))return false;c.speed=Math.max(.35,Math.min(1.6,value));return true},
  turnBy:c.turnBy,flyPath:c.flyPath,follow:c.follow,
  finishFollow:()=>{c.finishFollow();return true},
  hop:side=>{if(![-1,0,1].includes(side))return false;c.hopSide(side);return true},
  pause:()=>{halt();drag=null;paused=true;return true},
  resume:()=>{paused=false;runLoop();return true},
  reset:()=>{c.reset();scale=0;drag=null;return true},
  stop:()=>{c.stop();return true}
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
