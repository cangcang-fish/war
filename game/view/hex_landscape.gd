extends "landscape.gd"
# The tile deck is coplanar. Roofs, cliffs, woods and props have volume, but
# they never supply picking coordinates, adjacency or a second movement graph.
const Volcano=preload("hex_volcano.gd")
const HexGrid=preload("../core/map/hex_grid.gd")
const Flex=preload("landscape_mesh.gd").Flex
const Soil=preload("hex_soil.gdshader")
const PITCH=42.
const RADIUS=PITCH/1.7320508075688772
const TIDE=-5.8
const WET=["river","sea","bridge","ford"]
const NATURAL=[Color("517642"),Color("975335"),Color("60685d"),Color("40764d")]
const REALM=[Color("789345"),Color("985332"),Color("695e7e"),Color("318456")]
const LIVERY=[Color("449dff"),Color("eb502d"),Color("ae72f5"),Color("63e8b4")]
const WOOD=[Color("809f35"),Color("c16d32"),Color("504966"),Color("148064")]
const HABITATS=["N01","N03","N05","N07","N09"]
var extent=Vector2.ZERO
var origin=Vector2.ZERO
var _map={}
var _groups=[]
var _regions=[]
var _owners=[]
var _waves=[]
var _border
var _enabled=true
var _near=true
var _reserved={}
var _rims=[]
# Recent tail of the formation, in map coordinates and presentation seconds.
const WAKE_SIZE=7
const SETTLE=.54
var _wake=PackedVector3Array()

func center(cell_id:int)->Vector3:
	var c=_map.cells[cell_id]
	return Vector3((c.q+c.r*.5)*PITCH,0.,c.r*1.5*RADIUS)

func _xz(p:Vector3)->Vector2:
	return Vector2(p.x,p.z)

func corners(cell_id:int)->PackedVector3Array:
	var pos=center(cell_id)
	var poly=PackedVector3Array()
	for i in 6:
		var a=i*PI/3.-PI/6.
		poly.append(pos+Vector3(cos(a),0,sin(a))*RADIUS)
	return poly

func _across(c,side:int)->int:
	var off=HexGrid.DIRS[side]
	var row=c.r+off.y
	var x=c.q+off.x+(row>>1)
	if x<0 or row<0 or x>=_map.width or row>=_map.height: return -1
	return row*_map.width+x

func _ground_y(_pos:Vector2)->float:
	return 0.

func _protect(_pos:Vector2,_size:float):
	# Legacy atlas clearance has no cell coordinates. The new mesh uses
	# explicit tile reservations around the five sites instead.
	pass

func build(w,detail:bool=true):
	skip_transition()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_map=w.map_snapshot
	layout_id=_map.layout
	origin=Vector2((_map.width-.5)*PITCH,(_map.height-1)*1.5*RADIUS)*.5
	extent=origin*2.+Vector2(PITCH,2.*RADIUS)
	_border=null
	previous=null
	changing=-1
	_points.clear()
	_forts.clear()
	habitats.clear()
	_groups.clear()
	_regions.clear()
	_wake.clear()
	_owners.clear()
	_reserved.clear()
	for node in _map.nodes:
		_points.append(_xz(center(node.cell)))
		_forts.append(null)
		if node.id%3==0:
			_groups.append([])
			_regions.append(null)
			_owners.append(-2)
	for c in _map.cells: _groups[c.district].append(c)
	_shape_coast()
	_lighting()
	_sea.shader=preload("hex_water.gdshader")
	scenery=Scenery.new()
	scenery.T=self
	scenery.R.seed=int(_map.map_seed)*100003+2617
	_place_sites(w)
	_basin()
	sync_cities(w)
	set_detail(detail)

# Use the fortified keep for the level-two capitals too. Level, shop,
# garrison and picking coordinates always come from the campaign.
func _castle_style(level:int)->int:
	return 3 if level==2 else level

func _city(w,id:int,owner:int):
	var fort=super._city(w,id,owner)
	var level=int(w.cities[id].level)
	if owner<0 and level>=3:
		var watch=preload("castle48.gd").new()
		watch.R.seed=138+id
		watch.tower(Vector2(-14,-12),0.,1.04,Color("965031"),true)
		if level>=4: watch.tower(Vector2(13,-13),0.,1.2,Color("714136"),true)
		fort._add_module("Watch",watch._bake())
	fort.footing=[0.,21.5,23.,24.5,26.,27.5][level]
	fort.limit=27.5
	fort.scale=Vector3(1.,1.17,1.)*fort.footing/1.17
	return fort

