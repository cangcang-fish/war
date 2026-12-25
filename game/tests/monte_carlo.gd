extends SceneTree

func _initialize():
	var b=preload("../core/board.gd").new()
	assert(b.db.select("original"))
	var cfg=b.db.world
	var rng=RandomNumberGenerator.new()
	var args=OS.get_cmdline_user_args()
	var trials=clampi(int(args[0]),1,100000) if args.size() else 40
	rng.seed=int(args[1]) if args.size()>1 else 20261225
	var out=FileAccess.open("res://.logs/trials.csv",FileAccess.WRITE)
	out.store_csv_line(["trial","left","right","left_army","right_army","seconds","winner","left_live","right_live"])
	var wins=[0,0,0,0]
	var played=[0,0,0,0]
	var times=[]
	var stalls=0
	var seen={}
	var total=0
	for i in trials:
		var left=i%4
		var right=(left+1+rng.randi_range(0,2))%4
		var armies=[[],[]]
		var desc=["",""]
		var n=rng.randi_range(4,7)
		var tiers=[]
		for k in n: tiers.append(rng.randi_range(1,5))
		for team in 2:
			var faction=left if team==0 else right
			var prefix=cfg.codes[faction]
			played[faction]+=1
			var spots=b.order(team).slice(0,18)
			if i%2==0: armies[team].append(b.make_group(prefix+"K","king"))
			for tier in tiers:
				var candidates=[]
				for u in b.db.units.values():
					if u.id[0]==prefix and u.tier==tier: candidates.append(u.id)
				var code=candidates[rng.randi_range(0,candidates.size()-1)]
				seen[code]=true
				var g=b.make_group(code)
				g.slot=spots.pop_at(rng.randi_range(0,spots.size()-1))
				desc[team]+=code+"@"+str(g.slot)+" "
				armies[team].append(g)
		b.setup(armies[0],armies[1],{})
		b.begin()
		for j in 6000:
			b.step()
			if b.winner>=0: break
		if b.winner<0: stalls+=1
		elif b.winner<2: wins[left if b.winner==0 else right]+=1
		var seconds=b.tick*b.dt
		times.append(seconds)
		total+=b.counts[0]+b.counts[1]
		out.store_csv_line([str(i),cfg.codes[left],cfg.codes[right],desc[0],desc[1],str(seconds),str(b.winner),str(b.counts[0]),str(b.counts[1])])
		out.flush()
	times.sort()
	print("seed=",rng.seed," n=",trials," unique=",seen.size()," wins H O U E=",wins," starts=",played," timed_out=",stalls," median=",0.5*(times[int((trials-1)/2)]+times[int(trials/2)])," mean survivors=",float(total)/trials)
	out.close()
	quit(int(stalls>0))
