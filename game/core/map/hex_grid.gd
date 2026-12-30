extends RefCounted
# New sandbox only. All saved cell IDs are row-major odd-r indices. Both
# projection and pathfinding use the axial coordinates, never screen pixels.
const DIRS=[Vector2i(1,0),Vector2i(0,1),Vector2i(-1,1),Vector2i(-1,0),Vector2i(0,-1),Vector2i(1,-1)]
const STEP_COST=1
const COST={"plain":STEP_COST,"farm":STEP_COST,"city":STEP_COST,"bridge":STEP_COST,
	"forest":STEP_COST,"hill":STEP_COST,"ford":STEP_COST,"mountain":0,"volcano":0,"sea":0,"river":0}
const SHOPS=["兵营","军械所","空港"]
const PREFIX=["S","M","L"]
const NAMES=[
	["白石城","鹿鸣溪","赤砂哨","北风关","沉骨渡","桥头村"],
	["赤岩堡","铁桥镇","寂钟塔","烈蹄岗","松针堡","雾柳村"],
	["灰冕城","雷鼓台","柳荫村","灰烬港","铜门关","绿水镇"],
	["月桂庭","夜雾湾","青麦镇","银叶城","黑牙寨","荻花村"]]
# Coordinates here are column,row. Each triangle is a single province.
# The first two points at every start are four plain steps apart. The
# borders are offset from this line to provide an independent way out.
const SHORES=[
	[[2,4],[6,4],[4,8]],[[20,12],[16,12],[18,8]],
	[[2,12],[7,12],[9,8]],[[20,4],[15,4],[13,8]]]
const BOW=[
	[[3,2],[7,2],[5,6]],[[19,14],[15,14],[17,10]],
	[[3,14],[10,12],[5,10]],[[19,2],[12,4],[17,6]]]
const DELTA=[
	[[3,4],[7,4],[5,8]],[[25,4],[21,4],[23,8]],[[14,18],[10,18],[18,18]],
	[[2,14],[6,14],[10,12]],[[26,14],[22,14],[18,12]],[[11,3],[10,8],[18,8]]]
const CRESCENT=[
	[[3,18],[7,18],[5,14]],[[3,2],[7,2],[5,6]],[[25,10],[21,10],[23,6]],
	[[12,3],[10,7],[16,6]],[[12,17],[10,13],[16,14]],[[21,16],[25,14],[17,18]]]
const GULF=[
	[[3,2],[7,2],[3,7]],[[31,2],[27,2],[30,7]],
	[[31,22],[27,22],[30,17]],[[3,22],[7,22],[3,17]],
	[[12,2],[8,8],[13,8]],[[22,2],[26,8],[21,8]],
	[[22,22],[26,16],[21,16]],[[12,22],[8,16],[13,16]]]

static func neighbors(m,id:int)->Array:
	if id<0 or id>=m.cells.size(): return []
	var cell=m.cells[id]
	var result=[]
	for d in DIRS:
		var r=int(cell.r)+d.y
		var col=int(cell.q)+d.x+(r>>1)
		if r>=0 and r<m.height and col>=0 and col<m.width: result.append(r*int(m.width)+col)
	return result

static func distance(m,a:int,b:int)->int:
	var u=m.cells[a]
	var v=m.cells[b]
	var x=int(u.q)-int(v.q)
	var z=int(u.r)-int(v.r)
	return maxi(maxi(absi(x),absi(z)),absi(x+z))

