extends Control
# Only camera state lives in the HUD. Geometry, ownership and orders are always
# resolved from the campaign, including after a battle or an old save reload.
signal city_pressed(id:int)
signal site_pressed(id:int)
signal lair_pressed
signal spell_pressed(zone:int)
signal blank_pressed
signal camera_changed
signal hover_changed(id:int)

const Landscape=preload("landscape.gd")
const Marks=preload("map_camera_marks.gd")
const FLAGS=[Color("62bcfc"),Color("ff8870"),Color("c3a2ff"),Color("63e3a1")]
const TIERS=["","Ⅰ","Ⅱ","Ⅲ","Ⅳ","Ⅴ"]
const SLOTS="SABXYC"
const EXTENT=Vector2(1000,650)
const LAIR=EXTENT*.5
const Landmark=preload("landmark.gd")
const Insignia=preload("map_insignia.gd")
var marks=Insignia.new()
var route_preview=[]
var stalls=preload("spell_stalls.gd").new()
var motion=preload("map_motion.gd").new()
var wild_hot=-1
var elapsed=0.
var idle_time=0.
var idle_tick=0.
const PITCH=42.0
const SLOPE=0.66913060636 # sin(42°), compression of the ground Z axis
const BLANK=-1
const DRAGON=-2

var terrain=Landscape.new()
var viewport=SubViewport.new()
var lens=Camera3D.new()
var picture=TextureRect.new()
var w
var snapshot={}
var focus_city=-1
var hot=-1
var points=PackedVector2Array()
var links=[]
var orders=[]
var font:Font
var camera={}
var observing=false
var zoom=1.0
var pan=Vector2.ZERO
var moving=false
var dragged=false
var pressed_at=Vector2.ZERO
var anchor=Vector2.ZERO
var down_id=BLANK
var held_button=0

# Projected local coordinates shared by rendering, hit testing and popups.
var bases=PackedVector2Array()
var spires=PackedVector2Array()
var radii=PackedFloat32Array()
var sites={}
var tags={}
var royal=Rect2()
var rivals={} # Combined exclusion bounds per city.
var king_pins={} # Each visiting ruler has a separate, clickable pin.
var dragon=Rect2()

func _ready():
	clip_contents=true
	mouse_filter=Control.MOUSE_FILTER_STOP
	viewport.world_3d=World3D.new()
	viewport.gui_disable_input=true
	viewport.msaa_3d=Viewport.MSAA_2X
	viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(viewport)
	viewport.add_child(terrain)
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.keep_aspect=Camera3D.KEEP_HEIGHT
	lens.rotation_degrees=Vector3(-PITCH,0,0)
	lens.near=5.0
	lens.far=2400.0
	viewport.add_child(lens)
	lens.current=true
	picture.mouse_filter=Control.MOUSE_FILTER_IGNORE
	picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	picture.show_behind_parent=true
	picture.texture=viewport.get_texture()
	add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_exited.connect(exit_hover)
	resized.connect(_resize)
	# A 720p -> 1440p switch leaves this Control's logical size unchanged.
	get_viewport().size_changed.connect(_resize)
	get_window().focus_exited.connect(cancel_drag)

static func faction_color(code:String)->Color:
	return FLAGS["HOUE".find(code)] if code in ["H","O","U","E"] else Color("c0beaa")

func bind_world(world,selected:int,state:Dictionary,watch=false):
	if motion.active: motion.reset(self)
	font=get_theme_default_font()
	if terrain.changing>=0: skip_transfer()
	wild_hot=-1
	stalls.hot=-1
	observing=watch
	mouse_filter=Control.MOUSE_FILTER_IGNORE if watch else Control.MOUSE_FILTER_STOP
	camera=state
	hot=-1
	moving=false
	mouse_default_cursor_shape=Control.CURSOR_ARROW
	if w!=world or snapshot!=world.map_snapshot or terrain.layout_id!=world.layout_id:
		w=world
		snapshot=w.map_snapshot.duplicate(true)
		points.clear()
		terrain.build(w,camera.get("detail",true))
		for id in snapshot.nodes.size():
			var p=terrain.point(id)
			points.append(Vector2(p.x,p.z*.65))
	else:
		terrain.sync_cities(w)
	focus_city=selected if selected>=0 and selected<points.size() else -1
	links=w.neighbors(focus_city) if focus_city>=0 else []
	orders.clear()
	for i in points.size(): orders.append(w.action_at(i,true))
	var home=w.parties[w.player].king
	route_preview=[]
	if not observing and w.turn==w.player and w.parties[w.player].counter<0 and focus_city>=0:
		var path=w.routes().get(focus_city,[])
		if w.route_cost(path)<=w.parties[w.player].ap: route_preview=path
	if not camera.has("center"):
		_frame_home(home)
	else:
		_restore_view()
		var next_pos=pan+_ground(home)*scale_factor()
		if home!=camera.get("king",home) and zoom>1:
			var overhead=_tower_height(home)*scale_factor()+80.0
			if next_pos.y<overhead or not Rect2(Vector2.ZERO,size).grow(-80).has_point(next_pos):
				_frame_home(home)
	camera.king=home
	update_camera(false)

