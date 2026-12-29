extends Node3D
# The atlas overrides XZ coordinates for display only. Terrain construction never touches
# the simulation RNG. Only the changed fort meshes are replaced on rebinding.
const Atlas=preload("campaign_atlas.gd")
const Batch=preload("landscape_mesh.gd")
const Landmark=preload("landmark.gd")
const STEP=6
# Leave room for headlands behind the first and last rows of castles. These
# margins change the silhouette only, never a node or camera coordinate.
const GRID=209
const OFFSET=124
const SEA=-12.0
const GRASS=[Color("80af46"),Color("c79a47"),Color("9195aa"),Color("5ea16c")]
const ATLAS_GRASS=[Color("8cab54"),Color("b06b3e"),Color("706782"),Color("459064")]
const ROCKS=[Color("767767"),Color("8e8f78"),Color("7e8474")]
const CLIFF=[Color("856850"),Color("91755c"),Color("705850")]
const PATH=[Color("ebc981"),Color("dfb877"),Color("e2bf7b")]
const NEEDLES=[
	[Color("154338"),Color("23633c"),Color("3d874d")],
	[Color("12363a"),Color("174e4c"),Color("216f53")],
	[Color("1b4930"),Color("347332"),Color("66a437")],
	[Color("604820"),Color("a98321"),Color("e1b331")],
	[Color("8a311c"),Color("c3481f"),Color("ec7130")],
	[Color("aa501d"),Color("d77b21"),Color("f2ad27")],
	[Color("312f4a"),Color("474163"),Color("71668f")],
	[Color("133f36"),Color("21694d"),Color("3a8867")]
]
const FLOWERS=[Color("f2d95e"),Color("e1b744"),Color("c7dd55"),Color("669438"),Color("95c656")]
const Scenery=preload("scenery48.gd")
var scenery
var _culture=[]
var _grass=[]
var _ground_material=ShaderMaterial.new()
var _districts=PackedVector4Array()
var detailed=true
var _rng=RandomNumberGenerator.new()
var _noise=FastNoiseLite.new()
var _land=ShaderMaterial.new()
var _sea=ShaderMaterial.new()
var _sectors=1
var atlas
var layout_id=""
var _points=PackedVector2Array()
var bridges={}
var road_lines={}
var _forts=[]
var habitats={}
var previous
var changing=-1
var _decoration:MeshInstance3D
var _canopy:MeshInstance3D
var _clearance=PackedFloat32Array()
var _under_bridge=PackedByteArray()
var _heights=PackedFloat32Array()

func point(id:int)->Vector3:
	return Vector3(_points[id].x,0,_points[id].y)

func top(id:int)->Vector3:
	var fort=_forts[id]
	return fort.transform*Vector3(0,fort.height,-.08)

func radius(id:int)->float:
	return _forts[id].scale.x*1.17

func set_detail(enabled:bool,near_view:bool=true):
	detailed=enabled and near_view
	if scenery: scenery.detail(enabled,near_view)
	if is_instance_valid(_decoration): _decoration.visible=detailed
	if is_instance_valid(_canopy): _canopy.visible=enabled