func fit_forts(_s:float):
	# The hex is the picking area at every zoom.
	if changing>=0 and previous: previous.scale=_forts[changing].scale

func _place_sites(_w):
	for key in _map.sites:
		var id=int(key)
		var cell=_map.nodes[id].cell
		var p=_points[id]
		# Aim at a shared corner, between the two walkable tile centres.
		var poly=corners(cell)
		var best=-INF
		var spot=p
		var selected=[]
		for j in 6:
			var a=_across(_map.cells[cell],j)
			var b=_across(_map.cells[cell],(j+5)%6)
			if a<0 or b<0: continue
			var q=p+(_xz(poly[j])-p)*1.64
			var score=absf(q.x-p.x)
			for k in [a,b]:
				var c=_map.cells[k]
				if c.cost==0 or c.kind in WET: score-=120.
				if c.kind!="plain": score-=18.
				if _reserved.has(k): score-=50.
			if score>best:
				best=score
				selected=[a,b]
				spot=q
		for k in selected: _reserved[k]=spot
		scenery.b.cone(spot,-6.4,14.,12.25,6.55,Color("ad9965"),8)
		var code=HABITATS[_map.sites[key].kind]
		_habitat(id,code,spot,13.9)
		if code=="N07":
			var site=habitats[id]
			var part=site.find_child("Habitat",true,false) as MeshInstance3D
			if part:
				var paint=part.get_surface_override_material(0)
				part.mesh=Volcano.new().make_spring(paint,int(_map.map_seed)*100003+cell)
				part.set_surface_override_material(0,paint)
				site.height=part.position.y+part.get_aabb().end.y
	if _map.lair>=0:
		var p=_xz(center(_map.lair))
		scenery.nest(p,.65)
		scenery.b.cone(p,-7.,19.,14.,7.,Color("502633"),9)
		_habitat(-2,"N11",p,20.)

# A shared corner has exactly three incident cells. Move its render
# vertex once, so cliff tops, the water shelf and the adjoining fields
# agree. Interaction and pathfinding still use the regular grid.
func _shape_coast():
	_rims.clear()
	var vertices={}
	for cell in _map.cells:
		var rim=corners(cell.id)
		for j in 6:
			var v=rim[j]
			var key=Vector2i((_xz(v)*10.).round())
			if not vertices.has(key):
				var wet=[]
				var dry=[]
				var river=false
				for k in [cell.id,_across(cell,j),_across(cell,(j+5)%6)]:
					if k<0: continue
					var kind=_map.cells[k].kind
					if kind in WET:
						wet.append(center(k))
						if kind!="sea": river=true
					else: dry.append(center(k))
				if not wet.is_empty() and not dry.is_empty():
					var wobble=sin(v.z*.151+v.x*.317)*1.55
					if wet.size()==1:
						v=v.move_toward(wet[0],(6.6 if river else 3.8)+wobble)
					else:
						v=v.move_toward(dry[0],(1.7 if river else 4.6)+wobble)
				vertices[key]=v
			rim[j]=vertices[key]
		_rims.append(rim)

