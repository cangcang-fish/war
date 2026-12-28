extends RefCounted
# City IDs are permanent indexes. The layout never decides connectivity.
var links:Array[Array]=[]
var cache={}

func _init(count:int,edges:Array):
	for i in count: links.append([])
	for edge in edges:
		var a=int(edge[0])
		var b=int(edge[1])
		links[a].append(b)
		links[b].append(a)
	for row in links:
		row.sort()
		row.make_read_only()

func neighbors(city:int)->Array:
	if city<0 or city>=links.size(): return []
	return links[city]

func distances(origin:int)->PackedInt32Array:
	if cache.has(origin): return cache[origin]
	var steps=PackedInt32Array()
	steps.resize(links.size())
	steps.fill(-1)
	if origin<0 or origin>=links.size(): return steps
	steps[origin]=0
	var queue=[origin]
	var cursor=0
	while cursor<queue.size():
		var k=queue[cursor]
		cursor+=1
		for n in links[k]:
			if steps[n]>=0: continue
			steps[n]=steps[k]+1
			queue.append(n)
	cache[origin]=steps
	return steps

func distance(origin:int,destination:int)->int:
	if destination<0 or destination>=links.size(): return -1
	return distances(origin)[destination]

static func passable(owner:int,side:int,ally:int)->bool:
	return owner==-1 or owner==side or (ally>=0 and owner==ally)

func travel_paths(origin:int,side:int,cities:Array,ally:int=-1)->Dictionary:
	var paths={}
	if origin<0 or origin>=cities.size() or not passable(cities[origin].owner,side,ally): return paths
	paths[origin]=[]
	var queue=[origin]
	var cursor=0
	while cursor<queue.size():
		var k=queue[cursor]
		cursor+=1
		for n in links[k]:
			if not passable(cities[n].owner,side,ally) or paths.has(n): continue
			paths[n]=paths[k]+[n]
			queue.append(n)
	return paths

func closest(origin:int,candidates:Array)->int:
	var best=-1
	var near=links.size()+1
	var steps=distances(origin)
	for city in candidates:
		if steps[city]<0: continue
		if steps[city]<near or (steps[city]==near and city<best):
			best=city
			near=steps[city]
	return best
