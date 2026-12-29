extends Node3D
## One frame may contain many impacts. All motion is evaluated in seconds
## from the strike, including the debris. No timers, particles or simulation RNG.

const DURATION := 0.46
const PAGE_BITS := 9
const PAGE := 1 << PAGE_BITS
const HOT := Color("fff5c0")
const GOLD := Color("ffca58")
const OCHRE := Color("ec792c")
const SOIL := Color("925233")
const STONE := Color("6d4d42")
var _box := BoxMesh.new()
var _pages: Array[MultiMesh] = []
var _used := 0
var _space := Transform3D.IDENTITY

func _init() -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_box.material = mat

func begin_frame() -> void:
	for page in _pages:
		page.visible_instance_count = 0
	_used = 0

func _add_page() -> void:
	var page := MultiMesh.new()
	page.transform_format = MultiMesh.TRANSFORM_3D
	page.use_colors = true
	page.mesh = _box
	page.instance_count = PAGE
	page.visible_instance_count = 0
	var batch := MultiMeshInstance3D.new()
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.multimesh = page
	add_child(batch)
	_pages.append(page)

func _piece(at: Vector3, axes: Basis, size: Vector3, tint: Color) -> void:
	var slot := _used % PAGE
	var index := _used >> PAGE_BITS
	if index == _pages.size():
		_add_page()
	var page := _pages[index]
	page.set_instance_transform(slot, _space * Transform3D(axes * Basis.from_scale(size), at))
	page.set_instance_color(slot, tint)
	_used += 1
	if slot == PAGE - 1:
		page.visible_instance_count = PAGE

func impact(center: Vector3, age: float, radius: float, seed_id: int,flash_core=true) -> void:
	if age < 0.0 or age >= DURATION or radius <= 0.0:
		return
	# Unit coordinates are fractions of the final radius, with +Y upwards.
	_space = Transform3D(Basis.from_scale(Vector3.ONE * radius), center)
	if is_inside_tree():
		_space = global_transform.affine_inverse() * _space
	var phase := fposmod(seed_id * 2.399963, TAU)
	var t := age / DURATION
	var r := 0.12 + 0.84 * (1.0 - pow(1.0 - t, 3.3))
	var fade := 1.0 - smoothstep(0.44, 1.0, t)
	var edge := GOLD.lerp(OCHRE, smoothstep(0.15, 0.68, t)).lerp(SOIL, 1.0 - fade)
	if not flash_core:
		# In overview the bright sparks are at the blade. Break up the ground
		# crest so it reads as rolling dirt instead of a dotted targeting ring.
		edge = edge.lerp(SOIL, 0.58)
	# Short tangents merge into broken crests. The bright lip sits above
	# a wider burnt-orange band so both survive the small battle camera.
	for i in 36:
		var arc := Basis(Vector3.UP, phase + i * TAU / 36.0)
		var k := (i * 17 + i * i * 3) % 23
		if i % 9 != 3 and k < 12 + 11 * fade:
			var w := (0.057 + 0.0015 * k) * fade
			var length := r * 0.183 * minf(1.0, fade * (1.1 + k * 0.035))
			if not flash_core:
				w*=.52
				length*=.28+.016*k
			var drift := 1.0 if flash_core else 0.82 + 0.013 * k
			var tip := arc.x * (r * drift - k * 0.0008) + Vector3.UP * 0.026
			_piece(tip - arc.x * w * 0.36, arc, Vector3(w, 0.023, length), edge.lerp(SOIL, 0.52))
			if i % 7 != 1 and (flash_core or k < 7):
				_piece(tip + Vector3.UP * 0.016, arc, Vector3(w * 0.51, 0.017, length * 0.97), edge.lerp(HOT, 0.38 * fade if k < 9 else 0.0))
		if i % 12 < (7 if flash_core else 3) and age > 0.036 and k < 8 + 15 * fade:
			var inner := r * (0.58 + 0.24 * t) * (1.0 if flash_core else 0.72 + 0.021 * k)
			_piece(arc.x * inner + Vector3.UP * 0.024, arc, Vector3(0.036 * fade, 0.019, inner * 0.18 * fade), edge.lerp(OCHRE, 0.35 * fade))
	# A very short white-hot cross, then a fan of tapered sparks.
	if flash_core and age < 0.14:
		var flash := 1.0 - age / 0.14
		var cross := Basis(Vector3.UP, phase)
		_piece(Vector3.UP * 0.09, cross, Vector3(0.59, 0.055, 0.075) * flash, GOLD)
		_piece(Vector3.UP * 0.09, cross, Vector3(0.085, 0.13, 0.45) * flash, HOT)
		_piece(Vector3.UP * (0.18 * flash + 0.033), cross, Vector3(0.092, 0.36, 0.092) * flash, HOT)
		for j in 8:
			var ray := Basis(Vector3.UP, phase + j * TAU / 8.0)
			var p := ray.x * (0.11 + 0.49 * (1.0 - flash)) + Vector3.UP * (0.115 + 0.05 * (j % 3))
			_piece(p, ray * Basis(Vector3.BACK, 0.45), Vector3(0.22, 0.038, 0.041) * flash, HOT if j % 2 else GOLD)
	# Squat dust clumps roll out under the rim. Seven chips rise and
	# fall on staggered parabolas, each with a sunlit face.
	for i in 7:
		var axis := Basis(Vector3.UP, phase + i * 2.695)
		var f := ((i * 3 + 1) % 7) / 7.0
		var u := clampf((t - 0.035 * f) / (0.72 + 0.28 * f), 0.0, 1.0)
		if u > 0.0 and u < 1.0:
			var p := axis.x * (0.07 + (0.56 + 0.3 * f) * u) + Vector3.UP * (0.061 + (0.89 + f) * u * (1.0 - u))
			var spin := axis * Basis(Vector3.BACK, f * PI + u * 5.0)
			var s := (0.048 + f * 0.045) * (1.0 - smoothstep(0.73, 1.0, u))
			_piece(p, spin, Vector3(1.21, 0.84, 0.93) * s, STONE)
			_piece(p + spin.y * s * 0.49, spin, Vector3(1.17, 0.18, 0.89) * s, GOLD.lerp(Color("bb8860"), u))
		var dust := sin(t * PI) * (0.044 + f * 0.044)
		var trail := axis.x * r * (0.79 + 0.12 * f) + Vector3.UP * (0.034 + 0.13 * t)
		if dust > 0.003:
			_piece(trail, axis, Vector3(1.43, 0.81, 1.65) * dust, SOIL.lerp(Color("c18a55"), f))
			_piece(trail + (axis.z + Vector3.UP) * dust * 0.57, axis, Vector3.ONE * dust * 0.78, Color("dfac6e").lerp(STONE, t))
	if _used % PAGE:
		_pages[_used >> PAGE_BITS].visible_instance_count = _used % PAGE
