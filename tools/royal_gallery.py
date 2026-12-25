"""Blender 5.3. Build a self-contained, true-scale comparison from the four court rigs."""
import bpy,json,math
from math import pi,cos,sin,radians
from pathlib import Path
art=Path(__file__).resolve().parents[1]/'模型交付/暮境四王_v6'
units=json.loads((art/'兵种索引.json').read_text(encoding='utf8'))
bpy.ops.wm.open_mainfile(filepath=str(art/units[0]['files']['source']),load_ui=False,use_scripts=False)
bpy.context.preferences.filepaths.save_version=0
sc=bpy.context.scene
for s in list(bpy.data.scenes):
 if s!=sc:bpy.data.scenes.remove(s)
sc.name='暮境四王 · 王庭列像'
first=next(o for o in sc.objects if o.type=='ARMATURE').users_collection[0]
sc.collection.children.unlink(first)
for o in sc.objects:
 if o.type=='MESH':o.scale.x*=1.57;o.scale.y*=1.47
for i,u in enumerate(units):
 if i:
  with bpy.data.libraries.load(str(art/u['files']['source']),link=False)as (src,out):
   out.collections=[n for n in src.collections if n.startswith(u['id']+' ·')]
  col=out.collections[0]
 else:col=first
 instance=bpy.data.objects.new(u['displayName'],None);sc.collection.objects.link(instance)
 instance.instance_type='COLLECTION';instance.instance_collection=col
 instance.location.x=[-3.36,-1.13,1.07,3.17][i]
 instance.scale=(u['scale']/.107,)*3
 instance.rotation_euler.z=-[.41,.58,.43,.01][i]
prefs=bpy.context.preferences.addons['cycles'].preferences;prefs.compute_device_type='OPTIX';prefs.refresh_devices()
for dev in prefs.devices:dev.use=dev.type=='OPTIX'
sc.render.resolution_x=1920;sc.render.resolution_y=688;sc.render.resolution_percentage=100
sc.cycles.samples=44;sc.cycles.denoiser='OPTIX'
sc.frame_end=416;sc.frame_set(0);sc.camera.data.ortho_scale=8.83
for frame,tag in [(10,'Move'),(112,'Attack'),(305,'Death')]:
 if frame!=305:sc.timeline_markers.new(tag,frame=frame)
for i,u in enumerate(units):
 sc.timeline_markers.new(u['id']+' · Death',frame=118+round(120*u['animationSeconds']['Attack']))
for angle,label in [(21,'四王同阵'),(55,'四王俯视')]:
 a=radians(angle);sc.camera.rotation_euler=(pi/2-a,0,0)
 sc.camera.location=(0,-13*cos(a),1.067+13*sin(a))
 sc.render.filepath=str(art/(label+'.png'))
 if angle==21:bpy.ops.wm.save_as_mainfile(filepath=str(art/'四王同阵.blend'),compress=True,relative_remap=False)
 bpy.ops.render.render(write_still=True,scene=sc.name)
