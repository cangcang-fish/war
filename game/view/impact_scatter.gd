extends Node3D

# Read-only consumer of the same contact snapshots as the weapon/skill layers.
# Three circular buffers, no nodes or tweens per hit. One draw per material.
const ScatterShader=preload("impact_scatter.gdshader")
const Skills=preload("skill_bursts.gd")
const Elements=preload("element_fx.gd")
const Style=preload("strike_style.gd")
const Contact=preload("contact_glint.gdshader")
const SURFACES=[
	[Color("ffb841"),Color("bc8961"),10,4,1.38],
	[Color("ff9228"),Color("b47643"),24,8,1.89],
	[Color("ce9344"),Color("cc914e"),2,4,1.06],
	[Color("ff5c16"),Color("b33a13"),15,7,1.79],
	[Color("72dcff"),Color("70c8f5"),7,10,1.48],
	[Color("aa9aff"),Color("869beb"),13,3,2.08],
	[Color("ee3151"),Color("961637"),6,6,1.34],
	[Color("83d949"),Color("679f38"),5,5,1.26],
	[Color("42ebca"),Color("3ba9af"),8,4,1.46],
	[Color("ffad51"),Color("976249"),7,9,1.72],
	[Color("fbd9a2"),Color("c4a789"),5,7,1.53],
	[Color("79e8ff"),Color("3fbbf9"),6,8,1.55]]
const CARDS={"M01":Style.EMBER,"M02":Style.FROST,"M03":Style.VOLT,"M04":Style.VOLT,"M05":Style.LEAF,
	"M06":Style.EMBER,"M07":Style.VOLT,"M08":Style.EMBER,"M09":Style.BLOOD,"M10":Style.SOUL}
const Volley=preload("missile_volley.gd")
var quills=[]
var feathers=Volley.Batch.new("quill",Style.STYLES["N06"][3])
var ribbons=preload("strike_ribbons.gd").new()
var illumination=preload("contact_light.gd").new()
var weave=preload("spell_weave.gd").new()
var soldiers=[]
var ice=preload("ice_facets.gd").new()
var batches=[]
var spots={}
var impulses={}
var models
var field

class Batch:
	var mesh=MultiMesh.new()
	var surface=ShaderMaterial.new()
	var cursor=0
	var used=0
	var end_time=-1.
	func emit(contact:Transform3D,t:float,v:Vector3,tint:Color):
		mesh.set_instance_transform(cursor,contact)
		mesh.set_instance_custom_data(cursor,Color(t,v.x,v.y,v.z))
		mesh.set_instance_color(cursor,tint)
		used=mini(used+1,mesh.instance_count)
		cursor=(cursor+1)%mesh.instance_count
		end_time=maxf(end_time,t+.78)
	func reset():
		cursor=0
		used=0
		end_time=-1.
		mesh.visible_instance_count=0

func setup(view):
	field=view
	models=view.models
	ribbons.field=view
	add_child(ribbons)
	add_child(feathers)
	add_child(illumination)
	add_child(ice)
	add_child(weave)
	weave.setup(view)
	for index in 3:
		var solid=index==1
		var batch=Batch.new()
		batches.append(batch)
		batch.surface.shader=Contact if index==2 else ScatterShader
		if index!=2: batch.surface.set_shader_parameter("solid",solid)
		else: batch.surface.render_priority=1
		var mm=batch.mesh
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		mm.use_custom_data=true
		mm.mesh=_flake() if solid else QuadMesh.new()
		mm.instance_count=[1536,768,512][index]
		batch.reset()
		var node=MultiMeshInstance3D.new()
		node.multimesh=mm
		node.material_override=batch.surface
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin=2.
		add_child(node)

func _flake():
	var tool=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var belt=[Vector3(.012,0,0),Vector3(-.003,.004,.007),Vector3(-.009,0,0),Vector3(0,0,-.006)]
	for tip in [Vector3(.007,.034,.004),Vector3(-.004,-.017,0)]:
		for i in 4:
			tool.add_vertex(tip)
			tool.add_vertex(belt[i])
			tool.add_vertex(belt[(i+1)%4])
	tool.generate_normals()
	return tool.commit()

