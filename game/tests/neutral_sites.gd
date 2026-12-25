extends SceneTree
const Campaign = preload("../core/campaign.gd")
var w = Campaign.new()
var path = "user://neutral_sites_qa.json"

func fresh():
	w.autosave=false
	w.save_name="neutral_sites_qa"
	return w.start_continent("H",20261225,491,"HOUE")

func layout():
	assert(fresh())
	var sites=w.sites.duplicate(true)
	assert(sites.size()==8 and w.cities.size()==24)
	for n in range(1,11): assert(w.db.units.has("N%02d"%n))
	assert(w.start_continent("O",20261225,729,"EHOU"))
	assert(w.sites==sites)
	var seen=[]
	for k in 24:
		var offer=w.site_at(k)
		if k%6 not in [3,5]:
			assert(offer.is_empty() and not w.claim_site(k))
			continue
		assert(not offer.claimed and not offer.sold and not w.claim_site(k))
		assert(offer.units.size()==2)
		if k%6==5: assert(offer.units==["N09","N10"])
		else:
			for id in offer.units:
				assert(id not in seen)
				seen.append(id)
		offer.units.clear()
		assert(w.site_at(k).units.size()==2)
	assert(seen.size()==8 and w.site_at(-1).is_empty() and w.site_at(24).is_empty())
	assert(w.start(0) and w.sites.is_empty() and w.db.units.size()==112)
	w.cities[3].owner=0
	assert(w.site_at(3).is_empty() and not w.claim_site(3) and not w.buy(3,"N01"))
	return true

func recruitment():
	assert(fresh())
	var p=w.parties[0]
	w.cities[3].owner=0
	var ids=w.site_at(3).units
	var income=w.income(0)
	p.gold=79
	assert(not w.claim_site(3) and p.gold==79 and p.ledger.site==0)
	p.gold=80
	assert(not w.buy(3,ids[0]) and w.claim_site(3))
	assert(p.gold==0 and p.ledger.site==80 and p.ap==2 and w.income(0)==income)
	assert(not w.buy(3,ids[0]) and not w.site_at(3).sold)
	p.gold=1600
	assert(not w.claim_site(3) and not w.buy(0,ids[0]) and not w.buy(3,"N09"))
	assert(w.cities[3].level==2 and w.buy(3,ids[1]) and p.gold==1360)
	assert(not w.buy(3,ids[0]) and not w.buy(3,ids[1]) and p.gold==1360)
	assert(p.ledger.site==80 and p.ledger.recruit==240 and p.ledger.bought[ids[1]]==1)
	assert(w.station(0,ids[1]) and w.transfer(0,w.cities[0].extra[0]))
	assert(p.army.back().code==ids[1] and not w.station(0,ids[1]))
	for k in [5,11]:
		w.cities[k].owner=0
		assert(w.claim_site(k) and w.buy(k,"N09") and not w.buy(k,"N10"))
	assert(p.hand.N09==2 and p.gold==480 and p.ap==2)
	for i in 4: w.next()
	assert(w.site_at(3).claimed and not w.site_at(3).sold and w.buy(3,ids[0]))
	assert(w.buy(5,"N10") and w.buy(11,"N10"))
	return true

func force_loss(team):
	for s in w.b.teams[team]: s.pending=100000
	w.b.step()

func defense_and_capture():
	assert(fresh())
	var p=w.parties[0]
	w.cities[3].owner=0
	var ids=w.site_at(3).units
	assert(w.claim_site(3) and w.buy(3,ids[0]))
	for i in 4: w.next()
	assert(w.buy(3,ids[1]))
	w.next()
	w.cities[22].owner=1
	w.parties[1].king=22
	assert(w.invade(3) and w.attack.reverse and w.b.drop(ids[0],11,-1) and w.b.begin())
	force_loss(1)
	assert(w.finish() and w.site_at(3).claimed and w.site_at(3).sold)
	assert(w.cities[3].extra[0].code==ids[0] and p.hand[ids[0]]==0 and p.hand[ids[1]]==1)
	w.next()
	w.cities[5].owner=2
	w.parties[2].king=5
	assert(w.invade(3) and w.attack.reverse and w.b.begin())
	force_loss(0)
	assert(w.finish() and w.cities[3].owner==2 and not w.site_at(3).claimed)
	assert(w.site_at(3).sold and w.claim_site(3) and not w.buy(3,ids[0]))
	assert(w.parties[2].ledger.site==80 and p.hand[ids[1]]==1)
	for i in 4: w.next()
	assert(w.buy(3,ids[0]) and p.hand[ids[1]]==1)
	return true

