extends RefCounted

# Per-encounter movement planner. Positions and old targets stay immutable
# between Battle.rebuild() and the first act(). Only IDs enter the tables.
enum Task { NONE, APPROACH, FILL }
const ANGLES=[0,-30,30,-60,60,-90,90]
const APPROACH_RANGE=.55
const TURNS=[0.,1.23,-1.23]
const SIDE_STEPS=[.58,1.03,1.46,PI*.5]
const EITHER_SIDE=[.58,-.58,1.03,-1.03,1.46,-1.46,PI*.5,-PI*.5]
const ARRIVAL=.06
const PROGRESS=.03
const EPS=.00001

static func gap(route:String)->float:
	if route in ["N09","N10","N11"]: return .066
	if route in ["H2","E2"]: return .057
	if route in ["O8","E8","O2","N05","N07"]: return .047
	return .032

static func columns(n:int)->int:
	if n==10: return 5
	if n in [7,8]: return 4
	if n==3: return 1
	return ceili(sqrt(n))

static func offset(index:int,n:int,team:int,diameter:float,extra:float,unit:Dictionary={})->Vector2:
	var modern=unit.has("stature")
	var width=columns(n) if modern else ceili(sqrt(n))
	var forward=1. if team==0 else -1.
	if modern and n==3:
		var large=unit.route in ["H2","E2","O2"]
		var fall=.30 if large else .21
		if index==0: return Vector2(forward*fall*.5,0.)
		return Vector2(-forward*fall*.5,(-1. if index==1 else 1.)*(.32 if large else .25))
	if modern and n==2: return Vector2(0.,-.22 if index==0 else .22)
	var rows=ceili(float(n)/width)
	var depth=floori(float(index)/width)
	var cols=mini(width,n-depth*width)
	var pitch=minf(.84/maxi(1,width-1),maxf(.19,diameter+2.*extra))
	if modern: pitch=.19 if width==5 else (.22 if width==4 else .26)
	return Vector2(forward*((rows-1)*.5-depth),index%width-(cols-1)*.5)*pitch

# Owned by one Formation. Indices never shift on casualties. Only an empty
# front seat is a hole; only its assigned marcher can take ownership.
class Line:
	var first:int
	var template_count:int
	var initial_count:int
	var live:int
	var width:int
	var forward:float
	var spawn_y:float
	var center:Vector2
	var cohesion:float
	var stamp=-1
	var offsets=PackedVector2Array()
	var owners=PackedInt32Array()
	var claims=PackedInt32Array()
	func _init(start:int,n:int,full:int,team:int,origin:Vector2,stage:int,files:int):
		first=start
		initial_count=n
		template_count=full
		live=n
		width=files
		forward=1. if team==0 else -1.
		center=origin
		spawn_y=origin.y
		cohesion=smoothstep(.25,.75,float(n)/full) if stage>=3 else 1.
		claims.resize(width)
		claims.fill(-1)
		for i in n: owners.append(start+i)

# Owned by one Soldier. No link back to a Soldier, Formation or Battle.
class Station:
	# A negative seat can bid for ground space, but never owns a line slot.
	var seat:int
	var held=false
	var blocked_tick=-100
	var relief_target=-1
	var opening=-1
	var opening_point=Vector2.ZERO
	var opening_until=-1
	var scan_after=-1
	var approach_side=0.
	var side_until=-1
	var approach_dir=Vector2.ZERO
	var start_distance=INF
	var task=Task.NONE
	var point=Vector2.ZERO
	var hole=-1
	var target=-1
	var target_pos=Vector2.ZERO
	var started=-1
	var expires=-1
	var progress_tick=-1
	var progress_dist=0.
	var released=-1
	var retargeted=-1
	var reason=&""
	var blocked_until=-1
	var blocked_point=Vector2.ZERO
	var hole_cooldowns={}
	func _init(index:int):
		seat=index

class Bid:
	var who:int
	var point:Vector2
	var cost:float
	var depth:int
	var slot:int
	func before_fill(b)->bool:
		if depth!=b.depth: return depth<b.depth
		if cost!=b.cost: return cost<b.cost
		if slot!=b.slot: return slot<b.slot
		return who<b.who
	func before_approach(b)->bool:
		if cost!=b.cost: return cost<b.cost
		if who!=b.who: return who<b.who
		return slot<b.slot

