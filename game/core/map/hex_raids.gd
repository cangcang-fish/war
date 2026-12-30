extends RefCounted
# A dispatch owns the troops it removes. The campaign resolves combat, then
# calls arrive for a victorious field step or end_order to release a siege.
const Grid=preload("hex_grid.gd")
const Trade=preload("hex_trade.gd")
const AI=preload("../sandbox_ai.gd")
const Legion=preload("../legion.gd")
const Validator=preload("validator.gd")
const CAP=[900,1200,1500]
const MARCH=4
const LEGACY_PACE=2
const KINGDOM_GAP=3

static func _row(n:int,value)->Array:
	var row=[]
	row.resize(n)
	row.fill(value)
	return row

static func setup(w):
	var n=w.parties.size()
	var packs=w.map_snapshot.packs.size()
	var d={next_id=1,fast_from=1,last_round=0,last=_row(n+packs,0),history=[],hostile=[],
		completed=_row(n,0),unlock=_row(n,0),last_city=_row(n,-1),rotor=_row(n,0)}
	for i in n: d.history.append(_row(n+packs,0))
	for i in packs: d.hostile.append(_row(n,false))
	w.hex.dispatch=d
	w.hex.armies=[]

static func declare_hostile(w,city:int,side:int):
	if side<0: return
	for i in w.map_snapshot.packs.size():
		if not city in w.map_snapshot.packs[i]: continue
		var rivals=w.hex.dispatch.hostile[i]
		if rivals[side]: continue
		rivals[side]=true
		var name=w.cities[w.map_snapshot.packs[i][0]].name
		w.note(name+"的兽群开始敌视"+w.cfg.races[side])

# Keep the departed slots empty across full-round refreshes. Even casualties
# stay absent until the expedition is disbanded or reaches its source again.
static func away(w,city_id:int)->Array:
	for a in w.hex.armies:
		if a.pack>=0 and a.origin==city_id: return a.detached.duplicate()
	return []

static func _source(w,a)->int:
	return a.owner if a.owner>=0 else w.parties.size()+a.pack

static func _ready(w,side:int)->bool:
	if side<0: return false
	var p=w.parties[side]
	return not p.out and p.counter<0 and not w.lands(side).is_empty()

static func _busy(w,cell:int,ignore:int=-1)->bool:
	for a in w.hex.armies:
		if a.id!=ignore and a.cell==cell: return true
	return false

static func _crown(w,cell:int)->int:
	for i in w.parties.size():
		var p=w.parties[i]
		if not p.out and p.counter<0 and p.king_hex==cell: return i
	return -1

static func _friendly(w,owner:int,side:int)->bool:
	return owner>=0 and (owner==side or (side>=0 and w.parties[owner].ally==side))

# Old expeditions retain their previous pace, including the journey home.
# The boundary survives reloads. IDs increase even after armies disband.
static func migrate(state):
	if not state.hex is Dictionary: return
	var d=state.hex.get("dispatch")
	if not d is Dictionary or d.has("fast_from"): return
	d.fast_from=d.get("next_id")

static func speed(w,a)->int:
	return MARCH if a.owner>=0 and a.id>=w.hex.dispatch.fast_from else LEGACY_PACE

static func _arrival(w,path:Array,day:int,earliest:int,pace:int)->int:
	var left=0
	for cell in path:
		var cost=int(w.map_snapshot.cells[cell].cost)
		if left<cost:
			day+=1
			left=pace
		left-=cost
	return maxi(day,earliest)

static func eta(w,a)->int:
	if a.returning and a.path.is_empty() and a.home<0: return -1
	if w.hex.pending.get("army")==a.id and w.hex.pending.get("kind")=="siege": return w.cycle
	return _arrival(w,a.path,maxi(w.cycle-1,a.last_move),0 if a.returning else a.earliest,speed(w,a))

static func status(w,a)->String:
	if a.get("blocked",false) or a.stalled>0 or (a.returning and a.home<0): return "道路受阻"
	var day=eta(w,a)
	if a.returning: return "第 %d 轮归队"%day
	if a.path.size()==1 and a.last_move<a.earliest: return "城外待命 · 第 %d 轮攻城"%day
	return "预计第 %d 轮攻城"%day

