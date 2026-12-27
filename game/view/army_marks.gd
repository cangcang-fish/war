extends Control

# An ID follows the survivors even after their original slot is reassigned.
const Art=preload("regalia.gd")
const TEAM=[Color("78dcff"),Color("ff967d")]
const PANEL=[Color("092035"),Color("2a1820")]
const LABEL=Vector2(66,31)
const EXPANDED=Vector2(156,31)
const CROWN=Vector2(46,40)
const AREA=Rect2(8,78,1424,695)
const RADAR=Rect2(17,720,239,163)
var game
var squads={}
var labels={}
var occupied=[]
var pin=-1:
	set(value):
		pin=value
		if game: game.field.army_state.pin=value
var warning=""
var warning_until=-1
var last_tick=-1
var population=-1
var last_frame=0
var focus=-1
var points=PackedVector2Array()
var owners=PackedInt32Array()
var layout_key=[]
var detail=Rect2()
var detail_shift=Vector2.ZERO

func build(app):
	game=app
	mouse_filter=MOUSE_FILTER_IGNORE
	pin=app.field.army_state.get("pin",-1)

func _collect(sim):
	last_tick=sim.tick
	population=sim.alive.size()
	var previous=squads
	squads={}
	var memory=game.field.army_state.get("positions",{})
	var positions={}
	game.field.army_state.positions=positions
	var lanes=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
	var danger=""
	var priority=0
	for s in sim.alive:
		if s.hp<=0 or not s.group.has("id"): continue
		var id=s.group.id
		if not squads.has(id):
			positions[id]=memory.get(id,{})
			squads[id]={g=s.group,u=s.u,units=[],sum=Vector2.ZERO,hp=0,cap=int(s.u.hp*s.u.count),anchor=Vector2.ZERO,state=positions[id]}
		var q=squads[id]
		q.units.append(s)
		q.sum+=s.pos
		q.hp+=s.hp
		if s.group.kind=="king": continue
		var lane=clampi(int(s.pos.y*.5),0,2)
		lanes[lane][s.team]+=s.hp
		if s.team!=1 or not s.melee or s.target<0 or s.target>=sim.soldiers.size(): continue
		var victim=sim.soldiers[s.target]
		if victim.hp<=0 or victim.team!=0 or victim.melee or s.pos.distance_to(victim.pos)>s.reach+.05: continue
		if s.u.route in ["H2","E2"] and priority<4:
			danger="敌骑突入后排"
			priority=4
		elif priority<2:
			danger=victim.u.name+"遭遇近战"
			priority=2
	for q in squads.values():
		var mid=q.sum/q.units.size()
		# Use the member nearest the centroid, not empty space between stragglers.
		# Even ranks can have several equally central soldiers. Keep the
		# current anchor until another member is meaningfully closer.
		var old=previous.get(q.g.id)
		var prior=old.leader if old else null
		var nearest=INF
		for s in q.units:
			var distance=s.pos.distance_squared_to(mid)
			if s==prior: distance-=.008
			if distance<nearest:
				nearest=distance
				q.anchor=s.pos
				q.leader=s
		if q.g.team==0 and q.g.kind!="king" and not q.g.removed and q.g.slot>=0 and priority<3 and q.hp<=q.cap*.18:
			for s in q.units:
				if s.last_hit>=0 and (sim.tick-s.last_hit)*sim.dt<1.1:
					danger=game.slot_name(q.g.slot)+" "+q.u.name+" 濒临全灭"
					priority=3
					break
	for i in 3:
		if priority==0 and lanes[i].x>0 and lanes[i].y>3.5*lanes[i].x and lanes[i].y>=450:
			for q in squads.values():
				if q.g.team!=0 or q.g.kind=="king" or int(q.anchor.y*.5)!=i: continue
				if q.units.any(func(s):return s.last_hit>=0 and (sim.tick-s.last_hit)*sim.dt<.8):
					danger=["上路","中路","下路"][i]+"防线告急"
					priority=1
					break
	if sim.tick>=warning_until:
		warning=danger
		if warning!="": warning_until=sim.tick+roundi(2.5/sim.dt)