# Integer-cost Dijkstra. A bucket is final before it is visited, since no
# successor can have its parent's cost. Tie-breaking uses the whole sequence
# of direction choices rather than the order in which dictionaries are read.
static func paths(m,start:int,budget:int=-1,blocked:Dictionary={},stops:Dictionary={})->Dictionary:
	if start<0 or start>=m.cells.size() or m.cells[start].cost<=0: return {}
	var result={start:{cost=0,path=[]}}
	var order={start:""}
	var buckets=[[start]]
	var paid=0
	while paid<buckets.size():
		for here in buckets[paid]:
			var quote=result[here]
			if paid!=quote.cost or paid==budget or (here!=start and stops.has(here)): continue
			var links=neighbors(m,here)
			for i in links.size():
				var k=links[i]
				var step=int(m.cells[k].cost)
				if step<=0 or blocked.has(k): continue
				var total=paid+step
				if budget>=0 and total>budget: continue
				var prior=result.get(k)
				if prior!=null and prior.cost<total: continue
				var path_key=order[here]+str(i)
				if prior!=null and prior.cost==total:
					if prior.path.size()<quote.path.size()+1: continue
					if prior.path.size()==quote.path.size()+1 and order[k]<=path_key: continue
				else:
					while buckets.size()<=total: buckets.append([])
					buckets[total].append(k)
				order[k]=path_key
				result[k]={cost=total,path=quote.path+[k]}
		paid+=1
	return result

static func _paint(cell,kind:String):
	cell.kind=kind
	cell.cost=COST[kind]

static func generate(map_seed:int,seats:String,players:int,layout:String,ridge_revision:int=1)->Dictionary:
	if players<2 or players>4 or map_seed<0 or map_seed>2147483647: return {}
	if seats.length()!=4 or layout.length()!=2 or layout[0]!=PREFIX[players-2] or layout[1] not in "123": return {}
	for code in "HOUE":
		if not seats.contains(code): return {}
	var width=11+6*players
	var height=9+4*players
	var m={map_version=3,map_seed=map_seed,players=players,seats=seats,layout=layout,variant=layout,
		width=width,height=height,cells=[],nodes=[],starts=[],cores=[],sites={},packs=[],walkable=0,lair=-1}
	var rng=RandomNumberGenerator.new()
	rng.seed=map_seed*367+players*41+int(layout[1])
	for id in width*height:
		var r=int(id/width)
		m.cells.append({id=id,q=id%width-(r>>1),r=r,kind="plain",cost=STEP_COST,district=-1,city=-1})
	if players>2: m.lair=(height>>1)*width+(width>>1)
	var shape=[BOW if layout=="S3" else SHORES,CRESCENT if layout=="M2" else DELTA,GULF][players-2]
	var cultures=seats
	var extra=["H","O","U","E"]
	while cultures.length()<players*2: cultures+=extra.pop_at(rng.randi_range(0,extra.size()-1))
	for district in shape.size():
		var race=cultures[district]
		var pool=NAMES["HOUE".find(race)]
		if district<players: m.starts.append(3*district)
		for j in 3:
			var xy=shape[district][j]
			var x=xy[0]
			var y=height-1-xy[1] if layout in ["S2","L2"] else xy[1]
			var id=m.nodes.size()
			var cell=y*width+x
			m.cells[cell].city=id
			_paint(m.cells[cell],"city")
			var name_index=j+int(district>=4)*3
			m.nodes.append({id=id,cell=cell,race=race,name=pool[name_index],district=district,
				level=2 if j==0 else 1,specialty=SHOPS[j],rank=1 if j==2 else 0})
	var chart=_coast(m)
	if chart.is_empty(): return {}
	var protected_cells=_terrain(m,rng,chart)
	# A damaged coastline or an unlucky cluster of peaks must not isolate
	# even one city, or leave a starting district with one chokepoint.
	var depths=_depths(m)
	for depth in [-18.,-38.,-86.]:
		if _connected(m,depths): break
		for c in m.cells:
			var x=c.id%width
			if c.kind=="sea" and chart[c.id]>=depth and x>0 and x<width-1 and c.r>0 and c.r<height-1:
				_paint(c,"plain")
			if c.kind in ["mountain","volcano"] and depth<-30.: _paint(c,"hill")
		depths=_depths(m)
	if not _connected(m,depths): return {}
	if ridge_revision==1:
		depths=_ranges(m,protected_cells,depths)
		if depths.is_empty(): return {}
		m.ridge_revision=1
	_frontiers(m,depths,rng,protected_cells)
	for c in m.cells:
		if c.cost>0: m.walkable+=1
	return m

static func _zone(m,c):
	var score=1000000
	for node in m.nodes:
		var d=m.cells[node.cell]
		var dx=2*(c.q-d.q)+c.r-d.r
		var dy=c.r-d.r
		var metric=dx*dx+3*dy*dy
		if metric<score:
			score=metric
			c.district=node.district
	return score

