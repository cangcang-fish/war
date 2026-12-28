extends RefCounted
# Figure 48 J. The artist's geometry is in tabletop units. Bake to the
# existing Keep pivot once, so zoom, transfer and picking share one anchor.
const Batch=preload("landscape_mesh.gd")
const UNIT=1./27.
const ROOF={"H":Color("337ccc"),"O":Color("db3520"),"E":Color("0fb790"),"U":Color("a160ed"),"C":Color("976445")}
static var towns={}
static var footings={}
static var shops={}

func body(code:String,level:int)->ArrayMesh:
	var key=code+str(level)
	if not towns.has(key):
		R.seed=127+13*"HOUEC".find(code)+31*level
		_town(code,level)
		towns[key]=_bake()
	return towns[key]

func ground(code:String,level:int)->ArrayMesh:
	var key=code+str(level)
	if not footings.has(key):
		R.seed=2031+11*"HOUEC".find(code)+7*level
		_ground(code,level)
		footings[key]=_bake()
	return footings[key]

func facility(code:String,kind:String)->ArrayMesh:
	var key=code+kind
	if not shops.has(key):
		_facility(kind,ROOF[code])
		shops[key]=_bake()
	return shops[key]

var b=Batch.new()
var R=RandomNumberGenerator.new()
var oak=Color("704527")
var umber=Color("452d28")
var chalk=Color("ffedc5")
var slate=Color("41668a")
var wheat=Color("d6a053")
var copper=Color("bb592c")
var gold=Color("ffca60")
var blue=Color("337ccc")
var stones=Color("dbbe8e")
var warm=Color("ffda76")

func _bake()->ArrayMesh:
	for i in b.vertices.size():
		b.vertices[i]*=UNIT
		b.colors[i]=b.colors[i].srgb_to_linear()
	return b.commit(null)

# Short rock ledges, broken soil and planting mask the point where the
# elevated courtyard meets the terrain. Keep the gate approach clear.
func _ground(code,level):
	var col={"H":Color("998764"),"O":Color("986044"),"E":Color("467958"),"U":Color("554860"),"C":Color("8c7551")}[code]
	var radius=26.8 if code=="C" else [0.,16.,20.,23.3,25.8,27.3][level]
	var bottom=PackedVector3Array()
	var top=PackedVector3Array()
	for i in 17:
		var d=dir(i*TAU/17.)
		var reach=radius*(.91+.11*r())
		bottom.append(to3(d*(reach+2.),-7.))
		top.append(to3(d*reach,.01))
	b.join_rings(bottom,top,[col.darkened(.22),col.darkened(.14),col.darkened(.26)])
	b.cap(top,col)
	for i in 14:
		var a=i*TAU/14.+r()*.29
		if absf(a-PI*.5)<.33:continue
		var q=dir(a)*radius*(.94+r()*.1)
		var size=1.72+r()*2.
		b.cone(q,-5.,size*1.5,size,4.5+r()*1.7,col.lightened(.13*r()),6,a)
		for j in 3:
			var v=q+dir(a+j)*r()*3.4
			var c=pick([col,Color("758047"),Color("457343")]) if code in ["H","E","C"] else col.lightened(r()*.21)
			b.cone(v,-4.9,1.2+r()*.86,.09,5.+r()*2.11,c,5)
	for i in 6:
		var depth=radius*.80+1.55*i
		b.box(Vector2(0,depth),-4.9,8.3-i*.38,1.64,5.1-i*.78,col.lightened(.23 if i%2 else .34))

