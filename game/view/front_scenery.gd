extends Node3D
# OldRoad and the existing key light stay in place. This layer supplies the
# warm reverse light, foot contacts, and wind on the perimeter of the road.
const ALLY = Color("42d9ff59")
const ENEMY = Color("ff47365c")
const TRACKED = Color("ffe684e0")
const LEAVES = 19
const DUST = 72
const EMBERS = 8
var _contacts: MultiMesh
var _air: MultiMesh
var _fill = DirectionalLight3D.new()
var _fires: Array[OmniLight3D] = []
var _energy = PackedFloat32Array()
var _time = 0.0

func setup(field):
	_fill.rotation_degrees = Vector3(-20,155,0)
	_fill.light_color = Color("ffc685")
	_fill.light_energy = .69
	_fill.hide()
	add_child(_fill)
	for child in field.road.get_children():
		if child is OmniLight3D:
			_fires.append(child)
			_energy.append(child.light_energy)
	_contacts = _batch(_contact_mesh(),1024)
	_air = _batch(_chip_mesh(),LEAVES+DUST+EMBERS*_fires.size())
	_banner_trim()
	visibility_changed.connect(_restore_lights)
	set_process(false)

func _batch(mesh:Mesh,capacity:int)->MultiMesh:
	var pool = MultiMesh.new()
	pool.transform_format = MultiMesh.TRANSFORM_3D
	pool.use_colors = true
	pool.mesh = mesh
	pool.instance_count = capacity
	pool.visible_instance_count = 0
	var item = MultiMeshInstance3D.new()
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	item.multimesh = pool
	add_child(item)
	return pool

func _contact_mesh()->PlaneMesh:
	# Composite the two reference discs (navy over the team colour) and a
	# softer toe shadow in a single transparent pass. The plane depth-tests
	# against the actual footwear, rocks and debris, including at low angles.
	var surface = ShaderMaterial.new()
	surface.render_priority = -4
	surface.shader = Shader.new()
	surface.shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
