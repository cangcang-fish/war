extends Node
# Uses actual battle models and clips. Opening the atlas never touches board or campaign state.
signal closed
const Book=preload("atlas_book.gd")
const Catalog=preload("../core/catalog.gd")
const SIDES="HOUE"
const CLIPS=["Move","Attack","Death"]
const ACTIONS=["行进","攻击","阵亡"]
var field
var ui
var db
var original=Catalog.new("original")
var show_sites=false
var current="H11"
var last_unit={}
var last_spell="M01"
var book=Book.new()
var gallery=false
var compare=false
var baseline=false
var spell=""
var action=0
var complete=false
var playing=true
var clock=0.0
var heading=-0.45
var view_transform
var view_size
var marker
var time_label
var rotating=false
var dais

func open(stage,hud,catalog):
	field=stage
	ui=hud
	# The atlas can show continent-only recruits even in a legacy campaign.
	# Keep both comparison catalogs private to avoid changing battle rosters.
	db=Catalog.new(catalog.profile)
	gallery=false
	compare=false
	baseline=false
	show_sites=db.enable_neutrals() and original.enable_neutrals()
	if not show_sites and current.begins_with("N"): current="H11"
	view_transform=field.camera.transform
	view_size=field.camera.size
	field.set_gallery(true)
	field.batches.ground.visible_instance_count=0
	field.road.hide()
	field.show()
	field.models.clear()
	field.camera.size=5.8
	if spell!="": choose_spell(spell)
	else: select(current)

func close():
	if is_instance_valid(dais):
		dais.hide()
		dais.queue_free()
		dais=null
	field.ox_wave.begin_frame()
	field.models.clear()
	field.batches.ground.visible_instance_count=field.batches.ground.get_meta("used")
	field.road.show()
	field.batches.units.visible_instance_count=0
	field.camera.transform=view_transform
	field.camera.size=view_size
	field.set_gallery(false)
	rotating=false
	closed.emit()

func select(code):
	spell=""
	if field.OX_EDGE.has(code)!=field.OX_EDGE.has(current):
		heading=.04 if field.OX_EDGE.has(code) else -.45
	current=code
	last_unit[code[0]]=code
	clock=0.0
	rotating=false
	field.models.clear()
	make_ui()
	advance(0)

func choose_race(index):
	if index==4 and not show_sites: return
	var side="N" if index==4 else SIDES[index]
	var fallback=db.site_defs[0].units[0] if index==4 else side+"11"
	var code=last_unit.get(side,fallback)
	select(code if db.units.has(code) else fallback)

func choose_action(i):
	gallery=true
	action=i
	clock=0.0
	playing=true
	make_ui()
	advance(0)

func toggle_count():
	complete=not complete
	select(current)

func toggle_play():
	playing=not playing
	make_ui()
	advance(0)

func choose_spell(code):
	spell=code
	last_spell=code
	if gallery: field.models.clear()
	gallery=false
	rotating=false
	compare=false
	make_ui()

func toggle_gallery():
	gallery=not gallery
	if not gallery: field.models.clear()
	rotating=false
	make_ui()
	if gallery: advance(0)

func toggle_compare():
	compare=not compare
	baseline=false
	make_ui()

func toggle_baseline():
	baseline=not baseline
	make_ui()

func make_ui():
	ui.clean()
	book.render(self)
	field.image.visible=gallery
	if gallery: platform()
	elif is_instance_valid(dais): dais.hide()

func make_dais():
	# One reusable stand in the isolated model viewport. The cap receives the
	# model's shadow and the metal steps stay clear of the tracked strike point.
	dais=Node3D.new()
	field.stage.add_child(dais)
	for layer in [[1.,-.24,.10,"101c30"],[.987,-.175,.042,"c79751"],[.97,-.113,.09,"132136"],[.963,-.063,.026,"f2c477"],[.942,-.032,.043,"263b51"]]:
		var piece=MeshInstance3D.new()
		var mesh=CylinderMesh.new()
		mesh.radial_segments=48
		mesh.rings=0
		mesh.top_radius=layer[0]
		mesh.bottom_radius=layer[0]
		mesh.height=layer[2]
		var material=StandardMaterial3D.new()
		material.albedo_color=Color(layer[3])
		material.roughness=.74
		mesh.material=material
		piece.mesh=mesh
		piece.position.y=layer[1]
		dais.add_child(piece)