func _facility(kind,roof):
	# A single attachment in the side yard, with no extra pick target.
	var p=Vector2(-25,6)
	b.cone(p,-8.,6.3,5.4,8.45,Color("937753"),8)
	match kind:
		"空港":
			var h=18.
			b.cone(p,.1,2.58,2.18,h,oak)
			b.cone(p,h,4.72,5.46,2,Color("ad7c46"))
			b.cone(p,h+2,5.47,5.47,.48,gold)
			for d in [-1,1]:
				b.cone(p+Vector2(d*3,0),h+2,1.45,.14,4,roof)
			balloon(p,30.,.94,roof)
		"军械所":
			house(p,.88,-.16,copper)
			for d in [1,5]:
				var q=p+Vector2(d,-3)
				var h=12.+d
				b.cone(q,0.,2.2,1.36,h,Color("744432"))
				b.cone(q,h,1.63,1.63,1.55,umber)
				b.cone(q,h+1.5,1.13,.46,1.86,Color("ff9e31"))
			var hearth=p+Vector2(0,3.3)
			b.box(hearth,.4,5.,2.5,4.,Color("433442"))
			b.box(hearth+Vector2.DOWN*1.27,.65,3.,.37,2.9,Color("ff6622"))
			b.box(hearth+Vector2.DOWN*1.53,.67,1.9,.35,1.84,warm)
		"兵营":
			b.cone(p,.1,4.25,3.4,2.84,chalk,8)
			b.cone(p,2.93,4.15,.18,4.9,roof,8)
			b.box(p+Vector2.DOWN*3.42,.1,1.6,.73,2.55,umber)
			for d in [-1,1]:
				beam(to3(p+Vector2(d*3,4),0.),to3(p+Vector2(d*5,4),8.),.27,oak)
				b.cone(p+Vector2(d*5,4),8.,.79,.0,2.,gold,5)
			flag(p,7.3,roof,.5)

func _town(code,n):
	var p=Vector2.ZERO
	var dye=ROOF[code]
	if code=="H":
		if n<=2:
			var count=5 if n==2 else 3
			for i in count:
				var a=(i+.15)*TAU/count
				var q=p+dir(a)*(14.5 if n==2 else 12)
				if q.y>7. and absf(q.x)<6.:q.x=8.
				house(q,.74+.22*r(),r()*1.41-.62,pick([copper,slate,Color("915537")]))
			b.cone(p,-1,11,10,1.39,Color("b49462"))
			house(p,1.42,.1,slate)
			if n==2:tower(p+Vector2(7,-4),0,1.15,slate)
			var radius=19 if n==2 else 16
			for i in 14:
				var a=i*TAU/14
				if absf(sin(a))>.95 or absf(cos(a))>.96:continue
				fence(p+dir(a-.2)*radius,p+dir(a+.2)*radius,1.29)
		elif n==5:
			for d in [-1,1]:
				tower(p+Vector2(9*d,-10),8.,1.62 if d<0 else 1.48,slate,true)
				house(p+Vector2(21*d,-2),.77,d*.33,copper)
				flag(p+Vector2(d*12,16),8,blue,1.04)
			tower(p+Vector2(0,-9),13.,1.86,blue,true)
			castle_gates(p)
		elif n==4:
			tower(p+Vector2(-12,-5),6.,1.32,slate)
			house(p+Vector2(19,-1),1.03,.21,slate)
	elif code=="O":
		if n<3:
			yurt(p,1.12 if n==1 else 1.24)
			if n==2:
				yurt(p+Vector2(-12,6),.69)
				war_post(p+Vector2(11,5),.98)
				for j in 12:
					var a=j*.39+2.51
					b.cone(p+dir(a)*16.,-1,1.7,.1,9.,oak,5)
		if n>=4:
			wild(p,15 if n<5 else 21,Color("b0391b"))
			for d in [-1,1]:
				var q=p+Vector2(19*d,-6)
				tusk(to3(q,5),1.85,d)
				for j in 5:
					var v=p+Vector2((8.+j*3.)*d,17.-j*.8)
					b.cone(v,-1,1.74,.1,7+j%2*4,Color("c39367"),5)
				if n==5:
					war_post(p+Vector2(17*d,-11),1.58)
					tusk(to3(p+Vector2(d*8.,16.),5),1.85,d)
					flag(p+Vector2(17*d,-11),38,dye,1.84)
	elif code=="U":
		if n<=2:
			crypt(p,.60 if n==1 else .79)
		if n>=2:
			for d in [-1,1]:
				var q=p+Vector2((10.+n*2.)*d,6 if n<4 else -7)
				var ht=[0.,0.,13.,20.,32.,41.][n]
				var r0=2.+n*.6
				b.cone(q,-2.,r0,r0*.54,ht,Color("453e58"),6)
				b.cone(q,ht-2.,r0*.8,.02,ht*.44,Color("36264d"),6)
				b.cone(q,ht*1.35,r0*.29,.04,ht*.16,Color("bd8bff"),6)
				for j in 3:b.cone(q,ht*(.46+j*.16),r0*.9,r0*.89,.74,Color("9780a4"),6)
				if n>=4:crypt(p+Vector2(15*d,13),.63 if n==4 else .85)
				if n==5:
					beam(to3(q,22),to3(p+Vector2(0,-12),43),1.66,Color("5b4779"))
					flag(q,ht*.84,dye,1.12)
			if n==5:
				var q=p+Vector2(0,-12)
				b.cone(q,-2,7.,3.,51.,Color("362646"))
				b.cone(q,49,4.,1.36,12.,Color("634990"))
				b.cone(q,61,1.87,.1,9.,Color("5ce5ce"))
	elif code=="E":
		if n<3:
			worldtree(p,.81 if n==1 else 1.04)
			var gate=p+Vector2(0,2.9 if n==1 else 3.8)
			b.box(gate,0.,2.9,1.1,4.9,umber)
			b.box(gate+Vector2.DOWN*.61,.3,1.44,.32,3.63,warm)
			arch(gate+Vector2.DOWN*.51,0.,1.59,3.86,stones,.44)
			if n==2:
				for d in [-1,1]:tower(p+Vector2(10*d,5),0,.73,Color("238568"))
		if n>=4:
			for d in [-1,1]:
				var q=p+Vector2(d*18,-4.)
				worldtree(q,1.25 if n==5 else .98)
				if n==5:
					tower(p+Vector2(16*d,10),3.,1.22,Color("1b9180"),true)
					flag(q,32.,dye,1.11)
			if n==5:worldtree(p+Vector2(0,-13),1.92,true)

