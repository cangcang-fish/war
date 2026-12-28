extends Node3D
# All lifetimes are measured in board seconds. Particles are overwritten in
# fixed-size rings. Flags keep a bearer id only until the next sample.
const Camp=preload("battle_camp.gd")
const MIST=preload("battle_plume.gdshader")
const CLOTH=preload("standard.gdshader")
const GRADE=preload("dusk_grade.gdshader")
const BANNERS=24
const STEPS=192
const HITS=128
const CHIPS=280
const HOOF=["H2","E2","O5"]
var field
var sun
var camp=Camp.new()
var grade=ShaderMaterial.new()
var plume=ShaderMaterial.new()
var cloth=ShaderMaterial.new()
var standards:MultiMesh
var posts:MultiMesh
var pools=[]
var cursor=[0,0,0]
var used=[0,0,0]
var here=[]
var carried={}
var groups={}
var recent={}
var screen={}
var wake={}
var last=-1
var running=false
var fire

func _pool(mesh,n,custom=true):
	var instance=MultiMeshInstance3D.new()
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.use_custom_data=custom
	mm.mesh=mesh
	mm.instance_count=n
	mm.visible_instance_count=0
	instance.multimesh=mm
	instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The vertex shaders expand the source quads in world space.
	instance.extra_cull_margin=2.
	add_child(instance)
	return mm

func setup(view,light):
	field=view
	sun=light
	hide()
	add_child(camp)
	camp.build()
	var noise=FastNoiseLite.new()
	noise.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency=.052
	noise.fractal_octaves=4
	noise.seed=731
	var cloud=ImageTexture.create_from_image(noise.get_seamless_image(192,192))
	grade.shader=GRADE
	grade.set_shader_parameter("cloud",cloud)
	plume.shader=MIST
	plume.set_shader_parameter("cloud",cloud)
	plume.render_priority=-1
	var quad=QuadMesh.new()
	quad.material=plume
	for n in [STEPS,HITS,CHIPS]: pools.append(_pool(quad,n))
	var flag=QuadMesh.new()
	flag.subdivide_width=9
	flag.subdivide_depth=3
	cloth.shader=CLOTH
	flag.material=cloth
	standards=_pool(flag,BANNERS)
	var post=BoxMesh.new()
	post.size=Vector3(.008,.394,.008)
	var metal=StandardMaterial3D.new()
	metal.albedo_color=Color("bb8d48")
	metal.roughness=.46
	post.material=metal
	posts=_pool(post,BANNERS,false)
	# Low firelight and rising smoke on the camp side of the boundary.
	fire=_pool(quad,camp.beacons.size()*5)
	var lights=_pool(_beacon_mesh(),camp.beacons.size(),false)
	for i in camp.beacons.size():
		var at=camp.beacons[i]
		lights.set_instance_transform(i,Transform3D(Basis(Vector3.RIGHT,-.65),at))
		for j in 5:
			var idx=i*5+j
			var size=.92+.1*sin(idx)
			fire.set_instance_transform(idx,_billboard(at,size,size*1.07))
			fire.set_instance_custom_data(idx,Color(.0,3.9+.39*cos(i),0.,4.))
			fire.set_instance_color(idx,Color("514556",.56))
	fire.visible_instance_count=fire.instance_count
	lights.visible_instance_count=lights.instance_count

func _beacon_mesh():
	var mesh=QuadMesh.new()
	mesh.size=Vector2(.69,.69)
	var m=ShaderMaterial.new()
	m.shader=Shader.new()
	m.shader.code="""shader_type spatial;
	render_mode unshaded,blend_add,depth_draw_never,cull_disabled;
	void fragment(){
		vec2 p=UV-.5;
		float r=length(p);
		float flame=1.-smoothstep(.014,.086,length(vec2(p.x*1.68,p.y)));
		ALBEDO=mix(vec3(1.,.27,.035),vec3(1.,.86,.34),flame);
		ALPHA=.72*pow(max(0.,1.-2.*r),3.)+flame;
	}"""
	mesh.material=m
	return mesh

func _billboard(at,w,h):
	return Transform3D(Basis(Vector3.RIGHT,-.646)*Basis.from_scale(Vector3(w,h,1.)),at)