func clear():
	ribbons.clear()
	quills.clear()
	feathers.multimesh.visible_instance_count=0
	illumination.clear()
	ice.clear()
	weave.clear()
	soldiers=[]
	impulses.clear()
	if models: models.return_to_pose()
	for batch in batches: batch.reset()
	spots.clear()

func _recoil(victim,axis:Vector2,t:float,force:float):
	if victim.hp<=0 or victim.airborne or axis.length_squared()<.0001: return
	var id=victim.id
	var old=impulses.get(id)
	# Several simultaneous blows should read as one reaction, never stack.
	if old and absf(t-old.start)<.085 and old.force>=force: return
	var tilt=Vector3(axis.y,0.,-axis.x).normalized()
	var size=maxf(1.,victim.u.get("stature",1.))
	impulses[id]={start=t,axis=tilt,force=force,angle=minf(.164,force*.087/size)}

# Frost Volley lands on the recorded enemies only. The initial feather
# seats at impact, later feathers converge with the same delay as their ice.
func _frost_volley(seconds:float):
	if quills.is_empty(): return
	feathers.demand=quills.size()
	feathers.begin()
	for i in range(quills.size()-1,-1,-1):
		var q=quills[i]
		var age=seconds-q.time
		if age>=.205:
			quills.remove_at(i)
			continue
		var lift=clampf(-age/.08,0.,1.)
		var scale=q.size*(1.-smoothstep(.035,.205,age))*(1.-smoothstep(.52,1.,lift))
		if scale<.02: continue
		var at=q.at-q.axes.x*(.49*lift*lift)
		feathers.multimesh.set_instance_transform(feathers.count,Transform3D(q.axes.scaled(Vector3.ONE*scale),at))
		feathers.count+=1
	feathers.multimesh.visible_instance_count=feathers.count

func present(seconds:float,distance:float):
	_frost_volley(seconds)
	illumination.present(seconds)
	ice.present(seconds)
	weave.present(seconds,soldiers)
	if not impulses.is_empty():
		models.return_to_pose()
		for id in impulses.keys():
			var hit=impulses[id]
			var age=seconds-hit.start
			if age>=.228:
				impulses.erase(id)
				continue
			if age<0.: continue
			var bend=smoothstep(0.,.045,age)*(1.-smoothstep(.05,.166,age))
			var recover=.16*sin(PI*clampf((age-.145)/.083,0.,1.))
			models.absorb(id,hit.axis,hit.angle*(bend-recover))
	for batch in batches:
		if batch.end_time<0.: continue
		if seconds>=batch.end_time:
			batch.reset()
			continue
		batch.surface.set_shader_parameter("seconds",seconds)
		batch.surface.set_shader_parameter("pixel_scale",clampf(distance/7.8,.78,1.65))