func to3(p,h):return Vector3(p.x,h,p.y)
func dir(a):return Vector2(cos(a),sin(a))
func r():return R.randf()
func pick(arr):return arr[R.randi()%arr.size()]
func beam(a,d,th,c):
	var u=(a-d).normalized()
	var v=u.cross(Vector3.UP if abs(u.y)<.9 else Vector3.RIGHT).normalized()*th
	var w=u.cross(v)
	var lo=PackedVector3Array([a-v-w,a+v-w,a+v+w,a-v+w])
	var hi=PackedVector3Array([d-v-w,d+v-w,d+v+w,d-v+w])
	b.join_rings(lo,hi,c)
	b.cap(hi,c)
func crown(p,h,radius,high,col):
	var loops=[]
	var phi=r()*TAU
	for band in 3:
		var lp=PackedVector3Array()
		for i in 7:
			var a=phi+i*TAU/7+band*.39
			var v=p+dir(a)*radius*[.61,1.,.67][band]*(r()*.28+.86)
			lp.append(to3(v,h+high*([-.69,-.04,.59][band]+.32*r())))
		loops.append(lp)
	var top=to3(p+dir(phi)*radius*.21,h+high)
	for i in 7:
		var j=(i+1)%7
		for z in 2:
			var l=loops[z]
			var u=loops[z+1]
			b.triangle(l[i],l[j],u[i],col.darkened(.22 if z==0 else .04*r()))
			b.triangle(l[j],u[j],u[i],col.lightened(.07*r()))
		b.triangle(loops[2][i],loops[2][j],top,col.lightened(.04+r()*.09))

func flag(p,h,col,s=1.):
	b.cone(p,h,.30*s,.21*s,11*s,umber,6)
	b.cone(p,h+11*s,.75*s,0,1.6*s,gold,6)
	for i in 6:
		var o=p+Vector2(i*s,sin(i)*s*.53)
		var a=h+6*s+.45*s*sin(i*.92)
		b.box(o,a,1.15*s,.46*s,(4.4-.74*maxi(0,i-3))*s,col.lightened(.24) if i!=1 else gold)


