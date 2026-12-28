extends Control
# One visible campaign order. The map owns projection, this overlay owns only
# presentation time. A skipped order still has to finish in the campaign.
const Art=preload("regalia.gd")
const Marks=preload("map_camera_marks.gd")
var map
var route:Array
var ink:Color
var clock=0.0
var duration=1.35
var settled=false
var returning=false
var skipped=false
var action
var emblem
var font
var trail=Curve2D.new()

static func preparations(before,party,lair_taken:bool)->String:
	var changes=[]
	if lair_taken: changes.append("占领龙巢")
	for pair in [["supply","补给"],["recruit","征募"],["stationed","增兵驻防"],["upgrade","升级城池"],["site","占领栖息地"],["magic","购入魔法"]]:
		if party.ledger.get(pair[0],0)>before.get(pair[0],0): changes.append(pair[1])
	return "、".join(changes)

func present(ui,board,stops:Array,activity:String,details:String):
	map=board
	route=stops
	mouse_filter=MOUSE_FILTER_IGNORE
	var w=map.w
	ink=map._territory(w.turn)
	font=ui.bold
	map.frame_route(route)
	project_route()
	if route.size()>2: duration=1.8
	var names=[]
	for id in route: names.append(w.cities[id].name)
	var head=ui.art("tag",541,23,358,56,ink,self)
	ui.icon("flag",37,28,1.12,ink,head)
	var role=w.personality(w.turn)
	var realm=w.cfg.races[w.turn]
	if not role.is_empty(): realm+=" · "+role.name
	ui.text(realm,62,1,134,54,26 if role.is_empty() else 21,ink,0,head,"title")
	ui.text("第 %d 轮"%w.cycle,201,1,136,54,19,ui.PALE,1,head)
	var bar=ui.art("tag",248,780,944,94,ui.GOLD,self)
	emblem=ui.icon("swords" if not w.attack.is_empty() else ("flag" if route.size()>1 else "shield"),49,47,1.32,ink,bar)
	action=ui.text(activity,90,1,158,92,26,ui.SUN,0,bar,"title")
	ui.rect(237,18,1,58,Color("637080"),Color.TRANSPARENT,0,bar)
	var path_text=" → ".join(names)
	ui.text(path_text,268,3,498,88 if details=="" else 52,clampi(roundi(510.0/maxi(1,path_text.length())),15,23),ui.PALE,0,bar)
	if details!="": ui.label(details,268,50,500,33,17,ink,0,bar)
	ui.action("跳过  空格",772,24,147,46,skip,"plain","",16,bar)

func project_route():
	trail.clear_points()
	for i in range(1,route.size()):
		var path=map.road_line(route[i-1],route[i])
		for j in path.size():
			if j>0 or i==1: trail.add_point(path[j]+map.position)
	queue_redraw()

func outcome(captured:bool,previous:int=-1):
	settled=true
	returning=not captured and route.size()>1
	duration=.85
	clock=0.0
	action.text="攻占城池" if captured else "进攻受阻"
	emblem.kind="flag" if captured else "shield"
	emblem.queue_redraw()
	map.terrain.sync_cities(map.w)
	map.update_camera(false)
	if captured and not skipped:
		map.begin_transfer(route.back(),previous)
		if map.terrain.changing>=0: duration=1.28
	queue_redraw()

func skip():
	skipped=true
	if map: map.skip_transfer()

func advance(delta:float)->bool:
	clock+=delta
	queue_redraw()
	return skipped or clock>=duration

func _draw():
	if not map: return
	var rect=map.get_rect()
	draw_rect(rect,Color("07132627"))
	for edge in [0,900]:
		var y=edge+(-185 if edge else 145)
		draw_polygon([Vector2(rect.position.x,edge),Vector2(rect.end.x,edge),Vector2(rect.end.x,y),Vector2(rect.position.x,y)],
			[Color("081528cd"),Color("081528cd"),Color("08152800"),Color("08152800")])
	var last=route.back()
	var target=map.position+map.city_anchor(last)
	var pulse=fmod(clock,1.0)
	var radius=map.city_radius(last)
	Marks.ring(self,target,radius+31*pulse,map.SLOPE,Color(ink,1.0-pulse),false)
	for id in route:
		var p=map.position+map.city_anchor(id)
		Marks.ring(self,p,map.city_radius(id),map.SLOPE,ink,id==last)
	var at=target
	if trail.point_count>1:
		var length=trail.get_baked_length()
		var t=1.0 if settled else smoothstep(.1,duration-.28,clock)
		if returning: t=1.0-smoothstep(.05,duration-.12,clock)
		var distance=t*length
		var points=trail.get_baked_points()
		draw_polyline(points,Color("091324a6"),11,true)
		for i in range(1,points.size()):
			if i%4<2: draw_line(points[i-1],points[i],Marks.CREAM,3,true)
		at=trail.sample_baked(distance)
		if distance>1:
			var trace=PackedVector2Array()
			for i in range(0,ceili(distance),4): trace.append(trail.sample_baked(i))
			trace.append(at)
			draw_polyline(trace,ink,7,true)
			draw_polyline(trace,Art.SUN,2,true)
		for i in range(34,int(distance)-24,52):
			var pos=trail.sample_baked(i)
			var dir=pos.direction_to(trail.sample_baked(i+3))
			if returning: dir=-dir
			var side=dir.orthogonal()*6
			Art.line(self,[pos+side,pos+dir*9,pos-side],Art.INK,6)
			Art.line(self,[pos+side,pos+dir*9,pos-side],Art.SUN,3)
	# Keep endpoint names on the outer sides of the route.
	var boxes=[]
	for id in route:
		var p=map.position+map.city_anchor(id)
		var title=map.w.cities[id].name
		var width=maxf(110,font.get_string_size(title,0,-1,19).x+38)
		var x=clampf(p.x-width*.5,rect.position.x+8,rect.end.x-width-8)
		var y=p.y+map.city_radius(id)*map.SLOPE+9
		var box=Rect2(x,y,width,36)
		if box.end.y>770 or boxes.any(func(other): return other.grow(5).intersects(box)) or (trail.point_count>1 and box.grow(12).has_point(trail.get_closest_point(box.get_center()))):
			var side=1 if p.x<720 else -1
			box.position=Vector2(p.x+(map.city_radius(id)+12)*side-(width if side<0 else 0),p.y-18)
		boxes.append(box)
		Art.plate(self,box,Color("20344b"),Art.INK,ink,6)
		draw_string(font,box.position+Vector2(0,25),title,HORIZONTAL_ALIGNMENT_CENTER,width,19,Marks.CREAM)
	var pin=at+Vector2(0,-35-absf(sin(clock*7))*4)
	draw_line(at,pin,Art.INK,6,true)
	draw_line(at,pin,Art.SUN,3,true)
	Art.gem(self,at,6,Art.SUN)
	draw_circle(pin,23,Art.INK,true,-1,true)
	draw_circle(pin,21,ink,false,2.5,true)
	Art.emblem(self,emblem.kind if settled or route.size()==1 or (clock>=duration-.28) else "flag",pin,.89,ink)
