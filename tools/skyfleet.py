"""Four sky companies. Blender 5.3 -b -t 6 -P tools/skyfleet.py -- output [IDs].
Art geometry includes the project's first wyvern and bell studies, reworked for tier IV.
Author axes: x, height, forward. Blender maps these to x, -forward, height.
"""
import bpy,sys,math
from mathutils import Vector, Quaternion
import math,struct,json
from math import sin,cos,tau
from pathlib import Path
from collections import defaultdict

def add(a,b):return tuple(x+y for x,y in zip(a,b))
def mul(a,k):return tuple(x*k for x in a)
def sub(a,b):return add(a,mul(b,-1))
def cross(a,b):return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def unit(a):return mul(a,1/(sum(x*x for x in a)**.5 or 1))
def mix(a,b,t):return add(a,mul(sub(b,a),t))
def init():
 global geo,marks
 geo,marks={},{}
def part(name,piv=None):
 global obj
 obj=geo.setdefault(name,defaultdict(list))
 if piv:marks['Pivot_'+name]=piv
def tri(m,a,b,c):
 n=unit(cross(sub(b,a),sub(c,a)))
 if n!=(0,0,0):obj[m].extend([(a,n),(b,n),(c,n)])
def quad(m,a,b,c,d):tri(m,a,b,c);tri(m,a,c,d)
def join(a,b,m):
 for i in range(len(a)):quad(m if type(m)==str else m[i%len(m)],a[i-1],a[i],b[i],b[i-1])
def tube(nodes,m,n=7,ref=(1,0,0),closed=False):
 prev=None; first=None
 for i,(p,r) in enumerate(nodes):
  w=unit(sub(nodes[(i+1)%len(nodes) if closed else min(i+1,len(nodes)-1)][0],nodes[i-1 if closed else max(0,i-1)][0]))
  v=unit(cross(w,ref))
  if v==(0,0,0):v=unit(cross(w,(0,1,0)))
  ref=unit(cross(v,w))
  x,y=(r,r) if type(r)!=tuple else r
  ring=[add(p,add(mul(ref,x*cos(t*tau/n)),mul(v,y*sin(t*tau/n)))) for t in range(n)]
  if prev:join(prev,ring,m if type(m)!=list else m[i-1])
  else:first=ring
  prev=ring
 if closed:join(prev,first,m)
 else:
  for i in range(n):
   tri(m[0] if type(m)!=str else m,nodes[0][0],first[i],first[i-1])
   tri(m[-1] if type(m)!=str else m,nodes[-1][0],prev[i-1],prev[i])
def rod(a,b,r,m,r2=None,n=7):
 tube([(a,r),(b,r if r2 is None else r2)],m,n,(0,1,0) if abs(unit(sub(b,a))[0])>.8 else (1,0,0))
def gem(p,r,m,n=7):
 a,b,c=r if type(r)==tuple else (r,r,r)
 tube([(add(p,(0,b*y,0)),(a*h,c*h)) for y,h in [(-1,.36),(-.5,.88),(.28,1),(.8,.68),(1,.25)]],m,n)
def ring(p,u,v,r,m,n=10):
 tube([(add(p,add(mul(u,cos(i*tau/n)),mul(v,sin(i*tau/n)))),r) for i in range(n)],m,5,unit(cross(u,v)),True)
gold='DDA552';iron='423833';bright='E9E5CB';bronze='916744';rim='F0C477'
red='A74B35';deep='662839';scarlet='CD5938';belly='D78C54';bone='DFCA94';leather='57332C';ink='271D2A'
skin='748451';moss='97AD5C';dark='455432';steel='738087'

root=Path(sys.argv[sys.argv.index('--')+1]).resolve()
roster={
 'H94':('王家隼骑',.34,.46,1.05,1.40,'Bow','Body'),
 'HA4':('铁甲炮艇',.44,.53,2.8,2.2,'Barrel','Body'),
 'O94':('赤牙飞骑',.36,.43,.83,1.35,'Hand_R','Body'),
 'OA4':('雷鹏战鼓手',.50,.52,1.4,2.,'Drum','Drum'),
 'E94':('蜂群游侠',.30,.39,.28,1.,'Needle','Body'),
 'EA4':('长尾月蛾',.46,.48,1.7,1.65,'Tongue','Body'),
 'U94':('冥鸦',.32,.42,.68,1.25,'Skull','Body'),
 'UA4':('守墓丧钟',.42,.51,2.2,1.9,'Bell','Bell')}
sides=[(-1,'R'),(1,'L')]
navy='314865';blue='426892';linen='E8DFBF';pale='FFF4D6';rust='935034';fern='20685C';jade='78BC9A'
leaf='759E68';honey='E8B552';coal='303443';plum='746783';ghost='98D7BC';chalk='CFBE98'
def line(pts,r,m,n=6):
 tube([(p,r[i] if type(r)==list else r) for i,p in enumerate(pts)],m,n)
def plate(pts,m,depth=.03,axis=(0,1,0),border=ink):
 mid=mul(tuple(map(sum,zip(*pts))),1/len(pts))
 for i,p in enumerate(pts):
  q=pts[i-1]
  tri(m if type(m)==str else m[i%len(m)],p,q,add(mid,mul(axis,depth)))
  tri(border,q,p,add(mid,mul(axis,-depth)))
def blade(a,b,w,h,cols,axis=(0,1,0)):
 # convex feather with a keel and a contrasting terminal band
 tube([(mix(a,b,t),(w*f,h*f)) for t,f in [(0,.32),(.34,1),(.72,.84),(.9,.51),(1,.02)]],cols,6,unit(cross(axis,sub(b,a))))
def anchors(rel,hit):marks.update(Socket_Release=rel,Socket_Hit=hit)