func frame_route(route:Array):
	camera.focus=-1
	var bounds=Rect2(_ground(route[0]),Vector2.ZERO)
	for id in route: bounds=bounds.expand(_ground(id))
	var density=minf(3.25,minf((size.x-390)/maxf(1,bounds.size.x),(size.y-445)/maxf(1,bounds.size.y)))
	zoom=maxf(1.0,density/_base_scale())
	pan=size*.5-bounds.get_center()*scale_factor()
	update_camera(false)

func road_line(a:int,b:int)->PackedVector2Array:
	# Reuse the centreline of the rendered road, including curved bridges.
	var lines=terrain.road_lines
	var reverse=not lines.has(Vector2i(a,b))
	var path=lines.get(Vector2i(b,a) if reverse else Vector2i(a,b),[])
	var result=PackedVector2Array()
	for p in path: result.append(_project(Vector3(p.x,.35,p.y)))
	if reverse: result.reverse()
	return result

func _pixel_ratio()->float:
	# CanvasLayer's screen transform omits the root canvas_items stretch.
	var canvas=get_viewport().get_visible_rect().size
	return get_window().size.y/maxf(1.,canvas.y)

func _view_factor()->float:
	# At 720p a level II city is about 102 physical px wide. Let detail
	# grow more slowly than the screen, spending the rest on nearby roads.
	return clampf(sqrt(.8/maxf(.01,_pixel_ratio())),.56,1.09)

func _restore_view():
	var focus=camera.get("focus",-1)
	var resized_view=camera.get("rect")!=size or camera.get("pixels")!=_pixel_ratio()
	if resized_view and focus>=0 and focus<points.size() and not observing:
		_frame_home(focus)
		return
	# Manual zoom is relative to the screen, with fixed overview and close-up
	# endpoints. The inverse ratio restores the same view on a round trip.
	zoom=camera.zoom
	if resized_view and not observing:
		var limit=maxf(2.5,5./_base_scale())
		var relative=clampf((zoom-1.)/(limit-1.),0.,1.)
		var ratio=_view_factor()/camera.get("view_factor",_view_factor())
		zoom=lerpf(1.,limit,relative*ratio/(1.-relative+relative*ratio))
	pan=size*.5-camera.center*scale_factor()

func _resize():
	if not is_inside_tree() or w==null or not camera.has("center") or size.x<2 or size.y<2: return
	if camera.get("rect")==size and camera.get("pixels")==_pixel_ratio(): return
	_restore_view()
	update_camera()

func _ground(id:int)->Vector2:
	var p=terrain.point(id)
	return Vector2(p.x,p.z*SLOPE)

func _base_scale()->float:
	# Additional sky room at overview keeps even the northern crown visible.
	if terrain.atlas: return minf(size.x/1150.,size.y/(1000.*SLOPE+148.))
	return minf(size.x/1000.0,size.y/(1000.0*SLOPE+128.0))

func scale_factor()->float:
	return _base_scale()*zoom

