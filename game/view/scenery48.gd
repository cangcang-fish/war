extends RefCounted
const Flex=preload("landscape_mesh.gd").Flex
var b=preload("landscape_mesh.gd").new()
# Figure 48. Static meshes and the effect batch have independent lifetimes.
# T is the owning landscape. Only read its height field during map construction.
var T
const Stalls=preload("spell_stalls.gd")
var prop_layer
var glints
var effects=[]
var outcrops=[]
var clock_mat
var enabled=true
var close=true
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

func y(p): return T._ground_y(p)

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

func tree(p,h,c):
	var first=b.vertices.size()
	var v=y(p)
	b.cone(p,v-1,h*.057,h*.028,h*.77,oak,6)
	crown(p,v+h*.68,h*.36,h*.45,c)
	for i in 3:
		var q=p+dir(i*2.1)*h*.235
		crown(q,v+h*(.44+.2*r()),h*.247,h*.277,c.darkened(.15*r()))
	b.flex(first,p,h,Flex.TREE,v)

func flag(p,h,col,s=1.):
	var pole=b.vertices.size()
	b.cone(p,h,.30*s,.21*s,11*s,umber,6)
	b.cone(p,h+11*s,.75*s,0,1.6*s,gold,6)
	b.flex(pole,p,1.,Flex.FIXED)
	var first=b.vertices.size()
	for i in 6:
		var o=p+Vector2(i*s,sin(i)*s*.53)
		var a=h+6*s+.45*s*sin(i*.92)
		b.box(o,a,1.15*s,.46*s,(4.4-.74*maxi(0,i-3))*s,col.lightened(.24) if i!=1 else gold)
	b.flex(first,p,5.6*s,Flex.FLAG)

func house(p,s,a,tile,white=true,base=null):
	var h=y(p)+.2 if base==null else base
	var u=dir(a)*s
	var v=Vector2(-u.y,u.x)
	var plaster=chalk if white else Color("c8955d")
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
		var h=y(p)
		b.box(p,h-.64,.6*sz,.6*sz,3.0*sz,oak)
		var q=to3(p,h)
		if i:
			for level in [.78,1.83]:beam(z+Vector3.UP*level*sz,q+Vector3.UP*level*sz,.2*sz,Color("ab7945"))
		z=q

func mill(p,s):
	var first=b.vertices.size()
	var h=y(p)
	b.cone(p,h-2,5.34*s,3.85*s,14*s+2,chalk,10)
	b.cone(p,h+10*s,5.07*s,5.07*s,1.2*s,umber,10)
	b.cone(p,h+13*s,5.47*s,1.44*s,6*s,copper,10)
	b.cone(p,h+19*s,1.47*s,.25*s,2*s,gold,8)
	b.box(p+Vector2.DOWN*4.64*s,h,2.5*s,1.08*s,4.6*s,umber)
	# The rotating sails have a fixed axle in their own mesh.
	b.flex(first,p,1.,Flex.FIXED)
	var back=start_move()
	for i in 4:
		var a=.57+i*PI/2
		var v=Vector3(cos(a),sin(a),0)*s
		var u=Vector3(-v.y,v.x,0)
		var k=to3(p+Vector2.DOWN*6*s,h+12.4*s)
		beam(k,k+v*12,.30*s,umber)
		beam(k+v*3+u*2.76,k+v*11.85+u*2.76,.17*s,oak)
		for j in 5:
			var q=k+v*(3+j*1.8)
			beam(q,q+u*2.8,.11*s,umber)
			b.quad(q,q+u*2.58,q+u*2.58+v*1.69,q+v*1.69,Color("fff8e6"))
	b.box(p+Vector2.DOWN*6.24*s,h+11.5*s,1.98*s,1.7*s,1.95*s,wheat,.42)

	end_move(back,to3(p+Vector2.DOWN*s*6.,h+12.4*s),"mill",s)

# Optional contour for the plots on the hex map. Keep the stock farm,
# fence and beam constructors available to all other scenery.
func farm(p,w,h,a,style=0,curve=null):
	var u=dir(a)
	var v=Vector2(-u.y,u.x)
	var col=[Color("f2ae39"),Color("e3ac4c"),Color("8bac4b")][style]
	var n=ceili(h/1.22)
	var ends=[]
	for j in n:
		var q=p+v*(float(j)/n-.5)*h
		var start=q-u*w*.5
		var span=w
		if curve!=null:
			var row=(j+.5)/n
			var taper=absf(2.*row-1.)
			span*=1.-.42*taper*taper-.08*sin(j*3.31+a)
			start=q+u*(w*curve*(.16*sin(PI*row)+.22*(row-.5))-span*.5)
			ends.append(start)
		var stops=ceili(w/2.8)
		for z in stops:
			var x=start+u*span*z/stops
			var d=start+u*span*(z+1)/stops
			var off=v*h/n
			var t=to3(x,y(x)+.41)
			var e=to3(d,y(d)+.41)
			var f=to3(d+off,y(d+off)+.41)
			var l=to3(x+off,y(x+off)+.41)
			b.quad(t,e,f,l,col.darkened(.21))
			var first=b.vertices.size()
			var m=Vector3.UP*(.36+r()*.4)
			var hi=col.lightened(r()*.24)
			b.quad(t,t.lerp(e,1.),e.lerp(f,.61)+m,t.lerp(l,.61)+m,hi)
			b.quad(t.lerp(l,.61)+m,e.lerp(f,.61)+m,f,l,hi.darkened(.03))
			if r()<.5:b.cone(x,y(x)+.52,.38,.18,.91,col.lightened(.13),4)
			b.flex(first,x,1.02,Flex.WHEAT,t.y)
	if curve!=null:
		var front=ends[-1]+v*h/n
		fence(front,front+u*w*.58,.79)
		if style==0: fence(ends[0],ends[n>>1],.78)
		return
	fence(p-u*w*.51+v*.535*h,p+u*w*.51+v*.535*h,.8)
	if style==0:fence(p-u*w*.52-v*.5*h,p-u*w*.52+v*.52*h,.83)

