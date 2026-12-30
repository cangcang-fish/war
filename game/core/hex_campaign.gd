extends "campaign.gd"

const ROUND_AP=6
const Grid=preload("map/hex_grid.gd")
const Raids=preload("map/hex_raids.gd")
const Trade=preload("map/hex_trade.gd")
const Validate=preload("map/hex_validate.gd")
const Budget=preload("map/hex_budget.gd")
const Recovery=preload("map/hex_recovery.gd")
const Relief=preload("city_relief.gd")
var hex_rules={}
var hex={}
var trails={}
var dispatch_review=[]
var unified=-1
var before_order={}
var save_blocked=false

func _install_hex(snapshot):
	if snapshot.get("map_version")!=3: return false
	if not hex_rules is Dictionary or hex_rules.is_empty(): hex_rules=db.read("profiles/campaign/hex_balance_v1")
	if not hex_rules is Dictionary or hex_rules.get("revision")!=2: return false
	if snapshot.is_empty() or not db.enable_neutrals() or not db.enable_combat(): return false
	map_snapshot=snapshot
	layout_id=snapshot.layout
	layout_version="hex-1"
	set_seats(snapshot.seats)
	duel=snapshot.players==2
	regional_guards=true
	economy={gold=300,base=int(hex_rules.income.base_with_land),ap=ROUND_AP,per_city=60,upgrade=[0,240,400,640,960]}
	cfg.start=snapshot.starts.duplicate()
	cfg.gold=300
	cfg.ap=economy.ap
	cfg.income=economy.per_city
	cfg.upgrade=economy.upgrade.duplicate()
	cfg.cities=[]
	cfg.local=[]
	specialties=[]
	for n in snapshot.nodes:
		cfg.cities.append(n.name)
		cfg.local.append(n.race)
		specialties.append(n.specialty)
	return true

func start_sandbox(code:String,players:int,map_seed:int,ai_seed:int):
	last_map_error="无法创建六角沙盘，已保留原存档"
	if players<2 or players>4 or code.length()!=1 or code not in db.world.codes: return false
	if not SandboxAI.valid_rules(sandbox_rules): return false
	var order=Generator.seats_for(map_seed)
	if order.find(code)>=players:
		var seat=Generator.stream(map_seed,1,31).randi_range(0,players-1)
		order[order.find(code)]=order[seat]
		order[seat]=code
	var variant=ATLAS_PREFIX[players-2]+str(1+map_seed%3)
	var snapshot=Grid.generate(map_seed,order,players,variant)
	for retry in 5:
		if snapshot: break
		snapshot=Grid.generate((map_seed+retry+1)%2147483648,order,players,variant)
	if not _install_hex(snapshot): return false
	player=order.find(code)
	turn=player
	cycle=1
	campaign_seed=ai_seed
	hex={phase="player",cursor=0,pending={}}
	sites=map_snapshot.sites.duplicate(true)
	for i in players:
		var army=[]
		for u in db.units.values():
			if u.tier==1 and u.id[0]==cfg.codes[i]: army.append(b.make_group(u.id))
		var k=cfg.start[i]
		parties.append({army=army,hand={},spells=[],spell_slots=["","","",""],gold=300,ledger=ledger(),recovery=Recovery.empty(),
			tax_base=0,tax_lands=0,taken={},repeat_count=0,king=k,king_hex=map_snapshot.nodes[k].cell,
			king_slot=-1,ally=-1,invited=false,ap=cfg.ap,out=false,counter=-1,losses=0,raid_tax=0,camped=false})
	SandboxAI.deal(parties,player,campaign_seed)
	for n in map_snapshot.nodes:
		var owned=n.district<players and (n.district!=player or n.id==cfg.start[player])
		cities.append({id=n.id,cell=n.cell,rank=n.rank,owner=n.district if owned else -1,born_neutral=not owned,
			local=cfg.codes.find(n.race),name=n.name,level=n.level,fixed=[],neutral=[],extra=[],sold={},up=-1})
	restore_control()
	Trade.setup(self)
	Raids.setup(self)
	_open_round()
	last_map_error=""
	return true

