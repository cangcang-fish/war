extends RefCounted

# Only for the reconstructed v4 campaign. All static map data comes from
# the generator, never from the mutable part of the checkpoint.
const Raids=preload("hex_raids.gd")
const Trade=preload("hex_trade.gd")
const Grid=preload("hex_grid.gd")
const Guards=preload("garrisons.gd")
const AI=preload("../sandbox_ai.gd")

static func _groups(w,groups,kind:String,seen:Dictionary)->bool:
	if not groups is Array: return false
	for g in groups:
		if not g is Dictionary or g.get("kind")!=kind or g.get("xp")!=0: return false
		if not w.integer_between(g.get("id"),1,w.b.serial) or seen.has(g.id): return false
		seen[g.id]=true
		if not g.get("code") is String or not w.db.units.has(g.code): return false
		var u=w.db.units[g.code]
		if u.tier<=0 or not w.integer_between(g.get("slot"),-1,47): return false
		if g.has("home_guard") and (kind!="fixed" or not g.home_guard is bool): return false
		if not g.get("hp") is Array or g.hp.is_empty() or g.hp.size()>u.count: return false
		for hp in g.hp:
			if not w.integer_between(hp,1,u.hp): return false
	return true

static func _city(w,c,node,seen:Dictionary)->bool:
	if not c is Dictionary or c.get("id")!=node.id or c.get("cell")!=node.cell: return false
	if c.get("name")!=node.name or c.get("rank")!=node.rank or c.get("local")!=w.cfg.codes.find(node.race): return false
	if c.has("relief_round") and not w.integer_between(c.relief_round,1,w.cycle): return false
	var n=w.parties.size()
	var owned=node.district<n and (node.district!=w.player or node.id==w.cfg.start[w.player])
	if c.get("born_neutral")!=(not owned): return false
	if not w.integer_between(c.get("owner"),-1,n-1) or not w.integer_between(c.get("level"),node.level,5): return false
	if not w.integer_between(c.get("up"),-1,w.cycle) or not c.get("sold") is Dictionary: return false
	for code in c.sold:
		if c.level!=5 or c.sold[code]!=w.cycle: return false
		if code=="T5": continue
		if not w.db.units.has(code) or w.db.units[code].tier!=5 or code not in w.shop_codes(c.id): return false
	if not _groups(w,c.get("fixed"),"fixed",seen) or not _groups(w,c.get("neutral"),"fixed",seen): return false
	if not _groups(w,c.get("extra"),"extra",seen): return false
	# Captures and attrition can leave a city empty until the next refresh.
	if c.owner<0: return c.fixed.is_empty() and c.extra.is_empty()
	return c.neutral.is_empty()

static func _party(w,p,side:int,seen:Dictionary)->bool:
	var m=w.map_snapshot
	if not p is Dictionary or not p.get("out") is bool or not p.get("camped") is bool: return false
	if not p.get("invited") is bool or not p.get("ai_prepared",false) is bool: return false
	if not w.integer_between(p.get("ally"),-1,m.players-1) or p.ally==side: return false
	if side!=w.player and not p.has("sandbox_role"): return false
	if p.has("pact_round") and not w.integer_between(p.pact_round,1,w.cycle): return false
	if not w.integer_between(p.get("king_hex"),0,m.cells.size()-1): return false
	var tile=m.cells[p.king_hex]
	if tile.cost<=0 or p.get("king")!=tile.city or not w.integer_between(p.get("king_slot"),-1,47): return false
	if not w.integer_between(p.get("counter"),-1,m.nodes.size()-1) or not w.integer_between(p.get("ap"),0,w.cfg.ap): return false
	if not w.integer_between(p.get("raid_tax"),0,m.nodes.size()*80) or int(p.raid_tax)%80!=0: return false
	if not w.integer_between(p.get("gold"),0) or not w.integer_between(p.get("tax_cycle"),1,w.cycle): return false
	if not p.out and p.tax_cycle!=w.cycle: return false
	if p.has("relief_purchase") and not w.integer_between(p.relief_purchase,1,w.cycle): return false
	# A previously settled turn retains its old 150 base until the next levy.
	if p.get("tax_base")!=150 and not w.integer_between(p.get("tax_base"),0,80): return false
	var top=m.nodes.size()*80 if p.tax_base==150 else w.income_for(m.nodes.size())-80
	if not w.integer_between(p.get("tax_lands"),0,top if p.tax_base>=80 else 0): return false
	if not w.integer_between(p.get("losses"),0,5) or not w.integer_between(p.get("repeat_count"),0,4): return false
	if not p.get("taken") is Dictionary or not p.get("ledger") is Dictionary: return false
	for key in p.taken:
		if not key is String or str(int(key))!=key or not w.integer_between(int(key),0,m.nodes.size()-1): return false
		if not w.integer_between(p.taken[key],1,w.cycle): return false
	for key in w.ledger():
		if key!="bought" and not w.integer_between(p.ledger.get(key),0): return false
	var ledger=p.ledger
	if ledger.income<p.tax_base+p.tax_lands: return false
	if p.gold+ledger.recruit+ledger.supply+ledger.upgrade+ledger.site+ledger.magic!=300+ledger.income: return false
	if not w.valid_inventory(p.get("hand"),w.db.units) or not w.valid_inventory(p.ledger.get("bought"),w.db.units): return false
	if not _groups(w,p.get("army"),"army",seen): return false
	var landless=w.lands(side).is_empty()
	if p.out: return landless and p.counter<0 and p.ally<0
	if p.counter>=0: return landless and w.can_fight(side)
	return not landless and (p.king<0 or w._friendly(side,w.cities[p.king].owner))

