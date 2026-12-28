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
 src=next((art/('重斧牛头人_v5' if c=='O84' else '全兵种_v4')).glob('*/*/'+code+'.blend'))
 folder=art/'武器试样_v8'/c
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
  return 'Hand.R',point(ob,gg[11][-4:])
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
 if code=='O84':
  tile('heel','201d26 393339 514646',.87,.39)
  tile('back','24232e 434353 64636b',.74,.55)
  tile('face','333547 515a70 77869a',.62,.79)
  tile('steel','7896ae b4ccdb d3dcd5',.47,.94)
  tile('honed','b4c1ca d4e2e4 e4ddc4',.38,1)
  tile('nick','b0b9b6 ded6b5 f3dcaa',.33,1)
  tile('rib','583827 8e572c b78349',.66,.75)
 elif code=='O15':
  tile('binding','503120 875129 b78441',.66,.67)
  tile('iron','272238 474154 70627b',.74,.46)
  tile('band','865221 cf9344 eac383',.47,.88)
  tile('shade','172442 2d4976 3f6995',.59,.07)
  tile('cloud','233564 4579aa 6294bf',.52,.11,.27)
  tile('blue','376499 67aecf 99d6da',.42,.09,.68)
  tile('spark','5599bc 9adfdf d2e5ce',.39,.08,1.)
 else:
  tile('brass','966339 d29a56 e0c487',.6,.86)
  tile('steel','484359 6d6576 9894a3',.65,.69)
  tile('heel','181823 302d41 49425a',.82,.33)
  tile('mist','1c6574 38b6bc 85d9c8',.53,.09)
  tile('jade','3ca2ad 69dfd5 a7eed1',.48,.07)
  tile('heart','80d6d6 c1f7e4 d8f7ea',.43,.04)
 for im,data,tag in zip(maps,pix,['Color','MR']):
  im.pixels.foreach_set(data.ravel());im.update()
  im.filepath_raw=str(folder/(code+'_'+tag+'.png'))
  im.file_format='PNG';im.save()
  payload=(folder/(code+'_'+tag+'.png')).read_bytes()
  if im.packed_file:im.unpack(method='REMOVE')
  im.pack(data=payload,data_len=len(payload))
  im.filepath='//'+code+'_'+tag+'.png'
 if code=='O15':
  im=bpy.data.images.new('O15_CoreMask',128,128,alpha=False)
  im.colorspace_settings.name='Non-Color';im.pixels.foreach_set(lit.ravel());im.update()
  im.filepath_raw=str(folder/'O15_CoreMask.png');im.file_format='PNG';im.save()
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
    if ob.name.endswith('Greataxe'):v=.27+.62*((i//12+v)/12)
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
def axe():
 ob=pieces['Greataxe'];g=parts(ob);m=ob.data
 for j in [12,21]:
  ids=g[j]
  for row in range(13):
   # Widen the sloped land towards the socket only. Both edge rails stay fixed.
   vs=[m.vertices[i] for i in ids[row*12:row*12+12]]
   for k in [4,7]:vs[k].co=vs[k].co.lerp(vs[3 if k==4 else 8].co,.22 if j==12 else .07)
  def key(i,n):
   row,lane=divmod(i,12)
   if n>4:return 'steel' if j==12 else 'back'
   if lane==11:return 'heel'
   if lane==5:return 'nick' if row in (1,5,6,9) else 'honed'
   lane=min(lane,10-lane)
   if lane==4:return ('nick' if row in (2,5,9) else 'honed') if j==12 else 'face'
   if lane==3:return ('honed' if row in (1,2,6,10) else 'steel') if j==12 else 'face'
   if lane==2:return 'rib' if j==12 else 'heel'
   if lane==1:return 'face' if j==12 else 'back'
   return 'heel'
  tint(ob,ids,key)
 m.update()
def staff():
 ob=pieces['StormStaff'];g=parts(ob);m=ob.data
 foot=point(ob,g[11][:4]);tip=point(ob,g[11][-4:]);axis=(tip-foot).normalized()
 # Lift the crystal clear of the fork, keeping the original grip, shaft and butt.
 for j in [5,6,7,8,9,10,12,13]:
  for i in g[j]:
   v=m.vertices[i];d=v.co-foot
   v.co=foot+axis*d.dot(axis)+(d-axis*d.dot(axis))*1.12
 for j in [1,2,3,4,5,6,7,8,9,10]:
  def key(i,n):
   if j in [1,2,3,4,6,9]:return 'band' if j in (3,6,9) or i%8 in (2,6) else 'binding'
   if j in (5,8):return 'binding' if i%7 in (0,2,5) else 'iron'
   return 'band' if i//7==2 else 'binding'
  tint(ob,g[j],key)
 ids=g[11]
 for index,i in enumerate(ids):
  v=m.vertices[i];d=v.co-foot
  v.co=foot+axis*d.dot(axis)*1.30+(d-axis*d.dot(axis))*1.19
 def core(i,n):
  level,j=divmod(i,4)
  if n>4 or level==3:return 'shade'
  return [['shade','cloud','shade','cloud'],['blue','blue','cloud','blue'],['blue','spark','cloud','blue']][level][j]
 tint(ob,ids,core)
 for j in [12,13]:
  stretch(ob,g[j],4,1.09)
  tint(ob,g[j],lambda i,n:'cloud' if i<4 else 'blue')
 m.update()
def lamp():
 ob=pieces['SoulLamp'];g=parts(ob)
 for j in range(5,11):
  tint(ob,g[j],lambda i,n:'steel' if i%6<4 else 'brass')
 for j in [11,12]:
  ids=g[j]
  for k in range(4):
   ring=ids[k*6:k*6+6]
   stretch(ob,ring,6,([.935,.94,.84,.85] if j==11 else [1.,1.,1.,.99])[k])
  tint(ob,ids,lambda i,n:'heel' if n>4 else 'brass' if i//6==1 else 'steel')
 for j in [13,15,16,18,19,21]:
  stretch(ob,g[j],6,.74)
  tint(ob,g[j],lambda i,n:'brass' if i%6==2 else 'steel' if i%6 in (0,3) else 'heel')
 for j in [14,17,20,22]:
  tint(ob,g[j],lambda i,n:'steel' if i%6>1 else 'brass')
 ob.data.update()
 flame=pieces['ColdFlame'];ids=parts(flame)[0]
 for j,factor in enumerate([1.,1.05,1.078,1.10,1.]):
  stretch(flame,ids[j*8:j*8+8],8,factor)
 def fire(i,n):
  layer,j=divmod(i,8)
  if n!=4:return 'mist'
  if layer==1:return 'heart'
  return 'jade' if layer==2 or j in (0,3,4,7) else 'mist'
 tint(flame,ids,fire)
 flame.data.update()

def glb_read(path):
 buf=path.read_bytes();n=struct.unpack_from('<I',buf,12)[0]
 d=json.loads(buf[20:20+n])
 return d,bytearray(buf[28+n:28+n+d['buffers'][0]['byteLength']])
def glb_write(path,d,raw):
 d['buffers']=[{'byteLength':len(raw)}];raw.extend(bytes((-len(raw))%4))
 js=json.dumps(d,ensure_ascii=False,separators=(',',':')).encode();js+=b' '*((-len(js))%4)
 path.write_bytes(struct.pack('<4sIII4s',b'glTF',2,28+len(js)+len(raw),len(js),b'JSON')+js+struct.pack('<I4s',len(raw),b'BIN\x00')+raw)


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
  export_normals=True,export_texcoords=True,export_animations=False,export_animation_mode='ACTIONS',
  export_force_sampling=True,export_frame_range=False,export_frame_step=1,export_anim_single_armature=True,
  export_skins=True,export_morph=False,export_vertex_color='ACTIVE',export_materials='NONE',
  export_active_vertex_color_when_no_material=True,export_apply=False,export_leaf_bone=False,export_shared_accessors=True)
 root.scale=saved;ad.action=None
 for p in root.pose.bones:p.matrix_basis=M.Identity(4)
 ad.use_nla=True;sc.frame_set(0);bpy.context.view_layer.update()
 bpy.ops.object.select_all(action='DESELECT');root.select_set(True)
 # Transfer only changed mesh buffers. Leave every original animation and skin accessor intact.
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
 result=bytearray()
 for i,v in enumerate(d['bufferViews']):
  result.extend(bytes(-len(result)%4))
  v.update(byteOffset=len(result),byteLength=len(data[i]))
  result.extend(data[i])
 glb_write(out,d,result)
 bpy.ops.wm.save_as_mainfile(filepath=str(folder/src.name),compress=True,relative_remap=False)
def main():
 report={'original':{},'revised':{}}
 for c in codes:
  open_unit(c)
  assert src.with_suffix('.glb').read_bytes()==(base/'game/models'/(code+'.glb')).read_bytes()
  report['original'][code]=anchors()
  paint()
  {'O84':axe,'O15':staff,'U84':lamp}[code]()
  report['revised'][code]=anchors()
  emit()
 for s,r in report.items():
  (art/'武器试样_v8'/(s+'.json')).write_text(json.dumps(r,indent=2)+'\n',encoding='utf8')
if __name__=='__main__':main()
