extends Control

# Only value snapshots enter this renderer. The simulation owns every target.
const Style=preload("strike_style.gd")
const WARM=Color("ffae3f")
const AXE=Color("ff681b")
const ICE=Color("41cdff")
const VOLT=Color("ab5dff")
const HOT=Color("fff6bb")
const LANCE=["H3","H7","E5","U7","H2","E2"]
const THROWN=["O4","E7"]
var weapons=preload("weapon_fx.gd").new()
var arrows=preload("arrow_volley.gd").new()
var fraction=0.
var field
var sim
var halo=GradientTexture2D.new()
var events=[]
var free=[]
var traces={}
# One launch snapshot per missile, retained even if its caster dies.
var air_shots={}
const AIR_TINT={"H9":Color("b3e8ff"),"HA":Color("ff9b39"),"O9":Color("ff7946"),
	"OA":Color("b181ff"),"E9":Color("fada63"),"EA":Color("84edab"),
	"U9":Color("c1bde6"),"UA":Color("a69af4")}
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
	add_child(weapons)
	weapons.bind(self)
	halo.width=64
	halo.height=64
	halo.fill=GradientTexture2D.FILL_RADIAL
	halo.fill_from=Vector2(.5,.5)
	halo.fill_to=Vector2(1.,.5)
	halo.gradient=Gradient.new()
	halo.gradient.offsets=PackedFloat32Array([0,.18,.46,1])
	halo.gradient.colors=PackedColorArray([Color.WHITE,Color(1,1,1,.72),Color(1,1,1,.23),Color(1,1,1,0)])

func reset():
	if field: field.atmosphere.stop()
	if sim and sim.on_contact==record: sim.on_contact=Callable()
	sim=null
	fraction=0.
	clear_flashes()

func clear_flashes():
	free.append_array(events)
	events.clear()
	traces.clear()
	air_shots.clear()
	arrows.clear()
	weapons.reset()
	last_tick=-1
	hide()
	queue_redraw()

func record(tick,actor,sequence,route,origin,direction,target,point,primary):
	if not primary:
		if not events.is_empty():
			var e=events.back()
			if e.actor==actor and e.sequence==sequence and e.tick==tick:
				e.extra.append(point)
				e.extra_ids.append(target)
		return
	var e=free.pop_back() if not free.is_empty() else {}
	e.clear()
	e.merge({tick=tick,actor=actor,sequence=sequence,route=route,origin=origin,dir=direction,
		target=target,point=point,extra=[],extra_ids=[],extra_at=[]})
	events.append(e)