func _lineup(c):
	var race=cfg.codes[c.local]
	var size=parties.size()
	var kind=int(sites.get(str(c.id),{}).get("kind",c.id%4))
	var roles=[["M1"],["M1","R2"],
		[["M1","R2","B2"],["M1","R2","B3"],["M1","M2","R2","B3"]][size-2],
		[["M1","R2","B2","B3"],["M1","R2","R4","B3"],["M1","R2","R4","M4","B3"]][size-2],
		guard_rules.neutral[str(size)][11]][c.rank]
	var troops=[]
	for role in roles:
		if role in ["N09","N10"]: troops.append(role)
		elif role in ["B2","B3"]: troops.append("N%02d"%(2*kind+(1 if role=="B2" else 2)))
		else: troops.append(guard_rules.local[race][role])
	for away in Raids.away(self,c.id): troops.erase(away)
	return troops

func income_for(count:int)->int:
	if map_snapshot.get("map_version")!=3: return super.income_for(count)
	return Budget.due(hex_rules.income,count)

func income(side:int)->int:
	if map_snapshot.get("map_version")!=3: return super.income(side)
	return Budget.quote(self,side).net

func _open_round():
	for s in sites.values(): s.sold=false
	for c in cities:
		c.sold={}
		c.fixed=[]
		c.neutral=[]
		if c.owner<0:
			for code in _lineup(c): c.neutral.append(b.make_group(code,"fixed"))
			continue
		var codes=guard_rules.realm[cfg.codes[c.local]]
		for i in c.level: c.fixed.append(b.make_group(codes[i],"fixed"))
		if duel and cfg.start[c.owner]==c.id:
			var home=b.make_group(codes[1],"fixed")
			home.home_guard=true
			c.fixed.append(home)
	for side in parties.size():
		var p=parties[side]
		if p.out or p.get("tax_cycle",0)==cycle: continue
		var receipt=Budget.quote(self,side)
		p.ap=cfg.ap
		p.invited=false
		p.ai_prepared=false
		p.camped=false
		p.tax_cycle=cycle
		p.levy=receipt.levy
		Recovery.grant(p,receipt)
		p.tax_base=receipt.base
		p.tax_lands=receipt.lands
		p.gold+=receipt.net
		p.ledger.income+=receipt.net
		p.raid_tax=0
	turn=player
	Trade.refresh(self)

func has_lair():
	return super.has_lair() if hex.is_empty() else map_snapshot.lair>=0

func dragon_owned(side):
	if super.dragon_owned(side): return true
	for a in hex.get("armies",[]):
		if a.owner==side and a.troops.any(func(g):return g.code==DRAGON): return true
	return false

func first_capture_available(c):
	if hex.is_empty(): return super.first_capture_available(c)
	return c.born_neutral and c.owner<0 and not captures.has(str(c.id))

func can_manage(k):
	return super.can_manage(k) and (hex.is_empty() or (parties[turn].king==k and Trade.active(self)))

func recruit_cost(k,code):
	if map_snapshot.get("map_version")==3 and Budget.discounted(self,k,code):
		return parties[turn].gold
	return super.recruit_cost(k,code)

func buy(k,code):
	if not hex.is_empty():
		var card=Trade.card_for(self,code)
		if card!="": return Trade.buy_promotion(self,k,card)
		if not db.units.has(code): return false
		var discounted=recruit_cost(k,code)<db.units[code].price
		if not super.buy(k,code): return false
		if discounted: parties[turn].relief_purchase=cycle
		Recovery.acquired(self,turn,code,discounted)
		return true
	return super.buy(k,code)

func station(k,code):
	if not super.station(k,code): return false
	if not hex.is_empty():
		Recovery.deployed(parties[turn],code)
		Recovery.trim(self,turn)
	return true

func camp(ids:Array):
	return Recovery.supply(self,ids,true)

func eliminate(side):
	super.eliminate(side)
	if not hex.is_empty():
		parties[side].recovery.fallen.clear()
		Recovery.trim(self,side)