func _basin():
	var water=Batch.new()
	var far=3600.
	water.quad(Vector3(-far,TIDE-1.,-far),Vector3(far,TIDE-1.,-far),
		Vector3(far,TIDE-1.,far),Vector3(-far,TIDE-1.,far),Color.BLACK)
	# Open river mouths fade to deep water as the banks recede. Neighbouring
	# water triangles use the same average at each shared corner.
	var channels=PackedFloat32Array()
	channels.resize(_map.cells.size())
	for cell in _map.cells:
		if cell.kind not in WET or cell.kind=="sea": continue
		var banks=0
		for k in HexGrid.neighbors(_map,cell.id):
			if _map.cells[k].kind not in WET: banks+=1
		channels[cell.id]=minf(1.,.07+.46*banks) if cell.kind=="river" else 1.
	for c in _map.cells:
		var p=center(c.id)
		var poly=_rims[c.id]
		if c.kind in WET:
			var shore=0
			for k in HexGrid.neighbors(_map,c.id):
				if _map.cells[k].kind not in WET: shore+=1
			var depth=0.14 if shore>0 else 0.
			var body=Color(depth,channels[c.id],1. if c.kind=="ford" else 0.)
			var edges=[]
			for i in 6:
				var rim=Color(0.,channels[c.id],0.)
				var offshore=false
				for j in [i,(i+5)%6]:
					var k=_across(c,j)
					if k<0:
						offshore=true
						continue
					if _map.cells[k].kind not in WET: rim.r=1.
					rim.g+=channels[k]
				rim.g=0. if offshore else rim.g/3.
				edges.append(rim)
			for i in 6:
				var down=Vector3.UP*TIDE
				var j=(i+1)%6
				# Split along the edge midpoint so a river joining another
				# river never shows an artificial diagonal strip of foam.
				var k=_across(c,i)
				var mid=poly[i].lerp(poly[j],.5)
				var tint=edges[i].lerp(edges[j],.5)
				if k<0: tint.g=0.
				if k<0 or _map.cells[k].kind in WET: tint.r=0.
				water.gradient(p+down,poly[i]+down,mid+down,body,edges[i],tint)
				water.gradient(p+down,mid+down,poly[j]+down,body,tint,edges[j])
			if c.kind=="ford": _stones(c,_xz(p))
			continue
		for i in 6:
			var k=_across(c,i)
			if k>=0 and _map.cells[k].kind not in WET: continue
			var a=poly[i]
			var b=poly[(i+1)%6]
			var u=(a-p)*.086
			var v=(b-p)*.086
			# Uneven shelves meet exactly at shared endpoints. Vary the
			# width below the rim, keeping the dry ground watertight.
			var ledge=Vector3.DOWN*1.35
			var tide=Vector3.UP*(TIDE+.19)
			var x=a
			var s=a+u+tide
			for j in 6:
				var phase=c.id*7.19+i*2.32+j*2.66
				var f=1. if j==5 else (j+1.+.28*sin(phase))/6.
				var y=a.lerp(b,f)
				var width=1. if j==5 else 1.08+.59*cos(phase*3.3)
				var t=y+u.lerp(v,f)*width+tide
				var wall=CLIFF[(c.id+i+j)%3].darkened(.17+.17*scenery.r())
				var rise=2.6+scenery.r()*3.4
				var rock=s.lerp(t,.5)
				var size=1.25+scenery.r()*2.
				var tilt=scenery.r()*TAU
				if sin(phase)>.05:
					_outcrop(scenery,_xz(rock),TIDE-.74,size,rise,tilt,wall)
				if j%3==0:
					var tip=_xz(x.lerp(p,.12))
					_outcrop(scenery,tip,-.38,.84+size*.32,.84+scenery.r()*1.54,tilt,Color("828344"))
				scenery.b.quad(x+ledge,y+ledge,y,x,Color("91764e"))
				scenery.b.quad(s,t,y+ledge,x+ledge,wall)
				scenery.b.quad(s,s+tide*.4,t+tide*.4,t,wall.darkened(.21))
				water.quad(s,s+u*.44,t+v*.44,t,Color(.963,1.,0.))
				x=y
				s=t
		match c.kind:
			"mountain":
				var relief=_relief(_xz(p))
				# At 42 degrees a tall summit can hide a mounted party on
				# the far edge of the ridge. Only lower the exposed crests.
				for id in HexGrid.neighbors(_map,c.id):
					var rear=_map.cells[id]
					if rear.r<c.r and rear.cost>0:
						relief=minf(relief,.58)
						break
				scenery.peak(_xz(p),23.,(29.+scenery.r()*10.)*relief,scenery.r()<.36)
				for j in 5:
					var k=_xz(p)+scenery.dir(j*1.257+.65)*(14.+scenery.r()*4.)
					scenery.peak(k,7.+scenery.r()*6.,(11.+scenery.r()*11.)*relief,false)
					_sapling(scenery,k+Vector2(1.,5.),9.,Color("315643"),scenery.oak)
			"volcano": Volcano.new().emit_crater(scenery,c.id,_xz(p),_map.map_seed)
	_layer(water,_sea,"SeaAndChannels").cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_layer(scenery.b,_land,"CliffsAndPeaks")
	scenery.finish_effects()

# Slanted, broken faces instead of capped cylinders.
func _outcrop(art,at:Vector2,base:float,width:float,height:float,angle:float,color:Color):
	var apex=art.to3(at+art.dir(angle)*width*.36,base+height)
	var low=[]
	var high=[]
	for j in 5:
		var axis=art.dir(angle+TAU*j/5.)*width
		low.append(art.to3(at+axis,base))
		high.append(art.to3(at+axis*(.52+.24*cos(angle+3.*j)),base+height*(.63+.23*sin(angle+4.*j))))
	for j in 5:
		var k=(j+1)%5
		art.b.quad(low[j],low[k],high[k],high[j],color)
		art.b.triangle(high[j],high[k],apex,color.lightened(.055))

func _axis(c)->Vector2:
	return Vector2.RIGHT if c.get("axis",0)==0 else Vector2(.5,.8660254)