func collect(board):
	if sim!=board or board.tick<last_tick: reset()
	sim=board
	sim.on_contact=record
	for e in events:
		if e.has("collected"): continue
		e.collected=true
		var a=sim.soldiers[e.actor]
		if sim.soldiers[e.target].airborne: continue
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
			for i in e.extra.size():
				var t=sim.soldiers[e.extra_ids[i]]
				e.extra_at.append(field.models.socket(t) if t.airborne else field.world(e.extra[i],.09))
			e.at=field.models.socket(b) if b.airborne else field.world(e.point,.095)
			if e.route=="E1" and b.u.id=="H11" and field.detailed:
				e.at=field.models.guard_contact(b,e.origin)+field.world(e.point-b.pos,0.)
			if a.melee:
				if not b.airborne: e.at=field.front_fx._contact(field,b,a)+field.world(e.point-b.pos,0)
				var item=field.models.used.get(e.actor)
				if item:
					var sk=item.node.find_child("Skeleton3D",true,false)
					if sk:
						e.space=sk.global_transform
						e.space.origin+=field.world(e.origin-a.pos,0)
		if e.has("ground"):
			var age=(sim.tick-e.tick)*sim.dt+after
			var key=(e.point*2.4).floor()
			if age>=.098 and not waves.has(key):
				field.ox_wave.impact(e.ground,age,field.OX_RADIUS,e.actor,false)
				waves[key]=true
	weapons.sync(board)
	if last_tick!=sim.tick:
		arrows.count=0
		var active={}
		var airborne={}
		for shot in sim.shots:
			var caster=sim.soldiers[shot.a]
			var route=caster.u.route
			if caster.u.id in ["O15","U84","U25","H84"]:
				weapons.track(shot,caster)
				continue
			if route in arrows.ROUTES:
				arrows.sample(shot,sim.tick,field,caster)
				continue
			var key=Vector3i(shot.a,shot.b,shot.fired)
			if caster.airborne or sim.soldiers[shot.b].airborne:
				if air_shots.has(key):
					airborne[key]=air_shots[key]
				else:
					var source=field.models.socket(caster,true) if caster.airborne else field.world(shot.start,.135)
					airborne[key]={source=source,duration=shot.due-shot.fired,route=route}
				continue
			var f=clampf(float(sim.tick-shot.fired)/(shot.due-shot.fired),0,1)
			var lift=.36 if route=="H8" else (.11 if route in THROWN else .16)
			var tail=traces.get(key,PackedVector3Array())
			if f==0 or tail.is_empty():
				tail.append(field.world(shot.start,.135))
			var point=field.front_fx._flight_at(shot,sim.soldiers[shot.b].pos,lift,f)
			tail.append(point)
			while tail.size()>3: tail.remove_at(0)
			active[key]=tail
		traces=active
		air_shots=airborne
	last_tick=sim.tick
	queue_redraw()

func redraw():
	queue_redraw()
	weapons.queue_redraw()

func _px(p):
	var pixel=field.camera.unproject_position(p)
	return field.image.position-position+pixel*field.image.size/Vector2(field.stage.size)

func _glow(p,r,c,gain):
	draw_texture_rect(halo,Rect2(p-Vector2.ONE*r,Vector2.ONE*r*2),false,Color(c,clampf(gain,0,1)))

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
		if j%8==3 and n>14:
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
	var heavy=Style.heavy(route)
	var weight=Style.weight(actor.u)
	var elite=Style.tier(actor.u)>=4
	var edge:Color=Style.STYLES[route][3]
	var space=stamp.get("space",sk.global_transform)
	var end=clampi(roundi(phase*rig.SAMPLES),1,rig.SAMPLES)
	var head=_px(space*path[end]) if stamp.is_empty() else _px(stamp.at)
	# H11's shield contact and blade are in different depth planes.
	# Let sparks mark contact while the stroke stays on the sampled sword.
	var steel=item.code=="H11"
	if steel:
		var tip=space*path[end]
		head=_px(field.models.pin_position(item,"release_pin",tip) if stamp.is_empty() else tip)
	if route in LANCE:
		if phase<.79: return
		var bone=sk.find_bone(rig.WEAPONS[route][0])
		if bone<0: return
		if not stamp.has("grip"): stamp.grip=space*sk.get_bone_global_pose(bone).origin
		var start=_px(stamp.grip)
		var d=start.direction_to(head)
		var length=minf(start.distance_to(head),unit_px*weight*24.)
		_beam(head-d*length,head,edge,1.1*unit_px*weight,gain)
		if elite:
			for side in [-1.,1.]:
				draw_line(head-d*length+d.orthogonal()*3.*side*unit_px,head,Color(edge,.66*gain),unit_px,true)
		if stamp.is_empty(): _glow(head,5*unit_px,edge,gain)
		return
	if heavy and phase<.55:
		_glow(head,9*unit_px,WARM,gain)
		_beam(head-Vector2(4,1),head+Vector2(4,1),HOT,1.,gain)
		return
	var start=maxi(0,end-(22 if heavy else (7 if steel else 13)))
	var prev=head
	var distance=0.
	var pts=PackedVector2Array([head])
	var arc=PackedFloat32Array([0.])
	for i in range(end-1,start-1,-1):
		var p=_px(space*path[i])
		if not steel and not stamp.is_empty(): p=p.lerp(head,smoothstep(.6,1.,float(i)/rig.SAMPLES))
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
	if steel:
		gain*=.62
	elif route=="H1": handle.y-=minf(distance*.32,16.*unit_px)
	if item.code=="O84": gain*=.89
	var color=edge
	var width=(6.8 if heavy else (3.1 if steel else 3.6))*weight*maxf(unit_px,5./field.lens.distance)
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
		light.append(Color(color.lerp(HOT,.58),alpha))
	draw_polyline_colors(line,outer,width*2.1,true)
	draw_polyline_colors(line,core,width*.68,true)
	draw_polyline_colors(rim,light,maxf(1.,width*.17),true)
	if elite or Style.STYLES[route][2]=="twin":
		# A chased metal bevel on the same swing, no second strike.
		var bevel=PackedVector2Array()
		for j in line.size(): bevel.append(line[j]+(line[j]-rim[j])*(1.45 if route in ["E3","O3"] else .76))
		draw_polyline_colors(bevel,core,maxf(1.,width*.16),true)
	if heavy:
		draw_polyline_colors(line,light,maxf(1.,width*.12),true)
		for j in range(6,24,3):
			var glint=line[j]+(line[j]-rim[j])*(1.+sin(j*7.63)*.85)
			draw_line(glint,glint+(line[j+1]-line[j])*.53,Color(HOT,gain*.94),1.4,true)
	if stamp.is_empty(): _glow(head,9*unit_px,color,gain)

