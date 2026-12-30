extends Node3D

const GOLD = Color("ffe684")
const BLUE = Color("20baf1")
const RED = Color("f65033")
var models = preload("models.gd").new()
var ox_wave = preload("ox_wave.gd").new()
var ox_contacts = {}
# Ground projection of the lowest axe edge at contact, in GLB metres.
const OX_EDGE = {
	"O82":Vector3(2.0863,0,.6615),
	"O83":Vector3(2.1695,0,.6920),
	"O84":Vector3(2.2204,0,.70244)
}
const OX_RADIUS = .285
var detailed = true
var lens=preload("overview_lens.gd").new()
var show_effects = true
var highlight = -1
var batches = {}
var cube = BoxMesh.new()
var mat = StandardMaterial3D.new()
var camera = Camera3D.new()
var road = Node3D.new()
const Arena=preload("../core/arena_layout.gd")
var wide=false
var ground_layer:MultiMeshInstance3D
const HUD_SIZE = Vector2(1440,900)
const CROP = Vector2(0,-90)
const FLOOR = Plane(Vector3.UP,0)
var stage: SubViewport
var image: TextureRect
var overlay
var grid_lines: MultiMeshInstance3D
var preview
var muster=preload("muster.gd").new()
var mustering=false
var gallery = false
var front = false
var watch_mode = 1
var director = preload("front_camera.gd").new()
var scenery = preload("front_scenery.gd").new()
var landscape=preload("battle_landscape.gd").new()
var atmosphere=preload("battle_atmosphere.gd").new()
var front_fx = preload("front_effects.gd").new()
var health_bars=preload("soldier_health.gd").new()
var battle_fx=preload("overview_fx.gd").new()
var aftermath=preload("aftermath.gd").new()
var road_surface:Texture2D
var grading = ShaderMaterial.new()

func _ready():
	stage = SubViewport.new()
	stage.world_3d = World3D.new()
	stage.msaa_3d = Viewport.MSAA_4X
	stage.gui_disable_input = true
	add_child(stage)
	stage.add_child(models)
	stage.add_child(ox_wave)
	preview = preload("deploy_preview.gd").new()
	stage.add_child(preview)
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.92
	cube.material = mat
	stage.add_child(camera)
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 34
	camera.rotation_degrees = Vector3(-40,0,0)
	camera.position = Vector3(3.5,0,3)+camera.basis.z*11.85
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-39,-53,0)
	sun.light_energy = 1.54
	sun.light_color = Color("ffe1bd")
	sun.shadow_enabled = true
	stage.add_child(sun)
	var env = Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b5c5ed")
	env.ambient_light_energy = 0.76
	camera.environment = env
	ground_layer=build("ground",12000)
	grid_lines = build("grid",32)
	build("units",2048)
	stage.add_child(road)
	terrain()
	stage.add_child(aftermath)
	aftermath.setup(models,road_surface)
	ramparts()
	stage.add_child(scenery)
	scenery.setup(self)
	scenery.add_child(atmosphere)
	atmosphere.setup(self,sun)
	scenery.add_child(landscape)
	landscape.setup(self)
	stage.add_child(front_fx)
	director.manifest = models.manifest
	image = TextureRect.new()
	image.texture = stage.get_texture()
	# Sample the live viewport, leaving the separate HUD sharp at every scale.
	grading.shader=Shader.new()
	grading.shader.code="""shader_type canvas_item;
		render_mode unshaded;
		void fragment(){
			vec2 uv=UV;
			float far_row=1.0-smoothstep(.085,.45,uv.y);
			vec2 texel=TEXTURE_PIXEL_SIZE*1.45*far_row;
			vec3 c=texture(TEXTURE,uv).rgb;
			if(far_row>.01){
				vec3 blur=texture(TEXTURE,uv+texel).rgb + texture(TEXTURE,uv-texel).rgb
					+texture(TEXTURE,uv+vec2(texel.x,-texel.y)).rgb
					+texture(TEXTURE,uv+vec2(-texel.x,texel.y)).rgb;
				c=mix(c,blur*.25,far_row*.72);
			}
			float edge=smoothstep(.26,.56,abs(uv.x-.5));
			float foot=smoothstep(.71,1.,uv.y);
			vec3 haze=mix(vec3(.018,.05,.11),vec3(.105,.16,.22),smoothstep(.03,.25,uv.y));
			c=mix(c,haze,far_row*.89);
			c=mix(c,vec3(.008,.028,.065),min(.94,edge*.37+foot*.78));
			COLOR=vec4(c,1.);
		}"""
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(image)
	battle_fx.field=self
	add_child(battle_fx)
	health_bars.field=self
	add_child(health_bars)
	overlay = preload("deploy_grid.gd").new()
	overlay.field = self
	add_child(overlay)
	get_viewport().size_changed.connect(_layout)
	visibility_changed.connect(_sync_visibility)
	_layout()
	_sync_visibility()