def wyvern():
 part('Wyvern')
 tube([((0,y,z),(w,h)) for z,y,w,h in [(-1.1,-.06,.16,.16),(-.6,-.03,.3,.28),(-.18,0,.4,.36),(.33,0,.42,.39),(.63,.025,.31,.3),(.92,.08,.235,.235),(1.13,.17,.26,.24)]],(red,deep,belly,belly,deep,red,red,red),8)
 part('Tail',(0,-.06,-.92))
 tail=[(0,-.03,-.9,.205),(.12,-.13,-1.32,.15),(.38,-.16,-1.8,.108),(.44,-.09,-2.2,.084),(.28,.045,-2.57,.062),(-.02,.11,-2.81,.05),(-.2,.14,-3.04,.032),(-.26,.18,-3.32,.002)]
 tube([((x,y,z),r) for x,y,z,r in tail],[red,red,red,deep,red,red,bone])
 for x,y,z,r in tail[:5]:rod((x,y+r*.65,z),(x,y+2*r,z-r*1.2),r*.51,bone,.002,5)
 part('Snout',(0,.14,1.07))
 tube([((0,y,z),(w,h)) for z,y,w,h in [(1,.15,.21,.21),(1.3,.19,.34,.29),(1.51,.15,.29,.22),(1.8,.11,.235,.145),(1.94,.095,.16,.105)]],(red,deep,deep,deep,deep,red,scarlet,scarlet),8)
 tube([((0,-.013,z),(w,.065)) for z,w in [(1.28,.25),(1.75,.22),(1.91,.14)]],belly)
 for s,side in [(-1,'R'),(1,'L')]:
  def S(x,y,z):return (s*x,y,z)
  part('Snout')
  tube([(S(.21,.32,1.32),.105),(S(.32,.47,1.06),.075),(S(.42,.59,.82),.001)],[belly,bone])
  rod(S(.19,.27,1.36),S(.49,.19,1.01),.105,deep,.004)
  gem(S(.255,.247,1.495),(.069,.071,.095),ink)
  gem(S(.29,.26,1.52),(.047,.042,.064),'FFCA38')
  gem(S(.317,.264,1.54),(.02,.039,.02),ink,5)
  rod(S(.2,.31,1.62),S(.34,.385,1.21),.042,scarlet,.082)
  gem(S(.12,.217,1.824),(.054,.025,.045),ink,6)
  rod(S(.264,.06,1.43),S(.19,.05,1.93),.023,ink,.01)
  for j in range(2):rod(S(.24-.025*j,.069,1.59+j*.17),S(.26-.025*j,-.078+j*.042,1.62+j*.17),.043,bone,.002,5)
  part('Haunch_'+side,S(.19,-.08,-.51))
  tube([(S(.18,-.035,-.55),.17),(S(.38,-.24,-.44),.165),(S(.43,-.31,-.7),.09),(S(.47,-.31,-1.06),.064)],[red,deep,red])
  for j in (-1,0,1):rod(S(.47+.032*j,-.31,-1.04),S(.5+.10*j,-.41,-1.29+.052*abs(j)),.041,bone,.003,5)
  part('Wing_'+side,S(.29,.02,.29))
  root=S(.27,.02,.34);wrist=S(1.51,.46,.42);elbow=S(.91,.17,.06)
  tips=[S(3.22,.08,-1.35),S(2.16,-.055,-1.75),S(1.12,-.14,-1.59),S(.24,-.1,-.75)]
  cuts=[S(2.4,.12,-.69),S(1.56,.04,-.76),S(.84,.01,-.88)]
  for j in range(3):
   a,b=tips[j:j+2];c=cuts[j]
   mid=add(mix(wrist,c,.57),(0,-.122,.0))
   for k,(p,q) in enumerate([(wrist,a),(a,c),(c,b),(b,wrist)]):
    if s<0:p,q=q,p
    tri([scarlet,red,red,'B9452D'][k],p,q,mid)
   rod(wrist,a,.064-j*.009,deep,.003,6)
   rod(mix(wrist,a,.1),mix(wrist,a,.81),.029,belly,.004,5)
  for a,b,c in [(root,wrist,elbow),(elbow,wrist,tips[-1]),(root,elbow,tips[-1])]:tri(red,a,b,c)
  tube([(root,.146),(elbow,.12),(wrist,.085),(S(2.27,.39,-.12),.05),(tips[0],.003)],[deep,deep,red,deep])
  tri(scarlet,wrist,S(2.27,.39,-.12),tips[0])
  rod(wrist,S(1.78,.57,.65),.079,bone,.004)
  rod(root,wrist,.057,scarlet,.027)
 part('Tack')
 rod((0,.068,.746),(0,.086,.86),.295,leather,.28,10)
 rod((0,.078,.81),(0,.084,.84),.294,gold,.29,10)
 gem((0,.32,-.17),(.42,.135,.5),leather,10)
 gem((0,.38,-.22),(.376,.105,.401),belly,10)
 ring((0,.49,.26),(.15,0,0),(0,.147,0),.032,gold)
 hand=(.132,.569,.29)
 for s,side in [(-1,'R'),(1,'L')]:
  def S(x,y,z):return (s*x,y,z)
  part('Tack')
  tube([(S(.27,.10,.81),.026),(S(.26,.356,.525),.02),(hand,.024)],leather,5)
  gem(S(.279,.10,.813),.051,gold)
  part('Boot_'+side,S(.14,.54,-.22))
  tube([(S(.126,.54,-.22),.147),(S(.369,.397,.045),.127),(S(.443,.279,-.064),.092),(S(.46,.08,-.27),.082)],[iron,ink,leather])
  rod(S(.42,.309,-.023),S(.45,.244,-.094),.109,gold,.11)
  gem(S(.458,.074,-.201),(.095,.084,.173),iron)
 part('Rider',(0,.479,-.2))
 tube([((0,y,z),(w,h)) for y,z,w,h in [(.414,-.193,.209,.17),(.586,-.129,.226,.17),(.818,-.02,.345,.225),(.936,.016,.235,.161),(.99,.041,.173,.143)]],[iron,leather,skin,skin],9)
 rod((-.23,.864,-.09),(.17,.562,.028),.065,leather,.05)
 rod((-.213,.87,.119),(.14,.565,.056),.062,leather,.05)
 gem((-.051,.731,.19),(.094,.078,.04),gold,5)
 part('Head',(0,.907,.077))
 gem((0,1.089,.122),(.245,.25,.221),skin,9)
 gem((0,1.015,.275),(.2,.127,.129),skin,8)
 gem((0,1.081,.339),(.085,.073,.085),moss,6)
 rod((-.148,1.006,.363),(.148,1.006,.363),.018,ink)
 for s in (-1,1):
  rod((s*.165,1.075,.134),(s*.388,1.207,.008),.093,skin,.003,5)
  rod((s*.14,.962,.351),(s*.16,1.107,.399),.043,bone,.002,6)
  gem((s*.097,1.136,.306),(.071,.043,.03),ink)
  gem((s*.098,1.134,.33),(.028,.022,.017),'FFB13A',6)
  rod((s*.018,1.159,.327),(s*.189,1.202,.253),.036,moss,.055,5)
 for j in range(5):
  y=1.272-.025*abs(j-1);z=.243-j*.091
  rod((0,y,z),(0,y+.128+.02*j,z-.144),.082,'70202B',.012,5)
 part('UpperArm_L',(.255,.827,.016))
 rod((.235,.84,.025),(.365,.627,.13),.128,skin,.093)
 gem((.269,.869,.018),(.161,.12,.175),iron)
 part('Forearm_L',(.365,.627,.13))
 rod((.365,.627,.13),hand,.113,skin,.074)
 rod((.296,.61,.179),(.195,.586,.246),.111,leather,.092)
 gem(hand,(.109,.096,.103),skin)
 part('UpperArm_R',(-.269,.843,-.033))
 el=(-.576,1.078,-.018);grip=(-.719,1.338,.389)
 rod((-.234,.848,-.026),el,.149,skin,.101)
 gem((-.335,.929,-.064),(.157,.138,.155),skin)
 part('Forearm_R',el)
 tube([(el,.106),(mix(el,grip,.32),.129),(mix(el,grip,.71),.1),(mix(el,grip,.84),.089),(grip,.082)],[skin,leather,gold,skin],8)
 part('Hand_R',grip)
 gem(grip,(.128,.11,.111),skin)
 axis=(-.866,.5,0);norm=(.5,.866,0)
 def A(t,f=0,h=0):return add(grip,add(mul(axis,t),add((0,0,f),mul(norm,h))))
 for j in range(3):rod(A(-.07+.063*j,.068,.06),A(-.07+.063*j,.068,-.047),.04,moss,.036,6)
 rod(A(.08,-.028,.073),A(.067,.048,.078),.058,skin,.046)
 part('Axe_R',grip)
 rod(A(-.258),A(.737),.049,leather,.057,8)
 for t in (-.261,.156,.407,.72):rod(A(t),A(t+.043),.069,gold,.068,8)
 rod(A(.495,-.088),A(.495,.106),.115,iron,.116,8)
 rod(A(.597,-.107),A(.597,.128),.123,iron,.135,8)
 # blade in t × forward, real split in the cutting edge
 core=[(.419,.019),(.705,.019),(.961,.485),(.813,.51),(.737,.321),(.675,.549),(.479,.559),(.415,.318),(.34,.51),(.175,.415)]
 edge=[(.419,.019),(.705,.019),(1.02,.563),(.785,.598),(.737,.381),(.688,.641),(.451,.648),(.415,.382),(.355,.602),(.102,.489)]
 for s in (-1,1):
  hub=A(.552,.121,s*.081)
  for j in range(len(core)):
   a,b=j-1,j
   if s<0:a,b=b,a
   p,q=[A(*core[i],s*.052) for i in [a,b]]
   tri(steel,p,q,hub)
   if j!=1:quad(bright,p,A(*edge[a],s*.01),A(*edge[b],s*.01),q)
  gem(A(.555,.039,s*.113),.041,gold,6)
 for j in range(len(edge)):
  a,b=edge[j-1],edge[j];quad(bright if j>2 else iron,A(*a,.01),A(*a,-.01),A(*b,-.01),A(*b,.01))
 marks.update(Socket_Release=grip,Socket_Hit=(0,.438,.28),Guide_Edge=A(.62,.637),Guide_Poll=A(.594,-.195))

 part('Tack')
 for s in (-1,1):
  line([(s*.32,.24,.14),(s*.405,.48,.175),(s*.447,.612,.16),(s*.418,.705,.073)],[.1,.082,.048,.002],[leather,bone,bright])
  for i in range(3):
   z=.54+i*.235
   blade((s*.08,.36,z),(s*(.52-i*.06),.18,z-.21),.146,.059,[iron,steel,iron,gold])
 part('Snout')
 for i in range(3):
  gem((0,.424-.029*i,1.27+.165*i),(.135-.02*i,.066,.119),[iron,gold,iron][i],4)
 part('Rider')
 for i in range(3):gem((.29-.015*i,.92+.016*i,-.095+i*.114),(.19,.105,.102),[leather,iron,bronze][i])

