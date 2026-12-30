extends Control

const Mount=preload("royal_mount.gd")
const Realm=preload("landmark.gd")
const Terrain=preload("hex_landscape.gd")
const Art=preload("regalia.gd")
const Marks=preload("map_camera_marks.gd")
const HUD=preload("hud.gd")
const Grid=preload("../core/map/hex_grid.gd")
const Raids=preload("../core/map/hex_raids.gd")
const DEFAULT_ZOOM=2.4
const DEFAULT_TILT=42.
const LABEL_ZOOM=1.00
const PORTRAIT_ZOOM=1.68
var slope=sin(deg_to_rad(DEFAULT_TILT))
var elevation=cos(deg_to_rad(DEFAULT_TILT))
var framing:Tween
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
const Plates=preload("hex_city_plates.gd")
var plates=Plates.new()
var route_segments=[]
var royal_hit=Rect2()
var faces={}
var district_tag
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
var riders={}
var font
var p
var march=[]
var marching_id=-1
var multi_march=false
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
	# Lift the camera-facing side of the mounted pair under the map sun.
	var fill=DirectionalLight3D.new()
	fill.light_cull_mask=Mount.RIDER_LAYER
	fill.light_energy=.58
	fill.light_color=Color("e2edff")
	fill.basis=Basis.looking_at(Vector3(-.58,-.38,-1.))
	viewport.add_child(fill)
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	set_tilt(DEFAULT_TILT)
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

# Both the terrain camera and all 2D overlays use the same projection.
func set_tilt(degrees:float):
	lens.rotation_degrees=Vector3(-degrees,0,0)
	slope=sin(deg_to_rad(degrees))
	elevation=cos(deg_to_rad(degrees))
	_project()

func bind(game):
	app=game
	camera=game.map_camera
	font=app.ui.font
	p=game.w.parties[game.w.player]
	if w==null:
		w=game.w
		for i in w.parties.size():
			faces[i]=app.portraits.texture(w.cfg.codes[i]+"K",app.field.models)
		terrain.build(w,camera.get("detail",true))
		if not camera.has("focus"):
			camera.focus=_world(p.king_hex)
		if not camera.has("zoom"): camera.zoom=DEFAULT_ZOOM
	else: terrain.sync_cities(w)
	w.unified=-1
	if not camera.get("motion",true): terrain.skip_transition()
	if not camera.get("plan",false) or app.tab>=0 or app.menu_open: _stop_framing()
	planning=camera.get("plan",false) and p.counter<0
	target=camera.get("target",-1) if app.tab==5 else -1
	tracking=camera.get("track",-1)
	routes=w.paths_for(w.player)
	plates.bind()
	hot=-1
	_sync_units()
	_project()

func _world(k):
	var pt=terrain.center(k)
	return Vector2(pt.x,pt.z)

func _fit():
	return minf((size.x-100.)/terrain.extent.x,(size.y-90.)/(terrain.extent.y*slope))

func _bounded_focus(focus:Vector2,zoom:float)->Vector2:
	var bounds=terrain.extent*.5
	var limit=(bounds-size/Vector2(2.,2.*slope)/zoom+Vector2(54.,90.)).max(Vector2.ZERO)
	return focus.clamp(terrain.origin-limit,terrain.origin+limit)

func _project():
	plates.clear(self)
	if not w or size.y<1 or not camera.has("zoom"): return
	camera.zoom=clampf(camera.zoom,_fit(),5.3)
	camera.focus=_bounded_focus(camera.focus,camera.zoom)
	var ratio=clampf(get_viewport().get_visible_rect().size.y/900.,1.,1.6)
	viewport.size=Vector2i((size*ratio).round())
	lens.size=size.y/camera.zoom
	lens.position=Vector3(camera.focus.x,0,camera.focus.y)+lens.basis.z*1620.
	terrain.set_detail(camera.get("detail",true),camera.zoom>1.45)
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	place_district()
	queue_redraw()