func neighbors(k):
	if hex.is_empty(): return super.neighbors(k)
	var frontier=[cities[k].cell]
	var seen={cities[k].cell:true}
	var adjacent=[]
	for step in 7:
		var next=[]
		for here in frontier:
			for id in Grid.neighbors(map_snapshot,here):
				var cell=map_snapshot.cells[id]
				if cell.cost<=0 or seen.has(id): continue
				seen[id]=true
				if cell.city>=0: adjacent.append(cell.city)
				else: next.append(id)
		frontier=next
	return adjacent

func _friendly(side,other):
	return other>=0 and (side==other or parties[side].ally==other)

func _place(side,cell):
	parties[side].king_hex=cell
	parties[side].king=map_snapshot.cells[cell].city

func column(id):
	for a in hex.armies:
		if a.id==id: return a
	return {}

func occupant(cell):
	for a in hex.armies:
		if a.cell==cell: return a
	return {}

func crown(cell):
	for i in parties.size():
		if not parties[i].out and parties[i].king_hex==cell: return i
	return -1

func can_fight(side):
	return not parties[side].army.is_empty() or cards(parties[side])>0

func paths_for(side):
	var p=parties[side]
	var blocked={}
	var stops={}
	var armed=can_fight(side)
	for c in cities:
		if _friendly(side,c.owner): continue
		if not armed or (p.counter>=0 and c.id!=p.counter): blocked[c.cell]=true
		else: stops[c.cell]=true
	for a in hex.armies:
		if _friendly(side,a.owner) or not armed or (p.counter>=0 and cities[p.counter].cell!=a.cell): blocked[a.cell]=true
		else: stops[a.cell]=true
	for i in parties.size():
		if i==side or parties[i].out: continue
		var k=parties[i].king_hex
		if parties[i].king>=0: continue
		if _friendly(side,i) or not armed or (p.counter>=0 and cities[p.counter].cell!=k): blocked[k]=true
		else: stops[k]=true
	blocked.erase(p.king_hex)
	stops.erase(p.king_hex)
	var routes=Grid.paths(map_snapshot,p.king_hex,-1,blocked,stops)
	for k in routes: routes[k].hostile=stops.has(k)
	return routes

# Only the final hostile step is reserved for the encounter. Long orders
# end on the last affordable tile and carry no command into the next round.
func walk(side,target):
	var p=parties[side]
	var route=paths_for(side).get(target)
	if not route or route.path.is_empty() or p.ap<=0: return false
	var start=p.king_hex
	for cell in route.path:
		var tile=map_snapshot.cells[cell]
		if tile.cost>p.ap: break
		if cell==target and route.hostile:
			var guard=occupant(cell)
			var victim=cities[tile.city].owner if tile.city>=0 else guard.get("owner",crown(cell))
			hex.pending={target=cell,kind="siege" if tile.city>=0 else "field",side=side,
				victim=victim,army=-1,guard=guard.get("id",-1),cost=tile.cost}
			return true
		_place(side,cell)
		p.ap-=tile.cost
	return start!=p.king_hex

func command(target,expected):
	if not Trade.active(self) or turn!=player or not hex.pending.is_empty(): return false
	if paths_for(player).get(target,{})!=expected: return false
	return walk(player,target)

func _nearest(side,cell):
	var result=-1
	var best=INF
	var paths=Grid.paths(map_snapshot,cell)
	for k in lands(side):
		var dest=cities[k].cell
		var dist=paths.get(dest,{}).get("cost",INF)
		if dist<best:
			best=dist
			result=k
	return result

func _displace(side,cell):
	var home=_nearest(side,cell)
	if not parties[side].army.is_empty() or home<0:
		for dest in Grid.neighbors(map_snapshot,cell):
			var t=map_snapshot.cells[dest]
			if t.cost<=0 or crown(dest)>=0 or not occupant(dest).is_empty(): continue
			if t.city<0 or _friendly(side,cities[t.city].owner):
				_place(side,dest)
				return
	if home>=0: _place(side,cities[home].cell)
	else: eliminate(side)

func _recall_visitors():
	if hex.is_empty(): return super._recall_visitors()
	for i in parties.size():
		var p=parties[i]
		if not p.out and p.king>=0 and not _friendly(i,cities[p.king].owner): _displace(i,p.king_hex)