# The compact positions are independent of focus. Keep the previous side
# through a crossing and only return to centre when there is room to spare.
func _block(rect:Rect2,ignore:Rect2=Rect2(),gap:float=3.) -> Rect2:
	var padded=rect.grow(gap)
	for obstacle in occupied:
		if obstacle!=ignore and padded.intersects(obstacle): return obstacle
	return Rect2()

func _fit(origin:Vector2,dims:Vector2,side:int,ignore:Rect2=Rect2()) -> Rect2:
	var start=origin.round().clamp(AREA.position,AREA.end-dims)
	var best=Rect2(start,dims)
	var score=INF
	# Look on both wings of the nearest row, walking past overlapping
	# rectangles. More distant rows are only visited if they can win.
	for row in range(ceili(AREA.size.y/(dims.y+5.))+1):
		var dy=row*(dims.y+5.)
		if dy*dy>=score: break
		for step in [-1,1]:
			if row==0 and step==1: continue
			var y=clampf(start.y+step*dy,AREA.position.y,AREA.end.y-dims.y)
			for direction in [side,-side]:
				var trial=Rect2(Vector2(start.x,y),dims)
				while AREA.encloses(trial):
					var cost=trial.position.distance_squared_to(start)
					if cost>=score: break
					var hit=_block(trial,ignore)
					if not hit.has_area():
						best=trial
						score=cost
						break
					trial.position.x=hit.end.x+4 if direction>0 else hit.position.x-dims.x-4
	# In an overfull view a shared position is preferable to a missing count.
	return best

func _put(q,step:float,keep:bool) -> bool:
	var royal=q.g.kind=="king"
	var dims=CROWN if royal else LABEL
	var base=(q.head-Vector2(dims.x*.5,dims.y+(1 if royal else 15))).round()
	base=base.clamp(AREA.position,AREA.end-dims)
	var state=q.state
	var rect=Rect2(base,dims)
	if keep:
		if not state.has("shift"): return false
		var offset:Vector2=state.shift
		if not offset.is_zero_approx() and not _block(rect,Rect2(),9.).has_area():
			offset=offset.move_toward(Vector2.ZERO,step)
		rect.position=(base+offset).round().clamp(AREA.position,AREA.end-dims)
		if _block(rect).has_area():
			# A one-pixel movement should not send the label to another row.
			if state.last.distance_squared_to(rect.position)>64.: return false
			rect.position=state.last
			if _block(rect).has_area(): return false
		state.shift=offset if rect.position==(base+offset).round() else rect.position-base
	else:
		rect=_fit(base,dims,-1 if q.g.team==0 else 1)
		state.shift=rect.position-base
	state.last=rect.position
	occupied.append(rect)
	if royal: q.badge=rect
	else: labels[q.g.id]=rect
	return true

func _pick(at):
	if game.get_viewport().gui_get_hovered_control()!=null or at.y<AREA.position.y or at.y>=AREA.end.y or RADAR.has_point(at): return -1
	if detail.has_point(at): return focus
	for id in labels:
		if labels[id].has_point(at): return id
	for id in squads:
		var q=squads[id]
		if q.has("badge") and q.badge.has_point(at): return id
	if game.field.bar_mode==2: return -1
	var best=18.*18.
	var result=-1
	for i in points.size():
		var d=points[i].distance_squared_to(at)
		if d<best:
			best=d
			result=owners[i]
	if result>=0: return result
	if detail.has_area() and squads.has(focus):
		# The stem joins the soldier and label hit areas. Do not require
		# pixel-perfect travel along the line to keep the name open.
		var q=squads[focus]
		for i in range(q.first,q.limit):
			var foot=points[i]
			var end=foot.clamp(detail.position,detail.end)
			if foot!=end and Geometry2D.get_closest_point_to_segment(at,foot,end).distance_squared_to(at)<100.: return focus
	return -1