static func arrive(a):
	if a.path.is_empty(): return
	a.cell=int(a.path.pop_front())
	a.stalled=0

# Cities other than friendly settlements are terminal. A king already
# travelling through the wilderness cannot be targeted by a new order.
static func _routes(w,owner:int,cell:int,ignore:int=-1)->Dictionary:
	var blocked={}
	var stops={}
	for c in w.cities:
		if not _friendly(w,owner,c.owner): stops[c.cell]=true
	for other in w.hex.armies:
		if other.id!=ignore: blocked[other.cell]=true
	for p in w.parties:
		if not p.out and p.counter<0 and p.king<0: blocked[p.king_hex]=true
	blocked.erase(cell)
	stops.erase(cell)
	return Grid.paths(w.map_snapshot,cell,-1,blocked,stops)

static func _home(w,a):
	var options=[a.origin] if a.pack>=0 else w.lands(a.owner)
	var routes=_routes(w,a.owner,a.cell,a.id)
	var best=INF
	a.path=[]
	a.home=-1
	for k in options:
		var c=w.cities[k]
		if c.cell==a.cell:
			a.home=k
			break
		if not routes.has(c.cell): continue
		var route=routes[c.cell]
		if route.cost>=best: continue
		best=route.cost
		a.home=k
		a.path=route.path.duplicate()
	if a.home>=0 and w.cities[a.home].cell==a.cell:
		var c=w.cities[a.home]
		for g in a.troops:
			g.slot=-1
			g.kind="fixed" if a.pack>=0 else "extra"
			if a.pack>=0: c.neutral.append(g)
			else: c.extra.append(g)
		w.hex.armies.erase(a)

static func end_order(w,a,lost_city:bool,send_home:bool):
	if a not in w.hex.armies: return
	if not a.returning and a.victim>=0:
		var d=w.hex.dispatch
		var v=int(a.victim)
		d.unlock[v]=maxi(d.unlock[v],w.cycle+(3 if lost_city else 2))
		d.completed[v]+=1
	if not send_home or a.troops.is_empty() or (a.owner>=0 and not _ready(w,a.owner)) or (a.pack>=0 and w.cities[a.origin].owner!=-1):
		w.hex.armies.erase(a)
		return
	a.returning=true
	a.blocked=false
	if a.last_move<w.cycle: a.steps=0
	a.stalled=0
	a.last_move=w.cycle
	_home(w,a)

# The winner now occupies this tile. The defeated column must give it
# up immediately, even if the usual route to safety is cut off.
static func withdraw(w,a):
	if not a or a not in w.hex.armies: return
	end_order(w,a,false,true)
	if a not in w.hex.armies: return
	if a.home>=0:
		arrive(a)
		if a.path.is_empty(): _home(w,a)
		return
	for cell in Grid.neighbors(w.map_snapshot,a.cell):
		var tile=w.map_snapshot.cells[cell]
		if tile.cost<1 or _busy(w,cell) or _crown(w,cell)>=0: continue
		if tile.city>=0 and not _friendly(w,a.owner,w.cities[tile.city].owner): continue
		a.cell=cell
		_home(w,a)
		return
	end_order(w,a,false,false)

static func reconcile(w):
	for a in w.hex.armies.duplicate():
		if a.troops.is_empty() or (a.owner>=0 and not _ready(w,a.owner)) or (a.pack>=0 and w.cities[a.origin].owner!=-1):
			end_order(w,a,false,false)
		elif a.returning:
			if a.home<0 or w.cities[a.home].owner!=a.owner: _home(w,a)
		elif w.cities[a.origin].owner!=a.owner or w.cities[a.target].owner!=a.victim or (a.victim>=0 and (not _ready(w,a.victim) or _friendly(w,a.owner,a.victim))):
			end_order(w,a,false,true)
		elif a.pack>=0 and w.lands(a.victim).size()<=1:
			end_order(w,a,false,true)

