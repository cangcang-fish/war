extends SceneTree

# --script tests/skill_coverage.gd -- original beta2 beta3 --strict
# Design sections 6-7 and 14-21. Expected damage is independent of damage().
const Battle = preload("../core/battle.gd")
const Board = preload("../core/board.gd")
const SPLASH = {"H8":[1,.4,3,.18], "O1":[1,.6,1,.35], "O2":[1,.4,2,.22],
	"U2":[2,.5,3,.30], "HK":[3,.4,2,.60]}
var b = Battle.new()
var checks = 0
var errors = 0
var subject = ""

func check(ok, label):
	checks += 1
	if not ok:
		errors += 1
		if errors <= 16: push_error("%s %s %s" % [b.db.profile, subject, label])

func unit(side, code, p=Vector2(2,3)):
	var u = b.db.units[code]
	b.spawn(side, code, p, {"hp":[int(u.hp)], "live":1, "kind":"king" if u.tier==0 else "army"})
	return b.soldiers.back()

func expected(a, t, factor=1., pierce=0., bonus=0):
	var armor = (t.u.armor + bonus) * (1. - pierce)
	return maxi(1, roundi(a.u.atk * 100. / (100. + armor) * (a.u.damage * factor)))

func strike(a, t, factor=1., dist=.2, pierce=0.):
	var before = t.pending
	var hits = a.hits
	b.impact(a, t, dist)
	var want = expected(a, t, factor, pierce)
	check(a.hits == hits+1 and t.pending-before == want,
		"%s hit %d vs %s got %d expected %d" % [a.u.id, a.hits, t.u.id, t.pending-before, want])

func first_attack(u):
	# H84 is a single survivor of a three-person ranged template. It has
	# 16 armor, no incoming modifiers and enough HP for one hit of any type.
	b.reset()
	var a = unit(0, u.id, Vector2(1.8,3))
	var t = unit(1, "H84")
	if u.tier==0: unit(0,"O31",Vector2(7.5,5))
	t.cooldown = 100.
	var fired = 1 + ceili((u.interval-.00001) / b.dt)
	for i in fired-1: b.step()
	check(a.hits == 0 and a.attack < 0 and b.shots.is_empty(), "early attack")
	b.step()
	check(a.attack == fired and a.target == t.id, "first attack tick or target")
	if u.range >= 2:
		check(a.hits == 0 and b.shots.size() == 1 and t.hp == t.max_hp, "shot travel")
		b.step()
	var scale = {"H2":2.2, "O4":1.35, "O8":1.45, "E2":1.35, "E7":1.25, "U8":1.3}
	var want = expected(a, t, scale.get(u.route,1.), .5 if u.route=="H4" else 0.)
	check(a.hits == 1 and t.max_hp-t.hp == want and b.shots.is_empty(), "first damage expected %d" % want)

func splash(code):
	var period = SPLASH[code.left(2)][0]
	var radius = SPLASH[code.left(2)][1]
	var cap = SPLASH[code.left(2)][2]
	var scale = SPLASH[code.left(2)][3]
	b.reset()
	var a = unit(0, code, Vector2(1.8,3))
	var t = unit(1, "O31")
	# Add the farther targets first so a team-order slice cannot pass.
	var outside = unit(1, "O31", Vector2(2+radius+.02,3))
	var extra = unit(1, "O31", Vector2(2+radius-.02,3))
	var victims = []
	for i in cap: victims.append(unit(1, "H22" if i==0 else "O31", Vector2(2.08+.08*i,3)))
	for i in period:
		strike(a,t)
		for v in victims:
			check(v.pending == (expected(a,v,scale) if i+1==period else 0), "splash timing and armor")
	check(extra.pending == 0 and outside.pending == 0 and a.hits == period, "splash cap or recursion")

func flight(code, victim, fired_at, moved_to, scale):
	b.reset()
	var a = unit(0, code, Vector2(1,3))
	var t = unit(1, victim, Vector2(1+fired_at,3))
	a.cooldown = 0.
	b.step()
	check(b.shots.size()==1 and a.hits==0, "projectile creation")
	if b.shots.is_empty(): return
	var due = b.shots[0].due
	check(due == 1+ceili(fired_at/8./b.dt), "projectile duration")
	t.pos = Vector2(1+moved_to,3)
	while b.tick < due and b.winner < 0: b.step()
	check(a.hits == 1 and t.max_hp-t.hp == expected(a,t,scale), "distance must be recorded on release")