func tower(p,base,s,roof,fortified=false):
	var h=13*s
	var wall=stones if not fortified else Color("cfb177")
	b.cone(p,base-1,4.5*s,4.1*s,2*s+1,Color("917959"))
	b.cone(p,base+2*s,3.9*s,3.62*s,h-1*s,wall)
	for z in 8:
		var a=TAU*z/8+PI/8
		var q=p+dir(a)*3.47*s
		b.box(q,base+h-4*s,1.35*s,.58*s,2.92*s,umber,a-PI/2)
		b.box(q,base+h-4*s,.55*s,.65*s,1.9*s,gold,a-PI/2)
	b.cone(p,base+h,3.65*s,4.77*s,1.35*s,oak)
	b.cone(p,base+h+s,4.8*s,4.8*s,.5*s,gold)
	b.cone(p,base+h+1.5*s,5.13*s,3.16*s,3.28*s,roof)
	b.cone(p,base+h+4.78*s,3.35*s,.21*s,7.6*s,roof.lightened(.08))
	b.cone(p,base+h+12*s,.53*s,.12*s,2.2*s,gold)


func house(p,s,a,tile):
	var h=.2
	var u=dir(a)*s
	var v=Vector2(-u.y,u.x)
	var plaster=chalk
	b.box(p,h-1.5,s*10,s*7,s*2.35+1.5,Color("9c7857"),a)
	b.box(p,h+1*s,s*9.7,s*6.8,s*4.85,plaster,a)
	for i in [-1,0,1]:
		var q=p+u*i*4.52+v*3.4
		b.box(q,h+s,.57*s,.45*s,s*5,oak,a)
	for j in [1,5]:b.box(p+v*3.5,h+j*s,10*s,.4*s,.48*s,oak,a)
	b.box(p-u*1.98+v*3.48,h+.4*s,2.34*s,.73*s,3.91*s,umber,a)
	b.box(p+u*2.17+v*3.48,h+2.22*s,2.36*s,.65*s,1.99*s,umber,a)
	b.box(p+u*2.17+v*3.84,h+2.56*s,1.58*s,.19*s,1.27*s,warm,a)
	for d in [-1,1]:
		var q=p+u*d*4.81
		b.triangle(to3(q-v*3.38,h+5.7*s),to3(q+v*3.38,h+5.7*s),to3(q,h+9.47*s),plaster)
		b.box(q,h+5.35*s,.46*s,.63*s,3.87*s,oak,a)
		var q0=p+v*d*4.25
		var v1=to3(p-u*d*5.9,h+9.77*s)
		var v2=to3(p+u*d*5.9,h+9.77*s)
		var v3=to3(q0+u*d*5.9,h+5.18*s)
		var v4=to3(q0-u*d*5.9,h+5.18*s)
		b.quad(v1,v2,v3,v4,tile)
		beam(v4,v3,s*.36,umber)
		beam(v2,v3,s*.23,tile.lightened(.14))
		for j in [1,2]:
			beam(v1.lerp(v4,.333*j),v2.lerp(v3,.333*j),s*.11,tile.darkened(.17))
	b.box(p,h+9.44*s,s*12,.81*s,.68*s,tile.lightened(.17),a)
	b.box(p+u*3.44-v*1.33,h+6*s,1.34*s,1.5*s,s*5,stones,a)
	b.box(p+u*3.44-v*1.33,h+11*s,1.67*s,1.75*s,.67*s,umber,a)


func fence(a,d,sz=1.):
	var n=ceili(a.distance_to(d)/(3.95*sz))
	var z=Vector3.ZERO
	for i in n+1:
		var p=a.lerp(d,float(i)/n)
		var h=0.
		b.box(p,h-.64,.6*sz,.6*sz,3.0*sz,oak)
		var q=to3(p,h)
		if i:
			for level in [.78,1.83]:beam(z+Vector3.UP*level*sz,q+Vector3.UP*level*sz,.2*sz,Color("ab7945"))
		z=q


