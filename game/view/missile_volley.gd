extends Node3D

# Presentation-only snapshots indexed by the launch, never by a pooled
# projectile object. Ordinary arrows and the four socketed hero weapons
# retain their own renderers.
const Style=preload("strike_style.gd")
const Shape=preload("missile_mesh.gd")
var batches={}
var live={}
var next_live={}
var sectors={}
var tails=ImmediateMesh.new()
var trail_material=StandardMaterial3D.new()
var writing=false
var rendered=false

class Batch extends MultiMeshInstance3D:
	var count=0
	var demand=0

	func _init(form:String,tint:Color):
		cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ink=StandardMaterial3D.new()
		ink.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		ink.vertex_color_use_as_albedo=true
		ink.vertex_color_is_srgb=true
		ink.cull_mode=BaseMaterial3D.CULL_DISABLED
		material_override=ink
		# Reused volleys can reappear on the opposite wing after zero
		# visible instances. Keep their culling volume tied to the arena.
		custom_aabb=AABB(Vector3(-1.,-1.,-1.),Vector3(13.,5.,8.))
		multimesh=MultiMesh.new()
		multimesh.transform_format=MultiMesh.TRANSFORM_3D
		multimesh.mesh=Shape.new().make(form,tint)

	func begin():
		count=0
		if multimesh.instance_count<demand: multimesh.instance_count=maxi(16,demand*2)

func _ready():
	var trails=MeshInstance3D.new()
	trails.mesh=tails
	trails.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_material.vertex_color_use_as_albedo=true
	trail_material.vertex_color_is_srgb=true
	trail_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_material.cull_mode=BaseMaterial3D.CULL_DISABLED
	add_child(trails)

func clear():
	rendered=false
	live.clear()
	next_live.clear()
	tails.clear_surfaces()
	for batch in batches.values():
		batch.demand=0
		batch.multimesh.visible_instance_count=0

func begin():
	next_live.clear()
	for batch in batches.values(): batch.demand=0

func track(field,shot,caster):
	var key=Vector3i(shot.a,shot.b,shot.fired)
	var item=live.get(key)
	if item==null:
		var route:String=caster.u.route
		var style=Style.STYLES[route]
		var kind:String="dart" if route in ["H9","U9"] else style[2]
		if not batches.has(route):
			var batch=Batch.new(kind,style[3])
			add_child(batch)
			batches[route]=batch
		var source=field.models.socket(caster,true)
		source+=field.world(shot.start-field.models.displayed(caster),0.)
		if not caster.airborne:
			var actor=field.models.used.get(caster.id)
			if actor and actor.has("release_pin") and actor.release_pin[0]>=0:
				source=field.models.launch(caster,shot.start)[0]
			else:
				var h=.182*caster.u.get("stature",1.)
				source=field.world(shot.start,h*(.86 if route=="N06" else .69))
		var lift=.36 if route=="H8" else (.13 if caster.airborne else .19)
		if kind in ["spark","javelin","dart","disc"]: lift=.078
		if kind=="quill": lift=.285
		item={batch=batches[route],kind=kind,start=source,duration=shot.due-shot.fired,
			scale=lerpf(.91,1.22,(Style.tier(caster.u)-1.)*.25),tint=style[3],
			phase=shot.a*2.39996+shot.fired*.193,lift=lift}
	next_live[key]=item
	item.batch.demand+=1

func finish():
	var swap=live
	live=next_live
	next_live=swap
	next_live.clear()

func _point(item,goal:Vector3,f:float)->Vector3:
	return item.start.lerp(goal,f)+Vector3.UP*(item.lift*4.*f*(1.-f))

func _ribbon(a:Vector3,b:Vector3,side:Vector3,c:Color):
	if not writing:
		tails.surface_begin(Mesh.PRIMITIVE_TRIANGLES,trail_material)
		writing=true
	var p=a.lerp(b,.27)
	tails.surface_set_color(Color(c,0.))
	tails.surface_add_vertex(a)
	tails.surface_set_color(c)
	tails.surface_add_vertex(p+side)
	tails.surface_add_vertex(p-side)
	tails.surface_add_vertex(p+side)
	tails.surface_add_vertex(p-side)
	tails.surface_set_color(Color(c,0.))
	tails.surface_add_vertex(b)