func build(w,detail:bool=true):
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_points.clear()
	bridges.clear()
	road_lines.clear()
	_forts.clear()
	habitats.clear()
	scenery=null
	_culture.clear()
	_grass.clear()
	changing=-1
	previous=null
	var snapshot=w.map_snapshot
	layout_id=w.layout_id
	atlas=null
	if not layout_id.is_empty():
		var chart=Atlas.new()
		if chart.read(w): atlas=chart
		else: push_warning("战役地形 %s 无法读取，保留旧版布局。"%layout_id)
	_sectors=w.parties.size() if snapshot.map_version>0 else 1
	if atlas:
		scenery=Scenery.new()
		scenery.T=self
		scenery.R.seed=int(snapshot.map_seed)*1000003+4873
		for i in _sectors:
			var kind=maxi(0,"HOUE".find(w.cfg.codes[i]))
			_culture.append(kind)
			_grass.append(ATLAS_GRASS[kind])
	_rng.seed=int(snapshot.map_seed)*1000003+8173
	_noise.seed=int(snapshot.map_seed)
	_noise.noise_type=FastNoiseLite.TYPE_PERLIN
	_noise.frequency=1.0
	_noise.fractal_type=FastNoiseLite.FRACTAL_NONE
	_lighting()
	_clearance.resize(GRID*GRID)
	_clearance.fill(1000.0)
	_under_bridge.resize(GRID*GRID)
	_under_bridge.fill(0)
	for node in snapshot.nodes:
		var p=atlas.cities[int(node.id)] if atlas else Vector2(node.x,node.y)
		_points.append(p)
		_protect(p,atlas.limits[int(node.id)] if atlas else 33.)
		_forts.append(null)
	if atlas: _index_districts()
	sync_cities(w)
	var land=Batch.new()
	var water=Batch.new()
	_roads(snapshot,land)
	_place_sites(w)
	_ground(land,water)
	_layer(land,_ground_material if atlas else _land,"Terrain")
	if w.has_lair():
		_crater(land)
		_layer(land,_land,"Caldera")
	if scenery: scenery.populate(w)
	_layer(water,_sea,"Ocean").cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var plants=Batch.new()
	var peaks=Batch.new()
	var canopy=Batch.new()
	_grow(plants,peaks,canopy)
	_canopy=_layer(canopy,_land,"Canopy") if atlas else null
	_layer(peaks,_land,"Peaks")
	_decoration=_layer(plants,_land,"Forest")
	set_detail(detail)
	_clearance.clear()
	_under_bridge.clear()
	_heights.clear()

func _layer(batch,material:Material,title:String)->MeshInstance3D:
	var instance=MeshInstance3D.new()
	instance.name=title
	instance.mesh=batch.commit(material)
	add_child(instance)
	return instance

func _castle_style(level:int)->int:
	return level

func _city(w,id:int,owner:int):
	var fort=Landmark.new()
	fort.build(w.cfg.codes[owner] if owner>=0 else "C",Landmark.allegiance(w,owner),true)
	# Campaign banners have their own material. Never mutate the shared GLB
	# or the presentation of the same castle on the kingdom selector.
	if fort.banner:
		for j in fort.banner.mesh.get_surface_count():
			var mat=fort.banner.get_surface_override_material(j)
			mat.shader=preload("map_banner.gdshader")
			mat.set_shader_parameter("pole",.26 if fort.code=="U" else 0.)
			mat.set_shader_parameter("colored",fort.banner.mesh.surface_get_material(j).resource_name=="Relation")
			mat.set_shader_parameter("dye",Landmark.FLAGS[fort.relation])
	fort.position=point(id)
	fort.rotation.y=-.23 if id%2 else .16
	var r=[0,24,27,29,31,33][int(w.cities[id].level)]
	var extent=atlas.limits[id]*r/33. if atlas else r*(1.22 if _sectors==2 else 1.0)
	fort.broad_walls(_castle_style(int(w.cities[id].level)),w.specialty(id))
	fort.footing=extent
	fort.limit=atlas.limits[id] if atlas else 39.
	fort.scale=Vector3.ONE*extent/1.17
	add_child(fort)
	return fort

# Immutable lookup of four nearby castles per 20-unit cell. Keep a single
# texture through conquests. Updating an owner only changes the uniform table.
func _index_districts():
	var cells=PackedByteArray()
	cells.resize(64*64*4)
	for cell in 64*64:
		var p=Vector2(cell%64,cell/64)*20.-Vector2(130.,130.)
		var distances=[INF,INF,INF,INF]
		for i in _points.size():
			var dist=p.distance_squared_to(_points[i])
			if dist>=distances[3]: continue
			var slot=3
			while slot>0 and dist<distances[slot-1]:
				distances[slot]=distances[slot-1]
				cells[cell*4+slot]=cells[cell*4+slot-1]
				slot-=1
			distances[slot]=dist
			cells[cell*4+slot]=i
	var image=Image.create_from_data(64,64,false,Image.FORMAT_RGBA8,cells)
	_ground_material.set_shader_parameter("nearby",ImageTexture.create_from_image(image))
	_ground_material.set_shader_parameter("capture",-1)
	_districts.resize(48)