func _frame_home(id:int):
	# Frame both opening routes, mirroring the composition for eastern starts.
	# The two-player map has longer N/S roads, and needs a wider initial frame.
	var origin=_ground(id)
	var low=0.0
	var high=terrain.radius(id)*SLOPE
	var reach=0.
	for neighbor in w.neighbors(id):
		var delta=_ground(neighbor)-origin
		reach=maxf(reach,absf(delta.x)+terrain.radius(neighbor))
		low=minf(low,delta.y-_tower_height(neighbor))
		high=maxf(high,delta.y+terrain.radius(neighbor)*SLOPE)
	var tip=_tower_height(id)
	var density=minf(size.y/202.0,(size.y-120.0)/(high+tip))
	density=minf(density,(size.y-48.0)/(high-low))
	if terrain.atlas and reach>0.:
		# Keep the longer, diagonal opening routes clear of the side panel.
		density=minf(density,size.x*.42/reach)
		density=minf(density,(size.y-90.)/(high-low))
	camera.focus=id
	# Long routes on the atlas can already force a wider view at 720p.
	var responsive=minf(density,2.35)*_view_factor()
	density=minf(density,maxf(1.25,responsive))
	zoom=maxf(1.0,density/_base_scale())
	var s=scale_factor()
	# Bias the view inland. Only a friendly town needs the recruitment column.
	var x=clampf((origin.x+58.)*s,120.,size.x*.25)
	if origin.x>=500:
		x=size.x-clampf((1058.-origin.x)*s,120.,size.x*.25)
		if w.cities[id].owner==w.player: x=size.x*.60
	var minimum=maxf(84+tip*s,12-low*s)
	var target=minf(size.y*.36,(origin.y+30.)*s)
	if origin.y>=500*SLOPE:
		target=maxf(size.y*.64,size.y-(1000.*SLOPE-origin.y+42.)*s)
	var y=clampf(target,minimum,maxf(minimum,size.y-36-high*s))
	if terrain.atlas: y=clampf(y,maxf(25.-low*s,minimum),maxf(minimum,size.y-58.-high*s))
	pan=Vector2(x,y)-origin*s

func _tower_height(id:int)->float:
	var tip=terrain.top(id)-terrain.point(id)
	return tip.y*cos(deg_to_rad(PITCH))-tip.z*SLOPE

func _project(p:Vector3)->Vector2:
	return lens.unproject_position(p)*size/Vector2(viewport.size)

# Public helpers use the 1000 x 650 display plane for both atlas and legacy maps.
# Picking does not assume an affine transform of the old 2D art.
func to_screen(world_point:Vector2)->Vector2:
	return _project(Vector3(world_point.x,0,world_point.y/.65))

func to_map(screen_point:Vector2)->Vector2:
	var px=screen_point*Vector2(viewport.size)/size
	var src=lens.project_ray_origin(px)
	var ray=lens.project_ray_normal(px)
	var ground=src-ray*(src.y/ray.y)
	return Vector2(ground.x,ground.z*.65)

func update_camera(notify:bool=true):
	var s=scale_factor()
	var span=Vector2(1000,1000*SLOPE)*s
	var margin=size*Vector2(.34,.40)
	for axis in 2:
		if zoom<=1.0 or span[axis]<=size[axis]-margin[axis]*2:
			pan[axis]=(size[axis]-span[axis])*.5
		else:
			pan[axis]=clampf(pan[axis],size[axis]-span[axis]-margin[axis],margin[axis])
	var center=(size*.5-pan)/s
	camera.zoom=zoom
	camera.center=center
	camera.pan=pan
	camera.rect=size
	camera.pixels=_pixel_ratio()
	camera.view_factor=_view_factor()
	# Keep sub-HD antialiasing and render up to native 4K. Preserve aspect.
	var pixels=clampf(camera.pixels,1.,maxf(1.,4096./size.x))
	viewport.size=Vector2i((size*pixels).round())
	lens.size=size.y/s
	lens.position=Vector3(center.x,0,center.y/SLOPE)+lens.basis.z*1350.0
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	_project_markers()
	queue_redraw()
	if notify: camera_changed.emit()

