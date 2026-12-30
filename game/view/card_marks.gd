extends RefCounted
# Draw over the shared face. No badges are baked into the source paintings.
const Art=preload("regalia.gd")
const MAGIC=1
const FLYING=2
const MOUNTED=4
const GROUND=8
const ORDER=[FLYING,MAGIC,MOUNTED,GROUND]
const GROUND_NAME="地面部队"
const RIDERS=["H94","O94","OA4","E94"]
const EDGES={MAGIC:Color("e3b1ff"),FLYING:Color("80f0ff"),MOUNTED:Color("ffda83"),GROUND:Color("ffd78e")}
const BASES={MAGIC:Color("642396"),FLYING:Color("075980"),MOUNTED:Color("864219"),GROUND:Color("86602a")}

static func for_unit(u)->int:
	# Only roster entries have both a unit tier and a formation size.
	if not u is Dictionary or not u.get("id") is String or u.id=="" or u.get("tier",0)<=0 or not u.has("count"): return 0
	var route=u.get("route",u.id.left(2))
	var mask=FLYING if u.get("airborne",false) else 0
	if route in ["O1","U2","U8"]: mask|=MAGIC
	if route in ["H2","E2"] or u.id in RIDERS: mask|=MOUNTED
	return mask if mask else GROUND

static func describe(mask:int)->String:
	var kinds=PackedStringArray()
	if mask&MAGIC: kinds.append("魔法")
	if mask&FLYING: kinds.append("飞行")
	if mask&MOUNTED: kinds.append("骑行")
	if mask&GROUND: kinds.append(GROUND_NAME)
	return " · ".join(kinds)

static func paint(n:CanvasItem,width:float,mask:int,spell=false):
	if not mask: return
	var r=clampf(width*.099,10.,20.)
	var p=Vector2(maxf(r+1,width*.133),r+width*.053 if spell else width*.28+r*.81)
	for kind in ORDER:
		if (mask & kind)==0: continue
		_badge(n,p.round(),r,kind)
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

static func _badge(n:CanvasItem,p:Vector2,r:float,kind:int):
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
		MAGIC:
			# A diagonal wand with a large four-pointed glint.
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
