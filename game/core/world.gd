extends RefCounted

const Legion = preload("legion.gd")
const Board = preload("board.gd")
const Roads = preload("map/roads.gd")
const Legacy = preload("map/legacy.gd")
const Validator = preload("map/validator.gd")
const Generator = preload("map/generator.gd")
const Regions = preload("map/regions.gd")
const Sites = preload("map/sites.gd")
const Guards = preload("map/garrisons.gd")
const Shops = preload("map/shops.gd")
const SandboxAI = preload("sandbox_ai.gd")
const LEGACY_SITE_COST = 80
var save_name = "campaign"
var b = Board.new()
var db = b.db
var cfg = db.world
var cities = []
var sites = {}
# One level-V landmark, linked to one fortified city. No phantom city, tax or shortcut.
var lair_gate=-1
var dragon_ready=1
const DRAGON="N11"
var parties = []
var player = 0
var turn = 0
var cycle = 1
var attack = {}
var logbook = []
var ended = -1
var autosave = false
var pending_city = -1
# Volatile target of an order blocked before committing its checkpoint.
# Never serialise it as a paid action or advance the turn on a failed write.
var blocked_order = -1
var last_report = {}
var last_save_error = ""
var next_battle_id = 1
var campaign_seed = 0
var seats = "HOUE"
var map_snapshot={}
const ATLAS_VERSION="atlas-1"
const ATLAS_PREFIX=["S","M","L"]
var layout_id=""
var layout_version=""
var _unknown_layout={}
var economy={}
var roads=Roads.new(0,[])
var first_seat=0
var last_map_error=""
var loaded_backup=false
var trusted_save=""
var round_history=[]
var first_tier_v=[]

# Seed per decision, so saving, replaying or changing a previous battle cannot consume
# another turn's draw. Seat order is fixed NW/NE/SE/SW even in rotation experiments.
func decision_rng(stream:int):
	var rng=RandomNumberGenerator.new()
	rng.seed=(campaign_seed*1000003+cycle*524287+turn*8191+stream*127)&0x7fffffffffffffff
	return rng

func configure(preset):
	if not db.select(preset): return false
	b.dt=1.0/db.rules.ticks
	cfg=db.world.duplicate(true)
	return true

func set_seats(layout):
	seats=layout
	cfg=db.world.duplicate(true)
	for i in 4:
		var index=db.world.codes.find(seats[i])
		for key in ["codes","guards","races"]:
			cfg[key][i]=db.world[key][index]

# Campaign rules apply across unit profiles, including existing Demo saves.
# Keep the original map economy snapshot intact for seed validation.
var turn_rules=db.read("profiles/campaign/turn")
var guard_rules=db.read("profiles/campaign/garrisons_v1")
const DUEL_REVISION=1
var duel=false
var regional_guards=false
var captures={}
var shop_rules=db.read("profiles/campaign/shops_v1")
var sandbox_rules=db.read("profiles/campaign/sandbox_ai_v1")
var specialties=[]

# Presentation only. Neither the logical graph nor its generation stream changes.
func pick_layout():
	if map_snapshot.get("map_version")!=2: return
	var rng=RandomNumberGenerator.new()
	rng.randomize()
	layout_version=ATLAS_VERSION
	layout_id=ATLAS_PREFIX[int(map_snapshot.players)-2]+str(rng.randi_range(1,3))

func _restore_layout(state):
	if not state.has("layout_id") and not state.has("layout_version"): return
	if map_snapshot.map_version==2 and state.get("layout_version")==ATLAS_VERSION:
		var prefix=ATLAS_PREFIX[int(map_snapshot.players)-2]
		if state.get("layout_id") in [prefix+"1",prefix+"2",prefix+"3"]:
			layout_id=state.layout_id
			layout_version=ATLAS_VERSION
			return
	# Keep unrecognised metadata on a subsequent explicit save.
	for key in ["layout_id","layout_version"]:
		if state.has(key): _unknown_layout[key]=state[key]
	push_warning("战役布局未知或规模不符，使用原始地图坐标")

func install_map(snapshot):
	layout_id=""
	layout_version=""
	_unknown_layout={}
	map_snapshot=snapshot.duplicate(true)
	set_seats(map_snapshot.seats)
	economy=map_snapshot.economy.duplicate(true)
	economy.ap=int(turn_rules.ap)
	cfg.start=[]
	for id in map_snapshot.starts: cfg.start.append(int(id))
	cfg.cities=[]
	cfg.local=[]
	for node in map_snapshot.nodes:
		cfg.cities.append(node.name)
		cfg.local.append(node.race)
	cfg.gold=int(economy.gold)
	cfg.ap=int(economy.ap)
	cfg.income=int(economy.per_city)
	cfg.upgrade=economy.upgrade.duplicate()
	roads=Roads.new(map_snapshot.nodes.size(),map_snapshot.edges)

static func duel_tax(count:int)->int:
	return mini(count,2)*80+clampi(count-2,0,4)*60+maxi(count-6,0)*40

func income_for(count:int)->int:
	if count<=0: return 0
	return int(economy.base)+(duel_tax(count) if duel else count*int(economy.per_city))

func income(side:int)->int:
	return income_for(lands(side).size())

func note(message):
	logbook.push_front(message)
	if logbook.size()>6: logbook.pop_back()

# A roadside shop is a feature of an existing undirected edge. No new node,
# ownership or economy state is created, even when upgrading an older save.
const SpellBook=preload("spells.gd")
func shop_edge(zone:int)->bool:
	if zone<0 or map_snapshot.get("map_version")!=2 or zone>=parties.size(): return false
	return zone*12+5 in neighbors(zone*12+2)

func shop_zone(city:int)->int:
	if city<0 or city>=cities.size() or city%12 not in [2,5]: return -1
	var zone=floori(city/12.)
	return zone if shop_edge(zone) else -1

func can_buy_spell(zone:int)->bool:
	if ended>=0 or not attack.is_empty() or pending_city>=0 or blocked_order>=0 or not shop_edge(zone): return false
	var p=parties[turn]
	return not p.out and p.counter<0 and shop_zone(p.king)==zone and Roads.passable(cities[p.king].owner,turn,p.ally)

func buy_spell(zone:int,code:String)->bool:
	if not can_buy_spell(zone) or not SpellBook.CARDS.has(code): return false
	var p=parties[turn]
	var price=SpellBook.CARDS[code].price
	if p.spells.size()>=4 or p.gold<price: return false
	p.spells.append(code)
	p.ledger.magic+=price
	p.gold-=price
	if save(): return true
	p.spells.pop_back()
	p.ledger.magic-=price
	p.gold+=price
	return false

func can_arrange_spells()->bool:
	return db.combat_v2 and player>=0 and turn==player and ended<0 and attack.is_empty() and pending_city<0 and blocked_order<0 and not parties[player].out and parties[player].counter<0

func arrange_spell(source:int,dest:int,replace:bool)->bool:
	if not can_arrange_spells(): return false
	var p=parties[player]
	var edit=SpellBook.new()
	# Stage the two inventories together. Failed saves leave both original
	# arrays intact, including a card that would have been overwritten.
	edit.bind_battle(0,p.spells.duplicate(),[],false,false)
	edit.bind_slots(p.spell_slots.duplicate(),[],open_slots(player),0)
	if not edit.arrange(source,dest,replace): return false
	var hand=p.spells
	var row=p.spell_slots
	p.spells=edit.hands[0]
	p.spell_slots=edit.equipped[0]
	if save(): return true
	p.spells=hand
	p.spell_slots=row
	return false

func valid_spells(stock,maximum=4)->bool:
	if not stock is Array or stock.size()>maximum: return false
	for id in stock:
		if not id is String or not SpellBook.CARDS.has(id): return false
	return true

