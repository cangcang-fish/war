extends Node2D
# Normal alpha for braids and electric filaments. The other attacks keep
# their existing additive canvas. All positions below are presentation only.
const JADE=Color("2ff6c7")
const ICE=Color("a7dbff")
const STORM=Color("8172ff")
const FIRE=Color("ff7225")
const HONEY=Color("ffcc65")
const LIGHTS=3
var host
var field
var sim
var flights={}
var charges=[]
var contacts=[]
var lights=[]
var cells={}
var budget=0
var k=1.

func bind(fx):
	host=fx
	field=fx.field
	for i in LIGHTS:
		var lamp=OmniLight3D.new()
		lamp.shadow_enabled=false
		lamp.omni_range=.34
		lamp.hide()
		field.models.add_child(lamp)
		lights.append(lamp)

func reset():
	flights.clear()
	charges.clear()
	contacts.clear()
	sim=null
	if field: field.models.clear_charge()
	for l in lights: l.hide()
	queue_redraw()

func _lamp(at,color,power):
	if budget>=LIGHTS or power<.1: return
	for i in budget:
		if lights[i].position.distance_squared_to(at)<.12: return
	var lamp=lights[budget]
	lamp.position=at+Vector3.UP*.07
	lamp.light_color=color
	lamp.light_energy=power
	lamp.show()
	budget+=1

func _source(s,base):
	var p=field.models.socket(s,true)
	return p+field.world(base-field.models.displayed(s),0)

func sync(board):
	sim=board
	budget=0
	field.models.clear_charge()
	charges.clear()
	contacts.clear()
	# Resolve contacts before expiring missiles. Attack interval exceeds flight
	# time for these rigs. Never retain a reference to a pooled simulation Shot.
	for i in range(host.events.size()-1,-1,-1):
		var e=host.events[i]
		var age=(sim.tick-e.tick)*sim.dt
		if age>.4: break
		var actor=sim.soldiers[e.actor]
		var code=actor.u.id
		if e.route=="E1" or not field.models.ELEMENTS.has(code): continue
		contacts.append(e)
		if not e.has("weapon"):
			e.weapon=code
			if code!="O84" and code!="H11":
				var shot=flights.get(e.actor)
				e.source=shot.start if shot and shot.target==e.target and shot.due==e.tick else _source(actor,e.origin)
				var victim=sim.soldiers[e.target]
				if not victim.airborne and victim.hp>0 and field.models.used.has(victim.id):
					e.at=field.models.socket(victim)+field.world(e.point-field.models.displayed(victim),0.)
		if code=="H11":
			if age<.11: _lamp(e.at,HONEY,.85*(1.-age/.11))
			continue
		if age<.21:
			var power=2.55*(1.-age/.21)
			_lamp(e.get("ground",e.at),field.models.ELEMENTS[code],power)
	for id in flights.keys():
		var shot=flights[id]
		if shot.due<=sim.tick: flights.erase(id)
		elif shot.code=="H84" and sim.tick-shot.tick<2:
			_lamp(shot.start,FIRE,2.4 if sim.tick==shot.tick else 1.16)
	for entry in field.models.windups:
		var m=entry.player
		if m.current_animation!="Attack": continue
		var left=entry.meta.hit-m.current_animation_position
		if left<0. or left>.4: continue
		var level=1.-left/.4
		field.models.charge_weapon(entry,level)
		if not entry.has("release_pin") or entry.release_pin[0]<0: continue
		var p=field.models.pin_position(entry,"release_pin",Vector3.ZERO)
		charges.append({item=entry,point=p,amount=level,code=entry.code})
		var strength=.37 if entry.has("arrow") else (.49 if entry.code=="H11" else 1.38)
		_lamp(p,field.models.ELEMENTS[entry.code],level*strength)
	for i in range(budget,lights.size()): lights[i].hide()
	queue_redraw()

