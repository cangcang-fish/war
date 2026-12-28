extends RefCounted
const Art=preload("regalia.gd")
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
	var priority=[n.w.parties[n.w.player].king,n.focus_city]
	priority.append_array(n.rivals.keys())
	for i in count:
		if n.orders[i].legal: priority.append(i)
	for i in count: priority.append(i)
	for id in n.terrain.habitats:
		priority.append(count+id if id>=0 else id)
	for id in priority:
		if id==-1 or badges.has(id): continue
		var wild=id>=count or id==-2
		var k=id-count if id>=count else id
		var p=n.wild_point(k) if wild else n.bases[k]
		var r=n.wild_radius(k) if wild else n.radii[k]
		if not view.grow(r).has_point(p): continue
		var d=clampf(s*21.,23.,48.)*(.81 if wild else 1.)
		var own=models.get(id,-1)
		var anchor=p+Vector2(0,r*n.SLOPE+d*.22)
		if own>=0: anchor.y=maxf(anchor.y,p.y+d*.5+1.)
		if wild and not view.grow(2.).has_point(anchor): continue
		var title=("龙巢" if k==-2 else n.w.site_at(k).name) if wild else n.w.cities[k].name
		var named=captions or (not wild and s>=1.22 and (k==n.focus_city or k==n.w.parties[n.w.player].king or n.rivals.has(k) or n.orders[k].legal))
		if not wild:
			_city(n,id,own,view,named,s)
			continue
		var length=title.length()*clampf(d*.39,13.,19.)+16.
		var badge=Rect2(anchor-Vector2.ONE*d*.5,Vector2.ONE*d)
		if named:
			var label=Rect2(badge.position+Vector2(d*.45-length*.5,d*.135),Vector2(length+d*.55,d*.73))
			var first=badge
			first.position.x-=length*.5
			var area=label.merge(first)
			if view.encloses(area) and _clear(area,own):
				labels[id]=label
				badge=first
				occupied.append(area)
		if not labels.has(id) and own>=0:
			badge=_fit_badge(anchor,d,view,own)
			occupied.append(badge.grow(-d*.04))
		elif not labels.has(id):
			for shift in [0.,-1.,1.,-2.,2.,-3.,3.]:
				var option=Rect2(badge.position+Vector2(shift*d*.75,0),badge.size)
				if view.encloses(option) and _clear(option.grow(-d*.10)):
					badge=option
					break
			occupied.append(badge.grow(-d*.07))
		badges[id]=badge