func _gain(p,category,limit):
	var sector=Vector3i(floori(p.x/102.),floori(p.y/70.),category)
	var n=sectors.get(sector,0)
	sectors[sector]=n+1
	if n>=limit: return 0.
	return 1. if n==0 else .38/n

func _air_missile(key,shot):
	var target=sim.soldiers[key.y]
	var end=field.models.socket(target)
	var f=clampf((sim.tick-key.z+fraction)/shot.duration,0.,1.)
	var route=shot.route
	var lift=.18 if route in ["HA","H8"] else (.0 if route in ["UA","U9","OA"] else .055)
	var here=shot.source.lerp(end,f)+Vector3.UP*lift*sin(PI*f)
	var p=_px(here)
	var gain=_gain(p,1,2 if busy else 4)
	if gain<=0: return
	var tint=Style.STYLES[route][3]
	var back=maxf(0.,f-.075/(sim.dt*shot.duration))
	var q=_px(shot.source.lerp(end,back)+Vector3.UP*lift*sin(PI*back))
	var axis=(p-q).normalized()
	if axis.is_zero_approx(): axis=Vector2.RIGHT
	var d=axis*unit_px
	var n=d.orthogonal()
	var k=unit_px
	var time=f*shot.duration*sim.dt
	match route:
		"H9","E9","U9":
			# One crossbow bolt, stinger or barbed bone. Limit the trail to
			# the part of the trajectory actually flown since release.
			var shaft=12. if route=="H9" else (6. if route=="E9" else 9.)
			var base=p-d*minf(shaft,p.distance_to(q)/k)
			draw_line(q,p,Color(tint,gain*.26),2.*k,true)
			draw_line(base,p,Color(tint,gain),1.24*k,true)
			if route!="E9":
				draw_colored_polygon([p+d*2.,p-d*3.+n*1.7,p-d*3.-n*1.7],Color(tint,gain))
			if route=="U9": draw_line(base-n*1.6,base+n*1.6,Color(tint,gain),1.2,true)
		"O9":
			var handle=Vector2.RIGHT.rotated(time*22.)*k
			var edge=handle.orthogonal()
			var pivot=p+handle*2.6
			draw_line(p-handle*5.,pivot,Color("df9451",gain),1.6*k,true)
			for side in [-1,1]:
				var wing=pivot+edge*3.8*side
				draw_colored_polygon([pivot,wing-handle*2.4,wing+handle*2.4],Color(tint,gain))
			draw_arc(p,5.*k,handle.angle()-1.4,handle.angle()+.2,8,Color(tint,gain*.6),1.5*k,true)
		"OA":
			_bolt(q,p,key.z+key.x,gain,.76*k)
		"EA":
			_glow(p,8.*k,tint,.74*gain)
			for j in 4:
				var speck=Vector2.RIGHT.rotated(j*2.4+time*9.)*k
				draw_circle(p+speck*(1.+j*.53),k,Color(tint,gain),true,-1,true)
		"UA":
			for j in 2:
				var r=(8.+j*2.)*k
				draw_arc(p-d*(8.+j*5.),r,d.angle()-.57,d.angle()+.57,11,Color(tint,gain*(.87-j*.3)),1.5*k,true)
		_:
			_beam(q,p,tint,1.2*k,gain)
			draw_circle(p,(3. if route=="HA" else 2.)*k,Color(tint,gain),true,-1,true)
			_glow(p,8.*k,tint,gain*.63)
			if route=="HA" and time<.08: _glow(_px(shot.source),15.*k,WARM,(1.-time/.08)*gain)

