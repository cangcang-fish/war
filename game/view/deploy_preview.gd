extends "models.gd"

# A private render pool. Ghost materials and temporary indices must never be
# reused by live soldiers, nor may a preview ask the board to create a group.
var unit_code = ""
var unit_count = 0
var use_models = false
var rank_mode=-1
var side=-1
var cubes = []
var tinted = {}

func offset_for(code: String,index: int,count: int,board=null,team:int=0) -> Vector2:
	if board and board.soft_ranks:
		var ideal=board.rank_offset(code,index,count,team)
		if ideal!=Vector2.INF: return ideal
	var width = ceili(sqrt(count))
	var row = floori(float(index)/width)
	var cols = mini(width,count-row*width)
	var rows = ceili(float(count)/width)
	var step = .302 if code.begins_with("O8") else .21
	return Vector2(.5,.53)+Vector2(index%width-(cols-1)*.5,row-(rows-1)*.5)*step

func pose_at(pool,id: int,code: String,point: Vector2,team: int,index: int) -> bool:
	var size_factor = 1.0 if code.begins_with("O8") else 1.18
	return pool.draw_model(id,code,Vector3(point.x,.004,point.y),0.0 if team==0 else PI,
		"Move",.07+fmod(index*.1,.51),size_factor)

func _ghost_material(source: Material):
	if not tinted.has(source):
		var mat = source.duplicate() if source is BaseMaterial3D else StandardMaterial3D.new()
		# Use per-instance surface overrides. GeometryInstance transparency
		# alone is not portable to the Compatibility renderer.
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color *= Color(.84,1,1,.58)
		mat.emission_enabled = true
		mat.emission = Color("12505e")
		tinted[source] = mat
	return tinted[source]

func _tint(model):
	if model.has_meta("ghost"): return
	model.set_meta("ghost",true)
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for surface in mesh.mesh.get_surface_count():
			mesh.set_surface_override_material(surface,_ghost_material(mesh.get_active_material(surface)))

func _block(point: Vector2,index: int):
	if index == cubes.size():
		var block = MeshInstance3D.new()
		block.mesh = BoxMesh.new()
		block.mesh.size = Vector3.ONE*.13
		block.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		block.material_override = _ghost_material(null)
		add_child(block)
		cubes.append(block)
	cubes[index].show()
	cubes[index].position = Vector3(point.x,.07,point.y)

func place(code: String,count: int,corner: Vector2,detailed: bool,board=null,team:int=0):
	position = Vector3(corner.x,0,corner.y)
	show()
	var mode=board.rank_stage if board and board.soft_ranks else -1
	if unit_code==code and unit_count==count and use_models==detailed and mode==rank_mode and side==team: return
	rank_mode=mode
	side=team
	clear()
	for block in cubes: block.hide()
	unit_code = code
	unit_count = count
	use_models = detailed
	var block_count = 0
	for i in count:
		var point = offset_for(code,i,count,board,team)
		if detailed and pose_at(self,i,code,point,team,i):
			_tint(used[i].node)
		else:
			_block(point,block_count)
			block_count += 1