static func _cut(w,a,cell:int)->bool:
	if _busy(w,cell,a.id): return true
	var c=int(w.map_snapshot.cells[cell].city)
	if c>=0 and c!=(a.home if a.returning else a.target) and not _friendly(w,a.owner,w.cities[c].owner): return true
	if c>=0 and c!=a.target and _crown(w,cell)>=0 and not _friendly(w,a.owner,_crown(w,cell)): return true
	var guard=_crown(w,cell)
	return c<0 and guard>=0 and (a.returning or _friendly(w,a.owner,guard))

static func _move(w,a,departing=false)->Dictionary:
	if a.last_move>=w.cycle: return {}
	a.last_move=w.cycle
	a.steps=0
	a.blocked=false
	var left=speed(w,a)
	var rerouted=false
	while not a.path.is_empty() and left>0:
		var next=int(a.path[0])
		var cost=int(w.map_snapshot.cells[next].cost)
		if cost>left: break
		var city=int(w.map_snapshot.cells[next].city)
		var guard=_crown(w,next)
		# Leave the gate on the path, even on a one-step mission. Waiting
		# for a warning to expire never counts as an impassable round.
		if not a.returning and city==a.target and (departing or w.cycle<a.earliest):
			a.stalled=0
			return {}
		if cost<=0 or _cut(w,a,next) or (departing and city<0 and guard>=0):
			a.blocked=true
			if rerouted: break
			rerouted=true
			if a.returning:
				_home(w,a)
				if a.home<0 or a not in w.hex.armies: return {}
			else:
				var alternatives=_routes(w,a.owner,a.cell,a.id)
				var goal=w.cities[a.target].cell
				if not alternatives.has(goal): break
				a.path=alternatives[goal].path.duplicate()
			a.blocked=false
			continue
		if not a.returning and not departing:
			if city==a.target: return {army=a.id,target=next,kind="siege",victim=a.victim}
			if city<0 and guard>=0 and not _friendly(w,a.owner,guard):
				return {army=a.id,target=next,kind="field",victim=guard}
		if not w.trails.has(a.id): w.trails[a.id]=[a.cell]
		arrive(a)
		a.steps+=1
		w.trails[a.id].append(a.cell)
		left-=cost
		if a.returning and a.path.is_empty():
			_home(w,a)
			return {}
	if a.blocked and a.steps==0 and not a.returning:
		a.stalled+=1
		if a.stalled>=2: end_order(w,a,false,true)
	return {}

static func _garrison(w,c,pack:bool)->float:
	if pack:
		if c.rank<4: return 1.
		# Core cities keep at least 60% of the original healthy roster.
		var full=0.
		for code in w._lineup(c): full+=w.db.units[code].price
		return full*.60
	var needed=0.
	var guards=w.guard_rules.realm[w.cfg.codes[c.local]]
	# A newly purchased level only adds its fixed guard next round.
	for i in range(c.level-int(c.up==w.cycle)): needed+=w.db.units[guards[i]].price
	if w.duel and w.cfg.start[c.owner]==c.id: needed+=w.db.units[guards[1]].price
	return maxf(0.,needed-w.power(c.fixed))

# JSON unit tiers can be floats (e.g. 2.0). Array membership treats them
# differently from integers. Use the same integral range at muster and load.
static func _pack_tier(unit)->bool:
	return Validator.number(unit.get("tier"),1,4)

