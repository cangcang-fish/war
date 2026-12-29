extends "landscape.gd"
# The tile deck is coplanar. Roofs, cliffs, woods and props have volume, but
# they never supply picking coordinates, adjacency or a second movement graph.
const HexGrid=preload("../core/map/hex_grid.gd")
const Soil=preload("hex_soil.gdshader")
const PITCH=42.
const RADIUS=PITCH/1.7320508075688772
const TIDE=-5.8
const WET=["river","sea","bridge","ford"]
const NATURAL=[Color("568044"),Color("ab673d"),Color("696f69"),Color("4a844e")]
const REALM=[Color("9c9a3d"),Color("ab6136"),Color("766c86"),Color("379466")]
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
	_lighting()
	_sea.shader=preload("hex_water.gdshader")
	scenery=Scenery.new()
	scenery.T=self
	scenery.R.seed=int(_map.map_seed)*100003+2617
	_place_sites(w)
	_basin()
	sync_cities(w)
	set_detail(detail)

func _city(w,id:int,owner:int):
	var fort=super._city(w,id,owner)
	fort.footing=[0.,15.,16.25,17.5,18.75,20.][int(w.cities[id].level)]
	fort.limit=20.
	fort.scale=Vector3.ONE*fort.footing/1.17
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
			var q=p+(_xz(poly[j])-p)*1.43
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
		scenery.b.cone(spot,-6.4,12.,9.5,6.55,Color("ad9965"),8)
		_habitat(id,HABITATS[_map.sites[key].kind],spot,10.8)
	if _map.lair>=0:
		var p=_xz(center(_map.lair))
		scenery.nest(p,.54)
		scenery.b.cone(p,-7.,19.,14.,7.,Color("502633"),9)
		_habitat(-2,"N11",p,17.5)

func _basin():
	var water=Batch.new()
	var far=3600.
	water.quad(Vector3(-far,TIDE-1.,-far),Vector3(far,TIDE-1.,-far),
		Vector3(far,TIDE-1.,far),Vector3(-far,TIDE-1.,far),Color.BLACK)
	for c in _map.cells:
		var p=center(c.id)
		var poly=corners(c.id)
		if c.kind in WET:
			var shore=0
			for k in HexGrid.neighbors(_map,c.id):
				if _map.cells[k].kind not in WET: shore+=1
			var depth=0.14 if shore>0 else 0.
			var body=Color(depth,1. if c.kind!="sea" else .17,1. if c.kind=="ford" else 0.)
			var edges=[]
			for i in 6:
				var rim=Color.BLACK
				for j in [i,(i+5)%6]:
					var k=_across(c,j)
					if k<0: continue
					if _map.cells[k].kind not in WET: rim.r=1.
					if _map.cells[k].kind!="sea": rim.g=1.
				if c.kind!="sea": rim.g=1.
				edges.append(rim)
			for i in 6:
				var down=Vector3.UP*TIDE
				var j=(i+1)%6
				# Split along the edge midpoint so a river joining another
				# river never shows an artificial diagonal strip of foam.
				var k=_across(c,i)
				var mid=poly[i].lerp(poly[j],.5)
				var tint=edges[i].lerp(edges[j],.5)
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
			var u=(a-p)*.07
			var v=(b-p)*.07
			var ledge=Vector3.DOWN*1.35
			var tide=Vector3.UP*(TIDE+.19)
			for j in 6:
				var x=a.lerp(b,j/6.)
				var y=a.lerp(b,(j+1)/6.)
				var s=x+u.lerp(v,j/6.)*(1.+.28*cos(j*3.))+tide
				var t=y+u.lerp(v,(j+1)/6.)*(1.+.28*cos((j+1)*3.))+tide
				var wall=CLIFF[(c.id+i+j)%3].darkened(.22)
				scenery.b.quad(x+ledge,y+ledge,y,x,Color("91764e"))
				scenery.b.quad(s,t,y+ledge,x+ledge,wall)
				scenery.b.quad(s+tide*.4,t+tide*.4,t,s,wall.darkened(.21))
				water.quad(s,s+u*.44,t+v*.44,t,Color(.963,1.,0.))
		match c.kind:
			"mountain":
				scenery.peak(_xz(p),21.,21.+scenery.r()*11.,scenery.r()<.28)
				for j in 3:
					var k=_xz(p)+scenery.dir(j*2.09+.65)*15.
					scenery.peak(k,8.+scenery.r()*4.,10.+scenery.r()*7.,false)
					_sapling(scenery,k+Vector2(1.,5.),8.,Color("315643"),scenery.oak)
			"volcano": _volcano(_xz(p))
	_layer(water,_sea,"SeaAndChannels").cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_layer(scenery.b,_land,"CliffsAndPeaks")
	scenery.finish_effects()

func _axis(c)->Vector2:
	return Vector2.RIGHT if c.get("axis",0)==0 else Vector2(.5,.8660254)

