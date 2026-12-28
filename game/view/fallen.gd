extends Node3D
# The caller passes a confirmed death once the animated actor has left the
# field. The static batches never own that actor or its simulation record.
const BODY_MAX=24
const GEAR_MAX=32
const BODY_CELL=3
const GEAR_CELL=5
const RETIRE=.30
const WEAPONS={
	"Shield":3, "RoundShield":3, "TowerShield":3, "Sword":1, "Falchion":1,
	"Pike":3, "Lance":3, "Halberd":3, "Greataxe":3, "VertebraPike":3, "ThornSpear":3,
	"Crossbow":2, "HuntingBow":2, "Longbow":2, "HornBow":2, "BoneBow":2,
	"Warhammer":2, "StormStaff":2, "IronboundLog":2, "Glaive":2, "ReapingBlade":2,
	"TwinAxes":1, "PairedSabres":1, "Daggers":1, "Chakrams":1, "Sling":1
}
const PAIRS=["TwinAxes","PairedSabres","Daggers","Chakrams"]
# Rigid binds in the supplied one-piece air rigs. Keep the original atlas,
# extracting only the broken weapon, drum, rudder, wing or bell rim.
const WRECK={"H94":"Bow","HA4":"Rudder_L","O94":"Axe_R","OA4":"Drum",
	"E94":"Wing_L","EA4":"Wing_R","U94":"Wing_R","UA4":"Bell"}
var bodies=[]
var equipment=[]
var _models
var _templates={}
var _batches={}
var _shield_face={}
var _shadows:MultiMesh
var _shader=Shader.new()
var _dirty=false
var _dim=false
var _clock=0.

func setup(models):
	_models=models
	if _shadows: return
	_shader.code="""
shader_type spatial;
render_mode unshaded, depth_prepass_alpha, cull_disabled;
uniform sampler2D atlas : source_color, hint_default_white, filter_nearest;
uniform bool linear_paint = true;
varying float opacity;
varying float lightness;
void vertex() {
	opacity = INSTANCE_CUSTOM.r;
	vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	lightness = .62 + .54 * max(0.,dot(n,normalize(vec3(-.65,1.,.4))));
}
void fragment() {
	vec3 paint = COLOR.rgb;
	if (linear_paint && OUTPUT_IS_SRGB) paint = pow(paint, vec3(1.0/2.2));
	vec3 rgb = texture(atlas,UV).rgb * paint;
	float luma = dot(rgb,vec3(.21,.72,.07));
	ALBEDO = mix(rgb,vec3(luma),.17)*.94*lightness;
	ALPHA = opacity;
}
"""
	var mat=ShaderMaterial.new()
	mat.shader=Shader.new()
	mat.render_priority=-5
	mat.shader.code="""
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;
varying float opacity;
void vertex() { opacity = INSTANCE_CUSTOM.r; }
void fragment() {
	float d = length((UV-.5)*2.);
	ALBEDO = vec3(.016,.011,.027);
	ALPHA = .72*opacity*(1.-smoothstep(.22,1.,d));
}
"""
	var pad=PlaneMesh.new()
	pad.size=Vector2.ONE
	pad.material=mat
	_shadows=_batch(pad,BODY_MAX+GEAR_MAX)

func _batch(mesh:Mesh,capacity:int)->MultiMesh:
	var batch=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_custom_data=true
	batch.use_colors=true
	batch.mesh=mesh
	batch.instance_count=capacity
	batch.visible_instance_count=0
	var node=MultiMeshInstance3D.new()
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.multimesh=batch
	add_child(node)
	return batch

func reset():
	bodies.clear()
	equipment.clear()
	_shield_face.clear()
	for batch in _batches.values(): batch.visible_instance_count=0
	if _shadows: _shadows.visible_instance_count=0
	_clock=0.
	_dim=false
	_dirty=false

