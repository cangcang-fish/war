extends MultiMeshInstance2D

# Always below the deployment overlay, independent of the optional VFX layer.
# Only damage settled by the board can reveal a bar. An injured reinforcement
# may enter with low HP without having taken a hit in this battle.
const BarShader=preload("soldier_health.gdshader")
const HOLD=.135
const DRAIN=.52
var field
var sample_tick=-1
var battle_id=-1
var previous=PackedInt32Array()
var wounds={}
var lanes={}

class Wound:
	var hp=1.
	var peak=1.
	var start=-1.
	func white(now:float)->float:
		var t=clampf((now-start-HOLD)/DRAIN,0.,1.)
		return lerpf(peak,hp,smoothstep(0.,1.,t)) if t<1. else hp
	func settle(before:float,current:float,now:float):
		# Restart at the still-visible edge of the previous white segment.
		peak=maxf(before,white(now) if start>=0. else before)
		hp=current
		start=now

func _ready():
	material=ShaderMaterial.new()
	material.shader=BarShader
	var quad=QuadMesh.new()
	quad.size=Vector2.ONE
	multimesh=MultiMesh.new()
	multimesh.transform_format=MultiMesh.TRANSFORM_2D
	multimesh.use_custom_data=true
	multimesh.mesh=quad
	_reserve(64)
	hide()

func _reserve(capacity:int):
	multimesh.instance_count=capacity
	multimesh.visible_instance_count=0

func clear():
	sample_tick=-1
	battle_id=-1
	previous.clear()
	wounds.clear()
	lanes.clear()
	if multimesh: multimesh.visible_instance_count=0
	hide()

func sample(b):
	if field.gallery or not b.running or b.winner>=0:
		if sample_tick>=0: clear()
		return
	if b.magic.battle_id!=battle_id or b.tick<sample_tick:
		clear()
		battle_id=b.magic.battle_id
	if sample_tick!=b.tick or previous.size()!=b.soldiers.size():
		# The simulation assigns consecutive soldier IDs. Keep the first
		# sample even for an already wounded troop, and poll once per step.
		var old_size=previous.size()
		previous.resize(b.soldiers.size())
		for s in b.soldiers:
			var id:int=s.id
			var before=previous[id] if id<old_size else (s.max_hp if s.last_hit>=0 else s.hp)
			if id<old_size and before==s.hp: continue
			previous[id]=s.hp
			if s.hp<=0 or s.hp>=s.max_hp or s.last_hit<0:
				wounds.erase(id)
				continue
			if before>s.hp:
				if not wounds.has(id): wounds[id]=Wound.new()
				wounds[id].settle(before/float(s.max_hp),s.hp/float(s.max_hp),b.tick*b.dt)
			elif wounds.has(id):
				wounds[id].hp=s.hp/float(s.max_hp)
				wounds[id].peak=wounds[id].hp
		sample_tick=b.tick
	present(b,field.battle_fx.fraction if field.front else 0.)

func _anchor(s)->Vector3:
	var p=field.models.displayed(s) if field.detailed else s.pos
	var stature:float=s.u.get("stature",1.)
	var height=.1822*stature
	if s.airborne:
		var item=field.models.used.get(s.id)
		var y=item.node.position.y if item else field.models.flight_height(s)
		height=y+height*.7
	elif s.u.id=="N11": height*=1.21
	return Vector3(p.x,height+.029,p.y)

func present(b,fraction:float):
	if sample_tick!=b.tick: return
	if wounds.is_empty():
		if visible:
			multimesh.visible_instance_count=0
			hide()
		return
	if wounds.size()>multimesh.instance_count: _reserve(nearest_po2(wounds.size()))
	var now=(b.tick+fraction)*b.dt
	var extent=Vector2(field.stage.size)
	var scale=field.image.size/extent
	var zoom=clampf(10./maxf(1.,field.lens.distance),.85,1.48) if field.front else 1.
	var used=0
	lanes.clear()
	for id in wounds:
		var s=b.soldiers[id]
		if s.hp<=0: continue
		var pos=field.camera.unproject_position(_anchor(s))
		if pos.x<0. or pos.x>extent.x or pos.y<0. or pos.y>extent.y: continue
		var length=clampf(22.*zoom+6.*(s.u.get("stature",1.)-1.),18.,38.)
		var w=2+5*maxi(4,roundi((length/scale.x-2.)/5.))
		var h=clampi(roundi((5.4+.65*(zoom-1.))/scale.y),4,12)
		var left=roundf(pos.x-w*.5)
		var top=roundf(pos.y)-h-2.
		# Raise only colliding strips a few pixels. Keep their X anchored to
		# the unit, and don't stack a crowd into a tall detached column.
		var lane=h+1
		var x0=floori(left/lane)
		var x1=floori((left+w-1.)/lane)
		var row=floori(top/lane)
		for lift in 3:
			var clear_row=true
			for x in range(x0,x1+1):
				if lanes.has(Vector2i(x,row-lift)):
					clear_row=false
					break
			if clear_row or lift==2:
				top-=lift*lane
				for x in range(x0,x1+1): lanes[Vector2i(x,row-lift)]=true
				break
		var center=field.image.position+Vector2(left+.5*w,top+.5*h)*scale
		var bar=wounds[id]
		multimesh.set_instance_transform_2d(used,Transform2D(Vector2(w*scale.x,0.),Vector2(0.,h*scale.y),center))
		multimesh.set_instance_custom_data(used,Color(bar.hp,bar.white(now),h,w if s.team==0 else -w))
		used+=1
	multimesh.visible_instance_count=used
	visible=used>0
