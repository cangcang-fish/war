extends "site_save.gd"

# Map V2 in save format 3. Reuse the private slots and cold-load helpers.
# Run with --headless --script tests/region_saves.gd -- original
var loaded=0

func cold_load(backup=false):
	if not super.cold_load(backup): return false
	loaded+=1
	return true

func openings(count):
	for king in "HOUE":
		assert(fresh("open"+king+str(count)))
		assert(w.start_regions(king,count,SEED,114) and w.save())
		var order=w.seats
		assert(cold_load() and w.player<count and w.seats==order and order[w.player]==king)
		assert(w.parties.size()==count and w.cfg.start.size()==count and w.cfg.codes.size()==4)
		assert(w.parties[w.player].king==12*w.player and w.parties[w.player].army.size()==4)
		for g in w.parties[w.player].army: assert(g.code[0]==king)
		for side in count:
			assert(w.parties[side].gold==(530 if side==0 else 300))
			assert(w.parties[side].ap==(2 if side==0 else 0))
	return true

func altered_snapshot(count):
	assert(fresh("snapshot"+str(count)))
	var order="EUHO"
	var side=count-1
	var home=12*side
	var snapshot=Regions.generate(w.db,2147483647,order,count)
	# Deliberately distinct from a map generated from this seed. All changes
	# are legal: identity, drawing order and historical upgrade costs survive.
	snapshot.nodes[0].name="遥关"
	snapshot.edges.reverse()
	snapshot.economy.upgrade[4]+=1
	assert(w.start(side,1073741823,order,snapshot,side))
	var old_kind=w.sites["3"].kind
	w.sites["3"].kind=w.sites["4"].kind
	w.sites["4"].kind=old_kind
	var foreign=-1
	for k in 12:
		if w.cities[k].local==3:
			foreign=k
			break
	assert(foreign>0)
	# Race index three must still provide troops on a two- or three-seat map.
	w.cities[foreign].owner=side
	w.cities[home+3].owner=side
	w.cities[home+11].owner=side
	w.refresh() # Rebuild defenders after the fixture changes the habitats and owners.
	var card=order[3]+"11"
	var neutral=w.site_at(home+3).units[0]
	assert(w.buy(foreign,card) and w.claim_site(home+3) and w.buy(home+3,neutral))
	var gold=w.parties[side].gold
	assert(w.invade(home+1) and w.b.drop(neutral,1,-1))
	assert(cold_load() and w.pending_city==home+1 and w.turn==side and w.first_seat==side)
	assert(w.player==side and w.campaign_seed==1073741823 and w.seats==order)
	assert(w.cities[0].name=="遥关" and w.map_snapshot.edges[0][0]==snapshot.edges[0][0])
	assert(w.cfg.upgrade[4]==snapshot.economy.upgrade[4] and w.sites["4"].kind==old_kind)
	assert(w.site_at(home+3).claimed and w.site_at(home+3).sold)
	assert(w.parties[side].gold==gold and w.parties[side].hand[neutral]==1)
	assert(w.parties[side].hand[card]==1 and not w.buy(home+3,neutral))
	assert(w.invade(w.pending_city) and w.retreat_from_formation())
	w.autosave=false
	for i in 2*count: w.next()
	w.autosave=true
	assert(w.cycle==3 and w.turn==side and w.round_history.size()==2)
	assert(w.parties[side].gold==gold+2*(150+80*4) and not w.site_at(home+3).sold)
	assert(w.upgrade(home+11) and w.save() and cold_load())
	assert(w.first_tier_v[0]==3 and w.first_tier_v[1]==home+11 and w.first_tier_v[2]==side)
	assert(w.parties[side].ledger.upgrade==snapshot.economy.upgrade[4])
	for row in w.round_history:
		for field in ["lands","net","five","threat"]: assert(row[field].size()==count)
	return true

func corruptions(count):
	var state=read()
	for key in ["no_players","wrong_scale","string_count","fraction","no_sites","no_lair","map_version",
			"king","turn","first","extra_party","missing_party","ally","owner","local","parcel",
			"history","first_v","bad_endpoint","bad_home","false_winner","profile"]:
		var bad=state.duplicate(true)
		match key:
			"no_players": bad.erase("players")
			"wrong_scale": bad.players=3 if count==2 else 2
			"string_count": bad.players=str(count)
			"fraction": bad.players=count-.5
			"no_sites": bad.erase("sites")
			"no_lair": bad.erase("lair")
			"map_version": bad.map_version=1
			"king": bad.player=count
			"turn": bad.turn=count
			"first": bad.first_seat=count
			"extra_party": bad.parties.append(bad.parties[0].duplicate(true))
			"missing_party": bad.parties.pop_back()
			"ally": bad.parties[0].ally=count
			"owner": bad.cities[2].owner=count
			"local": bad.cities[2].local=4
			"parcel": bad.sites["3"].owner=count
			"history": bad.history[0].lands.append(0)
			"first_v": bad.first_v[2]=count
			"bad_endpoint": bad.edges[0][1]=count*12
			"bad_home": bad.starts[0]=1
			"false_winner": bad.ended=count
			"profile": bad.profile=null
		reject(bad,key)
	# Reject a bad staged commit before rotating either good copy. Then test
	# fallback when the primary loses its map ownership data between sessions.
	assert(w.save())
	var main=FileAccess.get_sha256(path+".json")
	var backup=FileAccess.get_sha256(path+".bak")
	w.parties[0].ally=count
	assert(not w.save() and FileAccess.get_sha256(path+".json")==main)
	assert(FileAccess.get_sha256(path+".bak")==backup)
	state.erase("sites")
	write(state)
	assert(cold_load(true) and w.map_snapshot.players==count and w.cities[0].name=="遥关")
	assert(w.save() and FileAccess.get_sha256(path+".bak")==backup and cold_load())
	return true