var _diameter:float
var _edge=7.92
var _xs:Array[float]=[]
var _ys:Array[float]=[]
var _stopped:Array[float]=[]
var _reserved:Array[Array]=[]
var _touched:Array[int]=[]
var _members:Array[int]=[]
var _old:Array[int]=[]
var _bids:Array[Bid]=[]
var _pool:Array[Bid]=[]
var dead:Array[int]=[]

func _median(values:Array[float])->float:
	values.sort()
	var k=values.size()>>1
	return values[k] if values.size()%2 else (values[k-1]+values[k])*.5

func _center(b,line:Line):
	line.stamp=b.tick
	if b.rank_stage>=3:
		var strength=smoothstep(.25,.75,float(line.live)/line.template_count)
		line.cohesion=move_toward(line.cohesion,strength,b.dt/.50)
	_xs.clear()
	_ys.clear()
	_stopped.clear()
	var front=0
	var speed=0.
	for i in line.owners.size():
		var id=line.owners[i]
		if id<0: continue
		var s=b.soldiers[id]
		var dist=_distance(b,s)
		s.station.start_distance=dist
		speed=maxf(speed,b.effective_speed(s,dist))
		if s.station.task==Task.FILL: continue
		var estimate:Vector2=s.pos-line.offsets[i]
		_xs.append(estimate.x)
		_ys.append(estimate.y)
		if i<line.width:
			front+=1
			if dist<=s.reach+EPS: _stopped.append(estimate.x*line.forward)
	if _xs.is_empty(): return
	var goal=Vector2(_median(_xs),_median(_ys))
	if front>0 and 2*_stopped.size()>=front:
		var cap=maxf(line.center.x*line.forward,_median(_stopped))
		goal.x=minf(goal.x*line.forward,cap)*line.forward
	line.center=line.center.move_toward(goal,speed*b.dt)

func _distance(b,s)->float:
	if s.target<0: return INF
	var t=b.soldiers[s.target]
	if not b.can_strike(s,t): return INF
	return s.pos.distance_to(t.pos)

func _inside(p:Vector2)->bool:
	return p.x>=.08 and p.x<=_edge and p.y>=.08 and p.y<=5.92

func _spacing(s,t)->float:
	# Vector2 uses single precision. Equal-pitch seats remain legal even
	# when subtracting two world positions loses a few low bits.
	return (_diameter+s.gap+t.gap if s.team==t.team else _diameter)-.000001

# Each landing point uses its own 3x3 neighbourhood. The maximum spacing
# (.156 + 2*.066) fits inside one .32 grid cell, even for large neutrals.
func _vacant(b,s,p:Vector2)->bool:
	if not _inside(p): return false
	for bucket in b.vicinity[b.cell(p)]:
		for t in bucket:
			if t.id==s.id or t.airborne!=s.airborne: continue
			var r=_spacing(s,t)
			if p.distance_squared_to(t.pos)<r*r: return false
	return true

func _unclaimed(b,s,p:Vector2,walking:bool=false)->bool:
	var cell:int=b.cell(p)
	for delta in b.OFFSETS:
		for id in _reserved[cell+delta]:
			var t=b.soldiers[id]
			if walking and (t.team!=s.team or id==s.id): continue
			var r=_spacing(s,t)
			var d=p.distance_squared_to(t.station.point)
			if d>=r*r: continue
			if walking and d>=s.pos.distance_squared_to(t.station.point): continue
			return false
	return true

