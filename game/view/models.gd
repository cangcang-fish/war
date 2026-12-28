extends Node3D
# One pool per rig. Skeleton state never crosses unit ids.
const MAX_IDLE=144
const PER_CODE=18
const Walk=preload("walk_cycle.gd")
var walkers:Array[Walk]=[]

# Airborne poses share the walking interpolation clock. The rig owns wing
# beats, while the army's flight state owns the world-space vertical path.
class FlightPose extends Walk:
	var meta:Dictionary
	var previous:float
	var height:float
	var clip_time:float
	var looping:bool
	var heavy=false
	var launched=-1
	var mode=""
	var mode_tick=0
	var impact_time=1.
	var bank=0.
	var release_due=false

	func _init(item):
		super(item)
		meta=item.meta

	func sample(s,stamp:int,dt:float):
		var shift="Descend" if s.descending else ("Ascend" if s.high and s.altitude<1. else "")
		if stamp==tick and shift==mode: return
		var next=lerpf(meta.low,meta.high,s.altitude)
		var gap=stamp-tick
		if gap>0:
			previous=lerpf(next,height,1./gap) if tick>=0 and gap<=3 else next
		height=next
		observe(s,stamp,dt,true)
		impact_time=(stamp-s.last_hit)*dt
		bank=.11 if (s.id+s.last_hit)%2==0 else -.11
		if shift!=mode:
			mode=shift
			mode_tick=stamp
		var suffix="" if s.high else "Low"
		var clip=("Move" if s.moving else "Idle")+suffix
		var elapsed=(stamp-s.attack)*dt
		var fired=s.attack>=0 and elapsed+meta.hit<meta.seconds.Attack
		var winding=not s.moving and s.target>=0 and s.cooldown>=0. and s.cooldown<=meta.hit
		looping=false
		if fired or winding:
			if not fired or launched!=s.attack:
				heavy=s.u.id=="O94" and s.main_hits%3==2
				if fired: launched=s.attack
			clip=("AttackHeavy" if heavy else "Attack")+suffix
			clip_time=meta.hit+(elapsed if fired else -s.cooldown)
		elif mode!="":
			clip=mode
			clip_time=(stamp-mode_tick)*dt
		else:
			looping=true
			clip_time=phase
		duration=meta.seconds[clip]
		if player.current_animation!=clip:
			player.play(clip)
			sampled=-INF
		# Always evaluate the exact release frame before sampling the muzzle.
		release_due=fired and stamp==s.attack
		if release_due: sampled=-INF

	func present(fraction:float,interval:float):
		shown=start.lerp(goal,fraction)
		node.position=Vector3(shown.x,lerpf(previous,height,fraction),shown.y)
		var recoil=sin(PI*clampf((impact_time+fraction*step)/.17,0.,1.))*bank
		node.rotation=Vector3(0.,lerp_angle(from_angle,to_angle,fraction),recoil)
		var time=phase+fraction*step
		if time-sampled<interval-.00001: return
		var local=clip_time+fraction*step
		if release_due:
			local=meta.hit
			release_due=false
		player.seek(fposmod(local,duration) if looping else minf(local,duration),true)
		sampled=time if sampled==-INF else time-fposmod(time-sampled+.00001,interval)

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
const WeaponSurface=preload("res://view/weapon_surface.gdshader")
const CrystalMask=preload("res://view/O15_CoreMask.png")
const ELEMENTS={"O84":Color("ff782b"),"O15":Color("839aff"),"U84":Color("2df5ca")}
var surfaces={}
var charging=[]
var windups=[]
var swings=[]

func attach_weapon(item):
	var sk=item.node.find_child("Skeleton3D",true,false) as Skeleton3D
	if not sk: return
	item.rig=sk
	for pair in [["release","Socket_Release"],["chest","Socket_Hit"]]:
		var key=pair[0]
		var pin=item.meta.pins[key]
		var idx=sk.find_bone(pair[1])
		var offset=Vector3.ZERO
		if idx<0:
			idx=sk.find_bone(pin.bone)
			offset=Vector3(pin.offset[0],pin.offset[1],pin.offset[2])
		item[key+"_pin"]=[idx,offset]
	for mesh in item.meshes:
		var base=mesh.get_active_material(0)
		if not base is BaseMaterial3D: continue
		var part=mesh.name
		var role=1 if part.ends_with("_Greataxe") else (2 if part.ends_with("_StormStaff") else (3 if part.ends_with("_ColdFlame") else 0))
		var key=item.code+str(role)
		if not surfaces.has(key):
			var mat=ShaderMaterial.new()
			mat.shader=WeaponSurface
			mat.set_shader_parameter("albedo_map",base.albedo_texture)
			mat.set_shader_parameter("mr_map",base.roughness_texture if base.roughness_texture else base.metallic_texture)
			mat.set_shader_parameter("mask_map",CrystalMask)
			mat.set_shader_parameter("element",ELEMENTS[item.code])
			mat.set_shader_parameter("part",role)
			surfaces[key]=mat
		if role!=0:
			item.weapon=surfaces[key].duplicate()
			mesh.material_override=item.weapon
		else: mesh.material_override=surfaces[key]