func _stones(c,p:Vector2):
	var u=_axis(c)
	for j in range(-4,5):
		var q=p+u*4.8*j+u.orthogonal()*(1.7 if j%2 else -1.7)
		scenery.b.cone(q,-6.2,4.8,3.4,6.4,Color("c4bfa6") if j%2 else Color("eee4c5"),6)
		scenery.b.cone(q+u.orthogonal()*(5. if j%2==0 else -5.),-6.3,3.4,2.63,5.1+1.6*scenery.r(),Color("dcd9bc"),5)

# Calculate control from actual seats. Diplomacy and shared native species
# have no effect on sovereignty. Existing offscreen regions keep their meshes.
func sync_cities(w):
	super.sync_cities(w)
	var dirty=false
	for idx in _groups.size():
		var first=idx*3
		var owner=int(w.cities[first].owner)
		if w.cities[first+1].owner!=owner or w.cities[first+2].owner!=owner: owner=-1
		if _owners[idx]==owner: continue
		dirty=true
		_owners[idx]=owner
		var code=w.cfg.codes[owner] if owner>=0 else _map.nodes[first].race
		var kind="HOUE".find(code)
		var old=_regions[idx]
		if old==null and idx==w.unified and owner>=0:
			old=_paint_region(idx,"HOUE".find(_map.nodes[first].race),false)
		var region=_paint_region(idx,kind,owner>=0)
		_regions[idx]=region
		if old==null: continue
		for wave in _waves.duplicate():
			if wave.idx==idx: _finish_wave(wave)
		old.detail(false,false)
		if owner<0:
			_remove_region(old)
			continue
		var reach=0.
		for c in _groups[idx]:
			var p=_xz(center(c.id))
			var d=INF
			for j in 3: d=minf(d,p.distance_to(_points[first+j]))
			reach=maxf(reach,d)
		for b in [old,region]:
			var mat=b.prop_layer.material_override
			mat.set_shader_parameter("previous",b==old)
			mat.set_shader_parameter("front",0.)
		old.prop_layer.show()
		_waves.append({idx=idx,old=old,region=region,radius=reach+RADIUS+4.,elapsed=0.})
	if dirty: _boundaries(w)
	_stationed(w)
	set_process(not _waves.is_empty())

func _stationed(w):
	var groups=[]
	for idx in _regions.size(): groups.append(PackedVector2Array())
	var taken={}
	for party in w.parties:
		if not party.out and party.king<0: taken[party.king_hex]=true
	for army in w.hex.armies: taken[army.cell]=true
	for id in taken:
		var c=_map.cells[id]
		if c.kind not in ["plain","farm","forest","hill"]: continue
		groups[c.district].append(_xz(center(id)))
	for idx in _regions.size():
		var mat=_regions[idx].prop_layer.material_override
		mat.set_shader_parameter("traveller",Vector2(-9999.,-9999.))
		mat.set_shader_parameter("column_count",mini(24,groups[idx].size()))
		groups[idx].resize(24)
		mat.set_shader_parameter("columns",groups[idx])

func follow_unit(pos:Vector3,rear:Vector3,time:float):
	var tail=_xz(rear)
	var point=Vector3(tail.x,tail.y,time)
	# Never drag a wake across the board on a skip or a new route.
	if not _wake.is_empty() and (time-_wake[-1].z>.22 or tail.distance_to(Vector2(_wake[-1].x,_wake[-1].y))>PITCH*.8):
		_wake.clear()
	if _wake.size()<2 or time-_wake[-2].z>=.09:
		_wake.append(point)
		if _wake.size()>WAKE_SIZE: _wake.remove_at(0)
	else: _wake[-1]=point
	for region in _regions:
		var mat=region.prop_layer.material_override
		mat.set_shader_parameter("traveller",_xz(pos))
		mat.set_shader_parameter("trail",_xz(rear-pos))

func wind(time:float):
	while not _wake.is_empty() and time-_wake[0].z>SETTLE:
		_wake.remove_at(0)
	var samples=_wake.duplicate()
	if not samples.is_empty(): samples.resize(WAKE_SIZE)
	for region in _regions: _breeze(region,samples,time)
	for wave in _waves: _breeze(wave.old,samples,time)

func _breeze(region,samples,time):
	var mat=region.prop_layer.material_override
	mat.set_shader_parameter("breeze_time",time)
	mat.set_shader_parameter("wind_strength",(1. if _near else .32) if _enabled else 0.)
	mat.set_shader_parameter("wake_count",_wake.size())
	if not _wake.is_empty(): mat.set_shader_parameter("wake",samples)

