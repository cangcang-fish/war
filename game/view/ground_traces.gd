extends Node3D
# Permanent marks live in twelve reusable tiles. The two small moving
# batches (translucent brush strokes and solid shards) have bounded lives.
const SHADER=preload("ground_trace.gdshader")
const ORIGIN=Vector2(-.4,-.3)
const PIXELS=160
const SIDE=352
const MAX_FLASH=96
const MAX_SHARDS=24
const TIMINGS={"wet":[.55,4.8],"embers":[.36,3.5],"ice":[4.,8.],"bolt":[3.,7.],
	"axe":[11.,20.],"bone":[9.,16.],"ash":[9.,16.]}
var brushes=preload("trace_brush.gd").new()
var tiles={}
var dirty={}
var materials=[]
var batches={}
var transient=[]
var fragments=[]
var shards:MultiMesh
var road:Texture2D
var ground_y=.0004
var dim=false
var last_time=-1.

func setup(surface):
	road=surface
	if road: ground_y=-.0048
	shards=_batch(_crystal(),MAX_SHARDS*6)

func _material(texture:Texture2D,tiled:bool):
	var mat=ShaderMaterial.new()
	mat.shader=SHADER
	mat.render_priority=-9 if tiled else -8
	mat.set_shader_parameter("brush",texture)
	mat.set_shader_parameter("tiled",tiled)
	mat.set_shader_parameter("gain",.45 if dim else 1.)
	if road and tiled:
		mat.set_shader_parameter("road",road)
		mat.set_shader_parameter("use_road",true)
	materials.append(mat)
	return mat

func _batch(mesh:Mesh,n:int)->MultiMesh:
	var batch=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_colors=true
	batch.mesh=mesh
	batch.instance_count=n
	batch.visible_instance_count=0
	var item=MultiMeshInstance3D.new()
	item.multimesh=batch
	item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(item)
	return batch

func _crystal()->ArrayMesh:
	var mesh=SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.render_priority=-6
	mesh.set_material(mat)
	for i in 5:
		var a=Vector3.RIGHT.rotated(Vector3.UP,i*TAU/5.)
		var b=a.rotated(Vector3.UP,TAU/5.)
		var top=Vector3(.55,1.,-.21)
		var tip=Vector3(-.25,.65,.25)
		mesh.set_color(Color.WHITE.darkened(.135*i))
		for p in [a,b,top,top,tip,a]:
			mesh.add_vertex(p)
	return mesh.commit()

func _tile(key:Vector2i):
	if tiles.has(key): return tiles[key]
	var plane=PlaneMesh.new()
	plane.size=Vector2.ONE*SIDE/PIXELS
	var image=Image.create(SIDE,SIDE,false,Image.FORMAT_RGBA8)
	var texture=ImageTexture.create_from_image(image)
	plane.material=_material(texture,true)
	var node=MeshInstance3D.new()
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.mesh=plane
	var p=ORIGIN+(Vector2(key)+Vector2.ONE*.5)*plane.size
	node.position=Vector3(p.x,ground_y,p.y)
	add_child(node)
	var tile={node=node,image=image,texture=texture}
	tiles[key]=tile
	return tile

func _bake(kind:String,p:Vector2,angle:float,scorched=false):
	var variant=posmod(roundi(angle*16./TAU),16)
	var grass=absf(p.y-3.45+.178*p.x)>.85
	var stamp=brushes.get_stamp(kind,variant,grass,scorched)
	var start=Vector2i(((p-ORIGIN)*PIXELS).round())-stamp.get_size()/2
	var end=start+stamp.get_size()-Vector2i.ONE
	for y in range(maxi(0,start.y/SIDE),mini(3,end.y/SIDE+1)):
		for x in range(maxi(0,start.x/SIDE),mini(4,end.x/SIDE+1)):
			var key=Vector2i(x,y)
			var tile=_tile(key)
			var offset=start-key*SIDE
			var rect=Rect2i(offset,stamp.get_size()).intersection(Rect2i(0,0,SIDE,SIDE))
			if not rect.has_area(): continue
			tile.image.blend_rect(stamp,Rect2i(rect.position-offset,rect.size),rect.position)
			dirty[key]=true

func _pulse(kind:String,p:Vector2,born:float,angle:float,size:float,alpha=1.):
	last_time=-1.
	if transient.size()>=MAX_FLASH: transient.pop_front()
	transient.append({kind=kind,p=p,born=born,angle=angle,size=size,alpha=alpha})

