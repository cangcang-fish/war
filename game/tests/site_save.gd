extends SceneTree

# Default: 24-city map v1, format v3. Use --regions for maps with 2–4 players.
# Every cold load uses a new Campaign and a private slot.
const Campaign=preload("../core/campaign.gd")
const Generator=preload("../core/map/generator.gd")
const Regions=preload("../core/map/regions.gd")
const Sites=preload("../core/map/sites.gd")
const SEED=20261225
var errors=[]
var w
var path=""
var profile="original"
var rejected=0

func verify(ok,detail):
	if not ok:
		errors.append(detail)
		printerr("FAIL ",detail)
	return ok

func fresh(tag):
	w=Campaign.new()
	w.save_name="site_save_%s_%s_%d_%d"%[profile,tag,OS.get_process_id(),Time.get_ticks_usec()]
	path="user://"+w.save_name
	w.autosave=true
	return w.configure(profile)

func cold_load(backup=false):
	# Create a fresh campaign to catch dependencies on cached state or the old board.
	var candidate=Campaign.new()
	candidate.save_name=w.save_name
	candidate.autosave=true
	if not verify(candidate.restore(),"restore "+candidate.last_save_error): return false
	w=candidate
	return verify(w.loaded_backup==backup and w.db.profile==profile,"unexpected source or profile")

func write(data,ext=".json"):
	var f=FileAccess.open(path+ext,FileAccess.WRITE)
	f.store_string(JSON.stringify(data,"",false,true))
	f.close()

func read():
	return JSON.parse_string(FileAccess.get_file_as_string(path+".json"))

func reject(data,key):
	write(data,".invalid")
	if verify(w.read_candidate(path+".invalid").is_empty(),"accepted malformed "+key):
		rejected+=1

func migration():
	assert(fresh("migration"))
	# This old v3 fixture predates both sites and the lair. Preserve a paid
	# hand, an upgraded city, the 3 -> 22 siege and the original map coordinates.
	var m=Generator.new(w.db).example("HOUE",SEED)
	m.nodes[3].x+=1
	assert(w.start(0,114,"HOUE",m))
	w.cities[3].owner=0
	w.parties[0].king=3
	assert(w.buy(0,"H11") and w.upgrade(3) and w.save(22))
	var legacy=read()
	assert(legacy.version==3 and legacy.map_version==1 and legacy.cities.size()==24)
	legacy.erase("sites")
	legacy.erase("lair")
	for party in legacy.parties: party.ledger.erase("site")
	write(legacy)
	for i in 2:
		assert(cold_load() and w.pending_city==22 and w.next_battle_id==legacy.next_battle)
		assert(w.sites.size()==8 and not w.has_lair() and w.lair_gate==-1 and w.dragon_ready==1)
		assert(w.neighbors(3)==[1,5,22] and w.map_snapshot.nodes[3].x==m.nodes[3].x)
		for site in w.sites.values(): assert(site.owner==-1 and not site.sold)
		var p=w.parties[0]
		assert(p.hand.H11==1 and p.gold==legacy.parties[0].gold and p.ledger.site==0)
		assert(p.ledger.income==230 and w.cities[3].level==3 and not w.upgrade(3))
		assert(w.save())
	assert(w.invade(22) and w.retreat_from_formation() and cold_load())
	assert(w.pending_city==-1 and w.parties[0].hand.H11==1 and w.parties[0].ap==2)
	assert(w.start(0) and w.save() and cold_load())
	assert(w.sites.is_empty() and w.cities.size()==20 and not w.has_lair() and not w.db.units.has("N01"))
	return true

