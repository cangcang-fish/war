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
	w.cfg.ai["detach_limit"]=9
	w.cities[2].owner=1
	w.parties[1].king=2
	for i in 6: w.parties[1].army.append(w.b.make_group("O11"))
	for i in 2: w.cities[1].fixed.append(w.b.make_group("E51","fixed"))
	assert(w.target().id==1 and w.leave_guard(w.target())==1)
	assert(w.leave_guard(w.target())==0 and w.expedition_power()==300)
	return true

func _initialize():
	var profiles=["original"]
	if world.db.profile!="original": profiles.append(world.db.profile)
	for preset in OS.get_cmdline_user_args():
		if preset not in profiles: profiles.append(preset)
	for profile in profiles:
		assert(world.configure(profile))
		if not priorities() or not transfers():
			quit(1)
			return
		print("PASS campaign targeting ",profile," | 4 factors / ally / visible troops / on-foot garrison / no double spending")
	quit()
