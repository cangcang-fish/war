extends SceneTree

# Headless regression for the v2 map at the size used by main.map_ui().
# --script tests/region_view.gd [-- --maps=128 --all]
const Regions = preload("../core/map/regions.gd")
const Generator = preload("../core/map/generator.gd")
const Campaign = preload("../core/campaign.gd")
const View = preload("../view/continent.gd")
const HUD = preload("../view/hud.gd")
const PANEL = Vector2(1440,606)
const WINDOW = Rect2(Vector2.ZERO,PANEL)
const STARTUP_SCALE = 1152.0/1440.0 # 1152 x 720 window, 1440 x 900 canvas
const CITY_HALF = Vector2(51,41) # Crown top, site crest, action badge and name plate
const LAIR_BOX = Rect2(View.LAIR-Vector2(48,33),Vector2(96,66))
const SEEDS = [0,1,2,3,20261225]
var view = View.new()
var world = Campaign.new()
var received = []
var errors = 0
var context = ""
var min_gap = INF
var min_margin = INF
var selections = 0
var habitats = 0
var lairs = 0
var bridges = 0
var island_checks = 0
var max_name_width = 0.
var max_name_height = 0.
var checked_text = {}

func _initialize():
	run.call_deferred()

func check(ok, label):
	if not ok:
		errors += 1
		if errors<=14: push_error("%s %s" % [context,label])

func geometry(map):
	# Project the square snapshot into the same 1000 x 650 drawing space.
	# Bounds are conservative for level V, including a possible royal crown.
	var bounds = Rect2(Vector2.ZERO,View.EXTENT)
	var points = PackedVector2Array()
	var boxes = []
	for node in map.nodes:
		var p = Vector2(node.x,node.y*.65)
		var box = Rect2(p-CITY_HALF,2*CITY_HALF)
		check(bounds.encloses(box),"clipped city %d" % node.id)
		min_margin=minf(min_margin,minf(minf(box.position.x,box.position.y),minf(1000-box.end.x,650-box.end.y)))
		if map.players>=3: check(not box.intersects(LAIR_BOX),"lair collision %d" % node.id)
		for other in points:
			var gap = ((p-other).abs()-2*CITY_HALF).max(Vector2.ZERO).length()
			min_gap = minf(min_gap,gap)
			if gap<=0: check(false,"city overlap %d" % node.id)
		boxes.append(box)
		points.append(p)
	for i in map.edges.size():
		var edge = map.edges[i]
		var p = points[edge[0]]
		var q = points[edge[1]]
		var span = Rect2(p,Vector2.ZERO).expand(q).grow(5)
		for k in boxes.size():
			if k in edge or not span.intersects(boxes[k],true): continue
			if cuts(p,q,boxes[k]): check(false,"road %s crosses city %d" % [edge,k])
			var plate = Rect2(points[k]+Vector2(-50,15),Vector2(100,24))
			if cuts(p,q,plate.grow(4)): check(false,"road stroke overlaps label %d" % k)
			if k%12 in [3,4,8,11]:
				var crest = points[k]+View.SITE_MARK
				if Geometry2D.get_closest_point_to_segment(crest,p,q).distance_to(crest)<18:
					check(false,"road stroke overlaps habitat %d" % k)
		if map.players>=3 and cuts(p,q,LAIR_BOX.grow(4)):
			check(false,"road %s crosses lair" % [edge])
		for j in i:
			var other = map.edges[j]
			if other[0] in edge or other[1] in edge: continue
			if Geometry2D.segment_intersects_segment(p,q,points[other[0]],points[other[1]])!=null:
				check(false,"crossing %s / %s" % [edge,other])

func cuts(p:Vector2,q:Vector2,box:Rect2):
	if box.has_point(p) or box.has_point(q): return true
	var a = box.position
	var b = box.end
	var c = Vector2(a.x,b.y)
	var d = Vector2(b.x,a.y)
	return (Geometry2D.segment_intersects_segment(p,q,a,c)!=null
		or Geometry2D.segment_intersects_segment(p,q,c,b)!=null
		or Geometry2D.segment_intersects_segment(p,q,b,d)!=null
		or Geometry2D.segment_intersects_segment(p,q,d,a)!=null)