func capture():
	assert(fresh("capture") and w.start(0,114,"HOUE",Generator.new(w.db).example()))
	# Use a reproducible frontier. The army, attacks, casualties, ledger and
	# ownership transfer from this point all use the campaign's public actions.
	w.cities[3].owner=0
	w.cities[22].owner=1
	w.parties[1].king=22
	var ids=w.site_at(3).units
	assert(w.claim_site(3) and w.buy(3,ids[0]) and not w.buy(3,ids[1]))
	assert(w.save() and cold_load() and w.site_at(3).claimed and w.site_at(3).sold)
	assert(w.parties[0].gold==290 and w.parties[0].ledger.site==80)
	w.next()
	assert(w.buy(6,"O31") and w.buy(6,"O42") and w.invade(3) and w.attack.reverse)
	var battle=w.attack.id
	var serial=w.b.serial
	assert(w.b.drop(ids[0],1,-1) and w.parties[0].hand[ids[0]]==0)
	assert(cold_load() and w.pending_city==3 and w.parties[0].hand[ids[0]]==1)
	assert(w.invade(3) and w.attack.id==battle and w.b.serial==serial and w.resolve_ai())
	assert(w.cities[3].owner==1 and cold_load() and w.pending_city==-1 and w.last_report.id==battle)
	assert(not w.site_at(3).claimed and w.site_at(3).sold and w.parties[0].hand[ids[0]]==1)
	assert(w.claim_site(3) and not w.buy(3,ids[1]) and w.save() and cold_load())
	assert(w.parties[1].ledger.site==80 and w.sites["3"].owner==1 and w.site_at(3).sold)
	for i in 4: w.next()
	assert(w.turn==1 and w.cycle==2 and w.site_at(3).claimed and not w.site_at(3).sold)
	assert(w.buy(3,ids[1]) and w.station(3,ids[1]) and w.save() and cold_load())
	var guard=w.cities[3].extra[0]
	var number=guard.id
	assert(guard.code==ids[1] and guard.xp==0 and w.parties[1].hand[ids[1]]==0)
	assert(w.transfer(3,guard) and w.save() and cold_load())
	assert(w.cities[3].extra.is_empty() and w.parties[1].army.back().id==number)
	assert(w.parties[1].army.back().code==ids[1] and not w.buy(3,ids[0]))
	for p in w.parties:
		var ledger=p.ledger
		assert(p.gold==300+ledger.income-ledger.recruit-ledger.supply-ledger.upgrade-ledger.site)
	return true

func malformed():
	assert(fresh("bad") and w.start(0,114,"HOUE",Generator.new(w.db).example()))
	w.cities[5].owner=0
	w.parties[0].king=5
	assert(not w.has_lair() and not w.claim_lair() and not w.buy(5,"N11"))
	assert(w.claim_site(5) and w.buy(5,"N09") and w.save() and cold_load())
	assert(w.parties[0].gold==90 and w.site_at(5).sold and w.save())
	var state=read()
	for key in ["site_key","wrong_city","kind","stock_type","vacant_sale","unpaid","legacy",
			"missing_gate","bad_gate","bad_ready","hand_dragon","troop_dragon","dragon_order",
			"duplicate_hand","duplicate_army","duplicate_extra","unbought","wrong_side","dragon_report"]:
		var bad=state.duplicate(true)
		var p=bad.parties[0]
		match key:
			"site_key": bad.sites["6"]=bad.sites["5"]
			"wrong_city": bad.sites["5"].owner=1
			"kind": bad.sites["5"].kind=3
			"stock_type": bad.sites["5"].sold=1
			"vacant_sale": bad.sites["3"].sold=true
			"unpaid": p.ledger.site=0
			"legacy":
				bad.erase("sites")
				for side in bad.parties: side.ledger.erase("site")
			"missing_gate": bad.lair={}
			"bad_gate": bad.lair.gate=5
			"bad_ready": bad.lair.ready=2
			"hand_dragon": p.hand.N11=1
			"troop_dragon":
				bad.serial+=1
				p.army.append({id=bad.serial,code="N11",kind="army",hp=[1],xp=0,slot=-1})
			"dragon_order": p.ledger.bought.N11=1
			"duplicate_hand": p.hand.N09=2
			"duplicate_army","duplicate_extra":
				bad.serial+=1
				var copy={id=bad.serial,code="N09",hp=[1],xp=0,slot=-1,kind="army"}
				if key=="duplicate_army": p.army.append(copy)
				else:
					copy.kind="extra"
					bad.cities[5].extra.append(copy)
			"unbought": p.hand.N01=1
			"wrong_side":
				p.hand.N09=0
				bad.parties[1].hand.N09=1
			"dragon_report":
				bad.next_battle=2
				bad.serial+=1
				bad.report={id=1,city=5,cycle=1,defense=true,winner=0,seconds=12,losses=[1,0],
					groups=[{id=bad.serial,code="N11",kind="army",start=1,remaining=0,xp=0,
						replaced=false,fought=true,entered=true}]}
		reject(bad,key)
	# Old site-only v3 saves remain valid. A corrupt new primary falls back
	# to the last complete commit without resetting the shop.
	state.erase("lair")
	write(state)
	assert(cold_load() and not w.has_lair() and w.parties[0].hand.N09==1)
	state.sites["5"].owner=1
	write(state)
	var backup=FileAccess.get_sha256(path+".bak")
	assert(cold_load(true) and w.site_at(5).sold and w.parties[0].gold==90)
	assert(w.save() and FileAccess.get_sha256(path+".bak")==backup and cold_load())
	return true

