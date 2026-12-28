extends SceneTree

# Read-only design fixtures, outside res:// and the export. Run from game/:
# --headless --script tests/regional_examples.gd [-- --examples=<directory>]
const Campaign = preload("../core/campaign.gd")
const Generator = preload("../core/map/generator.gd")
const Regions = preload("../core/map/regions.gd")
const Sites = preload("../core/map/sites.gd")
const FILES = ["campaign_scales","territory_rules","neutrals","small","medium","large"]
const AI_SEED = 114
var examples = {}
var rules = {}
var errors = 0
var checks = 0
var loads = 0
var context = "delivery"
var duel_slot = ""

func check(ok,label):
	checks+=1
	if not ok:
		errors+=1
		if errors<=16: push_error(context+" | "+label)
	return ok

func read_examples():
	var path = ProjectSettings.globalize_path("res://").path_join("../设计交付/战役数据/配置与样图").simplify_path()
	for arg in OS.get_cmdline_user_args():
		path=arg.trim_prefix("--examples=")
	for key in FILES:
		var file = path.path_join(key+".json")
		if not FileAccess.file_exists(file):
			print("SKIP regional examples | missing external fixture ",file)
			return false
		var data = JSON.parse_string(FileAccess.get_file_as_string(file))
		if not check(data is Dictionary,"invalid JSON "+file): return false
		examples[key]=data
	var identical = 0
	for key in ["campaign_scales","territory_rules","neutrals"]:
		var runtime = ("res://data/" if key=="neutrals" else "res://data/maps/")+key+".json"
		if not check(FileAccess.file_exists(runtime),"missing runtime config "+runtime): return false
		var raw = FileAccess.get_file_as_string(runtime)
		if not check(JSON.parse_string(raw)==examples[key],"config mismatch "+key): return false
		if raw==FileAccess.get_file_as_string(path.path_join(key+".json")): identical+=1
	print("configs 3/3 identical JSON | exact text ",identical,"/3")
	rules=examples.territory_rules
	return true

func canonical(value):
	# Godot JSON parses all integers as floats. Normalise only that distinction.
	return JSON.parse_string(JSON.stringify(value,"",true,true))

func check_rules(sample):
	# Compare the delivered road lists against the samples independently of
	# the generator. All four optional local roads are also part of the contract.
	var region = rules.region
	var n = int(sample.players)
	check(sample.map_version==rules.map_version and sample.map_version==examples.campaign_scales.map_version,"map version")
	check(canonical(Regions.EXTRA)==region.extra_road_one_per_region_same_variant,"road variants")
	var local = region.fixed_local_roads+[region.extra_road_one_per_region_same_variant[sample.variant]]
	var roads = []
	var hosts = []
	for side in n:
		var home = side*int(region.city_count)
		for pair in local: roads.append([home+pair[0],home+pair[1]])
		for slot in rules.habitats.host_slots: hosts.append(str(home+int(slot)))
	roads.append_array(rules.inter_region_edges_by_players[str(n)])
	check(canonical(roads)==sample.edges,"road rules versus sample")
	check(hosts.size()==sample.sites.size() and sample.sites.has_all(hosts),"habitat slots")
	if sample.has("lair"):
		var coordinates = rules.coordinates
		check(sample.lair.x==coordinates.normalized_width*.5 and sample.lair.y==coordinates.normalized_height*.5,"lair position")

func state(w):
	return canonical([w.map_snapshot,w.sites,w.lair_gate,w.dragon_ready,w.player,w.turn,w.first_seat,
		w.cycle,w.campaign_seed,w.seats,w.db.profile,w.cities,w.parties,w.b.serial,w.round_history])

