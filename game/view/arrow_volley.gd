extends MultiMeshInstance2D

# Normal alpha blending keeps overlapping arrows from adding up to white.
# Keep only values between simulation steps. Shot objects return to a pool.
const ROUTES=["H4","H5","E1","E6","U3"]
const TRAIL_SECONDS=.08
const INITIAL_CAPACITY=128
var origins=PackedVector2Array()
var targets=PackedInt32Array()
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
	multimesh.mesh=quad
	_reserve(INITIAL_CAPACITY)

func _reserve(capacity:int):
	origins.resize(capacity)
	targets.resize(capacity)
	ages.resize(capacity)
	durations.resize(capacity)
	multimesh.instance_count=capacity
	multimesh.visible_instance_count=0

func _arrow_texture():
	# One shared 2x sprite, pointing right. The tip stops at the leading edge.
	var sprite=Image.create(80,12,false,Image.FORMAT_RGBA8)
	for x in 40:
		sprite.fill_rect(Rect2i(x,5,1,2),Color(.58,.84,.88,.74*x/40.))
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
	count=0
	if multimesh: multimesh.visible_instance_count=0

func sample(shot,tick:int):
	if count==origins.size(): _reserve(count*2)
	origins[count]=shot.start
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
	var used=0
	for i in count:
		var target=sim.soldiers[targets[i]]
		var end:Vector2=field.models.displayed(target) if field.detailed else target.pos
		var rise=0.
		if target.airborne:
			var hit:Vector3=field.models.socket(target)
			end=Vector2(hit.x,hit.z)
			rise=hit.y-.135
		var age=ages[i]+fraction
		var f=age/durations[i]
		var head=origins[i].lerp(end,f)
		var p=camera.unproject_position(Vector3(head.x,.135+rise*f+.11*sin(PI*f),head.y))
		if not bounds.has_point(p): continue
		var back=maxf(0.,age-tail_ticks)/durations[i]
		var tail=origins[i].lerp(end,back)
		var q=camera.unproject_position(Vector3(tail.x,.135+rise*back+.11*sin(PI*back),tail.y))
		var delta=(p-q)*pixels
		var length=delta.length()
		if length<1.: continue
		var direction=delta/length
		var along=direction*minf(length,40.*size_px)
		var across=Vector2(-direction.y,direction.x)*6.*size_px
		multimesh.set_instance_transform_2d(used,Transform2D(along,across,offset+p*pixels-along*.5))
		used+=1
	multimesh.visible_instance_count=used