# Try every possible head of the formation. Greedily spending the entire
# allowance on one high-tier troop could otherwise reject a legal sortie.
static func _muster(w,c,pack:bool,victim:int)->Array:
	var size=w.parties.size()
	var count=0 if victim<0 else int(w.hex.dispatch.completed[victim])
	var first=count==0 and victim>=0
	var pool=c.neutral.duplicate() if pack else c.extra.duplicate()
	if not pack and w.parties[c.owner].king==c.id: pool.append_array(w.parties[c.owner].army)
	var minimum=1 if pack else (2 if first or victim<0 else 3)
	var maximum=3 if first else size+3
	var budget=w.power(pool)-_garrison(w,c,pack)
	if victim>=0: budget=minf(budget,minf(CAP[size-2],420.+160.*count))
	if budget<200. and not pack and victim>=0: return []
	var choices=[]
	for g in pool:
		var u=w.db.units[g.code]
		if (first and u.tier>=4) or (pack and not _pack_tier(u)): continue
		if g.hp.is_empty() or g.kind=="king": continue
		var strength=Legion.strength(g,w.db)
		if strength>0 and strength<=budget: choices.append([strength,g])
	if choices.size()<minimum: return []
	choices.sort_custom(func(a,b): return a[0]>b[0] if a[0]!=b[0] else a[1].id<b[1].id)
	var best=[]
	var power=0.
	var floor_power=200. if first and not pack else 0.
	for i in choices.size():
		if pack and not choices[i][1].code.begins_with("N"): continue
		var selected=[choices[i][1]]
		var total=choices[i][0]
		for j in choices.size():
			if i==j or selected.size()>=maximum: continue
			var value=total+choices[j][0]
			if value>budget: continue
			var slots=minimum-selected.size()-1
			var remaining=budget-value
			var k=choices.size()-1
			while slots>0 and k>j:
				if k!=i:
					remaining-=choices[k][0]
					slots-=1
				k-=1
			if slots>0 or remaining<0.: continue
			total=value
			selected.append(choices[j][1])
		if selected.size()>=minimum and total>=floor_power and total>power:
			power=total
			best=selected
	return best

static func _home_threat(w,side:int)->bool:
	for a in w.hex.armies:
		if not a.returning and a.victim==side: return true
	for i in w.parties.size():
		if not _ready(w,i) or _friendly(w,side,i): continue
		if w.map_snapshot.cells[w.parties[i].king_hex].district==side: return true
	return false

static func _preference(w,side:int,c,role:String,defense:float)->float:
	match role:
		"vanguard": return -Grid.distance(w.map_snapshot,w.parties[side].king_hex,c.cell)
		"settler":
			if c.owner<0: return 3.
			return 1. if c.rank==2 else 0.
		"warden": return 1. if w.map_snapshot.cells[c.cell].district==side else 0.
		"oath":
			var ally=w.parties[side].ally
			var distance=999
			for k in w.lands(ally if ally>=0 else side):
				distance=mini(distance,Grid.distance(w.map_snapshot,w.cities[k].cell,c.cell))
			return -distance
		"raider": return -defense
		"rival": return w.lands(c.owner).size() if c.owner>=0 else 0.
	return 0.

static func _better(a,b)->bool:
	if a.viable!=b.viable: return a.viable
	if a.preference!=b.preference: return a.preference>b.preference
	if a.repeat_city!=b.repeat_city: return not a.repeat_city
	if a.eta!=b.eta: return a.eta<b.eta
	if a.delta!=b.delta: return a.delta>b.delta
	if a.id!=b.id: return a.id<b.id
	return a.origin<b.origin

# Outside the pack's own holdings, harassment reaches the nearest
# frontier only. The route cannot pass through a third district.
static func _near_pack(m,pack:int,k:int,path:Array)->bool:
	if k in m.packs[pack]: return true
	var goal=m.nodes[k].district
	var local=[]
	for city in m.packs[pack]: local.append(m.nodes[city].district)
	for step in path:
		var district=m.cells[step].district
		if district!=goal and district not in local: return false
	return true

