extends RefCounted
# Flat, non-interactive decorations drawn in the game's 1440 x 900 HUD grid.
const Trim=preload("regalia.gd")
const Marks=preload("card_marks.gd")
const GOLD=Trim.GOLD
const INK=Trim.INK
const SUN=Trim.SUN
const EDGE=Color("47637d")
const TINT=[Color("80dafa"),Color("ffa987"),Color("ccaeff"),Color("86e7be"),Color("ffcb82"),Color("daa6ff")]

static func canvas(ui,x,y,w,h,parent=null):
	var n=ui.place(Control.new(),x,y,w,h,parent)
	n.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return n

static func rule(n,x,y,w,c=GOLD):
	n.draw_line(Vector2(x,y),Vector2(x+w,y),Color(c,.53),1.25)
	for px in [x,x+w]: Trim.gem(n,Vector2(px,y),3.7,c,INK)

static func sheet(n,index):
	var tint=TINT[index]
	var center=Vector2(556,347)
	n.draw_rect(Rect2(0,0,1440,900),Color("081423"))
	Trim.plate(n,Rect2(330,102,1087,775),Color("182e43"),Color("0b192b"),Color("b6925b"),11)
	Trim.plate(n,Rect2(336,108,1075,763),Color.TRANSPARENT,INK,Color("695a44"),7,1)
	# Etched compass behind the plate. The writing column stays quiet.
	for r in [229,240,251]:
		n.draw_arc(center,r,-1.25,3.62,140,Color(tint,.11),1.45,true)
	for i in range(-32,92):
		var d=Vector2.from_angle(i*TAU/160)
		n.draw_line(center+d*229,center+d*(248 if i%4==0 else 236),Color(tint,.20),1.4,true)
	for i in 62:
		var p=Vector2(350+i*863%410,123+i*101%526)
		Trim.gem(n,p,1+i%3,Color(tint,.23),Color.TRANSPARENT)
	# Inlaid corners and a divider between the two pages.
	for x in [342,1405]:
		for y in [114,865]:
			n.draw_set_transform(Vector2(x,y),0,Vector2(1 if x<400 else -1,1 if y<200 else -1))
			Trim.shape(n,[0,0,38,0,30,3,10,3,3,10,3,30,0,38],GOLD)
			Trim.gem(n,Vector2(4,4),4,SUN,Color("87683f"))
	n.draw_set_transform(Vector2.ZERO)
	rule(n,366,665,1015)
	n.draw_line(Vector2(316,113),Vector2(316,870),Color("415063"),1.5)
	Trim.gem(n,Vector2(316,490),5,GOLD)

static func row(n,selected,tint):
	var w=n.size.x
	var h=n.size.y
	var over=n.is_hovered()
	var first=tint.darkened(.58) if selected else Color("20354a" if over else "162639")
	var last=tint.darkened(.76) if selected else Color("0c1c30")
	var rim=SUN if selected else (GOLD if over else Color("294057"))
	Trim.plate(n,Rect2(1,1,w-2,h-2),first,last,rim,5,2 if selected else 1)
	if selected:
		n.draw_rect(Rect2(1,7,3,h-14),GOLD)
		Trim.gem(n,Vector2(w-10,h*.5),4,SUN)

static func image_rect(ui,parent,tex,src,dst):
	if not tex: return
	var part=AtlasTexture.new()
	part.atlas=tex
	var ratio=tex.get_width()/720.
	part.region=Rect2(src.position*ratio,src.size*ratio)
	part.filter_clip=true
	var face=TextureRect.new()
	face.texture=part
	face.mouse_filter=Control.MOUSE_FILTER_IGNORE
	face.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	face.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ui.place(face,dst.position.x,dst.position.y,dst.size.x,dst.size.y,parent)

static func miniature(ui,parent,texture,x,y,d,spell=false):
	ui.rect(x,y,d,d,INK,Color("977f56"),2,parent)
	image_rect(ui,parent,texture,Rect2(152,96,416,416) if spell else Rect2(134,129,452,452),Rect2(x+2,y+2,d-4,d-4))

static func class_badges(n,unit):
	var mask=Marks.for_unit(unit)
	if not mask: return
	var count=0
	var double=mask==(Marks.FLYING|Marks.MOUNTED)
	for kind in [Marks.MAGIC,Marks.FLYING,Marks.MOUNTED]:
		if mask&kind:
			Marks._badge(n,Vector2(336,42+count*39 if double else 56),18 if double else 22,kind)
			count+=1
	n.draw_set_transform(Vector2.ZERO)
	if mask!=Marks.GROUND: return
	# The upper-right tab still describes attack range for ground troops.
	Marks.paint(n,n.size.x,mask)
	if unit.range<2: Trim.emblem(n,"swords",Vector2(336,57),1.18,SUN)
	else:
		n.draw_set_transform(Vector2(336,57),0,Vector2.ONE)
		n.draw_arc(Vector2(-13,13),29,-PI*.52,.04,24,SUN,3,true)
		n.draw_line(Vector2(-14,-16),Vector2(16,14),GOLD,1.65,true)
		n.draw_line(Vector2(-15,15),Vector2(15,-15),SUN,3,true)
		Trim.shape(n,[7,-14,17,-17,14,-7],SUN)
		Trim.shape(n,[-16,9,-9,6,-11,13,-17,17],SUN)
		n.draw_set_transform(Vector2.ZERO)