func pact(side):
	var ok=super.pact(side)
	if not hex.is_empty(): Raids.reconcile(self)
	return ok

func end_orders():
	if hex.phase!="player" or not attack.is_empty() or not hex.pending.is_empty(): return false
	hex.phase="end"
	return true

func advance_phase():
	trails.clear()
	if hex.phase=="end":
		var event=Raids.advance(self)
		if event:
			event.merge({side=column(event.army).owner,cost=0,guard=-1})
			hex.pending=event
			return
		cycle+=1
		_open_round()
		hex.phase="counter"
		hex.cursor=0
	while hex.cursor<parties.size():
		var side=hex.cursor
		hex.cursor+=1
		var p=parties[side]
		if p.out or p.counter<0: continue
		if not can_fight(side) or not walk(side,cities[p.counter].cell):
			eliminate(side)
			check_end()
			Raids.reconcile(self)
			if ended>=0: return
		elif not hex.pending.is_empty(): return
	hex.phase="player"

func engagement_name():
	return "野外交锋" if attack.city<0 else cities[attack.city].name

func _stock(side):
	return parties[side].spells if side>=0 else []

func _battle_king(side:int):
	var g=king(side)
	if attack.involved and side!=player and map_snapshot.get("map_version")==3:
		var final_stats=hex_rules.enemy_king.final_battle_stats[g.code]
		var unit=db.units[g.code].duplicate(true)
		unit.hp=int(final_stats.hp)
		unit.atk=float(final_stats.atk)
		g.battle_unit=unit
		g.hp=[unit.hp]
	return g

func relief_text(c)->String:
	if c.owner<0: return ""
	if c.get("relief_round",-1)==cycle: return "守方城援  ·  本轮已用"
	var entries=[]
	for wave in Relief.plan(self,c): entries.append("%d秒 +%d人"%[wave.seconds,wave.count])
	return "守方城援  ·  "+"   ".join(entries)

# Orders are checkpointed before creating any battle copies. Loading a
# deployment rebuilds it from the same inventory and original troop IDs.
func deploy_pending():
	var e=hex.pending
	before_order=checkpoint()
	var c=map_snapshot.cells[e.target].city
	var left=e.side if e.army<0 else -1
	var right=e.victim if e.guard<0 or c>=0 else -1
	var reverse=right==player
	attack={id=next_battle_id,city=c,attacker=e.side,defender=e.victim,reverse=reverse,
		cost=e.cost,kind=e.kind,first_capture=c>=0 and first_capture_available(cities[c]) and e.side>=0,
		involved=left==player or right==player}
	next_battle_id+=1
	var a=[]
	var d=[]
	if e.army>=0: a=column(e.army).troops.duplicate(true)
	else:
		a=[_battle_king(left)]+parties[left].army.duplicate(true)
		if left!=player: deploy_ai(left,a,"army",24)
	if c>=0:
		d=defense(cities[c]).duplicate(true)
		if right>=0 and parties[right].king==c: d.push_front(_battle_king(right))
	if e.guard>=0: d+=column(e.guard).troops.duplicate(true)
	elif c<0: d=[_battle_king(right)]+parties[right].army.duplicate(true)
	if right>=0 and right!=player:
		deploy_ai(right,d,"extra" if c>=0 else "army",mini(24,d.size()+2))
	b.defensive=reverse and c>=0
	var hand=parties[player].hand if attack.involved else {}
	if reverse:
		b.setup(d,a,hand)
		right=left
		left=player
	else: b.setup(a,d,hand)
	# Mirror the map's district paint. A captured fort changes allegiance
	# immediately, but the surrounding country changes only with all 3 towns.
	var cell=map_snapshot.cells[e.target]
	var first=cell.district*3
	var lord=cities[first].owner
	var united=lord>=0 and cities[first+1].owner==lord and cities[first+2].owner==lord
	var region=cfg.codes[lord] if united else map_snapshot.nodes[first].race
	bind_battle_site(c,reverse,region,cell.kind)
	b.magic.bind_battle(attack.id,_stock(left),_stock(right),left>=0 and left!=player,right>=0 and right!=player)
	b.magic.bind_slots(_loadout(left),_loadout(right),open_slots(left),open_slots(right))

