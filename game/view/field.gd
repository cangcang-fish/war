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
	"O84":Vector3(2.2599,0,.7282)
}
const OX_RADIUS = .285
var detailed = true
var health_bars = false
var show_effects = true
var highlight = -1
var batches = {}
var cube = BoxMesh.new()
var mat = StandardMaterial3D.new()
var camera = Camera3D.new()
var road = Node3D.new()
const HUD_SIZE = Vector2(1440,900)
const CROP = Vector2(0,-90)
const FLOOR = Plane(Vector3.UP,0)
var stage: SubViewport
var image: TextureRect
var overlay
var preview
var gallery = false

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
	build("ground",12000)
	build("units",2048)
	stage.add_child(road)
	terrain()
	ramparts()
	batches.ground.set_meta("used",batches.ground.visible_instance_count)
	image = TextureRect.new()
	image.texture = stage.get_texture()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(image)
	overlay = preload("deploy_grid.gd").new()
	overlay.field = self
	add_child(overlay)
	get_viewport().size_changed.connect(_layout)
	visibility_changed.connect(_sync_visibility)
	_layout()
	_sync_visibility()

func _sync_visibility():
	image.visible = is_visible_in_tree()
	overlay.visible = image.visible and not gallery
	if not overlay.visible:
		preview.hide()
		overlay.stop()

func set_gallery(active: bool):
	gallery = active
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL if active else Camera3D.PROJECTION_PERSPECTIVE
	_layout()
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
	image.position = (canvas-rect_size)*.5 + (Vector2.ZERO if gallery else CROP)
	overlay.position = (canvas-HUD_SIZE)*.5
	overlay.size = HUD_SIZE
	overlay.queue_redraw()

func project_ground(point: Vector2) -> Vector2:
	var pixel = camera.unproject_position(world(point,0))
	return image.position-overlay.position + pixel * image.size / Vector2(stage.size)

func _origin(slot: int) -> Vector2:
	return Vector2(-1,slot-48) if slot>=48 else Vector2(slot%8,slot>>3)

func cell_center(slot: int) -> Vector2:
	return project_ground(_origin(slot)+Vector2(.5,.5))

func cell_corners(slot: int) -> PackedVector2Array:
	var p = _origin(slot)
	return PackedVector2Array([project_ground(p),project_ground(p+Vector2.RIGHT),
		project_ground(p+Vector2.ONE),project_ground(p+Vector2.DOWN)])

func slot_at(point: Vector2) -> int:
	if gallery or point.y < 72 or point.y >= 678: return -1
	var local = point+overlay.position-image.position
	if not Rect2(Vector2.ZERO,image.size).has_point(local): return -1
	var pixel = local * Vector2(stage.size) / image.size
	var hit = FLOOR.intersects_ray(camera.project_ray_origin(pixel),camera.project_ray_normal(pixel))
	if hit == null: return -1
	# An exactly projected grid line may return a few float ULPs to its
	# left. Snap only that numerical noise before applying half-open bounds.
	var x = _cell_index(hit.x)
	var z = _cell_index(hit.z)
	if x < -1 or x >= 8 or z < 0 or z >= 6: return -1
	return 48+z if x < 0 else z*8+x

func _cell_index(value: float) -> int:
	var edge = roundi(value)
	return edge if absf(value-edge)<.000004 else floori(value)