func _sync_visibility():
	image.visible = is_visible_in_tree() and not gallery
	overlay.visible = image.visible
	scenery.visible = overlay.visible
	front_fx.visible = overlay.visible
	grid_lines.visible = overlay.visible and overlay.show_grid and not front and not wide
	if not overlay.visible:
		health_bars.clear()
		atmosphere.stop()
		battle_fx.reset()
		front_fx.clear()
		aftermath.hide()
		if not gallery:
			director.reset()
			aftermath.reset()
		preview.hide()
		overlay.stop()

func set_arena(expanded:bool):
	if wide==expanded: return
	wide=expanded
	# The stone slab includes the old reserve strip. Stretch only the
	# ground artwork, never the units, markers or projectile transforms.
	var ratio=Arena.WIDTH/9. if wide else 1.
	for layer in [road,ground_layer]:
		layer.scale.x=ratio
		layer.position.x=Arena.WIDTH*.5-3.5*ratio if wide else 0.
	scenery.wide=wide
	atmosphere.set_arena(wide)
	var first=0 if wide else -1
	var last=Arena.WIDTH if wide else 8
	var red=Arena.ENEMY if wide else 5
	batches.grid.visible_instance_count=0
	for x in range(first,last+1):
		var ink=Color("423f3d")
		if x in [first,0,4]: ink=Color("316579")
		if x in [red,last]: ink=Color("8f4e3f")
		box("grid",Vector3(x,-.003,3),Vector3(.018 if x in [first,0,4,red,last] else .009,.004,6),ink)
	for y in 7:
		box("grid",Vector3((first+last)*.5,-.003,y),Vector3(last-first,.004,.009),Color("494847"))
	overlay.queue_redraw()

func set_view(sim,watch:bool,choice:int):
	if sim:
		set_arena(sim.db.combat_v2)
		if not gallery:
			landscape.dress(self,sim.site)
			ground_layer.visible=sim.site.land==""
		models.set_roster(sim.db)
		preview.set_roster(sim.db)
	front=watch
	mustering=wide and not watch and not gallery and sim!=null and not sim.running
	grid_lines.visible=overlay.visible and overlay.show_grid and not front and not wide
	watch_mode=choice
	camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	camera.fov=34
	if front and watch_mode!=0:
		director.update(camera,sim,watch_mode,0.)
	elif front and sim!=null:
		lens.apply(camera,sim,0.)
	else:
		camera.rotation_degrees=Vector3(-40,0,0)
		if wide and not front:
			# Leave the left 182 HUD pixels clear for the four spell slots.
			camera.rotation_degrees.x=-muster.PITCH
			camera.position=muster.FOCUS+camera.basis.z*muster.DISTANCE
		else:
			camera.position=Vector3(3.5 if not front else 4.,0,3)+camera.basis.z*(11.85 if not front else 10.85)
		front_fx.clear()
	_layout()

func prepare_armies(delta:float,ready:float=0.):
	if not mustering or gallery or not is_visible_in_tree(): return
	if show_effects:
		muster.animate(delta,ready)
		atmosphere.ambient(muster.clock,Vector2(muster.FOCUS.x,3.),muster.DISTANCE)
		if landscape.mage.visible: landscape.mage.stand_by(muster.clock)

func open_view(sim):
	lens.apply(camera,sim,0.)
	muster.blend(camera,lens)
	overlay.queue_redraw()

func _gate_pose(sim,fraction:float):
	if not landscape.gate.visible: return
	var age=-1.
	if sim.running and sim.winner<0 and sim.relief and sim.relief.gate_tick>=0:
		age=(sim.tick+fraction-sim.relief.gate_tick)*sim.dt
	landscape.gate.sally(age)

