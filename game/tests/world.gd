extends SceneTree
func _initialize():
	var w=preload("../core/world.gd").new()
	w.start(0)
	var p=w.parties[0]
	print(p.gold," ",p.army.size()," ",w.cities[0].owner)
	assert(p.gold==420 and p.army.size()==4 and w.cities.size()==20)
	assert(w.upgrade(0) and not w.upgrade(0) and w.cities[0].fixed.size()==2)
	p.gold=1080
	w.cities[0].level=5
	assert(w.buy(0,"H15") and not w.buy(0,"H15") and w.buy(0,"H25") and p.gold==0)
	assert(not w.invade(6) and w.invade(1))
	assert(w.b.begin())
	for i in 6000:
		if w.b.winner>=0: break
		w.b.step()
	assert(w.finish() and p.king==1 and w.cities[1].fixed.is_empty() and p.ap==0)
	assert(not w.finish())
	for i in 4: w.next()
	assert(p.gold==240 and w.march(0) and p.ap==1 and w.cities[1].fixed.size()==1)
	print("20 cities, tax, conquest, march, refresh, V quota OK")
	quit()