func cart(p,a):
	var u=dir(a)
	var v=Vector2(-u.y,u.x)
	var h=y(p)+.57
	b.box(p,h+1,5.5,3,1.26,oak,a)
	b.box(p,h+2.26,4.88,2.98,1.72,chalk,a)
	b.box(p,h+3.89,4.77,2.33,.89,chalk,a)
	for d in [-1,1]:
		b.box(p+u*d*1.69,h+2.18,.28,3.11,1.87,wheat,a)
		b.box(p+u*d*1.69,h+3.89,.28,2.46,.95,wheat,a)
		for j in [-1,1]:
			var q=p+u*d*1.8+v*j*1.63
			b.box(q,h,.98,.6,2.42,umber,a)
			b.box(q,h+.46,2.27,.6,1.49,umber,a)
			b.box(q,h+.84,.69,.8,.7,wheat,a)
	b.box(p+u*4.63,h+1.55,3.14,1.44,1.48,Color("763d1f"),a)
	b.box(p+u*5.8,h+2.52,1.04,1.2,1.69,oak,a)
	for i in [-1,1]:
		for j in [-1,1]:b.box(p+u*(4.6+i*1.12)+v*.47*j,h,.51,.43,1.7,umber,a)

func boat(p,a,s):
	var u=dir(a)*s
	var v=Vector2(-u.y,u.x)
	var deck=PackedVector3Array()
	var hull=PackedVector3Array()
	for pair in [[-10,3.5],[-7,4.1],[5,4.1],[12,0],[5,-4.1],[-7,-4.1],[-10,-3.5]]:
		var t=u*pair[0]+v*pair[1]
		deck.append(to3(p+t,-12+3.8*s))
		hull.append(to3(p+t*.8,-13.2))
	b.join_rings(hull,deck,oak)
	b.cap(deck,Color("c19662"))
	b.cone(p,-12,.57*s,.36*s,22*s,umber,6)
	flag(p,-12+20*s,blue,.67*s)
	var l=p+u*1.14
	for j in 5:
		var q=l+v*(j-2.)*1.8
		var a1=to3(q,-12+7*s)
		var a2=to3(q+v*1.85,-12+7*s)
		var a3=a2+Vector3.UP*12*s
		var a4=a1+Vector3.UP*12*s
		var bend=Vector3(u.x,0,u.y)*3.5
		for pt in [[a1,a2,a2.lerp(a3,.45)+bend,a1.lerp(a4,.45)+bend],[a1.lerp(a4,.45)+bend,a2.lerp(a3,.45)+bend,a3,a4]]:
			b.quad(pt[0],pt[1],pt[2],pt[3],chalk if j!=2 else Color("6293ac"))
			b.quad(pt[3],pt[2],pt[1],pt[0],chalk if j!=2 else Color("6293ac"))
	for d in [-1,1]:
		beam(to3(p+v*3.6*d,-11.6),to3(p+v*5.48*d-u*12,-11.6),.28,Color("acd7cc"))

var movers=[]

func start_move():
	var temp=b
	b=preload("landscape_mesh.gd").new()
	return temp

func end_move(backup,center,how,a=0.):
	for j in b.vertices.size():
		b.vertices[j]-=center
	var node=T._layer(b,T._land,"Prop")
	node.position=center
	movers.append([node,center,how,a])
	b=backup
	return node

# All glows, sparks, fireflies and vapours share one transparent draw.
const MODES=["glow","smoke","ember","mist","fly","fire","water"]

func fx(p,h,w,d,color,op,tag="glow",vel=0.):
	effects.append([Transform3D(Basis.from_scale(Vector3(w,d,1.)),to3(p,h)),Color(color.r,color.g,color.b,op),Color(MODES.find(tag),vel,r()*TAU,0.)])

func finish_effects():
	if effects.is_empty(): return
	var particles=MultiMesh.new()
	particles.transform_format=MultiMesh.TRANSFORM_3D
	particles.use_colors=true
	particles.use_custom_data=true
	clock_mat=ShaderMaterial.new()
	clock_mat.shader=preload("scenery48_fx.gdshader")
	var quad=QuadMesh.new()
	quad.material=clock_mat
	quad.size=Vector2.ONE
	particles.mesh=quad
	particles.instance_count=effects.size()
	for i in effects.size():
		var item=effects[i]
		particles.set_instance_transform(i,item[0])
		particles.set_instance_color(i,item[1])
		particles.set_instance_custom_data(i,item[2])
	glints=MultiMeshInstance3D.new()
	glints.multimesh=particles
	glints.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glints.extra_cull_margin=65.
	T.add_child(glints)
	effects.clear()

