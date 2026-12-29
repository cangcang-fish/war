extends Node3D
# A single display group in the hex viewport. Coordinates and progression
# belong to the committed route, never to the campaign or an army template.
const Gallop=preload("royal_gallop.gd")
const Banner=preload("march_banner.gd")
# Scale at Move 0.17 s, 21 map units tall.
const SCALE={"HK":7.857387,"OK":9.048601,"EK":7.107926,"UK":7.186563}
const RIDER_LAYER=1<<8
const RAMP=.18
const BEND=.32
var player:AnimationPlayer
var stride:float
var pitch:float
var charge=0.
var rear_center=Vector3.ZERO
var camera_target=Vector3.ZERO
var standard=Banner.new()
var standard_slot=0
var escorts=[]
var points=PackedVector3Array()
var elapsed=0.
var turn=0.
var initial_yaw=0.
var speed=0.

func equip(code:String,phase:float):
	var scene=load("res://view/mounts/%s_Mounted.glb"%code)
	var body=scene.instantiate()
	add_child(body)
	body.scale=Vector3.ONE*SCALE[code]
	stride=SCALE[code]*Gallop.STRIDE[code]
	for part in body.find_children("*","MeshInstance3D",true,false):
		part.layers=RIDER_LAYER
		for i in part.mesh.get_surface_count():
			var material=part.get_active_material(i)
			if material is BaseMaterial3D:
				material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_NEAREST
	player=body.find_child("AnimationPlayer",true,false)
	player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	Gallop.new().install(code,player)
	add_child(standard)
	standard.sew(code)
	player.get_animation("Idle").loop_mode=Animation.LOOP_LINEAR
	player.play("Idle")
	player.seek(phase,true)
	rotation.y=deg_to_rad(-36.)

func escort(model:Node3D,yaw:float,animator:AnimationPlayer,slot:int):
	var side=2*(slot%2)-1
	var guard={node=model,side=side,yaw=deg_to_rad(yaw),animator=animator,
		home_scale=model.scale,depth=16. if slot<2 else 30.,rear=slot>=2}
	escorts.append(guard)
	model.rotation.y=guard.yaw
	model.position=_flank(side)
	model.visible=not guard.rear

func _flank(side:int)->Vector3:
	var forward=basis.x
	var flank=side*(10.+2.5*absf(forward.x))
	var depth=1.5-3.*forward.z-side*4.*forward.x
	return basis.transposed()*Vector3(flank,0.,depth)

func begin(route:PackedVector3Array,zoom:float):
	points=route
	elapsed=0.
	initial_yaw=rotation.y
	var face=(points[1]-points[0]).normalized()
	turn=absf(angle_difference(initial_yaw,_heading(face)))*.077
	pitch=points[0].distance_to(points[1])
	# The close camera follows a full gallop. Compress travel at low zoom
	# without forcing the hoof cycle past the readable cadence.
	speed=lerpf(3.68,stride/(Gallop.PERIOD*pitch),smoothstep(1.3,5.3,zoom))
	standard_slot=1 if face.x<0. and escorts.size()>1 else 0
	player.play("March/Gallop",.12)

func _heading(direction:Vector3)->float:
	return -atan2(direction.z,direction.x)

func _sample(distance:float)->Vector3:
	# Continue the first tangent behind the start for the rear rank.
	var i=clampi(floori(distance),0,points.size()-2)
	var k=roundi(distance)
	var offset=distance-k
	if k>0 and k<points.size()-1 and absf(offset)<BEND:
		var t=(offset+BEND)/(2.*BEND)
		var a=points[k].lerp(points[k-1],BEND*(1.-t))
		var b=points[k].lerp(points[k+1],BEND*t)
		return a.lerp(b,t)
	return points[i].lerp(points[i+1],distance-i)

func _tangent(distance:float)->Vector3:
	return (_sample(distance+.04)-_sample(distance-.04)).normalized()

func _column(distance:float,delta:float):
	# Sample the king's route separately for each rank so the rear files
	# follow the bend instead of orbiting the rider as a rigid group.
	var travel=distance*pitch
	rear_center=position
	for j in escorts.size():
		var g=escorts[j]
		var lag=minf(g.depth+1.3*g.side,travel*.88+(13. if g.rear else 3.))
		var d=distance-lag/pitch
		# Widen the arc used by the inside file on sharp turns.
		var direction=(_sample(d+.39)-_sample(d-.39)).normalized()
		var across=direction.cross(Vector3.UP)
		var station=_sample(d)+across*g.side*(9.+3.*absf(direction.z))
		var node=g.node
		var slot=charge
		if not g.rear:
			# Let a guard ahead of the king fall in behind without cutting
			# straight across the mount's chest.
			var start=_flank(g.side)
			var behind=-start.x
			var joining=smoothstep(0.,maxf(.24,(g.depth-behind)/pitch),distance)
			slot=minf(slot,joining)
			start.z=lerpf(start.z,g.side*10.,sin(PI*slot))
			node.position=start.lerp(basis.transposed()*(station-position),slot)
		else:
			node.position=_flank(g.side).lerp(basis.transposed()*(station-position),slot)
		rear_center=position.lerp(_sample(d),charge)
		var yaw=lerp_angle(0.,_heading(direction)-rotation.y,charge)
		node.rotation.y=g.yaw+yaw
		if g.rear:
			node.visible=charge>.05
			node.scale=g.home_scale*maxf(.01,charge)
		var guard=g.animator
		if guard and guard.is_playing():
			var time=guard.current_animation_position+delta*(1.92+.08*j)
			guard.seek(fmod(time,guard.current_animation_length),true)
		if j==standard_slot:
			standard.fly(node.position-direction.rotated(Vector3.UP,-rotation.y)*1.8,yaw,charge,elapsed)

func ride(delta:float,skip:bool)->float:
	elapsed+=delta
	var last=float(points.size()-1)
	var total=last/speed+RAMP
	var t=clampf(elapsed-turn,0.,total)
	if skip or t>=total:
		position=points[-1]
		rotation.y=_heading(points[-1]-points[-2])
		charge=0.
		camera_target=position
		rear_center=position
		standard.hide()
		player.play("Idle",.14)
		player.advance(0.)
		points.clear()
		return last
	var distance=speed*(t-RAMP*.5)
	if t<RAMP: distance=speed*t*t/(2.*RAMP)
	elif t>total-RAMP: distance=last-speed*(total-t)*(total-t)/(2.*RAMP)
	var before=position
	position=_sample(distance)
	var yaw=_heading(_tangent(distance))
	rotation.y=lerp_angle(initial_yaw,yaw,smoothstep(0.,turn,elapsed)) if elapsed<turn else yaw
	charge=smoothstep(0.,.29,distance)*smoothstep(0.,.48,last-distance)
	camera_target=_sample(distance-8.*charge/pitch)
	var step=before.distance_to(position)*Gallop.PERIOD/stride
	player.advance(clampf(step,delta*.66,delta*1.12))
	_column(distance,delta)
	return distance
