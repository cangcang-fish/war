from pathlib import Path
import sys,bpy,json,struct,math,shutil,hashlib
from mathutils import Vector as V, Matrix as M
import numpy as np
base=Path.cwd()
art=base/'模型交付'
codes=['O84','O15','U84']
tags=['Greataxe','StormStaff','SoulLamp','ColdFlame']
def open_unit(c):
 global code,src,folder,root,sc,pieces
 code=c
 src=art/'武器试样_v8'/code/(code+'.blend')
 folder=art/'武器试样_v9'/c
 folder.mkdir(exist_ok=True,parents=True)
 bpy.ops.wm.open_mainfile(filepath=str(src),load_ui=False,use_scripts=False)
 bpy.context.preferences.filepaths.save_version=0
 bpy.context.preferences.filepaths.file_preview_type='NONE'
 sc=bpy.context.scene
 root=next(o for o in sc.objects if o.type=='ARMATURE')
 pieces={o.name.split('_')[1]:o for o in sc.objects if o.name.startswith(c+'_') and o.type=='MESH'}
def parts(ob):
 m=ob.data
 group=list(range(len(m.vertices)))
 def find(x):
  while group[x]!=x:x=group[x]
  return x
 for e in m.edges:
  a,b=[find(j) for j in e.vertices];group[max(a,b)]=min(a,b)
 result={}
 for v in m.vertices:result.setdefault(find(v.index),[]).append(v.index)
 return list(result.values())

def point(ob,ids):
 return sum((ob.data.vertices[i].co for i in ids),V())/len(ids)
def pose():
 ad=root.animation_data;ad.use_nla=False;ad.action=bpy.data.actions['Attack']
 sec=.7955 if code=='O84' else .7525
 t=sec*60;sc.frame_set(int(t),subframe=t%1);bpy.context.view_layer.update()
def world(b,p):
 return root.matrix_world@root.pose.bones[b].matrix@root.data.bones[b].matrix_local.inverted()@p
def fmt(p):return [round(x,5) for x in p]
def pixels():
 used=np.zeros((128,128),dtype=bool)
 for ob in pieces.values():
  m=ob.data
  uv=np.array([l.uv[:] for l in m.uv_layers.active.data])*128
  for p in m.polygons:
   q=uv[p.loop_start:p.loop_start+p.loop_total].astype(int)
   x,y=q.min(axis=0);xx,yy=q.max(axis=0);used[y:yy+1,x:xx+1]=True
 return used
def origin(tag):
 ob=pieces[tag];gg=parts(ob);m=ob.data
 if tag=='Greataxe':
  ids=[i for j,i in enumerate(gg[12]) if j%12 in [5,6]]
  p=min(ids,key=lambda i:world('Haft',m.vertices[i].co).z)
  return 'Haft',m.vertices[p].co.copy()
 if tag=='StormStaff':
  return 'Hand.R',point(ob,gg[11])
 return 'Coldflame',point(ob,gg[0])
def marker():
 tag=['Greataxe','StormStaff','ColdFlame'][codes.index(code)]
 bone,p=origin(tag)
 spine=root.data.bones['Spine']
 chest=spine.head_local.lerp(spine.tail_local,.57)
 return {'release':(bone,p),'chest':('Spine',chest)}
def anchors():
 pose()
 result={}
 for k,(bone,p) in marker().items():
  local=root.data.bones[bone].matrix_local.inverted()@p
  def convert(q):return fmt((q.x,q.z,-q.y))
  result[k]=dict(bone=bone,offset=fmt(local),at_release=convert(world(bone,p)))
 return result

def glb_read(path):
 buf=path.read_bytes();n=struct.unpack_from('<I',buf,12)[0]
 d=json.loads(buf[20:20+n])
 return d,bytearray(buf[28+n:28+n+d['buffers'][0]['byteLength']])
def glb_write(path,d,raw):
 d['buffers']=[{'byteLength':len(raw)}];raw.extend(bytes((-len(raw))%4))
 js=json.dumps(d,ensure_ascii=False,separators=(',',':')).encode();js+=b' '*((-len(js))%4)
 path.write_bytes(struct.pack('<4sIII4s',b'glTF',2,28+len(js)+len(raw),len(js),b'JSON')+js+struct.pack('<I4s',len(raw),b'BIN\x00')+raw)


