extends RefCounted
# Draw over the shared face. No badges are baked into the source paintings.
const Art=preload("regalia.gd")
const MAGIC=1
const FLYING=2
const MOUNTED=4
const GROUND=8
const RANGED=16
const ORDER=[RANGED,MAGIC,FLYING,MOUNTED,GROUND]
const GROUND_NAME="地面部队"
const RIDERS=["H94","O94","OA4","E94"]
const EDGES={MAGIC:Color("e3b1ff"),RANGED:Color("95f2d3"),FLYING:Color("80f0ff"),MOUNTED:Color("ffda83"),GROUND:Color("ffd78e")}
const BASES={MAGIC:Color("642396"),RANGED:Color("08614b"),FLYING:Color("075980"),MOUNTED:Color("864219"),GROUND:Color("86602a")}

# Same caster classes as the hunter's target rule. Elemental effects alone
# do not make a unit a caster. The atlas uses 2 as the ranged threshold.
static func attack_kind(u)->int:
	if u.get("route",u.id.left(2)) in ["O1","U2","U8"]: return MAGIC
	return RANGED if u.get("range",0.)>=2. else 0

static func for_unit(u)->int:
	# Only roster entries have both a unit tier and a formation size.
	if not u is Dictionary or not u.get("id") is String or u.id=="" or u.get("tier",0)<=0 or not u.has("count"): return 0
	var route=u.get("route",u.id.left(2))
	var mask=FLYING if u.get("airborne",false) else 0
	if route in ["H2","E2"] or u.id in RIDERS: mask|=MOUNTED
	return (mask if mask else GROUND)|attack_kind(u)

static func describe(mask:int)->String:
	var kinds=PackedStringArray()
	if mask&MAGIC: kinds.append("魔法")
	elif mask&RANGED: kinds.append("物理远程")
	if mask&FLYING: kinds.append("飞行")
	if mask&MOUNTED: kinds.append("骑行")
	if mask&GROUND: kinds.append(GROUND_NAME)
	return " · ".join(kinds)

static func paint(n:CanvasItem,width:float,mask:int,spell=false):
	if not mask: return
	var r=clampf(width*.099,10.,20.)
	var p=Vector2(maxf(r+1,width*.133),r+width*.053 if spell else width*.28+r*.81)
	# A ranged emblem replaces the boot without changing the ground flag.
	if mask & (MAGIC|RANGED): mask &= ~GROUND
	var first=p
	for kind in ORDER:
		if (mask & kind)==0: continue
		# In compact recruitment portraits a third badge would overflow.
		if p.y+r>n.size.y: p=Vector2(width-first.x,first.y)
		_badge(n,p.round(),r,kind,spell)
		p.y+=r*2+1
	n.draw_set_transform(Vector2.ZERO)

# Shared silhouette for the card medallion and ordinary town pennant.
static func boot(n,ivory:Color,leather:Color):
	Art.shape(n,[-9,-10,2,-10,2,-6,1,-6,1,-2,4,2,9,3,11,5,11,7,2,7,-3,5,-4,7,-9,7,-9,2,-8,-1,-8,-6,-9,-6],ivory)
	n.draw_rect(Rect2(-9,-5,10,2),leather)
	n.draw_rect(Rect2(-9,8,5,2),ivory)
	Art.shape(n,[-3,6,3,8,11,8,10,10,2,10,-3,8],ivory)
	n.draw_line(Vector2(-3,-1),Vector2(2,-2),leather,1.1,true)
	n.draw_line(Vector2(-1,2),Vector2(3,1),leather,1.2,true)

# Local 24 px silhouette, also drawn directly in the 19 px deployment pin.
static func attack_icon(n:CanvasItem,kind:int,ink:Color,accent:Color,shade:Color):
	if kind==RANGED:
		# Taut string and curved limbs behind a bright shaft and broadhead.
		Art.line(n,[Vector2(-9,-9),Vector2(-7,7),Vector2(9,9)],accent,1.8)
		n.draw_arc(Vector2(-9,9),18.,-PI*.5,0.,16,ink,3.0,true)
		n.draw_line(Vector2(-9,9),Vector2(6,-6),shade,4.8,true)
		n.draw_line(Vector2(-9,9),Vector2(6,-6),ink,2.6,true)
		Art.shape(n,[-1,-7,10,-10,7,1,4,-4],ink)
	elif kind==MAGIC:
		# Crooked wizard's hat. Keep the broad brim clear at pin size.
		Art.shape(n,[-9,4,-5,-5,0,-11,8,-9,3,-6,5,-2,9,4],ink)
		Art.shape(n,[-9,0,8,0,9,4,-10,4],shade)
		Art.shape(n,[-12,6,-8,3,8,3,12,6,11,8,4,9,-5,9,-11,8],ink)
		Art.shape(n,[-3,2,0,-1,3,2,0,5],accent)

static func _badge(n:CanvasItem,p:Vector2,r:float,kind:int,spell=false):
	var c=EDGES[kind]
	var bg=BASES[kind]
	n.draw_set_transform(p,0,Vector2.ONE*(r/16.))
	n.draw_circle(Vector2(0,1),17.4,Color("060d1af5"),true,-1,true)
	n.draw_circle(Vector2.ZERO,15.6,c,true,-1,true)
	n.draw_circle(Vector2.ZERO,14.,bg.darkened(.46),true,-1,true)
	n.draw_circle(Vector2(0,-1),12.6,bg,true,-1,true)
	var ivory=Color("fff9e4")
	match kind:
		GROUND:
			boot(n,ivory,Color("784619"))
		RANGED, MAGIC when not spell:
			attack_icon(n,kind,ivory,Color("ffdc84"),bg.darkened(.5))
		MAGIC:
			# Spell cards keep their wand, distinct from caster units.
			n.draw_line(Vector2(-8,8),Vector2(2,-2),ivory,3.6,true)
			Art.shape(n,[4,-12,6,-6,12,-4,6,-2,4,4,2,-2,-4,-4,2,-6],Color.WHITE)
			Art.shape(n,[-6,-10,-5,-7,-2,-6,-5,-5,-6,-2,-7,-5,-10,-6,-7,-7],c)
			Art.shape(n,[6,3,7,6,10,7,7,8,6,11,5,8,2,7,5,6],c)
		FLYING:
			for side in [-1,1]:
				n.draw_set_transform(p,0,Vector2(side,1)*(r/16.))
				Art.shape(n,[1,1,5,-5,13,-8,11,-3,6,-1,11,-1,8,3,4,4,8,4,5,8,2,9],Color("e2ffff"))
				Art.shape(n,[1,2,5,-3,12,-7,6,-1,2,4],Color("94edff"))
		MOUNTED:
			# A knight in profile. The small negative triangle separates jaw and neck.
			Art.shape(n,[-10,9,-8,2,-3,-4,-6,-3,-2,-8,1,-8,1,-12,5,-8,6,-4,11,1,10,5,6,5,2,2,0,4,5,9],ivory)
			Art.shape(n,[-11,3,-10,-2,-7,-7,-3,-9,-6,-5,-3,-6],c)
			n.draw_circle(Vector2(4,-3),1.55,Color("492419"))
