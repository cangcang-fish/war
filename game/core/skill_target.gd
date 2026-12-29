extends RefCounted

const EPS=.000001
const BODY=.078
const DEFAULT_CAP=[5,3,4,4,5,6]

static func available(s,tick:int)->bool:
	return s.hp>0 and tick>=s.stun_until and (s.melee or tick>=s.silence_until)

static func _priority(b,s,t,rule:String,d:float)->float:
	match rule:
		"最近近战": return 1. if t.melee else 0.
		"最近射手","最近远程": return 0. if t.melee else 1.
		"优先空军": return 1. if t.airborne else 0.
		"空军优先再看残血": return (2. if t.airborne else 0.)-t.hp/t.max_hp
		"最高攻击": return t.power
		"最快敌兵": return t.u.speed
		"最短攻击间隔": return -t.interval
		"最长射程": return t.reach
		"最高护甲": return b.effective_armor(t)
		"最低护甲": return -b.effective_armor(t)
		"最大编制": return t.u.count
		"最小编制": return -t.u.count
		"最远敌兵": return d
		"生命比例最低": return -t.hp/t.max_hp
		"生命比例最高": return t.hp/t.max_hp
		"密集处","最稀疏处":
			var n=0
			for other in b.teams[t.team]:
				if other==t or other.airborne!=t.airborne or not b.can_strike(s,other): continue
				if t.pos.distance_squared_to(other.pos)<=.25+EPS: n+=1
			return n if rule=="密集处" else -n
	return 0.

# Each enemy competes once, using the closest member who can actually hit it.
static func lock(b,squad)->Dictionary:
	var best=-INF
	var distance=INF
	var leader=null
	var target=null
	var spec=squad.spec
	for t in b.teams[1-squad.team]:
		var closest=null
		var gap=INF
		for s in squad.members:
			if not available(s,b.tick) or not b.can_strike(s,t): continue
			var d=s.pos.distance_squared_to(t.pos)
			if d>(s.reach+EPS)*(s.reach+EPS) or d>=gap: continue
			gap=d
			closest=s
		if not closest: continue
		var rank=_priority(b,closest,t,spec.priority,gap)
		if rank<best or (rank==best and (gap>distance or (gap==distance and target and target.id<t.id))): continue
		best=rank
		distance=gap
		leader=closest
		target=t
	if not target: return {}
	var head=squad.members[0]
	if head.u.tier==5 and available(head,b.tick) and b.can_strike(head,target) and head.pos.distance_to(target.pos)<=head.reach+EPS:
		leader=head
	var axis:Vector2=leader.pos.direction_to(target.pos)
	if axis==Vector2.ZERO: axis=leader.facing
	var origin:Vector2=leader.pos if leader.melee or spec.shape=="环" else target.pos
	if spec.shape in ["圆","链"]: origin=target.pos
	var area={shape=spec.shape,base=origin,point=target.pos,axis=axis,length=spec.length,width=spec.width,
		air=target.airborne,leader=leader.id,source=leader.pos,team=leader.team,cap=8 if leader.u.id=="N11" else DEFAULT_CAP[int(leader.u.tier)],
		start=b.tick,due=b.tick+squad.warning,travel=0.,swept={}}
	if spec.shape=="冲": _lane(b,area,leader,target)
	return area

# Sweep the centre of a radius-.078 body against ground blockers and board edges.
static func clearance(b,who,point:Vector2,axis:Vector2,maximum:float)->float:
	var length=maximum
	for i in 2:
		if absf(axis[i])<EPS: continue
		var bound=(b.arena_width-.08 if i==0 else 5.92) if axis[i]>0. else .08
		length=minf(length,(bound-point[i])/axis[i])
	for t in b.alive:
		if t==who or t.airborne or t.hp<=0: continue
		var delta:Vector2=t.pos-point
		var d=axis.dot(delta)
		if d<=0. or d>length+2.*BODY: continue
		var y=axis.cross(delta)
		if absf(y)<2.*BODY: length=minf(length,d-sqrt(4.*BODY*BODY-y*y))
	return maxf(0.,length)

static func _overlaps(delta:Vector2,axis:Vector2,length:float,half:float)->bool:
	var x=axis.dot(delta)
	var dx=x-clampf(x,0.,length)
	var dy=maxf(0.,absf(axis.cross(delta))-half)
	return dx*dx+dy*dy<=BODY*BODY+EPS

static func _lane(b,a,who,target):
	if b.tick>=who.root_until:
		for turn in [0.,-25.,25.,-50.,50.]:
			var dir:Vector2=a.axis.rotated(deg_to_rad(turn))
			var path=clearance(b,who,a.source,dir,a.length)
			if path<.35-EPS: continue
			var reach=minf(a.length,path+.20)
			if not _overlaps(target.pos-a.source,dir,reach,a.width*.5): continue
			a.axis=dir
			a.path=path
			a.length=reach
			return
	a.shape="扇"
	a.length=.48*who.u.active.span
	a.width=80.

static func eligible(b,who,t,a)->bool:
	return t.airborne==a.air and b.can_strike(who,t)

static func sweep(b,who,a):
	var tip=minf(a.length,a.travel+.20)
	for t in b.teams[1-who.team]:
		if not eligible(b,who,t,a) or a.swept.has(t.id): continue
		var delta:Vector2=t.pos-a.source
		if _overlaps(delta,a.axis,tip,a.width*.5):
			a.swept[t.id]=a.axis.dot(delta)

static func _chain(b,who,a)->Array:
	var point:Vector2=a.point
	var radius=.20
	var hits=[]
	while hits.size()<a.cap:
		var best=null
		var distance=(radius+EPS)*(radius+EPS)
		for t in b.teams[1-who.team]:
			if t in hits or not eligible(b,who,t,a): continue
			var d=point.distance_squared_to(t.pos)
			if d>distance or (d==distance and best and best.id<t.id): continue
			best=t
			distance=d
		if not best: break
		hits.append(best)
		point=best.pos
		radius=a.length
	return hits

static func victims(b,who,a)->Array:
	if a.shape=="链": return _chain(b,who,a)
	var hits=[]
	var metric={}
	var cosine=cos(deg_to_rad(a.width*.5))
	for t in b.teams[1-who.team]:
		if not eligible(b,who,t,a): continue
		var delta:Vector2=t.pos-a.base
		var d=delta.length_squared()
		match a.shape:
			"冲":
				if not a.swept.has(t.id): continue
				d=a.swept[t.id]
			"线":
				d=a.axis.dot(delta)
				if d<-EPS or d>a.length+EPS or absf(a.axis.cross(delta))>a.width*.5+EPS: continue
			_:
				if d>(a.length+EPS)*(a.length+EPS): continue
				if a.shape=="扇" and a.axis.dot(delta)+EPS<cosine*sqrt(d): continue
		metric[t.id]=d
		hits.append(t)
	hits.sort_custom(func(x,y): return x.id<y.id if metric[x.id]==metric[y.id] else metric[x.id]<metric[y.id])
	if hits.size()>a.cap: hits.resize(a.cap)
	return hits
