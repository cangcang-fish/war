extends SceneTree
const Campaign=preload("../core/campaign.gd")
const Generator=preload("../core/map/generator.gd")
var w=Campaign.new()
var m={}
var path=""

func start(seat:int=0):
	w.autosave=false
	assert(w.start(seat,54,"HOUE",m,seat))
	assert(w.cities.size()==24 and w.neighbors(3)==[1,5,22])

func force_loss(team:int):
	for s in w.b.teams[team]: s.pending=100000
	w.b.step()

func write_data(file:String,data):
	var stream=FileAccess.open(file,FileAccess.WRITE)
	stream.store_string(JSON.stringify(data))
	stream.close()

func map_rules():
	var g=Generator.new(w.db)
	for code in "HOUE":
		assert(w.start_continent(code,20261225,1))
		var a=w.map_snapshot.duplicate(true)
		assert(w.start_continent(code,20261225,491))
		assert(w.seats[w.player]==code and w.map_snapshot==a and w.first_seat==0)
		for q in 4:
			var p=w.parties[q]
			assert(p.king==q*6 and w.cities[p.king].owner==q)
			assert(p.army.size()==4 and w.cities[p.king].fixed.size()==2)
			for unit in p.army: assert(unit.code[0]==w.seats[q])
			for slot in range(1,6):
				var c=w.cities[q*6+slot]
				assert(c.owner==-1 and c.fixed.size()==c.level)
				for unit in c.fixed: assert(unit.code[0]==a.nodes[c.id].race)
				if slot in [1,2]: assert(w.power(c.fixed)==100)
	var old=w.map_snapshot.duplicate(true)
	w.autosave=true
	assert(w.save())
	var saved=FileAccess.get_sha256(path+".json")
	g.spec.fixed[0]="SB"
	assert(not w.start_continent("H",1,2,"HOUE",g) and g.failures.size()==9)
	assert(old==w.map_snapshot and saved==FileAccess.get_sha256(path+".json"))
	var bad=m.duplicate(true)
	bad.edges[0]=[0,5]
	assert(not w.start(0,0,"HOUE",bad))
	assert(old==w.map_snapshot and saved==FileAccess.get_sha256(path+".json"))
	# 17. A travel request and a siege both use the same topology.
	start()
	assert(w.action_at(3).reason=="未连通" and not w.invade(3) and not w.march(3))
	w.cities[1].owner=0
	assert(w.action_at(1).cost==1 and w.march(1) and w.parties[0].ap==1)
	assert(w.action_at(3).reason=="行动点不足" and not w.invade(3))
	for i in 4: w.next()
	assert(w.invade(3) and w.b.begin())
	force_loss(1)
	assert(w.finish() and w.parties[0].king==3 and w.cities[3].owner==0)
	w.cities[22].owner=3
	w.parties[3].king=22
	for i in 3: w.next()
	assert(w.action_at(3).legal and w.invade(3) and w.attack.reverse)
	start()
	w.cities[3].owner=0
	w.cities[22].owner=0
	assert(w.routes()[22]==[1,3,22]) # Neutral city 1 is a valid transit stop.
	w.cities[1].owner=0
	assert(w.routes()[22]==[1,3,22])
	w.cities[0].owner=2
	w.cities[2].owner=0
	w.retreat(0,0)
	assert(w.parties[0].king==1 and w.cities[0].owner==2)
	# 18. Taxes, including a genuine last-city counterattack.
	start()
	assert(w.parties[0].gold==530 and w.parties[0].ledger.income==230)
	assert(w.parties[0].tax_base==150 and w.parties[0].tax_lands==80)
	for n in [2,3]:
		w.cities[n-1].owner=0
		var before=w.parties[0].gold
		for i in 4: w.next()
		assert(w.parties[0].gold-before==[0,230,310,390][n])
	assert(w.round_history.size()==2 and w.round_history[-1].lands[0]==3)
	start()
	assert(w.buy(0,"H11"))
	w.next()
	w.cities[1].owner=1
	w.parties[1].king=1
	assert(w.invade(0) and w.attack.reverse and w.b.begin())
	force_loss(0)
	assert(w.finish() and w.parties[0].counter==0 and w.income(0)==0)
	var before=w.parties[0].gold
	for i in 3: w.next()
	assert(w.parties[0].gold==before and w.parties[0].tax_base==0 and w.parties[0].tax_lands==0)
	assert(w.action_at(0).kind=="counter" and not w.invade(1))
	assert(w.invade(0) and w.b.drop("H11",1,-1) and w.b.begin())
	force_loss(1)
	assert(w.finish() and w.parties[0].counter==-1 and w.parties[0].gold==before)
	return true