# Called on the regular, staggered retarget tick only after an obstruction.
# Prefer an immediate legal strike. Otherwise look for a short, clear file
# to a different opponent. The next snapshot arbitrates competing claims.
func open_enemy(b,s,preferred:int)->int:
	var origin:Vector2=s.pos
	var reach:float=s.reach+EPS
	if origin.distance_squared_to(b.soldiers[preferred].pos)<=reach*reach: return preferred
	var job:Station=s.station
	if s.target>=0 and b.can_strike(s,b.soldiers[s.target]):
		if origin.distance_squared_to(b.soldiers[s.target].pos)<=reach*reach: return s.target
		if s.target==job.relief_target and job.task==Task.APPROACH: return s.target
	if b.tick-job.blocked_tick>b.period: return preferred
	var radius=reach+APPROACH_RANGE
	var best=radius*radius
	var result=preferred
	# The grid predates this tick's movement. Include a small margin for
	# foes that have already stepped, then compare live positions by ID.
	var extent=Vector2.ONE*(radius+.08)
	var lo:int=b.cell((origin-extent).max(Vector2.ZERO))
	var hi:int=b.cell((origin+extent).min(Vector2(b.arena_width,6.)))
	var columns:int=hi%b.STRIDE-lo%b.STRIDE+1
	for row in range(lo,hi+1,b.STRIDE):
		for x in columns:
			for t in b.grid[row+x]:
				if not b.can_strike(s,t): continue
				var d=origin.distance_squared_to(t.pos)
				if d>best or (d==best and t.id>=result): continue
				if d>reach*reach:
					var p:Vector2=t.pos.move_toward(origin,s.reach-.01)
					if not _vacant(b,s,p) or not _unclaimed(b,s,p): continue
					if not _path_clear(b,s,p,sqrt(d)): continue
				best=d
				result=t.id
	return result

# Retain the preferred target while in reach. A melee unit in contact
# should never wait behind a friendly just to pursue a distant priority.
func contact(b,s)->int:
	var reach:float=s.reach+EPS
	var best=reach*reach
	if s.target>=0 and b.can_strike(s,b.soldiers[s.target]) and s.pos.distance_squared_to(b.soldiers[s.target].pos)<=best:
		return s.target
	var pick=-1
	# The grid describes the start of this step. Include one movement step
	# on either side, but test the actual live positions for the attack.
	var extent=Vector2.ONE*(reach+.08)
	var lo:int=b.cell((s.pos-extent).max(Vector2.ZERO))
	var hi:int=b.cell((s.pos+extent).min(Vector2(b.arena_width,6.)))
	var columns:int=hi%b.STRIDE-lo%b.STRIDE+1
	for row in range(lo,hi+1,b.STRIDE):
		for x in columns:
			for t in b.grid[row+x]:
				if not b.can_strike(s,t): continue
				var d=s.pos.distance_squared_to(t.pos)
				if d>best or (d==best and pick>=0 and t.id>=pick): continue
				pick=t.id
				best=d
	return pick

# A blocked file probes nearby exposed enemies on a staggered schedule.
# The aim point is only a steering hint. Actual landing points still have
# to win the shared APPROACH auction, and never confer extra reach.
func find_opening(b,s)->int:
	var job:Station=s.station
	if b.tick<job.opening_until and job.opening>=0:
		var old=b.soldiers[job.opening]
		if b.can_strike(s,old) and s.pos.distance_squared_to(old.pos)<2.56 and has_opening(b,s,old): return old.id
		job.opening=-1
	if b.tick<job.scan_after: return -1
	job.scan_after=b.tick+6+s.id%4
	job.opening=-1
	var radius:float=s.reach-.008
	if radius<_diameter: return -1
	var best=1.25
	var extent=Vector2.ONE*(best+radius+.08)
	var lo:int=b.cell((s.pos-extent).max(Vector2.ZERO))
	var hi:int=b.cell((s.pos+extent).min(Vector2(b.arena_width,6.)))
	var columns:int=hi%b.STRIDE-lo%b.STRIDE+1
	for row in range(lo,hi+1,b.STRIDE):
		for x in columns:
			for t in b.grid[row+x]:
				if not b.can_strike(s,t): continue
				var d=s.pos.distance_squared_to(t.pos)
				if d>(best+radius)*(best+radius): continue
				var radial:Vector2=t.pos.direction_to(s.pos)*radius
				for turn in [0.,-.94,.94]:
					var p:Vector2=t.pos+radial.rotated(turn)
					var cost=s.pos.distance_to(p)+absf(turn)*.045
					if cost>=best or not _vacant(b,s,p) or not _unclaimed(b,s,p): continue
					var offset:Vector2=p-s.pos
					if not step_clear(b,s,s.pos+offset.limit_length(.15)): cost+=.28
					if cost>=best: continue
					best=cost
					job.opening=t.id
					job.opening_point=p
					var side=s.facing.cross(offset)
					if absf(side)>.05:
						job.approach_side=signf(side)
						job.side_until=b.tick+9
	if job.opening>=0: job.opening_until=b.tick+9
	return job.opening

