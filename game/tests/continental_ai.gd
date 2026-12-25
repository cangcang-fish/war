extends SceneTree
const Campaign=preload("../core/campaign.gd")
const Generator=preload("../core/map/generator.gd")
var world=Campaign.new()

func fresh():
	assert(world.start(-1,911,"HOUE",Generator.new(world.db).example()))
	return true

func priorities():
	assert(fresh())
	var w=world
	var p=w.parties[0]
	assert(w.cfg.ai.get("target_ties",0)==0 and w.cfg.ai.get("lair_priority",0)==0)
	assert(w.expedition_power()==400 and w.target().id==1 and w.target().score==5)
	# Rival at 3 has two guards worth 260. One step via A, level II,
	# tied for the lead (two cities), +1 strength band => 4 + 6 + 1 - 3.
	w.cities[1].owner=0
	w.cities[3].owner=1
	assert(w.target().id==3 and w.target().path==[1] and w.target().score==8)
	w.cities[2].owner=2
	assert(w.pact(1))
	w.cities[7].owner=1
	assert(w.target().id==2 and w.target().score==11)
	assert(w.target(true).id==3 and w.target(true).score==8)
	# Only four scoring terms apply, including on core cities next to the lair.
	assert(fresh())
	p=w.parties[0]
	p.king=3
	w.cities[3].owner=0
	w.cities[5].fixed=[]
	w.cities[22].fixed=[]
	assert(w.target().id==5 and w.target().score==12)
	w.lair_gate=5
	assert(w.target().id==5 and w.target().score==12)
	var baseline=w.target()
	w.player=2
	w.parties[2].hand={"U25":200}
	assert(w.target()==baseline)
	return true

func transfers():
	assert(fresh())
	var w=world
	w.cfg.ai["detach_repeats"]=0
	w.cfg.ai["detach_radius"]=1
	w.cfg.ai["detach_limit"]=2
	w.cfg.ai["fortify_ratio"]=.8
	var p=w.parties[0]
	var rival=w.parties[1]
	var army=p.army.duplicate()
	assert(w.leave_guard(w.target())==0)
	w.cities[2].owner=1
	rival.king=2
	for i in 2: rival.army.append(w.b.make_group("O11"))
	assert(w.target().id==1)
	var gold=p.gold
	var serial=w.b.serial
	var ids={}
	for group in army: ids[group.id]=true
	var left=w.leave_guard(w.target())
	assert(left==2 and w.cities[0].extra.size()==2 and p.army.size()==2)
	assert(w.expedition_power()==200 and w.power(w.cities[0].extra)==200)
	assert(w.cards(p)==0 and gold==p.gold and serial==w.b.serial)
	assert(w.invade(1))
	for g in w.b.groups:
		if g.team==0 and g.kind!="king": assert(ids.erase(g.id))
	for g in w.cities[0].extra:
		assert(g.kind=="extra" and ids.erase(g.id))
	assert(ids.is_empty())
	# Do not send a weaker expedition, nor leave troops twice.
	assert(fresh())
	w.cfg.ai["detach_repeats"]=0
	w.cfg.ai["detach_radius"]=1
	w.cfg.ai["detach_limit"]=9
	w.cities[2].owner=1
	w.parties[1].king=2
	for i in 6: w.parties[1].army.append(w.b.make_group("O11"))
	for i in 2: w.cities[1].fixed.append(w.b.make_group("E51","fixed"))
	assert(w.target().id==1 and w.leave_guard(w.target())==1)
	assert(w.leave_guard(w.target())==0 and w.expedition_power()==300)
	return true

func repeated_captures():
	assert(fresh())
	var w=world
	var p=w.parties[0]
	var ai=w.cfg.ai
	ai["detach_limit"]=1
	ai["detach_repeats"]=3
	ai["detach_radius"]=3
	ai["fortify_ratio"]=.8
	w.cities[5].owner=1
	w.parties[1].king=5
	assert(w.roads.distance(0,5)==3)
	var choice=w.target()
	p.repeat_count=2
	assert(w.leave_guard(choice)==0)
	p.repeat_count=3
	p.ally=1
	assert(w.leave_guard(choice)==0)
	p.ally=-1
	ai.detach_radius=2
	assert(w.leave_guard(choice)==0)
	ai.detach_radius=3
	var wallet=p.gold
	assert(w.leave_guard(choice)==1)
	assert(p.gold==wallet and w.cities[0].extra.size()==1 and p.army.size()==3)
	assert(w.target().id==1 and w.target().score==4)
	return true

func card_capacity():
	assert(fresh())
	var w=world
	w.player=1
	var p=w.parties[0]
	for i in 12: p.army.append(w.b.make_group("H11"))
	p.hand={"H11":4}
	w.cities[1].owner=1
	assert(w.ai_attack_cards()==3 and w.ai_attack_cards(true)==1)
	assert(w.expedition_power()==1900 and w.expedition_power(true)==1700)
	var order=w.target()
	assert(order.id==1 and order.score==24)
	assert(w.invade(1) and w.attack.reverse and w.cards(p)==3)
	assert(w.b.groups.filter(func(g): return g.team==1).size()==18)
	return true

func last_chance():
	assert(fresh())
	var w=world
	var p=w.parties[0]
	p.army.clear()
	p.hand={"H11":3}
	p.counter=0
	w.cities[0].owner=1
	w.cities[0].fixed=[w.b.make_group("O11","fixed")]
	for i in 3: w.cities[0].extra.append(w.b.make_group("O11","extra"))
	assert(w.ai_attack_cards()==3 and w.expedition_power()==300)
	assert(not w.ai_action() and w.attack.is_empty() and w.cards(p)==3)
	w.cities[0].extra.pop_back()
	assert(w.ai_action() and w.attack.city==0 and w.cards(p)==0)
	assert(w.b.groups.filter(func(g): return g.team==0 and g.kind!="king").size()==3)
	return true

func relief_and_diplomacy():
	assert(fresh())
	var w=world
	w.cfg.ai["near_ally"]=1
	w.cfg.ai["invite_ties"]=1
	for value in 32:
		w.campaign_seed=value+1
		assert(w.invitation() in [1,3])
	# A strictly smaller realm is still the first choice.
	w.cities[7].owner=1
	w.cities[19].owner=3
	assert(w.invitation()==2)
	for trigger in [0,1,540]:
		assert(fresh())
		var p=w.parties[0]
		w.cfg.ai["reserve_gold"]=trigger
		w.cfg.ai["front_garrison"]=0
		for i in [2,3]: w.parties[i].out=true
		for k in 17:
			if k>=3 and k!=6: w.cities[k].owner=0
		for i in 11: p.army.append(w.b.make_group("H11"))
		p.gold=5000
		assert(w.reserve_count(0)==6 and w.prepare())
		assert(w.cards(p)==(6 if trigger else 0))
		assert(p.gold+p.ledger.recruit+p.ledger.upgrade+p.ledger.get("site",0)==5000)
		assert(w.b.groups.filter(func(g): return g.team==0 and g.kind!="king").size()==15)
	return true

func _initialize():
	var profiles=["original"]
	if world.db.profile!="original": profiles.append(world.db.profile)
	for preset in OS.get_cmdline_user_args():
		if preset not in profiles: profiles.append(preset)
	for profile in profiles:
		assert(world.configure(profile))
		if not priorities() or not transfers() or not repeated_captures() or not card_capacity() or not last_chance() or not relief_and_diplomacy():
			quit(1)
			return
		print("PASS campaign targeting ",profile," | 4 factors / ally / visible troops / on-foot garrison / no double spending")
	quit()
