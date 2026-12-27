# Blender 5.3 | blender -b --factory-startup -P tools/orc_axes.py -- [OK O31 O32 O33]
# Work from the original v4 and v6 source art, never from an already turned blade.
from pathlib import Path
import json,struct,math,shutil,sys,bpy
from mathutils import Vector as V, Matrix as M
from math import radians as rad,cos,sin,pi
import numpy as np

project=Path(__file__).resolve().parents[1]
art=project/'模型交付'
output=art/'兽人双斧_v7'
read=lambda p:json.loads(p.read_text(encoding='utf-8-sig'))
args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
X,Y,Z=V((1,0,0)),V((0,1,0)),V((0,0,1))
I=M.Identity(4)
def ry(a):return M.Rotation(rad(a),3,'Y')
def rz(a):return M.Rotation(rad(a),3,'Z')
def base(side):return rz(-32)@ry(-28 if side=='R' else 24)@rz(13 if side=='R' else 11)
def around(center,rot):
 m=rot.to_4x4();m.translation=center-rot@center
 return m
def sample(path,t):
 for i,(a,b) in enumerate(zip(path,path[1:])):
  if t>b[0]:continue
  x=(t-a[0])/(b[0]-a[0])
  before=path[max(i-1,0)];after=path[min(i+2,len(path)-1)]
  def slope(l,r):return 0 if l*r<=0 else 2*l*r/(l+r)
  result=[]
  for k in range(1,len(a)):
   rate=lambda p,q:(q[k]-p[k])/max(1.e-6,q[0]-p[0])
   d=rate(a,b)
   left=slope(rate(before,a),d);right=slope(d,rate(b,after))
   result.append(a[k]+(b[k]-a[k])*x*x*(3-2*x)+(b[0]-a[0])*x*(1-x)*((1-x)*left-x*right))
  return result
 return path[-1][1:]

# Unit directions in stage space. Arm length stays fixed, only the shoulder,
# elbow and wrist rotate. The last three columns drive the socket frame.
right=[
 (.12,-29,-21,-20, -9,-19,17, -13,-24,-9),
 (.225,-22,-32,10, 7,-14,21, -10,-58,4),
 (.285,-12,-33,20, 14,-11,18, -9,-73,8),
 (.34,8,-34,21, 19,-14,14, 2,-57,-1),
 (.38,28,-26,18, 24,-9,9, -6,-18,3),
 (.405,37,-13,5, 25,-2,5, -4,17,4),
 (.43,39,-6,-10, 25,2,-1, 0,55,3),
 (.46,33,1,-24, 23,6,-10, 7,89,8),
 (.515,26,1,-32, 18,6,-16, 12,109,13),
 (.567,26,-1,-32, 18,5,-16, 12,110,14),
 (.662,17,-18,-33, 22,-10,-4, -12,84,-4),
 (.762,-6,-27,-30, 12,-22,8, -35,38,-12),
 (.88,-26,-12,-29, -10,-14,17, -32,-7,0)]
left=[
 (.12,22,19,-13, 29,-18,22, -24,10,9),
 (.24,17,25,-11, 32,-12,23, -15,-6,7),
 (.34,14,27,-17, 36,-5,18, -12,1,5),
 (.43,12,26,-18, 35,2,22, -6,23,12),
 (.54,9,26,-20, 35,1,24, 4,24,14),
 (.705,16,19,-23, 34,-14,21, -6,18,11),
 (.88,25,11,-19, 31,-22,18, -20,24,9)]

def align(a,b):
 # Transport the roll with the hinge plane, including when the wrist changes direction.
 def frame(axis):
  x=axis.normalized();z=x.cross(Y).normalized()
  return M((x,z.cross(x),z)).transposed()
 return frame(b)@frame(a).transposed()