# A single unskinned surface per item. All sections of each supplied unit
# share one atlas, including helmet, horns, shoulder armour and cape.
class Shape:
	var points=PackedVector3Array()
	var normals=PackedVector3Array()
	var colors=PackedColorArray()
	var uv=PackedVector2Array()
	var indices=PackedInt32Array()

	func add(arrays:Array,bind:int=-1):
		var offset=points.size()
		var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var order:PackedInt32Array
		if arrays[Mesh.ARRAY_INDEX]!=null:
			order=arrays[Mesh.ARRAY_INDEX]
		else:
			for i in vertices.size(): order.append(i)
		if bind<0:
			for index in order: indices.append(index+offset)
			points.append_array(vertices)
			normals.append_array(arrays[Mesh.ARRAY_NORMAL])
			colors.append_array(arrays[Mesh.ARRAY_COLOR])
			if arrays[Mesh.ARRAY_TEX_UV]!=null: uv.append_array(arrays[Mesh.ARRAY_TEX_UV])
			return
		# Paired blades are separate rigid pieces in a single surface, each
		# bound to its own hand. Split using the real bind, not world position.
		var bones:PackedInt32Array=arrays[Mesh.ARRAY_BONES]
		var stride=int(bones.size()/vertices.size())
		var remap=PackedInt32Array()
		remap.resize(vertices.size())
		remap.fill(-1)
		for i in vertices.size():
			if bones[i*stride]!=bind: continue
			remap[i]=points.size()
			points.append(vertices[i])
			normals.append(arrays[Mesh.ARRAY_NORMAL][i])
			colors.append(arrays[Mesh.ARRAY_COLOR][i] if arrays[Mesh.ARRAY_COLOR]!=null else Color.WHITE)
			uv.append(arrays[Mesh.ARRAY_TEX_UV][i])
		for i in range(0,order.size(),3):
			if remap[order[i]]<0 or remap[order[i+1]]<0 or remap[order[i+2]]<0: continue
			for j in 3: indices.append(remap[order[i+j]])

	func fracture(code:String):
		lay_flat()
		if code not in ["H94","O94","UA4","U94","OA4"]: return
		# Break the bind across its long axis. Keep triangles on one side
		# of the fracture line, including torn edges at its seam.
		var bounds=AABB(points[0],Vector3.ZERO)
		for p in points: bounds=bounds.expand(p)
		var edge=bounds.position.x+bounds.size.x*(.48 if code=="UA4" else .24)
		var keep=PackedInt32Array()
		for j in range(0,indices.size(),3):
			var center=(points[indices[j]]+points[indices[j+1]]+points[indices[j+2]])/3.
			if center.x+center.z*.21<edge: continue
			for k in 3: keep.append(indices[j+k])
		if keep.size()>=3: indices=keep

	func build(mat:Material)->ArrayMesh:
		var arrays=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=points
		arrays[Mesh.ARRAY_NORMAL]=normals
		arrays[Mesh.ARRAY_COLOR]=colors
		if uv.size()==points.size(): arrays[Mesh.ARRAY_TEX_UV]=uv
		if not indices.is_empty(): arrays[Mesh.ARRAY_INDEX]=indices
		var mesh=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		mesh.surface_set_material(0,mat)
		return mesh

	# Orient the long axis in X and the thinnest axis in Y. A shield can
	# land face up or down even if its original bind pose was tilted.
	func lay_flat():
		var center=Vector3.ZERO
		for point in points: center+=point
		center/=points.size()
		var covariance=Basis.from_scale(Vector3.ONE*.00001)
		for point in points:
			var p=point-center
			covariance.x+=p*p.x
			covariance.y+=p*p.y
			covariance.z+=p*p.z
		var inverse=covariance.inverse()
		var axis=Vector3(1,.72,.31)
		var normal=Vector3(.11,.42,1)
		for i in 12:
			axis=(covariance*axis).normalized()
			normal=(inverse*normal).normalized()
		var across=axis.cross(normal).normalized()
		if across.is_zero_approx(): return
		var flat=Basis(axis,across.cross(axis),across).transposed()
		points=Transform3D(flat,Vector3.ZERO)*points
		normals=Transform3D(flat,Vector3.ZERO)*normals

# Read the Death key directly from the skeleton, independent of renderer
# update order. This runs once per template, never once per visible corpse.
func _freeze(part:MeshInstance3D,root:Node3D,arrays:Array):
	var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var n:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	var local=root.global_transform.affine_inverse()
	if part.skin==null:
		var pose=local*part.global_transform
		arrays[Mesh.ARRAY_VERTEX]=pose*v
		arrays[Mesh.ARRAY_NORMAL]=Transform3D(pose.basis,Vector3.ZERO)*n
		return
	var rig:Skeleton3D=part.get_node(part.skeleton)
	var skin=part.skin
	var matrices:Array[Transform3D]=[]
	for i in skin.get_bind_count():
		var bone=rig.find_bone(skin.get_bind_name(i)) if skin.get_bind_name(i)!=&"" else skin.get_bind_bone(i)
		matrices.append(local*rig.global_transform*rig.get_bone_global_pose(bone)*skin.get_bind_pose(i))
	var joints:PackedInt32Array=arrays[Mesh.ARRAY_BONES]
	var weights:PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
	var stride=int(joints.size()/v.size())
	for i in v.size():
		var key=i*stride
		var m=matrices[joints[key]]
		var p=m*v[i]
		var normal=m.basis*n[i]
		if weights[key]<.999:
			p*=weights[key]
			normal*=weights[key]
			for j in range(key+1,key+stride):
				if weights[j]<=0.: continue
				m=matrices[joints[j]]
				p+=m*v[i]*weights[j]
				normal+=m.basis*n[i]*weights[j]
		v[i]=p
		n[i]=normal.normalized()
	arrays[Mesh.ARRAY_VERTEX]=v
	arrays[Mesh.ARRAY_NORMAL]=n