func skill(u):
	b.reset()
	var a = unit(0,u.id)
	var t = unit(1,"O31",Vector2(2.2,3))
	match u.route:
		"H1":
			strike(unit(1,"E15"),a,.70)
			strike(unit(1,"O25"),a)
		"H2":
			strike(a,t,2.2)
			strike(a,unit(1,"H22"))
			strike(unit(0,u.id),t,2.2)
		"H3":
			for id in ["H22","E22"]: strike(a,unit(1,id),1.60)
			strike(a,t)
		"H4":
			strike(a,unit(1,"H64"),1.,.2,.5)
			b.aura = ["UK","HK"]
			var shield = unit(1,"H11")
			b.impact(a,shield,2.)
			check(shield.pending == expected(a,shield,1.06*.7,.5,4), "two auras, pierce, ranged defense")
		"H5":
			strike(a,unit(1,"H53"),1.25)
			strike(a,unit(1,"H31"))
		"H6":
			for i in 6: strike(a,t,1.60 if i%3==2 else 1.)
		"H7":
			var attacker = unit(1,"O25")
			var ally = unit(0,"H11",Vector2(2.51,3))
			strike(attacker,a)
			ally.pos.x = 2.5
			strike(attacker,a,.85)
		"H8","O1","O2","U2": splash(u.id)
		"O3":
			a.hp = floori(u.hp*.40)+1
			strike(a,t)
			a.hp -= 1
			strike(a,t,1.35)
		"O4":
			strike(a,unit(1,"H23"),1.35)
			strike(a,unit(1,"H53"))
			strike(a,unit(1,"HK"))
		"O5":
			var wolf = unit(0,"O51",Vector2(2.61,3))
			strike(a,t)
			wolf.pos.x = 2.59
			strike(a,t,1.25)
		"O6":
			strike(unit(1,"E84"),a,.70)
			strike(unit(1,"O11"),a)
		"O7":
			strike(a,unit(1,"E31"),1.35)
			strike(a,unit(1,"E71"))
		"O8":
			t.hp = ceili(t.max_hp*.75)
			strike(a,t,1.45)
			t.hp -= 1
			strike(a,t)
		"E1":
			flight(u.id,"O22",3.,1.,1.25)
			flight(u.id,"O22",2.75,3.5,1.)
		"E2":
			strike(a,unit(1,"E11"),1.35)
			strike(a,t)
		"E3":
			for d in [1.,1.01]:
				var start = a.pos
				t.pos = start + Vector2(d,0)
				b.steer(a,t,d)
				var speed = u.speed*(1.25 if d>1 else 1.)
				check(absf(start.distance_to(a.pos)-speed*b.dt)<.00001, "sprint threshold")
		"E4":
			t.hp = floori(t.max_hp*.3)+1
			strike(a,t)
			t.hp -= 1
			strike(a,t,1.55)
		"E5":
			strike(unit(1,"E25"),a,.7)
			strike(unit(1,"U31"),a)
			strike(unit(1,"H51"),a,.7*1.25 if u.armor<=12 else .7)
		"E6":
			for id in ["O11","U22","U82"]: strike(a,unit(1,id),1.5)
			strike(a,t)
		"E7":
			flight(u.id,"O22",1.,2.,1.25)
			flight(u.id,"O22",1.25,.5,1.)
		"E8":
			var attacker = unit(1,"O25")
			a.hp = floori(u.hp*.35)+1
			strike(attacker,a)
			a.hp -= 1
			strike(attacker,a,.75)
		"U1":
			strike(unit(1,"O25"),a,.85)
			strike(unit(1,"E15"),a)
		"U3":
			for i in 4: strike(a,t,1.20 if i>=2 else 1.)
			strike(a,unit(1,"H22"))
			strike(a,t)
			check(a.streak==1, "streak reset")
		"U4":
			strike(a,unit(1,"H64"),1.4)
			strike(a,unit(1,"H22"))
		"U5":
			t.hp = ceili(t.max_hp*.5)
			strike(a,t)
			t.hp -= 1
			strike(a,t,1.30)
		"U6":
			flight("E15",u.id,2.,1.,.60)
			flight("E15",u.id,1.75,2.5,1.)
		"U7":
			strike(a,unit(1,"O32"),1.25)
			strike(a,unit(1,"H62"))
		"U8":
			var ally = unit(1,"O31",Vector2(2.79,3))
			strike(a,t)
			ally.pos.x = 2.9
			b.step()
			strike(a,t,1.30)
		_: check(false,"uncovered route")