func place_district():
	if not is_instance_valid(district_tag) or not district_tag.is_inside_tree(): return
	var corner=Vector2(22,91)
	var best=INF
	# Keep the district count out of the castle skyline at the map edge.
	for anchor in [Vector2(22,91),Vector2(22,position.y+size.y-63),Vector2(278,91),Vector2(603,91)]:
		var zone=Rect2(anchor-position,district_tag.size).grow(10.)
		var score=0.
		for c in w.cities:
			var r=terrain.radius(c.id)*camera.zoom
			var pos=at(c.cell)
			var place=Rect2(pos-Vector2(r,r*1.36),Vector2(r*2.,r*2.15))
			score+=zone.intersection(place).get_area()
		# Leave room for the portrait to slide around the roof at the top.
		if camera.zoom<PORTRAIT_ZOOM:
			for side in w.parties:
				if side.out: continue
				var lift=terrain.top(side.king).y*elevation if side.king>=0 else 18.
				var pos=_king_anchor(at(side.king_hex),camera.zoom*lift,false,0.)
				if zone.intersects(Rect2(pos-Vector2(22,22),Vector2(44,44))): score+=50000.
		else:
			for side in w.parties:
				if side.out: continue
				var pos=at(side.king_hex)
				var lift=terrain.top(side.king).y*elevation if side.king>=0 else 14.
				var y=maxf(pos.y-lift*camera.zoom-41.,54.+minf(0.,pos.y))
				if zone.intersects(Rect2(Vector2(pos.x-144.,y-50.),Vector2(288.,85.))): score+=50000.
		if score<best:
			best=score
			corner=anchor
		if best==0.: break
	district_tag.position=corner

func _screen(pos):
	return (pos-camera.focus)*Vector2(1.,slope)*camera.zoom+size*.5

func at(k):
	return _screen(_world(k))

func _unproject(pos):
	return (pos-size*.5)/Vector2(1.,slope)/camera.zoom+camera.focus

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
	plates.clear(self)
	down=false
	dragging=false
	hot=-1
	queue_redraw()

func _gui_input(event):
	if not w or app.mode!="map" or app.options or moving: return
	if event is InputEventMouseButton:
		var key=event.button_index
		if event.pressed:
			plates.clear(self)
			_stop_framing()
		if event.pressed and key in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var old=_unproject(event.position)
			camera.zoom=clampf(camera.zoom*(1.16 if key==MOUSE_BUTTON_WHEEL_UP else 1./1.16),_fit(),5.3)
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
					if k==p.king_hex and (p.king<0 or royal_hit.has_point(event.position)):
						plan(not planning)
						app.close_panel()
					elif k>=0 and k==w.map_snapshot.lair: app.open_lair()
					else: app.hex_click(k)
	elif event is InputEventMouseMotion:
		if down and start.distance_to(event.position)>5: dragging=true
		if dragging:
			camera.focus-=event.relative/Vector2(1.,slope)/camera.zoom
			hot=-1
			_project()
		else:
			if framing and framing.is_running(): return
			var k=_pick(event.position)
			plates.point(self,event.position,k)
			if hot==k and k>=0 and planning and w.map_snapshot.cells[k].kind=="mountain": queue_redraw()
			if hot!=k:
				hot=k
				queue_redraw()

func _stop_framing():
	if framing and framing.is_valid(): framing.kill()
	framing=null

func plan(value,frame_range=true):
	plates.clear(self)
	var entering=value and not planning
	hot=-1
	camera.plan=value
	planning=value
	camera.track=-1
	tracking=-1
	if not value or not frame_range: _stop_framing()
	elif entering and frame_range and p.counter<0: _frame_reach()
	queue_redraw()