func prepare(code:String):
	if _templates.has(code): return
	if not _models.prepare(code): return
	var root=_models.templates[code].instantiate()
	root.hide()
	add_child(root)
	var player:AnimationPlayer=root.find_child("AnimationPlayer",true,false)
	player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	player.play("Death")
	player.seek(player.get_animation("Death").length-.001,true)
	var rig:Skeleton3D=root.find_child("Skeleton3D",true,false)
	if rig: rig.force_update_all_bone_transforms()
	var body=Shape.new()
	var weapons={}
	var mat=ShaderMaterial.new()
	mat.shader=_shader
	mat.render_priority=-3
	mat.set_shader_parameter("linear_paint",_models.manifest[code].get("source")!="procedural")
	for part in root.find_children("*","MeshInstance3D",true,false):
		var key=String(part.name).trim_prefix(code+"_")
		if key=="FangEdges": key="TwinAxes"
		if key=="Starbow": key="Longbow"
		for i in part.mesh.get_surface_count():
			var source=part.get_active_material(i)
			if source is BaseMaterial3D and source.albedo_texture:
				mat.set_shader_parameter("atlas",source.albedo_texture)
			var arrays=part.mesh.surface_get_arrays(i)
			if WRECK.has(code):
				var skin=part.skin
				if not skin: continue
				var skeleton=part.get_node(part.skeleton)
				for bind in skin.get_bind_count():
					var label=skin.get_bind_name(bind)
					if label==&"": label=skeleton.get_bone_name(skin.get_bind_bone(bind))
					if String(label)==WRECK[code]: body.add(arrays,bind)
				continue
			if not WEAPONS.has(key):
				_freeze(part,root,arrays)
				body.add(arrays)
			elif key in PAIRS:
				var binds:PackedInt32Array=arrays[Mesh.ARRAY_BONES]
				var stride=int(binds.size()/arrays[Mesh.ARRAY_VERTEX].size())
				var hands=[]
				for j in range(0,binds.size(),stride):
					if not hands.has(binds[j]): hands.append(binds[j])
				for bind in hands:
					var id=key+"."+str(bind)
					if not weapons.has(id): weapons[id]=Shape.new()
					weapons[id].add(arrays,bind)
			else:
				if not weapons.has(key): weapons[key]=Shape.new()
				weapons[key].add(arrays)
	root.free()
	if WRECK.has(code):
		if body.points.is_empty() or body.indices.is_empty(): return
		body.fracture(code)
		_templates[code]={fragment=body.build(mat)}
		return
	var parts=[]
	for id in weapons:
		var shape=weapons[id]
		if shape.points.is_empty(): continue
		shape.lay_flat()
		var kind=id.get_slice(".",0)
		parts.append({mesh=shape.build(mat),kind=kind,priority=WEAPONS[kind]})
	_templates[code]={body=body.build(mat),gear=parts}

func _placement(mesh:Mesh,at:Vector3,yaw:float,scale_factor:float,flip:bool,body:bool):
	var axis=Basis(Vector3.UP,yaw)
	var size=Vector3.ONE*scale_factor
	size.y*=.76 if body else .86
	var tilt=Basis.from_scale(size)
	if flip: tilt*=Basis(Vector3.RIGHT,PI)
	var bounds=Transform3D(tilt,Vector3.ZERO)*mesh.get_aabb()
	var pivot=bounds.get_center()
	pivot.y=bounds.position.y
	var transform_3d=Transform3D(axis*tilt,at-axis*pivot)
	var shadow_size=Vector3(bounds.size.x*1.16,1.,bounds.size.z*1.12+.015)
	var shadow=Transform3D(axis*Basis.from_scale(shadow_size),Vector3(at.x,.0026,at.z))
	return {mesh=mesh,pose=transform_3d,shadow=shadow,cell=Vector2i(floori(at.x),floori(at.z)),
		point=at,born=_clock,kind="",priority=0,pending=null,fade=0.}

