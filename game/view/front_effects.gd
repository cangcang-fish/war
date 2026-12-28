extends Node3D
# World-space effects for the follow and close cameras. All phases are read
# from the board clock or its displayed Attack clip. No timers or RNG.
const LIMIT = 1024
const SWINGS = 5
const IMPACTS = 9
const VOLLEYS = 16
const SAMPLES = 28
const ARC_SECONDS = .31
const HOT = Color("fff4ab")
const GOLD = Color("ffb43b")
const EMBER = Color("ff6924")
const WEAPONS = {
	"H1":["Sword","Sword"], "H2":["Polearm","Lance"], "H3":["Polearm","Pike"],
	"H6":["Maul","Warhammer"], "H7":["Polearm","Halberd"],
	"O2":["Haft","IronboundLog"], "O3":["Hand.R","TwinAxes"],
	"O6":["Hand.L","TowerShield"], "O8":["Haft","Greataxe"],
	"E2":["Lance","Glaive"], "E3":["Sabre.R","PairedSabres"],
	"E4":["Knife.R","Daggers"], "E5":["Lance","ThornSpear"],
	"U1":["Falchion","Falchion"], "U4":["Scythe","ReapingBlade"],
	"U7":["Trident","VertebraPike"]
}
const SHIELDS = {
	"H1":["Shield","Shield"], "U1":["Roundshield","RoundShield"], "O6":["Hand.L","TowerShield"]
}

var batch = MultiMesh.new()
var lamp = OmniLight3D.new()
var count = 0
var view: Basis
var paths = {}
var shields = {}
var contacts = {}
var ribbons = ImmediateMesh.new()
var blade = ShaderMaterial.new()

func _ready():
	# Joined edges keep the outer curve continuous on a large projected axe.
	var strokes=MeshInstance3D.new()
	strokes.mesh=ribbons
	strokes.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(strokes)
	blade.shader=Shader.new()
	blade.shader.code="""shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
void fragment(){
	float f=UV.x;
	float y=UV.y*2.0-1.0;
	float glow=pow(max(0.,1.-abs(y)),2.);
	float core=1.-smoothstep(.027,.095,abs(y+.175));
	float band=1.-smoothstep(.18,.46,abs(y));
	float hair=(1.-smoothstep(.002,.021,abs(y+.63-.28*f)))+
		(1.-smoothstep(.004,.03,abs(y-.52+.20*f)));
	float pulse=.5+.5*sin(106.*f);
	float sparks=(1.-smoothstep(.006,.025,abs(y-.11)))*smoothstep(.3,.8,pulse);
	vec3 warm=mix(vec3(1.,.095,.005),vec3(1.,.52,.035),band*.8);
	ALBEDO=mix(warm,vec3(1.,1.,.81),core+sparks*.61)+hair*vec3(.9,.57,.12);
	ALPHA=clamp((glow*.8+band*.39+hair*.78+core*.83)*smoothstep(.0,.45,f)*COLOR.a,0.,1.);
}"""
	var mat = ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
