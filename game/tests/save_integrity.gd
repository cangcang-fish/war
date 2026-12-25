extends SceneTree
# Exercise the on-disk commit boundary, including the short gap between a failed
# counterattack and next(). Use a separate slot for every scenario and run.
const Campaign=preload("../core/campaign.gd")
const Generator=preload("../core/map/generator.gd")
var w=Campaign.new()
var path=""
var rejected=0

func start_case(tag,opening=0):
	w.save_name="integrity_%s_%s_%d"%[w.db.profile,tag,OS.get_process_id()]
	path="user://"+w.save_name
	w.autosave=true
	assert(w.start(0,8143,"HOUE",Generator.new(w.db).example(),opening))
	return true

func read():
	return JSON.parse_string(FileAccess.get_file_as_string(path+".json"))

func write(data,ext=".json"):
	var f=FileAccess.open(path+ext,FileAccess.WRITE)
	f.store_string(JSON.stringify(data,"",false,true))
	f.close()

func rejects(state):
	write(state,".invalid")
	assert(w.read_candidate(path+".invalid").is_empty())
	rejected+=1
	return true

func reject_changes(state,changes):
	for change in changes:
		var bad=state.duplicate(true)
		var branch=bad
		var keys=change[0]
		for i in keys.size()-1: branch=branch[keys[i]]
		branch[keys.back()]=change[1]
		assert(rejects(bad),str(keys))
	return true

func defeat(team):
	for s in w.b.teams[team]: s.pending=100000
	w.b.step()

func failed_counter():
	assert(start_case("counter"))
	# Give the defender more cards than will fit in a single defense.
	w.cities[7].owner=0
	w.parties[0].king=7
	w.parties[1].hand={"O31":18}
	assert(w.invade(6) and w.b.begin())
	defeat(1)
	assert(w.finish() and w.parties[1].counter==6 and not w.parties[1].out)
	w.next()
	assert(w.turn==1 and w.parties[1].tax_lands==0 and w.invade(6))
	assert(w.restore() and not w.loaded_backup and w.pending_city==6)
	assert(w.invade(6) and w.attack.reverse and w.b.begin())
	defeat(1)
	assert(w.finish() and w.ended==-1 and w.parties[1].out)
	var battle=w.last_report.id
	assert(w.restore() and not w.loaded_backup and w.pending_city==-1)
	assert(w.turn==1 and w.parties[1].ap==0 and w.parties[1].out)
	assert(w.last_report.id==battle and not w.finish())
	w.next()
	assert(w.turn==2 and w.parties[2].gold==530)
	return true

func commits():
	assert(start_case("commits") and w.save())
	assert(w.buy(0,"H11") and w.save())
	var original=FileAccess.get_sha256(path+".json")
	var backup=FileAccess.get_sha256(path+".bak")
	# Never promote an unreadable commit, even if the next save would succeed.
	w.parties[0].army[0].hp[0]=0
	assert(not w.save() and not w.last_save_error.is_empty())
	assert(FileAccess.get_sha256(path+".json")==original and FileAccess.get_sha256(path+".bak")==backup)
	assert(w.restore() and not w.loaded_backup and w.parties[0].gold==430)
	assert(not w.save(23) and FileAccess.get_sha256(path+".json")==original)
	write({"version":3})
	assert(w.restore() and w.loaded_backup and w.parties[0].gold==530)
	assert(w.save() and FileAccess.get_sha256(path+".bak")==backup)
	assert(w.restore() and not w.loaded_backup and w.parties[0].gold==530)
	# Neither candidate is usable. The interrupted battle in memory must survive.
	assert(w.invade(1) and w.b.begin())
	var before=w.b.serial
	var damaged=read()
	write(damaged,".json.tmp")
	var profile=w.db.profile
	damaged.profile="original" if profile=="beta2" else "beta2"
	damaged.parties[0].king=99
	write(damaged)
	write({},".bak")
	assert(not w.restore() and not w.last_save_error.is_empty())
	assert(w.db.profile==profile and w.b.serial==before and w.attack.city==1 and w.b.running)
	return true

func interruption():
	assert(start_case("interrupt"))
	w.cities[3].owner=0
	w.parties[0].king=3
	assert(w.buy(0,"H11") and w.invade(22))
	var id=w.attack.id
	var serial=w.b.serial
	assert(w.b.drop("H11",1,-1) and w.b.begin() and not w.save())
	assert(w.restore() and not w.loaded_backup and w.pending_city==22)
	assert(not w.b.running and w.b.groups.is_empty() and w.b.alive.is_empty() and w.b.hand.is_empty())
	assert(w.save() and w.restore() and w.pending_city==22)
	assert(w.parties[0].hand.H11==1 and w.parties[0].army[0].id is int)
	assert(w.invade(w.pending_city) and w.attack.id==id and w.b.serial==serial and w.b.begin())
	defeat(1)
	assert(w.finish() and w.restore() and not w.loaded_backup)
	assert(w.last_report.id==id and w.pending_city==-1 and not w.finish())
	var state=read()
	var row=state.report.groups[0]
	assert(reject_changes(state,[
		[["report","id"],state.next_battle], [["report","cycle"],state.cycle+1],
		[["report","groups",0,"code"],{}], [["report","groups",0,"final"],[]],
		[["report","losses",0],state.report.losses[0]+1], [["report","seconds"],[]],
		[["report","groups",0,"kind"],[]], [["report","groups",0,"fought"],1],
		[["report","groups",0,"code"],"HK"], [["report","groups",0,"id"],state.serial+1],
		[["report","groups",1,"id"],row.id], [["report","groups",0,"replaced"],true],
		[["report","groups",0,"final"],"O25"], [["report","groups",0,"health"],-1],
		[["report","groups",0,"new_xp"],100], [["report","groups",0,"remaining"],0]
	]))
	state.report.seconds=INF
	assert(not w.valid_report(state.report,w.db.units,24))
	return true

