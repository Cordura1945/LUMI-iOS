/* Node 20+. Exports real glTF channels, no rendered frames or sprites.
   Run from any folder. The original, unmodified Three r160 exporter is
   included with its MIT license. Lumi's geometry has no image textures. */
'use strict';
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const out=path.resolve(process.argv[2]||'Lumi-Export');
fs.mkdirSync(out,{recursive:true});
const source=path.resolve(__dirname,'../Quelle');
const T=require(path.join(source,'three.min.js'));
const read=name=>fs.readFileSync(path.join(source,name),'utf8');
const {makeOwl,controller}=new Function(read('owl.js')+'\n'+read('motion.js')+'\nreturn {makeOwl,controller}')();
global.window=global;
global.FileReader=class{readAsArrayBuffer(blob){blob.arrayBuffer().then(a=>{this.result=a;this.onloadend()})}};
const exporter=fs.readFileSync(path.join(__dirname,'GLTFExporter.js'),'utf8')
 .replace('import {','const {').replace("from 'three';","=T;")
 .replace(/^import .*$/m,'const decompress=()=>{throw Error("Unsupported compressed texture")};')
 .replace('export { GLTFExporter };','return GLTFExporter;');
const Exporter=new Function('T',exporter)(T);
const fps=30;
const library=[
 ['Ruhe',[],null,126],['Blinzeln',['blink']],['Zuhören',['listen']],['Sprechen',['speak']],
 ['Nicken',['nod']],['Kopfschütteln',['no']],['Winken',['wave']],['Kuscheln',['cuddle']],
 ['Traurig',['sad']],['Trösten',['comfort']],['Fröhlich',['joy']],['Staunen',['wonder']],
 ['Wütend',['mad']],['Ängstlich',['fear']],['Liebevoll',['love']],
 ['Hüpfen',['hop']],['Hüpfen links',['hopLeft']],['Hüpfen rechts',['hopRight']],
 ['Drehung mit vier Hüpfern',['spin']],['Flattern',['flap']],
 ['Abheben',['fly']],['Schweben',[],'fly',114],['Landen',['land'],'fly'],
 ['Drehen und fliegen',['spin','up','left','right','center','land']],
 ['Einschlafen',['sleep']],['Aufwachen',['wake'],'sleep']
];
const floatBuffer=arr=>{const a=Float32Array.from(arr);return Buffer.from(a.buffer)};
const u32=n=>{const b=Buffer.alloc(4);b.writeUInt32LE(n);return b};
function snapshot(root){
 const rows=[];
 function capture(o){
  for(const child of o.children)capture(child);
  rows.push([o.name,o.position.toArray(),o.quaternion.toArray(),o.scale.toArray(),o.morphTargetInfluences?.slice()||[]])
 }
 capture(root);return rows
}
function animate(owl){
 const frames=[],ranges=[];
 let seed=812;
 const previous=Math.random;
 Math.random=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296);
 for(const [name,steps,initial,fixedLength] of library){
  const c=controller();c.auto=name==='Ruhe'||name==='Schweben';
  if(initial){c.run(initial);while(c.busy)c.step(1/fps);for(let i=0;i<30;i++)c.step(1/fps)}
  if(steps.length)c.run(steps);
  const start=frames.length;
  function sample(dt){
   const f=c.step(dt),q=owl.root;
   q.rotation.set(0,f.spin,f.bank,'ZYX');
   const pivot=new T.Vector3(0,.169,0);
   q.position.set(.196*f.x+.057*f.groundX,.26*f.y+.076*f.hop+.001*f.dy+.169,0)
    .sub(pivot.applyQuaternion(q.quaternion));
   owl.pose(f.pose);
   frames.push(snapshot(q))
  }
  sample(0);
  if(fixedLength){
   for(let i=0;i<fixedLength;i++)sample(1/fps);
   const last=frames.length-1,span=name==='Schweben'?6:14;
   for(let k=1;k<=span;k++){
    const pose=frames[last-span+k],f=k/span,w=f*f*(3-2*f);
    for(let n=0;n<pose.length;n++)for(let j=1;j<=4;j++){
     let a=pose[n][j],b=frames[start][n][j];
     if(j===2)new T.Quaternion().fromArray(a).slerp(new T.Quaternion().fromArray(b),w).toArray(a);
     else for(let h=0;h<a.length;h++)a[h]+=(b[h]-a[h])*w
    }
   }
  }else{
   while(c.busy){sample(1/fps);assert(frames.length-start<900)}
   for(let i=0;i<16;i++)sample(1/fps)
  }
  ranges.push({name,start,end:frames.length-1})
 }
 Math.random=previous;
 return {frames,ranges}
}
function compile(base,frames,ranges,single=false){
 const len=base.readUInt32LE(12),g=JSON.parse(base.subarray(20,20+len));
 const chunks=[base.subarray(28+len,28+len+g.buffers[0].byteLength)];
 let cursor=chunks[0].length;
 function append(b){
  const start=cursor;chunks.push(b);cursor+=b.length;
  if(cursor%4){let count=4-cursor%4;chunks.push(Buffer.alloc(count));cursor+=count}
  return start
 }
 function accessor(values,type,arity,times=false){
  const bytes=floatBuffer(values);assert(values.every(Number.isFinite));
  const view=g.bufferViews.push({buffer:0,byteOffset:append(bytes),byteLength:bytes.length})-1;
  const item={bufferView:view,componentType:5126,type,count:values.length/arity};
  if(times){item.min=[0];item.max=[Math.fround(values.at(-1))]}
  return g.accessors.push(item)-1
 }
 assert.equal(g.nodes.length,frames[0].length);
 for(const [i,n] of g.nodes.entries())assert.equal(n.name,frames[0][i][0]);
 const seen=new Set();
 for(const [i,n] of g.nodes.entries()){
  if(seen.has(n.name))n.name+='_'+i;
  seen.add(n.name)
 }
 const plans=single?[{name:'Lumi',start:0,end:frames.length-1}]:ranges;
 g.animations=[];
 for(const {name,start,end} of plans){
  const clip={name,channels:[],samplers:[]};
  const input=accessor(Array.from({length:end-start+1},(_,i)=>i/fps),'SCALAR',1,true);
  for(let n=0;n<g.nodes.length;n++){
   const node=g.nodes[n];
   for(let j=1;j<=4;j++){
    const dest=['','translation','rotation','scale','weights'][j];
    const arity=frames[start][n][j].length;if(!arity)continue;
    const def=node[dest]||(j===4?g.meshes[node.mesh].weights:null)||[[],[0,0,0],[0,0,0,1],[1,1,1],Array(arity).fill(0)][j];
    let last=null,animated=false;
    const values=[];
    for(let t=start;t<=end;t++){
     let v=frames[t][n][j];
     if(j===2&&last&&v.reduce((sum,x,i)=>sum+x*last[i],0)<0)v=v.map(x=>-x);
     if(!animated&&v.some((x,i)=>Math.abs(x-def[i])>1e-6))animated=true;
     last=v;values.push(...v)
    }
    if(!animated)continue;
    const output=accessor(values,j===4?'SCALAR':j===2?'VEC4':'VEC3',j===4?1:arity);
    const sampler=clip.samplers.push({input,output,interpolation:'LINEAR'})-1;
    clip.channels.push({sampler,target:{node:n,path:dest}})
   }
  }
  assert(clip.channels.length>0,name);g.animations.push(clip)
 }
 g.asset.generator='Lumi V8 · Three.js r160';
 g.buffers[0].byteLength=cursor;
 const json=Buffer.from(JSON.stringify(g),'utf8'),body=Buffer.concat([json,Buffer.alloc((4-json.length%4)%4,32)]);
 return Buffer.concat([u32(0x46546c67),u32(2),u32(28+body.length+cursor),u32(body.length),u32(0x4e4f534a),body,u32(cursor),u32(0x004e4942),...chunks])
}
async function run(){
 let baked;
 for(const compact of [false,true]){
  const o=makeOwl(T,{compact});
  o.root.scale.setScalar(.001);o.root.updateMatrixWorld(true);
  o.root.traverse(m=>{
   if(!m.isMesh)return;
   // Vertex colors in glTF are normalized even when stored as FLOAT.
   const colors=m.geometry.attributes.color.array;
   for(let i=0;i<colors.length;i++)colors[i]=Math.max(0,Math.min(1,colors[i]));
   if(m.material.name==='Paper')m.material.emissive.setRGB(.63,.27,.055);
   if(m.material.name==='Pearl')m.material.emissive.setRGB(.75,.72,.68)
  });
  const base=Buffer.from(await new Exporter().parseAsync(o.root,{binary:true,trs:true,onlyVisible:false}));
  if(!baked)baked=animate(o);
  const {frames,ranges}=baked;
  const file=compact?'Lumi-Mobil.glb':'Lumi.glb';
  fs.writeFileSync(path.join(out,file),compile(base,frames,ranges));
  console.log(file,frames.length,'Frames,',ranges.length,'Clips');
  if(!compact){
   fs.writeFileSync(path.join(out,'Zeitleiste.glb'),compile(base,frames,ranges,true));
   fs.writeFileSync(path.join(out,'Clips.json'),JSON.stringify({fps,ranges},null,2))
  }
 }
}
run().catch(e=>{console.error(e);process.exitCode=1});