func detail(show_props,near_view):
	enabled=show_props
	close=near_view and enabled
	if prop_layer: prop_layer.visible=enabled
	if glints: glints.visible=close
	for item in movers:
		item[0].visible=enabled

func animate(tm,frame):
	if close and clock_mat: clock_mat.set_shader_parameter("tm",tm)
	for entry in movers:
		var node=entry[0]
		var center=entry[1]
		if not enabled: return
		if not frame.has_point(Vector2(center.x,center.z)): continue
		var a=entry[3]
		var k=tm+center.x*.016
		match entry[2]:
			"mill": node.rotation.z=-tm*.91*a+center.x
			"boat":
				node.position=center+Vector3(cos(a),0,sin(a))*sin(tm*.31)*9.4
				node.rotation.x=.038*sin(k*2.45)
			"cart":node.position=center+Vector3(cos(a),0,sin(a))*sin((tm-3.5)*.64)*5.5
			"bird":
				node.position=center+Vector3(cos(tm*.57+a)*28.,sin(tm*1.7)*1.6,sin(tm*.57+a)*15.)
				node.rotation.y=-tm*.57-a

func wisp(p,h,rad,col):
	fx(p,h,rad,rad,col,.36)
	fx(p,h,rad*.28,rad*.28,col.lightened(.55),.92)

func campfire(p,s=1.,h0=null):
	s*=.63
	var h=y(p) if h0==null else h0
	b.cone(p,h-.77,5*s,4.9*s,.95,Color("564038"),9)
	for i in 7:
		var v=dir(TAU*i/7)
		b.cone(p+v*s*4.3,h-.37,s*1.37,s*1.05,1.5*s,Color("7c6051"),6)
		beam(to3(p+v*3.2*s,h+.47),to3(p+v*.41*s,h+3.37*s),.54*s,umber)
		b.cone(p+v*s*1.46,h+.78*s,s*1.42,.03,s*(4+r()*3),Color("fc4e13"),5)
		fx(p+v*1.75,h+2,.84,1.5,Color("ffba45"),.52,"ember",.39+r()*.31)
	b.cone(p,h+1.8*s,s*1.64,.28,s*7.,Color("ffae22"),6)
	fx(p+Vector2.DOWN*1.67,h+5.2*s,25*s,28*s,Color("ff5216"),.28,"fire")
	fx(p+Vector2.DOWN*2.,h+4*s,s*8,s*12,Color("ffb933"),.54,"fire")
	for j in 4:fx(p,h+7.*s,9*s,8*s,Color("867362"),.154,"smoke",.34+j*.03)

func disk(p,radius,c,seed=0.):
	var n=18
	var pts=[]
	for i in n:
		var q=p+dir(i*TAU/n+seed)*radius*(.84+.25*r())
		pts.append(to3(q,y(q)+.25))
	for j in n:b.triangle(to3(p,y(p)+.27),pts[j],pts[(j+1)%n],c)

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

func tusk(p,s,d):
	var prev=p
	for k in 5:
		var t=(k+1)*.2
		var pt=p+Vector3(d*(11*t-9*t*t),t*12.,sin(PI*t)*.43)*s
		beam(prev,pt,(1.-t*.85)*s,chalk)
		prev=pt

func war_post(p,s):
	var h=y(p)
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
	var h=y(p)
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

func stake(p,q):
	var n=ceili(p.distance_to(q)/2.05)
	for i in n:
		var a=p.lerp(q,i*1./n)
		var h=y(a)
		var ht=4.6+r()*1.8
		b.cone(a,h-1,1.24,1.,ht+1.,oak.darkened(r()*.44),5)
		b.cone(a,h+ht,1.,0.,2.45,wheat,5)
		if i%4==0:b.cone(a,h+ht-.6,1.2,1.2,.64,Color("b23a20"),6)