func king_skills():
	for code in ["HK","OK","EK","UK"]:
		subject = code
		first_attack(b.db.units[code])
	subject = "HK"
	splash("HK")
	subject = "UK"
	b.reset()
	var king = unit(0,"UK")
	unit(0,"O31",Vector2(.5,5))
	var target = unit(1,"O25",Vector2(2.25,3))
	target.hp = floori(target.max_hp*.4)+1+2*expected(king,target)
	for i in 6:
		# Hit three lands one HP above the threshold. Hit six is below it.
		var hp = target.hp
		king.cooldown=0.
		b.step()
		b.step()
		check(king.hits==i+1 and hp-target.hp==expected(king,target,1.8 if i==5 else 1.),"judgment hit %d" % (i+1))
	subject = "EK"
	b.reset()
	king = unit(0,"EK")
	unit(0,"O31",Vector2(.5,5))
	target = unit(1,"H84",Vector2(2.25,3))
	var low = unit(1,"O25",Vector2(5.5,3))
	var small = unit(1,"H42",Vector2(3,3))
	var outside = unit(1,"E15",Vector2(5.61,3))
	low.hp = 100
	small.hp = 40
	outside.hp = 1
	for i in 4:
		king.cooldown=0.
		b.step()
		b.step()
		check(king.target==target.id and king.hits==i+1,"queen primary shot")
		check(100-low.hp == (expected(king,low) if i==3 else 0), "fourth hit picks lowest HP ratio")
	check(small.hp==40 and outside.hp==1, "queen range or extra target count")
	subject = "OK"
	b.reset()
	king = unit(0,"OK")
	unit(0,"O31",Vector2(.5,5))
	target = unit(1,"O25",Vector2(2.25,3))
	king.hp = floori(king.max_hp*.5)+expected(target,king)
	check(king.rage==0,"rage on spawn")
	target.cooldown = 0.
	b.step()
	check(king.hp==floori(king.max_hp*.5) and king.rage==3, "first damage crossing half HP")
	for i in 4:
		var hp = target.hp
		king.cooldown = 0.
		b.step()
		check(hp-target.hp==expected(king,target,1.6 if i<3 else 1.),"rage hit %d" % (i+1))
	target.cooldown = 0.
	b.step()
	check(king.hp>0 and king.rage==-1, "rage must not rearm")

func auras():
	var board = Board.new()
	check(board.db.select(b.db.profile),"board profile")
	for code in ["HK","OK","EK","UK"]:
		subject = code
		var royal = board.make_group(code,"king")
		board.setup([royal,board.make_group("H11")],[board.make_group("H84")],{"O25":1,"E15":1})
		check(board.begin() and board.aura[0]==code, "king aura on start")
		var king = board.teams[0][0]
		var foe = board.teams[1][0]
		var live = board.counts[0]
		check(king.u.id==code and king.hp==king.max_hp and king.hits==0, "king initial state")
		check(board.damage(foe,king,1.,2.)==expected(foe,king), "no self armor buff")
		check(board.damage(king,foe,1.,2.)==expected(king,foe), "no self attack buff")
		board.hit(foe,king,2.,1000.)
		board.step()
		check(king.hp==0 and board.counts[0]==live and board.aura[0]==code, "aura lost on king death")
		for id in ["O25","E15"]:
			check(board.drop(id,0 if id=="O25" else 1,-1), "late deployment")
			var late = board.teams[0].back()
			var buffed = (code=="OK" and id=="O25") or (code=="UK" and id=="E15")
			check(late.u.id==id and board.damage(late,foe,1.,2.)==expected(late,foe,1.06 if buffed else 1.), "late attack "+id)
			check(board.damage(foe,late,1.,2.)==expected(foe,late,1.,0.,4 if code=="HK" else 0), "late armor "+id)
			var start = late.pos
			board.steer(late,foe,6.)
			var moved = late.u.speed * board.dt * (1.06 if code=="EK" else 1.)
			check(absf(late.pos.distance_to(start)-moved)<.00001,"late speed "+id)
		board.setup([board.make_group("O31")],[board.make_group("H84")],{})
		check(board.aura==["",""], "aura leaked into next battle")
		board.setup([board.make_group(code,"king"),board.make_group("O31")],[board.make_group("H84")],{})
		check(board.begin(),"restart")
		king=board.teams[0][0]
		check(king.hp==king.max_hp and king.hits==0 and king.rage==0 and king.streak==0, "king recovery")

