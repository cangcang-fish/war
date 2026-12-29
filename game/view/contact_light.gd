extends Node3D
# No per-frame light allocations. A flash is an envelope, independent of
# who is still alive or where the target has moved since the snapshot.
const Style=preload("strike_style.gd")
const SLOTS=5
const MAX_PULSES=96
const AMBER=Color("ffab38")
const SUN=Color("ffd069")
const ARC=Color("668eff")
const BLUE=Color("45dfff")
const FIRE=Color("ff6719")
enum {EDGE,FLAME,FLASH,ICE,METEOR}
var lamps=[]
var pulses=[]
var winners=[]
var weights=PackedFloat32Array()

func _ready():
	for i in SLOTS:
		var l=OmniLight3D.new()
		l.shadow_enabled=false
		l.omni_attenuation=1.52
		l.hide()
		add_child(l)
		lamps.append(l)
	weights.resize(SLOTS)
	winners.resize(SLOTS)

func clear():
	for l in lamps: l.hide()
	pulses.clear()

func meteor(point:Vector2,t:float):
	_queue(Vector3(point.x,.28,point.y),t,METEOR,8.31,1.68,.61,FIRE,Vector3.ZERO,true)

func touch(at:Vector3,dir:Vector2,t:float,kind:int,power:float,skill:bool,card:bool,route:String):
	var axis=Vector3(dir.x,0.,dir.y)
	var col=SUN
	var type=EDGE
	var time=.18
	var range_m=.57
	var energy=1.65
	match kind:
		Style.EMBER:
			if route=="M01": return
			type=FLAME
			col=FIRE
			time=.61 if route=="N11" else .4
			range_m=.91
			energy=4.35
		Style.VOLT:
			type=FLASH
			col=ARC
			time=.39 if route=="M03" else .237
			range_m=.81
			energy=3.5
		Style.FROST:
			type=ICE
			col=BLUE
			time=.29
			range_m=.64
			energy=1.65
		Style.LEAF,Style.SOUL,Style.BLOOD,Style.TIDE:
			if not skill and not card: return
			type=ICE
			time=.34
			range_m=.68
			energy=1.86
			match kind:
				Style.LEAF: col=Color("8acf34")
				Style.BLOOD:
					col=Color("ff1545")
					energy=2.94
				Style.SOUL: col=Color("27eac8")
				Style.TIDE: col=Color("4dadff")
		Style.AXE,Style.STONE:
			col=SUN if route=="H6" else AMBER
			energy=2.92
			range_m=.82
			time=.234
		Style.STEEL:
			if not skill and power<1.2: return
		_: return
	if route=="M07" or (skill and route in ["UA","UK","U6","E6"]):
		type=EDGE
		col=Color("b34cff")
		energy=2.62
		time=.24
	elif route=="M06":
		col=Color("ff812f")
		range_m=.67
	elif route=="M08":
		range_m=.61
		energy=3.95
		time=.27
	var scale=clampf(power,.8,1.5)
	if not (skill or card):
		energy*=.58
		range_m*=.76
		time*=.79
	if card and route=="M03":
		energy*=1.69
		range_m=1.33
	var p=at+Vector3.UP*.12-axis*.052
	var travel=axis*(.15 if type==EDGE else .035)
	_queue(p,t,type,energy*scale,range_m*sqrt(scale),time,col,travel,card or skill)

func _queue(p:Vector3,t:float,type:int,power:float,radius:float,duration:float,col:Color,drift:Vector3,priority:bool):
	# Merge a simultaneous cluster, preserving sequential chain contacts.
	for i in range(pulses.size()-1,-1,-1):
		var a=pulses[i]
		if a.type==type and absf(a.start-t)<.013 and a.at.distance_squared_to(p)<.133:
			if a.power>=power: return
			pulses.remove_at(i)
			break
	if pulses.size()>=MAX_PULSES:
		if not priority: return
		pulses.pop_front()
	pulses.append({at=p,start=t,type=type,power=power,radius=radius,duration=duration,col=col,drift=drift})

func _intensity(a,age:float)->float:
	var u=age/a.duration
	match a.type:
		METEOR:
			if age<0.: return .43*pow(clampf(1.+age/.166,0.,1.),3.)
			return (.29+.71*exp(-age*14.))*(1.-smoothstep(.13,1.,u))
		FLASH:
			var echo=.34*(1.-smoothstep(.0,.18,absf(u-.51)))
			if a.duration>.35: echo+=.69*(1.-smoothstep(.0,.18,absf(u-.855)))
			return .94*exp(-u*8.)+echo+.065*(1.-u)
		FLAME:
			return (1.-smoothstep(.0,1.,u))*(.72+.28*exp(-age*16.)+.105*sin(age*52.+a.at.x*18.))
		ICE: return (.55+.45*smoothstep(.0,.29,u))*(1.-smoothstep(.28,1.,u))
		_: return (1.-smoothstep(.045,1.,u))*(.55+.45*exp(-u*9.))

func present(seconds:float):
	weights.fill(0.)
	for idx in range(pulses.size()-1,-1,-1):
		var a=pulses[idx]
		var age=seconds-a.start
		if age>=a.duration:
			pulses.remove_at(idx)
			continue
		if age<0. and a.type!=METEOR: continue
		var value=a.power*_intensity(a,age)
		if value<.055: continue
		var index=0
		for j in SLOTS:
			if weights[j]>0. and winners[j].at.distance_squared_to(a.at)<.224:
				index=j
				break
			if weights[j]<weights[index]: index=j
		if value>weights[index]:
			weights[index]=value
			winners[index]=a
	for i in SLOTS:
		var l=lamps[i]
		if weights[i]<=0.:
			l.hide()
			continue
		var a=winners[i]
		var age=seconds-a.start
		l.position=a.at+a.drift*smoothstep(.0,.128,age)
		l.omni_range=a.radius
		l.light_color=a.col
		if a.type==METEOR:
			var flight=clampf(1.+age/.168,0.,1.)
			l.position+=Vector3(1.31,1.89,0.)*(1.-flight*flight)
			l.light_color=Color("ffca70").lerp(Color("ff4912"),smoothstep(-.01,.21,age))
		elif a.type==FLASH:
			l.light_color=Color("76afff").lerp(a.col,smoothstep(.01,.09,age))
		# Limit overlap at the edge of neighbouring light pools.
		var overlap=0.
		for j in SLOTS:
			if j==i or weights[j]<.055: continue
			var other=winners[j]
			var extent=(a.radius+other.radius)*.76
			overlap+=.47*(1.-smoothstep(.28,extent,a.at.distance_to(other.at)))
		l.light_energy=weights[i]/(1.+overlap)
		l.show()
