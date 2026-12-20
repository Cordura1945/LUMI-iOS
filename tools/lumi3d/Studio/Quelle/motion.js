/* Time-based controller. Distances are normalized to the available stage.
   No stored poses per frame. Animation channels can be sampled at any dt. */
const labels={sad:'Traurig',love:'Zuneigung',fear:'Ängstlich',mad:'Wütend',neutral:'Entspannen',cuddle:'Kuscheln',pursue:'Folgen',approach:'Anflug',joy:'Freude',wonder:'Staunen',comfort:'Trösten',night:'Mondlicht',day:'Tageslicht',route:'Flugweg',spin:'Drehung',turn:'Drehhüpfer',hopLeft:'Links hüpfen',hopRight:'Rechts hüpfen',hopCenter:'Zur Mitte hüpfen',up:'Nach oben',down:'Nach unten',left:'Nach links',right:'Nach rechts',center:'Zur Mitte',fly:'Abheben',land:'Landen',wave:'Winken',blink:'Blinzeln',nod:'Nicken',listen:'Zuhören',speak:'Plaudern',sleep:'Einschlafen',wake:'Aufwachen',on:'Licht an',off:'Licht aus',flap:'Flattern',hop:'Hüpfen',no:'Kopf schütteln',stop:'Stopp'};
const feelings=['sad','joy','wonder','mad','fear','love'];
for(const name of feelings)labels['say_'+name]=labels[name]+' sprechen';
const flightDemo=['spin','up','left','right','center','land'];
function readCommand(text){
 // „Zur Mitte hüpfen“ and „hüpf zur Mitte“ describe the same step.
 // Don't cross punctuation or a conjunction that separates two actions.
 text=text.replace(/\b(?:(zweimal|zwei mal|dreimal|drei mal|[23]\s*mal)\s+)?((?:nach\s+)?(?:links|rechts)|zur\s+mitte)\s+((?:hüpf|huepf|spring)\w*)\b/giu,
  (_,count,dir,verb)=>[verb,count,dir].filter(Boolean).join(' '));
 const dict={cuddle:'kuschel\\w*|streichel\\w*',joy:'freu\\w*|jubel\\w*|fröhlich|freude',wonder:'staun\\w*|wunder\\w*|neugierig',comfort:'tröst\\w*',night:'mondlicht|nachtmodus|sternennacht',day:'tagmodus|tageslicht|sonnenschein',spin:'dreh\\w*|kreis|pirouette',up:'oben|hoch|höher|aufwärts',down:'unten|runter|tiefer|abwärts',left:'links',right:'rechts',center:'mitte|mittig|zurück',fly:'abheben|heb|starte|schwebe',land:'land\\w*',wave:'wink\\w*',blink:'blinz\\w*',nod:'nick\\w*|ja',no:'schüttel\\w*|nein',listen:'hör\\w*|zuhören|lausch\\w*',speak:'sprich|sprech\\w*|rede\\w*|sag\\w*|plauder\\w*',sleep:'schlaf\\w*|gute nacht',wake:'wach\\w*|aufwachen',on:'(?:licht|lampe|laterne) an',off:'(?:licht|lampe|laterne) aus',flap:'flatter\\w*',hop:'(?:hüpf|huepf)\\w*|spring\\w*',stop:'stopp?|halt'};
 Object.assign(dict,{
  sad:'traurig\\w*|traurigkeit|betrübt|kummer|wein(?:e|en|t)?|einsam|allein|unglücklich',
  mad:'wut|wütend\\w*|wuetend|sauer|zornig|ärgerlich|böse|grimmig',
  love:'zuneigung|liebe|lieb|verliebt|liebevoll|hab dich lieb|mag dich',
  fear:'angst|ängstlich\\w*|aengstlich|erschrocken|erschrick\\w*|fürchte\\w*|gruselig',
  joy:dict.joy+'|glücklich|lache?n?|lächel\\w*|froh|fröhlichkeit|juhu|hurra',
  wonder:dict.wonder+'|erstaunt|überrasch\\w*|verblüfft|wow',
  neutral:'neutral|entspann\\w*'
 });
 let hits=[];
 for(let [key,pat] of Object.entries(dict))for(let m of text.toLowerCase().matchAll(new RegExp('(?:^|[^a-zäöüß])('+pat+')(?=$|[^a-zäöüß])','gu')))hits.push([m.index,key,m.index+m[0].length]);
 // Keep directions attached to their verb. "Hüpf und flieg nach links"
 // is a jump followed by a flight, "Hüpf nach links" is one ground step.
 const dirs={left:'hopLeft',right:'hopRight',center:'hopCenter'};
 let steps=[],byFoot=false;
 for(const m of text.toLowerCase().matchAll(/(?:^|[^a-zäöüß])(flieg\w*)(?=$|[^a-zäöüß])/gu))hits.push([m.index,'flightVerb',m.index+m[0].length]);
 hits.sort((a,b)=>a[0]-b[0]);
 for(let i=0;i<hits.length;i++){
  const [,k,end]=hits[i],next=hits[i+1]?.[1];
  // „Sprich traurig“ is one action, „sprich und sei dann traurig“ is two.
  if((k==='speak'&&feelings.includes(next)||feelings.includes(k)&&next==='speak')&&
    /^(?:\s*(?:ganz|sehr|etwas|ein wenig|bitte|mal))?\s*$/i.test(text.slice(end,hits[i+1][0]+1))){
   steps.push('say_'+(k==='speak'?next:k));i++;byFoot=false;continue
  }
  if(k==='flightVerb'){
   byFoot=false;
   if(!['up','down','right','left','center','fly','land','stop','flightVerb'].includes(next))steps.push('fly');
   continue
  }
  if(k==='hop'){
   byFoot=true;
   const move=dirs[next]||'hop';
   const repeats=text.slice(end,hits[i+1]?.[0]).match(/\b(zweimal|zwei mal|drei mal|dreimal|[23]\s*mal)\b/i);
   const count=repeats?(/^(zwei|2)/i.test(repeats[1])?2:3):1;
   for(let n=0;n<count;n++)steps.push(move);
   if(dirs[next])i++;
   continue
  }
  if(byFoot&&dirs[k]){steps.push(dirs[k]);continue}
  byFoot=false;
  if(!['spin','sad','joy','mad','love','fear','wonder'].includes(k)||steps.at(-1)!==k)steps.push(k)
 }
 return steps.slice(0,24)
}
// Text from a dialogue system can drive the same motion controller.
// Priority goes to explicit commands. Reactions are simple local rules.
function interpretation(text){
 if(typeof text!=='string')return [];
 let s=text.trim().toLowerCase().slice(0,512);
 if(!s)return [];
 const steps=readCommand(s);
 if(steps.length===1&&steps[0]==='sad'&&/nicht mehr traurig|nicht traurig/.test(s))return ['neutral'];
 if(steps.length===1&&steps[0]==='sad'&&/ich (?:bin|fühle)|mir ist|mir geht/.test(s))return ['comfort'];
 if(steps.length)return steps;
 if(/😢|😭|😔|☹|🙁|🥺/.test(s))return ['sad'];
 if(/😘|🥰|❤|🧡|💕/.test(s))return ['love'];
 if(/😡|😠|🤬/.test(s))return ['mad'];
 if(/😱|😨|😰/.test(s))return ['fear'];
 if(/😮|😲|🤩/.test(s))return ['wonder'];
 if(/\b(traurig|angst|allein|einsam|weinen|weine|weh|schlecht)\b|fürchte|😢|😭/.test(s))return ['comfort'];
 if(/geschafft|glücklich|super|hurra|juhu|danke|toll|😊|😄|😃|😆|😁|😂/.test(s))return ['joy'];
 if(/hallo|guten morgen|moin|tschüss|guten tag|huhu|bis bald/.test(s))return ['wave'];
 if(/müde|gähn/.test(s))return ['sleep'];
 if(/stern|wow|magie|zauber|überrasch|✨/.test(s))return ['wonder'];
 if(s.endsWith('?'))return ['listen'];
 return []
}
function controller(){
 const {sin,cos,min,max,abs,PI,exp}=Math,clamp=x=>max(0,min(1,x)),ease=x=>clamp(x)**2*(3-2*clamp(x)),mix=(a,b,u)=>a+(b-a)*u;
 const dur={cuddle:2.48,pursue:Infinity,approach:1.55,joy:3.12,wonder:3.65,comfort:5.38,sad:4.65,mad:3.65,fear:3.66,love:4.15,neutral:.53,night:1.04,day:1.04,spin:2.23,fly:1.58,land:1.88,up:1.84,down:1.59,left:1.77,right:1.97,center:1.54,wave:2.48,blink:.48,nod:1.48,no:1.68,listen:2.85,speak:3.1,sleep:1.58,wake:1,on:.48,off:.48,flap:2.23,turn:.47,hop:.8,hopLeft:.67,hopCenter:.67,hopRight:.67,stop:.1};
 let t=0,time=0,x=0,y=0,spin=0,sleep=0,air=0,q=[],act='',from={},lag=0,vel=0,prevTilt=0,look=0,pitch=0,tilt=0,phase=0,nextBlink=2.3,nextLook=1.6,interest=0,high=0,blink=0,light=.98,pulse=1,touch=0,flutter=0,bank=0,heading=0,settle=0,lead=0,arc=0,drive=0,cam=0,stepFeet=0;
 // Expressions blend independently of locomotion, speech and sleep.
 let held='',intensity=1,blendMap=null;
 const weights=Object.fromEntries(feelings.map(k=>[k,0]));
 const isFeeling=k=>feelings.includes(k);
 for(const name of feelings)dur['say_'+name]=dur.speak;
 function setEmotion(name='',strength=intensity){
  if(name==='neutral'||name===null)name='';
  if(name!==''&&!isFeeling(name)||!Number.isFinite(strength))return false;
  held=name;blendMap=null;intensity=clamp(strength);return true
 }
 // Mehrere Gefühle zugleich, z. B. {sad:.5,love:.5}; die Gewichte gleiten wie bei setEmotion weich hinüber.
 function setBlend(map){
  if(!map||typeof map!=='object')return false;
  const out={};let any=false;
  for(const k of Object.keys(map)){if(!isFeeling(k))return false}
  for(const k of feelings){const v=Number(map[k]||0);if(!Number.isFinite(v)||v<0)return false;if(v>0){out[k]=clamp(v);any=true}}
  held='';blendMap=any?out:null;intensity=1;return true
 }
 function feel(name,keep=false,strength=intensity){
  if(!isFeeling(name)||!setEmotion(keep?name:'',strength))return false;
  run(name);return true
 }
 function relax(){
  setEmotion('');
  if(isFeeling(act)||act.startsWith('say_')||act==='comfort'||act==='cuddle')stop()
 }
 const groundSteps=['hop','hopLeft','hopRight','hopCenter'];
 let groundX=0,pendingTurn=0,turnStep=0,turnStrength=0;
 // A drag supplies a target angle. Rotate up to a quarter turn in the air.
 function turnBy(delta){
  if(!Number.isFinite(delta)||Math.abs(delta)<1e-8)return false;
  if(y>.01){api.angle+=delta;return true}
  if(act!=='turn'&&!q.includes('turn'))run('turn');
  pendingTurn=max(-2*PI,min(2*PI,pendingTurn+delta));return true
 }
 function hopSide(side){
  const k=side<0?'hopLeft':side>0?'hopRight':'hop';
  if((groundSteps.includes(act)||act==='land'||act==='wake')&&q.every(m=>groundSteps.includes(m))){
   if(q.length<6)q.push(k)
  }else run(k)
 }
 let dusk=0, voice=0, voiceTarget=0, voiceHold=0;
 // The goal is a live input. The acceleration and banking are integrated in
 // figure space, including when a new target arrives halfway through a beat.
 let petSide=1;
 function pet(side=1){petSide=side<0?-1:1;run('cuddle')}
 let goal=[0,.58], vx=0,vy=0, endFollow=false, align=0, ax=0,ay=0;
 let eyeX=0,eyeY=0,effort=0, brake=0, swoop=0, preen=0;
 let lastPose=null, transition=null,elapsed=0,prevHop=0,drop=0;
 function follow(px,py){
  if(![px,py].every(Number.isFinite))return false;
  goal=[max(-1,min(1,px)),max(.2,min(1,py))];
  if(act!=='pursue'&&!q.includes('pursue'))run(y>.01?['pursue']:['fly','pursue']);
  endFollow=false;return true
 }
 function finishFollow(){endFollow=true}
 function faceFront(){
  align=Math.atan2(sin(api.angle),cos(api.angle));api.angle=align;
  if(!api.airborne&&abs(align)>.001){
   const delta=-align,after=[act,...q].filter(Boolean);
   run(['turn',...after]);pendingTurn=delta
  }
 }
 function demo(steps){
  // When interrupted in flight, come in for a low pass instead of resetting.
  run(y>.01?['approach',...steps]:steps);
  faceFront()
 }
 let path=null, approach=0, routeU=0;
 // Round the corners of a fingertip stroke in flight space, then sample it
 // by arc length. The motion depends on distance, not touch event timing.
 function flyPath(points){
  if(!Array.isArray(points))return false;
  const dist=(a,b)=>Math.hypot(a[0]-b[0],(a[1]-b[1])*1.15);
  const lerp=(a,b,u)=>[mix(a[0],b[0],u),mix(a[1],b[1],u)];
  let p=[];
  for(const a of points.slice(0,1200)){
   if(!Array.isArray(a)||!Number.isFinite(a[0])||!Number.isFinite(a[1]))continue;
   const xy=[max(-1,min(1,a[0])),max(.17,min(1,a[1]))];
   if(!p.length||dist(p[p.length-1],xy)>.012)p.push(xy)
  }
  if(!p.length)return false;
  for(let j=0;j<3&&p.length>2;j++){
   let rounded=[p[0]];
   for(let i=1;i<p.length;i++){
    rounded.push(lerp(p[i-1],p[i],.25),lerp(p[i-1],p[i],.75))
   }
   rounded.push(p[p.length-1]);p=rounded
  }
  let lengths=[0],total=0;
  for(let i=1;i<p.length;i++){total+=dist(p[i-1],p[i]);lengths.push(total)}
  function at(progress){
   if(progress<=0)return p[0];
   if(progress>=1||!total)return p[p.length-1];
   const d=total*progress;
   let lo=0,hi=p.length-1;
   while(hi-lo>1){let i=(lo+hi)>>1;if(lengths[i]<d)lo=i;else hi=i}
   return lerp(p[lo],p[hi],(d-lengths[lo])/(lengths[hi]-lengths[lo]))
  }
  const inFlight=y>.01;
  approach=.44+.87*dist(inFlight?[x,y]:[x,.52],p[0]);
  path={at,lerp,seconds:max(.38,total/1.26+.41)};
  dur.route=approach+path.seconds;
  run(inFlight?['route']:['fly','route']);
  return true
 }
 // Feed a 0..1 audio envelope to animate the beak without microphone access.
 function setVoice(level){voiceTarget=Number.isFinite(level)?clamp(level):0;voiceHold=.12}
 let api={setEmotion,setBlend,get blend(){return blendMap?{...blendMap}:null},feel,relax,get emotion(){return held},get intensity(){return intensity},turnBy,hopSide,pet,flyPath,setVoice,faceFront,follow,finishFollow,demo,night:false,auto:true,lamp:1,manual:{},speed:1,angle:0,run,step,stop,point,reset,
 get active(){return act},get remaining(){return q.slice()},get airborne(){return y>.01||act==='fly'||act==='up'},get asleep(){return sleep>.5},get busy(){return !!(act||q.length)}};
 function point(h,k){interest=h;high=k;touch=2.8;nextLook=t+3.3}
 function stop(){
  if(y<=.01)y=0;
  if(act==='sleep'||act==='wake')sleep=sleep>.5?1:0;
  if(act==='pursue')vx=vy=0;
  transition=lastPose;elapsed=0;drop=prevHop;
  api.angle+=spin;align=spin=pendingTurn=turnStep=turnStrength=0;q=[];act='';time=0;routeU=0
 }
 function reset(){stop();held='';blendMap=null;intensity=1;for(let k of feelings)weights[k]=0;groundX=0;transition=lastPose=null;drop=prevHop=eyeX=eyeY=effort=brake=swoop=preen=ax=ay=vx=vy=0;voice=voiceTarget=voiceHold=0;api.night=false;cam=lead=arc=drive=stepFeet=prevTilt=x=y=air=flutter=sleep=heading=bank=lag=vel=tilt=look=pitch=settle=interest=high=touch=0;api.angle=0;api.manual={};api.lamp=1;api.auto=true;api.speed=1;nextBlink=t+2;nextLook=t+2}
 function run(steps){
  if(typeof steps==='string')steps=[steps];
  steps=steps.filter(k=>Object.hasOwn(dur,k));if(!steps.length)return;
  stop();api.manual={};q=steps.slice();
  if(sleep&& !['wake','sleep','off','on','stop','day','night'].includes(q[0]))q.unshift('wake');
  start()
 }
 function start(){
  act=q.shift()||'';time=0;
  if(act==='neutral'){held='';blendMap=null}
  if(act=='stop'){stop();return}
  if(sleep>.5&&!['','wake','sleep','on','off','day','night'].includes(act)){q.unshift(act);act='wake'}
  if((act=='sleep'||groundSteps.includes(act))&&y>.01){q.unshift(act);act='land'}
  from={x,y,sleep,groundX};
  turnStep=turnStrength=0;
  if(act==='hopCenter')dur.hopCenter=.67*max(1,Math.ceil(abs(groundX)*3-1e-6));
  if(act==='spin')dur.spin=y>.01?2.23:2.47;
  if(act==='pursue'){vx=ax;vy=ay}
  if(y<.01&&['fly','left','right','up','down','center'].includes(act))phase=-2.3;
  if(act==='day'||act==='night')api.night=act==='night';
  if(act=='on')api.lamp=1;if(act=='off')api.lamp=0
 }
 function step(dt){
  dt=max(0,min(.1,dt))*api.speed;
  elapsed+=dt;
  if(align&&y>.01){const shift=align*(1-exp(-dt*5.7));api.angle-=shift;align-=shift;if(abs(align)<1e-5)align=0}
  t+=dt;time+=dt;touch=max(0,touch-dt);
  const a=act,u=a?clamp(time/dur[a]):0,F=ease(u),rise=ease((u-.14)/.84),bell=sin(PI*u)**2,env=ease(u*4)*ease((1-u)*4),moving=['fly','up','down','right','left','center','land','route','pursue','approach'].includes(a);
  // The face leads the rest of the gesture, then softens after the body
  // settles. A held feeling comes back after a temporary reaction.
  const beat=(lo,hi)=>ease((u-lo)/(hi-lo)),windowed=(a,b,c,d)=>beat(a,b)*(1-beat(c,d));
  const nest=a==='cuddle'?windowed(0,.214,.71,1):0;
  const tone=a.startsWith('say_')?a.slice(4):'',speaking=a==='speak'||!!tone;
  const comforting=a==='comfort',showing=isFeeling(a)||comforting||a==='cuddle'||!!tone;
  const reaction=tone||(comforting?'sad':a==='cuddle'?'love':a);
  const attack=reaction==='fear'||reaction==='wonder'?.065:reaction==='joy'?.099:.128;
  const envelope=showing?windowed(0,attack,.84,1):0;
  const soothe=comforting?beat(.62,.85):0;
  for(const name of feelings){
   const base=blendMap?(blendMap[name]||0):held===name?1:0;
   let goal=mix(base,name===reaction?1:0,envelope);
   if(comforting)goal+=envelope*soothe*((name==='love'?.76:0)-(name==='sad'?1:0));
   let amt=goal*intensity*(1-sleep);
   weights[name]=damp(weights[name],amt,showing?15:9);
   if(amt===0&&weights[name]<.0001)weights[name]=0
  }
  const {sad,joy:happy,wonder:awe,mad,fear,love}=weights;
  const acting=envelope*intensity;
  const joy=a==='joy'?acting:0, wonder=a==='wonder'?acting:0;
  const comfort=comforting?acting:0;
  const downcast=reaction==='sad'?acting:0,fright=a==='fear'?acting:0;
  const blush=a==='love'?acting:0,flareUp=a==='mad'?acting:0;
  const smile=(a==="joy"?ease((intensity-.17)/.44):0)*max(windowed(.115,.17,.414,.48),windowed(.595,.685,.79,.854));
  const tear=downcast*windowed(.276,.382,comforting?.517:.676,comforting?.632:.811)*ease((intensity-.57)/.36);
  const tearPath=downcast?beat(.402,comforting?.645:.808):0;
  const quiver=(.76*sad+.5*fear)*(.51+.49*sin(8.7*t))*sin(t*36.2);
  let mx=0,my=0,hop=0,crouch=0,aimAhead=0,turn=0,arch=0;
  let stride=0, liftFeet=0, spring=0, skipLean=0, sideLook=0;
  const groundSpin=a==='spin'&&from.y<=.01, directed=a==='turn';
  if(groundSpin||directed||groundSteps.includes(a)){
   // Vary the length and height of each beat. The two feet share one
   // ballistic arc. The heading and the ground position lock at contact.
   const beats=groundSpin?[0,.255,.481,.725,1]:null;
   const steps=a==='hopCenter'?Math.round(dur.hopCenter/.67):1;
   const i=beats?beats.slice(1,-1).filter(bound=>u>=bound).length:min(steps-1,Math.floor(u*steps));
   const b=beats?(u-beats[i])/(beats[i+1]-beats[i]):u*steps-i;
   const launch=directed?.163:.205,land=directed?.792:.765;
   const flight=clamp((b-launch)/(land-launch)),arc=4*flight*(1-flight),pivot=ease(flight);
   const load=sin(PI*clamp(b/launch))**2,impact=sin(PI*clamp((b-land)/(1-land)))**2;
   let amplitude=a==='hop'?.67:.445,direction=0;
   if(groundSpin){
    amplitude=[.468,.389,.439,.511][i];
    spin=(i+pivot)*PI/2;direction=1
   }else if(directed){
    const target=max(-PI/2,min(PI/2,pendingTurn));
    if(flight<=.06||!turnStrength){
     turnStep=target;turnStrength=.48+.52*clamp(abs(target)/1.07)
    }else if(flight<.52){
     turnStep=mix(turnStep,target,1-exp(-dt*21))
    }
    direction=Math.sign(turnStep);spin=turnStep*pivot;amplitude=.397*turnStrength
   }else{
    const goal=a==='hopCenter'?0:max(-1,min(1,from.groundX+(a==='hopLeft'?-1:a==='hopRight'?1:0)/3));
    const dx=goal-from.groundX;
    groundX=from.groundX+dx*(i+flight*(.72+.28*flight*(3-2*flight)))/steps;
    if(u>=1)groundX=goal;
    sideLook=Math.sign(dx)*sin(PI*clamp(b/.81))*cos(api.angle);
    skipLean=-.087*arc*Math.sign(dx)
   }
   const power=amplitude/.47;
   turn=direction*(sin(PI*clamp(b/.66))-.27*sin(PI*clamp((b-.57)/.43)));
   hop=amplitude*arc;
   liftFeet=arc*min(1,power);
   stride=direction*.69*liftFeet*sin(PI*flight);
   crouch=(.39*load+.315*impact-.067*arc)*power;
   spring=(.46*load-.41*arc+.61*impact)*power;
  }else if(a==='spin'){
   // An airborne pirouette keeps the continuous flight action.
   spin=2*PI*ease((u-.07)/.855)-.083*sin(2*PI*u);
   turn=sin(PI*2*u)*ease(u*4)*ease((1-u)*3.1)
  }
  if(a==='pursue'){
   // A bounded critically damped servo. The small substeps keep the trajectory
   // stable under uneven redraws. Coasting into the goal also drives the tail.
   for(let delta=dt;delta>1e-7;){
    const h=min(delta,1/120), dx=goal[0]-x,dy=goal[1]-y;
    const g=8.1,fx=g*g*dx-2*g*vx,fy=g*g*dy-2*g*vy;
    let accel=max(1,Math.hypot(fx,fy*1.35)/11.9);
    vx+=h*fx/accel;vy+=h*fy/accel;
    let lim=max(1,Math.hypot(vx,vy*1.35)/1.87);vx/=lim;vy/=lim;
    x=max(-1,min(1,x+vx*h));y=max(.018,min(1,y+vy*h));
    if(abs(x)>=1)vx=0;if(y>=1||y<=.018)vy=0;
    delta-=h
   }
   mx=vx*.62;my=vy*.73;aimAhead=Math.tanh(3.21*(goal[0]-x)+.23*vx);
   arch=abs(mx)*.41;
   if(endFollow&&Math.hypot(x-goal[0],y-goal[1],vx,vy)<.018){x=goal[0];y=goal[1];start()}
  }else if(a==='route'){
   const at=seconds=>{
    if(seconds<=approach)return path.lerp([from.x,from.y],path.at(0),ease(seconds/approach));
    // Ease only the ends, keeping curved flights at nearly constant speed.
    let p=clamp((seconds-approach)/path.seconds),r=min(.33,.31/path.seconds);
    let u=(p<r?p*p/(2*r):p>1-r?1-r-(1-p)**2/(2*r):p-r/2)/(1-r);
    return path.at(u)
   };
   [x,y]=at(time);routeU=clamp((time-approach)/path.seconds);
   const before=at(time-.105),after=at(time+.105),next=at(time+.235);
   mx=max(-1,min(1,(after[0]-before[0])*3.6));
   my=max(-.96,min(.96,(after[1]-before[1])*4.3));
   aimAhead=max(-1,min(1,(next[0]-x)*3.48));
   arch=abs(mx)*.32
  }else if(moving){
   let X=a=='right'?1:a=='left'?-1:a=='center'||a=='land'||a==='approach'?0:from.x;
   let Y=a=='up'?1:a=='down'?.21:a=='land'?0:a==='approach'?.37:a=='fly'?.52:from.y||.52;
   let z=from.y<.01?rise:a=='land'?ease(u*1.30):ease((u-.066)/.922);
   let dist=X-from.x,side=Math.sign(dist);
   x=mix(from.x,X,z);y=mix(from.y,Y,z);
   if(from.groundX&&a!=='land')groundX=mix(from.groundX,0,ease((u-.14)/.47));
   mx=side*min(1.13,.53+.31*abs(dist))*sin(PI*z)**.79;my=(Y-from.y)*sin(PI*z);
   aimAhead=side*ease(u*7.7)*ease((1-u)*2.24);
   arch=abs(dist)*sin(PI*z)**2;
   if(from.y<.01&&a!=='land')crouch=sin(PI*clamp(u*3.78))**2*.79;
   if(a=='land'&&from.y>=.01)crouch=sin(PI*clamp((u-.708)/.245))**2*.91
  }
  ax=mx*1.32;ay=my*.87;
  if(a==='joy'&&from.y<=.01){
   const leap=clamp((u-.086)/.47);
   hop=intensity*(.52*sin(PI*leap)**2+.242*sin(PI*clamp((u-.556)/.32))**2);
   liftFeet=min(1,hop*2.1);
   crouch=intensity*(.56*sin(PI*clamp(u*8.15))**2+.32*sin(PI*clamp((u-.479)/.136))**2);
  }
  if(a=='sleep')sleep=mix(from.sleep,1,F);if(a=='wake')sleep=mix(from.sleep,0,F);
  if(t>nextLook){nextLook=t+2.6+Math.random()*3;interest=(Math.random()-.5)*1.12;high=(Math.random()-.5)*.8}
  if(t>nextBlink+.25)nextBlink=t+2.45+Math.random()*3.5;
  blink=api.auto?sin(PI*clamp((t-nextBlink)/.235))**2:0;
  const auto=api.auto?1:0,quiet=1-sleep,att=auto||touch>0?1:0;
  let follow=att*(a?.2:1)*quiet,breath=auto*sin(t*1.72),wag=a=='wave'?sin(time*10):0;
  let gx=interest*follow+aimAhead*.56+turn*.47+.68*sideLook,gy=high*follow+my*.58;
  // Little shifts of attention, a listening tilt and slight asymmetry at rest.
  const attentive=auto*quiet*(!a?1:0)*(1-air);
  const curious=attentive*(touch>0?ease((2.8-touch)*4)*ease(touch*2):.28*(.5+.5*sin(.94*t))*sin(t*.72));
  gx+=.054*attentive;
  if(a==='fly'&&q[0]==='pursue'){
   const anticipate=ease(u*4.4);
   gx+=anticipate*goal[0]*.78;gy+=anticipate*(goal[1]-.34)*.94;
  }
  if(a==='pursue')gy+=Math.tanh((goal[1]-y)*4)*.69;
  // Look toward a new destination before leaving the turn.
  const nextDir=q[0]==='left'?-1:q[0]==='right'?1:q[0]==='center'?-Math.sign(x):0;
  if(nextDir&&moving){const preview=ease((u-.76)/.24);gx=mix(gx,.61*nextDir,preview)}
  if(a==='up')gy+=.59*ease(u*8)*ease((1-u)*3.3);
  if(a==='land')gy-=.59*ease(u*7)*ease((1-u)*3.5);
  const expr=sad+happy+awe+mad+fear+love;
  // A held face is compatible with a moving gaze. Suppress random
  // distractions only while performing a deliberate reaction.
  gx*=1-.88*acting;gy*=1-.88*acting;
  gx+=wonder*.52*sin(5.3*u-1.6)+fright*.68*sin(time*6.92)*windowed(.06,.18,.7,.88);
  gy+=awe*.25+wonder*.37-downcast*(.08+.40*windowed(.14,.3,.53,.73))+.105*mad;
  gx+=.22*blush*sin(time*2.4)-.16*downcast*sin(6.23*u)+.067*flareUp*sin(7*time);
  if(a==='listen'){gx+=.16*env;gy+=.094*env}
  eyeX=damp(eyeX,gx,19);eyeY=damp(eyeY,gy,17);
  preen=damp(preen,curious*(1-expr),8);
  let aim=petSide*nest*(.125+.093*sin(11*u))+eyeX*.405+turn*.178+(a=='no'?.47*env*sin(u*PI*4):0)+(a=='listen'?.205*env:0);
  let dip=.165*spring+nest*(-.119+.067*sin(14.1*u))-eyeY*.206+.065*abs(mx)+.224*sleep+(a=='nod'?.32*env*sin(u*PI*4):0)+(speaking?.072*sin(time*7)*env:0);
  let roll=-petSide*nest*(.226+.062*sin(9.14*u))+.018*attentive+.118*curious*(1-expr)+.028*sin(t*1.28)*auto-.13*sleep+gx*.088+.11*mx+.051*turn+(a=='listen'?-.318*env*(.78+.22*cos(time*2.7)):0)+(a=='wave'?.18*env:0);
  dip+=.052*sad+.027*downcast*(.6+.4*sin(time*4.8))-.029*happy-.086*joy-.058*fright+.061*mad+.065*flareUp*sin(time*8)*windowed(0,.05,.47,.7)-.055*love;
  roll+=joy*.182*sin(8.7*u)+.14*wonder-.073*sad-.098*comfort+.19*blush+.026*fright*sin(33*t)+.028*mad*sin(3*t);
  aim+=.031*fright*sin(34.1*t)+.124*flareUp*sin(13*time)*windowed(.05,.13,.36,.53);
  crouch+=(1-air)*(.25*sad+.145*love+.34*fear+.19*mad+.16*flareUp*sin(time*4.8)**2+.057*fright*sin(time*32));
  function damp(old,target,k){return mix(old,target,1-exp(-dt*k))}
  dusk=damp(dusk,api.night?1:0,3.54);
  voiceHold=max(0,voiceHold-dt);
  voice=damp(voice,voiceHold?voiceTarget:0,voiceTarget>voice&&voiceHold?34:14);
  look=damp(look,aim,10);pitch=damp(pitch,dip,10);tilt=damp(tilt,roll,8);
  bank=damp(bank,-mx*.296,7.8);
  heading=damp(heading,.577*mx+aimAhead*.185,6.45);
  lead=damp(lead,aimAhead-mx,6);arc=damp(arc,arch,13);
  stepFeet=stride;
  const leaving=moving&&from.y<.01&&a!=='land',landing=a==='land';
  const flying=leaving?ease((u-.097)/.259):landing?ease((.854-u)/.169)*ease(from.y*8):ease(y*11);
  const flyPose=leaving?ease((u-.018)/.328):landing?ease((.901-u)/.235)*ease(from.y*8):flying;
  cam=damp(cam,leaving?ease((u-.065)/.478):landing?ease((1-u)/.382)*ease(from.y*8):flying,13);
  air=damp(air,flying,12);settle=damp(settle,crouch,20);
  flutter=damp(flutter,max(flyPose,a=='flap'?env:0),16);
  if(flutter<.00008)flutter=0;else if(flutter>.99992)flutter=1;
  drive=damp(drive,abs(mx),5);
  // More lift on take-off, fewer strokes at cruising speed. As the owl
  // brakes the primaries fan forward and the feet emerge before touchdown.
  let takeoff=leaving?ease(u*6)*ease((.66-u)*4):0;
  let flare=landing?ease((u-.31)*4.5)*ease((.879-u)*6.8):0;
  brake=damp(brake,max(flare,(drive-abs(mx))*.87),10);
  effort=damp(effort,max(takeoff,max(0,my),.57*flare),8);
  swoop=damp(swoop,flutter*(.22*drive-.125*my-.17*brake),7);
  phase+=dt*(10.42+2.56*effort+.77*sin(3.43*t)+.32*sin(1.17*t)-2.53*drive-.95*brake);
  let glide=.89*ease((drive-.27)/.64)*(.89+.11*cos(t*3.4))*(1-.64*effort)*(1-.83*brake);
  // The faster downstroke leads the flexible wrist and pitches the primaries.
  let stroke=phase-.31*sin(phase-.39)+.062*sin(phase*2+.14);
  let twist=flutter*(.209*cos(stroke-.4)+.065*sin(2*stroke))*(1-glide);
  let joyWing=joy*(.258+.123*sin(time*10.4))+wonder*.084+flareUp*(.071+.026*sin(8*t));
  let amplitude=.66+.133*effort-.106*max(0,-my)+.067*sin(phase*.47)+.035*sin(phase*.243);
  let v=tilt+bank+my*.18+turn*.24+stepFeet*.046+spring*.35;
  vel-=(v-prevTilt)*5;prevTilt=v;
  for(let i=0;i<5;i++){vel+=dt*.2*(-91*lag-10*vel);lag+=dt*.2*vel}
  pulse=damp(pulse,api.lamp*quiet,6);light=pulse*(.981+.019*breath);
  const chat=speaking?env*clamp(.31+.42*sin(time*15+.75*sin(time*3))+.29*sin(time*24+.5)+.19*sin(time*6.43))*(1-.96*exp(-((time-1.47)**2)/.021)):0;
  // A voice envelope takes priority over an open beak, even during a smile.
  const part=max(nest*.197*(.5+.5*cos(16*u)),happy*(.58+.095*sin(time*7)),awe*(.67+.12*sin(time*2.1)),fear*(.335+.054*sin(t*23)),.115*love);
  const articulation=voiceHold>0?1:speaking?env:0;
  let d={sad,happy,awe,mad,fear,love,tear,tearPath,quiver,smile:max(smile,.025*blush),nest,liftFeet,night:dusk,twist:twist-.157*brake,breath,look,pitch:pitch-swoop*.68,tilt,gaze:eyeX,gazeY:eyeY,
   bodyPitch:swoop,steer:bank*2.6,focus:.69*wonder+.51*joy+.37*preen+.31*dusk-.23*comfort,
   offset: flutter*(.109*sin(stroke-.17)*bank*2.6+.038*sin(phase*.544)),
   flex: flutter*(.163*sin(stroke)*bank*2.6+.04*sin(stroke*.24)),
   blink:max(sleep,blink*(1-windowed(.04,.1,.79,.91)*min(1,acting*3)),nest*windowed(.05,.19,.59,.78),
    smile,(a==="love"?ease((intensity-.2)/.5):0)*windowed(.24,.35,.582,.714),(reaction==="sad"?ease((intensity-.23)/.39):0)*windowed(.18,.217,.227,.273),a=='blink'?bell:0),
   talk:max(part*(1-articulation),voiceHold>0?0:chat,voice*quiet),
   brow:a=='listen'?env:speaking?env*.75:gx*.21+.69*joy+wonder-.57*comfort,spread:max(flutter,joyWing),
   flapAngle:.139+amplitude*sin(stroke)*(1-glide)+.064*glide+.184*brake,
   wrist:-.766*cos(stroke+.155)*(1-glide)-.233*glide,
   featherRoll:lead*.099-bank*.194+flutter*.029*sin(t*4.8), stride:stepFeet,
   wave:a=='wave'?env:0,sway:wag*.64+breath*.29,
   hatLag:max(-.14,min(.14,lag))+.031*flutter*cos(stroke)*(1-glide)+.036*stepFeet,tuck:air*(1-.84*brake),crouch:settle+sleep*.57+.291*nest,tail:.154*liftFeet-.36*air+.085*flutter*cos(stroke)-.29*brake,lightLevel:light*(1+.18*nest*sin(u*PI*3)-.27*sad+.125*love+.055*happy*sin(time*11.4)-.14*fright*sin(time*13.8)**2),...api.manual};
  if(transition){
   const f=ease(elapsed/.253);
   for(const k in d)if(!Object.hasOwn(api.manual,k)&&Number.isFinite(transition[k])&&
    !['lightLevel','crouch','liftFeet','stride','night','bodyPitch','breath','tuck','hatLag','steer','tilt','look','pitch'].includes(k))
     d[k]=mix(transition[k],d[k],f);
   if(drop>0){
    hop=mix(drop,hop,f);
    d.liftFeet=mix(transition.liftFeet||0,d.liftFeet,f)
   }
   if(f===1)transition=null
  }
  prevHop=hop;lastPose=d;
  const heave=air*(-6.93*sin(stroke-.64)*(1-glide)+3.38*sin(t*4.78)-11.53*arc+3.46*brake);
  const frame={x,y,groundX,hop,spin:spin+api.angle+heading,bank:bank+skipLean,air,cam,dy:heave,pose:d,action:a,progress:u,routeProgress:a==='route'?routeU:0};
  if(act&&u>=1){
   if(directed){
    api.angle+=spin;pendingTurn-=spin;
    if(abs(pendingTurn)>.0001)q.unshift('turn');else pendingTurn=0
   }else if(a==='spin')api.angle+=spin;
   spin=0;start()
  }
  return frame
 }
 return api
}