func saves():
	# 19. Persist changed coordinates, upgrades and pending 22, without rerolling.
	start()
	w.autosave=true
	w.cities[3].owner=0
	var p=w.parties[0]
	p.king=3
	w.map_snapshot.nodes[3].x+=1
	w.cities[0].level=5
	assert(w.buy(3,"H11"))
	assert(w.invade(22) and w.attack.city==22)
	var serial=w.b.serial
	var battle=w.attack.id
	assert(w.b.drop("H11",1,-1))
	var state=JSON.parse_string(FileAccess.get_file_as_string(path+".json"))
	assert(state.version==3 and state.map_version==1 and state.nodes[3].x==m.nodes[3].x+1)
	assert(state.pending==22 and state.next_battle==battle and state.rules_id=="continent-150-80")
	assert(w.restore() and w.pending_city==22 and w.next_battle_id==battle)
	assert(w.parties[0].hand.H11==1 and w.cities[0].level==5 and w.map_snapshot.nodes[0].level==2)
	assert(w.map_snapshot.nodes[3].x==m.nodes[3].x+1 and w.neighbors(3)==[1,5,22])
	assert(w.invade(22) and w.b.serial==serial and w.attack.id==battle)
	assert(w.b.drop("H11",1,-1) and w.b.begin())
	force_loss(1)
	assert(w.finish() and w.cities[22].owner==0 and w.parties[0].ap==0)
	for i in 2:
		assert(w.restore() and w.pending_city==-1 and w.parties[0].hand.H11==0 and w.parties[0].gold==430)
		assert(w.last_report.city==22 and w.last_report.id==battle and not w.finish())
		assert(w.save())
	var saved=JSON.parse_string(FileAccess.get_file_as_string(path+".json"))
	for key in ["pending","edges","nodes","local","king","ally","counter","stock","report","missing"]:
		var bad=state.duplicate(true)
		match key:
			"pending": bad.pending=23
			"edges": bad.edges[0]=[0,0]
			"nodes": bad.nodes[6].id=2
			"local": bad.cities[0].local=2
			"king": bad.parties[0].king=19
			"ally": bad.parties[0].ally=1
			"counter": bad.parties[0].counter=3
			"stock": bad.cities[1].sold={"H11":1}
			"report": bad.report={"city":24}
			"missing": bad.erase("map_seed")
		write_data(path+".json",bad)
		assert(w.read_candidate(path+".json").is_empty(),key)
	var backup=FileAccess.get_sha256(path+".bak")
	assert(w.restore() and w.loaded_backup and w.parties[0].gold==430)
	assert(w.save() and FileAccess.get_sha256(path+".bak")==backup)
	write_data(path+".json",{})
	write_data(path+".bak",{})
	write_data(path+".json.tmp",saved)
	assert(not w.restore() and not w.last_save_error.is_empty() and w.parties[0].gold==430)
	w.start(2,312,"EHOU")
	assert(w.save() and w.restore() and w.seats=="EHOU" and w.cities.size()==20 and w.income(0)==120)
	assert(w.parties[0].gold==420 and w.cfg.start==[0,4,19,15])
	# A real v1 save predates stat overrides; it contains original unit HP.
	assert(w.configure("original") and w.start(2,312,"EHOU") and w.save())
	var legacy=JSON.parse_string(FileAccess.get_file_as_string(path+".json"))
	assert(legacy.version==2 and not legacy.has("nodes"))
	legacy.erase("profile")
	legacy.version=1
	write_data(path+".json",legacy)
	assert(w.restore() and not w.loaded_backup and w.db.profile=="original")
	assert(w.cities.size()==20 and w.income(0)==120 and w.seats=="EHOU" and w.campaign_seed==312)
	return true

func endgame():
	# No round 101 income or restock on a capped numerical run, even for rotated seats.
	for opening in 4:
		start(opening)
		var wounded=w.cities[0].fixed[0]
		wounded.hp[0]=1
		for i in 4: w.next(1)
		assert(w.cycle==2 and w.round_history.size()==1 and w.ended==-1)
		assert(w.cities[0].fixed[0].hp[0]==1 and w.cities[0].fixed[0].id==wounded.id)
		for p in w.parties: assert(p.ap==0 and p.gold==530 and p.ledger.income==230)
	# 20. Unification requires the last neutral city AND all counters to be resolved.
	start()
	for i in [1,2,3]: w.eliminate(i)
	for n in [20,23,24]:
		for k in n: w.cities[k].owner=0
		w.check_end()
		assert(w.ended==(0 if n==24 else -1))
	start()
	for c in w.cities: c.owner=0
	w.eliminate(1)
	w.eliminate(2)
	w.parties[3].counter=18
	w.check_end()
	assert(w.ended==-1 and w.living()==2)
	w.next()
	assert(w.turn==3 and w.action_at(18).legal)
	w.next()
	assert(w.ended==0 and w.living()==1)
	return true

