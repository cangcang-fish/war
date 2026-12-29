extends RefCounted

# Pure canvas presentation. Reproject the frozen contact samples whenever the
# overview follows the front. No target searches, gameplay RNG or hit tests.
const FIRE=Color("ff7228")
const MOON=Color("77f4dd")
const FROST=Color("79deff")
const STORM=Color("b392ff")
const BLOOD=Color("ef4269")
const GOLD=Color("ffbd51")
const IVORY=Color("fff1be")
const PALETTE={
	"H1":GOLD,"H2":GOLD,"H3":IVORY,"H4":FIRE,"H5":Color("99dc82"),"H6":GOLD,"H7":IVORY,"H8":FIRE,
	"O1":STORM,"O2":FIRE,"O3":FIRE,"O4":Color("ffb071"),"O5":BLOOD,"O6":GOLD,"O7":FIRE,"O8":FIRE,
	"E1":MOON,"E2":FROST,"E3":MOON,"E4":STORM,"E5":Color("95eb55"),"E6":STORM,"E7":MOON,"E8":Color("b2db54"),
	"U1":BLOOD,"U2":FROST,"U3":STORM,"U4":BLOOD,"U5":BLOOD,"U6":STORM,"U7":Color("beedbc"),"U8":STORM,
	"H9":IVORY,"HA":FIRE,"O9":FIRE,"OA":STORM,"E9":MOON,"EA":MOON,"U9":BLOOD,"UA":STORM,
	"N01":FIRE,"N02":FROST,"N03":Color("9ee34e"),"N04":BLOOD,"N05":FROST,"N06":FROST,
	"N07":GOLD,"N08":FIRE,"N09":GOLD,"N10":STORM,"N11":FIRE,"HK":GOLD,"OK":BLOOD,"EK":MOON,"UK":STORM}
const ARROWS=["H5","E1","E6","E9","N03","N06"]
const CRYSTAL=["U2","N05","N06"]
const BLAST=["H8","HA","N08","O7"]
const DARK=["U1","U4","U5","U6","U8","UK","UA","OK"]
var canvas
var spots={}

const JET=preload("skill_breath.gdshader")
var jets=[]

func setup(hud,noise):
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
	if enabled and b.waves:
		canvas=hud
		for i in range(b.waves.releases.size()-1,-1,-1):
			var e=b.waves.releases[i]
			var t=((b.tick-e.tick)*b.dt+extra)/.72
			if t>=1. or n==jets.size(): break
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
		if age>.78: break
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
	var c:Color=PALETTE.get(s.u.route,GOLD)
	var p=_project(s.pos,_height(s,s.altitude))
	var facing=p.direction_to(_project(s.pos+a.axis,_height(s,s.altitude)))
	var k=_scale(s.pos)*s.u.active.visual
	if _claim(p)>2: return
	var socket=canvas.field.models.socket(s,true)
	var pin=_project(Vector2(socket.x,socket.z),socket.y)
	if pin.distance_to(p)<5.*k or pin.distance_to(p)>100.*k: pin=p+facing*11.*k
	if s.u.id=="N11": pin=_mouth(s.pos,a.axis)
	var gain=smoothstep(.18,1.,phase)
	canvas._glow(pin,k*(9.+14.*gain),c,.35+.48*gain)
	for j in 3:
		var u=fposmod(phase*1.45+j*.333,1.)
		var v=Vector2.from_angle(j*2.1+s.id+u*.85)
		var at=pin+v*(1.-u)*k*21.
		canvas.draw_line(at,at+v*k*4.,Color(c,sin(PI*u)*gain),1.4*k,true)
	if phase>.62: canvas._star(pin,k*(2.+gain*3.),c,gain)
	if a.shape=="冲" and a.travel>0.:
		var start=canvas._screen(a.source)
		var end=canvas._screen(s.pos)
		_trail(start.lerp(end,.18),end,c,k,.85)
	elif not s.melee and phase>.74 and s.u.id!="N11" and a.shape!="链":
		# The projectile is already in flight. Never draw a destination reticle.
		var u=(phase-.74)/.26
		var end=canvas._screen(a.point)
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

