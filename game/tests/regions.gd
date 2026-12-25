extends SceneTree
const Regions=preload("../core/map/regions.gd")
const Generator=preload("../core/map/generator.gd")
const Validator=preload("../core/map/validator.gd")
const Roads=preload("../core/map/roads.gd")
var db=preload("../core/catalog.gd").new("original")
var samples=128

func corrupted(m):
	for issue in ["count","players","field","start","id","same","seed","race","level","name","lair","overlap","edge","shortcut","duplicate","reverse","bounds","economy","variant","missing"]:
		var bad=m.duplicate(true)
		match issue:
			"count": bad.nodes.pop_back()
			"players": bad.players=2.5
			"field": bad.erase("players")
			"start": bad.starts[1]=13
			"id": bad.nodes[2].id=0
			"same": bad.nodes[1].race=bad.nodes[2].race
			"seed": bad.map_seed=-5
			"race": bad.nodes[0].race=m.seats[1]
			"level": bad.nodes[11].level=3
			"name": bad.nodes[11].name=m.nodes[10].name
			"lair":
				if m.players==2: continue
				bad.nodes[11].x=500
				bad.nodes[11].y=500
			"overlap":
				bad.nodes[1].x=m.nodes[0].x
				bad.nodes[1].y=m.nodes[0].y
			"edge": bad.edges.pop_back()
			"shortcut": bad.edges[0]=[0,11]
			"duplicate": bad.edges[0]=bad.edges[1]
			"reverse": bad.edges[0]=[1,0]
			"bounds": bad.edges[0]=[1,m.nodes.size()]
			"economy": bad.economy.per_city=140
			"variant": bad.variant="EF" if m.variant!="EF" else "AF"
			"missing": bad.nodes[3].erase("x")
		assert(not Regions.validate_map(bad,db).is_empty(),issue)
	return true

func check(players):
	var variants={}
	var layouts={}
	var fallback=0
	for seed_value in samples:
		var order=Generator.seats_for(seed_value)
		var m=Regions.generate(db,seed_value,order,players)
		assert(not m.is_empty(),"generation failed for %s players seed %s"%[players,seed_value])
		var n=12*players
		assert(m.nodes.size()==n and m.starts.size()==players and m.map_version==2)
		assert(m.edges.size()==[0,0,35,54,72][players])
		assert(Validator.geometry_error(m.nodes,m.edges).is_empty())
		assert(Regions.validate_map(JSON.parse_string(JSON.stringify(m)),db).is_empty())
		var graph=Roads.new(n,m.edges)
		for k in n:
			assert(graph.neighbors(k).size() in [2,3,4])
		for q in players:
			var k=q*12
			assert(m.starts[q]==k and m.nodes[k].level==2 and m.nodes[k].race==order[q])
			assert(m.nodes[k+1].level==1 and m.nodes[k+2].level==1)
			assert(graph.neighbors(k)==[k+1,k+2] and not graph.distances(k).has(-1))
			assert(graph.distance(k,k+3)==2 and graph.distance(k,k+4)==2)
			assert(graph.distance(k,k+8)==3 and graph.distance(k,k+11)==5)
			var next=12*((q+1)%players)
			assert(graph.distance(k,next)==7 and graph.distance(k+11,next+11)==1)
			for slot in [3,4,8,11]:
				assert(m.nodes[k+slot].level=={3:2,4:2,8:3,11:4}[slot])
		if seed_value<12:
			var draws=Generator.stream(seed_value,1,19)
			for j in 21: draws.randi()
			assert(Regions.generate(db,seed_value,order,players)==m)
			var old=Regions.generate(db,seed_value,"HOUE",players)
			assert(old.edges==m.edges)
			for k in n:
				var a=old.nodes[k]
				var b=m.nodes[k]
				assert(a.x==b.x and a.y==b.y and a.level==b.level and a.name==b.name)
				assert(order["HOUE".find(a.race)]==b.race)
		if seed_value==0: assert(corrupted(m))
		variants[m.variant]=true
		layouts[m.seats]=true
		fallback+=int(m.attempt==0)
	assert(variants.size()==4 and layouts.size()>=20)
	print("PASS regions | ",players," players / ",players*12," cities / ",samples," seeds / ",layouts.size()," seat orders / 4 routes / ",fallback," fallbacks")
	return true

func run():
	assert(Regions.generate(db,-1,"HOUE",4).is_empty())
	assert(Regions.generate(db,3,"HHUE",2).is_empty())
	assert(Regions.generate(db,1,"HOUE",1).is_empty())
	assert(Regions.generate(db,1,"HOUE",5).is_empty())
	assert(Regions.validate_map(Generator.new(db).example(),db).size()>0)
	for players in [2,3,4]:
		if not check(players): return false
	return true

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--maps="): samples=maxi(128,int(arg.trim_prefix("--maps=")))
	quit(0 if run() else 1)