func wolf_selection():
	subject = "O5"
	for gap in [.3999,.4,.4001]:
		b.reset()
		var lead = unit(0,"O53",Vector2(1.8,3))
		var prey = unit(1,"O31")
		unit(0,"O51",Vector2(2+gap,3))
		lead.cooldown=0.
		b.step()
		check(prey.max_hp-prey.hp==expected(lead,prey,1.25 if gap<=.4 else 1.), "pack radius %.4f" % gap)
	b.reset()
	var wolf = unit(0,"O51")
	var marked = unit(1,"O31",Vector2(2.2,3))
	var rival = unit(1,"O31",Vector2(4,3))
	wolf.cooldown=0.
	b.step()
	check(wolf.hits==1 and marked.wolf==1, "first bite")
	marked.pos.x=2.9
	rival.pos.x=2.2
	for i in b.period: b.step()
	check(wolf.target==rival.id and marked.wolf==0, "a wolf must ignore its own mark")

	# The second wolf ignores a closer enemy until the first is killed.
	b.reset()
	wolf = unit(0,"O51")
	var second = unit(0,"O51",Vector2(1.3,3))
	marked = unit(1,"O25",Vector2(2.2,3))
	rival = unit(1,"O31",Vector2(1.3,3.3))
	wolf.cooldown=0.
	b.step()
	check(second.target==marked.id and second.hits==0, "follow another wolf")
	marked.cooldown=0.
	b.step()
	check(marked.hits==1 and wolf.death==b.tick and wolf.hp==0 and marked.wolf==0, "death releases bite")
	for i in b.period: b.step()
	check(second.target==rival.id, "dead wolf left a stale mark")

	b.reset()
	wolf = unit(0,"O51",Vector2(1.8,3))
	second = unit(0,"O53",Vector2(2.2,3))
	marked = unit(1,"O25")
	wolf.cooldown=0.
	second.cooldown=0.
	b.step()
	var total = expected(wolf,marked,1.25)+expected(second,marked,1.25)
	check(marked.wolf==2 and marked.max_hp-marked.hp==total, "two wolves support each other")
	wolf.cooldown=0.
	b.step()
	check(wolf.hits==2 and marked.wolf==2, "repeat bite counted twice")
	marked.cooldown=0.
	b.step()
	check(wolf.hp==0 and second.hp>0 and marked.wolf==1, "death must release one of two bites")

func priority_edges():
	for id in ["H22","E22","E42"]:
		subject = id
		for side in [-1,1]:
			b.reset()
			var rider = unit(0,id,Vector2(1,3))
			unit(1,"O31",Vector2(2,3+.6*side))
			unit(1,"O31",Vector2(2.4,3+.9*side))
			var bow = unit(1,"H42",Vector2(4,3))
			b.step()
			check(rider.target==bow.id and (rider.pos.y-3)*side<0, "flank toward less crowded side")
	subject = "U6"
	b.reset()
	var seeker = unit(0,"U62",Vector2(1,3))
	unit(1,"H71")
	var far = unit(1,"O22",Vector2(6,3))
	b.choose(seeker)
	check(seeker.target==far.id, "0.35 reach outranks a closer 0.34")
	for id in ["E31","U51","O82"]:
		subject = id
		b.reset()
		seeker = unit(0,id,Vector2(1,3))
		var shield = unit(1,"H11")
		var axe = unit(1,"O31")
		shield.hp -= 1
		axe.hp -= 1
		var higher = shield.hp/shield.max_hp > axe.hp/axe.max_hp
		var preferred = shield if higher==(id=="O82") else axe
		var other = axe if preferred==shield else shield
		preferred.pos.x=1.95
		other.pos.x=1.2
		b.choose(seeker)
		check(seeker.target==preferred.id, "HP ratio must outrank distance")
	# Both axes see the same pre-damage HP, even when hit one takes it below 75%.
	subject = "O8"
	b.reset()
	var left = unit(0,"O82",Vector2(1.75,3))
	var right = unit(0,"O84",Vector2(2.25,3))
	var target = unit(1,"O25")
	var initial = ceili(target.max_hp*.75)
	target.hp=initial
	left.cooldown=0.
	right.cooldown=0.
	b.step()
	check(initial-target.hp==expected(left,target,1.45)+expected(right,target,1.45), "same-step HP snapshot")

