extends Node3D
# This node consumes presentation snapshots only. It has neither a simulation
# timer nor an input callback. Life times are measured in campaign battle time.
var ground=preload("ground_traces.gd").new()
var fallen=preload("fallen.gd").new()
var pending=[]
var last_tick=-1
var now=0.
var impact_dirs={}
var blasts=[]
var reduced=false

func setup(models,road):
	add_child(ground)
	ground.setup(road)
	add_child(fallen)
	fallen.setup(models)
	hide()

func reset():
	hide()
	pending.clear()
	impact_dirs.clear()
	blasts.clear()
	last_tick=-1
	now=0.
	fallen.reset()
	ground.reset()

func contact(e,unit,dt):
	# One completed primary with its actual secondary impacts. Never retain
	# the pooled event, the soldier or a reference to the targets array.
	var t=e.tick*dt
	var angle=e.dir.angle()
	var axis=e.origin.direction_to(e.point)
	impact_dirs[e.target]=[e.tick,axis]
	if unit.id in ["H82","H83","H84"]:
		ground.impact("pit",e.point,t,angle)
		blasts.append([e.tick,e.point])
	elif e.route=="U2" and not e.extra.is_empty():
		ground.impact("ice",e.point,t,angle)
	elif e.route=="O1" and not e.extra.is_empty():
		ground.impact("bolt",e.point,t,angle)
		for q in e.extra: ground.impact("jump",q,t,e.point.angle_to_point(q))
	elif e.has("ground"):
		ground.impact("axe",Vector2(e.ground.x,e.ground.z),t+.045,angle+PI*.5)

func death(s,sim,models,detailed):
	# IDs are stable and never recycled until Board.reset(). The completed
	# tick watermark covers repeated displays of that tick, including pause.
	if s.death<0 or s.death<=last_tick or s.death>sim.tick: return
	var seed_value=(s.id+1)*15731+s.death*7919
	var force=impact_dirs.get(s.id)
	var dir=force[1] if force and force[0]==s.death else Vector2.ZERO
	var angle=dir.angle() if not dir.is_zero_approx() else fmod(seed_value*.763,TAU)
	var burned=false
	for blast in blasts:
		if blast[0]==s.death and blast[1].distance_squared_to(s.pos)<.031:
			burned=true
			break
	# A flying casualty leaves only one broken piece after the fall.
	if not s.airborne: ground.casualty(s.u.route,s.pos,s.death*sim.dt,angle,burned)
	var code=s.u.id
	if not models.manifest.has(code) or s.u.route=="U6": return
	var duration=models.manifest[code].seconds.Death if detailed else .4
	pending.append({u={id=code},facing=s.facing,dir=dir,key=seed_value,
		point=Vector3(s.pos.x,0.,s.pos.y),due=s.death*sim.dt+duration})

func finish_frame(sim,after:float,dim:bool):
	var clock=sim.tick*sim.dt+after
	var shell=sim.site.shot
	if not shell.is_empty() and last_tick<shell.due and sim.tick>=shell.due:
		ground.impact("pit",shell.point,shell.due*sim.dt,shell.start*.73)
	for i in range(pending.size()-1,-1,-1):
		var item=pending[i]
		if clock<item.due: continue
		fallen.drop(item,item.point,item.dir,item.key)
		pending.remove_at(i)
	last_tick=sim.tick
	impact_dirs.clear()
	blasts.clear()
	reduced=dim
	fallen.advance(maxf(0.,clock-now),dim)
	now=clock
	ground.refresh(now,dim)

func set_dim(dim:bool):
	if reduced==dim or last_tick<0: return
	reduced=dim
	ground.refresh(now,dim)
	fallen.advance(0.,dim)