func track(shot,s):
	if not flights.has(s.id) or flights[s.id].tick!=shot.fired:
		var source=field.models.launch(s,shot.start) if s.u.id in ["U25","H84"] else [_source(s,shot.start),Vector3.ZERO]
		flights[s.id]={start=source[0],axis=source[1],target=shot.b,tick=shot.fired,due=shot.due,code=s.u.id}

func _glow(p,r,c,a):
	draw_texture_rect(host.halo,Rect2(p-Vector2.ONE*r,Vector2.ONE*r*2.),false,Color(c,clampf(a,0.,1.)))

func _gain(p,kind):
	var cell=Vector3i(floori(p.x/104.),floori(p.y/78.),kind)
	var n=cells.get(cell,0)
	cells[cell]=n+1
	if n==0: return 1.
	return .39 if n==1 and not host.busy else 0.

func _bolt(p,q,seed_id,alpha,strong):
	var delta=q-p
	if delta.length_squared()<2.: return
	var length=delta.length()
	var steps=clampi(ceili(length/7.),4,44)
	var n=delta.normalized().orthogonal()
	var pts=PackedVector2Array([p])
	for i in range(1,steps):
		var f=float(i)/steps
		var turn=sin(seed_id*1.9+i*5.61)
		var h=(sin(f*11.+seed_id)*.55+turn*.52+.29*cos(i*16.2))*minf(18.*k,length*.12)
		var b=p+delta*f+n*h*sin(f*PI)
		pts.append(b)
		if strong and not host.busy and i%8==3:
			var fork=n*(1. if i%16==3 else -1.)*minf(length*.22,25.*k)
			var along=delta.normalized()*minf(22.*k,length*.19)
			var c=b+along*.4+fork*.52
			var tip=b+along+fork*(1.+.23*turn)
			draw_polyline([b,c,c-fork*.15+along*.26,tip],Color(ICE,.86*alpha),1.14*k,true)
			draw_line(c,c+fork*.55-along*.08,Color(ICE,.68*alpha),.9*k,true)
	pts.append(q)
	draw_polyline(pts,Color(STORM,.23*alpha),6.*k,true)
	draw_polyline(pts,Color(STORM,.87*alpha),2.75*k,true)
	draw_polyline(pts,Color("daefff",alpha),maxf(1.,1.12*k),true)

func _threads(p,q,phase,amount,alpha,seed_id):
	if amount<=.01 or p.distance_squared_to(q)<2.: return
	var n=p.direction_to(q).orthogonal()
	var radius=minf(16.*k,p.distance_to(q)*.14)
	for j in (1 if host.busy or alpha<.45 else 2):
		var pts=PackedVector2Array()
		var steps=clampi(ceili(p.distance_to(q)/9.),12,48)
		for h in steps+1:
			var f=float(h)/steps*amount
			var wave=sin(f*(7.6+1.3*j)-phase*12.+j*3.2+seed_id*2.4)+.24*sin(f*18.+phase*5.)
			pts.append(p.lerp(q,f)+n*wave*radius*sin(PI*f))
		draw_polyline(pts,Color("05192b",alpha*.73),4.*k,true)
		draw_polyline(pts,Color(JADE,alpha*.91),1.5*k,true)
		var q1=pts[roundi(steps*(1.-smoothstep(.02,.39,phase)))]
		_glow(q1,8.*k,JADE,alpha)
		draw_circle(q1,1.62*k,Color("c4ffed",alpha))

func _coil(e,center,age,a):
	var rise=smoothstep(.0,.15,age)
	if rise<=0.: return
	var width=lerpf(.106,.053,smoothstep(.13,.39,age))
	var last
	for j in 33:
		var f=j/32.*rise
		var angle=f*11.9+age*12.+e.actor
		var pt=host._px(center+Vector3(cos(angle)*width,(f-.5)*.208,sin(angle)*width))
		if j>0 and (sin(angle)>0. or absf(cos(angle))>.68):
			draw_line(last,pt,Color("062c34",.8*a),3.9*k,true)
			draw_line(last,pt,Color(JADE,a),1.36*k,true)
		last=pt
	_glow(last,7.*k,JADE,a)

