extends Control
# Logical drawing coordinates are fixed at 1000 x 650. The inverse camera
# transform is also used for picking. Pan/zoom never mutate a campaign.
signal city_pressed(id:int)
signal site_pressed(id:int)
signal lair_pressed
const LAIR=Vector2(500,325)
const SITE_MARK=Vector2(-36,-11)
signal hover_changed(id:int)
const Terrain=preload("terrain.gd")
const HUD=preload("hud.gd")
const TEXT=Color("f7ebcd")
const GOLD=Color("ffdc83")
const DARK=Color("11212c")
const MARCH=Color("73eee2")
const SIEGE=Color("ff9b65")
const FLAGS=[Color("62bcfc"),Color("ff8870"),Color("c3a2ff"),Color("63e3a1")]
const TIERS=["","Ⅰ","Ⅱ","Ⅲ","Ⅳ","Ⅴ"]
const SLOTS="SABXYC"
const EXTENT=Vector2(1000,650)

var terrain=Terrain.new()
var w
var focus_city=-1
var hot=-1
var points=PackedVector2Array()
var camera={}
var pan=Vector2.ZERO
var zoom=1.0
var moving=false
var dragged=false
var pressed_at=Vector2.ZERO
var anchor=Vector2.ZERO
var down_id=-1
var links=[]
var orders=[]
var font:Font

func _ready():
	clip_contents=true
	mouse_filter=Control.MOUSE_FILTER_STOP
	if not terrain.get_parent():
		terrain.show_behind_parent=true
		add_child(terrain)
	mouse_exited.connect(exit_hover)

static func faction_color(code:String)->Color:
	return FLAGS["HOUE".find(code)] if code in ["H","O","U","E"] else Color("c0beaa")

func bind_world(world,selected:int,state:Dictionary):
	font=get_theme_default_font()
	camera=state
	if points.is_empty() or w!=world or points.size()!=world.cities.size() or terrain.map_seed!=world.map_snapshot.map_seed or terrain.edges!=world.map_snapshot.edges:
		w=world
		points.clear()
		for node in w.map_snapshot.nodes: points.append(Vector2(node.x,node.y*.65))
		terrain.configure(w.map_snapshot,points,camera.get("detail",true))
	focus_city=selected
	hot=-1
	links=w.neighbors(selected)
	orders=[]
	for i in points.size(): orders.append(w.action_at(i))
	zoom=camera.get("zoom",1.0)
	pan=camera.get("pan",Vector2.ZERO)
	update_camera()

func scale_factor()->float:
	return minf(size.x/EXTENT.x,size.y/EXTENT.y)*zoom

func to_screen(world_point:Vector2)->Vector2:
	return pan+world_point*scale_factor()

func to_map(screen_point:Vector2)->Vector2:
	return (screen_point-pan)/scale_factor()

func update_camera():
	var span=EXTENT*scale_factor()
	pan.x=clampf(pan.x,minf(0,size.x-span.x),0) if span.x>=size.x else (size.x-span.x)*.5
	pan.y=clampf(pan.y,minf(0,size.y-span.y),0) if span.y>=size.y else (size.y-span.y)*.5
	camera.zoom=zoom
	camera.pan=pan
	terrain.position=pan
	terrain.scale=Vector2.ONE*scale_factor()
	queue_redraw()

func change_zoom(factor:float,at:Vector2):
	var before=to_map(at)
	zoom=clampf(zoom*factor,1.0,2.5)
	pan=at-before*scale_factor()
	update_camera()

func center_on(id:int):
	if id<0 or id>=points.size(): return
	zoom=maxf(zoom,1.65)
	pan=size*.5-points[id]*scale_factor()
	update_camera()

func overview():
	zoom=1
	pan=Vector2.ZERO
	update_camera()

func toggle_detail():
	camera.detail=not terrain.detailed
	terrain.detailed=camera.detail
	terrain.queue_redraw()

func city_at(at:Vector2)->int:
	if not Rect2(Vector2.ZERO,size).has_point(at): return -1
	var coord=to_map(at)
	for i in points.size():
		var d=coord-points[i]
		if absf(d.x)<=51 and d.y>=-40 and d.y<=40: return i
	return -1

func exit_hover():
	if not moving: set_hover(-1)

func set_hover(id:int):
	if hot==id: return
	hot=id
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if hot>=0 else Control.CURSOR_ARROW
	hover_changed.emit(hot)
	queue_redraw()