func sync():
	var sim=game.b
	if not game.field.front or not is_visible_in_tree(): return
	visible=sim.winner<0
	if not visible: return
	if sim.tick!=last_tick or population!=sim.alive.size(): _collect(sim)
	var field=game.field
	var phase=field.models.alpha if not field.models.walkers.is_empty() else 0.
	var hud=game.front_hud
	var key=[sim.tick,population,phase,field.bar_mode,field.camera.transform,field.stage.size,hud.actions.visible,hud.tracked.visible]
	var changed=key!=layout_key
	if changed:
		_layout_marks(field,sim)
		layout_key=key
	if not squads.has(pin): pin=-1
	if not squads.has(focus) or field.bar_mode==2: detail=Rect2()
	var next=pin if pin>=0 else _pick(get_local_mouse_position())
	if next>=0 and (not squads[next].on_screen or (field.bar_mode==2 and squads[next].g.kind!="king")): next=-1
	if changed or next!=focus:
		if next!=focus: detail_shift=Vector2.ZERO
		focus=next
		_expand()
		queue_redraw()
	if field.highlight!=focus:
		field.highlight=focus
		field.sync(sim)

func _layout_marks(field,sim):
	var now=Time.get_ticks_msec()
	var elapsed=0. if sim.paused else clampf((now-last_frame)*.001,0.,.1)
	last_frame=now
	var blend=1.-exp(-elapsed*18.)
	occupied.clear()
	points.clear()
	owners.clear()
	labels.clear()
	occupied.append(RADAR)
	if warning!="": occupied.append(Rect2(567,77,306,38))
	if game.front_hud.actions.visible: occupied.append(Rect2(17,74,304,333))
	if game.front_hud.tracked.visible: occupied.append(Rect2(480,671,480,106))
	var ordinary=[]
	var royals=[]
	var field_bounds=Rect2(-field.overlay.position.x-20,63,field.image.size.x+40,746)
	for id in squads:
		var q=squads[id]
		q.erase("badge")
		var state=q.state
		var leader=field.models.displayed(q.leader)
		# Smooth in world space so zooming the camera never lags the units.
		state.anchor=state.get("anchor",leader).lerp(leader,blend)
		q.at=field.project_ground(state.anchor)
		var top=INF
		var nearest=INF
		var alternate=Vector2.ZERO
		q.first=points.size()
		for s in q.units:
			var body=field.project_ground(field.models.displayed(s))-Vector2(0,10)
			if not field_bounds.has_point(body): continue
			points.append(body)
			owners.append(id)
			top=minf(top,body.y-16.)
			var distance=body.distance_squared_to(q.at)
			if distance<nearest:
				nearest=distance
				alternate=body+Vector2(0,10)
		q.limit=points.size()
		q.on_screen=top!=INF
		if not q.on_screen: continue
		if not field_bounds.has_point(q.at): q.at=alternate
		var height=maxf(clampf(380./field.lens.distance,32,76),minf(110.,q.at.y-top))
		state.height=lerpf(state.get("height",height),height,blend)
		q.head=q.at-Vector2(0,state.height)
		if q.g.kind=="king": royals.append(q)
		elif field.bar_mode==0: ordinary.append(q)
	# Reserve surviving positions first. Never sort by distance to the centre.
	for group in [royals,ordinary]:
		var displaced=[]
		for q in group:
			if not _put(q,elapsed*150.,true): displaced.append(q)
		for q in displaced: _put(q,0.,false)

func _expand():
	detail=Rect2()
	if focus<0: return
	var q=squads[focus]
	if q.g.kind=="king": return
	var compact=labels.get(focus,Rect2())
	var center=compact.get_center() if compact.has_area() else q.head-Vector2(0,30)
	var base=(center-EXPANDED*.5).round().clamp(AREA.position,AREA.end-EXPANDED)
	detail=Rect2(base+detail_shift,EXPANDED)
	if not AREA.encloses(detail) or _block(detail,compact).has_area():
		detail=_fit(base,EXPANDED,-1 if q.g.team==0 else 1,compact)
		detail_shift=detail.position-base

func select_at(at):
	var id=_pick(at)
	pin=id if pin!=id else -1
	sync()

