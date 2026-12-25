extends SceneTree

# --script res://tests/legion_campaign.gd [-- original beta4 ...]
# The fixed hits cover persistence and growth. The independent opening battles
# use normal targeting and damage, and only record their outcomes.
const Campaign=preload("../core/campaign.gd")
const Regions=preload("../core/map/regions.gd")
const Legion=preload("../core/legion.gd")
const RACES=["H","O","E","U"]
const MAP_SEED=20261225
const AI_SEED=312
var profile=""
var folder=""
var slot=""
var battles=0
var loads=0

func fresh(race):
	var w=Campaign.new()
	w.save_name=slot
	if not w.configure(profile): return null
	var layout=race+"HOUE".replace(race,"")
	var map=Regions.generate(w.db,MAP_SEED,layout,2)
	if not w.start(0,AI_SEED,layout,map): return null
	return w

func cold_read(w):
	var loaded=Campaign.new()
	loaded.save_name=w.save_name
	loaded.autosave=true
	if not loaded.restore() or loaded.loaded_backup or loaded.db.profile!=profile: return null
	if loaded.last_report.id!=w.last_report.id or loaded.pending_city!=-1: return null
	loads+=1
	return loaded

func by_id(rows,id):
	for g in rows:
		if g.id==id: return g
	return {}

func soldiers(b,id):
	return b.teams[0].filter(func(s): return s.group.id==id)

func settle(w):
	# Force a predictable casualty frame, never edit HP, XP, victory or ownership
	# to simulate the result. Kings are excluded from the victory count.
	var b=w.b
	for s in b.teams[1]:
		if s.group.kind!="king": b.hit(b.teams[0][0],s,1.0,5000)
	b.step()
	if b.winner!=0 or not w.finish() or not w.last_save_error.is_empty(): return false
	battles+=1
	return true