func pin_position(item,key:String,fallback:Vector3)->Vector3:
	if not item or not item.has(key): return fallback
	var pin=item[key]
	if pin[0]<0: return fallback
	return item.rig.global_transform*(item.rig.get_bone_global_pose(pin[0])*pin[1])

func clear_charge():
	for material in charging: material.set_shader_parameter("charge",0.)
	charging.clear()

func charge_weapon(item,amount:float):
	if not item.has("weapon"): return
	item.weapon.set_shader_parameter("charge",amount)
	charging.append(item.weapon)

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
	clear_charge()
	windups.clear()
	swings.clear()
	walkers.clear()
	alpha=0.
	for id in used.keys(): release(id)

func release(id):
	tint(id,-1)
	var item=used[id]
	if item.has("weapon"): item.weapon.set_shader_parameter("charge",0.)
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
	var item={node=model,player=player,code=code,meta=manifest[code],meshes=meshes,tone=-1,walk=null}
	if item.meta.has("pins"): attach_weapon(item)
	if item.meta.has("high"):
		var skeletons=model.find_children("*","Skeleton3D",true,false)
		item.rig=model if model is Skeleton3D else (null if skeletons.is_empty() else skeletons[0])
		if item.rig:
			item.muzzle=item.rig.find_bone("Socket_Release")
			item.chest=item.rig.find_bone("Socket_Hit")
	return item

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
	item.node.rotation=Vector3(0.,heading+deg_to_rad(item.meta.yaw),0.)
	var player=item.player
	if player.current_animation!=clip: player.play(clip)
	player.seek(time,true)
	return true

func begin_sample(count:int):
	windups.clear()
	swings.clear()
	walkers.clear()
	pose_interval=1./(30. if count>180 else 60.)

func between_steps(contacts:MultiMesh):
	for item in swings:
		if item.player.current_animation=="Attack":
			item.player.seek(item.sample_time+item.sample_step*alpha,true)
	for walk in walkers:
		walk.present(alpha,pose_interval)
		walk.move_contact(contacts)

func displayed(s)->Vector2:
	var item=used.get(s.id)
	return item.walk.shown if item and item.walk and item.walk.walking else s.pos

func flight_height(s)->float:
	var meta=manifest[s.u.id]
	return lerpf(meta.low,meta.high,s.altitude)

func socket(s,muzzle=false)->Vector3:
	if not s.airborne:
		var p=displayed(s)
		var key="release_pin" if muzzle else "chest_pin"
		return pin_position(used.get(s.id),key,Vector3(p.x,.135,p.y))
	var item=used.get(s.id)
	if item and item.rig:
		var bone=item.muzzle if muzzle else item.chest
		if bone>=0: return item.rig.global_transform*item.rig.get_bone_global_pose(bone).origin
	return Vector3(s.pos.x,flight_height(s),s.pos.y)

func _air_pose(s,sim,after,live_view,meta):
	if s.hp<=0:
		var elapsed=(sim.tick-s.death)*sim.dt+after
		var duration=meta.seconds.Death
		if elapsed>=duration:
			if used.has(s.id): release(s.id)
			return true
		var fall=clampf(elapsed/(duration*.88),0.,1.)
		var y=lerpf(flight_height(s),minf(.065,meta.height*.28),fall*fall)
		return draw_model(s.id,s.u.id,Vector3(s.pos.x,y,s.pos.y),-s.facing.angle(),"Death",elapsed)
	var item=_claim(s.id,s.u.id)
	if item==null: return false
	if item.walk==null:
		item.walk=FlightPose.new(item)
		item.node.scale=Vector3.ONE*meta.scale
	var flight:FlightPose=item.walk
	flight.sample(s,sim.tick,sim.dt)
	flight.present(alpha if live_view else 1.,pose_interval)
	if live_view: walkers.append(flight)
	return true

func pose(s,sim,after=0.0,live_view=false):
	var code=s.u.id
	if not manifest.has(code): return false
	var meta=manifest[code]
	if meta.has("high"): return _air_pose(s,sim,after,live_view,meta)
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
		elif s.target>=0 and s.cooldown>=0 and s.cooldown*speed<=meta.hit:
			clip="Attack"
			time=maxf(0.0,meta.hit-s.cooldown*speed)
	# Only interpolate the brief swing. Never cross the hit marker early.
	if live_view and clip=="Attack" and meta.has("pins") and used.has(s.id):
		var item=used[s.id]
		var left=meta.hit-time
		if left>=0. and left<=.4: windups.append(item)
		if left<.31 and left>-.22 and swings.size()<24:
			item.sample_time=time
			item.sample_step=minf(sim.dt*meta.seconds.Attack/s.u.interval,left if left>0. else meta.seconds.Attack-time)
			swings.append(item)
			time+=item.sample_step*alpha
	var pos=Vector3(s.pos.x,0.004,s.pos.y)
	return draw_model(s.id,code,pos,-atan2(s.facing.y,s.facing.x),clip,time)

func preview(id,code,point,team):
	return draw_model(id,code,Vector3(point.x,manifest.get(code,{}).get("high",.004),point.y),0 if team==0 else PI,"Move",0.0)