func _air_impact(e,p,age,gain):
	var tint=AIR_TINT[e.route]
	var t=age/.15
	if t>=1.: return
	if e.route=="EA":
		for i in 5:
			var dir=Vector2.RIGHT.rotated(e.actor+i*2.4)
			var dust=p+(dir*(2.+6.*t)+Vector2.DOWN*8.*t*t)*unit_px
			draw_circle(dust,1.35*unit_px,Color(tint,gain*(1.-t)),true,-1,true)
		return
	if e.route=="OA":
		for hit in e.extra_at:
			var q=_px(hit)
			_bolt(p,q,e.actor,gain*(1.-t),.84*unit_px)

# Units without a weapon track (horns, talons, roots, shield rims) use
# the actual recorded contact, never a guessed bone or nearest soldier.
func _natural(e,actor,gain:float,age:float):
	var style=Style.STYLES[e.route]
	var p=_px(e.at)
	var from=_px(field.world(e.origin,e.at.y))
	var d=from.direction_to(p)
	if d.is_zero_approx(): return
	var n=d.orthogonal()
	var k=unit_px*Style.weight(actor.u)
	var a=gain*(1.-smoothstep(.018,.155,age))
	var c:Color=style[3]
	var form=style[2]
	var step=smoothstep(0.,.14,age)
	match form:
		"claw","fang","pincer","dagger":
			for j in [-1.,1.]:
				var gap=(7.-step*5.) if form!="claw" else 4.
				var q=p+n*j*k*gap
				var tip=q+d*k*(3.+step*6.)
				var back=q-d*minf(13.*k,p.distance_to(from))
				draw_polyline([back,q+n*j*k*2.,tip],Color(c,a*.8),k*2.3,true)
				draw_line(q,tip,Color(c.lerp(HOT,.5),a),k,true)
		"horn","shield","hammer":
			var q=p+d*step*4.*k
			draw_arc(q-d*k*8.,9.*k,d.angle()-.95,d.angle()+.95,10,Color(c,a),k*2.6,true)
			draw_line(q-d*k*11.,q,Color(c,a),k*1.3,true)
		_:
			var back=p-d*minf(18.*k,p.distance_to(from))
			draw_polyline([back,back.lerp(p,.6)-n*k*4.,p],Color(c,a),1.85*k,true)