func present_walk(sim,fraction:float,new_sample:bool):
	if not front or gallery or not sim.running or sim.winner>=0: return
	var alpha=clampf(fraction,0.,1.)
	battle_fx.fraction=alpha
	if not new_sample: _gate_pose(sim,alpha)
	if detailed:
		models.alpha=alpha
		if not new_sample: scenery.between_steps(models)
	if not new_sample: atmosphere.present(sim,alpha)

func follow(sim,delta):
	if not front or gallery or sim.winner>=0: return
	if watch_mode==0:
		lens.apply(camera,sim,delta)
		if muster.elapsed<muster.OPEN:
			muster.elapsed=minf(muster.OPEN,muster.elapsed+delta)
			open_view(sim)
	elif not sim.paused: director.update(camera,sim,watch_mode,delta)
	health_bars.present(sim,battle_fx.fraction)
	if battle_fx.visible and not sim.paused: battle_fx.redraw()
	if overlay.show_grid or not overlay.arcs.is_empty(): overlay.queue_redraw()

func zoom_overview(sim,amount):
	if muster.elapsed<muster.OPEN:
		muster.elapsed=muster.OPEN
		_layout()
	if amount==0: lens.reset()
	else:
		var uv=image.get_local_mouse_position()/image.size
		var pixel=uv*Vector2(stage.size)
		var ground=Plane(Vector3.UP,lens.HEIGHT).intersects_ray(camera.project_ray_origin(pixel),camera.project_ray_normal(pixel))
		if ground==null: return
		lens.wheel(amount,Vector2(ground.x,ground.z))
	lens.apply(camera,sim,-1.)
	if battle_fx.visible: battle_fx.redraw()
	overlay.queue_redraw()

func set_grid_visible(enabled: bool):
	if overlay.show_grid == enabled: return
	overlay.show_grid = enabled
	aftermath.set_dim(enabled)
	grid_lines.visible = overlay.visible and enabled and not front and not wide
	overlay.queue_redraw()

func set_gallery(active: bool):
	gallery = active
	_sync_visibility()

func _layout():
	# The art crops a full 1600x1000 render by 100 px. Apply the crop ONCE
	# to its rectangle. Both picking and labels use this same rectangle.
	var canvas = get_viewport().get_visible_rect().size
	if canvas.x <= 0 or canvas.y <= 0: return
	var rect_size = Vector2(canvas.x,HUD_SIZE.y)
	var density = get_window().size.y / canvas.y
	stage.size = Vector2i(maxi(2,roundi(rect_size.x*density)),maxi(2,roundi(rect_size.y*density)))
	image.size = rect_size
	image.material = grading if front and watch_mode!=0 and not gallery else null
	if not gallery and ((front and watch_mode==0 and atmosphere.running) or (mustering and atmosphere.staged)):
		image.material=atmosphere.grade
	image.position = (canvas-rect_size)*.5 + (Vector2.ZERO if gallery or front or mustering else CROP)
	overlay.position = (canvas-HUD_SIZE)*.5
	battle_fx.position=overlay.position
	battle_fx.size=HUD_SIZE
	if battle_fx.visible: battle_fx.redraw()
	overlay.size = HUD_SIZE
	overlay.queue_redraw()

func project_ground(point: Vector2) -> Vector2:
	var pixel = camera.unproject_position(world(point,0))
	return image.position-overlay.position + pixel * image.size / Vector2(stage.size)

func _origin(slot: int) -> Vector2:
	return Arena.origin(slot,wide)

func cell_center(slot: int) -> Vector2:
	return project_ground(_origin(slot)+Vector2(.5,.5))

func cell_corners(slot: int) -> PackedVector2Array:
	var p = _origin(slot)
	return PackedVector2Array([project_ground(p),project_ground(p+Vector2.RIGHT),
		project_ground(p+Vector2.ONE),project_ground(p+Vector2.DOWN)])

