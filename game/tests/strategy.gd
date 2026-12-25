extends SceneTree
const Campaign=preload("../core/campaign.gd")

func openings(w):
	var doors={}
	var friends={}
	for seed in range(10,41):
		w.start(-1,seed)
		var city=w.target().id
		var partner=w.invitation()
		assert(city in [1,5] and partner in [1,2,3])
		doors[city]=true
		friends[partner]=true
		w.start(-1,seed)
		assert(w.target().id==city and w.invitation()==partner)
	if w.cfg.ai.get("target_ties",0)>0: assert(doors.size()==2)
	else: assert(doors.size()==1 and doors.has(1))
	if w.cfg.ai.get("invite_ties",0)>0: assert(friends.size()==3)
	if w.cfg.ai.get("retake_window",0)>0:
		w.parties[0].taken[str(w.target().id)]=w.cycle
		assert(w.target().id!=w.parties[0].taken.keys()[0].to_int())
	w.start(-1,23,"EUOH")
	for i in 4:
		var start=w.cities[int(w.cfg.start[i])]
		assert(start.local==i and start.owner==i)
		assert(w.parties[i].army[0].code[0]==w.seats[i] and start.fixed[0].code[0]==w.seats[i])
	for k in [1,2,3,5,6,7,8,9,10,11,12,13,14,16,17,18]:
		assert(w.cfg.codes[w.cities[k].local]==w.db.world.local[k])
	return true

func visibility(w):
	w.start(0,17)
	var city=w.cities[1]
	city.owner=1
	var before=w.target()
	w.parties[1].hand={"O25":20}
	var after=w.target()
	assert(before.id==after.id and before.score==after.score and before.threat==after.threat)
	var p=w.parties[0]
	if w.cfg.ai.get("cover_exit",0)>0:
		w.parties[1].king=1
		var gold=p.gold
		var n=p.army.size()
		w.fortify(w.lands(0),false)
		assert(p.gold==gold and w.cities[0].extra.is_empty())
		w.fortify(w.lands(0),true)
		assert(p.gold<gold and p.gold>=0)
		assert(p.ledger.recruit+p.gold==gold and p.ledger.stationed==w.cities[0].extra.size())
		assert(w.cards(p)==0 and p.army.size()==n and w.parties[1].hand.O25==20)
		for g in w.cities[0].extra:
			assert(g.kind=="extra" and g.code[0]=="H" and w.db.units[g.code].tier<=2)
	# Reloading never reorders the cards used in AI deployment.
	p.hand={"U11":1,"O42":1,"H11":2}
	var order=p.hand.keys()
	w.autosave=true
	w.save_name="strategy_"+w.db.profile
	w.save()
	assert(w.restore() and w.parties[0].hand.keys()==order)
	w.autosave=false
	return true

func retaliation(w,abandon):
	w.start(0,33)
	assert(w.buy(0,"H11"))
	w.next()
	w.cities[1].owner=1
	w.parties[1].king=1
	assert(w.invade(0) and w.attack.reverse and w.b.begin())
	for s in w.b.teams[0]: s.pending=99999
	w.b.step()
	assert(w.b.winner==1 and w.finish())
	var p=w.parties[0]
	assert(w.lands(0).is_empty() and p.counter==0 and not p.out and p.hand.H11==1)
	var gold=p.gold
	for i in 3: w.next()
	assert(w.turn==0 and p.gold==gold and not w.buy(0,"H11"))
	assert(not w.invade(1) and not w.pact(1) and w.invitation()<0)
	if abandon:
		w.next()
		assert(p.out and w.ended==4)
	else:
		assert(w.invade(0) and w.b.drop("H11",1,-1) and w.b.begin())
		for s in w.b.teams[1]: s.pending=99999
		w.b.step()
		assert(w.finish() and not p.out and p.counter<0 and w.lands(0)==[0])
		assert(p.ap==0 and p.hand.H11==0 and p.gold==gold)
	return true

func _initialize():
	var w=Campaign.new()
	var profiles=["original"]
	if w.db.profile!="original": profiles.append(w.db.profile)
	for key in OS.get_cmdline_user_args():
		if not profiles.has(key): profiles.append(key)
	for profile in profiles:
		assert(w.configure(profile))
		if not openings(w) or not visibility(w) or not retaliation(w,true) or not retaliation(w,false):
			quit(1)
			return
		print("Strategy OK ",profile," ties, swapped capitals, fair play, formation order and last-city counterattack")
	quit()
