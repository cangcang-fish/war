extends SceneTree
func _initialize():
	var b = preload("../core/board.gd").new()
	var a = b.make_group("H11")
	a.slot=11
	var king = b.make_group("HK","king")
	b.setup([king,a],[b.make_group("O11")],{"H22":3})
	assert(not b.drop("H22",11,a.id))
	assert(b.begin())
	b.speed=2
	b.dragging=true
	assert(b.rate()==0.5)
	b.paused=true
	assert(b.rate()==0 and not b.drop("H22",12,-1))
	assert(not b.drop("H22",king.slot,king.id))
	assert(b.drop("H22",11,a.id) and a.removed)
	assert(not b.drop("H22",11,a.id) and b.hand.H22==2)
	var id = b.owner(11)
	for s in b.alive:
		if s.group.id==a.id: s.pending=9999
	b.step()
	assert(b.owner(11)==id and b.winner<0)
	for s in b.alive:
		if s.group.kind!="king": s.pending=9999
	b.step()
	assert(b.winner==2 and b.owner(king.slot)==king.id)
	var army = []
	for k in 24: army.append(b.make_group("H11"))
	for r in [49,51]:
		var g = b.make_group("H42")
		g.slot=r
		army.append(g)
	b.setup(army,[b.make_group("O11")],{})
	b.begin()
	for s in b.alive:
		if s.group.slot in [11,18]: s.pending=999
	b.step()
	assert(b.owner(11)==army[24].id and b.owner(18)==army[25].id)
	print("deployment, replacement, king, simultaneous casualties and reserves OK")
	quit()
