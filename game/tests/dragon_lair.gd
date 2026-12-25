extends SceneTree

const Campaign=preload("../core/campaign.gd")
const Regions=preload("../core/map/regions.gd")
const Generator=preload("../core/map/generator.gd")
const Sites=preload("../core/map/sites.gd")
var w=Campaign.new()

# Exercise the three regional data sets independently of the classic campaign
# menu and its four-seat save format. Use real unit groups and fixed guards.
func fresh(players):
	w.autosave=false
	w.save_name="dragon_lair_qa"
	if not w.start(0,113,"HOUE",Generator.new(w.db).example("HOUE",20261225)): return false
	var m=Regions.generate(w.db,20261225,"HOUE",players)
	if m.is_empty() or not Regions.validate_map(m,w.db).is_empty(): return false
	w.install_map(m)
	w.parties.resize(players)
	for side in players: w.parties[side].king=m.starts[side]
	w.cities.clear()
	for node in m.nodes:
		w.cities.append({id=node.id,owner=m.starts.find(node.id),local=w.cfg.codes.find(node.race),
			level=node.level,name=node.name,fixed=[],extra=[],sold={},up=-1})
	w.sites=Sites.create(m)
	w.refresh()
	return w.cities.size()==12*players and w.sites.size()==4*players and w.has_lair()==(players>=3)

func advance_round():
	if w.parties.size()==4:
		for i in 4: w.next()
	else:
		# No fourth seat in this fixture. Advance to the next turn of this same
		# side and use the game's actual restocking and tax commands.
		w.cycle+=1
		w.refresh()
		w.open_turn()

func force_loss(team):
	for soldier in w.b.teams[team]: soldier.pending=100000
	w.b.step()

func round_trip():
	var state=w.map_snapshot.duplicate(true)
	state.merge({version=3,cycle=w.cycle,parties=w.parties,cities=w.cities,sites=w.sites,
		lair={gate=w.lair_gate,ready=w.dragon_ready}})
	return JSON.parse_string(JSON.stringify(state,"",false,true))

func valid(state):
	return Regions.validate_map(state,w.db).is_empty() and Sites.valid(state,w.site_cost) and Sites.valid_lair(state)

func small():
	assert(fresh(2))
	var p=w.parties[0]
	p.gold=2000
	p.king=11
	w.cities[11].owner=0
	assert(not w.has_lair() and not w.claim_lair() and not w.buy(11,"N11") and p.ap==2)
	assert(w.claim_site(11) and w.buy(11,"N10") and p.gold==1560)
	assert(not w.buy(11,"N11") and valid(round_trip()))
	for error in ["gate","stock","order","inventory"]:
		var bad=round_trip()
		match error:
			"gate": bad.lair.gate=11
			"stock": bad.lair.ready=4
			"order": bad.parties[0].ledger.bought.N11=1
			"inventory": bad.parties[0].hand.N11=1
		assert(not Sites.valid_lair(bad),error)
	return true

func ownership(players):
	assert(fresh(players))
	var p=w.parties[0]
	assert(w.db.units.N11.tier==5 and w.db.units.N11.price==540)
	assert(w.lair_gate==-1 and w.lair_owner()==-1 and w.dragon_ready==1)
	assert(not w.claim_lair() and not w.buy(0,"N11"))
	p.king=11
	assert(not w.claim_lair() and p.ap==2)
	w.cities[11].owner=0
	w.cities[23].owner=0
	p.gold=2000
	p.ap=1
	assert(not w.claim_lair() and not w.buy(11,"N11") and p.ap==1)
	p.ap=2
	assert(w.claim_lair() and w.lair_owner()==0 and w.lair_gate==11 and not w.claim_lair())
	assert(p.ap==0 and p.gold==2000 and w.income(0)==390)
	assert(not w.buy(23,"N11") and not w.buy(-1,"N11") and not w.buy(players*12,"N11"))
	p.gold=539
	assert(not w.buy(11,"N11") and w.dragon_ready==1 and p.gold==539)
	p.gold=980
	assert(w.claim_site(11) and w.buy(11,"N09") and w.site_at(11).sold)
	assert(w.buy(w.lair_gate,"N11") and p.gold==0 and w.dragon_ready==4)
	assert(p.ledger.site==80 and p.ledger.recruit==900 and p.ledger.bought.N11==1)
	assert(w.dragon_owned(0) and p.hand.N11==1 and not w.buy(11,"N11") and valid(round_trip()))
	# The dragon's three-round cooldown and ownership cap are independent.
	for i in 3: advance_round()
	assert(w.cycle==4 and p.gold>=540 and not w.buy(11,"N11"))
	assert(w.station(11,"N11") and w.dragon_owned(0) and not w.buy(11,"N11") and valid(round_trip()))
	assert(w.transfer(11,w.cities[11].extra[0]) and p.army.back().code=="N11")
	assert(w.dragon_owned(0) and not w.buy(11,"N11") and valid(round_trip()))
	# A real battle settlement removes the dragon from the army.
	assert(w.invade(10) and w.b.begin())
	force_loss(0)
	assert(w.finish() and not w.dragon_owned(0) and w.lair_gate==11)
	assert(w.buy(11,"N11") and p.ledger.bought.N11==2 and w.dragon_ready==7 and valid(round_trip()))
	return true

