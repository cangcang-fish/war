extends SceneTree
func _initialize():
	var sim = preload("../core/battle.gd").new()
	for n in [1,5]:
		sim.demo(n)
		assert(sim.counts==[50*n,50*n])
		var times = []
		var total = 0.0
		for i in 6000:
			var start = Time.get_ticks_usec()
			sim.step()
			var elapsed = (Time.get_ticks_usec()-start)/1000.0
			total+=elapsed
			times.append(elapsed)
			if sim.winner>=0: break
		times.sort()
		print("units=",100*n," survivors=",sim.counts," seconds=",sim.tick*sim.dt," mean_ms=",total/sim.tick," p95_ms=",times[floori(times.size()*0.95)]," peak_ms=",times.back())
		if sim.winner<0: quit(1); return
	quit()
