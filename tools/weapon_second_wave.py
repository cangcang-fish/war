from pathlib import Path
import sys,bpy,json,struct,math,shutil,hashlib
from mathutils import Vector as V, Matrix as M
import numpy as np
base=Path.cwd()
art=base/'模型交付'
codes=['E11','H11','U25','H84']
tags=['Longbow','Sword','Shield','Scepter','IceCrystal','Barrel','Carriage']
def open_unit(c):
 global code,src,folder,root,sc,pieces
 code=c
 src=next((art/'全兵种_v4').glob('*/*/'+code+'.blend'))
 folder=art/'武器试样_v10'/c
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

hit=dict(E11=.6665,H11=.6,U25=.86,H84=.86)
def point(ob,ids):
 return sum((ob.data.vertices[i].co for i in ids),V())/len(ids)
def pose():
 ad=root.animation_data;ad.use_nla=False;ad.action=bpy.data.actions['Attack']
 t=hit[code]*sc.render.fps;sc.frame_set(int(t),subframe=t%1);bpy.context.view_layer.update()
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

# Reserve only empty 8 px cells in the 128px atlas. Each tile has a one-pixel gutter.
def paint():
 global cells,maps,lit
 mask=pixels()
 allowed=[(x,y) for y in range(0,128,8) for x in range(0,128,8) if not mask[y:y+8,x:x+8].any()]
 maps=[bpy.data.images[code+'_'+tag+'.png'] for tag in ('Color','MR')]
 pix=[np.array(im.pixels[:],dtype=np.float32).reshape(128,128,4) for im in maps]
 cells={};lit=np.zeros((128,128,4),'f');lit[:,:,3]=1
 def tile(key,colors,rough,metal,glow=0):
  x,y=allowed.pop(0);cells[key]=(x,y)
  cs=np.array([list(bytes.fromhex(s)) for s in colors.split()])/255
  for j in range(8):
   for i in range(8):
    u,v=min(6,max(i,1)),min(6,max(j,1))
    k=0 if v==1 or (u==1 and v<5) or (u==2 and v==2) else 2 if (v==6 and 3<=u<6) or (v==5 and u==5) else 1
    pix[0][y+j,x+i,:3]=cs[k]
    pix[1][y+j,x+i,:3]=[1,rough+[.04,0,-.06][k],metal]
    lit[y+j,x+i,:3]=glow
 if code=='E11':
  tile('heart','361d23 603021 90502b',.9,.04)
  tile('maple','6f3522 b26633 da9550',.84,.06)
  tile('honey','ac7034 e0b463 f2d58e',.76,.16)
  tile('flax','625144 aa9064 c8b484',.94,0)
  tile('tie','392126 75332b aa5434',.91,0)
 elif code=='H11':
  tile('wood','392128 613c2f 875340',.94,.03)
  tile('rim','784422 c1964d e1bc6a',.63,.74)
  tile('shine','a3672e d9af61 f2dfb2',.52,.88)
  tile('seal','162131 283546 3a4559',.88,.15)
  tile('back','313249 475569 697a8e',.72,.62)
  tile('flat','536780 8993a6 b8c6d4',.6,.82)
  tile('edge','97aaba d2e2df f3ecd3',.44,.96)
 elif code=='U25':
  tile('socket','191a30 312c47 5c5370',.71,.64)
  tile('silver','465172 849ac3 c6c6de',.56,.85)
  tile('ice','264487 5387ca 94c6e4',.6,.04,.04)
  tile('shade','182253 284c89 3a81ba',.6,.08)
  tile('lit','467fb9 7ccce1 c3edf7',.52,.04,.12)
  tile('core','75cade c1f4f4 e6ffff',.46,.04,1.)
  tile('heart','3866b0 6bd1ec b5f4ff',.5,.03,.78)
 else:
  tile('dark','0e0e18 14141d 211f27',.95,.02)
  tile('cold','1b1b29 2a2836 3e4252',.86,.56)
  tile('cast','282a37 424756 5f6471',.7,.7)
  tile('steel','4a4b59 707a88 a2a8ae',.6,.78)
  tile('bevel','677380 9fa9b2 d8d5bd',.51,.82)
  tile('brass','553227 936039 b6884a',.68,.68)
  tile('band','77452a ba8046 e0b578',.61,.74)
  tile('oak','452629 73432c 9b6237',.91,.03)
  tile('cut','512b21 995830 bd8046',.85,.02)
 for im,data,tag in zip(maps,pix,['Color','MR']):
  im.pixels.foreach_set(data.ravel());im.update()
  im.filepath_raw=str(folder/(code+'_'+tag+'.png'))
  im.file_format='PNG';im.save()
  payload=(folder/(code+'_'+tag+'.png')).read_bytes()
  if im.packed_file:im.unpack(method='REMOVE')
  im.pack(data=payload,data_len=len(payload))
  im.filepath='//'+code+'_'+tag+'.png'
 if code=='U25':
  im=bpy.data.images.new('U25_CoreMask',128,128,alpha=False)
  im.colorspace_settings.name='Non-Color';im.pixels.foreach_set(lit.ravel());im.update()
  im.filepath_raw=str(folder/'U25_CoreMask.png');im.file_format='PNG';im.save();im.pack();im.filepath='//U25_CoreMask.png'
