extends Control

# Only value snapshots enter this renderer. The simulation owns every target.
const Style=preload("strike_style.gd")
const AXE=Color("ff681b")
const VOLT=Color("ab5dff")
const HOT=Color("fff6bb")
var missiles=preload("missile_volley.gd").new()
var weapons=preload("weapon_fx.gd").new()
var arrows=preload("arrow_volley.gd").new()
var fraction=0.
var field
var sim
var halo=GradientTexture2D.new()
var events=[]
var free=[]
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
	field.stage.add_child(missiles)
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
	missiles.clear()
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
		missiles.begin()
		for shot in sim.shots:
			var caster=sim.soldiers[shot.a]
			var route=caster.u.route
			if caster.u.id in ["O15","U84","U25","H84"]:
				weapons.track(shot,caster)
				continue
			if route in arrows.ROUTES:
				arrows.sample(shot,sim.tick,field,caster)
				continue
			missiles.track(field,shot,caster)
		missiles.finish()
	missiles.present(field,sim,fraction)
	last_tick=sim.tick
	queue_redraw()

func redraw():
	if sim and last_tick==sim.tick: missiles.present(field,sim,fraction)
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

const Discharge=preload("discharge.gd")

func _bolt(a,b,seed_id,gain,scale):
	Discharge.draw(self,a,b,VOLT,scale,fmod((sim.tick+fraction)*sim.dt,.23),seed_id,gain,not busy)
	_glow(a,10*scale,VOLT,.59*gain)

func _gain(p,category,limit):
	var sector=Vector3i(floori(p.x/102.),floori(p.y/70.),category)
	var n=sectors.get(sector,0)
	sectors[sector]=n+1
	if n>=limit: return 0.
	return 1. if n==0 else .38/n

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
			var path=field.front_fx.paths.get(item.code) if item else null
			# Sampled blades are drawn inside the 3D viewport by StrikeRibbons.
			if not item or not field.detailed or not field.front_fx.WEAPONS.has(route) or (path!=null and path.is_empty()):
				_natural(e,actor,gain,age)
		if e.has("weapon") or route in arrows.ROUTES: continue
		if AIR_TINT.has(route):
			_air_impact(e,p,age,gain)
		elif route=="O1":
			# The spark terminates at the victim; a return stroke to the
			# caster would read as an extra link on every basic attack.
			for target in e.extra_at:
				if age<.09: _bolt(p,_px(target),e.target,gain*(1.-age/.09),unit_px*.68)
		elif not sim.waves and route=="N11" and e.sequence%3==0:
			var origin=_px(field.world(e.origin,.22))
			for target in [e.at]+e.extra_at: _beam(origin,_px(target),AXE,4.*unit_px,gain*(1.-age/.3))

func _draw():
	if not sim or not visible or not field.show_effects: return
	sectors.clear()
	unit_px=clampf(9./field.lens.distance,.86,2.6)
	busy=sim.alive.size()>180
	arrows.present(field,sim,fraction,unit_px)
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