def correct_arms(root):
 rig=root.data;ad=root.animation_data;ad.use_nla=False;ad.action=None
 for p in root.pose.bones:p.matrix_basis=I
 rest={b.name:b.matrix_local.copy() for b in rig.bones}
 def head(b):return rest[b].translation
 # Reverse the bit at its socket. The hand and sleeve stay unmirrored.
 axis=base('R')@Z
 reverse=around(head('Hand.R'),M.Rotation(pi,3,axis))
 for tag in ('TwinAxes','FangEdges'):
  ob=pieces.get(tag)
  if not ob:continue
  for v in ob.data.vertices:
   if ob.vertex_groups[v.groups[0].group].name=='Hand.R':v.co=reverse@v.co
  ob.data.update()
 # Carry the king's longer handle outside the right shoulder plate.
 carry=16 if code=='OK' else 10
 lean=-14 if code=='OK' else -6
 for clip in ('Move','Death'):
  ad.action=bpy.data.actions[clip]
  targets={}
  for f in range(int(ad.action.frame_end)+1):
   sc.frame_set(f)
   turn=carry if clip=='Move' else carry*max(0,1-f/12)**2
   spread=rz(turn)
   for k,delta in [('Arm.R',spread),('Hand.R',spread.transposed())]:
    b=root.pose.bones[k];r=rest[k].to_3x3()
    q=(r.transposed()@delta@r).to_quaternion()
    v=b.rotation_quaternion.copy()
    tip=(r.transposed()@ry(lean*turn/carry)@r).to_quaternion()
    targets.setdefault(k,[]).append(q@v if k=='Arm.R' else v@q@tip)
  for l in ad.action.layers:
   for strip in l.strips:
    for bag in strip.channelbags:
     for fc in bag.fcurves:
      if not fc.data_path.endswith('rotation_quaternion'):continue
      k=fc.data_path.split('"')[1]
      if k in targets:
       for point in fc.keyframe_points:point.co.y=targets[k][round(point.co.x)][fc.array_index]
       fc.update()
 a=bpy.data.actions['Attack'];ad.action=a
 duration=int(a.frame_end)
 data={}
 for side,keys in [('R',right),('L',left)]:
  arm='Arm.'+side;lower='Elbow.'+side;wrist='Hand.'+side
  orig=base(side)
  up=head(lower)-head(arm);down=head(wrist)-head(lower)
  start_turn=rz(carry if side=='R' else 0)
  start=[*tuple(start_turn@up*100),*tuple(start_turn@down*100),-32,-28+lean if side=='R' else 24,13 if side=='R' else 11]
  curve=[(0,*start),*keys,(1,*start)]
  prev={}
  for f in range(duration+1):
   sc.frame_set(f)
   spine=root.pose.bones['Spine'].matrix@rest['Spine'].inverted()
   values=sample(curve,f/duration)
   upper=align(up,V(values[:3]));fore=align(down,V(values[3:6]))
   yaw,pitch,roll=values[6:];hand=rz(yaw)@ry(pitch)@rz(roll)@orig.transposed()
   parent=spine.to_3x3()
   for k,m in [(arm,upper),(lower,fore),(wrist,hand)]:
    r=rest[k].to_3x3()
    q=(r.transposed()@parent.transposed()@m@r).to_quaternion().normalized()
    if k in prev and q.dot(prev[k])<0:q.negate()
    prev[k]=q.copy()
    data.setdefault(k,[]).append(q)
    parent=m
 # Use the existing Action ID and keep its NLA references, markers and other channels.
 for layer in a.layers:
  for strip in layer.strips:
   for bag in strip.channelbags:
    for fc in bag.fcurves:
     if not fc.data_path.endswith('rotation_quaternion'):continue
     k=fc.data_path.split('"')[1]
     if k not in data:continue
     fc.keyframe_points.clear()
     fc.keyframe_points.add(duration+1)
     fc.keyframe_points.foreach_set('co',[v for i,q in enumerate(data[k]) for v in (float(i),q[fc.array_index])])
     for point in fc.keyframe_points:point.interpolation='LINEAR'
     fc.update()
 ad.action=None
 for p in root.pose.bones:p.matrix_basis=I
 ad.use_nla=True;sc.frame_set(0)
 bpy.context.view_layer.update()

def glb_read(path):
 buf=path.read_bytes();n=struct.unpack_from('<I',buf,12)[0]
 d=json.loads(buf[20:20+n])
 return d,bytearray(buf[28+n:28+n+d['buffers'][0]['byteLength']])
def glb_write(path,d,raw):
 d['buffers']=[{'byteLength':len(raw)}];raw.extend(bytes((-len(raw))%4))
 js=json.dumps(d,ensure_ascii=False,separators=(',',':')).encode();js+=b' '*((-len(js))%4)
 path.write_bytes(struct.pack('<4sIII4s',b'glTF',2,28+len(js)+len(raw),len(js),b'JSON')+js+struct.pack('<I4s',len(raw),b'BIN\x00')+raw)


