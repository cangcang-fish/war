extends Control

# An ID follows the survivors even after their original slot is reassigned.
const Art=preload("regalia.gd")
const Marks=preload("map_camera_marks.gd")
const TEAM=[Color("57d6ff"),Color("ff795d")]
const PANEL=[Color("092237ef"),Color("381a25ef")]
const LABEL=Vector2(75,26)
var game
var squads={}
var labels={}
var occupied=[]
var pin=-1
var warning=""
var warning_until=-1
var last_tick=-1
var focus=-1
var points=PackedVector2Array()
var owners=PackedInt32Array()
var layout_key=[]
var detail
var detail_text

func build(app):
	game=app
	mouse_filter=MOUSE_FILTER_IGNORE
	detail=app.ui.art("frame",0,0,296,108,Art.GOLD,self)
	detail_text=app.ui.label("",12,6,272,96,15,Color("fff5df"),0,detail)
	detail_text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	detail.hide()

func _collect(sim):
	last_tick=sim.tick
	var previous=squads
	squads={}
	var lanes=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
	var danger=""
	var priority=0
	for s in sim.alive:
		if s.hp<=0 or not s.group.has("id"): continue
		var id=s.group.id
		if not squads.has(id):
			squads[id]={g=s.group,u=s.u,units=[],sum=Vector2.ZERO,hp=0,cap=int(s.u.hp*s.u.count),anchor=Vector2.ZERO}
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

func _put(id,origin,side):
	var rect=Rect2(origin.round(),LABEL)
	var sign_x=-1 if side==0 else 1
	# Walk out from the crowded seam, then move up or down a rank.
	for step in [0,-1,1,-2,2,-3,3,-4,4]:
		for column in [0,1,2,-1,3]:
			var p=origin+Vector2(sign_x*column*79,step*30)
			if p.x<8 or p.x>1357 or p.y<82 or p.y>743 or (p.x<255 and p.y>688): continue
			rect.position=p.round()
			var free=true
			for prev in occupied:
				if rect.grow(2).intersects(prev):
					free=false
					break
			if free:
				labels[id]=rect
				occupied.append(rect)
				return

func _pick(at):
	if game.get_viewport().gui_get_hovered_control()!=null or at.y<73 or at.y>778: return -1
	if at.x<255 and at.y>713: return -1
	for id in labels:
		if labels[id].has_point(at): return id
	for id in squads:
		var q=squads[id]
		if q.has("badge") and q.badge.has_point(at): return id
	var best=18.*18.
	var result=-1
	for i in points.size():
		var d=points[i].distance_squared_to(at)
		if d<best:
			best=d
			result=owners[i]
	return result

func sync():
	var sim=game.b
	if not game.field.front or not is_visible_in_tree(): return
	visible=sim.winner<0
	if not visible: return
	if sim.tick!=last_tick: _collect(sim)
	var field=game.field
	var at=get_local_mouse_position()
	var phase=field.models.alpha if not field.models.walkers.is_empty() else 0.
	var key=[sim.tick,phase,field.bar_mode,field.camera.transform,field.stage.size,focus]
	if key!=layout_key:
		_layout_marks(field,sim)
		layout_key=key
		queue_redraw()
	var hovered=_pick(at)
	if not squads.has(pin): pin=-1
	var next=hovered if hovered>=0 else pin
	if next<0 and focus<0 and field.highlight<0: return
	focus=next
	_inspect(sim,field)

func _layout_marks(field,sim):
	occupied.clear()
	points.clear()
	owners.clear()
	labels.clear()
	var order=[]
	if warning!="": occupied.append(Rect2(567,77,306,38))
	for id in squads:
		var q=squads[id]
		q.at=field.project_ground(field.models.displayed(q.leader))
		q.head=q.at-Vector2(0,clampf(380./field.lens.distance,32,76))
		for s in q.units:
			var body=field.project_ground(field.models.displayed(s))-Vector2(0,10)
			points.append(body)
			owners.append(id)
			q.head.y=minf(q.head.y,maxf(q.at.y-66,body.y-16))
		if not Rect2(-22,45,1484,785).has_point(q.at):
			q.erase("badge")
			continue
		if q.g.kind=="king":
			q.badge=Rect2((q.head-Vector2(14,29)).round(),Vector2(28,30))
			occupied.append(q.badge)
		elif field.bar_mode!=2 and (field.bar_mode==1 or q.hp<q.cap or q.g.removed or squads.size()<=16 or id==focus):
			order.append(id)
	order.sort_custom(func(a,b):return absf(squads[a].at.x-720)<absf(squads[b].at.x-720))
	for id in order:
		var q=squads[id]
		_put(id,q.head-Vector2(65 if q.g.team==0 else 10,27),q.g.team)

