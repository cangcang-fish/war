extends RefCounted

# M01–M10. Both the roadside stall and the hand use these labels and prices.
const CAPACITY=4
const CARDS={
	"M01":{id="M01",name="天降陨石",price=70,kind="双环",short="140 / 70 伤害",color="ff9c49",
		scope="半径 0.35 / 0.90 格  ·  4 + 8 人",detail="内圈最近 4 人各 140，其余最近 8 人各 70。",radius=.90,limit=12,damage=70},
	"M02":{id="M02",name="极寒冰雹",price=50,kind="范围",short="减速 40%",color="7ce8ff",
		scope="半径 1.25 格  ·  最多 16 人",detail="每人 40 伤害，减速 40%，持续 3 秒。",radius=1.25,limit=16,damage=40},
	"M03":{id="M03",name="落雷术",price=30,kind="单兵",short="360 伤害",color="ffdf72",
		scope="锁定 1 名敌兵",detail="对单兵造成 360 伤害，眩晕 0.6 秒。",radius=0.,limit=1,damage=360},
	"M04":{id="M04",name="连锁闪电",price=45,kind="连锁",short="最多 5 跳",color="99c5ff",
		scope="每跳 0.90 格  ·  含首目标最多 6 人",detail="每人 100 伤害，依次跳向最近的未命中敌兵。",radius=.90,limit=6,damage=100},
	"M05":{id="M05",name="荆棘牢笼",price=35,kind="范围",short="定身 1.8 秒",color="99ed78",
		scope="半径 0.65 格  ·  最多 8 人",detail="每人 45 伤害，定身 1.8 秒，贴身仍可攻击。",radius=.65,limit=8,damage=45},
	"M06":{id="M06",name="熔甲弹",price=45,kind="范围",short="护甲 −18",color="ffb143",
		scope="半径 0.80 格  ·  最多 8 人",detail="每人 55 伤害，减甲 18 点，持续 5 秒，最低为 0。",radius=.80,limit=8,damage=55},
	"M07":{id="M07",name="噤弦咒",price=45,kind="远程团",short="禁射 2 秒",color="ebb7ff",
		scope="远程团内距点击处最近的 8 人",detail="每人 60 伤害，2 秒内无法发起远程攻击。",radius=0.,limit=8,damage=60},
	"M08":{id="M08",name="裂地焰刃",price=50,kind="直线",short="85 伤害",color="ff7250",
		scope="最长 3 格  ·  全宽 0.50 格",detail="沿起点到终点选取前 10 人，每人 85 伤害。",radius=.25,limit=10,damage=85},
	"M09":{id="M09",name="血月收割",price=60,kind="范围",short="残血 200",color="ff677e",
		scope="半径 1 格  ·  优先生命比例最低的 6 人",detail="每人 60 伤害，生命不高于 35% 时改为 200。",radius=1.,limit=6,damage=60},
	"M10":{id="M10",name="碎魂天秤",price=75,kind="整团",short="最大生命 16%",color="78f5d8",
		scope="敌团全体在场存活士兵",detail="逐人扣除最大生命的 16%，四舍五入。",radius=0.,limit=0,damage=0}
}
const EPS=.000001
const PICK_RADIUS=.20
const MAX_LINE=3.
const INNER=.35
const Aim=preload("spell_aim.gd")
const TIMES=["开战","首伤","10 秒","每 8 秒"]
const AIM_TEXT={
	"M01":"选择预计实际伤害最高的落点。","M02":"优先未减速的移动敌人，开战看人数。",
	"M03":"优先能击倒的高生命士兵，再找蓄力者。","M04":"从可串联最多敌人的位置起跳。",
	"M05":"优先拦截靠近后排且未定身的敌人，否则找密集处。","M06":"优先能削去最多护甲的位置。",
	"M07":"优先本次能压制最多输出的远程团。","M08":"沿敌兵之间的连线选择命中最多的方向。",
	"M09":"优先最多残血敌人，再比实际伤害。","M10":"逐人扣除溢出后，选择总伤害最高的团。"}
var locked=false
var automatic=false
var equipped=[[],[]]
var unlocked=[0,0]
var spent=[[false,false,false,false],[false,false,false,false]]
var wounded=[-1,-1]
var contact_tick=-1