func commit_encounter():
	if hex.is_empty() or attack.is_empty() or attack.get("charged",false): return
	var e=hex.pending
	attack.charged=true
	Recovery.commit(self)
	if attack.city>=0 and b.running:
		var c=cities[attack.city]
		if c.owner>=0 and c.owner==attack.defender and c.get("relief_round",-1)!=cycle:
			c.relief_round=cycle
			b.relief=Relief.new(0 if attack.reverse else 1,Relief.plan(self,c))
	if e.army<0: parties[e.side].ap-=e.cost
	if e.side>=0 and attack.city>=0: Raids.declare_hostile(self,attack.city,e.side)

func retreat_from_formation():
	if hex.is_empty(): return super.retreat_from_formation()
	if attack.is_empty() or attack.reverse or b.running or before_order.is_empty(): return false
	rollback(before_order)
	before_order={}
	hex.pending={}
	if parties[player].counter>=0:
		eliminate(player)
		check_end()
		Raids.reconcile(self)
	save_blocked=not save()
	return true

func _retained(groups):
	var troops=[]
	for g in groups:
		if g.kind=="relief": continue
		var kept={id=g.id,code=g.code,kind=g.kind,hp=g.hp,slot=g.slot,xp=0}
		if g.get("home_guard",false): kept.home_guard=true
		troops.append(kept)
	return troops

func _take(c,side,troops):
	var old=c.owner
	c.owner=side
	c.relief_round=cycle
	c.up=-1
	c.fixed=[]
	c.neutral=[]
	# Undeployed city reserves leave with their original owner.
	if old>=0 and not c.extra.is_empty():
		var dest=_nearest(old,c.cell)
		if dest>=0: cities[dest].extra.append_array(c.extra)
	c.extra=[]
	for g in troops:
		if g.kind=="relief": continue
		g.kind="extra"
		g.slot=-1
		c.extra.append(g)
	if side>=0:
		var district=map_snapshot.nodes[c.id].district
		var start=district*3
		if cities[start].owner==side and cities[start+1].owner==side and cities[start+2].owner==side: unified=district
		parties[side].ledger.conquests+=1
		parties[side].counter=-1
		if lair_gate<0 and has_lair() and c.id in map_snapshot.cores: lair_gate=c.id
		note(cfg.races[side]+" 占领 "+c.name)
	else: note("兽群收复 "+c.name)
	if sites.has(str(c.id)): sites[str(c.id)].owner=side
	if old<0: return
	var p=parties[old]
	if p.king==c.id: _displace(old,c.cell)
	if lands(old).is_empty() and not p.out:
		if p.ally>=0:
			parties[p.ally].ally=-1
			p.ally=-1
		if can_fight(old):
			p.counter=c.id
			p.ap=0
			note(cfg.races[old]+" 将反攻 "+c.name)
		else: eliminate(old)

func _settle_city(e,c,won,attacker,defenders):
	var old=c.owner
	var present=old>=0 and parties[old].king==c.id
	if old>=0: parties[old].ledger.defenses+=1
	if present: parties[old].army=[]
	c.neutral=[]
	c.fixed=[]
	c.extra=[]
	var guard=column(e.guard)
	var detached={}
	if guard:
		for g in guard.troops: detached[g.id]=true
		guard.troops=[]
	for g in defenders:
		if g.kind=="relief": continue
		if detached.has(g.id): guard.troops.append(g)
		elif g.kind=="fixed":
			if old<0: c.neutral.append(g)
			else: c.fixed.append(g)
		elif g.kind=="army" and present: parties[old].army.append(g)
		else:
			g.kind="extra"
			c.extra.append(g)
	if not won:
		if old>=0: parties[old].ledger.holds+=1
		if attacker: Raids.end_order(self,attacker,false,true)
		return
	if attacker and e.side<0 and c.id not in map_snapshot.packs[attacker.pack]:
		parties[old].raid_tax+=80
		note(c.name+" 受到袭扰，下轮从城税中最多抵扣 80 金")
		Raids.end_order(self,attacker,false,true)
		return
	if attacker:
		_take(c,e.side,attacker.troops if e.side>=0 else [])
		Raids.end_order(self,attacker,true,false)
	else:
		_take(c,e.side,[])
		_place(e.side,c.cell)
	if guard: Raids.withdraw(self,guard)

