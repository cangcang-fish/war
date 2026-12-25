extends RefCounted
# Screen-space heraldry in the map's logical pixels. All origins come from
# the map camera, never from coordinates baked into the prototype.
const Art=preload("regalia.gd")
const GOLD=Color("ffdc83")
const MARCH=Color("80dafa")
const SIEGE=Color("ffb25b")
const INK=Color("10172a")
const CREAM=Color("fff4d8")

static func ring(n,p:Vector2,r:float,slope:float,ink:Color,bright:bool):
	# Leave the rear of the ground ellipse behind the keep and its towers.
	var line=PackedVector2Array()
	for i in 65:
		var a=lerpf(-.55,PI+.55,i/64.0)
		line.append(p+Vector2(cos(a),sin(a)*slope)*r)
	var weight=clampf(r*.065,2.2,5.0) if bright else 1.8
	n.draw_polyline(line,Color(INK,.44),weight+6.5,true)
	n.draw_polyline(line,INK,weight+2.8,true)
	n.draw_polyline(line,ink,weight,true)
	if bright:
		n.draw_polyline(line,Color(CREAM,.62),1.0,true)
		for side in [-1,1]:
			var at=p+Vector2(r*side,0)
			Art.gem(n,at,clampf(r*.09,4,7),ink)
			if r>40: Art.gem(n,at,3,ink.lightened(.45),ink)

static func plate(n,font:Font,box:Rect2,title:String,own:bool,active:bool):
	var ink=MARCH if own else SIEGE
	var bg=Color("0c304b") if own else Color("3c1e28")
	if not active: ink=GOLD if own else Color("e9bf83")
	Art.plate(n,box,bg,bg.darkened(.25),ink,6,1.9)
	var s=box.size.y/31.0
	var mid=box.get_center()
	var icon=("shield" if own else "swords") if active else "castle"
	Art.emblem(n,icon,Vector2(box.position.x+21*s,mid.y),.65*s,ink)
	var width=box.size.x-43*s
	var px=roundi(18*s)
	while px>11 and font.get_string_size(title,0,-1,px).x>width: px-=1
	var pos=Vector2(box.position.x+34*s,mid.y+(font.get_ascent(px)-font.get_descent(px))*.5).round()
	n.draw_string_outline(font,pos,title,HORIZONTAL_ALIGNMENT_CENTER,width,px,2,Color("100d1c"))
	n.draw_string(font,pos,title,HORIZONTAL_ALIGNMENT_CENTER,width,px,CREAM)

static func paw(n,p:Vector2,r:float,ink:Color):
	Art.gem(n,p,r+1.4,ink,Color("492a21"))
	Art.gem(n,p,r-1.5,Color("61402b"),Color("513127"))
	var s=r/15.0
	n.draw_circle(p+Vector2(0,3)*s,4.3*s,ink,true,-1,true)
	for side in [-1,1]:
		n.draw_circle(p+Vector2(2.7*side,-4.6)*s,2*s,ink,true,-1,true)
		n.draw_circle(p+Vector2(6.6*side,-1.1)*s,1.65*s,ink,true,-1,true)

static func lair(n,box:Rect2,ink:Color):
	var s=box.size.x/80
	n.draw_set_transform(box.get_center(),0,Vector2.ONE*s)
	Art.gem(n,Vector2.ZERO,39,Color("341824"),INK)
	Art.gem(n,Vector2.ZERO,36,Color("632331"),ink)
	for side in [-1,1]:
		n.draw_set_transform(box.get_center(),0,Vector2(s*side,s))
		Art.shape(n,[4,-5,23,-20,39,-17,27,-13,26,-1,19,-4,13,3,8,2],Color("ff783d"))
		Art.shape(n,[6,-3,23,-17,18,-6,12,1],Color("bc381e"))
	n.draw_set_transform(box.get_center(),0,Vector2.ONE*s)
	Art.shape(n,[-9,-22,0,-14,9,-22,7,-3,0,4,-7,-3],GOLD)
	for side in [-1,1]:
		n.draw_circle(Vector2(4*side,-7),1.75,INK)
	n.draw_set_transform(Vector2.ZERO)
	var font=n.get_theme_default_font()
	var px=roundi(clampf(17*s,11,17))
	var tag=Rect2(box.get_center().x-1.45*px,box.end.y-1.55*px,2.9*px,1.4*px)
	Art.plate(n,tag,Color("592436"),Color("2b1320"),ink,4)
	n.draw_string(font,Vector2(tag.position.x,tag.get_center().y+(font.get_ascent(px)-font.get_descent(px))*.5).round(),
		"龙巢",HORIZONTAL_ALIGNMENT_CENTER,tag.size.x,px,CREAM)