func ribs(p,s):
	var u=dir(-.41)
	var v=dir(PI/2-.41)
	var bone=Color("dfc599")
	var prev=to3(p,y(p))
	for j in 10:
		var q=p+u*s*(j*3.61-12)+v*sin(j*.56)*s*2.
		var h=y(q)
		var core=to3(q,h+s*(2.1+1.21*sin(.54*j)))
		if j>0:beam(prev,core,(1.36-.063*j)*s,stones)
		prev=core
		b.cone(q,core.y-.87*s,1.77*s,1.43*s,1.67*s,bone,6)
		if j<6:
			for side in [-1,1]:
				var t=core
				for k in (3 if j==3 and side==1 else 2 if j==5 else 6):
					var a=(k+1)/6.
					var w=u*(j*.83-1.7)*a+v*(sin(a*2.78)*side*6.9)
					var pt=core+to3(w,12.9*a)*(1.08-j*.067)*s
					beam(t,pt,(1.03-k*.15)*s,bone.lightened(.12))
					t=pt
	var tip=p+(-u*18.5+v*1.52)*s
	var h=y(tip)
	crown(tip,h+4.44*s,5.63*s,5.49*s,bone)
	b.box(tip+Vector2(-3.,4)*s,h+.8*s,6.8*s,7.45*s,4.8*s,stones,.5)
	b.box(tip+Vector2(-4.3,6.1)*s,h+1.92*s,5.2*s,3.24*s,3.4*s,bone,.5)
	for d in [-1,1]:
		b.box(tip+Vector2(d*2.36-1.,3.45)*s,h+4.35*s,2.6*s,2.26*s,2.66*s,Color("51372d"),.4)
		b.box(tip+Vector2(-4+d*1.3,7.53+d*.67)*s,h+3.7*s,1.31*s,1.46*s,1.55*s,umber,.5)
		tusk(to3(tip+Vector2(d*3.7,-.55)*s,h+5*s),.68*s,d)
		for z in 3:
			b.cone(tip+Vector2(d*2.71-3.,4.17+z*1.22)*s,h,.22*s,.66*s,2.7*s,chalk,5)

func worldtree(p,s,pink=false):
	s*=.74
	var h=y(p)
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
			wisp(pt,tall-10*s,4.8*s,Color("ffc754"))
	crown(p,h+34*s,13.*s,9.6*s,leaves[2])
	b.cone(p,h+12*s,8.56*s,9.71*s,1.8*s,stones,10)
	b.cone(p,h+14*s,9.71*s,9.71*s,.67*s,gold,10)
	for i in range(1,4):
		var q=p+dir(i*1.7)*s*7.67
		b.cone(q,h+14*s,3.37*s,3.14*s,5*s,chalk)
		b.cone(q,h+19*s,4.63*s,.02,8*s,Color("26876f"))
		b.box(q+Vector2.DOWN*2.93*s,h+15*s,1.66*s,.65*s,2.99*s,gold)

func pond(p):
	var h=y(p)
	for a in [[21.,.34,"366f69"],[18.7,.48,"55b698"],[17.,.54,"3ec3bc"],[12.,.61,"2295a1"]]:
		b.cone(p,h-1,a[0],a[0],1.+a[1],Color(a[2]),21,.24)
	for i in 20:
		var q=p+dir(i*PI*.10)*19.66
		crown(q,h+.37,1.37+r()*1.56,1.+1.66*r(),pick([Color("33805e"),Color("8aad63")]))
	for i in 9:
		var q=p+dir(i*.86)*(5+r()*11.8)
		b.cone(q,h+.63,1.66,1.64,.33,Color("69984f"),7)
		for j in 4:b.cone(q+dir(j*1.57)*.55,h+1,.5,.11,1.21,Color("ffc7d3"),5)
	for d in [-1,1]:
		var q=p+Vector2(9*d,-6)
		b.cone(q,h,3.5,2.1,3.5,Color("98aa9c"))
		b.cone(q,h+3.5,1.72,1.2,7.,Color("98aa9c"))
		b.cone(q,h+10.5,1.96,.05,3,Color("b4a563"))
	var q=p+Vector2(0,-5)
	for i in 17:
		var a=.65+4.98*i/17
		var v=to3(q,h+12)+Vector3(cos(a),sin(a),0)*7.4
		var w=to3(q,h+12)+Vector3(cos(a+.298),sin(a+.298),0)*7.4
		beam(v,w,1.21*sin((i+.5)*PI/17)+.08,Color("b4a563"))
	b.cone(q,h+.73,2.,1.45,6.,Color("86b399"))
	b.cone(q,h+6.7,1.6,.12,2.,Color("97bfa8"))

func crypt(p,s):
	var h=y(p)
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
	wisp(q+Vector2.DOWN*s,h+6*s,15*s,Color("3ee7ff"))
	b.box(p,h+25*s,1.1*s,1.1*s,6.*s,wall)
	b.box(p,h+28*s,4.5*s,1.1*s,1.39*s,wall)

func cemetery(p,a):
	var u=dir(a)
	var v=dir(a+PI/2)
	for i in 5:
		for j in 3:
			if r()<.22:continue
			var q=p+u*(i-2)*4.7+v*(j-1)*6.14
			var h=y(q)
			var col=pick([Color("b4abb1"),Color("726880"),Color("8c8192")])
			b.box(q,h-.58,3.01,4.94,.98,Color("4c4157"),a)
			b.box(q-v*1.37,h,2.13,1.17,3.64,col,a)
			if (i+j)%2==1:
				b.box(q-v*1.37,h+2.72,1.03,.9,3.3,col,a)
				b.box(q-v*1.37,h+4.44,3.01,.96,.88,col,a)
	for d in [-1,1]:
		for j in 10:
			var q=p+u*(j-4.5)*2.56+v*d*10.
			b.cone(q,y(q)-.41,.26,.16,3.99,Color("2c2938"),5)
			b.cone(q,y(q)+3.52,.59,0,1.42,Color("5d5662"),4)
		beam(to3(p-u*12+v*d*10,y(p)+2),to3(p+u*12+v*d*10,y(p)+2),.23,Color("32283d"))