func wild(p,h,col):
	for d in [-1,1]:
		var q=p+Vector2(15*d,13)
		b.cone(q,-1,3,2.25,h,Color("67392b"),7)
		b.cone(q,h-1,3.73,3.97,1.46,umber,8)
		b.cone(q,h+1,4.1,1.75,4.83,col)
		b.cone(q,h+5.83,1.81,0,4,chalk)


func tusk(p,s,d):
	var prev=p
	for k in 5:
		var t=(k+1)*.2
		var pt=p+Vector3(d*(11*t-9*t*t),t*12.,sin(PI*t)*.43)*s
		beam(prev,pt,(1.-t*.85)*s,chalk)
		prev=pt


func war_post(p,s):
	var h=0.
	b.cone(p,h-1,2.6*s,1.28*s,22*s,umber)
	for i in 5:
		b.cone(p,h+(4+i*3.3)*s,2.42*s,2.41*s,s*.78,Color("b8542c") if i%2==0 else wheat)
	b.box(p,h+17*s,16*s,1.8*s,1.83*s,oak)
	for d in [-1,1]:
		b.box(p+Vector2(d*5.8*s,0),h+8*s,3.7*s,1.1*s,9*s,Color("a02d1d"))
		b.box(p+Vector2(d*5.8*s,0),h+10*s,3.89*s,1.26*s,s*.81,wheat)
		tusk(to3(p+Vector2(d*2*s,1.66*s),h+18*s),.62*s,d)
	b.cone(p,h+16*s,1.8*s,4.3*s,s*6.,chalk,6)
	b.cone(p,h+22*s,4.3*s,2.38*s,2.4*s,chalk,6)
	for d in [-1,1]:
		b.box(p+Vector2(d*1.5*s,2.86*s),h+19.5*s,1.8*s,1.24*s,s*1.71,umber)
		b.cone(p+Vector2(d*1.27*s,2.2*s),h+13.64*s,.04,.84*s,5*s,chalk)


func yurt(p,s):
	var h=0.
	var hide=pick([Color("9e3922"),Color("b74926"),Color("893626")])
	b.cone(p,h-1,8*s,6.4*s,5*s+1,Color("8c4d32"),9)
	b.cone(p,h+4.43*s,7.7*s,5.64*s,3.6*s,hide,9)
	b.cone(p,h+8*s,5.64*s,5.23*s,.94*s,gold,9)
	b.cone(p,h+8.94*s,5.23*s,.24*s,6*s,hide.lightened(.09),9)
	for i in 7:
		var d=dir(i*TAU/7-.17)
		beam(to3(p+d*8.2*s,h),to3(p-d*1.9*s,h+17.6*s),.32*s,oak)
	b.box(p+Vector2.DOWN*7.37*s,h,4*s,1.76*s,5.96*s,umber)
	for d in [-1,1]:b.cone(p+Vector2(d*2.11,7.7)*s,h,1.*s,0,8*s,chalk)


func arch(p,base,rad,ht,c,thick=1.):
	for side in [-1,1]:
		var q=p+Vector2(side*rad,0.)
		b.cone(q,base,thick*1.36,thick,ht,c,7)
		b.cone(q,base+ht-1,thick*1.64,thick*1.64,1.3,c,7)
		for i in 6:
			var a=i*PI/12.
			var u=Vector3(rad*side*cos(a),rad*sin(a),0.)
			var v=Vector3(rad*side*cos(a+PI/12),rad*sin(a+PI/12),0.)
			beam(to3(p,base+ht)+u,to3(p,base+ht)+v,thick*.85,c)


