extends SceneTree

# --script tests/load.gd [-- original beta2 --sizes=100,500,1000 --stages]
# Measure wall time around the real step() only. No rendering or skeletons.
const Battle = preload("../core/battle.gd")
const MAX_STEPS = 6000
const BANDS = ["(75%,100%]", "(50%,75%]", "(0%,50%]"]

# Opt in separately. Timers add overhead. The first five entries are disjoint.
# Uncached density() scans are nested inside choose() and impact().
class Probe extends Battle:
	var costs = [0, 0, 0, 0, 0, 0]

	func choose(s: Soldier):
		var start = Time.get_ticks_usec()
		super.choose(s)
		costs[0] += Time.get_ticks_usec() - start

	func steer(s: Soldier, b: Soldier, dist: float):
		var start = Time.get_ticks_usec()
		super.steer(s, b, dist)
		costs[1] += Time.get_ticks_usec() - start

	func separate():
		var start = Time.get_ticks_usec()
		super.separate()
		costs[2] += Time.get_ticks_usec() - start

	func rebuild():
		var start = Time.get_ticks_usec()
		super.rebuild()
		costs[3] += Time.get_ticks_usec() - start

	func impact(a, b, dist):
		var start = Time.get_ticks_usec()
		super.impact(a, b, dist)
		costs[4] += Time.get_ticks_usec() - start

	func density(t: Soldier):
		if t.flock == tick: return super.density(t)
		var start = Time.get_ticks_usec()
		var result = super.density(t)
		costs[5] += Time.get_ticks_usec() - start
		return result

	func breakdown(total):
		var shares = []
		for us in costs: shares.append(100.0 * us / total)
		print(("  share_pct choose=%.1f steer=%.1f separate=%.1f rebuild=%.1f impact=%.1f"
			+ " nested_density_scans=%.1f") % shares)

func _deploy(sim, units):
	if units != 1000:
		sim.demo(1 if units == 100 else 5)
		return
	# demo(10) would extend beyond the field. Fit ten sets of the original
	# four groups per side into 5 x 8 positions inside the 8 x 6 arena.
	sim.reset()
	for team in 2:
		var ids = sim.db.rules.left if team == 0 else sim.db.rules.right
		for i in 40:
			var x = 3.5 - 0.75 * floori(i / 8.0)
			var y = 0.375 + 0.75 * (i % 8)
			sim.spawn(team, ids[i % ids.size()], Vector2(x if team == 0 else 8.0 - x, y))

func _ready_to_fight(sim, units):
	if sim.tick != 0 or sim.winner != -1 or not sim.shots.is_empty(): return false
	if sim.soldiers.size() != units or sim.alive.size() != units: return false
	if sim.counts != [units >> 1, units >> 1]: return false
	if sim.counts != [sim.teams[0].size(), sim.teams[1].size()]: return false
	for i in units:
		var s = sim.soldiers[i]
		if s.id != i or sim.alive[i] != s or s.hp != s.u.hp or s.anchor != s.pos: return false
		if s.pos.x < 0.08 or s.pos.x > 7.92 or s.pos.y < 0.08 or s.pos.y > 5.92: return false
		if s.target != -1 or s.cooldown != -1.0 or s.pending or s.moving: return false
		if s.last_hit != -100 or s.attack != -100 or s.death != -100: return false
		if s.hits or s.streak or s.previous != -1 or s.bypass or s.lane: return false
		if s.nearby or s.rage or s.flock != -1 or s.flank or s.wolf or s.bitten!=-1: return false
	return true

func _returned(sim):
	return (sim.pool.free_list.size() == sim.pool.created
		and sim.missiles.free_list.size() == sim.missiles.created
		and sim.soldiers.is_empty() and sim.alive.is_empty() and sim.shots.is_empty()
		and sim.teams == [[], []] and sim.occupied.is_empty() and sim.counts == [0, 0])