# A probe is a steering hint, not a reservation. Abandon it the moment
# either the target moves out of reach of the point or the lane closes.
func has_opening(b,s,foe)->bool:
	var j:Station=s.station
	if j.opening!=foe.id or j.opening_until<=b.tick: return false
	var p=j.opening_point
	return p.distance_squared_to(foe.pos)<=s.reach*s.reach and _vacant(b,s,p) and _unclaimed(b,s,p,true)

# Slide out of a queue along a consistent shoulder. Check the live step
# first and prefer a direction that also has room to continue. Keep the
# collision radius and other soldiers' reserved contact points intact.
func sidestep(b,s,stride:float)->Vector2:
	var job:Station=s.station
	job.blocked_tick=b.tick
	if job.task!=Task.NONE: release(s,b.tick,&"blocked")
	if stride<=EPS: return s.pos
	var side=job.approach_side
	if b.tick>=job.side_until or side==0.:
		var local=0.
		for bucket in b.vicinity[b.cell(s.pos)]:
			for t in bucket:
				if s==t or s.airborne!=t.airborne: continue
				var delta:Vector2=t.pos-s.pos
				if delta.dot(s.facing)<-.08: continue
				local+=s.facing.cross(delta)
		side=-signf(local) if absf(local)>.015 else (1. if s.id%2==0 else -1.)
	# Do not bounce from one shoulder to the other every tick. If neither
	# the first step nor the next one fits, brace and re-probe the line.
	var goal:Vector2=b.soldiers[s.target].pos
	var guided=has_opening(b,s,b.soldiers[s.target])
	if guided: goal=job.opening_point
	var forward:Vector2=s.pos.direction_to(goal)
	var locked=b.tick<job.side_until
	var turns=SIDE_STEPS if locked else EITHER_SIDE
	var distance:float=s.pos.distance_to(goal)
	var look=minf(distance,maxf(stride*2.,.085))
	for angle in turns:
		var dir=forward.rotated(angle*side)
		var p:Vector2=s.pos+dir*minf(stride,distance)
		# Allow a short tangent to break a nose-to-tail queue, then insist on progress.
		if p.distance_squared_to(goal)>=distance*distance and b.tick-s.pursuit_tick>=b.period: continue
		if not step_clear(b,s,p,true): continue
		if not step_clear(b,s,s.pos+dir*look,true): continue
		job.approach_side=signf(forward.cross(dir))
		if not locked: job.side_until=b.tick+2*b.period
		return p
	return s.pos

func _path_clear(b,s,p:Vector2,dist:float)->bool:
	var step=minf(b.effective_speed(s,dist)*b.dt,dist-s.reach)
	var next:Vector2=s.pos.move_toward(p,step)
	return step_clear(b,s,next)

func step_clear(b,s,next:Vector2,yield_to_claims:bool=false)->bool:
	if not _inside(next): return false
	for bucket in b.vicinity[b.cell(next)]:
		for t in bucket:
			if t.id==s.id or t.airborne!=s.airborne: continue
			var r=_spacing(s,t)
			var d=next.distance_squared_to(t.pos)
			if d<r*r and d<=s.pos.distance_squared_to(t.pos): return false
	return not yield_to_claims or _unclaimed(b,s,next,true)

# Only sidestep toward an actual opening. The first step must clear the
# current front and reduce the distance to the reserved point.
func _route(b,s,p:Vector2,dist:float)->bool:
	var delta:Vector2=p-s.pos
	var stride=minf(b.effective_speed(s,dist)*b.dt,minf(dist-s.reach,delta.length()))
	var forward=delta.normalized()
	var side=1. if forward.cross(s.pos-b.soldiers[s.target].pos)>0. else -1.
	for turn in TURNS:
		var dir=forward.rotated(turn*side)
		var next:Vector2=s.pos+dir*stride
		if next.distance_squared_to(p)>=delta.length_squared(): continue
		if not step_clear(b,s,next): continue
		s.station.approach_dir=dir
		return true
	return false

func _reserve(b,s):
	var k:int=b.cell(s.station.point)
	if _reserved[k].is_empty(): _touched.append(k)
	_reserved[k].append(s.id)