def tint(ob,ids,select):
 m=ob.data;uv=m.uv_layers.active.data;lookup={v:i for i,v in enumerate(ids)}
 for p in m.polygons:
  if p.vertices[0] not in lookup:continue
  i=lookup[p.vertices[0]]
  color=select(i,len(p.vertices))
  if not color:continue
  x,y=cells[color]
  for j,l in enumerate(p.loop_indices):
   if len(p.vertices)==4:
    u,v=[(0,0),(1,0),(1,1),(0,1)][j]
   else:
    a=j*math.tau/len(p.vertices)
    u,v=.5+.5*math.cos(a),.5+.5*math.sin(a)
   uv[l].uv=((x+1.15+u*5.7)/128,(y+1.15+v*5.7)/128)
def stretch(ob,ids,k,w,pivot=None):
 m=ob.data
 for h in range(0,len(ids),k):
  ring=ids[h:h+k];p=point(ob,ring)
  for i in ring:
   v=m.vertices[i];v.co=p+(v.co-p)*w
   if pivot is not None:v.co+=pivot

# Edit only selected, already sampled channels. Preserve location, rotation and rest axes elsewhere.
def keyframe(name,path,f,value):
 curves=root.animation_data.action.layers[0].strips[0].channelbags[0].fcurves
 for fc in curves:
  if fc.data_path!='pose.bones["'+name+'"].'+path:continue
  k=fc.keyframe_points[f]
  assert k.co.x==f
  k.co.y=value[fc.array_index]
  fc.update()
def rotate(name,f,axis,deg):
 p=root.pose.bones[name]
 basis=p.matrix.to_3x3().normalized()
 q=p.rotation_quaternion @ (basis.inverted()@M.Rotation(math.radians(deg),3,axis)@basis).to_quaternion()
 q.normalize();q.make_compatible(p.rotation_quaternion)
 keyframe(name,'rotation_quaternion',f,q)
def ease(a,b,f):
 t=min(1,max(0,(f-a)/(b-a)))
 return t*t*(3-2*t)
def curve(f,*pairs):
 for (a,x),(b,y) in zip(pairs,pairs[1:]):
  if a<=f<=b:return x+(y-x)*ease(a,b,f)
 return 0.