func button(at:Vector2,index:int,pressed:bool):
	var e = InputEventMouseButton.new()
	e.position=at
	e.button_index=index
	e.pressed=pressed
	view._gui_input(e)

func motion(at:Vector2):
	var e = InputEventMouseMotion.new()
	e.position=at
	view._gui_input(e)

func tap(at:Vector2,kind:String,id=-1):
	received.clear()
	# Round to a physical pixel in the default window, including HUD offset.
	at=((view.position+at)*STARTUP_SCALE).round()/STARTUP_SCALE-view.position
	check(WINDOW.has_point(at),"tap outside map")
	button(at,MOUSE_BUTTON_LEFT,true)
	button(at,MOUSE_BUTTON_LEFT,false)
	check(received==([[kind,id]] if kind!="" else []),"tap %s -> %s, expected %s %d" % [at,received,kind,id])
	if kind=="city": selections+=1
	if kind=="site": habitats+=1
	if kind=="lair": lairs+=1

func drag(start:Vector2,delta:Vector2,index:int):
	received.clear()
	button(start,index,true)
	motion(start+delta)
	button(start+delta,index,false)
	check(not view.moving and view.dragged and received.is_empty(),"drag also selected a node")

func text_fits(text:String,px:int,width:float):
	var key = [text,px,width]
	if checked_text.has(key): return
	checked_text[key]=true
	var measured = view.font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px)
	check(measured.x>0 and measured.x<=width,"%s needs %.1f of %.1f" % [text,measured.x,width])
	# The line height includes font padding. Inspect ink relative to the
	# draw_string baseline instead. Site and action badges hold a single glyph.
	var ts = TextServerManager.get_primary_interface()
	var top = INF
	var bottom = -INF
	var fits = true
	for i in text.length():
		if text[i]==" ": continue
		var outline = []
		for rid in view.font.get_rids():
			var glyph = ts.font_get_glyph_index(rid,px,text.unicode_at(i),0)
			if glyph==0: continue
			outline=ts.font_get_glyph_contours(rid,px,glyph).get("points",[])
			break
		check(not outline.is_empty(),"missing font outline %s" % text[i])
		for v in outline:
			top=minf(top,v.y)
			bottom=maxf(bottom,v.y)
			var dx = v.x-measured.x*.5
			if width==20 and absf(dx)+absf(v.y+5)>14: fits=false # habitat diamond
			if width==18 and Vector2(dx,v.y+5).length()>10.5: fits=false # cost disc
	if width>=24: # City or lair plates are 24 or 23 high, baseline at center+6.
		var half = 11.5 if width==92 else 12.
		fits=top+6>=-half and bottom+6<=half
	check(fits,"glyph outside marker %s" % text)
	if px==16:
		max_name_width=maxf(max_name_width,measured.x)
		max_name_height=maxf(max_name_height,bottom-top)

func city(id:int):
	view.overview()
	var c = world.cities[id]
	var p = view.points[id]
	var at = view.to_screen(p)
	var visual = Rect2(view.to_screen(p-CITY_HALF),2*CITY_HALF*view.scale_factor())
	check(WINDOW.encloses(visual),"clipped projected city %d" % id)
	check(view.to_map(at).distance_to(p)<.001 and view.city_at(at)==id,"projection %d" % id)
	var ground=view.terrain.point(id)
	var xz=Vector2(ground.x,ground.z)
	check(view.terrain._region(xz)==id/12 and view.terrain._shore(xz)>0,"city %d outside its island" % id)
	island_checks+=1
	motion(at)
	check(view.hot==id and view.mouse_default_cursor_shape==Control.CURSOR_POINTING_HAND,"hover %d" % id)
	var tip = view._get_tooltip(at)
	check(tip.contains(c.name) and tip.contains(View.TIERS[c.level]),"city tooltip %d" % id)
	for neighbor in world.neighbors(id):
		check(tip.contains(world.cities[neighbor].name),"missing road in tooltip")
	text_fits(c.name,16,67)
	tap(at,"city",id)
	var r=view.city_radius(id)
	tap(at+Vector2(-.45,.16)*r,"city",id)
	tap(at+Vector2(.45,.16)*r,"city",id)
	if view.orders[id].legal:
		text_fits(str(view.orders[id].cost),15,18)
		tap(at.lerp(view.spires[id],.58),"city",id)
	var site=world.site_at(id)
	if not site.is_empty():
		text_fits(site.name.left(1),13,20)
		var site_tip=view._get_tooltip(view.sites[id])
		check(site_tip.contains(site.name) and site_tip.contains(world.db.units[site.units[0]].name),"site tooltip %d"%id)
		tap(view.sites[id],"site",id)
		tap(view.sites[id]+Vector2(-view._site_size()*.7,0),"site",id)
	else:
		check(not view.sites.has(id),"unexpected crest %d"%id)
	view.center_on(id)
	check(view.zoom>1.0 and view.city_at(view.to_screen(p))==id,"center %d" % id)
	if view.tags.has(id): tap(view.tags[id].get_center(),"city",id)
	view.change_zoom(10.,view.to_screen(p))
	check(is_equal_approx(view.scale_factor(),5.) and view.city_at(view.to_screen(p))==id,"max zoom %d"%id)
	tap(view.to_screen(p),"city",id)
	if not site.is_empty() and WINDOW.has_point(view.sites[id]): tap(view.sites[id],"site",id)