# Retiring items stay in their original slots and still occupy their cell.
# Reserve incoming cells as well, so simultaneous retirements cannot oversell
# a vacancy. A burst can omit secondary props rather than building a queue.
func _offer(pool:Array,item:Dictionary,body:bool):
	var cap=BODY_MAX if body else GEAR_MAX
	var local_cap=BODY_CELL if body else GEAR_CELL
	var density={}
	var duplicates={}
	for prev in pool:
		density[prev.cell]=density.get(prev.cell,0)+1
		duplicates[prev.kind]=duplicates.get(prev.kind,0)+1
		if prev.pending and prev.pending.cell!=prev.cell:
			var incoming=prev.pending.cell
			density[incoming]=density.get(incoming,0)+1
	var local_full=density.get(item.cell,0)>=local_cap
	if not local_full and pool.size()<cap:
		pool.append(item)
		_dirty=true
		return
	var cost=INF
	var pick=null
	for prev in pool:
		if prev.pending or _clock-prev.born<RETIRE: continue
		if local_full and prev.cell!=item.cell: continue
		if not body and prev.priority>item.priority and duplicates[prev.kind]==1: continue
		var rank=prev.born*.001-density[prev.cell]*3.
		if body:
			if prev.point.distance_squared_to(item.point)<.018: rank-=2.
		else:
			rank+=prev.priority*3.-mini(duplicates[prev.kind],5)
		if rank<cost:
			cost=rank
			pick=prev
	if pick!=null:
		pick.pending=item
		pick.fade=RETIRE
		_dirty=true

func drop(s,at:Vector3,direction:Vector2,seed_value:int):
	var code:String=s.u.id
	if code.begins_with("U6"): return # Wraiths disperse as ash.
	prepare(code)
	if not _templates.has(code): return
	var rng=RandomNumberGenerator.new()
	rng.seed=seed_value
	var kit=_templates[code]
	var meta=_models.manifest[code]
	var axis=direction if not direction.is_zero_approx() else -s.facing
	var yaw=PI-axis.angle()+deg_to_rad(meta.yaw)+rng.randf_range(-.62,.62)
	at.y=.0036
	var flip=rng.randf()<.40
	if kit.has("fragment"):
		var fragment=_placement(kit.fragment,at,yaw,1.,flip,false)
		fragment.kind=WRECK[code]
		fragment.priority=2
		_offer(equipment,fragment,false)
		return
	# Widen the low, prone silhouette slightly to read at the 56° overview.
	var scale_factor=meta.scale*(1.12 if not code.begins_with("N") else 1.)
	var pose=_placement(kit.body,at,yaw,scale_factor,flip,true)
	_offer(bodies,pose,true)
	var side=1 if rng.randi()%2==0 else -1
	for i in mini(2,kit.gear.size()):
		var gear=kit.gear[i]
		var angle=yaw+rng.randf_range(-.58,.58)
		var box=gear.mesh.get_aabb()
		# Account for the tip of a slanting lance, not just the haft.
		var span=absf(sin(angle-yaw))*box.size.x+absf(cos(angle-yaw))*box.size.z
		var spacing=(kit.body.get_aabb().size.z+span)*scale_factor*.5+rng.randf_range(.009,.036)
		var offset=Vector3(rng.randf_range(-.084,.084),0,side*spacing)
		var p=at+Basis(Vector3.UP,yaw)*offset
		side=-side
		if p.x<0. or p.x>=8. or p.z<0. or p.z>=6.: continue
		if rng.randf()<.5: angle+=PI
		var underside=rng.randf()<.5
		if gear.kind.ends_with("Shield"):
			underside=not _shield_face.get(gear.kind,underside)
			_shield_face[gear.kind]=underside
		var piece=_placement(gear.mesh,p,angle,scale_factor,underside,false)
		piece.kind=gear.kind
		piece.priority=gear.priority
		_offer(equipment,piece,false)

func _put(batch:MultiMesh,xform:Transform3D,alpha:float):
	var i=batch.visible_instance_count
	batch.set_instance_transform(i,xform)
	batch.set_instance_color(i,Color.WHITE)
	batch.set_instance_custom_data(i,Color(alpha,0,0))
	batch.visible_instance_count=i+1

func advance(delta:float,dim:bool):
	_clock+=delta
	if _dim!=dim:
		_dim=dim
		_dirty=true
	if not _dirty: return
	_dirty=false
	for batch in _batches.values(): batch.visible_instance_count=0
	_shadows.visible_instance_count=0
	for pool in [bodies,equipment]:
		for i in pool.size():
			var item=pool[i]
			var alpha=.45 if dim else 1.
			if item.pending:
				item.fade-=delta
				if item.fade<=0.:
					item=item.pending
					item.born=_clock
					pool[i]=item
				else:
					alpha*=item.fade/RETIRE
					_dirty=true
			var mesh=item.mesh
			if not _batches.has(mesh):
				_batches[mesh]=_batch(mesh,BODY_MAX if item.kind=="" else GEAR_MAX)
			_put(_batches[mesh],item.pose,alpha)
			_put(_shadows,item.shadow,alpha)