func lair_snapshot(m,allowed):
	# Check the isolated site validator before exercising the complete loader.
	var state=m.duplicate(true)
	state.merge({version=3,cycle=1,cities=[],parties=[],sites=Sites.create(m),lair={gate=-1,ready=1}})
	for i in m.nodes.size(): state.cities.append({owner=0 if i==11 else -1,extra=[]})
	for i in int(m.players): state.parties.append({ledger={site=0,bought={}},army=[],hand={}})
	assert(Sites.valid(state,80) and Sites.valid_lair(state))
	state.lair={gate=11,ready=4}
	state.parties[0].hand.N11=1
	state.parties[0].ledger.bought.N11=1
	var decoded=JSON.parse_string(JSON.stringify(state))
	assert(Sites.valid_lair(decoded)==allowed)
	if not allowed: return true
	for key in ["missing","gate","ready","stock","orders"]:
		var bad=decoded.duplicate(true)
		match key:
			"missing": bad.erase("lair")
			"gate": bad.lair.gate=0
			"ready": bad.lair.ready=3
			"stock": bad.cities[11].extra.append({code="N11"})
			"orders": bad.parties[0].ledger.bought.N11=0
		assert(not Sites.valid_lair(bad),key)
	return true

func region_support(players):
	assert(fresh("region"+str(players)))
	var m=Regions.generate(w.db,SEED,"HOUE",players)
	if not verify(not m.is_empty(),"generate %d seats"%players): return false
	var parsed=JSON.parse_string(JSON.stringify(m))
	var allowed=players>=3
	var first=Sites.supports_lair(m)
	var second=Sites.supports_lair(parsed)
	print("Lair support ",players," seats | generated=",first," decoded=",second)
	verify(first==allowed and second==allowed,"lair support after JSON, %d seats"%players)
	assert(lair_snapshot(parsed,allowed))
	var started=w.start(0,114,"HOUE",m)
	if not verify(started,"region campaign %d seats: %s"%[players,w.last_map_error]): return false
	assert(w.save())
	var state=read()
	assert(state.version==3 and state.map_version==2 and state.players==players)
	assert(state.parties.size()==players and state.cities.size()==players*12)
	assert(state.sites.size()==players*4 and state.edges.size()==[35,54,72][players-2])
	assert(cold_load() and w.has_lair()==allowed)
	assert(JSON.parse_string(JSON.stringify(w.map_snapshot))==parsed)
	w.cities[11].owner=0
	w.parties[0].king=11
	for i in players: w.next()
	if not allowed:
		assert(not w.claim_lair() and not w.buy(11,"N11") and w.save() and cold_load())
		assert(w.claim_site(11) and w.buy(11,"N10") and w.save() and cold_load())
		assert(w.parties[0].hand.N10==1 and w.sites["11"].sold)
		state=read()
		for key in ["lair","ready","dragon_hand","dragon_army","dragon_order","duel_allies"]:
			var bad=state.duplicate(true)
			match key:
				"lair": bad.lair.gate=11
				"ready": bad.lair.ready=4
				"dragon_hand": bad.parties[0].hand.N11=1
				"dragon_army":
					bad.serial+=1
					bad.parties[0].army.append({id=bad.serial,code="N11",kind="army",hp=[1],xp=0,slot=-1})
				"dragon_order": bad.parties[0].ledger.bought.N11=1
				"duel_allies":
					bad.parties[0].ally=1
					bad.parties[1].ally=0
			reject(bad,key)
		return true
	assert(w.claim_lair() and w.buy(11,"N11") and w.save() and cold_load())
	var ready=w.cycle+3
	assert(w.lair_gate==11 and w.lair_owner()==0 and w.dragon_ready==ready and w.dragon_owned(0))
	assert(w.station(11,"N11") and w.save() and cold_load() and w.dragon_owned(0))
	assert(w.transfer(11,w.cities[11].extra[0]) and w.save() and cold_load())
	assert(w.parties[0].army.back().code=="N11" and w.dragon_owned(0))
	state=read()
	for key in ["two_dragons","early_stock","unpaid_dragon","wrong_gate","neutral_gate"]:
		var bad=state.duplicate(true)
		match key:
			"two_dragons": bad.parties[0].hand.N11=1
			"early_stock": bad.lair.ready=3
			"unpaid_dragon": bad.parties[0].ledger.bought.N11=0
			"wrong_gate": bad.lair.gate=0
			"neutral_gate": bad.lair.gate=23
		reject(bad,key)
	w.autosave=false
	for i in 3*players: w.next()
	w.autosave=true
	assert(w.cycle==ready and not w.buy(11,"N11") and w.save() and cold_load())
	return true

func _initialize():
	var args=OS.get_cmdline_user_args()
	for arg in args:
		if not arg.begins_with("--"): profile=arg
	if "--regions" in args:
		for players in [2,3,4]:
			var before=errors.size()
			if not region_support(players) and errors.size()==before: verify(false,"regional save %d"%players)
	else:
		if not migration() or not capture() or not malformed(): verify(false,"classic v3 save")
	print("Site save checks | ",profile," | rejected ",rejected," | failures ",errors.size())
	quit(int(not errors.is_empty()))