func _assign(b,s,bid:Bid,task:int):
	var job:Station=s.station
	job.task=task
	job.point=bid.point
	job.started=b.tick
	job.expires=b.tick+ceili((1.5 if task==Task.FILL else .4)*b.tps)
	job.progress_tick=b.tick
	job.progress_dist=s.pos.distance_to(job.point)
	if task==Task.FILL:
		job.hole=bid.slot
		s.formation.line.claims[bid.slot]=s.id
		# Separation may already have put this rear soldier inside the
		# arrival radius. No future point is needed for a standing owner.
		if job.progress_dist<=ARRIVAL+.000001:
			_arrived(b,s)
			return
	else:
		job.target=s.target
		job.target_pos=b.soldiers[s.target].pos
	_reserve(b,s)

func release(s,tick:int,why:StringName):
	var job:Station=s.station
	if job.task==Task.NONE: return
	if job.task==Task.FILL:
		var line:Line=s.formation.line
		if line.claims[job.hole]==s.id: line.claims[job.hole]=-1
	job.released=tick
	job.reason=why
	job.task=Task.NONE
	job.target=-1
	job.hole=-1

func _arrived(b,s)->bool:
	var job:Station=s.station
	var line:Line=s.formation.line
	var k=job.hole
	if line.owners[k]>=0 or line.claims[k]!=s.id:
		release(s,b.tick,&"transferred")
		return false
	job.point=line.center+line.offsets[k]
	if s.pos.distance_to(job.point)>ARRIVAL+.000001: return false
	if not _vacant(b,s,job.point):
		release(s,b.tick,&"occupied")
		return false
	line.owners[job.seat]=-1
	line.owners[k]=s.id
	job.seat=k
	release(s,b.tick,&"arrived")
	return true

func _valid(b,s)->StringName:
	var job:Station=s.station
	var line:Line=s.formation.line
	var dist:float=job.start_distance
	if s.bypass>b.tick: return &"bypass"
	if dist==INF: return &"no_enemy"
	if dist<=s.reach+EPS: return &"engaged"
	if b.tick>=job.expires: return &"expired"
	var gap:Vector2=job.point-s.pos
	var remaining=gap.length()
	if job.task==Task.FILL:
		if float(line.live)/line.template_count<.4: return &"losses"
		if gap.x*line.forward<-.000001 or remaining>.600001: return &"drift"
	else:
		if job.target!=s.target: return &"retarget"
		if remaining<EPS: return &"passed"
		if job.target_pos.distance_to(b.soldiers[s.target].pos)>.120001: return &"target_moved"
	if not _vacant(b,s,job.point) or not _unclaimed(b,s,job.point): return &"occupied"
	if job.task==Task.FILL:
		if not _path_clear(b,s,job.point,dist): return &"blocked"
	elif not _route(b,s,job.point,dist): return &"blocked"
	if remaining<=job.progress_dist-PROGRESS:
		job.progress_dist=remaining
		job.progress_tick=b.tick
	elif b.tick-job.progress_tick>=ceili((.30 if job.task==Task.FILL else .25)*b.tps):
		if job.task==Task.FILL:
			job.hole_cooldowns[job.hole]=b.tick+ceili(.50*b.tps)
		else:
			job.blocked_point=job.point
			job.blocked_until=b.tick+ceili(.25*b.tps)
		return &"stalled"
	return &""

func _bid(id:int,p:Vector2,cost:float,depth:int,slot:int):
	var n=_bids.size()
	if n==_pool.size(): _pool.append(Bid.new())
	var bid=_pool[n]
	bid.who=id
	bid.point=p
	bid.cost=cost
	bid.depth=depth
	bid.slot=slot
	_bids.append(bid)

func _eligible(b,s)->bool:
	return s.station.task==Task.NONE and s.station.released!=b.tick and s.bypass<=b.tick

func _fill(b):
	_bids.clear()
	for id in _members:
		var s=b.soldiers[id]
		if not _eligible(b,s): continue
		var line:Line=s.formation.line
		var job:Station=s.station
		if not line or line.live<=1 or job.seat<line.width or float(line.live)/line.template_count<.4: continue
		var dist:float=job.start_distance
		if dist==INF or dist<=s.reach+EPS: continue
		for k in line.width:
			if line.owners[k]>=0 or line.claims[k]>=0: continue
			if job.hole_cooldowns.get(k,-1)>b.tick: continue
			var p=line.center+line.offsets[k]
			var gap:Vector2=p-s.pos
			if gap.x*line.forward<-.000001 or gap.length_squared()>.360001: continue
			if not _vacant(b,s,p) or not _path_clear(b,s,p,dist): continue
			_bid(id,p,gap.length(),floori(float(job.seat)/line.width),k)
	_bids.sort_custom(func(a,bid): return a.before_fill(bid))
	for bid in _bids:
		var s=b.soldiers[bid.who]
		var line:Line=s.formation.line
		if not _eligible(b,s) or line.claims[bid.slot]>=0 or line.owners[bid.slot]>=0: continue
		if not _unclaimed(b,s,bid.point): continue
		_assign(b,s,bid,Task.FILL)

