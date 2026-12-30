extends MeshInstance3D
# One depth-tested strip batch for the overview. All samples are in board
# space, evaluated against the same display clock as the scattering fragments.
const Style=preload("strike_style.gd")
const Skills=preload("skill_bursts.gd")
const LANCE=["H3","H7","E5","U7","H2","E2"]
var strips=ImmediateMesh.new()
var ink=ShaderMaterial.new()
var bolts=[]
var tiles={}
var writing=false
var previous=Vector3.ZERO
var field
var far_scale=1.

func _ready():
	mesh=strips
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ink.shader=preload("strike_ribbons.gdshader")

func clear():
	strips.clear_surfaces()
	tiles.clear()
	bolts.clear()

func _vertex(p:Vector3,u:float,v:float):
	strips.surface_set_uv(Vector2(u,v))
	strips.surface_add_vertex(p)

# Degenerate joins keep separate weapons in a single draw call.
func _pair(p:Vector3,side:Vector3,u:float,start:bool):
	if start and writing:
		_vertex(previous,0.,0.)
		_vertex(p-side,u,0.)
	_vertex(p-side,u,0.)
	_vertex(p+side,u,1.)
	previous=p+side
	writing=true

func _begin(c:Color,gain:float,phase:float,electric=false):
	if not writing: strips.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP,ink)
	strips.surface_set_color(Color(c,clampf(gain,0.,1.)))
	strips.surface_set_uv2(Vector2(phase,1. if electric else 0.))

func _gain(p:Vector3,layer:int)->float:
	var px=field.camera.unproject_position(p)*field.image.size/Vector2(field.stage.size)
	var cell=Vector3i(floori(px.x/108.),floori(px.y/78.),layer)
	var n=tiles.get(cell,0)
	tiles[cell]=n+1
	return 1. if n==0 else (.54 if n==1 else .26)

func _weapon(s,item,stamp,phase:float,gain:float):
	var rig=field.front_fx
	var route=s.u.route
	var sk=item.node.find_child("Skeleton3D",true,false)
	if not sk: return
	if not rig.paths.has(item.code): rig.paths[item.code]=rig._sample(item,sk)
	var path=rig.paths[item.code]
	if path.is_empty(): return
	var hit=not stamp.is_empty()
	var space=stamp.get("space",sk.global_transform)
	var end=clampi(roundi(phase*rig.SAMPLES),1,rig.SAMPLES)
	var tip=space*path[end]
	var head=stamp.at if hit and item.code!="H11" else tip
	var heavy=Style.heavy(route)
	var w=Style.weight(s.u)*far_scale
	var c:Color=Style.STYLES[route][3]
	gain*=_gain(head,0)
	if route in LANCE:
		if phase<.79: return
		var bone=sk.find_bone(rig.WEAPONS[route][0])
		if bone<0: return
		var grip=space*sk.get_bone_global_pose(bone).origin
		if hit:
			if not stamp.has("grip"): stamp.grip=grip
			grip=stamp.grip
		var start=head.move_toward(grip,.16*w)
		if start.distance_squared_to(head)<.00001: return
		_begin(c,gain,s.id+phase*8.)
		var edge=Vector3.UP*.014*w
		_pair(start,edge*.08,0.,true)
		_pair(start.lerp(head,.72),edge, .72,false)
		_pair(head,edge*.29,1.,false)
		return
	var first=maxi(0,end-(19 if heavy else (7 if item.code=="H11" else 12)))
	var pivot=space.origin+Vector3.UP*(.103*s.u.get("stature",1.))
	var speed=(space.basis*(path[end]-path[end-1])).length()
	var width=(.044 if heavy else .023)*w*lerpf(.64,1.,smoothstep(.001,.02,speed))
	_begin(c,gain,s.id+phase*9.)
	for i in range(first,end+1):
		var u=float(i-first)/(end-first)
		var point=space*path[i]
		# Converge only the last few samples onto the recorded contact.
		# A shield and sword on H11 travel in separate planes.
		if hit: point+=(head-tip)*smoothstep(.66,1.,u)
		var edge=pivot.direction_to(point)
		_pair(point,edge*width*(.11+.89*sin(2.73*u)),u,i==first)

func _attacks(sim,fx,seconds:float):
	if not field.detailed: return
	for i in range(fx.events.size()-1,-1,-1):
		var e=fx.events[i]
		var age=seconds-e.tick*sim.dt
		if age>.16: break
		if age<0. or not e.has("at"): continue
		var s=sim.soldiers[e.actor]
		if not s.melee or not field.front_fx.WEAPONS.has(e.route): continue
		var item=field.models.used.get(s.id)
		if not item or item.code!=s.u.id: continue
		var life=.146 if Style.heavy(e.route) else .098
		if age<life: _weapon(s,item,e,1.,.85*pow(1.-age/life,2.))
	for s in sim.alive:
		if not s.melee or s.casting or s.moving or s.cooldown<0 or s.cooldown>.4: continue
		if s.target<0 or sim.soldiers[s.target].high or not field.front_fx.WEAPONS.has(s.u.route): continue
		var item=field.models.used.get(s.id)
		if not item or item.player.current_animation!="Attack": continue
		var phase=1.+(item.player.current_animation_position-item.meta.hit)/field.front_fx.ARC_SECONDS
		var begin=.49 if Style.heavy(s.u.route) else .68
		if phase<begin or phase>=1.: continue
		_weapon(s,item,{},phase,smoothstep(begin,.96,phase))