func _draw_contacts():
	for i in range(events.size()-1,-1,-1):
		var e=events[i]
		var age=(sim.tick-e.tick+fraction)*sim.dt+elapsed
		if age>.30: break
		var p=_px(e.at)
		var route=e.route
		var actor=sim.soldiers[e.actor]
		var heavy=Style.heavy(route) or Style.tier(actor.u)>=4
		var gain=_gain(p,3 if heavy else 4,2 if heavy or not busy else 1)
		if gain==0: continue
		if actor.melee and age<.16:
			var item=field.models.used.get(e.actor)
			var duration=.094 if route in LANCE else (.153 if heavy else .119)
			var fade=1.-smoothstep(.012,duration,age)
			var sampled=field.front_fx.paths.get(item.code) if item else null
			if item and field.detailed and field.front_fx.WEAPONS.has(route) and (sampled==null or not sampled.is_empty()):
				if fade>0.: _trace(actor,item,e,1.,gain*fade)
			else: _natural(e,actor,gain,age)
		if e.has("weapon") or route in arrows.ROUTES: continue
		if AIR_TINT.has(route):
			_air_impact(e,p,age,gain)
		elif route=="O1":
			# The spark terminates at the victim; a return stroke to the
			# caster would read as an extra link on every basic attack.
			for target in e.extra_at:
				if age<.09: _bolt(p,_px(target),e.target,gain*(1.-age/.09),unit_px*.68)
		elif route=="U2" and not e.extra.is_empty() and not sim.soldiers[e.target].airborne:
			_frost(e.point,age/.28,gain)
		elif not sim.waves and route=="N11" and e.sequence%3==0:
			var origin=_px(field.world(e.origin,.22))
			for target in [e.at]+e.extra_at: _beam(origin,_px(target),AXE,4.*unit_px,gain*(1.-age/.3))

func _draw():
	if not sim or not visible or not field.show_effects: return
	sectors.clear()
	unit_px=clampf(9./field.lens.distance,.86,2.6)
	busy=sim.alive.size()>180
	arrows.present(field,sim,fraction,unit_px)
	for key in air_shots: _air_missile(key,air_shots[key])
	for key in traces:
		var tail=traces[key]
		var p=_px(tail[-1])
		var gain=_gain(p,1,2 if busy else 4)
		if gain<=0: continue
		var route=sim.soldiers[key.x].u.route
		var color=Style.STYLES[route][3]
		var power=Style.weight(sim.soldiers[key.x].u)
		var remaining=(57. if route in THROWN else 25.)*unit_px
		var end=p
		for i in range(tail.size()-2,-1,-1):
			var q=end.move_toward(_px(tail[i]),remaining)
			var light=gain if i==tail.size()-2 else gain*.42
			if q.distance_squared_to(end)>.05:
				var width=unit_px*power
				draw_line(q,end,Color(color,.21*light),3.1*width,true)
				draw_line(q,end,Color(color,light*.82),maxf(.94,width*1.06),true)
			remaining-=end.distance_to(q)
			if remaining<1.: break
			end=q
		if tail.size()>1:
			var d=_px(tail[-2]).direction_to(p)
			if not d.is_zero_approx():
				Style.moving_head(self,p,d,route,unit_px*power,(sim.tick-key.z+fraction)*sim.dt,gain)
	_draw_contacts()
	if not field.detailed or elapsed>0: return
	for a in sim.alive:
		if not a.melee or a.casting or a.moving or a.cooldown<0 or a.cooldown>.4: continue
		if a.target<0 or sim.soldiers[a.target].high: continue
		var item=field.models.used.get(a.id)
		if not item or item.player.current_animation!="Attack": continue
		var phase=1.+(item.player.current_animation_position-item.meta.hit)/field.front_fx.ARC_SECONDS
		if phase>=1.: continue
		if Style.heavy(a.u.route) and phase>.03 and phase<.59 and item.has("release_pin"):
			var fallback=field.world(a.pos,.23)
			var tip=field.models.pin_position(item,"release_pin",fallback)
			if tip!=fallback and _gain(_px(tip),6,1)>0:
				var base=field.models.pin_position(item,"blade_base_pin",tip)
				var flash=sin(PI*(phase-.03)/.56)
				var light=_px(base.lerp(tip,phase*1.65))
				_glow(light,7.*unit_px,Style.STYLES[a.u.route][3],flash*.86)
		if phase<(.36 if Style.heavy(a.u.route) else .69): continue
		var gain=_gain(_px(field.world(a.pos,.15)),5,2 if not busy else 1)
		if gain>0: _trace(a,item,{},phase,gain*phase)
