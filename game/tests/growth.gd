extends SceneTree
const Legion = preload("../core/legion.gd")
func _initialize():
	var b = preload("../core/board.gd").new()
	var g = b.make_group("H11")
	g.hp=[100,100,100,100,100,100,100]
	g.xp=1
	var party = {gold=45}
	assert(not Legion.supply([g],party,b.db))
	party.gold=46
	assert(Legion.supply([g],party,b.db))
	assert(party.gold==0 and Legion.health(g)==1610 and g.xp==1)
	g=b.make_group("O11")
	g.xp=1
	g.hp.resize(6)
	g.fought=true
	Legion.advance(g,b.db)
	assert(g.code=="O12" and g.hp.size()==8 and g.xp==0)
	print("growth 09/10 OK")
	quit()
