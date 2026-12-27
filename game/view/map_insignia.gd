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

func arrange(n):
	badges.clear()
	labels.clear()
	occupied.clear()
	var count=n.bases.size()
	var s=n.scale_factor()
	var captions=n.camera.get("legend",false) and s>=1.2
	var view=Rect2(Vector2.ZERO,n.size)
	if n.royal.has_area(): occupied.append(n.royal)
	occupied.append_array(n.rivals.values())
	for id in count:
		var r=n.radii[id]*.74
		var p=n.bases[id]
		occupied.append(Rect2(p.x-r,n.spires[id].y,2*r,p.y-n.spires[id].y+r*.48))
	for id in n.terrain.habitats:
		var p=n.wild_point(id)
		var r=n.wild_radius(id)
		occupied.append(Rect2(p-Vector2(r*.72,r*.78),Vector2(1.44*r,r*1.17)))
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
		var anchor=p+Vector2(0,r*n.SLOPE+d*.22)
		if not view.grow(2.).has_point(anchor): continue
		var title=("龙巢" if k==-2 else n.w.site_at(k).name) if wild else n.w.cities[k].name
		var named=captions or (not wild and s>=1.22 and (k==n.focus_city or k==n.w.parties[n.w.player].king or n.rivals.has(k) or n.orders[k].legal))
		var length=title.length()*clampf(d*.39,13.,19.)+16.
		var badge=Rect2(anchor-Vector2.ONE*d*.5,Vector2.ONE*d)
		if named:
			var label=Rect2(badge.position+Vector2(d*.45-length*.5,d*.135),Vector2(length+d*.55,d*.73))
			var first=badge
			first.position.x-=length*.5
			var area=label.merge(first)
			if view.encloses(area) and _clear(area):
				labels[id]=label
				badge=first
				occupied.append(area)
		if not labels.has(id):
			for shift in [0.,-1.,1.,-2.,2.,-3.,3.]:
				var option=Rect2(badge.position+Vector2(shift*d*.75,0),badge.size)
				if view.encloses(option) and _clear(option.grow(-d*.10)):
					badge=option
					break
			occupied.append(badge.grow(-d*.07))
		badges[id]=badge

func _clear(box:Rect2)->bool:
	for other in occupied:
		if box.intersects(other): return false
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
		if q>0.:
			var pivot=badge.merge(labels[id]).get_center() if labels.has(id) else badge.get_center()
			n.motion.glow(n,pivot,d*1.32,Color(Color("ffcf58"),q*.8))
			var factor=1.+q*.065
			n.draw_set_transform(pivot*(1.-factor),0.,Vector2.ONE*factor)
		if labels.has(id) and fade>.01:
			var box=labels[id]
			var title=("龙巢" if k==-2 else n.w.site_at(k).name) if wild else n.w.cities[k].name
			var px=roundi(clampf(d*.39,13.,19.))
			var pos=Vector2(box.position.x+d*.52,box.get_center().y+(n.font.get_ascent(px)-n.font.get_descent(px))*.5)
			Art.plate(n,box,Color("0c2035"),Color("0a1223"),ink,4,1.65)
			n.draw_string(n.font,pos.round(),title,HORIZONTAL_ALIGNMENT_CENTER,box.size.x-d*.52,px,TEXT)
		elif not labels.has(id) and absf(badge.get_center().x-p.x)>2.:
			connector(n,p+Vector2(0,r*n.SLOPE),badge.get_center(),ink)
		n.draw_texture_rect(ICONS[symbol],badge,false,Color(1,1,1,fade))
		if q>0.: n.draw_set_transform(Vector2.ZERO)
		if wild and owner>=0 and (k==-2 or n.w.site_at(k).claimed):
			var small=Vector2.ONE*clampf(d*.67,15.,26.)
			n.draw_texture_rect(ICONS[Landmark.allegiance(n.w,owner)],Rect2(p+Vector2(.77,.4)*r-small*.5,small),false)

static func legend(ui):
	var bar=ui.art("tag",14,681,510,34,Color("ac9361"))
	for i in 5:
		var x=12+i*94+(14 if i==4 else 0)
		var icon=TextureRect.new()
		icon.texture=ICONS[i]
		icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
		ui.place(icon,x,2,30,30,bar)
		ui.label(LABELS[i],x+32,0,65,34,16,TEXT,0,bar)
