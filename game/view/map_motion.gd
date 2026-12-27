extends RefCounted
# Campaign-only effects. All geometry is projected through Continent. The
# marker key scheme is shared with MapInsignia, including -2 for the lair.
const Mark=preload("map_camera_marks.gd")
const Landmark=preload("landmark.gd")
const Art=preload("regalia.gd")
const TINT={"H":"399cff","O":"ff6734","E":"4fffd1","U":"c58bff","C":"ffe894",
	"N01":"63faff","N03":"ff9949","N05":"a8ff8c","N07":"ff7241","N09":"ffdc76","N11":"ff9c36"}
const LIGHT=Color("fff6bb")
var amount={}
var phase=0.
var active=false
var sparks=[]

func _init():
	var rng=RandomNumberGenerator.new()
	rng.seed=650
	for i in 38:
		sparks.append(Vector4((-1 if i%2 else 1)*rng.randf_range(.67,1.07),rng.randf(),rng.randf()*TAU,rng.randf_range(1.3,5.3)))

func reset(n):
	for key in amount: n.terrain.landmark(key).get_child(0).scale=Vector3.ONE
	amount.clear()
	n.terrain.still()
	active=false

func weight(key:int)->float:
	return smoothstep(0.,1.,amount.get(key,0.))

func advance(n,time:float,delta:float):
	active=true
	phase=time*TAU/7.92
	var target=n.hot
	if n.wild_hot!=-1: target=n.DRAGON if n.wild_hot==n.DRAGON else n.points.size()+n.wild_hot
	if target!=-1 and not amount.has(target): amount[target]=0.
	for key in amount.keys():
		amount[key]=move_toward(amount[key],1. if key==target else 0.,delta*4.7)
		# Scale the art inside the root. Never change pick radii, camera bounds,
		# or the base position used by paths and tooltips.
		n.terrain.landmark(key).get_child(0).scale=Vector3.ONE*(1.+.035*weight(key))
		if amount[key]<=0.: amount.erase(key)

static func glow(n,p:Vector2,r:float,col:Color):
	for j in 8:
		n.draw_circle(p,r*(1.-.108*j),Color(col,col.a*(.055+.017*j)),true,-1,true)

static func star(n,p:Vector2,d:float,col:Color):
	glow(n,p,d*2.2,Color(col,col.a*.69))
	n.draw_set_transform(p,0.,Vector2.ONE*d)
	Art.shape(n,[-1,0,-.17,-.14,0,-1.45,.17,-.14,1,0,.17,.14,0,1.45,-.17,.14],col)
	n.draw_set_transform(Vector2.ZERO)

func crown(n,box:Rect2):
	if not active:
		Mark.crown(n,box)
		return
	var s=box.size.x/84.
	box.position.y+=4.6*s*sin(phase*3.)
	glow(n,box.get_center(),(65.+9.*cos(phase*3.))*s,Color("ffbd4855"))
	Mark.crown(n,box)
	star(n,box.get_center()+Vector2(-27,-25)*s,(5.+3.*sin(phase*6.))*s,Color("fffbd5"))

func _motes(n,p:Vector2,r:float,code:String,q:float,col:Color):
	var leaf=code in ["E","N05"]
	var fire=code in ["O","N03","N07","N11"]
	var speed=6. if fire else 2. if leaf else 3.
	for i in sparks.size():
		var a=sparks[i]
		var b=fposmod(a.y+phase*speed/TAU,1.)
		var where=p+Vector2(a.x+.075*sin(a.z+phase*4.),.37-b*1.64)*r
		var h=a.w*clampf(r/110.,.53,1.)
		var alpha=q*.84*sin(PI*b)
		glow(n,where,h*3.2,Color(col,alpha*.7))
		if leaf:
			n.draw_set_transform(where,phase*3.+a.z,Vector2.ONE*h)
			Art.shape(n,[-1,0,.24,-.68,1.4,0,0,.6],Color(Color("a6ff7b" if i%2 else "ffed81"),alpha))
			n.draw_set_transform(Vector2.ZERO)
		elif fire:
			n.draw_line(where,where+Vector2(1.5,-h*1.6),Color(Color("ffe794" if i%2 else "ff723b"),alpha),maxf(1.,h*.62),true)
		elif code=="U":
			n.draw_circle(where,h*.52,Color(1.,.94,1.,alpha),true,-1,true)
		else: star(n,where,h,Color(LIGHT,alpha))