func still():
	super.still()
	_wake.clear()
	for region in _regions:
		var mat=region.prop_layer.material_override
		mat.set_shader_parameter("wake_count",0)
		mat.set_shader_parameter("wind_strength",0.)

func _remove_region(region):
	region.prop_layer.hide()
	region.prop_layer.queue_free()
	if region.glints: region.glints.queue_free()
	for entry in region.movers: entry[0].queue_free()

func _finish_wave(wave):
	wave.region.prop_layer.material_override.set_shader_parameter("front",-1.)
	_remove_region(wave.old)
	_waves.erase(wave)

func _process(delta:float):
	for wave in _waves.duplicate():
		wave.elapsed+=delta
		if wave.elapsed>=1.2:
			_finish_wave(wave)
			continue
		var d=wave.radius*wave.elapsed/1.2
		wave.old.prop_layer.material_override.set_shader_parameter("front",d)
		wave.region.prop_layer.material_override.set_shader_parameter("front",d)
	if _waves.is_empty(): set_process(false)
	var viewport=get_viewport()
	if viewport is SubViewport and viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED:
		viewport.render_target_update_mode=SubViewport.UPDATE_ONCE

func skip_transition():
	for wave in _waves.duplicate(): _finish_wave(wave)
	set_process(false)

func set_detail(enabled:bool,near_view:bool=true):
	super.set_detail(enabled,near_view)
	_enabled=enabled
	_near=near_view
	for region in _regions:
		region.detail(enabled,near_view)
		# The baked ground is required even with cosmetic animation off.
		region.prop_layer.show()

func idle(time:float,frame:Rect2=Rect2()):
	if not frame.has_area(): frame=Rect2(origin-extent*.5,extent).grow(60.)
	super.idle(time,frame)
	for region in _regions: region.animate(time,frame)

func _paint_region(idx:int,kind:int,ruled:bool):
	var art=Scenery.new()
	art.T=self
	art.b.windy=true
	var herbs=RandomNumberGenerator.new()
	var mat=ShaderMaterial.new()
	mat.shader=Soil
	mat.set_shader_parameter("city_a",_points[3*idx])
	mat.set_shader_parameter("city_b",_points[3*idx+1])
	mat.set_shader_parameter("city_c",_points[3*idx+2])
	var grass=REALM[kind] if ruled else NATURAL[kind]
	for c in _groups[idx]:
		art.R.seed=int(_map.map_seed)*100003+int(c.id)*9437+871
		var p=center(c.id)
		var pos=_xz(p)
		if c.kind=="bridge":
			_crossing(art,c,pos,kind,ruled)
			continue
		if c.kind in WET: continue
		var poly=_rims[c.id]
		var ground=grass.darkened(.038*art.r())
		match c.kind:
			"forest": ground=ground.darkened(.1)
			"hill": ground=ground.lerp(Color("b9a573"),.32)
			"mountain": ground=Color("737557")
			"volcano": ground=Color("5d4340")
			"city": ground=ground.lerp(Color("ceb67c"),.09)
		# Bake contact shade into the ground fan, including neighbouring
		# trees and cliff faces, with no sprites over the map.
		var edge=[]
		var shade=_shade_factor(c.kind)
		for j in 6:
			var sum=shade
			for k in [_across(c,j),_across(c,(j+5)%6)]:
				if k>=0: sum+=_shade_factor(_map.cells[k].kind)
			edge.append(grass.darkened(sum*.23))
		for j in 6:
			var k=(j+1)%6
			var a=poly[j]
			var b=poly[k]
			var ia=a.lerp(p,.38)
			var ib=b.lerp(p,.38)
			var ta=edge[j].lerp(ground,.42).darkened(shade*.28)
			var tb=edge[k].lerp(ground,.42).darkened(shade*.28)
			art.b.gradient(p,ia,ib,ground.darkened(shade*.57),ta,tb)
			art.b.gradient(ia,a,b,ta,edge[j],edge[k])
			art.b.gradient(ib,ia,b,tb,ta,edge[k])
		if c.kind in ["plain","hill","farm"]: _fringe(art,c,pos,kind)
		match c.kind:
			"forest": _woods(art,c,pos,kind,ruled)
			"hill": _hills(art,c,pos,ground)
			"plain": _clearing(art,c,pos,kind,ruled)
			"farm": _cropland(art,c,pos,kind,ruled)
			"city":
				_foundations(art,pos,ground)
		if c.kind in ["plain","forest","farm","hill"]:
			herbs.seed=int(_map.map_seed)*6803+int(c.id)*277
			_grasses(art.b,herbs,c,pos,kind)
	art.prop_layer=_layer(art.b,mat,"District%d"%idx)
	art.prop_layer.material_override=mat
	art.finish_effects()
	art.detail(_enabled,_near)
	art.prop_layer.show()
	return art

