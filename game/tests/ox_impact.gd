extends SceneTree
# Drive the real soldier solver, manual AnimationPlayer and the same MultiMesh
# emitter used by the atlas. No timers, synthetic attack ticks or hit callbacks.
const Board = preload("../core/board.gd")
const Wave = preload("../view/ox_wave.gd")
var field = preload("../view/field.gd").new()

func _initialize():
	check.call_deferred()

func pieces():
	var wave = field.ox_wave
	var n = 0
	for page in wave._pages:
		n += page.visible_instance_count
	assert(n == wave._used, "stale impact geometry")
	return n

func duel(code):
	var b = Board.new()
	b.running = true
	b.spawn(0, code, Vector2(2, 3), {hp=[1000], live=1})
	b.spawn(1, "H11", Vector2(3, 3), {hp=[1000], live=1})
	var a = b.soldiers[0]
	var target = b.soldiers[1]
	var meta = field.models.manifest[code]
	var is_ox = code.begins_with("O8")
	var entered = -1
	var moving = false
	var winding = false
	field.models.clear()
	field.sync(b)
	assert(pieces() == 0)
	var player = field.models.used[a.id].player
	for i in 150:
		b.step()
		field.sync(b)
		if a.attack >= 0: break
		assert(pieces() == 0, "premature wave on "+code)
		if a.moving and player.current_animation == "Move": moving = true
		if entered < 0 and a.cooldown >= 0: entered = b.tick
		if player.current_animation == "Attack" and player.current_animation_position < meta.hit:
			winding = true
	assert(moving and winding and entered > 0)
	assert(a.attack == b.tick and a.hits == 1 and target.last_hit == b.tick)
	assert(b.tick-entered == ceili(a.interval/b.dt - 0.00001))
	assert(is_equal_approx(player.current_animation_position, meta.hit))
	if not is_ox:
		assert(pieces() == 0)
		return true

	var at_hit = pieces()
	assert(at_hit > 0)
	var center = field.ox_wave._space.origin
	var expected = field.ox_center(code, field.world(a.pos, .004), -a.facing.angle())
	assert(center.is_equal_approx(expected))
	var first_pos = a.pos
	var tick = b.tick
	b.paused = true
	for j in 3:
		field.sync(b)
		assert(b.tick == tick and b.rate() == 0 and pieces() == at_hit)
		assert(field.ox_wave._space.origin.is_equal_approx(center))
	b.paused = false
	# Give the target room to flee and change bearing while the first wave ages.
	target.pos += Vector2(.97, .71)
	for j in 7:
		b.step()
		field.sync(b)
		assert(a.moving and a.pos.distance_to(first_pos) > .001)
		assert(pieces() > 0 and field.ox_wave._space.origin.is_equal_approx(center))
	assert(player.current_animation == "Move")
	field.show_effects = false
	field.sync(b)
	assert(pieces() == 0)
	field.show_effects = true
	field.sync(b)
	assert(pieces() > 0 and field.ox_wave._space.origin.is_equal_approx(center))
	var expired = false
	for j in 100:
		b.step()
		field.sync(b)
		if a.attack != tick: break
		if (b.tick-tick)*b.dt >= Wave.DURATION:
			expired = true
			assert(pieces() == 0)
	assert(expired and a.hits == 2 and a.attack == b.tick)
	assert(pieces() > 0 and not field.ox_wave._space.origin.is_equal_approx(center))
	field.sync(b,Wave.DURATION+.01)
	assert(pieces() == 0)
	print(code, " first=", tick, " next=", b.tick, " impact pieces=", at_hit)
	return true

func gallery():
	var atlas = preload("../view/atlas.gd").new()
	var hud = preload("../view/hud.gd").new()
	root.add_child(hud)
	root.add_child(atlas)
	atlas.open(field, hud, Board.new().db)
	for code in ["O82","O83","O84"]:
		atlas.select(code)
		atlas.choose_action(1)
		var hit = field.models.manifest[code].hit
		atlas.advance(hit-.01)
		assert(pieces() == 0)
		atlas.advance(.06)
		var n = pieces()
		assert(n > 0)
		var frozen = atlas.clock
		var center = field.ox_wave._space.origin
		var scale_factor = field.models.used[0].node.scale.x/field.models.manifest[code].scale
		assert(center.is_equal_approx(field.ox_center(code, Vector3.ZERO, atlas.heading, scale_factor)))
		atlas.toggle_play()
		atlas.advance(.8)
		assert(atlas.clock == frozen and pieces() == n)
		field.show_effects = false
		atlas.advance(.04)
		assert(pieces() == 0)
		field.show_effects = true
		atlas.advance(.04)
		assert(pieces() == n and field.ox_wave._space.origin.is_equal_approx(center))
		atlas.toggle_play()
		atlas.advance(Wave.DURATION)
		assert(pieces() == 0)
		atlas.toggle_count()
		atlas.advance(hit+.05)
		assert(pieces() == n*int(atlas.db.units[code].count))
		atlas.choose_action(0)
		assert(pieces() == 0)
		atlas.toggle_count()
	atlas.choose_action(1)
	atlas.advance(field.models.manifest.O84.hit+.02)
	assert(pieces() > 0)
	atlas.select("H11")
	atlas.advance(field.models.manifest.H11.hit+.02)
	assert(pieces() == 0)
	atlas.select("O82")
	atlas.advance(field.models.manifest.O82.hit+.02)
	assert(pieces() > 0)
	atlas.close()
	assert(pieces() == 0)
	return true

func check():
	root.add_child(field)
	for code in ["O82","O83","O84","H11"]:
		if not duel(code):
			quit(1)
			return
	if not gallery():
		quit(1)
		return
	print("Ox impact OK: battle, chase, pause, effects toggle, atlas and formation")
	quit()
