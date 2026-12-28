extends Control

# Only value snapshots enter this renderer. The simulation owns every target.
const WARM=Color("ffae3f")
const AXE=Color("ff681b")
const ICE=Color("41cdff")
const VOLT=Color("ab5dff")
const HOT=Color("fff6bb")
const LANCE=["H3","H7","E5","U7","H2","E2"]
const THROWN=["O4","E7"]
var arrows=preload("arrow_volley.gd").new()
var fraction=0.
var field
var sim
var halo=GradientTexture2D.new()
var events=[]
var free=[]
var traces={}
var sectors={}
var elapsed=0.
var last_tick=-1
var unit_px=1.
var busy=false

func _ready():
	mouse_filter=MOUSE_FILTER_IGNORE
	var blend=CanvasItemMaterial.new()
	blend.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD
	material=blend
	add_child(arrows)
	halo.width=64
	halo.height=64
	halo.fill=GradientTexture2D.FILL_RADIAL
	halo.fill_from=Vector2(.5,.5)
	halo.fill_to=Vector2(1.,.5)
	halo.gradient=Gradient.new()
	halo.gradient.offsets=PackedFloat32Array([0,.18,.46,1])
	halo.gradient.colors=PackedColorArray([Color.WHITE,Color(1,1,1,.72),Color(1,1,1,.23),Color(1,1,1,0)])

func reset():
	if sim and sim.on_contact==record: sim.on_contact=Callable()
	sim=null
	fraction=0.
	clear_flashes()

func clear_flashes():
	free.append_array(events)
	events.clear()
	traces.clear()
	arrows.clear()
	last_tick=-1
	hide()
	queue_redraw()

func record(tick,actor,sequence,route,origin,direction,target,point,primary):
	if not primary:
		if not events.is_empty():
			var e=events.back()
			if e.actor==actor and e.sequence==sequence and e.tick==tick: e.extra.append(point)
		return
	var e=free.pop_back() if not free.is_empty() else {}
	e.clear()
	e.merge({tick=tick,actor=actor,sequence=sequence,route=route,origin=origin,dir=direction,
		target=target,point=point,extra=[]})
	events.append(e)

func collect(board):
	if sim!=board or board.tick<last_tick: reset()
	sim=board
	sim.on_contact=record
	for e in events:
		if e.has("collected"): continue
		e.collected=true
		var a=sim.soldiers[e.actor]
		if field.OX_EDGE.has(a.u.id):
			e.ground=field.ox_center(a.u.id,field.world(e.origin,.004),-atan2(e.dir.y,e.dir.x))
		field.aftermath.contact(e,a.u,board.dt)

func sync(board,after):
	if sim!=board: collect(board)
	show()
	elapsed=after
	while not events.is_empty() and (sim.tick-events[0].tick)*sim.dt+after>.48:
		free.append(events.pop_front())
	var waves={}
	for e in events:
		var a=sim.soldiers[e.actor]
		var b=sim.soldiers[e.target]
		if not e.has("at"):
			e.at=field.world(e.point,.095)
			if a.melee:
				e.at=field.front_fx._contact(field,b,a)+field.world(e.point-b.pos,0)
				var item=field.models.used.get(e.actor)
				if item:
					var sk=item.node.find_child("Skeleton3D",true,false)
					if sk:
						e.space=sk.global_transform
						e.space.origin+=field.world(e.origin-a.pos,0)
			elif e.route=="O1":
				e.origin=field.world(e.origin,.16).lerp(e.at,.055)
		if e.has("ground"):
			var age=(sim.tick-e.tick)*sim.dt+after
			var key=(e.point*2.4).floor()
			if age>=.045 and not waves.has(key):
				field.ox_wave.impact(e.ground,age,field.OX_RADIUS,e.actor,false)
				waves[key]=true
	if last_tick!=sim.tick:
		arrows.count=0
		var active={}
		for shot in sim.shots:
			var route=sim.soldiers[shot.a].u.route
			if route in arrows.ROUTES:
				arrows.sample(shot,sim.tick)
				continue
			var f=clampf(float(sim.tick-shot.fired)/(shot.due-shot.fired),0,1)
			var lift=.36 if route=="H8" else (.11 if route in THROWN else .16)
			var key=Vector3i(shot.a,shot.b,shot.fired)
			var tail=traces.get(key,PackedVector3Array())
			if f==0 or tail.is_empty():
				tail.append(field.world(shot.start,.135))
			var point=field.front_fx._flight_at(shot,sim.soldiers[shot.b].pos,lift,f)
			tail.append(point)
			while tail.size()>3: tail.remove_at(0)
			active[key]=tail
		traces=active
	last_tick=sim.tick
	queue_redraw()

