extends RefCounted

# Map v2. Every occupied seat gets the same 12-city road graph. The coordinates
# below are in the map widget's 1000 x 650 space, not the save file's square.
const Validator = preload("validator.gd")
const Generator = preload("generator.gd")
const Roads = preload("roads.gd")
const FIELDS = ["players","map_version","map_seed","seats","attempt","variant","starts","nodes","edges","rules_id","economy"]
const LEVELS = [2,1,1,2,2,1,2,2,3,3,3,4]
const NAMES = [
	["白石城","鹿鸣溪","赤砂哨","北风关","沉骨渡","桥头村","龙鳞湾","猎鹰堡","白枫谷","铜钟镇","远山门","星辉庭"],
	["赤岩堡","铁桥镇","寂钟塔","烈蹄岗","松针堡","雾柳村","长风堡","翡翠隘","流火滩","杉木岗","燕回渡","霜冠城"],
	["灰冕城","雷鼓台","柳荫村","灰烬港","铜门关","绿水镇","旧王陵","盘蛇谷","冰河渡","尖石镇","沧浪台","日耀堡"],
	["月桂庭","夜雾湾","青麦镇","银叶城","黑牙寨","荻花村","琥珀港","紫藤塔","断剑岭","双松岗","寒鸦堡","熔岩峰"]
]
# Local rows (top left region)  0 1 3 6 / 2 5 8 9 / 4 7 10 11.
const FIXED = [
	[0,1],[1,3],[3,6],[2,5],[5,8],[8,9],[4,7],[7,10],[10,11],
	[0,2],[3,8],[6,9],[2,4],[8,10],[9,11]
]
const EXTRA = {"AB":[1,2],"AF":[1,5],"FH":[5,7],"EF":[4,5]}
const SLOTS = [[0,0],[1,0],[0,1],[2,0],[0,2],[1,1],[3,0],[1,2],[2,1],[3,1],[2,2],[3,2]]
# In the three-way game, bend the southern region around the lower edge of
# the lair. Core 11 has an unobstructed road to each northern core.
const SOUTH = [
	[879,600],[686,605],[873,502],[324,605],[914,383],[718,502],
	[118,448],[765,383],[542,550],[303,449],[635,395],[500,461]
]

static func _position(players:int,q:int,i:int)->Vector2i:
	var grid=SLOTS[i]
	if players==3 and q==2:
		return Vector2i(SOUTH[i][0],SOUTH[i][1])
	var xs=[65,182,300,417]
	var ys=[52,144,236]
	if players==3:
		xs=[59,167,275,383]
		ys=[55,158,273]
	elif players==2:
		xs=[75,190,310,430]
		ys=[76,252,563]
	var x=xs[grid[0]]
	var y=ys[grid[1]]
	if q==1 or q==2: x=1000-x
	if q>=2: y=650-y
	return Vector2i(x,y)

static func _edges(players:int,variant:String)->Array:
	var edges=[]
	for q in players:
		for pair in FIXED+[EXTRA[variant]]:
			edges.append([12*q+pair[0],12*q+pair[1]])
	# Each approach to the next region has a three-step flank and a five-step
	# core. In a duel the cores share just one edge, not two parallel roads.
	if players==2:
		edges.append_array([[6,18],[9,21],[11,23]])
	elif players==3:
		edges.append_array([[6,18],[7,30],[19,31],[11,23],[23,35],[11,35]])
	else:
		edges.append_array([[6,18],[19,31],[30,42],[7,43],[11,23],[23,35],[35,47],[11,47]])
	return edges

static func generate(db,map_seed:int,layout:String,players:int)->Dictionary:
	if db==null or players<2 or players>4 or not Validator.valid_seats(layout): return {}
	if map_seed<0 or map_seed>2147483647: return {}
	var cfg=db.read("maps/continent_v1")
	if not cfg is Dictionary or not Validator.economy_valid(cfg.get("economy")): return {}
	# All regions use one sequence of race offsets. Replacing the king order
	# relabels the entire map while preserving the same recruitment geography.
	var rng=Generator.stream(map_seed,1,10)
	var coords=Generator.stream(map_seed,1,11)
	var offsets=[0]
	for block in 3:
		var bag=[1,2,3] if block==0 else [0,1,2,3]
		while not bag.is_empty(): offsets.append(bag.pop_at(rng.randi_range(0,bag.size()-1)))
	var variant=EXTRA.keys()[map_seed%4]
	var snapshot={players=players,map_version=2,map_seed=map_seed,seats=layout,attempt=1,
		variant=variant,starts=[],nodes=[],edges=_edges(players,variant),
		rules_id="continent-150-80",economy=cfg.economy.duplicate(true)}
	var jitter=1 if players==3 else (4 if players==2 else 2)
	for q in players:
		snapshot.starts.append(q*12)
		var shift=coords.randi_range(-1,1)
		for i in 12:
			var p=_position(players,q,i)
			p.x+=shift if players==3 else coords.randi_range(-jitter,jitter)
			p.y+=coords.randi_range(-jitter,jitter)
			snapshot.nodes.append({id=q*12+i,name=NAMES[q][i],race=layout[(q+offsets[i])%4],
				level=LEVELS[i],x=p.x,y=roundi(p.y/0.65)})
	if not _geometry(snapshot).is_empty():
		snapshot.attempt=0
		for node in snapshot.nodes:
			var p=_position(players,node.id/12,node.id%12)
			node.x=p.x
			node.y=roundi(p.y/0.65)
	return snapshot if validate_map(snapshot,db).is_empty() else {}