func _settle_field(e,won,draw,attacker,defenders):
	var guard=column(e.guard)
	if guard:
		guard.troops=defenders
		if won: Raids.withdraw(self,guard)
		elif draw: Raids.end_order(self,guard,false,true)
	else:
		for g in defenders: g.kind="army"
		parties[e.victim].army=defenders
		if won or draw: _displace(e.victim,e.target)
	if attacker:
		if won:
			Raids.arrive(attacker)
			attacker.steps=attacker.get("steps",0)+1
		else: Raids.end_order(self,attacker,false,true)
	elif won: _place(e.side,e.target)
	note("野战告捷" if attack.involved and b.winner==0 else ("野战失利" if attack.involved and not draw else "野外交锋结束"))

func capture_roster(c):
	if hex.is_empty(): return super.capture_roster(c)
	var guard=column(hex.pending.guard)
	if guard and guard.pack>=0: return c.neutral+guard.troops
	return c.neutral

func finish():
	if hex.is_empty(): return super.finish()
	if attack.is_empty() or b.winner<0: return false
	var e=hex.pending
	commit_encounter()
	var won=b.winner==int(attack.reverse)
	var first=won and attack.first_capture
	var pool=capture_pool() if first else []
	if attack.involved:
		collect_report()
		if b.relief: last_report.relief=b.relief.report(b.groups)
	Recovery.record(self)
	var results=Legion.resolve(b,false,false)
	if attack.involved: complete_report(results[0])
	if attack.reverse: results.reverse()
	var attackers=_retained(results[0])
	var defenders=_retained(results[1])
	var a=column(e.army)
	if a: a.troops=attackers
	else:
		var p=parties[e.side]
		p.army=attackers
		if not won:
			if p.counter>=0: eliminate(e.side)
			elif p.army.is_empty() and not lands(e.side).is_empty(): _place(e.side,cities[_nearest(e.side,p.king_hex)].cell)
	if e.side>=0:
		parties[e.side].ledger.attacks+=1
	if attack.city>=0:
		var c=cities[attack.city]
		if first:
			turn=e.side
			award_capture(c,pool)
			var code=captures[str(c.id)].code
			if code!="": Recovery.acquired(self,turn,code)
			turn=player
		_settle_city(e,c,won,a,defenders)
	else: _settle_field(e,won,b.winner==2,a,defenders)
	attack={}
	before_order={}
	hex.pending={}
	check_end()
	Raids.reconcile(self)
	for side in parties.size(): Recovery.trim(self,side)
	save_blocked=not save()
	return true

# Keep a single transactional snapshot for map commands. The topology is
# regenerated only on load, never serialized as mutable player state.
func checkpoint():
	return {version=4,map_version=3,ridge_revision=map_snapshot.get("ridge_revision",0),round_ap=cfg.ap,step_cost=Grid.STEP_COST,layout=layout_id,profile=db.profile,map_seed=map_snapshot.map_seed,
		seats=seats,players=parties.size(),player=player,campaign_seed=campaign_seed,cycle=cycle,ended=ended,
		next_battle_id=next_battle_id,serial=b.serial,parties=parties,cities=cities,hex=hex,logbook=logbook,
		sites=sites,captures=captures,lair_gate=lair_gate,dragon_ready=dragon_ready,last_report=last_report}.duplicate(true)

const FIELDS=["player","campaign_seed","cycle","ended","next_battle_id","parties","cities","hex","logbook",
	"sites","captures","lair_gate","dragon_ready","last_report"]

func rollback(state):
	for key in FIELDS: set(key,state[key])
	b.serial=state.serial
	turn=player
	attack={}
	pending_city=-1
	blocked_order=-1

func save(upcoming=pending_city):
	if hex.is_empty(): return super.save(upcoming)
	if not autosave: return true
	if not attack.is_empty(): return false
	last_save_error=""
	return write_state(checkpoint())