func _px(p):
	var pixel=field.camera.unproject_position(p)
	return field.image.position-position+pixel*field.image.size/Vector2(field.stage.size)

func _glow(p,r,c,gain):
	draw_texture_rect(halo,Rect2(p-Vector2.ONE*r,Vector2.ONE*r*2),false,Color(c,clampf(gain,0,1)))

func _spark(p,c,t,seed_id,scale,gain):
	if t>=1: return
	var k=scale*unit_px
	var f=(1.-t)*gain
	_glow(p,15*k,c,f*.82)
	_glow(p,4.4*k,Color.WHITE,f)
	for i in (13 if scale>1.25 else 6):
		var axis=Vector2.RIGHT.rotated(2.4*i+seed_id*.91)
		var r=k*(5+(seed_id+13*i)%10)
		var tip=p+axis*r*(.65+t*.95)+Vector2.DOWN*t*t*5
		var side=axis.orthogonal()*maxf(.6,.9*k)*(1.-.65*t)
		var base=tip-axis*r*.58
		draw_colored_polygon([tip,base+side,base-side],Color(c.lerp(Color.WHITE,.49),f))
		draw_line(base,p+axis*r*t,Color(c,f),.9,true)
		if i%2==0: draw_line(tip+axis*2,tip+axis*(3.+k*1.7),Color(HOT,f*.87),1.1,true)
	if t<.45: draw_circle(p,2.15*k,Color(Color.WHITE,gain),true,-1,true)

func _beam(a,b,c,width,gain):
	if a.distance_squared_to(b)<.1: return
	draw_line(a,b,Color(c,.09*gain),width*4,true)
	draw_line(a,b,Color(c,.54*gain),width*1.8,true)
	draw_line(a,b,Color(Color.WHITE,.69*gain),width,true)

func _bolt(a,b,seed_id,gain,scale):
	if a.distance_squared_to(b)<1: return
	var n=clampi(ceili(a.distance_to(b)/8),4,44)
	var side=(b-a).normalized().orthogonal()
	var path=PackedVector2Array([a])
	for j in range(1,n):
		var p=a.lerp(b,float(j)/n)
		var drift=sin(j*j*1.73+seed_id*3.19)*4.1+sin(j*.52)*2.25
		var k=p+side*drift*scale
		path.append(k)
		if j%8==3:
			var mid=k+side*drift*1.55
			draw_polyline([k,mid,mid+(b-a).normalized()*6+side*drift],Color(VOLT,gain*.7),1.2,true)
	path.append(b)
	for w in [9.,3.,1.15]:
		var c=Color("ddd2ff") if w<2 else Color("812aff")
		draw_polyline(path,Color(c,gain*(.15 if w>5 else .75)),maxf(1,w*scale),true)
	_glow(a,14*scale,VOLT,.88*gain)

func _frost(point,t,gain):
	var basis=_px(field.world(point,.012))
	var fade=(1.-smoothstep(.36,1.,t))*gain
	var height=clampf(.66+3.*t,0,1)*(1.-t*.72)
	_glow(basis,34*unit_px,ICE,fade*.39)
	for i in 11:
		var dir=Vector2.RIGHT.rotated(i*2.39996)
		var r=(.1+.017*(i%6))*(.84+.46*t)
		var p=_px(field.world(point+dir*r,.016))
		var tip=_px(field.world(point+dir*r*1.39,height*(.16+.045*(i%4))))
		if tip.distance_squared_to(p)<1: continue
		var side=(tip-p).normalized().orthogonal()*4.2*unit_px
		var facet=p.lerp(tip,.35)
		draw_colored_polygon([facet-side,p,tip],Color("0434e7",fade*.61))
		draw_colored_polygon([facet+side,p,tip],Color("10baff",fade*.76))
		draw_line(facet+side,tip,Color("b9ffff",fade*.9),1.1,true)
		var chip=p.lerp(basis,.42)+dir*unit_px*(6.+t*18.)
		draw_line(chip,chip+dir*4*unit_px,Color(ICE,fade),1.7,true)
		_glow(facet,8*unit_px,ICE,fade*.25)
		draw_line(p,p.lerp(basis,.21),Color(ICE,fade),1.4,true)