func stop():
	if not running: return
	running=false
	hide()
	if field.image.material==grade: field.image.material=null
	sun.rotation_degrees=Vector3(-39,-53,0)
	sun.light_energy=1.54
	sun.light_color=Color("ffe1bd")
	field.camera.environment.ambient_light_color=Color("b5c5ed")
	field.camera.environment.ambient_light_energy=.76
	field.scenery._fill.light_energy=.69
	field.scenery._fill.rotation_degrees=Vector3(-20,155,0)
	field.scenery._fill.light_color=Color("ffc685")
	for i in 3:
		pools[i].visible_instance_count=0
		cursor[i]=0
		used[i]=0
	posts.visible_instance_count=0
	standards.visible_instance_count=0
	last=-1
	carried.clear()
	here.clear()
	groups.clear()
	recent.clear()
	screen.clear()
	wake.clear()

func _start():
	running=true
	show()
	sun.rotation_degrees=Vector3(-26,-128,0)
	sun.light_color=Color("ffcd8a")
	sun.light_energy=1.74
	field.camera.environment.ambient_light_color=Color("a6b9ee")
	field.camera.environment.ambient_light_energy=.82
	field.scenery._fill.rotation_degrees=Vector3(-43,27,0)
	field.scenery._fill.light_color=Color("c8ddff")
	field.scenery._fill.light_energy=.79

func _puff(pool,at,w,h,t,duration,drift,kind,tint):
	var mm:MultiMesh=pools[pool]
	var idx=cursor[pool]
	mm.set_instance_transform(idx,_billboard(at,w,h))
	mm.set_instance_color(idx,tint)
	mm.set_instance_custom_data(idx,Color(t,duration,drift,kind))
	cursor[pool]=(idx+1)%mm.instance_count
	used[pool]=mini(used[pool]+1,mm.instance_count)

func _stride(s,t,busy):
	var hoof=s.u.route in HOOF
	if (s.id+last)%(3 if hoof else (9 if busy else 6))!=0: return
	var key=Vector2i((s.pos*3.6).floor())
	if wake.has(key): return
	wake[key]=true
	var kick=sin(s.id*8.23+last)
	var size=(.56 if hoof else .37)*(1.+kick*.22)
	var p=s.pos-s.facing*(.067 if hoof else .045)
	var at=Vector3(p.x,.035,p.y+.042*kick)
	var drift=-s.facing.x*(.24 if hoof else .105)+kick*.064
	_puff(0,at,size,size*.54,t,.72+.13*kick,drift,0.,Color("e6b57d",.47 if hoof else .34))
	if hoof and not busy:
		_puff(2,at,.015,.019,t,.28,drift*.45,3.,Color("956243",.85))

func _burst(p,t,hot,busy,seed_id):
	var d=1.5 if hot else 1.
	for side in [-1,1]:
		var offset=Vector3(side*.041,.02,0)
		_puff(1,p+offset,.45*d,.33*d,t,.55*d,side*.18*d,1.,Color("eab780",.48))
	if hot:
		_puff(1,p,.63,.66,t,1.28,.13,2.,Color("66514b",.64))
	for j in (4 if busy else (13 if hot else 7)):
		var r=sin(j*8.04+seed_id*31.)
		var l=.012+.01*absf(r)
		var at=p+Vector3(.026*r,.012,.078*sin(j*17.3+seed_id))
		var ink=Color("ffb94f" if j%3 else "7e553b",.91)
		_puff(2,at,l,l*(2.3 if j%3 else 1.),t,.26+.11*absf(r),r*d*.235,3.,ink)