func fit_forts(s:float):
	if atlas: _ground_material.set_shader_parameter("unit_px",s)
	var expansion=lerpf(1.25,1.58,smoothstep(.78,2.25,s))
	for fort in _forts:
		var span=minf(fort.limit,fort.footing*expansion)
		fort.scale=Vector3.ONE*span/1.17
	if changing>=0 and previous: previous.scale=_forts[changing].scale

func sync_cities(w):
	for i in _points.size():
		var c=w.cities[i]
		var fort=_forts[i]
		var code=w.cfg.codes[c.owner] if c.owner>=0 else "C"
		if fort and fort.code==code and fort.get_meta("level")==c.level:
			fort.paint(Landmark.allegiance(w,c.owner))
			continue
		if fort:
			if changing==i: end_transfer()
			fort.hide()
			fort.queue_free()
		_forts[i]=_city(w,i,c.owner)
		_forts[i].set_meta("level",c.level)
		if atlas:
			_districts[i]=Vector4(_points[i].x,_points[i].y,"HOUE".find(code),0.)
	if atlas: _ground_material.set_shader_parameter("districts",_districts)

func _place_sites(w):
	# Sample the same graded clearance field as the forest. No change to
	# snapshot coordinates, map edges or the campaign random stream.
	if w.has_lair():
		_habitat(-2,"N11",atlas.lair if atlas else Vector2(500,500),29. if atlas and _sectors==3 else 34.)
	if atlas:
		for id in atlas.sites:
			var p=atlas.sites[id]
			var extent=clampf(minf(_clearance[_index(p)]+3.,_shore(p)+1.),10.,15.)
			_habitat(id,w.site_at(id).units[0],p,extent)
		return
	for id in _points.size():
		var site=w.site_at(id)
		if site.is_empty(): continue
		var best=-INF
		var center=Vector2.ZERO
		var radius=23. if _sectors==2 else 19.
		for dist in [63.,73.,84.]:
			for j in 32:
				var dir=Vector2.from_angle(j*TAU/32)
				var p=_points[id]+dir*dist
				if _region(p)!=_region(_points[id]): continue
				var space=minf(_clearance[_index(p)],_shore(p)-4.)
				var score=minf(space,radius+5.)*4.-dist*.25-absf(dir.y)*17.
				# Reserve space for projected roofs, crowns and nameplates.
				for q in _points:
					var gap=((p-q)*Vector2(1,.60)).length()
					score-=maxf(0.,60.-gap)*3.
				for h in habitats.values():
					var gap=((p-Vector2(h.position.x,h.position.z))*Vector2(1,.6)).length()
					score-=maxf(0.,52.-gap)*3.
				if score>best:
					best=score
					center=p
		radius=clampf(_clearance[_index(center)]-1.,14.,radius)
		_habitat(id,site.units[0],center,radius)

func _habitat(id:int,code:String,p:Vector2,r:float):
	var node=Landmark.new()
	add_child(node)
	node.build(code,4)
	node.position=Vector3(p.x,0,p.y)
	node.scale=Vector3.ONE*r/1.17
	habitats[id]=node
	if id>=0: _protect(p,r+1.)

func begin_transfer(w,id:int,old_owner:int):
	end_transfer()
	changing=id
	if atlas:
		_ground_material.set_shader_parameter("capture",id)
		_ground_material.set_shader_parameter("former",_culture[old_owner] if old_owner>=0 else -1)
	previous=_city(w,id,old_owner)
	animate_transfer(0.)