func endgame():
	assert(start_case("ending") and w.save())
	var state=read()
	assert(reject_changes(state,[
		[["first_seat"],4], [["ended"],0], [["ended"],4], [["parties",1,"army"],false],
		[["parties",0,"army",0,"kind"],{}], [["parties",0,"army",0,"code"],[]],
		[["parties",1,"army",0,"id"],state.parties[0].army[0].id],
		[["parties",0,"army",0,"xp"],4], [["parties",0,"tax_lands"],81],
		[["cities",0,"sold"],{"H15":1}], [["cities",0,"fixed",0,"xp"],1],
		[["parties",0,"taken"],{"-0":1}], [["parties",0,"ledger","bought"],null]
	]))
	var orphan=state.duplicate(true)
	var extra=orphan.parties[0].army.pop_back()
	extra.kind="extra"
	orphan.cities[1].extra.append(extra)
	assert(rejects(orphan))
	state.cities[0].owner=1
	state.parties[0].out=true
	state.parties[0].ap=0
	assert(rejects(state))
	state.ended=4
	write(state)
	assert(w.restore() and not w.loaded_backup and w.ended==4)
	for city in state.cities: city.owner=-1
	for p in state.parties: p.out=true
	assert(rejects(state))
	assert(start_case("unify"))
	for city in w.cities: city.owner=0
	w.eliminate(1)
	w.eliminate(2)
	w.parties[3].counter=18
	w.check_end()
	assert(w.ended<0 and w.save())
	state=read()
	assert(reject_changes(state,[
		[["ended"],0], [["cities",18,"owner"],-1], [["parties",3,"army"],[]]
	]))
	w.next()
	assert(w.turn==3 and w.restore() and w.parties[3].counter==18)
	w.next()
	assert(w.ended==0 and w.restore() and not w.loaded_backup and w.ended==0)
	assert(reject_changes(read(),[[["ended"],-1],[["ended"],3]]))
	return true

func compatibility():
	assert(start_case("migration",2) and w.save() and w.restore())
	assert(w.turn==2 and w.first_seat==2)
	for i in 2: w.next()
	assert(w.turn==0 and w.cycle==1)
	var state=read()
	var old_layout=w.sites.duplicate(true)
	state.erase("sites")
	state.erase("first_seat")
	for p in state.parties: p.ledger.erase("site")
	write(state)
	assert(w.restore() and not w.loaded_backup and w.first_seat==0)
	assert(not old_layout.is_empty() and w.sites==old_layout and w.parties[0].ledger.site==0 and w.parties[0].gold==530)
	assert(w.start(2,91,"EHOU",null,2) and w.save() and w.restore())
	assert(w.seats=="EHOU" and w.first_seat==2 and w.cities.size()==20 and w.income(2)==120)
	state=read()
	assert(reject_changes(state,[
		[["parties",0,"king"],3], [["parties",1,"out"],true], [["parties",0,"counter"],0],
		[["parties",2,"tax_lands"],{}], [["ended"],2], [["pending"],2]
	]))
	if w.db.profile=="original":
		assert(w.start(0) and w.save())
		state=read()
		state.version=1
		for key in ["profile","seed","seats","first_seat","pending","next_battle","report"]: state.erase(key)
		for p in state.parties:
			for key in ["ledger","king_slot","tax_base","tax_lands","taken","losses","repeat_count"]: p.erase(key)
		write(state)
		assert(w.configure("beta2") and w.restore() and not w.loaded_backup)
		assert(w.db.profile=="original" and w.parties[0].gold==420 and w.parties[0].ledger.income==0)
		assert(w.invade(1) and w.b.begin())
		defeat(1)
		assert(w.finish() and w.restore() and not w.loaded_backup and w.last_report.id==1)
		state=read()
		state.erase("next_battle")
		write(state)
		assert(w.restore() and not w.loaded_backup and w.next_battle_id==2)
	return true

func _initialize():
	var profiles=["original"]
	if w.db.profile!="original": profiles.append(w.db.profile)
	for preset in OS.get_cmdline_user_args():
		if preset not in profiles: profiles.append(preset)
	for profile in profiles:
		rejected=0
		assert(w.configure(profile))
		if not failed_counter() or not commits() or not interruption() or not endgame() or not compatibility():
			quit(1)
			return
		print("PASS save integrity ",profile," | ",rejected," corrupt states rejected, counterattack, backup, interruption, ending, v1-3")
	quit()