static func _channel(m,x:int,y:int)->String:
	var u=x-(m.width>>1)
	var v=y-(m.height>>1)
	var ax=absi(u)
	var ay=absi(v)
	# On an odd-row raster one-column vertical cuts alternate their edge.
	# All crossings are real cells. No hidden graph edges cross water.
	match m.layout:
		"S1","S2":
			if x!=11: return ""
			if y in [4,12]: return "bridge"
			if y==8: return "ford"
			return "river"
		"S3":
			if y!=8: return ""
			if x in [5,17]: return "bridge"
			return "ford" if x==11 else "river"
		"M2":
			if v==0 and u<=0:
				if x==5: return "bridge"
				if x==10: return "ford"
				return "river"
			if u==0:
				if ay==5: return "bridge"
				if ay==3: return "ford"
				return "river"
		"M1","M3":
			if ay==0:
				if ax==8: return "bridge"
				if ax==4: return "ford"
				return "river"
			if u==0 and v<0:
				if ay==6: return "bridge"
				if ay==3: return "ford"
				return "river"
			if m.layout=="M3" and ay<=3 and ax<=1: return "river"
		"L1","L2","L3":
			if ax==0 or ay==0:
				if ax==10 or ay==7: return "bridge"
				if ax==5 or ay==4: return "ford"
				return "river"
			if ax<=2 and ay<=2 and (m.layout!="L3" or ax+ay<=3): return "river"
	return ""

# Sample the existing signed coast distances once per layout. The cached
# grid has at most 875 values, and no scene, GPU or image generation step.
static var _coasts={}
static func _coast(m)->PackedFloat32Array:
	if _coasts.has(m.layout): return _coasts[m.layout]
	var art=Image.new()
	var bytes=FileAccess.get_file_as_bytes("res://data/maps/atlas-1/%s.bin"%m.layout)
	if art.load_png_from_buffer(bytes)!=OK or art.get_size()!=Vector2i(1200,800): return PackedFloat32Array()
	var result=PackedFloat32Array()
	for c in m.cells:
		var x=100+roundi((c.q+.5*c.r)*1000./(m.width-.5))
		var y=75+roundi(c.r*650./(m.height-1))
		result.append((art.get_pixel(x,y).r-.5)*168.)
	_coasts[m.layout]=result
	return result

static func _terrain(m,rng,chart)->Dictionary:
	var clear={}
	for start in m.starts:
		var a=m.nodes[start].cell
		for j in [1,2]:
			var b=m.nodes[start+j].cell
			var k=a
			while k!=b:
				for neighbor in neighbors(m,k):
					if distance(m,neighbor,b)<distance(m,k,b):
						k=neighbor
						clear[k]=true
						break
	var edge=FastNoiseLite.new()
	edge.seed=rng.randi_range(1,1000000)
	edge.frequency=.19
	var ridge=FastNoiseLite.new()
	ridge.seed=rng.randi_range(1,1000000)
	ridge.frequency=.31
	for c in m.cells:
		var proximity=_zone(m,c)
		if c.city>=0: continue
		var x=c.id%m.width
		var y=c.r
		var water=_channel(m,x,y)
		var roll=rng.randf()
		var high=ridge.get_noise_2d(x,y)
		if clear.has(c.id): continue
		if c.id==m.lair: _paint(c,"river")
		elif water!="": _paint(c,water)
		elif chart[c.id]+9.*edge.get_noise_2d(x,y)<0. and proximity>8: _paint(c,"sea")
		elif proximity>6 and high>.48:
			_paint(c,"volcano" if roll<.095 else "mountain")
		elif roll<.17 or high<-.47: _paint(c,"forest")
		elif roll<.29 or high>.30: _paint(c,"hill")
		elif proximity<=48 and roll<.405: _paint(c,"farm")
	# Give each crossing two clear opposite approaches. Their direction is
	# recorded so bridge planks, geography and troop paths always agree.
	for c in m.cells:
		if c.kind not in ["bridge","ford"]: continue
		var vertical=c.r==(m.height>>1) and m.layout not in ["S1","S2"]
		c.axis=1 if vertical else 0
		for signum in [-1,1]:
			var k=c.id+(signum if not vertical else signum*m.width+((c.r&1) if signum>0 else (c.r&1)-1))
			if k>=0 and k<m.cells.size() and k!=m.lair and m.cells[k].city<0:
				_paint(m.cells[k],"plain")
				clear[k]=true
	return clear

