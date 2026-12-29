extends RefCounted
const Target=preload("skill_target.gd")
const WINDOWS={"冲":[4.,.40,1.6],"常":[5.,.50,2.],"重":[6.,.70,2.6],"龙":[7.,.90,3.4]}

# State is battle-local; even a replacement in the same board cell gets
# a new clock. Never put references to soldiers in the campaign group.
var squads=[]
# Short-lived, read-only presentation samples. Each snapshot only holds
# values and encounter-local IDs, never pooled soldiers or damage callbacks.
var windups=[]
var releases=[]
var pending=[]
var history={}
var moves=[]

func register(b,first:int):
	var head=b.soldiers[first]
	var spec=head.u.active
	var times=WINDOWS[spec.clock]
	var roster=b.soldiers.slice(first)
	squads.append({members=roster,team=head.team,id=int(head.group.get("id",first)),spec=spec,
		need=roundi(times[0]*b.tps),warning=roundi(times[1]*b.tps),factor=times[2],charge=0,area={}})

func _active(b,s)->bool:
	if not Target.available(s,b.tick) or s.target<0 or s.cooldown<0.: return false
	var t=b.soldiers[s.target]
	return b.can_strike(s,t) and s.pos.distance_squared_to(t.pos)<=(s.reach+.00001)*(s.reach+.00001)

func _cancel(b,squad,interrupted=false):
	if not squad.area.is_empty(): b.soldiers[squad.area.leader].casting=false
	squad.area={}
	squad.charge=squad.need>>1 if interrupted else 0

func _leader(b,squad):
	var a=squad.area
	var leader=b.soldiers[a.leader]
	if Target.available(leader,b.tick): return leader
	leader.casting=false
	var next=null
	var distance=INF
	for s in squad.members:
		if not Target.available(s,b.tick): continue
		var d=s.pos.distance_squared_to(a.source)
		if d<distance:
			distance=d
			next=s
	if next:
		a.leader=next.id
		next.casting=true
		# A substitute inherits the original lane, never teleports into it.
		if a.shape=="冲": a.stopped=true
	return next

func _rush(b,s,a)->bool:
	var point:Vector2=a.source+a.axis*a.travel
	var left:float=a.path-a.travel
	var stride=minf(3.*b.dt,left)
	var move=0.
	if not a.get("stopped",false) and b.tick>=s.root_until:
		move=Target.clearance(b,s,point,a.axis,stride)
		a.travel+=move
		if move>0.: moves.append([s,point+a.axis*move])
	Target.sweep(b,s,a)
	return move+Target.EPS<stride or a.travel+Target.EPS>=a.path

func _strike(b,squad,who):
	var a=squad.area
	who.cast_hit=b.tick
	var hits=Target.victims(b,who,a)
	var positions=PackedVector2Array()
	var ids=PackedInt32Array()
	var heights=PackedFloat32Array()
	for t in hits:
		positions.append(t.pos)
		ids.append(t.id)
		heights.append(t.altitude)
	var origin:Vector2=who.pos
	if a.shape=="冲" and not a.get("stopped",false): origin=a.source+a.axis*a.travel
	releases.append({tick=b.tick,leader=who.id,source=origin,altitude=who.altitude,axis=a.axis,
		start=a.source,point=a.point,shape=a.shape,positions=positions,ids=ids,heights=heights})
	var dps=0.
	for s in squad.members:
		if s.hp>0: dps+=s.power*s.u.damage/s.interval
	var split=dps*squad.factor/maxi(3,hits.size())
	var key=str(squad.id)
	if not history.has(key): history[key]={code=who.u.id,casts=0,hits=0}
	history[key].casts+=1
	history[key].hits+=hits.size()
	for t in hits:
		var damage=maxi(1,roundi(split*100./(100.+b.effective_armor(t))))
		pending.append([t,damage,squad.spec.effect])
		if not who.group.is_empty(): who.group.fought=true
	# Remain committed for this step; act() must not also fire a normal hit.
	squad.area={}
	squad.charge=0

func prepare(b):
	windups.clear()
	while not releases.is_empty() and b.tick-releases[0].tick>b.tps:
		releases.pop_front()
	for squad in squads:
		if squad.area.is_empty():
			if squad.charge<squad.need:
				for s in squad.members:
					if _active(b,s):
						squad.charge+=1
						break
			if squad.charge<squad.need: continue
			squad.area=Target.lock(b,squad)
			if squad.area.is_empty(): continue
		var a=squad.area
		var who=_leader(b,squad)
		if not who:
			_cancel(b,squad,true)
			continue
		who.casting=true
		who.cast_phase=clampf(float(b.tick-a.start)/squad.warning,0.,1.)
		who.moving=false
		who.facing=a.axis
		if b.tick>=a.due and (a.shape!="冲" or _rush(b,who,a)):
			_strike(b,squad,who)
		else:
			windups.append(a)
	# Every ready squad observes the same positions, even on simultaneous charges.
	for pair in moves: pair[0].pos=pair[1]
	moves.clear()

func resolve(b):
	var start:int=b.tick+1
	var control={}
	for hit in pending:
		var s=hit[0]
		s.pending+=hit[1]
		if not s.group.is_empty(): s.group.fought=true
		match hit[2]:
			"缓行": s.pollen_until=maxi(s.pollen_until,start+b.tps)
			"破甲": s.cracked_until=maxi(s.cracked_until,start+roundi(1.5*b.tps))
			"定身","震荡","禁射":
				if start<s.resist_until or (hit[2]=="禁射" and s.melee): continue
				var priority=3 if hit[2]=="震荡" else (2 if hit[2]=="定身" else 1)
				control[s.id]=maxi(control.get(s.id,0),priority)
	# Choose the strongest applicable control before starting immunity.
	# Magic cards have their own timers and do not consume this window.
	for id in control:
		var target=b.soldiers[id]
		target.resist_until=start+2*b.tps
		match control[id]:
			3: target.stun_until=maxi(target.stun_until,start+roundi(.25*b.tps))
			2: target.root_until=maxi(target.root_until,start+roundi(.45*b.tps))
			1: target.silence_until=maxi(target.silence_until,start+roundi(.6*b.tps))
	pending.clear()
	for squad in squads:
		if squad.area.is_empty():
			for s in squad.members: s.casting=false

func retire(b):
	if b.winner<0 and not b.casualties: return
	for i in range(squads.size()-1,-1,-1):
		var squad=squads[i]
		if b.winner<0 and squad.members.any(func(s): return s.hp>0): continue
		if not squad.area.is_empty(): windups.erase(squad.area)
		_cancel(b,squad)
		squads.remove_at(i)