func regression():
	# 11. V stock per shop persists across changes of owner until next round.
	start()
	w.cities[0].level=5
	w.cities[3].owner=0
	w.cities[3].level=5
	w.parties[0].gold=1620
	assert(w.buy(0,"H15") and not w.buy(0,"H15") and w.buy(0,"H25") and w.buy(3,"H15"))
	w.next()
	w.cities[3].owner=1
	w.parties[1].gold=540
	assert(not w.buy(3,"H15"))
	# 12. A remote defense retains two survivors without replaying the card.
	start()
	w.cities[2].owner=0
	w.cities[2].level=2
	assert(w.buy(2,"O22") and w.invade(1) and w.b.begin())
	force_loss(1)
	assert(w.finish() and w.parties[0].king==1)
	w.next()
	w.cities[4].owner=1
	w.parties[1].king=4
	assert(w.invade(2) and w.attack.reverse and w.b.drop("O22",11,-1) and w.b.begin())
	var keep=2
	for s in w.b.teams[0]:
		if s.group.code=="O22":
			if keep: keep-=1
			else: s.pending=100000
	force_loss(1)
	assert(w.finish() and w.cities[2].extra[0].hp.size()==2 and w.parties[0].hand.O22==0)
	var stay=w.cities[2].extra[0]
	for i in 3: w.next()
	assert(w.invade(3) and w.b.begin())
	for g in w.b.groups: assert(g.id!=stay.id)
	force_loss(1)
	assert(w.finish() and w.cities[2].extra[0].hp.size()==2)
	# 13. One pact, peaceful passage. Identity and enemy hands cannot affect the score.
	start()
	assert(w.target().id==1 and w.target().score==5)
	assert(w.pact(1) and not w.pact(2))
	w.cities[1].owner=1
	assert(not w.invade(1) and w.action_at(1).kind=="march" and w.action_at(1).legal)
	assert(w.target().id==2 and w.pact(1))
	var choice=w.target()
	w.parties[1].hand={"O25":30}
	assert(w.target()==choice and w.invade(1))
	start()
	assert(w.pact(1))
	for c in w.cities: c.owner=0
	w.cities[1].owner=1
	w.cities[1].fixed=[]
	w.cities[2].owner=2
	w.cities[2].level=5
	w.cities[2].fixed=[]
	w.parties[2].king=2
	w.parties[2].army=[]
	assert(w.target().id==2 and w.target().score==20)
	w.cities[2].owner=0
	assert(w.ai_action() and w.parties[0].ally==-1 and w.attack.city==1)
	# 14. A saved V shop, promotion and ledger are immutable on repeated load.
	start()
	w.autosave=true
	var p=w.parties[0]
	p.gold=1100
	p.army=[w.b.make_group("O11")]
	p.army[0].xp=1
	w.cities[0].level=5
	assert(w.buy(0,"H15") and w.invade(1) and w.b.begin())
	for g in w.b.groups:
		if g.code=="O11": g.fought=true
	force_loss(1)
	assert(w.finish())
	for i in 2:
		assert(w.restore() and not w.loaded_backup)
		p=w.parties[0]
		assert(p.gold==560 and p.hand.H15==1 and p.ledger.recruit==540)
		assert(p.army[0].code=="O12" and p.army[0].xp==0 and w.last_report.id==1)
		assert(not w.buy(0,"H15") and not w.finish() and w.save())
	return true

func _initialize():
	var profiles=[w.db.profile]
	if profiles[0]!="original": profiles.append("original")
	for profile in OS.get_cmdline_user_args():
		if profile not in profiles: profiles.append(profile)
	for profile in profiles:
		assert(w.configure(profile))
		m=Generator.new(w.db).example()
		w.save_name="continent_qa_"+profile
		path="user://"+w.save_name
		if not map_rules() or not regression() or not endgame() or not saves():
			quit(1)
			return
		print("PASS continent 11-14, 17-20 ",profile," | 24 cities / cross-border 22 / fallback / legacy v1-2 / v3 / counterattack")
	quit()