def bell():
 patina='49776F';verd='659885';ash='D8CEAC';brass='B7834D';shadow='5A3B32';wood='472F30';woodlite='72463A';ferr='353341';satin='4A3C56';purple='694A7C';lav='A977A4'
 tilt=math.radians(84);C=cos(tilt);S=sin(tilt)
 def B(x,y,z):return (x,y*C+z*S,z*C-y*S)
 def R(a,y,r):return B(r*sin(a),y,r*cos(a))
 part('Bell',(0,0,0))
 # lip, waist, shoulder, crown and inner return. A single raised lip.
 lathe=[(.075,.917,shadow),(.31,.913,brass),(.43,.85,bronze),(.49,.771,patina),(.538,.615,bronze),(.561,.364,brass),(.596,.086,bronze),(.65,-.223,bronze),(.737,-.504,bronze),(.856,-.735,patina),(.968,-.868,brass),(1.055,-.921,bronze),(1.082,-.977,rim),(1.067,-1.047,gold),(.949,-1.068,rim),(.911,-1.01,brass),(.88,-.928,shadow),(.789,-.789,shadow),(.681,-.571,ink),(.545,-.231,ink),(.442,.385,ink),(.386,.687,shadow),(.07,.76,shadow),(.075,.917,ink)]
 n=24
 for j,((r,h,_),(r2,h2,m)) in enumerate(zip(lathe,lathe[1:])):
  for i in range(n):
   a=i*tau/n;b=(i+1)*tau/n
   shade=m
   if 4<=j<=9:
    shade=[bronze,bronze,brass,bronze,'A37045',bronze][i%6]
    if j in (4,8,9) and (i*3+j)%7<3:shade=patina
   if j in (14,15):shade=[rim,gold,brass,shadow][min(3,int((1+cos(a-.43))*1.75))]
   p,q,r0,t=R(a,h,r),R(b,h,r),R(b,h2,r2),R(a,h2,r2)
   tri(shade,p,t,r0);tri(patina if j in (4,7,8) and (i+j)%5==0 else shade,p,r0,q)
 rod(B(0,.712,0),B(0,.999,0),.205,shadow,.135,10)
 ring(B(0,1.057,0),(.143,0,0),B(0,.169,0),.046,patina)
 # cast spear-shaped reliefs
 for i in range(8):
  a=i*tau/8
  points=[R(a,.588,.55),R(a-.142,.057,.615),R(a,-.53 if i%2==0 else -.34,.764 if i%2==0 else .704),R(a+.142,.057,.615)]
  for j,p in enumerate(points):
   tri([brass,gold,shadow,bronze][j],p,points[j-1],R(a,.018,.714))
  gem(R(a,-.744,.863),.052,gold,5)
 for y,r in [(.41,.53),(.22,.58),(-.67,.84)]:
  ring(B(0,y,0),(r,0,0),B(0,0,r),.051,brass if y>0 else patina,18)
 part('Clapper',B(0,.624,0))
 rod(B(0,.735,0),B(0,.54,0),.16,bronze,.117)
 tube([(B(0,.575,0),.092),(B(0,-.53,.175),.085),(B(0,-.821,.23),.124),(B(0,-1.056,.265),.195)],[ferr,bronze,gold],8)
 tube([(B(0,y,z),r) for y,z,r in [(-.914,.25,.163),(-1.099,.288,.229),(-1.28,.32,.213),(-1.422,.35,.117),(-1.505,.363,.035)]],[ash,bright,ash,gold],9)
 # stepped timber frame with mortised ends
 def beam(a,b,rx,rz,m):
  axis=unit(sub(b,a));U=unit(cross(axis,(0,0,1)));V=unit(cross(axis,U))
  def square(p):return [add(p,add(mul(U,rx*x),mul(V,rz*y))) for x,y in [(-1,-.69),(-.71,-1),(.71,-1),(1,-.69),(1,.69),(.71,1),(-.71,1),(-1,.69)]]
  A1,A2=square(a),square(b);join(A1,A2,m)
  for i in range(8):
   tri(m[0],a,A1[i],A1[i-1]);tri(m[0],b,A2[i-1],A2[i])
 part('Yoke')
 timber=(wood,woodlite,wood,wood,woodlite,wood,woodlite,wood)
 strap=(ferr,bronze,ferr,iron,iron,bronze,ferr,iron)
 line([(-1.025,.69,.08),(-.935,1.04,.093),(-.62,1.226,.134),(0,1.294,.134),(.62,1.226,.134),(.935,1.04,.093),(1.025,.69,.08)],[.126,.156,.125,.099,.125,.156,.126],[ash,ash,bright,bright,ash,ash],8)
 gem((0,1.3,.15),(.185,.195,.196),brass,6)
 gem((0,1.31,.292),(.128,.127,.07),patina,4)
 for s,k in [(-1,'R'),(1,'L')]:
  def P(x,y,z):return (x*s,y,z)
  part('Yoke')
  line([P(1.029,-.23,.02),P(1.025,.2,.018),P(1.034,.74,.087),P(.925,1.036,.1)],[.11,.125,.146,.14],[ash,ash,bright],8)
  line([P(1.014,.64,.077),P(1.24,.849,.086),P(1.517,1.16,.111)],[.121,.104,.002],[bronze,ash])
  ring(P(1.025,.621,.079),(.144,0,0),(0,0,.14),.03,brass)
  beam(P(1.025,-.139,-.02),P(1.025,.176,.023),.153,.157,strap)
  for y,z in [(.017,.153),(.77,.21)]:
   rod(P(1.023,y,z),P(1.023,y,z+.055),.069,gold,.045,6)
  part('Axle_'+k)
  rod(P(.539,0,0),P(1.245,0,0),.118,ferr,.118,9)
  for x,r,col in [(.615,.197,bronze),(.84,.139,bright),(1.161,.154,patina),(1.208,.128,brass)]:
   rod(P(x,0,0),P(x+.068,0,0),r,col,r*.93,8)
  part('Chain_'+k)
  beam(P(.49,1.242,.134),P(.628,1.242,.134),.153,.166,strap)
  a=P(.553,1.097,.143);b=R(.647*s,.238,.584)
  gem(b,.106,brass)
  d=unit(sub(b,a));u=unit(cross(d,(0,0,1)));v=unit(cross(d,u))
  for j in range(5):
   p=mix(a,b,(j+.5)/5)
   ring(p,mul(d,.099),mul(u if j%2==0 else v,.068),.022,ash if j%2==0 else ferr,8)
 # three different ribbons, cinched behind the yoke
 for i,(s,L,x0) in enumerate([(-1,1.72,-.824),(0,2.337,0),(1,1.986,.824)]):
  p0=(x0,1.165,-.039)
  part(['Pennant_R','Pennant_C','Pennant_L'][i],p0)
  ring(p0,(.136,0,0),(0,0,.147),.044,bronze)
  gem((x0,1.216,-.172),(.159,.116,.124),purple,6)
  rod((x0,1.22,-.165),(x0,1.213,-.283),.122,gold,.091,7)
  def cloth(t,x):
   width=(.204 if s else .275)*(.445+.72*sin(min(1,t*4)*1.56))*(1-.37*t)
   twist=.37*sin(t*7+i)+s*.21
   return (x0+s*.157*t+.122*sin(t*5+i*2)*t+width*x*cos(twist),1.211-t*(.36+.141*i)+.163*sin(8*t+.2*i)+width*x*sin(twist)-.055*x*x,-.264-t*L)
  cols=(-1,-.8,0,.8,1)
  vals=[0,.13,.242,.294,.435,.594,.682,.798,.887,1]
  rows=[]
  for j,t in enumerate(vals):
   rows.append([cloth(t+([.013,-.069,-.151,-.09,.017][l] if j==len(vals)-1 else 0),x) for l,x in enumerate(cols)])
  for j in range(1,len(rows)):
   for l in range(1,len(cols)):
    color=[lav,purple,satin,'926293'][l-1]
    if j==3:color=ash if l in (1,4) else 'A47B96'
    if (j,l) not in [(6,1),(8,4)]:quad(color,rows[j-1][l-1],rows[j-1][l],rows[j][l],rows[j][l-1])
  pos=cloth(.889,0)
  rod(add(pos,(0,.013,.047)),add(pos,(0,-.023,-.042)),.069,brass,.064,6)
  for j in [-1,1]:
   tri(satin,cloth(.883,j*.29),cloth(.884,-j*.23),cloth(1.031+j*.036,j*.67))
 marks.update(Socket_Hit=B(0,.038,.592),Socket_Release=R(0,-1.022,.916),Guide_Clapper=B(0,-1.161,.31))