def flat(ob,ids,col):tint(ob,ids,lambda i,n:col)
def archer():
 import bmesh
 ob=pieces['Longbow'];g=parts(ob);m=ob.data
 bow=root.data.bones['Bow'];nock=root.data.bones['Nock']
 up=(point(ob,g[5][8:16])-point(ob,g[0][8:16])).normalized()
 side=up.cross(bow.head_local-nock.head_local).normalized()
 shelf=bow.head_local+up*.138-side*.074
 hand=point(pieces['Body'],parts(pieces['Body'])[42])
 pad=hand+V((.079,-.03,.05))
 shift=pad-nock.head_local
 offset=nock.matrix_local.to_3x3().inverted()@shift
 # Bend both limbs using the existing string driver. End knots and cord share exactly the same weights.
 def flex(ids,factor):
  ob.vertex_groups['Bow'].add(ids,1-factor,'REPLACE')
  ob.vertex_groups['Nock'].add(ids,factor,'REPLACE')
 for base in (0,5):
  ids=g[base]
  for row,k in enumerate([0,.002,.024,.058,.116,.177,.213,.24]):
   rr=ids[row*8:row*8+8]
   stretch(ob,rr,8,[1,1,1.11,1.14,1.17,1.16,1.08,1.0][row])
   if k:flex(rr,k)
  def grain(i,n):
   row,lane=divmod(i,8)
   if n!=4 or row==6:return 'heart'
   if lane in (2,3):return 'heart'
   if lane in (5,6) and row in (1,2,4,5):return 'honey'
   return 'maple'
  tint(ob,ids,grain)
  for j,wt in [(1,.002),(2,.18),(3,.225)]:
   ring=g[base+j];stretch(ob,ring,8,1.12)
   flex(ring,wt);flat(ob,ring,'honey' if j!=3 else 'tie')
  cord=g[base+4];stretch(ob,cord,5,1.31);flex(cord[:5],.213);flat(ob,cord,'flax')
  for i in cord[5:]:m.vertices[i].co+=shift
 flat(ob,g[10],'tie')
 # Leave a small serving around the nocking point. The runtime owns arrow geometry and flight.
 for idx,i in enumerate(g[11]):
  phi=idx%6*math.tau/6
  v=m.vertices[i]
  v.co=pad+up*(.031 if idx>=6 else -.031)+(side*math.cos(phi)+up.cross(side)*math.sin(phi))*.019
 flat(ob,g[11],'tie')
 bm=bmesh.new();bm.from_mesh(m);bm.verts.ensure_lookup_table()
 bmesh.ops.delete(bm,geom=[bm.verts[i] for ids in g[12:] for i in ids],context='VERTS')
 bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
 bm.to_mesh(m);bm.free();m.update()
 for f in range(94):
  sc.frame_set(f)
  p=root.pose.bones['Nock']
  parent=root.pose.bones['Bow'].matrix @ bow.matrix_local.inverted()
  mat=parent@nock.matrix_local
  contact=world('Hand.R',pad)
  anchor=mat.inverted()@contact
  if f==34:draw=anchor.copy()
  if f>34:
   aim=(parent@shelf)-(parent@(nock.matrix_local@draw))
   r=curve(f,(34,0),(36,.12),(40,1),(42,.918),(44,.967),(47,.946),(57,.94),(79,0))
   anchor=draw.lerp(mat.inverted()@((parent@shelf)-aim.normalized()*.224),r)
   anchor=anchor.lerp(mat.inverted()@contact,ease(60,79,f))
  anchor-=offset
  keyframe('Nock','location',f,anchor)
 return dict(release=('Nock',pad),arrow_rest=('Bow',shelf),finger=('Hand.R',pad))
def guard():
 ob=pieces['Shield'];g=parts(ob);m=ob.data
 center=m.vertices[g[0][112]].co.copy()
 normal=(center-m.vertices[g[0][113]].co).normalized()
 def rim(i,n):
  row,j=divmod(i,14)
  if i==112:return None
  if i==113 or row<2:return 'wood'
  if row==2:return 'shine' if j in (0,1,2,11,12,13) else 'rim'
  if row==3:return 'shine' if j in (1,7,11,13) else 'rim'
  return 'wood' if row==4 else 'seal'
 tint(ob,g[0],rim)
 for j in range(1,7):flat(ob,g[j],'shine')
 for j in g[0][42:70]:m.vertices[j].co+=normal*.008
 m.update()
 ob=pieces['Sword'];g=parts(ob);blade=g[10]
 for row,scale in enumerate([1.02,1.13,1.2,1.21,1.16,1]):
  stretch(ob,blade[row*8:row*8+8],8,scale)
 def bevel(i,n):
  lane=i%8
  if n!=4:return 'back'
  if lane in [0,3,4,7] or i//8==4:return 'edge'
  return 'flat' if lane in (1,5) else 'back'
 tint(ob,blade,bevel);ob.data.update()
 for f in range(43):
  sc.frame_set(f)
  rotate('Forearm.L',f,'Y',curve(f,(0,0),(9,-19),(13,-18),(17,-7),(23,-4),(36,0)))
  rotate('Forearm.R',f,'Z',curve(f,(0,0),(11,7),(16,-5),(21,-16),(26,-12),(37,0)))
 return dict(release=('Sword',point(ob,blade[-8:])),blade_base=('Sword',point(ob,blade[:8])),shield=('Shield',center,normal))

