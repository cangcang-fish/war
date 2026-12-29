extends Control

const Terrain=preload("hex_landscape.gd")
const Art=preload("regalia.gd")
const Marks=preload("map_camera_marks.gd")
const HUD=preload("hud.gd")
const Grid=preload("../core/map/hex_grid.gd")
const Raids=preload("../core/map/hex_raids.gd")
const SLOPE=.66913060636
const GOLD=Color("ffdc83")
const BLUE=Color("85ddff")
const RED=Color("ff8665")
const MINT=Color("8dfbc9")
const INK=Color("0e1728")
const TYPES={farm="农田",plain="平原",city="城门",forest="森林",hill="丘陵",sea="深水",river="河流",bridge="桥梁",ford="浅滩",mountain="山脉",volcano="火山"}
var viewport=SubViewport.new()
var terrain=Terrain.new()
var lens=Camera3D.new()
var picture=TextureRect.new()
var app
var w
var camera={}
var routes={}
var pins=[]
var planning=false
var hot=-1
var target=-1
var tracking=-1
var dragging=false
var down=false
var start=Vector2.ZERO
var clock=0.
var tick=0.
var models={}
var font
var p
var march=[]
var marching_id=-1
var moving=false
var anim=0.

func _ready():
	clip_contents=true
	mouse_filter=Control.MOUSE_FILTER_STOP
	viewport.world_3d=World3D.new()
	viewport.gui_disable_input=true
	viewport.msaa_3d=Viewport.MSAA_2X
	add_child(viewport)
	viewport.add_child(terrain)
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.rotation_degrees=Vector3(-42,0,0)
	lens.near=5
	lens.far=3400
	viewport.add_child(lens)
	lens.current=true
	picture.mouse_filter=Control.MOUSE_FILTER_IGNORE
	picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	picture.show_behind_parent=true
	picture.texture=viewport.get_texture()
	add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_exited.connect(_leave)
	resized.connect(_project)
	get_viewport().size_changed.connect(_project)
	get_window().focus_exited.connect(_leave)

func bind(game):
	app=game
	camera=game.map_camera
	font=app.ui.font
	p=game.w.parties[game.w.player]
	if w==null:
		w=game.w
		terrain.build(w,camera.get("detail",true))
		if not camera.has("focus"):
			camera.focus=_world(p.king_hex)
			camera.zoom=2.95
	else: terrain.sync_cities(w)
	w.unified=-1
	if not camera.get("motion",true): terrain.skip_transition()
	planning=camera.get("plan",false) and p.counter<0
	target=camera.get("target",-1) if app.tab==5 else -1
	tracking=camera.get("track",-1)
	routes=w.paths_for(w.player)
	hot=-1
	_sync_units()
	_project()

func _world(k):
	var pt=terrain.center(k)
	return Vector2(pt.x,pt.z)

func _fit():
	return minf((size.x-100.)/terrain.extent.x,(size.y-90.)/(terrain.extent.y*SLOPE))

func _project():
	if not w or size.y<1 or not camera.has("zoom"): return
	camera.zoom=clampf(camera.zoom,_fit(),4.6)
	var bounds=terrain.extent*.5
	var limit=(bounds-size/Vector2(2.,2.*SLOPE)/camera.zoom+Vector2(54.,90.)).max(Vector2.ZERO)
	camera.focus=camera.focus.clamp(terrain.origin-limit,terrain.origin+limit)
	var ratio=clampf(get_viewport().get_visible_rect().size.y/900.,1.,1.6)
	viewport.size=Vector2i((size*ratio).round())
	lens.size=size.y/camera.zoom
	lens.position=Vector3(camera.focus.x,0,camera.focus.y)+lens.basis.z*1620.
	terrain.set_detail(camera.get("detail",true),camera.zoom>1.45)
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	queue_redraw()

func _screen(pos):
	return (pos-camera.focus)*Vector2(1.,SLOPE)*camera.zoom+size*.5

func at(k):
	return _screen(_world(k))

func _unproject(pos):
	return (pos-size*.5)/Vector2(1.,SLOPE)/camera.zoom+camera.focus

func _poly(k):
	var poly=PackedVector2Array()
	for pt in terrain.corners(k): poly.append(_screen(Vector2(pt.x,pt.z)))
	return poly