func _trace(actor,item,stamp,phase,gain):
	var rig=field.front_fx
	var sk=item.node.find_child("Skeleton3D",true,false)
	if not sk: return
	if not rig.paths.has(item.code): rig.paths[item.code]=rig._sample(item,sk)
	var path=rig.paths[item.code]
	if path.is_empty(): return
	var route=actor.u.route
	var heavy=route=="O8"
	var space=stamp.get("space",sk.global_transform)
	var end=clampi(roundi(phase*rig.SAMPLES),1,rig.SAMPLES)
	var head=_px(space*path[end]) if stamp.is_empty() else _px(stamp.at)
	if route in LANCE:
		if phase<.79: return
		var bone=sk.find_bone(rig.WEAPONS[route][0])
		if bone<0: return
		if not stamp.has("grip"): stamp.grip=space*sk.get_bone_global_pose(bone).origin
		var start=_px(stamp.grip)
		var tip=_px(space*path[end])
		_beam(start.lerp(tip,.13),tip,HOT,1.1*unit_px,gain)
		_glow(tip,5*unit_px,WARM,gain)
		return
	if heavy and phase<.55:
		_glow(head,9*unit_px,WARM,gain)
		_beam(head-Vector2(4,1),head+Vector2(4,1),HOT,1.,gain)
		return
	var start=maxi(0,end-(22 if heavy else 13))
	var prev=head
	var distance=0.
	var pts=PackedVector2Array([head])
	var arc=PackedFloat32Array([0.])
	for i in range(end-1,start-1,-1):
		var p=_px(space*path[i])
		if not stamp.is_empty(): p=p.lerp(head,smoothstep(.6,1.,float(i)/rig.SAMPLES))
		if p.distance_squared_to(prev)<.09: continue
		distance+=p.distance_to(prev)
		pts.append(p)
		arc.append(distance)
		prev=p
		if distance>(65 if heavy else 31)*maxf(unit_px,7./field.lens.distance): break
	if distance<2.: return
	var half=1
	while half<arc.size()-1 and arc[half]<distance*.5: half+=1
	var mid=pts[half-1].lerp(pts[half],inverse_lerp(arc[half-1],arc[half],distance*.5))
	var handle=2*mid-(prev+head)*.5
	if route=="H1": handle.y-=minf(distance*.32,16.*unit_px)
	var color=AXE if heavy else WARM
	var width=(8. if heavy else 3.4)*maxf(unit_px,5./field.lens.distance)
	var line=PackedVector2Array()
	var rim=PackedVector2Array()
	var outer=PackedColorArray()
	var core=PackedColorArray()
	var light=PackedColorArray()
	for i in 25:
		var f=i/24.
		var a=prev.lerp(handle,f)
		var b=handle.lerp(head,f)
		var p=a.lerp(b,f)
		var side=(b-a).normalized().orthogonal()*width*sin(f*2.75)*.48
		var alpha=gain*smoothstep(0.,.64,f)
		line.append(p)
		rim.append(p+side)
		outer.append(Color(color,.14*alpha))
		core.append(Color(color,.77*alpha))
		light.append(Color(HOT,alpha))
	draw_polyline_colors(line,outer,width*2.1,true)
	draw_polyline_colors(line,core,width*.68,true)
	draw_polyline_colors(rim,light,maxf(1.,width*.17),true)
	if heavy:
		draw_polyline_colors(line,light,width*.12,true)
		for j in range(6,24,3):
			var glint=line[j]+(line[j]-rim[j])*(1.+sin(j*7.63)*.85)
			draw_line(glint,glint+(line[j+1]-line[j])*.53,Color(HOT,gain*.94),1.4,true)
	_glow(head,9*unit_px,color,gain)

func _gain(p,category,limit):
	var sector=Vector3i(floori(p.x/102.),floori(p.y/70.),category)
	var n=sectors.get(sector,0)
	sectors[sector]=n+1
	if n>=limit: return 0.
	return 1. if n==0 else .38/n