static func _sites(w)->bool:
	var m=w.map_snapshot
	if not w.sites is Dictionary or w.sites.size()!=m.sites.size(): return false
	for key in m.sites:
		var site=w.sites.get(key)
		if not site is Dictionary or site.get("kind")!=m.sites[key].kind or not site.get("sold") is bool: return false
		if site.get("owner")!=w.cities[int(key)].owner: return false
	if not w.captures is Dictionary: return false
	var battles={}
	var first=w.next_battle_id
	var gate=-1
	for c in w.cities:
		var key=str(c.id)
		if not w.captures.has(key):
			if c.born_neutral and c.owner>=0: return false
			continue
		var item=w.captures[key]
		if not c.born_neutral or not item is Dictionary or not w.integer_between(item.get("side"),0,m.players-1): return false
		if not w.integer_between(item.get("battle"),1,w.next_battle_id-1) or battles.has(item.battle): return false
		battles[item.battle]=true
		if m.lair>=0 and c.id in m.cores and item.battle<first:
			gate=c.id
			first=item.battle
		if not item.get("pool") is Array: return false
		var choices=w._lineup(c)
		choices.append_array(Raids.away(w,c.id))
		var previous=""
		for code in item.pool:
			if not code is String or code not in choices or code<=previous: return false
			previous=code
		if item.get("code")!=Guards.draw_card(w.campaign_seed,c.id,item.pool): return false
	return battles.size()==w.captures.size() and w.lair_gate==gate

static func _stock(w,side:int)->bool:
	var p=w.parties[side]
	var available=p.ledger.bought.duplicate()
	var current=p.hand.duplicate()
	# First captures may give a full troop instead of a promotion card.
	for code in available:
		if Trade.previous(w,code)!="": return false
	for item in w.captures.values():
		if item.side==side and item.code!="": available[item.code]=available.get(item.code,0)+1
	var troops=p.army.duplicate()
	for c in w.cities:
		if c.owner==side: troops.append_array(c.extra)
	for a in w.hex.armies:
		if a.owner==side: troops.append_array(a.troops)
	for g in troops:
		if g.code.begins_with("N"): current[g.code]=current.get(g.code,0)+1
	for code in current:
		if current[code]>available.get(code,0): return false
	return current.get("N11",0)<=1