func _wreath(n,p:Vector2,r:float,ink:Color,q:float):
	# Draw only the visible half and shoulders of the ground ring. The rear
	# arc must not cross the windmill or show through a solid castle.
	var ring=r*1.10
	n.draw_set_transform(p,0.,Vector2(1.,n.SLOPE))
	for width in [10.,5.,2.5]:
		n.draw_arc(Vector2.ZERO,ring,-.58,PI+.58,52,Color(ink,q*(.94 if width<3. else .19)),width,true)
	var outer=ring+5.
	for i in 3:
		var a=wrapf(phase*2.+TAU*i/3.,-PI*.5,PI*1.5)
		if a+.75<-.58 or a>PI+.58: continue
		n.draw_arc(Vector2.ZERO,outer,maxf(-.58,a),minf(a+.75,PI+.58),15,Color(LIGHT,q),2.6,true)
	n.draw_set_transform(Vector2.ZERO)
	for i in 3:
		var a=phase*2.+TAU*i/3.
		var alpha=smoothstep(-.55,-.22,sin(a))
		if alpha>0.: star(n,p+Vector2(cos(a),n.SLOPE*sin(a))*outer,5.6,Color(LIGHT,q*alpha))

func _road(n,id:int,q:float):
	if not n.orders[id].legal: return
	var home=n.w.parties[n.w.player].king
	var path=n.road_line(home,id)
	var portion=PackedVector2Array()
	var dist=PackedFloat32Array()
	var length=0.
	for p in path:
		if ((p-n.bases[home])/Vector2(1.,n.SLOPE)).length()<n.radii[home]: continue
		if ((p-n.bases[id])/Vector2(1.,n.SLOPE)).length()<n.radii[id]*1.035: break
		if portion.size()>0: length+=p.distance_to(portion[-1])
		portion.append(p)
		dist.append(length)
	if length<1.: return
	n.draw_polyline(portion,Color(Color("985e22"),q),6.6,true)
	n.draw_polyline(portion,Color(Color("ffe98c"),q),3.6,true)
	for i in 3:
		var t=fposmod(phase*4./TAU+i/3.,1.)*length
		var j=clampi(dist.bsearch(t),1,dist.size()-1)
		var u=inverse_lerp(dist[j-1],dist[j],t)
		star(n,portion[j-1].lerp(portion[j],u),6.4,Color(LIGHT,q))

func _link(n,id:int,q:float):
	var owner=n.w.lair_gate if id==n.DRAGON else id
	if owner<0: return
	var start=n.wild_point(id)
	var end=n.bases[owner]
	var dir=start.direction_to(end)
	var scale=Vector2(dir.x,dir.y/n.SLOPE).length()
	if scale<.001: return
	start+=dir*n.wild_radius(id)/scale
	end-=dir*n.radii[owner]/scale
	var length=(end-start).dot(dir)
	var d=fposmod(phase*10.,16.)-16.
	while d<length:
		if d+9.>0.:
			var a=start+dir*maxf(d,0.)
			var b=start+dir*minf(length,d+9.)
			n.draw_line(a,b,Color(Mark.INK,q*.75),5.,true)
			n.draw_line(a,b,Color(LIGHT,q),2.8,true)
		d+=16.

func draw(n):
	var view=Rect2(Vector2.ZERO,n.size)
	for id in n.bases.size():
		var p=n.bases[id]
		var r=n.radii[id]
		if not view.grow(r).has_point(p): continue
		var code=n.terrain.landmark(id).code
		if code in ["U","O"]:
			var fire=Color("ffa1365c" if code=="O" else "c667ff71")
			glow(n,p+Vector2(.11,-.29)*r,r*(.18+.046*sin(phase*4.)),fire)
	for id in n.sites:
		var p=n.sites[id]
		var r=n.wild_radius(id)
		if not view.grow(r).has_point(p) or n.terrain.habitats[id].code!="N01": continue
		for j in 3:
			var b=fposmod(j/3.+phase*4./TAU,1.)
			n.draw_set_transform(p-Vector2(.067,.01)*r,0.,Vector2(1.,.52+.11*b))
			n.draw_arc(Vector2.ZERO,r*(.26+.26*b),-.35,1.97,24,Color(.87,1.,1.,.7*sin(b*PI)),1.7,true)
		n.draw_set_transform(Vector2.ZERO)
	for key in amount:
		var q=weight(key)
		var wild=key==n.DRAGON or key>=n.points.size()
		var k=key-n.points.size() if key>=n.points.size() else key
		var p=n.wild_point(k) if wild else n.bases[k]
		var r=n.wild_radius(k) if wild else n.radii[k]
		var node=n.terrain.landmark(key)
		var tint=Color(TINT.get(node.code,"ffe894"))
		if wild: _link(n,k,q)
		else: _road(n,k,q)
		glow(n,p-Vector2(0,r*.34),r*1.42,Color(tint,q*.22))
		_wreath(n,p,r,Landmark.EDGES[node.relation],q)
		_motes(n,p,r,node.code,q,tint)