static func _numbers(value):
	if value is float and floor(value)==value: return int(value)
	if value is Array:
		for i in value.size(): value[i]=_numbers(value[i])
	elif value is Dictionary:
		for key in value: value[key]=_numbers(value[key])
	return value

# Older deployments stored the unpaid last step at its former price.
# Never change spent AP or charge the king for an independent column.
func _migrate_step_cost(state,snapshot):
	if state.has("step_cost") or not state.hex is Dictionary: return
	var e=state.hex.get("pending")
	if not e is Dictionary or e.get("army")!=-1 or e.get("cost")!=2: return
	if not integer_between(e.get("target"),0,snapshot.cells.size()-1): return
	var tile=snapshot.cells[e.target]
	if tile.kind in ["forest","hill","ford"]: e.cost=tile.cost

func read_candidate(path:String)->Dictionary:
	if not FileAccess.file_exists(path): return {}
	var content=FileAccess.get_file_as_string(path)
	var state=JSON.parse_string(content)
	if not state is Dictionary or state.get("version")!=4: return super.read_candidate(path)
	_numbers(state)
	if state.get("map_version")!=3 or not Validator.valid_seats(state.get("seats")): return {}
	if not state.get("layout") is String or not state.get("profile") is String: return {}
	if not integer_between(state.get("map_seed"),0,2147483647) or not integer_between(state.get("players"),2,4): return {}
	if not integer_between(state.get("serial"),0) or not integer_between(state.get("player"),0,state.players-1): return {}
	for key in FIELDS:
		if not state.has(key): return {}
	if not state.parties is Array or state.parties.size()!=state.players: return {}
	var candidate=get_script().new()
	if not candidate.configure(state.profile): return {}
	var revision=state.get("ridge_revision",0)
	if not integer_between(revision,0,1): return {}
	var snapshot=map_snapshot
	if hex.is_empty() or snapshot.get("ridge_revision",0)!=revision or snapshot.map_seed!=state.map_seed or snapshot.seats!=state.seats or snapshot.players!=state.players or snapshot.layout!=state.layout:
		snapshot=Grid.generate(state.map_seed,state.seats,state.players,state.layout,revision)
	if not candidate._install_hex(snapshot): return {}
	_migrate_step_cost(state,snapshot)
	Raids.migrate(state)
	for p in state.parties:
		if not p is Dictionary: return {}
		if not p.has("tax_cycle"):
			if p.has("recovery") or p.has("levy"): return {}
			p.tax_cycle=state.cycle
			p.recovery=Recovery.empty()
	# Validate against the saved allowance first. A fresh eight-point save
	# can legitimately exceed today's cap. Pre-v05.42 saves had four.
	var previous=state.get("round_ap",4)
	if previous not in [4,8,ROUND_AP]: return {}
	candidate.cfg.ap=previous
	candidate.rollback(state)
	if not Trade.consolidate(candidate) or not Validate.valid(candidate): return {}
	if previous!=ROUND_AP:
		var order=state.hex.pending
		for side in state.parties.size():
			var party=state.parties[side]
			if party.out or party.counter>=0 or state.ended>=0 or state.hex.phase=="end":
				party.ap=mini(party.ap,ROUND_AP)
				continue
			# Preserve spent points and the last step of an accepted attack.
			# commit_encounter charges that step only when combat starts.
			var reserved=order.cost if order.get("army",0)==-1 and order.side==side else 0
			party.ap=maxi(reserved,ROUND_AP-(previous-party.ap))
		state.round_ap=ROUND_AP
	return {state=state,snapshot=snapshot,profile=state.profile,digest=content.sha256_text()}

func restore():
	for path in ["user://"+save_name+".json","user://"+save_name+".bak"]:
		var valid=read_candidate(path)
		if valid.is_empty(): continue
		if valid.state.version!=4:
			hex={}
			return super.restore()
		if not configure(valid.profile) or not _install_hex(valid.snapshot): continue
		rollback(valid.state)
		loaded_backup=path.ends_with(".bak")
		trusted_save="" if loaded_backup else valid.digest
		autosave=true
		save_blocked=false
		last_save_error="主档损坏，已恢复备份" if loaded_backup else ""
		return true
	last_save_error="找不到可读取的战役存档，已保留原文件。"
	return false