func reload_slot(w,tag):
	# A new slot and a new Campaign per checkpoint. Never open a player's save.
	w.save_name="example_%s_%s_%d_%d" % [context,tag,OS.get_process_id(),Time.get_ticks_usec()]
	var before = state(w)
	w.autosave=true
	var saved = w.save()
	w.autosave=false
	if not check(saved,"save "+tag+" "+w.last_save_error): return null
	var loaded = Campaign.new()
	loaded.save_name=w.save_name
	if not check(loaded.restore() and not loaded.loaded_backup,"cold load "+tag): return null
	check(state(loaded)==before,"changed campaign after load "+tag)
	loads+=1
	return loaded

func check_world(w,sample,scale):
	var n = int(scale.players)
	var turn = rules.turn
	var region = rules.region
	check(w.parties.size()==n and w.player==0 and n==scale.ai+scale.human,"active sides")
	check(w.seats==sample.seats and w.seats.left(n)==sample.active_races and w.cfg.codes.size()==4,"recruitment races")
	check(w.cities.size()==scale.cities and w.sites.size()==scale.habitats and int(w.has_lair())==scale.lairs,"landmarks")
	var total = w.cities.size()+w.sites.size()+int(w.has_lair())
	check(total+n==scale.parcels and n==scale.spell_shops and total==sample.total_parcels,"parcel count including roadside stalls")
	for zone in n: check(w.shop_edge(zone),"roadside stall adjacency")
	check(w.map_snapshot.edges.size()==scale.roads and w.roads.links.size()==scale.cities,"road node count")
	var links = []
	for city in w.cities: links.append([])
	for edge in sample.edges:
		links[int(edge[0])].append(int(edge[1]))
		links[int(edge[1])].append(int(edge[0]))
	var levels = {"1":0,"2":0,"3":0,"4":0,"5":0}
	var offered = {}
	var neutral = 0
	for c in w.cities:
		var id = c.id
		var node = sample.nodes[id]
		var label = " city "+str(id)
		links[id].sort()
		check(w.neighbors(id)==links[id],"bilateral roads"+label)
		check(c.name==node.name and c.level==node.level and w.cfg.codes[c.local]==node.race,"identity"+label)
		check(c.level==region.initial_levels[id%int(region.city_count)] and c.fixed.size()==c.level,"guards"+label)
		for guard in c.fixed: check(guard.code[0]==node.race,"guard origin"+label)
		check(c.owner==w.cfg.start.find(id),"ownership"+label)
		neutral+=int(c.owner==-1)
		levels[str(c.level)]+=1
		var site = w.site_at(id)
		var key = str(id)
		check(site.is_empty()==(not sample.sites.has(key)),"habitat host"+label)
		if site.is_empty() or not sample.sites.has(key): continue
		var expected = sample.sites[key]
		var actual = w.sites[key]
		check(actual.kind==expected.kind and actual.owner==expected.owner and actual.sold==expected.sold,"habitat state"+label)
		check(site.name==expected.habitat and site.units==expected.units and not site.claimed,"habitat offer"+label)
		for code in site.units: offered[code]=true
	check(neutral==scale.neutral_cities and canonical(levels)==scale.starting_levels,"opening city census")
	check(w.has_lair()==sample.has("lair") and w.has_lair()==(n>=rules.lair.min_players),"lair eligibility")
	if w.has_lair() and sample.has("lair"):
		var lair = sample.lair
		var dragon = w.db.units[w.DRAGON]
		check(lair.unit==dragon.id and lair.name==dragon.line and lair.tier==dragon.tier,"dragon")
		check(lair.gate==w.lair_gate and lair.ready==w.dragon_ready and w.lair_owner()==-1,"lair status")
		check(canonical(Sites.cores(w.map_snapshot))==lair.cores,"eligible core cities")
		offered[dragon.id]=true
	var codes = offered.keys()
	codes.sort()
	check(codes==scale.allowed_neutrals,"available neutral roster")
	check(w.income_for(0)==turn.no_city_tax and canonical(w.cfg.upgrade)==turn.upgrade_costs,"economy")
	for side in n:
		var p = w.parties[side]
		var home = int(sample.starts[side])
		check(p.king==home and w.lands(side)==[home] and p.ally==-1,"starting position "+str(side))
		check(w.roads.distance(home,home+int(region.core))==region.capital_to_core,"core distance")
		check(w.roads.distance(home,int(sample.starts[(side+1)%n]))==region.capital_to_neighbor,"capital distance")
		check(p.army.size()==turn.starting_legions,"opening army")
		for g in p.army: check(g.code[0]==sample.active_races[side] and w.db.units[g.code].tier==1,"opening units")
		var tax = turn.tax_base+turn.tax_per_city
		var paid = tax if side==0 else 0
		check(w.income(side)==tax and p.gold==turn.start_gold+paid and p.ledger.income==paid,"initial tax")
		check(p.ap==(turn.ap if side==0 else 0),"initial action points")

