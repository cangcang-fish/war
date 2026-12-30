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
var stalled=0
# Sample only the upper body. The feet, root, motion and cooldown remain
# on the normal walk cycle, even as a rank braces for first contact.
var upper=[]
var skeleton:Skeleton3D
var brace=0.
var contact=Transform3D.IDENTITY

func _init(item):
	node=item.node
	player=item.player
	duration=item.meta.seconds.Move
	yaw=deg_to_rad(item.meta.yaw)

func prepare_rank(item,clips):
	var code=item.code
	var route=code.left(2)
	if route not in ["H1","H3"] or code.ends_with("K"): return
	skeleton=item.node.find_child("Skeleton3D",true,false) as Skeleton3D
	if not skeleton: return
	if not clips.has(code):
		var keys=[]
		var anim=player.get_animation("Attack")
		var sample=item.meta.hit-(.18 if route=="H1" else .095)
		for i in anim.get_track_count():
			if anim.track_get_type(i)!=Animation.TYPE_ROTATION_3D: continue
			var path=anim.track_get_path(i)
			if path.get_subname_count()==0: continue
			var bone=path.get_subname(0)
			if route=="H1":
				if bone not in ["UpperArm.L","Forearm.L","Hand.L","Shield"]: continue
			elif bone not in ["UpperArm.L","Forearm.L","Hand.L","UpperArm.R","Forearm.R","Hand.R","Polearm"]: continue
			var id=skeleton.find_bone(bone)
			if id>=0: keys.append([id,anim.rotation_track_interpolate(i,sample)])
		clips[code]=keys
	upper=clips[code]

func approach(s,board):
	if upper.is_empty(): return
	var amount=0.
	if s.target>=0 and s.target<board.soldiers.size():
		var foe=board.soldiers[s.target]
		if foe.hp>0 and not foe.airborne:
			amount=1.-smoothstep(.08,.98,s.pos.distance_to(foe.pos)-s.reach)
	brace=move_toward(brace,amount,board.dt*5.)

# Separation can undo an intended step. If the feet are still in the
# same spot after several samples, hold the guard instead of jogging.
func planted(s,stamp:int,dt:float,march:bool)->bool:
	if stamp!=tick:
		var n=stamp-tick
		if march and tick>=0 and n<=3 and goal.distance_squared_to(s.pos)<pow(.095*dt*n,2.):
			stalled+=n
		else: stalled=0
	return march and stalled>=3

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
		if brace>.001:
			for key in upper:
				var q=skeleton.get_bone_pose_rotation(key[0])
				skeleton.set_bone_pose_rotation(key[0],q.slerp(key[1],brace))
		# Carry fractional overshoot so a slightly early display frame
		# cannot halve the animation rate for the rest of a stride.
		sampled=time if sampled==-INF else time-fposmod(time-sampled+.00001,interval)

func move_contact(pool:MultiMesh):
	if foot<0: return
	contact.origin=Vector3(shown.x,.003,shown.y)
	pool.set_instance_transform(foot,contact)