# Project the actual affordable tile footprints, not an eight-hex radius.
# Add nearby objectives only when they cost little extra space.
func _frame_reach():
	if p.ap<=0: return
	var scale=Vector2(1.,slope)
	var start=_world(p.king_hex)*scale
	var reach=Rect2(start,Vector2.ZERO)
	var border={}
	var active={}
	for k in routes:
		if routes[k].cost>p.ap: continue
		active[k]=true
		reach=reach.expand(_world(k)*scale)
	if active.size()<2: return
	for k in active:
		for adj in Grid.neighbors(w.map_snapshot,k):
			if not active.has(adj): border[adj]=true
	var goals=reach
	for k in border:
		var t=w.map_snapshot.cells[k]
		if t.city>=0 or k==w.map_snapshot.lair or w.crown(k)>=0 or not w.occupant(k).is_empty():
			goals=goals.expand(_world(k)*scale)
	var pad=Vector2(Terrain.PITCH*.5,Terrain.RADIUS*slope)
	var usable=size-Vector2(112.,150.)
	var bounds=reach.grow_individual(pad.x,pad.y,pad.x,pad.y)
	var wide=goals.grow_individual(pad.x,pad.y,pad.x,pad.y)
	var fit=minf(usable.x/bounds.size.x,usable.y/bounds.size.y)
	var extra=minf(usable.x/wide.size.x,usable.y/wide.size.y)
	if extra>=fit*.88:
		bounds=wide
		fit=extra
	var zoom=clampf(fit,_fit(),camera.zoom)
	var center=camera.focus*scale
	var slack=((usable/zoom-bounds.size)*.5).max(Vector2.ZERO)
	var aim=bounds.get_center()-Vector2(0,15.)/zoom
	# Pan only enough to clear a clipped edge. Never zoom in automatically.
	var focus=center.clamp(aim-slack,aim+slack)/scale
	focus=_bounded_focus(focus,zoom)
	if absf(camera.zoom-zoom)<.025 and (focus-camera.focus).length()*zoom<8.: return
	_stop_framing()
	if not camera.get("motion",true):
		camera.zoom=zoom
		camera.focus=focus
		_project()
		return
	var from_zoom=camera.zoom
	var from_focus=camera.focus
	framing=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	framing.tween_method(func(t):
		camera.zoom=lerpf(from_zoom,zoom,t)
		camera.focus=from_focus.lerp(focus,t)
		_project()
	,0.,1.,.32)
	framing.tween_callback(_refresh_hover)

func _refresh_hover():
	var mouse=get_local_mouse_position()
	if Rect2(Vector2.ZERO,size).has_point(mouse):
		hot=_pick(mouse)
		queue_redraw()

func center_cell(cell):
	_stop_framing()
	camera.focus=_world(cell)
	_project()

func overview():
	_stop_framing()
	camera.focus=terrain.origin
	camera.zoom=_fit()
	_project()

func stop_motion():
	_stop_framing()
	terrain.still()
	terrain.skip_transition()
	_project()

func toggle_detail():
	camera.detail=not camera.get("detail",true)
	_project()

func _model(key,code,cell,off,height,parent=viewport):
	var library=app.field.models
	if not library.prepare(code): return
	var meta=library.manifest[code]
	var model=library.templates[code].instantiate()
	parent.add_child(model)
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

func _party_group(i,cell):
	var party=w.parties[i]
	if not riders.has(i):
		var mount=Mount.new()
		viewport.add_child(mount)
		mount.equip(w.cfg.codes[i]+"K",i*.51)
		riders[i]=mount
	var rider=riders[i]
	rider.position=terrain.center(cell)
	rider.escorts.clear()
	for j in mini(2,party.army.size()):
		var key="g%d.%d"%[i,j]
		var code=party.army[j].code
		_model(key,code,cell,Vector3.ZERO,13.,rider)
		if models.has(key):
			rider.escort(models[key][0],app.field.models.manifest[code].yaw,models[key][2],j)

func _sync_units():
	for item in models.values():
		item[0].visible=false
		item[0].queue_free()
	models.clear()
	# Reuse the same mounted skeleton on UI refresh and on arrival so
	# the final heading and the blend to Idle survive the HUD change.
	for i in w.parties.size():
		var party=w.parties[i]
		if party.out or party.king>=0:
			if riders.has(i):
				riders[i].hide()
				riders[i].queue_free()
				riders.erase(i)
			continue
		_party_group(i,party.king_hex)
	for a in w.hex.armies:
		if not a.troops.is_empty():
			var code=a.troops[0].code
			if not faces.has(code): faces[code]=app.portraits.texture(code,app.field.models)
		var city=w.map_snapshot.cells[a.cell].city>=0
		for j in mini(3,a.troops.size()):
			_model("a%d.%d"%[a.id,j],a.troops[j].code,a.cell,Vector3((j-1)*8,0,(14 if city else 0)+4*(j%2)),14.)

