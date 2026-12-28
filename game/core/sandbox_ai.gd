extends RefCounted

# Only an explicit sandbox start deals roles. A saved game without them keeps
# the original campaign policy, including the original tie breakers.
const Validator=preload("map/validator.gd")
const IDS=["vanguard","settler","warden","oath","raider","rival"]
const LIMITS={"level":[1,4],"march":[1,5],"advantage":[1,2],"leader":[0,12],
	"neutral":[-6,8],"focus":[0,10],"groups":[-1,1],"guard_pct":[50,125]}

static func valid_rules(rules)->bool:
	if not rules is Dictionary or not Validator.number(rules.get("revision"),1,1): return false
	if not Validator.number(rules.get("opening_rounds"),0,3) or not Validator.number(rules.get("opening_bonus"),0,8): return false
	if not rules.get("roles") is Dictionary or rules.roles.size()!=IDS.size(): return false
	for id in IDS:
		var role=rules.roles.get(id)
		if not role is Dictionary or not role.get("route") is Array: return false
		for field in ["name","hint"]:
			if not role.get(field) is String or role[field].strip_edges().is_empty(): return false
		for local in role.route:
			if not Validator.number(local,1,11): return false
		for key in LIMITS:
			if not Validator.number(role.get(key),LIMITS[key][0],LIMITS[key][1]): return false
	return true

static func deal(parties,player,ai_seed):
	var bag=IDS.duplicate()
	var rng=RandomNumberGenerator.new()
	rng.seed=ai_seed*1000003+739391
	for i in parties.size():
		if i==player: continue
		parties[i].sandbox_role=bag.pop_at(rng.randi_range(0,bag.size()-1))

# Roles are stored with their seat, even after elimination. Never reroll
# missing / unknown roles in the middle of a game.
static func valid_parties(parties,player,regional,rules)->bool:
	var seen={}
	for i in parties.size():
		var p=parties[i]
		if not p is Dictionary: return false
		if not p.has("sandbox_role"): continue
		var id=p.sandbox_role
		if not regional or i==player or not id is String or id not in IDS or seen.has(id): return false
		seen[id]=true
	return seen.is_empty() or (seen.size()==parties.size()-1 and valid_rules(rules))

static func score(w,role,city,count,lead,weak,margin,steps):
	var p=w.parties[w.turn]
	var local=city.id-int(w.cfg.start[w.turn])
	var value=role.level*city.level+role.advantage*margin-role.march*steps
	if city.owner<0:
		value+=role.neutral
		if w.cycle<=w.sandbox_rules.opening_rounds:
			for id in role.route:
				if local==int(id):
					value+=w.sandbox_rules.opening_bonus
					break
		return value
	if count==lead: value+=role.leader
	match p.sandbox_role:
		"vanguard":
			if w.parties[city.owner].king==city.id: value+=role.focus
		"warden":
			if local>=0 and local<12: value+=role.focus
		"oath":
			# Put pressure on the ally's attackers by taking an enemy city
			# along the shared frontier. No gift troops or allied garrisons.
			var protected_side=p.ally if p.ally>=0 else w.turn
			for n in w.neighbors(city.id):
				if w.cities[n].owner==protected_side:
					value+=role.focus
					break
		"raider":
			if count==weak and weak<lead: value+=role.focus
	return value

# Same conditions for both halves of an AI negotiation. The human's answer
# always comes from the invitation modal. Only public holdings are compared.
static func willing(w,side,partner,asking):
	var role=w.parties[side].sandbox_role
	var mine=w.lands(side).size()
	var theirs=w.lands(partner).size()
	var third=0
	for i in w.parties.size():
		if i!=side and i!=partner and not w.parties[i].out:
			third=maxi(third,w.lands(i).size())
	match role:
		"vanguard": return third>=mine+2
		"settler": return not asking and third>=mine
		"warden": return (not asking or w.cycle>=3) and third>=mine
		"oath": return theirs<=mine or third>=mine
		"raider": return w.cycle>=2 and theirs>mine
		"rival": return third>maxi(mine,theirs)
	return false

static func invitation(w):
	var p=w.parties[w.turn]
	var best=-INF
	var tied=[]
	for i in w.parties.size():
		var other=w.parties[i]
		if i==w.turn or other.out or other.counter>=0 or other.ally>=0: continue
		if not willing(w,w.turn,i,true): continue
		var rank=-w.lands(i).size()
		match p.sandbox_role:
			"warden": rank=-w.roads.distance(p.king,other.king)
			"raider","rival": rank=-rank
		if rank>best:
			best=rank
			tied.clear()
		if rank==best: tied.append(i)
	if tied.is_empty(): return -1
	return tied[w.decision_rng(11).randi_range(0,tied.size()-1)]

static func may_break(w,owned):
	var p=w.parties[w.turn]
	# Respect the first round of an alliance. A visiting king would be
	# recalled on withdrawal, invalidating any siege planned from that city.
	if p.get("pact_round",0)>=w.cycle or w.cities[p.king].owner==p.ally: return false
	match p.sandbox_role:
		"oath": return false
		"raider": return owned*3>=w.cities.size() and owned>w.lands(p.ally).size()
	return owned*2>=w.cities.size()