static func _pending(w)->bool:
	var e=w.hex.pending
	var m=w.map_snapshot
	if not e is Dictionary: return false
	if e.is_empty(): return true
	if w.ended>=0 or not w.integer_between(e.get("target"),0,m.cells.size()-1): return false
	var tile=m.cells[e.target]
	if tile.cost<=0 or e.get("kind")!=("siege" if tile.city>=0 else "field"): return false
	if not w.integer_between(e.get("side"),-1,m.players-1) or not w.integer_between(e.get("victim"),-1,m.players-1): return false
	if e.side==e.victim or (e.side>=0 and w._friendly(e.side,e.victim)): return false
	for key in ["army","guard"]:
		if not w.integer_between(e.get(key),-1,w.hex.dispatch.next_id-1) or e[key]==0: return false
	if e.army>=0:
		var a=w.column(e.army)
		if w.hex.phase!="end" or not a or a.owner!=e.side or a.returning or a.last_move!=w.cycle: return false
		if a.issued>=w.cycle or a.get("steps",0)>=Raids.speed(w,a): return false
		if e.guard!=-1 or e.get("cost")!=0 or a.path[0]!=e.target: return false
		if tile.city>=0: return a.target==tile.city and e.victim==a.victim and a.earliest<=w.cycle
		return e.victim>=0 and w.parties[e.victim].king_hex==e.target and not w.parties[e.victim].out
	if e.side<0 or w.parties[e.side].out or not w.can_fight(e.side): return false
	var p=w.parties[e.side]
	if p.counter>=0:
		if w.hex.phase!="counter" or w.hex.cursor!=e.side+1 or p.counter!=tile.city: return false
	elif w.hex.phase!="player" or e.side!=w.player: return false
	if e.get("cost")!=tile.cost or p.ap<tile.cost or e.target not in Grid.neighbors(m,p.king_hex): return false
	var guard=w.occupant(e.target)
	if e.guard!=guard.get("id",-1): return false
	if tile.city>=0: return e.victim==w.cities[tile.city].owner
	if guard: return e.victim==guard.owner
	return e.victim>=0 and w.crown(e.target)==e.victim

static func _report(w)->bool:
	var report=w.last_report
	if not report is Dictionary: return false
	if report.is_empty(): return true
	# The legacy row validator requires a city index. Only this temporary
	# copy uses a placeholder for field battles.
	if report.get("city")==-1:
		report=report.duplicate()
		report.city=0
	if not w.valid_report(report,w.db.units,w.cities.size(),w.b.serial,w.duel): return false
	if report.has("relief"):
		var r=report.relief
		if w.last_report.city<0 or not r is Dictionary or r.get("team")!=int(not report.defense): return false
		if not w.integer_between(r.get("waves"),0,3): return false
		if not w.integer_between(r.get("arrived"),5*r.waves,12*r.waves): return false
		if not w.integer_between(r.get("lost"),0,r.arrived): return false
	if report.id>=w.next_battle_id or report.cycle>w.cycle: return false
	var limit=4+floori(float(report.seconds)/8.)
	return w.valid_spells(report.get("spells"),limit) and w.valid_spells(report.get("enemy_spells"),limit)

static func valid(w)->bool:
	var m=w.map_snapshot
	if not w.integer_between(w.player,0,m.players-1) or w.turn!=w.player: return false
	if not w.integer_between(w.campaign_seed,0,2147483647) or not w.integer_between(w.cycle,1): return false
	if not w.integer_between(w.b.serial,1) or not w.integer_between(w.next_battle_id,1): return false
	if not w.integer_between(w.dragon_ready,1,w.cycle+3) or not w.integer_between(w.ended,-1,4): return false
	if not w.logbook is Array or not w.hex is Dictionary: return false
	for line in w.logbook:
		if not line is String: return false
	if w.hex.get("phase") not in ["player","end","counter"] or not w.integer_between(w.hex.get("cursor"),0,m.players): return false
	if not w.cities is Array or w.cities.size()!=m.nodes.size(): return false
	if not w.parties is Array or w.parties.size()!=m.players: return false
	var seen={}
	for node in m.nodes:
		if not _city(w,w.cities[node.id],node,seen): return false
	for i in m.players:
		if not _party(w,w.parties[i],i,seen): return false
	if not AI.valid_parties(w.parties,w.player,true,w.sandbox_rules): return false
	if not Trade.valid(w) or not Raids.valid(w): return false
	if w.hex.dispatch.last_round!=w.cycle-1: return false
	for a in w.hex.armies:
		if not _groups(w,a.troops,"army",seen): return false
	if not _sites(w): return false
	var purchases=0
	for i in m.players:
		var p=w.parties[i]
		if p.ally>=0 and (w.parties[p.ally].ally!=i or w.living()<3): return false
		if not _stock(w,i) or not w.Recovery.valid(w,i,seen) or not w.Budget.valid_levy(w,p): return false
		purchases+=p.ledger.bought.get("N11",0)
	if purchases==0:
		if w.dragon_ready!=1: return false
	elif w.lair_gate<0 or w.dragon_ready<1+3*purchases: return false
	return w.ended==w.campaign_result(w.parties,w.player) and _pending(w) and _report(w)