func play_path(steps):
	_stop_framing()
	march=steps
	anim=0.
	moving=steps.size()>1 and camera.get("motion",true)
	if not moving: return
	var route=PackedVector3Array()
	for cell in steps: route.append(terrain.center(cell))
	if not riders.has(w.player): _party_group(w.player,steps[0])
	riders[w.player].begin(route,camera.zoom)

func watch_columns(ids):
	# The backdrop was built before orders were issued. Mount the detached
	# soldiers now so their first animation starts at the real origin.
	_sync_units()
	_stop_framing()
	marching_id=ids[0]
	march=w.trails[marching_id]
	for id in ids:
		if w.trails[id].size()>march.size(): march=w.trails[id]
	anim=0.
	moving=true
	multi_march=ids.size()>1
	if multi_march: overview()
	else: camera.focus=_world(march[0])
	_pose_columns(0.)
	_project()

func _column_position(steps):
	var progress=minf(anim,steps.size()-1)
	var i=mini(int(progress),steps.size()-2)
	return terrain.center(steps[i]).lerp(terrain.center(steps[i+1]),progress-i)

func _pose_columns(delta):
	for id in w.trails:
		var steps=w.trails[id]
		if steps.size()<2: continue
		var pos=_column_position(steps)
		for j in 3:
			var key="a%d.%d"%[id,j]
			if not models.has(key): continue
			var unit=models[key]
			unit[0].position=pos+unit[1]
			if unit[2]: unit[2].advance(delta)

func _process(delta):
	if not w: return
	plates.advance(self,delta)
	tick+=delta
	var motion=camera.get("motion",true)
	if motion: clock+=delta
	if moving:
		var pos:Vector3
		if marching_id<0:
			var rider=riders[w.player]
			anim=rider.ride(delta,anim>=march.size()-1)
			pos=rider.position
		else:
			anim=minf(march.size()-1,anim+delta*3.15)
			_pose_columns(delta)
			pos=_column_position(w.trails[marching_id])
		if marching_id<0:
			var group=riders[w.player]
			terrain.follow_unit(pos,group.rear_center,clock)
			camera.focus=Vector2(group.camera_target.x,group.camera_target.z)
		else:
			terrain.follow_unit(pos,pos,clock)
			if not multi_march: camera.focus=Vector2(pos.x,pos.z)
		_project()
		if motion:
			terrain.wind(clock)
			if tick>=.055: terrain.idle(clock,_visible_area())
		if tick>=.055: tick=0.
		if anim>=march.size()-1:
			moving=false
			if marching_id<0: app.hex_arrived()
			else:
				marching_id=-1
				app.hex_after_watch()
		return
	if not motion:
		tick=0.
		return
	if tick<.055: return
	var visible_area=_visible_area()
	terrain.wind(clock)
	for rider in riders.values():
		if visible_area.has_point(Vector2(rider.position.x,rider.position.z)):
			rider.player.advance(tick)
	tick=0.
	terrain.idle(clock,visible_area)
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE

func _visible_area()->Rect2:
	var span=size/Vector2(1.,slope)/camera.zoom
	return Rect2(camera.focus-span*.5,span).grow(90.)

func _txt(pos,caption,px,tint=HUD.PALE):
	var wide=font.get_string_size(caption,0,-1,px).x
	var loc=(pos+Vector2(-wide*.5,px*.35)).round()
	draw_string_outline(font,loc,caption,0,-1,px,3,INK)
	draw_string(font,loc,caption,0,-1,px,tint)

# Resolve overlaps in map space, independent of the viewport edge.
func _clear_badge(pos:Vector2,half:Vector2)->Vector2:
	var offset=Vector2.ZERO
	for item in pins:
		var box:Rect2=item[0]
		var delta=pos+offset-box.get_center()
		var overlap=box.size*.5+half+Vector2(5,5)-delta.abs()
		if overlap.x<=0. or overlap.y<=0.: continue
		if overlap.x<overlap.y:
			offset.x+=overlap.x*(1. if delta.x>=0. else -1.)
		else:
			offset.y+=overlap.y*(1. if delta.y>=0. else -1.)
	return pos+offset.limit_length(42.)