func _project_markers():
	bases.clear()
	spires.clear()
	radii.clear()
	sites.clear()
	royal=Rect2()
	rivals.clear()
	king_pins.clear()
	dragon=Rect2()
	var s=scale_factor()
	terrain.fit_forts(s)
	for id in points.size():
		var base=_project(terrain.point(id))
		bases.append(base)
		spires.append(_project(terrain.top(id)))
		var radius=terrain.radius(id)*s
		radii.append(radius)
		if terrain.habitats.has(id): sites[id]=_project(terrain.habitats[id].position)
	var home=w.parties[w.player].king
	if not w.parties[w.player].out and w.parties[w.player].counter<0:
		var width=clampf(s*40.0,36.0,74.0)
		# In overview a southern garrison can sit directly below another
		# castle. Keep its crown clear of the northern city's click centre.
		for id in bases.size():
			var gap=spires[home].y-bases[id].y
			if gap>0 and absf(bases[id].x-bases[home].x)<width*.5+5:
				width=minf(width,maxf(24.0,(gap-11.0)/.91))
		var height=width*.91
		royal=Rect2(bases[home].x-width*.5,spires[home].y-height-6,width,height)
	if w.has_lair():
		var side=wild_radius(DRAGON)*2.
		dragon=Rect2(to_screen(LAIR)-Vector2.ONE*side*.5,Vector2.ONE*side)
	# During the turn replay the moving army already carries its own pennant.
	if not observing:
		for side in w.parties.size():
			var party=w.parties[side]
			var id=party.king
			if side==w.player or party.out or party.counter>=0: continue
			if id<0 or id>=bases.size(): continue
			var box=_pin_bounds(id,clampf(26*s,32,54))
			king_pins[side]=box
			rivals[id]=rivals[id].merge(box) if rivals.has(id) else box
	terrain.set_detail(camera.get("detail",true),s>=1.05)
	if not terrain.detailed: stop_motion()
	_layout_tags()

func enemy_seats()->Array:
	var result=[]
	for side in king_pins:
		if side!=w.parties[w.player].ally: result.append(side)
	return result

func over_rival(box:Rect2)->bool:
	for pin in rivals.values():
		if pin.intersects(box): return true
	return false

func _pin_bounds(id:int,width:float)->Rect2:
	# Try a smaller pin or offset its stem before obscuring a nearby city.
	var anchor=spires[id]-Vector2(0,4)
	var best=Rect2()
	var cost=INF
	for scale in [1.,.8,.65]:
		var extent=Vector2(width,width*1.1)*scale
		for dx in [0.,-1.,1.,-1.35,1.35,-1.8,1.8]:
			var pos=anchor+Vector2(extent.x*(dx-.5),-extent.y)
			# Keep a second ruler beside the crown, even near the top HUD.
			if Rect2(Vector2.ZERO,size).has_point(bases[id]):
				pos.y=maxf(pos.y,4.)
			var box=Rect2(pos,extent)
			var score=absf(dx)*3+(1.-scale)*6
			if box.position.x<2 or box.end.x>size.x-2: score+=15
			if box.grow(radii[id]*.7).has_point(bases[id]): score+=22
			if box.grow(4).intersects(royal) or over_rival(box.grow(3)): score+=500
			if box.intersects(dragon): score+=100
			for i in bases.size():
				if i!=id and box.grow(5).has_point(bases[i]): score+=80
			for site in sites.values():
				if box.grow(_site_size()).has_point(site): score+=60
			if score<cost:
				cost=score
				best=box
			if cost==0: return best
	return best

func city_anchor(id:int)->Vector2:
	return bases[id] if id>=0 and id<bases.size() else Vector2.INF

func city_radius(id:int)->float:
	return radii[id]+clampf(scale_factor()*2.5,3,10) if id>=0 and id<radii.size() else 0.0

func crown_rect()->Rect2:
	return royal

func change_zoom(factor:float,at:Vector2):
	camera.focus=-1
	var before=to_map(at)
	zoom=clampf(zoom*factor,1.0,maxf(2.5,5.0/_base_scale()))
	pan=at-Vector2(before.x,before.y*SLOPE/.65)*scale_factor()
	update_camera()

func center_on(id:int):
	if id<0 or id>=points.size(): return
	cancel_drag()
	_frame_home(id)
	update_camera()

func overview():
	camera.focus=-1
	cancel_drag()
	zoom=1.0
	update_camera()

func stop_motion():
	if not motion.active: return
	motion.reset(self)
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	queue_redraw()

func toggle_detail():
	camera.detail=not camera.get("detail",true)
	terrain.set_detail(camera.detail,scale_factor()>=1.05)
	if not camera.detail:
		stop_motion()
		skip_transfer()
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE

func _layout_tags():
	marks.arrange(self)
	tags.clear()
	for id in marks.labels:
		if id>=0 and id<points.size(): tags[id]=marks.labels[id]

func wild_point(id:int)->Vector2:
	return dragon.get_center() if id==DRAGON else sites[id]

func wild_radius(id:int)->float:
	return terrain.habitats[id].scale.x*1.17*scale_factor()