func deadwood(p,s):
	var first=b.vertices.size()
	var wood=Color("35263e")
	var h=y(p)
	var q=to3(p,h)
	var tip=q+Vector3(1,9,0)*s
	beam(q,tip,s*.96,wood)
	beam(tip,tip+Vector3(-2,6,1)*s,s*.58,wood)
	for i in 5:
		var a=TAU*i/5
		var v=Vector3(cos(a),0,sin(a))
		var u=q+Vector3.UP*s*(6.+i*1.7)
		var w=u+(v*4.86+Vector3.UP*3)*s
		beam(u,w,s*.56,wood)
		beam(w,w+(v*(r()*6.-3.)+Vector3.UP*4)*s,s*.31,wood)
		beam(w,w+(v*3+Vector3.UP*1.33)*s,s*.24,wood)
	b.flex(first,p,19.*s,Flex.TREE,h)

func nest(p,scale):
	for i in 32:
		var a=i*TAU/32
		var q=p+dir(a)*(32.+r()*4.)*scale
		var h=18.+r()*15.*(1.25-sin(a))
		b.cone(q,-14.,7.8,2.31,h,Color("372837"),6)
		b.cone(q,-15.,4.5,.45,h+5.,Color("532c37"),5)
		var q2=q+dir(a)*4
		b.cone(q,1.5,5.,2.,3.5+r()*4.,Color("402839"),5)
		beam(to3(q2,0.),to3(q,6.+r()*3.),.61,Color("ff611d"))
		beam(to3(q2,-10.),to3(q,-13.+h*.74),.36,Color("fa642b"))
		fx(q2,-4.,10.,11.,Color("ff4213"),.66,"fire")
		if i%3==1:
			fx(q2,4.,1.4,2.,Color("ff8a26"),1.33,"ember",.31+r()*.38)
	for i in 9:
		var q=p+Vector2(r()*35.-16.,-19-r()*13.)
		fx(q,4.,19.,15.,Color("ff6321"),.23,"smoke",.24)

func peak(p,size,ht,ice=false):
	T._protect(p,size*.84)
	var cl=[Color("505560"),Color("626465"),Color("747877"),Color("92958c")]
	var base=dir(r()*6.)*.23
	var loops=[]
	var k=9
	var off=r()
	for j in 5:
		var lp=PackedVector3Array()
		for i in k:
			var a=TAU*i/k+off+j*.053
			var u=p+(base*j*.27+dir(a)*[1.07,.89,.56,.34,.19][j]*(.85+r()*.25))*size
			lp.append(to3(u,-6.+(ht+6.)*([0.,.27,.59,.81,.9][j]+r()*.087)))
		if j>0:
			var old=loops[j-1]
			for i in k:
				var z=(i+1)%k
				var color=pick([cl[j-1],cl[j-1].lightened(.08),cl[j-1].darkened(.092)])
				if ice and j==4:color=pick([Color("c4ced4"),Color("dbe6de"),Color("b3c4cf")])
				b.quad(old[i],old[z],lp[z],lp[i],color)
		loops.append(lp)
	b.cap(loops[-1],Color("e3eee6") if ice else Color("93958c"))