func _shade_factor(kind:String)->float:
	match kind:
		"forest","mountain","volcano": return .84
		"city": return .71
		"hill": return .45
		"river","sea": return .38
	return 0.

func _foundations(art,p,tone):
	# A broken stone apron fades into the meadow instead of a circular plinth.
	var inner=Color("786146")
	var ring=PackedVector3Array()
	for i in 20:
		var q=p+art.dir(i*PI*.1)*(19.+art.r()*3.5)
		ring.append(art.to3(q,.06))
		if q.y>p.y and absf(q.x-p.x)<7.: continue
		art.b.cone(q,-.16,.84+art.r()*1.5,.56,1.+1.4*art.r(),art.pick(ROCKS),5)
	for i in 20:
		art.b.gradient(art.to3(p,.14),ring[i],ring[(i+1)%20],inner,tone.darkened(.26),tone.darkened(.12))

func _boundaries(w):
	if _border:
		_border.hide()
		_border.queue_free()
	var lines=Batch.new()
	for c in _map.cells:
		if c.kind in WET: continue
		var p=center(c.id)
		var poly=_rims[c.id]
		var owner=_owners[c.district]
		var color=LIVERY["HOUE".find(w.cfg.codes[owner])] if owner>=0 else Color("e3d5a4")
		for i in 6:
			var k=_across(c,i)
			if k<0: continue
			var neighbor=_map.cells[k]
			if c.district==neighbor.district: continue
			if owner>=0 and owner==_owners[neighbor.district]: continue
			if owner<0 and _owners[neighbor.district]<0 and k<c.id and neighbor.kind not in WET: continue
			var a=poly[i]+Vector3.UP*.46
			var b=poly[(i+1)%6]+Vector3.UP*.46
			var inward=(p-poly[i].lerp(poly[(i+1)%6],.5)).normalized()
			if owner>=0:
				lines.quad(a+inward*1.66,a,b,b+inward*1.66,Color("443f39"))
				lines.quad(a+inward*1.34+Vector3.UP*.16,a+inward*.2+Vector3.UP*.16,
					b+inward*.2+Vector3.UP*.16,b+inward*1.34+Vector3.UP*.16,color)
			else:
				for j in 3:
					var from=a.lerp(b,(j+.15)/3.)
					var to=a.lerp(b,(j+.85)/3.)
					lines.quad(from+inward,from,to,to+inward,color)
	_border=_layer(lines,_land,"DistrictBorders")
	_border.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _crossing(art,c,p:Vector2,kind:int,ruled:bool):
	var u=_axis(c)
	var deck=PackedVector2Array()
	for j in range(-6,7):
		var q=p+u*4.*j
		deck.append(q)
	art.crossing(deck,kind if ruled else 0)

func _free(c,p:Vector2)->bool:
	return not _reserved.has(c.id) or p.distance_to(_reserved[c.id])>15.

func _cropland(art,c,p:Vector2,kind:int,ruled:bool):
	var a=-.64+1.28*art.r()
	var u=Vector2.from_angle(a)
	var v=-u.orthogonal()
	for i in 3:
		var q=p+u*[-8.,9.,-3.][i]+v*[-3.5,-3.5,8.5][i]
		if _free(c,q):
			var curve=sin(c.id*4.65+i*1.27)
			art.farm(q,[14.,13.,16.][i],[12.,11.,6.][i],a+.13*curve,i%2,curve)
	var mill=p-u*5.-v*13.
	var barn=p+u*11.+v*9.
	if _free(c,mill) and art.r()<.43:
		if kind==0: art.mill(mill,1.02)
		elif kind==1: art.yurt(mill,.73)
		else: art.house(mill,.71,a,LIVERY[kind].darkened(.51))
	if _free(c,barn) and (ruled or art.r()<.35):
		art.house(barn,.72,a,LIVERY[kind].darkened(.48))
		if ruled: art.flag(barn-u*5.,0.,LIVERY[kind],.65)

