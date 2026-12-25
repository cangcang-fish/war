extends SceneTree
const Board=preload("../core/board.gd")
var b=Board.new()
var checked={}
var ids=[]

func solo(team,code,p=Vector2(3,3)):
	var u=b.db.units[code]
	var g=b.make_group(code,"king" if u.tier==0 else "army")
	g.hp=[int(u.hp)]
	g.live=1
	b.spawn(team,code,p,g)
	return b.soldiers.back()

func compare_damage(a,t,factor,dist=0.5,penetration=0.0):
	var expected=maxi(1,roundi(a.u.atk*100.0/(100+t.u.armor*(1-penetration))*(factor*a.u.damage)))
	assert(b.damage(a,t,1,dist)==expected,"%s versus %s"%[a.u.id,t.u.id])

func one(u):
	b.reset()
	var a=solo(0,u.id)
	var t=solo(1,"O31",Vector2(3.2,3))
	var third=solo(1,"O31",Vector2(3.3,3))
	a.hits=1
	var direct=1.0
	var dist=0.5
	var pierce=0.
	var original=false
	var defense=1.
	match u.route:
		"H1":
			original=true
			t=solo(1,"H82")
			defense=.7
		"H2": direct=2.2
		"H3":
			t=solo(1,"H23")
			direct=1.60
		"H4": pierce=.5
		"H5": direct=1.25
		"H6":
			a.hits=3
			direct=1.6
		"H7":
			original=true
			solo(0,"E11")
			defense=.85
		"H8","O1","O2","U2":
			var spec={"H8":[1,.18],"O1":[1,.35],"O2":[1,.22],"U2":[2,.30]}[u.route]
			a.hits=spec[0]-1
			b.impact(a,t,0.2)
			assert(t.pending==b.damage(a,t) and third.pending==b.damage(a,third,spec[1]))
		"O3":
			a.hp=floori(a.u.hp*.4)
			direct=1.35
		"O4":
			t=solo(1,"H23")
			direct=1.35
		"O5":
			solo(0,u.id,Vector2(3.2,3.2))
			direct=1.25
		"O6":
			original=true
			t=solo(1,"O22")
			defense=.7
		"O7":
			t=solo(1,"E31")
			direct=1.35
		"O8": direct=1.45
		"E1":
			direct=1.25
			dist=3.
		"E2":
			t=solo(1,"E11")
			direct=1.35
		"E3":
			var initial=a.pos
			b.steer(a,t,1.1)
			assert(absf(a.pos.distance_to(initial)-u.speed*1.25*b.dt)<0.0001)
		"E4":
			t.hp=floori(t.u.hp*.3)
			direct=1.55
		"E5":
			original=true
			defense=.70
		"E6":
			t=solo(1,"U22")
			direct=1.5
		"E7": direct=1.25
		"E8":
			a.hp=floori(u.hp*.35)
			original=true
			defense=.75
		"U1":
			original=true
			defense=.85
		"U3":
			b.impact(a,t,2.0)
			b.impact(a,t,2.0)
			b.impact(a,t,2.0)
			assert(a.streak==3)
			direct=1.20
		"U4":
			t=solo(1,"H14")
			direct=1.4
		"U5":
			t.hp=floori(t.u.hp*.49)
			direct=1.30
		"U6":
			original=true
			t=solo(1,"H82")
			dist=2.
			defense=.60
		"U7": direct=1.25
		"U8":
			t.pos=Vector2(6,3)
			direct=1.3
		_:
			assert(false,u.id)
	if original: compare_damage(t,a,defense,dist)
	else: compare_damage(a,t,direct,dist,pierce)
	checked[u.route]=true
	ids.append(u.id)

func kings():
	b.reset()
	var h=solo(0,"HK")
	var t=solo(1,"O31")
	var second=solo(1,"O31")
	var extra=solo(1,"O31")
	var fourth=solo(1,"O31")
	h.hits=2
	b.impact(h,t,0.3)
	assert(second.pending+extra.pending+fourth.pending==2*b.damage(h,t,.6))
	var e=solo(0,"EK")
	second.hp=1
	var prior=second.pending
	e.hits=3
	b.impact(e,t,2.4)
	assert(second.pending-prior==b.damage(e,second))
	var u=solo(0,"UK")
	t.hp=1
	u.hits=3
	compare_damage(u,t,1.8)
	var o=solo(0,"OK")
	o.rage=3
	compare_damage(o,t,1.6)
	for i in 3: b.impact(o,t,0.2)
	assert(o.rage==-1)
	compare_damage(o,t,1.0)
	var knight=solo(0,"H42")
	b.aura[1]="HK"
	b.aura[0]="UK"
	assert(b.damage(knight,t)==roundi(knight.u.atk*100.0/(100+(t.u.armor+4)*.5)*(knight.u.damage*1.06)))

func locks():
	b.reset()
	var hammer=solo(0,"H62")
	var first=solo(1,"O22",Vector2(4,3))
	b.choose(hammer)
	var close=solo(1,"H11",Vector2(3.25,3))
	b.choose(hammer)
	assert(hammer.target==first.id)
	var bow=solo(0,"U31")
	b.choose(bow)
	assert(bow.target==close.id)
	close.pos=Vector2(7,1)
	b.choose(bow)
	assert(bow.target==first.id)
	var tie=solo(1,"H11",Vector2(2,3))
	var king=solo(0,"HK")
	b.choose(king)
	assert(king.target==first.id and tie.id>first.id)
	# A projectile that has lost its original target must not transfer damage to the closest soldier.
	first.hp=0
	var prior=bow.hits
	b.impact(bow,first,1.)
	assert(bow.hits==prior and tie.pending==0)

func _initialize():
	var profiles=["original"]
	if b.db.profile!="original": profiles.append(b.db.profile)
	for key in OS.get_cmdline_user_args():
		if not profiles.has(key): profiles.append(key)
	for profile in profiles:
		checked.clear()
		ids.clear()
		assert(b.db.select(profile))
		for u in b.db.units.values():
			if u.tier>0: one(u)
		assert(checked.size()==32 and ids.size()==108)
		kings()
		locks()
		print("Skill fixtures OK ",profile," ",ids.size()," forms, ",checked.size()," routes, 4 kings, lock and miss")
	quit()
