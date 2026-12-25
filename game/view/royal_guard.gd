extends RefCounted
# Temporary regalia for the delivered v4 rigs. A dedicated model registered
# in models.json always wins. No changes are made to an imported resource.
const COURT = {
	"HK": {proxy="H15", scale=.107, front=Vector3(.678,.300,.671)},
	"OK": {proxy="O33", scale=.115, front=Vector3(.665,.594,.453)},
	"EK": {proxy="E15", scale=.100, front=Vector3(.762,.438,.477)},
	"UK": {proxy="U25", scale=.107, front=Vector3(.699,.267,.664)}
}

static func add_manifest(manifest:Dictionary):
	var kings = JSON.parse_string(FileAccess.get_file_as_string("res://data/kings.json"))
	for king in kings:
		var code = king.id
		if manifest.has(code) or not COURT.has(code): continue
		var rig = COURT[code]
		if not manifest.has(rig.proxy): continue
		if not ResourceLoader.exists("res://models/"+rig.proxy+".glb"): continue
		var base = manifest[rig.proxy]
		manifest[code] = {name=king.name,source="royal_guard",proxy=rig.proxy,
			height=base.height,scale=rig.scale,yaw=base.yaw,hit=base.hit,seconds=base.seconds.duplicate()}

static func create(code:String,meta:Dictionary) -> PackedScene:
	if not COURT.has(code) or meta.get("source")!="royal_guard": return null
	var rig = COURT[code]
	if meta.get("proxy")!=rig.proxy: return null
	var path = "res://models/"+rig.proxy+".glb"
	if not ResourceLoader.exists(path): return null
	var scene = load(path) as PackedScene
	if scene==null: return null
	var root = scene.instantiate() as Node3D
	if root==null: return null
	var sk = root.find_child("Skeleton3D",true,false) as Skeleton3D
	var player = root.find_child("AnimationPlayer",true,false) as AnimationPlayer
	if not sk or sk.find_bone("Head")<0 or not player:
		root.free()
		return null
	for clip in ["Move","Attack","Death"]:
		if not player.has_animation(clip):
			root.free()
			return null

	# The face axes in Head-local coordinates differ even across humanoids.
	# Build in metres along +X (nose), +Y (up), +Z (side), then align once.
	var front:Vector3 = rig.front.normalized()
	var side = front.cross(Vector3.UP).normalized()
	var mount = BoneAttachment3D.new()
	mount.name="RoyalMount"
	sk.add_child(mount)
	mount.owner=root
	mount.bone_name="Head"
	var crown = MeshInstance3D.new()
	crown.name="Regalia"
	crown.basis=Basis(front,side.cross(front),side)
	crown.mesh=Regalia.new().build(code)
	mount.add_child(crown)
	crown.owner=root
	# Selection cards frame the full model, including any spikes above a hood.
	var rest = sk.transform*sk.get_bone_global_rest(sk.find_bone("Head"))*crown.transform
	for point in crown.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		meta.height=maxf(meta.height,(rest*point).y)
	var assembled = PackedScene.new()
	var result = assembled.pack(root)
	root.free()
	return assembled if result==OK else null