func _sparks(p:Vector2,c:Color,k:float,u:float,seed:int,n:int):
	if u<0. or u>=1.: return
	var a=1.-smoothstep(.18,1.,u)
	var walk=1.-pow(1.-u,2.3)
	for j in n:
		var d=Vector2.from_angle(seed*1.75+j*2.4)
		var v=d*k*(10.+float((j*17+seed)%23))
		var fall=Vector2.DOWN*k*u*u*15.
		var at=p+v*walk+fall
		canvas.draw_line(at,at-v*(.06+.21*a),Color(c if j%3 else IVORY,a),k*(1.6 if j%3 else 1.),true)

# Two curved, tapered edges around a moving blade. This is the weapon
# follow-through, independent of the target cap and the targeting geometry.
func _blade(p:Vector2,d:Vector2,c:Color,k:float,t:float,wide:bool):
	if t>=1.: return
	var fade=1.-smoothstep(.28,.98,t)
	var normal=d.orthogonal()
	var prev=Vector2.ZERO
	var radius=(34. if wide else 25.)*k
	for j in 15:
		var v=j/14.
		var a=lerpf(-1.53,1.36,v)+t*.84
		var at=p+d*radius*(cos(a)*.82-.47)+normal*radius*sin(a)+Vector2.UP*radius*(.44-v*.72)
		if j>0:
			var w=sin((v-.034)*PI)*k*fade
			canvas.draw_line(prev,at,Color(c,.22*fade),maxf(1.,w*14.),true)
			canvas.draw_line(prev,at,Color(c,.92*fade),maxf(.6,w*5.8),true)
			canvas.draw_line(prev,at,Color(IVORY,fade),maxf(.6,w*1.65),true)
		prev=at

func _bolt(p:Vector2,q:Vector2,c:Color,k:float,age:float,seed:int):
	if age<0. or age>.32 or p.distance_squared_to(q)<1.: return
	var fade=1.-smoothstep(.09,.32,age)
	var jag=PackedVector2Array([p])
	var n=clampi(ceili(p.distance_to(q)/7.),5,41)
	var jitter=minf(k,p.distance_to(q)*.041)
	var side=p.direction_to(q).orthogonal()
	var phase=floorf(age*24.)*2.43+seed*9.12
	for j in range(1,n):
		var v=j/float(n)
		var at=p.lerp(q,v)+side*(sin(j*23.84+phase)*3.8+cos(j*j*7.1+phase)*4.+sin(v*PI+phase)*6.)*jitter
		jag.append(at)
		if j%6==2:
			var branch=at+side*cos(phase+j)*12.*k
			canvas._line([at,branch,branch+(q-p)*.06+side*3.],Color(c,.68*fade),1.1*k)
	jag.append(q)
	canvas._laser(jag,c,2.15*k,fade)
	canvas._glow(q,17.*k,c,fade)

func _breath(mouth:Vector2,aim:Vector2,d:Vector2,k:float,t:float,seed:int):
	if t>=1.: return
	var fade=1.-smoothstep(.49,1.,t)
	var reach=maxf(mouth.distance_to(aim),94.*k)
	var side=d.orthogonal()
	var scroll=smoothstep(0.,.21,t)
	var plume=mouth+d*reach*scroll
	canvas._glow(mouth,k*32.,FIRE,fade*.83)
	for i in 24:
		var v=lerpf(smoothstep(.43,1.,t)*.91,1.,fposmod(i*.383+t*1.7,1.))
		var p=mouth.lerp(plume,v)+side*sin(i*7.7)*v*reach*.32*scroll
		p.y-=k*27.*v*v
		canvas._glow(p,k*(10.+13.*v),FIRE,fade*.95)
		canvas.draw_line(p,p-d*k*6.,Color(IVORY,fade),1.5*k,true)

func _bind(p:Vector2,c:Color,k:float,t:float,seed:int):
	if t>=1.: return
	var a=1.-smoothstep(.47,1.,t)
	for j in 2:
		var path=PackedVector2Array()
		for i in 17:
			var v=i/16.
			var phase=v*TAU*1.45+seed+t*6.+PI*j
			var q=Vector2(cos(phase)*9.*(1.-t*.42),sin(phase)*3.-v*27.+13.-t*8.)
			path.append(p+q*k)
		canvas._line(path,Color("391628",a*.86),3.5*k)
		canvas._line(path,Color(c,a),1.65*k)
		canvas._glow(path[-1],7.*k,c,a)