func _badge(pos,caption,col,icon="",px=16,avoid_pins=false):
	var width=font.get_string_size(caption,0,-1,px).x+18+(24 if icon else 0)
	if avoid_pins:
		var anchor=_clear_badge(pos,Vector2(width,px+12)*.5)
		if pos.distance_to(anchor)>16.: draw_line(pos,anchor,col,1.5,true)
		pos=anchor
	var box=Rect2(pos-Vector2(width,px+12)*.5,Vector2(width,px+12))
	Art.plate(self,box,Color("1b3046"),INK,col,5,1.4)
	if icon: Art.emblem(self,icon,Vector2(box.position.x+16,pos.y),.6,col)
	_txt(pos+Vector2(11 if icon else 0,0),caption,px)
	return box

# Choose a spot relative to the map first. A clipped candidate is still a
# valid map position. Never swap sides just because it touched the viewport.
func _clear_king_pin(ideal:Vector2)->Vector2:
	var result=Vector2.ZERO
	var weight=1.
	for delta in [Vector2.ZERO,Vector2(36,0),Vector2(-36,0),Vector2(70,0),Vector2(-70,0),Vector2(108,0),Vector2(-108,0),Vector2(108,43),Vector2(-108,43)]:
		var center=ideal+delta-Vector2(0,7.5)
		var clearance=6.
		for item in pins:
			var box:Rect2=item[0]
			var gap=(center-box.get_center()).abs()-box.size*.5-Vector2(29,42.5)
			clearance=minf(clearance,maxf(gap.x,gap.y))
			if clearance<=0.: break
		# Blend over the last few pixels of clearance so fractional city
		# label rounding or a moving formation cannot toggle a whole offset.
		var use=weight*smoothstep(0.,6.,clearance)
		result+=delta*use
		weight-=use
		if weight<=0.: break
	return ideal+result

func _king_anchor(pos:Vector2,lift:float,near:bool,pair:float)->Vector2:
	var ideal=pos-Vector2(0,lift+(41. if near else 14.))
	var top=_clear_king_pin(ideal) if near and pair==0. else ideal
	var inset=54. if near else 18.
	var half=31. if near else 18.
	# Ease around the roof as it reaches the header. The pin follows its
	# owner out of view instead of popping off when the centre crosses y=0.
	var crowded=smoothstep(0.,maxf(98.,lift),inset+18.-ideal.y)
	if near and pair==0.:
		var direction=1.-2.*smoothstep(size.x-560.,size.x-118.,pos.x)
		var side=clampf((top.x-pos.x)/50.,-1.,1.)
		direction=lerpf(direction,side,absf(side))
		top.x=lerpf(top.x,pos.x+direction*clampf(lift*.74,70.,114.),crowded)
	var margin=half+absf(pair)
	top.x=clampf(top.x,margin+minf(0.,pos.x),size.x-margin+maxf(0.,pos.x-size.x))+pair
	top.y=maxf(top.y,inset+minf(0.,pos.y))
	return top

func _king_pin(i,top,col):
	var box=Rect2(top-Vector2(26,31),Vector2(52,63))
	Art.plate(self,box,Color("254569"),INK,col,6,1.6)
	var face=faces.get(i)
	if face:
		var y={"H":.185,"O":.24,"U":.225,"E":.215}.get(w.cfg.codes[i],.2)
		var src=Rect2(Vector2(.27,y)*face.get_size(),Vector2(.48,.4)*face.get_size())
		draw_texture_rect_region(face,Rect2(top-Vector2(24,29),Vector2(48,40)),src)
	Art.plate(self,Rect2(top+Vector2(-26,10),Vector2(52,22)),Color("24354a"),INK,col,4,1.)
	Art.emblem(self,"swords",top+Vector2(-10,21),.48,col)
	_txt(top+Vector2(9,21),str(w.parties[i].army.size()),14)
	Art.emblem(self,"crown",top-Vector2(0,34),1.25,GOLD if i==w.player else col)
	return box.grow_individual(3,19,3,3)