class Regalia:
	# One opaque surface per king, shared by all instances of its template.
	const GOLD = Color("e7a83e")
	const LIGHT = Color("ffe6a1")
	const BRONZE = Color("86522d")
	const SILVER = Color("d6deea")
	var st = SurfaceTool.new()

	func build(code:String) -> ArrayMesh:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		match code:
			"HK": shield()
			"OK": fangs()
			"EK": star()
			"UK": ashen()
		var metal = StandardMaterial3D.new()
		metal.vertex_color_use_as_albedo=true
		metal.vertex_color_is_srgb=true
		metal.metallic=.18
		metal.roughness=.62
		st.set_material(metal)
		st.index()
		return st.commit()

	func face(a:Vector3,b:Vector3,c:Vector3,inside:Vector3,color:Color):
		var normal = (c-a).cross(b-a).normalized()
		var flip = normal.dot(a-inside)<0
		st.set_normal(-normal if flip else normal)
		st.set_color(color)
		st.add_vertex(a)
		st.add_vertex(c if flip else b)
		st.add_vertex(b if flip else c)

	# A faceted leaf or cut stone with a sharp ridge facing the viewer.
	func jewel(a:Vector3,b:Vector3,width:float,depth:float,color:Color,ridge=.46):
		var tip = a.direction_to(b)
		var across = Vector3.RIGHT.cross(tip).normalized()
		var out = tip.cross(across)
		var mid = a.lerp(b,ridge)
		var rim = [mid+out*depth,mid+across*width,mid-out*depth,mid-across*width]
		for i in 4:
			var j = (i+1)%4
			face(rim[i],rim[j],a,mid,color.darkened(.24))
			face(rim[i],rim[j],b,mid,color if i%2 else color.lightened(.18))

	# Join two rings with flat facets. Inside each quad is a point on the
	# centre line, also valid for the inward-facing wall of a hollow band.
	func join(a:Array,b:Array,color:Color):
		var inside = (a[0]+a[2]+b[0]+b[2])*.25
		for i in 4:
			var j = (i+1)%4
			var tint = color.lightened(.18) if i==0 else color
			face(a[i],a[j],b[i],inside,tint)
			face(b[i],a[j],b[j],inside,tint)

	func band(at:Vector3,rx:float,rz:float,height:float,thickness:float,color:Color):
		var last = []
		for i in 17:
			var angle = TAU*i/16.
			var normal = Vector3(cos(angle),0,sin(angle))
			var outer = at+normal*Vector3(rx,1,rz)
			var inner = outer-normal*thickness
			var h = Vector3.UP*height*.5
			var edge = [inner+h,outer+h,outer-h,inner-h]
			if i>0: join(last,edge,color)
			last=edge

	func shield():
		# Blue enamel, a five-point gold coronet and a sapphire shield boss.
		band(Vector3(.112,.282,0),.226,.191,.062,.038,Color("185488"))
		for y in [.25,.316]:
			band(Vector3(.112,y,0),.231,.196,.020,.047,GOLD)
		for i in range(-2,3):
			var angle = i*.76
			var radial = Vector3(cos(angle),0,sin(angle))
			var foot = Vector3(.112,.277,0)+radial*Vector3(.212,0,.18)
			var high = [.266,.163,.212][absi(i)]
			var top = foot+Vector3.UP*high+radial*.046
			jewel(foot,top,.066,.038,GOLD,.34)
			jewel(top-Vector3.UP*.037,top+Vector3.UP*.04,.028,.024,LIGHT)
		jewel(Vector3(.35,.245,0),Vector3(.383,.45,0),.085,.04,LIGHT,.64)
		jewel(Vector3(.381,.277,0),Vector3(.404,.427,0),.061,.034,Color("1ab2e0"),.61)

	func fangs():
		# Ribbed, outward-swept tusks leave the red central crest exposed.
		band(Vector3(.098,.318,0),.26,.256,.086,.055,Color("8b2522"))
		band(Vector3(.098,.36,0),.266,.26,.024,.063,BRONZE)
		jewel(Vector3(.355,.238,0),Vector3(.378,.46,0),.092,.052,GOLD)
		jewel(Vector3(.394,.253,0),Vector3(.413,.428,0),.064,.037,Color("f3431e"))
		for side in [-1,1]:
			var last = []
			var sizes = [.084,.1,.081,.061,.04]
			var shades = [BRONZE,Color("ae3628"),GOLD,Color("eecb91")]
			var curve = [Vector3(.13,.325,.183),Vector3(.14,.363,.285),
				Vector3(.16,.41,.357),Vector3(.2,.46,.403),Vector3(.26,.541,.43)]
			for i in curve.size():
				var p = curve[i]*Vector3(1,1,side)
				var r = sizes[i]
				var a = Vector3.RIGHT*r
				var b = Vector3(0,cos(i*.29),-side*sin(i*.29))*r
				var edge = [p+b,p+a,p-b,p-a]
				if i>0: join(last,edge,shades[i-1])
				last=edge
			for i in 4:
				face(last[i],last[(i+1)%4],Vector3(.342,.702,.404*side),
					Vector3(.28,.57,.426*side),Color("fff0c9"))

	func star():
		# Swept leaf fans frame the existing diadem and drawstring.
		for side in [-1,1]:
			for i in 3:
				var root = Vector3(.09+i*.04,.29,.174*side)
				var top = Vector3(-.27+i*.195,.49+i*.11,(.42-i*.065)*side)
				jewel(root,top,.065,.033,GOLD,.42)
				jewel(root+Vector3.RIGHT*.024,top.lerp(root,.07)+Vector3.RIGHT*.024,
					.045,.024,Color("26b486") if i%2 else Color("38e1ba"),.42)
		jewel(Vector3(.26,.345,0),Vector3(.263,.683,0),.048,.041,LIGHT,.58)
		jewel(Vector3(.265,.54,-.13),Vector3(.265,.54,.13),.042,.039,LIGHT,.5)
		jewel(Vector3(.289,.464,0),Vector3(.286,.62,0),.057,.037,Color("46ffda"),.5)

	func ashen():
		# A suspended circlet of tarnished silver and five broken ice shards.
		band(Vector3(.056,.639,0),.327,.327,.054,.042,Color("493868"))
		band(Vector3(.056,.674,0),.337,.337,.021,.057,SILVER)
		for i in range(-2,3):
			var angle = i*1.14
			var radial = Vector3(cos(angle),0,sin(angle))
			var base = Vector3(.056,.566,0)+radial*.308
			var tip = base+Vector3.UP*[.328,.244,.383][absi(i)]+radial*.076
			jewel(base,tip,.073,.053,Color("ada4db"),.35)
			jewel(base.lerp(tip,.14)+radial*.04,tip+radial*.028,.045,.035,Color("63f0ed"),.32)
