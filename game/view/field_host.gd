extends Node3D
# Everything here is presentation-only. Keep model indices separate from
# formation ids, and never register a standard as a combatant.
const PINS=preload("host_pins.gd").TABLE
const SURFACE=preload("standard.gdshader")
const PATH="res://art/dusk/host/"
const RACES="HOEU"
const FOOT=["H1","H3","H7","O3","O1","E3","E5","U1","U7"]
const LIMIT=24
var timers=[]
var materials={}
var beacons=[]
var mounts=[]
var posts=[]
var walls=true
var tents=Node3D.new()
var carriers={}
var lowering={}
var chosen={}
var places={}
var pool={}
var flags={}
var standards=[]
var battlements=[]
var colors=["",""]
var models
var last=-1
var skinned=true

func _model(code,side):
	var piece=load(PATH+code+".glb").instantiate()
	for mesh in piece.find_children("*","MeshInstance3D",true,false):
		var cloth=mesh.name.ends_with("_Cloth")
		var region=code.substr(2) if cloth else "Field"
		var key=region+str(side)
		if not materials.has(key):
			var base=mesh.get_active_material(0)
			var ink=ShaderMaterial.new()
			ink.shader=SURFACE
			ink.set_shader_parameter("paint",base.albedo_texture)
			ink.set_shader_parameter("mr",base.roughness_texture)
			ink.set_shader_parameter("zones",load(PATH+region+"_Zones.png"))
			ink.set_shader_parameter("red",side==1)
			ink.set_shader_parameter("fabric",cloth)
			materials[key]=ink
			if cloth: timers.append(ink)
		mesh.material_override=materials[key]
		if cloth: mesh.extra_cull_margin=.08
	return piece

func _place(key,side,at,turn):
	var node=_model(key,side)
	var parent=tents if key.begins_with("C") else self
	parent.add_child(node)
	node.transform=Transform3D(Basis(Vector3.UP,turn),at)
	var shift=3.*side if parent==tents else 1.5
	posts.append([node,at.x,shift])
	var points=PINS[key]
	for name in points:
		var mount=node.transform*points[name]
		if name.begins_with("fire"):
			beacons.append(mount)
			mounts.append([mount.x,shift])
		if name=="banner" and key in ["W05","W06","C06"]:
			battlements.append({point=mount,team=side,flag=null,x=mount.x,shift=shift})
	return node

func build(view):
	models=view.models
	add_child(tents)
	tents.hide()
	for race in RACES:
		var key="B_"+race
		var spec=PINS[key].duplicate()
		spec.height=models.manifest[spec.body].height
		models.uniforms[key]=spec
		models.templates[key]=load(PATH+key+".glb")
		models.available[key]=[]
	# Join the walls on their snap points, including the two returns.
	var span=["W03","W02","W05","W01","W06","W01","W04","W01","W06","W01","W05","W02","W03"]
	var joint=Vector3(4.-6.5*1.28,0.,-.425-.64)
	for i in span.size():
		var key=span[i]
		var spin=-PI*.5 if i==0 else 0.
		var at=joint-Basis(Vector3.UP,spin)*PINS[key].snap_l
		var wall=_place(key,int(i>6),at,spin)
		joint=wall.transform*PINS[key].snap_r
	for team in 2:
		var face=1.-2.*team
		var edge=8.*team
		# A clear lane along the grid and room around the road's braziers.
		for unit in [["C06",.405,.285],["C02",.49,1.017],["C03",.663,1.975],
				["C04",.665,3.035],["C01",.554,4.01],["C05",.63,5.]]:
			_place(unit[0],team,Vector3(edge-face*unit[1],.0,unit[2]),face*1.05)

func dress(site):
	reset()
	# Only the training field uses the old camp kit.
	walls=site.land==""
	for item in posts: item[0].visible=walls

func set_arena(wide:bool):
	reset()
	for item in posts: item[0].position.x=item[1]+(item[2] if wide else 0.)
	for b in battlements: b.point.x=b.x+(b.shift if wide else 0.)
	for i in beacons.size():
		beacons[i].x=mounts[i][0]+(mounts[i][1] if wide else 0.)

func _flag(race,level,team):
	var code="F_"+race+str(level)
	var key=code+str(team)
	if not pool.has(key): pool[key]=[]
	var flag
	if pool[key].is_empty():
		flag=_model(code,team)
		add_child(flag)
		flag.set_meta("key",key)
	else:
		flag=pool[key].pop_back()
	flag.show()
	return flag

func _return_flag(flag):
	flag.hide()
	pool[flag.get_meta("key")].append(flag)

func place_standard(unit,group,at:Vector2):
	var race=unit.id.left(1)
	if standards.size()>=LIMIT or group.kind=="king" or group.live<3: return
	if not RACES.contains(race) or unit.get("airborne",false): return
	var level=3 if unit.tier>=5 else (2 if unit.tier>=3 else 1)
	var flag=_flag(race,level,group.team)
	var dir=1.-2.*group.team
	flag.transform=Transform3D(Basis(Vector3.UP,PI*group.team),Vector3(at.x-.047*dir,.016,at.y-.049))
	standards.append(flag)