func _stones(c,p:Vector2):
	var u=_axis(c)
	for j in range(-4,5):
		var q=p+u*4.8*j+u.orthogonal()*(1.7 if j%2 else -1.7)
		scenery.b.cone(q,-6.2,4.8,3.4,6.4,Color("c4bfa6") if j%2 else Color("eee4c5"),6)
		scenery.b.cone(q+u.orthogonal()*(5. if j%2==0 else -5.),-6.3,3.4,2.63,5.1+1.6*scenery.r(),Color("dcd9bc"),5)

func _volcano(p:Vector2):
	scenery.b.cone(p,-.6,23.,9.3,20.,Color("382434"),10)
	scenery.b.cone(p,18.,10.,7.2,2.2,Color("9a2c25"),10)
	scenery.b.cone(p,20.,7.4,6.7,.5,Color("ff9020"),10)
	scenery.b.cone(p,20.4,5.8,5.4,.5,Color("ffe732"),10)
	for i in 8:
		var u=Vector2.from_angle(i*TAU/8.)
		var last=scenery.to3(p+u*6.7,20.4)
		for j in 5:
			var s=scenery.to3(p+u*(10.+3.29*j)+u.orthogonal()*(scenery.r()-.5)*2.4,19.3-j*4.7)
			scenery.beam(last,s,1.48,Color("9e2513"))
			scenery.beam(last+Vector3.UP*.44,s+Vector3.UP*.44,.67,Color("f45b12"))
			last=s
		var rock=p+u*8.5
		scenery.b.cone(rock,18.36,2.4,1.35,3.4,Color("5c3033"),5)
		scenery.fx(rock,21.,1.3,1.45,Color("ffbd59"),1.3,"ember",.61)
	scenery.wisp(p,21.,26.,Color("ff8938"))
	scenery.fx(p,20.,12.,11.,Color("ff6320"),.84,"fire")
	scenery.fx(p,25.,17.,21.,Color("6f5555"),.42,"smoke",.23)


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

func follow_unit(pos:Vector3):
	for region in _regions:
		region.prop_layer.material_override.set_shader_parameter("traveller",_xz(pos))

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
		var poly=corners(c.id)
		var ground=grass.darkened(.082*art.r())
		match c.kind:
			"forest": ground=ground.darkened(.18)
			"hill": ground=ground.lerp(Color("b9a573"),.32)
			"mountain": ground=Color("737557")
			"volcano": ground=Color("5d4340")
			"city": ground=ground.lerp(Color("ceb67c"),.23)
		for j in 6:
			var a=poly[j]
			var b=poly[(j+1)%6]
			var x=a.lerp(p,.019)
			var y=b.lerp(p,.019)
			var tone=ground.lightened(.032*art.r())
			art.b.gradient(p,x,y,ground,tone,tone)
			art.b.quad(x,a,b,y,ground.lightened(.044))
		match c.kind:
			"forest": _woods(art,c,pos,kind,ruled)
			"hill": _hills(art,c,pos,ground)
			"plain": _clearing(art,c,pos,kind,ruled)
			"farm": _cropland(art,c,pos,kind,ruled)
			"city":
				art.b.cone(pos,-.25,19.4,18.6,.39,Color("bba36a"),12)
				art.b.cone(pos,.11,17.8,17.2,.13,Color("917746"),12)
	art.prop_layer=_layer(art.b,mat,"District%d"%idx)
	art.prop_layer.material_override=mat
	art.finish_effects()
	art.detail(_enabled,_near)
	art.prop_layer.show()
	return art

func _boundaries(w):
	if _border:
		_border.hide()
		_border.queue_free()
	var lines=Batch.new()
	for c in _map.cells:
		if c.kind in WET: continue
		var p=center(c.id)
		var poly=corners(c.id)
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
		if ruled: continue
		var angle=u.angle()
		art.b.box(q,-1.,3.94,12.,1.4,Color("a97543") if j%2 else Color("b78c54"),angle)
		if j%3: continue
		for d in [-1,1]:
			var post=q+u.orthogonal()*d*5.65
			art.b.cone(post,-7.,1.18,.86,11.,Color("61402a"),6)
			art.b.cone(post,3.8,1.14,.98,.52,Color("ccac70"),6)
			if j>-6:
				art.beam(art.to3(post-u*12.,2.73),art.to3(post,2.73),.65,Color("835230"))
	if ruled: art.crossing(deck,kind)

func _free(c,p:Vector2)->bool:
	return not _reserved.has(c.id) or p.distance_to(_reserved[c.id])>15.

