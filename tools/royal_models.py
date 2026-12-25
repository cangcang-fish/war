# Blender 5.3  |  blender -b --factory-startup -P tools/royal_models.py -- [HK ...]
# Run beside the original v4 art library. Everything is authored in rig rest space.
from pathlib import Path
import bpy,bmesh,sys,json,struct,math,zlib,shutil
from math import sin,cos,pi,radians as rad
from mathutils import Vector as V,Matrix as M
project=Path(__file__).resolve().parents[1]
library=project/'模型交付'/'全兵种_v4'
dest=project/'模型交付'/'暮境四王_v6'
read=lambda p:json.loads(p.read_text(encoding='utf-8-sig'))
units={u['id']:u for u in read(project/'game/data/kings.json')}
sources={'HK':('H15',-44,.107),'OK':('O33',-32,.115),'EK':('E15',-31,.100),'UK':('U25',-32,.107)}
Z=V((0,0,1));X=V((1,0,0));Y=V((0,1,0))
def rz(deg):return M.Rotation(rad(deg),3,'Z')
def png(path,data):
 def chunk(t,d):return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d))
 path.write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>2I5B',128,128,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(data,9))+chunk(b'IEND',b''))
# Four painted shades per 16 px tile. Short bevels, brocade pleats and cleaved stone.
ramps={
'g':'77402b ae652d e1a84f ffe399','s':'273348 485871 8693a9 d5e3e3','i':'776053 b39b79 e4d1ab fff5d5',
'b':'0f1e37 123359 1a567c 4186a3','a':'06405a 0c81a0 34c8db b7ffff','d':'151627 262537 373449 5b5663',
'r':'431722 74202a b7392b f46f37','t':'3b2223 623026 8e5233 c97e46','e':'0d2a32 104941 207459 60ad73',
'j':'085651 159878 4ae5b9 d4ffdf','v':'211c35 382954 584080 8868ab','f':'24325b 45688c 76cbdc ceffff',
'w':'57495a 8b8187 c5b7a6 ffecd0','p':'202033 343657 535883 8c91b3','m':'161d25 283444 385673 6381a2',
'x':'703225 c54b18 ff8928 ffe390'}
def paint():
 data=[bytearray(),bytearray()]
 for y in range(128):
  for a in data:a.append(0)
  for x in range(128):
   tile=y//16*8+x//16;k=list(ramps)[tile//4];u=x%16;v=y%16;shade=tile%4
   metal=k in 'gsmfp';gem=k in 'ajx'
   if metal or gem:
    d=1 if (v==2 and 3<=u<=10 or v==3 and 2<=u<=4 or v==6 and u==13) else (-1 if v>=13 or (u<3 and v>7) else 0)
    if gem and u+v<10:d=1
   else:
    d=-1 if u in (4+v//6,5+v//6) or v>12 and u>8 else (1 if u==8+v//6 and v<7 else 0)
   data[0]+=bytes.fromhex(ramps[k].split()[max(0,min(3,shade+d))])
   data[1]+=bytes([255,181 if metal else 211 if gem else 238,230 if metal else 0])
 for name,a in zip(('Court','Alloy'),data):png(folder/(code+'_'+name+'.png'),a)

class Forge:
 def __init__(self):
  self.verts=[];self.f=[];self.keys=[];self.weights={};self.bind('Head')
 def bind(self,bone,anchor=(0,0,0),angle=0):
  self.bone=bone;self.P=V(anchor);self.R=rz(angle)
 def face(self,verts,col,cen):
  a,b,c=verts[:3]
  if (b-a).cross(c-a).dot(a-cen)<0:verts=verts[::-1]
  n=len(self.verts);ix=list(range(n,n+len(verts)))
  self.verts.extend(self.P+self.R@p for p in verts);self.weights.setdefault(self.bone,[]).extend(ix)
  self.f.append(ix);self.keys.append(col)
 def rings(self,rings,colors,cap=True):
  centers=[sum(r,V())/len(r) for r in rings]
  for j,(a,b) in enumerate(zip(rings,rings[1:])):
   for i in range(len(a)):
    col=colors[j] if isinstance(colors,list) else colors
    if callable(col):col=col(i)
    self.face([a[i-1],a[i],b[i],b[i-1]],col,(centers[j]+centers[j+1])*.5)
  if cap:
   for j in (0,-1):
    r=rings[j];cen=centers[j]
    for i in range(len(r)):
     self.face([r[i-1],r[i],cen],col if j else 'd0',centers[1 if j==0 else -2])
 def shell(self,steps,colors,n=12):
  self.rings([[V((x+rx*cos(i*2*pi/n),y+ry*sin(i*2*pi/n),z))for i in range(n)] for x,y,z,rx,ry in steps],colors)
 def shaft(self,pts,sizes,col,n=8):
  pts=list(map(V,pts));rings=[];hint=None
  for j,p in enumerate(pts):
   axis=(pts[min(j+1,len(pts)-1)]-pts[max(0,j-1)]).normalized()
   if hint is None:hint=X if abs(axis.x)<.85 else Y
   h=axis.cross(hint).normalized();hint=h.cross(axis).normalized()
   rings.append([p+sizes[j]*(hint*cos(2*pi*i/n)+h*sin(2*pi*i/n)) for i in range(n)])
  self.rings(rings,col)
 def leaf(self,a,b,w,d,key,normal=X,q=.45):
  a=V(a);b=V(b);axis=(b-a).normalized();h=V(normal).cross(axis).normalized()
  if h.length<.02:h=Y.cross(axis).normalized()
  n=axis.cross(h);p=a.lerp(b,q);ring=[p+n*d,p+h*w,p-n*d*.7,p-h*w]
  for i in range(4):
   for j,t in enumerate((a,b)):
    self.face([ring[i-1],ring[i],t],key+str([2,1,0,1,3,2,1,1][i+4*j]),p)
 def plate(self,O,N,U,profile,layers):
  O=V(O);N=V(N).normalized();U=V(U).normalized();W=U.cross(N).normalized()
  self.rings([[O+N*x+W*s*y+U*s*z for y,z in profile]for x,s,col in layers],[t[2] for t in layers[1:]])
 def mesh(self,tag):
  name=code+'_'+tag
  me=bpy.data.meshes.new(name);me.from_pydata(self.verts,[],self.f);me.update()
  uv=me.uv_layers.new(name='Court')
  attr=me.color_attributes.new(name='Cavity',type='FLOAT_COLOR',domain='POINT')
  me.color_attributes.active_color=attr
  for poly,col in zip(me.polygons,self.keys):
   idx=list(ramps).index(col[0])*4+int(col[1]);u=16*(idx%8);v=16*(idx//8)
   for j,i in enumerate(poly.loop_indices):
    x,y=[(1,15),(15,15),(15,1),(1,1)][j]
    uv.data[i].uv=((u+x)/128,1-(v+y)/128)
    val=.95 if poly.normal.z>-.2 else .72
    attr.data[me.loops[i].vertex_index].color=(val,val,val+.026,1)
  ob=bpy.data.objects.new(name,me);hero.objects.link(ob);ob.parent=root
  me.materials.append(jewel)
  for k,ix in self.weights.items():ob.vertex_groups.new(name=k).add(ix,1,'REPLACE')
  ob.modifiers.new('Rig','ARMATURE').object=root
  objects[tag]=ob

def trim(tag,start):
 obj=objects[tag];me=obj.data;bm=bmesh.new();bm.from_mesh(me)
 bmesh.ops.delete(bm,geom=[v for v in bm.verts if v.index>=start],context='VERTS')
 bm.to_mesh(me);bm.free();me.update()
def drop(tag):
 ob=objects.pop(tag);mesh=ob.data;bpy.data.objects.remove(ob,do_unlink=True)
 if not mesh.users:bpy.data.meshes.remove(mesh)
def joint(b):return root.data.bones[b].head_local
def mantle(a,c,bone,wide,deep,hue,edge,length,trail,gap=.77):
 # Open front, pleated, with a second row of woven edging.
 a.bind(bone,c,angle)
 for j in range(16):
  def p(j,t):
   r=gap+(2*pi-2*gap)*j/16;v=1+.11*(j%2)
   return V((cos(r)*deep*v*(1+t*.53)-trail*t,sin(r)*wide*v*(1+.28*t),-length*t*(.84-.14*cos(r)+.07*(j%2))))
  for k,(u,v) in enumerate(zip([0,.09,.86,.91,.965],[.09,.86,.91,.965,1])):
   col=[edge+'2',hue+str(1+j%2),edge+'1',hue+'2',edge+'2'][k]
   quad=[p(j,u),p(j+1,u),p(j+1,v),p(j,v)]
   cen=V((-trail*(u+v)*.5,0,-length*(u+v)*.5))
   back=[p-V((p.x-trail*p.z/length,p.y,0)).normalized()*.012 for p in quad]
   a.face(quad,col,cen);a.face(back,hue+'0',2*sum(quad,V())/4-cen)
   for m in range(4):
    if (m==0 and j==0) or (m==2 and j==15) or (m==3 and k==4):
     a.face([quad[m-1],quad[m],back[m],back[m-1]],edge+'1',sum(quad,V())/4)
def pauldrons(a,metal,trimcol,gem,width=.18):
 for s in (-1,1):
  bone=('Arm' if code=='OK' else 'UpperArm')+('.L' if s>0 else '.R')
  a.bind(bone,joint(bone),angle);w=width
  a.shell([(0,s*.06,-.064,w*.92,w*.92),(0,s*.06,-.035,w,w),(0,s*.045,.051,w*.94,w*.93),(0,0,.132,w*.61,w*.63),(0,0,.146,w*.2,w*.21)],[trimcol+'1',metal+'1',metal+'2',metal+'2'],10)
  a.leaf((.015,s*(w+.066),-.094),(.01,s*(w+.041),.103),.067,.035,trimcol,Y)
  a.leaf((.014,s*(w+.092),-.06),(.01,s*(w+.081),.069),.039,.027,gem,Y)


def human():
 trim('Helmet',446);drop('Shield')
 a=Forge();a.bind('Head',joint('Head'),angle)
 # Royal bascinet, lapis band, open face and forked ash beard.
 a.shell([(.04,-.01,z,x,y)for z,x,y in [(.247,.204,.176),(.28,.229,.196),(.302,.23,.197),(.366,.218,.189),(.381,.218,.189),(.457,.136,.132),(.484,.058,.055)]],['s0','g2','b2','g3','b1','b0'],16)
 for i in range(8):
  t=i*pi/4;n=V((cos(t),sin(t),0));p=V((.04+.222*n.x,-.01+.19*n.y,.302))
  a.leaf(p,p+n*.041+Z*(.309 if i==0 else .264 if i%2==0 else .185),.082,.039,'g',n,.29)
  a.leaf(p+n*.034,p+n*.058+Z*(.156 if i==0 else .086),.042,.024,'a',n)
 for s in (-1,1):
  a.leaf((.172,s*.115,.159),(.225,s*.062,-.036),.047,.034,'w')
  a.leaf((.236,-.01,.153),(.222,s*.115,.096),.032,.024,'i')
 a.leaf((.217,-.01,.102),(.249,-.01,-.067),.071,.047,'w')
 a.mesh('HighCrown')
 a=Forge();pauldrons(a,'s','g','a',.18)
 mantle(a,joint('Cape')+V((.032,0,-.07)),'Cape',.344,.248,'b','g',1.123,.598,1.12)
 a.bind('Spine',(.136,.017,1.452),-26)
 for i in range(16):
  t=i*2*pi/16;p=V((.232*cos(t),.305*sin(t),.01+.046*(i%2)))
  a.leaf(p-Z*.113,p+Z*.094,.096,.069,'w' if i%3==0 else 'i',V((cos(t),sin(t),0)))
 a.leaf((.287,0,-.195),(.27,0,.06),.117,.033,'g')
 a.leaf((.316,0,-.136),(.313,0,.037),.066,.034,'a')
 a.bind('Sword',joint('Sword'))
 axis=(root.data.bones['Sword'].tail_local-joint('Sword')).normalized()
 h=Y.cross(axis).normalized()
 for s in (-1,1):
  a.leaf(-axis*.025,axis*.13+h*.182*s,.05,.038,'g',-Y)
 a.leaf(-axis*.07-Y*.042,axis*.125-Y*.042,.056,.034,'a',-Y)
 a.mesh('RoyalMantle')
 a=Forge();a.bind('Shield',joint('Shield')+V((.042,.016,-.047)),-47)
 profile=[(0,.566),(.235,.52),(.387,.38),(.345,.015),(.246,-.257),(0,-.579),(-.246,-.257),(-.345,.015),(-.387,.38),(-.235,.52)]
 a.plate((0,0,0),X,Z,profile,[(-.087,.91,''),(-.04,1,'t1'),(.012,1,'g1'),(.048,.957,'g3'),(.053,.884,'g2'),(.044,.845,'d0'),(.055,.804,'s2'),(.082,.76,'b2'),(.098,.35,'b1')])
 for i in range(8):
  t=i*pi/4;u=Y*sin(t)+Z*cos(t);p=V((.112,0,.056))
  a.leaf(p,p+u*(.255 if i%2 else .30 if i%4 else .382)-X*.026,.052,.025,'i' if i%2 else 'g')
 a.plate((.13,0,.056),X,Z,[(sin(i*pi/4)*.14,cos(i*pi/4)*.14) for i in range(8)],[(0,1,''),(.024,1,'g1'),(.04,.8,'g3'),(.048,.72,'b0')])
 a.leaf((.18,0,-.036),(.18,0,.15),.078,.043,'a')
 for s in (-1,1):
  for y,z in [(.32,.345),(.289,.015),(.197,-.222),(.191,.474)]:a.leaf((.057,y*s,z-.018),(.057,y*s,z+.018),.016,.017,'i')
 a.mesh('Shield')

def orc():
 trim('Head',576)
 a=Forge();a.bind('Head',joint('Head'),-43)
 a.shell([(.047,.008,z,x,y) for z,x,y in [(.38,.25,.245),(.416,.271,.257),(.47,.265,.244),(.498,.241,.235),(.545,.171,.161),(.56,.095,.096)]],['d1','r2','g1','m1','r0'])
 for j in range(6):
  a.leaf((.211-j*.076,0,.47-j*.008),(.076-j*.101,0,.746-j*j*.009),.084,.048,'r',Y,.35)
 for s in (-1,1):
  path=[(.08,s*.179,.43),(.1,s*.28,.47),(.119,s*.338,.493),(.124,s*.41,.556),(.129,s*.491,.679),(.132,s*.516,.805)]
  a.shaft(path,[.091,.11,.093,.069,.042,.003],['s1','g2','i1','i2','i3'])
  for j in range(3):
   a.leaf((-.046-j*.061,s*.17,.42),(-.177-j*.106,s*(.27-j*.03),.016-j*.04),.092,.062,'t',Y)
 a.leaf((.317,0,.336),(.32,0,.618),.105,.052,'g')
 a.leaf((.361,0,.393),(.371,0,.565),.066,.036,'x')
 a.mesh('TuskCrown')
 a=Forge();pauldrons(a,'m','g','r',.202)
 for s in (-1,1):
  a.bind('Arm.L' if s==1 else 'Arm.R',joint('Arm.L' if s==1 else 'Arm.R'),angle)
  for i in range(3):
   a.shaft([((i-1)*.096,s*.132,.06),((i-1)*.13,s*.207,.144),((i-1)*.165,s*.246,.254-.042*abs(i-1))],[.062,.046,.001],['t2','i2'],6)
 mantle(a,(-.04,.023,1.333),'Sash',.391,.243,'r','t',1.026,.48,1.22)
 a.bind('Spine',(.045,-.025,1.22),angle)
 for i in range(-4,5):
  t=.29*i
  a.leaf((.267*cos(t),.339*sin(t),.09),(.322*cos(t),.365*sin(t),-.134+.019*abs(i)),.053,.045,'i' if i%2 else 't')
 a.leaf((.311,0,.028),(.287,0,-.211),.09,.05,'g')
 a.leaf((.353,0,-.001),(.333,0,-.158),.054,.036,'r')
 a.mesh('WarMantle')
 # Reinforced crescent blades and red stone counterweights.
 a=Forge()
 for s,hand,p in [(1,'Hand.L',(.936,-.205,1.571)),(-1,'Hand.R',(-.701,-.21,1.498))]:
  o=objects['TwinAxes']
  for v in o.data.vertices:
   if o.vertex_groups[v.groups[0].group].name==hand:
    v.co=joint(hand)+(v.co-joint(hand))*1.19
  center=joint(hand)+(V(p)-joint(hand))*1.19
  a.bind(hand,center,-32 if s>0 else -24)
  a.leaf((0,0,-.02),(-s*.268,0,.15),.086,.056,'g',Y)
  a.leaf((0,0,-.023),(s*.093,0,.238),.056,.046,'s',Y)
  for d in (-1,1):
   a.leaf((0,d*.123,-.084),(0,d*.123,.073),.065,.039,'g',Y)
   a.leaf((0,d*.158,-.055),(0,d*.158,.046),.04,.021,'x',Y)
 a.mesh('FangEdges')


def elf():
 drop('Diadem')
 a=Forge();a.bind('Head',joint('Head'),-36)
 a.shell([(0,0,.288,.247,.205),(-.012,0,.317,.26,.213),(-.028,0,.349,.246,.208)],['g2','e2'],16)
 for s in (-1,1):
  for i in range(4):
   h=V((.124-i*.067,s*.155,.272))
   e=V((.063-i*.152,s*(.198+.068*i),.629-.072*i))
   a.leaf(h,e,.082,.038,'g',X,.4)
   a.leaf(h+X*.033,e.lerp(h,.166)+X*.041,.052,.028,'j' if i==1 else 'e',X,.35)
  a.leaf((.165,s*.158,.325),(.219,s*.152,-.111),.043,.031,'i')
  a.leaf((.039,s*.237,.248),(.033,s*.247,.021),.025,.023,'g')
  a.leaf((.033,s*.246,.071),(.036,s*.259,-.021),.028,.018,'j')
  # Hair and veil share the ponytail joint.
  a.bind('Ponytail',joint('Ponytail'),-24)
  a.shaft([(0,0,0),(-.203,s*.105,-.05),(-.408,s*.127,-.188),(-.53,s*.11,-.387),(-.68,s*.086,-.508)],[.068,.072,.054,.033,.002],['i2','i3','i2','i1'])
  a.bind('Head',joint('Head'),-36)
 a.leaf((.254,0,.236),(.214,0,.57),.079,.043,'g')
 for j in range(4):
  h=V((.257,0,.461));a.leaf(h,h+Z*(.18*cos(j*pi/2))+Y*(.113*sin(j*pi/2)),.038,.023,'i',X,.22)
 a.leaf((.289,0,.373),(.279,0,.544),.055,.034,'j')
 a.mesh('StarDiadem')
 a=Forge()
 mantle(a,joint('Cape'),'Cape',.288,.193,'e','g',1.137,.671,1.08)
 mantle(a,(-.049,0,1.017),'Hips',.295,.24,'e','g',.622,.161,.94)
 for s in (-1,1):
  b='UpperArm.L' if s>0 else 'UpperArm.R'
  a.bind(b,joint(b),angle)
  for i in range(3):
   h=V((.026,s*.039,.079-i*.05));p=V((-.223-i*.04,s*.203,.134-i*.095))
   a.leaf(h,p,.085,.043,'g',Z)
   a.leaf(h+Z*.024,p.lerp(h,.078)+Z*.025,.066,.036,'e',Z)
 a.bind('Spine',(-.018,-.016,1.142),angle)
 a.shell([(0,0,z,r,r*1.18)for z,r in [(-.149,.145),(-.116,.173),(-.09,.17),(-.056,.163)]],['g1','e2','g2'])
 a.leaf((.182,0,-.207),(.195,0,.033),.081,.036,'g')
 a.leaf((.213,0,-.159),(.217,0,-.022),.052,.026,'j')
 a.mesh('PetalTrain')
 a=Forge();a.bind('Bow',joint('Bow'))
 for s in (-1,1):
  for j in range(3):
   h=V((.081,s*(.07+.049*j),s*(.176+.10*j)))
   e=h+V((.138+.024*j,s*.136,s*.208))
   a.leaf(h,e,.061,.026,'g',-Y)
   a.leaf(h-Y*.027,e.lerp(h,.12)-Y*.03,.039,.016,'e' if j!=1 else 'j',-Y)
  a.shaft([(.065,s*.064,s*.168),(.185,s*.071,s*.213),(.235,s*.033,s*.115),(.186,s*.008,s*.066)],[.021,.023,.018,.006],'g2',6)
 a.leaf((.183,0,-.122),(.183,0,.122),.058,.028,'j',-Y)
 a.mesh('Starbow')

def ashen():
 trim('Headgear',588);drop('IceCrystal')
 a=Forge();a.bind('Head',joint('Head'),-39)
 a.shell([(-.013,.01,z,r,r)for z,r in [(.484,.282),(.53,.308),(.598,.311),(.611,.327),(.621,.261),(.65,.216),(.701,.076),(.705,.025)]],['s1','v1','f2','s2','d1','v0','p1'],14)
 for i in range(9):
  n=rz(i*40)@X
  p=n*.265+Z*.498
  tip=p+Z*(.433 if i==0 else .46 if i%3==0 else .188 if i in (1,8) else .345)+n*.157
  a.leaf(p,tip,.101,.052,'s',n,.265)
  a.leaf(p.lerp(tip,.163)+n*.051,tip+n*.019,.055,.025,'f',n,.23)
 a.leaf((.343,0,.434),(.373,0,.682),.093,.037,'p')
 a.leaf((.378,0,.475),(.401,0,.655),.047,.022,'j')
 a.mesh('AshenSpire')
 a=Forge();pauldrons(a,'p','s','f',.167)
 mantle(a,joint('Cape'),'Cape',.288,.218,'v','s',1.273,.312,1.05)
 a.bind('Spine',(.044,-.021,1.279),angle)
 for s in (-1,1):
  for j in range(3):
   h=V((-.159,s*(.186+j*.023),.088-j*.044))
   b=h+V((-.32+j*.073,s*(.162+j*.07),.432-.115*j))
   a.leaf(h,b,.144,.081,'p',X)
   a.leaf(h+X*.056,b+X*.021,.063,.031,'s',X)
  for j in range(4):
   a.leaf((.132,s*.195,.017-j*.08),(.245,s*.014,-.148-j*.08),.048,.022,'s')
 a.leaf((.24,0,-.34),(.245,0,-.039),.086,.036,'s')
 a.leaf((.273,0,-.248),(.274,0,-.06),.052,.03,'f')
 a.mesh('NightfallMantle')
 a=Forge();a.bind('IceScepter',(.717,-.589,1.959))
 up=V((.404,0,.915));side=V((.915,0,-.404))
 a.leaf(-up*.188,up*.261,.122,.112,'f',-Y)
 a.leaf(-up*.087-Y*.105,up*.159-Y*.104,.052,.026,'j',-Y)
 for s in [-1,1]:
  path=[-up*.194,-up*.129+side*(s*.143),side*(s*.206),up*.153+side*(s*.166),up*.267+side*(s*.078)]
  a.shaft(path,[.052,.062,.039,.026,.002],['p1','s2','s3','f2'],6)
  a.leaf(side*(s*.206)-up*.041,side*(s*.282)+up*.139,.038,.025,'f',-Y)
 a.mesh('SoulLens')


def textures(source):
 global jewel,base
 base=next(iter(objects.values())).data.materials[0];base.name=code+' · 暮境'
 paint()
 for name in ('Color','MR'):
  im=bpy.data.images[original+'_'+name+'.png'];im.name=code+'_'+name+'.png';im.filepath_raw='//'+im.name
  shutil.copyfile(source.parent/(original+'_'+name+'.png'),folder/im.name)
 jewel=base.copy();jewel.name=code+' · 王器'
 for node in jewel.node_tree.nodes:
  if node.type=='TEX_IMAGE':
   alloy='MR' in node.image.name
   name=code+('_Alloy.png' if alloy else '_Court.png')
   img=bpy.data.images.load(str(folder/name))
   if alloy:img.colorspace_settings.name='Non-Color'
   img.pack();img.filepath_raw='//'+name
   node.image=img;node.interpolation='Closest'

def build():
 global root,hero,objects,sc,demo,attack,hit,height
 src=next(library.rglob(original+'.blend'))
 bpy.ops.wm.open_mainfile(filepath=str(src),load_ui=False,use_scripts=False)
 bpy.context.preferences.filepaths.save_version=0
 sc=bpy.context.scene;root=next(o for o in sc.objects if o.type=='ARMATURE')
 hero=root.users_collection[0];hero.name=code+' · '+unit['name'];root.name=code+'_'+unit['name'];root.data.name=code+'_Rig'
 root['unit_id']=code;root['count']=1;root['rank']=0;root['attack_interval']=unit['interval'];root['display_name']=unit['name']
 sc.name='01  /  '+hero.name
 bpy.data.scenes.remove(next(s for s in bpy.data.scenes if s.name.startswith('02')))
 demo=next(s for s in bpy.data.scenes if s.name.startswith('03'))
 demo.name='02  /  '+code+' · 行进 · 交战 · 倒地'
 for n in list(bpy.data.texts):bpy.data.texts.remove(n)
 for t in list(root.animation_data.nla_tracks):root.animation_data.nla_tracks.remove(t)
 sc.frame_set(0)
 objects={o.name.split('_')[1]:o for o in sc.objects if o.type=='MESH' and o.name.startswith(original+'_')}
 for k,o in objects.items():o.name=code+'_'+k;o.data.name=o.name
 textures(src)
 {'HK':human,'OK':orc,'EK':elf,'UK':ashen}[code]()
 height=round(max(v.co.z for o in objects.values() for v in o.data.vertices),5)
 attack=round(unit['interval']*60);hit=round(unit['interval']*.43,5)
 a=bpy.data.actions['Attack'];scale=attack/a.frame_end
 for l in a.layers:
  for st in l.strips:
   for bag in st.channelbags:
    for curve in bag.fcurves:
     for k in curve.keyframe_points:k.co.x*=scale;k.interpolation='LINEAR'
     curve.update()
 a.frame_end=attack
 for marker in a.pose_markers:marker.frame=round(60*hit)
 for scene in (demo,sc):
  for o in scene.objects:
   if o.type=='MESH' and o not in objects.values():o.scale.x*=1.68;o.scale.y*=1.68
  scene.camera.data.ortho_scale=3.65 if scene==demo else 3.21
  incline=rad(29 if scene==demo else 34)
  turn={'HK':.346,'OK':.43,'EK':.42,'UK':.03}[code]
  scene.camera.rotation_euler=(pi/2-incline,0,turn)
  scene.camera.location=(.118+12*cos(incline)*sin(turn),-12*cos(incline)*cos(turn),1.12+12*sin(incline))
  scene.render.resolution_x=scene.render.resolution_y=880
  scene.render.filepath='//render/'+code+'_'
  scene.cycles.samples=42;scene.cycles.denoiser='OPTIX'
 bpy.context.view_layer.update()
 print('SCULPT',code,height,len(objects),[o.name for o in sc.objects if o.type=='MESH'],flush=True)

def glb():
 path=folder/(code+'.glb');ad=root.animation_data
 ad.action=bpy.data.actions['Move'];sc.frame_set(0)
 bpy.ops.object.select_all(action='DESELECT')
 for ob in [root,*objects.values()]:ob.select_set(True)
 bpy.context.view_layer.objects.active=root
 bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',export_extras=True,
   use_selection=True,use_active_scene=True,export_yup=True,export_cameras=False,export_lights=False,export_normals=True,
   export_texcoords=True,export_animations=True,export_animation_mode='ACTIONS',export_force_sampling=True,
   export_frame_range=False,export_frame_step=1,export_anim_single_armature=True,export_skins=True,export_morph=False,
   export_vertex_color='ACTIVE',export_materials='NONE',export_active_vertex_color_when_no_material=True,
   export_apply=False,export_leaf_bone=False,export_shared_accessors=True)
 ad.action=None
 for pb in root.pose.bones:pb.matrix_basis=M.Identity(4)
 sc.frame_set(0);bpy.context.view_layer.update()
 buf=path.read_bytes();n=struct.unpack_from('<I',buf,12)[0];d=json.loads(buf[20:20+n])
 raw=bytearray(buf[28+n:28+n+d['buffers'][0]['byteLength']])
 d['images']=[];d['textures']=[];d['materials']=[]
 d['samplers']=[dict(magFilter=9728,minFilter=9728,wrapS=33071,wrapT=33071)]
 d['extensionsUsed']=sorted(set(d.get('extensionsUsed',[])+['KHR_materials_specular']))
 for idx,name in enumerate(['Color','MR','Court','Alloy']):
  fn=code+'_'+name+'.png';data=(folder/fn).read_bytes()
  raw.extend(bytes((-len(raw))%4))
  d['images'].append(dict(name=fn,bufferView=len(d['bufferViews']),mimeType='image/png'))
  d['textures'].append(dict(sampler=0,source=idx))
  d['bufferViews'].append(dict(buffer=0,byteOffset=len(raw),byteLength=len(data)));raw.extend(data)
 for i,mat in enumerate([base,jewel]):
  d['materials'].append(dict(name=mat.name,pbrMetallicRoughness=dict(baseColorTexture=dict(index=2*i),metallicFactor=.19,metallicRoughnessTexture=dict(index=2*i+1)),extensions={'KHR_materials_specular':dict(specularFactor=.105)}))
 for node in d['nodes']:
  if 'mesh' not in node:continue
  ob=bpy.data.objects[node['name']]
  for p in d['meshes'][node['mesh']]['primitives']:p['material']=int(ob.data.materials[0]==jewel)
 for c in d['animations']:
  c['extras']={'loop':c['name']=='Move'}
  if c['name']=='Attack':c['extras']['hitTimeSeconds']=hit
 d['buffers']=[{'byteLength':len(raw)}];raw.extend(bytes((-len(raw))%4))
 js=json.dumps(d,ensure_ascii=False,separators=(',',':')).encode();js+=b' '*((-len(js))%4)
 path.write_bytes(struct.pack('<4sIII4s',b'glTF',2,28+len(js)+len(raw),len(js),b'JSON')+js+struct.pack('<I4s',len(raw),b'BIN\x00')+raw)
 bpy.ops.object.select_all(action='DESELECT');root.select_set(True)

def save():
 demo.timeline_markers.clear()
 tr=root.animation_data.nla_tracks.new();tr.name=code+' · 王庭'
 cursor=10
 for label,duration in [('Move',48),('Attack',attack),('Death',78)]:
  st=tr.strips.new(label,cursor,bpy.data.actions[label]);rep=1 if label=='Death' else 2;st.repeat=rep
  st.extrapolation='HOLD_FORWARD' if label=='Death' else 'NOTHING'
  st.use_auto_blend=False;st.blend_type='REPLACE'
  if label in ('Move','Death'):st.blend_in=4
  if label=='Move':st.blend_out=4
  demo.timeline_markers.new(label,frame=cursor)
  if label=='Attack':
   for j in range(rep):demo.timeline_markers.new('Hit '+str(j+1),frame=cursor+j*duration+round(hit*60))
  cursor+=duration*rep+6
 demo.frame_end=cursor+18;demo.frame_set(10);sc.frame_set(0)
 bpy.ops.wm.save_as_mainfile(filepath=str(folder/(code+'.blend')),compress=True,relative_remap=False)
 return dict(id=code,displayName=unit['name'],heightMetres=height,scale=game_scale,yaw=0,attackHitSeconds=hit,
    animationSeconds=dict(Move=.8,Attack=unit['interval'],Death=1.3),bones=len(root.data.bones),
    files={k:(folder/(code+s)).relative_to(dest).as_posix()for k,s in zip(['model','source','portrait','color','metallicRoughness','regalia','regaliaMR'],['.glb','.blend','_unit.png','_Color.png','_MR.png','_Court.png','_Alloy.png'])})

def render(draft):
 prefs=bpy.context.preferences.addons['cycles'].preferences;prefs.compute_device_type='OPTIX';prefs.refresh_devices()
 for dev in prefs.devices:dev.use=dev.type=='OPTIX'
 if draft:sc.render.resolution_x=sc.render.resolution_y=552;sc.cycles.samples=13
 sc.render.filepath=str(folder/(code+'_unit.png'))
 bpy.ops.render.render(write_still=True,scene=sc.name)

args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
index=[]
for code,unit in units.items():
 if any(c in args for c in units) and code not in args:continue
 original,angle,game_scale=sources[code]
 folder=dest/(code+'_'+unit['name']);folder.mkdir(exist_ok=True,parents=True)
 build()
 if '--draft' not in args:
  glb();index.append(save())
 render('--draft' in args)
if len(index)==4:(dest/'兵种索引.json').write_text(json.dumps(index,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
