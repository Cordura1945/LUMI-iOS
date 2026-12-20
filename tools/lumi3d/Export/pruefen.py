import os, bpy, json, sys
from pathlib import Path
src=Path(__file__).resolve().parents[1]/'Modelle'
clips=json.loads((src/'Clips.json').read_text())['ranges']
if '--' in sys.argv:
 f=sys.argv[-1]
 bpy.ops.wm.read_factory_settings(use_empty=True)
 bpy.context.scene.render.fps=30
 bpy.ops.import_scene.gltf(filepath=str((src/f).resolve()))
 assert len([ob for ob in bpy.context.scene.objects if ob.type=='MESH'])==77
 names=set(t.name for o in bpy.data.objects if o.animation_data for t in o.animation_data.nla_tracks)
 print('CLIPS',f,len(names),sorted(names))
 assert len(names)==26 and all(i['name'] in names for i in clips),names
else:
 s=bpy.context.scene
 assert s.frame_end==clips[-1]['end'] and len(s.timeline_markers)==26
 assert all(s.timeline_markers[i].frame==x['start'] for i,x in enumerate(clips))
 o=bpy.data.objects['Owl']
 def value(k,prop,num):
  a=clips[num];v=[]
  for j in range(a['start'],a['end']+1,3):
   s.frame_set(j)
   v.append(bpy.data.objects[k].data.shape_keys.key_blocks[prop].value)
  return [min(v),max(v)]
 for num,k,pr in [(8,'BrowPlume','Pleading'),(10,'SleepingLash_L','Smile'),(12,'BrowPlume','Furious'),(3,'Throat','Speak'),(21,'FlightFeathers','Spread')]:
  vals=value(k,pr,num);print('MORPH',pr,vals);assert vals[1]>.6
 for num in (16,18,23):
  clip=clips[num];p=[]
  for i in range(clip['start'],clip['end']+1,3):
   s.frame_set(i);p.append(o.matrix_world.translation.copy())
  print('POSITION',clip['name'],min(x.x for x in p),max(x.x for x in p),max(x.z for x in p))
  if num==18:assert max(x.z for x in p)>.03
  if num==23:assert max(x.x for x in p)>.18 and min(x.x for x in p)<-.18
 print('TIMELINE OK')