func cascades():
	for a in [[26,288,13,16],[38,279,17,23],[54,271,15,26],[65,260,20,39],[55,248,14,27],[78,242,19,46],[91,231,16,32],[101,218,19,43],[115,208,14,25],[130,198,9,17],[144,182,7,11],[96,247,13,23],[109,238,8,12],[115,228,9,15],[43,268,9,13],[50,262,10,14],[55,279,8,15],[120,226,6,8]]:
		peak(Vector2(a[0],a[1]),a[2],a[3],a[3]>=36)
	for a in [[232,226,11,19],[243,213,13,23],[251,202,9,16],[265,218,12,18],[597,685,12,19],[607,697,14,22],[621,709,13,16],[630,720,9,11],[638,730,8,8],[613,77,12,18],[624,85,16,28],[638,97,15,21],[655,101,14,18],[670,89,12,17]]:
		if clear(Vector2(a[0],a[1]),a[2]):peak(Vector2(a[0],a[1]),a[2],a[3])
	for j in 28:
		var p=Vector2(63.+r()*33.,247.+r()*30.)
		if p.distance_to(Vector2(52,258))<14:continue
		var size=2.+r()*5.
		b.cone(p,-1,size,size*.62,4+r()*16.,pick([Color("717979"),Color("53616b"),Color("88938a")]),6)
	for j in 6:
		var t=Vector2(55.,254.+j*1.6)
		b.cone(t,-3.,5.6,4.,28.3,Color("64727b"),6)
	for j in 16:
		var p=Vector2(15.+j*1.9,258.3+sin(j*.42)*3.1)
		b.cone(p,-15,7.1,4.65,15.+r()*.6,Color("667371"),7)
		for d in [-1,1]:
			var q=p+Vector2(.17,d*6.4)
			var ht=r()*3.
			b.cone(q,-15,4.5,2.29,15+ht,Color("677572"),7)
			crown(q,ht+.6,1.32+r()*1.9,1.6,pick([Color("6c983f"),Color("47825a")]))
	for j in [42.,44.,46.]:
		b.cone(Vector2(j,257.),-3.,7.51,5.31,13.33,Color("5a686f"),7)
	var river=[Vector3(65,27.,256),Vector3(52,26.2,256),Vector3(49,25.,256),Vector3(46,11.,257),Vector3(42,10.8,257),Vector3(40,9.,257),Vector3(38,1.7,257),Vector3(34,1.6,257),Vector3(30,1.28,255),Vector3(25,1.,254),Vector3(18,.61,259),Vector3(11,.35,262),Vector3(6,-12.,262)]
	for j in river.size()-1:
		var a=river[j]
		var z=river[j+1]
		var widths=[4.,4.,4.,5.,4.5,4.,5.,5.,4.,3.,3.5,3.5,5.]
		for d in 10:
			var v1=Vector3(0,0,(d-5.)*.2)
			var v2=Vector3(0,0,(d-4.)*.2)
			var c=pick([Color("69d9f3"),Color("a4ecf9"),Color("ddffff")]) if a.y-z.y>2 else pick([Color("209bac"),Color("3cc7d4"),Color("2797b5")])
			if d==0 or d==9:c=Color("aef6f8")
			b.quad(a+v1*widths[j],a+v2*widths[j],z+v2*widths[j+1],z+v1*widths[j+1],c)
	# Downward streaks over the two rock shelves and the final sea drop.
	for j in [3,6,12]:
		var top=river[j-1]
		for k in 6:
			fx(Vector2(top.x,top.z-3.+k*1.22),top.y,.7+r()*.5,4.+r()*2.,Color("cff8ff"),.45,"water",top.y-river[j].y)
		var u=river[j]
		var p=Vector2(u.x,u.z)
		for d in 17:
			var q=p+dir(d*.74)*(1.+r()*3.3)
			crown(q,u.y+.31,.51+r()*1.23,.5+r()*.83,Color("defcfa"))
		for d in 8:fx(p+dir(d)*2,u.y+2,7.,6.,Color("daffff"),.24,"smoke",.45+r()*.22)
	for a in [[43,265],[34,249],[26,264],[38,269],[62,278],[64,274],[69,275],[84,267],[72,284],[102,258],[106,250],[84,212],[91,211],[109,195],[123,183],[127,184],[77,226],[97,266]]:
		var p=Vector2(a[0],a[1])
		if T._shore(p)<3:continue
		for j in 4:
			var q=p+dir(j*2.4)*(r()*4.)
			var h=4.+r()*9.
			b.cone(q,0.,.74,.57,h*.44,umber,6)
			for k in 3:b.cone(q,h*(.22+.19*k),h*(.32-.05*k),.08,h*.61,pick([Color("417559"),Color("45834d"),Color("6a9841")]),6)

# One physical crossing at a time. Keep the deck centered on every original
# road sample and share its edges between adjacent segments, even on bends.
func crossing(deck,kind):
	var previous_row=[]
	var stone=[Color("ae9882"),Color("8c4b2e"),Color("554665"),Color("785442")][kind]
	var edge=[Color("e1cdaa"),Color("592d24"),Color("8774a0"),Color("437046")][kind]
	var tint=[blue,Color("bf3719"),Color("8e47bb"),Color("0b8c76")][kind]
	var n=deck.size()
	for j in n:
		var p=deck[j]
		var v=deck[maxi(0,j-1)].direction_to(deck[mini(j+1,n-1)])
		var u=v.orthogonal()
		var pier=j==1 or j==n-2 or (j%6==0 and j>3 and j<n-3)
		var row=[to3(p-u*6.,.95),to3(p+u*6.,.95),to3(p+u*6.,-1.25),to3(p-u*6.,-1.25)]
		if j>0:
			var color=stone.lightened(.07*(j%2)) if kind in [0,2] else [Color("97633d"),Color("d99b52")][j%2]
			for side in [0,1,3]:
				var next=(side+1)%4
				b.quad(previous_row[side],previous_row[next],row[next],row[side],color)
		if j==0: b.cap(PackedVector3Array(row),stone)
		if j==n-1: b.cap(PackedVector3Array([row[3],row[2],row[1],row[0]]),stone)
		for d in [-1,1]:
			var q=p+u*d*5.9
			if j>0:
				var last=deck[j-1]+deck[maxi(0,j-2)].direction_to(p).orthogonal()*d*5.9
				if kind==0 or kind==2:
					beam(to3(last,1.),to3(q,1.),1.28,stone)
					beam(to3(last,2.57),to3(q,2.57),.74,edge)
				elif kind==3:
					var hi=3.3+5.5*cos(float(j)/float(n-1)*PI)*cos(float(j)/float(n-1)*PI)
					var hh=3.3+5.5*cos(float(j-1)/float(n-1)*PI)*cos(float(j-1)/float(n-1)*PI)
					beam(to3(last,hh),to3(q,hi),.85,edge)
					if j%2==0:
						beam(to3(q,1.),to3(q,hi),.27,stones)
						crown(q,hi,1.73,1.08,Color("76ac4b"))
				else:
					beam(to3(last,2.),to3(q,2.),.68,umber)
					b.cone(q,1.7,1.,.02,3.+(j%2)*1.99,chalk,5)
			if pier:
				b.cone(q,-16,3.,1.69,19.4,stone,7)
				if kind==0:b.cone(q,-15.,3.7,2.7,14.,stone,8)
				b.cone(q,3.,2.18,2.18,1.,edge,7)
				if kind==0:
					b.cone(q,4.,1.99,1.55,5.8,stones)
					b.cone(q,9.8,2.75,.09,5.,slate)
					if j==1 or j==n-2:flag(q,14.,tint,.92)
				if kind==1:
					b.cone(q,4.,1.44,1.,6.,umber)
					tusk(to3(q,8.),.73,d)
					if j==1 or j==n-2:flag(q,10.,tint,.89)
				if kind==2:
					b.cone(q,4.,1.84,.72,6.,Color("362943"),5)
					b.cone(q,10.,1.52,.02,5.,Color("80f4f0"),5)
					wisp(q,11.3,8.,Color("55e4ff"))
				if kind==3:
					b.cone(q,3.,1.41,.6,9.,umber)
					crown(q,11.9,3.5,3.14,Color("358c68"))
					b.cone(q,7.,1.49,.06,2.2,gold)
			if kind==0 and j>0 and j<n-1:
				var v1=sin(PI*float(j)/6.)
				var v0=sin(PI*float(j-1)/6.)
				beam(to3(deck[j-1]+u*d*5.9,-8.+abs(v0)*6.2),to3(q,-8.+abs(v1)*6.2),1.23,edge)
		previous_row=row