func slot_at(point: Vector2) -> int:
	if gallery or point.y < 72 or point.y >= (785 if front else 678): return -1
	var local = point+overlay.position-image.position
	if not Rect2(Vector2.ZERO,image.size).has_point(local): return -1
	var pixel = local * Vector2(stage.size) / image.size
	var hit = FLOOR.intersects_ray(camera.project_ray_origin(pixel),camera.project_ray_normal(pixel))
	if hit == null: return -1
	# An exactly projected grid line may return a few float ULPs to its
	# left. Snap only that numerical noise before applying half-open bounds.
	var x = _cell_index(hit.x)
	var z = _cell_index(hit.z)
	return Arena.pick(x,z,wide)

func _cell_index(value: float) -> int:
	var edge = roundi(value)
	return edge if absf(value-edge)<.000004 else floori(value)

func set_preview(board,code: String,slot: int,survivors: int=-1):
	if code == "" or not board.legal(slot) or board.owner(slot)>=0:
		preview.hide()
		return
	var count=survivors if survivors>=0 else int(board.db.units[code].count)
	preview.place(code,count,_origin(slot),detailed,board,0)

func summon(slot: int):
	if show_effects: overlay.flash(_origin(slot)+Vector2(.5,.5))

func build(key,amount):
	var batch = MultiMeshInstance3D.new()
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = cube
	mm.instance_count = amount
	mm.visible_instance_count = 0
	batch.multimesh = mm
	stage.add_child(batch)
	batches[key] = mm
	return batch

func box(key,pos,size,color,yaw=0.0):
	var mm = batches[key]
	var i = mm.visible_instance_count
	if i>=mm.instance_count:
		var old = mm.buffer
		mm.instance_count *= 2
		old.resize(mm.buffer.size())
		mm.buffer = old
	mm.set_instance_transform(i,Transform3D(Basis(Vector3.UP,yaw)*Basis.from_scale(size),pos))
	mm.set_instance_color(i,color)
	mm.visible_instance_count = i+1

func terrain():
	# The stone road is scenery only. The deployment grid still uses world units.
	var path="res://art/dusk/OldRoad.glb"
	if ResourceLoader.exists(path):
		var stage=load(path).instantiate()
		road.add_child(stage)
		stage.position=Vector3(3.5,0,3)
		for mesh in stage.find_children("*","MeshInstance3D",true,false):
			var surface=mesh.get_active_material(0)
			if not surface is BaseMaterial3D: continue
			# Filter the receding road, leaving unit pixel-art materials intact.
			surface.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			surface.metallic_specular=0.04
			if mesh.name=="Causeway":
				road_surface=surface.albedo_texture
				surface.albedo_color=Color(0.55,0.61,0.71)
			else:
				surface.vertex_color_use_as_albedo=true
				surface.albedo_color=Color(1.55,1.73,1.96)
			if mesh.name=="Trunks" or mesh.name=="Canopy":
				mesh.scale=Vector3(1.075,1,1.16)
			if mesh.name in ["Sparks","Flames","Braziers"]:
				mesh.scale.z=0.75
			if mesh.name=="Sparks" or mesh.name=="Flames":
				surface.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
				surface.vertex_color_use_as_albedo=false
				surface.albedo_color=Color("ff7c26") if mesh.name=="Sparks" else Color("fff4a9")
				mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var glow=QuadMesh.new()
		glow.size=Vector2(1.19,1.19)
		var heat=ShaderMaterial.new()
		heat.shader=Shader.new()
		heat.shader.code="""shader_type spatial;
			render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
			void fragment(){
				float r = distance(UV,vec2(.5))*2.0;
				ALBEDO = vec3(1.0,.37,.06);
				ALPHA = .59 * pow(max(1.0-r,0.0),3.6);
			}"""
		glow.material=heat
		for dx in [-4.83,4.83]:
			for dz in [-1.455,1.455]:
				var fire=OmniLight3D.new()
				road.add_child(fire)
				fire.position=Vector3(3.5+dx,.39,3+dz)
				fire.light_color=Color("ff9c51")
				fire.light_energy=1.75
				fire.omni_range=1.46
				var halo=MeshInstance3D.new()
				halo.mesh=glow
				halo.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				road.add_child(halo)
				halo.position=fire.position+camera.basis.z*.24
				halo.basis=camera.basis
		for x in range(-1,9):
			var ink=Color("423f3d")
			if x in [-1,0,4]: ink=Color("316579")
			if x in [5,8]: ink=Color("8f4e3f")
			box("grid",Vector3(x,-.003,3),Vector3(.018 if x in [-1,0,4,5,8] else .009,.004,6),ink)
		for y in 7:
			box("grid",Vector3(3.5,-.003,y),Vector3(9,.004,.009),Color("494847"))
		return
	var rng = RandomNumberGenerator.new()
	rng.seed = 117
	box("ground",Vector3(3.5,-0.16,3),Vector3(18,0.26,12),Color("4d673e"))
	# Keep the fallback floor continuous when deployment markings are off.
	var stone = Color("8a886e")
	box("ground",Vector3(3.5,-.06,3),Vector3(9,.12,6),stone)
	for j in 1188:
		box("ground",Vector3(rng.randf_range(-1,8),.001,rng.randf_range(0,6)),Vector3(rng.randf_range(.025,.09),.003,.027),stone.darkened(rng.randf_range(-.07,.11)))
	for j in 170:
		var x = rng.randf_range(-3,10)
		var z = rng.randf_range(-1.7,8)
		if x>-1.45 and x<8.45 and z>-0.45 and z<6.45: continue
		var h = rng.randf_range(0.35,1.0)
		box("ground",Vector3(x,0.15,z),Vector3(0.11,0.34,0.11),Color("644833"))
		var crown=[Color("355842"),Color("445937"),Color("a67631"),Color("c68b34")][j%4]
		for i in 3:
			var w = (0.52-i*0.12)*h
			box("ground",Vector3(x,0.24+i*0.23*h,z),Vector3(w,0.32*h,w),crown.lightened(i*0.07),0.15)
		if j%4>1:
			for leaf in 6:
				var at=Vector3(x+rng.randf_range(-.68,.68),.007,z+rng.randf_range(-.7,.7))
				box("ground",at,Vector3(.065,.015,.04),Color("ddaf49"),rng.randf_range(-PI,PI))
	for x in [-1,0,4,5,8]:
		box("grid",Vector3(x,0.004,3),Vector3(0.025,0.009,6),BLUE if x<5 else RED)