func _town_obstacles(near):
	var busy=[]
	for c in w.cities:
		var pos=at(c.cell)
		var r=terrain.radius(c.id)*camera.zoom
		var lift=minf(r*1.4,terrain.top(c.id).y*camera.zoom*elevation)
		busy.append(Rect2(pos-Vector2(.72*r,lift),Vector2(1.44*r,lift+r*slope*.45)))
	if terrain.habitats.has(-2):
		var site=terrain.habitats[-2]
		var pin=_screen(Vector2(site.position.x,site.position.z))
		busy.append(Rect2(pin-Vector2(13,17)*camera.zoom,Vector2(26,24)*camera.zoom))
	for side in w.parties:
		if side.out or side.king>=0: continue
		var top=at(side.king_hex)
		busy.append(Rect2(top-Vector2(25,18.*camera.zoom+10),Vector2(50,18.*camera.zoom+18)))
	for a in w.hex.armies:
		var h=14.*camera.zoom+(59. if near else 22.)
		busy.append(Rect2(at(a.cell)-Vector2(26,h),Vector2(52,h+7.)))
	return busy

func _ring(k,ink,alpha):
	var poly=_poly(k)
	draw_colored_polygon(poly,Color(ink,alpha))
	poly.append(poly[0])
	draw_polyline(poly,ink,2.,true)

func _reach(focused):
	var active={}
	for k in routes:
		if routes[k].cost<=p.ap: active[k]=true
	for k in active:
		var poly=_poly(k)
		draw_colored_polygon(poly,Color(MINT,.02 if focused else .07))
		for i in 6:
			var neighbor=terrain._across(w.map_snapshot.cells[k],i)
			if active.has(neighbor):
				if not focused and k<neighbor and camera.zoom>1.7:
					draw_dashed_line(poly[i],poly[(i+1)%6],Color("c9f7b673"),1.2,3.,true)
				continue
			if focused:
				draw_line(poly[i],poly[(i+1)%6],Color(MINT,.26),1.,true)
				continue
			draw_line(poly[i],poly[(i+1)%6],Color("143d34"),4.,true)
			draw_line(poly[i],poly[(i+1)%6],MINT,2.,true)
		if k==p.king_hex: continue
		var loc=at(k)
		if routes[k].hostile:
			var shift=Vector2(20,-20)
			if w.map_snapshot.cells[k].city>=0: shift=Vector2(.89,-.51)*camera.zoom*terrain.radius(w.map_snapshot.cells[k].city)
			draw_circle(loc+shift,14.,Color("772124"))
			Art.emblem(self,"swords",loc+shift,.85,Color("fff2d5"))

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
			if id!=k: draw_colored_polygon(_poly(id),Color(MINT,.11))
		route_segments.append([prev,here])
		draw_line(prev,here,Color("172233c9"),5.,true)
		var ink=Color("d4ffed") if fits else Color("d7d1c5")
		draw_dashed_line(prev,here,Color(ink,.6),1.8,8.,true)
		var d=(here-prev).normalized()
		var tip=prev.lerp(here,.58)
		var step=clampf(prev.distance_to(here)*.15,3.,8.)
		draw_polyline(PackedVector2Array([tip-(d+d.orthogonal())*step,tip,tip-(d-d.orthogonal())*step]),ink,2.5,true)
		prev=here
	if stop!=k: _badge(at(stop)-Vector2(0,18),"本轮止步",GOLD,"flag",14)
	_ring(k,RED if route.hostile else MINT,.20)

func _mountain_outline(k):
	var seen={k:true}
	var stack=[k]
	while stack:
		var tile=w.map_snapshot.cells[stack.pop_back()]
		var poly=_poly(tile.id)
		for side in 6:
			var other=terrain._across(tile,side)
			if other>=0 and w.map_snapshot.cells[other].kind=="mountain":
				if not seen.has(other):
					seen[other]=true
					stack.append(other)
			else:
				draw_line(poly[side],poly[(side+1)%6],Color("ffba867e"),1.65,true)

func _tip_center(loc:Vector2,half:Vector2,offsets:Array)->Vector2:
	var margin=half+Vector2(5,5)
	var best=INF
	var result=loc
	for offset in offsets:
		var center=(loc+offset).clamp(margin,size-margin)
		var box=Rect2(center-half,half*2.).grow(4)
		var score=5000. if box.has_point(loc) else 0.
		for pin in pins: score+=box.intersection(pin[0]).get_area()
		if is_instance_valid(district_tag):
			score+=box.intersection(Rect2(district_tag.position-position,district_tag.size)).get_area()
		for line in route_segments:
			if plates._crosses(box,line[0],line[1]): score+=400.
		if score<best:
			best=score
			result=center
		if score==0.: break
	return result.round()