func _skills(sim,seconds:float):
	for i in range(sim.waves.releases.size()-1,-1,-1):
		var e=sim.waves.releases[i]
		var age=seconds-e.tick*sim.dt
		if age>.36: break
		var caster=sim.soldiers[e.leader]
		var unit=caster.u
		if age<0. or not Style.spatial_swing(unit): continue
		var axis=Vector3(e.axis.x,0.,e.axis.y)
		var across=axis.cross(Vector3.UP)
		var origin=field.world(e.source,Skills.contact_height(field.models,caster,e.altitude))
		var tip=field.world(e.point,.084)
		if not e.positions.is_empty():
			var target=sim.soldiers[e.ids[0]]
			tip=field.world(e.positions[0],Skills.contact_height(field.models,target,e.heights[0]))
		var v=unit.active.visual
		var down=unit.route in ["O8","OK","H6","E8","O2"]
		var life=.294 if down else .246
		if age>=life: continue
		var t=age/life
		var gain=_gain(tip,1)*(1.-smoothstep(.025,.91,t))
		if gain<.025: continue
		var color:Color=Style.STYLES[unit.route][3]
		var seed=e.leader+int(e.tick)
		var side=1. if seed%2 else -1.
		var width=(.074 if down else .054)*v*far_scale
		var follow=1.-exp(-6.*t)
		var begin=origin-axis*.075*v+Vector3.UP*.268*v if down else tip-(axis*.23+across*side*.25)*v
		var finish=tip+axis*.045*follow if down else tip+across*side*.185*v*follow-axis*.07*follow
		var control=tip+Vector3.UP*.275*v+axis*.044 if down else tip+axis*.11*v+Vector3.UP*.094
		if down:
			finish.y=maxf(.016,tip.y-.096*follow)
			control+=across*side*.032
		_begin(color,gain,seed+follow*6.)
		var steps=18 if gain>.4 else 10
		for j in range(steps+1):
			var u=float(j)/steps
			var f=lerpf(t*t*.94,1.,u)
			var a=begin.lerp(control,f)
			var b=control.lerp(finish,f)
			var p=a.lerp(b,f)
			var tangent=a.direction_to(b)
			var edge=across.cross(tangent) if down else tangent.cross(Vector3.UP)*side
			if not down: edge+=Vector3.UP*.48
			_pair(p,edge.normalized()*width*(.09+.91*sin(2.99*u)),u,j==0)

# Captured once alongside the hit spray, never from a live target on redraw.
func lightning(start:Vector3,end:Vector3,t:float,key:int,c:Color,weight:float):
	if start.distance_squared_to(end)<.0004: return
	bolts.append({a=start,b=end,t=t,key=key,c=c,w=weight})

# Orient each edge in its local plane. A constant lateral vector collapses
# into a hairline wherever the lightning turns along that vector.
func _channel(points:PackedVector3Array,normal:Vector3,width:float,branch:bool):
	var end=points.size()-1
	for j in points.size():
		var u=float(j)/end
		var tangent=points[mini(j+1,end)]-points[maxi(0,j-1)]
		var edge=normal.cross(tangent).normalized()
		var taper=1.-u*.97 if branch else .87+.12*sin(j*5.73)
		_pair(points[j],edge*width*taper,u,j==0)

func _discharge(b,age:float):
	var axis=b.a.direction_to(b.b)
	var cross_axis=axis.cross(Vector3.FORWARD)
	if cross_axis.length_squared()<.06: cross_axis=Vector3.RIGHT
	cross_axis=cross_axis.normalized()
	var normal=axis.cross(cross_axis)
	var length=b.a.distance_to(b.b)
	var seed=b.key*2.413
	var gain=_gain(b.b,2)*(1.-smoothstep(.016,.206,age))
	var width=.021*far_scale*b.w*(1.-.46*smoothstep(.03,.16,age))
	var amplitude=clampf(length*.132,.012,.126)
	var steps=clampi(ceili(length*37.),10,54)
	var flick=age*23.
	var points=PackedVector3Array()
	for i in range(steps+1):
		var u=float(i)/steps
		var id=seed+i*14.12+i*i*7.4
		# Long bends carry a second, smaller and faster filament.
		var wide=.57*sin(u*12.+seed+.42*sin(flick))+.33*sin(24.*u-seed)
		var tooth=.24*sin(id)+.11*sin(id*2.+flick)
		var shape=cross_axis*(wide+tooth)+normal*(.17*cos(u*17.+seed)+.075*cos(id))
		points.append(b.a.lerp(b.b,u)+shape*sin(u*PI)*amplitude)
	_begin(b.c,gain,seed+flick,true)
	_channel(points,normal,width,false)
	if gain<.52 or length<.28: return
	var forks=4 if length>1.15 else (2 if length>.57 else 1)
	for j in forks:
		var at=roundi(steps*(.19+j*.17+.063*sin(seed+j)))
		var side=cross_axis*(1. if j%2 else -1.)
		var scale=amplitude*(1.36+.49*cos(j*21.+seed))
		var branch=PackedVector3Array()
		for k in 12:
			var u=k/11.
			var bend=sin(k*11.52+seed+j*3.1+flick*.38)*.14
			var d=axis*(u*.96+.09*sin(u*6.))+side*(u*.96+bend*minf(1.,u*7.))
			branch.append(points[at]+scale*d)
		_begin(b.c,.63*gain,seed+j,true)
		_channel(branch,normal,width*.51,true)

func present(sim,fx,seconds:float):
	strips.clear_surfaces()
	tiles.clear()
	writing=false
	far_scale=clampf(field.lens.distance/8.,.86,1.48)
	_attacks(sim,fx,seconds)
	if sim.waves: _skills(sim,seconds)
	for i in range(bolts.size()-1,-1,-1):
		var b=bolts[i]
		var age=seconds-b.t
		if age>=.206: bolts.remove_at(i)
		elif age>=0.: _discharge(b,age)
	if writing: strips.surface_end()