# Geometry and light placement from the art team's perspective scene.
func ramparts():
	var rng = RandomNumberGenerator.new()
	rng.seed = 709
	for i in 600:
		var x = rng.randf_range(-2.5,9.5)
		var z = rng.randf_range(-.65,6)
		if x>-1.1 and x<8.1 and z>.06 and i%9!=0: continue
		box("ground",Vector3(x,.012,z),Vector3(.031,.003,.013),Color("ac6930" if i%2 else "c79841"),rng.randf_range(-1.5,1.5))
	# Keep all raised silhouettes outside the playable rectangle. Gravel,
	# grass and flattened copper leaves break up the verge near the camera.
	for i in 175:
		var x=rng.randf_range(-1.8,9.2)
		var z=rng.randf_range(-.5,.01) if i%2 else rng.randf_range(6.16,6.85)
		var r=rng.randf_range(.018,.061)
		box("ground",Vector3(x,.01,z),Vector3(r*1.45,r,r),Color("454137").lightened(r),x)
		for k in 4:
			var leaf=Vector3(x+rng.randf_range(-.08,.08),.024,z+rng.randf_range(-.06,.06))
			box("ground",leaf,Vector3(.012,rng.randf_range(.03,.105),.036),Color("727232" if k%2 else "48572a"),z+k)
	for i in 230:
		var p=Vector3(rng.randf_range(-1,8),.005,rng.randf_range(.08,6.05))
		if absf(p.z-3)<1.35 and i%4!=0: continue
		var s=rng.randf_range(.009,.028)
		box("ground",p,Vector3(s,.002,s*.53),Color(["ad702c","d99d3e","793c1c","915725"][i%4]),rng.randf_range(-PI,PI))

func world(p,h):
	return Vector3(p.x,h,p.y)