func _city(n,id,own,view,named,s):
	var p=n.bases[id]
	var d=lerpf(28.,41.,smoothstep(.82,2.12,s))
	var target=p+Vector2(0,n.radii[id]*n.SLOPE+d*.56)
	var w=roundf(d*1.64)
	var font_size=roundi(d*.44)
	var width=n.font.get_string_size(n.w.cities[id].name,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x+13
	var full=Vector2(w+width,d)
	var panel=Rect2((target-full*.5).round(),full)
	if named and view.encloses(panel) and _clear(panel,own):
		named_cities[id]=true
	else:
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
	var x=rect.end.x-d*.34
	var y=rect.get_center().y
	var px=maxi(17,roundi(d*.62))
	var f=n.font
	var tint=Color("ffe69f") if level>=4 else TEXT
	var at=Vector2(x-d*.33,y+(f.get_ascent(px)-f.get_descent(px))*.5).round()
	n.draw_string_outline(f,at,str(level),HORIZONTAL_ALIGNMENT_CENTER,d*.66,px,2,Color(tint,fade))
	n.draw_string(f,at,str(level),HORIZONTAL_ALIGNMENT_CENTER,d*.66,px,Color(tint,fade))
	if level==5: n.draw_line(Vector2(x-d*.2,rect.end.y-2),Vector2(x+d*.2,rect.end.y-2),Color("ffe69f",fade),1.6)
	if named_cities.has(id):
		var start=panel.position.x+d
		var length=x-d*.34-start
		var fs=roundi(d*.44)
		n.draw_line(Vector2(start+length,y-d*.26),Vector2(start+length,y+d*.26),Color(ink,fade*.52))
		n.draw_string(f,Vector2(start,y+(f.get_ascent(fs)-f.get_descent(fs))*.5).round(),n.w.cities[id].name,HORIZONTAL_ALIGNMENT_CENTER,length,fs,Color(TEXT,fade))

# A badge may sit against its own foundation but never steal another
# landmark's centre. Try the nearest horizontal offsets before staggering
# rows on the denser atlas layouts. Placement depends only on projection.
func _fit_badge(anchor:Vector2,d:float,view:Rect2,own:int)->Rect2:
	var best=Rect2(anchor-Vector2.ONE*d*.5,Vector2.ONE*d)
	var cost=INF
	for dy in [0.,.6,-.6,1.2,-1.2]:
		for dx in [0.,-.85,.85,-1.5,1.5,-2.25,2.25]:
			if dy<0 and dx==0: continue
			var option=Rect2(anchor+Vector2(dx-.5,dy-.5)*d,Vector2.ONE*d)
			if not view.encloses(option): continue
			var inner=option.grow(-d*.05)
			if _clear(inner,own): return option
			var score=absf(dx)+absf(dy)*2.
			for i in occupied.size():
				if i==own or not inner.intersects(occupied[i]): continue
				score+=inner.intersection(occupied[i]).get_area()
				if inner.has_point(occupied[i].get_center()): score+=1000.
			if score<cost:
				cost=score
				best=option
	return best

func _clear(box:Rect2,skip:int=-1)->bool:
	for i in occupied.size():
		if i!=skip and box.intersects(occupied[i]): return false
	return true

static func connector(n,a,b,ink):
	n.draw_line(a,b,Color("121628bc"),3.6,true)
	n.draw_line(a,b,ink,1.4,true)

static func border(n,p,r,hot):
	var ink=Landmark.EDGES[4]
	var count=clampi(roundi(r*.52),10,36)
	for i in count:
		var a=TAU*i/count
		var b=a+TAU*.61/count
		var start=p+Vector2(cos(a),sin(a)*n.SLOPE)*r
		var end=p+Vector2(cos(b),sin(b)*n.SLOPE)*r
		if sin(a)<-.45: continue
		n.draw_line(start,end,Color("58260ca0"),3.5,true)
		n.draw_line(start,end,TEXT if hot else ink,2.6 if hot else 1.5,true)
	for side in [-1,1]:
		Art.gem(n,p+Vector2(side*r,0),clampf(r*.065,2.,5.),ink)

func draw(n):
	var count=n.bases.size()
	for id in badges:
		var wild=id>=count or id==-2
		var k=id-count if id>=count else id
		var badge=badges[id]
		var d=badge.size.x
		var p=n.wild_point(k) if wild else n.bases[k]
		var r=n.wild_radius(k) if wild else n.radii[k]
		var owner=n.w.lair_owner() if k==-2 else n.w.cities[k].owner
		var symbol=4 if wild else Landmark.allegiance(n.w,owner)
		var fade=1.
		if not wild and k==n.terrain.changing:
			if n.elapsed<.56:
				symbol=n.terrain.previous.relation
				fade=1.-smoothstep(0.,.26,n.elapsed)
			else: fade=smoothstep(.96,1.28,n.elapsed)
		var ink=Landmark.EDGES[symbol]
		var q=n.motion.weight(id)
		if not wild: q=0.
		if q>0.:
			var pivot=badge.merge(labels[id]).get_center() if labels.has(id) else badge.get_center()
			n.motion.glow(n,pivot,d*1.32,Color(Color("ffcf58"),q*.8))
			var factor=1.+q*.065
			n.draw_set_transform(pivot*(1.-factor),0.,Vector2.ONE*factor)
		if not wild:
			if fade>.01: _city_plate(n,id,ink,fade)
		elif labels.has(id) and fade>.01:
			var box=labels[id]
			var title=("龙巢" if k==-2 else n.w.site_at(k).name) if wild else n.w.cities[k].name
			var px=roundi(clampf(d*.39,13.,19.))
			var pos=Vector2(box.position.x+d*.52,box.get_center().y+(n.font.get_ascent(px)-n.font.get_descent(px))*.5)
			Art.plate(n,box,Color("0c2035"),Color("0a1223"),ink,4,1.65)
			n.draw_string(n.font,pos.round(),title,HORIZONTAL_ALIGNMENT_CENTER,box.size.x-d*.52,px,TEXT)
		elif not labels.has(id) and (absf(badge.get_center().x-p.x)>2. or badge.get_center().y>p.y+r*n.SLOPE+d*.65):
			connector(n,p+Vector2(0,r*n.SLOPE),badge.get_center(),ink)
		n.draw_texture_rect(ICONS[symbol],badge,false,Color(1,1,1,fade))
		if q>0.: n.draw_set_transform(Vector2.ZERO)
		if wild and owner>=0 and (k==-2 or n.w.site_at(k).claimed):
			var small=Vector2.ONE*clampf(d*.67,15.,26.)
			n.draw_texture_rect(ICONS[Landmark.allegiance(n.w,owner)],Rect2(p+Vector2(.77,.4)*r-small*.5,small),false)

static func legend(ui,shops=false):
	var bar=ui.art("tag",14,681,690 if shops else 510,34,Color("ac9361"))
	if shops: ui.label("✦  魔法商店    数字为城级",480,0,204,34,15,Color("e3c7ff"),1,bar)
	for i in 5:
		var x=12+i*94+(14 if i==4 else 0)
		var icon=TextureRect.new()
		icon.texture=ICONS[i]
		icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
		ui.place(icon,x,2,30,30,bar)
		ui.label(LABELS[i],x+32,0,65,34,16,TEXT,0,bar)
