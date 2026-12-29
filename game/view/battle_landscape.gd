extends Node3D

# A single static mesh for the verges and gun emplacement. Reuse the map
# art for the actual keep, with its own materials and no selection pedestal.
const Batch=preload("landscape_mesh.gd")
const Fort=preload("landmark.gd")
# road, vegetation, canopy, earthworks, sunlight, mist
const LAND={
	"H":["ae9065","818344","627332","74654f","ffd89e","8996ac"],
	"O":["ac704f","944f30","9b4726","9c6249","ffbf80","c08567"],
	"E":["7b8162","317353","267052","4b6661","ffedbd","6cafac"],
	"U":["807088","565978","4f415e","554862","b8caff","9181b9"]
}
# stone, trim, cloth
const KEEP={
	"H":["a69d87","e8b663","2952a1"],"O":["7a4334","e39344","a6271b"],
	"E":["b4bba1","ffe1a1","117860"],"U":["493c57","95a4b6","743386"]
}
var scenery=MeshInstance3D.new()
var palette=StandardMaterial3D.new()
var soil=ShaderMaterial.new()
var road
var decorations=[]
var keep
var gun=Node3D.new()
var nozzle=Vector3.ZERO
var origin=Vector3.ZERO
var key=[]
var location
var rng=RandomNumberGenerator.new()
var grove
var stone
var leaves
var bank=MeshInstance3D.new()
var sky=Color("ffcd8a")

func setup(field):
	add_child(scenery)
	add_child(gun)
	# Same world-space soil falloff under the back and foreground scenery.
	var ground=PlaneMesh.new()
	ground.size=Vector2(55.,40.)
	ground.material=soil
	bank.mesh=ground
	bank.position=Vector3(5.,-.035,3.)
	add_child(bank)
	bank.hide()
	palette.vertex_color_use_as_albedo=true
	palette.vertex_color_is_srgb=true
	palette.roughness=.85
	palette.cull_mode=BaseMaterial3D.CULL_DISABLED
	soil.shader=preload("field_soil.gdshader")
	soil.set_shader_parameter("stone",field.road_surface)
	soil.set_shader_parameter("cloud",field.atmosphere.grade.get_shader_parameter("cloud"))
	for mesh in field.road.find_children("*","MeshInstance3D",true,false):
		if mesh.name=="Causeway": road=mesh
		else: decorations.append(mesh)
	for node in field.road.get_children():
		if node is OmniLight3D: decorations.append(node)

func dress(field,site):
	var state=[site.land,site.terrain,site.keep,site.level,site.defender,field.wide]
	if key==state:
		if location!=site:
			location=site
			gun.position=origin
			if site.defender>=0: aim(Vector2(5.5 if field.wide else 4.,3.))
		return
	location=site
	key=state
	var active=site.land!=""
	var town=site.defender>=0
	var fx=field.atmosphere
	var finish=Color(KEEP[site.keep][0]).lightened(.22) if town else Color.WHITE
	fx.host.dress(site,finish)
	fx._place_beacons()
	fx.camp.visible=not active
	for prop in decorations: prop.visible=not active
	if road: road.material_override=soil if active else null
	gun.visible=town
	scenery.visible=active
	bank.visible=active
	if keep:
		remove_child(keep)
		keep.queue_free()
		keep=null
	sky=Color("ffcd8a")
	fx.grade.set_shader_parameter("horizon",Color("bc9175"))
	if not active: return
	var colors=LAND[site.land]
	var wet=site.terrain in ["ford","bridge"]
	var farm=site.terrain=="farm"
	soil.set_shader_parameter("soil",Color(colors[0]))
	soil.set_shader_parameter("verge",Color(colors[1]).lerp(Color("ba9646"),.48) if farm else Color(colors[1]))
	soil.set_shader_parameter("paving",1. if town else 0.)
	soil.set_shader_parameter("damp",1. if wet else 0.)
	sky=Color(colors[4])
	fx.grade.set_shader_parameter("horizon",Color(colors[5]))
	if fx.running: fx.sun.light_color=sky
	leaves=Color(colors[2])
	stone=Color(colors[3]).darkened(.22)
	rng.seed=399+site.terrain.hash()+site.land.unicode_at(0)
	grove=Batch.new()
	var width=11. if field.wide else 8.
	# The ridge is well behind the playable lanes.
	for i in 34:
		var p=Vector2(-15.+i*1.23,rng.randf_range(-5.,-3.))
		grove.cone(p,-1.32,rng.randf_range(1.6,2.3),.37,rng.randf_range(2.44,3.94),stone.lerp(Color("263044"),.58),7,i)
	# Vary the density of the tree line across the back of the field.
	for i in 170:
		var x=rng.randf_range(-5.,width+5.)
		var z=rng.randf_range(-2.31,-.55)+sin(x*1.53)*.17
		var height=rng.randf_range(.34,.98)*(.76+.24*cos(x*2.61))
		var base=leaves.lerp(stone,rng.randf()).darkened(.42)
		grove.cone(Vector2(x,z),-.076,height*.83,height*.43,height*.78,base,7,i)
		_tuft(Vector2(x,z+.18),height*.91,base.lightened(.058))
	for i in 126:
		var p=Vector2(rng.randf_range(-11.,width+11.),rng.randf_range(-3.9,-1.5 if town else -.69))
		_tree(p,rng.randf_range(.45,1.62),site.land)
	for side in 2:
		var edge=side*width
		var outward=side*2.-1.
		for i in 115:
			var z=rng.randf_range(-1.35,8.6)
			var clear=2.34 if side==site.defender and z<3.85 else .77
			var x=edge+outward*rng.randf_range(clear,8.2)
			var p=Vector2(x,z)
			var h=rng.randf_range(.37,1.72)*minf(1.,absf(x-edge)*.68)
			if site.terrain=="hill" or i%5==0:
				grove.cone(p,-.13,.69*h,.29*h,.78*h,stone.lightened(.04*(i%4)),6,z)
			elif not wet or i%3==1:
				_tree(p,h*(1.29 if site.terrain=="forest" else 1.),site.land)
		for i in 75:
			var p=Vector2(edge+outward*rng.randf_range(.26,1.97),rng.randf_range(-.23,7.))
			if side==site.defender and p.y<3.06: continue
			_scrub(p,site.terrain)
	# A dark bank of low clustered shrubs frames the HUD without crossing
	# the front row. Break up the silhouette with gaps, not a ring of stones.
	for i in 107:
		var x=rng.randf_range(-3.,width+3.)
		var p=Vector2(x,rng.randf_range(6.35,8.74) if i%2 else rng.randf_range(-1.,-.16))
		_scrub(p,site.terrain)
	for i in 210:
		var x=rng.randf_range(-5.,width+5.)
		var z=rng.randf_range(7.04,10.53)+.28*sin(x*1.69)
		var h=(z-6.54)*rng.randf_range(.12,.42)
		var hue=leaves.lerp(stone,rng.randf()).darkened(.73)
		if i%3==0:
			grove.cone(Vector2(x,z),-.16,h*.82,h*.41,h*.78,hue,7,i)
		_tuft(Vector2(x,z-.21),h*1.16,hue)
		if i%3: _tuft(Vector2(x+.24,z),h*.82,hue.lerp(leaves,.16))
	if wet: _crossing(site.terrain,width)
	if town: _castle(site,width)
	scenery.mesh=grove.commit(palette)
	grove=null