func set_preview(board,code: String,slot: int):
	if code == "" or not board.legal(slot) or board.owner(slot)>=0:
		preview.hide()
		return
	preview.place(code,int(board.db.units[code].count),_origin(slot),detailed)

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
			surface.texture_filter=BaseMaterial3D.TEXTURE_FILTER_NEAREST
			surface.metallic_specular=0.04
			if mesh.name=="Causeway":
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
			box("ground",Vector3(x,-.003,3),Vector3(.018 if x in [-1,0,4,5,8] else .009,.004,6),ink)
		for y in 7:
			box("ground",Vector3(3.5,-.003,y),Vector3(9,.004,.009),Color("494847"))
		return
	var rng = RandomNumberGenerator.new()
	rng.seed = 117
	box("ground",Vector3(3.5,-0.16,3),Vector3(18,0.26,12),Color("4d673e"))
	for x in range(-1,8):
		for y in 6:
			var c = Color("8a886e") if x>=0 else Color("526f73")
			if x==4: c=Color("a09169")
			box("ground",Vector3(x+0.5,-0.06,y+0.5),Vector3(0.986,0.12,0.986),c.darkened(0.04*((x+y+2)%2)))
			# Low-contrast paving keeps the deployment grid visible under soldiers.
			for j in 3:
				box("ground",Vector3(x+(j+1)*.25,.0008,y+.5),Vector3(.006,.002,.96),c.darkened(.09))
				box("ground",Vector3(x+.5,.0008,y+(j+1)*.25),Vector3(.96,.002,.006),c.darkened(.09))
			for j in 22:
				box("ground",Vector3(x+rng.randf_range(0.05,0.95),0.001,y+rng.randf_range(0.05,0.95)),Vector3(rng.randf_range(0.025,0.09),0.003,0.027),c.darkened(rng.randf_range(-0.07,0.11)))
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
		box("ground",Vector3(x,0.004,3),Vector3(0.025,0.009,6),BLUE if x<5 else RED)

# Geometry and light placement from the art team's perspective scene.
func ramparts():
	var rng = RandomNumberGenerator.new()
	rng.seed = 709
	for j in 39:
		var x = (j-19)*.32+3.5
		box("ground",Vector3(x,.125,-.85),Vector3(.31,.25,.25),Color("756c6f"))
		box("ground",Vector3(x,.27,-.85),Vector3(.32,.05,.29),Color("9c9592"))
		if j%2==0:
			box("ground",Vector3(x,.38,-.85),Vector3(.17,.18,.25),Color("877e79"))
		if j%4==0:
			box("ground",Vector3(x,.38,-.82),Vector3(.34,.76,.31),Color("625965"))
			box("ground",Vector3(x,.72,-.82),Vector3(.39,.10,.35),Color("9f9184"))
			box("ground",Vector3(x,.50,-.65),Vector3(.23,.49,.02),Color("146fa4" if x<4.5 else "b53c23"))
			box("ground",Vector3(x,.51,-.63),Vector3(.08,.08,.02),Color("ffcf65"))
		for branch in 2:
			var mid = Vector3(x,rng.randf_range(.59,1.19),rng.randf_range(-2.05,-1.32))
			for leaf in 16:
				var spot = mid+Vector3(rng.randf_range(-.45,.45),rng.randf_range(-.26,.38),rng.randf_range(-.27,.27))
				var col = ["99532a","c68225","d59722","d8a831","ffa635"][rng.randi_range(0,4)]
				box("ground",spot,Vector3(.29,.18,.32),Color(col),rng.randf_range(-.4,.4))
	for i in 600:
		var x = rng.randf_range(-2.5,9.5)
		var z = rng.randf_range(-.65,6)
		if x>-1.1 and x<8.1 and z>.06 and i%9!=0: continue
		box("ground",Vector3(x,.012,z),Vector3(.052,.009,.026),Color("dd8b2a" if i%2 else "e4b24b"),rng.randf_range(-1.5,1.5))

func world(p,h):
	return Vector3(p.x,h,p.y)

func show_vitals(s,tracked):
	var height=.28 if s.group.get("kind")=="king" else .22
	var fraction=clampf(s.hp/s.max_hp,0.,1.)
	var color=BLUE if s.team==0 else RED
	if fraction<.25: color=Color("ffc05a")
	if tracked: color=GOLD
	var loc=world(s.pos,height)
	box("units",loc,Vector3(.165,.015,.033),Color("132433"))
	box("units",loc+Vector3((fraction-1.)*.074,.009,0),Vector3(.148*fraction,.013,.019),color)

