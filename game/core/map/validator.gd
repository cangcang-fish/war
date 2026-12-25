extends RefCounted
# These are the invariants of a saved v1 continent. Loading never needs the
# generator, its seed stream, or its current authoring JSON.
const Roads = preload("roads.gd")
const CODES = "HOUE"
const SLOTS = "SABXYC"
const LEVELS = [2,1,1,2,3,4]
const STARTS = [0,6,12,18]
const EXTRA = ["AB","XY","AY","BX"]
const FIELDS = ["map_version","map_seed","seats","attempt","variant","starts","nodes","edges","rules_id","economy"]

static func number(v,low:int,high:int)->bool:
	return (v is int or v is float) and is_finite(v) and v==floor(v) and v>=low and v<=high

static func valid_seats(layout)->bool:
	if not layout is String or layout.length()!=4: return false
	for race in CODES:
		if not layout.contains(race): return false
	return true

static func economy_valid(e)->bool:
	if not e is Dictionary or not e.has_all(["gold","ap","base","per_city","upgrade"]): return false
	if not number(e.gold,300,300) or not number(e.ap,2,2): return false
	if not number(e.base,150,150) or not number(e.per_city,80,80): return false
	if not e.upgrade is Array or e.upgrade.size()!=5: return false
	for i in 5:
		if not number(e.upgrade[i],0 if i==0 else 1,0 if i==0 else 999999): return false
	return true

static func guard_errors(db)->Array:
	var errors=[]
	for side in 4:
		var race=db.world.codes[side]
		var guards=db.world.guards[side]
		if guards.size()!=5:
			errors.append(race+" 固定守军表不足五阶")
			continue
		for i in 5:
			var unit=db.units.get(guards[i])
			if unit==null or unit.tier!=i+1 or unit.id[0]!=race:
				errors.append("%s 第 %d 阶守军配置不符"%[race,i+1])
			elif i==0 and unit.price!=100:
				errors.append(race+" 一级近城守军须为一团 100 金")
	return errors

static func geometry_error(nodes:Array,edges:Array)->String:
	# At the default zoom this leaves a readable strip for the town labels.
	var points=PackedVector2Array()
	for node in nodes:
		var p=Vector2(node.x,node.y*0.65)
		for other in points:
			if absf(other.x-p.x)<107.0 and absf(other.y-p.y)<86.0: return "图标或城名相叠"
		points.append(p)
	for edge in edges:
		var a=int(edge[0])
		var b=int(edge[1])
		for i in points.size():
			if i==a or i==b: continue
			var p=points[i]
			var near=Geometry2D.get_closest_point_to_segment(p,points[a],points[b])
			if p.distance_squared_to(near)<50.0*50.0: return "道路 %d–%d 穿过城 %d"%[a,b,i]
	return ""

static func validate_map(m,db=null)->Array:
	if not m is Dictionary or not m.has_all(FIELDS): return ["地图快照字段不全"]
	if not number(m.map_version,1,1) or not number(m.map_seed,0,2147483647): return ["地图版本或种子无效"]
	if not valid_seats(m.seats) or not number(m.attempt,0,8): return ["座次或尝试序号无效"]
	if not m.variant is String or m.variant not in EXTRA: return ["未知附加道路"]
	if not m.rules_id is String or m.rules_id!="continent-150-80" or not economy_valid(m.economy): return ["经济快照与规则编号不符"]
	if not m.starts is Array or m.starts.size()!=4: return ["需四个出生点"]
	for q in 4:
		if not number(m.starts[q],STARTS[q],STARTS[q]): return ["主城号必须为 0、6、12、18"]
	if not m.nodes is Array or m.nodes.size()!=24: return ["大陆必须有 24 城"]
	if not m.edges is Array: return ["道路表无效"]
	var errors=[]
	var names={}
	var columns=["","","","","",""]
	for i in 24:
		var node=m.nodes[i]
		if not node is Dictionary or not node.has_all(["id","x","y","level","name","race"]): return ["城池字段不全"]
		if not number(node.id,i,i): return ["城号重复或乱序，应为 %d"%i]
		if not number(node.x,57,943) or not number(node.y,58,942): return ["城 %d 坐标越界"%i]
		if not node.name is String or node.name.strip_edges().is_empty() or names.has(node.name) or node.name.length()>10: return ["城名空缺、重复或过长"]
		names[node.name]=true
		if not node.race is String or node.race.length()!=1 or node.race not in CODES: return ["城 %d 种族无效"%i]
		var slot=i%6
		if not number(node.level,LEVELS[slot],LEVELS[slot]): errors.append("城 %d 起始等级不符"%i)
		if slot==0 and node.race!=m.seats[i/6]: errors.append("主城种族与座次不符")
		if columns[slot].contains(node.race): errors.append(SLOTS[slot]+" 同一城位四族必须各一座")
		columns[slot]+=node.race
		if slot in [1,2] and node.race==m.nodes[i-slot].race: errors.append("近城与主城同族")
		if slot==2 and node.race==m.nodes[i-1].race: errors.append("同区两座近城同族")
	if m.edges.size()!=36: errors.append("大陆必须有 36 条无向边")
	if m.edges.size()>64: return errors
	var seen={}
	for edge in m.edges:
		if not edge is Array or edge.size()!=2 or not number(edge[0],0,23) or not number(edge[1],0,23): return ["道路端点越界"]
		var a=int(edge[0])
		var b=int(edge[1])
		if a==b: return ["道路自环"]
		if a>b: return ["道路编号未按从小到大保存"]
		if seen.has(a*24+b): return ["重复边 %d–%d"%[a,b]]
		seen[a*24+b]=true
	var graph=Roads.new(24,m.edges)
	for i in 24:
		var degree=graph.neighbors(i).size()
		if degree<2 or degree>4: errors.append("城 %d 邻居数不在 2～4"%i)
	for q in 4:
		var s=STARTS[q]
		var next=STARTS[(q+1)%4]
		var steps=graph.distances(s)
		if steps.has(-1): errors.append("存在孤岛，主城 %d 不能到达全图"%s)
		if graph.neighbors(s)!=[s+1,s+2]: errors.append("主城只能直连两座一级近城")
		if steps[next]!=5: errors.append("相邻主城应相隔五段路")
		if mini(mini(steps[5],steps[11]),mini(steps[17],steps[23]))!=3: errors.append("主城到最近核心城应为三段路")
		for pair in ["SA","SB","AX","BY","XC","YC",m.variant,"YX","CC"]:
			var a=s+SLOTS.find(pair[0])
			var b=(next if pair in ["YX","CC"] else s)+SLOTS.find(pair[1])
			if b not in graph.neighbors(a): errors.append("分区 %d 缺少 %s 道路"%[q,pair])
	var issue=geometry_error(m.nodes,m.edges)
	if not issue.is_empty(): errors.append(issue)
	if db!=null: errors.append_array(guard_errors(db))
	return errors
