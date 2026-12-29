extends RefCounted

# Pure canvas presentation. Reproject the frozen contact samples whenever the
# overview follows the front. No target searches, gameplay RNG or hit tests.
const FIRE=Color("ff7228")
const IVORY=Color("fff1be")
const Style=preload("strike_style.gd")
var strokes=preload("skill_strokes.gd").new()
const ARROWS=["H5","E1","E6","E9","N03","N06"]
const CRYSTAL=["U2","N05","N06"]
const DARK=["U1","U4","U5","U6","U8","UK","UA","OK"]
var canvas
var spots={}

const JET=preload("skill_breath.gdshader")
var jets=[]
var energy=preload("skill_energy.gd").new()

func setup(hud,noise):
	energy.setup(hud,noise)
	# Reuse the spell renderer's seamless noise tile and two pooled quads.
	for i in 2:
		var jet=ColorRect.new()
		jet.mouse_filter=Control.MOUSE_FILTER_IGNORE
		jet.material=ShaderMaterial.new()
		jet.material.shader=JET
		jet.material.set_shader_parameter("turbulence",noise)
		jet.show_behind_parent=true
		jet.hide()
		hud.add_child(jet)
		jets.append(jet)

func _mouth(p:Vector2,axis:Vector2)->Vector2:
	return _project(p+axis*.344,.486)

func present(hud,b,extra:float,enabled:bool):
	var n=0
	energy.begin(hud)
	if enabled and b.waves:
		canvas=hud
		for i in range(b.waves.releases.size()-1,-1,-1):
			var e=b.waves.releases[i]
			var age=(b.tick-e.tick)*b.dt+extra
			if age>.84: break
			energy.emit(self,b,e,age)
			var t=age/.72
			if t>=1. or n==jets.size(): continue
			if b.soldiers[e.leader].u.id!="N11": continue
			var mouth=_mouth(e.source,e.axis)
			var ray=_project(e.point,.082)-mouth
			var face=mouth.direction_to(_project(e.source+e.axis,.486))
			if ray.dot(face)<10.: ray=face*35.+Vector2.DOWN*25.
			var span=maxf(ray.length(),94.*_scale(e.source)*b.soldiers[e.leader].u.active.visual)
			var jet=jets[n]
			jet.size=Vector2(1.32,1.04)*span
			jet.pivot_offset=Vector2(.06,.52)*span
			jet.position=mouth-jet.pivot_offset
			jet.rotation=ray.angle()
			jet.material.set_shader_parameter("phase",t)
			jet.material.set_shader_parameter("offset",e.leader*.193)
			jet.show()
			n+=1
		canvas=null
	energy.finish()
	for i in range(n,jets.size()): jets[i].hide()


func _project(p:Vector2,h:float)->Vector2:
	var f=canvas.field
	var pixel=f.camera.unproject_position(Vector3(p.x,h,p.y))
	return f.image.position-f.overlay.position+pixel*f.image.size/Vector2(f.stage.size)

static func hit_delay(route:String,shape:String,index:int)->float:
	return .032*index if shape=="链" else (.013*index if route in ARROWS else 0.)

func _height(s,altitude:float)->float:
	return contact_height(canvas.field.models,s,altitude)

static func contact_height(models,s,altitude:float)->float:
	if s.airborne:
		var meta=models.manifest[s.u.id]
		return lerpf(meta.low,meta.high,altitude)
	return .1822*s.u.get("stature",1.)*(.77 if s.u.id=="N11" else .58)

func _scale(p:Vector2)->float:
	return clampf(canvas._screen(p).distance_to(canvas._screen(p+Vector2(.2,0.)))/36.,.70,1.55)

func _claim(p:Vector2)->int:
	var tile=Vector2i(floori(p.x/122.),floori(p.y/86.))
	var n=spots.get(tile,0)
	spots[tile]=n+1
	return n

func paint(hud,b,extra:float):
	canvas=hud
	spots.clear()
	# Newest releases own the richest treatment in each screen tile. The
	# remaining casts retain their individual hit flashes, even at 2x speed.
	for i in range(b.waves.releases.size()-1,-1,-1):
		var e=b.waves.releases[i]
		var age=(b.tick-e.tick)*b.dt+extra
		if age>1.: break
		_burst(b,e,age)
	if b.winner<0:
		for a in b.waves.windups:
			var s=b.soldiers[a.leader]
			if s.hp<=0 or not s.casting: continue
			var phase=clampf((b.tick-a.start+extra/b.dt)/maxi(1,a.due-a.start),0.,1.)
			_prime(s,a,phase)
	canvas=null