func _trail(item,goal:Vector3,head:Vector3,axes:Basis,f:float,span:float,scale:float,age:float):
	var kind:String=item.kind
	var feather=kind=="quill"
	var back=maxf(0.,f-(.093 if feather else .072)/span)
	var tail=_point(item,goal,back)
	var fade=smoothstep(.0,.061,age)
	var color=Color(item.tint,.72*fade)
	var thick=.022 if kind in ["shell","jet","wisp","shard","spark"] else .012
	var root=head.lerp(tail,.045)
	_ribbon(root,tail,axes.z*scale*thick,color)
	if kind in ["javelin","rock","dart","disc","hatchet"]: return
	var phase=age*29.+item.phase
	# Narrow detached filaments follow the trajectory already flown.
	for s in [-1.,1.]:
		var off=(axes.z*s+axes.y*.36*sin(phase+s))*scale*fade
		var tip=root.lerp(tail,.23)+off*(.051 if feather else .037)
		var end=tail.lerp(root,.08+.076*s)+off*(.061+.032*sin(phase+s))
		var bend=tip.lerp(end,.45)+axes.y*(.033 if kind=="spark" else .013)*sin(phase*1.6+s)
		_ribbon(tip,bend,axes.z*.011*scale,Color(color,color.a*.87))
		_ribbon(bend,end,axes.z*.008*scale,Color(color,color.a*.56))
		if feather or kind in ["shell","shard","spark"]:
			var u=fposmod(phase*.17+s*.25,1.)
			var fleck=tip.lerp(end,u)+off*(.013+.046*u)
			var thin=sin(PI*u)*.012*scale
			_ribbon(fleck,fleck-axes.x*(.031+.033*u),axes.z*thin,Color(item.tint.lerp(Color.WHITE,.42),.9*fade))

func present(field,sim,fraction:float):
	if live.is_empty() and not rendered: return
	rendered=not live.is_empty()
	tails.clear_surfaces()
	writing=false
	sectors.clear()
	for batch in batches.values(): batch.begin()
	var zoom=clampf(field.lens.distance/11.,.87,1.31)
	var cell_scale=field.image.size/Vector2(field.stage.size)/Vector2(84.,54.)
	for key in live:
		var item=live[key]
		var target=sim.soldiers[key.y]
		var goal:Vector3
		if target.airborne: goal=field.models.socket(target)
		else: goal=field.world(field.models.displayed(target),.095)
		var f=clampf((sim.tick-key.z+fraction)/item.duration,0.,1.)
		var span=sim.dt*item.duration
		var age=f*span
		var head=_point(item,goal,f)
		var axis:Vector3=goal-item.start+Vector3.UP*(item.lift*4.*(1.-2.*f))
		if axis.length_squared()<.000001: axis=Vector3.RIGHT
		axis=axis.normalized()
		var side=axis.cross(Vector3.UP)
		if side.length_squared()<.00001: side=Vector3.BACK
		side=side.normalized()
		var axes=Basis(axis,side.cross(axis),side)
		var phase:float=item.phase
		match item.kind:
			"disc","hatchet":
				var pivot:Vector3=head-axes.x*.115
				axes=axes.rotated(axes.y,age*23.+phase)
				head=pivot+axes.x*.115
			"quill": axes=axes.rotated(axis,.24+.38*sin(age*19.+phase))
			"javelin","dart": axes=axes.rotated(axis,phase)
			_: axes=axes.rotated(axis,age*13.+phase)
		var cell=Vector2i((field.camera.unproject_position(head)*cell_scale).floor())
		var n:int=sectors.get(cell,0)
		sectors[cell]=n+1
		var scale:float=item.scale*zoom*(.77 if n>1 else 1.)*lerpf(.21,1.,smoothstep(0.,.041,age))
		var batch:Batch=item.batch
		batch.multimesh.set_instance_transform(batch.count,Transform3D(axes.scaled(Vector3.ONE*scale),head))
		batch.count+=1
		if age>.005 and n<(1 if sim.alive.size()>180 else 2):
			_trail(item,goal,_point(item,goal,f),axes,f,span,scale,age)
	for batch in batches.values(): batch.multimesh.visible_instance_count=batch.count
	if writing: tails.surface_end()