func flight(shot,sim):
	var caster=sim.soldiers[shot.a]
	var target=sim.soldiers[shot.b].pos
	var k=float(sim.tick-shot.fired)/(shot.due-shot.fired)
	var source=shot.start
	var route=caster.u.route
	var cannon=route=="H8"
	var magic=route in ["O1","U2","U8","UK","EK","E6"]
	var lift=.36 if cannon else (.16 if magic else .11)
	var from_y=models.flight_height(caster) if caster.airborne else .135
	var victim=sim.soldiers[shot.b]
	var to_y=models.flight_height(victim) if victim.airborne else .135
	var pos=world(source.lerp(target,k),lerpf(from_y,to_y,k)+sin(k*PI)*lift)
	var yaw=atan2(target.x-source.x,target.y-source.y)
	var tint=Color("91f1ff") if caster.team==0 else Color("ff9772")
	if cannon:
		box("units",pos,Vector3.ONE*.069,Color("322e2a"),yaw)
		box("units",pos-Vector3(sin(yaw),0,cos(yaw))*.07,Vector3(.04,.038,.09),Color("ffc046"),yaw)
	elif magic:
		box("units",pos,Vector3.ONE*.051,tint,sim.tick*.3)
		box("units",pos+Vector3.UP*.01,Vector3(.023,.03,.082),Color.WHITE,yaw)
	else:
		box("units",pos,Vector3(.022,.021,.13),Color("ffeca9"),yaw)
		box("units",pos+Vector3(sin(yaw),0,cos(yaw))*.073,Vector3.ONE*.032,tint,yaw)

func ox_center(code,pos,heading,size=1.0):
	var meta=models.manifest[code]
	return pos+Basis(Vector3.UP,heading+deg_to_rad(meta.yaw))*OX_EDGE[code]*meta.scale*size

func ox_strike(s,sim,after):
	var age=(sim.tick-s.attack)*sim.dt+after
	if age<0.0 or age>=ox_wave.DURATION:
		ox_contacts.erase(s.id)
		return
	# Keep the first contact in world space even if the attacker turns or pursues.
	var hit=ox_contacts.get(s.id)
	if hit==null or hit.tick!=s.attack or not is_same(hit.unit,s):
		var center=ox_center(s.u.id,world(s.pos,.004),-atan2(s.facing.y,s.facing.x))
		hit={tick=s.attack,unit=s,center=center}
		ox_contacts[s.id]=hit
	if show_effects: ox_wave.impact(hit.center,age,OX_RADIUS,s.id)