static func _depths(m,sources:Array=[])->Dictionary:
	var depths={}
	var queue=[]
	for city in (m.starts if sources.is_empty() else sources):
		var k=m.nodes[city].cell
		queue.append(k)
		depths[k]=0
	var cursor=0
	while cursor<queue.size():
		var a=queue[cursor]
		cursor+=1
		for k in neighbors(m,a):
			if not depths.has(k) and m.cells[k].cost>0:
				queue.append(k)
				depths[k]=depths[a]+1
	return depths

static func _connected(m,depths)->bool:
	for n in m.nodes:
		if not depths.has(n.cell): return false
	var exits=[]
	for i in m.players: exits.append({})
	var reached={0:true}
	var queue=[m.nodes[0].cell]
	var visited={}
	var cursor=0
	while cursor<queue.size():
		var id=queue[cursor]
		cursor+=1
		var a=m.cells[id]
		for k in neighbors(m,id):
			var cell=m.cells[k]
			if cell.cost==0: continue
			if a.district<m.players and a.district!=cell.district: exits[a.district][id]=true
			if not visited.has(k):
				visited[k]=true
				queue.append(k)
				if cell.city>=0: reached[cell.city]=true
	if reached.size()!=m.nodes.size(): return false
	for group in exits:
		if group.size()<2: return false
	return true

# A range always cuts a straight walk between two opposite neighbours.
# Prefer cells on short castle-to-castle lines. Never spend the frontiers'
# random stream, even when retries or local shortening are required.
static func _ranges(m,protected_cells,depths)->Dictionary:
	var random=RandomNumberGenerator.new()
	random.seed=m.map_seed*71+m.players*13+int(m.layout[1])
	var avoid=protected_cells.duplicate()
	for c in m.cells:
		if c.city>=0 or c.kind in ["bridge","ford"] or c.id==m.lair:
			avoid[c.id]=true
			for k in neighbors(m,c.id): avoid[k]=true
	var corridors={}
	for a in m.nodes:
		for b in m.nodes:
			if b.id<=a.id: continue
			var gap=distance(m,a.cell,b.cell)
			if gap<4 or gap>8: continue
			var k=a.cell
			var line=[]
			while k!=b.cell:
				var next=-1
				for j in neighbors(m,k):
					if m.cells[j].cost>0 and distance(m,j,b.cell)<distance(m,k,b.cell):
						next=j
						break
				if next<0: break
				line.append(next)
				k=next
			if k==b.cell:
				for id in line: corridors[id]=corridors.get(id,0)+1
	var eligible={}
	for k in depths:
		if not avoid.has(k) and m.cells[k].kind in ["plain","farm","hill","forest"]: eligible[k]=true
	var candidates=[]
	for k in eligible:
		var adj=neighbors(m,k)
		if adj.size()!=6: continue
		for axis in 3:
			var ends=[adj[axis],adj[axis+3]]
			if not depths.has(ends[0]) or not depths.has(ends[1]): continue
			var score=corridors.get(k,0)*10.+random.randf()
			candidates.append({center=k,ends=ends,axis=axis,score=score})
	candidates.sort_custom(func(a,b):return a.score>b.score)
	var placed=[]
	var goal=[1,2,3][m.players-2]
	var length=[4,5,7][m.players-2]
	# Use two arms with occasional sixty-degree bends. A failed segment
	# restores its own cells, never clearing another range or existing peak.
	for seed in candidates:
		var k=seed.center
		if not eligible.has(k) or placed.any(func(prev):return distance(m,k,prev)<6): continue
		var line=[k]
		var dir=(seed.axis+1+random.randi_range(0,1))%6
		var tips=[k,k]
		for step in length*2:
			if line.size()>=length: break
			var arm=step%2
			var adj=neighbors(m,tips[arm])
			if adj.size()!=6: continue
			var bend=random.randi_range(-1,1)
			for turn in [bend,0,1,-1]:
				var j=adj[(dir+arm*3+turn+6)%6]
				if not eligible.has(j) or j in line or j in seed.ends: continue
				if distance(m,k,j)<=distance(m,k,tips[arm]): continue
				tips[arm]=j
				line.append(j)
				break
		var minimum=3 if m.players==2 or placed.is_empty() else 4
		while line.size()>=minimum:
			var old=[]
			for id in line:
				old.append(m.cells[id].kind)
				_paint(m.cells[id],"mountain")
			var now=_depths(m)
			if now.size()+line.size()==depths.size() and _connected(m,now):
				depths=now
				placed.append(k)
				for id in line:
					eligible.erase(id)
					for j in neighbors(m,id): eligible.erase(j)
				for id in seed.ends: protected_cells[id]=true
				break
			for i in line.size(): _paint(m.cells[line[i]],old[i])
			line.pop_back()
		if placed.size()>=goal: break
	return depths if not placed.is_empty() else {}