func _hills(art,c,p:Vector2,tone:Color):
	var angle=art.r()*TAU
	var stone=Color("82654a").lerp(tone,.35)
	var grass=tone.lerp(Color("afc746"),.38)
	for i in 3:
		var q=p+art.dir(i*TAU/3.+angle)*[5.,11.,13.][i]
		if not _free(c,q): continue
		var h=[8.7,5.4,3.6][i]+art.r()*3.
		var radius=[15.5,11.,9.][i]
		var bottom=PackedVector3Array()
		var lip=PackedVector3Array()
		var top=PackedVector3Array()
		var drift=art.dir(angle+.9*i)*radius*.21
		var summit=art.to3(q+drift,h)
		for j in 10:
			var phase=j*TAU/10.
			var reach=Vector2(cos(phase),.76*sin(phase)).rotated(angle+i*.7)
			var v=reach*radius*(.9+.23*art.r())
			var brim=h*(.16+.23*art.r())
			bottom.append(art.to3(q+v,-.3))
			lip.append(art.to3(q+v*.76+drift*.30,brim))
			top.append(art.to3(q+v*(.26+.19*art.r())+drift*.78,h*(.64+.21*art.r())))
		for j in 10:
			var k=(j+1)%10
			var rock=stone.darkened(art.r()*.23)
			var turf=grass.lightened(art.r()*.09)
			var foot=tone.lerp(rock,.86 if lip[j].y>h*.31 else .1)
			art.b.triangle(bottom[j],bottom[k],lip[j],foot)
			art.b.triangle(lip[j],bottom[k],lip[k],foot.lightened(.06))
			art.b.gradient(lip[j],lip[k],top[k],tone,tone,turf)
			art.b.gradient(top[k],top[j],lip[j],turf,turf,tone)
			art.b.triangle(top[j],top[k],summit,turf)
			if j%3==0:
				var ledge=_xz(bottom[j])
				_outcrop(art,ledge,-.4,1.2+art.r()*2.2,h*.32,angle+j,art.pick(ROCKS))
		# Root each sapling on the triangle under it, even on the steep side.
		for j in (5 if i==0 else 2):
			var index=(3*j+i)%10
			var ground=summit.lerp(top[index].lerp(top[(index+1)%10],.38),.22+art.r()*.74)
			var bush=_xz(ground)
			var first=art.b.vertices.size()
			var width=.8+art.r()*.72
			var height=2.7+art.r()*2.7
			art.b.cone(bush,ground.y-.28,width,0.,height,Color("395329"),5)
			art.b.flex(first,bush,height,Flex.TREE,ground.y-.28)

func _sapling(art,p:Vector2,h:float,leaf:Color,bark:Color):
	var first=art.b.vertices.size()
	art.b.cone(p,-.3,.72,.48,h*.64,bark,5)
	art.b.cone(p,h*.22,h*.287,h*.18,h*.32,leaf.darkened(.19),6)
	art.b.cone(p,h*.46,h*.248,h*.125,h*.29,leaf,6,.32)
	art.b.cone(p,h*.654,h*.163,0.,h*.4,leaf.lightened(.075),6,.21)
	art.b.flex(first,p,h,Flex.TREE)

# The camera looks north. Preserve the skyline away from castle approaches.
func _relief(at:Vector2)->float:
	for city in _points:
		var d=at-city
		if d.y>=-12. and d.y<62. and absf(d.x)<42.: return .70
	return .90

func _woods(art,c,p:Vector2,kind:int,ruled:bool):
	var a=art.r()*TAU
	var leaf=[[Color("225641"),Color("416835"),Color("446830"),Color("226448")],
		[Color("85472e"),Color("be6528"),Color("ac812e"),Color("924021")],
		[Color("444054"),Color("5c526b"),Color("676176"),Color("575464")],
		[Color("154c45"),Color("135d47"),Color("38784c"),Color("277964")]][kind]
	for i in 18:
		var q=p+art.dir(a+i*2.4)*sqrt((i+.3)/18.)*21.
		if not _free(c,q): continue
		var h=(11.+art.r()*13.+maxf(0.,(12.-q.distance_to(p))*.22))*_relief(q)
		var col=art.pick(leaf)
		if ruled and kind in [1,2] and i%(4 if kind==1 else 2)==0: art.deadwood(q,h*.059)
		elif i%4==0:
			if kind==3 and ruled and art.r()<.13: col=Color("e08794")
			var first=art.b.vertices.size()
			art.b.cone(q,-.3,.83,.54,h*.69,art.umber,5)
			art.crown(q,h*.65,h*.37,h*.39,col)
			art.b.flex(first,q,h,Flex.TREE)
		else:
			_sapling(art,q,h,col,art.chalk if ruled and kind==0 else art.oak)
	if ruled and kind==2: art.fx(p,2.4,32.,12.,Color("acb8e7"),.18,"mist",.27)
	if ruled and kind==3: art.fx(p,6.,1.65,1.65,Color("f8e957"),1.12,"fly",.43)