func _get_tooltip(at:Vector2)->String:
	if over_lair(at):
		return "Ⅴ  龙巢  ·  烬天古龙\n"+("从任一己方核心城派国王占领" if w.lair_gate<0 else "争夺 "+w.cities[w.lair_gate].name+" 可切断招募")
	var id=city_at(at)
	if id<0: return ""
	var c=w.cities[id]
	var ruler=w.cfg.races[c.owner] if c.owner>=0 else "中立"
	var order=orders[id]
	var hint=order.reason
	if order.legal: hint=("行军" if order.cost==1 else "攻城")+" · %d 点"%order.cost
	var adj=[]
	for k in w.neighbors(id): adj.append(w.cities[k].name)
	var extra=""
	var site=w.site_at(id)
	if not site.is_empty():
		extra="\n"+site.name+"  ·  "+w.db.units[site.units[0]].name+" / "+w.db.units[site.units[1]].name
	return "%s  %s级  ·  %s  ·  %s兵源\n驻军 %d 团   军力 %d     %s\n直达  %s"%[c.name,TIERS[c.level],ruler,w.cfg.races[c.local],w.defense(c).size(),roundi(w.power(w.defense(c))),hint,"、".join(adj)]+extra

func over_lair(at:Vector2)->bool:
	return w!=null and w.has_lair() and Rect2(LAIR-Vector2(47,33),Vector2(94,66)).has_point(to_map(at))

func _gui_input(event):
	if event is InputEventMouseMotion:
		if moving:
			if event.position.distance_squared_to(pressed_at)>25: dragged=true
			if dragged:
				pan=anchor+event.position-pressed_at
				update_camera()
				mouse_default_cursor_shape=Control.CURSOR_DRAG
		else:
			set_hover(city_at(event.position))
			if hot<0: mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if over_lair(event.position) else Control.CURSOR_ARROW
		return
	if not event is InputEventMouseButton: return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed:
			change_zoom(1.2 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.2,event.position)
			set_hover(city_at(event.position))
		accept_event()
		return
	if event.button_index not in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE]: return
	accept_event()
	if event.pressed:
		moving=true
		pressed_at=event.position
		anchor=pan
		dragged=false
		down_id=city_at(event.position)
	elif moving:
		moving=false
		mouse_default_cursor_shape=Control.CURSOR_ARROW
		var id=city_at(event.position)
		set_hover(id)
		if not dragged and event.button_index==MOUSE_BUTTON_LEFT:
			if over_lair(pressed_at) and over_lair(event.position):
				lair_pressed.emit()
			elif id>=0 and id==down_id:
				if not w.site_at(id).is_empty() and to_map(event.position).distance_to(points[id]+SITE_MARK)<15:
					site_pressed.emit(id)
				else: city_pressed.emit(id)

func _draw():
	if points.is_empty(): return
	draw_set_transform(pan,0,Vector2.ONE*scale_factor())
	var home=w.parties[w.player].king
	for layer in 3:
		for edge in w.map_snapshot.edges:
			var a=int(edge[0])
			var b=int(edge[1])
			var near=a==focus_city or b==focus_city
			var hover=hot>=0 and (a==hot or b==hot)
			var other=b if a==home else a
			var active=(a==home or b==home) and orders[other].legal
			if (2 if active else (1 if near or hover else 0))!=layer: continue
			var tint=Color("d8c28c")
			if near or hover: tint=GOLD
			if active: tint=MARCH if orders[other].cost==1 else SIEGE
			draw_route(a,b,tint,near or hover or active,active)
	if w.has_lair(): draw_lair()
	for id in points.size():
		if id!=hot and id!=focus_city: draw_city(id)
	if hot>=0 and hot!=focus_city: draw_city(hot)
	draw_city(focus_city)

func bridge_center(a:int,b:int)->Vector2:
	var version=int(w.map_snapshot.map_version)
	var region_size=12 if version==2 else 6
	if version==0 or a/region_size==b/region_size: return Vector2.INF
	var p=points[a]
	var q=points[b]
	if version==2: return p.lerp(q,.5)
	var t=(500-p.x)/(q.x-p.x) if absf(p.x-q.x)>absf(p.y-q.y) else (325-p.y)/(q.y-p.y)
	return p.lerp(q,clampf(t,.25,.75))