func _pick(pos):
	for item in pins:
		if item[0].has_point(pos): return item[1]
	var flat=_unproject(pos)
	var row=roundi(flat.y/36.373)
	var m=w.map_snapshot
	for r in range(maxi(0,row-1),mini(row+2,m.height)):
		var x=roundi(flat.x/42.-.5*(r&1))
		var id=r*m.width+x
		if x>=0 and x<m.width and Geometry2D.is_point_in_polygon(pos,_poly(id)): return id
	return -1

func _leave():
	down=false
	dragging=false
	hot=-1
	queue_redraw()

func _gui_input(event):
	if not w or app.mode!="map" or app.options or moving: return
	if event is InputEventMouseButton:
		var key=event.button_index
		if event.pressed and key in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var old=_unproject(event.position)
			camera.zoom=clampf(camera.zoom*(1.16 if key==MOUSE_BUTTON_WHEEL_UP else 1./1.16),_fit(),4.6)
			camera.focus+=old-_unproject(event.position)
			_project()
		elif event.pressed and key==MOUSE_BUTTON_RIGHT:
			plan(false)
			app.close_panel()
		elif key==MOUSE_BUTTON_LEFT:
			if event.pressed:
				start=event.position
				down=true
				dragging=false
			else:
				var click=down and not dragging
				_leave()
				if click:
					var k=_pick(event.position)
					if k==p.king_hex and (p.king<0 or event.position.y<at(k).y-32):
						plan(not planning)
						app.close_panel()
					elif k>=0 and k==w.map_snapshot.lair: app.open_lair()
					else: app.hex_click(k)
	elif event is InputEventMouseMotion:
		if down and start.distance_to(event.position)>5: dragging=true
		if dragging:
			camera.focus-=event.relative/Vector2(1.,SLOPE)/camera.zoom
			hot=-1
			_project()
		else:
			var k=_pick(event.position)
			if hot!=k:
				hot=k
				queue_redraw()

func plan(value):
	camera.plan=value
	planning=value
	camera.track=-1
	tracking=-1
	queue_redraw()

func center_cell(cell):
	camera.focus=_world(cell)
	camera.zoom=maxf(camera.zoom,2.75)
	_project()

func overview():
	camera.focus=terrain.origin
	camera.zoom=_fit()
	_project()

func stop_motion():
	terrain.still()
	terrain.skip_transition()
	_project()

func toggle_detail():
	camera.detail=not camera.get("detail",true)
	_project()

func _model(key,code,cell,off,height):
	var library=app.field.models
	if not library.prepare(code): return
	var meta=library.manifest[code]
	var model=library.templates[code].instantiate()
	viewport.add_child(model)
	model.scale=Vector3.ONE*height/maxf(.4,meta.height)
	model.rotation_degrees.y=meta.yaw-59.
	model.position=terrain.center(cell)+off
	var animator=model.find_child("AnimationPlayer",true,false)
	if animator:
		animator.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		if animator.has_animation("Move"):
			animator.play("Move")
			animator.seek(.17,true)
	models[key]=[model,off,animator]

func _sync_units():
	for item in models.values():
		item[0].visible=false
		item[0].queue_free()
	models.clear()
	for i in w.parties.size():
		var party=w.parties[i]
		if party.out or party.king>=0: continue
		_model("k%d"%i,w.cfg.codes[i]+"K",party.king_hex,Vector3.ZERO,21.)
		for j in mini(2,party.army.size()):
			_model("g%d.%d"%[i,j],party.army[j].code,party.king_hex,Vector3(-9+18*j,0,5),13.)
	for a in w.hex.armies:
		var city=w.map_snapshot.cells[a.cell].city>=0
		for j in mini(3,a.troops.size()):
			_model("a%d.%d"%[a.id,j],a.troops[j].code,a.cell,Vector3((j-1)*8,0,(14 if city else 0)+4*(j%2)),14.)

func play_path(steps):
	march=steps
	anim=0.
	moving=steps.size()>1 and camera.get("motion",true)
	if not moving: return
	var key="k%d"%w.player
	if not models.has(key): _model(key,w.cfg.codes[w.player]+"K",steps[0],Vector3.ZERO,21.)
	moving=models.has(key)

func watch_column(id,steps):
	marching_id=id
	march=steps
	anim=0.
	moving=true
	camera.zoom=2.7