func _icon(q,p,ink):
	match q.u.route:
		"H1","O6","U1","E8","N01","N09":
			Art.emblem(self,"shield",p,.58,ink)
		"H2","E2","O5","N04":
			Art.emblem(self,"flag",p,.58,ink)
		"O1","U2","U8","E6","N08","N11":
			draw_set_transform(p)
			Art.shape(self,[0,-9,2,-2,7,0,2,2,0,9,-2,2,-7,0,-2,-2],ink)
			draw_set_transform(Vector2.ZERO)
		_:
			if q.u.range>=2:
				Art.line(self,[p+Vector2(-3,-5),p+Vector2(2,0),p+Vector2(-3,5)],ink,2.)
			else: Art.emblem(self,"swords",p,.58,ink)

func _stem(q,rect:Rect2,ink:Color):
	var tip=q.head
	var start=tip.clamp(rect.position,rect.end)
	if tip.distance_squared_to(start)<4.: return
	draw_line(start,tip,Art.INK,3,true)
	draw_line(start,tip,ink,1.1,true)
	Art.gem(self,tip,2.8,ink)

func _plate(q,rect:Rect2,expanded:bool):
	var p=rect.position
	var ink=Art.SUN if expanded else TEAM[q.g.team]
	var bg=PANEL[q.g.team]
	Art.plate(self,rect,bg,bg,ink if expanded else Color("101b25"),5,1.7)
	draw_rect(Rect2(p+Vector2(2,5),Vector2(2.5,21)),ink)
	if q.g.removed:
		for d in [Vector2.RIGHT,Vector2.DOWN]:
			var span=d*rect.size
			var other=rect.size-span
			draw_dashed_line(p,p+span,ink,1.5,4)
			draw_dashed_line(p+other,rect.end,ink,1.5,4)
	_icon(q,p+Vector2(17,14),ink)
	var count=str(q.units.size())
	if expanded:
		draw_string(game.ui.bold,p+Vector2(25,21),q.u.name,HORIZONTAL_ALIGNMENT_CENTER,75,mini(14,floori(74./q.u.name.length())),Color("fff4d8"))
		draw_string(game.ui.numerals,p+Vector2(97,21),count+"/"+str(int(q.u.count)),HORIZONTAL_ALIGNMENT_CENTER,56,16,ink)
		return
	# Fixed digit cells and baseline, even if the fallback font is proportional.
	# Georgia's wide numerals can exceed the advance. Leave room for ink
	# on either side, otherwise Godot clips the entire character.
	var x=42.-7.*(count.length()-1)-11.
	for i in count.length():
		draw_string(game.ui.numerals,p+Vector2(x+i*14,20),count[i],HORIZONTAL_ALIGNMENT_CENTER,22,19,Color("fff5dd"))
	var gauge=Rect2(p+Vector2(9,26),Vector2(48,2))
	draw_rect(gauge,Color("454245"))
	gauge.size.x*=clampf(float(q.hp)/q.cap,0.,1.)
	draw_rect(gauge,ink)

func _draw():
	if not game: return
	for id in labels:
		if id!=focus: _stem(squads[id],labels[id],TEAM[squads[id].g.team])
	if detail.has_area(): _stem(squads[focus],detail,Art.SUN)
	for id in labels:
		if id!=focus: _plate(squads[id],labels[id],false)
	if detail.has_area(): _plate(squads[focus],detail,true)
	for q in squads.values():
		if not q.has("badge"): continue
		var p=q.badge.get_center()
		var ink=Art.GOLD if q.g.team==0 else Color("ff8661")
		Art.emblem(self,"crown",p,1.53,Art.INK)
		Art.emblem(self,"crown",p-Vector2(0,2),1.32,ink)
		Art.gem(self,p+Vector2(0,13),3.6,Art.SUN)
	if warning!="":
		Art.plate(self,Rect2(575,79,290,33),Color("512432ef"),Color("261724ef"),TEAM[1],6,1.4)
		Art.emblem(self,"swords",Vector2(596,96),.56,Art.SUN)
		draw_string(game.ui.bold,Vector2(609,102),warning,HORIZONTAL_ALIGNMENT_CENTER,240,17,Art.SUN)