# Project only at emission, for local budgeting. Movement stays in world space.
func _spray(at:Vector3,axis:Vector2,t:float,seed_id:int,kind:int,strength:float,density:float,route:String,air:bool,skill=false,card=false,primary=true):
	var p=field.camera.unproject_position(at)*field.image.size/Vector2(field.stage.size)
	var cell=Vector2i(floori(p.x/91.),floori(p.y/68.))
	var load_count:int=spots.get(cell,0)
	spots[cell]=load_count+1
	var profile=SURFACES[kind]
	var heavy=strength>=1.2 or kind==Style.AXE or skill
	var focus=primary and load_count==0
	var amount=density*strength*(1. if primary else .59)/(1.+load_count*(.71 if heavy else 1.15))
	var heading=axis.angle() if axis.length_squared()>.0001 else seed_id*2.4
	var salt=seed_id*1.317+t*31.7
	var dir=Vector3(cos(heading),0.,sin(heading))
	if load_count<3 and (primary or load_count==0):
		illumination.touch(at,axis,t,kind,strength,skill,card,route,primary)
	if kind==Style.FROST and (load_count<3 or card):
		ice.emit(at,t,salt,strength,skill or card,route=="M02",air)
	# A single short white accent belongs to the primary heavy strike.
	# Secondary contacts keep their own smaller material-coloured flecks.
	var accent=focus and heavy and not card
	var diameter=(.054 if accent else .031)*strength
	var time=.128 if accent else .081
	var glow=(1. if primary else .68)/(1.+load_count*.55)
	if kind==Style.WOOD:
		diameter*=.69
		glow*=.7
	var core=Transform3D(Basis.from_scale(Vector3(diameter,time,2. if accent else 1.)),at)
	batches[2].emit(core,t,dir,Color(profile[0],glow))
	# Keep pinpoints for all hits, drop secondary fragments first.
	if load_count>=(6 if heavy else 4): return
	var gravity=.42 if kind==Style.EMBER else (1.24 if kind in [Style.WOOD,Style.STONE,Style.BLOOD] else 1.)
	var lifetime=.63 if kind in [Style.WOOD,Style.VOLT] else (1.34 if kind==Style.EMBER else 1.)
	var streak=1.45 if kind in [Style.AXE,Style.VOLT] else (.52 if kind in [Style.WOOD,Style.BLOOD,Style.TIDE] else 1.)
	var aspect=1.0
	match kind:
		Style.WOOD: aspect=1.96
		Style.BONE: aspect=1.48
		Style.FROST: aspect=1.31
		Style.STONE: aspect=.54
		Style.TIDE,Style.BLOOD: aspect=.66
	if route=="N06" and not skill:
		# Narrow frost splinters carry the quill's direction through contact.
		aspect=2.22
		streak=.73
	var value=sqrt(strength)
	for pool in 2:
		# The mesh is transformed in the shader. The three positive diagonal
		# entries carry gravity, lifetime and a streak/fragment aspect ratio.
		var props=Vector3(gravity,lifetime,streak) if pool==0 else Vector3(gravity,1.,aspect)
		var contact=Transform3D(Basis.from_scale(props),at)
		var count=maxi(1,roundi(profile[pool+2]*amount))
		var tone:Color=profile[pool]
		for i in count:
			var j=i+pool*19
			var r=_noise(salt+j*7.39)
			var u=_noise(salt+j*3.67+.421)
			# Fast cutting sheet, reflected jet, then a low shower of chips.
			var reflected=j%4==1
			var skim=j%5==3
			var aperture=.89 if kind in [Style.WOOD,Style.BONE,Style.VOLT] else (2.72 if kind in [Style.STONE,Style.EMBER,Style.TIDE] else 1.72)
			if route=="N06" and not skill: aperture=1.04
			var angle=heading+(u-.5)*aperture
			if reflected: angle+=PI+.45*sin(salt)
			if skim: angle+=.57 if r>.5 else -.57
			var speed=profile[4]*(.44+.79*r)*value
			if pool==1: speed*=.71
			var up=_noise(salt+j*11.21+2.)*1.48-.18
			if kind==Style.EMBER: up+=.46
			if kind in [Style.WOOD,Style.STONE]: up*=.72
			if reflected: up+=.34
			if skim: up=-.18-.45*u
			var v=Vector3(cos(angle)*speed,up*value,sin(angle)*speed)
			var size=clampf((.52+.46*u)*value,.28,1.)
			if pool==0 and kind in [Style.WOOD,Style.BLOOD]: size*=.65
			if pool==1 and kind in [Style.FROST,Style.STONE]: size=minf(1.,size*1.28)
			var hot=Color("ffdf79") if kind in [Style.STEEL,Style.AXE,Style.EMBER,Style.STONE] else Color("c9f8ff")
			var tint=tone.lerp(hot,.43*r if pool==0 else .11*r)
			if pool==1 and j%3==0: tint=tone.darkened(.48)
			var lag=.011*u if pool==0 else .018+.023*u
			if heavy and j%3==2: lag+=.032+.027*r
			if kind==Style.FROST and (skill or card) and pool==1 and i%3!=0:
				lag+=.112+.109*r
				v.y+=.45
			if route=="M06" or (skill and route=="HA"):
				if pool==1:
					# Cold armour plates interspersed with molten edges.
					tint=Color("423947").lerp(Color("9b9fab"),r) if i%3 else Color("ff833c")
					v.y+=.56
					lag+=.084*u
				elif i%2: tint=Color("ffdd8f")
			elif route=="M07":
				tint=Color("d98bff") if pool==0 else Color("8431be")
				v.y+=.52
				v.x*=.49
				v.z*=.49
			elif kind==Style.SOUL and pool==0:
				v.y=1.+r
				v.x*=.55
				v.z*=.55
			if route in ["H6","O2","O8","H1","HK"] and heavy and pool==0 and i%4==0:
				# A few incandescent fines rise while the heavier chips fall.
				v=v*.24+Vector3.UP*(.64+.64*r)
				lag+=.035+.065*u
				tint=Color("ffe796")
			batches[pool].emit(contact,t+lag,v,Color(tint,size))

