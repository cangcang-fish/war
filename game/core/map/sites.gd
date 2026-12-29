extends RefCounted
# A parcel is attached to a city. It is never an extra road node or taxable city.
const Generator = preload("generator.gd")
const Validator = preload("validator.gd")
const FRONTIERS = [3, 9, 15, 21]
const CORES = [5, 11, 17, 23]

static func supports_lair(snapshot):
	# JSON restores whole numbers as floats. Validate them before checking the seat count.
	return snapshot.get("map_version",0)==2 and Validator.number(snapshot.get("players"),3,4)

static func cores(snapshot):
	if snapshot.get("map_version")==3: return snapshot.cores
	if snapshot.get("map_version",0)!=2: return CORES
	var ids=[]
	for i in int(snapshot.players): ids.append(i*12+11)
	return ids

static func dragon_count(p, cities, side):
	var n=int(p.hand.get("N11",0))
	for troop in p.army:
		if troop.code=="N11": n+=1
	for city in cities:
		if city.owner!=side: continue
		for troop in city.extra:
			if troop.code=="N11": n+=1
	return n

# Called after the individual inventories and every army have been checked.
# First-capture awards are validated against the original garrison before this
# check. They add to the stock ceiling without spending a shop slot or gold.
static func valid_stock(state):
	if not state.has("sites"): return true
	for side in state.parties.size():
		var party=state.parties[side]
		var bought=party.get("ledger",{}).get("bought",{})
		var gifts={}
		for capture in state.get("captures",{}).values():
			if capture.side==side and capture.code!="":
				gifts[capture.code]=gifts.get(capture.code,0)+1
		var stock=party.hand.duplicate()
		for troop in party.army:
			if troop.code.begins_with("N"):
				stock[troop.code]=stock.get(troop.code,0)+1
		for city in state.cities:
			if city.owner!=side: continue
			for troop in city.extra:
				if troop.code.begins_with("N"):
					stock[troop.code]=stock.get(troop.code,0)+1
		for code in stock:
			if code.begins_with("N") and stock[code]>bought.get(code,0)+gifts.get(code,0): return false
	return true

static func valid_lair(state):
	if not valid_stock(state): return false
	if not supports_lair(state):
		# Existing v3 writers can emit an empty marker, but never ownership or stock.
		var unused=state.get("lair",{"gate":-1,"ready":1})
		if not unused is Dictionary or unused.get("gate")!=-1 or unused.get("ready")!=1: return false
		for row in state.get("report",{}).get("groups",[]):
			if row.get("code")=="N11" or row.get("final")=="N11": return false
		for i in state.parties.size():
			var party=state.parties[i]
			if party.get("ledger",{}).get("bought",{}).has("N11") or dragon_count(party,state.cities,i)>0: return false
		return true
	if not state.has("sites") or not state.has("lair"): return false
	var lair=state.lair
	if not lair is Dictionary or not Validator.number(lair.get("gate"),-1,state.cities.size()-1): return false
	if not Validator.number(lair.get("ready"),1,state.cycle+3): return false
	if lair.gate!=-1 and (int(lair.gate) not in cores(state) or (not state.has("site_revision") and state.cities[int(lair.gate)].owner<0)): return false
	var purchased=0
	for i in state.parties.size():
		var party=state.parties[i]
		var count=dragon_count(party,state.cities,i)
		var orders=int(party.ledger.bought.get("N11",0))
		if count>1 or count>orders: return false
		purchased+=orders
	if purchased==0: return lair.ready==1
	return lair.ready>=1+3*purchased

static func create(snapshot: Dictionary) -> Dictionary:
	if snapshot.map_version == 0: return {}
	# The map generator uses lanes 1..3. This lane never consumes an AI draw.
	var rng = Generator.stream(int(snapshot.map_seed), int(snapshot.attempt), 4)
	var kinds = [0, 1, 2, 3]
	var sites = {}
	if snapshot.map_version==2:
		for i in range(3,0,-1):
			var j=rng.randi_range(0,i)
			var saved=kinds[i]
			kinds[i]=kinds[j]
			kinds[j]=saved
		# Exactly one local type is omitted from each sector; all four occur globally.
		for region in int(snapshot.players):
			for j in 3:
				var id=region*12+[3,4,8][j]
				sites[str(id)]={kind=kinds[(region+j)%4],owner=-1,sold=false}
			sites[str(region*12+11)]={kind=4,owner=-1,sold=false}
		return sites
	for k in FRONTIERS:
		var kind = kinds.pop_at(rng.randi_range(0, kinds.size() - 1))
		sites[str(k)] = {kind=kind, owner=-1, sold=false}
	for k in CORES:
		sites[str(k)] = {kind=4, owner=-1, sold=false}
	return sites

static func valid(state: Dictionary, cost: int) -> bool:
	# Exact site assignments live in the save. Do not reroll during a load.
	var sites = state.sites
	if state.version!=3 or not sites is Dictionary: return false
	var ids=FRONTIERS+CORES
	if state.map_version==2:
		ids=[]
		for i in state.parties.size():
			for local in [3,4,8,11]: ids.append(i*12+local)
	if sites.size()!=ids.size(): return false
	var claimed = [0, 0, 0, 0]
	var seen = {}
	var coverage=[0,0,0,0]
	for k in ids:
		var s = sites.get(str(k))
		if not s is Dictionary or not s.has_all(["kind", "owner", "sold"]): return false
		if not Validator.number(s.kind, 0, 4) or not Validator.number(s.owner,-1,state.parties.size()-1) or not s.sold is bool: return false
		var kind = int(s.kind)
		if k not in cores(state):
			if kind == 4 or seen.has(kind): return false
			seen[kind] = true
			coverage[kind]+=1
		else:
			if kind!=4: return false
			if state.map_version==2: seen.clear()
		if state.has("site_revision") and s.owner!=state.cities[k].owner: return false
		if s.owner >= 0:
			if s.owner != state.cities[k].owner: return false
			claimed[int(s.owner)] += 1
		if s.sold and state.cities[k].owner < 0: return false
	if coverage.min()<1 or coverage.max()-coverage.min()>1: return false
	for i in state.parties.size():
		var paid = state.parties[i].get("ledger", {}).get("site", -1)
		if not Validator.number(paid, 0 if state.has("site_revision") else claimed[i] * cost, 9007199254740991) or int(paid) % cost != 0: return false
	return true
