extends SceneTree

# --headless --script tests/neutral_edges.gd [-- original beta4 ...]
# 03_中立生物.md, N02/N10 target changes and the N11 breath sector.
const Battle = preload("../core/battle.gd")
const NEAR = Vector2(2.7,3)
const FAR = Vector2(6,3)
const EPS = 0.000001
var b = Battle.new()
var checks = 0
var errors = 0
var subject = ""

func check(ok,label):
	checks+=1
	if not ok:
		errors+=1
		if errors<=24: push_error("%s %s | %s" % [b.db.profile,subject,label])

func unit(team,code,pos):
	var u=b.db.units[code]
	b.spawn(team,code,pos,{hp=[int(u.hp)],live=1,kind="army"})
	var s=b.soldiers.back()
	# The targets cannot attack. Only the test moves the alternate target.
	s.cooldown=1000.
	s.mobility=0.
	return s

# H84, H22 and N11 have no incoming-damage modifiers. Use the selected
# profile's attack, global damage and target armor, independent of damage().
func expected(a,t,factor):
	return maxi(1,roundi(a.u.atk*100./(100.+t.u.armor)*(a.u.damage*factor)))

func advance(steps):
	for i in steps: b.step()

func fire(a,t):
	# Skip only the idle cooldown. Targeting, travel and damage use step().
	a.cooldown=0.
	b.step()
	var ok=b.shots.size()==1 and b.shots[0].a==a.id and b.shots[0].b==t.id
	check(ok,"expected one shot at "+t.u.id)
	return b.shots[0].due if ok else b.tick

func landed(a,t,before,streak):
	var factor=1.35 if streak==1 else 1.
	if a.u.id=="N10": factor=1.+.08*mini(4,streak-1)
	var want=expected(a,t,factor)
	check(b.shots.is_empty() and before-t.hp==want,
		"hit %d on %s lost %d HP, expected %d" % [streak,t.u.id,before-t.hp,want])

func shoot(a,t,streak):
	var before=t.hp
	var due=fire(a,t)
	advance(due-b.tick)
	landed(a,t,before,streak)

func switching(code,scenario):
	subject=code+" "+scenario
	b.reset()
	var a=unit(0,code,Vector2(1,3))
	var x=unit(1,"H84",Vector2(3.8,3))
	var y=unit(1,"N11",FAR)
	# B is nearer, at full HP and its template count is smaller than A's.
	# Both shooters must prefer B as soon as it enters range.
	shoot(a,x,1)
	if scenario=="steady":
		for hit in range(2,7): shoot(a,x,hit)
		check(a.hits==6,"six uninterrupted hits")
		return
	if scenario=="in_flight":
		# Fire a second shot at A just before a scheduled retarget. During its
		# flight the shooter selects B then A. The old shot retains hit 2,
		# but landing it must not turn the next shot at A into hit 3.
		advance(posmod(b.period-2-b.tick,b.period))
		var before=x.hp
		var due=fire(a,x)
		y.pos=NEAR
		b.step()
		check(a.target==y.id and b.tick<due,"switched to B during flight")
		y.pos=FAR
		advance(b.period)
		check(a.target==x.id and b.tick<due,"back on A before old shot arrived")
		advance(due-b.tick)
		landed(a,x,before,2)
	else:
		y.pos=NEAR
		advance(b.period)
		check(a.target==y.id,"selected B")
		if scenario=="miss":
			var due=fire(a,y)
			y.pending=y.hp
			advance(due-b.tick)
			check(y.death<due and y.hp==0 and b.shots.is_empty() and a.hits==1,
				"shot at B missed after death")
		elif scenario=="other_hit":
			shoot(a,y,1)
		y.pos=FAR
		advance(b.period)
		check(a.target==x.id,"selected A again")
	shoot(a,x,1)
	shoot(a,x,2)

func sector(direction,radius,angle,inside):
	subject="N11 dir=%d r=%.7f angle=%.7f" % [direction,radius,rad_to_deg(angle)]
	b.reset()
	var a=unit(0,"N11",Vector2(3.5,3))
	a.facing=Vector2(direction,0)
	var x=unit(1,"H84",a.pos+a.facing)
	var y=unit(1,"H22",a.pos+a.facing.rotated(angle)*radius)
	for i in 3: b.impact(a,x,1.)
	var want=expected(a,y,.45) if inside else 0
	check(y.pending==want,"extra damage %d, expected %d" % [y.pending,want])

func dragon():
	var half=deg_to_rad(35.)
	for direction in [-1,1]:
		# Single-precision coordinates can round either way. Check points
		# just inside the tolerance and beyond it, avoiding a rounding tie.
		sector(direction,2.4-EPS,0.,true)
		sector(direction,2.4,0.,true)
		sector(direction,2.4+.5*EPS,0.,true)
		sector(direction,2.4+2*EPS,0.,false)
		sector(direction,1.,PI,false)
		for signum in [-1,1]:
			sector(direction,2.,signum*(half-EPS),true)
			sector(direction,2.,signum*half,true)
			sector(direction,2.4,signum*half,true)
			sector(direction,2.,signum*(half+EPS),true)
			sector(direction,2.,signum*(half+4*EPS),false)
	subject="N11 cadence, cap, distance and armor"
	b.reset()
	var a=unit(0,"N11",Vector2(1,3))
	var x=unit(1,"H84",Vector2(2,3))
	var extras=[]
	# Add the farthest first so taking the first five would hit the wrong unit.
	for i in 6: extras.append(unit(1,"H22" if i%2 else "H84",Vector2(3.3-i*.2,3)))
	for hit in range(1,7):
		b.impact(a,x,1.)
		check(x.pending==hit*expected(a,x,1.),"primary hit once per strike")
		for i in extras.size():
			var y=extras[i]
			var want=0 if i==0 else floori(hit/3.)*expected(a,y,.45)
			check(y.pending==want,"strike %d extra %d damage %d, expected %d" % [hit,i,y.pending,want])

func _initialize():
	var active=b.db.profile
	var profiles=[]
	for arg in OS.get_cmdline_user_args():
		var profile=active if arg=="active" else arg
		if not profiles.has(profile): profiles.append(profile)
	if profiles.is_empty(): profiles.append(active)
	for profile in profiles:
		var start=checks
		var failed=errors
		subject=profile
		var ready=b.db.select(profile) and b.db.enable_neutrals()
		check(ready,"load profile and neutral units")
		if ready:
			for code in ["N02","N10"]:
				for scenario in ["steady","other_hit","detour","miss","in_flight"]:
					switching(code,scenario)
			dragon()
		print("NEUTRAL_EDGES profile=",profile," checks=",checks-start,
			" passed=",checks-start-(errors-failed)," failed=",errors-failed)
	quit(int(errors>0))