func _route_hint(chosen):
	var tile=w.map_snapshot.cells[chosen]
	var route=routes.get(chosen)
	if tile.kind=="mountain":
		var cursor=get_local_mouse_position()
		if _pick(cursor)!=chosen: cursor=at(chosen)
		draw_circle(cursor,11.,Color("311f19ed"))
		draw_arc(cursor,11.,0,TAU,24,Color("e9ae7fcc"),1.2,true)
		for d in [Vector2(5,5),Vector2(5,-5)]: draw_line(cursor-d,cursor+d,Color("ffbc8e"),2.3,true)
		var center=_tip_center(cursor,Vector2(86,18),[Vector2(0,50),Vector2(0,-50),Vector2(113,0),Vector2(-113,0)])
		Art.plate(self,Rect2(center-Vector2(86,18),Vector2(172,36)),Color("253448"),INK,GOLD,5)
		Art.emblem(self,"ridge",center-Vector2(62,0),.78,GOLD)
		_txt(center+Vector2(13,0),"山脉 · 无法通行",16,Color("ffcca7"))
	elif route:
		var gap=122.+camera.zoom*22.
		var center=_tip_center(at(chosen),Vector2(102,19),[Vector2(gap,0),Vector2(-gap,0),Vector2(0,72),Vector2(0,-72)])
		var left=p.ap-route.cost
		Art.plate(self,Rect2(center-Vector2(102,19),Vector2(204,38)),Color("233a4b"),INK,GOLD,5)
		Art.ap_caption(self,TYPES[tile.kind],route.cost,"speed",center-Vector2(38,0),116,font,16,HUD.PALE,BLUE)
		_txt(center+Vector2(60,0),"余 %d"%left if left>=0 else "还差 %d"%(-left),16,MINT if left>=0 else GOLD)
	else:
		var label=TYPES[tile.kind]+" · "+("不可通行" if tile.cost<=0 else "无法抵达")
		_badge(Vector2(size.x*.5,size.y-30.),label,GOLD,"",16)

