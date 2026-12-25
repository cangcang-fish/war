extends SceneTree
const Catalog=preload("../core/catalog.gd")
const Generator=preload("../core/map/generator.gd")
const Validator=preload("../core/map/validator.gd")
const Roads=preload("../core/map/roads.gd")

class BrokenRolls extends Generator:
	func candidate(map_seed:int,layout:String,attempt:int)->Dictionary:
		var m=super.candidate(map_seed,layout,attempt)
		if attempt>0: m.edges.pop_back()
		return m

func rejected(m,reason:String):
	var errors=Validator.validate_map(m)
	assert(" ".join(errors).contains(reason),"%s | %s"%[reason,str(errors)])

func corruption(m):
	var bad=m.duplicate(true)
	bad.edges[0]=bad.edges[1]
	rejected(bad,"重复边")
	bad=m.duplicate(true)
	bad.edges=bad.edges.filter(func(pair): return 3 not in pair)
	rejected(bad,"孤岛")
	bad=m.duplicate(true)
	bad.edges[0]=[0,5]
	rejected(bad,"主城到最近核心")
	bad=m.duplicate(true)
	bad.nodes[1].id=0
	rejected(bad,"城号重复")
	bad=m.duplicate(true)
	bad.nodes[2].race=bad.nodes[1].race
	rejected(bad,"近城同族")
	bad=m.duplicate(true)
	bad.nodes[0].x=bad.nodes[1].x
	bad.nodes[0].y=bad.nodes[1].y
	rejected(bad,"相叠")
	bad=m.duplicate(true)
	bad.nodes[0].x=500
	bad.nodes[0].y=372
	rejected(bad,"穿过城")
	bad=m.duplicate(true)
	bad.nodes[4].level=5
	rejected(bad,"起始等级")
	bad=m.duplicate(true)
	bad.edges[0]=[0,24]
	rejected(bad,"越界")
	bad.edges[0]=[0,0]
	rejected(bad,"自环")
	bad.edges[0]=[1,0]
	rejected(bad,"从小到大")
	bad.edges[0]=["1",false]
	rejected(bad,"越界")
	bad=m.duplicate(true)
	bad.economy.base=151
	rejected(bad,"经济快照")

func _initialize():
	var db=Catalog.new()
	var g=Generator.new(db)
	assert(g.config_ok() and g.near_pairs.size()==24)
	var m=g.example()
	assert(not m.is_empty(),str(Validator.validate_map(g.candidate(0,"HOUE",0),db)))
	assert(Roads.new(24,m.edges).neighbors(3)==[1,5,22])
	corruption(m)
	var broken=BrokenRolls.new(db)
	var fallback=broken.generate(82,1,"UHEO")
	assert(fallback==g.example("UHEO",82) and fallback.attempt==0 and broken.failures.size()==8)
	broken.spec.example[0]="UUUUUU"
	assert(broken.generate(82,1,"UHEO").is_empty() and broken.failures.size()==9)
	assert(g.generate(1,2,"HOUE").is_empty() and g.generate(1,1,"OOUE").is_empty())
	assert(g.generate(-1,1,"HOUE").is_empty())
	var samples=256
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--maps="): samples=int(a.get_slice("=",1))
	var counts=[0,0,0,0]
	var seats={}
	var openings={}
	for i in samples:
		var layout=Generator.seats_for(i)
		seats[layout]=true
		var current=g.generate(i,1,layout)
		assert(not current.is_empty() and current.attempt==1,str(g.failures))
		assert(current.variant==Validator.EXTRA[i%4])
		counts[i%4]+=1
		if i<32:
			var saved=JSON.parse_string(JSON.stringify(current))
			assert(Validator.validate_map(saved,db).is_empty())
			var ignored=Generator.stream(i+42,1,9)
			for j in i: ignored.randi()
			assert(current==g.generate(i,1,layout))
			var other=g.generate(i,1,"HOUE")
			assert(other.edges==current.edges)
			for j in 24:
				var a=other.nodes[j]
				var b=current.nodes[j]
				assert(a.x==b.x and a.y==b.y and a.level==b.level and a.name==b.name)
				assert(layout["HOUE".find(a.race)]==b.race)
		var key=""
		for q in 4:
			for slot in [1,2]: key+=str(layout.find(current.nodes[q*6+slot].race))
		openings[key]=true
	if samples>=500: assert(openings.size()==24 and seats.size()==24)
	print("PASS 15-16 | maps=",samples," | AB XY AY BX=",counts," | seat orders=",seats.size()," | legal A/B pairs=",openings.size()," | 13 malformed maps, retries and fallback")
	quit()
