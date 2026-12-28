extends Node3D
# Each instance owns its surface overrides. Packed meshes remain shared.
const EDGES=[Color("57ceff"),Color("ff715a"),Color("57efd1"),Color("f1e7c9"),Color("ffc657")]
const FLAGS=[Color("138efa"),Color("ef3f2a"),Color("16ddbc")]
const SHADER=preload("landmark.gdshader")
var code:String
var relation=-1
var keep:MeshInstance3D
var banner:MeshInstance3D
var height=0.0
var _cloth=[]
var _building=[]
var _paint:ShaderMaterial
var _pole=0.0
var footing=0.
var limit=0.

static func allegiance(w,owner:int)->int:
	if owner<0: return 3
	if owner==w.player: return 0
	return 2 if owner==w.parties[w.player].ally else 1

func build(key:String,side:int):
	code=key
	var scene=load("res://art/landmarks/"+key+".glb").instantiate()
	add_child(scene)
	keep=scene.get_node_or_null("Keep")
	banner=scene.get_node_or_null("Banner")
	if banner: _pole=banner.position.y
	for part in scene.get_children():
		if not part is MeshInstance3D: continue
		height=maxf(height,part.position.y+part.get_aabb().end.y)
		for i in part.mesh.get_surface_count():
			var mat=ShaderMaterial.new()
			mat.shader=SHADER
			var colored=part.mesh.surface_get_material(i).resource_name=="Relation"
			if colored: _cloth.append([mat,part.name=="Base"])
			mat.set_shader_parameter("colored",colored)
			if part==keep or part.name=="Habitat":
				mat.set_shader_parameter("kind",["","C","N01","N03","N05","N07","N09","N11"].find(key))
				if part==keep:
					_building.append(mat)
					mat.set_shader_parameter("style","HOEU".find(key))
				if not colored: _paint=mat
			part.set_surface_override_material(i,mat)
	paint(side)

# Figure 37A is a separate map presentation. The selection screen continues
# to instantiate the original unmodified landmark scene.
func broad_walls():
	var span={"H":1.54,"C":1.53,"E":1.31,"U":1.41,"O":1.49}.get(code,1.)
	keep.scale=Vector3(span,1.15,span)
	height=keep.position.y+keep.get_aabb().end.y*keep.scale.y
	var belt=MeshInstance3D.new()
	belt.mesh=preload("fort_walls.gd").mesh(code)
	belt.material_override=_building[0]
	belt.position.y=-keep.position.y/keep.scale.y
	belt.scale=Vector3.ONE/keep.scale
	keep.add_child(belt)
	if banner:
		_pole=keep.position.y+(_pole-keep.position.y)*keep.scale.y
		banner.position.y=_pole
		height=maxf(height,_pole+banner.get_aabb().end.y)
	var base=keep.get_parent().get_node_or_null("Base")
	if base:
		for j in base.mesh.get_surface_count():
			base.get_surface_override_material(j).set_shader_parameter("broad_base",true)

func paint(side:int):
	if relation==side: return
	relation=side
	for entry in _cloth:
		entry[0].set_shader_parameter("dye",EDGES[side] if entry[1] else FLAGS[side])

func set_highlight(on:bool):
	for mat in _building: mat.set_shader_parameter("glow",.55 if on else 0.)

func idle(time:float):
	_paint.set_shader_parameter("clock",time)

func pose(rise:float,flag:float):
	if banner:
		banner.visible=flag>0.0
		banner.position.y=_pole-.54*(1.-flag)
		banner.scale.y=maxf(.001,flag)
	keep.visible=rise>0
	for mat in _building: mat.set_shader_parameter("rise",rise)
	_paint.set_shader_parameter("glow",4.*rise*(1.-rise) if code=="U" else 0.)