static func _frontiers(m,depths,rng,protected_cells):
	var outer=[]
	for district in range(m.players,m.players*2):
		var group=m.nodes.slice(3*district,3*district+3)
		group.sort_custom(func(a,b):
			var da=depths[a.cell]
			var db=depths[b.cell]
			if da!=db: return da<db
			return a.id<b.id)
		for i in 3:
			group[i].rank=2+i
			group[i].level=2+i
			outer.append(group[i].id)
		m.cores.append(group[2].id)
	# All five sources are neutral, independent cities. A nearby border
	# under royal control can be contested but never supplies beast troops.
	var hosts=[]
	for rank in [4,2,3]:
		for id in outer:
			if m.nodes[id].rank==rank and hosts.size()<5: hosts.append(id)
	var types=[0,1,2,3]
	var kind_map={}
	for id in hosts:
		if kind_map.is_empty(): kind_map[4]=id
		else: kind_map[types.pop_at(rng.randi_range(0,types.size()-1))]=id
	var available=[]
	for node in m.nodes:
		if node.id not in hosts and node.id not in m.starts: available.append(node.id)
	for kind in 5:
		var host=kind_map[kind]
		m.sites[str(host)]={kind=kind,owner=-1,sold=false}
		m.packs.append([host])
		_site_terrain(m,m.nodes[host].cell,kind,depths,protected_cells)
	# A greedy reservation can force the last herd to adopt a faraway
	# village across a river. Match all five by actual walkable distance.
	var distances=[]
	for group in m.packs: distances.append(_depths(m,[group[0]]))
	var choices={0:{score=0,ids=[-1,-1,-1,-1,-1]}}
	for id in available:
		var next=choices.duplicate()
		for mask in choices:
			var prior=choices[mask]
			for j in 5:
				if mask&(1<<j): continue
				var updated=mask|(1<<j)
				var gap=distances[j][m.nodes[id].cell]
				var score=prior.score+gap*gap
				if next.has(updated) and next[updated].score<=score: continue
				var ids=prior.ids.duplicate()
				ids[j]=id
				next[updated]={score=score,ids=ids}
		choices=next
	for j in 5: m.packs[j].append(choices[31].ids[j])

static func _site_terrain(m,source:int,kind:int,depths,protected_cells):
	# Keep the host walkable. The crater, ravine or shoreline belongs on
	# a flank that preserves village routes, district exits and all ranks.
	var feature=["sea","mountain","forest","volcano","plain"][kind]
	var around=neighbors(m,source)
	for k in around:
		if m.cells[k].kind==feature: return
	for k in around:
		var c=m.cells[k]
		if c.kind not in ["hill","forest","plain","farm"] or protected_cells.has(k): continue
		var old=c.kind
		_paint(c,feature)
		if c.cost>0: return
		var now=_depths(m)
		if _connected(m,now) and m.nodes.all(func(n):return now[n.cell]==depths[n.cell]): return
		_paint(c,old)