func animate_transfer(t:float):
	var next=_forts[changing]
	if atlas: _ground_material.set_shader_parameter("advance",smoothstep(.27,1.16,t)*290.)
	previous.visible=t<.41
	next.visible=t>=.41
	if previous.visible:
		previous.pose(1.-smoothstep(.15,.41,t),1.-smoothstep(0.,.15,t))
	else:
		var k=smoothstep(.41,.84,t)
		match next.code:
			"H": k=smoothstep(0.,.9,k)
			"O": k+=.11*sin(PI*k)*sin(PI*2.*k)
			"E": k=sqrt(k)
			"U": k=1.-pow(1.-k,3.)
		next.pose(k,smoothstep(.96,1.28,t))

func end_transfer():
	if changing<0: return
	if atlas: _ground_material.set_shader_parameter("capture",-1)
	previous.hide()
	previous.queue_free()
	previous=null
	_forts[changing].show()
	_forts[changing].pose(1.,1.)
	changing=-1

func landmark(key:int):
	if key<0 or key>=_forts.size(): return habitats[key if key<0 else key-_forts.size()]
	return _forts[key]

func idle(time:float,frame:Rect2):
	var phase=time*TAU/7.92
	if scenery:
		scenery.animate(time,frame.grow(55.))
		_ground_material.set_shader_parameter("tm",time)
	_sea.set_shader_parameter("phase",phase)
	_sea.set_shader_parameter("strength",1.)
	for node in habitats.values():
		if frame.has_point(Vector2(node.position.x,node.position.z)): node.idle(time)
	for fort in _forts:
		if not frame.has_point(Vector2(fort.position.x,fort.position.z)): continue
		if fort.banner:
			var wind=phase*6.+fmod(fort.position.x*.031+fort.position.z*.017,TAU)
			for j in fort.banner.mesh.get_surface_count():
				fort.banner.get_surface_override_material(j).set_shader_parameter("wind",wind)
		else: fort.idle(phase/.46)

func still():
	_sea.set_shader_parameter("strength",0.)

func _lighting():
	_ground_material.shader=preload("map_soil.gdshader")
	# The prototype uses a warm, faceted key from the upper left and cooler
	# shadows. Keep the authored palette independent of the battle environment.
	if not _land.shader:
		_land.shader=Shader.new()
		_land.shader.code="""
shader_type spatial;
render_mode ambient_light_disabled, specular_disabled;
varying vec3 tint;
void vertex() {
	vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	float key = max(0.0, dot(n, normalize(vec3(-0.77, 1.0, -0.48))));
	tint = COLOR.rgb * (0.72 + 0.03 * n.y + 0.48 * key);
}
void fragment() {
	vec3 c = OUTPUT_IS_SRGB ? tint : pow(tint, vec3(2.2));
	vec3 shade = vec3(0.74, 0.80, 0.89);
	EMISSION = c * shade;
	ALBEDO = c * (1.0 - shade);
}
void light() {
	DIFFUSE_LIGHT += vec3(ATTENUATION);
}
"""
	_sea.shader=preload("map_water.gdshader")
	_sea.set_shader_parameter("charted",atlas!=null)
	_sea.set_shader_parameter("coast",atlas.texture if atlas else null)
	var sun=DirectionalLight3D.new()
	add_child(sun)
	sun.transform=Transform3D(Basis.looking_at(Vector3(.77,-1,.48)),Vector3.ZERO)
	sun.shadow_enabled=true
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance=2350
	sun.shadow_bias=.035
	sun.shadow_normal_bias=.5

func _pick(palette:Array)->Color:
	return palette[_rng.randi()%palette.size()]

func _sample(p:Vector2,length_scale:float)->float:
	return _noise.get_noise_2d(p.x/length_scale,p.y/length_scale)

func biome(p:Vector2)->int:
	var local=_region(p)
	return _culture[local] if atlas else local

func _region(p:Vector2)->int:
	if atlas: return atlas.region(p)
	if _sectors==1: return 0
	if _sectors>=3 and p.y>=500: return 2 if _sectors==3 or p.x>500 else 3
	return 0 if p.x<500 else 1