func _crossing(tile:String,width:float):
	# Water and abutments flank the battlefield. They are never obstacles.
	for side in 2:
		var center=Vector2(width*.5,6.95 if side else -.96)
		grove.box(center,-.07,width+1.6,1.25,.068,Color("275259"))
		for i in 63:
			var p=center+Vector2(rng.randf_range(-width*.5,width*.5),rng.randf_range(-.53,.53))
			grove.box(p,.0,rng.randf_range(.08,.4),.022,.011,Color("5d8e91"),.04*sin(i))
		if tile=="ford": continue
		for i in 62:
			var p=center+Vector2((i-30.5)*.22,-.11)
			grove.box(p,.036,.21,.74,.056,Color("684934"),.018*sin(i))
			if i%3==0:
				grove.box(p,.0,.097,.097,.28,Color("49342c"))
		grove.box(center,.19,13.58,.063,.069,Color("835a38"))

func _tree(p:Vector2,h:float,race:String):
	var bark=Color("493229")
	var leaf=leaves.darkened(.19).lerp(Color("b3a84b"),rng.randf_range(.0,.17)).darkened(rng.randf_range(.0,.33))
	grove.cone(p,-.08,h*.097,h*.034,h*.65,bark,5)
	if race=="U":
		for i in 4:
			var v=Vector2.from_angle(p.x+1.92*i)*h
			var a=Vector3(p.x,h*.31,p.y)
			var b=a+Vector3(v.x*.23,h*(.24+.036*i),v.y*.23)
			var c=b+Vector3(v.x*.025,h*.22,v.y*.025)
			grove.triangle(a,b,a+Vector3(.031,.09,.036),bark)
			grove.triangle(b,c,b+Vector3(.021,.04,.02),stone)
		if p.x>roundf(p.x): return
	if race=="E" or race=="O":
		for i in 4:
			var q=p+Vector2.from_angle(i*2.23+p.y)*.175*h if i<3 else p
			var height=h*(.39+i*.089)
			grove.cone(q,height,.21*h,.31*h,.19*h,leaf,7,i)
			grove.cone(q,height+h*.19,.31*h,.08*h,.21*h,leaf.lightened(.052),7,i)
	else:
		for i in 5:
			var center=p+Vector2.from_angle(i*1.93)*.034*h
			grove.cone(center,(.16+.145*i)*h,(.36-.052*i)*h,0.,.416*h,leaf.lightened(.018*i),8,p.y+i)
			if i<3:
				var tip=center+Vector2.from_angle(p.x+i*2.04)*h*(.23-.04*i)
				grove.cone(tip,(.13+.145*i)*h,h*.143,0.,h*.22,leaf,6,i)