func _fringe(art,c,p:Vector2,kind:int):
	# Scatter along shared edges to join patches of woods into a continuous
	# treeline, leaving the open centre of a passable cell readable.
	for i in 6:
		var k=_across(c,i)
		if k<0: continue
		var other=_map.cells[k]
		if other.kind not in ["forest","mountain","volcano","sea","river"]: continue
		var dir=Vector2.from_angle(i*PI/3.)
		var n=4 if other.kind=="forest" else 3
		for j in n:
			var q=p+dir*(13.+art.r()*7.)+dir.orthogonal()*((j+art.r())/n-.5)*20.
			if not _free(c,q): continue
			if other.kind=="mountain" and j==0:
				art.peak(q,6.+art.r()*4.,(9.+art.r()*7.)*.8)
			else:
				var foliage=WOOD[kind].lerp(Color("203932"),.18+art.r()*.34)
				_sapling(art,q,(7.+art.r()*10.)*.8,foliage,art.oak)

func _clearing(art,c,p:Vector2,kind:int,ruled:bool):
	var angle=art.r()*TAU
	var u=Vector2.from_angle(angle)
	var q=p+u*13.
	if not _free(c,q): return
	var choice=art.r()
	if choice<.26:
		match kind:
			0:
				if choice<.035: art.mill(q,.69)
				elif choice<.11: art.house(q,.68,angle,art.slate)
				else:
					for j in 3:
						_sapling(art,q+u*5.+u.orthogonal()*(j-1)*5.,8.,Color("91ab40"),art.chalk)
			1:
				if choice<.1: art.yurt(q,.57)
				elif choice<.18: art.war_post(q,.52)
				else: art.deadwood(q,.78)
			2:
				if choice<.11: art.crypt(q,.42)
				else:
					art.deadwood(q,.68)
					art.fx(q,3.,5.,7.,Color("51eedc"),.71,"fire")
					art.wisp(q,3.,10.,Color("6aebf7"))
			3:
				if choice<.13: art.worldtree(q,.38,choice<.029)
				else: art.tree(q,10.,Color("42ae75"))
		if ruled and choice<.075: art.flag(q+u.orthogonal()*6.,0.,LIVERY[kind],.72)
	elif choice<.38:
		for i in 3:
			art.b.cone(q+u.orthogonal()*2.*i,0.,1.8,.7,art.r()*2.2+.53,ROCKS[i],5)
	else:
		if choice<.68: _sapling(art,q,8.+art.r()*6.,WOOD[kind],art.umber)
	for i in 3:
		var patch=p+art.dir(angle+2.09*i)*(10.+art.r()*6.)
		if not _free(c,patch): continue
		var color=art.pick([Color("f8e578"),Color("fff0c6"),Color("f2a97f")])
		if kind==2: color=Color("b8afdf")
		elif kind==3: color=Color("fdd2dc") if i%2 else Color("c9ec72")
		for j in 5:
			var tuft=patch+art.dir(j*2.4)*(1.5+art.r()*3.)
			var first=art.b.vertices.size()
			var h=1.04+art.r()*1.63
			art.b.cone(tuft,-.12,.59,.035,h,Color("385222") if kind!=1 else Color("725029"),4)
			if j%2==0: art.b.box(tuft,h-.3,.78,.75,.74,color)
			art.b.flex(first,tuft,h,Flex.GRASS)

# Small fans of cut leaves. Independent seed keeps all landmarks in place.
func _grasses(batch,rng:RandomNumberGenerator,c,p:Vector2,kind:int):
	var shades=[Color("385328"),Color("844125"),Color("39384b"),Color("154631")]
	var tips=[Color("ccde64"),Color("ffc65c"),Color("ada5ca"),Color("88de77")]
	var phase=rng.randf()*TAU
	for i in (12 if c.kind=="plain" else 6):
		var root=p+Vector2.from_angle(phase+i*2.4)*rng.randf_range(3.,19.8)
		if not _free(c,root): continue
		var first=batch.vertices.size()
		var height=rng.randf_range(1.65,3.35)
		var light=tips[kind].darkened(rng.randf()*.26)
		for j in 4:
			var side=j-1.5
			var x=root.x+side*.43
			var z=root.y+rng.randf_range(-.42,.42)
			var foot=Vector3(x,-.045,z)
			var edge=Vector3(.36,0.,rng.randf_range(-.21,.21))
			var top=Vector3(x+side*rng.randf_range(.5,1.),height*(1.-.21*absf(side)),z-.41)
			batch.gradient(foot-edge,top,foot+edge,shades[kind],light,shades[kind])
		batch.flex(first,root,height,Flex.GRASS)