# Positive inland, negative offshore. Cross-region channels follow the saved
# region layout. In the three-player map the north fork ends at the lake.
func _shore(p:Vector2)->float:
	if atlas: return atlas.shore(p)
	var edge=minf(minf(p.x,1000-p.x)+22,minf(p.y,1000-p.y)+72)
	var d=edge+28*_sample(p,79)+9*_sample(p,22)
	if _sectors==1: return d
	if _sectors!=3 or p.y<500:
		d=minf(d,absf(p.x-500+13*sin(p.y*.029)+7*_sample(p,53))-15)
	if _sectors>=3:
		d=minf(d,absf(p.y-500+12*sin(p.x*.025)+8*_sample(p,51))-16)
		d=minf(d,p.distance_to(Vector2(500,500))-77)
	return d+3*_sample(p,13)

# Grade the roadbed and city foundations before tessellating. The same
# clearance field keeps trees and mountain silhouettes off the playable paths.
func _protect(p:Vector2,r:float):
	var center=(p+Vector2.ONE*OFFSET)/STEP
	var span=ceili((r+44)/STEP)
	for j in range(maxi(0,floori(center.y)-span),mini(GRID,ceili(center.y)+span+1)):
		for i in range(maxi(0,floori(center.x)-span),mini(GRID,ceili(center.x)+span+1)):
			var k=j*GRID+i
			_clearance[k]=minf(_clearance[k],center.distance_to(Vector2(i,j))*STEP-r)

func _index(p:Vector2)->int:
	var q=(p+Vector2.ONE*OFFSET)/STEP
	return clampi(roundi(q.x),0,GRID-1)+clampi(roundi(q.y),0,GRID-1)*GRID

func _roads(snapshot,land):
	var group_size=12 if snapshot.map_version==2 else 6
	for edge in snapshot.edges:
		var a=int(edge[0])
		var b=int(edge[1])
		var path=PackedVector2Array()
		var planks=PackedByteArray()
		var across=snapshot.map_version>0 and a/group_size!=b/group_size
		if atlas:
			path=atlas.roads[Vector2i(a,b)]
			planks.resize(path.size())
			# A single trail may cross more than one inlet. Deck only those
			# segments that span water, leaving the intervening land intact.
			for i in range(1,path.size()):
				var d=_shore(path[i-1].lerp(path[i],.5))
				if d<0. or (across and d<1.):
					for j in range(maxi(1,i-2),mini(path.size(),i+3)): planks[j]=1
		else:
			var p=_points[a]
			var q=_points[b]
			var length=p.distance_to(q)
			var segments=ceili(length/4)
			var side=(q-p).normalized().orthogonal()
			var bend=_rng.randf_range(.48,1.0)*minf(19,length*.128)*(-1 if (a+b)%3==0 else 1)
			var start=segments
			var end=0
			for i in segments+1:
				var t=float(i)/segments
				var v=p.lerp(q,t)+side*bend*sin(t*PI)*(.9+.41*sin(2*PI*t)+.14*sin(5*PI*t))
				path.append(v)
				if across and _shore(v)<9:
					start=mini(start,i-2)
					end=maxi(end,i+2)
			planks.resize(path.size())
			if across:
				start=clampi(start,3,segments-3)
				end=clampi(end,3,segments-3)
				for j in range(start+1,end+1): planks[j]=1
		var steps=path.size()-1
		road_lines[Vector2i(a,b)]=path
		var span_start=0
		var deck=PackedVector2Array()
		for i in steps+1:
			var entering=i<steps and planks[i+1] and not planks[i]
			var leaving=planks[i] and (i==steps or not planks[i+1])
			if entering or leaving or (not planks[i] and i%2==0): _protect(path[i],8)
			if entering or planks[i]: deck.append(path[i])
		if not deck.is_empty(): bridges[Vector2i(mini(a,b),maxi(a,b))]=deck
		var previous=PackedVector3Array()
		for i in steps+1:
			var v=path[i]
			var dir=path[maxi(0,i-1)].direction_to(path[mini(i+1,steps)])
			var lateral=Vector2(-dir.y,dir.x)
			var row=PackedVector3Array()
			for width in [-4.4,-3.35,3.35,4.4]:
				var pt=v+lateral*width
				row.append(Vector3(pt.x,.35,pt.y))
			if planks[i]:
				if not planks[i-1]: span_start=i-1
				var last=i==steps or not planks[i+1]
				_planks(land,path[i-1],v,i-span_start,last)
				if scenery and last:
					# Separate actual spans. Never bridge dry land between inlets.
					var span=path.slice(span_start,i+1)
					var mid=span[span.size()/2]
					var banks=[_region(_points[a]),_region(_points[b])]
					var near_bank=banks[0]
					if across:
						var tangent=(mid-Vector2(500,500)).orthogonal()
						if (_points[b]-_points[a]).dot(tangent)>0: near_bank=banks[1]
					scenery.crossing(span,_culture[near_bank])
			elif i>0:
				for j in 3:
					land.quad(previous[j],row[j],row[j+1],previous[j+1],_pick(PATH) if j==1 else Color("ae834c"))
			previous=row