# The ejecta are born once at the meteor's centre, not at each recipient.
# Keep the dark tumbling rock distinct from the faster incandescent spray.
func _eject(point:Vector2,t:float,key:int,busy:bool):
	illumination.meteor(point,t)
	var origin=Vector3(point.x,.046,point.y)
	for i in (32 if busy else 60):
		var r=_noise(key*3.8+i*1.746)
		var u=_noise(i*7.89+key*1.82)
		var a=i*2.399+u*.62
		var d=Vector3(cos(a)-.27,0.,sin(a))
		var v=d*(.7+r*2.46)+Vector3.UP*(.95+2.25*u)
		var pos=origin+d*(.04+.113*r)
		var piece=i%3!=1
		var shape=Vector3(1.35,1.,.47+.35*u) if piece else Vector3(.88,1.08,1.6)
		var color=Color("342334").lerp(Color("b76330"),u*.76) if piece else Color("ffc453")
		var tr=Transform3D(Basis.from_scale(shape),pos)
		batches[1 if piece else 0].emit(tr,t+.054*r,v,Color(color,.63+.37*u))

func _noise(x:float)->float:
	var value=sin(x)*43758.5453
	return value-floorf(value)

func collect(sim,fx,last:int,busy:bool):
	soldiers=sim.soldiers
	spots.clear()
	var density=.54 if busy else 1.
	var shot=sim.site.shot
	if not shot.is_empty() and last<shot.due and sim.tick>=shot.due and sim.tick-shot.due<=5:
		var point=shot.point
		var t=shot.due*sim.dt
		_eject(point,t,shot.start,busy)
		for hit in shot.hits:
			var direction=point.direction_to(hit.point)
			if direction.is_zero_approx(): direction=Vector2(1.-2.*sim.site.defender,0.)
			_recoil(sim.soldiers[hit.id],direction,t,1.15)
			_spray(Vector3(hit.point.x,.105,hit.point.y),direction,t,hit.id+shot.start,Style.EMBER,1.18,density*.68,"H8",false)
	for i in range(fx.events.size()-1,-1,-1):
		var e=fx.events[i]
		if e.tick<=last or sim.tick-e.tick>3: break
		var unit=sim.soldiers[e.actor].u
		var kind=Style.STYLES[e.route][0]
		var strength=Style.weight(unit)
		var seed_id=e.sequence*23+e.actor
		if Style.heavy(unit.route) or Style.tier(unit)>=4:
			_recoil(sim.soldiers[e.target],e.dir,e.tick*sim.dt,strength)
		var axis=e.dir if sim.soldiers[e.actor].melee else e.origin.direction_to(e.point)
		_spray(e.at,axis,e.tick*sim.dt,seed_id,kind,strength,density,e.route,sim.soldiers[e.target].airborne)
		for j in e.extra_at.size():
			_spray(e.extra_at[j],e.point.direction_to(e.extra[j]),e.tick*sim.dt,seed_id+j+1,kind,.84,density*.64,e.route,sim.soldiers[e.extra_ids[j]].airborne,false,false,false)
	if sim.waves:
		for i in range(sim.waves.releases.size()-1,-1,-1):
			var e=sim.waves.releases[i]
			if e.tick<=last or sim.tick-e.tick>3: break
			var unit=sim.soldiers[e.leader].u
			var kind=Style.STYLES[unit.route][1]
			var last_pin=field.world(e.source,Skills.contact_height(models,sim.soldiers[e.leader],e.altitude))
			for j in e.positions.size():
				var base=e.positions[j]
				var prev=e.positions[j-1] if j>0 and e.shape=="链" else e.source
				var h=Skills.contact_height(models,sim.soldiers[e.ids[j]],e.heights[j])
				var t=e.tick*sim.dt+Skills.hit_delay(unit.route,e.shape,j)
				var axis=prev.direction_to(base)
				if axis.is_zero_approx(): axis=e.axis
				var target=sim.soldiers[e.ids[j]]
				_recoil(target,axis,t,unit.active.visual)
				if j<(3 if busy else 6):
					weave.bind_hit(target,base,h,t,e.leader*53+j,kind,unit.route,unit.active.visual,busy)
				var pin=field.world(base,h)
				if unit.route=="N06" and j<(3 if busy else 6):
					var fan=axis.rotated(.26*sin(j*2.03+e.leader))
					var forward=Vector3(fan.x,-1.28,fan.y).normalized()
					var side=forward.cross(Vector3.UP).normalized()
					if side.is_zero_approx(): side=Vector3.BACK
					var basis=Basis(forward,side.cross(forward),side).rotated(forward,.58*sin(j*1.73+e.leader))
					if quills.size()>=96: quills.pop_front()
					quills.append({time=t,at=pin,axes=basis,size=unit.active.visual*(1.24 if j==0 else .89)})
				if e.shape=="链" or unit.route=="N10":
					var start=pin+Vector3.UP*.62 if unit.route=="N10" else last_pin
					ribbons.lightning(start,pin,t,e.tick+e.leader+j,Style.STYLES[unit.route][3],unit.active.visual/(1.+.17*j))
					last_pin=pin
				_spray(pin,axis,t,e.leader*53+j,kind,unit.active.visual,density*.96,unit.route,target.airborne,true,false,j==0)
	for i in range(sim.magic.events.size()-1,-1,-1):
		var e=sim.magic.events[i]
		if e.tick<=last or sim.tick-e.tick>3: break
		if e.positions.is_empty(): continue
		if e.code=="M08":
			weave.split(e.point,e.tip,e.tick*sim.dt,Elements.LINE_TIME*Elements.DURATION,e.serial,busy)
		elif e.code=="M01":
			_eject(e.point,e.tick*sim.dt+Elements.impact_delay(e,0)*Elements.DURATION,e.serial,busy)
		var last_pin=Vector3.ZERO
		for j in e.positions.size():
			var base=e.positions[j]
			var s=sim.soldiers[e.targets[j]]
			var h=Skills.contact_height(models,s,s.altitude)
			var prev=e.positions[j-1] if j>0 and e.code=="M04" else e.point
			var dir=prev.direction_to(base)
			if dir.is_zero_approx(): dir=Vector2.from_angle(j*2.4+e.tick)
			var t=e.tick*sim.dt+Elements.impact_delay(e,j)*Elements.DURATION
			var tag=e.serial*23+j
			var power=1.45 if e.code=="M09" and e.damage[j]==200 else 1.18
			weave.bind_hit(s,base,h,t,tag,CARDS[e.code],e.code,power,busy)
			var pin=field.world(base,h)
			if e.code=="M03" and j==0:
				ribbons.lightning(pin+Vector3(.034,1.48,0.),pin,t,tag,Color("748aff"),2.1)
			elif e.code=="M04" and j>0:
				ribbons.lightning(last_pin,pin,t,tag,Color("529bff"),1.42)
			last_pin=pin
			_spray(pin,dir,t,tag,CARDS[e.code],power,density,e.code,s.airborne,false,true,j==0)
	for batch in batches:
		if batch.mesh.visible_instance_count!=batch.used:
			batch.mesh.visible_instance_count=batch.used