func ledger():
	return {income=0,recruit=0,upgrade=0,site=0,magic=0,supply=0,stationed=0,attacks=0,conquests=0,defenses=0,holds=0,bought={}}

func start_continent(code:String,map_seed:int,ai_seed:int,layout:String="",generator=null):
	var g=Generator.new(db) if generator==null else generator
	if layout.is_empty(): layout=Generator.seats_for(map_seed)
	var snapshot=g.generate(map_seed,1,layout)
	if snapshot.is_empty() or code.length()!=1 or not layout.contains(code):
		last_map_error="地图未通过校验，原存档保留"
		if not g.failures.is_empty(): last_map_error+=" · "+g.failures.back()
		return false
	return start(layout.find(code),ai_seed,layout,snapshot)

func start_regions(code:String,players:int,map_seed:int,ai_seed:int,sandbox=false):
	if players<2 or players>4 or code.length()!=1 or not db.world.codes.has(code) or map_seed<0 or map_seed>2147483647:
		last_map_error="无效的战役规模、国王或地图种子"
		return false
	# Keep all four recruitment races in the permutation. Only the prefix
	# starts a kingdom. A chosen race outside it swaps with a random seat.
	var layout=Generator.seats_for(map_seed)
	var index=layout.find(code)
	if index>=players:
		var seat=Generator.stream(map_seed,1,31).randi_range(0,players-1)
		var swap=layout[seat]
		layout[seat]=code
		layout[index]=swap
	var snapshot=Regions.generate(db,map_seed,layout,players)
	if snapshot.is_empty():
		last_map_error="分区地图未通过校验，保留了原存档"
		return false
	return start(layout.find(code),ai_seed,layout,snapshot,0,sandbox and players==2,sandbox)

func start(side,match_seed=0,layout="HOUE",snapshot=null,opening=0,small_sandbox=false,new_combat=false):
	last_map_error=""
	if db.combat_v2 and not configure(db.profile): return false
	if not Validator.valid_seats(layout) or not integer_between(opening,0,3) or not integer_between(side,-1,3) or not integer_between(match_seed,0,1073741823):
		last_map_error="无效的座次、先手或种子"
		return false
	if snapshot==null:
		snapshot=Legacy.make(db.world,layout)
	elif snapshot is Dictionary and snapshot.get("variant")=="legacy":
		# Development control: swap just the economy on the unchanged old graph.
		var standard=Legacy.make(db.world,layout)
		var formula=snapshot.get("economy")
		if not autosave and Validator.economy_valid(formula):
			standard.economy=formula
			standard.rules_id="control-20-150-80"
		if snapshot!=standard:
			last_map_error="旧图快照无效"
			return false
	else:
		var regional=snapshot is Dictionary and snapshot.get("map_version")==2
		var issues=Regions.validate_map(snapshot,db) if regional else Validator.validate_map(snapshot,db)
		if not issues.is_empty() or snapshot.seats!=layout:
			last_map_error="地图未通过校验 "+", ".join(issues)
			return false
	if side>=snapshot.starts.size() or opening>=snapshot.starts.size():
		last_map_error="所选势力或先手未参加这场战役"
		return false
	if snapshot.map_version>0:
		if not db.enable_neutrals():
			last_map_error="中立地块或招募配置无效"
			return false
	elif not db.site_defs.is_empty() and not configure(db.profile):
		last_map_error="旧版数值配置无效"
		return false
	if snapshot.map_version==2 and not Guards.valid_catalog(guard_rules,db.units):
		last_map_error="区域守军配置无效"
		return false
	var types=Shops.assign(snapshot,shop_rules,db.units) if snapshot.map_version==2 else []
	if snapshot.map_version==2 and types.is_empty():
		last_map_error="空港与分城兵源配置无效"
		return false
	if new_combat and not db.enable_combat(): return false
	install_map(snapshot)
	duel=small_sandbox and side>=0 and snapshot.map_version==2 and snapshot.players==2
	specialties=types
	regional_guards=snapshot.map_version==2
	captures={}
	sites=Sites.create(snapshot)
	lair_gate=-1
	dragon_ready=1
	first_seat=opening
	campaign_seed=match_seed
	player=side
	turn=0
	cycle=1
	pending_city=-1
	blocked_order=-1
	last_report={}
	next_battle_id=1
	ended=-1
	attack={}
	loaded_backup=false
	round_history=[]
	first_tier_v=[]
	b.serial=0
	cities.clear()
	parties.clear()
	logbook.clear()
	for i in cfg.start.size():
		var army = []
		for u in db.units.values():
			if u.tier==1 and u.id[0]==cfg.codes[i]: army.append(b.make_group(u.id))
		if campaign_seed:
			var rng=decision_rng(40+i)
			for j in range(army.size()-1,0,-1):
				var target=rng.randi_range(0,j)
				var temp=army[j]
				army[j]=army[target]
				army[target]=temp
		parties.append({army=army,hand={},spells=[],gold=cfg.gold,ledger=ledger(),tax_base=0,tax_lands=0,taken={},repeat_count=0,king=int(cfg.start[i]),king_slot=-1,ally=-1,invited=false,ap=0,out=false,counter=-1,losses=0})
		if db.combat_v2: parties.back().spell_slots=["","","",""]
	for node in map_snapshot.nodes:
		var i=int(node.id)
		var owner=cfg.start.find(i)
		cities.append({id=i,owner=owner,local=cfg.codes.find(node.race),name=node.name,
			level=int(node.level),fixed=[],extra=[],sold={},up=-1})
	turn=first_seat
	refresh()
	open_turn()
	return true

func refresh():
	for s in sites.values(): s.sold=false
	for c in cities:
		c.fixed=[]
		if regional_guards: c.neutral=[]
		if regional_guards and c.owner<0:
			for code in Guards.lineup(guard_rules,parties.size(),c.id,cfg.codes[c.local],sites):
				c.neutral.append(b.make_group(code,"fixed"))
		else:
			var codes=guard_rules.realm[cfg.codes[c.local]] if regional_guards else cfg.guards[c.local]
			for i in int(c.level):
				c.fixed.append(b.make_group(codes[i],"fixed"))
			if duel and c.owner>=0 and cfg.start[c.owner]==c.id:
				var home=b.make_group(guard_rules.realm[cfg.codes[c.owner]][1],"fixed")
				home.home_guard=true
				c.fixed.append(home)
		c.sold={}

func lands(side):
	var list=[]
	for c in cities:
		if c.owner==side: list.append(c.id)
	return list

func neighbors(k):
	return roads.neighbors(k)

func open_turn():
	var p = parties[turn]
	p.ap=cfg.ap
	p.invited=false
	p.ai_prepared=false
	var count=lands(turn).size()
	var tax=income_for(count)
	p.tax_base=int(economy.base) if count else 0
	p.tax_lands=tax-p.tax_base
	p.gold+=tax
	p.ledger.income+=tax

func record_round():
	if not round_history.is_empty() and round_history.back().cycle==cycle: return
	var row={cycle=cycle,lands=[],five=[],net=[],threat=[]}
	var prior=round_history[round_history.size()-3] if round_history.size()>=3 else null
	for side in parties.size():
		var owned=lands(side)
		row.lands.append(owned.size())
		row.net.append(owned.size()-(int(prior.lands[side]) if prior else 1))
		var tier_v=0
		for k in owned:
			if cities[k].level==5: tier_v+=1
		row.five.append(tier_v)
		var visible=0.0
		for k in neighbors(cfg.start[side]):
			var c=cities[k]
			if c.owner<0 or c.owner==side or c.owner==parties[side].ally: continue
			for g in defense(c): visible+=Legion.strength(g,db)
		row.threat.append(roundi(visible))
	round_history.append(row)