def rider(kind,z,y):
 # Legs and saddle wrap around the mount. Hands meet the weapon in bind pose.
 orc=kind=='OA4'
 elf=kind=='E94'
 cloth=leather if orc else fern if elf else navy
 armor=iron if orc else leaf if elf else steel
 face=skin if orc else 'E3AF7A'
 def P(x,h,f):return (x,y+h,z+f)
 part('Body')
 gem(P(0,0,0),(.465,.158,.45),leather)
 gem(P(0,.067,-.08),(.404,.14,.38),bronze)
 for s,k in sides:
  line([P(.15*s,.162,0),P(.42*s,.031,.208),P(.518*s,-.296,.012),P(.515*s,-.322,.183)],[.133,.128,.086,.064],[cloth,leather,iron])
  rod(P(.479*s,-.144,.108),P(.501*s,-.195,.076),.113,bronze)
  ring(P(.53*s,-.277,.124),(0,.121,0),(0,0,.146),.024,gold)
 part('Rider',P(0,.107,0))
 tube([(P(0,h,f),(w,d)) for h,f,w,d in [(.07,0,.244,.226),(.292,.031,.236,.176),(.365,.05,.25,.205),(.572,.102,.39 if orc else .314,.208),(.674,.132,.258,.165)]],[cloth,leather,cloth,armor],8)
 for s,k in sides:
  blade(P(.17*s,.644,.206),P(.055*s,.331,.245),.148,.06,[armor,armor,bronze,cloth],(0,0,1))
  gem(P(.292*s,.595,.118),(.199 if orc else .151,.141,.185),armor)
  rod(P(.32*s,.61,.118),P(.343*s,.588,.118),.163,bronze,.159)
  if orc:rod(P(.37*s,.641,.066),P(.49*s,.828,.076),.091,bone,.002)
 gem(P(0,.686,.163),(.246,.11,.211),cloth)
 part('Head',P(0,.73,.16))
 gem(P(0,.88,.19),(.241,.237,.218),face,8)
 gem(P(0,.813,.328),(.196 if orc else .146,.115,.118),face)
 gem(P(0,.891,.401),(.069,.068,.06),face,5)
 for s,k in sides:
  gem(P(.094*s,.942,.38),(.073,.035,.036),ink)
  if orc or elf:
   rod(P(.196*s,.867,.2),P(.419*s,1.089,-.013),.094,face,.003,5)
   if orc:rod(P(.122*s,.738,.421),P(.147*s,.881,.484),.042,bone,.003)
   else:blade(P(.124*s,1.04,.109),P(.193*s,1.136,-.535),.088,.07,[gold,honey,gold,bronze])
 if orc:
  for i in range(5):rod(P(0,1.044,.329-.083*i),P(0,1.221+.03*i,.255-.105*i),.09,deep,.008)
 elif elf:
  gem(P(0,1.043,.139),(.261,.185,.245),fern)
  for s,k in sides:
   blade(P(.19*s,.897,.35),P(.041*s,1.296,.026),.129,.067,[fern,leaf,jade,honey],(0,0,1))
   rod(P(.175*s,.94,.349),P(.056*s,.766,.454),.059,fern,.01)
 else:
  gem(P(0,1.021,.172),(.253,.175,.246),steel,10)
  rod(P(0,.967,.197),P(0,1.021,.197),.267,navy,.264,10)
  line([P(0,.875,.446),P(0,1.072,.416),P(0,1.201,.194),P(0,1.126,-.026)],.033,gold)
  blade(P(0,1.139,.089),P(0,1.304,-.372),.082,.079,[navy,blue,blue,gold])
 for s,k in sides:
  if orc:
   elbow=P(-.533,.768,.32) if s<0 else P(.522,.408,.343)
   hand=P(-.332,1.016,.62) if s<0 else P(.34,.512,.762)
  elif elf:
   elbow=P(.39*s,.347,.259)
   hand=P(.368*s,.688,.624) if s>0 else P(-.155,.395,.585)
  else:
   elbow=P(.419*s,.388,.346)
   hand=P(.452,.625,.656) if s>0 else P(.205,.592,.839)
  part('Arm_'+k,P(.293*s,.566,.121))
  rod(P(.289*s,.57,.103),elbow,.12,face if orc else cloth,.105)
  part('Fore_'+k,elbow)
  line([elbow,mix(elbow,hand,.28),mix(elbow,hand,.71),mix(elbow,hand,.82),hand],[.105,.118,.093,.091,.076],[face,leather,gold,face])
  gem(hand,.112,face if orc else leather)
 if orc:
  part('Mallet',P(-.332,1.016,.62))
  # Impact position is the bind pose. The lift pivots backwards about the fist.
  rod(P(-.452,1.091,.338),P(0,.759,1.55),.059,leather,.068)
  for s in (-1,1):
   rod(P(.001*s,.759,1.51),P(.232*s,.759,1.51),.113,iron,.139)
   rod(P(.166*s,.759,1.51),P(.204*s,.759,1.51),.146,gold)
   gem(P(.236*s,.759,1.51),(.069,.13,.132),steel)
 elif elf:
  part('Needle',P(.354,.734,.13))
  rod(P(.354,.74,-.154),P(.354,.746,1.964),.084,fern,.044,9)
  for f in [0,.433,1.62,1.892]:
   rod(P(.354,.743,f),P(.354,.743,f+.077),.082,gold,.079)
  rod(P(.354,.746,1.956),P(.354,.746,2.351),.061,pale,.001)
  part('Quiver',P(.491,.704,.902))
  gem(P(.5,.704,.838),(.164,.182,.31),bronze)
  for i in range(4):
   x=.436+i*.064
   rod(P(x,.806,.743),P(x,.808,1.343-.081*i),.024,honey,.008,5)
  anchors(P(.354,.746,2.351),(0,.013,.494))
 else:
  part('Bow',P(.455,.72,.173))
  def W(x,h,f):return P(.455+x,.72+h,f)
  rod(W(0,0,.067),W(0,0,2.145),.101,leather,.066,8)
  rod(W(0,.075,.671),W(0,.075,2.278),.026,bright,.022)
  rod(W(0,.075,2.16),W(0,.075,2.444),.071,steel,.002,5)
  for s in (-1,1):
   line([W(0,0,1.825),W(.462*s,.011,1.754),W(.72*s,0,1.526),W(.825*s,.026,1.591)],[.096,.07,.048,.012],[gold,steel,bright])
   blade(W(.272*s,0,1.764),W(.706*s,.026,1.91),.078,.037,[bronze,steel,steel,gold])
   rod(W(.744*s,.036,1.546),W(0,.091,.664),.012,linen)
  gem(W(0,.053,1.799),.093,gold,5)
  anchors(W(0,.075,2.444),(0,.142,.711))