func radius_edges():
	# Single-precision coordinates can represent x=2.4 as 2.400000095.
	for id in ["O22","H82","HK"]:
		subject = id
		b.reset()
		var a = unit(0,id,Vector2(1.75,3))
		unit(0,"O31",Vector2(.5,1))
		var primary = unit(1,"H42")
		var edge = unit(1,"H42",Vector2(2.4,3))
		var outside = unit(1,"H42",Vector2(2,3.4001))
		var spec = SPLASH[id.left(2)]
		for i in spec[0]:
			a.cooldown=0.
			b.step()
			if not b.shots.is_empty(): b.step()
		check(a.hits==spec[0] and primary.hp<primary.max_hp, "main hit")
		check(edge.max_hp-edge.hp==expected(a,edge,spec[3]) and outside.hp==outside.max_hp, "0.4 splash edge")
	subject = "U8"
	for crowded in [false,true]:
		for gap in [.5999,.6,.6001]:
			b.reset()
			var a = unit(0,"U84",Vector2(.8,3))
			var t = unit(1,"H42",Vector2(1,3))
			unit(1,"H42",Vector2(1+gap,3))
			if crowded:
				for i in 70: unit(1,"H42",Vector2(5+.25*(i%10),.5+.5*floori(i/10.)))
			a.cooldown=0.
			b.step()
			b.step()
			var damage = expected(a,t,1.30 if gap>.6 else 1.)
			check(a.hits==1 and t.max_hp-t.hp==damage, "density gap=%.4f indexed=%s" % [gap,crowded])

func lost_projectile():
	subject = "U3"
	b.reset()
	var bow = unit(0,"U31",Vector2(1,3))
	var target = unit(1,"H42",Vector2(3.8,3))
	var ally = unit(0,"O25",Vector2(3.6,3))
	var other = unit(1,"H42",Vector2(5,3))
	target.hp=1
	bow.cooldown=0.
	ally.cooldown=0.
	b.step()
	check(target.death==b.tick and ally.hits==1 and b.shots.size()==1, "target died in flight")
	for i in 10: b.step()
	check(b.shots.is_empty() and bow.hits==0 and bow.streak==0 and other.hp==other.max_hp, "miss credited or redirected")

func _initialize():
	var profiles = []
	var strict = false
	for arg in OS.get_cmdline_user_args():
		if arg=="--strict": strict=true
		elif not profiles.has(arg): profiles.append(arg)
	if profiles.is_empty(): profiles=["original","beta2","beta3"]
	for profile in profiles:
		if not b.db.select(profile):
			push_error("Invalid profile "+profile)
			quit(1)
			return
		var start = checks
		var before = errors
		var routes = {}
		var forms = 0
		for u in b.db.units.values():
			if u.tier==0: continue
			subject = u.id
			first_attack(u)
			skill(u)
			routes[u.route]=true
			forms += 1
		check(forms==108 and routes.size()==32,"roster size")
		king_skills()
		auras()
		if strict:
			wolf_selection()
			priority_edges()
			radius_edges()
			lost_projectile()
		print("coverage ",profile," strict=",strict," forms=",forms," routes=",routes.size()," kings=4",
			" checks=",checks-start," failed=",errors-before)
	quit(int(errors>0))