func _planks(land,a:Vector2,b:Vector2,i:int,last:bool):
	var v=a.lerp(b,.5)
	# Preserve water depth under the span, including curved bridge approaches.
	var center=_index(v)
	for dz in range(-2,3):
		for dx in range(-2,3): _under_bridge[center+dz*GRID+dx]=1
	if scenery: return
	var angle=(b-a).angle()
	var side=a.direction_to(b).orthogonal()
	var span=a.distance_to(b)+.55
	land.box(v,-1.25,span,12,2.2,Color("97633d") if i%2 else Color("d99b52"),angle)
	for sign_value in [-1,1]:
		var rail=v+side*5.6*sign_value
		land.box(rail,3.3,span,.86,1,Color("7e4329"),angle)
		if i%3==1 or last: land.box(rail,SEA-1,1.7,1.7,18,Color("60321e"),angle)

func _ground(land,water):
	# The surrounding ocean fills the viewport even at maximum pan and zoom-out.
	water.quad(Vector3(-3000,SEA-.2,-3000),Vector3(4000,SEA-.2,-3000),
		Vector3(4000,SEA-.2,4000),Vector3(-3000,SEA-.2,4000),Color("13538a"))
	_heights.resize(GRID*GRID)
	# Both triangles and adjacent cells use the same colour at a corner.
	# Keep the faceted normals and the existing decoration RNG sequence.
	var sea_points=PackedVector3Array()
	var sea_colors=PackedColorArray()
	var grass=PackedColorArray()
	var previous=PackedVector3Array()
	for j in GRID:
		var row=PackedVector3Array()
		for i in GRID:
			var k=j*GRID+i
			var corner2=Vector2(i*STEP-OFFSET,j*STEP-OFFSET)
			var p=corner2+Vector2(_rng.randf_range(-1.2,1.2),_rng.randf_range(-1.2,1.2))
			var d=_shore(p)
			var hills=11*_sample(p,51)+3.5*_sample(p,19)+1.3*_sample(p,8)
			var height=clampf(minf(hills,SEA+1.5+d*1.36),SEA-5,10)
			if not atlas or not _under_bridge[k] or d>5.:
				height*=smoothstep(3,18,_clearance[k])
			if _under_bridge[k]: height=minf(height,0)
			_heights[k]=height
			var v=Vector3(p.x,height,p.y)
			row.append(v)
			# Atlas maps already have a continuous coastline in map_water.
			if not atlas:
				sea_points.append(Vector3(p.x,SEA,p.y))
				var depth=pow(clampf(1+d/39,0,1),3)
				var tint=Color("13538a").lerp(Color("47c0ca"),depth)
				if i>0 and j>0 and d<13: tint*=_rng.randf_range(.978,1.01)
				sea_colors.append(tint)
			if i==0 or j==0:
				grass.append(GRASS[0] if atlas else GRASS[_region(p)])
				continue
			var nw=k-GRID-1
			var ne=k-GRID
			var sw=k-1
			if not atlas and d<13:
				water.gradient(sea_points[nw],sea_points[ne],sea_points[k],sea_colors[nw],sea_colors[ne],sea_colors[k])
				water.gradient(sea_points[k],sea_points[sw],sea_points[nw],sea_colors[k],sea_colors[sw],sea_colors[nw])
				var corner=Vector3(corner2.x,SEA,corner2.y)
				var down=Vector3.BACK*STEP
				if d<0 and _rng.randf()<.16:
					var glint=corner-Vector3(_rng.randf()*STEP,-.18,_rng.randf()*STEP)
					var streak=Vector3(_rng.randf_range(1.8,6.2),0,-.46)
					water.quad(glint,glint+streak,glint+streak+down*.088,glint+down*.088,Color("8acea9") if d>-12 else Color("62b5ca"))
			var base=atlas.grass(p,_grass,_sample(p,69),height,d) if atlas else GRASS[_region(p)]
			var strength=1+.23*_sample(p,34)+.1*_sample(p,17)+_rng.randf_range(-.05,.05)
			var shade=Color(base.r*strength,base.g*strength,base.b*strength)
			grass.append(shade)
			var a=previous[i-1]
			var b=previous[i]
			var c=row[i-1]
			if (i+j)%2:
				_facet(land,a,b,v,grass[nw],grass[ne],shade)
				_facet(land,v,c,a,shade,grass[sw],grass[nw])
			else:
				_facet(land,a,b,c,grass[nw],grass[ne],grass[sw])
				_facet(land,b,v,c,grass[ne],shade,grass[sw])
		previous=row

