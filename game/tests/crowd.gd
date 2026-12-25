extends SceneTree
const Battle=preload("../core/battle.gd")

class Reference extends Battle:
	func density(t:Soldier):
		if t.flock==tick: return t.nearby
		t.nearby=0
		t.flock=tick
		for ally:Soldier in teams[t.team]:
			if ally!=t and ally.pos.distance_squared_to(t.pos)<=.360001: t.nearby+=1
		return t.nearby

func brute(s,team):
	var n=0
	for ally in team:
		if ally!=s and ally.pos.distance_squared_to(s.pos)<=.360001: n+=1
	return n

func geometry():
	var grid=Battle.CrowdGrid.new()
	var team=[]
	var rng=RandomNumberGenerator.new()
	rng.seed=1307143
	for p in [Vector2.ZERO,Vector2(.6,0),Vector2(.60001,0),Vector2(.6399,.32),Vector2(.64,.32),Vector2(7.92,5.92)]:
		var s=Battle.Soldier.new()
		s.pos=p
		team.append(s)
	for i in 250:
		var s=Battle.Soldier.new()
		s.pos=Vector2(rng.randf_range(-.08,8.08),rng.randf_range(-.08,6.08))
		team.append(s)
	for j in 4:
		grid.build(team)
		for s in team:
			assert(grid.count(s)==brute(s,team))
			var old=s.pos
			s.pos+=Vector2(rng.randf_range(-.18,.18),rng.randf_range(-.18,.18))
			grid.moved(s,old)
			assert(grid.count(s)==brute(s,team))
		grid.clear()
		for bucket in grid.cells: assert(bucket.is_empty())
	return true

func compare(profile:String,large:bool):
	var live=Battle.new()
	var ref=Reference.new()
	for sim in [live,ref]:
		assert(sim.db.select(profile))
		sim.demo(3 if large else 2)
		if large:
			sim.spawn(0,"H82",Vector2(.5,2.3))
			sim.spawn(1,"U22",Vector2(7.5,4.2))
	var matched=0
	for step in 6000:
		if step==180:
			for sim in [live,ref]: sim.spawn(0,"U83",Vector2(.5,3.5))
		live.step()
		ref.step()
		assert(live.tick==ref.tick and live.winner==ref.winner and live.counts==ref.counts)
		assert(live.shots.size()==ref.shots.size() and live.alive.size()==ref.alive.size())
		for s in live.soldiers:
			var o=ref.soldiers[s.id]
			assert(s.hp==o.hp and s.target==o.target and s.pos==o.pos and s.attack==o.attack)
			assert(s.hits==o.hits and s.cooldown==o.cooldown and s.death==o.death)
			matched+=1
		if live.winner>=0: break
	assert(live.winner>=0 and live.crowd_grids[0]!=null)
	live.reset()
	for grid in live.crowd_grids:
		if grid:
			for bucket in grid.cells: assert(bucket.is_empty())
	print("Density equivalence OK ",profile," | full soldier snapshots=",matched," | ",ref.tick," ticks | remaining ",ref.counts)
	return true

func _initialize():
	if not geometry(): quit(1); return
	var profiles=[Battle.new().db.profile]
	for x in OS.get_cmdline_user_args():
		if x not in profiles: profiles.append(x)
	for p in profiles:
		if not compare(p,true): quit(1); return
	quit()