def lich():
 ob=pieces['IceCrystal'];g=parts(ob)
 p=point(ob,g[0][:6]);top=point(ob,g[0][-6:]);axis=(top-p).normalized()
 for j,ids in enumerate(g):
  for i in ids:
   v=ob.data.vertices[i];d=v.co-p
   v.co=p+axis*d.dot(axis)*1.135+(d-axis*d.dot(axis))*(1.24 if j==0 else 1.12)
  if j==0:
   def ice(i,n):
    row,lane=divmod(i,6)
    if n!=4:return 'shade'
    return [['shade','ice','shade','ice','shade','ice'],['core','heart','core','heart','core','heart'],['lit','ice','shade','lit','ice','lit']][row][lane]
   tint(ob,ids,ice)
  else:tint(ob,ids,lambda i,n:'lit' if i%4==0 else 'ice' if i%4 in (1,2) else 'shade')
 ob.data.update()
 rod=pieces['Scepter'];sp=parts(rod)
 for j in (8,10):tint(rod,sp[j],lambda i,n:'silver' if i%6 in (0,2) else 'socket')
 for j in (9,11):tint(rod,sp[j],lambda i,n:'lit' if i%6==2 else 'ice')
 for f in range(121):
  sc.frame_set(f)
  rotate('IceScepter',f,'X',curve(f,(0,0),(18,13),(34,21),(43,14),(52,5),(66,12),(105,0)))
 # Keep the staff outside the crown as the original fall settles. A world yaw preserves ground clearance.
 root.animation_data.action=bpy.data.actions['Death']
 for f in range(79):
  sc.frame_set(f);rotate('IceScepter',f,'Z',26*ease(27,43,f))
 root.animation_data.action=bpy.data.actions['Attack']
 return dict(release=('IceScepter',point(ob,g[0][6:18]),axis),tip=('IceScepter',point(ob,g[0][-6:])))
