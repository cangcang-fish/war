extends Node3D
# All lifetimes are measured in board seconds. Particles are overwritten in
# fixed-size rings. The field host owns the soldiers carrying the flags.
const Camp=preload("battle_camp.gd")
const MIST=preload("battle_plume.gdshader")
var host=preload("field_host.gd").new()
const GRADE=preload("dusk_grade.gdshader")
const STEPS=192
const HITS=128
var scatter=preload("impact_scatter.gd").new()
const QUIET_STRIDES=["H2","E2","O5"]
var field
var sun
var camp=Camp.new()
var shell=preload("siege_fx.gd").new()
var grade=ShaderMaterial.new()
var plume=ShaderMaterial.new()
var pools=[]
var cursor=[0,0]
var used=[0,0]
var recent={}
var wake={}
var last=-1
var running=false
var staged=false
var fire
var lights
var warmth=ShaderMaterial.new()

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
	add_child(scatter)
	scatter.setup(view)
	add_child(shell)
	add_child(camp)
	camp.build()
	var noise=FastNoiseLite.new()
	noise.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency=.052
	noise.fractal_octaves=4
	noise.seed=731
	var cloud=ImageTexture.create_from_image(noise.get_seamless_image(192,192))
	grade.shader=GRADE
	grade.set_shader_parameter("horizon",Color("bc9175"))
	grade.set_shader_parameter("cloud",cloud)
	plume.shader=MIST
	plume.set_shader_parameter("cloud",cloud)
	plume.render_priority=-1
	var quad=QuadMesh.new()
	quad.material=plume
	for n in [STEPS,HITS]: pools.append(_pool(quad,n))
	field.scenery.add_child(host)
	host.build(field)
	# Low firelight and rising smoke on the camp side of the boundary.
	fire=_pool(quad,host.beacons.size()*5)
	lights=_pool(_beacon_mesh(),host.beacons.size(),false)
	_place_beacons()

func set_arena(wide:bool):
	host.set_arena(wide)
	_place_beacons()

func _place_beacons():
	for i in host.beacons.size():
		var at=host.beacons[i]
		lights.set_instance_transform(i,Transform3D(Basis(Vector3.RIGHT,-.65),at))
		for j in 5:
			var idx=i*5+j
			var size=.92+.1*sin(idx)
			fire.set_instance_transform(idx,_billboard(at,size,size*1.07))
			fire.set_instance_custom_data(idx,Color(.0,3.9+.39*cos(i),0.,4.))
			fire.set_instance_color(idx,Color("514556",.56))
	var burning=host.beacons.size() if host.walls else 0
	fire.visible_instance_count=burning*5
	lights.visible_instance_count=burning

func _beacon_mesh():
	var mesh=QuadMesh.new()
	mesh.size=Vector2(.69,.69)
	warmth.shader=Shader.new()
	warmth.shader.code="""shader_type spatial;
	render_mode unshaded,blend_add,depth_draw_never,cull_disabled;
	uniform float seconds;
	varying float phase;
	void vertex(){ phase=float(INSTANCE_ID)*3.8+seconds*10.5; }
	void fragment(){
		vec2 p=UV-.5;
		float beat=sin(phase)+.44*sin(phase*2.7);
		float height=clamp(-p.y*6.,0.,1.);
		float r=length(p);
		p.x+=.03*height*sin(phase+height*4.);
		float radius=length(vec2(p.x*(1.5+height), (p.y+.036)*(.69-.094*beat)));
		float flame=1.-smoothstep(.022,.093,radius);
		ALBEDO=mix(vec3(1.,.27,.035),vec3(1.,.88,.39),flame);
		ALPHA=(.71+.11*beat)*pow(max(0.,1.-2.*r),3.)+flame;
	}"""
	mesh.material=warmth
	return mesh

func _billboard(at,w,h):
	return Transform3D(Basis(Vector3.RIGHT,-.646)*Basis.from_scale(Vector3(w,h,1.)),at)

func stop():
	if not running and not staged: return
	staged=false
	if field.landscape.mage.visible: field.landscape.mage.rest()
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
	for i in pools.size():
		pools[i].visible_instance_count=0
		cursor[i]=0
		used[i]=0
	scatter.clear()
	host.reset()
	last=-1
	recent.clear()
	wake.clear()