def raptor(roc):
 main,under,tip,trim=(rust,'6A332E','432936','DD8742') if roc else ('D8D1AF','96856E',navy,linen)
 part('Body')
 tube([((0,y,z),(w,h)) for z,y,w,h in [(-1.19,-.095,.18,.146),(-.581,-.064,.438,.357),(.066,0,.532,.459),(.603,.026,.457,.416),(.94,.105,.293,.311)]],main,10)
 for s,k in sides:
  part('Body')
  for i in range(3):
   blade((s*.341,.238,.717-.22*i),(s*.519,-.129,.252-.224*i),.214,.081,[under,main,main,trim],(s,0,0))
  part('Feet_'+k,(s*.256,-.17,-.268))
  line([(s*.256,-.17,-.268),(s*.32,-.307,-.56),(s*.305,-.32,-.935)],[.176,.087,.047],[under,bronze])
  for x in [-1,0,1]:
   line([(s*.305,-.32,-.893),(s*.308+x*.074,-.408,-1.061),(s*.311+x*.061,-.451,-.989)],[.034,.02,.002],[gold,ink],5)
 part('Tail',(0,-.05,-.82))
 for j in range(-3,4):
  blade((j*.052,-.043,-.733),(j*.192,-.124+abs(j)*.018,(-1.621 if roc else -2.031)+abs(j)*.142),.143,.06,[under,main,trim,tip])
 part('Skull',(0,.064,.847))
 gem((0,.14,1.078),(.379,.34,.426),main,10)
 line([(0,.131,1.341),(0,.108,1.559),(0,.036,1.729),(0,-.151,1.726)],[.181,.144,.081,.002],[bronze,gold,ink])
 for s,k in sides:
  gem((s*.262,.193,1.317),(.104,.11,.132),tip)
  gem((s*.31,.207,1.374),(.048,.056,.073),honey)
  gem((s*.327,.216,1.416),.032,ink)
  blade((s*.138,.294,1.389),(s*.443,.427,.798),.145,.084,[trim,main,main,tip])
  for i in range(3):
   blade((s*.281,.175-.12*i,1.081),(s*.454,.1-.137*i,.581),.127,.071,[main,main,under,trim],(s,0,0))
  part('Wing_'+k,(s*.335,.037,.191))
  def P(x,y,z):return (s*x,y,z)
  points=[P(.33,.156,.6),P(1.419,.276,.996),P(2.317,.157,.55),P(1.853,.115,-.277),P(.344,.029,-.47)]
  plate(points,[under,main,main,trim,under],.187,border=under)
  for j in range(6 if roc else 8):
   t=j/(5 if roc else 7)
   a=P(.477+t*.751,.141+.119*t,.214+t*.224)
   b=P(1.572+1.638*sin(t*1.57),-.11+.23*t,-1.656+2.412*t) if roc else P(.815+2.415*t,-.16+.112*t,-1.444+.58*t+.32*t*t)
   blade(a,b,.303 if roc else .216,.078,[under,main,rust if roc else '85919B',tip])
   blade(add(a,(0,.112,.103)),add(mix(a,b,.702-.128*t),(0,.132,0)),.226 if roc else .181,.059,[main,trim if j%3==0 else main,main,under])
   rod(add(mix(a,b,.45),(0,.087,0)),add(mix(a,b,.924),(0,.034,0)),.013,under,.003,4)
  for j in range(6):
   t=j/5
   blade(P(.343+.885*t,.221+.063*t,.434+.383*t),P(.686+1.912*t,.184,-.421+.731*t),.193,.099,[main,main,main,trim if roc else 'D6C8A8'])
  line([P(.365,.269,.568),P(1.386,.355,.915),P(2.164,.231,.592)],[.067,.095,.012],[trim,main])
  for j in range(3):blade(P(.84+.205*j,.368,.599+.056*j),P(1.03+.214*j,.313,.486+.068*j),.038,.019,[tip]*4)
 if roc:
  rider('OA4',-.886,.411)
  part('Drum',(0,.462,.624))
  for s in (-1,1):rod((s*.466,.053,.125),(s*.502,.745,.628),.069,leather)
  line([(0,h,.624) for h in [.421,.511,.848,.943,.989]],[.56,.661,.651,.685,.644],[bronze,leather,rust,gold],16)
  for i in range(12):
   x,z=sin(i*tau/12),cos(i*tau/12)
   p=(x*.644,.957,.624+z*.644)
   rod(p,(x*.819,1.084,.624+z*.819),.075,bone,.003)
   gem((x*.656,.891,.624+z*.656),.046,gold,5)
   rod(p,(.604*sin((i+.5)*tau/12),.482,.624+.604*cos((i+.5)*tau/12)),.025,bronze)
  part('Hide',(0,.993,.624))
  rod((0,.975,.624),(0,1.013,.624),.612,'E8BD72',.61,20)
  for j in range(2):
   tri(iron,(-.237+j*.137,1.021,.55+j*.089),(.116+j*.088,1.017,.55+j*.089),(-.192,1.017,.182) if j==0 else (.178,1.017,1.039))
  anchors((0,.98,1.283),(0,.524,.935))
 else:rider('H94',-.31,.408)

def insect(moth):
 part('Body')
 for i in range(5):
  w=(.409 if moth else .568)-.012*(i-1)**2
  z=-.334-i*(.19 if moth else .288)
  gem((0,-.072,z),(w,w*.851,.343 if moth else .46),fern if moth else leather,9)
  gem((0,-.032,z+.014),(w*1.024,w*.868,.239 if moth else .304),[jade,leaf][i%2] if moth else [honey,'D79B39'][i%2],9)
 gem((0,.011,.237),(.436,.417,.642),fern if moth else '784732',10)
 gem((0,.098,.803),(.354,.306,.364),fern)
 for s,k in sides:
  part('Body')
  gem((s*.252,.172,.979),(.185,.211,.186),ink,8)
  gem((s*.267,.206,1.014),(.165,.185,.164),coal if moth else '4CA69B',8)
  gem((s*.302,.313,1.113),(.062,.069,.053),ghost)
  part('Feet_'+k,(s*.241,-.184,.2))
  for j in range(3):
   z=.578-j*.367
   line([(s*.241,-.184,z),(s*.525,-.233,z-.044),(s*.609,-.399,z-.237),(s*.513,-.407,z-.475)],[.076,.059,.045,.009],[fern if moth else leather,bronze,coal],5)
  part('Body')
  line([(s*.131,.268,1.002),(s*.311,.379,1.369),(s*.68,.44,1.704)],[.044,.041,.018],[fern,fern])
  if moth:
   for j in range(8):
    t=j/7
    rod((s*(.308+.37*t),.382+.064*t,1.361+.339*t),(s*(.441+.29*t),.411+.061*t,1.266+.387*t),.025,honey,.008,4)
  else:gem((s*.682,.44,1.704),.056,honey)
  for front in [False,True]:
   part(('Wing_' if front else 'Hind_')+k,(s*.318,.09,.101 if front else -.261))
   if moth:
    outline=[(.242,.079),(.658,1.021),(1.415,1.639),(2.354,1.939),(2.84,1.86),(3.176,1.5),(3.205,.969),(2.964,.36),(2.539,-.193),(1.723,-.536),(.877,-.594)] if front else [(.281,-.018),(1.624,.074),(2.641,-.113),(2.344,-.901),(1.849,-1.343),(1.091,-1.586),(.646,-1.234)]
   else:
    outline=[(.243,.127),(1.684,1.411),(2.553,1.881),(3.143,1.982),(3.248,1.874),(3.048,1.397),(2.603,.973),(1.238,.264)] if front else [(.291,-.171),(1.382,-.521),(2.168,-1.014),(2.68,-1.686),(2.179,-1.7),(1.361,-1.433),(.718,-.928)]
   def W(x,z,h=0):return (s*x,(.099 if front else -.069)+x*(.088 if front else .032)+h,z)
   mid=W(*( (1.737,.65) if front else (1.43,-.673)))
   edge=[W(*p) for p in outline]
   bands=([fern,'ABDB9D',jade] if front else [fern,'549582','79B99E']) if moth else [fern,'A9D0B0' if front else '89B899','D2E7D4' if front else '98D3BD']
   for j,p in enumerate(edge):
    q=edge[j-1]
    for a,b,col in [(0,.072,bands[0]),(.072,.189,bands[1]),(.189,.999,bands[2] if j%4 else bands[1])]:
     quad(col,mix(p,mid,a),mix(q,mid,a),mix(q,mid,b),mix(p,mid,b))
    tri(bands[2],mix(p,mid,.998),mix(q,mid,.998),mid)
    if j in [2,4,6,7,8,9]:
     rod(add(edge[0],(0,.014,0)),add(p,(0,.013,0)),.026,'488D76',.006,4)
   if front and moth:
    # Crescent inlaid on both faces. Follow the slope of the wing.
    for side in [-1,1]:
     for dx,dz,r,c,h in [(0,0,.51,fern,.029),(0,.006,.418,'E7CC79',.037),(0,.006,.358,'FFF1BC',.046),(.132,.058,.346,fern,.058)]:
      u=W(1.796+dx,.774+dz,side*h)
      for j in range(20):
       def circ(v):return W(1.796+dx+r*sin(v),.774+dz+r*cos(v),side*h)
       tri(c,u,circ(j*tau/20),circ((j+1)*tau/20))
    for j in range(4):gem(W(2.265+.169*j,.111+.2*j,.029),.053-.005*j,honey,5)
   if not front and moth:
    part('Train_'+k,W(1.32,-1.205))
    ps=[(1.524,-1.156),(1.21,-1.527),(.925,-1.984),(.978,-2.353),(1.381,-2.658),(1.981,-2.746)]
    tube([(W(x,z,-i*.041),(.033,w)) for i,((x,z),w) in enumerate(zip(ps,[.354,.271,.205,.18,.125,.002]))],(fern,fern,jade,jade,fern,fern),6,(0,1,0))
    line([W(x,z,.044-i*.041) for i,(x,z) in enumerate(ps)], [.036,.031,.027,.026,.016,.001],'B0DEAE',5)
 if moth:
  part('Body')
  for j in range(13):
   t=j*tau/13
   blade((.245*cos(t),.245*sin(t),.622),(.525*cos(t),.515*sin(t),.033),.164,.105,[linen,'E0ECD5','C2DDBB',jade],(cos(t),sin(t),0))
  for j in range(3):blade((0,.459,.418-j*.21),(0,.427,.056-j*.211),.191,.084,['E0ECD5',pale,honey,fern])
  part('Tongue',(0,.039,.911))
  line([(0,.023,1.022),(0,-.037,1.264),(0,.006,1.407)],[.068,.056,.011],[bronze,gold])
  anchors((0,.006,1.407),(0,.174,.425))
 else:rider('E94',-.15,.379)