func _draw():
	if not sim or not visible or not field.show_effects: return
	sectors.clear()
	unit_px=clampf(9./field.lens.distance,.86,2.6)
	busy=sim.alive.size()>180
	arrows.present(field,sim,fraction,unit_px)
	for key in traces:
		var tail=traces[key]
		var p=_px(tail[-1])
		var gain=_gain(p,1,2 if busy else 4)
		if gain<=0: continue
		var route=sim.soldiers[key.x].u.route
		var color=ICE if route in THROWN or route=="U2" else (VOLT if route=="O1" else AXE)
		var remaining=(57. if route in THROWN else 25.)*unit_px
		var end=p
		for i in range(tail.size()-2,-1,-1):
			var q=end.move_toward(_px(tail[i]),remaining)
			var light=gain if i==tail.size()-2 else gain*.42
			if route in THROWN and q.distance_squared_to(end)>1:
				var axis=(end-q).normalized().orthogonal()*unit_px
				draw_polygon([q,end+axis,end-axis],[Color(ICE,.04),Color(ICE,light),Color(ICE,light)])
				draw_line(q.lerp(end,.29),end,Color("9cdeff",light*.82),1.1,true)
			else: _beam(q,end,color,1.1*unit_px,light)
			remaining-=end.distance_to(q)
			if remaining<1.: break
			end=q
		_glow(p,10*unit_px,color,gain)
		if route in THROWN:
			var d=(p-_px(tail[-2])).normalized()
			if d!=Vector2.ZERO:
				var back=p-d*8*unit_px
				draw_colored_polygon([p+d*3,back+d.orthogonal()*2,back-d.orthogonal()*2],Color("c6faff",gain))
		else: draw_circle(p,2.2*unit_px,Color(color,gain),true,-1,true)
	for i in range(events.size()-1,-1,-1):
		var e=events[i]
		var age=(sim.tick-e.tick)*sim.dt+elapsed
		if age>.30 or (age>.15 and e.route not in ["U2","N11"]): continue
		var p=_px(e.at)
		var route=e.route
		if route in arrows.ROUTES:
			# A few dim flecks at the recorded contact, with no white core.
			var t=(age+fraction*sim.dt)/.09
			if t<1. and _gain(p,6,1)>0:
				for j in 3:
					var d=Vector2.RIGHT.rotated(e.actor+TAU*j/3.)*unit_px
					var start=p+d*(1.+4.*t)
					draw_line(start,start+d*2.5,Color(.46,.76,.78,.58*(1.-t)),1.,true)
			continue
		var heavy=route=="O8"
		var magic=route in ["O1","U2","N11"]
		var high=heavy or magic or route in ["H2","E2","H8"]
		var gain=_gain(p,2 if magic else (3 if high else 4),2 if high or not busy else 1)
		if gain==0: continue
		var a=sim.soldiers[e.actor]
		if route=="O1":
			if age<.12: _bolt(_px(e.origin),p,e.actor,gain*(1.-age/.12),unit_px)
			_spark(p,VOLT,age/.14,e.target,1.1,gain)
			for target in e.extra:
				var end=_px(field.world(target,.1))
				if age<.08: _bolt(p,end,e.target,gain*(1.-age/.08),unit_px*.68)
				_spark(end,VOLT,age/.11,e.actor,.75,gain)
		elif route=="U2":
			_spark(p,ICE,age/.16,e.target,1.,gain)
			if not e.extra.is_empty():
				_frost(e.point,age/.28,gain)
				for target in e.extra: _spark(_px(field.world(target,.07)),ICE,age/.2,e.actor,.88,gain)
		elif route=="N11" and e.sequence%3==0:
			var origin=_px(field.world(e.origin,.22))
			for target in [e.point]+e.extra:
				var end=_px(field.world(target,.08))
				_beam(origin,end,AXE,4*unit_px,gain*(1.-age/.3))
				_spark(end,AXE,age/.27,e.actor,1.5,gain)
		else:
			var item=field.models.used.get(e.actor)
			var duration=.096 if route in LANCE else .125
			if item and a.melee and age<duration: _trace(a,item,e,1.,gain*(1.-age/duration))
			var mounted=route in ["H2","E2"] and e.sequence==1
			var power=1.68 if heavy else (1.36 if mounted or route=="H8" else .86)
			_spark(p,ICE if route in THROWN else (AXE if heavy else WARM),age/.15,e.target,power,gain)
			for target in e.extra: _spark(_px(field.world(target,.08)),WARM,age/.11,e.actor,.61,gain)
	if not field.detailed or elapsed>0: return
	for a in sim.alive:
		if not a.melee or a.moving or a.cooldown<0 or a.cooldown>.4: continue
		var item=field.models.used.get(a.id)
		if not item or item.player.current_animation!="Attack": continue
		var phase=1.+(item.player.current_animation_position-item.meta.hit)/field.front_fx.ARC_SECONDS
		if phase<(.36 if a.u.route=="O8" else .69) or phase>=1.: continue
		var gain=_gain(_px(field.world(a.pos,.15)),5,2 if not busy else 1)
		if gain>0: _trace(a,item,{},phase,gain*phase)
