extends RefCounted

const Validator=preload("validator.gd")
const REVISION=1

# Regional defence follows the original city and its habitat, never the
# attacking king's race, the camera layout or the current shop inventory.
static func lineup(rules,players:int,id:int,race:String,sites):
	var local=id%12
	var result=[]
	for role in rules.neutral[str(players)][local]:
		if role in ["B2","B3"]:
			var home=id-local+int(rules.habitat[local])
			var kind=int(sites[str(home)].kind)
			result.append("N%02d"%(kind*2+(1 if role=="B2" else 2)))
		elif role in ["N09","N10"]:
			result.append(role)
		else:
			result.append(rules.local[race][role])
	return result

static func valid_catalog(rules,units):
	if not rules is Dictionary or rules.get("revision")!=REVISION: return false
	for key in ["local","realm","neutral"]:
		if not rules.get(key) is Dictionary: return false
	if not rules.get("habitat") is Array or rules.habitat.size()!=12: return false
	for race in "HOUE":
		var local=rules.local.get(race)
		var fixed=rules.realm.get(race)
		if not local is Dictionary or not fixed is Array or fixed.size()!=5: return false
		for role in ["M1","R1","M2","R2","M3","R3","M4","R4","E5"]:
			var code=local.get(role)
			if not units.has(code) or code[0]!=race or units[code].tier!=int(role[1]): return false
			if role[0]=="R" and units[code].range<2: return false
		for i in 5:
			var code=fixed[i]
			if not units.has(code) or code[0]!=race or units[code].tier!=i+1: return false
			if i in [1,3] and units[code].range<2: return false
	for size in ["2","3","4"]:
		var rows=rules.neutral.get(size)
		if not rows is Array or rows.size()!=12: return false
		for i in 12:
			if not rows[i] is Array or rows[i].is_empty()!=(i==0): return false
			for role in rows[i]:
				if role in ["B2","B3"]:
					if not Validator.number(rules.habitat[i],3,8) or int(rules.habitat[i]) not in [3,4,8]: return false
				elif role not in ["N09","N10"] and role not in rules.local.H: return false
	return true

static func pool(defenders,groups):
	var eligible={}
	for guard in defenders: eligible[guard.id]=guard.code
	var codes=[]
	for g in groups:
		if g.team==1 and g.entered and eligible.get(g.id)==g.code and g.code not in codes:
			codes.append(g.code)
	codes.sort()
	return codes

static func draw_card(seed_value:int,id:int,codes):
	if codes.is_empty(): return ""
	var rng=RandomNumberGenerator.new()
	rng.seed=seed_value*1000003+id*8191+REVISION*524287
	return codes[rng.randi_range(0,codes.size()-1)]

# A city record consumes its first capture even when the battlefield was empty.
# Validate the original draw, not today's survivors or current owner.
static func valid_captures(state,rules):
	var records=state.get("captures")
	if not records is Dictionary: return false
	var battles={}
	for key in records:
		if not key is String or not key.is_valid_int() or str(int(key))!=key: return false
		var id=int(key)
		if id<0 or id>=state.cities.size() or id%12==0: return false
		var item=records[key]
		if not item is Dictionary or not item.has_all(["side","battle","pool","code"]): return false
		if not Validator.number(item.side,0,state.parties.size()-1): return false
		if not Validator.number(item.battle,1,int(state.next_battle)-1) or battles.has(item.battle): return false
		battles[item.battle]=true
		if not item.pool is Array: return false
		var possible=lineup(rules,state.parties.size(),id,state.nodes[id].race,state.sites)
		var previous=""
		for code in item.pool:
			if not code is String or code not in possible or code<=previous: return false
			previous=code
		if item.code!=draw_card(int(state.seed),id,item.pool): return false
	return true