def raven():
 part('Body')
 line([(0,0,-1.008),(0,.112,-.275),(0,.17,.646),(0,.098,1.024)],[.076,.09,.114,.124],chalk)
 rod((0,-.276,.478),(0,-.161,-.619),.061,chalk)
 for i in range(5):
  z=.56-.264*i
  gem((0,.154,z),(.121,.118,.13),chalk,6)
  for s in (-1,1):
   line([(0,.178,z),(s*.339,.202,z-.069),(s*.452,.032,z-.138),(s*.347,-.23,z-.193),(s*.106,-.297,z-.117)],[.068,.07,.054,.051,.026],[chalk,linen,chalk,bronze],5)
 part('Skull',(0,.141,.786))
 gem((0,.131,1.099),(.323,.29,.387),chalk,8)
 blade((0,.381,1.35),(0,.396,.479),.156,.086,[linen,chalk,chalk,bronze])
 line([(0,.171,1.291),(0,.163,1.644),(0,.093,2.324)],[.164,.12,.005],[chalk,linen],7)
 rod((0,.175,1.494),(0,.166,1.593),.159,iron,.148,8)
 for s,k in sides:
  part('Skull')
  gem((s*.231,.166,1.257),(.127,.146,.149),ink)
  gem((s*.285,.184,1.315),(.079,.081,.067),ghost)
  blade((s*.111,.332,1.391),(s*.417,.233,.864),.083,.065,[linen,chalk,chalk,bronze])
  part('Wing_'+k,(s*.193,.163,.579))
  def P(x,y,z):return (s*x,y,z)
  wrist=P(1.031,.35,.991)
  knuckle=P(1.319,.058,-.418)
  tip=P(2.463,.197,.601)
  for a,b,r in [(P(.162,.159,.545),wrist,.095),(wrist,tip,.09),(tip,P(3.207,.168,-.051),.08),(wrist,knuckle,.074),(P(.405,.103,-.206),knuckle,.064),(knuckle,P(2.777,.083,.211),.065)]:
   rod(a,b,r,chalk,r*.618)
   rod(mix(a,b,.07),mix(a,b,.154),r*1.079,bronze)
  for p in [knuckle,tip,wrist]:
   gem(p,.132,bronze,7);gem(add(p,(0,.04,.013)),.113,linen)
  for i in range(2):
   line([tip if i==0 else P(2.71,.104,.233),P(3.203,.132,-.039-.277*i),P(3.053,.052,-.474-.445*i)],[.078,.113,.003],[chalk,linen],5)
  for i in range(3):
   x=1.365+i*.422
   z=-.35+i*.158
   for j in (-1,1):
    blade(P(x,.083,z+.09),P(x+.11*j,-.035,z-1.21+.121*i+.184*j),.154,.052,[coal,coal,coal,ink])
   blade(P(x,.123,z+.102),P(x,-.008,z-1.061+.141*i),.103,.045,[plum,coal,coal,ink])
 part('Tail',(0,0,-.631))
 for j in range(-2,3):blade((0,0,-.581),(.271*j,-.088,-1.459+.141*abs(j)),.142,.065,[coal,coal,plum,coal])
 part('Jaw',(0,.01,1.166))
 rod((0,.006,1.192),(0,.065,2.261),.1,chalk,.006)
 anchors((0,.092,2.323),(0,-.191,.407))

def ship():
 canvas='DCC99E';cord='986D43'
 part('Envelope',(0,.231,0))
 profile=[(-2.94,.073),(-2.66,.784),(-2.134,1.27),(-1.356,1.641),(-.593,1.774),(.294,1.795),(1.191,1.623),(1.98,1.305),(2.56,.799),(2.884,.202)]
 def P(a,z,r):return (r*sin(a),.141+.836*r*cos(a),z)
 for i in range(16):
  a=tau*i/16;b=tau*(i+1)/16
  for (z,r),(zz,rr) in zip(profile,profile[1:]):
   quad([canvas,'E9D6AA','D2B483',canvas][i%4],P(a,z,r),P(b,z,r),P(b,zz,rr),P(a,zz,rr))
  line([P(a,z,r) for z,r in profile],.021,cord,4)
 for z,r in [(-1.356,1.641),(1.191,1.623)]:
  for dz,rr,c in [(-.031,.097,navy),(-.113,.034,gold),(.066,.029,bronze)]:
   ring((0,.141,z+dz),(r,0,0),(0,.836*r,0),rr,c,16)
 for w,l,h,c in [(.56,.888,1.654,bronze),(.396,.657,1.686,navy),(.124,.272,1.722,pale)]:
  plate([(w,h,0),(0,h,l),(-w,h,0),(0,h,-l)],c,.045,border=c)
 part('Body')
 line([(0,-1.441,z) for z in [-2.787,-1.78,-.575,.79,1.788,2.462]],[(.201,.158),(.714,.422),(.996,.632),(.96,.616),(.572,.473),(.076,.146)],[navy,leather,leather,navy,bronze],10)
 for s,k in sides:
  part('Body')
  for h,r,c in [(-1.29,.112,bronze),(-1.519,.141,navy),(-1.688,.048,gold)]:
   line([(s*x,h,z) for x,z in [(.199,-2.651),(.88,-1.193),(.989,.581),(.786,1.528),(.02,2.38)]],r,c)
  rod((s*1.931,-.191,-1.463),(s*1.931,-.191,1.447),.126,navy,.126,8)
  for z in [-1.356,1.191]:
   rod((s*1.656,.122,z),(s*2.583,-.264,z),.091,bronze)
   for zz in [-1.411,1.316]:rod((s*1.936,-.187,z),(s*.86,-1.418,zz),.041,iron)
   rod((s*.786,-1.527,z),(s*2.516,-.243,z),.116,steel)
  part('Rudder_'+k,(s*.597,-.259,-2.121))
  pts=[(s*x,-.263,z) for x,z in [(.371,-1.983),(1.158,-1.916),(2.048,-2.786),(1.961,-3.501),(.428,-3.057)]]
  plate(pts,[navy,blue,blue,navy,navy],.135,border=navy)
  line(pts+[pts[0]],.054,bronze)
  blade((s*.611,-.261,-2.202),(s*.713,.889,-3.278),.428,.082,[navy,blue,navy,gold],(1,0,0))
 part('Body')
 rod((0,-2.008,-1.558),(0,-2.043,1.33),.077,steel)
 part('Carriage',(2.44,-.025,.075))
 gem((2.44,-.209,0),(.629,.423,.888),navy)
 part('Barrel',(2.44,.119,.072))
 def C(z):return (2.44,.119,z)
 line([C(z) for z in [-1.345,-1.029,.264,2.953,3.448]],[.296,.518,.449,.304,.414],[bronze,coal,'3A4248',coal],12)
 for z,r in [(-.903,.531),(.163,.491),(1.467,.411),(3.223,.458),(3.482,.496)]:
  rod(C(z-.087),C(z+.051),r,bronze,r,12)
  ring(C(z+.05),(r,0,0),(0,r,0),.021,gold,12)
 rod(C(3.533),C(3.54),.346,ink,.354,12)
 ring(C(3.54),(.368,0,0),(0,.368,0),.036,steel,12)
 anchors(C(3.542),(0,-1.418,2.283))