static func _offers(w,src:int,occupied:Dictionary,record:Dictionary)->Array:
	var n=w.parties.size()
	var d=w.hex.dispatch
	var pack=src-n if src>=n else -1
	var side=src if pack<0 else -1
	var force=side>=0
	var role=w.parties[side].get("sandbox_role","") if force else ""
	var home_only=role=="warden" and _home_threat(w,side)
	var offers=[]
	var origins=w.lands(side) if force else [w.map_snapshot.packs[pack][0]]
	var gap=KINGDOM_GAP if force else n+4
	var next_order=d.last[src]+gap if d.last[src]>0 else 1
	var cooldown=w.cycle<next_order
	if not force and (cooldown or not d.hostile[pack].has(true)):
		record.reason="发令间隔" if cooldown else "未被激怒"
		return []
	for k in origins:
		var origin=w.cities[k]
		if _busy(w,origin.cell): continue
		if force:
			if origin.extra.is_empty() and w.parties[side].king!=k: continue
		elif origin.owner!=-1 or origin.neutral.is_empty(): continue
		if record.reason=="无兵": record.reason="无路或没有合法目标"
		var paths=_routes(w,side,origin.cell)
		var groups={}
		for c in w.cities:
			var v=int(c.owner)
			if _friendly(w,side,v) or not paths.has(c.cell) or c.id==k: continue
			if home_only and w.map_snapshot.cells[c.cell].district!=side: continue
			if occupied.has(c.id): continue
			if v<0:
				if not force: continue
			else:
				if not _ready(w,v): continue
				# On the last protected round we may hold one idle kingdom.
				# These proposals never participate in this round's auctions.
				var day=w.cycle+int(force and v==w.player and d.unlock[v]==w.cycle+1)
				if day<next_order or day<d.unlock[v]:
					if v==w.player: record.reason="保护期" if day<d.unlock[v] else "发令间隔"
					continue
				if v==w.player and not force and w.cycle<n+2:
					record.reason="兽群尚未开放"
					continue
				if not force:
					if not d.hostile[pack][v] or c.id in w.map_snapshot.starts or w.lands(v).size()<=1: continue
					if not _near_pack(w.map_snapshot,pack,c.id,paths[c.cell].path): continue
			if not groups.has(v): groups[v]=_muster(w,origin,not force,v)
			var troops=groups[v]
			if troops.is_empty():
				if v==w.player: record.reason="兵源不足"
				continue
			var path=paths[c.cell].path
			var defense=w.power(w.defense(c))
			var attack=w.power(troops)
			if not force and attack<1.2*defense:
				if v==w.player: record.reason="兽群兵力不足"
				continue
			if v<0 and attack<defense: continue
			var earliest=w.cycle+(2 if v>=0 else 1)
			var preference=_preference(w,side,c,role,defense) if force else float(c.id in w.map_snapshot.packs[pack])
			offers.append({src=src,owner=side,pack=pack,id=c.id,victim=v,origin=k,path=path,
				troops=troops,earliest=earliest,eta=_arrival(w,path,w.cycle-1,earliest,MARCH if force else LEGACY_PACE),delta=attack-defense,
				preference=preference,repeat_city=v>=0 and d.last_city[v]==c.id,viable=attack>=defense})
	var targets={}
	for bid in offers:
		if not targets.has(bid.victim): targets[bid.victim]={}
		targets[bid.victim][bid.id]=true
	for bid in offers:
		if targets[bid.victim].size()==1: bid.repeat_city=false
	offers.sort_custom(_better)
	return offers

static func _launch(w,bid):
	var d=w.hex.dispatch
	var c=w.cities[bid.origin]
	var a={id=d.next_id,owner=bid.owner,pack=bid.pack,origin=c.id,target=bid.id,
		victim=bid.victim,cell=c.cell,path=bid.path.duplicate(),troops=[],issued=w.cycle,
		earliest=bid.earliest,last_move=w.cycle-1,steps=0,blocked=false,returning=false,home=-1,stalled=0,detached=[]}
	for g in bid.troops:
		if bid.pack>=0:
			c.neutral.erase(g)
			a.detached.append(g.code)
		elif g in c.extra: c.extra.erase(g)
		else: w.parties[bid.owner].army.erase(g)
		g.kind="army"
		g.slot=-1
		a.troops.append(g)
	d.next_id+=1
	w.hex.armies.append(a)
	var v=int(bid.victim)
	if v>=0:
		d.last[bid.src]=w.cycle
		d.history[v][bid.src]=w.cycle
		d.last_city[v]=a.target
		d.rotor[v]=(bid.src+1)%d.last.size()
	return a

# Resolve competing proposals simultaneously. Losers can bid for a different
# kingdom or a free neutral settlement, never for a second city of the winner.
static func _priority(d,bid)->int:
	var v=bid.victim
	if v<0: return bid.src
	var count=d.last.size()
	return int(d.history[v][bid.src])*count+posmod(bid.src-d.rotor[v],count)