func draw_route(a:int,b:int,tint:Color,bright:bool,active:bool):
	var p=points[a]
	var q=points[b]
	var along=p.direction_to(q)
	var cross=along.orthogonal()
	draw_line(p+Vector2(0,2),q+Vector2(0,2),Color("14232861"),9,true)
	draw_line(p,q,Color("493d30"),8 if bright else 6,true)
	draw_line(p,q,tint.darkened(.15),5 if bright else 3.5,true)
	draw_dashed_line(p,q,tint.lightened(.35),1.6,5,true,true)
	var center=bridge_center(a,b)
	if center.is_finite():
		var region_size=12 if w.map_snapshot.map_version==2 else 6
		var half=22 if a%region_size==region_size-1 else 20
		for side in [-1,1]:
			var start=center+cross*7*side
			draw_line(start-along*(half+2),start+along*(half+2),DARK,3,true)
		for k in range(-half,half+1,4):
			var part=center+along*k
			draw_line(part-cross*5.8,part+cross*5.8,tint if bright else Color("b4895c"),3.2,true)
	if active:
		var d=along if a==w.parties[w.player].king else -along
		# The space between the southern capital and its northern neighbour
		# can be just eight pixels after the city labels have been painted.
		var compact=absf(d.y)>.9 and p.distance_squared_to(q)<10000
		var length=3.0 if compact else 7.0
		var base=(p+q)*.5-d*(3.5 if compact else 5.0)
		var tip=(p+q)*.5+d*length
		var offset=1.0 if compact else 2.0
		var wing=cross*(5 if compact else 8)
		draw_colored_polygon([tip+d*offset,base+wing,base-wing],DARK)
		draw_colored_polygon([tip,base+d*offset+wing*.64,base+d*offset-wing*.64],tint)

func plaque(p:Vector2,width:float,height:float,fill:Color,outline:Color):
	var x=width*.5
	var y=height*.5
	var shape=PackedVector2Array([p+Vector2(-x+4,-y),p+Vector2(x-4,-y),p+Vector2(x,-y+4),p+Vector2(x,y-4),p+Vector2(x-4,y),p+Vector2(-x+4,y),p+Vector2(-x,y-4),p+Vector2(-x,-y+4)])
	draw_colored_polygon(shape,fill)
	shape.append(shape[0])
	draw_polyline(shape,outline,1.4,true)

func rect(p:Vector2,x:float,y:float,width:float,height:float,shade:Color):
	draw_rect(Rect2(p+Vector2(x,y),Vector2(width,height)),shade)

func tower(p:Vector2,x:int,h:int,stone:Color,roof:Color,pointed:bool):
	var top=p+Vector2(x,9-h)
	rect(top,-6,0,12,h,DARK)
	rect(top,-5,0,10,h-1,stone)
	rect(top,1,0,4,h-1,stone.darkened(.28))
	rect(top,-2,4,3,4,DARK)
	rect(top,-2,4,1,3,Color("ffe19b"))
	if pointed:
		draw_colored_polygon([top+Vector2(-8,1),top+Vector2(0,-8),top+Vector2(8,1)],DARK)
		draw_colored_polygon([top+Vector2(-6,0),top+Vector2(0,-7),top+Vector2(6,0)],roof)
		draw_colored_polygon([top,top+Vector2(0,-7),top+Vector2(6,0)],roof.darkened(.35))
	else:
		rect(top,-7,-3,14,5,DARK)
		for i in 3: rect(top,-6+i*5,-2,3,4,stone)

func fortress(p:Vector2,level:int,cloth:Color,royal:bool):
	var stone=Color("edcf95") if level>=4 else Color("d6c8ac")
	var trim=cloth.darkened(.16)
	draw_colored_polygon([p+Vector2(-26,7),p+Vector2(0,-5),p+Vector2(27,7),p+Vector2(0,18)],Color("172027b6"))
	if level>=4:
		tower(p+Vector2(0,-3),-12,23,stone.darkened(.16),trim,true)
		tower(p+Vector2(0,-3),12,23,stone.darkened(.16),trim,true)
	if level>=2:
		tower(p,0,17+level*2,stone,trim,level>=3)
		rect(p,-17,-3,34,14,DARK)
		rect(p,-16,-2,32,12,stone.darkened(.18))
	tower(p,-14 if level>=2 else 0,14+level,stone,trim,level==1 or level==5)
	if level>=2:
		tower(p,14,14+level,stone,trim,level==5)
		rect(p,-8,-2,16,13,stone)
		rect(p,-9,-3,18,3,trim)
		rect(p,-4,4,8,7,DARK)
		draw_circle(p+Vector2(0,4),4,DARK)
		rect(p,-2,5,4,5,Color("845d42"))
	var pole=p+Vector2(-20,-28)
	rect(pole,-1,0,2,25,DARK)
	draw_colored_polygon([pole,pole+Vector2(15,1),pole+Vector2(11,5),pole+Vector2(15,10),pole+Vector2(0,9)],cloth)
	rect(pole,-1,0,2,3,GOLD)
	if royal:
		var crown=p+Vector2(1,-32)
		draw_colored_polygon([crown+Vector2(-8,4),crown+Vector2(-10,-6),crown+Vector2(-4,-2),crown+Vector2(0,-9),crown+Vector2(4,-2),crown+Vector2(10,-6),crown+Vector2(8,4)],DARK)
		draw_colored_polygon([crown+Vector2(-7,3),crown+Vector2(-8,-3),crown+Vector2(-3,0),crown+Vector2(0,-7),crown+Vector2(3,0),crown+Vector2(8,-3),crown+Vector2(7,3)],GOLD)

