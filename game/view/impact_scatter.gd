extends Node3D

# Read-only consumer of the same contact snapshots as the weapon/skill layers.
# Two circular buffers, no nodes or tweens per hit. One draw per material.
const ScatterShader=preload("impact_scatter.gdshader")
const Skills=preload("skill_bursts.gd")
const Elements=preload("element_fx.gd")
const Arrows=preload("arrow_volley.gd")
enum {STEEL, AXE, WOOD, EMBER, FROST, VOLT, BLOOD, LEAF, SOUL}
# Hot streak, facet, number of streaks, number of flakes, speed.
const SURFACES=[
	[Color("ffb841"),Color("bc8961"),10,4,1.38],
	[Color("ff9228"),Color("b47643"),24,8,1.89],
	[Color("ce9344"),Color("cc914e"),2,4,1.06],
	[Color("ff5c16"),Color("b33a13"),15,7,1.79],
	[Color("72dcff"),Color("70c8f5"),7,10,1.48],
	[Color("aa9aff"),Color("869beb"),13,3,2.08],
	[Color("ee3151"),Color("961637"),6,6,1.34],
	[Color("83d949"),Color("679f38"),5,5,1.26],
	[Color("42ebca"),Color("3ba9af"),7,4,1.46]]
const CARDS={"M01":EMBER,"M02":FROST,"M03":VOLT,"M04":VOLT,"M05":LEAF,
	"M06":EMBER,"M07":VOLT,"M08":EMBER,"M09":BLOOD,"M10":SOUL}
var batches=[]
var spots={}
var models

class Batch:
	var mesh=MultiMesh.new()
	var surface=ShaderMaterial.new()
	var cursor=0
	var used=0
	var end_time=-1.
	func emit(contact:Transform3D,t:float,v:Vector3,tint:Color):
		mesh.set_instance_transform(cursor,contact)
		mesh.set_instance_custom_data(cursor,Color(t,v.x,v.y,v.z))
		mesh.set_instance_color(cursor,tint)
		used=mini(used+1,mesh.instance_count)
		cursor=(cursor+1)%mesh.instance_count
		end_time=maxf(end_time,t+.78)
	func reset():
		cursor=0
		used=0
		end_time=-1.
		mesh.visible_instance_count=0

func setup(roster):
	models=roster
	for solid in [false,true]:
		var batch=Batch.new()
		batches.append(batch)
		batch.surface.shader=ScatterShader
		batch.surface.set_shader_parameter("solid",solid)
		var mm=batch.mesh
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		mm.use_custom_data=true
		mm.mesh=_flake() if solid else QuadMesh.new()
		mm.instance_count=768 if solid else 1536
		batch.reset()
		var node=MultiMeshInstance3D.new()
		node.multimesh=mm
		node.material_override=batch.surface
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin=2.
		add_child(node)

func _flake():
	var tool=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var belt=[Vector3(.012,0,0),Vector3(-.003,.004,.007),Vector3(-.009,0,0),Vector3(0,0,-.006)]
	for tip in [Vector3(.007,.034,.004),Vector3(-.004,-.017,0)]:
		for i in 4:
			tool.add_vertex(tip)
			tool.add_vertex(belt[i])
			tool.add_vertex(belt[(i+1)%4])
	tool.generate_normals()
	return tool.commit()

func clear():
	for batch in batches: batch.reset()
	spots.clear()

func present(seconds:float,distance:float):
	for batch in batches:
		if batch.end_time<0.: continue
		if seconds>=batch.end_time:
			batch.reset()
			continue
		batch.surface.set_shader_parameter("seconds",seconds)
		batch.surface.set_shader_parameter("pixel_scale",clampf(distance/7.8,.78,1.65))

func _kind(route:String,skill:bool)->int:
	if route in Skills.CRYSTAL: return FROST
	if route in ["O8","H8"]: return AXE
	if not skill and route in Arrows.ROUTES: return WOOD
	if route in ["N11","HA","O9","N08"]: return EMBER
	if route in ["O1","N10"]: return VOLT
	if route=="U8" and not skill: return SOUL
	if skill:
		var c=Skills.PALETTE.get(route,Skills.GOLD)
		if c==Skills.BLOOD: return BLOOD
		if c==Skills.MOON: return SOUL
		if c==Skills.FIRE: return EMBER
		if c==Skills.STORM: return VOLT
		if c==Skills.FROST: return FROST
		if route in ["E5","E8","H5","N03"]: return LEAF
	return STEEL