func _prime(s,a,phase:float):
	if phase<.18: return
	var c:Color=Style.STYLES[s.u.route][3]
	var p=_project(s.pos,_height(s,s.altitude))
	var facing=p.direction_to(_project(s.pos+a.axis,_height(s,s.altitude)))
	var k=_scale(s.pos)*s.u.active.visual
	if _claim(p)>2: return
	var form=Style.STYLES[s.u.route][2]
	var socket=canvas.field.models.socket(s,true)
	var pin=_project(Vector2(socket.x,socket.z),socket.y)
	if pin.distance_to(p)<5.*k or pin.distance_to(p)>100.*k: pin=p+facing*11.*k
	if s.u.id=="N11": pin=_mouth(s.pos,a.axis)
	var gain=smoothstep(.18,1.,phase)
	canvas._glow(pin,k*(9.+14.*gain),c,.35+.48*gain)
	var side=facing.orthogonal()
	if form in ["lance","pike","horn","bolt"]:
		for sign_dir in [-1.,1.]:
			var off=side*sign_dir*(1.-gain)*10.*k
			canvas.draw_line(pin-facing*18.*k+off,pin,Color(c,gain*.8),1.36*k,true)
	elif s.melee and s.u.id!="N11":
		# Confine the edge reflection to the weapon. The shield stays dark.
		var item=canvas.field.models.used.get(s.id)
		var base=canvas.field.models.pin_position(item,"blade_base_pin",socket)
		var heel=_project(Vector2(base.x,base.z),base.y)
		if heel.distance_squared_to(pin)<4.: heel=pin+side*k*9.
		canvas.draw_line(heel.lerp(pin,gain*.68),pin,Color(IVORY,gain),1.45*k,true)
		if form in ["hammer","axe"] or (form=="sword" and Style.tier(s.u)>=4):
			var edge=heel.direction_to(pin)
			var across=edge.orthogonal()
			var pulse=smoothstep(.53,.97,phase)
			var span=4.2 if form=="hammer" else 2.4
			canvas._glow(pin,k*(9.+7.*pulse),c,pulse*.72)
			canvas.draw_line(pin-across*k*span,pin+across*k*span,Color(IVORY,pulse),1.45*k,true)
			for j in 5:
				var f=fposmod(j*.382+phase*1.34,1.)
				var at=pin+across*sin(j*5.46+phase*4.)*(3.+f*4.)*k-Vector2.DOWN*15.*f*k
				canvas.draw_line(at,at-edge*k*1.8,Color(IVORY,sin(f*PI)*pulse),1.05*k,true)
	else:
		for j in (5 if Style.tier(s.u)>=4 else 3):
			var u=fposmod(phase*1.45+j*.371,1.)
			var v=Vector2.from_angle(j*2.4+s.id+u*.85)
			var at=pin+v*(1.-u)*k*21.
			if s.u.id=="N11": at=p.lerp(pin,u)+v*(1.-u)*k*9.
			canvas.draw_line(at,at+v*k*4.,Color(c,sin(PI*u)*gain),1.35*k,true)
	if gain>.63: canvas._glow(pin,k*(3.+gain*3.),IVORY,gain*.72)
	if a.shape=="冲" and a.travel>0.:
		var start=canvas._screen(a.source)
		var end=canvas._screen(s.pos)
		_trail(start.lerp(end,.18),end,c,k,.85)
	elif not s.melee and phase>.74 and s.u.id!="N11" and a.shape!="链" and a.shape!="线":
		# The projectile is already in flight. Never draw a destination reticle.
		var u=(phase-.74)/.26
		var end=canvas._screen(a.point)
		if s.u.route in ARROWS or s.u.route=="EK":
			end=pin+Vector2(facing.x*.43,-1.)*k*33.
		var height=minf(52.,pin.distance_to(end)*.14)
		var head=pin.lerp(end,u)+Vector2.UP*sin(PI*u)*height
		var prior=maxf(0.,u-.19)
		var tail=pin.lerp(end,prior)+Vector2.UP*sin(PI*prior)*height
		_trail(tail,head,c,k,.86)

func _trail(a:Vector2,b:Vector2,c:Color,k:float,gain:float):
	if a.distance_squared_to(b)<1.: return
	var normal=a.direction_to(b).orthogonal()*3.4*k
	canvas._fill([a,b+normal,b-normal],Color(c,.54*gain))
	canvas.draw_line(a.lerp(b,.3),b,Color(IVORY,gain),1.45*k,true)
	canvas._glow(b,11.*k,c,gain)

const Discharge=preload("discharge.gd")

func _bolt(p:Vector2,q:Vector2,c:Color,k:float,age:float,seed:int,branches=false):
	if age<0. or age>.32: return
	Discharge.draw(canvas,p,q,c,k,age,seed,1.-smoothstep(.063,.30,age),branches)