func _facet(land,a:Vector3,b:Vector3,c:Vector3,ca:Color,cb:Color,cc:Color):
	var high=maxf(a.y,maxf(b.y,c.y))
	if high<SEA: return
	var low=minf(a.y,minf(b.y,c.y))
	var mean=(a.y+b.y+c.y)/3.0
	if mean<SEA+2: land.triangle(a,b,c,Color("f3d987"))
	elif mean<SEA+5: land.triangle(a,b,c,Color("d2ab67"))
	elif mean<SEA+9 and high-low>4: land.triangle(a,b,c,_pick(CLIFF))
	else: land.gradient(a,b,c,ca,cb,cc)

func _ground_y(p:Vector2)->float:
	var q=(p+Vector2.ONE*OFFSET)/STEP
	var k=floori(q.x)+floori(q.y)*GRID
	var f=q-q.floor()
	var near_y=lerpf(_heights[k],_heights[k+1],f.x)
	var far_y=lerpf(_heights[k+GRID],_heights[k+GRID+1],f.x)
	return lerpf(near_y,far_y,f.y)

func _grow(plants,peaks,canopy):
	# Independent of detail setting, so toggling detail never changes placement.
	for i in 640:
		var p=Vector2(_rng.randf_range(-8,1008),_rng.randf_range(-53,1053))
		var r=_rng.randf_range(11,31) if atlas else _rng.randf_range(16,39)
		var h=r*_rng.randf_range(.93,1.39)
		if _clearance[_index(p)]<r+5 or _shore(p)<r*.8: continue
		if _clearance[_index(p-Vector2(0,h*.6))]<r*.78+5: continue
		if _clearance[_index(p-Vector2(0,h))]<10: continue
		_peak(peaks,p,r,h)
		_protect(p,r*.45)
	for i in 38600:
		var p=Vector2(_rng.randf_range(-28,1028),_rng.randf_range(-78,1078))
		var k=_index(p)
		if _clearance[k]<3.8 or _under_bridge[k]: continue
		var y=_ground_y(p)
		if y<SEA+3: continue
		var cluster=.67*_sample(p,34)+.33*_sample(p,18)
		if cluster>.13 and _clearance[k]>7 and _rng.randf()<.72:
			if y<-4 or (atlas and y>5.) or _rng.randf()<.10:
				var r=_rng.randf_range(1.5,5.5)
				plants.cone(p,y-2.7,r,r*.61,_rng.randf_range(3.6,8),_pick(ROCKS),6,p.x)
			else:
				var h=_rng.randf_range(9.0,24)
				if _clearance[_index(p-Vector2(0,h*.84))]>5:
					# Retain sparse canopy at overview, omit grass and saplings.
					_pine(canopy if atlas and i%3==0 else plants,p,y,h)
					if cluster>.2:
						var q=p+Vector2.from_angle(i*2.4)*7.6
						var key=_index(q)
						if _clearance[key]>7 and not _under_bridge[key] and _ground_y(q)>-3:
							_pine(plants,q,_ground_y(q),h*.79)
		elif y>-4:
			plants.cone(p,y-1.1,_rng.randf_range(.43,1.3),0,_rng.randf_range(2,3.45),_pick(FLOWERS),4,p.x)