func capture(players):
	assert(fresh(players))
	w.cities[11].owner=0
	w.parties[0].king=11
	w.parties[0].gold=540
	assert(w.claim_lair() and w.buy(11,"N11"))
	w.next()
	w.cities[23].owner=1
	w.parties[1].king=23
	assert(not w.claim_lair() and not w.buy(11,"N11") and w.parties[1].ap==2)
	assert(w.invade(11) and w.attack.reverse and w.b.begin())
	force_loss(0)
	assert(w.finish() and w.cities[11].owner==1 and w.lair_owner()==-1)
	assert(w.lair_gate==-1 and w.dragon_ready==4 and w.dragon_owned(0) and valid(round_trip()))
	assert(not w.claim_lair() and not w.buy(11,"N11"))
	advance_round()
	assert(w.cycle==2 and w.claim_lair() and w.lair_owner()==1)
	assert(w.parties[1].gold>=540 and not w.buy(11,"N11"))
	advance_round()
	assert(w.cycle==3 and not w.buy(11,"N11"))
	advance_round()
	assert(w.cycle==4 and w.buy(11,"N11") and w.dragon_ready==7)
	assert(w.dragon_owned(0) and w.dragon_owned(1) and valid(round_trip()))
	return true

func serialization(players):
	assert(fresh(players) and valid(round_trip()))
	var gate=12*players-1
	w.cities[gate].owner=0
	w.parties[0].king=gate
	w.parties[0].gold=900
	assert(w.claim_lair() and w.buy(gate,"N11") and w.station(gate,"N11"))
	var state=round_trip()
	assert(valid(state) and state.lair.gate==gate and state.lair.ready==4)
	assert(state.cities[gate].extra[0].code=="N11" and state.parties[0].gold==360)
	for error in ["missing","gate","vacant","fraction","negative","early","late","count","ledger","unknown","site","parcel"]:
		var bad=state.duplicate(true)
		match error:
			"missing": bad.erase("lair")
			"gate": bad.lair.gate=0
			"vacant": bad.lair.gate=23
			"fraction": bad.lair.gate=gate-0.5
			"negative": bad.lair.ready=-1
			"early": bad.lair.ready=3
			"late": bad.lair.ready=5
			"count": bad.parties[0].hand.N11=1
			"ledger": bad.parties[0].ledger.bought.N11=0
			"unknown": bad.lair.gate=players*12
			"site": bad.sites[str(gate)].kind=0
			"parcel": bad.sites["3"].owner=players
		assert(not valid(bad),error)
	return true

func legacy():
	w.save_name="dragon_lair_legacy_qa"
	w.autosave=true
	for snapshot in [null,Generator.new(w.db).example("HOUE",20261225)]:
		assert(w.start(0,113,"HOUE",snapshot) and w.save() and w.restore() and not w.loaded_backup)
		assert(w.cities.size()==(20 if snapshot==null else 24))
		w.cities[5].owner=0
		w.parties[0].king=5
		w.parties[0].gold=1000
		assert(not w.has_lair() and not w.claim_lair() and not w.buy(5,"N11"))
	return true

func ai(players):
	assert(fresh(players))
	w.next()
	var p=w.parties[1]
	w.cities[23].owner=1
	p.king=23
	p.gold=540
	assert(not w.prepare())
	assert(w.lair_owner()==1 and w.lair_gate==23 and w.dragon_ready==4)
	assert(w.dragon_owned(1) and p.hand.N11==1 and p.ap==0)
	assert(p.gold==0 and p.ledger.recruit==540 and p.ledger.bought.N11==1 and valid(round_trip()))
	return true

func _initialize():
	if not small() or not legacy():
		quit(1)
		return
	for players in [3,4]:
		if not ownership(players) or not capture(players) or not serialization(players) or not ai(players):
			quit(1)
			return
	print("PASS regional lair fixtures | small/legacy excluded | 3/4 players | 2 AP / 540 gold / holder cap / loss / 3 rounds / JSON / AI")
	quit()