func clear(p,radius):
	return T._clearance[T._index(p)]>radius+2. and T._shore(p)>radius+6.

func plot(center,radius,reach=35.):
	for i in 36:
		var p=center+dir(r()*TAU)*R.randf_range(radius,reach)
		if clear(p,radius) and T._clearance[T._index(p-Vector2(0,radius))]>radius*.68:
			T._protect(p,radius)
			return p
	return Vector2.INF

# Scatter in small groups in the free ground near existing road bends. This
# is local landscape culture, never the current ruler of a captured town.
func settlement(p,kind,index):
	var a=r()*.7-.35
	var q
	match kind:
		0:
			if index%3==0: mill(p,.91)
			else:
				house(p,1.07,a,copper)
				fx(p+Vector2(3,-1),y(p)+12.,7.,8.,Color("b5aaa0"),.22,"smoke",.31)
			for i in 3:
				q=plot(p,11.,38.)
				if q!=Vector2.INF: farm(q,16.,12.,a,i)
			for i in 3:
				q=plot(p,7.,32.)
				if q!=Vector2.INF: house(q,.89,a,pick([slate,copper,wheat]))
			q=plot(p,9.,34.)
			if q!=Vector2.INF:
				var prev=start_move()
				cart(q,a)
				end_move(prev,to3(q,y(q)),"cart",a)
		1:
			disk(p,10.,Color("874830"))
			campfire(p,1.15)
			for i in 3:
				q=plot(p,9.,31.)
				if q!=Vector2.INF: yurt(q,.8+r()*.24)
			q=plot(p,9.,33.)
			if q!=Vector2.INF: war_post(q,.84)
			q=plot(p,12.,39.)
			if q!=Vector2.INF: stake(q-dir(a)*10.,q+dir(a)*10.)
			if index%3==0:
				q=plot(p,22.,69.)
				if q!=Vector2.INF: ribs(q,.84)
		2:
			if index%2==0: crypt(p,.78)
			else: cemetery(p,a)
			if index%4==1:
				q=plot(p,7.,29.)
				if q!=Vector2.INF: campfire(q)
			for i in 7:
				q=plot(p,6.,44.)
				if q==Vector2.INF: continue
				deadwood(q,.58+r()*.51)
				if i%3==0:
					q+=Vector2(3.,3.)
					b.cone(q,y(q),1.6,.74,6.,Color("342844"),6)
					b.cone(q,y(q)+6.,1.,.02,3.53,Color("5afff8"),6)
					wisp(q,y(q)+8.,14.,Color("20f5fc"))
				fx(q,y(q)+9.,48.+r()*48.,11.+r()*13,Color("9fb5ed"),.165,"mist")
		3:
			if index%3==0: pond(p)
			else: worldtree(p,.89,index%4==1)
			q=plot(p,8.,33.)
			if q!=Vector2.INF: arch(q,y(q),5.73,8.,chalk,.94)
			for i in 5:
				q=plot(p,6.,42.)
				if q!=Vector2.INF: tree(q,10.+r()*8.,Color("679552"))
			for i in 18:
				q=p+dir(i*2.4)*(8.+r()*26.)
				fx(q,y(q)+5.+r()*13.,1.8,1.8,Color("ddff8b"),1.55,"fly")

func villages(seed_value):
	var counts=[0,0,0,0]
	for id in T._points.size():
		var center=T._points[id]
		var kind=T.biome(center)
		var count=counts[kind]
		if count>=9: continue
		R.seed=seed_value+id*7919
		var size=[13.,11.,16.,23. if count%3==0 else 17.][kind]
		var p=plot(center,size,83.)
		if p==Vector2.INF: continue
		settlement(p,kind,count)
		counts[kind]+=1