lowlevel=dict(zip(roster,[.18,.22,.17,.21,.15,.18,.16,.2]))
makers=dict(zip(roster,[lambda:raptor(False),ship,wyvern,lambda:raptor(True),lambda:insect(False),lambda:insect(True),raven,bell]))
def coord(p):
 return Vector((p[0],-p[2],p[1]))*sc
def pigment():
 colors=sorted({c for g in geo.values() for c in g})
 assert len(colors)<=64
 atlas=bpy.data.images.new(code+'_Enamel',width=128,height=128,alpha=False)
 data=[0.,0.,0.,1.]*16384
 for i,c in enumerate(colors):
  rgb=bytes.fromhex(c)
  for v in range(16):
   for u in range(16):
    # Deliberate short chips, stepped notches and pooled shadow. No stochastic noise.
    band=(-.18 if v<2 or (v<4 and u<6) or (v==4 and u<3) else
          -.084 if (u<4 and v<10) or v<5 or (10<u<14 and v in [6,7]) else
          .24 if (v==13 and 6<=u<12) or (v==12 and u in [5,6]) else
          .094 if (v>=10 and 5<u<13) or (v==9 and 9<=u<14) else 0.)
    dst=((i//8*16+v)*128+i%8*16+u)*4
    target=(37,29,56) if band<0 else (255,242,200)
    data[dst:dst+3]=[(a+(b-a)*abs(band))/255 for a,b in zip(rgb,target)]
 atlas.pixels.foreach_set(data);atlas.update()
 atlas.filepath_raw=str(out/(code+'.png'));atlas.file_format='PNG';atlas.save();atlas.pack()
 mat=bpy.data.materials.new(code+'_Pigment');mat.use_nodes=True
 nd=mat.node_tree; shader=nd.nodes.get('Principled BSDF')
 shader.inputs['Roughness'].default_value=.93
 shader.inputs['Specular IOR Level'].default_value=.13
 tex=nd.nodes.new('ShaderNodeTexImage');tex.image=atlas;tex.interpolation='Closest';tex.location=(-445,307)
 nd.links.new(tex.outputs[0],shader.inputs['Base Color'])
 return mat,{c:((i%8)*16,(i//8)*16) for i,c in enumerate(colors)}
def rig():
 global sc,arm,mesh
 sc=width/(max(p[0] for g in geo.values() for vs in g.values() for p,n in vs)-min(p[0] for g in geo.values() for vs in g.values() for p,n in vs))
 mat,uv=pigment()
 piv={'Body':(0,0,0)}
 piv.update({k[6:]:v for k,v in marks.items() if k.startswith('Pivot_')})
 for k in ['Socket_Release','Socket_Hit']:piv[k]=marks[k]
 par=dict(Socket_Release=fire,Socket_Hit=hit,Jaw='Skull',Mallet='Fore_R',Barrel='Carriage',Clapper='Bell',Hide='Drum',Quiver='Needle',Hand_R='Forearm_R',Axe_R='Hand_R',Head='Rider')
 for s,k in sides:
  par['Train_'+k]='Hind_'+k;par['Forearm_'+k]='UpperArm_'+k;par['Fore_'+k]='Arm_'+k
 data=bpy.data.armatures.new(code+'_Skeleton')
 arm=bpy.data.objects.new(code,data);scene.collection.objects.link(arm)
 bpy.context.view_layer.objects.active=arm;arm.select_set(True)
 bpy.ops.object.mode_set(mode='EDIT')
 for k,p in piv.items():
  b=data.edit_bones.new(k);b.head=coord(p);b.tail=b.head+Vector((0,sc*.206,0))
 for k in piv:
  if k!='Body':data.edit_bones[k].parent=data.edit_bones[par.get(k,'Body')]
 bpy.ops.object.mode_set(mode='OBJECT');data.display_type='STICK'
 seen=set();verts=[];faces=[];weights=defaultdict(list);uvs=[]
 for name,g in geo.items():
  bone=name if name in piv else 'Body'
  cache={}
  for col,vs in g.items():
   u,v=uv[col]
   for i in range(0,len(vs),3):
    f=[]
    for p,n in vs[i:i+3]:
     if p not in cache:
      cache[p]=len(verts);weights[bone].append(len(verts));verts.append(coord(p))
     f.append(cache[p])
    sig=tuple(sorted(f))
    if len(set(f))<3 or sig in seen:continue
    seen.add(sig)
    faces.append(f)
    # Project across the triangle's longest edge; small fittings use fewer texels.
    j=max(range(3),key=lambda a:(verts[f[a]]-verts[f[a-1]]).length)
    length=(verts[f[j]]-verts[f[j-1]]).length/sc
    d=min(6.9,1.4+length*8.8)
    for k in range(3):
     x,y=[(d,-d*.72),(-.41*d,d),(-d,-d)][(k-j)%3]
     uvs.extend([(u+8+x)/128,(v+8+y)/128])
 me=bpy.data.meshes.new(code+'_Carving');me.from_pydata(verts,[],faces);me.update()
 me.uv_layers.new(name='Pigments').data.foreach_set('uv',uvs)
 me.validate(verbose=True);me.update()
 mesh=bpy.data.objects.new(code+'_Skinned',me);scene.collection.objects.link(mesh);mesh.parent=arm
 mesh.data.materials.append(mat)
 for k,ix in weights.items():mesh.vertex_groups.new(name=k).add(ix,1,'REPLACE')
 mesh.modifiers.new('Bind','ARMATURE').object=arm
 mesh.select_set(True)
 arm['unit']=title;arm['width']=width;arm['high']=height;arm['low']=low;arm['cycle']=period
 return len(faces)

def ease(x):
 x=max(0,min(1,x));return x*x*(3-2*x)
def fromkeys(t,*pairs):
 for (a,x),(b,y) in zip(pairs,pairs[1:]):
  if t<=b:return x+(y-x)*ease((t-a)/(b-a))
 return pairs[-1][1]
def pose(action,t):
 strike=action.startswith('Attack');die=action=='Death'
 l=1. if action.endswith('Low') else fromkeys(t,(0,0),(2/3,.6),(1,1)) if action=='Descend' else 1-ease(t) if action=='Ascend' else 0.
 move=action.startswith('Move')
 phase=t*round(seconds/period)*tau
 w=sin(phase);lag=sin(phase-.64)
 def key(*pairs):return fromkeys(t,*pairs) if strike else 0
 release=event/frames
 wind=key((0,0),(.26,1),(release,0),(1,0))
 thrust=key((0,0),(.28,0),(release,1),(.545,.91),(.84,0))
 recoil=key((0,0),(release,0),(.539,1),(.815,0))
 fall=ease(t*1.36) if die else 0
 crush=ease((t-.65)/.35) if die else 0
 bank=sin(math.pi*t) if action=='Ascend' else 0.
 def put(k,pitch=0,yaw=0,roll=0,offset=(0,0,0),scale=(1,1,1)):
  b=arm.pose.bones.get(k)
  if b is None:return
  b.rotation_quaternion=Quaternion((1,0,0),math.radians(pitch))@Quaternion((0,0,1),math.radians(yaw))@Quaternion((0,-1,0),math.radians(roll))
  b.location=coord(offset);b.scale=scale
 bodytilt={'HA4':-4,'UA4':1,'E94':-4,'U94':6}.get(code,2)
 bob=(.003 if code=='E94' else .008 if code in ('HA4','UA4') else .012)*(.99-.5*l)
 put('Body',(2*w+(4 if move else 0)+bodytilt*l-6*bank+4*thrust-3*wind-4*recoil)*(1-fall)+fall*({'O94':-23,'HA4':33,'EA4':11}.get(code,25)),0,1.8*lag*(1-fall)+fall*(24 if code in ['UA4','HA4'] else 59),(0,(bob*lag*(1-fall)-.057*fall)/sc,0))
 for s,k in sides:
  wave=sin(phase*2) * (1 if t<.77 else ease((1-t)*5)) if code=='H94' and (move or action.startswith('Idle')) else w
  if code=='U94':wave=.64*w+.36*sin(phase*2)
  amp={'E94':29,'OA4':24,'O94':28,'EA4':26}.get(code,23)*(1.0 if move else .73)
  flap=amp*wave*(1-.55*l)*(1-.7*wind-.81*thrust)+l*(19 if code=='EA4' else 10)-13*bank
  if code=='EA4':flap+=43*thrust
  if code=='O94':flap=flap*(1-thrust)+25*wind-26*thrust+7*l*thrust
  put('Wing_'+k,2*w,s*((5*l+27*fall) if code!='EA4' else (-16*thrust+8*fall)),s*(flap*(1-fall)+(68 if code=='EA4' else -59)*fall))
  put('Hind_'+k,4*lag,18*s*fall,s*((15 if code=='EA4' else 7)*l+(18 if code=='EA4' else 25)*sin(phase-1)*(1-.63*l)*(1-fall)+54*fall))
  put('Train_'+k,9*lag+22*l,-s*(7*lag+14*l))
  put('Rudder_'+k,-5*lag,11*w+31*fall)
  put('Feet_'+k,(32 if code=='E94' else -32)*l+17*bank)
 put('Tail',7*lag+19*l+9*bank-21*fall,8*lag)
 put('Skull',-4*lag+7*l-10*wind+5*thrust-12*bank,-10*wind,0,(0,0,.099*l))
 put('Snout',-5*w,7*wind)
 put('Head',-4*w+7*wind+4*l)
 put('Rider',l*4+3*wind+7*fall)
 put('Bow',-9*wind+3*l,0,0,(0,0,-.164*recoil))
 put('Needle',-5*wind,0,0,(0,0,-.178*recoil))
 put('Quiver',scale=(1-.32*thrust,1,1-.39*thrust))
 put('Tongue',-19*thrust,0,0,(0,0,.173*thrust))
 put('Jaw',4+31*wind-4*thrust)
 put('Carriage',-10*wind+4*l-4*recoil)
 put('Barrel',offset=(0,0,-.52*recoil))
 put('Envelope',-3*recoil,0,-5*lag-15*crush,scale=(1,1,1-.54*crush))
 put('Drum',1.6*w*(1-l)*(1-thrust)+16*fall,0,21*fall)
 put('Hide',offset=(0,-.034*thrust+.018*recoil,0))
 if code=='OA4':
  put('Arm_R',-6-12*wind+6*thrust)
  put('Fore_R',-14-12*wind+14*thrust)
 put('Mallet',-29-13*wind+29*thrust+2*recoil,10*(1-thrust))
 if code=='O94':
  strong=action.startswith('AttackHeavy')
  a=key((0,0),(.24,-52 if strong else -34),(release,42),(.525,55),(.91,0))
  e=key((0,0),(.314,-23),(release,21),(.51,25),(.87,0))
  put('UpperArm_R',a,-9*wind,-7*wind)
  put('Forearm_R',e)
  put('Hand_R',-(a+e)*.81)
  hide=key((0,1),(release,1),(release+.009,.0001),(.743,.0001),(.828,1))
  if strike:put('Axe_R',scale=(hide,)*3)
 put('Bell',4*lag*(1-thrust)-11*wind+10*thrust+32*fall-11*l)
 put('Clapper',4*w*(1-thrust)+12*wind-15.7*thrust+7*recoil)
 for i,k in enumerate('RCL'):
  put('Pennant_'+k,7*sin(phase-.4*i)+3*l-(42+i*9)*ease((t-i*.12)*1.63)*die,(1-i)*(7*l+3*w))

def light(typ,pt,col,power):
 d=bpy.data.lights.new(typ,typ);d.energy=power;d.color=col
 d.angle=.244
 ob=bpy.data.objects.new(typ,d);scene.collection.objects.link(ob)
 ob.location=pt;ob.rotation_euler=(-Vector(pt)).to_track_quat('-Z','Y').to_euler()
def preview():
 scene.render.engine='CYCLES';scene.cycles.samples=8;scene.cycles.use_denoising=True
 scene.render.resolution_x=768;scene.render.resolution_y=768;scene.render.resolution_percentage=100
 scene.view_settings.view_transform='Standard'
 scene.world=bpy.data.worlds.new('Twilight');scene.world.use_nodes=True
 scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.23,.262,.377,1)
 light('SUN',(-3,-5,7),(1,.878,.7),2.64);light('SUN',(2,3,5),(.58,.69,1),1.22)
 d=bpy.data.cameras.new('Overview');d.type='ORTHO';d.ortho_scale=width*1.43;d.clip_start=.01
 cam=bpy.data.objects.new('Overview',d);scene.collection.objects.link(cam)
 cam.location=(-.49,-.687,1.239);cam.rotation_euler=(-cam.location).to_track_quat('-Z','Y').to_euler();scene.camera=cam
 for area in bpy.context.screen.areas:
  if area.type=='VIEW_3D':
   s=area.spaces.active;s.region_3d.view_perspective='CAMERA';s.overlay.show_overlays=False;s.shading.color_type='TEXTURE'
def build(c):
 global code,title,width,height,low,period,fire,hit,scene,out,seconds,frames,event
 code=c;title,width,height,period,duration,fire,hit=roster[c];low=lowlevel[c]
 out=root/c;out.mkdir(exist_ok=True,parents=True)
 bpy.ops.wm.read_factory_settings(use_empty=True)
 scene=bpy.context.scene;scene.render.fps=60;scene.render.fps_base=1
 bpy.context.preferences.filepaths.save_version=0
 init();makers[c]();num=rig()
 paths={'Idle':period,'Move':period,'Attack':duration,'Death':1.35,'IdleLow':period,'MoveLow':period,'AttackLow':duration,'Descend':3.,'Ascend':.35}
 if c=='O94':paths.update(AttackHeavy=duration,AttackHeavyLow=duration)
 info=dict(id=c,name=title,high=height,low=low,width=width,cycle=period,triangles=num,clips={},sockets={k:par for k,par in zip(['Socket_Release','Socket_Hit'],[fire,hit])})
 ad=arm.animation_data_create()
 for name,seconds in paths.items():
  frames=round(seconds*60);event=round(.43*frames)
  a=bpy.data.actions.new(name);a.use_fake_user=True;ad.action=a
  info['clips'][name]={'seconds':frames/60}
  if name.startswith('Attack'):
   a.pose_markers.new('Release').frame=1+event
   a['release_time']=event/60;info['clips'][name].update(releaseFrame=1+event,releaseTime=event/60)
  for f in range(frames+1):
   pose(name,f/frames)
   for b in arm.pose.bones:
    if b.name.startswith('Socket'):continue
    for channel in ['rotation_quaternion','location','scale']:
     b.keyframe_insert(data_path=channel,frame=f+1,group=b.name)
  for la in a.layers:
   for st in la.strips:
    for bag in st.channelbags:
     for curve in bag.fcurves:
      for point in curve.keyframe_points:point.interpolation='LINEAR'
 ad.action=bpy.data.actions['Idle'];scene.frame_start=1;scene.frame_end=round(period*60)+1
 scene.frame_set(1);bpy.context.view_layer.update()
 arm['release_seconds']=info['clips']['Attack']['releaseTime']
 bpy.ops.export_scene.gltf(filepath=str(out/(c+'.glb')),export_format='GLB',export_extras=True,
  use_selection=True,export_yup=True,export_cameras=False,export_lights=False,
  export_normals=True,export_texcoords=True,export_animations=True,export_animation_mode='ACTIONS',
  export_anim_slide_to_zero=True,export_force_sampling=True,export_frame_range=False,export_frame_step=1,export_anim_single_armature=True,
  export_skins=True,export_morph=False,export_apply=False,export_leaf_bone=False)
 (out/(c+'.json')).write_text(json.dumps(info,ensure_ascii=False,indent=2),encoding='utf8')
 preview()
 bpy.context.preferences.filepaths.file_preview_type='NONE'
 bpy.ops.wm.save_as_mainfile(filepath=str(out/(c+'.blend')),compress=True)
 print('Built',code,num)
for c in sys.argv[sys.argv.index('--')+2:] or roster:build(c)