def storm():
 # Grounded wrist, longer neck, faceted core centered on a rigid shaft.
 ob=pieces['StormStaff'];g=parts(ob)
 axis=(point(ob,g[11][-4:])-point(ob,g[11][:4])).normalized()
 for j in range(3,14):
  for i in g[j]:ob.data.vertices[i].co+=axis*(.174 if j>3 else .086)
 for i in g[0]:
  v=ob.data.vertices[i]
  if v.co.z>1.45:v.co+=axis*.174
 for group in (g[0][:8],g[0][8:]):
  cp=point(ob,group)
  for i in group:
   v=ob.data.vertices[i];v.co=cp+.82*(v.co-cp)
 ob.data.update()
 # Shorten only the layers buried in the right glove. Keep the rear cuff and elbow fixed.
 sleeve=pieces['Body'];groups=parts(sleeve)
 pivot=root.data.bones['Hand.R'].head_local
 along=(root.data.bones['Elbow.R'].head_local-pivot).normalized()
 for j in [40,41,43]:
  for i in groups[j]:
   v=sleeve.data.vertices[i];u=(v.co-pivot).dot(along)
   side=v.co-pivot-u*along
   if j==40 and u<.06:v.co=pivot+along*(.093 if u<0 else .139)+side*(.58 if u<0 else .85)
   if j==41 and u<.1:v.co=pivot+along*.167+side*.86
   if j==43:v.co=pivot+along*(u+.076)+side*.85
 sleeve.data.update()
 # Apply world rotations to shoulder, elbow and wrist independently.
 # Re-express them as parent-local quaternions so roll never bends the staff.
 def smooth(a,b,f):
  x=min(1,max(0,(f-a)/(b-a)));return x*x*(3-2*x)
 def rot(a,axis):return M.Rotation(math.radians(a),3,axis)
 ad=root.animation_data;ad.use_nla=False;ad.action=bpy.data.actions['Attack']
 track={k:[] for k in ['Arm.R','Elbow.R','Hand.R']}
 for f in range(106):
  sc.frame_set(f)
  p=smooth(25,44,f)*(1-smooth(58,79,f));r=smooth(30,45,f)*(1-smooth(60,80,f))
  prev=M.Identity(3)
  shoulder,elbow,hand=[root.pose.bones[n].head.copy() for n in track]
  weapon=world('Hand.R',point(ob,g[11]))-hand
  def aim(a,b,t):
   q=a.rotation_difference(V(b))
   return M.Identity(3).to_quaternion().slerp(q,t).to_matrix()
  upper=aim(elbow-shoulder,(.94,.18,-.29),p)
  lower=aim(hand-elbow,(.44,-.865,.254),p)
  wrist=aim(weapon,(.865,.065,.497),r)
  # Keep the butt outside the elbow during the draw and the return.
  fore=lower@(hand-elbow).normalized()
  shaft=wrist@weapon.normalized()
  gap=fore.angle(shaft)
  need=max(0.,math.radians(70)-gap)*smooth(0,9,f)*(1-smooth(93,105,f))
  if need>0:
   axis=shaft.cross(fore).normalized()
   lower=M.Rotation(need*.73,3,axis)@lower
   wrist=M.Rotation(-need*.27,3,axis)@wrist
  for key,delta in zip(track,[upper,lower,wrist]):
   b=root.pose.bones[key];frame=b.matrix.to_3x3().normalized()
   q=b.rotation_quaternion.copy()
   if p or r or need:q=q@(frame.transposed()@prev.transposed()@delta@frame).to_quaternion()
   q.normalize()
   if track[key] and q.dot(track[key][-1])<0:q.negate()
   track[key].append(q)
   prev=delta
 for bag in ad.action.layers[0].strips[0].channelbags:
  for fc in bag.fcurves:
   if fc.data_path.endswith('rotation_quaternion'):
    key=fc.data_path.split('"')[1]
    if key not in track:continue
    for pt in fc.keyframe_points:pt.co[1]=track[key][round(pt.co[0])][fc.array_index]
    fc.update()
 sc.frame_set(0)