varying float kind;
varying vec4 tint;
void vertex() {
	kind = INSTANCE_CUSTOM.x * 4.0;
	tint = COLOR;
}
void fragment() {
	vec2 p = UV*2.0-1.0;
	float d = abs(p.y);
	vec3 rgb = tint.rgb;
	float a = tint.a;
	if(kind < 0.5) {
		a *= 1.0 - smoothstep(0.15,1.0,d);
	} else if(kind < 2.5) {
		a *= 1.0-smoothstep(0.13,1.0,d+abs(p.x)*0.9);
	} else if(kind < 3.5) {
		a *= 1.0-smoothstep(0.78,1.0,d+UV.x);
	} else {
		a *= pow(max(0.0,1.0-length(p)),2.8);
	}
	ALBEDO = rgb;
	ALPHA = clamp(a,0.0,1.0);
}"""
	var quad = QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = mat
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = true
	batch.mesh = quad
	batch.instance_count = LIMIT
	batch.visible_instance_count = 0
	var node = MultiMeshInstance3D.new()
	node.multimesh = batch
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	lamp.light_color = Color("ffb346")
	lamp.omni_range = .32
	lamp.hide()
	add_child(lamp)

func clear():
	ribbons.clear_surfaces()
	batch.visible_instance_count = 0
	count = 0
	lamp.hide()
	contacts.clear()

func _piece(at: Vector3,axes: Basis,color: Color,power: float,kind: int):
	if count >= LIMIT or power <= .001: return
	batch.set_instance_transform(count,Transform3D(axes,at))
	batch.set_instance_color(count,Color(color,minf(1,power)))
	batch.set_instance_custom_data(count,Color(kind*.25,0,0,0))
	count += 1

func _glow(pos: Vector3,width: float,color: Color,power: float):
	_piece(pos,view*Basis.from_scale(Vector3(width,width,1)),color,power,4)

func _line(a: Vector3,b: Vector3,width: float,color: Color,power: float,kind=0):
	var axis = b-a
	var across = view.z.cross(axis)
	if across.length_squared() < .000000001: return
	_piece((a+b)*.5,Basis(axis,across.normalized()*width,view.z),color,power,kind)

# Get the accessory's outer tip from actual skinned mesh vertices. Use only
# the named bone's vertices for paired blades, and the upper rim for shields.
func _tip(item,sk: Skeleton3D,bone: int,part: String,shield: bool) -> Vector3:
	var mesh = item.node.find_child("*_"+part,true,false) as MeshInstance3D
	if mesh == null or not mesh.mesh: return Vector3.ZERO
	var arrays = mesh.mesh.surface_get_arrays(0)
	var xyz = arrays[Mesh.ARRAY_VERTEX]
	var joints = arrays[Mesh.ARRAY_BONES]
	var skin = mesh.skin
	var bind = -1
	var rest = sk.get_bone_global_rest(bone).affine_inverse()
	if skin:
		for i in skin.get_bind_count():
			if skin.get_bind_name(i)==sk.get_bone_name(bone) or (skin.get_bind_name(i)==&"" and skin.get_bind_bone(i)==bone):
				bind = i
				rest = skin.get_bind_pose(i)
				break
	var stride = 0 if joints == null else int(joints.size()/xyz.size())
	var score = -INF
	var best = Vector3.ZERO
	for i in xyz.size():
		if bind >= 0 and stride > 0 and joints[i*stride]!=bind: continue
		var vertex = rest*xyz[i]
		var rank = xyz[i].y+xyz[i].x*.08 if shield else vertex.length_squared()
		if rank > score:
			score = rank
			best = vertex
	return best

# Cache one trajectory in skeleton space per template. Sampling local tracks
# avoids seeking live AnimationPlayers or updating the solver between ticks.
func _sample(item,sk: Skeleton3D) -> PackedVector3Array:
	var path = PackedVector3Array()
	var route = item.meta.get("proxy",item.code).left(2)
	if not WEAPONS.has(route): return path
	var pin=item.get("release_pin")
	var bone = pin[0] if pin and pin[0]>=0 else sk.find_bone(WEAPONS[route][0])
	if bone<0: return path
	var tip = pin[1] if pin and pin[0]>=0 else _tip(item,sk,bone,WEAPONS[route][1],false)
	if not pin and tip == Vector3.ZERO: return path
	var anim = item.player.get_animation("Attack")
	var chain = []
	while bone>=0:
		var tracks = {}
		for j in anim.get_track_count():
			var key = anim.track_get_path(j)
			if key.get_subname_count()>0 and key.get_subname(0)==sk.get_bone_name(bone):
				tracks[anim.track_get_type(j)] = j
		chain.push_front([sk.get_bone_rest(bone),tracks])
		bone = sk.get_bone_parent(bone)
	for i in SAMPLES+1:
		var t = maxf(0,item.meta.hit-ARC_SECONDS*(1.0-float(i)/SAMPLES))
		var pose = Transform3D.IDENTITY
		for joint in chain:
			var local = joint[0]
			var tracks = joint[1]
			if tracks.has(Animation.TYPE_POSITION_3D):
				local.origin = anim.position_track_interpolate(tracks[Animation.TYPE_POSITION_3D],t)
			if tracks.has(Animation.TYPE_ROTATION_3D):
				local.basis = Basis(anim.rotation_track_interpolate(tracks[Animation.TYPE_ROTATION_3D],t))
			if tracks.has(Animation.TYPE_SCALE_3D):
				local.basis = local.basis*Basis.from_scale(anim.scale_track_interpolate(tracks[Animation.TYPE_SCALE_3D],t))
			pose = pose*local
		path.append(pose*tip)
	return path

func _contact(field,target,attacker):
	var item = field.models.used.get(target.id) if field.detailed else null
	if item:
		var route = item.meta.get("proxy",item.code).left(2)
		if item.has("shield_pin"):
			return field.models.guard_contact(target,attacker.pos)
		if SHIELDS.has(route):
			var sk = item.node.find_child("Skeleton3D",true,false) as Skeleton3D
			if sk:
				var index = sk.find_bone(SHIELDS[route][0])
				if index >= 0:
					if not shields.has(item.code):
						shields[item.code] = _tip(item,sk,index,SHIELDS[route][1],true)
					return sk.global_transform*sk.get_bone_global_pose(index)*shields[item.code]
	# No shield on this rig. Contact the near edge of the torso.
	var pos = target.pos.lerp(attacker.pos,.18)
	var h = .093
	if item: h = clampf(item.meta.scale*item.meta.height*.50,.065,.15)
	return Vector3(pos.x,h,pos.y)

func _trail(item,stamp,phase: float,heavy: bool,gain: float):
	var sk = item.node.find_child("Skeleton3D",true,false) as Skeleton3D
	if not sk: return
	if not paths.has(item.code): paths[item.code] = _sample(item,sk)
	var path = paths[item.code]
	if path.is_empty(): return
	# Do not rotate a fading strike when the soldier selects another target.
	if stamp!=null and not stamp.has("space"): stamp.space = sk.global_transform
	var space = sk.global_transform if stamp==null else stamp.space
	var end = clampi(roundi(phase*SAMPLES),1,SAMPLES)
	var start = maxi(0,end-(22 if heavy else 10))
	var points=PackedVector3Array()
	for i in range(start,end+1):
		var point = space*path[i]
		if stamp!=null:
			# The recorded hit, even against a different-sized target, ends on
			# that target's shield rather than extending through it to the floor.
			point = point.lerp(stamp.point,smoothstep(.53,1.0,float(i)/SAMPLES))
		if points.is_empty() or point.distance_squared_to(points[-1])>.0000001: points.append(point)
	if points.size()<2: return
	# A weapon can spend most of its wind-up nearly motionless. Taper by
	# distance along the swing, not by how many animation keys it crossed.
	var length=0.
	var limit=.30 if heavy else .16
	var arc=PackedFloat32Array()
	arc.resize(points.size())
	var first=points.size()-1
	while first>0 and length<limit:
		first-=1
		length+=points[first].distance_to(points[first+1])
		arc[first]=length
	if length<.012: return
	# Unevenly spaced keys near contact can fold the ribbon back onto itself.
	# Fit through the sampled half-distance point while preserving both ends.
	var halfway=first
	while halfway<points.size()-2 and arc[halfway+1]>length*.5: halfway+=1
	var middle=points[halfway].lerp(points[halfway+1],inverse_lerp(arc[halfway],arc[halfway+1],length*.5))
	var handle=middle*2.-(points[first]+points[-1])*.5
	var steps=32 if heavy else 12
	ribbons.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP,blade)
	for i in steps+1:
		var f=float(i)/steps
		var a=points[first].lerp(handle,f)
		var b=handle.lerp(points[-1],f)
		var axis=b-a
		var side=view.z.cross(axis).normalized()
		var width=minf(.071 if heavy else .020,length*.22)*(.08+.92*sin(f*PI*.93))
		for k in 2:
			ribbons.surface_set_uv(Vector2(f,k))
			ribbons.surface_set_color(Color(1,1,1,gain))
			ribbons.surface_add_vertex(a.lerp(b,f)+side*width*(2*k-1))
	ribbons.surface_end()

func _burst(point: Vector3,age: float,seed_id: int,heavy: bool,gain: float):
	var t = clampf(age/.18,0,1)
	var size = 1.0 if heavy else .46
	var flash = (1.0-smoothstep(0,.57,t))*gain
	var center = point+view.z*.016
	_glow(center,.175*size,EMBER,flash*.89)
	_glow(center,.063*size,HOT,flash)
	if heavy:
		lamp.position = center+view.z*.061
		lamp.light_energy = flash*1.30
		lamp.visible = flash>.01
	for i in (29 if heavy else 7):
		var angle = i*2.399963+seed_id*.27
		var direction = view*Vector3(cos(angle),sin(angle),.28*sin(i*17.0))
		var fraction = float((i*31+seed_id*13)%23)/23
		var distance = size*(.022+fraction*.072)
		var end = center+direction*distance*(.59+t*1.34)-Vector3.UP*t*t*.071
		var length = (.004+.015*fraction)*size
		var color = HOT if i%3==0 else GOLD
		_line(end-direction*length,end,.006*size,color,(1.0-t)*gain,2)
		if i%3==0:
			_glow(end,.016*size,EMBER,(1.0-t)*gain*.79)
		if i<9:
			_line(center-direction*.005,center+direction*distance*.82,.007*size,HOT,flash,3)

func _flight_at(shot,target: Vector2,lift: float,f: float) -> Vector3:
	var pos = shot.start.lerp(target,f)
	return Vector3(pos.x,.135+sin(f*PI)*lift,pos.y)

func _volley(field,board):
	var lit = 0
	for shot in board.shots:
		var actor = board.soldiers[shot.a]
		var target = board.soldiers[shot.b].pos
		var route = actor.u.route
		var cannon = route=="H8"
		var magic = route in ["O1","U2","U8","UK","EK","E6"]
		var lift = .36 if cannon else (.16 if magic else .11)
		var f = float(board.tick-shot.fired)/maxi(1,shot.due-shot.fired)
		var tip = _flight_at(shot,target,lift,f)
		if not field.camera.is_position_in_frustum(tip): continue
		var color = Color("88eaff") if actor.team==0 else Color("ff9969")
		var axis = (tip-_flight_at(shot,target,lift,f-.01)).normalized()
		if not magic and not cannon:
			_line(tip-axis*.026,tip,.012,Color.WHITE,.98,3)
			_line(tip-axis*.091,tip-axis*.011,.0028,color,.93)
		if lit>=VOLLEYS: continue
		lit+=1
		_glow(tip,.092,color,.94)
		var span = minf(.33/maxf(.01,shot.start.distance_to(target)),f)
		var prev = tip
		for i in 7:
			var to = _flight_at(shot,target,lift,f-span*(i+1)/7.0)
			_line(prev,to,.004 if not magic else .012,color,.72-.10*i)
			prev = to

func sync(field,sim,after=0.0):
	ribbons.clear_surfaces()
	count = 0
	lamp.hide()
	view = field.camera.global_basis
	var pair = field.director.pair
	var focus = field.director.focus
	var candidates = []
	var hits = []
	# Filter first, then prioritize central exchanges. Do not let the
	# iteration order assign the foreground effect to a distant skirmish.
	for s in sim.soldiers:
		var age = (sim.tick-s.attack)*sim.dt+after
		var struck = (sim.tick-s.last_hit)*sim.dt+after
		var recent = s.melee and s.attack>=0 and age<.18
		var winding = s.melee and field.detailed and s.hp>0 and not s.moving and s.cooldown>=0 and s.cooldown<.42
		if not recent and not winding and struck>=.17: continue
		var pos = Vector3(s.pos.x,.1,s.pos.y)
		var d = pos.distance_squared_to(focus)
		if d>2.8 or not field.camera.is_position_in_frustum(pos): continue
		if struck<.17: hits.append(s)
		if not recent and not winding: continue
		var target_id = s.previous if recent and s.previous>=0 else s.target
		if target_id<0 or target_id>=sim.soldiers.size(): continue
		var item = field.models.used.get(s.id) if field.detailed else null
		var phase = 1.0
		if not recent:
			if not item or item.player.current_animation!="Attack": continue
			phase = 1.0+(item.player.current_animation_position-item.meta.hit)/ARC_SECONDS
			if phase<=.06 or phase>=1.0: continue
		var heavy = s.u.route in ["O8","O2","H6","H7","U4","OK","HK"] and d<.37
		var rank = d-(3 if s.id in pair else 0)-(1 if heavy else 0)-(.25 if recent else 0)
		candidates.append({actor=s,item=item,target=sim.soldiers[target_id],age=age,
			phase=phase,recent=recent,heavy=heavy,rank=rank})
	candidates.sort_custom(func(a,b): return a.rank<b.rank)
	var next_contacts = {}
	var spent = {}
	var bright = false
	for i in mini(candidates.size(),SWINGS):
		var event = candidates[i]
		var s = event.actor
		var strong = event.heavy and not bright
		var gain = 1.0 if strong else (.53 if s.id in pair else .29)
		var stamp = null
		if event.recent:
			stamp = contacts.get(s.id)
			if not stamp or stamp.tick!=s.attack or stamp.target!=event.target.id:
				stamp = {tick=s.attack,target=event.target.id,point=_contact(field,event.target,s)}
			next_contacts[s.id] = stamp
			if not spent.has(event.target.id):
				_burst(stamp.point,event.age,s.id,strong,gain)
				spent[event.target.id] = true
		if event.item:
			var fade = 1.0-smoothstep(.015,.145,event.age) if event.recent else event.phase
			if fade>0: _trail(event.item,stamp,event.phase,strong,gain*fade)
		bright = bright or strong
	contacts = next_contacts
	# Secondary and ranged impacts have no active melee source. Keep these
	# small so splash damage cannot produce a wall of white flashes.
	for target in hits:
		if spent.size()>=IMPACTS: break
		if spent.has(target.id): continue
		var center = Vector3(target.pos.x,.09,target.pos.y)
		_burst(center,(sim.tick-target.last_hit)*sim.dt+after,target.id,false,.37)
		spent[target.id] = true
	if after==0.0: _volley(field,sim)
	batch.visible_instance_count = count
