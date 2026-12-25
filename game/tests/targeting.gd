extends SceneTree
# Independent, readable reference for the priority rules. The simulation caches
# ranks, this check uses the live attributes and route strings at selection time.
const Board=preload("../core/board.gd")
var b=Board.new()
var rng=RandomNumberGenerator.new()

func rank(a,t,d):
	if a.bypass>b.tick: return 0.
	match a.u.route:
		"H2","E2","E4": return int(t.u.range>=2)
		"H1": return int(absf(a.pos.y-t.pos.y)<=.5)
		"H3": return int(d<=1 and t.u.route in ["H2","E2"])
		"H7","E8": return int(absf(a.pos.y-t.pos.y)<=.5 and t.u.range<2)
		"U1": return int(t.u.range<2)
		"U6": return t.u.range
		"O5": return int(t.wolf-int(t.id==a.bitten)>0)
		"U5": return 2-t.hp/t.u.hp if d<=2.25 else 0.
	if a.u.range>=2 and d<=a.u.range*a.u.range:
		match a.u.route:
			"H4": return 1+t.u.armor
			"H5": return 100-t.u.armor
			"H8","O1","U2","U8":
				var near=0
				for other in b.teams[t.team]:
					if t!=other and t.pos.distance_squared_to(other.pos)<=.360001: near+=1
				return int(near==0) if a.u.route=="U8" else near+1
			"O4": return 32-t.u.count
			"O7": return t.u.speed
			"E1": return 1+d
			"E6": return int(t.u.route in ["O1","U2","U8"])
	if d<=1:
		match a.u.route:
			"U4": return 1+t.u.armor
			"U7": return t.u.count
			"E3": return 2-t.hp/t.u.hp
			"E5": return 5-t.u.interval
			"O6": return t.u.atk
			"O8": return 1+t.hp/t.u.hp
	return 0.

func reference(a):
	var best=INF
	var priority=-INF
	var choice=-1
	for t in b.teams[1-a.team]:
		var dist=a.pos.distance_squared_to(t.pos)
		var value=rank(a,t,dist)
		if value>priority or (value==priority and dist<best):
			best=dist
			priority=value
			choice=t.id
	return choice

func _initialize():
	rng.seed=6463987
	var ids=b.db.units.keys()
	var profiles=[b.db.profile]
	for key in OS.get_cmdline_user_args():
		if not profiles.has(key): profiles.append(key)
	for profile in profiles:
		assert(b.db.select(profile))
		var tests=0
		for i in 40:
			b.reset()
			for id in ids: b.spawn(0,id,Vector2(4,3),{"hp":[1]})
			for j in 22:
				var code=ids[rng.randi_range(0,ids.size()-1)]
				var hp=rng.randi_range(1,int(b.db.units[code].hp))
				var radius=[.8,1.5,3.,5.][i%4]
				var delta=Vector2.from_angle(rng.randf_range(-PI,PI))*rng.randf_range(.1,radius)
				b.spawn(1,code,Vector2(4,3)+delta,{"hp":[hp]})
				b.soldiers.back().wolf=int(j%7==1)
			for a in b.teams[0]:
				if i%10==0: a.bypass=20
				var expected=reference(a)
				b.choose(a)
				assert(a.target==expected,"%s (seed %d, board %d)"%[a.u.id,rng.seed,i])
				tests+=1
		print("Targeting OK ",profile," randomized choices ",tests)
	quit()
