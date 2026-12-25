extends RefCounted
# Compile each moving limb to a single vertex-coloured mesh, once per species.
# All animation tracks are local; world position, speed and damage belong to Battle.
const Coast=preload("beast_coast.gd")
const Peaks=preload("beast_peaks.gd")
var parts={}
var hinges={}
var bounds=AABB()
var first=true
var cube=BoxMesh.new().get_mesh_arrays()
var species=""
var flying=false
var lift=0.0
var span=1.0
var origin=Vector3.ZERO
var material=StandardMaterial3D.new()

func pivot(part,x,y,z):
	hinges[part]=Vector3(x,y,z)

func box(x,y,z,w,h,d,hex,part="body",pitch=0.0,yaw=0.0,roll=0.0):
	var rotation=Basis.from_euler(Vector3(pitch,yaw,roll)*PI/180.0)
	var center=Vector3(x,y,z)
	var size=Vector3(w,h,d)
	var local=Transform3D(rotation,center)*AABB(-size*.5,size)
	bounds=local if first else bounds.merge(local)
	first=false
	if not parts.has(part): parts[part]=[]
	parts[part].append([rotation,center,size,Color(hex)])

func compile_mesh(part,hinge):
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_alpha=false
	for block in parts[part]:
		if block[3].a<.99: has_alpha=true
		st.set_color(block[3])
		for idx in cube[Mesh.ARRAY_INDEX]:
			st.set_normal(block[0]*cube[Mesh.ARRAY_NORMAL][idx])
			st.add_vertex((block[0]*(cube[Mesh.ARRAY_VERTEX][idx]*block[2])+block[1]-hinge)/span)
	var mat=material
	if has_alpha:
		mat=material.duplicate()
		mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	st.set_material(mat)
	st.index()
	return st.commit()

func track(clip,path,type):
	var index=clip.add_track(type)
	clip.track_set_path(index,NodePath(path))
	return index

func animate(name,length,rig):
	var clip=Animation.new()
	clip.length=length
	if name=="Move": clip.loop_mode=Animation.LOOP_LINEAR
	var root_track=track(clip,"Rig",Animation.TYPE_POSITION_3D)
	var rot_track=track(clip,"Rig",Animation.TYPE_ROTATION_3D)
	var tracks={}
	for part in parts:
		tracks[part]=track(clip,"Rig/"+part,Animation.TYPE_ROTATION_3D)
	for frame in 17:
		var f=frame/16.0
		var t=f*length
		var wave=sin(TAU*f)
		var bob=sin(PI*f)*sin(PI*f)
		var strike=clampf(1.0-absf(f-.375)*3.2,0,1)
		var wind=clampf(1.0-absf(f-.1875)*5.333,0,1)
		var fall=smoothstep(.0,.86,f)
		var pos=Vector3.UP*lift
		var angle=Vector3.ZERO
		if name=="Move":
			pos.y+=bob*(.072 if flying else .017)
			angle.z=wave*(.036 if flying else .025)
			if species=="N08": pos.y+=bob*.065
			if species=="N02": angle.y=wave*.12
		elif name=="Attack":
			pos.z=.11*strike-.045*wind
			pos.y+=.04*wind-.025*strike
			angle.x=.12*strike-.08*wind
		else:
			pos.y=lerpf(lift,-.1,fall)
			angle.z=1.30*fall
			pos.x=.13*fall
		clip.position_track_insert_key(root_track,t,pos)
		clip.rotation_track_insert_key(rot_track,t,Quaternion.from_euler(angle))
		for part in parts:
			var r=Vector3.ZERO
			var sign_x=-1.0 if part.ends_with("_l") or part.begins_with("l") else 1.0
			if part in ["lf","rf","lb","rb"]:
				var diagonal=1.0 if part in ["lf","rb"] else -1.0
				if name=="Move": r.x=wave*diagonal*(.16 if species in ["N01","N03"] else .36)
				elif name=="Death": r.x=-fall*.68
				elif part.ends_with("f"): r.x=-strike*.28
			elif part in ["wing_l","wing_r"]:
				if species=="N01":
					r.y=-sign_x*(wave*.08 if name=="Move" else strike*.62-wind*.20)
				else:
					r.z=sign_x*(wave*.43 if name=="Move" else (wind*.55-strike*.45 if name=="Attack" else -fall*.53))
			elif part=="tail":
				r.y=wave*.24 if name=="Move" else 0.0
				if name=="Attack": r.x=strike*(.72 if species=="N03" else -.28)
			elif part=="head":
				r.x=wave*.06 if name=="Move" else (.35*fall if name=="Death" else -.15*wind+.22*strike)
			elif part=="jaw" and name=="Attack": r.x=.47*strike
			clip.rotation_track_insert_key(tracks[part],t,Quaternion.from_euler(r))
	return clip

func create(code,meta):
	species=code
	flying=code in ["N02","N06","N11"]
	lift=.12 if flying else 0.0
	if code<"N06": Coast.build(self,code)
	else: Peaks.build(self,code)
	if first: return null
	span=bounds.size[bounds.get_longest_axis_index()]
	origin=bounds.get_center()
	origin.y=bounds.position.y
	var root=Node3D.new()
	root.name=code
	var rig=Node3D.new()
	rig.name="Rig"
	root.add_child(rig)
	rig.owner=root
	material.vertex_color_use_as_albedo=true
	material.vertex_color_is_srgb=true
	material.roughness=.88
	for part in parts:
		var center=Vector3.ZERO
		for block in parts[part]: center+=block[1]
		var hinge=hinges.get(part,center/parts[part].size())
		var limb=MeshInstance3D.new()
		limb.name=part
		limb.mesh=compile_mesh(part,hinge)
		limb.position=(hinge-origin)/span
		rig.add_child(limb)
		limb.owner=root
	var player=AnimationPlayer.new()
	player.name="AnimationPlayer"
	root.add_child(player)
	player.owner=root
	var library=AnimationLibrary.new()
	for action in meta.seconds: library.add_animation(action,animate(action,meta.seconds[action],rig))
	player.add_animation_library("",library)
	meta.height=bounds.size.y/span+lift
	var scene=PackedScene.new()
	var error=scene.pack(root)
	root.free()
	return scene if error==OK else null