func next(round_cap:int=0):
	if not attack.is_empty() or ended>=0: return
	parties[turn].ap=0
	if parties[turn].counter>=0: eliminate(turn)
	check_end()
	if ended>=0:
		record_round()
		save()
		return
	for i in parties.size():
		turn=(turn+1)%parties.size()
		if turn==first_seat:
			record_round()
			cycle+=1
			# A numerical cutoff must not pay tax, restock, or heal fixed guards
			# for a round which will never be simulated. Live games have no cap.
			if round_cap>0 and cycle>round_cap: return
			refresh()
		if not parties[turn].out:
			open_turn()
			save()
			return

func can_manage(k):
	return ended<0 and attack.is_empty() and k>=0 and k<cities.size() and parties[turn].counter<0 and cities[k].owner==turn

func upgrade(k):
	if not can_manage(k): return false
	var c=cities[k]
	var p=parties[turn]
	if c.owner!=turn or c.up==cycle or c.level>=5 or p.gold<cfg.upgrade[c.level]: return false
	p.ledger.upgrade+=cfg.upgrade[c.level]
	p.gold-=cfg.upgrade[c.level]
	c.up=cycle
	c.level+=1
	if c.level==5 and first_tier_v.is_empty(): first_tier_v=[cycle,k,turn]
	return true

func site_at(k):
	if not integer_between(k,0,cities.size()-1): return {}
	var s=sites.get(str(int(k)))
	if s==null: return {}
	var spec=db.site_defs[int(s.kind)]
	return {name=spec.name,units=spec.units.duplicate(),sold=s.sold}

# Old saves may have an active binding or only a battle record. Prefer the
# explicit gate, then first victory, then a stable fallback for very old maps.
func restore_control():
	for key in sites:
		sites[key].owner=int(cities[int(key)].owner)
	if not has_lair() or lair_gate>=0: return
	var earliest=INF
	for k in Sites.cores(map_snapshot):
		var capture=captures.get(str(k),{})
		if capture.has("battle") and capture.battle<earliest:
			earliest=capture.battle
			lair_gate=k
		elif lair_gate<0 and cities[k].owner>=0:
			lair_gate=k

func has_lair():
	return not sites.is_empty() and Sites.supports_lair(map_snapshot)

func lair_owner():
	return -1 if lair_gate<0 else cities[lair_gate].owner

func dragon_owned(side):
	return Sites.dragon_count(parties[side],cities,side)>0

func specialty(k:int)->String:
	return specialties[k] if k>=0 and k<specialties.size() else ""

func shop_codes(k:int)->Array:
	if k<0 or k>=cities.size(): return []
	var c=cities[k]
	var race=cfg.codes[c.local]
	var kind=specialty(k)
	var codes=[]
	if kind=="":
		for u in db.units.values():
			if u.id[0]==race and u.tier>0 and u.tier<=c.level and not u.get("airborne",false):
				codes.append(u.id)
	else:
		for code in shop_rules.shops[race][kind]:
			if db.units[code].tier<=c.level: codes.append(code)
	return codes

func can_recruit(k:int)->bool:
	return can_manage(k) and (specialties.is_empty() or parties[turn].king==k)

func recruit_cost(_k,code):
	return db.units[code].price

func buy(k,code):
	if not can_manage(k) or not db.units.has(code): return false
	if code!=DRAGON and not can_recruit(k): return false
	var c=cities[k]
	var p=parties[turn]
	var u=db.units[code]
	var cost=recruit_cost(k,code)
	if u.tier<1 or p.gold<cost: return false
	if code==DRAGON:
		if not has_lair() or p.king!=k or k!=lair_gate or cycle<dragon_ready or dragon_owned(turn): return false
		dragon_ready=cycle+3
		note(cfg.races[turn]+" 招募烬天古龙，龙巢第 %d 轮恢复招募"%dragon_ready)
	elif code[0]=="N":
		var offer=site_at(k)
		if offer.is_empty() or p.king!=k or offer.sold or code not in offer.units: return false
		sites[str(int(k))].sold=true
	elif code not in shop_codes(k): return false
	elif u.tier==5:
		if c.sold.has(code): return false
		c.sold[code]=cycle
	p.ledger.recruit+=cost
	p.ledger.bought[code]=p.ledger.bought.get(code,0)+1
	p.gold-=cost
	p.hand[code]=p.hand.get(code,0)+1
	return true

func station(k,code):
	if not can_manage(k) or not db.units.has(code) or db.units[code].tier==0: return false
	var p=parties[turn]
	if cities[k].owner!=turn or p.hand.get(code,0)<1: return false
	p.hand[code]-=1
	p.ledger.stationed+=1
	cities[k].extra.append(b.make_group(code,"extra"))
	return true

func transfer(k,g):
	if not can_manage(k): return false
	var p=parties[turn]
	if cities[k].owner!=turn or p.king!=k: return false
	var from = p.army if g.kind=="army" else cities[k].extra
	if not from.has(g): return false
	from.erase(g)
	g.kind="extra" if g.kind=="army" else "army"
	var dest=p.army if g.kind=="army" else cities[k].extra
	dest.append(g)
	return true

func route_cost(path:Array,prices=[]) -> int:
	if not duel or path.is_empty(): return path.size()
	if prices.is_empty(): prices=roads.supply_prices(turn,cities)
	var total=0
	for k in path: total+=prices[k]
	return total

static func attack_price(owner:int,counter:bool,small:bool)->int:
	return 3 if small and owner>=0 and not counter else 2

func order_label(k:int,order:Dictionary)->String:
	if order.kind=="march":
		if order.cost>1: return "远征借道"
		return "借道盟城" if cities[k].owner>=0 and cities[k].owner!=turn else "行军"
	if order.kind=="counter": return "反攻末城"
	if order.kind=="invade":
		if parties[turn].king==k: return "就地攻城"
		if duel: return "攻中立城" if cities[k].owner<0 else "攻敌城"
		return "攻城" if cities[k].owner<0 else "出兵攻城"
	return order.reason

# Neutral towns have two distinct orders. Siege callers retain the original
# attack quote, even if the cheaper travel order is the only affordable one.
func action_at(k:int,pass_neutral:bool=false)->Dictionary:
	var result={kind="none",cost=0,reason="",legal=false}
	if k<0 or k>=cities.size() or ended>=0 or not attack.is_empty():
		result.reason="当前不可行动"
		return result
	var p=parties[turn]
	var c=cities[k]
	if p.counter>=0:
		if k!=p.counter:
			result.reason="仅可反攻末城"
			return result
		result.kind="counter"
		result.cost=attack_price(c.owner,true,duel)
	elif k==p.king and (c.owner>=0 or pass_neutral):
		result.reason="国王驻地"
		return result
	elif k!=p.king and k not in neighbors(p.king):
		result.reason="未连通"
		return result
	elif (c.owner>=0 or pass_neutral) and Roads.passable(c.owner,turn,p.ally):
		result.kind="march"
		result.cost=route_cost([k])
	else:
		result.kind="invade"
		result.cost=attack_price(c.owner,false,duel)
	if result.kind=="counter" and p.ally>=0 and c.owner==p.ally: result.reason="须先解盟"
	elif p.ap<result.cost: result.reason="行动点不足"
	elif result.kind in ["invade","counter"] and p.army.is_empty() and cards(p)==0: result.reason="缺少随军或手牌"
	else: result.legal=true
	return result

func march(k):
	var order=action_at(k,true)
	if not order.legal or order.kind!="march": return false
	var p=parties[turn]
	p.king=k
	p.ap-=order.cost
	return true

func cards(p):
	var n=0
	for count in p.hand.values(): n+=count
	return n

func defense(c):
	var army=c.get("neutral",[])+c.fixed+c.extra
	if c.owner>=0 and parties[c.owner].king==c.id: army+=parties[c.owner].army
	return army

