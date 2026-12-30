extends Node3D

# A wall figure owns one private rig. It never enters the field model pool,
# soldier arrays, health bars, deployment cells or victory counts.
const Batch=preload("landscape_mesh.gd")
const SEEDS=54
var models
var figure={}
var staff=MeshInstance3D.new()
var glow=OmniLight3D.new()
var sparks=MultiMesh.new()
var tint:Color
var direction:float
var palm:int
var start:Vector3
var last_cast=-1

func _ready():
	hide()
	add_child(staff)
	add_child(glow)
	glow.omni_range=.95
	var shape=SphereMesh.new()
	shape.radius=1.
	shape.height=2.
	shape.radial_segments=8
	shape.rings=5
	var m=StandardMaterial3D.new()
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo=true
	shape.material=m
	sparks.transform_format=MultiMesh.TRANSFORM_3D
	sparks.use_colors=true
	sparks.instance_count=SEEDS
	sparks.visible_instance_count=0
	sparks.mesh=shape
	var cloud=MultiMeshInstance3D.new()
	cloud.multimesh=sparks
	cloud.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cloud)

func _branch():
	# The thorn guard keeps the diadem, braid and cape. A flowering stave
	# replaces the spear on this one instance, anchored to the right palm.
	var wood=Batch.new()
	wood.cone(Vector2.ZERO,-.34,.014,.017,.62,Color("835326"),7)
	for y in [-.29,.112,.235]:
		wood.cone(Vector2.ZERO,y,.024,.026,.028,Color("eab358"),8)
	for i in 5:
		var q=Vector2.from_angle(i*TAU/5.)*.046
		wood.cone(q,.239,.018,0.,.111,Color("89d65d"),6)
	wood.cone(Vector2.ZERO,.256,.018,.045,.058,Color("6ed87a"),6)
	wood.cone(Vector2.ZERO,.314,.045,0.,.103,Color("9dffcb"),6)
	var mat=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.roughness=.7
	staff.mesh=wood.commit(mat)

func station(site,at:Vector3):
	if not figure.is_empty():
		remove_child(figure.node)
		figure.node.queue_free()
		figure={}
	var nature=site.spell=="M05"
	var code="E53" if nature else "U25"
	if not models.prepare(code): return
	var actor=models.templates[code].instantiate()
	add_child(actor)
	var rig=actor.find_child("Skeleton3D",true,false)
	var player=actor.find_child("AnimationPlayer",true,false)
	var info=models.manifest[code]
	player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	figure={node=actor,player=player,rig=rig,meta=info,code=code,
		meshes=actor.find_children("*","MeshInstance3D",true,false)}
	staff.visible=nature
	if nature:
		for part in figure.meshes:
			if part.name.ends_with("_ThornSpear"): part.hide()
		if not staff.mesh: _branch()
		palm=rig.find_bone("Hand.R")
	else:
		models.attach_weapon(figure)
	direction=1.-2.*site.defender
	actor.position=at
	actor.scale=Vector3.ONE*(.757/info.height)
	actor.rotation.y=deg_to_rad(info.yaw)-atan2(.36,direction)
	tint=Color("7bff9a") if nature else Color("66dcff")
	glow.light_color=tint
	last_cast=-1
	player.play("Attack")
	show()
	rest()

func stand_by(t:float):
	if not figure.is_empty():
		_pose(figure.meta.hit*(.08+.058*sin(t*1.91)),0.)

func rest():
	if figure.is_empty(): return
	_pose(0.,0.)
	glow.hide()
	sparks.visible_instance_count=0

func _pose(t:float,charge:float)->Vector3:
	figure.player.seek(t,true)
	if staff.visible:
		var hand=figure.rig.global_transform*figure.rig.get_bone_global_pose(palm)
		staff.position=to_local(hand.origin)
		staff.rotation.z=-direction*(.19+.61*charge)
		return staff.position+staff.basis.y*.355
	if figure.has("weapon"): figure.weapon.set_shader_parameter("charge",charge)
	return to_local(models.pin_position(figure,"release_pin",figure.node.global_position+Vector3.UP*.45))

func _spark(index:int,p:Vector3,r:float,alpha:float,white:float):
	sparks.set_instance_transform(index,Transform3D(Basis.from_scale(Vector3.ONE*r),p))
	sparks.set_instance_color(index,Color(tint.lerp(Color.WHITE,white),alpha))

func present(site,time:float,dt:float,effects:bool):
	if figure.is_empty(): return
	var hit=figure.meta.hit
	var age=time-site.cast.tick*dt if not site.cast.is_empty() else INF
	var until=site.next_tick*dt-time
	var sample=0.
	if age>=0. and age<figure.meta.seconds.Attack-hit:
		sample=hit+age
	elif until>=0. and until<hit:
		sample=hit-until
	var charge=clampf(sample/hit,0.,1.) if sample<hit else maxf(0.,1.-age/.32)
	var tip=_pose(sample,charge)
	if not effects:
		glow.hide()
		sparks.visible_instance_count=0
		return
	glow.show()
	glow.position=tip
	glow.light_energy=.36+charge*1.28
	_spark(0,tip,.028+.042*charge,.64,.54)
	_spark(1,tip,.076+.093*charge,.10+.09*charge,.0)
	var count=2
	if charge>0.:
		for i in 16:
			var a=i*2.4+time*6.3
			var f=fposmod(time*1.8+i*.618,1.)
			var offset=Vector3(sin(a),f-.69,cos(a))*(.31-.24*f)
			_spark(count,tip+offset,.006+.008*f,charge*.82,.26)
			count+=1
	if age>=0. and age<.39:
		if last_cast!=site.cast.tick:
			# Sample the release joint once, even if a fast frame skipped it.
			start=_pose(hit,1.)
			_pose(sample,charge)
			last_cast=site.cast.tick
		var end=Vector3(site.cast.point.x,.21,site.cast.point.y)
		var axis=(end-start).normalized()
		var cross_dir=axis.cross(Vector3.UP).normalized()
		# Consecutive segments share endpoints so a long cast never breaks
		# into disconnected dots, even when the target is on the far edge.
		var prior=start
		for i in 36:
			var f=float(i)/35.
			var u=clampf(age/.23-f*.61,0.,1.)
			var phase=u*16.+age*5.
			var p=start.lerp(end,u)+Vector3.UP*(.39*sin(PI*u))
			p+=(cross_dir*cos(phase)+Vector3.UP*sin(phase))*sin(PI*u)*.074
			if i==0:
				if u<1.:
					_spark(count,p,.054,.94,.68)
					count+=1
			else:
				var ray=p-prior
				if ray.length_squared()>.000001:
					var r=.004+.029*pow(1.-f,1.48)
					var stretch=Vector3(r,r,ray.length()*.71)
					var facing=Basis.looking_at(ray,Vector3.UP)
					sparks.set_instance_transform(count,Transform3D(facing*Basis.from_scale(stretch),p.lerp(prior,.5)))
					sparks.set_instance_color(count,Color(tint.lerp(Color.WHITE,.33*(1.-f)),.85*(1.-f)))
					count+=1
			prior=p
	sparks.visible_instance_count=count