static func medallion(n,tint):
	var c=n.size*.5
	var r=n.size.x*.5
	n.draw_circle(c,r,tint.darkened(.65))
	n.draw_circle(c,r-2,GOLD,false,2,true)
	if r<90: return
	for i in 64:
		var v=Vector2.from_angle(i*TAU/64)
		n.draw_line(c+v*(r-20),c+v*(r-5 if i%4==0 else r-13),GOLD,1.5,true)
	n.draw_circle(c,r-22,SUN,false,2,true)
	for i in 8: Trim.gem(n,c+Vector2.from_angle(i*PI/4)*(r-12),7,SUN,INK)

static func price_band(n):
	Trim.plate(n,Rect2(4,2,382,66),Color("243951"),INK,GOLD,8)
	n.draw_line(Vector2(198,16),Vector2(198,54),Color("7e755f"),1.4)
	Trim.gem(n,Vector2(198,35),4,GOLD)

static func stat_table(n):
	Trim.plate(n,Rect2(0,0,593,133),Color("102539"),Color("0b182a"),Color("3b5367"),6,1.3)
	for x in [197,395]:
		n.draw_line(Vector2(x,13),Vector2(x,119),Color("294052"))
	for x in [14,212,410]:
		n.draw_line(Vector2(x,66),Vector2(x+164,66),Color("304458"))
	for i in 6:
		var p=Vector2(32+i%3*198,33+int(i/3)*66)
		var c=[Color("fa8d84"),Color("ffc07e"),Color("87c8ff"),Color("98e0ba"),Color("efcc84"),Color("87dadb")][i]
		n.draw_set_transform(p,0,Vector2.ONE*.95)
		match i:
			0:
				Trim.shape(n,[-14,-8,-9,-12,-4,-12,0,-8,4,-12,9,-12,14,-8,14,-2,0,13,-14,-2],c)
				Trim.shape(n,[-11,-7,-7,-10,-4,-9,-10,-4],Color("ffe1c8"))
			1: Trim.emblem(n,"swords",p,.92,c)
			2: Trim.emblem(n,"shield",p,1.,c)
			3:
				for r in [6,12]: n.draw_circle(Vector2.ZERO,r,c,false,2,true)
				n.draw_circle(Vector2.ZERO,2,c)
				n.draw_line(Vector2.ZERO,Vector2(14,-14),c,2.5,true)
				Trim.shape(n,[7,-10,15,-16,14,-9,9,-7],c)
			4:
				n.draw_circle(Vector2.ZERO,12,c,false,2.4,true)
				Trim.line(n,[Vector2(0,-8),Vector2.ZERO,Vector2(6,3)],c,2.5)
				n.draw_rect(Rect2(-4,-16,8,3),c)
			5:
				for k in range(-1,2):
					var v=Vector2(k*-4,k*6)
					n.draw_line(v+Vector2(-14,0),v+Vector2(-6,0),c,2.5,true)
				Trim.shape(n,[-3,-12,5,-12,2,-2,12,5,12,9,-8,9],c)
				n.draw_rect(Rect2(-9,11,22,2),c)
	n.draw_set_transform(Vector2.ZERO)

# A static targeting sketch. Positions are illustrative and never call combat code.
static func spell_diagram(n,card):
	var col=Color(card.color)
	var c=Vector2(296,64)
	Trim.plate(n,Rect2(0,0,593,128),Color("081525"),Color("142b42"),EDGE,6)
	for j in range(14,593,24): n.draw_line(Vector2(j,7),Vector2(j,121),Color("3c638436"))
	for j in range(16,128,24): n.draw_line(Vector2(7,j),Vector2(585,j),Color("3c638436"))
	var points=[]
	match card.id:
		"M04":
			for j in 6: points.append(Vector2(134+64*j,[66,39,80,53,91,61][j]))
			Trim.line(n,points,col,3)
		"M08":
			n.draw_rect(Rect2(134,37,324,54),Color(col,.22))
			n.draw_rect(Rect2(134,37,324,54),col,false,2)
			n.draw_line(Vector2(134,64),Vector2(455,64),col,2)
			Trim.shape(n,[440,55,459,64,440,73],col)
			for j in 10: points.append(Vector2(159+j*30,54+j%2*20))
		"M07","M10":
			for j in 12:
				var v=Vector2(201+j%6*38,46+int(j/6)*36)
				if card.id=="M10" or j%6 in [1,2,3,4]: points.append(v)
				else: n.draw_circle(v,7,EDGE)
			n.draw_rect(Rect2(175,20,242,88),col,false,1.5)
		"M03":
			points.append(c)
			n.draw_circle(c,27,col,false,2,true)
			for v in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
				n.draw_line(c+v*21,c+v*37,col,2)
		_:
			n.draw_circle(c,54,Color(col,.13))
			n.draw_circle(c,54,col,false,2,true)
			if card.id=="M01":
				n.draw_circle(c,21,Color(col,.28))
				n.draw_circle(c,21,SUN,false,1.5,true)
				for j in 4: points.append(c+Vector2.from_angle(j*TAU/4)*14)
				for j in 8: points.append(c+Vector2.from_angle(j*TAU/8)*39)
			else:
				points.append(c)
				for j in 5: points.append(c+Vector2.from_angle(j*TAU/5)*36)
	for j in 4:
		for side in [-1,1]:
			n.draw_circle(c+Vector2(side*(198+j%2*34),-21+42*int(j/2)),7,EDGE)
	for v in points:
		var hot=card.id=="M01" and v.distance_to(c)<21
		var r=5 if hot else 7
		n.draw_circle(v,r+2,INK)
		n.draw_circle(v,r,SUN if hot else col)
		n.draw_circle(v,2 if hot else 3,Color.WHITE)
	Trim.gem(n,Vector2(31,64),5,col)
	Trim.gem(n,Vector2(562,64),5,col)