func sync(sim,after=0.0):
	_gate_pose(sim,battle_fx.fraction)
	if health_bars.sample_tick>=0 and (gallery or not sim.running or sim.winner>=0): health_bars.clear()
	models.set_roster(sim.db)
	preview.set_roster(sim.db)
	models.begin_sample(sim.alive.size())
	ox_wave.begin_frame()
	overlay.track(sim,show_effects)
	var close_fx = front and watch_mode!=0 and sim.running and show_effects
	var overview_fx=front and watch_mode==0 and sim.running and show_effects and not gallery and sim.winner<0
	if sim.running and not gallery:
		if sim.tick<aftermath.last_tick: aftermath.reset()
		battle_fx.collect(sim)
		aftermath.visible=show_effects
		if not overview_fx: battle_fx.clear_flashes()
	else:
		if not gallery and aftermath.last_tick>=0: aftermath.reset()
		battle_fx.reset()
	atmosphere.host.tents.visible=(front and sim.running or mustering) and not gallery
	if overview_fx: atmosphere.host.select_ranks(sim,detailed)
	else:
		atmosphere.stop()
		if landscape.mage.visible and sim.running and sim.winner<0 and not gallery:
			landscape.mage.present(sim.site,sim.tick*sim.dt,sim.dt,false)
	if not close_fx: front_fx.clear()
	batches.units.visible_instance_count = 0
	if not sim.running:
		ox_contacts.clear()
		muster.clear()
		if mustering and show_effects: atmosphere.prepare()
		var preview_id=-1
		var cover=[preview.has_cover(sim,0),preview.has_cover(sim,1)]
		for k in sim.slots:
			var group = sim.slots[k]
			var n = group.hp.size()
			var rear=Vector2.ZERO
			var best=INF
			for i in n:
				var point = _origin(k)+preview.offset_for(group.code,i,n,sim,group.team)
				preview_id-=1
				if detailed and preview.pose_at(models,preview_id,group.code,point,group.team,i,cover[group.team]):
					if mustering:
						models.tint(preview_id,2 if group.id==highlight else group.team)
						muster.remember(models,preview_id,group,i)
						var rank=point.dot(Vector2(1.-2.*group.team,.36))
						if rank<best:
							best=rank
							rear=point
					else: insignia(point,group.team)
					continue
				var h = 0.24 if group.kind=="king" else 0.13
				box("units",world(point,preview.level(group.code,cover[group.team],h/2)),Vector3.ONE*h,GOLD if group.kind=="king" else (BLUE if group.team==0 else RED))
			if mustering and show_effects and best<INF:
				atmosphere.host.place_standard(sim.db.units[group.code],group,rear)
		if mustering: prepare_armies(0.)
		scenery.sync(self,sim,after)
		return
	var banners={}
	for s in sim.soldiers:
		if s.hp<=0 and not gallery: aftermath.death(s,sim,models,detailed)
		var c = BLUE if s.team==0 else RED
		var tracked=highlight>=0 and s.group.get("id")==highlight
		if not front and not sim.running and s.hp>0 and s.group.has("id") and not banners.has(s.group.id):
			banners[s.group.id]=true
			var anchor=world(s.pos,.215)
			var mark=GOLD if s.group.kind=="king" else c
			box("units",anchor,Vector3(.012,.20,.012),Color("614129"))
			var sign_x=-1 if s.team==0 else 1
			box("units",anchor+Vector3(sign_x*.047,.09,0),Vector3(.1,.06,.034),mark)
			box("units",anchor+Vector3(sign_x*.088,.09,0),Vector3(.015,.062,.037),GOLD if s.team==0 else Color("742d2a"))
			if s.team==1:
				box("units",anchor+Vector3(.11,.09,0),Vector3(.044,.025,.025),mark)
		if not front and s.hp>0 and tracked:
			box("units",world(s.pos,0.012),Vector3(0.184,0.01,0.184),GOLD)
		var age = (sim.tick-s.last_hit)*sim.dt+after
		if show_effects and not front and age<0.2:
			for i in 3:
				var pt = s.pos+Vector2.RIGHT.rotated(i*TAU/3+s.id)*age*0.6
				box("units",world(pt,(models.flight_height(s) if s.airborne else .12)+age*.62),Vector3.ONE*0.028,Color("fff299"))
		if not front and s.attack>=0 and OX_EDGE.has(s.u.id): ox_strike(s,sim,after)
		if detailed and models.pose(s,sim,after,front and not gallery and sim.winner<0):
			var tone=2 if tracked else s.team
			models.tint(s.id,tone if front and s.hp>0 else -1)
			if s.hp>0 and not front: insignia(s.pos,s.team)
			continue
		if s.hp<=0:
			var k = 1-((sim.tick-s.death)*sim.dt+after)*2.5
			if k>0: box("units",world(s.pos,k*(models.flight_height(s) if s.airborne else .07)),Vector3.ONE*k*0.14,c.darkened(0.4))
			continue
		if s.group.get("kind")=="king":
			box("units",world(s.pos,0.18),Vector3(0.17,0.072,0.17),GOLD)
		var h = 0.14+0.025*maxf(0,1-(sim.tick-s.attack)*0.35)
		if front and tracked: c=GOLD
		var y=models.flight_height(s) if s.airborne else h/2
		box("units",world(s.pos,y),Vector3.ONE*h,c,atan2(s.facing.x,s.facing.y))
		box("units",world(s.pos+s.facing*.077,y+.02),Vector3(0.06,0.065,0.04),Color("ffdf8b"),atan2(s.facing.x,s.facing.y))
	if not gallery: aftermath.finish_frame(sim,after,overlay.show_grid or sim.dragging)
	scenery.sync(self,sim,after)
	if sim.running and not gallery and sim.winner<0: health_bars.sample(sim)
	if overview_fx:
		battle_fx.sync(sim,after)
		atmosphere.sync(sim,battle_fx)
		return
	if close_fx: front_fx.sync(self,sim,after)
	if after>0.0 or not sim.running or gallery or sim.winner>=0: return
	for p in sim.shots:
		if close_fx and sim.soldiers[p.a].u.route not in ["H8","O1","U2","U8","UK","EK","E6"]: continue
		flight(p,sim)

func insignia(point,side):
	# A small team stripe leaves the feet and the ground shadow visible.
	var ink=Color("2680a0") if side==0 else Color("ac4935")
	box("units",world(point+Vector2(0,.068),.003),Vector3(.105,.005,.027),ink)