# Segment vs closed rectangle using the two rectangle axes and the line normal.
static func _hits(a:Vector2,b:Vector2,center:Vector2,half:Vector2)->bool:
	var p=center-(a+b)*0.5
	var d=(b-a)*0.5
	if absf(p.x)>half.x+absf(d.x) or absf(p.y)>half.y+absf(d.y): return false
	return absf(d.cross(p))<=half.x*absf(d.y)+half.y*absf(d.x)

static func _geometry(m:Dictionary)->String:
	var lair=Vector2(500,325)
	var points=PackedVector2Array()
	for node in m.nodes:
		var p=Vector2(node.x,node.y*0.65)
		if m.players>=3 and absf(p.x-lair.x)<=103 and absf(p.y-lair.y)<=83: return "城池与龙巢重叠"
		for other in points:
			if absf(p.x-other.x)<107 and absf(p.y-other.y)<86: return "城池相叠"
		points.append(p)
	for edge in m.edges:
		var a=int(edge[0])
		var b=int(edge[1])
		if m.players>=3 and _hits(points[a],points[b],lair,Vector2(52,42)): return "道路穿过龙巢"
		for i in points.size():
			if i==a or i==b: continue
			if _hits(points[a],points[b],points[i],Vector2(51,41)): return "道路穿过无关城池"
	return ""

static func validate_map(m,db=null)->Array:
	if not m is Dictionary or not m.has_all(FIELDS): return ["分区地图字段不全"]
	if not Validator.number(m.map_version,2,2) or not Validator.number(m.players,2,4): return ["地图版本或势力数无效"]
	if not Validator.number(m.map_seed,0,2147483647) or not Validator.number(m.attempt,0,1): return ["地图种子或尝试序号无效"]
	if not Validator.valid_seats(m.seats) or not m.variant is String or not EXTRA.has(m.variant): return ["座次或区域路网无效"]
	if not m.rules_id is String or m.rules_id!="continent-150-80" or not Validator.economy_valid(m.economy): return ["经济快照无效"]
	var players=int(m.players)
	var n=players*12
	if not m.starts is Array or m.starts.size()!=players: return ["出生点数量无效"]
	if not m.nodes is Array or m.nodes.size()!=n: return ["每方必须恰有十二城"]
	var names={}
	var columns=[]
	for q in players:
		if not Validator.number(m.starts[q],12*q,12*q): return ["出生城编号无效"]
		var counts={"H":0,"O":0,"U":0,"E":0}
		for i in 12:
			var k=q*12+i
			var node=m.nodes[k]
			if not node is Dictionary or not node.has_all(["id","x","y","name","race","level"]): return ["城池字段不全"]
			if not Validator.number(node.id,k,k): return ["城号重复或乱序"]
			if not Validator.number(node.x,57,943) or not Validator.number(node.y,65,935): return ["城池坐标越界"]
			if not node.name is String or node.name.strip_edges().is_empty() or node.name.length()>4 or names.has(node.name): return ["城名重复或无效"]
			names[node.name]=true
			if not Validator.number(node.level,LEVELS[i],LEVELS[i]): return ["城池起始等级无效"]
			if not node.race is String or not counts.has(node.race): return ["兵源种族无效"]
			if i==0 and node.race!=m.seats[q]: return ["主城种族与座次不符"]
			if i in [1,2] and node.race==m.seats[q]: return ["近城与主城同族"]
			if i==2 and node.race==m.nodes[k-1].race: return ["两座近城同族"]
			if q==0: columns.append("")
			if columns[i].contains(node.race): return ["同一城位种族重复"]
			columns[i]+=node.race
			counts[node.race]+=1
		for count in counts.values():
			if count!=3: return ["每区每族应有三座城"]
	var expected=_edges(players,m.variant)
	if not m.edges is Array or m.edges.size()!=expected.size(): return ["道路数量无效"]
	var required={}
	for pair in expected: required[pair[0]*n+pair[1]]=true
	for pair in m.edges:
		if not pair is Array or pair.size()!=2 or not Validator.number(pair[0],0,n-1) or not Validator.number(pair[1],0,n-1): return ["道路端点越界"]
		if not required.erase(int(pair[0])*n+int(pair[1])): return ["重复边或道路与分区规则不符"]
	var graph=Roads.new(n,m.edges)
	for q in players:
		var start=q*12
		var dist=graph.distances(start)
		if dist.has(-1) or graph.neighbors(start)!=[start+1,start+2]: return ["出生区不可达或出口无效"]
		if dist[start+11]!=5 or dist[((q+1)%players)*12]!=7: return ["主城到核心或邻国距离无效"]
		for r in players:
			if dist[r*12+11]<5: return ["到核心城有捷径"]
	var issue=_geometry(m)
	if not issue.is_empty(): return [issue]
	return Validator.guard_errors(db) if db!=null else []