func prepare():
	staged=true
	_light_field()
	ambient(field.muster.clock,Vector2(4.72,3.),15.82)
	if field.landscape.mage.visible: field.landscape.mage.rest()

func _start():
	running=true
	staged=false
	host.clear_standards()
	_light_field()

func _light_field():
	show()
	sun.rotation_degrees=Vector3(-26,-128,0)
	sun.light_color=field.landscape.sky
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

func _stride(sim,s,t,busy):
	# Galloping units used to stack several long-lived clouds per rider.
	# Their charge reads through the lance and the actual contact burst.
	if s.u.route in QUIET_STRIDES or (s.id+last)%(12 if busy else 9)!=0: return
	if s.melee and s.target>=0:
		var target=sim.soldiers[s.target]
		var contact=s.reach+.55
		if s.pos.distance_squared_to(target.pos)<contact*contact: return
	var foot=s.pos
	if s.group.has("gate_tick"):
		foot=field.models.displayed(s)
		if foot.x<0. or foot.x>sim.arena_width: return
	var key=Vector2i((foot*3.6).floor())
	if wake.has(key): return
	wake[key]=true
	var kick=sin(s.id*8.23+last)
	var size=.26*(1.+kick*.22)
	var p=foot-s.facing*.045
	var at=Vector3(p.x,.035,p.y+.042*kick)
	var drift=-s.facing.x*.075+kick*.04
	_puff(0,at,size,size*.42,t,.36+.06*kick,drift,0.,Color("e6b57d",.20))

func _burst(p,t,hot):
	var d=1.5 if hot else 1.
	for side in [-1,1]:
		var offset=Vector3(side*.041,.02,0)
		_puff(1,p+offset,.34*d,.23*d,t,.37*d,side*.18*d,1.,Color("eab780",.26))
	if hot:
		_puff(1,p,.63,.66,t,1.28,.13,2.,Color("66514b",.64))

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
		_burst(Vector3(e.point.x,.013,e.point.y),e.tick*sim.dt,gun or e.route=="O8")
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

func sync(sim,fx):
	if sim.tick<last: stop()
	if not running: _start()
	if sim.tick!=last:
		var busy=sim.alive.size()>180
		var t=sim.tick*sim.dt
		var shot=sim.site.shot
		if not shot.is_empty():
			if last<shot.start and sim.tick>=shot.start:
				field.landscape.aim(shot.point)
				_burst(field.landscape.nozzle,shot.start*sim.dt,true)
			if last<shot.due and sim.tick>=shot.due:
				_burst(Vector3(shot.point.x,.06,shot.point.y),shot.due*sim.dt,true)
		_impacts(sim,fx,t,busy)
		scatter.collect(sim,fx,last,busy)
		last=sim.tick
		wake.clear()
		for s in sim.alive:
			if s.hp<=0 or s.airborne: continue
			if s.moving: _stride(sim,s,t,busy)
		for i in pools.size(): pools[i].visible_instance_count=used[i]
	present(sim,fx.fraction)

func present(sim,fraction):
	if not running: return
	var seconds=(sim.tick+fraction)*sim.dt
	scatter.present(seconds,field.lens.distance)
	scatter.ribbons.present(sim,field.battle_fx,seconds)
	ambient(seconds+field.muster.clock,field.lens.center,field.lens.distance,seconds)
	if field.landscape.mage.visible: field.landscape.mage.present(sim.site,seconds,sim.dt,true)
	shell.present(field.landscape,sim.site,seconds,sim.dt)
	host.present(sim,seconds+field.muster.clock)

func ambient(time:float,center:Vector2,distance:float,particles:float=0.):
	grade.set_shader_parameter("seconds",time)
	grade.set_shader_parameter("offset",center*.12)
	grade.set_shader_parameter("density",distance*.14)
	grade.set_shader_parameter("width_scale",field.image.size.aspect()*.625)
	field.image.material=grade
	# Combat plumes are born on the simulation clock. Torchlight and wind
	# keep their phase across the signal, without advancing hit particles.
	plume.set_shader_parameter("seconds",particles)
	warmth.set_shader_parameter("seconds",time)
	if field.landscape.gate.visible: field.landscape.gate.present(time)
	if staged:
		for mat in host.timers: mat.set_shader_parameter("seconds",time)