func _draw():
	if not w or not is_inside_tree(): return
	pins=[]
	plates.boxes.clear()
	route_segments.clear()
	royal_hit=Rect2()
	var near=camera.zoom>=PORTRAIT_ZOOM
	var rect=Rect2(Vector2.ZERO,size).grow(150)
	var chosen=target if target>=0 else (hot if planning and app.tab<0 else -1)
	if planning and not moving: _reach(chosen>=0 and chosen!=p.king_hex)
	if not dragging and not moving and chosen>=0 and chosen!=p.king_hex:
		if routes.has(chosen): _route(chosen)
		elif w.map_snapshot.cells[chosen].kind=="mountain": _mountain_outline(chosen)
		else: _ring(chosen,RED,.26)
	for a in w.hex.armies:
		var playing=moving and marching_id>=0 and w.trails.has(a.id)
		if playing:
			var steps=w.trails[a.id]
			for j in range(1,steps.size()):
				draw_line(at(steps[j-1]),at(steps[j]),Color(Realm.COLORS[Realm.realm(w,a.owner)],.8),3.,true)
		if not playing and a.id!=tracking and a.cell!=hot and (a.victim!=w.player or planning or a.returning): continue
		var prev=at(a.cell)
		for k in a.path:
			route_segments.append([prev,at(k)])
			draw_dashed_line(prev,at(k),INK,5.,9.,true)
			draw_dashed_line(prev,at(k),RED if not a.returning else BLUE,2.8,9.,true)
			prev=at(k)
	var show_names=camera.zoom>=LABEL_ZOOM or camera.get("legend",false)
	var busy=_town_obstacles(near) if show_names else []
	if is_instance_valid(district_tag) and district_tag.is_inside_tree(): busy.append(Rect2(district_tag.position-position,district_tag.size))
	for c in w.cities:
		var pos=at(c.cell)
		if not rect.has_point(pos): continue
		var col=Realm.COLORS[Realm.realm(w,c.owner)]
		if show_names:
			var footprint=terrain.radius(c.id)*camera.zoom
			if Rect2(Vector2.ZERO,size).has_point(pos):
				var box=plates.place(self,c,pos,footprint,busy,route_segments)
				busy.append(box)
				plates.draw_plate(self,c,col,box)
				pins.push_front([box,c.cell])
			# Include the raised roof as well as the hex at the castle's feet.
			var lift=minf(footprint*1.4,terrain.top(c.id).y*camera.zoom*elevation)
			pins.append([Rect2(pos-Vector2(.65*footprint,lift),Vector2(1.3*footprint,lift)),c.cell])
		else:
			Art.gem(self,pos,9,col)
			_txt(pos,str(c.level),12)
	if terrain.habitats.has(-2) and camera.zoom>=LABEL_ZOOM:
		var site=terrain.habitats[-2]
		var pin=_screen(Vector2(site.position.x,site.position.z))
		var box=_badge(pin+Vector2(0,10.*camera.zoom),"龙巢",GOLD,"",13,true)
		pins.append([box,w.map_snapshot.lair])
	for i in w.parties.size():
		var side=w.parties[i]
		if side.out: continue
		var pos=at(side.king_hex)
		if i==w.player and moving and marching_id<0:
			var at_mount=riders[i].position
			pos=_screen(Vector2(at_mount.x,at_mount.z))
			# The marching HUD already shows the active group. Keep the
			# crown, and clear the portrait and ring off the moving file.
			Art.emblem(self,"crown",pos-Vector2(0,19.*camera.zoom+15.),1.06,GOLD)
			continue
		var pair=0.
		var in_city=side.king>=0
		if in_city and side.ally>=0 and w.parties[side.ally].king==side.king: pair=39. if i<side.ally else -39.
		var col=Realm.COLORS[Realm.realm(w,i)]
		var lift=maxf(14.,terrain.top(side.king).y*elevation) if in_city else 18.
		var top=_king_anchor(pos,camera.zoom*lift,near,pair)
		if not in_city: Marks.ring(self,pos,17.5*camera.zoom,slope,col,i==w.player)
		if not rect.has_point(top): continue
		var hit
		if near:
			var alpha=smoothstep(35.,68.,absf(top.x-pos.x))*smoothstep(-12.,10.,pos.y)
			if alpha>0.:
				var target=pos-Vector2(0,minf(camera.zoom*lift*.5,pos.y))
				draw_line(top,target,Color(INK,alpha),3.,true)
				draw_line(top,target,Color(col,alpha),1.3,true)
			hit=_king_pin(i,top,col)
		else:
			top=_clear_badge(top,Vector2(17,17))
			draw_line(pos,top,col,1.5,true)
			draw_circle(top,17.,INK)
			draw_arc(top,16.,0,TAU,32,col,2.,true)
			Art.emblem(self,"crown",top,.94,GOLD if i==w.player else col)
			hit=Rect2(top-Vector2(20,20),Vector2(40,40))
		pins.push_front([hit,side.king_hex])
		if i==w.player: royal_hit=hit
	for a in w.hex.armies:
		var pos=at(a.cell)
		if moving and marching_id>=0 and w.trails.has(a.id):
			var now=_column_position(w.trails[a.id])
			pos=_screen(Vector2(now.x,now.z))
		var col=Realm.COLORS[Realm.realm(w,a.owner)]
		Marks.ring(self,pos,12.*camera.zoom,slope,col,false)
		var face=faces.get(a.troops[0].code) if not a.troops.is_empty() else null
		var base=pos-Vector2(0,14.*camera.zoom+13 if near else 12.*camera.zoom+8)
		var badge
		if near and face:
			var panel=Rect2(base-Vector2(22,45),Vector2(44,47))
			Art.plate(self,panel,Color("392430"),INK,col,4,1.5)
			var src=Rect2(Vector2(.245,.17)*face.get_size(),Vector2(.51,.45)*face.get_size())
			draw_texture_rect_region(face,Rect2(base-Vector2(20,43),Vector2(40,35)),src)
			badge=panel.merge(_badge(base,str(a.troops.size()),col,"swords",13))
		else:
			badge=_badge(base,str(a.troops.size()),col,"swords",15,true)
		pins.push_front([badge,a.cell])
	if chosen>=0 and chosen!=p.king_hex and target<0 and not dragging and not moving: _route_hint(chosen)
	plates.draw_hint(self)