static func _issue(w):
	var d=w.hex.dispatch
	var occupied={}
	var defended={}
	var busy={}
	var issued=[]
	var review={cycle=w.cycle,sources={}}
	w.dispatch_review.append(review)
	if w.dispatch_review.size()>32: w.dispatch_review.pop_front()
	for a in w.hex.armies:
		var src=_source(w,a)
		busy[src]=true
		review.sources[src]=_record(w,a,"返程" if a.returning else "在途")
		if not a.returning:
			occupied[a.target]=true
			if a.victim>=0: defended[a.victim]=true
	var pending={}
	var preferred=null
	for src in d.last.size():
		if busy.has(src) or src==w.player: continue
		if src<w.parties.size() and not _ready(w,src):
			review.sources[src]={reason="出局或末城反攻"}
			continue
		var record={reason="无兵"}
		review.sources[src]=record
		var offers=_offers(w,src,occupied,record)
		if offers.is_empty(): continue
		record.reason="已有来袭" if defended.has(w.player) else "竞争落选"
		pending[src]=offers
		if defended.has(w.player): continue
		# The first bid for this victim is already the source's best choice.
		for bid in offers:
			if bid.victim!=w.player: continue
			if preferred==null or (bid.viable and not preferred.viable) or (bid.viable==preferred.viable and _priority(d,bid)<_priority(d,preferred)):
				preferred=bid
			break
	if preferred!=null:
		pending.erase(preferred.src)
		if d.unlock[w.player]>w.cycle:
			review.sources[preferred.src].reason="保护期末轮留兵"
		else:
			issued.append(_launch(w,preferred))
			occupied[preferred.id]=true
			defended[w.player]=true
	# All player-directed proposals have been considered, including those
	# earmarked for the following round. None can enter the second auction.
	while not pending.is_empty():
		var bids={}
		for src in pending:
			for bid in pending[src]:
				if bid.victim==w.player or occupied.has(bid.id) or defended.has(bid.victim): continue
				var key=bid.victim if bid.victim>=0 else -1-bid.id
				if not bids.has(key) or _priority(d,bid)<_priority(d,bids[key]): bids[key]=bid
				break
		if bids.is_empty(): break
		for bid in bids.values():
			issued.append(_launch(w,bid))
			if bid.victim>=0: defended[bid.victim]=true
			occupied[bid.id]=true
			pending.erase(bid.src)
	# All origins are occupied and all troops detached before the first
	# step. Launch order is ascending ID. This pass cannot start combat.
	for a in issued: _move(w,a,true)
	# Write the player's warning last so the six-entry feed cannot bury it.
	for i in range(issued.size()-1,-1,-1):
		var a=issued[i]
		review.sources[_source(w,a)]=_record(w,a,"发令")
		var title=w.cfg.races[a.owner]+"军" if a.owner>=0 else "兽群"
		w.note("%s  %s → %s  ·  %d 团，军力 %d  ·  已走 %d 格，余 %d 格  ·  %s"%[title,w.cities[a.origin].name,w.cities[a.target].name,a.troops.size(),roundi(w.power(a.troops)),a.steps,a.path.size(),status(w,a)])

# Keep a bounded, in-memory record for the developer. No extra save data,
# hidden inventories or messages in the player's six-line history.
static func _record(w,a,reason):
	return {reason=reason,army=a.id,origin=a.origin,target=a.home if a.returning else a.target,
		troops=a.troops.map(func(g):return g.id),steps=a.get("steps",0),remaining=a.path.size(),
		earliest=a.earliest,eta=eta(w,a),blocked=a.get("blocked",false)}

static func _diplomacy(w,side:int):
	if w.living()<3: return
	var p=w.parties[side]
	if not p.has("sandbox_role"): return
	if p.ally>=0:
		if p.king>=0 and AI.may_break(w,w.lands(side).size()): w.pact(p.ally)
		return
	# An AI cannot answer on behalf of a human. Player treaties use the
	# normal explicit diplomacy panel, including its accept/decline step.
	for offset in range(1,w.parties.size()):
		var partner=(side+offset)%w.parties.size()
		if partner==w.player or not _ready(w,partner): continue
		if not w.can_invite(partner) or not AI.willing(w,side,partner,true): continue
		w.pact(partner)
		break