# The point of the pennant sits over the spire. Keep player gold distinct.
static func royal_pin(n,box:Rect2,ally:bool):
	var tint=Color("45edce") if ally else Color("ff705c")
	var fill=Color("105759") if ally else Color("982036")
	var origin=Vector2(box.get_center().x,box.position.y)
	n.draw_set_transform(origin,0,box.size/Vector2(40,44))
	Art.shape(n,[-20,6,-14,0,14,0,20,6,20,28,0,44,-20,28],INK)
	Art.shape(n,[-18,7,-13,2,13,2,18,7,18,27,0,41,-18,27],tint)
	Art.shape(n,[-16,8,-12,4,12,4,16,8,16,26,0,37,-16,26],fill)
	Art.shape(n,[-12,11,-5,16,0,7,5,16,12,11,10,23,-10,23],CREAM)
	n.draw_rect(Rect2(-9,25,18,2.5),GOLD)
	Art.gem(n,Vector2(0,19),3,fill,fill)
	n.draw_set_transform(Vector2.ZERO)

static func crown(n,box:Rect2):
	var s=box.size.x/84.0
	var center=Vector2(box.get_center().x,box.position.y)
	var shade=Color("401a24")
	var warm=Color("ffb238")
	var sun=Color("fff2a7")
	n.draw_set_transform(center,0,Vector2.ONE*s)
	for i in 12:
		n.draw_circle(Vector2(0,34),67-3.3*i,Color(1.0,.68,.18,.025),true,-1,true)
	# Dark keyline, faceted gold and bevelled lower band.
	Art.shape(n,[-41,11,-15,24,0,1,15,24,41,11,33,57,0,63,-33,57],shade)
	Art.shape(n,[-37,16,-14,27,0,6,14,27,37,16,30,52,0,56,-30,52],warm)
	Art.shape(n,[-35,18,-14,28,0,7,14,28,35,18,24,39,0,49,-24,39],sun)
	Art.shape(n,[-31,21,-13,30,0,11,13,30,31,21,21,40,0,47,-21,40],Color("ffda55"))
	Art.shape(n,[-31,47,0,51,31,47,32,54,0,59,-32,54],Color("9b4323"))
	Art.shape(n,[-29,48,0,52,29,48,29,52,0,56,-29,52],sun)
	for side in [-1,1]:
		var tip=Vector2(38*side,14)
		n.draw_circle(tip,5.5,shade,true,-1,true)
		n.draw_circle(tip,3.5,sun,true,-1,true)
		Art.gem(n,Vector2(side*24,39),5,Color("bc2c23"),CREAM)
	Art.gem(n,Vector2(0,6),6,sun,shade)
	Art.gem(n,Vector2(0,36),12.5,shade,CREAM)
	Art.gem(n,Vector2(0,36),8.5,Color("24c8ff"),Color("177cdb"))
	Art.shape(n,[-7,36,0,29,5,34,-2,34],Color("bdf8ff"))
	# A separate short pointer keeps the crown clear of the flag.
	Art.shape(n,[-10,65,10,65,0,77],INK)
	Art.shape(n,[-5,67,5,67,0,73],GOLD)
	Art.shape(n,[-28,17,-25,15,-24,7,-22,15,-16,17,-22,18,-24,24,-25,18],CREAM)
	n.draw_set_transform(Vector2.ZERO)