varying float flight;
void vertex() { flight = clamp(length(MODEL_MATRIX[1].xyz)-1.,0.,1.); }
void fragment() {
	float r = length(UV - vec2(0.5)) * 2.5;
	float aa = clamp(0.55 * fwidth(r), 0.001, 0.11);
	float edge = COLOR.a * (1.0 - smoothstep(1.0-aa, 1.0+aa, r));
	float center = step(0.01, COLOR.a) * mix(0.44,0.16,flight) * (1.0 - smoothstep(0.89-aa, 0.89+aa, r));
	float contact = mix(0.46,0.23,flight) * (1.0 - smoothstep(0.08, 0.89+0.32*flight, r));
	float mask = center + edge * (1.0 - center);
	vec3 plate = vec3(0.039,0.071,0.145) * center + COLOR.rgb * edge * (1.0 - center);
	float alpha = contact + mask * (1.0 - contact);
	vec3 c = plate * (1.0 - contact) / max(alpha,0.001);
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(c,vec3(2.2));
	ALPHA = alpha;
}
"""
	var disc = PlaneMesh.new()
	disc.size = Vector2(2.5,2.5)
	disc.material = surface
	return disc

func _chip_mesh()->BoxMesh:
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var chip = BoxMesh.new()
	chip.material = mat
	return chip

func _banner_trim():
	# Bronze hems and split tails on the ten existing parapet standards.
	var edges = _batch(_chip_mesh(),50)
	var count = 0
	for j in range(0,39,4):
		var x = (j-19)*.32+3.5
		var cloth = Color("185e8a") if x<4.5 else Color("963e2a")
		var bronze = Color("bb8b42")
		edges.set_instance_transform(count,Transform3D(Basis.from_scale(Vector3(.23,.016,.008)),Vector3(x,.27,-.637)))
		edges.set_instance_color(count,bronze)
		count+=1
		for sign_x in [-1,1]:
			var edge = Vector3(x+sign_x*.109,.48,-.637)
			edges.set_instance_transform(count,Transform3D(Basis.from_scale(Vector3(.009,.421,.008)),edge))
			edges.set_instance_color(count,bronze)
			count+=1
			var tail = Vector3(x+sign_x*.06,.232,-.65)
			edges.set_instance_transform(count,Transform3D(Basis.from_scale(Vector3(.106,.048,.016)),tail))
			edges.set_instance_color(count,cloth)
			count+=1
	edges.visible_instance_count = count

func _foot(index:int,point:Vector2,radius:float,tint:Color,altitude=0.):
	var size = Basis.from_scale(Vector3(radius,1.+altitude,radius))
	_contacts.set_instance_transform(index,Transform3D(size,Vector3(point.x,.003,point.y)))
	_contacts.set_instance_color(index,tint)

func between_steps(models):
	models.between_steps(_contacts)

func sync(field,sim,after:float=0.0):
	var front = field.front and sim.running and not field.gallery
	_fill.visible = front
	var n = 0
	if sim.running:
		if sim.alive.size()>_contacts.instance_count:
			_contacts.instance_count = maxi(sim.alive.size(),_contacts.instance_count*2)
		for s in sim.alive:
			if s.hp<=0: continue
			var ink = Color.TRANSPARENT
			if front:
				ink = ALLY if s.team==0 else ENEMY
				if field.highlight>=0 and field.highlight==s.group.get("id",-1): ink = TRACKED
			# Scale the artwork's .135/.109 footprints back from the staged
			# model magnifications, without touching unit scale or collision.
			var radius = .082 if s.u.tier>=4 or s.u.tier==0 else .075
			if s.u.id=="N11": radius = .15
			if s.airborne:
				radius=lerpf(.086,.121,s.altitude)
				ink.a*=lerpf(.93,.53,s.altitude)
			var item=field.models.used.get(s.id) if front and field.detailed and sim.winner<0 else null
			if item and item.walk and item.walk.walking:
				var walk=item.walk
				walk.foot=n
				walk.contact.basis=Basis.from_scale(Vector3(radius,1.+s.altitude if s.airborne else 1.,radius))
				walk.move_contact(_contacts)
				_contacts.set_instance_color(n,ink)
			else: _foot(n,s.pos,radius,ink,s.altitude)
			n+=1
	else:
		var covered=[field.preview.has_cover(sim,0),field.preview.has_cover(sim,1)]
		for slot in sim.slots:
			var group = sim.slots[slot]
			var amount = group.hp.size()
			var flying=field.models.manifest.get(group.code,{}).has("high") and covered[group.team]
			var corner = field._origin(slot)
			for i in amount:
				var pos = corner+field.preview.offset_for(group.code,i,amount,sim,group.team)
				_foot(n,pos,.121 if flying else .084,Color.TRANSPARENT,1. if flying else 0.)
				n+=1
	_contacts.visible_instance_count = n
	# Only the non-combat deployment screen needs an independent wind clock.
	# During a battle, repeated sync calls at a paused tick yield the same pose.
	var play = field.show_effects and not field.gallery and sim.winner<0 and after<=0
	set_process(play and not sim.running and not sim.paused)
	if not play:
		_air.visible_instance_count = 0
		_restore_lights()
		return
	if sim.running: _time = sim.tick*sim.dt
	_wind(_time)

func _restore_lights():
	for i in _fires.size():
		if is_instance_valid(_fires[i]): _fires[i].light_energy = _energy[i]

func _process(delta):
	if not is_visible_in_tree(): return
	_time+=delta
	_wind(_time)

func _mote(i:int,at:Vector3,size:Vector3,color:Color,spin:float=0.0):
	var frame = Basis(Vector3.UP,spin)*Basis(Vector3.RIGHT,spin*.65)
	_air.set_instance_transform(i,Transform3D(frame*Basis.from_scale(size),at))
	_air.set_instance_color(i,color)

func _wind(t:float):
	# Analytic phases keep all particles reproducible without random draws.
	for i in LEAVES:
		var a = i*2.399963
		var f = fposmod(i*.618+t*(.19+.019*(i%4)),1.0)
		var drift = f*.54+.095*sin(a+t*2.9)
		var y = (1.0-f)*(.78+.13*sin(a))+.035
		var x = -1.75+drift if i%2 else 8.18+drift
		var z = fposmod(i*1.69,6.1)+.08*sin(a*2+t*4)
		if i%3==0:
			x = fposmod(i*1.86,9.0)-1.05+drift
			z = -.45+f*.41
		var ink = Color("ffc458") if i%2 else Color("d88830")
		ink.a = sin(PI*f)*.82
		_mote(i,Vector3(x,y,z),Vector3(.037,.004,.017),ink,a+t*(3.0+i%3))
	for i in DUST:
		var a = i*2.399963
		var f = fposmod(i*.639+t*(.21+.014*(i%5)),1.0)
		var x = fposmod(i*3.371,10.0)-1.5+f*.56
		var z = fposmod(i*1.417,6.1)+.13*sin(a+t)
		var y = .03+.1*f+.082*(1+sin(a+t*.65))
		var ink = Color("f4ce91")
		ink.a = sin(PI*f)*(.14+.065*sin(a+t*3))
		_mote(LEAVES+i,Vector3(x,y,z),Vector3.ONE*(.002+.0007*(i%4)),ink,a)
	for k in _fires.size():
		var lamp = _fires[k]
		var phase = t+k*1.77
		lamp.light_energy = _energy[k]*(1.0+.085*sin(phase*6.7)+.045*sin(phase*12.9))
		for j in EMBERS:
			var f = fposmod(phase*(.69+.067*j)+j*.618,1.0)
			var dx = .082*sin(j*3.8+f*5.0)+f*.17
			var offset = Vector3(dx,.45*f-.13,.06*cos(j*1.77+f*8.0))
			var ink = Color("fff0ac").lerp(Color("ff7022"),f)
			ink.a = sin(PI*f)*.84
			_mote(LEAVES+DUST+k*EMBERS+j,lamp.position+offset,Vector3(.008,.018,.008),ink,f*.4)
	_air.visible_instance_count = _air.instance_count
