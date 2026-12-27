extends SubViewport
# Coordinates in the 1600 x 1000 design. The right shore is deliberately
# indexed by faction code, independent of the order of campaign seats.
const Landmark=preload("landmark.gd")
const Batch=preload("landscape_mesh.gd")
const Art=preload("regalia.gd")
const CODES=["H","O","U","E","N11"]
const PLOTS=[Vector4(756,307,259,176),Vector4(1270,305,246,174),Vector4(1280,718,266,182),Vector4(750,717,242,193),Vector4(1015,512,91,83)]
const SLOPE=.6691306
const DESIGN=Vector2i(1600,1000)
var lair:Node3D
var coast=ShaderMaterial.new()
var routes=Node2D.new()
var terrain=SubViewport.new()
var castles=[]
var central=true

static func center(i):
	return Vector2(PLOTS[i].x,PLOTS[i].y)

static func _sample(x:int,y:int)->float:
	var t=(x*374761393+y*668265263)&0xffffffff
	t=((t^(t>>13))*1274126177)&0xffffffff
	return float(t^(t>>16))/4294967296.

static func _noise(p:Vector2,s:float)->float:
	var v=p/s
	var i=floori(v.x)
	var j=floori(v.y)
	var a=smoothstep(0.,1.,v.x-i)
	var b=smoothstep(0.,1.,v.y-j)
	return lerpf(lerpf(_sample(i,j),_sample(i+1,j),a),lerpf(_sample(i,j+1),_sample(i+1,j+1),a),b)

func plot(p:Vector2)->Vector2:
	var n=.55*_noise(p,91)+.27*_noise(p,38)+.12*_noise(p+Vector2(0,354),14)+.06*_noise(p,4)
	var best=Vector2(-9,-1)
	for i in (5 if central else 4):
		var h=.94-((p-center(i))/Vector2(PLOTS[i].z,PLOTS[i].w)).length()+(.6 if i==4 else 1.2)*(n-.5)
		if h>best.x: best=Vector2(h,i)
	return best

func _build_cover():
	var batch=Batch.new()
	var rng=RandomNumberGenerator.new()
	rng.seed=376534
	for j in 7300:
		var p=Vector2(rng.randf_range(402,1582),rng.randf()*1030)
		var hit=plot(p)
		var i=int(hit.y)
		if i==4 or hit.x<.08 or hit.x>.57: continue
		var port=_port(i)
		var nearest=Geometry2D.get_closest_point_to_segment(p,port,center(4))
		if p.distance_to(nearest)<24 or (p-Vector2(0,32)).distance_to(nearest)<35: continue
		var q=Vector2(p.x,p.y/SLOPE)
		if q.distance_to(Vector2(center(i).x,center(i).y/SLOPE))<156: continue
		if _noise(p+Vector2(-53,93),65)>.57:
			var h=rng.randf_range(9,32)
			var leaf=Color(["26603a","a34b28","483771","147058"][i])
			for k in 3:
				batch.cone(q,h*k*.25,h*(.30-k*.06),0,h*.68,leaf.lightened(.019*k),5,j)
		elif _noise(p+Vector2(31,-76),76)>.56 and rng.randf()<.45:
			var h=rng.randf_range(14,72)
			if p.distance_to(nearest)<h*.60+14: continue
			var stone=Color(["7f837c","a85635","5b496e","576c62"][i])
			batch.cone(q,0,h*.53,h*.18,h*.82,stone,5,j)
			batch.cone(q,h*.82,h*.18,0,h*.37,stone.lightened(.28 if h>44 else .1),5,j)
	var mat=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	var cover=MeshInstance3D.new()
	cover.mesh=batch.commit(mat)
	add_child(cover)

func fit_window():
	if not is_inside_tree(): return
	# This node is itself a viewport. Use the root window's stretch.
	var win=get_window()
	var ratio=win.size.y/maxf(1.,win.get_visible_rect().size.y)
	var pixels=Vector2i((Vector2(DESIGN)*clampf(.9*ratio,1.,2.16)).round())
	if size==pixels: return
	size=pixels
	terrain.size=pixels
	terrain.render_target_update_mode=UPDATE_ONCE
	render_target_update_mode=UPDATE_ONCE

func build():
	size=DESIGN
	transparent_bg=true
	world_3d=World3D.new()
	msaa_3d=Viewport.MSAA_4X
	render_target_update_mode=UPDATE_ONCE
	terrain.size=DESIGN
	terrain.size_2d_override=DESIGN
	terrain.size_2d_override_stretch=true
	terrain.disable_3d=true
	terrain.render_target_update_mode=UPDATE_ONCE
	add_child(terrain)
	var sea=ColorRect.new()
	sea.size=DESIGN
	get_window().size_changed.connect(fit_window)
	fit_window()
	coast.shader=preload("kingdom_coast.gdshader")
	coast.set_shader_parameter("plots",PackedVector4Array(PLOTS))
	sea.material=coast
	terrain.add_child(sea)
	terrain.add_child(routes)
	routes.draw.connect(_draw_routes)
	var cam=Camera3D.new()
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=1000
	cam.far=4000
	cam.rotation_degrees.x=-42
	cam.position=Vector3(800,0,500/SLOPE)+cam.basis.z*2000
	add_child(cam)
	var sun=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-39,-52,0)
	sun.light_energy=.91
	add_child(sun)
	var env=Environment.new()
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("cfddff")
	env.ambient_light_energy=.34
	cam.environment=env
	_build_cover()
	for i in 5:
		var marker=Landmark.new()
		add_child(marker)
		marker.build(CODES[i],[0,1,1,2,4][i])
		marker.position=Vector3(center(i).x,0,center(i).y/SLOPE)
		marker.scale=Vector3.ONE*(76 if i==4 else 120)
		marker.rotation.y=.26
		if i==4: lair=marker
		else: castles.append(marker)

func select_lair(on:bool):
	if on==central: return
	central=on
	lair.visible=on
	routes.visible=on
	coast.set_shader_parameter("count",5 if on else 4)
	terrain.render_target_update_mode=UPDATE_ONCE
	render_target_update_mode=UPDATE_ONCE

func highlight(i:int):
	coast.set_shader_parameter("hot",i)
	for k in 4: castles[k].set_highlight(i==k)
	terrain.render_target_update_mode=UPDATE_ONCE
	render_target_update_mode=UPDATE_ONCE

static func _port(i):
	return center(i)+(center(4)-center(i)).sign()*Vector2(156,41)

static func on_route(p:Vector2):
	for i in 4:
		var port=_port(i)
		if port.distance_to(p)<12 or Geometry2D.get_closest_point_to_segment(p,port,center(4)).distance_to(p)<6: return true
	return false

func _draw_routes():
	for i in 4:
		var port=_port(i)
		for end in [center(i),center(4)]:
			var dir=port.direction_to(end)
			for d in range(0,int(port.distance_to(end)),14):
				var p=port+dir*d
				routes.draw_line(p,p+dir*7,Art.INK,7,true)
				routes.draw_line(p,p+dir*7,Art.SUN,2.8,true)
		routes.draw_circle(port,11,Art.INK)
		routes.draw_circle(port,11,Art.SUN,false,2,true)
		Art.gem(routes,port,6,Art.SUN)
