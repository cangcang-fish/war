extends RefCounted
const Validator = preload("validator.gd")
const CODES = "HOUE"
var db
var spec
var near_pairs=[]
var failures=[]

func _init(catalog):
	db=catalog
	spec=db.read("maps/continent_v1")
	var options=[]
	permutations("",CODES,options)
	for a in options:
		for b in options:
			var legal=true
			for q in 4:
				if a[q]==b[q] or a[q]==CODES[q] or b[q]==CODES[q]:
					legal=false
					break
			if legal: near_pairs.append([a,b])

static func permutations(prefix:String,left:String,out:Array):
	if left.is_empty():
		out.append(prefix)
		return
	for c in left:
		permutations(prefix+c,left.replace(c,""),out)

static func stream(seed_value:int,attempt:int,lane:int):
	var rng=RandomNumberGenerator.new()
	rng.seed=(seed_value*1000003+attempt*524287+lane*8191+7919)&0x7fffffffffffffff
	return rng

static func shuffled(rng)->String:
	var values=["H","O","U","E"]
	for i in range(3,0,-1):
		var j=rng.randi_range(0,i)
		var old=values[i]
		values[i]=values[j]
		values[j]=old
	return "".join(values)

static func seats_for(map_seed:int)->String:
	return shuffled(stream(map_seed,0,1))

func config_ok()->bool:
	if not spec is Dictionary or not spec.has_all(["map_version","rules_id","economy","slot_names","levels","starts","road_options","fixed","links","basis","jitter","names","example"]): return false
	for row in [["levels",6],["slot_names",6],["starts",4],["road_options",4],["fixed",6],["links",2],["basis",6],["names",4],["example",4]]:
		if not spec[row[0]] is Array or spec[row[0]].size()!=row[1]: return false
	if not Validator.number(spec.jitter,0,100): return false
	for slot in 6:
		if not spec.slot_names[slot] is String or spec.slot_names[slot]!=Validator.SLOTS[slot]: return false
		var xy=spec.basis[slot]
		if not xy is Array or xy.size()!=2 or not Validator.number(xy[0],0,1000) or not Validator.number(xy[1],0,1000): return false
	for q in 4:
		if not spec.example[q] is String or spec.example[q].length()!=6: return false
		if not spec.names[q] is Array or spec.names[q].size()!=6: return false
		for c in spec.example[q]:
			if c not in CODES: return false
	for pair in spec.fixed+spec.links+spec.road_options:
		if not pair is String or pair.length()!=2 or pair[0] not in spec.slot_names or pair[1] not in spec.slot_names: return false
	return true

func generate(map_seed:int,map_version:int,layout:String)->Dictionary:
	failures.clear()
	if not config_ok() or map_version!=1 or spec.map_version!=map_version or not Validator.valid_seats(layout) or not Validator.number(map_seed,0,2147483647):
		failures.append("地图参数或配置无效")
		return {}
	for attempt in [1,2,3,4,5,6,7,8,0]:
		var m=candidate(map_seed,layout,attempt)
		var issues=Validator.validate_map(m,db)
		if issues.is_empty(): return m
		failures.append("尝试 %d，%s"%[attempt,"、".join(issues)])
	return {}

func example(layout:String="HOUE",map_seed:int=0)->Dictionary:
	if not config_ok() or not Validator.valid_seats(layout): return {}
	var m=candidate(map_seed,layout,0)
	return m if Validator.validate_map(m,db).is_empty() else {}

func candidate(map_seed:int,layout:String,attempt:int)->Dictionary:
	# The low two bits stratify the four equally likely road patterns.
	# The other draws use separate streams. Changing seats relabels every node.
	var rng=stream(map_seed,attempt,2)
	var coords=stream(map_seed,attempt,3)
	var ab=near_pairs[rng.randi_range(0,near_pairs.size()-1)]
	var columns=[CODES,ab[0],ab[1],shuffled(rng),shuffled(rng),shuffled(rng)]
	var variant="AB" if attempt==0 else spec.road_options[(map_seed+attempt-1)%4]
	var nodes=[]
	var edges=[]
	var basis=[]
	for q in 4:
		for slot in 6:
			var xy=spec.basis[slot]
			var p=Vector2i(int(xy[0]),int(xy[1]))
			for step in q: p=Vector2i(1000-p.y,p.x)
			basis.append(p)
			if attempt>0:
				var delta=int(spec.jitter)
				p+=Vector2i(coords.randi_range(-delta,delta),coords.randi_range(-delta,delta))
			var code=spec.example[q][slot] if attempt==0 else columns[slot][q]
			nodes.append({id=q*6+slot,x=p.x,y=p.y,name=spec.names[q][slot],
				race=layout[CODES.find(code)],level=spec.levels[slot]})
		for pair in spec.fixed+[variant]:
			add_edge(edges,q,pair,q)
		for pair in spec.links:
			add_edge(edges,q,pair,(q+1)%4)
	if attempt>0:
		var revert=not Validator.geometry_error(nodes,edges).is_empty()
		for node in nodes:
			if node.x<57 or node.x>943 or node.y<58 or node.y>942: revert=true
		if revert:
			for node in nodes:
				node.x=basis[node.id].x
				node.y=basis[node.id].y
	return {map_seed=map_seed,map_version=int(spec.map_version),seats=layout,attempt=attempt,
		variant=variant,starts=spec.starts.duplicate(),nodes=nodes,edges=edges,
		rules_id=spec.rules_id,economy=spec.economy.duplicate(true)}

func add_edge(edges:Array,zone:int,pair:String,dest:int):
	var a=zone*6+spec.slot_names.find(pair[0])
	var b=dest*6+spec.slot_names.find(pair[1])
	edges.append([mini(a,b),maxi(a,b)])
