extends SceneTree
# Design §24. Fixed combat states isolate the rule being checked. Full solver
# outcomes are tested separately by the mirrored and campaign simulations.
const Campaign=preload("../core/campaign.gd")
const Legion=preload("../core/legion.gd")

func damage_team(b,team,keep=0):
	for s in b.alive:
		if s.team!=team or s.group.kind=="king": continue
		if keep>0: keep-=1
		else: s.pending=100000

func battlefield(w):
	var b=w.b
	var g=b.make_group("H11")
	g.slot=11
	b.setup([g],[b.make_group("O11")],{"H22":3})
	assert(b.begin())
	# 01–03. The slot remains bound, moving and hovering never change stock.
	for s in b.teams[0]: s.pos.x+=4
	assert(g.live==14 and b.owner(11)==g.id)
	b.paused=true
	assert(b.drop("H22",2,-1))
	assert(not b.drop("H22",12,-1) and b.hand.H22==2 and b.rate()==0)
	b.speed=2
	b.paused=false
	b.dragging=true
	assert(b.rate()==.5)
	assert(not b.drop("H22",-1,-1))
	b.dragging=false
	assert(b.rate()==2 and b.hand.H22==2)
	# 04. A simultaneous release needs an exact-row pass before the nearest pass.
	var filled=[]
	for i in 24: filled.append(b.make_group("H11"))
	for i in [49,51]:
		var reserve=b.make_group("H42")
		reserve.slot=i
		filled.append(reserve)
	b.setup(filled,[b.make_group("O31")],{})
	assert(b.begin())
	for s in b.alive:
		if s.team==0 and s.group.slot in [11,18]: s.pending=9000
	b.step()
	assert(b.owner(11)==filled[24].id and b.owner(18)==filled[25].id)
	assert(b.counts[0]==22*14+2*b.db.units.H42.count)
	# 05. A dead replaced troop cannot release the new troop's slot.
	g=b.make_group("H11")
	g.slot=11
	b.setup([g],[b.make_group("O11")],{"H22":1})
	assert(b.begin() and b.drop("H22",11,g.id))
	var rider=b.owner(11)
	for s in b.teams[0]:
		if s.group.id==g.id: s.pending=9999
	b.step()
	assert(b.owner(11)==rider)
	b.teams[0][0].pending=5
	damage_team(b,1)
	b.step()
	var troops=Legion.resolve(b)[0]
	assert(troops.size()==1 and troops[0].id==rider and troops[0].hp[0]==b.db.units.H22.hp-5)
	# 06. The old militia can still win the siege but never survives settlement.
	w.start(0)
	var p=w.parties[0]
	p.army=[b.make_group("H11")]
	p.army[0].slot=11
	p.army[0].xp=1
	assert(w.buy(0,"H22") and w.invade(1) and b.begin())
	var old=b.slots[11]
	assert(b.drop("H22",11,old.id))
	for s in b.teams[0]:
		if s.group.id!=old.id: s.pending=9999
	b.step()
	assert(b.winner==-1 and b.counts[0]==14)
	old.fought=true
	damage_team(b,1)
	b.step()
	assert(w.finish() and w.cities[1].owner==0 and p.army.is_empty())
	assert(w.last_report.groups[0].replaced and not w.last_report.groups[0].has("final"))
	# 07. King casualties reset; kings and cards do not prevent a loss.
	w.start(0)
	assert(w.invade(1) and b.begin())
	b.teams[0][0].pending=9999
	damage_team(b,1)
	b.step()
	assert(b.winner==0 and b.teams[0][0].group.kind!="king" and w.finish())
	for i in 4: w.next()
	assert(w.buy(0,"H11") and w.invade(2) and b.begin())
	assert(b.teams[0][0].hp==b.db.units.HK.hp and b.teams[0][0].group.kind=="king")
	damage_team(b,0)
	b.step()
	assert(b.winner==1 and w.finish() and w.parties[0].hand.H11==1)
	# 08. Reserves enter before the victory test. A mutual kill keeps the city.
	filled=[]
	for i in 25:
		var tiny=b.make_group("H11")
		tiny.hp=[1]
		filled.append(tiny)
	b.setup(filled,[b.make_group("O11")],{})
	assert(b.begin())
	damage_team(b,0)
	b.step()
	assert(b.winner==-1 and b.counts[0]==1 and filled[24].entered)
	w.start(0)
	assert(w.invade(1) and b.begin())
	damage_team(b,0)
	damage_team(b,1)
	b.step()
	assert(b.winner==2 and w.finish() and w.cities[1].owner==-1 and w.parties[0].king==0)

	return true