func king(side):
	var g=b.make_group(cfg.codes[side]+"K","king")
	if side==player: g.slot=int(parties[side].get("king_slot",-1))
	return g

func stronghold(side:int)->int:
	if not duel or side==player or parties[side].counter>=0 or parties[side].out: return -1
	var owned=lands(side)
	if owned.size()==1: return owned[0]
	var capital=cfg.start[side]
	return capital if capital in owned else -1

func threatened_city(side:int)->int:
	var point=stronghold(side)
	if point<0: return -1
	var foe=1-side
	var enemy=parties[foe]
	if enemy.out or enemy.counter>=0: return -1
	# The final edge is a siege. Only an enemy-owned or neutral intermediate
	# town can be crossed by that enemy, irrespective of remaining AP.
	var adjacent=neighbors(enemy.king)
	if point in adjacent: return point
	for hop in adjacent:
		if Roads.passable(cities[hop].owner,foe,-1) and point in neighbors(hop): return point
	return -1

func protected_cards(side:int)->int:
	return mini(2,cards(parties[side])) if threatened_city(side)>=0 else 0

func ordinary_reserve(side):
	if duel: return clampi(lands(side).size()-8,1,6)
	if living()>2:
		return int(cfg.ai.get("front_reserve",1)) if lands(side).size()>=cfg.ai.get("reserve_threshold",8) else 1
	return clampi(lands(side).size()-int(cfg.ai.reserve_after),1,int(cfg.ai.reserve_cap))

func reserve_count(side):
	if duel and parties[side].counter>=0: return 0
	var base=ordinary_reserve(side)
	return maxi(base,2) if threatened_city(side)>=0 else base

func ai_attack_cards(reverse=false):
	# The attacking king takes one place. Existing groups may overflow into
	# the queue, but cards can only fill genuinely free deployment slots.
	var p=parties[turn]
	var held=cards(p)
	var free=maxi(0,(17 if reverse and not db.combat_v2 else 23)-p.army.size())
	if p.counter>=0: return mini(free,held)
	if duel: return mini(free,maxi(0,held-reserve_count(turn)))
	return mini(free,mini(held,maxi(int(p.army.is_empty()),int(held-reserve_count(turn)))))

# Reserve the first cards in hand order. Projections and deployment use
# the same slice, including when there are several cards of the same type.
func card_slice(side:int,count:int,skip:int=0)->Array:
	var result=[]
	var hand=parties[side].hand
	for code in hand:
		var bypass=mini(skip,int(hand[code]))
		skip-=bypass
		var take=mini(count-result.size(),int(hand[code])-bypass)
		for i in take: result.append(code)
		if result.size()==count: break
	return result

func deploy_ai(side,army,kind,limit,skip=0):
	for code in card_slice(side,maxi(0,limit-army.size()),skip):
		parties[side].hand[code]-=1
		army.append(b.make_group(code,kind))

func relief_count(side:int,k:int,occupied:int)->int:
	var key=k==stronghold(side)
	var pool=cards(parties[side])-(0 if key else protected_cards(side))
	return mini(maxi(0,(24 if db.combat_v2 else 18)-occupied),mini(pool,2 if key else ordinary_reserve(side)))

func first_capture_available(c):
	return regional_guards and c.owner<0 and c.id%12!=0 and not captures.has(str(c.id))

func capture_card(report):
	if report.is_empty(): return ""
	var item=captures.get(str(int(report.city)))
	return item.code if item and item.battle==report.id and item.side==player else ""

# Freeze the candidate list before Legion.resolve changes the surviving units.
# Both the result panel and settlement use this same read-only selection.
func capture_pool():
	if not attack.get("first_capture",false) or b.winner!=int(attack.reverse): return []
	var c=cities[attack.city]
	if not first_capture_available(c): return []
	return Guards.pool(capture_roster(c),b.groups)

func capture_roster(c):
	return c.neutral

func preview_capture():
	if attack.is_empty() or attack.attacker!=player or attack.reverse or b.winner!=0: return ""
	return Guards.draw_card(campaign_seed,attack.city,capture_pool())

func award_capture(c,codes):
	var code=Guards.draw_card(campaign_seed,c.id,codes)
	captures[str(c.id)]={side=turn,battle=attack.id,pool=codes,code=code}
	if code!="":
		var hand=parties[turn].hand
		hand[code]=int(hand.get(code,0))+1
		note("%s首次攻占%s，获得%s ×1"%[cfg.races[turn],c.name,db.units[code].name])

func open_slots(side:int)->int:
	if side<0: return 0
	var level=1
	for c in cities:
		if c.owner==side: level=maxi(level,int(c.level))
	return clampi(level-1,0,4)

func _loadout(side:int)->Array:
	if side<0: return ["","","",""]
	var party=parties[side]
	if side!=player:
		for i in open_slots(side):
			if party.spells.is_empty(): break
			if party.spell_slots[i]=="": party.spell_slots[i]=party.spells.pop_front()
	return party.spell_slots

func bind_battle_site(k:int,reverse:bool,region:String,tile:String):
	if k<0:
		b.site.configure(region,tile,"",-1,0,b.tps)
		return
	var c=cities[k]
	var race=cfg.codes[c.owner if c.owner>=0 else c.local]
	b.site.configure(region,"city",race,0 if reverse else 1,c.level,b.tps)

func invade(k):
	blocked_order=-1
	var action=action_at(k)
	if not action.legal or action.kind not in ["invade","counter"]: return false
	var c=cities[k]
	var p=parties[turn]
	if not save(k):
		blocked_order=k
		return false
	pending_city=-1
	var reverse = player>=0 and c.owner==player
	attack={id=next_battle_id,city=k,attacker=turn,defender=c.owner,reverse=reverse,kind=action.kind,cost=action.cost,
		first_capture=first_capture_available(c),
		defender_hand=parties[c.owner].hand.duplicate() if c.owner>=0 else {}}
	next_battle_id+=1
	var a=[king(turn)]+p.army.duplicate(true)
	var d=defense(c).duplicate(true)
	if c.owner>=0 and parties[c.owner].king==k: d.push_front(king(c.owner))
	if turn!=player: deploy_ai(turn,a,"army",a.size()+ai_attack_cards(reverse),protected_cards(turn))
	if c.owner>=0 and c.owner!=player:
		var limit=24 if db.combat_v2 else 18
		var skip=0
		if duel:
			limit=d.size()+relief_count(c.owner,k,d.size())
			if k!=stronghold(c.owner): skip=protected_cards(c.owner)
		elif living()==2:
			limit=mini(limit,d.size()+reserve_count(c.owner))
		elif cfg.ai.get("front_response",0)>0:
			# A relief force may not consume all the cards being saved for a siege.
			limit=mini(limit,d.size()+int(cfg.ai.front_response))
		deploy_ai(c.owner,d,"extra",limit,skip)
	b.defensive=reverse
	if reverse: b.setup(d,a,parties[player].hand)
	else: b.setup(a,d,p.hand if turn==player else {})
	bind_battle_site(k,reverse,cfg.codes[c.local],"city")
	var stock=parties[c.owner].spells if c.owner>=0 else []
	if reverse: b.magic.bind_battle(attack.id,stock,p.spells,false,true)
	else: b.magic.bind_battle(attack.id,p.spells,stock,turn!=player,c.owner>=0 and c.owner!=player)
	if db.combat_v2:
		var left=c.owner if reverse else turn
		var right=turn if reverse else c.owner
		b.magic.bind_slots(_loadout(left),_loadout(right),open_slots(left),open_slots(right))
	return true