func play(w,scale):
	var turn = rules.turn
	var n = int(scale.players)
	var allies = scale.max_allies==1
	check(w.pact(1)==allies,"opening treaty")
	if allies: check(w.parties[1].ally==0 and not w.pact(2),"one mutual ally")
	check(w.action_at(1).legal and w.action_at(1).cost==turn.attack_ap,"first attack")
	# Fixture ownership avoids simulating a siege. Movement, claims, purchases,
	# stock, diplomacy, tax and save transactions all go through the game.
	if allies:
		w.cities[1].owner=1
		check(w.action_at(1).kind=="march" and not w.invade(1),"allied passage only")
		w.cities[1].owner=-1
	var guards=w.cities[1].fixed.duplicate(true)
	check(w.action_at(1,true).cost==turn.move_ap and w.march(1),"neutral passage")
	check(w.attack.is_empty() and w.cities[1].owner==-1 and w.cities[1].fixed==guards,"peaceful transit")
	check(w.parties[0].king==1 and w.parties[0].ap==turn.ap-turn.move_ap and not w.can_manage(1),"neutral stop")
	w=reload_slot(w,"neutral_stop")
	if w==null: return
	check(not w.march(1) and w.action_at(1).kind=="invade" and w.action_at(1).cost==turn.attack_ap,"local siege")
	check(w.action_at(3,true).legal and w.action_at(3,true).kind=="march","onward travel")
	w.cities[1].owner=0
	w.cities[3].owner=0
	var p = w.parties[0]
	var balance = p.gold
	check(w.claim_site(3) and p.ap==turn.ap-turn.move_ap-rules.habitats.claim_ap,"claim forest")
	check(w.buy(3,"N06") and not w.buy(3,"N05"),"shared habitat stock")
	check(balance-p.gold==rules.habitats.claim_gold+w.db.units.N06.price and p.gold==210,"snowy owl price")
	w=reload_slot(w,"forest")
	if w==null: return
	check(w.site_at(3).claimed and w.site_at(3).sold and w.parties[0].hand.get("N06")==1,"forest restored")
	check(w.parties[0].ally==(1 if allies else -1),"treaty restored")
	for i in range(1,n):
		w.next()
		check(w.turn==i and w.parties[i].gold==turn.start_gold+turn.tax_base+turn.tax_per_city,"active turn "+str(i))
		if i==2 and n==4: check(w.pact(3) and w.parties[3].ally==2,"second treaty")
	w.next()
	var income = turn.tax_base+3*turn.tax_per_city
	check(w.turn==0 and w.cycle==2 and w.parties[0].gold==210+income and not w.site_at(3).sold,"tax and restock")
	w.cities[11].owner=0
	w.parties[0].king=11
	check(w.claim_lair()==(scale.lairs==1),"core eligibility")
	check(w.buy(11,rules.lair.unit)==(scale.lairs==1),"dragon availability")
	if scale.lairs:
		check(w.parties[0].ap==turn.ap-rules.lair.claim_ap and w.parties[0].gold==210+income-rules.lair.recruit_gold,"claim and dragon cost")
		check(w.dragon_ready==w.cycle+rules.lair.global_restock_rounds and w.lair_gate==11,"global dragon cooldown")
		if reload_slot(w,"dragon")==null: return
	check(w.income(0)==turn.tax_base+4*turn.tax_per_city,"only cities pay tax")
	for side in range(2,n):
		w.cities[w.parties[side].king].owner=0
		w.eliminate(side)
	w.check_end()
	check(w.parties[0].ally==-1 and w.parties[1].ally==-1 and not w.pact(1),"last two cannot ally")