func crypt(p,s):
	var h=0.
	var wall=Color("554968")
	var roof=Color("352940")
	var gem=Color("61fce9")
	b.box(p,h-1,20*s,18*s,3*s,wall)
	b.box(p,h+2*s,16*s,15*s,13*s,Color("736281"))
	b.cone(p,h+15*s,13*s,2*s,11*s,roof,4,PI*.25)
	for i in [-1,1]:
		for j in [-1,1]:
			var q=p+Vector2(8*i,7*j)*s
			b.cone(q,h,3.18*s,2.13*s,18*s,wall,6)
			b.cone(q,h+17*s,3.14*s,.09,13*s,Color("422b55"),6)
			b.cone(q,h+29*s,.56*s,.1,s*2.84,gem,6)
			b.cone(q,h+16*s,3*s,3*s,.77*s,Color("a480b6"))
	var q=p+Vector2(0,8*s)
	b.box(q,h+1*s,6*s,.65*s,8*s,Color("1a152c"))
	b.box(q+Vector2.DOWN*.47*s,h+2*s,2.9*s,.35*s,6.22*s,gem)
	arch(q,h+1*s,3.65*s,6.55*s,Color("b7a0bc"),s*.78)
	b.box(p,h+25*s,1.1*s,1.1*s,6.*s,wall)
	b.box(p,h+28*s,4.5*s,1.1*s,1.39*s,wall)


func worldtree(p,s,pink=false):
	s*=.74
	var h=0.
	var bark=Color("654634")
	var leaves=[Color("177361"),Color("329679"),Color("53ae78"),Color("99bd7a")] if not pink else [Color("bb6086"),Color("d97592"),Color("fa9aab"),Color("f9b8b8")]
	b.cone(p,h-2,6*s,2.14*s,24*s,bark,9)
	for i in 8:
		var d=dir(i*PI/4)
		beam(to3(p,h+7*s),to3(p+d*s*10,h+.2),1.44*s,bark)
		var pt=p+d*(10+5*r())*s
		var tall=h+(21+r()*12)*s
		beam(to3(p,h+10*s),to3(pt,tall),1.48*s,bark)
		crown(pt,tall,9*s,7.24*s,pick(leaves))
		if i%2==0:
			beam(to3(pt,tall-10*s),to3(pt,tall),.13*s,stones)
			b.cone(pt,tall-10.4*s,1.*s,.1,1.68*s,gold,5)
	crown(p,h+34*s,13.*s,9.6*s,leaves[2])
	b.cone(p,h+12*s,8.56*s,9.71*s,1.8*s,stones,10)
	b.cone(p,h+14*s,9.71*s,9.71*s,.67*s,gold,10)
	for i in range(1,4):
		var q=p+dir(i*1.7)*s*7.67
		b.cone(q,h+14*s,3.37*s,3.14*s,5*s,chalk)
		b.cone(q,h+19*s,4.63*s,.02,8*s,Color("26876f"))
		b.box(q+Vector2.DOWN*2.93*s,h+15*s,1.66*s,.65*s,2.99*s,gold)


func castle_gates(p):
	var a=0.
	var u=dir(a)
	var v=Vector2(-u.y,u.x)
	for d in [-1,1]:
		var q=p+u*d*9.8+v*16.7
		b.box(q,8,3.05,1.13,8.4,blue,a)
		b.box(q,15.67,3.9,1.36,.64,gold,a)
		b.box(q+v*.65,9,.4,.2,5.3,gold,a)
		b.box(q+v*.65,12.5,2.,.2,.54,gold,a)
		var z=p+u*d*6.+v*24
		b.cone(z,1,1.,.7,6.,umber,6)
		b.cone(z,7,1.33,.24,2.4,gold,6)


func balloon(p,y0,s,roof):
	var loops=[]
	for k in 6:
		var lp=PackedVector3Array()
		var rad=[2.,5.3,7.1,6.3,3.7,.8][k]*s
		for i in 12:lp.append(to3(p+dir(i*PI/6)*rad,y0+s*[0.,4.,9.,13.5,16.,17.][k]))
		if k>0:
			var sub=[]
			for i in 12:sub.append(roof if i%3==1 else chalk if i%3==0 else gold)
			b.join_rings(loops[-1],lp,sub)
		loops.append(lp)
	b.cone(p,y0-s*9.,2.14*s,2.47*s,s*2.8,oak)
	b.cone(p,y0-s*6.3,2.47*s,2.73*s,s*.7,gold)
	b.cone(p,y0+16*s,1.56*s,.5*s,s*2.34,copper)
	for d in [-1,1]:
		beam(to3(p+Vector2(d*4.2,0)*s,y0+3*s),to3(p+Vector2(d*2,0)*s,y0-7*s),.19*s,umber)