func retreat_from_formation():
	if attack.is_empty() or turn!=player or b.running: return false
	# A summoned troop remains an army unit. Canceling an order must not discard
	# its paid card or spend a remote defender's cards without a fight.
	var p=parties[player]
	p.army=[]
	for g in b.groups:
		if g.team!=0: continue
		if g.kind=="king": p.king_slot=g.slot
		else: p.army.append(g)
	if attack.defender>=0:
		parties[attack.defender].hand=attack.defender_hand
	attack={}
	b.setup([],[],{})
	b.defensive=false
	save()
	return true

func undefended():
	if attack.is_empty() or not attack.reverse or cards(parties[player])>0: return false
	return not b.groups.any(func(g): return g.team==0 and g.kind!="king")

func collect_report():
	var friendly=[]
	var survived={}
	if duel:
		for s in b.alive:
			survived[s.group.id]=survived.get(s.group.id,0)+int(s.hp)
	var losses=[0,0]
	for g in b.groups:
		if g.kind=="king":
			if g.team==0: parties[player].king_slot=g.slot
			continue
		if g.kind=="relief": continue
		losses[g.team]+=g.hp.size()-g.live
		if g.team==0:
			friendly.append({id=g.id,code=g.code,start=g.hp.size(),remaining=g.live,
				xp=g.xp,replaced=g.removed,kind=g.kind,fought=g.fought,entered=g.entered})
			if duel and g.fought and g.live>0 and not g.removed: friendly.back().before_health=survived.get(g.id,0)
	last_report={id=attack.id,city=attack.city,cycle=cycle,defense=attack.reverse,winner=b.winner,
		seconds=b.tick*b.dt,losses=losses,groups=friendly,
		spells=b.magic.used[0].duplicate(),enemy_spells=b.magic.used[1].duplicate()}
	if b.waves: last_report.skills=b.waves.history.duplicate(true)

func complete_report(retained):
	var index={}
	for g in retained: index[g.id]=g
	for line in last_report.groups:
		var g=index.get(line.id)
		if g==null: continue
		line.final=g.code
		line.count=g.hp.size()
		line.new_xp=g.xp
		line.health=Legion.health(g)
		line.cost=0 if g.kind=="fixed" else Legion.cost(g,db)

func finish():
	if attack.is_empty() or b.winner<0: return false
	var c=cities[attack.city]
	var p=parties[turn]
	var old=c.owner
	var participating=player>=0 and (turn==player or attack.reverse)
	if participating: collect_report()
	# Resolve removes the fallen and can change survivors' codes. Keep the entry list first.
	var first=attack.get("first_capture",false) and old<0 and b.winner==0 and first_capture_available(c)
	var pool=capture_pool() if first else []
	var results=Legion.resolve(b,duel)
	if participating: complete_report(results[0])
	if attack.reverse: results.reverse()
	p.army=results[0]
	for g in p.army: g.kind="army"
	c.extra=[]
	c.fixed=[]
	if regional_guards: c.neutral=[]
	if old>=0 and parties[old].king==c.id: parties[old].army=[]
	for g in results[1]:
		if g.kind=="fixed" and regional_guards and old<0: c.neutral.append(g)
		elif g.kind=="fixed": c.fixed.append(g)
		elif g.kind=="army": parties[old].army.append(g)
		else:
			g.kind="extra"
			c.extra.append(g)
	p.ap-=attack.cost
	p.ledger.attacks+=1
	if old>=0: parties[old].ledger.defenses+=1
	if b.winner==int(attack.reverse):
		p.ledger.conquests+=1
		# Stable string keys survive a JSON round trip. Only the faction's
		# own captures are remembered for selecting a different front.
		if not p.has("taken"): p.taken={}
		var gap=cycle-int(p.taken.get(str(c.id),-100))
		p.taken[str(c.id)]=cycle
		var memory=cfg.ai.get("retake_window",0) if map_snapshot.map_version==0 else cfg.ai.get("detach_window",0)
		p.repeat_count=mini(4,int(p.get("repeat_count",0))+1) if gap<=memory else 0
		p.losses=0
		p.king=c.id
		p.counter=-1
		c.owner=turn
		if regional_guards: c.neutral=[]
		if duel: c.fixed=c.fixed.filter(func(g): return not g.get("home_guard",false))
		if first: award_capture(c,pool)
		if sites.has(str(c.id)): sites[str(c.id)].owner=turn
		if lair_gate<0 and has_lair() and c.id in Sites.cores(map_snapshot):
			lair_gate=c.id
		if c.id==lair_gate:
			note(cfg.races[turn]+" 随"+c.name+"取得龙巢")
		# Upgrade limits are per owner's turn. The V shop quota stays with the
		# city until refresh(), even if this is the second conquest this round.
		c.up=-1
		note(cfg.races[turn]+" 占领 "+c.name)
		if old>=0: retreat(old,c.id)
	else:
		if old>=0: parties[old].ledger.holds+=1
		p.losses=mini(5,int(p.get("losses",0))+1)
		note(c.name+" 守住了进攻")
		if p.counter>=0: eliminate(turn)
	attack={}
	# Save the attacker's real remaining AP. Only a failed last-city
	# counter eliminates the actor before the next decision.
	if p.out: p.ap=0
	check_end()
	if ended>=0: record_round()
	save()
	return true

func retreat(side,k):
	var p=parties[side]
	var owned=lands(side)
	if owned.is_empty():
		# Even a visiting king must counter from the fallen last city.
		p.king=k
		if cards(p)>0 or not p.army.is_empty(): p.counter=k
		else: eliminate(side)
		return
	if p.king==k: p.king=roads.closest(k,owned)

func _recall_visitors():
	for side in parties.size():
		var p=parties[side]
		if p.out or p.counter>=0: continue
		var host=cities[p.king].owner
		if Roads.passable(host,side,p.ally): continue
		var home=roads.closest(p.king,lands(side))
		if home<0: continue
		p.king=home
		note(cfg.races[side]+" 结束借道，返回"+cities[home].name)

func eliminate(side):
	var p=parties[side]
	if p.ally>=0: parties[p.ally].ally=-1
	p.ally=-1
	p.out=true
	p.counter=-1

func living():
	var count=0
	for p in parties:
		if not p.out: count+=1
	return count

func check_end():
	if living()<=2:
		for p in parties: p.ally=-1
	_recall_visitors()
	ended=campaign_result(parties,player)
	if ended>=0:
		for p in parties: p.spells.clear()

# A landless king with a final counterattack is still in play.
static func campaign_result(realms,human):
	if human>=0 and realms[human].out: return 4
	var survivor=-1
	for i in realms.size():
		if realms[i].out: continue
		if survivor>=0 or realms[i].counter>=0: return -1
		survivor=i
	return survivor

func save(upcoming=pending_city):
	if not autosave: return true
	if not attack.is_empty(): return false
	last_save_error=""
	if not integer_between(map_snapshot.get("map_version"),0,2):
		last_save_error="地图尚未就绪，保留了上一份存档"
		return false
	var state={version=2,pending=upcoming,report=last_report,next_battle=next_battle_id,profile=db.profile,seed=campaign_seed,seats=seats,player=player,cycle=cycle,turn=turn,cities=cities,parties=parties,serial=b.serial,logbook=logbook,ended=ended}
	state.first_seat=first_seat
	if db.combat_v2: state.combat_revision=2
	if duel:
		state.duel_rules_revision=DUEL_REVISION
		state.mode="sandbox"
		if upcoming>=0:
			var order=action_at(upcoming)
			if not order.legal or order.kind not in ["counter","invade"]:
				last_save_error="待战命令已失效"
				return false
			state.pending_order={target=upcoming,side=turn,owner=cities[upcoming].owner,kind=order.kind,cost=order.cost}
	if map_snapshot.map_version>0:
		state.version=3
		var fields=Regions.FIELDS if map_snapshot.map_version==2 else Validator.FIELDS
		for field in fields: state[field]=map_snapshot.get(field)
		if layout_id!="":
			state.layout_id=layout_id
			state.layout_version=layout_version
		else:
			state.merge(_unknown_layout)
		if not specialties.is_empty(): state.shop_revision=Shops.REVISION
		if regional_guards:
			state.garrison_revision=Guards.REVISION
			state.captures=captures
		state.sites=sites
		state.site_revision=1
		state.lair={gate=lair_gate,ready=dragon_ready}
		state.history=round_history
		state.first_v=first_tier_v
	return write_state(state)