func _wild_hit(id:int,at:Vector2)->bool:
	var d=at-wild_point(id)
	var r=wild_radius(id)
	var height=terrain.habitats[id].height
	return Vector2(d.x,d.y/(maxf(.8,height*.76) if d.y<0 else SLOPE)).length()<r+2.

func _site_size()->float:
	return clampf(scale_factor()*6.2,10.5,15.0)

func _pick(at:Vector2)->int:
	if w==null or not Rect2(Vector2.ZERO,size).has_point(at): return BLANK
	if royal.has_point(at): return w.parties[w.player].king
	for side in king_pins:
		if king_pins[side].has_point(at): return w.parties[side].king
	var stall=stalls.hit(at)
	if stall!=BLANK: return stall
	for id in marks.badges:
		if marks.badges[id].has_point(at) or (marks.labels.has(id) and marks.labels[id].has_point(at)): return id
	if over_lair(at): return DRAGON
	for id in sites:
		if _wild_hit(id,at): return points.size()+id
	var best=BLANK
	var distance=INF
	for id in bases.size():
		var r=city_radius(id)
		var d=at-bases[id]
		# A foundation ellipse and the silhouette up to the spire, both
		# derived from projected geometry. Ignore water outside the footprint.
		if absf(d.x)>r+3 or d.y>r*SLOPE+3 or at.y<spires[id].y-4: continue
		var local=Vector2(d.x,maxf(0,d.y)/SLOPE)
		var taper=clampf((at.y-spires[id].y)/maxf(1.0,bases[id].y-spires[id].y),0.0,1.0)
		if local.length()>r*minf(1.0,.40+1.1*taper)+4: continue
		if d.length_squared()<distance:
			distance=d.length_squared()
			best=id
	return best

func city_at(at:Vector2)->int:
	var id=_pick(at)
	return id%points.size() if id>=0 else -1

func over_lair(at:Vector2)->bool:
	return dragon.has_area() and _wild_hit(DRAGON,at) and Rect2(Vector2.ZERO,size).has_point(at)

func exit_hover():
	if not moving:
		wild_hot=-1
		stalls.hot=-1
		set_hover(-1)
		queue_redraw()

func set_hover(id:int):
	if hot==id: return
	hot=id
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if hot>=0 else Control.CURSOR_ARROW
	queue_redraw()
	hover_changed.emit(hot)

func _hover_at(at:Vector2):
	var id=_pick(at)
	var shop=stalls.KEY-id if id<=stalls.KEY else -1
	if shop!=stalls.hot:
		stalls.hot=shop
		queue_redraw()
	var hit=id-points.size() if id>=points.size() else (DRAGON if id==DRAGON else -1)
	if hit!=wild_hot:
		wild_hot=hit
		queue_redraw()
	set_hover(id if id>=0 and id<points.size() else -1)
	mouse_default_cursor_shape=Control.CURSOR_ARROW if id==BLANK else Control.CURSOR_POINTING_HAND

func wild_text(id:int)->String:
	if id==DRAGON:
		var gate="国王在己方核心城花 2 点占领" if w.lair_gate<0 else "守城  "+w.cities[w.lair_gate].name
		var delay=maxi(0,w.dragon_ready-w.cycle)
		return "龙巢  ·  "+w.db.units[w.DRAGON].name+"\n"+gate+("\n冷却 %d 轮"%delay if delay>0 else "\n库存可用")
	var site=w.site_at(id)
	var status="先占领 "+w.cities[id].name if w.cities[id].owner!=w.player else ("已认领" if site.claimed else "%d 金解锁，另付卡价"%w.site_cost)
	if site.sold: status="本轮已售 · 下轮恢复名额"
	return site.name+"  ·  "+w.cities[id].name+"\n"+w.db.units[site.units[0]].name+" / "+w.db.units[site.units[1]].name+"\n"+status