func flight(shot,sim):
	var caster=sim.soldiers[shot.a]
	var target=sim.soldiers[shot.b].pos
	var k=float(sim.tick-shot.fired)/(shot.due-shot.fired)
	var source=shot.start
	var route=caster.u.route
	var cannon=route=="H8"
	var magic=route in ["O1","U2","U8","UK","EK","E6"]
	var lift=.36 if cannon else (.16 if magic else .11)
	var pos=world(source.lerp(target,k),.135+sin(k*PI)*lift)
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
	ox_wave.begin_frame()
	overlay.track(sim,show_effects)
	batches.units.visible_instance_count = 0
	if not sim.running:
		ox_contacts.clear()
		var preview_id=-1
		for k in sim.slots:
			var group = sim.slots[k]
			var n = group.hp.size()
			for i in n:
				var point = _origin(k)+preview.offset_for(group.code,i,n)
				preview_id-=1
				if detailed and preview.pose_at(models,preview_id,group.code,point,group.team,i):
					insignia(point,group.team)
					continue
				var h = 0.24 if group.kind=="king" else 0.13
				box("units",world(point,h/2),Vector3.ONE*h,GOLD if group.kind=="king" else (BLUE if group.team==0 else RED))
		return
	var banners={}
	for s in sim.soldiers:
		var c = BLUE if s.team==0 else RED
		var tracked=highlight>=0 and s.group.get("id")==highlight
		if s.hp>0 and (health_bars or tracked): show_vitals(s,tracked)
		if s.hp>0 and s.group.has("id") and not banners.has(s.group.id):
			banners[s.group.id]=true
			var anchor=world(s.pos,.215)
			var mark=GOLD if s.group.kind=="king" else c
			box("units",anchor,Vector3(.012,.20,.012),Color("614129"))
			var sign_x=-1 if s.team==0 else 1
			box("units",anchor+Vector3(sign_x*.047,.09,0),Vector3(.1,.06,.034),mark)
			box("units",anchor+Vector3(sign_x*.088,.09,0),Vector3(.015,.062,.037),GOLD if s.team==0 else Color("742d2a"))
			if s.team==1:
				box("units",anchor+Vector3(.11,.09,0),Vector3(.044,.025,.025),mark)
		if s.hp>0 and tracked:
			box("units",world(s.pos,0.012),Vector3(0.184,0.01,0.184),GOLD)
		var age = (sim.tick-s.last_hit)*sim.dt+after
		if show_effects and age<0.2:
			for i in 3:
				var pt = s.pos+Vector2.RIGHT.rotated(i*TAU/3+s.id)*age*0.6
				box("units",world(pt,0.12+age*0.62),Vector3.ONE*0.028,Color("fff299"))
		if s.attack>=0 and OX_EDGE.has(s.u.id): ox_strike(s,sim,after)
		if detailed and models.pose(s,sim,after):
			if s.hp>0: insignia(s.pos,s.team)
			continue
		if s.hp<=0:
			var k = 1-((sim.tick-s.death)*sim.dt+after)*2.5
			if k>0: box("units",world(s.pos,k*0.07),Vector3.ONE*k*0.14,c.darkened(0.4))
			continue
		if s.group.get("kind")=="king":
			box("units",world(s.pos,0.18),Vector3(0.17,0.072,0.17),GOLD)
		var h = 0.14+0.025*maxf(0,1-(sim.tick-s.attack)*0.35)
		box("units",world(s.pos,h/2),Vector3.ONE*h,Color.WHITE if sim.tick-s.last_hit<2 else c,atan2(s.facing.x,s.facing.y))
		box("units",world(s.pos+s.facing*0.077,0.09),Vector3(0.06,0.065,0.04),Color("ffdf8b"),atan2(s.facing.x,s.facing.y))
	if after>0.0: return
	for p in sim.shots:
		if show_effects: flight(p,sim)
		else:
			var f=float(sim.tick-p.fired)/(p.due-p.fired)
			box("units",world(p.start.lerp(sim.soldiers[p.b].pos,f),.15),Vector3.ONE*.04,GOLD)

func insignia(point,side):
	# A small team stripe leaves the feet and the ground shadow visible.
	var ink=Color("2680a0") if side==0 else Color("ac4935")
	box("units",world(point+Vector2(0,.068),.003),Vector3(.105,.005,.027),ink)