func campaign(race):
	var w=fresh(race)
	assert(w!=null)
	w.autosave=true
	var code=race+"11"
	var next_code=w.db.units[code].next
	var p=w.parties[0]
	# Leave the original escort at home. Only paid cards join this attack.
	for g in p.army.duplicate():
		if not w.transfer(0,g): return false
	for i in 4:
		if not w.buy(0,code): return false
	if not w.invade(1): return false
	var b=w.b
	if not b.drop(code,11,-1) or not b.drop(code,18,-1): return false
	var anchor=b.owner(11)
	var retire=b.owner(18)
	if not w.retreat_from_formation(): return false
	assert(p.hand[code]==2 and p.ap==2 and p.army.size()==2)
	if not w.invade(1) or not b.begin(): return false
	assert(b.owner(11)==anchor and b.owner(18)==retire and anchor!=retire)
	for id in [anchor,retire]:
		var group=soldiers(b,id)
		for i in group.size():
			b.hit(b.teams[1][0],group[i],1.0,.001 if i==0 else 5000)
	if not settle(w): return false
	assert(p.king==1 and p.ap==0 and p.army.size()==2 and p.hand[code]==2)
	w=cold_read(w)
	assert(w!=null)
	p=w.parties[0]
	var hp=int(w.db.units[code].hp)-1
	for id in [anchor,retire]:
		var g=by_id(p.army,id)
		assert(g.xp==1 and g.hp==[hp] and g.code==code)
		if not w.transfer(1,g): return false

	# Stage an adjacent enemy king for a siege in the same round. Both of
	# our wounded troops now defend as local extras with their original IDs.
	w.cities[3].owner=1
	w.parties[1].king=3
	w.next()
	if not w.invade(1): return false
	b=w.b
	assert(w.turn==1 and w.attack.reverse and b.defensive)
	if not b.begin(): return false
	assert(b.owner(11)==anchor and b.owner(18)==retire)
	for id in [anchor,retire]:
		var group=soldiers(b,id)
		assert(group.size()==1 and group[0].hp==hp)
		b.hit(group[0],b.teams[1][0],1.0,.001)
	b.paused=true
	if not b.drop(code,18,retire): return false
	var newcomer=b.owner(18)
	if b.drop(code,18,retire): return false
	assert(newcomer!=retire and p.hand[code]==1 and soldiers(b,retire).size()==1)
	var target=b.reserve_plan(53).get(53,-1)
	if target<0 or not b.drop(code,53,-1): return false
	var reserve=b.owner(target)
	assert(reserve>=0 and reserve!=newcomer and b.owner(53)==-1 and p.hand[code]==0)
	b.paused=false
	if not settle(w): return false
	w=cold_read(w)
	assert(w!=null and w.cities[1].owner==0 and w.last_report.defense)
	p=w.parties[0]
	var old=by_id(w.last_report.groups,retire)
	assert(old.replaced and old.remaining==1 and old.fought and old.xp==1 and not old.has("final"))
	var row=by_id(w.last_report.groups,anchor)
	assert(row.remaining==1 and row.final==next_code and row.new_xp==0 and row.cost==0)
	var active=w.cities[1].extra
	assert(active.size()==3 and by_id(active,retire).is_empty() and p.army.is_empty())
	for id in [newcomer,reserve]:
		var g=by_id(active,id)
		assert(g.kind=="extra" and g.xp==0 and g.hp==Legion.full(w.db.units[code]))
	var promoted=by_id(active,anchor)
	assert(promoted.code==next_code and promoted.xp==0 and promoted.hp==Legion.full(w.db.units[next_code]))

	# Move only the promoted group out, take a fresh wound, pay for a repair
	# and verify that its new experience survives another disk round trip.
	w.next()
	assert(w.turn==0 and w.cycle==2)
	if not w.transfer(1,promoted) or not w.invade(3) or not w.b.begin(): return false
	b=w.b
	var live=soldiers(b,anchor)
	assert(live.size()==w.db.units[next_code].count and soldiers(b,newcomer).is_empty() and soldiers(b,reserve).is_empty())
	b.hit(b.teams[1][0],live[0],1.0,.001)
	if not settle(w): return false
	var hurt=by_id(p.army,anchor)
	assert(p.king==3 and hurt.kind=="army" and hurt.xp==1 and Legion.cost(hurt,w.db)==1)
	var gold=p.gold
	if not Legion.supply([hurt],p,w.db) or not w.save(): return false
	w=cold_read(w)
	assert(w!=null)
	p=w.parties[0]
	var kept=by_id(p.army,anchor)
	assert(kept.code==next_code and kept.hp==Legion.full(w.db.units[next_code]) and kept.xp==1)
	assert(p.ledger.bought[code]==4 and p.ledger.supply==1 and p.gold==gold-1 and p.hand[code]==0)
	assert(by_id(w.last_report.groups,anchor).cost==1 and w.cities[1].extra.size()==2)
	return true

func natural(race):
	var w=fresh(race)
	if not w or not w.invade(1) or not w.resolve_ai(): return false
	var r=w.last_report
	print("LEGION_OPENING profile=",profile," race=",race," winner=",r.winner," seconds=",r.seconds," losses=",r.losses)
	return true

func _initialize():
	var profiles=OS.get_cmdline_user_args()
	if profiles.is_empty(): profiles.append(JSON.parse_string(FileAccess.get_file_as_string("res://data/active.json")).profile)
	# Only read and remove files in the directory just created by this run.
	folder="legion_campaign_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var dir=DirAccess.open("user://")
	if not dir or dir.make_dir(folder)!=OK:
		printerr("Cannot create isolated legion test directory")
		quit(1)
		return
	var failed=false
	for index in profiles.size():
		profile=profiles[index]
		battles=0
		loads=0
		var passed=0
		var openings=0
		for race in RACES:
			slot="%s/%d_%s"%[folder,index,race]
			if campaign(race)==true: passed+=1
			else: printerr("FAIL legion campaign ",profile," ",race)
			if natural(race)==true: openings+=1
			else: printerr("FAIL legion opening ",profile," ",race)
			for suffix in [".json",".bak",".json.tmp"]:
				if dir.file_exists(slot+suffix) and dir.remove(slot+suffix)!=OK: failed=true
		var failures=RACES.size()*2-passed-openings
		print("LEGION_CAMPAIGN profile=",profile," races=",passed," battles=",battles," cold_loads=",loads," natural=",openings," failures=",failures)
		if failures or battles!=12 or loads!=12: failed=true
	if dir.remove(folder)!=OK: failed=true
	quit(int(failed))