func _process(delta):
	if not w: return
	tick+=delta
	clock+=delta
	if moving:
		anim=minf(march.size()-1,anim+delta*4.6)
		var i=mini(int(anim),march.size()-2)
		var a=terrain.center(march[i])
		var dest=terrain.center(march[i+1])
		var pos=a.lerp(dest,anim-i)
		terrain.follow_unit(pos)
		var team=["k%d"%w.player,"g%d.0"%w.player,"g%d.1"%w.player]
		if marching_id>=0: team=["a%d.0"%marching_id,"a%d.1"%marching_id,"a%d.2"%marching_id]
		for key in team:
			if not models.has(key): continue
			var unit=models[key]
			unit[0].position=pos+unit[1]
			if unit[2]: unit[2].advance(delta)
		camera.focus=Vector2(pos.x,pos.z)
		_project()
		if anim>=march.size()-1:
			moving=false
			if marching_id<0: app.hex_arrived()
			else:
				marching_id=-1
				app.hex_after_watch()
		return
	if tick<.055 or not camera.get("motion",true): return
	tick=0.
	var span=size/Vector2(1.,SLOPE)/camera.zoom
	terrain.idle(clock,Rect2(camera.focus-span*.5,span).grow(90.))
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE

func _txt(pos,caption,px,tint=HUD.PALE):
	var wide=font.get_string_size(caption,0,-1,px).x
	var loc=(pos+Vector2(-wide*.5,px*.35)).round()
	draw_string_outline(font,loc,caption,0,-1,px,3,INK)
	draw_string(font,loc,caption,0,-1,px,tint)

func _badge(pos,caption,col,icon="",px=16):
	var width=font.get_string_size(caption,0,-1,px).x+18+(24 if icon else 0)
	var box=Rect2(pos-Vector2(width,px+12)*.5,Vector2(width,px+12))
	Art.plate(self,box,Color("1b3046"),INK,col,5,1.4)
	if icon: Art.emblem(self,icon,Vector2(box.position.x+16,pos.y),.6,col)
	_txt(pos+Vector2(11 if icon else 0,0),caption,px)
	return box

func _ring(k,ink,alpha):
	var poly=_poly(k)
	draw_colored_polygon(poly,Color(ink,alpha))
	poly.append(poly[0])
	draw_polyline(poly,ink,2.,true)

func _reach():
	var active={}
	for k in routes:
		if routes[k].cost<=p.ap: active[k]=true
	for k in active:
		var poly=_poly(k)
		draw_colored_polygon(poly,Color(MINT,.07))
		for i in 6:
			if active.has(terrain._across(w.map_snapshot.cells[k],i)): continue
			draw_line(poly[i],poly[(i+1)%6],Color("143d34"),4.,true)
			draw_line(poly[i],poly[(i+1)%6],MINT,2.,true)
		if k==p.king_hex: continue
		var loc=at(k)
		if routes[k].hostile:
			Art.emblem(self,"swords",loc+Vector2(20,-20),.88,RED)
		if camera.zoom>1.7 and camera.get("costs",false):
			var y=-17 if w.map_snapshot.cells[k].city>=0 else 0
			_badge(loc+Vector2(0,y),str(routes[k].cost),MINT,"ap",14)

func _route(k):
	var route=routes[k]
	var prev=at(p.king_hex)
	var paid=0
	var stop=p.king_hex
	for id in route.path:
		var here=at(id)
		var fee=w.map_snapshot.cells[id].cost
		paid+=fee
		var fits=paid<=p.ap
		if fits:
			stop=id
			_ring(id,GOLD,.18)
		draw_dashed_line(prev,here,INK,4.,9.,true)
		draw_dashed_line(prev,here,GOLD if fits else Color("d7d1c5"),2.,9.,true)
		if camera.zoom>1.4 and fits:
			_badge(here+Vector2(0,23),str(fee),GOLD,"ap",14)
		prev=here
	if stop!=k: _badge(at(stop)-Vector2(0,18),"本轮止步",GOLD,"flag",14)
	_ring(k,RED if route.hostile else GOLD,.18)

