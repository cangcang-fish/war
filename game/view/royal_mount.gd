extends Node3D
# A single display group in the hex viewport. Coordinates and progression
# belong to the committed route, never to the campaign or an army template.
# Scale at Move 0.17 s (21 map units tall), then ground stride per loop.
const MOUNTS={
	"HK":[7.857387,.96], "OK":[9.048601,1.12],
	"EK":[7.107926,1.01], "UK":[7.186563,.96]
}
const RIDER_LAYER=1<<8
const RAMP=.18
const BEND=.32
var player:AnimationPlayer
var stride:float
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
	body.scale=Vector3.ONE*MOUNTS[code][0]
	stride=MOUNTS[code][0]*MOUNTS[code][1]
	for part in body.find_children("*","MeshInstance3D",true,false):
		part.layers=RIDER_LAYER
		for i in part.mesh.get_surface_count():
			var material=part.get_active_material(i)
			if material is BaseMaterial3D:
				material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_NEAREST
	player=body.find_child("AnimationPlayer",true,false)
	player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip in ["Idle","Move"]:
		player.get_animation(clip).loop_mode=Animation.LOOP_LINEAR
	player.play("Idle")
	player.seek(phase,true)
	rotation.y=deg_to_rad(-36.)

func escort(model:Node3D,yaw:float,animator:AnimationPlayer,side:int):
	model.rotation.y=deg_to_rad(yaw)
	escorts.append([model,side,animator])
	_space_guard(model,side)

# Keep the two silhouettes separated in projection, including the four
# oblique directions where rotating a rigid V would hide one guard.
func _space_guard(model:Node3D,side:int):
	var forward=basis.x
	var flank=side*(10.+2.5*absf(forward.x))
	var depth=1.5-3.*forward.z-side*4.*forward.x
	model.position=basis.transposed()*Vector3(flank,0.,depth)

func begin(route:PackedVector3Array,zoom:float):
	points=route
	elapsed=0.
	initial_yaw=rotation.y
	turn=absf(angle_difference(initial_yaw,_heading(points[1]-points[0])))*.10
	# Match hoof travel on short close-ups. Cap the duration of long
	# orders and the animation frequency independently at strategic zoom.
	var pitch=points[0].distance_to(points[1])
	var close_speed=maxf(stride*2.25/pitch,(points.size()-1)/5.5)
	speed=lerpf(2.45,close_speed,smoothstep(1.65,5.3,zoom))
	player.play("Move",.13)

func _heading(direction:Vector3)->float:
	return -atan2(direction.z,direction.x)

func _place(distance:float):
	var i=mini(int(distance),points.size()-2)
	var direction=points[i+1]-points[i]
	position=points[i].lerp(points[i+1],distance-i)
	# A short quadratic inside the corner hex keeps both the rider and
	# trailing guards turning along the tangent, without cutting a tile.
	var corner=roundi(distance)
	var offset=distance-corner
	if corner>0 and corner<points.size()-1 and absf(offset)<BEND:
		var mid=points[corner]
		var t=(offset+BEND)/(2.*BEND)
		var a=mid.lerp(points[corner-1],BEND*(1.-t))
		var b=mid.lerp(points[corner+1],BEND*t)
		position=a.lerp(b,t)
		direction=b-a
	var yaw=_heading(direction)
	rotation.y=lerp_angle(initial_yaw,yaw,smoothstep(0.,turn,elapsed)) if elapsed<turn else yaw
	for item in escorts: _space_guard(item[0],item[1])

func ride(delta:float,skip:bool)->float:
	elapsed+=delta
	var last=float(points.size()-1)
	var total=last/speed+RAMP
	var t=clampf(elapsed-turn,0.,total)
	var distance=speed*(t-RAMP*.5)
	if t<RAMP: distance=speed*t*t/(2.*RAMP)
	elif t>total-RAMP: distance=last-speed*(total-t)*(total-t)/(2.*RAMP)
	if skip or t>=total:
		elapsed=turn+total
		_place(last)
		player.play("Idle",.16)
		player.advance(0.)
		points.clear()
		return last
	var before=position
	_place(distance)
	var travel=before.distance_to(position)
	var clip=player.get_animation("Move").length
	var step=clampf(travel/stride*clip,delta*.64,delta*2.25*clip)
	player.advance(step)
	for item in escorts:
		var guard=item[2]
		if not guard or not guard.is_playing(): continue
		var time=guard.current_animation_position+step
		guard.seek(fmod(time,guard.current_animation_length),true)
	return distance