func bird(p,phase):
	var hold=start_move()
	var center=to3(p,21.)
	for side in [-1.,1.]:
		var tip=center+Vector3(-1.,1.,3.*side)
		beam(center,tip,.37,chalk)
		beam(tip,tip+Vector3(-2.,-.7,2.*side),.25,chalk)
	end_move(hold,center,"bird",phase)

# Coastal landmarks follow the signed shoreline and stop short of roads,
# bridges, shops and other protected spaces. All dimensions are world units.
func coast():
	if T.layout_id=="L3":
		cascades()
		T._protect(Vector2(37,257),22.)
		return
	var center=Vector2(500,500)
	for side in [-1.,1.]:
		match T.layout_id:
			"S1":
				var mouth=center+Vector2(54.*side,-387.)
				if T._clearance[T._index(mouth)]<20.: continue
				arch(mouth,-14.,13.,27.,Color("8b806b"),4.)
				for dx in [-1.,1.]:
					rock(mouth+Vector2(dx*15.,0.),8.,15.,Color("967c63"))
				T._protect(mouth,18.)
			"M3":
				var wing=center+Vector2(400.*side,-323.)
				for j in 9:
					var p=wing+Vector2(side*(j-4)*12.,4.*j)
					if T._shore(p)<1.: rock(p,7.+r()*6.,7.+r()*24.,Color("7d7e75"))
				for j in 4: bird(wing+dir(j)*9.,j*.34)
			"L2":
				for j in 28:
					var p=center+Vector2(42.*side+sin(j*.38)*23.,(74.+j*10.)*side)
					rock(p,13.,8.+r()*25.,Color("776e74"))
					if j%4==0: fx(p,15.,91.,29.,Color("c6d6ea"),.21,"mist")
			"M2","L1":
				var tidal=Vector2(503.,399.) if T.layout_id=="M2" else center
				if side>0. and T.layout_id=="M2" and T._shore(tidal)<-12. and T._clearance[T._index(tidal)]>22.:
					for i in 15:
						rock(tidal+dir(i*TAU/15.)*17.,4.+r()*2.,-11.+r()*2.,Color("799588"))
					b.cone(tidal,-14.,18.,17.,2.35,Color("4aafad"),15)
					b.cone(tidal,-14.,12.,11.,2.46,Color("309fae"),15)
				for j in 26:
					var p=tidal+Vector2(1.45,1.)*dir(.122*j)*side*(56.+r()*8.)
					if T._shore(p)<0.: rock(p,7.+r()*5.,-10.+r()*9.,Color("7a806a"))
			"M1":
				for j in 56:
					var p=center+dir(j*.112)*(63.+r()*83.)
					if T._clearance[T._index(p)]<9. or absf(T._shore(p))>8.: continue
					b.cone(p,-15.,10.,6.,5.,Color("c0a26a"),8)
					for i in 17:
						b.cone(p+dir(i)*r()*6.,-10.,.63,.1,3.+r()*6.,pick([wheat,Color("75924b")]),4)
			"S2":
				for j in 24:
					var p=center+Vector2(j*9.,-j*13.)*side
					rock(p,16.,13.+r()*23.,Color("b46d43"))
			"S3":
				for j in 24:
					var p=center+Vector2((j-12)*13.,side*(26.+j*j*.05))
					if T._shore(p)<12.: rock(p,14.,11.+r()*16.,Color("d5ceb1"))

func rock(p,radius,ht,color):
	if T._clearance[T._index(p)]<radius+3.: return
	outcrops.append(Vector3(p.x,p.y,radius))
	for i in 4:
		var h=(ht+16.)*.25
		var rad=radius*(1.25-i*.16)
		b.cone(p,-16.+h*i,rad,rad*.81,h+.26,color.lightened(i*.064),8,p.x)
	if ht>2.: b.cone(p,ht+.24,radius*.62,radius*.56,.39,Color("859450"),8,p.x)

func shipping():
	var sails=0
	for j in 220:
		var p=Vector2(500,500)+Vector2(533.,539.)*dir(r()*TAU)
		if T._shore(p)>-28. or T._shore(p)<-71.: continue
		if T._clearance[T._index(p)]<35.: continue
		var a=(p-Vector2(500,500)).angle()+PI*.5
		var hold=start_move()
		boat(p,a,.84)
		end_move(hold,to3(p,-12.),"boat",a)
		T._protect(p,38.)
		sails+=1
		if sails>=4: break

func populate(world):
	var seed_value=int(world.map_snapshot.map_seed)*1000003+4873
	R.seed=seed_value
	for zone in world.parties.size():
		if world.shop_edge(zone):
			var xy=Stalls.COORDS[T.layout_id][zone]
			var p=Vector2(xy[0],xy[1])/Vector2(1.,.65)
			T._protect(p,14.)
	if world.has_lair():
		T._protect(T.atlas.lair,40.)
		nest(T.atlas.lair,.85 if T._sectors==3 else 1.)
	coast()
	for stone in outcrops:
		T._protect(Vector2(stone.x,stone.y),stone.z)
	outcrops.clear()
	T._layer(b,T._land,"CoastalLandmarks")
	villages(seed_value)
	shipping()
	prop_layer=T._layer(b,T._land,"VillageGroups")
	finish_effects()