func _restart(sim, units):
	# Replay up to the first volley outside the timing sample, then abort
	# with live projectiles to cover both natural and interrupted resets.
	var soldiers = {}
	var shots = {}
	for s in sim.soldiers: soldiers[s] = true
	for p in sim.shots: shots[p] = true
	for p in sim.missiles.free_list: shots[p] = true
	if soldiers.size() != units or shots.size() != sim.missiles.created: return false
	sim.reset()
	if not _returned(sim): return false
	_deploy(sim, units)
	if not _ready_to_fight(sim, units) or sim.pool.created != units: return false
	for s in sim.soldiers:
		if not soldiers.erase(s): return false
	while sim.shots.is_empty() and sim.winner < 0 and sim.tick < MAX_STEPS:
		sim.step()
	var volley = sim.shots.duplicate()
	if volley.is_empty() or sim.missiles.created != shots.size(): return false
	for p in volley:
		if not shots.has(p) or p.fired != sim.tick or p.due <= sim.tick: return false
		if p.a < 0 or p.b < 0 or p.a >= units or p.b >= units: return false
		if sim.soldiers[p.a].melee or sim.soldiers[p.a].team == sim.soldiers[p.b].team: return false
	sim.reset()
	if not _returned(sim): return false
	for p in volley:
		if p.a != -1 or p.b != -1: return false
	for p in sim.missiles.free_list:
		if not shots.erase(p): return false
	print("  pools=ok soldiers_reused=", units, " shots_created=", sim.missiles.created,
		" first_volley_returned=", volley.size())
	return true

func _stats(samples):
	if samples.is_empty(): return "n=0"
	var total = 0
	var over_25 = 0
	var over_50 = 0
	for us in samples:
		total += us
		if us > 25000: over_25 += 1
		if us > 50000: over_50 += 1
	samples.sort()
	var n = samples.size()
	var p95 = samples[ceili(n * 0.95) - 1]
	return "n=%d mean_ms=%.3f p95_ms=%.3f peak_ms=%.3f over25=%d over50=%d" % [
		n, total / (1000.0 * n), p95 / 1000.0, samples.back() / 1000.0, over_25, over_50]

func _run(sim, units):
	_deploy(sim, units)
	if not _ready_to_fight(sim, units): return false
	var samples = []
	var bands = [[], [], []]
	var peak_shots = 0
	var capacity = sim.missiles.created
	var total = 0
	if sim is Probe: sim.costs.fill(0)
	for i in MAX_STEPS:
		var live = sim.alive.size()
		var start = Time.get_ticks_usec()
		sim.step()
		var elapsed = Time.get_ticks_usec() - start
		total += elapsed
		samples.append(elapsed)
		var band = 0 if live * 4 > units * 3 else (1 if live * 2 > units else 2)
		bands[band].append(elapsed)
		peak_shots = maxi(peak_shots, sim.shots.size())
		if sim.winner >= 0: break
	print("units=", units, " profile=", sim.db.profile, " winner=", sim.winner,
		" survivors=", sim.counts, " seconds=%.2f" % (sim.tick * sim.dt),
		" peak_shots=", peak_shots, " ", _stats(samples))
	for i in bands.size():
		print("  live=", BANDS[i], " ", _stats(bands[i]))
	if sim is Probe: sim.breakdown(total)
	if samples.size() != sim.tick or sim.winner not in [0, 1]: return false
	var survivors = [0, 0]
	for s in sim.soldiers:
		if s.hp > 0: survivors[s.team] += 1
	if survivors != sim.counts or survivors[1 - sim.winner] != 0: return false
	if survivors[sim.winner] == 0 or survivors[sim.winner] != sim.alive.size(): return false
	if sim.missiles.created != maxi(capacity, peak_shots): return false
	return _restart(sim, units)

func _initialize():
	var profiles = []
	var stages = false
	var sizes = [100, 500, 1000]
	for arg in OS.get_cmdline_user_args():
		if arg == "--stages":
			stages = true
		elif arg.begins_with("--sizes="):
			sizes.clear()
			for value in arg.trim_prefix("--sizes=").split(","):
				if value not in ["100", "500", "1000"]:
					push_error("Use --sizes=100,500,1000 or a subset")
					quit(1)
					return
				if not sizes.has(int(value)): sizes.append(int(value))
			sizes.sort() # Reuse one growing pool per profile.
		else:
			profiles.append(arg)
	if profiles.is_empty(): profiles.append(Battle.new().db.profile)
	print("headless step wall time, 20 Hz, budgets 1x=50ms 2x=25ms, winner 0=left 1=right")
	if stages: print("instrumented=true, step times include per-function timer overhead")
	for profile in profiles:
		var sim = Probe.new() if stages else Battle.new()
		if not sim.db.select(profile):
			push_error("Unknown or invalid load profile " + profile)
			quit(1)
			return
		if (sim.db.rules.ticks != 20 or sim.tps != 20 or sim.dt != 0.05
				or sim.db.rules.retarget != 0.25 or sim.period != 5):
			push_error("Expected 20 Hz and 5-step retargeting")
			quit(1)
			return
		for units in sizes:
			if not _run(sim, units):
				push_error("Load or pool check failed for %s with %d soldiers" % [profile, units])
				quit(1)
				return
	quit()