func _breath(mouth:Vector2,aim:Vector2,d:Vector2,k:float,t:float,seed:int):
	if t>=1.: return
	var fade=1.-smoothstep(.49,1.,t)
	var reach=maxf(mouth.distance_to(aim),94.*k)
	var side=d.orthogonal()
	var scroll=smoothstep(0.,.21,t)
	var plume=mouth+d*reach*scroll
	canvas._glow(mouth,k*24.,FIRE,fade*.77)
	for i in 19:
		var turn=seed*.31+i*3.871
		var age=fposmod(i*.383+t*(1.44+.35*sin(turn)),1.)
		var v=lerpf(smoothstep(.43,1.,t)*.91,1.,age)
		var p=mouth.lerp(plume,v)+side*sin(turn*4.11)*v*reach*.21*scroll
		var rise=(6.+17.*absf(cos(turn)))*v*v
		p.y-=k*rise
		var hot=fade*(.43+.52*absf(sin(turn*2.33)))*smoothstep(.0,.13,age)
		var drift=(d+side*.31*cos(turn)+Vector2.UP*rise*.037).normalized()
		canvas._glow(p,k*(5.+6.*v),FIRE,hot*.48)
		canvas.draw_line(p,p-drift*k*(2.+4.2*absf(sin(turn))),Color(IVORY,hot),1.06*k,true)

func _bind(p:Vector2,c:Color,k:float,t:float,seed:int):
	if t>=1.: return
	var a=1.-smoothstep(.39,.96,t)
	var dark=Color("3d172e") if c.r>c.b else Color("203047")
	var radius=(10.-4.*t)*k
	var origin=p+Vector2.UP*5.*t*k
	for j in 2:
		var prev=Vector2.ZERO
		for i in 19:
			var v=i/18.
			var phase=v*TAU*(1.11+.07*sin(seed))+seed+t*6.+PI*j
			var front=.5+.5*sin(phase)
			var taper=sin(v*PI)
			var q=Vector2(cos(phase)*radius*(.62+.52*taper),k*(sin(phase)*3.3-v*23.+11.))
			var at=origin+q+Vector2.RIGHT*k*v*3.*sin(seed+t*5.)
			if i>0 and front>.14:
				var width=maxf(.82,taper*k*(1.1+2.1*front))
				var opacity=a*front
				canvas.draw_line(prev,at,Color(dark,opacity),width*1.43,true)
				canvas.draw_line(prev,at,Color(c,opacity),width*.76,true)
				if i%4==2: canvas._glow(at,k*5.4,c,opacity*.63)
			prev=at

func _burst(b,e,age:float):
	var caster=b.soldiers[e.leader]
	var route:String=caster.u.route
	var c:Color=Style.STYLES[route][3]
	var tier=Style.tier(caster.u)
	var k=_scale(e.source)*caster.u.active.visual
	var h=_height(caster,e.altitude)
	var source=_project(e.source,h)
	var aim=_project(e.point,.082)
	if not e.positions.is_empty() and e.shape in ["扇","圆"]:
		# Anchor a raised strike to the sampled height of the first flyer.
		var victim=b.soldiers[e.ids[0]]
		if victim.airborne: aim=_project(e.point,_height(victim,e.heights[0]))
	var facing=source.direction_to(_project(e.source+e.axis,h))
	var seed:int=e.tick+e.leader
	var chain=e.shape=="链"
	var flame=route=="N11"
	var count=e.positions.size()
	var duration=.72 if flame else (.52 if chain or route in CRYSTAL or route in DARK else .42)
	if not flame: duration+=.022*maxi(0,tier-1)
	if age>=duration+hit_delay(route,e.shape,maxi(0,count-1)): return
	var layer=_claim(aim if not caster.melee else source)
	var rich=layer<2
	var t=clampf(age/duration,0.,1.)
	strokes.begin(canvas,route,tier,k,seed,rich)
	var last=source
	if flame and layer<3:
		var mouth=_mouth(e.source,e.axis)
		var dir=mouth.direction_to(aim) if (aim-mouth).dot(facing)>=10. else (facing*35.+Vector2.DOWN*25.).normalized()
		_breath(mouth,aim,dir,k,t,seed)
	elif not flame and layer<3:
		# Follow the locked direction, not the final ID in the victims array.
		var start=_project(e.start,h if e.shape=="冲" else .012)
		var tip=aim
		if e.shape=="线":
			var extent=maxf(.09,(e.point-e.source).dot(e.axis))
			for pos in e.positions: extent=maxf(extent,(pos-e.source).dot(e.axis))
			var ground=route in ["O8","OK","E5"]
			tip=_project(e.source+e.axis*extent,.012 if ground else .10)
		if count and route in ["H6","H1"]:
			aim=_project(e.positions[0],_height(b.soldiers[e.ids[0]],e.heights[0]))
		strokes.lead(route,source,start,aim,tip,facing,t)
	for i in count:
		var s=b.soldiers[e.ids[i]]
		var p=_project(e.positions[i],_height(s,e.heights[i]))
		var delay=hit_delay(route,e.shape,i)
		var u=(age-delay)/duration
		if u<0.: break
		if u<1. and chain:
			var thickness=k*(1. if rich else .62)/(1.+.2*i)
			_bolt(last,p,c,thickness,age-delay,seed+i,rich and (tier>=4 or i==0))
		if layer<4 and i<(6 if rich else 2) and u<.93:
			strokes.hit(route,source,last,p,facing,u,i)
			if route in DARK: _bind(p,c,k,u,seed+i)
			if route=="N10": _bolt(p+Vector2.UP*41.*k,p,c,k,age-delay,seed+i,rich)
		last=p
	strokes.hud=null