func _draw():
	if not w or not is_inside_tree(): return
	pins=[]
	var near=camera.zoom>1.68
	var rect=Rect2(Vector2.ZERO,size).grow(70)
	if near:
		for t in w.map_snapshot.cells:
			if t.cost==0 or not rect.has_point(at(t.id)): continue
			var poly=_poly(t.id)
			poly.append(poly[0])
			draw_polyline(poly,Color("ffe9ad24"),1.,true)
			if t.cost==2:
				for dx in [-5,5]: Art.emblem(self,"ap",at(t.id)+Vector2(dx,-21),.34,Color("ffea98"))
	if planning and not moving: _reach()
	var chosen=target if target>=0 else (hot if planning and app.tab<0 else -1)
	if not dragging and not moving and chosen>=0 and chosen!=p.king_hex:
		if routes.has(chosen): _route(chosen)
		else: _ring(chosen,RED,.26)
	for a in w.hex.armies:
		if a.id!=tracking and a.cell!=hot and (a.victim!=w.player or planning or a.returning): continue
		var prev=at(a.cell)
		for k in a.path:
			draw_dashed_line(prev,at(k),INK,5.,9.,true)
			draw_dashed_line(prev,at(k),RED if not a.returning else BLUE,2.8,9.,true)
			prev=at(k)
	for c in w.cities:
		var pos=at(c.cell)
		if not rect.has_point(pos): continue
		var col=BLUE if c.owner==w.player else (GOLD if c.owner<0 else (MINT if c.owner==p.ally else RED))
		if near or camera.get("legend",false):
			var caption=c.name+"  "+str(c.level)
			var box=_badge(pos+Vector2(0,camera.zoom*10.),caption,col,("shield" if c.owner in [w.player,p.ally] else "swords") if c.owner>=0 else "castle",16 if near else 13)
			pins.append([box,c.cell])
		else:
			Art.gem(self,pos,9,col)
			_txt(pos,str(c.level),12)
	for id in terrain.habitats:
		var site=terrain.habitats[id]
		var pin=_screen(Vector2(site.position.x,site.position.z))
		if near:
			var box=_badge(pin-Vector2(0,26),"龙巢" if id<0 else w.site_at(id).name,GOLD,"",13)
			pins.append([box,w.map_snapshot.lair if id<0 else w.cities[id].cell])
	for i in w.parties.size():
		var side=w.parties[i]
		if side.out: continue
		var pos=at(side.king_hex)
		if i==w.player and moving and marching_id<0: pos=_screen(Vector2(models["k%d"%i][0].position.x,models["k%d"%i][0].position.z))
		if side.king>=0 and side.ally>=0 and w.parties[side.ally].king==side.king: pos.x+=39 if i<side.ally else -39
		var col=BLUE if i==w.player else (MINT if i==p.ally else RED)
		var top=pos-Vector2(0,clampf(camera.zoom*24.,27.,96.))
		if near:
			for c in w.cities:
				if top.distance_to(at(c.cell)+Vector2(0,camera.zoom*10.))<67: top.x+=76
		if side.king<0: Marks.ring(self,pos,13.*camera.zoom,SLOPE,col,i==w.player)
		if near:
			var tag=_badge(top,w.cfg.races[i],col,"",15)
			pins.push_front([tag.grow(12),side.king_hex])
		var emblem_at=top-Vector2(0,23 if near else 0)
		draw_circle(emblem_at,16. if near else 12.,INK)
		Art.emblem(self,"crown",emblem_at,1.05 if near else .72,GOLD if i==w.player else col)
		pins.push_front([Rect2(emblem_at-Vector2(18,18),Vector2(36,36)),side.king_hex])
	for a in w.hex.armies:
		var pos=at(a.cell)
		if a.id==marching_id and moving:
			var index=mini(int(anim),march.size()-2)
			pos=at(march[index]).lerp(at(march[index+1]),anim-index)
		var col=MINT if a.owner>=0 and a.owner in [w.player,p.ally] else RED
		Marks.ring(self,pos,12.*camera.zoom,SLOPE,col,false)
		var badge=_badge(pos-Vector2(0,37 if near else 10),str(a.troops.size()),col,"swords",15)
		pins.push_front([badge,a.cell])
	if chosen>=0 and target<0 and not dragging:
		var t=w.map_snapshot.cells[chosen]
		var loc=at(chosen)
		var route=routes.get(chosen)
		var label=TYPES[t.kind]+" · "+("不可通行" if t.cost<=0 else "无法抵达")
		if route:
			var left=p.ap-route.cost
			label="%s  ·  进入 %d   合计 %d   "%[TYPES[t.kind],t.cost,route.cost]+("余 %d"%left if left>=0 else "还差 %d"%(-left))
		_badge((loc+Vector2(0,85 if loc.y<138 else -82)).clamp(Vector2(180,65),size-Vector2(180,30)),label,GOLD,"ap",16)