func camera_inputs(cam):
	view.overview()
	var start = view.to_screen(view.points[0])
	received.clear()
	button(start,MOUSE_BUTTON_LEFT,true)
	button(view.to_screen(view.points[1]),MOUSE_BUTTON_LEFT,false)
	check(received.is_empty(),"mismatched press/release selected a city")
	drag(start,Vector2(6,0),MOUSE_BUTTON_LEFT)
	var mid = view.to_screen(View.LAIR)
	var anchor = view.to_screen(view.points[0])
	button(anchor,MOUSE_BUTTON_WHEEL_UP,true)
	check(is_equal_approx(view.zoom,1.2) and view.to_screen(view.points[0]).distance_to(anchor)<.001,"wheel anchor")
	button(anchor,MOUSE_BUTTON_WHEEL_DOWN,true)
	check(is_equal_approx(view.zoom,1.),"wheel out")
	view.change_zoom(8.,mid)
	for index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_MIDDLE,MOUSE_BUTTON_RIGHT]:
		var before = view.pan
		drag(mid,Vector2(12,-9),index)
		check(view.pan.is_equal_approx(before+Vector2(12,-9)),"pan delta")
	var limit = PANEL*Vector2(.34,.4)
	drag(mid,Vector2(9000,9000),MOUSE_BUTTON_LEFT)
	check(view.pan.is_equal_approx(limit),"top-left clamp")
	drag(mid,Vector2(-9000,-9000),MOUSE_BUTTON_LEFT)
	check(view.pan.is_equal_approx(PANEL-limit-Vector2(1000,1000*View.SLOPE)*view.scale_factor()),"bottom-right clamp")
	var old_pan = view.pan
	view.bind_world(world,world.cities.size()-1,cam)
	check(view.pan.is_equal_approx(old_pan) and is_equal_approx(view.scale_factor(),5.),"camera reset during rebind")
	view.overview()
	check(view.zoom==1. and view.city_at(Vector2(-1,0))==-1,"overview or clipping")

func lair():
	view.overview()
	var mid = view.to_screen(View.LAIR)
	check(view.city_at(mid)==-1,"city hides map center")
	if not world.has_lair():
		check(not view.over_lair(mid) and view._get_tooltip(mid)=="","lair on a duel map")
		tap(mid,"")
		return
	text_fits("Ⅴ 龙巢",15,92)
	motion(mid)
	check(view.over_lair(mid) and view._get_tooltip(mid).contains("龙巢"),"dragon tooltip")
	check(view.mouse_default_cursor_shape==Control.CURSOR_POINTING_HAND,"dragon cursor")
	tap(mid,"lair")
	tap(view.to_screen(View.LAIR+Vector2(0,20)),"lair")
	view.change_zoom(2.5,mid)
	drag(mid,Vector2(-62,37),MOUSE_BUTTON_LEFT)
	tap(view.to_screen(View.LAIR),"lair")
	view.overview()