func _fragment(kind:String,p:Vector2,born:float,angle:float):
	var cell=Vector2i(p.floor())
	if fragments.size()>=MAX_SHARDS: return
	var count=0
	for other in fragments:
		if other.cell==cell: count+=1
	if count>=2: return
	fragments.append({kind=kind,cell=cell,p=p,born=born,angle=angle})

func impact(kind:String,p:Vector2,born:float,angle:float):
	match kind:
		"pit":
			_bake(kind,p,angle)
			_pulse("embers",p,born,angle,.51)
			_fragment(kind,p,born,angle)
		"ice":
			_pulse(kind,p,born,angle,.43)
			_fragment(kind,p,born,angle)
		"bolt": _pulse(kind,p,born,angle,.34)
		"jump": _pulse("bolt",p,born,angle,.13,.68)
		"axe":
			_pulse(kind,p,born,angle,.44)
			_fragment(kind,p,born,angle)

func casualty(route:String,p:Vector2,born:float,angle:float,scorched:bool):
	match route:
		"U1","U3","U4","U7": _pulse("bone",p,born,angle,.31)
		"UK","U2","U6","U8","E8","": _pulse("ash",p,born,angle,.31)
		_:
			_bake("blood",p,angle,scorched)
			if not scorched: _pulse("wet",p,born,angle,.41)

func _flash_batch(kind):
	if not batches.has(kind):
		var plane=PlaneMesh.new()
		plane.size=Vector2.ONE
		plane.material=_material(ImageTexture.create_from_image(brushes.get_stamp(kind,0)),false)
		batches[kind]=_batch(plane,MAX_FLASH)
	return batches[kind]

func _chunks(f,t:float):
	var ice=f.kind=="ice"
	var axe=f.kind=="axe"
	var spread=smoothstep(0.,.4,t)
	var melt=1.-smoothstep(1.2,5.5,t) if ice else 1.-smoothstep(.6,1.4,t)
	var color=Color("b1f6ff") if ice else Color("96765a")
	color.a=melt*(.45 if dim else 1.)
	for i in 6:
		var d=Vector2.from_angle(f.angle+i*2.4)
		var off=d*(.049+.01*i if ice else .13+.012*i)
		if axe: off=Vector2((i-2.5)*.055,.047*(1 if i%2 else -1)).rotated(f.angle)
		var p=f.p+off*lerpf(.49,1.,spread)
		var h=(.033+.009*(i%4)) if ice else .018
		var base=Basis(Vector3.UP,i*2.4+f.angle).scaled(Vector3(.024,h*melt,.02))
		var slot=shards.visible_instance_count
		shards.set_instance_transform(slot,Transform3D(base,Vector3(p.x,.001+sin(PI*spread)*.046,p.y)))
		shards.set_instance_color(slot,color)
		shards.visible_instance_count+=1

func refresh(now:float,reduced:bool):
	if dim==reduced and last_time==now and dirty.is_empty(): return
	if dim!=reduced:
		dim=reduced
		for mat in materials: mat.set_shader_parameter("gain",.45 if dim else 1.)
	last_time=now
	for key in dirty:
		var tile=tiles[key]
		tile.texture.update(tile.image)
		tile.node.show()
	dirty.clear()
	for batch in batches.values(): batch.visible_instance_count=0
	for i in range(transient.size()-1,-1,-1):
		var e=transient[i]
		var age=now-e.born
		var limits=TIMINGS[e.kind]
		if age>=limits[1]:
			transient.remove_at(i)
			continue
		if age<0.: continue
		var batch=_flash_batch(e.kind)
		var k=batch.visible_instance_count
		var extent=e.size*lerpf(.5,1.,smoothstep(0.,.31,age))
		var basis=Basis(Vector3.UP,-e.angle).scaled(Vector3.ONE*extent)
		batch.set_instance_transform(k,Transform3D(basis,Vector3(e.p.x,ground_y+.001,e.p.y)))
		var fade=1.-smoothstep(limits[0],limits[1],age)
		batch.set_instance_color(k,Color(1,1,1,fade*e.alpha))
		batch.visible_instance_count+=1
	shards.visible_instance_count=0
	for i in range(fragments.size()-1,-1,-1):
		var f=fragments[i]
		var t=now-f.born
		if t>=(5.5 if f.kind=="ice" else 1.4): fragments.remove_at(i)
		elif t>=0.: _chunks(f,t)

func reset():
	last_time=-1.
	for tile in tiles.values():
		tile.node.hide()
		tile.image.fill(Color.TRANSPARENT)
	for batch in batches.values(): batch.visible_instance_count=0
	if shards: shards.visible_instance_count=0
	dirty.clear()
	transient.clear()
	fragments.clear()
