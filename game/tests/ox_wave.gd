extends SceneTree

# Capture the actual draw inputs too. The dummy renderer may discard
# MultiMesh transform data, so this test does not depend on GPU readback.
class Probe extends "res://view/ox_wave.gd":
	var draws := []

	func _piece(at: Vector3, axes: Basis, size: Vector3, tint: Color) -> void:
		var world := global_transform * _space * Transform3D(axes * Basis.from_scale(size), at)
		draws.append([world, tint])
		super._piece(at, axes, size, tint)

	func begin_frame() -> void:
		super.begin_frame()
		draws.clear()

	func visible_count() -> int:
		var count := 0
		for page in _pages:
			count += page.visible_instance_count
		return count

func _initialize() -> void:
	check.call_deferred()

func check() -> void:
	var wave := Probe.new()
	root.add_child(wave)
	wave.position = Vector3(0.4, 0.1, -0.2)
	wave.rotation.y = 0.67
	var center := Vector3(3.25, 0.004, 4.5)
	wave.begin_frame()
	for t in [-0.01, 0.46, 1.0]:
		wave.impact(center, t, 0.45, 82)
	wave.impact(center, 0.1, 0.0, 82)
	assert(wave.draws.is_empty() and wave.visible_count() == 0)
	for radius in [0.32, 1.35]:
		var last := 0.0
		for t in [0.0, 0.045, 0.105, 0.19, 0.285, 0.39, 0.45]:
			wave.begin_frame()
			wave.impact(center, t, radius, 82)
			assert(wave.visible_count() == wave.draws.size() and wave.visible_count() > 0)
			var reach := 0.0
			var height := 0.0
			var lip := 0
			var inner := 0
			for draw in wave.draws:
				var xf: Transform3D = draw[0]
				assert(xf.is_finite() and xf.basis.determinant() > 0.0)
				var p: Vector3 = (xf.origin - center) / radius
				var distance := Vector2(p.x, p.z).length()
				reach = maxf(reach, distance)
				height = maxf(height, p.y)
				if p.y < 0.05 and distance > 0.77:
					lip += 1
				if p.y < 0.05 and distance > 0.53 and distance < 0.62:
					inner += 1
			assert(reach >= last - 0.001 and reach <= 1.0)
			last = reach
			if t == 0.19:
				assert(height > 0.32 and reach > 0.77)
				assert(lip >= 24 and inner >= 12)
		assert(last > 0.94)
	wave.begin_frame()
	wave.impact(center, 0.16, 0.38, 83)
	var reference := wave.draws.duplicate()
	wave.begin_frame()
	wave.impact(center, 0.16, 0.38, 84)
	assert(reference != wave.draws)
	for repeat in 2:
		wave.begin_frame()
		for i in 32:
			wave.impact(center + Vector3.RIGHT * i, 0.16, 0.38, 83)
		assert(wave.visible_count() == reference.size() * 32)
		assert(wave.get_child_count() == ceili(wave.visible_count() / float(wave.PAGE)))
	var pages := wave.get_child_count()
	wave.begin_frame()
	assert(wave.visible_count() == 0)
	wave.impact(center, 0.16, 0.38, 83)
	assert(reference == wave.draws and wave.visible_count() == reference.size())
	assert(wave.get_child_count() == pages)
	print("Ox wave OK: world center, two scales, rewind, expiry and 32 impacts, ", pages, " pooled batches")
	quit()
