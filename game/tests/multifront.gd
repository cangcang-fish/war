extends SceneTree
const Campaign=preload("../core/campaign.gd")
const Regions=preload("../core/map/regions.gd")
var count=0

func check(players,rich_threshold,gold,territory,held,expected):
	var w=Campaign.new()
	assert(w.configure("guard_i"))
	var map=Regions.generate(w.db,113,"HOUE",players)
	assert(w.start(-1,71,"HOUE",map,0))
	w.cfg.ai.multifront_gold=rich_threshold
	# Use one controlled, exposed front. Existing real troops already cover
	# the normal attack quota. The treasury is the only variable here.
	var p=w.parties[0]
	for i in 5: p.army.append(w.b.make_group("H11"))
	for k in range(3,2+territory): w.cities[k].owner=0
	p.gold=gold
	if held>0: p.hand.H11=held
	var before=p.ledger.recruit
	w.ai_action()
	assert(not w.attack.is_empty() and w.attack.city in [1,2])
	assert(w.cards(p)==expected,"reserve for %d players / %d gold / %d cities / %d held: got %d instead of %d"%[players,gold,territory,held,w.cards(p),expected])
	var cost=0
	for code in p.ledger.bought: cost+=w.db.units[code].price*p.ledger.bought[code]
	assert(cost==p.ledger.recruit-before)
	assert(cost+p.ledger.supply+p.ledger.upgrade+p.ledger.site+p.gold==gold)
	assert(w.b.groups.filter(func(g): return g.team==0 and g.kind!="king").size()==9)
	assert((expected>held)==(cost>0))
	count+=1
	return true

func go():
	for n in [3,4]:
		assert(check(n,0,10000,7,0,0))
		assert(check(n,1080,1079,7,0,0))
		assert(check(n,1080,1080,7,0,2))
		assert(check(n,1080,1080,6,0,1))
		assert(check(n,1080,2000,7,1,2))
		assert(check(n,1080,2000,7,2,2))
	# The duel threshold remains independent from the multi-front probe.
	assert(check(2,1080,1000,7,0,1))
	assert(check(2,0,1000,7,0,1))
	print("PASS multi-front reserves | ",count," cases | no free cards, extra armies, or repeated costs")
	return true

func _initialize():
	quit(0 if go() else 1)
