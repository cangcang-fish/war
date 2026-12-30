extends RefCounted
const Art=preload("regalia.gd")
const Marks=preload("card_marks.gd")
const Landmark=preload("landmark.gd")
const ICONS=[preload("../art/landmarks/self.png"),preload("../art/landmarks/enemy.png"),
	preload("../art/landmarks/ally.png"),preload("../art/landmarks/town.png"),preload("../art/landmarks/wild.png")]
const LABELS=["我方","敌对","盟友","中立城","栖息地"]
const TEXT=Color("fff6dd")
var badges={}
var labels={}
var occupied=[]
var named_cities={}

func arrange(n):
	badges.clear()
	labels.clear()
	occupied.clear()
	named_cities.clear()
	var count=n.bases.size()
	var s=n.scale_factor()
	var captions=n.camera.get("legend",false) and s>=1.2
	var view=Rect2(Vector2.ZERO,n.size)
	if n.royal.has_area(): occupied.append(n.royal)
	occupied.append_array(n.rivals.values())
	var models={}
	for id in count:
		var r=n.radii[id]*.74
		var p=n.bases[id]
		models[id]=occupied.size()
		occupied.append(Rect2(p.x-r,n.spires[id].y,2*r,p.y-n.spires[id].y+r*.48))
	for id in n.terrain.habitats:
		var p=n.wild_point(id)
		var r=n.wild_radius(id)
		if n.terrain.atlas: models[count+id if id>=0 else id]=occupied.size()
		occupied.append(Rect2(p-Vector2(r*.72,r*.78),Vector2(1.44*r,r*1.17)))
	n.stalls.layout(n,occupied)
	var priority=[n.w.parties[n.w.player].king,n.hot,n.focus_city]
	priority.append_array(n.route_preview)
	priority.append_array(n.rivals.keys())
	for i in count:
		if n.orders[i].legal: priority.append(i)
	for i in count: priority.append(i)
	for id in priority:
		if id<0 or badges.has(id) or not view.grow(n.radii[id]).has_point(n.bases[id]): continue
		var named=captions or id==n.w.parties[n.w.player].king or id==n.hot or id==n.focus_city or id in n.route_preview
		_city(n,id,models[id],view,named,s)