func _tuft(p:Vector2,h:float,hue:Color):
	for i in 11:
		var dir=Vector2.from_angle(2.4*i)
		var v=Vector3(p.x,0.,p.y)
		var side=Vector3(-dir.y,0.,dir.x)*h*.084
		var end=v+Vector3(dir.x*h*.61,h*(.69+.34*sin(i*7.53)),dir.y*h*.61)
		grove.triangle(v+side,v-side,end,hue.lightened(.021*(i%3)))

func _scrub(p:Vector2,tile:String):
	var r=rng.randf_range(.024,.127)
	grove.cone(p,-.043,r*1.28,r*.64,r*1.08,stone.darkened(.16),6,p.y)
	if tile=="hill": return
	_tuft(p,r*2.32,leaves.darkened(.18))
	var tint=Color("d7ab57") if tile=="farm" else leaves.lightened(.084)
	for i in 4:
		var q=p+Vector2.from_angle(i*1.59)*r
		var h=r*(1.21+.28*i)
		var v=Vector3(q.x,0.,q.y)
		grove.triangle(v,v+Vector3(.04,.0,.03),v+Vector3(.072*sin(p.x+i),h,.032),tint)
		if tile=="farm": grove.cone(q,h-.05,.023,.014,.094,tint.lightened(.22),4)

func _castle(site,width:float):
	var dir=site.defender*2.-1.
	var edge=site.defender*width
	var swatch=KEEP[site.keep]
	var masonry=Color(swatch[0]).darkened(.4)
	var bronze=Color(swatch[1])
	var cloth=Color(swatch[2])
	keep=Fort.new()
	keep.build(site.keep,site.defender,true)
	keep.broad_walls(site.level,"")
	# The map uses self-lit landmarks. Let the field lights and the
	# battery's flash illuminate the keep and its attached towers here.
	var facing=palette.duplicate()
	facing.vertex_color_is_srgb=false
	facing.albedo_color=Color(.71,.72,.78)
	keep.keep.material_override=facing
	for child in keep.keep.get_children():
		if child is MeshInstance3D: child.material_override=facing
	keep.keep.get_parent().get_node("Base").hide()
	keep.scale=Vector3.ONE*[0.,1.26,1.17,.93,.965,1.][site.level]
	keep.position=Vector3(edge+1.04*dir,-.136,.78)
	if site.level<=2: keep.position+=Vector3(0.,.042,.20)
	keep.rotation.y=-dir*.48
	add_child(keep)
	# Forward battery with bevelled courses, heraldic panels and crenels.
	var p=Vector2(edge+.575*dir,2.54)
	grove.cone(p,-.08,.59,.45,.55,masonry.darkened(.28),10)
	for layer in 3:
		grove.cone(p,.105+.138*layer,.558-.036*layer,.55-.036*layer,.046,masonry,10)
	grove.cone(p,.434,.50,.54,.095,masonry,10)
	grove.cone(p,.528,.532,.53,.034,bronze.darkened(.33),10)
	grove.cone(p,.562,.404,.395,.01,Color("35272a"),10)
	for i in 10:
		var a=(i+.5)*TAU/10.
		var offset=Vector2.from_angle(a)
		if offset.x*dir<-.72: continue
		grove.box(p+offset*.451,.54,.103,.181,.15,masonry,a)
		if i%2==0:
			grove.box(p+offset*.503,.21,.028,.124,.21,cloth,a)
			grove.box(p+offset*.522,.30,.022,.068,.043,bronze,a)
	origin=Vector3(p.x,.756,p.y)
	for child in gun.get_children(): child.queue_free()
	gun.position=origin
	# Local -Z is the bore axis. Only the barrel turns on its trunnion.
	for spec in [[.098,.074,.58,.125,"292731"],[.105,.105,.061,-.05,swatch[1]],
			[.09,.09,.052,.179,swatch[1]],[.096,.096,.076,.393,swatch[1]],[.069,.069,.019,.427,"171524"]]:
		var node=MeshInstance3D.new()
		var tube=CylinderMesh.new()
		tube.radial_segments=12
		tube.bottom_radius=spec[0]
		tube.top_radius=spec[1]
		tube.height=spec[2]
		var mat=StandardMaterial3D.new()
		mat.albedo_color=Color(spec[4])
		mat.metallic=.4
		mat.roughness=.38
		tube.material=mat
		node.mesh=tube
		node.rotation.x=-PI*.5
		node.position.z=-spec[3]
		gun.add_child(node)
	for k in [-1.,1.]:
		grove.box(p+Vector2(0.,k*.126),.56,.24,.082,.236,bronze.darkened(.38))
	aim(Vector2(width*.5,3.))

func aim(point:Vector2):
	var direction=Vector3(point.x-origin.x,0.,point.y-origin.z).normalized()
	gun.basis=Basis.looking_at(direction+Vector3.UP*.45,Vector3.UP)
	nozzle=origin-gun.basis.z*.434