def cannon():
 ob=pieces['Barrel'];g=parts(ob)
 ids=g[2]
 center=point(ob,ids[64:80]);axis=(center-point(ob,ids[-16:])).normalized()
 for j,w in enumerate([1,1,1.046,1.04,1.016,1,1]):stretch(ob,ids[16*j:16*j+16],16,w)
 def flare(i,n):
  row,j=divmod(i,16)
  if row==2:return 'bevel' if j in (0,1,3,6,7,12) else 'steel'
  return ['cast','steel','bevel','bevel','cold','dark','dark'][row]
 tint(ob,ids,flare)
 flat(ob,g[3],'dark')
 # Sink the original tube cap behind the bore, then line the recess to the lip.
 for v in g[0][-16:]+g[3]:
  ob.data.vertices[v].co-=axis*.073
 for v in ids[-16:]:ob.data.vertices[v].co-=axis*.089
 tint(ob,g[0],lambda i,n:'dark' if n>4 else 'cast' if i%16 in (0,1,7,8,9,15) else 'cold')
 for j in (4,5,6,7,8):
  tint(ob,g[j],lambda i,n:('band' if i//16==1 else 'brass') if j in (5,8) else ('steel' if i//16==1 else 'cast'))
 ob.data.update()
 car=pieces['Carriage'];gc=parts(car)
 for j in (1,2,4,7,14,16,19):tint(car,gc[j],lambda i,n:'cut' if i%4 in (0,1) else 'oak')
 sc.frame_set(0)
 initial={k:root.pose.bones[k].rotation_quaternion.copy() for k in ['Wheel.L','Wheel.R','Carriage','Barrel']}
 start=root.pose.bones['Carriage'].location.copy()
 back=root.pose.bones['Barrel'].location.copy()
 local=root.data.bones['Barrel'].matrix_local.to_3x3().inverted()@axis
 for f in range(121):
  keyframe('Carriage','location',f,start)
  for b,q in initial.items():keyframe(b,'rotation_quaternion',f,q)
  recoil=curve(f,(52,0),(54,.15),(57,.284),(59,.291),(69,.117),(80,-.009),(87,0))
  keyframe('Barrel','location',f,back-local*recoil)
 return dict(release=('Barrel',center,axis),chest=('Carriage',root.data.bones['Carriage'].head_local+V((0,0,.135))))
def anchors(points):
 if 'chest' not in points:
  b=root.data.bones['Spine'];points['chest']=('Spine',b.head_local.lerp(b.tail_local,.57))
 result={}
 # Use glTF-style interpolation of sampled parent-local transforms, including subframe hit times.
 def sample(t):
  global sampled
  sampled={}
  def local():
   return {b.name:(b.parent.matrix.inverted()@b.matrix if b.parent else b.matrix.copy()) for b in root.pose.bones}
  sc.frame_set(int(t));a=local()
  sc.frame_set(int(t)+1);b=local()
  for node in root.pose.bones:
   m=a[node.name].lerp(b[node.name],t%1)
   sampled[node.name]=(sampled[node.parent.name] if node.parent else root.matrix_world)@m
 def at(b,p):return sampled[b]@root.data.bones[b].matrix_local.inverted()@p
 def convert(q):return fmt((q.x,q.z,-q.y))
 def record(k,info,when):
  bone,p,*direction=info
  inv=root.data.bones[bone].matrix_local.inverted()
  r=dict(bone=bone,offset=fmt(inv@p))
  r[when]=convert(at(bone,p))
  if direction:
   axis=direction[0]
   r['direction']=fmt((inv.to_3x3()@axis).normalized())
   r['direction_'+when]=convert((at(bone,p+axis)-at(bone,p)).normalized())
  return r
 pose();sample(hit[code]*sc.render.fps)
 if code=='E11':
  def nock_info():
   bone,p=points['release'][:2]
   aim=(at(*points['arrow_rest'])-at(bone,p)).normalized()
   return (bone,p,(root.data.bones[bone].matrix_local@sampled[bone].inverted()).to_3x3()@aim)
  points['release']=nock_info()
 for k,info in points.items():result[k]=record(k,info,'at_release')
 if code=='E11':
  sample(34);result['full_draw']=record('full_draw',nock_info(),'at_draw')
  result['full_draw']['time']=34/60
 return result

def glb_read(path):
 buf=path.read_bytes();n=struct.unpack_from('<I',buf,12)[0]
 d=json.loads(buf[20:20+n])
 return d,bytearray(buf[28+n:28+n+d['buffers'][0]['byteLength']])
def glb_write(path,d,raw):
 d['buffers']=[{'byteLength':len(raw)}];raw.extend(bytes((-len(raw))%4))
 js=json.dumps(d,ensure_ascii=False,separators=(',',':')).encode();js+=b' '*((-len(js))%4)
 path.write_bytes(struct.pack('<4sIII4s',b'glTF',2,28+len(js)+len(raw),len(js),b'JSON')+js+struct.pack('<I4s',len(raw),b'BIN\x00')+raw)


channels={
 'E11':[('Nock','translation')],
 'H11':[('Forearm.L','rotation'),('Forearm.R','rotation')],
 'U25':[('IceScepter','rotation')],
 'H84':[(n,'rotation') for n in ['Carriage','Barrel','Wheel.L','Wheel.R']]+[('Barrel','translation'),('Carriage','translation')]}
def emit():
 source=src.with_suffix('.glb')
 out=folder/source.name
 ad=root.animation_data
 ad.use_nla=False;ad.action=bpy.data.actions['Attack'];sc.frame_set(0)
 bpy.ops.object.select_all(action='DESELECT')
 for ob in [root,*pieces.values()]:ob.select_set(True)
 bpy.context.view_layer.objects.active=root

 saved=root.scale.copy();root.scale=(1,1,1);bpy.context.view_layer.update()
 bpy.ops.export_scene.gltf(filepath=str(out),export_format='GLB',export_extras=True,
  use_selection=True,use_active_scene=True,export_yup=True,export_cameras=False,export_lights=False,
  export_normals=True,export_texcoords=True,export_animations=True,export_optimize_animation_size=False,export_animation_mode='ACTIONS',
  export_force_sampling=True,export_frame_range=False,export_frame_step=1,export_anim_single_armature=True,
  export_skins=True,export_morph=False,export_vertex_color='ACTIVE',export_materials='NONE',
  export_active_vertex_color_when_no_material=True,export_apply=False,export_leaf_bone=False,export_shared_accessors=True)
 root.scale=saved;ad.action=None
 for p in root.pose.bones:p.matrix_basis=M.Identity(4)
 ad.use_nla=True;sc.frame_set(0);bpy.context.view_layer.update()
 bpy.ops.object.select_all(action='DESELECT');root.select_set(True)
 # Transfer only changed mesh buffers.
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
 for tag in tags:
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
 def tracks(doc,clip_name):
  clip=next(a for a in doc['animations'] if a['name']==clip_name)
  return {(doc['nodes'][c['target']['node']]['name'],c['target']['path']):clip['samplers'][c['sampler']] for c in clip['channels']}
 for clip_name,key in [('Attack',k) for k in channels[code]]+([('Death',('IceScepter','rotation'))] if code=='U25' else []):
  old=d['accessors'][tracks(d,clip_name)[key]['output']];new=fresh['accessors'][tracks(fresh,clip_name)[key]['output']]
  v=fresh['bufferViews'][new['bufferView']];p=v.get('byteOffset',0)+new.get('byteOffset',0)
  count=old['count'];stride=16 if key[1]=='rotation' else 12
  assert len(data[old['bufferView']])==count*stride
  if new['count']==2 and count>2:
   assert raw[p:p+stride]==raw[p+stride:p+2*stride]
   data[old['bufferView']]=raw[p:p+stride]*count
  else:
   assert count==new['count'],(code,key,count,new['count'])
   data[old['bufferView']]=raw[p:p+count*stride]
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
  paint()
  report[c]=anchors({'E11':archer,'H11':guard,'U25':lich,'H84':cannon}[code]())
  print('REVISED',code,report[c])
  emit()
 (art/'武器试样_v10'/'anchors.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf8')