func _crystal(p,d,r,a):
	var n=d.orthogonal()
	var tip=p+d*r
	var tail=p-d*r*.54
	draw_primitive([tip,p+n*r*.34,tail,p-n*r*.34],[Color("70d6ff",a),Color("258ae7",a),Color("081e74",a),Color("d2feff",a)],[])
	draw_line(tip,p-n*r*.34,Color("cdf8ff",a),1.1*k,true)
	draw_line(tip,tail,Color("82e6ff",a*.87),k,true)

func _ice_hit(p,t,seed_id,a,split):
	var f=clampf(t/.34,0.,1.)
	var rise=smoothstep(.0,.21,f)*(1.-smoothstep(.52,1.,f))
	_glow(p,23.*k,Color("55bbff"),a*(1.-f))
	if rise<.02: return
	for j in (3 if split and not host.busy else 2):
		var d=Vector2.UP.rotated((j-.72)*.8+sin(seed_id)*.29)
		_crystal(p+d*(4.+f*12.)*k,d,(6.+j*3.)*k*rise,a)
	for i in (3 if host.busy else 7):
		var d=Vector2.from_angle(i*2.4+seed_id)
		var x=p+d*k*sqrt(f)*(10.+i*3.)
		draw_line(x,x+d*3.*k,Color(ICE,a*rise),k,true)

func _smoke(p,axis,f,a):
	for i in (3 if host.busy else 6):
		var side=sin(i*8.33)
		var q=p+(axis*(9.+i*4.)+axis.orthogonal()*side*14.+Vector2.UP*f*24.)*k*sqrt(f)
		_glow(q,k*(9.+f*19.),Color("82776d" if i%2 else "493b3c"),a*.58*(1.-f))

func _muzzle(p,d,t,a):
	if t>=.25: return
	var flash=a*(1.-smoothstep(.018,.116,t))
	_smoke(p,d,t/.25,a)
	if flash<=.01: return
	_glow(p+d*9.*k,34.*k,FIRE,flash)
	# Offset lobes and the powder sparks along the bore, never screen X.
	var normal=d.orthogonal()
	for j in (5 if host.busy else 10):
		var f=j/10.
		var x=p+k*(d*(7.+24.*f)+normal*sin(j*7.39+t*68.)*(3.+6.*f))
		_glow(x,(15.-7.*f)*k,HONEY if j%3 else FIRE,flash*(1.-.46*f))
		var v=d.rotated(.48*sin(7.81*j))
		var y=p+v*(14.+t*235.+j*2.4)*k
		draw_line(y-v*k*3.,y,Color(HONEY,flash*.87),1.2*k,true)
	for i in 3:
		var v=d.rotated((i-1)*.34)
		var n=v.orthogonal()*k*3.9
		var q=p+v*(33.-absf(i-1.)*12.+sin(t*74.+i)*7.)*k
		draw_primitive([p,p.lerp(q,.38)+n,q,p.lerp(q,.25)-n],
			[Color("ffe3a7",flash),Color(HONEY,flash*.61),Color(FIRE,0.),Color(HONEY,flash*.6)],[])

func _round(shot,goal,f,a):
	var start=shot.start
	var control=start.lerp(goal,.36)+Vector3.UP*.58+shot.axis*.26
	var p=start.lerp(control,f).lerp(control.lerp(goal,f),f)
	var x=host._px(p)
	var dir=host._px(start.lerp(control,f)).direction_to(host._px(control.lerp(goal,f)))
	_glow(x,12.*k,FIRE,a*.74)
	var normal=dir.orthogonal()*2.6*k
	draw_primitive([x-dir*22.*k,x+normal,x-normal],[Color(FIRE,0.),Color(FIRE,.65*a),Color(HONEY,.83*a)],[])
	draw_circle(x,4.6*k,Color("321d20",a),true,-1,true)
	draw_arc(x,4.1*k,dir.angle()-1.04,dir.angle()+1.04,10,Color(FIRE,a*.86),k,true)
	draw_circle(x+(dir-dir.orthogonal())*1.4*k,k*1.1,Color("d39566",a),true,-1,true)

