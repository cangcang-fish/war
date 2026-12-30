extends RefCounted

# A shared bank of small, oriented shader quads. Reserve a portion for
# either flank; only the locked leader or a recorded hit can own a patch.
const Surface=preload("skill_energy.gdshader")
const Style=preload("strike_style.gd")
const LIMIT=24
const SWEEP=0
const POINT=1
const EARTH=2
const BLAST=3
const ICE=4
const VEIL=5
const STORM=6
const RAIN=7
var patches=[]
var counts=[0,0,0]
var cells={}
var used=0
var previous=0
var screen:Rect2

func setup(hud,noise):
	for i in LIMIT:
		var patch=ColorRect.new()
		patch.mouse_filter=Control.MOUSE_FILTER_IGNORE
		patch.show_behind_parent=true
		patch.material=ShaderMaterial.new()
		patch.material.shader=Surface
		patch.material.set_shader_parameter("turbulence",noise)
		patch.hide()
		hud.add_child(patch)
		patches.append(patch)

func begin(hud):
	screen=Rect2(hud.field.image.global_position-hud.global_position,hud.field.image.size)
	previous=used
	counts.fill(0)
	cells.clear()
	used=0

func finish():
	for i in range(used,previous): patches[i].hide()

func _put(family:int,at:Vector2,size:Vector2,angle:float,c:Color,phase:float,seed:int,power:float):
	if phase<0. or phase>=1. or used>=LIMIT: return
	var radius=.5*size.length()
	if not screen.grow(radius).has_point(at): return
	var band=clampi(floori(3.*(at.x-screen.position.x)/maxf(1.,screen.size.x)),0,2)
	if counts[band]>=11: return
	var cell=Vector2i(floori(at.x/86.),floori(at.y/75.))
	var n=cells.get(cell,0)
	if n>=4: return
	counts[band]+=1
	cells[cell]=n+1
	var patch=patches[used]
	used+=1
	patch.size=size
	patch.pivot_offset=size*.5
	patch.position=at-patch.pivot_offset
	patch.rotation=angle
	var mat=patch.material
	mat.set_shader_parameter("family",family)
	mat.set_shader_parameter("phase",phase)
	mat.set_shader_parameter("ink",c)
	mat.set_shader_parameter("salt",float(seed%247)*.413)
	mat.set_shader_parameter("power",power/(1.+.62*n))
	patch.show()

func _strip(family:int,a:Vector2,b:Vector2,width:float,tint:Color,t:float,seed:int,power:float):
	var delta=b-a
	if delta.length_squared()<4.: return
	_put(family,(a+b)*.5,Vector2(delta.length()*1.16,width),delta.angle(),tint,t,seed,power)

func emit(layer,b,e,age:float):
	if used>=LIMIT or age<0. or age>.84: return
	var s=b.soldiers[e.leader]
	var route=s.u.route
	if route=="N11": return
	var tier=Style.tier(s.u)
	var elite=tier>=4
	var k=layer._scale(e.source)*s.u.active.visual
	var spatial=layer.canvas.field.atmosphere.running
	var cut=spatial and Style.spatial_swing(s.u)
	var power=.57 if elite else .46
	var c=Style.STYLES[route][3]
	var seed=e.tick+e.leader
	var h=layer._height(s,e.altitude)
	var src=layer._project(e.source,h)
	var dir=src.direction_to(layer._project(e.source+e.axis,h))
	var target=layer._project(e.point,.09)
	var count=e.positions.size()
	var first=target
	if count:
		first=layer._project(e.positions[0],layer._height(b.soldiers[e.ids[0]],e.heights[0]))
	var t=age/(.52 if elite else .42)
	# One recognisable stroke, with an extra material on the strongest blows.
	if route in ["O8","OK","E5"]:
		var length=maxf(.24,(e.point-e.source).dot(e.axis))
		for point in e.positions: length=maxf(length,(point-e.source).dot(e.axis))
		var foot=layer._project(e.source,.025)
		var end=layer._project(e.source+e.axis*length,.025)
		_strip(EARTH,foot-dir*7.*k,end+dir*13.*k,48.*k,c,t,seed,power)
		if route!="E5" and not cut:
			_put(SWEEP,src+dir*k*8.+Vector2.UP*9.*k,Vector2(69.,87.)*k,dir.angle(),c,t*1.26,seed,power)
	elif cut:
		return
	elif e.shape=="冲":
		var start=layer._project(e.start,h)
		_strip(POINT,start-dir*12.*k,src+dir*19.*k,48.*k,c,t*1.35,seed,power)
		if elite: _put(SWEEP,src,Vector2(44.,69.)*k,dir.angle(),c,t*1.3,seed,power*.82)
	elif e.shape=="线":
		var length=maxf(.17,(e.point-e.source).dot(e.axis))
		for point in e.positions: length=maxf(length,(point-e.source).dot(e.axis))
		_strip(POINT,src,layer._project(e.source+e.axis*length,.10),43.*k,c,t*1.35,seed,power*.84)
	elif e.shape in ["环","扇"]:
		var reach=clampf(src.distance_to(first),15.*k,37.*k)
		var at=src+dir*(reach*.42)
		_put(SWEEP,at,Vector2(reach*2.55,73.*k),dir.angle(),c,t*1.24,seed,power)
		if e.shape=="环":
			_put(SWEEP,src-dir*8.*k,Vector2(57.,76.)*k,dir.angle()+PI,c,t*1.21,seed+4,power)
		if route in ["O2","H6","O6"]: _put(BLAST,first,Vector2(64.,69.)*k,0.,c,t,seed,power*.68)
	elif route in ["H8","HA","N08","O7"]:
		_put(BLAST,target-Vector2.DOWN*11.*k,Vector2(96.,104.)*k,0.,c,t,seed,power*1.22)
	if count==0: return
	if route in ["U2","N05","N06"] and not spatial:
		_put(ICE,first-Vector2.DOWN*8.*k,Vector2(86.,87.)*k,0.,c,t,seed,power)
	var last=src
	for i in mini(count,5 if elite else 3):
		var p=layer._project(e.positions[i],layer._height(b.soldiers[e.ids[i]],e.heights[i]))
		var elapsed=age-layer.hit_delay(route,e.shape,i)
		if elapsed<0.: break
		var u=elapsed/(.43 if elite else .36)
		if not spatial and (e.shape=="链" or route=="N10"):
			if route=="N10": last=p+Vector2.UP*56.*k
			_strip(STORM,last,p,clampf(last.distance_to(p)*.48,17.,44.)*k,c,u,seed+i,power*.87)
		if route in ["U1","U4","U5","U6","U8","UA","UK","OK","EA"]:
			_put(VEIL,p-Vector2.DOWN*5.*k,Vector2(44.,58.)*k,0.,c,u*.82,seed+i,power)
		elif route in ["H5","E1","E6","E9","N03","N06","EK"]:
			var d=Vector2(dir.x*.32,1.).normalized()
			var height=(69.+11.*sin(i*2.4+seed))*k
			_put(RAIN,p-d*height*.31,Vector2(27.*k,height),d.angle()-PI*.5,c,u,seed+i,power*1.13)
		last=p