func _cropland(art,c,p:Vector2,kind:int,ruled:bool):
	var a=.14+.19*art.r()
	var u=Vector2.from_angle(a)
	var v=-u.orthogonal()
	for i in 3:
		var q=p+u*[-8.,9.,-3.][i]+v*[-3.5,-3.5,8.5][i]
		if _free(c,q): art.farm(q,[14.,13.,16.][i],[12.,11.,6.][i],a,i%2)
	var mill=p-u*5.-v*13.
	var barn=p+u*11.+v*9.
	if _free(c,mill) and art.r()<.44:
		if kind==0: art.mill(mill,.73)
		elif kind==1: art.yurt(mill,.73)
		else: art.house(mill,.71,a,LIVERY[kind].darkened(.51))
	if _free(c,barn):
		art.house(barn,.72,a,LIVERY[kind].darkened(.48))
		if ruled: art.flag(barn-u*5.,0.,LIVERY[kind],.65)

func _hills(art,c,p:Vector2,tone:Color):
	var angle=-PI*.5+art.r()*TAU
	for i in 3:
		var q=p+art.dir(i*TAU/3.+angle)*[6.,10.,11.][i]
		if not _free(c,q): continue
		var h=[8.,5.6,4.][i]+art.r()*3.
		var radius=[15.,10.,9.][i]
		var stone=Color("80613b").lerp(tone,.21)
		var grass=tone.lerp(Color("95ae42"),.62 if i==0 else .4)
		art.b.cone(q,-.5,radius,radius*.78,h*.68+.5,stone,8,angle)
		art.b.cone(q,h*.68-.06,radius*.806,radius*.54,h*.32,grass,8,angle)
		for j in 7:
			var bush=q+art.dir(j*2.4)*(.1+art.r()*.34)*radius
			art.b.cone(bush,h-.1,.56+art.r()*.55,0.,.95+art.r()*1.56,Color("405923"),4)
		var rock=q+art.dir(angle)*radius*.94
		art.b.cone(rock,-.3,3.25,1.4,3.2,ROCKS[i],5)

func _sapling(art,p:Vector2,h:float,leaf:Color,bark:Color):
	art.b.cone(p,-.3,.72,.48,h*.64,bark,5)
	art.b.cone(p,h*.28,h*.32,h*.08,h*.47,leaf.darkened(.13),6)
	art.b.cone(p,h*.51,h*.25,0.,h*.51,leaf,6,.32)

func _woods(art,c,p:Vector2,kind:int,ruled:bool):
	var a=art.r()*TAU
	var leaf=[[Color("174638"),Color("315a31"),Color("446830"),Color("17573b")],
		[Color("85472e"),Color("be6528"),Color("ac812e"),Color("924021")],
		[Color("444054"),Color("5c526b"),Color("676176"),Color("575464")],
		[Color("154c45"),Color("135d47"),Color("38784c"),Color("277964")]][kind]
	for i in 12:
		var q=p+art.dir(a+i*TAU/9.)*(13.+art.r()*4.)
		if i>=9: q=p+art.dir(a+i*TAU/3.)*6.8
		if not _free(c,q): continue
		var h=10.+art.r()*12.
		var col=art.pick(leaf)
		if ruled and kind in [1,2] and i%(4 if kind==1 else 2)==0: art.deadwood(q,h*.059)
		elif i%3==0:
			if kind==3 and ruled and art.r()<.13: col=Color("e08794")
			art.b.cone(q,-.3,.83,.54,h*.69,art.umber,5)
			art.crown(q,h*.65,h*.37,h*.39,col)
		else:
			_sapling(art,q,h,col,art.chalk if ruled and kind==0 else art.oak)
	if ruled and kind==2: art.fx(p,2.4,32.,12.,Color("acb8e7"),.18,"mist",.27)
	if ruled and kind==3: art.fx(p,6.,1.65,1.65,Color("f8e957"),1.12,"fly",.43)

func _clearing(art,c,p:Vector2,kind:int,ruled:bool):
	var angle=art.r()*TAU
	var u=Vector2.from_angle(angle)
	var q=p+u*13.
	if not _free(c,q): return
	var choice=art.r()
	if choice<.23 and (ruled or kind==1):
		match kind:
			0:
				if choice<.06: art.mill(q,.57)
				elif choice<.12: art.house(q,.62,angle,art.slate)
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
		if choice<.51: _sapling(art,q,7.+art.r()*5.,WOOD[kind],art.umber)
	for i in 3:
		var patch=p+art.dir(angle+2.09*i)*(10.+art.r()*6.)
		if not _free(c,patch): continue
		var color=art.pick([Color("f8e578"),Color("fff0c6"),Color("f2a97f")])
		if kind==2: color=Color("b8afdf")
		elif kind==3: color=Color("fdd2dc") if i%2 else Color("c9ec72")
		for j in 5:
			var tuft=patch+art.dir(j*2.4)*(1.5+art.r()*3.)
			var h=.61+art.r()*1.48
			art.b.cone(tuft,-.12,.59,.035,h,Color("385222") if kind!=1 else Color("725029"),4)
			if j%2==0: art.b.box(tuft,h-.3,.78,.75,.74,color)