func platform():
	var group=complete and db.units[current].tier>0
	if not is_instance_valid(dais): make_dais()
	dais.show()
	field.camera.size=6.5 if group else 5.8
	field.camera.rotation_degrees.x=-46 if group else -30
	var focus=0.38 if group else 0.75
	if db.units[current].get("airborne",false): focus=.38 if group else .78
	# The lifted axe adds almost a full body length to the minotaur's reach.
	var center_x=0.0
	if field.OX_EDGE.has(current):
		focus=0.36 if complete else .71
		center_x=.12 if complete else .26
		field.camera.size=6.7 if complete else 6.15
	field.camera.position=Vector3(center_x,focus,0)+field.camera.basis.z*12
	field.batches.units.visible_instance_count=0
	var radius=1.78 if group else 1.43
	if field.OX_EDGE.has(current): radius=1.91 if group else 1.69
	dais.scale=Vector3(radius,1,radius)
	dais.position.x=center_x
	for i in 48:
		var angle=i*TAU/48.
		var major=i%4==0
		var offset=Vector3(sin(angle),0,cos(angle))*radius*(.831 if major else .871)
		var dims=Vector3(.034 if major else .017,.008,(.14 if major else .06)*radius)
		field.box("units",offset+Vector3(center_x,-.008,0),dims,Color("efcb85") if major else Color("be9461"),angle)
	if not field.models.prepare(current):
		field.box("units",Vector3(0,.65,0),Vector3.ONE*1.3,ui.ICE)

func advance(delta):
	# A card or comparison only needs the illustration, never a hidden 3D squad.
	if not gallery: return
	field.ox_wave.begin_frame()
	if not field.models.prepare(current): return
	var meta=field.models.manifest[current]
	var clip=CLIPS[action]
	var length=meta.seconds[clip]
	if playing: clock=fmod(clock+delta,length+(0.7 if action==2 else 0.0))
	var t=minf(clock,length)
	var n=int(db.units[current].count) if complete else 1
	var width=ceili(sqrt(n))
	var rows=ceili(float(n)/width)
	var gap=2.65/width
	var size=gap/0.24 if complete else 9.7
	if db.units[current].tier==0:
		size=9.7*.093/meta.scale
	if current.begins_with("N"):
		size=4.3 if current=="N11" else (gap/0.25 if complete else 10.5)
	if field.OX_EDGE.has(current):
		size=gap/0.46 if complete else 5.65
	var air=db.units[current].get("airborne",false)
	var altitude=0.
	if air:
		# Air meshes are rooted at body center and use their actual wingspan in cells.
		size=(gap*.81 if complete else 1.92)/meta.width
		altitude=maxf(meta.low*size,.75 if complete else 1.23)
		if action==2:
			altitude=lerpf(altitude,.25*meta.height*size,smoothstep(.06,.88,t/length))
	for i in n:
		var row=int(i/width)
		var cols=mini(width,n-row*width)
		var p=Vector3(i%width-(cols-1)*0.5,0,row-(rows-1)*0.5)*gap
		p.y=altitude
		field.models.draw_model(i,current,p,heading,clip,t,size)
		if action==1 and field.show_effects and field.OX_EDGE.has(current):
			var center=field.ox_center(current,p,heading,size)
			field.ox_wave.impact(center,t-meta.hit,size*.204,i)
	marker.position.x=440+556*t/length
	time_label.text="%.2f / %.2f 秒"%[t,length]
	if action==1: time_label.text+=("      发射标记 %.2f 秒" if air else "      命中标记 %.2f 秒")%meta.hit

func handle(event):
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_ESCAPE:
			if gallery: toggle_gallery()
			elif compare: toggle_compare()
			else: close()
		elif event.keycode==KEY_SPACE and gallery: toggle_play()
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		rotating=gallery and event.pressed and Rect2(335,180,770,504).has_point(event.position-ui.panel.position)
	elif event is InputEventMouseMotion and rotating:
		if not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			rotating=false
			return
		heading+=event.relative.x*0.01
		advance(0)