func _impact_round(e,p,t,a):
	var f=clampf(t/.4,0.,1.)
	_smoke(p,Vector2.UP,f,a)
	_glow(p,42.*k,FIRE,a*(1.-f))
	_glow(p,16.*k,HONEY,a*(1.-smoothstep(.04,.32,f)))
	for q in e.extra_at: _glow(host._px(q),14.*k,FIRE,a*(1.-f))
	for j in (7 if host.busy else 15):
		var d=Vector2.from_angle(j*2.4+e.actor)
		var x=p+d*(12.+j%7*5.)*k*sqrt(f)+Vector2.DOWN*(37.*f*f-33.*f)*k
		if j%3==0: draw_circle(x,2.5*k*(1.-f),Color("503536",a))
		else: draw_line(x,x-d*k*6.,Color(HONEY if j%2 else FIRE,a*(1.-f)),1.4*k,true)

func _sword_hit(e,age,p,a):
	var t=age/.12
	if t>=1.: return
	var power=(1.-t)*a
	_glow(p,10.*k,HONEY,.83*power)
	var incoming=host._px(field.world(e.origin,.12)).direction_to(p)
	if incoming.is_zero_approx(): incoming=Vector2.RIGHT
	for j in (3 if host.busy else 5):
		var d=incoming.rotated((j-2.)*.78+.28*sin(e.actor+j*11.))
		var end=p+k*(d*(2.+sqrt(t)*(7.+4.*sin(j*4.2+e.target)))+Vector2.DOWN*(t*t*9.-t*12.))
		draw_line(end-d*k*(1.7+2.*power),end,Color(HONEY if j%2 else Color("fff1c6"),power),1.15*k,true)

func _hit(e,age,p,a):
	if e.weapon=="H11":
		_sword_hit(e,age,p,a)
		return
	if e.weapon=="H84":
		_impact_round(e,p,age,a)
		return
	if e.weapon=="U25":
		_ice_hit(p,age,e.actor,a,not e.extra_at.is_empty())
		for q in e.extra_at:
			var end=host._px(q)
			draw_line(p,end,Color(ICE,a*(1.-smoothstep(.0,.16,age))),1.6*k,true)
			_ice_hit(end,age,e.target,a*.74,false)
		return
	if e.weapon=="O15":
		var pulse=maxf(1.-age/.14,.8*(1.-absf(age-.159)/.059))
		if pulse<=0.: return
		var seed_id=e.actor+(17 if age>.123 else 1)
		_bolt(host._px(e.source),p,seed_id,pulse*a,true)
		for end in e.extra_at:
			var q=host._px(end)
			_bolt(p,q,seed_id+3,pulse*a*.8,false)
			_glow(q,13.*k,STORM,a*pulse)
		_glow(p,23.*k,ICE,pulse*a)
	elif e.weapon=="U84":
		var victim=sim.soldiers[e.target]
		var center=field.models.socket(victim) if victim.hp>0 and field.models.used.has(victim.id) else e.at
		var caster=sim.soldiers[e.actor]
		var lamp=field.models.socket(caster,true) if caster.hp>0 and field.models.used.has(caster.id) else e.source
		_threads(host._px(lamp),host._px(center),age,1.,a*(1.-smoothstep(.20,.39,age)),e.actor)
		_coil(e,center,age,a)
		return
	elif e.has("ground"):
		_glow(host._px(e.ground),23.*k,FIRE,a*.68)
	var color=HONEY if e.weapon=="O84" else ICE
	var f=age/.24
	if f>=1.: return
	for j in (5 if host.busy else 10):
		var dir=Vector2.from_angle(j*2.4+e.actor)
		var v=dir*(9+j%5*4)*k
		var tip=p+v*sqrt(f)+Vector2.DOWN*(f*f*13.-f*11.)*k
		draw_line(tip,tip-v*.26,Color(color,a*(1.-f)),1.25*k,true)
	_glow(p,13*k,color,a*(1.-f))