static func _reinforce(w,side:int):
	var p=w.parties[side]
	if p.ap<1: return
	var safe=p.king>=0 and w.cities[p.king].owner==side
	var target=-1
	for a in w.hex.armies:
		if a.returning or a.victim!=side: continue
		if w.map_snapshot.nodes[a.target].district==side: target=a.target
		break
	if safe and (target<0 or target==p.king): return
	# Redeploy within the home district only. A displaced king can also
	# seek refuge in a reachable friendly town, never initiate combat.
	var routes=w.paths_for(side)
	var best=INF
	var route=[]
	for k in w.lands(side):
		var cell=w.cities[k].cell
		if not routes.has(cell) or routes[cell].hostile: continue
		var option=routes[cell]
		var local=true
		for step in option.path:
			if w.map_snapshot.cells[step].district!=side:
				local=false
				break
		if k==target and local:
			route=option.path
			break
		if safe or option.cost>=best: continue
		best=option.cost
		route=option.path
	var previous=p.king_hex
	for cell in route:
		var cost=w.map_snapshot.cells[cell].cost
		if p.ap<cost: break
		w._place(side,cell)
		p.ap-=cost
	if previous!=p.king_hex:
		var place=w.cities[p.king].name if p.king>=0 else "本区野外"
		w.note(w.cfg.races[side]+"国王移防至"+place)

static func _prepare(w,side:int):
	var p=w.parties[side]
	_diplomacy(w,side)
	_reinforce(w,side)
	if p.king>=0 and w.cities[p.king].owner==side:
		for g in p.army:
			if not g.hp.is_empty() and Legion.cost(g,w.db)>0: Legion.supply([g],p,w.db)
		Trade.ai(w,side)

# Each army's own timestamp is the saved cursor. A battle can suspend the
# round here without repeating the same movement or the economic phase.
static func advance(w)->Dictionary:
	if w.hex.dispatch.last_round>=w.cycle: return {}
	reconcile(w)
	for a in w.hex.armies.duplicate():
		if a.last_move>=w.cycle: continue
		var encounter=_move(w,a)
		if not encounter.is_empty(): return encounter
	var saved_turn=w.turn
	for side in w.parties.size():
		if side==w.player or not _ready(w,side): continue
		w.turn=side
		_prepare(w,side)
	w.turn=saved_turn
	reconcile(w)
	_issue(w)
	w.hex.dispatch.last_round=w.cycle
	return {}

static func _numbers(values,n:int,lo:int,hi:int)->bool:
	if not values is Array or values.size()!=n: return false
	for value in values:
		if not Validator.number(value,lo,hi): return false
	return true

