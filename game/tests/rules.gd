extends SceneTree
const Board=preload("../core/board.gd")
const Legion=preload("../core/legion.gd")
func _initialize():
	var b=Board.new()
	assert(b.db.select("original"))
	var routes={}
	var names={}
	for u in b.db.units.values():
		if u.tier<=0: continue
		assert(int(u.id[2])==u.tier and u.price>0 and not u.skill.is_empty())
		routes[u.route]=true
		names[u.id]=true
	assert(routes.size()==32 and names.size()==108)
	b.spawn(0,"H42",Vector2.ONE)
	b.spawn(1,"H11",Vector2(2,1))
	assert(b.damage(b.alive.front(),b.alive.back())==12)
	b.reset()
	var old=b.make_group("H11")
	old.hp=[8]
	old.slot=11
	b.setup([old],[b.make_group("O11")],{"H22":1})
	assert(b.begin())
	assert(b.drop("H22",11,old.id))
	for s in b.alive:
		if s.team==0 and s.group.id!=old.id: s.pending=5000
	b.step()
	assert(b.counts[0]==1 and b.winner==-1 and not b.slots.has(11))
	for s in b.alive:
		if s.team==1: s.pending=5000
	b.step()
	assert(b.winner==0 and Legion.resolve(b)[0].is_empty())
	var army=[]
	for i in 32: army.append(b.make_group("H11"))
	b.setup(army,[b.make_group("O11")],{})
	b.begin()
	assert(b.queues[0].size()==2 and b.slots.size()==31)
	for s in b.alive:
		if s.team==0: s.pending=5000
	b.step()
	assert(b.winner<0 and b.counts[0]==112 and b.queues[0].is_empty())
	var king=b.make_group("HK","king")
	b.setup([king,b.make_group("H11")],[b.make_group("O31")],{"H42":2})
	b.begin()
	for s in b.alive:
		if s.group.kind=="king": s.pending=10000
	b.step()
	assert(b.winner<0 and b.aura[0]=="HK" and b.owner(king.slot)==king.id)
	for s in b.alive:
		if s.team==0: s.pending=5000
	b.step()
	assert(b.winner==1 and b.hand.H42==2)
	b.setup([b.make_group("H42")],[b.make_group("O31")],{})
	b.begin()
	for i in 10: b.step()
	assert(b.shots.is_empty())
	for i in 60:
		b.step()
		if not b.shots.is_empty(): break
	assert(not b.shots.is_empty())
	b.reset()
	assert(b.missiles.free_list.size()==b.missiles.created and b.pool.free_list.size()==b.pool.created)
	print("108 templates, 32 routes, damage, reserves, victory, aura, missile pool OK")
	quit()