func _burst(b,e,age:float):
	var caster=b.soldiers[e.leader]
	var route:String=caster.u.route
	var c:Color=PALETTE.get(route,GOLD)
	var tier=int(caster.u.tier)
	var k=_scale(e.source)*caster.u.active.visual
	var h=_height(caster,e.altitude)
	var source=_project(e.source,h)
	var aim=_project(e.point,.082)
	var facing=source.direction_to(_project(e.source+e.axis,h))
	var seed:int=e.tick+e.leader
	var layer=_claim(aim if not caster.melee else source)
	var rich=layer<2
	var chain=e.shape=="链"
	var flame=route=="N11"
	var count=e.positions.size()
	var duration=.72 if flame else (.52 if chain or route in CRYSTAL or route in DARK else .42)
	if not flame: duration+=.022*maxi(0,tier-1)
	if age>=duration+.06: return
	var t=clampf(age/duration,0.,1.)
	var a=1.-smoothstep(.15,.84,t)
	var last=source
	if flame and layer<3:
		var mouth=_mouth(e.source,e.axis)
		var dir=mouth.direction_to(aim) if (aim-mouth).dot(facing)>=10. else (facing*35.+Vector2.DOWN*25.).normalized()
		_breath(mouth,aim,dir,k,t,seed)
	elif rich:
		if e.shape=="冲":
			_trail(_project(e.start,h),source+facing*10.*k,c,k*1.55,a)
		if e.shape in ["环","扇"] and caster.melee:
			_blade(source.lerp(aim,.61),facing,c,k,t*1.10,route in ["O8","O2","O3","HK","E8"])
			if tier>=4 and t>.10:
				_blade(source.lerp(aim,.55)+Vector2.UP*3.*k,facing,c,k*.73,(t-.10)*1.23,false)
			if e.shape=="环": _blade(source-facing*6.*k,-facing,c,k,t*1.6,true)
		elif e.shape=="线":
			if route in ["O8","OK"]: _blade(source.lerp(aim,.62),facing,c,k,t*1.2,true)
			var tip=aim if count==0 else _project(e.positions[-1],.08)
			_trail(source.lerp(tip,t),tip+facing*8.*k,c,k*1.33,a)
			if tier>=4:
				for j in [-1.,1.]:
					var offset=facing.orthogonal()*j*5.*k
					_trail(source.lerp(tip,.28+.72*t)+offset,tip+offset,c,k*.64,a*.72)
		elif route in BLAST:
			canvas._glow(aim,46.*k,FIRE,.87*a)
			if count==0: _sparks(aim,FIRE,k,t,seed,7)
		elif chain and count==0:
			canvas._glow(source,16.*k,c,a)
		if count==0 and not caster.melee and not chain and route not in BLAST:
			_sparks(aim,c,k*.86,t,seed,5)
	for i in count:
		var s=b.soldiers[e.ids[i]]
		var p=_project(e.positions[i],_height(s,e.heights[i]))
		var delay=hit_delay(route,e.shape,i)
		var u=(age-delay)/duration
		if u<0.: break
		var opacity=1.-smoothstep(.08,.56,u)
		if chain:
			_bolt(last,p,c,k if rich else k*.65,age-delay,seed+i)
			if tier>=4 and rich: _bolt(last,p,c,k*.58,age-delay-.041,seed+i+5)
			last=p
		if layer<4 and i<(6 if rich else 2):
			if route in ARROWS and u<.42:
				var tail=p+Vector2(-facing.x*12.,-30.)*k
				_trail(tail.lerp(p,u*2.35),p,c,k,opacity)
			elif not caster.melee and e.shape=="扇" and not flame and u<.38:
				_trail(source.lerp(p,.6+u),p,c,k,opacity)
			if route in CRYSTAL and u<.9:
				var rise=smoothstep(0.,.16,u)*(1.-smoothstep(.4,.9,u))
				for j in [-1,0,1]:
					canvas._ice(p+Vector2(5.*j,4.)*k,k*(17.-absf(j)*6.)*rise,.38*j,c,rise)
			elif route in DARK: _bind(p,c,k,u,seed+i)
			elif route in ["E5","E8","H5"] and u<.85:
				canvas._bramble(p,k*.72*sin(PI*u),c,1.-smoothstep(.36,.85,u))
			elif route=="N10": _bolt(aim+Vector2.UP*35.*k,p,c,k,age,seed+i)
		# No impact, even a minor one, is fabricated outside the hit list.
		if opacity>.02:
			canvas._glow(p,(9. if rich else 6.)*k,c,opacity*.65)