# Group identities, templates and per-soldier hit points are validated
# together with all the other garrisons in the campaign's save reader.
static func valid(w)->bool:
	var d=w.hex.get("dispatch")
	var m=w.map_snapshot
	var n=w.parties.size()
	var count=n+m.packs.size()
	if not d is Dictionary or not w.hex.get("armies") is Array: return false
	if not Validator.number(d.get("next_id"),1,9007199254740991): return false
	if not Validator.number(d.get("fast_from"),1,d.next_id): return false
	if not Validator.number(d.get("last_round"),0,w.cycle): return false
	if not _numbers(d.get("last"),count,0,w.cycle): return false
	if not _numbers(d.get("unlock"),n,0,w.cycle+4): return false
	if not _numbers(d.get("rotor"),n,0,count-1): return false
	if not _numbers(d.get("completed"),n,0,w.cycle): return false
	if not _numbers(d.get("last_city"),n,-1,w.cities.size()-1): return false
	if not d.get("history") is Array or d.history.size()!=n: return false
	if not d.get("hostile") is Array or d.hostile.size()!=m.packs.size(): return false
	for row in d.history:
		if not _numbers(row,count,0,w.cycle): return false
	for row in d.hostile:
		if not row is Array or row.size()!=n: return false
		for value in row:
			if not value is bool: return false
	var seen={}
	var sources={}
	var occupied={}
	var victims={}
	for a in w.hex.armies:
		if not a is Dictionary or not a.get("returning") is bool: return false
		if not Validator.number(a.get("id"),1,d.next_id-1) or seen.has(int(a.id)): return false
		if not Validator.number(a.get("owner"),-1,n-1) or a.owner==w.player: return false
		if not Validator.number(a.get("pack"),-1,m.packs.size()-1) or (a.owner<0)==(a.pack<0): return false
		if not Validator.number(a.get("victim"),-1,n-1) or a.victim==a.owner: return false
		if not Validator.number(a.get("origin"),0,w.cities.size()-1): return false
		if not Validator.number(a.get("target"),0,w.cities.size()-1) or a.target==a.origin: return false
		if not Validator.number(a.get("home"),-1,w.cities.size()-1): return false
		if not Validator.number(a.get("issued"),1,w.cycle) or not Validator.number(a.get("last_move"),maxi(w.cycle-1,a.issued),w.cycle): return false
		if not Validator.number(a.get("stalled"),0,1): return false
		if a.get("earliest")!=a.issued+(2 if a.victim>=0 else 1): return false
		var legacy=a.id<d.fast_from
		if a.pack>=0 and a.victim<0: return false
		if a.issued>d.last_round: return false
		if not Validator.number(a.get("steps",0 if legacy else -1),0,speed(w,a)): return false
		if not a.get("blocked",false) is bool: return false
		if a.victim==w.player and (legacy or a.pack>=0) and a.issued<n+2: return false
		if not Validator.number(a.get("cell"),0,m.cells.size()-1) or m.cells[int(a.cell)].cost<1: return false
		if not a.get("troops") is Array or a.troops.is_empty() or a.troops.size()>n+3: return false
		if not a.get("detached") is Array or not a.get("path") is Array: return false
		if a.path.size()>m.cells.size() or not _numbers(a.path,a.path.size(),0,m.cells.size()-1): return false
		var src=_source(w,a)
		if sources.has(src) or occupied.has(int(a.cell)): return false
		seen[int(a.id)]=true
		sources[src]=true
		occupied[int(a.cell)]=true
		if a.pack>=0:
			if a.origin!=m.packs[int(a.pack)][0] or not d.hostile[int(a.pack)][int(a.victim)]: return false
			if a.target in m.starts or w.cities[a.origin].owner!=-1: return false
			if a.detached.size()<a.troops.size() or a.detached.size()>n+3: return false
			var removed=a.detached.duplicate()
			for code in removed:
				if not code is String or not w.db.units.has(code) or not _pack_tier(w.db.units[code]): return false
			for g in a.troops:
				if not g is Dictionary or g.get("code") not in removed: return false
				removed.erase(g.code)
		elif not a.detached.is_empty() or not _ready(w,a.owner): return false
		if not a.returning:
			if a.home!=-1 or a.path.is_empty() or w.cities[a.origin].owner!=a.owner: return false
			if w.cities[a.target].owner!=a.victim: return false
			if a.victim>=0:
				if not _ready(w,a.victim) or _friendly(w,a.owner,a.victim): return false
				if a.pack>=0 and w.lands(a.victim).size()<=1: return false
				if d.last[src]!=a.issued or d.unlock[a.victim]>a.issued: return false
				if victims.has(int(a.victim)) or d.history[int(a.victim)][src]!=a.issued: return false
				victims[int(a.victim)]=true
		elif (a.home<0)!=a.path.is_empty() or (a.home>=0 and w.cities[a.home].owner!=a.owner): return false
		var cursor=int(a.cell)
		var travelled={cursor:true}
		for cell in a.path:
			var k=int(cell)
			if m.cells[k].cost<1 or travelled.has(k) or k not in Grid.neighbors(m,cursor): return false
			travelled[k]=true
			cursor=k
		var end=a.home if a.returning else a.target
		if end>=0 and w.cities[end].cell!=cursor: return false
	return true