func _impacts(sim,fx,t,busy):
	# Merge simultaneous contacts along the front. Only actual strikes
	# generate debris. A later volley may hit the same patch again.
	for i in range(fx.events.size()-1,-1,-1):
		var e=fx.events[i]
		if e.tick<=last: break
		if sim.tick-e.tick>3: break
		var gun=e.route=="H8"
		if not gun and not sim.soldiers[e.actor].melee: continue
		if sim.soldiers[e.target].airborne: continue
		var cell=Vector3i(floori(e.point.x*3.),floori(e.point.y*3.),int(gun))
		if recent.get(cell,-1.)>t: continue
		recent[cell]=t+(.15 if busy else .095)
		_burst(Vector3(e.point.x,.013,e.point.y),e.tick*sim.dt,gun or e.route=="O8",busy,e.actor)
	for shot in sim.shots:
		if shot.fired<=last: continue
		var s=sim.soldiers[shot.a]
		if s.u.route!="H8": continue
		var p=Vector3(shot.start.x,.148,shot.start.y)
		var axis=Vector3(s.facing.x,0,s.facing.y)
		var flight=fx.weapons.flights.get(s.id)
		if flight and flight.tick==shot.fired:
			p=flight.start
			axis=flight.axis
		else: p+=axis*.125
		var cell=Vector3i(floori(p.x*4.),floori(p.z*4.),2)
		if recent.get(cell,-1.)>t: continue
		recent[cell]=t+.1
		for j in 3:
			var tint=Color("e9d2b3" if j==0 else "8c7a70",.67 if j==0 else .63)
			_puff(1,p+axis*(.047*j),.47+j*.08,.41+j*.061,shot.fired*sim.dt,1.29+j*.23,axis.x*(.15+j*.086),2.,tint)
	if last<0 or int(last/20)!=int(sim.tick/20):
		for c in recent.keys():
			if recent[c]<=t: recent.erase(c)

func _bearer(s):
	# One standard follows a real rear-rank member, never an extra fighter.
	if not s.group.has("id") or s.group.get("live",0)<3 or s.u.id.left(1)=="N": return
	var id=s.group.id
	if carried.get(id,-1)==s.id:
		groups[id]=s
		return
	var prev=groups.get(id)
	if prev:
		if carried.get(id,-1)==prev.id: return
		var side=1. if s.team==0 else -1.
		if (s.pos.x-prev.pos.x)*side+(s.pos.y-prev.pos.y)*.36>=0: return
	groups[id]=s

func _ranks(sim):
	here.clear()
	screen.clear()
	carried.clear()
	for id in groups:
		var s=groups[id]
		var cell=Vector2i((s.pos*2.25).floor())
		if screen.has(cell): continue
		screen[cell]=true
		carried[id]=s.id
		var i=here.size()
		here.append(s.id)
		var sign_x=-1. if s.team==0 else 1.
		var crest="HOEU".find(s.u.id.left(1))*.25
		standards.set_instance_custom_data(i,Color(id*3.27,sign_x,crest,1. if s.moving else 0.))
		if here.size()==BANNERS: break
	standards.visible_instance_count=here.size()
	posts.visible_instance_count=here.size()
	groups.clear()

func sync(sim,fx):
	if sim.tick<last: stop()
	if not running: _start()
	if sim.tick!=last:
		var busy=sim.alive.size()>180
		var t=sim.tick*sim.dt
		_impacts(sim,fx,t,busy)
		last=sim.tick
		wake.clear()
		for s in sim.alive:
			if s.hp<=0 or s.airborne: continue
			_bearer(s)
			if s.moving: _stride(s,t,busy)
		_ranks(sim)
		for i in 3: pools[i].visible_instance_count=used[i]
	present(sim,fx.fraction)

func present(sim,fraction):
	if not running: return
	var seconds=(sim.tick+fraction)*sim.dt
	grade.set_shader_parameter("seconds",seconds)
	grade.set_shader_parameter("offset",field.lens.center*.12)
	grade.set_shader_parameter("density",field.lens.distance*.14)
	grade.set_shader_parameter("width_scale",field.image.size.aspect()*.625)
	field.image.material=grade
	plume.set_shader_parameter("seconds",seconds)
	cloth.set_shader_parameter("seconds",seconds)
	for i in here.size():
		var s=sim.soldiers[here[i]]
		var p=field.models.displayed(s) if field.detailed else s.pos
		var base=Vector3(p.x+(-.041 if s.team==0 else .041),.0,p.y-.043)
		if s.moving: base.y+=.009*sin(seconds*16.+s.id)
		standards.set_instance_transform(i,Transform3D(Basis.IDENTITY,base))
		posts.set_instance_transform(i,Transform3D(Basis.IDENTITY,base+Vector3.UP*.196))