func _approach(b):
	_bids.clear()
	for id in _members:
		var s=b.soldiers[id]
		if not _eligible(b,s): continue
		var dist:float=s.station.start_distance
		if dist<=s.reach+EPS or dist>s.reach+APPROACH_RANGE+EPS: continue
		# Standing reserves retry on staggered ticks. A newly empty front
		# seat still has first priority in _fill on every simulation step.
		if s.station.held and (b.tick+s.id)%b.period!=0: continue
		var radius:float=s.reach-.01
		if radius<_diameter: continue
		var target:Vector2=b.soldiers[s.target].pos
		var radial=target.direction_to(s.pos)*radius
		for i in ANGLES.size():
			var p=target+radial.rotated(deg_to_rad(ANGLES[i]))
			if b.tick<s.station.blocked_until and p.distance_to(s.station.blocked_point)<PROGRESS: continue
			if not _vacant(b,s,p): continue
			var cost:float=s.pos.distance_to(p)+.06*absi(ANGLES[i])/30.
			_bid(id,p,roundi(cost*10000.),0,i)
	_bids.sort_custom(func(a,bid): return a.before_approach(bid))
	for bid in _bids:
		var s=b.soldiers[bid.who]
		if s.station.task==Task.NONE and _unclaimed(b,s,bid.point) and _route(b,s,bid.point,s.station.start_distance):
			_assign(b,s,bid,Task.APPROACH)

func plan(b):
	_diameter=b.db.rules.diameter
	_edge=b.arena_width-.08
	if _reserved.is_empty():
		for i in b.grid.size(): _reserved.append([])
	for k in _touched: _reserved[k].clear()
	_touched.clear()
	_members.clear()
	_old.clear()
	# No choose() calls here. The occupancy grid still contains all live
	# troops including kings, bypassing units and replaced formations.
	for s in b.alive:
		if not s.station: continue
		# An immobilised soldier still blocks space but cannot claim a gap
		# or start an approach while a team-mate could reach it.
		if s.casting or b.tick<s.stun_until or b.tick<s.root_until:
			release(s,b.tick,&"spell")
			continue
		var line:Line=s.formation.line
		if s.group.get("removed",false):
			release(s,b.tick,&"detached")
			continue
		if line:
			if line.stamp!=b.tick: _center(b,line)
		else:
			s.station.start_distance=_distance(b,s)
		_members.append(s.id)
		if s.station.task==Task.FILL: _arrived(b,s)
		if s.station.task!=Task.NONE: _old.append(s.id)
	if b.rank_stage<2: return
	_old.sort_custom(func(i,j):
		var a:Station=b.soldiers[i].station
		var c:Station=b.soldiers[j].station
		return i<j if a.started==c.started else a.started<c.started)
	for id in _old:
		var s=b.soldiers[id]
		var reason=_valid(b,s)
		if reason==&"": _reserve(b,s)
		else: release(s,b.tick,reason)
	if b.rank_stage>=3: _fill(b)
	_approach(b)

# After pending damage has been applied to everyone, before Board evaluates
# vacancies. Dead units still acted this tick. No new bids until the next.
func after_losses(b):
	for id in dead:
		var s=b.soldiers[id]
		var line:Line=s.formation.line
		release(s,b.tick,&"dead")
		if line:
			line.owners[s.station.seat]=-1
			line.live-=1
	dead.clear()
	for id in _members:
		var s=b.soldiers[id]
		var job:Station=s.station
		if job.task==Task.NONE: continue
		var line:Line=s.formation.line
		if job.task==Task.FILL and (line.live<=1 or float(line.live)/line.template_count<.4):
			release(s,b.tick,&"losses")
		elif job.task==Task.APPROACH and b.soldiers[job.target].hp<=0:
			release(s,b.tick,&"target_dead")