func _get_tooltip(at:Vector2)->String:
	if w==null or moving or not hover_changed.get_connections().is_empty(): return ""
	var id=_pick(at)
	if id==DRAGON: return wild_text(id)
	if id<0: return ""
	if id>=points.size(): return wild_text(id-points.size())
	var c=w.cities[id]
	var ruler=w.cfg.races[c.owner] if c.owner>=0 else "中立"
	var order=orders[id]
	var hint=order.reason
	if order.legal: hint=w.order_label(id,order)+" ⚡ %d"%order.cost
	if c.owner==-1:
		var siege=w.action_at(id)
		if siege.legal:
			hint=(hint+" / " if order.legal else "")+w.order_label(id,siege)+" ⚡ %d"%siege.cost
	var adj=[]
	for k in w.neighbors(id): adj.append(w.cities[k].name)
	return "%s  %s级  ·  %s\n驻军 %d 团   军力 %d     %s\n直达  %s"%[c.name,TIERS[c.level],ruler,w.defense(c).size(),roundi(w.power(w.defense(c))),hint,"、".join(adj)]

func cancel_drag():
	wild_hot=-1
	moving=false
	held_button=0
	mouse_default_cursor_shape=Control.CURSOR_ARROW
	set_hover(-1)

func _gui_input(event):
	if w==null: return
	if event is InputEventMouseMotion:
		if moving:
			if event.position.distance_squared_to(pressed_at)>25: dragged=true
			if dragged:
				wild_hot=-1
				set_hover(-1)
				camera.focus=-1
				pan=anchor+event.position-pressed_at
				update_camera()
				mouse_default_cursor_shape=Control.CURSOR_DRAG
		else: _hover_at(event.position)
		return
	if not event is InputEventMouseButton: return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed and not moving:
			change_zoom(1.2 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.2,event.position)
			_hover_at(event.position)
		accept_event()
		return
	if event.button_index not in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE]: return
	accept_event()
	if event.pressed:
		if moving: return
		moving=true
		held_button=event.button_index
		pressed_at=event.position
		anchor=pan
		dragged=false
		down_id=_pick(event.position)
	elif moving and held_button==event.button_index:
		moving=false
		held_button=0
		var id=_pick(event.position)
		_hover_at(event.position)
		if dragged or event.button_index!=MOUSE_BUTTON_LEFT or id!=down_id: return
		if pressed_at.distance_squared_to(event.position)>25 or not Rect2(Vector2.ZERO,size).has_point(event.position): return
		if id<=stalls.KEY: spell_pressed.emit(stalls.KEY-id)
		elif id==DRAGON: lair_pressed.emit()
		elif id==BLANK: blank_pressed.emit()
		elif id>=points.size(): site_pressed.emit(id-points.size())
		else: city_pressed.emit(id)

func _territory(owner:int)->Color:
	return Landmark.EDGES[Landmark.allegiance(w,owner)]

func begin_transfer(id:int,old_owner:int):
	if not camera.get("detail",true) or old_owner==w.cities[id].owner: return
	if not Rect2(Vector2.ZERO,size).has_point(bases[id]): return
	stop_motion()
	elapsed=0.
	terrain.begin_transfer(w,id,old_owner)
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	queue_redraw()

func skip_transfer():
	if terrain.changing<0: return
	terrain.end_transfer()
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	queue_redraw()

func _process(delta):
	if w==null or not is_visible_in_tree(): return
	if terrain.changing>=0:
		elapsed+=delta
		if elapsed>=1.28 or not Rect2(Vector2.ZERO,size).has_point(bases[terrain.changing]):
			skip_transfer()
		else:
			terrain.animate_transfer(elapsed)
			viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
			queue_redraw()
	elif terrain.detailed and not moving and not observing and camera.get("motion",true):
		idle_time+=delta
		idle_tick+=delta
		if idle_tick>=1./30.:
			var span=Vector2(size.x,size.y/SLOPE)/scale_factor()
			terrain.idle(idle_time,Rect2(Vector2(lens.position.x,camera.center.y/SLOPE)-span*.5,span).grow(48))
			motion.advance(self,idle_time,idle_tick)
			idle_tick=0.
			viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
			queue_redraw()
	elif moving and dragged: stop_motion()