func bind_slots(left:Array,right:Array,left_count:int,right_count:int):
	automatic=true
	ai=[false,false]
	equipped=[left,right]
	unlocked=[left_count,right_count]

func lock_slots():
	locked=true
	equipped=equipped.duplicate(true)

func arrange(source:int,dest:int,replace=false)->bool:
	if not automatic or locked or dest<0 or dest>=unlocked[0]: return false
	var row=equipped[0]
	if source>=4:
		if source-4>=hands[0].size() or (row[dest]!="" and not replace): return false
		row[dest]=hands[0].pop_at(source-4)
	elif source>=0 and source<unlocked[0] and source!=dest and row[source]!="":
		var swap=row[dest]
		row[dest]=row[source]
		row[source]=swap
	else: return false
	return true

func trigger(b):
	for side in 2:
		if wounded[side]==b.tick: _cast_slot(b,side,1)
		if b.tick==10*b.tps: _cast_slot(b,side,2)
		if b.tick>0 and b.tick%(8*b.tps)==0: _cast_slot(b,side,3)

func first_contact(b):
	# Both armies aim from the same field before any damage is settled.
	for side in 2: _cast_slot(b,side,0)

func _cast_slot(b,side:int,slot:int):
	if slot>=unlocked[side] or spent[side][slot]: return
	if slot!=3: spent[side][slot]=true
	var code:String=equipped[side][slot]
	if code.is_empty(): return
	var plan=Aim.pick(self,b,side,code,slot==0)
	if plan.is_empty(): return
	plan.slot=slot
	_queue(side,code,plan)

# A battle owns its serial numbers. Hands refer directly to faction inventories.
# A confirmed cast removes exactly one slot and never touches the troop hand.
var battle_id=0
var hands=[[],[]]
var ai=[false,false]
var used=[[],[]]
var pending=[]
var events=[]
var _serial=0
var _last_resolved=0

func bind_battle(id:int,left:Array,right:Array,left_ai:bool,right_ai:bool):
	locked=false
	automatic=false
	equipped=[[],[]]
	unlocked=[0,0]
	spent=[[false,false,false,false],[false,false,false,false]]
	wounded=[-1,-1]
	contact_tick=-1
	battle_id=id
	hands=[left,right]
	ai=[left_ai,right_ai]
	used=[[],[]]
	pending.clear()
	events.clear()
	_serial=0
	_last_resolved=0

static func _inside(point:Vector2)->bool:
	return point.is_finite() and point.x>=0. and point.y>=0. and point.x<=8. and point.y<=6.

static func _enemy(s,team:int)->bool:
	return s.team!=team and s.hp>0 and not s.airborne and s.u.tier>0 and s.group.get("kind")!="king"

static func _before(a,b)->bool:
	return Aim.ordered(a,b) if a.u.has("active") else a.id<b.id

static func _nearest(list:Array,point:Vector2,radius:float,exclude:Array=[]):
	var found=null
	var best=(radius+EPS)*(radius+EPS)
	for s in list:
		if s.hp<=0 or s.id in exclude: continue
		var distance=point.distance_squared_to(s.pos)
		if distance<best or (distance==best and (found==null or _before(s,found))):
			best=distance
			found=s
	return found

static func _closer(a,b,point:Vector2)->bool:
	var da=point.distance_squared_to(a.pos)
	var db=point.distance_squared_to(b.pos)
	return _before(a,b) if da==db else da<db

static func _mark(plan:Dictionary,s,amount:int):
	plan.targets.append(s.id)
	plan.positions.append(s.pos)
	plan.damage.append(amount)

