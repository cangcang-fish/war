extends Node3D
# One pool per rig. Skeleton state never crosses unit ids.
const MAX_IDLE=144
const PER_CODE=18
const Walk=preload("walk_cycle.gd")
var walkers:Array[Walk]=[]
var alpha=0.
var pose_interval=1./60.
var available={}
var used={}
var templates={}
var manifest={}
var idle_count=0
var created=0
var missing={}
var tints=[]
const BeastRig=preload('beast_rig.gd')
const RoyalGuard=preload('royal_guard.gd')

func _ready():
	var shader=Shader.new()
	shader.code="""shader_type spatial;
	render_mode unshaded,depth_draw_never;
	uniform vec4 ink : source_color;
	void fragment(){
		float edge=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),2.);
		ALBEDO=ink.rgb;
		ALPHA=ink.a+edge*.46;
	}"""
	for ink in [Color("1ec9ff18"),Color("ff43221a"),Color("ffdc583e"),Color("09122796")]:
		var m=ShaderMaterial.new()
		m.shader=shader
		m.set_shader_parameter("ink",ink)
		tints.append(m)
	manifest=JSON.parse_string(FileAccess.get_file_as_string("res://data/models.json"))
	var additions=JSON.parse_string(FileAccess.get_file_as_string("res://data/neutrals.json"))
	for u in additions.units:
		if manifest.has(u.id): continue
		var span=[0,0,.18,.20,.235,.57][int(u.tier)]
		manifest[u.id]={name=u.name,source="procedural",height=0.7,scale=span,yaw=90.0,
			hit=.375,seconds={Move=.84,Attack=1.0,Death=.84}}
	RoyalGuard.add_manifest(manifest)

func clear():
	walkers.clear()
	alpha=0.
	for id in used.keys(): release(id)

func release(id):
	tint(id,-1)
	var item=used[id]
	item.walk=null
	used.erase(id)
	var cache=available[item.code]
	if idle_count>=MAX_IDLE or cache.size()>=PER_CODE:
		item.node.hide()
		item.node.queue_free()
		return
	item.player.stop()
	item.node.hide()
	cache.append(item)
	idle_count+=1

func prepare(code):
	if templates.has(code): return true
	if not manifest.has(code) or missing.has(code): return false
	if manifest[code].get("source")=="royal_guard":
		var king=RoyalGuard.create(code,manifest[code])
		if king==null:
			missing[code]=true
			return false
		templates[code]=king
		available[code]=[]
		return true
	if manifest[code].get("source")=="procedural":
		var beast=BeastRig.new().create(code,manifest[code])
		if beast==null: return false
		templates[code]=beast
		available[code]=[]
		return true
	var path="res://models/"+code+".glb"
	if not ResourceLoader.exists(path):
		missing[code]=true
		return false
	var scene=load(path)
	if not scene is PackedScene:
		missing[code]=true
		return false
	templates[code]=scene
	available[code]=[]
	return true

func borrow(code):
	if not prepare(code): return null
	if not available[code].is_empty():
		idle_count-=1
		return available[code].pop_back()
	var model=templates[code].instantiate()
	var player=model.find_child("AnimationPlayer",true,false)
	if not player or not player.has_animation("Move") or not player.has_animation("Death") or not player.has_animation("Attack"):
		model.free()
		templates.erase(code)
		missing[code]=true
		return null
	add_child(model)
	created+=1
	var meshes=model.find_children("*","MeshInstance3D",true,false)
	for mesh in meshes:
		for i in mesh.mesh.get_surface_count():
			var material=mesh.get_active_material(i)
			if material is BaseMaterial3D:
				material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_NEAREST
	player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	return {node=model,player=player,code=code,meta=manifest[code],meshes=meshes,tone=-1,walk=null}

func tint(id,index):
	var item=used.get(id)
	if not item or item.tone==index: return
	for mesh in item.meshes: mesh.material_overlay=tints[index] if index>=0 else null
	item.tone=index

func _claim(id,code):
	if used.has(id) and used[id].code!=code: release(id)
	if not used.has(id):
		var fresh=borrow(code)
		if fresh==null: return null
		used[id]=fresh
		fresh.node.show()
	return used[id]

func draw_model(id,code,position_3d,heading,clip,time,scale_factor=1.0):
	var item=_claim(id,code)
	if item==null: return false
	item.node.show()
	item.node.position=position_3d
	item.node.scale=Vector3.ONE*item.meta.scale*scale_factor
	item.node.rotation.y=heading+deg_to_rad(item.meta.yaw)
	var player=item.player
	if player.current_animation!=clip: player.play(clip)
	player.seek(time,true)
	return true

func begin_sample(count:int):
	walkers.clear()
	pose_interval=1./(30. if count>180 else 60.)

func between_steps(contacts:MultiMesh):
	for walk in walkers:
		walk.present(alpha,pose_interval)
		walk.move_contact(contacts)

func displayed(s)->Vector2:
	var item=used.get(s.id)
	return item.walk.shown if item and item.walk and item.walk.walking else s.pos

func pose(s,sim,after=0.0,live_view=false):
	var code=s.u.id
	if not manifest.has(code): return false
	var meta=manifest[code]
	var clip="Move"
	var time=0.0
	var march=s.moving and s.hp>0 and not (code.begins_with("O8") and s.attack>=0 and (sim.tick-s.attack)*sim.dt+after<.28)
	if live_view and s.hp>0:
		var item=_claim(s.id,code)
		if item==null: return false
		if item.walk==null:
			item.walk=Walk.new(item)
			item.node.scale=Vector3.ONE*meta.scale
		var walk:Walk=item.walk
		# A tiny separation correction near the reach boundary shouldn't
		# replace an attack already in progress with a single walking pose.
		if march and item.player.current_animation=="Attack" and s.cooldown>=0. and s.target>=0:
			var enemy=sim.soldiers[s.target]
			var windup=s.u.interval*meta.hit/meta.seconds.Attack
			var committed=s.attack>=0 and (sim.tick-s.attack)*sim.dt<=s.u.interval-windup
			var winding=s.cooldown<=windup
			if (committed or winding) and enemy.hp>0 and s.pos.distance_to(enemy.pos)<s.reach+.018:
				march=false
		walk.observe(s,sim.tick,sim.dt,march)
		if march:
			if item.player.current_animation!="Move": item.player.play("Move")
			walk.present(alpha,pose_interval)
			walkers.append(walk)
			return true
	if s.hp<=0:
		clip="Death"
		time=(sim.tick-s.death)*sim.dt+after
		if time>=meta.seconds.Death:
			if used.has(s.id): release(s.id)
			return true
	elif march:
		time=fmod(sim.tick*sim.dt+s.id*0.13,meta.seconds.Move)
	else:
		# A shot or melee hit is committed by the simulation, never by the rig.
		# Align the anticipation and follow-through to the GLB hit marker.
		var speed=meta.seconds.Attack/s.u.interval
		var elapsed=(sim.tick-s.attack)*sim.dt*speed
		if s.attack>=0 and elapsed+meta.hit<=meta.seconds.Attack:
			clip="Attack"
			time=meta.hit+elapsed
		elif s.cooldown>=0 and s.cooldown*speed<=meta.hit:
			clip="Attack"
			time=maxf(0.0,meta.hit-s.cooldown*speed)
	var pos=Vector3(s.pos.x,0.004,s.pos.y)
	return draw_model(s.id,code,pos,-atan2(s.facing.y,s.facing.x),clip,time)

func preview(id,code,point,team):
	return draw_model(id,code,Vector3(point.x,0.004,point.y),0 if team==0 else PI,"Move",0.0)