func management(w):
	var b=w.b
	w.start(0)
	var p=w.parties[0]
	# 09/10. Exact promotion and supply examples, including a whole turn.
	var shaman=b.make_group("O11")
	shaman.hp.resize(6)
	shaman.fought=true
	shaman.xp=1
	Legion.advance(shaman,b.db)
	assert(shaman.code=="O12" and shaman.hp.size()==8 and shaman.xp==0)
	var wounded=b.make_group("H11")
	wounded.hp=[100,100,100,100,100,100,100]
	p.army=[wounded]
	for i in 4: w.next()
	assert(Legion.health(wounded)==700 and Legion.cost(wounded,w.db)==46)
	var prior=p.gold
	assert(Legion.supply(p.army,p,b.db) and p.gold==prior-46 and Legion.health(wounded)==1610)
	# 11. Per-city quota persists through a capture within the same round.
	p.gold=1620
	w.cities[0].level=5
	w.cities[2].owner=0
	w.cities[2].level=5
	assert(w.buy(0,"H15") and not w.buy(0,"H15") and w.buy(0,"H25") and p.gold==540)
	assert(w.buy(2,"H15") and p.gold==0)
	w.next()
	w.cities[0].owner=1
	w.parties[1].gold=540
	assert(not w.buy(0,"H15"))
	# 12. The king attacks once, defends remotely with precisely two survivors,
	# then leaves for a second siege. No implicit healing or duplicate card.
	w.start(0)
	p=w.parties[0]
	w.cities[5].owner=0
	w.cities[5].level=2
	assert(w.buy(5,"O22") and p.hand.O22==1 and w.invade(1) and b.begin())
	damage_team(b,1)
	b.step()
	assert(w.finish() and p.king==1)
	w.next()
	w.cities[6].owner=1
	w.parties[1].king=6
	assert(w.invade(5) and w.attack.reverse and b.drop("O22",11,-1) and b.begin())
	var keep=2
	for s in b.teams[0]:
		if s.group.code=="O22":
			if keep>0: keep-=1
			else: s.pending=9999
	damage_team(b,1)
	b.step()
	assert(w.finish() and p.hand.O22==0 and p.king==1 and w.cities[5].extra.size()==1)
	var stay=w.cities[5].extra[0]
	assert(stay.code=="O22" and stay.hp.size()==2 and w.db.units.O22.count==6)
	for i in 3: w.next()
	assert(w.invade(2) and b.begin())
	for g in b.groups: assert(g.id!=stay.id)
	damage_team(b,1)
	b.step()
	assert(w.finish() and p.king==2 and w.cities[5].extra[0].hp.size()==2)
	# 13. Exclusivity and same-turn betrayal.
	w.start(0)
	assert(w.pact(1) and not w.pact(2))
	w.cities[1].owner=1
	assert(not w.invade(1))
	assert(w.pact(1) and w.parties[1].ally==-1 and w.invade(1))
	# 14. Two post-combat restores, checking money, progression, V stock and ledger.
	w.start(0,77811)
	w.save_name="acceptance_"+w.db.profile
	w.autosave=true
	p=w.parties[0]
	p.gold=1100
	p.army=[b.make_group("O11")]
	p.army[0].xp=1
	w.cities[0].level=5
	assert(w.buy(0,"H15") and w.invade(1) and b.begin())
	for g in b.groups:
		if g.code=="O11": g.fought=true
	damage_team(b,1)
	b.step()
	assert(w.finish())
	for i in 2:
		assert(w.restore())
		p=w.parties[0]
		assert(p.gold==560 and p.hand.H15==1 and p.ledger.recruit==540)
		assert(p.army[0].code=="O12" and p.army[0].xp==0 and w.last_report.id==1)
		assert(not w.buy(0,"H15") and not w.finish())
		w.save()
	w.autosave=false
	return true

func _initialize():
	var w=Campaign.new()
	var profiles=[w.db.profile]
	if profiles[0]!="original": profiles.append("original")
	for id in OS.get_cmdline_user_args():
		if not profiles.has(id): profiles.append(id)
	for profile in profiles:
		assert(w.configure(profile))
		if not battlefield(w) or not management(w):
			quit(1)
			return
		print("Design 01-14 OK ",profile)
	quit()