func _draw():
	if not sim or not field.show_effects or not host.visible: return
	cells.clear()
	k=clampf(9./field.lens.distance,.86,2.)
	var tick=sim.tick+host.fraction
	for e in charges:
		var p=host._px(field.models.pin_position(e.item,"release_pin",e.point))
		var a=_gain(p,0)*e.amount
		if a<.06: continue
		var c=field.models.ELEMENTS[e.code]
		if e.item.has("arrow"):
			# A short reflection at the arrow rest, with no added projectile.
			if not e.item.arrow.visible: continue
			var rest=host._px(field.models.pin_position(e.item,"rest_pin",e.point))
			var edge=p.direction_to(rest).orthogonal()*k
			_glow(rest,8.*k,c,.49*a)
			if not host.busy and e.code!="E11":
				var span=edge*(1.5+2.4*a)
				draw_line(rest-span,rest+span,Color(c,.72*a),1.,true)
				if e.code=="E14" or e.code=="E15":
					var beam=span.orthogonal()*.58
					draw_line(rest-beam,rest+beam,Color(c,.64*a),1.,true)
			continue
		if e.code=="H11":
			if a>.58:
				var root=host._px(field.models.pin_position(e.item,"blade_base_pin",e.point))
				draw_line(root.lerp(p,.47),p,Color("fff1ca",.65*a),1.05*k,true)
			continue
		_glow(p,14.*k,c,.8*a)
		if e.code=="U25":
			for j in 3:
				var d=Vector2.from_angle(j*TAU/3.+tick*.22)
				_crystal(p+d*11.*k,d,k*3.7,a)
			continue
		if e.code=="H84":
			draw_circle(p,2.*k,Color(HONEY,a))
			continue
		if e.code=="O15":
			var d=Vector2.from_angle(tick*.4)*11.*k
			_bolt(p-d,p+d,sim.tick,a*.75,false)
		else: draw_circle(p,k*1.8,Color(HONEY if e.code=="O84" else JADE,a))
	for id in flights:
		var shot=flights[id]
		var f=clampf((tick-shot.tick)/(shot.due-shot.tick),0.,1.)
		var p=host._px(shot.start)
		var goal=field.models.socket(sim.soldiers[shot.target])
		var q=host._px(goal)
		if shot.code=="H84":
			var d=p.direction_to(host._px(shot.start+shot.axis*.15))
			_muzzle(p,d,(tick-shot.tick)*sim.dt,_gain(p,3))
		var front=p.lerp(q,f)
		var a=_gain(front,1)
		if a<=0.: continue
		if shot.code=="H84":
			_round(shot,goal,f,a)
		elif shot.code=="U25":
			var d=p.direction_to(q)
			var turn=host._px(shot.start+shot.axis*.23)-p
			var offset=turn*4.*f*(1.-f)
			front+=offset
			draw_line(front-d*k*19.,front,Color(ICE,.42*a),2.4*k,true)
			_glow(front,15.*k,ICE,.72*a)
			_crystal(front,d,10.*k,a)
		elif shot.code=="O15":
			_bolt(p,front,id+floori(tick*.5),a*.86,false)
			_glow(front,9.*k,ICE,a)
		else: _threads(p,q,(tick-shot.due)*sim.dt,f,a,id)
	for e in contacts:
		var age=(tick-e.tick)*sim.dt
		if age>.4: break
		var p=host._px(e.at)
		var amount=_gain(p,2)
		if amount>0.: _hit(e,age,p,amount*(1.-smoothstep(.22,.4,age)))
