extends RefCounted
# Evaluate the same capped hit lists that will be sent to the damage queue.
# Callers supply the step-start board. Nothing here writes to a soldier.
const EPS=.000001

static func group_id(s)->int:
	return int(s.group.get("id",s.id))

static func ordered(a,b)->bool:
	var x=group_id(a)
	var y=group_id(b)
	return x<y if x!=y else a.id<b.id

static func _plan(team:int,code:String,s)->Dictionary:
	return {code=code,team=team,point=s.pos,tip=s.pos,targets=[],damage=[],positions=[],group_ids=[]}

static func _line(book,b,team:int,foes:Array,card)->Dictionary:
	# Stable order of start and direction makes the first capped line final.
	var best={}
	var count=0
	for s in foes:
		var nearby=[]
		for t in foes:
			if s.pos.distance_squared_to(t.pos)<=9.06251: nearby.append(t.pos-s.pos)
		if nearby.size()<=count: continue
		var found=false
		for t in foes:
			var dir:Vector2=s.pos.direction_to(t.pos)
			if dir==Vector2.ZERO: continue
			found=true
			var hits=0
			for delta:Vector2 in nearby:
				var d=dir.dot(delta)
				if d>=-EPS and d<=3.+EPS and absf(dir.cross(delta))<=card.radius+EPS:
					hits+=1
					if hits==card.limit: break
			if hits<=count: continue
			best=_plan(team,card.id,s)
			book._line_spell(b,best,card,s.pos+dir*3.,true)
			count=best.targets.size()
			if count>=mini(foes.size(),card.limit): return best
		if not found and count==0:
			var dir:Vector2=s.facing.normalized()
			if dir==Vector2.ZERO: dir=Vector2.RIGHT if s.team==0 else Vector2.LEFT
			best=_plan(team,card.id,s)
			book._line_spell(b,best,card,s.pos+dir*3.,true)
			break
	return best

static func _lightning(book,team:int,foes:Array,card)->Dictionary:
	var strength={}
	for s in foes:
		var key=group_id(s)
		strength[key]=strength.get(key,0.)+float(s.u.price)*s.hp/(s.max_hp*s.u.count)
	var best=null
	var priority=-1
	var score=-1.
	for s in foes:
		var rank=2 if s.hp<=card.damage else (1 if s.casting else 0)
		var value:float=s.hp if rank==2 else (0. if rank==1 else strength[group_id(s)])
		if rank>priority or (rank==priority and value>score):
			priority=rank
			score=value
			best=s
	var plan=_plan(team,card.id,best)
	book._mark(plan,best,card.damage)
	return plan

static func _breaches(b,team:int,foes:Array)->Dictionary:
	var result={}
	for ally in b.teams[team]:
		if ally.hp<=0 or ally.airborne or ally.melee or ally.u.tier==0: continue
		for s in foes:
			if s.pos.distance_squared_to(ally.pos)<=1.+EPS: result[s.id]=true
	return result

static func pick(book,b,team:int,code:String,opening=false)->Dictionary:
	var foes=[]
	for s in b.alive:
		if book._enemy(s,team) and (code!="M07" or not s.melee): foes.append(s)
	if foes.is_empty(): return {}
	foes.sort_custom(ordered)
	var card=book.CARDS[code]
	if code=="M03": return _lightning(book,team,foes,card)
	if code=="M08": return _line(book,b,team,foes,card)
	var danger=_breaches(b,team,foes) if code=="M05" else {}
	var best={}
	var high=-1.
	var secondary=-1.
	var seen={}
	for first in foes:
		var p=_plan(team,code,first)
		match code:
			"M04","M07","M10":
				if code=="M10":
					if seen.has(group_id(first)): continue
					seen[group_id(first)]=true
				book._point_spell(b,p,card,first)
			_: book._area_spell(b,p,card)
		if p.targets.is_empty(): continue
		var score=0.
		var tie=0.
		for j in p.targets.size():
			var s=b.soldiers[p.targets[j]]
			var damage=mini(p.damage[j],s.hp)
			match code:
				"M01","M10": score+=damage
				"M02":
					if opening or b.tick==0 or (s.moving and b.tick>=maxi(s.frost_until,maxi(s.pollen_until,s.slowed_until))): score+=1
					tie+=1
				"M04": score+=1
				"M05":
					# A cluster of already rooted attackers must not outscore
					# a still-mobile breach. Count only the capped recipients.
					if danger.is_empty():
						score+=1
					elif danger.has(s.id):
						if b.tick>=s.root_until: score+=1
						tie+=1
				"M06":
					score+=maxf(0.,b.effective_armor(s)-maxf(0.,s.u.armor-18.))
					tie+=1
				"M07":
					if b.tick>=s.silence_until: score+=s.power*s.u.damage/s.interval
				"M09":
					if s.hp*100<=s.max_hp*35: score+=1
					tie+=damage
		if score>high or (score==high and tie>secondary):
			high=score
			secondary=tie
			best=p
		if code=="M04" and high>=mini(foes.size(),card.limit): break
	return best