func clear_standards():
	for flag in standards: _return_flag(flag)
	standards.clear()

func _crests(sim):
	# A king's banner has priority over the first visible formation.
	var teams=["",""]
	for s in sim.alive:
		var race=s.u.id.left(1)
		if not RACES.contains(race): continue
		if teams[s.team]=="" or s.u.tier==0: teams[s.team]=race
	for b in battlements:
		if not walls: break
		var race=teams[b.team]
		if colors[b.team]==race: continue
		if b.flag: _return_flag(b.flag)
		b.flag=null
		if not race: continue
		b.flag=_flag(race,3,b.team)
		b.flag.transform=Transform3D(Basis(Vector3.UP,PI*b.team),b.point)
	colors=teams

func _candidate(s):
	if not s.group.has("id") or s.group.get("kind")=="king" or not RACES.contains(s.u.id.left(1)): return
	var group=s.group.id
	if lowering.has(group): return
	var prev=carriers.get(group,-1)
	if s.group.get("live",0)<3 and prev!=s.id: return
	if prev==s.id:
		chosen[group]=s
		return
	var old=chosen.get(group)
	if old:
		if old.id==prev: return
		var aim=Vector2(1.-2.*s.team,.36)
		if (s.pos-old.pos).dot(aim)>=0.: return
	chosen[group]=s

func _assign(s,detail):
	var race=s.u.id.left(1)
	var level=3 if s.u.tier>=5 else (2 if s.u.tier>=3 else 1)
	var skin=detail and not s.u.has("stature") and s.u.route in FOOT and s.u.id!="O15"
	if skin: models.bearers[s.id]="B_"+race
	if flags.has(s.id): return
	var flag=_flag(race,level,s.team)
	flags[s.id]={node=flag,skin=skin}

func select_ranks(sim,detail):
	if sim.tick<last or skinned!=detail: reset()
	if sim.tick==last: return
	skinned=detail
	last=sim.tick
	if colors[0]=="" or colors[1]=="": _crests(sim)
	chosen.clear()
	places.clear()
	lowering.clear()
	# The old bearer keeps the only flag until the pole has come down.
	for id in flags:
		var member=sim.soldiers[id]
		if flags[id].skin and member.hp<=0 and member.death>=0:
			if (sim.tick-member.death)*sim.dt<PINS["B_"+member.u.id.left(1)].seconds.Death:
				lowering[member.group.id]=true
	for s in sim.alive:
		if s.hp>0 and not s.airborne: _candidate(s)
	# Reserve persistent bearers first. Crowding must not swap a soldier's
	# entire appearance back and forth as adjacent ranks pass each other.
	var old=carriers
	carriers={}
	models.bearers.clear()
	for stable in [true,false]:
		for id in chosen:
			if carriers.size()+lowering.size()>=LIMIT: break
			var s=chosen[id]
			if (old.get(id,-1)==s.id)!=stable: continue
			var cell=Vector2i((s.pos*2.25).floor())
			if not stable and places.has(cell): continue
			places[cell]=true
			carriers[id]=s.id
			_assign(s,detail)
	for id in flags.keys():
		var item=flags[id]
		var s=sim.soldiers[id]
		if carriers.get(s.group.id,-1)==id: continue
		if item.skin and s.hp<=0 and lowering.has(s.group.id):
			models.bearers[id]="B_"+s.u.id.left(1)
			continue
		_return_flag(item.node)
		flags.erase(id)

func present(sim,time):
	for mat in timers: mat.set_shader_parameter("seconds",time)
	for id in flags:
		var marker=flags[id]
		var s=sim.soldiers[id]
		var flag=marker.node
		var who=models.used.get(id)
		if marker.skin and who and who.has("standard"):
			# The GLB flag is already in grid units. Strip the rig scale
			# from the socket's axes, keeping the scaled hand position.
			var bone=who.rig.get_bone_global_pose(who.standard)
			var grip=who.rig.global_transform*bone
			var axes=(grip.basis*who.rest_inverse).orthonormalized()
			flag.transform=Transform3D(axes,grip.origin-axes.y*who.meta.depth)
		else:
			var at=models.displayed(s)
			var dir=1.-2.*s.team
			var lift=.01*sin(16.*time+id) if s.moving else 0.
			flag.transform=Transform3D(Basis(Vector3.UP,PI*s.team),Vector3(at.x-.047*dir,.016+lift,at.y-.049))

func reset():
	clear_standards()
	for item in flags.values(): _return_flag(item.node)
	for b in battlements:
		if b.flag: _return_flag(b.flag)
		b.flag=null
	for mat in timers: mat.set_shader_parameter("seconds",0.)
	colors=["",""]
	last=-1
	flags.clear()
	lowering.clear()
	chosen.clear()
	carriers.clear()
	models.bearers.clear()
