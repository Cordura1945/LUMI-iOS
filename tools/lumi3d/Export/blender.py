import os,bpy,math,json,sys
from mathutils import Vector
from pathlib import Path
bpy.ops.wm.read_factory_settings(use_empty=True)
out=Path(sys.argv[sys.argv.index('--')+1] if '--' in sys.argv else 'Lumi-Export').resolve()
data=json.loads((out/'Clips.json').read_text())
s=bpy.context.scene
s.name='Lumi · V8'
s.render.fps=data['fps']
s.render.fps_base=1.0
s.frame_start=0
s.frame_end=data['ranges'][-1]['end']
s.frame_set(0)
bpy.ops.import_scene.gltf(filepath=str(out/'Zeitleiste.glb'))
for i,clip in enumerate(data['ranges']):
 s.timeline_markers.new(str(i+1).zfill(2)+' '+clip['name'],frame=clip['start'])
s.frame_set(0)
s.render.engine='BLENDER_EEVEE_NEXT'
s.render.resolution_x=s.render.resolution_y=1280
s.render.resolution_percentage=100
s.world=bpy.data.worlds.new('Warmes Studiolicht')
s.world.color=(0.45,0.36,0.29)
s.view_settings.view_transform='AgX'
bpy.ops.object.select_all(action='DESELECT')
geo=[x for x in s.objects if x.type=='MESH']
center=Vector((0,0,.225))
lights=bpy.data.collections.new('Licht und Kamera')
s.collection.children.link(lights)
def light(name,color,pos,energy,size):
 l=bpy.data.lights.new(name,'AREA');l.energy=energy;l.shape='DISK';l.size=size;l.color=color
 obj=bpy.data.objects.new(name,l);lights.objects.link(obj)
 obj.location=pos;obj.rotation_euler=(center-obj.location).to_track_quat('-Z','Y').to_euler()
light('Morgenlicht',(1,.90,.78),(-.37,-.69,.92),11,.56)
light('Reflexion',(.84,.9,1),(.48,-.41,.4),4,.46)
light('Kontur',(1,.81,.56),(.22,.37,.79),8,.36)
cam=bpy.data.cameras.new('Porträt');cam.type='ORTHO'
s.camera=bpy.data.objects.new('Porträt',cam);lights.objects.link(s.camera)
s.camera.rotation_euler=(math.pi/2,0,0)
for i,clip in enumerate(data['ranges']):
 action=clip['name']
 fly=action in ('Abheben','Schweben','Landen','Drehen und fliegen')
 wide=action in ('Winken','Flattern')
 cam.ortho_scale=1.16 if fly else (.79 if wide else .555)
 s.camera.location=(0,-1.7,.345 if fly else .228)
 for frame in [clip['start'],clip['end']]:
  cam.keyframe_insert(data_path='ortho_scale',frame=frame)
  s.camera.keyframe_insert(data_path='location',frame=frame)
s.frame_set(0)
s.render.film_transparent=True
s.render.image_settings.file_format='PNG'
s.render.image_settings.color_mode='RGBA'
notes=bpy.data.texts.new('Lumi lesen')
notes.write('LUMI · Animationen bei 30 fps. Die Marker trennen die einzelnen Aktionen. Die GLB-Modelle enthalten diese als getrennte Clips. Steuere für die App die Figur mit Lumi.html.\n\n')
for clip in data['ranges']:
 notes.write('%04d – %04d   %s\n' % (clip['start'],clip['end'],clip['name']))
assert len(bpy.data.actions)>20 and len(s.timeline_markers)==26
for a in bpy.context.screen.areas:
 if a.type!='VIEW_3D':continue
 sp=a.spaces.active;sp.overlay.show_overlays=False;sp.shading.color_type='VERTEX';sp.shading.type='MATERIAL'
 sp.region_3d.view_location=center;sp.region_3d.view_distance=.82;sp.region_3d.view_perspective='CAMERA';sp.region_3d.view_camera_zoom=7
assert len(geo)==77 and len([m for m in geo if m.data.shape_keys])>=11
bpy.ops.wm.save_as_mainfile(filepath=str(out/'Lumi.blend'),compress=True)