func write_state(state):
	var f=FileAccess.open("user://"+save_name+".json.tmp",FileAccess.WRITE)
	if not f:
		last_save_error="存档目录不可写"
		return false
	var content=JSON.stringify(state,"",false,true)
	f.store_string(content)
	f.flush()
	var ok=f.get_error()==OK
	f.close()
	if not ok:
		last_save_error="存档写入失败"
		return false
	# Only trust the bytes that actually reached disk. A rejected temporary
	# commit must leave both the primary and the previous backup untouched.
	var digest=content.sha256_text()
	var tmp="user://"+save_name+".json.tmp"
	if read_candidate(tmp).get("digest","")!=digest:
		last_save_error="存档校验失败，保留了上一份存档"
		return false
	var dir=DirAccess.open("user://")
	var main=save_name+".json"
	var old="user://"+main
	if dir.file_exists(main):
		# Never rotate a corrupt primary over the last valid backup.
		var verified=(trusted_save!="" and FileAccess.get_sha256(old)==trusted_save)
		if verified or not read_candidate(old).is_empty():
			if dir.rename(main,save_name+".bak")!=OK:
				last_save_error="存档备份失败"
				return false
	if dir.rename(main+".tmp",main)!=OK:
		last_save_error="保存失败，保留了上一份存档"
		return false
	trusted_save=digest
	loaded_backup=false
	return true

func integer_between(value,low,high=9007199254740991):
	return (value is int or value is float) and is_finite(value) and value==floor(value) and value>=low and value<=high

func valid_inventory(stock,library):
	if not stock is Dictionary: return false
	for code in stock:
		if not library.has(code) or library[code].tier==0 or not integer_between(stock[code],0): return false
	return true

func valid_report(report,library,n,serial=9007199254740991,small=false):
	if not report is Dictionary: return false
	if report.is_empty(): return true
	if not report.has_all(["id","city","cycle","defense","winner","seconds","losses","groups"]): return false
	if not integer_between(report.city,0,n-1) or not integer_between(report.winner,0,2): return false
	if not integer_between(report.cycle,1) or not integer_between(report.id,1) or not report.defense is bool: return false
	if not (report.seconds is float or report.seconds is int) or not is_finite(report.seconds) or report.seconds<0: return false
	if not report.losses is Array or report.losses.size()!=2 or not report.groups is Array: return false
	for amount in report.losses:
		if not integer_between(amount,0): return false
	var seen={}
	var losses=0
	for row in report.groups:
		if not row is Dictionary or not row.has_all(["id","code","start","remaining","kind","replaced","fought","entered"]): return false
		if not row.code is String or not library.has(row.code) or not integer_between(row.id,1,serial) or seen.has(int(row.id)): return false
		seen[int(row.id)]=true
		if not row.kind is String or row.kind not in ["army","fixed","extra"]: return false
		if not row.replaced is bool or not row.fought is bool or not row.entered is bool: return false
		var unit=library[row.code]
		if unit.tier<=0 or not integer_between(row.get("xp",0),0,unit.tier): return false
		if not integer_between(row.start,1,unit.count) or not integer_between(row.remaining,0,row.start): return false
		losses+=int(row.start-row.remaining)
		if row.has("final"):
			if row.replaced or row.remaining==0 or not row.final is String or not library.has(row.final): return false
			if not row.has_all(["count","new_xp","cost"]): return false
			var after=library[row.final]
			if not integer_between(row.count,1,after.count) or not integer_between(row.new_xp,0,after.tier) or not integer_between(row.cost,0): return false
			if row.has("health") and not integer_between(row.health,row.count,row.count*after.hp): return false
			if row.final==row.code:
				if row.count!=row.remaining: return false
			elif row.final!=unit.next or row.kind=="fixed" or not row.fought or row.new_xp!=0: return false
			elif small:
				if not row.entered or row.get("xp",0)!=unit.tier: return false
				if not integer_between(row.get("before_health"),row.remaining,row.remaining*unit.hp): return false
				var hp=Legion.promotion_health(unit,after,int(row.before_health))
				if row.get("health")!=hp or row.count!=ceili(float(hp)/after.hp): return false
				if row.cost!=Legion.supply_fee(after,hp): return false
			elif row.count!=after.count: return false
	return losses==report.losses[0]

