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
var run_phase=0.
const EXIT_TIME=1.16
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

# The combatant already owns its checked rear slot. Render the route from
# inside the passage using the actual file offset, mirrored for either end.
# Cross the threshold straight, then fan out toward the moving rank.
func _exit_point(s,age:float)->Vector2:
	var forward=1.-2.*s.team
	var t=clampf(age/EXIT_TIME,0.,1.)
	var depth=forward*s.offset.x
	var lane=3.+1.12*s.offset.y
	var from=Vector2(s.group.gate_edge+forward*(-1.50+1.31*depth),lane)
	var to=Vector2(s.group.gate_edge+forward*(.50+depth),lane)
	var point=from.lerp(to,1.-(1.-t)*(1.-.46*t))
	var fan=smoothstep(.36,1.,t)
	point.x+=fan*(s.pos.x-to.x)
	point.y=lerpf(lane,s.pos.y,fan)
	return point

func observe(s,stamp:int,dt:float,march:bool,exit_age:float=-1.):
	# A hover, bar change or pause can request a second sync of this tick.
	# Do not slide the start of the interval to the end a second time.
	if stamp==tick: return
	var gap=stamp-tick
	var heading=-s.facing.angle()+yaw
	var point:Vector2=s.pos
	var previous_phase=run_phase
	if exit_age>=0.:
		point=_exit_point(s,exit_age)
		var path=point-goal
		var face=0. if s.team==0 else PI
		if tick>=0 and path.length_squared()>.00001: face=-path.angle()
		heading=lerp_angle(face+yaw,heading,smoothstep(.87,EXIT_TIME,exit_age))
		# Extra distance inside the wall advances the gait. Keep the phase
		# when joining the ordinary stride so neither foot snaps backwards.
		run_phase=.97*(1.-pow(1.-exit_age/EXIT_TIME,2.))
	var continuous=tick>=0 and gap>0 and gap<=3 and (exit_age>=0. or goal.distance_squared_to(point)<.0625)
	if march and continuous:
		# Only the last step remains to be presented after a catch-up frame.
		var fraction=1./gap
		start=goal.lerp(point,1.-fraction)
		from_angle=lerp_angle(to_angle,heading,1.-fraction)
	else:
		start=point
		from_angle=heading
	goal=point
	shown=point
	to_angle=heading
	step=dt+(run_phase-previous_phase)/maxi(gap,1)
	phase=(stamp-1)*dt+s.id*.13+run_phase-(step-dt)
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