func write_snapshot(data):
	var file=FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()

func saves():
	assert(fresh())
	w.autosave=true
	w.cities[3].owner=0
	assert(w.save())
	var legacy=JSON.parse_string(FileAccess.get_file_as_string(path))
	legacy.erase("sites")
	for party in legacy.parties: party.ledger.erase("site")
	write_snapshot(legacy)
	assert(w.restore() and not w.loaded_backup and not w.site_at(3).claimed)
	assert(w.parties[0].ledger.site==0 and w.parties[0].gold==530)
	var ids=w.site_at(3).units
	assert(w.claim_site(3) and w.buy(3,ids[1]) and w.save())
	for i in 2:
		assert(w.restore() and not w.loaded_backup and w.site_at(3).claimed and w.site_at(3).sold)
		assert(not w.buy(3,ids[0]) and w.parties[0].hand[ids[1]]==1 and w.parties[0].gold==210)
		assert(w.save())
	var valid=JSON.parse_string(FileAccess.get_file_as_string(path))
	for key in ["missing","kind","owner","sold","ledger","old","fixed"]:
		var bad=valid.duplicate(true)
		match key:
			"missing": bad.sites.erase("3")
			"kind": bad.sites["3"].kind=bad.sites["9"].kind
			"owner": bad.sites["3"].owner=1
			"sold": bad.sites["3"].sold=1
			"ledger": bad.parties[0].ledger.site=0
			"old":
				bad.erase("sites")
				for party in bad.parties: party.ledger.erase("site")
			"fixed": bad.cities[3].fixed[0].code=ids[1]
		write_snapshot(bad)
		assert(w.read_candidate(path).is_empty(),key)
	assert(w.restore() and w.loaded_backup and w.site_at(3).sold and w.parties[0].gold==210)
	assert(w.start(0) and w.save() and w.restore() and w.sites.is_empty() and w.db.units.size()==112)
	return true

func ai_budget():
	assert(fresh())
	w.cities[3].owner=0
	var p=w.parties[0]
	var code=w.site_at(3).units[1]
	var rng=w.decision_rng(10)
	var ranged=w.db.units[code].range>=2
	assert(w.find_recruit([3],ranged,319,rng)[1]!=code)
	var pick=w.find_recruit([3],ranged,320,rng)
	assert(pick==[3,code] and p.ledger.site==0)
	p.gold=319
	assert(not w.purchase_selection(pick) and p.gold==319 and not w.site_at(3).claimed)
	p.gold=320
	assert(w.purchase_selection(pick) and p.gold==0 and p.hand[code]==1)
	assert(p.ledger.site==80 and p.ledger.recruit==240 and not w.purchase_selection(pick))
	return true

# Exercise normal AI turns from a fresh continent. The human skips turns.
# No transfers of gold, ownership or troops, and no forced combat outcomes.
func natural():
	assert(w.configure("original"))
	assert(w.start_continent("E",20261225,20261225,"HOUE"))
	for action in 40:
		if w.ended>=0: break
		var side=w.turn
		var p=w.parties[side]
		if side!=w.player:
			if w.ai_action(): assert(w.resolve_ai())
			assert(p.gold==w.cfg.gold+p.ledger.income-p.ledger.supply-p.ledger.upgrade-p.ledger.site-p.ledger.recruit)
			if p.ledger.site>0:
				for code in p.ledger.bought:
					if code.begins_with("N"):
						print("PASS natural AI | seeds 20261225 / HOUE | cycle ",w.cycle," side ",side," | ",code," x ",p.ledger.bought[code]," | ledger ",p.ledger," | balance ",p.gold)
						return true
				assert(false,"AI claimed a site without buying a card")
		w.next()
	assert(false,"No AI acquired a neutral within ten rounds")
	return false

func _initialize():
	if not layout() or not recruitment() or not defense_and_capture() or not saves() or not ai_budget():
		quit(1)
		return
	print("PASS neutral sites | layout / unlock costs / per-site stock / garrison / siege / save migration / AI budget")
	if "natural" in OS.get_cmdline_user_args() and not natural():
		quit(1)
		return
	quit()
