extends MultiMeshInstance2D

# Normal alpha blending keeps overlapping arrows from adding up to white.
# Keep only values between simulation steps. Shot objects return to a pool.
const Style=preload("strike_style.gd")
const ROUTES=["H4","H5","E1","E6","U3"]
const TRAIL_SECONDS=.08
const INITIAL_CAPACITY=128
var origins=PackedVector3Array()
var launches={}
var weights=PackedFloat32Array()
var shafts=PackedVector3Array()
var tints=PackedColorArray()
var shown_tints=PackedColorArray()
var guard_points={}
var guard_tick=-1
var targets=PackedInt32Array()
var arcs=PackedFloat32Array()
var ages=PackedInt32Array()
var durations=PackedInt32Array()
var count=0

func _ready():
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture=_arrow_texture()
	var quad=QuadMesh.new()
	quad.size=Vector2.ONE
	multimesh=MultiMesh.new()
	multimesh.transform_format=MultiMesh.TRANSFORM_2D
	multimesh.use_colors=true
	multimesh.mesh=quad
	_reserve(INITIAL_CAPACITY)

func _reserve(capacity:int):
	origins.resize(capacity)
	weights.resize(capacity)
	shafts.resize(capacity)
	tints.resize(capacity)
	shown_tints.resize(capacity)
	shown_tints.fill(Color.TRANSPARENT)
	targets.resize(capacity)
	arcs.resize(capacity)
	ages.resize(capacity)
	durations.resize(capacity)
	multimesh.instance_count=capacity
	multimesh.visible_instance_count=0

func _arrow_texture():
	# One shared 2x sprite, pointing right. The tip stops at the leading edge.
	var sprite=Image.create(80,12,false,Image.FORMAT_RGBA8)
	for x in 40:
		sprite.fill_rect(Rect2i(x,5,1,2),Color(.74,.87,.96,.73*pow(x/40.,1.4)))
	sprite.fill_rect(Rect2i(40,4,32,4),Color("312620e0"))
	sprite.fill_rect(Rect2i(40,5,32,2),Color("deb672"))
	for i in 8:
		var wing=4-i/2
		sprite.fill_rect(Rect2i(38+i,6-wing,1,wing*2),Color("80b8bb"))
		sprite.fill_rect(Rect2i(72+i,6-wing,1,wing*2),Color("263738"))
		sprite.fill_rect(Rect2i(72+i,7-wing,1,wing),Color("bddad9"))
	sprite.generate_mipmaps()
	return ImageTexture.create_from_image(sprite)

func clear():
	launches.clear()
	guard_points.clear()
	guard_tick=-1
	count=0
	if multimesh: multimesh.visible_instance_count=0

func sample(shot,tick:int,field,caster):
	if count==origins.size(): _reserve(count*2)
	weights[count]=Style.weight(caster.u)
	if caster.u.route=="E1":
		var saved=launches.get(shot.a)
		if not saved or saved.tick!=shot.fired:
			var basis=field.models.launch(caster,shot.start)
			saved={tick=shot.fired,start=basis[0],shaft=basis[1]*.097}
			launches[shot.a]=saved
		origins[count]=saved.start
		shafts[count]=saved.shaft
		tints[count]=Color.WHITE.lerp(field.models.ELEMENTS.get(caster.u.id,Color.WHITE),.42)
	else:
		tints[count]=Color.WHITE.lerp(Style.STYLES[caster.u.route][3],.43)
		shafts[count]=Vector3.ZERO
		origins[count]=Vector3(shot.start.x,.135*caster.u.get("stature",1.),shot.start.y)
	# Vary the draw angle slightly across an actual volley. Never add a
	# missile or change its origin, target, flight duration or hit tick.
	var distance=shot.start.distance_to(field.battle_fx.sim.soldiers[shot.b].pos)
	var lift=.054 if caster.u.route=="H4" else .123+.033*sin(shot.a*15.37)
	arcs[count]=clampf(distance*lift,.064,.48)
	targets[count]=shot.b
	ages[count]=tick-shot.fired
	durations[count]=shot.due-shot.fired
	count+=1

func present(field,sim,fraction:float,unit_px:float):
	if count==0:
		multimesh.visible_instance_count=0
		return
	var camera:Camera3D=field.camera
	var viewport_size=Vector2(field.stage.size)
	var pixels:Vector2=field.image.size/viewport_size
	var offset:Vector2=field.image.position-get_parent().position
	var size_px=maxf(1./pixels.y,minf(unit_px,1.65))
	var bounds=Rect2(Vector2.ZERO,viewport_size).grow(40.*size_px/pixels.y)
	var tail_ticks:float=TRAIL_SECONDS/sim.dt
	if guard_tick!=sim.tick:
		guard_points.clear()
		guard_tick=sim.tick
	var used=0
	for i in count:
		var target=sim.soldiers[targets[i]]
		var end:Vector2=field.models.displayed(target) if field.detailed else target.pos
		var rise=.095-.135
		if target.airborne:
			var hit:Vector3=field.models.socket(target)
			end=Vector2(hit.x,hit.z)
			rise=hit.y-.135
		var age=ages[i]+fraction
		var f=age/durations[i]
		var goal=Vector3(end.x,.135+rise,end.y)
		if field.detailed and target.u.id=="H11" and shafts[i]!=Vector3.ZERO:
			var origin=Vector2(origins[i].x,origins[i].z)
			var key=2*target.id+int((origin-target.pos).dot(target.facing)>0.)
			if not guard_points.has(key):
				guard_points[key]=field.models.guard_contact(target,origin)
			goal=guard_points[key]
		var head=origins[i].lerp(goal,f)
		var p=camera.unproject_position(head+Vector3.UP*arcs[i]*sin(PI*f))
		if not bounds.has_point(p): continue
		var back=maxf(0.,age-tail_ticks)/durations[i]
		var tail=origins[i].lerp(goal,back)-shafts[i]*maxf(0.,1.-age/tail_ticks)
		var q=camera.unproject_position(tail+Vector3.UP*arcs[i]*sin(PI*back))
		var delta=(p-q)*pixels
		var length=delta.length()
		if length<1.: continue
		var direction=delta/length
		var along=direction*minf(length,37.*size_px*weights[i])
		var across=Vector2(-direction.y,direction.x)*6.*size_px*clampf(weights[i],.95,1.22)
		if shown_tints[used]!=tints[i]:
			multimesh.set_instance_color(used,tints[i])
			shown_tints[used]=tints[i]
		multimesh.set_instance_transform_2d(used,Transform2D(along,across,offset+p*pixels-along*.5))
		used+=1
	multimesh.visible_instance_count=used
