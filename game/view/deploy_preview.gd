extends "models.gd"

# A private render pool. Ghost materials and temporary indices must never be
# reused by live soldiers, nor may a preview ask the board to create a group.
var unit_code = ""
var unit_count = 0
var use_models = false
var rank_mode=-1
var side=-1
var protected_air=false

func has_cover(board,team:int)->bool:
	if not board: return true
	if board.running:
		for s in board.alive:
			if s.team==team and not s.airborne and s.u.tier>0 and s.group.get("kind")!="king": return true
		return false
	var incoming=board.reserve_plan()
	for slot in board.slots:
		var group=board.slots[slot]
		if slot<0 or (slot>=48 and not incoming.has(slot)) or group.team!=team or group.kind=="king" or group.hp.is_empty(): continue
		if not board.db.units[group.code].get("airborne",false): return true
	return false

func level(code:String,covered:bool,fallback:float)->float:
	var meta=manifest.get(code,{})
	if not meta.has("high"): return fallback
	# Keep the top of the formation clear of its nameplate in the grid.
	# Combat uses full world-space altitude in Models.flight_height().
	return minf(meta.high,.24) if covered else minf(meta.low,.12)
var cubes = []
var tinted = {}

func offset_for(code: String,index: int,count: int,board=null,team:int=0) -> Vector2:
	if board:
		var ideal=board.rank_offset(code,index,count,team)
		if not board.db.combat_v2 and manifest.get(code,{}).has("high") and ideal!=Vector2.INF:
			return Vector2(ideal.x,.685+(ideal.y-.5)*.7)
		if ideal!=Vector2.INF: return ideal
	var width = ceili(sqrt(count))
	var row = floori(float(index)/width)
	var cols = mini(width,count-row*width)
	var rows = ceili(float(count)/width)
	var step = .302 if code.begins_with("O8") else .21
	return Vector2(.5,.53)+Vector2(index%width-(cols-1)*.5,row-(rows-1)*.5)*step

func pose_at(pool,id: int,code: String,point: Vector2,team: int,index: int,covered=true) -> bool:
	var meta=pool.manifest.get(code,{})
	if meta.has("high"):
		var idle="Idle" if covered else "IdleLow"
		var height=level(code,covered,meta.low)
		return pool.draw_model(id,code,Vector3(point.x,height,point.y),0. if team==0 else PI,
			idle,fmod(index*.16,meta.seconds[idle]))
	var size_factor = 1.0 if pool.sized or code.begins_with("O8") else 1.18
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
	cubes[index].position = Vector3(point.x,level(unit_code,protected_air,.07),point.y)

func place(code: String,count: int,corner: Vector2,detailed: bool,board=null,team:int=0):
	if board and sized!=board.db.combat_v2:
		set_roster(board.db)
		unit_code=""
	position = Vector3(corner.x,0,corner.y)
	show()
	var mode=board.rank_stage if board and board.soft_ranks else -1
	var covered=manifest.get(code,{}).has("high") and has_cover(board,team)
	if protected_air==covered and unit_code==code and unit_count==count and use_models==detailed and mode==rank_mode and side==team: return
	protected_air=covered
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
		if detailed and pose_at(self,i,code,point,team,i,covered):
			_tint(used[i].node)
		else:
			_block(point,block_count)
			block_count += 1
