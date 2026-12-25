extends SceneTree
func _initialize():
	var sim = preload("../core/battle.gd").new()
	for j in 2:
		sim.demo()
		assert(sim.counts==[50,50] and sim.pool.created==100)
		var start = Time.get_ticks_usec()
		for i in 6000:
			sim.step()
			if sim.winner>=0: break
		print("100: ",sim.counts," ticks ",sim.tick," ms ",(Time.get_ticks_usec()-start)/1000.0)
		assert(sim.winner>=0)
	quit()