func _spray(at:Vector3,axis:Vector2,t:float,seed_id:int,kind:int,strength:float,density:float):
	# Nearby impacts still get their own contact, but share the detail budget.
	var tile=Vector2i(floori(at.x*3.5),floori(at.z*3.5))
	var n=spots.get(tile,0)
	spots[tile]=n+1
	var profile=SURFACES[kind]
	var amount=density*strength/(1.+n*.84)
	var heading=axis.angle()
	var salt=seed_id*1.317+t*31.7
	# The shader builds vertices in world space. Use the diagonal for gravity,
	# glow lifetime and streak length without a material switch per surface.
	var gravity=.44 if kind==EMBER else (1.18 if kind in [WOOD,BLOOD] else 1.)
	var lifetime=.62 if kind in [WOOD,VOLT] else (1.37 if kind==EMBER else 1.)
	var stretch=1.49 if kind in [AXE,VOLT] else (.58 if kind in [WOOD,BLOOD] else 1.)
	var contact=Transform3D(Basis.from_scale(Vector3(gravity,lifetime,stretch)),at)
	for pool in 2:
		var count=maxi(1,roundi(profile[pool+2]*amount))
		var tone:Color=profile[pool]
		for i in count:
			var j=i+pool*19
			var r=_noise(salt+j*7.39)
			var u=_noise(salt+j*3.67+.421)
			# Broad sheet in the direction of travel, a smaller reflected
			# spray from the face of the shield, and a few low skimming chips.
			var angle=heading+(u-.5)*(1.72 if kind==WOOD else 2.52)
			if j%4==1: angle+=PI
			var speed=profile[4]*(.47+r*.73)*sqrt(strength)
			if pool==1: speed*=.74
			var up=_noise(salt+j*11.21+2.)*1.59-.24
			if kind==EMBER: up+=.33
			if kind==WOOD: up*=.68
			var v=Vector3(cos(angle)*speed,up*sqrt(strength),sin(angle)*speed)
			var size=clampf((.52+.47*u)*sqrt(strength),.28,1.)
			if pool==0 and kind==WOOD: size*=.65
			if kind==FROST and pool==1: size=minf(1.,size*1.28)
			var tint=tone.lerp(Color("ffdf79") if kind in [STEEL,AXE,EMBER] else Color.WHITE,.38*r if pool==0 else .14*r)
			if pool==1 and j%3==0: tint=tone.darkened(.45)
			# A denser secondary shower follows the initial cutting edge.
			var lag=.036+.035*u if kind in [AXE,EMBER] and j%3==0 else .014*u
			batches[pool].emit(contact,t+lag,v,Color(tint,size))

func _noise(x:float)->float:
	var value=sin(x)*43758.5453
	return value-floorf(value)

func collect(sim,fx,last:int,busy:bool):
	spots.clear()
	var density=.54 if busy else 1.
	for i in range(fx.events.size()-1,-1,-1):
		var e=fx.events[i]
		if e.tick<=last or sim.tick-e.tick>3: break
		var kind=_kind(e.route,false)
		var strength=1.23 if e.route in ["H2","E2"] and e.sequence==1 else 1.
		var seed_id=e.sequence*23+e.actor
		_spray(e.at,e.dir,e.tick*sim.dt,seed_id,kind,strength,density)
		for j in e.extra_at.size():
			_spray(e.extra_at[j],e.point.direction_to(e.extra[j]),e.tick*sim.dt,seed_id+j+1,kind,.84,density*.64)
	if sim.waves:
		for i in range(sim.waves.releases.size()-1,-1,-1):
			var e=sim.waves.releases[i]
			if e.tick<=last or sim.tick-e.tick>3: break
			var unit=sim.soldiers[e.leader].u
			var kind=_kind(unit.route,true)
			for j in e.positions.size():
				var base=e.positions[j]
				var prev=e.positions[j-1] if j>0 and e.shape=="链" else e.source
				var h=Skills.contact_height(models,sim.soldiers[e.ids[j]],e.heights[j])
				var t=e.tick*sim.dt+Skills.hit_delay(unit.route,e.shape,j)
				_spray(Vector3(base.x,h,base.y),prev.direction_to(base),t,e.leader*53+j,kind,unit.active.visual,density*.9)
	for i in range(sim.magic.events.size()-1,-1,-1):
		var e=sim.magic.events[i]
		if e.tick<=last or sim.tick-e.tick>3: break
		for j in e.positions.size():
			var base=e.positions[j]
			var s=sim.soldiers[e.targets[j]]
			var h=Skills.contact_height(models,s,s.altitude)
			var prev=e.positions[j-1] if j>0 and e.code=="M04" else e.point
			var dir=prev.direction_to(base)
			if dir.is_zero_approx(): dir=Vector2.from_angle(j*2.4+e.tick)
			var t=e.tick*sim.dt+Elements.impact_delay(e,j)*Elements.DURATION
			_spray(Vector3(base.x,h,base.y),dir,t,e.tick+j,CARDS[e.code],1.18,density)
	for batch in batches:
		if batch.mesh.visible_instance_count!=batch.used:
			batch.mesh.visible_instance_count=batch.used