def publish_glb():
 # Preserve embedded maps and material slots. Bake the six
 # new rotation tracks from Blender in glTF node space, retaining the original time grid.
 source=src.with_suffix('.glb')
 out=folder/source.name
 ad=root.animation_data
 ad.use_nla=False;ad.action=bpy.data.actions['Attack'];sc.frame_set(0)
 bpy.ops.object.select_all(action='DESELECT')
 for ob in [root,*pieces.values()]:ob.select_set(True)
 bpy.context.view_layer.objects.active=root
 bpy.ops.export_scene.gltf(filepath=str(out),export_format='GLB',export_extras=True,
  use_selection=True,use_active_scene=True,export_yup=True,export_cameras=False,export_lights=False,
  export_normals=True,export_texcoords=True,export_animations=True,export_animation_mode='ACTIONS',
  export_force_sampling=True,export_frame_range=False,export_frame_step=1,export_anim_single_armature=True,
  export_skins=True,export_morph=False,export_vertex_color='ACTIVE',export_materials='NONE',
  export_active_vertex_color_when_no_material=True,export_apply=False,export_leaf_bone=False,export_shared_accessors=True)
 ad.action=None
 for p in root.pose.bones:p.matrix_basis=I
 ad.use_nla=True;sc.frame_set(0);bpy.context.view_layer.update()
 bpy.ops.object.select_all(action='DESELECT');root.select_set(True)
 d,raw=glb_read(out);old,b=glb_read(source)
 def append(data):
  raw.extend(bytes((-len(raw))%4));idx=len(d['bufferViews'])
  d['bufferViews'].append(dict(buffer=0,byteOffset=len(raw),byteLength=len(data)))
  raw.extend(data);return idx
 for k in ('images','textures','materials','samplers','extensionsUsed'):d[k]=old[k]
 for im in d['images']:
  vi=old['bufferViews'][im['bufferView']];start=vi.get('byteOffset',0)
  im['bufferView']=append(b[start:start+vi['byteLength']])
 names={n['name']:n for n in old['nodes']}
 for n in d['nodes']:
  orig=names[n['name']]
  if 'mesh' in n:
   for p,p0 in zip(d['meshes'][n['mesh']]['primitives'],old['meshes'][orig['mesh']]['primitives']):
    p['material']=p0['material']
 for a in d['animations']:
  prev=next(c for c in old['animations'] if c['name']==a['name'])
  a['extras']=prev['extras']
 d['scenes'][0]['name']=code+'_v7'
 glb_write(out,d,raw)

def open_source():
 global src,root,pieces,sc,folder,entry
 version='暮境四王_v6' if code=='OK' else '全兵种_v4'
 entry=next(e for e in read(art/version/'兵种索引.json') if e['id']==code)
 src=art/version/entry['files']['source']
 folder=output/src.parent.name
 bpy.ops.wm.open_mainfile(filepath=str(src),load_ui=False,use_scripts=False)
 bpy.context.preferences.filepaths.save_version=0
 sc=bpy.context.scene
 root=next(o for o in sc.objects if o.type=='ARMATURE')
 pieces={o.name.split('_')[1]:o for o in sc.objects if o.name.startswith(code+'_') and o.type=='MESH'}

def publish():
 folder.mkdir(parents=True,exist_ok=True)
 for f in src.parent.glob(code+'_*.png'):
  if f.name.endswith(('_unit.png','_formation.png')):continue
  shutil.copyfile(f,folder/f.name)
 for k,v in entry['files'].items():entry['files'][k]=(folder/Path(v).name).relative_to(output).as_posix()
 publish_glb()
 bpy.ops.wm.save_as_mainfile(filepath=str(folder/src.name),compress=True,relative_remap=False)
 prefs=bpy.context.preferences.addons['cycles'].preferences;prefs.compute_device_type='OPTIX';prefs.refresh_devices()
 for d in prefs.devices:d.use=d.type=='OPTIX'
 for scene,suffix in [(sc,'unit')]+[(s,'formation')for s in bpy.data.scenes if '满编' in s.name]:
  scene.frame_set(21);scene.render.filepath=str(folder/(code+'_'+suffix+'.png'))
  scene.cycles.samples=44;scene.cycles.denoiser='OPTIX'
  bpy.ops.render.render(write_still=True,scene=scene.name)
 return entry

if __name__=='__main__':
 result=[]
 for code in ('OK','O31','O32','O33'):
  if args and code not in args:continue
  open_source();correct_arms(root);result.append(publish())
 if len(result)==4:
  (output/'兵种索引.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