def lamp():
 ob=pieces['SoulLamp'];g=parts(ob)
 axis=(point(ob,g[10])-point(ob,g[5])).normalized()
 for j in range(5,11):
  for idx in g[j]:
   v=ob.data.vertices[idx]
   v.co+=axis*[.043,.061,.046,.031,.015,0][j-5]
 center=point(ob,g[11])
 for j in [13,15,16,18,19,21]:
  for k,idx in enumerate(g[j]):
   v=ob.data.vertices[idx];delta=v.co-center;delta.z=0
   v.co+=delta.normalized()*[0,.019,.016,0][k//6]
 ob.data.update()
def forge():
 m=pieces['Greataxe'];g=parts(m)
 # Change only the inner shoulder of the primary bevel; do not move the cutting rails.
 for row in range(1,12):
  vv=[m.data.vertices[i] for i in g[12][12*row:12*row+12]]
  for i in (3,8):
   vv[i].co=vv[i].co.lerp(vv[2 if i==3 else 9].co,.48 if row in (2,3,7,8) else .24)
 m.data.update()
def emit():
 source=src.with_suffix('.glb')
 out=folder/source.name
 ad=root.animation_data
 ad.use_nla=False;ad.action=bpy.data.actions['Attack'];sc.frame_set(0)
 bpy.ops.object.select_all(action='DESELECT')
 for ob in [root,*pieces.values()]:ob.select_set(True)
 bpy.context.view_layer.objects.active=root
 # The v5 model already has its 1.28 multiplier on the root node.
 saved=root.scale.copy();root.scale=(1,1,1);bpy.context.view_layer.update()
 bpy.ops.export_scene.gltf(filepath=str(out),export_format='GLB',export_extras=True,
  use_selection=True,use_active_scene=True,export_yup=True,export_cameras=False,export_lights=False,
  export_normals=True,export_texcoords=True,export_animations=code=='O15',export_animation_mode='ACTIONS',
  export_force_sampling=True,export_frame_range=False,export_frame_step=1,export_anim_single_armature=True,
  export_skins=True,export_morph=False,export_vertex_color='ACTIVE',export_materials='NONE',
  export_active_vertex_color_when_no_material=True,export_apply=False,export_leaf_bone=False,export_shared_accessors=True)
 root.scale=saved;ad.action=None
 for p in root.pose.bones:p.matrix_basis=M.Identity(4)
 ad.use_nla=True;sc.frame_set(0);bpy.context.view_layer.update()
 bpy.ops.object.select_all(action='DESELECT');root.select_set(True)
 # Transfer only changed mesh buffers. Only O15 Attack needs three replacement rotation curves.
 d,b=glb_read(source);fresh,raw=glb_read(out)
 def bones(doc):return [doc['nodes'][i]['name'] for i in doc['skins'][0]['joints']]
 assert bones(d)==bones(fresh)
 data={}
 for i,v in enumerate(d['bufferViews']):
  p=v.get('byteOffset',0);data[i]=b[p:p+v['byteLength']]
 for im in d['images']:data[im['bufferView']]=(folder/im['name']).read_bytes()
 def slot(doc,tag):
  node=next(n for n in doc['nodes'] if n['name']==code+'_'+tag)
  return doc['meshes'][node['mesh']]['primitives'][0]
 for tag in (tags+['Body'] if code=='O15' else tags):
  if tag not in pieces:continue
  x,y=slot(d,tag),slot(fresh,tag)
  attrs=dict(x['attributes'],indices=x['indices'])
  new=dict(y['attributes'],indices=y['indices'])
  assert set(attrs)==set(new),(attrs,new)
  for key,ix in attrs.items():
   old=d['accessors'][ix];cur=fresh['accessors'][new[key]]
   idx=old['bufferView'];v=fresh['bufferViews'][cur['bufferView']]
   assert sum(a['bufferView']==idx for a in d['accessors'])==1
   p=v.get('byteOffset',0);data[idx]=raw[p:p+v['byteLength']]
   d['bufferViews'][idx]=dict(v);d['accessors'][ix]=dict(cur,bufferView=idx)
 if code=='O15':
  def tracks(doc):
   clip=next(a for a in doc['animations'] if a['name']=='Attack')
   return {doc['nodes'][c['target']['node']]['name']:clip['samplers'][c['sampler']] for c in clip['channels'] if c['target']['path']=='rotation'}
  for name in ['Arm.R','Elbow.R','Hand.R']:
   old=d['accessors'][tracks(d)[name]['output']];new=fresh['accessors'][tracks(fresh)[name]['output']]
   assert old['count']==new['count']==106 and old['type']==new['type']=='VEC4'
   v=fresh['bufferViews'][new['bufferView']];p=v.get('byteOffset',0)+new.get('byteOffset',0)
   assert len(data[old['bufferView']])==106*16
   data[old['bufferView']]=raw[p:p+106*16]
 result=bytearray()
 for i,v in enumerate(d['bufferViews']):
  result.extend(bytes(-len(result)%4))
  v.update(byteOffset=len(result),byteLength=len(data[i]))
  result.extend(data[i])
 glb_write(out,d,result)
 bpy.ops.wm.save_as_mainfile(filepath=str(folder/src.name),compress=True,relative_remap=False)

if __name__=='__main__':
 report={}
 for c in codes:
  open_unit(c);pose()
  for p in src.parent.glob('*.png'):shutil.copyfile(p,folder/p.name)
  {'O84':forge,'O15':storm,'U84':lamp}[code]()
  report[c]=anchors()
  if c=='O84':
   sc.frame_set(48)
   ob=pieces['Greataxe'];g=parts(ob)
   low=min((world('Haft',ob.data.vertices[i].co) for i in g[12]),key=lambda p:p.z)
   report[c]['landing']={'frame':48,'projected':fmt((low.x,0,-low.y))}
  print('REVISED',code,report[c])
  emit()
 (art/'武器试样_v9'/'anchors.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf8')