func _peak(plants,p:Vector2,r:float,h:float):
	var base=PackedVector3Array()
	var middle=PackedVector3Array()
	var snow=PackedVector3Array()
	var summit=PackedVector3Array()
	var angle=_rng.randf()*PI
	var y=_heights[_index(p)]
	for i in 8:
		var u=Vector2.from_angle(angle+TAU*i/8)*r*_rng.randf_range(.77,1.16)
		base.append(Vector3(p.x+u.x,-9,p.y+u.y))
		middle.append(Vector3(p.x+u.x*.6+1.5,y+h*_rng.randf_range(.33,.58),p.y+u.y*.58))
		snow.append(Vector3(p.x+u.x*.36+2.5,y+h*_rng.randf_range(.59,.77),p.y+u.y*.35))
		summit.append(Vector3(p.x+u.x*.09+4,y+h*_rng.randf_range(.93,1.02),p.y+u.y*.1))
	var slopes=[Color("566681"),Color("617289"),Color("758495")]
	var culture=biome(p)
	if culture==1: slopes=[Color("a6654b"),Color("c57c48"),Color("b7744d")]
	elif atlas and culture==2: slopes=[Color("6b648a"),Color("777697"),Color("a4a3be")]
	elif atlas and culture==3: slopes=[Color("536464"),Color("687a75"),Color("84958c")]
	plants.join_rings(base,middle,slopes)
	plants.join_rings(middle,snow,slopes)
	plants.join_rings(snow,summit,Color("f1fbff") if h>=30 else Color("9a9d9b"))
	plants.cap(summit,Color("fff9de"))

func _pine(plants,p:Vector2,y:float,h:float):
	var width=h*_rng.randf_range(.19,.28)
	var choice=_rng.randi_range(0,3)
	var culture=biome(p)
	if culture==1: choice=_rng.randi_range(4,5)
	elif atlas and culture>=2: choice=culture+4
	var angle=_rng.randf()
	plants.cone(p,y-2,width*.2,width*.19,h*.43+2,Color("63452b"),5)
	for i in 3:
		plants.cone(p,y+h*(.18+.21*i),width*(1-.18*i),0,h*(.52-.05*i),NEEDLES[choice][i],6,angle)

func _crater(land):
	var p=atlas.lair if atlas else Vector2(500,500)
	var ratio=.85 if atlas and _sectors==3 else 1.
	land.cone(p,SEA-1,41*ratio,33*ratio,13,Color("4b3c47"),14)
	# A broken basalt shore under the eggs keeps the rim above water.
	for i in 31:
		var a=TAU*i/31
		var dir=Vector2.from_angle(a)
		var rock=p+dir*(35.+1.5*cos(7.*a))*ratio
		var h=7.+4.*sin(9.*a)
		land.cone(rock,SEA-1.,6.5,4.,h+1.,Color("59404a") if i%3 else Color("382d44"),5,a)
		if i%3==0:
			land.cone(rock-dir*2.,SEA+h,3.8,3.4,.45,Color("ff8335"),5,a)
		if i%2==0:
			land.box(p+dir*(44.*ratio),SEA+.1,1.2,5.+sin(a*7.),.15,Color("68d0d5"),a)