func validate_state(state,library,snapshot):
	if not state is Dictionary or not integer_between(state.get("version"),1,3): return false
	if not snapshot is Dictionary or not snapshot.has_all(Validator.FIELDS) or not snapshot.nodes is Array: return false
	var n=snapshot.nodes.size()
	# V1 and a two-player V2 map both have 24 cities. Only the validated
	# snapshot identifies the active seats. All four races still supply troops.
	var regional=snapshot.map_version==2
	if regional and not integer_between(snapshot.get("players"),2,4): return false
	var side_count=int(snapshot.players) if regional else 4
	for key in ["cycle","turn","player","serial","ended","cities","parties","logbook"]:
		if not state.has(key): return false
	if not state.cities is Array or not state.parties is Array or not state.logbook is Array: return false
	if state.cities.size()!=n or state.parties.size()!=side_count: return false
	if not integer_between(state.turn,0,side_count-1) or not integer_between(state.player,0,side_count-1): return false
	if not SandboxAI.valid_parties(state.parties,state.player,regional,sandbox_rules): return false
	var small=state.has("duel_rules_revision")
	if small:
		if not integer_between(state.duel_rules_revision,DUEL_REVISION,DUEL_REVISION): return false
		if state.version!=3 or state.get("mode")!="sandbox" or not regional or side_count!=2: return false
		if not state.has("shop_revision") or not state.parties[1-int(state.player)].has("sandbox_role"): return false
		if n!=24 or snapshot.starts.size()!=2 or snapshot.starts[0]!=0 or snapshot.starts[1]!=12: return false
	elif state.has("pending_order") or state.get("mode")=="sandbox": return false
	if not integer_between(state.get("first_seat",0),0,side_count-1): return false
	if not integer_between(state.ended,-1,4) or not integer_between(state.cycle,1) or not integer_between(state.serial,1): return false
	if not integer_between(state.get("seed",0),0,1073741823) or not integer_between(state.get("pending",-1),-1,n-1): return false
	var report=state.get("report",{})
	if not integer_between(state.get("next_battle",1),1) or not valid_report(report,library,n,state.serial,small): return false
	var modern=state.has("combat_revision")
	if modern and (not regional or not integer_between(state.combat_revision,2,2)): return false
	var allowed_casts=4+floori(float(report.get("seconds",0))/8.) if modern else 4
	if not valid_spells(report.get("spells",[]),allowed_casts) or not valid_spells(report.get("enemy_spells",[]),allowed_casts): return false
	if not report.is_empty() and (report.cycle>state.cycle or report.id>=state.get("next_battle",1)): return false
	for entry in state.logbook:
		if not entry is String: return false
	var order=state.get("seats","HOUE")
	if not Validator.valid_seats(order) or order!=snapshot.seats: return false
	var revised=state.has("garrison_revision")
	var types=[]
	if state.has("shop_revision"):
		if not revised or state.shop_revision!=Shops.REVISION: return false
		types=Shops.assign(snapshot,shop_rules,library)
		if types.is_empty(): return false
	if revised:
		if not regional or state.garrison_revision!=Guards.REVISION or not state.has("sites"): return false
		if not Guards.valid_catalog(guard_rules,library): return false
	elif state.has("captures"): return false
	var seen={}
	var lists=[]
	var owned=[]
	owned.resize(side_count)
	owned.fill(0)
	for i in n:
		var c=state.cities[i]
		if not c is Dictionary or not c.has_all(["id","owner","local","level","name","up","sold","extra","fixed"]): return false
		if not integer_between(c.id,i,i) or not integer_between(c.owner,-1,side_count-1) or not integer_between(c.level,1,5) or not integer_between(c.local,0,3): return false
		if not integer_between(c.up,-1,state.cycle) or not c.name is String or not valid_inventory(c.sold,library): return false
		if c.owner>=0: owned[int(c.owner)]+=1
		var bonus=small and c.owner>=0 and snapshot.starts[int(c.owner)]==i
		if not c.extra is Array or not c.fixed is Array or c.fixed.size()>c.level+int(bonus): return false
		if c.owner<0 and not c.extra.is_empty(): return false
		if state.version==3:
			var node=snapshot.nodes[i]
			if c.level<node.level or node.name!=c.name or order[int(c.local)]!=node.race: return false
		for code in c.sold:
			if c.level!=5 or code[0]!=order[int(c.local)] or library[code].tier!=5 or c.sold[code]!=state.cycle: return false
			if not types.is_empty() and code not in shop_rules.shops[code[0]][types[i]]: return false
		if revised:
			if not c.get("neutral") is Array: return false
			if c.owner>=0 and not c.neutral.is_empty(): return false
			if c.owner<0 and (not c.fixed.is_empty() or i%12==0): return false
			if c.owner<0: lists.append([c.neutral,"fixed",c,true])
		elif c.has("neutral"): return false
		lists.append([c.extra,"extra"])
		lists.append([c.fixed,"fixed",c])
	for i in side_count:
		var p=state.parties[i]
		if not p is Dictionary or not p.has_all(["king","ally","counter","ap","gold","army","hand","out","invited"]): return false
		if not integer_between(p.king,0,n-1) or not integer_between(p.ally,-1,side_count-1) or p.ally==i or not integer_between(p.gold,0): return false
		if not integer_between(p.counter,-1,n-1) or not integer_between(p.ap,0,int(turn_rules.ap)) or not integer_between(p.get("king_slot",-1),-1,47): return false
		if not valid_spells(p.get("spells",[])): return false
		if modern!=p.has("spell_slots"): return false
		if modern:
			if not p.spell_slots is Array or p.spell_slots.size()!=4: return false
			for code in p.spell_slots:
				if not code is String or (code!="" and not SpellBook.CARDS.has(code)): return false
		if (not regional or state.ended>=0) and not p.get("spells",[]).is_empty(): return false
		if not p.get("ai_prepared",false) is bool: return false
		if p.has("sandbox_role") and p.ally>=0 and not p.has("pact_round"): return false
		if p.has("pact_round") and (not p.has("sandbox_role") or not integer_between(p.pact_round,1,state.cycle)): return false
		if not p.out is bool or not p.invited is bool or not p.army is Array or not valid_inventory(p.hand,library): return false
		# Last tax reflects the start of this side's turn, before conquests or losses.
		if state.version==3 or p.has("tax_base") or p.has("tax_lands"):
			var base=int(snapshot.economy.base)
			var rate=int(snapshot.economy.per_city)
			if not integer_between(p.get("tax_base"),0,base) or not integer_between(p.get("tax_lands"),0,n*rate): return false
			if p.tax_base!=(base if p.tax_lands else 0): return false
			if small:
				var valid_tax=false
				for amount in range(n+1):
					if duel_tax(amount)==p.tax_lands:
						valid_tax=true
						break
				if not valid_tax: return false
			elif int(p.tax_lands)%rate!=0: return false
		if not integer_between(p.get("losses",0),0,5) or not integer_between(p.get("repeat_count",0),0,4): return false
		var taken=p.get("taken",{})
		if not taken is Dictionary: return false
		for key in taken:
			if not key is String or not key.is_valid_int() or key!=str(key.to_int()): return false
			if not integer_between(key.to_int(),0,n-1) or not integer_between(taken[key],1,state.cycle): return false
		if p.has("ledger"):
			if not p.ledger is Dictionary or not valid_inventory(p.ledger.get("bought"),library): return false
			for item in ledger():
				if item=="magic" and not p.ledger.has(item): continue
				if item=="site" and not state.has("sites"):
					if not integer_between(p.ledger.get("site",0),0,0): return false
					continue
				if item!="bought" and not integer_between(p.ledger.get(item),0): return false
		lists.append([p.army,"army"])
	if state.has("site_revision") and (state.site_revision!=1 or not state.has("sites")): return false
	if state.has("sites") and not Sites.valid(state,LEGACY_SITE_COST): return false
	if revised and not Guards.valid_captures(state,guard_rules): return false
	var alive=[]
	for i in side_count:
		var p=state.parties[i]
		if p.ally>=0 and state.parties[int(p.ally)].ally!=i: return false
		if p.out:
			if owned[i] or p.counter>=0 or p.ally>=0: return false
			# finish() commits an unsuccessful AI counter before next() advances.
			if state.turn==i and state.ended<0 and p.ap!=0: return false
			continue
		alive.append(i)
		var home=state.cities[int(p.king)]
		if p.counter<0:
			if not owned[i] or not Roads.passable(int(home.owner),i,int(p.ally)): return false
		elif owned[i] or p.counter!=p.king or home.owner<0 or (p.army.is_empty() and cards(p)==0): return false
	if alive.is_empty(): return false
	if regional and alive.size()<=2:
		for i in alive:
			if state.parties[i].ally>=0: return false
	var expected=campaign_result(state.parties,int(state.player))
	if state.ended!=expected:
		# Older saves could continue against neutral cities or name the conquering AI.
		var old_neutral=state.ended==-1 and expected==state.player and owned[expected]<n
		var old_defeat=not regional and expected==4 and alive.size()==1 and owned[alive[0]]==n and state.ended==alive[0]
		if not (old_neutral or old_defeat): return false
	if state.version==3 and not valid_history(state,n): return false
	if small and state.has("pending_order")!=(state.get("pending",-1)>=0): return false
	if state.get("pending",-1)>=0:
		var p=state.parties[int(state.turn)]
		var k=int(state.pending)
		var city=state.cities[k]
		if p.army.is_empty() and cards(p)==0: return false
		var cost=attack_price(int(city.owner),p.counter>=0,small)
		if city.owner==state.turn or (city.owner>=0 and p.ally==city.owner) or p.ap<cost or p.out or state.ended>=0: return false
		if small:
			var pending=state.pending_order
			if not pending is Dictionary or not pending.has_all(["target","side","owner","kind","cost"]): return false
			if pending.target!=k or pending.side!=state.turn or pending.owner!=city.owner or pending.cost!=cost: return false
			if pending.kind!=("counter" if p.counter>=0 else "invade"): return false
		var graph=Roads.new(n,snapshot.edges)
		var local_siege=city.owner==-1 and k==p.king
		if p.counter>=0:
			if k!=p.counter: return false
		elif not local_siege and k not in graph.neighbors(int(p.king)): return false
	for entry in lists:
		var army=entry[0]
		var guard_tiers={}
		var has_bonus=false
		var neutral=entry.size()==4
		var allowed=[]
		if neutral:
			var id=int(entry[2].id)
			allowed=Guards.lineup(guard_rules,side_count,id,snapshot.nodes[id].race,state.sites)
		for g in army:
			if not g is Dictionary or not g.has_all(["id","code","kind","xp","hp","slot"]): return false
			if not g.code is String or not library.has(g.code) or not g.kind is String or g.kind!=entry[1]: return false
			if not integer_between(g.id,1,state.serial) or seen.has(int(g.id)): return false
			seen[int(g.id)]=true
			var u=library[g.code]
			if not integer_between(g.slot,-1,47 if modern else 53) or not integer_between(g.xp,0,u.tier): return false
			if g.has("home_guard"):
				if not small or neutral or g.kind!="fixed" or has_bonus or g.xp!=0: return false
				if not g.home_guard is bool or not g.home_guard: return false
				var host=entry[2]
				if host.owner<0 or snapshot.starts[int(host.owner)]!=host.id: return false
				if g.code!=guard_rules.realm[order[int(host.owner)]][1]: return false
				has_bonus=true
			elif neutral:
				if g.xp!=0 or g.code not in allowed: return false
				allowed.erase(g.code)
			elif g.kind=="fixed":
				var city=entry[2]
				if g.xp!=0 or g.code[0]!=order[int(city.local)] or u.tier>city.level or guard_tiers.has(u.tier): return false
				if revised and g.code not in guard_rules.realm[g.code[0]]: return false
				guard_tiers[u.tier]=true
			if g.code[0]=="N" and ((g.kind=="fixed" and not neutral) or g.xp!=0): return false
			if u.tier<=0 or not g.hp is Array or g.hp.is_empty() or g.hp.size()>u.count: return false
			for hp in g.hp:
				if not integer_between(hp,1,u.hp): return false
	if not Sites.valid_lair(state): return false
	return true