func endings(count):
	var side=count-1
	assert(fresh("end"+str(count)))
	var snapshot=Regions.generate(w.db,SEED,"HOUE",count)
	assert(w.start(side,114,"HOUE",snapshot,side))
	for city in w.cities: city.owner=side
	for i in range(1,side): w.eliminate(i)
	w.cities[1].owner=-1
	w.refresh()
	w.parties[0].counter=0
	w.check_end()
	assert(w.ended==-1 and w.save() and cold_load())
	w.next()
	assert(w.turn==0 and w.parties[0].counter==0 and w.parties[0].tax_lands==0)
	w.next()
	assert(w.ended==side and cold_load() and w.ended==side)
	var legacy=read()
	legacy.ended=-1
	write(legacy)
	assert(cold_load() and w.ended==side and w.pending_city==-1 and w.cities[1].owner==-1)
	assert(w.start(side,114,"HOUE",snapshot,side))
	for city in w.cities: city.owner=0
	w.refresh()
	for i in range(1,count): w.eliminate(i)
	w.check_end()
	assert(w.ended==4 and w.save() and cold_load() and w.ended==4)
	var bad=read()
	bad.ended=0
	reject(bad,"AI seat overriding player defeat")
	return true

func advance_round():
	w.autosave=false
	for i in w.parties.size(): w.next()
	w.autosave=true

func lair_contest(count):
	assert(fresh("contest"+str(count)))
	assert(w.start(0,114,"HOUE",Regions.generate(w.db,SEED,"HOUE",count)))
	# Both kings hold adjacent cores. Force only casualties at a tick boundary;
	# battle settlement, retreat, payment, restocking and save are live actions.
	for side in 2:
		var k=side*12+11
		w.cities[k].owner=side
		w.parties[side].king=k
	w.refresh()
	advance_round()
	assert(w.cycle==2 and w.claim_lair() and w.buy(11,"N11"))
	var ready=w.cycle+3
	assert(w.save() and cold_load() and w.dragon_ready==ready)
	w.next()
	assert(w.turn==1 and w.invade(11) and w.attack.reverse)
	assert(w.b.drop("N11",48,-1) and w.b.hand.N11==0)
	assert(cold_load() and w.pending_city==11 and w.parties[0].hand.N11==1)
	assert(w.invade(w.pending_city) and w.b.begin())
	for s in w.b.teams[0]: s.pending=s.hp
	w.b.step()
	assert(w.b.winner==1 and w.finish() and cold_load())
	assert(w.cities[11].owner==1 and w.lair_owner()==-1 and w.lair_gate==-1)
	assert(w.dragon_ready==ready and w.dragon_owned(0) and not w.dragon_owned(1))
	assert(w.parties[0].king==0 and w.parties[1].king==11 and not w.claim_lair())
	advance_round()
	assert(w.claim_lair() and w.parties[1].ap==0 and not w.buy(11,"N11"))
	assert(w.save() and cold_load() and w.lair_owner()==1 and w.dragon_ready==ready)
	advance_round()
	assert(w.cycle==ready-1 and not w.buy(11,"N11"))
	advance_round()
	assert(w.cycle==ready and w.buy(11,"N11") and w.save() and cold_load())
	assert(w.dragon_owned(0) and w.dragon_owned(1) and w.dragon_ready==ready+3)
	assert(w.station(11,"N11") and w.transfer(11,w.cities[11].extra[0]))
	assert(w.invade(9) and not w.attack.reverse and w.b.begin())
	for s in w.b.alive:
		if s.team==1 or s.group.code=="N11": s.pending=s.hp
	w.b.step()
	assert(w.b.winner==0 and w.finish() and cold_load())
	assert(w.dragon_owned(0) and not w.dragon_owned(1) and w.dragon_ready==ready+3)
	assert(w.lair_owner()==1 and not w.buy(11,"N11"))
	return true

func first_capture(count):
	assert(fresh("capture"+str(count)))
	assert(w.start(0,114,"HOUE",Regions.generate(w.db,SEED,"HOUE",count)))
	assert(w.defense(w.cities[11]).size()==count+3)
	assert(w.defense(w.cities[1]).size()==1)
	# Only one animal actually enters. A fallen guard is still eligible.
	w.parties[0].king=1
	var town=w.cities[3]
	var code=town.neutral[1].code
	town.neutral.remove_at(0)
	assert(w.invade(3) and cold_load() and w.pending_city==3)
	assert(w.invade(3) and w.b.begin())
	for s in w.b.teams[1]: s.pending=s.hp
	w.b.step()
	assert(w.b.winner==0 and w.finish())
	assert(not w.finish() and cold_load())
	assert(w.capture_card(w.last_report)==code and w.parties[0].hand[code]==1)
	assert(not w.parties[0].ledger.bought.has(code) and not w.sites["3"].sold)
	assert(w.station(3,code) and w.save() and cold_load())
	assert(w.cities[3].neutral.is_empty() and w.cities[3].extra[0].code==code)
	var bad=read()
	bad.parties[0].hand[code]=1
	reject(bad,"gift counted twice")
	return true

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--"): profile=arg
	for count in [2,3,4]:
		if not first_capture(count) or not openings(count) or not altered_snapshot(count) or not corruptions(count) or not endings(count):
			verify(false,"regional save "+str(count)+" "+w.last_save_error)
		if count>=3 and not lair_contest(count):
			verify(false,"lair campaign "+str(count)+" "+w.last_save_error)
	print("REGION_SAVES profile=",profile," loads=",loaded," rejected=",rejected," failures=",errors.size())
	quit(int(not errors.is_empty()))
