extends Node3D

const GOLD = Color("ffe684")
const BLUE = Color("20baf1")
const RED = Color("f65033")
var models = preload("models.gd").new()
var detailed = true
var health_bars = false
var show_effects = true
var highlight = -1
var batches = {}
var cube = BoxMesh.new()
var mat = StandardMaterial3D.new()
var camera = Camera3D.new()

func _ready():
	add_child(models)
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.92
	cube.material = mat
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 7.5
	camera.rotation_degrees.x = -65
	camera.position = Vector3(3.5,0,3.45)+camera.basis.z*14
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52,-38,0)
	sun.light_energy = 1.1
	sun.light_color = Color("fff0d8")
	sun.shadow_enabled = true
	add_child(sun)
	var env = Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e3efff")
	env.ambient_light_energy = 0.65
	camera.environment = env
	build("ground",12000)
	build("units",2048)
	terrain()
	batches.ground.set_meta("used",batches.ground.visible_instance_count)

func build(key,amount):
	var batch = MultiMeshInstance3D.new()
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = cube
	mm.instance_count = amount
	mm.visible_instance_count = 0
	batch.multimesh = mm
	add_child(batch)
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

func sync(sim,after=0.0):
	batches.units.visible_instance_count = 0
	if not sim.running:
		var preview_id=-1
		for k in sim.slots:
			var group = sim.slots[k]
			var center = Vector2(-0.5,k-48+0.5) if k>=48 else Vector2(k%8+0.5,(k>>3)+0.5)
			var n = group.hp.size()
			var width = ceili(sqrt(n))
			for i in n:
				var row=int(i/width)
				var cols=mini(width,n-row*width)
				var point = center+Vector2(i%width-(cols-1)*0.5,row-(ceili(float(n)/width)-1)*0.5)*0.19
				preview_id-=1
				if detailed and models.preview(preview_id,group.code,point,group.team):
					box("units",world(point,0.008),Vector3(0.14,0.01,0.14),BLUE if group.team==0 else RED)
					continue
				var h = 0.24 if group.kind=="king" else 0.13
				box("units",world(point,h/2),Vector3.ONE*h,GOLD if group.kind=="king" else (BLUE if group.team==0 else RED))
		return
	for flash in sim.flashes:
		if not show_effects: break
		var age = (sim.tick-flash[1])*sim.dt
		if age>0.18: continue
		for j in 16:
			var offset = sin(j*2.7+sim.tick)*0.05
			box("units",world(flash[0]+Vector2(offset,0),0.065*j),Vector3(0.067,0.086,0.034),GOLD if j%3 else Color.WHITE)
		for side in [-1,1]:
			box("units",world(flash[0]+Vector2(0.46*side,0),0.015),Vector3(0.026,0.02,0.91),GOLD)
			box("units",world(flash[0]+Vector2(0,0.46*side),0.015),Vector3(0.91,0.02,0.026),GOLD)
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
		if detailed and models.pose(s,sim,after):
			if s.hp>0: box("units",world(s.pos,0.008),Vector3(0.15,0.01,0.15),c)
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