func valid_history(state,n:int):
	var history=state.get("history",[])
	if not history is Array or history.size()>state.cycle: return false
	var side_count=state.parties.size()
	var previous=0
	for row in history:
		if not row is Dictionary or not integer_between(row.get("cycle"),previous+1,state.cycle): return false
		previous=row.cycle
		for key in ["lands","five","net","threat"]:
			if not row.get(key) is Array or row[key].size()!=side_count: return false
			for v in row[key]:
				if not integer_between(v,-n if key=="net" else 0,99999999 if key=="threat" else n): return false
	var first=state.get("first_v",[])
	return first is Array and (first.is_empty() or (first.size()==3 and integer_between(first[0],1,state.cycle) and integer_between(first[1],0,n-1) and integer_between(first[2],0,side_count-1)))

func read_candidate(path:String)->Dictionary:
	if not FileAccess.file_exists(path): return {}
	var parser=JSON.new()
	var content=FileAccess.get_file_as_string(path)
	if parser.parse(content)!=OK: return {}
	var state=parser.data
	if not state is Dictionary or not integer_between(state.get("version"),1,3): return {}
	var profile=state.get("profile","original")
	if not profile is String: return {}
	var candidate=preload("catalog.gd").new("original")
	if profile!=candidate.profile and not candidate.select(profile): return {}
	var layout=state.get("seats","HOUE")
	if not Validator.valid_seats(layout): return {}
	var snapshot={}
	if state.version==3:
		if not integer_between(state.get("map_version"),1,2) or not state.has_all(["profile","seed","next_battle","pending","report"]): return {}
		var regional=state.map_version==2
		var fields=Regions.FIELDS if regional else Validator.FIELDS
		if not state.has_all(fields): return {}
		for field in fields: snapshot[field]=state[field]
		if regional:
			# Only old V1 saves predate parcels. Missing V2 ownership or stock
			# is corruption, never a reason to generate a replacement map.
			if not state.has_all(["sites","lair","first_seat","history","first_v"]): return {}
			if not Regions.validate_map(snapshot,candidate).is_empty(): return {}
			snapshot.players=int(snapshot.players)
		elif not Validator.validate_map(snapshot,candidate).is_empty(): return {}
		# Old v3 files cannot contain neutral units. Validate them against their
		# original catalogue before restoring attached sites.
		if state.has("sites") and not candidate.enable_neutrals(): return {}
	else:
		snapshot=Legacy.make(candidate.world,layout)
		# Never reuse a recorded battle ID when migrating a missing counter.
		if not state.has("next_battle") and state.get("report") is Dictionary and integer_between(state.report.get("id"),1):
			state.next_battle=int(state.report.id)+1
	# A catalogue can contain the dragon even where the map cannot. Reject
	# impossible hand, ledger, garrison and report entries before restoration.
	if state.has("combat_revision") and not candidate.enable_combat(): return {}
	if not Sites.supports_lair(snapshot): candidate.units.erase(DRAGON)
	if not state.has("shop_revision"):
		for id in candidate.units.keys():
			if candidate.units[id].get("airborne",false): candidate.units.erase(id)
	if not validate_state(state,candidate.units,snapshot): return {}
	if state.version==3 and not state.has("sites") and not candidate.enable_neutrals(): return {}
	return {state=state,snapshot=snapshot,profile=profile,digest=content.sha256_text()}

func restore_groups(army):
	# JSON numbers are floats. Keep live IDs and new Board IDs the same key type.
	for group in army:
		for key in ["id","xp","slot"]: group[key]=int(group[key])
		for i in group.hp.size(): group.hp[i]=int(group.hp[i])

func restore():
	for path in ["user://"+save_name+".json","user://"+save_name+".bak"]:
		var valid=read_candidate(path)
		if valid.is_empty(): continue
		var state=valid.state
		var profile=valid.profile
		var snapshot=valid.snapshot
		if not configure(profile): continue
		if state.version==3 and not db.enable_neutrals(): continue
		if state.has("combat_revision") and not db.enable_combat(): continue
		install_map(snapshot)
		duel=state.has("duel_rules_revision")
		_restore_layout(state)
		specialties=Shops.assign(snapshot,shop_rules,db.units) if state.has("shop_revision") else []
		regional_guards=state.has("garrison_revision")
		captures=state.get("captures",{})
		sites=state.sites if state.has("sites") else Sites.create(snapshot)
		lair_gate=int(state.get("lair",{}).get("gate",-1))
		dragon_ready=int(state.get("lair",{}).get("ready",1))
		for site in sites.values():
			site.kind=int(site.kind)
			site.owner=int(site.owner)
		first_seat=int(state.get("first_seat",0))
		loaded_backup=path.ends_with(".bak")
		trusted_save="" if loaded_backup else valid.digest
		last_save_error=""
		round_history=state.get("history",[]) if state.version==3 else []
		first_tier_v=state.get("first_v",[]) if state.version==3 else []
		campaign_seed=int(state.get("seed",0))
		pending_city=int(state.get("pending",-1))
		blocked_order=-1
		last_report=state.get("report",{})
		next_battle_id=int(state.get("next_battle",1))
		player=int(state.player)
		cycle=int(state.cycle)
		turn=int(state.turn)
		cities=state.cities
		parties=state.parties
		restore_control()
		# Restoring from combat must not leave active soldiers or a bound hand.
		b.setup([],[],{})
		b.defensive=false
		b.serial=int(state.serial)
		ended=int(state.ended)
		logbook=state.logbook
		for c in cities:
			for key in ["id","owner","local","level","up"]: c[key]=int(c[key])
			if regional_guards: restore_groups(c.neutral)
			restore_groups(c.fixed)
			restore_groups(c.extra)
		for p in parties:
			if not p.has("ledger"): p.ledger=ledger()
			if not p.ledger.has("site"): p.ledger.site=0
			if not p.ledger.has("magic"): p.ledger.magic=0
			if not p.has("spells"): p.spells=[]
			for key in ["king","ap","ally","counter","gold"]: p[key]=int(p[key])
			if p.has("pact_round"): p.pact_round=int(p.pact_round)
			restore_groups(p.army)
		attack={}
		# Upgrade a validated pre-victory save in memory, before resuming any siege.
		if ended<0 and campaign_result(parties,player)==player:
			ended=player
			pending_city=-1
		if loaded_backup: note("已从上一次完整存档恢复")
		return true
	last_save_error="主档和备份均不可用，恢复失败"
	return false