func _wild_card():
	var p=wild_point(wild_hot)
	var r=wild_radius(wild_hot)
	var extent=Vector2(262,95)
	# Prefer the side away from the parent city, then try above and below.
	# At the coast a side-only popup can hide both the link and its endpoint.
	var owner=w.lair_gate if wild_hot==DRAGON else wild_hot
	var link=Rect2(p,Vector2.ZERO)
	if owner>=0: link=link.expand(bases[owner]).grow(radii[owner]*.8)
	var candidates=[
		p+Vector2(r+18.,-extent.y*.6),p-Vector2(r+18.+extent.x,extent.y*.6),
		p-Vector2(extent.x*.5,r*1.34+extent.y+14.),p+Vector2(-extent.x*.5,r*.7+54.)]
	var box=Rect2()
	var best=INF
	for pos in candidates:
		var safe=pos.clamp(Vector2(8,8),size-extent-Vector2(8,15))
		var rect=Rect2(safe.round(),extent)
		var score=safe.distance_to(pos)
		if rect.grow(r).has_point(p): score+=5000.
		if rect.intersects(link): score+=1000.
		if rect.intersects(royal) or over_rival(rect): score+=2000.
		if score<best:
			box=rect
			best=score
	if motion.active:
		var key=wild_hot if wild_hot==DRAGON else points.size()+wild_hot
		box.position.y+=7.*(1.-motion.weight(key))
	Marks.Art.plate(self,box,Color("192f46"),Color("0c1729"),Landmark.EDGES[4],6,2.)
	var lines=wild_text(wild_hot).split("\n")
	for i in lines.size():
		draw_string(font,box.position+Vector2(0,26+26*i),lines[i],HORIZONTAL_ALIGNMENT_CENTER,extent.x,17 if i==0 else 15,Marks.CREAM if i==1 else Marks.GOLD)

func _transfer_fx(id:int):
	var k=clampf((elapsed-.26)/.8,0.,1.)
	if k<=0. or k>=1.: return
	var p=bases[id]
	var r=radii[id]
	var glow=Color("fff0b3",sin(k*PI))
	Marks.ring(self,p,r*(.75+.65*k),SLOPE,glow,false)
	for j in 15:
		var a=j*2.4
		var q=p+Vector2(cos(a)*r,sin(a)*r*SLOPE)*(.6+.56*k)
		q.y-=r*(.55+.26*sin(3.*a))*sin(PI*k)
		draw_circle(q,2.1,glow,true,-1,true)

func _draw():
	if bases.is_empty(): return
	var home=w.parties[w.player].king
	var view=Rect2(Vector2.ZERO,size)
	if terrain.changing>=0: _transfer_fx(terrain.changing)
	if observing:
		if royal.has_area(): Marks.crown(self,royal)
		return
	if not route_preview.is_empty():
		var start=home
		for stop in route_preview:
			var road=road_line(start,stop)
			var zone=w.shop_zone(stop)
			if road.size()>1:
				draw_polyline(road,Color("131c33ad"),5.5,true)
				draw_polyline(road,Color("cca8ff") if zone>=0 else Color("ffda77"),2.4,true)
			start=stop
	if motion.active: motion.draw(self)
	elif wild_hot!=-1:
		var city=w.lair_gate if wild_hot==DRAGON else wild_hot
		if city>=0:
			var a=wild_point(wild_hot)
			var b=bases[city]
			var dir=a.direction_to(b)
			var foreshorten=Vector2(dir.x,dir.y/SLOPE).length()
			marks.connector(self,a+dir*wild_radius(wild_hot)/foreshorten,b-dir*radii[city]/foreshorten,Landmark.EDGES[4])
	for id in terrain.habitats:
		var p=wild_point(id)
		var r=wild_radius(id)
		if view.grow(r+5).has_point(p): marks.border(self,p,r+2.,id==wild_hot)
	for id in ([focus_city,hot] if hot!=focus_city and not motion.active else [focus_city]):
		if id>=0:
			Marks.ring(self,bases[id],city_radius(id),SLOPE,Marks.GOLD if id==focus_city else Marks.CREAM,id==focus_city)
	marks.draw(self)
	stalls.draw(self)
	if wild_hot!=-1: _wild_card()
	for side in king_pins:
		var id=w.parties[side].king
		if id==terrain.changing and elapsed<.96: continue
		var box=king_pins[side]
		if not view.intersects(box): continue
		var ally=w.parties[w.player].ally==side
		var end=Vector2(box.get_center().x,box.end.y-4)
		if absf(end.x-spires[id].x)>1:
			draw_line(spires[id],end,Marks.INK,5,true)
			draw_line(spires[id],end,Marks.CREAM,2,true)
		Marks.royal_pin(self,box,ally)
	if royal.has_area() and view.intersects(royal) and (home!=terrain.changing or elapsed>=.96): motion.crown(self,royal)