func _city(n,id,own,view,named,s):
	var p=n.bases[id]
	var d=lerpf(23.,28.,smoothstep(.82,2.12,s))
	var target=p+Vector2(0,n.radii[id]*n.SLOPE+d*.56)
	var w=roundf(d*1.64)
	var font_size=roundi(d*.57)
	var width=n.font.get_string_size(n.w.cities[id].name,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x+12+int(_facility(n,id)!="")*19
	var full=Vector2(w+width,d)
	var panel=Rect2((target-full*.5).round(),full)
	if named:
		for offset in [Vector2.ZERO,Vector2(-.26,0),Vector2(.26,0),Vector2(0,.83),Vector2(-.38,.75),Vector2(.38,.75)]:
			var slot=Rect2((target+offset*full-full*.5).clamp(Vector2(2,2),view.size-full-Vector2(2,2)).round(),full)
			if _clear(slot.grow(-2.),own):
				panel=slot
				named_cities[id]=true
				break
	if not named_cities.has(id):
		var best=INF
		var sz=Vector2(w,d)
		var done=false
		for dy in [0.,.64,-.58,1.18,-1.14,1.75,-1.8]:
			for dx in [0.,-.6,.6,-1.18,1.18,-1.8,1.8,-2.4,2.4]:
				if dy<-.5 and absf(dx)<1.: continue
				var at=target+Vector2(dx*w,dy*d)-sz*.5
				at=at.clamp(Vector2(2,2),view.size-sz-Vector2(2,2)).round()
				var rect=Rect2(at,sz)
				var inset=rect.grow(-1.5)
				var cost=rect.get_center().distance_to(target)*.25
				if cost>=best: continue
				for i in occupied.size():
					if i==own or not inset.intersects(occupied[i]): continue
					var overlap=inset.intersection(occupied[i])
					cost+=overlap.get_area()
					if i>=n.bases.size()+n.terrain.habitats.size() or inset.has_point(occupied[i].get_center()): cost+=500.
					if cost>=best: break
				if cost<best:
					panel=rect
					best=cost
				if best<.3:
					done=true
					break
			if done: break
	badges[id]=Rect2(panel.position,Vector2.ONE*d)
	labels[id]=panel
	occupied.append(panel.grow(-1.))

func _city_plate(n,id,ink,fade):
	var panel=labels[id]
	var d=panel.size.y
	var p=n.bases[id]
	var bottom=p+Vector2(0,n.radii[id]*n.SLOPE*.85)
	var end=panel.get_center()
	if bottom.distance_to(end)>d*.58: connector(n,bottom,end,Color(ink,fade))
	var rect=Rect2(panel.position+Vector2(d*.42,d*.092),panel.size-Vector2(d*.42,d*.184))
	Art.plate(n,rect,Color("192d4b",fade),Color("091423",fade),Color(ink,fade),3,1.55)
	var level=int(n.w.cities[id].level)
	var facility=_facility(n,id) if named_cities.has(id) else ""
	var x=rect.end.x-d*.34
	if facility!="":
		_draw_facility(n,facility,Vector2(x,rect.get_center().y),fade)
		x-=19.
	var y=rect.get_center().y
	var px=maxi(15,roundi(d*.62))
	var f=n.font
	var tint=Color("ffe69f") if level>=4 else TEXT
	var at=Vector2(x-d*.33,y+(f.get_ascent(px)-f.get_descent(px))*.5).round()
	n.draw_string_outline(f,at,str(level),HORIZONTAL_ALIGNMENT_CENTER,d*.66,px,2,Color("081627",fade))
	n.draw_string(f,at,str(level),HORIZONTAL_ALIGNMENT_CENTER,d*.66,px,Color(tint,fade))
	if level==5: n.draw_line(Vector2(x-d*.2,rect.end.y-2),Vector2(x+d*.2,rect.end.y-2),Color("ffe69f",fade),1.6)
	if named_cities.has(id):
		var start=panel.position.x+d
		var length=x-d*.34-start
		var fs=roundi(d*.57)
		n.draw_line(Vector2(start+length,y-d*.26),Vector2(start+length,y+d*.26),Color(ink,fade*.52))
		n.draw_string(f,Vector2(start,y+(f.get_ascent(fs)-f.get_descent(fs))*.5).round(),n.w.cities[id].name,HORIZONTAL_ALIGNMENT_CENTER,length,fs,Color(TEXT,fade))

# Old road saves without a shop revision have no specialty assignment.
# Keep this fallback purely presentational.
static func specialty(w,id:int)->String:
	var label=w.specialty(id)
	return label if label!="" else Marks.GROUND_NAME

func _facility(n,id):
	return "龙巢" if n.w.lair_gate==id else specialty(n.w,id)

func _draw_facility(n,kind,p,fade):
	var ink=Color("ffdc8f",fade)
	n.draw_set_transform(p)
	match kind:
		Marks.GROUND_NAME:
			n.draw_set_transform(p,0.,Vector2.ONE*.64)
			n.draw_circle(Vector2.ZERO,13.,Color("865726",fade))
			Marks.boot(n,Color("ffdf9e",fade),Color("603414",fade))
		"空港": Art.shape(n,[-8,-4,-2,-1,0,3,2,-1,8,-4,6,1,0,6,-6,1],ink)
		"军械所": Art.shape(n,[-7,-4,7,-4,4,0,2,0,2,3,5,5,-5,5,-2,3,-2,0,-5,0],ink)
		"兵营": Art.shape(n,[-6,5,-6,-3,0,-6,6,-3,6,5,2,5,2,0,-2,0,-2,5],ink)
		"龙巢": Art.shape(n,[-8,-6,-2,-2,0,-5,2,-2,8,-6,5,2,0,6,-5,2],ink)
	n.draw_set_transform(Vector2.ZERO)

func _clear(box:Rect2,skip:int=-1)->bool:
	for i in occupied.size():
		if i!=skip and box.intersects(occupied[i]): return false
	return true

static func connector(n,a,b,ink):
	n.draw_line(a,b,Color("121628bc"),3.6,true)
	n.draw_line(a,b,ink,1.4,true)

func draw(n):
	for id in badges:
		var symbol=Landmark.allegiance(n.w,n.w.cities[id].owner)
		var fade=1.
		if id==n.terrain.changing:
			if n.elapsed<.56:
				symbol=n.terrain.previous.relation
				fade=1.-smoothstep(0.,.26,n.elapsed)
			else: fade=smoothstep(.96,1.28,n.elapsed)
		if fade<=.01: continue
		_city_plate(n,id,Landmark.EDGES[symbol],fade)
		n.draw_texture_rect(ICONS[symbol],badges[id],false,Color(1,1,1,fade))

static func legend(ui,shops=false):
	var bar=ui.art("tag",14,681,596 if shops else 416,34,Color("ac9361"))
	if shops: ui.label("✦  魔法商店    数字为城级",386,0,204,34,15,Color("e3c7ff"),1,bar)
	for i in 4:
		var x=12+i*94
		var icon=TextureRect.new()
		icon.texture=ICONS[i]
		icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
		ui.place(icon,x,2,30,30,bar)
		ui.label(LABELS[i],x+32,0,65,34,16,TEXT,0,bar)