func inspect(m):
	var players = m.players
	var seat = m.map_seed % players
	if not world.start(seat,93,m.seats,m,seat):
		check(false,world.last_map_error)
		return
	var state = JSON.stringify([world.map_snapshot,world.sites,world.cities,world.parties,world.lair_gate,world.campaign_seed])
	var cam = {}
	var home = world.parties[seat].king
	view.bind_world(world,home,cam)
	# Flush the canvas on the four variants and sample map only. All input and
	# geometry probes are synchronous, even with --all and --quit-after 120.
	if m.map_seed in SEEDS: await process_frame
	check(view.points.size()==players*12 and view.snapshot.edges==m.edges,"bound map")
	check(view.links==world.neighbors(home) and view.orders.size()==players*12,"order state")
	check(world.has_lair()==(players>=3) and world.sites.size()==players*4,"site count")
	check(view.terrain._sectors==players,"island count")
	check(view.dragon.has_area()==(players>=3),"lair footprint")
	var crossings = 0
	for edge in m.edges:
		var a = edge[0]
		var b = edge[1]
		var span=view.terrain.bridges.get(Vector2i(mini(a,b),maxi(a,b)),PackedVector2Array())
		if a/12==b/12:
			check(span.is_empty(),"bridge inside region %s"%[edge])
			continue
		check(span.size()>1,"missing bridge %s"%[edge])
		var p=Vector2(m.nodes[a].x,m.nodes[a].y)
		var q=Vector2(m.nodes[b].x,m.nodes[b].y)
		for plank in span:
			check(plank.distance_to(Geometry2D.get_closest_point_to_segment(plank,p,q))<=29,"bridge outside road %s"%[edge])
		crossings+=1
	check(crossings==[0,0,3,6,8][players],"cross-region road count")
	bridges+=crossings
	view.overview()
	check(WINDOW.encloses(view.crown_rect()) and view.crown_rect().has_area(),"whole crown in overview")
	check(is_equal_approx(view.scale_factor(),PANEL.y/(1000*View.SLOPE+128)),"overview scale")
	for i in range(1,6): text_fits(View.TIERS[i],15,24)
	for node in m.nodes:
		check(view.points[node.id].is_equal_approx(Vector2(node.x,node.y*.65)),"point %d" % node.id)
		city(node.id)
	lair()
	camera_inputs(cam)
	view.toggle_detail()
	check(not view.terrain.detailed,"detail switch")
	check(JSON.stringify([world.map_snapshot,world.sites,world.cities,world.parties,world.lair_gate,world.campaign_seed])==state,"map controls changed campaign")
	if m.map_seed==20261225 and players>=3:
		# Set up an occupied core after checking read-only map interactions.
		var core = seat*12+11
		world.cities[core].owner=seat
		world.parties[seat].king=core
		check(world.claim_lair() and world.lair_owner()==seat,"claim dragon lair")
		view.bind_world(world,core,cam)
		await process_frame
		var at = view.to_screen(View.LAIR)
		check(view._get_tooltip(at).contains(world.cities[core].name),"controlled lair tooltip")
		tap(at,"lair")

func run():
	var maps = 128
	var all_maps = false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--maps="): maps=clampi(int(arg.trim_prefix("--maps=")),4,5000)
		if arg=="--all": all_maps=true
	var hud = HUD.new()
	root.add_child(hud)
	hud.place(view,0,72,PANEL.x,PANEL.y)
	view.city_pressed.connect(func(id): received.append(["city",id]))
	view.site_pressed.connect(func(id): received.append(["site",id]))
	view.lair_pressed.connect(func(): received.append(["lair",-1]))
	for players in [2,3,4]:
		min_margin=INF
		min_gap=INF
		var views = 0
		var seeds = range(maps)+[20261225]
		for i in seeds:
			context="%d seats seed %d" % [players,i]
			var m = Regions.generate(world.db,i,Generator.seats_for(i),players)
			if m.is_empty():
				check(false,"generation")
				continue
			check(m.edges.size()==[0,0,35,54,72][players],"road count")
			geometry(m)
			if all_maps or i in SEEDS:
				await inspect(m)
				views+=1
		print("regions ",players," maps=",seeds.size()," views=",views," panel=",PANEL,
			" min_margin=%.2f min_gap=%.2f" % [min_margin*view._base_scale(),min_gap*view._base_scale()])
	print("region input city=",selections," site=",habitats," lair=",lairs," bridges=",bridges,
		" city_island=",island_checks," font=",view.font.get_font_name()," labels=",checked_text.size(),
		" name_width=",max_name_width," ink_height=",max_name_height," errors=",errors)
	quit(int(errors>0))