func _inspect(sim,field):
	detail.visible=focus>=0
	if detail.visible:
		var q=squads[focus]
		var faction="我方" if q.g.team==0 else "敌军"
		var status="残部 · 战后离队" if q.g.removed else ("国王" if q.g.kind=="king" else game.slot_name(q.g.slot))
		detail_text.text="%s   %s   %s   %d/%d 人\n生命 %d / %d    %s\n%s"%[faction,status,q.u.name,q.units.size(),q.u.count,q.hp,q.cap,q.u.get("role",""),q.u.skill]
		detail.position=Vector2(1118 if q.at.x<720 else 26,96)
		if game.front_hud.actions.visible: detail.position.x=1118
	if field.highlight!=focus:
		field.highlight=focus
		field.sync(sim)
	queue_redraw()

func select_at(at):
	var id=_pick(at)
	pin=id if pin!=id else -1
	sync()

func _icon(q,p,ink):
	var route=q.u.route
	match route:
		"H1","O6","U1","E8","N01","N09":
			Art.emblem(self,"shield",p,.52,ink)
		"H2","E2","O5","N04":
			draw_set_transform(p,0,Vector2.ONE)
			Art.shape(self,[-7,7,-5,0,-1,-5,-2,-8,3,-6,8,0,6,2,2,1,4,7],ink)
			draw_circle(Vector2(2,-3),1.1,Art.INK)
			draw_set_transform(Vector2.ZERO)
		"O1","U2","U8","E6","N08","N11":
			Art.gem(self,p,8,ink,Art.SUN)
			Art.gem(self,p,4,Art.INK)
		"H3","H7","U7","E5","O4":
			draw_line(p+Vector2(-6,7),p+Vector2(4,-4),ink,2,true)
			draw_colored_polygon([p+Vector2(7,-8),p+Vector2(5,-1),p+Vector2(0,-5)],ink)
		_:
			if q.u.range>=2:
				draw_arc(p-Vector2(3,0),8,-1.4,1.4,12,ink,2,true)
				draw_line(p-Vector2(2,8),p+Vector2(-2,8),ink,1,true)
				draw_line(p-Vector2(7,0),p+Vector2(8,0),ink,1.6,true)
			else: Art.emblem(self,"swords",p,.5,ink)

func _draw():
	if not game: return
	for id in labels:
		var q=squads[id]
		var rect=labels[id]
		var tip=q.head+Vector2(0,5)
		var start=tip.clamp(rect.position,rect.end)
		var ink=TEAM[q.g.team]
		if focus>=0 and id!=focus: ink.a=.42
		draw_line(start,tip,Color("071625b0"),2.5,true)
		draw_line(start,tip,ink,1.15,true)
		draw_circle(tip,2,ink,true,-1,true)
	for id in labels:
		var q=squads[id]
		var rect=labels[id]
		var p=rect.position
		var muted=focus>=0 and id!=focus
		var ink=Art.SUN if id==focus else TEAM[q.g.team]
		var bg=PANEL[q.g.team]
		var txt=Color("fff8e5")
		if muted:
			ink.a=.48
			bg.a=.56
			txt.a=.55
		Art.plate(self,rect,bg,bg,Color.TRANSPARENT if q.g.removed else ink,4,1.15)
		if q.g.removed:
			for d in [Vector2.RIGHT,Vector2.DOWN]:
				var span=d*rect.size
				var other=rect.size-span
				draw_dashed_line(p,p+span,ink,1.5,4)
				draw_dashed_line(p+other,rect.end,ink,1.5,4)
		_icon(q,p+Vector2(14,12),ink)
		draw_string(game.ui.bold,p+Vector2(24,16),"%d/%d"%[q.units.size(),q.u.count],HORIZONTAL_ALIGNMENT_CENTER,47,14,txt)
		if q.hp<q.cap or id==focus or game.field.bar_mode==1:
			draw_rect(Rect2(p+Vector2(6,19),Vector2(63,4)),Art.INK)
			draw_rect(Rect2(p+Vector2(6,19),Vector2(maxf(1,63.*q.hp/q.cap),4)),ink)
	for id in squads:
		var q=squads[id]
		if q.g.kind!="king" or not q.has("badge"): continue
		if q.g.team==0: Marks.crown(self,q.badge)
		else: Marks.royal_pin(self,q.badge,false)
	if warning!="":
		Art.plate(self,Rect2(575,79,290,33),Color("512432ef"),Color("261724ef"),TEAM[1],6,1.4)
		Art.emblem(self,"swords",Vector2(596,96),.56,Art.SUN)
		draw_string(game.ui.bold,Vector2(609,102),warning,HORIZONTAL_ALIGNMENT_CENTER,240,17,Art.SUN)
