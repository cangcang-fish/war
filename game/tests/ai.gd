extends SceneTree
func _initialize():
	var w=preload("../core/campaign.gd").new()
	w.start(0)
	assert(w.pact(1) and not w.pact(2) and w.pact(1) and w.parties[1].ally==-1)
	w.next()
	assert(w.turn==1 and w.ai_action() and w.resolve_ai())
	assert(w.lands(1).size()==2)
	var c=w.cities[2]
	c.owner=0
	c.fixed=[]
	w.parties[0].hand={"O22":1}
	w.parties[1].king=3
	w.parties[1].ap=2
	assert(w.invade(2) and w.attack.reverse)
	assert(w.b.drop("O22",11,-1) and w.b.begin())
	for s in w.b.alive:
		if s.team==1: s.pending=9999
	w.b.step()
	assert(w.finish() and c.extra.size()==1 and w.parties[0].king==0 and w.parties[0].hand.O22==0)
	assert(w.start(0) and w.invade(1))
	assert(not w.resolve_ai(1) and w.b.winner<0 and not w.attack.is_empty())
	for s in w.b.alive:
		if s.team==1: s.pending=s.hp
	assert(w.resolve_ai(1) and w.cities[1].owner==0 and w.attack.is_empty())
	assert(not w.resolve_ai(1))
	print("pact, betrayal, AI conquest, remote defense, final permitted tick OK")
	quit()