func regional(scale):
	context=scale.id
	var sample = examples[context]
	var w = Campaign.new()
	if not check(w.configure("original"),"original profile"): return
	check_rules(sample)
	var m = Regions.generate(w.db,int(sample.map_seed),sample.seats,int(scale.players))
	if not check(not m.is_empty(),"generation"): return
	var snapshot = {}
	for key in Regions.FIELDS:
		check(canonical(m[key])==sample[key],"generated field "+key)
		snapshot[key]=sample[key]
	var sites = Sites.create(m)
	for id in sample.sites:
		var s = sample.sites[id]
		check(canonical(sites.get(id))=={kind=s.kind,owner=s.owner,sold=s.sold},"generated site "+id)
	if errors: return
	if not check(w.start(0,AI_SEED,sample.seats,m),"start "+w.last_map_error): return
	# Load the map fields straight from JSON too, without using the generator.
	# 'sites', 'lair' and overview annotations are checked against live state.
	var direct = Campaign.new()
	if not check(direct.configure("original") and direct.start(0,AI_SEED,sample.seats,snapshot),"start supplied map"): return
	check(state(w)==state(direct),"generated and supplied campaigns differ")
	check_world(w,sample,scale)
	w=reload_slot(w,"opening")
	if w==null: return
	if scale.players==2: duel_slot=w.save_name
	check_world(w,sample,scale)
	play(w,scale)
	print(context," seed=",int(sample.map_seed)," seats=",sample.active_races," variant=",sample.variant,
		" cities=",int(scale.cities)," roads=",int(scale.roads)," sites=",int(scale.habitats)," lair=",int(scale.lairs))

func historical():
	context="historic"
	var old = Campaign.new()
	check(old.configure("original"),"historic profile")
	var v1 = Generator.new(old.db).example("HOUE",20261225)
	if not check(old.start(0,AI_SEED,"HOUE",v1),"historic 24 cities"): return
	old=reload_slot(old,"v1")
	if old==null: return
	check(old.cities.size()==24 and old.map_snapshot.map_version==1 and old.parties.size()==4,"four-way 24 cities")
	check(old.cfg.start==[0,6,12,18] and old.sites.has("5") and not old.has_lair(),"six-city layout")
	var v1_slot = old.save_name
	old.save_name=duel_slot
	if not check(old.restore() and old.parties.size()==2 and old.cfg.start==[0,12] and not old.sites.has("5"),"same-size V1 to V2"): return
	old.save_name=v1_slot
	if not check(old.restore() and old.parties.size()==4 and old.cfg.start==[0,6,12,18] and old.sites.has("5"),"same-size V2 to V1"): return
	loads+=2
	if not check(old.start(0),"historic 20 cities"): return
	old=reload_slot(old,"legacy")
	if old==null: return
	check(old.cities.size()==20 and old.sites.is_empty() and old.income(0)==120 and not old.db.units.has("N01"),"legacy tax and roster")
	old.save_name=duel_slot
	if not check(old.restore() and not old.loaded_backup,"reload V2 on legacy campaign"): return
	loads+=1
	check(old.map_snapshot.map_version==2 and old.parties.size()==2 and old.cfg.start==[0,12],"duel 24 cities")
	check(old.sites.has("4") and not old.sites.has("5") and old.income(0)==230 and old.db.units.has("N01"),"duel sites and tax")

func _initialize():
	if read_examples():
		for scale in examples.campaign_scales.campaigns:
			regional(scale)
			if errors: break
		if not errors: historical()
		print("regional examples checks=",checks," loads=",loads," errors=",errors)
	quit(int(errors>0))
