extends RefCounted
# Atlas-1 is an immutable projection of the regional graph. The JSON rows
# are from figure 32, the .bin files are byte-for-byte copies of its data
# PNGs, bypassing texture compression, mipmaps and sRGB conversion.
const ROOT="res://data/maps/atlas-1/"
const EXTRA=preload("../core/map/regions.gd").EXTRA
const STRETCH=Vector2(1.,.65)
var id:String
var cities=PackedVector2Array()
var sites={}
var lair:Vector2
var roads={}
var limits=PackedFloat32Array()
var field=PackedByteArray()
var texture:ImageTexture

static func signature(w)->String:
	if w.map_snapshot.map_version!=2 or w.layout_version!="atlas-1": return ""
	var prefix=["","","S","M","L"][w.parties.size()]
	return w.layout_id if w.layout_id in [prefix+"1",prefix+"2",prefix+"3"] else ""

static func _world(xy:Array)->Vector2:
	return Vector2(xy[0],xy[1])/STRETCH

func read(w)->bool:
	id=signature(w)
	if id.is_empty(): return false
	var data=JSON.parse_string(FileAccess.get_file_as_string(ROOT+id+".json"))
	if not data is Dictionary or data.get("id")!=id or data.get("version")!="atlas-1": return false
	if data.players!=w.parties.size() or data.cities.size()!=w.cities.size(): return false
	var image=Image.new()
	if image.load_png_from_buffer(FileAccess.get_file_as_bytes(ROOT+id+".bin"))!=OK: return false
	if image.get_size()!=Vector2i(1200,800) or image.get_format()!=Image.FORMAT_RGBA8: return false
	field=image.get_data()
	texture=ImageTexture.create_from_image(image)
	for xy in data.cities: cities.append(_world(xy))
	if w.has_lair(): lair=_world(data.lair)
	for row in data.habitatAnchors:
		var host=int(row.host)
		if not w.site_at(host).is_empty(): sites[host]=Vector2(row.x,row.y)/STRETCH
	for i in cities.size():
		var p=cities[i]
		var r=31. if data.players==2 else 29.
		for j in cities.size():
			if j!=i: r=minf(r,p.distance_to(cities[j])*.39)
		for q in sites.values(): r=minf(r,p.distance_to(q)*.52)
		limits.append(clampf(minf(r,shore(p)+3.),12.,31.))
	var curves={}
	for i in data.edges.size():
		var e=data.edges[i]
		curves[Vector2i(int(e[0]),int(e[1]))]=data.curves[i]
	for key in EXTRA:
		var pair=EXTRA[key]
		for block in w.parties.size():
			curves[Vector2i(pair[0],pair[1])+Vector2i.ONE*block*12]=data.extraCurves[key][block]
	for edge in w.map_snapshot.edges:
		var k=Vector2i(int(edge[0]),int(edge[1]))
		var reverse=not curves.has(k)
		var raw=curves.get(Vector2i(k.y,k.x) if reverse else k)
		if raw==null: return false
		var path=PackedVector2Array()
		for xy in raw: path.append(_world(xy))
		if reverse: path.reverse()
		if path[0]!=cities[k.x] or path[-1]!=cities[k.y]: return false
		roads[k]=_road(path,k,w.has_lair())
	return true

func _index(p:Vector2)->int:
	var x=clampi(roundi(p.x)+100,0,1199)
	var y=clampi(roundi(p.y*.65)+75,0,799)
	return (x+1200*y)*4

func shore(p:Vector2)->float:
	return (field[_index(p)]/255.-.5)*168.

func region(p:Vector2)->int:
	return field[_index(p)+1]

func grass(p:Vector2,palette:Array,noise:float,height:float,d:float)->Color:
	var offset=_index(p)
	var local=field[offset+1]
	var tint:Color=palette[local]
	var border=field[offset+2]/255.
	if border<.86 and d>0:
		# Blend only to another land biome. The green channel under water
		# has no geographical meaning.
		var radius=lerpf(25.,55.,clampf(.5+noise,0.,1.))
		for dir in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
			var other=_index(p+dir*radius/STRETCH)
			if field[other]<128 or field[other+1]==local: continue
			tint=tint.lerp(palette[field[other+1]],.5*(1.-smoothstep(0.,.86,border)))
			break
	if d<15.:
		var bank=Color("beb27a").lerp(Color("759755"),smoothstep(2.,10.,d))
		tint=bank.lerp(tint,smoothstep(4.,15.,d))
	elif height>3.:
		tint=tint.lerp(Color("857869"),.52*smoothstep(3.,9.,height))
	return tint

# A few authored routes brush a neighbouring model, particularly the
# non-default flank roads. Bend only the obstructed section of the trail,
# never a city, habitat or road endpoint. The same path drives travel.
static func _skirt(path:PackedVector2Array,center:Vector2,r:float):
	var d=r
	var nearest=Vector2.ZERO
	var right=Vector2.ZERO
	for j in range(1,path.size()):
		var q=Geometry2D.get_closest_point_to_segment(center,path[j-1],path[j])
		if q.distance_to(center)<d:
			d=q.distance_to(center)
			nearest=q
			right=path[j-1].direction_to(path[j]).orthogonal()
	if d>=r: return
	var dir=center.direction_to(nearest) if d>.5 else right
	for j in range(1,path.size()-1):
		var weight=1.-smoothstep(0.,1.8*r,path[j].distance_to(nearest))
		path[j]+=dir*(r-d)*weight

func _road(path:PackedVector2Array,edge:Vector2i,has_lair:bool)->PackedVector2Array:
	var box=Rect2(path[0],Vector2.ZERO)
	for p in path: box=box.expand(p)
	box=box.grow(46.)
	for i in cities.size():
		if i!=edge.x and i!=edge.y and box.has_point(cities[i]):
			_skirt(path,cities[i],limits[i]+6.)
	for p in sites.values():
		if box.has_point(p): _skirt(path,p,20.)
	# Leave a visible strip of open water around the non-traversable
	# lair even after the 42-degree projection compresses the bridge.
	if has_lair and box.grow(16.).has_point(lair): _skirt(path,lair,61.)
	var result=PackedVector2Array([path[0]])
	for i in range(1,path.size()):
		var steps=ceili(path[i-1].distance_to(path[i])/4.)
		for j in steps:
			result.append(path[i-1].lerp(path[i],float(j+1)/steps))
	return result