func draw_lair():
	var p=LAIR
	var heat=Color("f2854f")
	var owner=w.lair_owner()
	var edge=faction_color(w.seats[owner]) if owner>=0 else GOLD
	if owner>=0: draw_dashed_line(p,points[w.lair_gate],edge,2,5)
	draw_circle(p-Vector2(0,6),25,DARK)
	draw_arc(p-Vector2(0,6),24,0,TAU,32,edge,2,true)
	for side in [-1,1]:
		var wing=PackedVector2Array()
		for v in [Vector2(2,-12),Vector2(16,-24),Vector2(30,-22),Vector2(19,-16),Vector2(22,-7),Vector2(11,-11),Vector2(5,-2)]:
			wing.append(p+Vector2(v.x*side,v.y))
		draw_colored_polygon(wing,Color("b34a31"))
		draw_polyline(wing,heat,1.6)
	draw_colored_polygon([p+Vector2(-7,-21),p+Vector2(0,-14),p+Vector2(7,-21),p+Vector2(6,-4),p+Vector2(0,5),p+Vector2(-6,-4)],GOLD)
	for side in [-1,1]: rect(p,side*3-1,-10,2,4,DARK)
	plaque(p+Vector2(0,20),96,23,Color("481f22"),edge)
	draw_string(font,p+Vector2(-46,26),"Ⅴ 龙巢",HORIZONTAL_ALIGNMENT_CENTER,92,15,GOLD)

func draw_city(id:int):
	var c=w.cities[id]
	var p=points[id]
	var selected=id==focus_city
	var owned=c.owner>=0
	var code=w.seats[c.owner] if owned else ""
	var color=faction_color(code)
	var crown=owned and w.parties[c.owner].king==id
	var order=orders[id]
	var action_color=MARCH if order.cost==1 else SIEGE
	var border=GOLD if selected else (TEXT if id==hot else color)
	var glow=GOLD if selected else (action_color if order.legal else color)
	if selected or id==hot or order.legal or id in links:
		draw_circle(p-Vector2(0,4),34,Color(glow,.16))
		draw_arc(p-Vector2(0,4),32,0,TAU,56,glow,2.6 if selected else 1.4,true)
		if selected: draw_arc(p-Vector2(0,4),36,0,TAU,56,Color(GOLD,.7),1.25,true)
	fortress(p,c.level,color,crown)
	var site=w.site_at(id)
	if not site.is_empty():
		var crest=p+SITE_MARK
		var ink=GOLD if not site.claimed else color
		var diamond=PackedVector2Array([crest+Vector2(0,-14),crest+Vector2(14,0),crest+Vector2(0,14),crest+Vector2(-14,0),crest+Vector2(0,-14)])
		draw_colored_polygon(diamond.slice(0,4),DARK)
		draw_polyline(diamond,ink,1.7,true)
		draw_string(font,crest+Vector2(-10,5),site.name.left(1),HORIZONTAL_ALIGNMENT_CENTER,20,13,ink)
	var tag=p+Vector2(0,27)
	var fill=HUD.SHADES["HOUE".find(code)].darkened(.32) if owned else Color("253334")
	if selected: fill=Color("493b27")
	plaque(tag,100,24,fill,border)
	# A fixed-width plate keeps all label areas inside the validated hit boxes.
	draw_string(font,tag+Vector2(-47,6),c.name,HORIZONTAL_ALIGNMENT_CENTER,67,16,GOLD if selected else TEXT)
	draw_line(tag+Vector2(21,-7),tag+Vector2(21,7),Color(border,.5),1)
	draw_string(font,tag+Vector2(22,6),TIERS[c.level],HORIZONTAL_ALIGNMENT_CENTER,24,15,border)
	if order.legal:
		var badge=p+Vector2(31,-14)
		draw_circle(badge,12.5,DARK)
		draw_circle(badge,10.5,action_color)
		draw_string(font,badge+Vector2(-9,5),str(order.cost),HORIZONTAL_ALIGNMENT_CENTER,18,15,DARK)
