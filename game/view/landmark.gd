extends Node3D
# Each instance owns its surface overrides. Packed meshes remain shared.
const EDGES=[Color("57ceff"),Color("ff715a"),Color("57efd1"),Color("f1e7c9"),Color("ffc657")]
const FLAGS=[Color("138efa"),Color("ef3f2a"),Color("16ddbc")]
const COLORS={"H":Color("4ebdff"),"O":Color("ff6744"),"U":Color("c18aff"),"E":Color("4febb0"),"C":Color("efe0bf")}
const BASES={"H":Color("114584"),"O":Color("8e281d"),"U":Color("592884"),"E":Color("096043"),"C":Color("635946")}
static func realm(w,owner:int)->String:
	return "C" if owner<0 else w.cfg.codes[owner]

const SHADER=preload("landmark.gdshader")
var code:String
var relation=-1
var keep:MeshInstance3D
var banner:MeshInstance3D
var height=0.0
var _cloth=[]
var _building=[]
var _paint:ShaderMaterial
var _campaign=false
var _pole=0.0
var footing=0.
var limit=0.

static func allegiance(w,owner:int)->int:
	if owner<0: return 3
	if owner==w.player: return 0
	return 2 if owner==w.parties[w.player].ally else 1

func build(key:String,side:int,campaign=false):
	code=key
	var scene=load("res://art/landmarks/"+key+".glb").instantiate()
	add_child(scene)
	keep=scene.get_node_or_null("Keep")
	banner=scene.get_node_or_null("Banner")
	if banner: _pole=banner.position.y
	for part in scene.get_children():
		if not part is MeshInstance3D or (campaign and part.name=="Base"): continue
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

# Campaign only. The selector keeps its original imported silhouettes.
const Castle=preload("castle48.gd")
func broad_walls(level:int,specialty:String):
	_campaign=true
	_dye()
	var pieces=Castle.new()
	var base=keep.get_parent().get_node("Base")
	base.mesh=pieces.ground(code,level)
	base.position.y=.17
	var earth=ShaderMaterial.new()
	earth.shader=SHADER
	base.material_override=earth

	var village=level<=2 and code!="C"
	if village:
		keep.mesh=pieces.body(code,level)
		keep.material_override=_paint
		height=keep.position.y+keep.get_aabb().end.y
	else:
		var span={"H":1.54,"C":1.53,"E":1.31,"U":1.41,"O":1.49}[code]
		var size=1. if code=="C" else [0.,0.,0.,.83,.90,1.][level]
		keep.scale=Vector3(span,1.15,span)*size
		height=keep.position.y+keep.get_aabb().end.y*keep.scale.y
		if code in ["H","C"] or level>=4:
			_add_module("Walls",preload("fort_walls.gd").mesh(code),size,0.)
		if code!="C" and (level>=4 or code=="U"):
			_add_module("Towers",pieces.body(code,level))
	if specialty in ["空港","军械所","兵营"]:
		var scale_by_level=[0.,.69,.77,.86,.96,1.]
		_add_module("Workshop",pieces.facility(code,specialty),1. if code=="C" else scale_by_level[level])
	if banner:
		# Reuse the animated ownership banner at the new roofline. The
		# undead pennant's pole is offset in its imported local mesh.
		if village:
			var roof={"H":[12.,12.],"O":[18.,20.],"E":[24.,31.],"U":[17.,23.]}[code]
			_pole=keep.position.y+roof[level-1]*Castle.UNIT
			if code=="U":banner.position.x=-.26
		elif level==5 and code in ["H","E"]:
			_pole=keep.position.y+60.*Castle.UNIT
			banner.position.z=-.25 if code=="H" else -.44
		else:
			_pole=keep.position.y+(_pole-keep.position.y)*keep.scale.y
		banner.position.y=_pole
		height=maxf(height,_pole+banner.get_aabb().end.y)
		if level==5:height+=.16

func _add_module(label:String,mesh:ArrayMesh,size:float=1.,base_y:float=.17):
	var module=MeshInstance3D.new()
	module.name=label
	module.mesh=mesh
	module.material_override=_paint
	module.position.y=(base_y-keep.position.y)/keep.scale.y
	module.scale=Vector3.ONE*size/keep.scale
	keep.add_child(module)
	height=maxf(height,base_y+mesh.get_aabb().end.y*size)

func paint(side:int):
	if relation==side: return
	relation=side
	_dye()

func _dye():
	for entry in _cloth:
		var tint=EDGES[relation] if entry[1] else FLAGS[relation]
		if _campaign:
			tint=COLORS.get(code,tint)
		entry[0].set_shader_parameter("dye",tint)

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