# A click on an invalid soldier must not snap through it to a valid neighbour.
# Only subsequent jumps search the filtered enemy pool.
static func _point_spell(b,plan:Dictionary,card:Dictionary,selected=null):
	var first=selected if selected!=null else _nearest(b.alive,plan.point,PICK_RADIUS)
	if first==null or not _enemy(first,plan.team): return
	if card.id=="M03":
		_mark(plan,first,card.damage)
		return
	if card.id=="M07" and first.u.range<2: return
	var candidates=[]
	for s in b.alive:
		if not _enemy(s,plan.team): continue
		if card.id=="M04" or s.group.get("id",s.id)==first.group.get("id",first.id):
			candidates.append(s)
	if card.id=="M04":
		var node=first
		while node!=null:
			_mark(plan,node,card.damage)
			if plan.targets.size()==card.limit: break
			node=_nearest(candidates,node.pos,card.radius,plan.targets)
		return
	candidates.sort_custom(func(a,c): return _closer(a,c,plan.point))
	for s in candidates:
		plan.group_ids.append(s.id)
		if card.id=="M10": _mark(plan,s,roundi(s.max_hp*.16))
		elif plan.targets.size()<card.limit: _mark(plan,s,card.damage)

static func _line_spell(b,plan:Dictionary,card:Dictionary,tip:Vector2,auto_line=false):
	if not auto_line and not _inside(tip): return
	var start:Vector2=plan.point
	var length=minf(start.distance_to(tip),MAX_LINE)
	if length<=EPS: return
	var axis=start.direction_to(tip)
	plan.tip=start+axis*length
	var candidates=[]
	for s in b.alive:
		if not _enemy(s,plan.team): continue
		var offset:Vector2=s.pos-start
		var along=axis.dot(offset)
		if along<-EPS or along>length+EPS or absf(axis.cross(offset))>card.radius+EPS: continue
		candidates.append(s)
	candidates.sort_custom(func(a,c):
		var delta=axis.dot(a.pos-start)-axis.dot(c.pos-start)
		if delta!=0.: return delta<0.
		return _before(a,c) if auto_line else _closer(a,c,start))
	for i in mini(candidates.size(),card.limit): _mark(plan,candidates[i],card.damage)

static func _area_spell(b,plan:Dictionary,card:Dictionary):
	var candidates=[]
	var point:Vector2=plan.point
	var limit_squared:float=(card.radius+EPS)*(card.radius+EPS)
	for s in b.alive:
		if _enemy(s,plan.team) and point.distance_squared_to(s.pos)<=limit_squared:
			candidates.append(s)
	var harvest=card.id=="M09"
	candidates.sort_custom(func(a,c):
		if harvest:
			var diff=a.hp*c.max_hp-c.hp*a.max_hp
			if diff!=0: return diff<0
		return _closer(a,c,point))
	# The outer ring gets eight slots even if the inner four did not fill.
	var inner=0
	for s in candidates:
		var amount:int=card.damage
		if card.id=="M01":
			if inner<4 and point.distance_to(s.pos)<=INNER+EPS:
				inner+=1
				amount=140
			elif plan.targets.size()-inner>=8: break
		elif harvest and s.hp*100<=s.max_hp*35:
			amount=200
		_mark(plan,s,amount)
		if plan.targets.size()==card.limit: break

func preview(b,team:int,code:String,point:Vector2,tip:Vector2=Vector2.INF)->Dictionary:
	var plan={code=code,team=team,point=point,tip=point,targets=[],damage=[],positions=[],group_ids=[]}
	if team not in [0,1] or not CARDS.has(code) or not _inside(point): return plan
	if not b.running or b.winner>=0: return plan
	match code:
		"M03","M04","M07","M10": _point_spell(b,plan,CARDS[code])
		"M08": _line_spell(b,plan,CARDS[code],tip)
		_: _area_spell(b,plan,CARDS[code])
	return plan

func cast(b,team:int,slot:int,code:String,point:Vector2,tip:Vector2=Vector2.INF)->bool:
	if automatic: return false
	if team not in [0,1] or slot<0 or slot>=hands[team].size() or hands[team][slot]!=code: return false
	var plan=preview(b,team,code,point,tip)
	if plan.targets.is_empty(): return false
	hands[team].remove_at(slot)
	_queue(team,code,plan)
	return true

func wall_cast(b,team:int,code:String)->Dictionary:
	var plan=Aim.pick(self,b,team,code)
	if not plan.is_empty():
		plan.from_wall=true
		_queue(team,code,plan)
	return plan

