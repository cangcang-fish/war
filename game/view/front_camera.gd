extends RefCounted
# One camera for the live battle. Squad slots, simulation targets and hits
# remain untouched. These IDs are valid only until the battle is reset.
const FRONT_DISTANCE=1.96
const CLOSE_DISTANCE=1.38
const SCAN_SECONDS=.14
const STRIDE=36
const NEARBY=[0,-1,1,-STRIDE,STRIDE,-STRIDE-1,-STRIDE+1,STRIDE-1,STRIDE+1]

var manifest={}
var pair:Array=[]
var focus=Vector3(4,.084,3)
var _mode=0
var _distance=FRONT_DISTANCE
var _aim=Vector3.ZERO
var _scan=0.0
var _last_scan=-1
var _crowd=PackedInt32Array()
var _fighting=PackedInt32Array()

func _init():
	_crowd.resize(STRIDE*30)
	_fighting.resize(STRIDE*30)

func reset():
	pair.clear()
	focus=Vector3(4,.084,3)
	_aim=focus
	_mode=0
	_distance=FRONT_DISTANCE
	_scan=0.0
	_last_scan=-1

func _live(sim)->bool:
	return pair.size()==2 and pair[0]<sim.soldiers.size() and pair[1]<sim.soldiers.size() \
		and sim.soldiers[pair[0]].hp>0 and sim.soldiers[pair[1]].hp>0

func _target(sim,s):
	if s.target<0 or s.target>=sim.soldiers.size(): return null
	var t=sim.soldiers[s.target]
	return t if t.hp>0 and t.team!=s.team else null

func _contact(s,t)->bool:
	return s.melee and s.pos.distance_to(t.pos)<=s.reach+.055

func _cell(p:Vector2)->int:
	return 2+clampi(floori(p.x*4),0,31)+(2+clampi(floori(p.y*4),0,23))*STRIDE

# On tick zero there are no target locks yet. Compare the leading soldier of
# each half-row rather than searching every possible pair in a large battle.
func _approach(sim)->Array:
	var lines=[[],[]]
	for lane in lines: lane.resize(12)
	for s in sim.alive:
		var row=clampi(floori(s.pos.y*2.0),0,11)
		var prior=lines[s.team][row]
		if prior==null or (s.pos.x>prior.pos.x if s.team==0 else s.pos.x<prior.pos.x):
			lines[s.team][row]=s
	var best=INF
	var chosen=[]
	for a in lines[0]:
		if a==null: continue
		for b in lines[1]:
			if b==null: continue
			var mid=(a.pos+b.pos)*.5
			var cost=a.pos.distance_to(b.pos)+.15*absf(a.pos.y-b.pos.y)+.06*absf(mid.y-3)
			if cost<best:
				best=cost
				chosen=[a.id,b.id]
	return chosen

func _choose(sim)->Array:
	# Retain a fighting pair even when another engagement lands a hit.
	if _live(sim):
		var a=sim.soldiers[pair[0]]
		var b=sim.soldiers[pair[1]]
		if (a.target==b.id and _contact(a,b)) or (b.target==a.id and _contact(b,a)): return pair
	_crowd.fill(0)
	_fighting.fill(0)
	for s in sim.alive:
		_crowd[_cell(s.pos)]+=1
		var t=_target(sim,s)
		if t!=null and _contact(s,t):
			_fighting[_cell((s.pos+t.pos)*.5)]+=1
	var chosen=[]
	var best=-INF
	for s in sim.alive:
		var t=_target(sim,s)
		if t==null: continue
		var mid=(s.pos+t.pos)*.5
		var separation=s.pos.distance_to(t.pos)
		var score=-separation-absf(s.pos.y-t.pos.y)*1.3
		if _contact(s,t):
			var key=_cell(mid)
			var nearby=0
			for step in NEARBY: nearby+=_fighting[key+step]
			score+=60+minf(nearby,16)*.7
			if t.target==s.id: score+=3
			if s.attack>=0: score+=1
			# Foreground ranks may hide a more distant attacker.
			score-=1.3*(_crowd[_cell(s.pos+Vector2(0,.25))]+_crowd[_cell(t.pos+Vector2(0,.25))])
		elif not s.melee and separation<=s.reach+.05:
			score+=12
		elif s.melee: score+=2
		if pair.size()==2:
			score+=8*exp(-mid.distance_squared_to(Vector2(focus.x,focus.z))/.72)
			if s.id==pair[s.team] and t.id==pair[t.team]: score+=4
		else: score-=.45*absf(mid.y-3.0)
		if score>best:
			best=score
			chosen=[s.id,t.id] if s.team==0 else [t.id,s.id]
	return chosen if not chosen.is_empty() else _approach(sim)

func _height(s)->float:
	var spec=manifest.get(s.u.id)
	return spec.height*spec.scale if spec!=null else .24

func _follow(sim,mode:int,delta:float,snap:bool):
	var a=sim.soldiers[pair[0]]
	var b=sim.soldiers[pair[1]]
	var mid=(a.pos+b.pos)*.5
	var gap=(a.pos-b.pos).abs()
	var h0=_height(a)
	var h1=_height(b)
	# The reference focal elevation is 0.137 / 1.65 with standard-scale
	# actors. Keep their natural proportions, allowing space for large beasts.
	var chest=clampf((h0+h1)*.17,.075,.145)
	var distance=FRONT_DISTANCE if mode==1 else CLOSE_DISTANCE
	distance*=maxf(1.0,maxf(h0,h1)/.32)
	# Pull back on approach or a ranged duel. The nearer actor needs extra
	# room when the attack is along the depth axis of the camera.
	distance=maxf(distance,maxf(gap.x*1.52+.37,gap.y*1.95+.65))
	var target=Vector3(clampf(mid.x,.32,7.68),chest,clampf(mid.y,.31,5.69))
	if snap:
		focus=target
		_aim=target
		_distance=distance
		return
	# Dead band inside the central third. Render time controls easing so
	# playback speed cannot magnify shake. 95% of a cut settles in 0.4 s.
	var band=minf(.125,distance*.061)
	_aim.x=clampf(_aim.x,target.x-band,target.x+band)
	_aim.z=clampf(_aim.z,target.z-band,target.z+band)
	_aim.y=target.y
	focus=focus.lerp(_aim,1.0-exp(-7.5*delta))
	_distance=lerpf(_distance,distance,1.0-exp(-7.5*delta))

func update(camera:Camera3D,sim,mode:int,delta:float):
	var snap=_mode!=mode or _mode==0
	# Drag restoration reapplies the exact stored pose at zero delta. Never
	# accumulate skipped time or use the simulation rate as a damping factor.
	if snap or (delta>0 and not sim.paused and sim.winner<0):
		_scan-=delta
		if snap or not _live(sim) or (_scan<=0 and sim.tick!=_last_scan):
			var next=_choose(sim)
			if next!=pair and not next.is_empty():
				var mid=(sim.soldiers[next[0]].pos+sim.soldiers[next[1]].pos)*.5
				_aim=Vector3(mid.x,focus.y,mid.y)
			pair=next
			_last_scan=sim.tick
			_scan=SCAN_SECONDS
		if not pair.is_empty(): _follow(sim,mode,delta,snap)
		_mode=mode
	camera.keep_aspect=Camera3D.KEEP_HEIGHT
	camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	camera.fov=34.0
	camera.rotation_degrees=Vector3(-32,0,0)
	camera.position=focus+camera.basis.z*_distance
