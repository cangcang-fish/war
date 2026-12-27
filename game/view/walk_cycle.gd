extends RefCounted
# Per pooled model, not per formation. Only presentation samples live here.
# Times are in battle seconds, so slow motion and pause use the same path.
var node:Node3D
var player:AnimationPlayer
var duration:float
var yaw:float
var tick=-1
var walking=false
var start:Vector2
var goal:Vector2
var shown:Vector2
var from_angle:float
var to_angle:float
var phase:float
var step:float
var sampled=-INF
var foot=-1
var contact=Transform3D.IDENTITY

func _init(item):
	node=item.node
	player=item.player
	duration=item.meta.seconds.Move
	yaw=deg_to_rad(item.meta.yaw)

func observe(s,stamp:int,dt:float,march:bool):
	# A hover, bar change or pause can request a second sync of this tick.
	# Do not slide the start of the interval to the end a second time.
	if stamp==tick: return
	var gap=stamp-tick
	var heading=-s.facing.angle()+yaw
	var continuous=tick>=0 and gap>0 and gap<=3 and goal.distance_squared_to(s.pos)<.0625
	if march and continuous:
		# Only the last step remains to be presented after a catch-up frame.
		var fraction=1./gap
		start=goal.lerp(s.pos,1.-fraction)
		from_angle=lerp_angle(to_angle,heading,1.-fraction)
	else:
		start=s.pos
		from_angle=heading
	goal=s.pos
	shown=s.pos
	to_angle=heading
	step=dt
	phase=(stamp-1)*dt+s.id*.13
	if not walking or not continuous: sampled=-INF
	walking=march
	tick=stamp
	foot=-1

func present(alpha:float,interval:float):
	shown=start.lerp(goal,alpha)
	node.position=Vector3(shown.x,.004,shown.y)
	node.rotation.y=lerp_angle(from_angle,to_angle,alpha)
	# Limit skeletal evaluation only. Translation, turning and foot markers
	# still follow every rendered frame, even for large formations.
	var time=phase+alpha*step
	if time-sampled>=interval-.00001:
		player.seek(fposmod(time,duration),true)
		# Carry fractional overshoot so a slightly early display frame
		# cannot halve the animation rate for the rest of a stride.
		sampled=time if sampled==-INF else time-fposmod(time-sampled+.00001,interval)

func move_contact(pool:MultiMesh):
	if foot<0: return
	contact.origin=Vector3(shown.x,.003,shown.y)
	pool.set_instance_transform(foot,contact)