func _queue(team:int,code:String,plan:Dictionary):
	# Fortification spells have no hand slot, inventory cost or card history.
	if not plan.get("from_wall",false): used[team].append(code)
	_serial+=1
	plan.battle_id=battle_id
	plan.serial=_serial
	pending.append(plan)

# All regular attacks for tick T have already fired. Add to their pending
# damage, never invoking ordinary attack procs. The first controlled action
# is at T+1, the last at T+duration. End ticks are exclusive.
func resolve(b):
	for plan in pending:
		if plan.battle_id!=battle_id or plan.serial<=_last_resolved: continue
		_last_resolved=plan.serial
		plan.tick=b.tick
		for i in plan.targets.size():
			var s=b.soldiers[plan.targets[i]]
			s.pending+=plan.damage[i]
			if not s.group.is_empty(): s.group.fought=true
			var start:int=b.tick+1
			match plan.code:
				"M02": s.frost_until=maxi(s.frost_until,start+60)
				"M03": s.stun_until=maxi(s.stun_until,start+12)
				"M05": s.root_until=maxi(s.root_until,start+36)
				"M06": s.shred_until=maxi(s.shred_until,start+100)
				"M07": s.silence_until=maxi(s.silence_until,start+40)
		events.append(plan)
	pending.clear()

# No campaign RNG, hidden orders or enemy hand. The AI aims at visible
# soldiers, sampling a bounded spread of positions on large battlefields.
# It uses the same geometric preview, slot validation and cast queue.
func _choices(b,team:int,code:String,visible:Array)->Array:
	var choices=[]
	var stride=maxi(1,ceili(visible.size()/12.))
	for index in range(0,visible.size(),stride):
		var at:Vector2=visible[index].pos
		for axis in ([Vector2.RIGHT,Vector2.DOWN] if code=="M08" else [Vector2.ZERO]):
			var point:Vector2=(at-axis*1.5).max(Vector2.ZERO)
			var tip:Vector2=(at+axis*1.5).min(Vector2(8,6))
			var plan=preview(b,team,code,point,tip)
			if not plan.targets.is_empty(): choices.append(plan)
	return choices

static func _aim(b,choices:Array,reserved:Dictionary)->Dictionary:
	var best={}
	var high=0.
	for plan in choices:
		var value=0.
		for i in plan.targets.size():
			var id:int=plan.targets[i]
			var s=b.soldiers[id]
			var hp:int=s.hp-reserved.get(id,0)
			if hp<=0: continue
			value+=mini(hp,plan.damage[i])
			if plan.damage[i]>=hp: value+=60.
			elif plan.code=="M06": value+=minf(s.u.armor,18.)
			elif plan.code=="M07" or plan.code=="M03": value+=s.u.atk*.2
			elif plan.code=="M02" or plan.code=="M05": value+=15. if s.moving else 0.
		if value>high:
			high=value
			best=plan
	return best

func think(b):
	# A decision cadence, not a cast cooldown. All four cards may be
	# committed on one step. Control spells wait for a relevant target.
	if b.tick<b.tps or b.tick%10!=0: return
	for side in 2:
		if not ai[side] or hands[side].is_empty(): continue
		var visible=[]
		var shooters=[]
		var wounded=false
		for s in b.alive:
			if not _enemy(s,side): continue
			visible.append(s)
			if s.u.range>=2: shooters.append(s)
			if s.hp*100<=s.max_hp*35: wounded=true
		if visible.is_empty(): continue
		var reserved={}
		var choices={}
		var slot=0
		while slot<hands[side].size():
			var code:String=hands[side][slot]
			if code=="M09" and not wounded and b.tick<6*b.tps:
				slot+=1
				continue
			# Repeated cards see an identical board. Reuse sampled paths and
			# account for damage already committed only when valuing a plan.
			if not choices.has(code):
				choices[code]=_choices(b,side,code,shooters if code=="M07" else visible)
			var plan=_aim(b,choices[code],reserved)
			if plan.is_empty() or not cast(b,side,slot,code,plan.point,plan.tip):
				slot+=1
				continue
			for i in plan.targets.size():
				var id:int=plan.targets[i]
				reserved[id]=reserved.get(id,0)+plan.damage[i]
