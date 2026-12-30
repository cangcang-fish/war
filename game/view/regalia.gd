extends Control
# Stair-step silhouettes and the heraldry used by both views, in HUD units.
const INK=Color("0a1324")
const GOLD=Color("edc680")
const SUN=Color("ffe8ae")
const STYLES={
	"plain":["293f58","16273d","566e83","e3e9e8"],
	"on":["22617a","133752","edc680","ffe8ae"],
	"gold":["ffe497","cf8434","ffe6a3","3b2117"],
	"off":["243044","182132","404d5e","8695a7"],
	"danger":["903d30","502530","ff9679","fff4d8"],
}
var kind=""
var tint=GOLD
var icon_scale=1.0
var arrow_y=0.0

func _init():
	mouse_filter=MOUSE_FILTER_IGNORE

static func line(n,points,col,weight=1.5):
	n.draw_polyline(PackedVector2Array(points),col,weight,true)

static func shape(n,coords,col):
	var p=PackedVector2Array()
	for i in range(0,coords.size(),2): p.append(Vector2(coords[i],coords[i+1]))
	n.draw_colored_polygon(p,col)

static func gem(n,p,r,c,edge=INK):
	var q=PackedVector2Array([p+Vector2.UP*r,p+Vector2.RIGHT*r,p+Vector2.DOWN*r,p+Vector2.LEFT*r])
	n.draw_colored_polygon(q,c)
	q.append(q[0])
	line(n,q,edge,1.3)

static func plate(n,rect,top,bottom,edge,k=6,stroke=1.6):
	var x=rect.position.x
	var y=rect.position.y
	var l=rect.end.x
	var b=rect.end.y
	var j=ceilf(k*.5)
	var points=PackedVector2Array()
	var colors=PackedColorArray()
	for p in [Vector2(x+k,y),Vector2(l-k,y),Vector2(l-k,y+j),Vector2(l-j,y+j),Vector2(l-j,y+k),Vector2(l,y+k),Vector2(l,b-k),Vector2(l-j,b-k),Vector2(l-j,b-j),Vector2(l-k,b-j),Vector2(l-k,b),Vector2(x+k,b),Vector2(x+k,b-j),Vector2(x+j,b-j),Vector2(x+j,b-k),Vector2(x,b-k),Vector2(x,y+k),Vector2(x+j,y+k),Vector2(x+j,y+j),Vector2(x+k,y+j)]:
		points.append(p)
		colors.append(top.lerp(bottom,(p.y-y)/rect.size.y))
	if top.a>0: n.draw_polygon(points,colors)
	points.append(points[0])
	line(n,points,edge,stroke)

static func emblem(n,key,p,s,c=GOLD):
	n.draw_set_transform(p,0,Vector2.ONE*s)
	match key:
		"crown":
			shape(n,[-15,-8,-7,-3,0,-13,7,-3,15,-8,12,6,-12,6],c)
			n.draw_rect(Rect2(-12,8,24,3),c)
			gem(n,Vector2.ZERO,4,Color("4a819e"),Color("674831"))
			for tip in [Vector2(-14,-10),Vector2(0,-14),Vector2(14,-10)]: n.draw_circle(tip,2,c)
		"castle":
			for a in [-10,10]:
				n.draw_rect(Rect2(a-4,-4,8,15),c)
				for d in [-4,2]: n.draw_rect(Rect2(a+d,-7,3,4),c)
			n.draw_rect(Rect2(-6,-10,12,21),c)
			n.draw_rect(Rect2(-1,-17,2,9),c)
			n.draw_rect(Rect2(0,-17,8,4),c)
			n.draw_rect(Rect2(-3,4,6,8),INK)
		"book","swords":
			for a in [-1,1]:
				n.draw_set_transform(p,0,Vector2(a*s,s))
				if key=="book":
					line(n,[Vector2(0,10),Vector2(5,7),Vector2(14,7),Vector2(14,-10),Vector2(5,-10),Vector2(0,-7),Vector2(0,10)],c,2)
					for y in [-5,0]: n.draw_rect(Rect2(4,y,7,2),c)
				else:
					shape(n,[-12,9,6,-11,14,-14,11,-6,-9,12],c)
					n.draw_line(Vector2(-15,3),Vector2(-4,14),c,3,true)
					n.draw_line(Vector2(-10,9),Vector2(-15,14),c,4,true)
		"coin":
			n.draw_circle(Vector2.ZERO,13,Color("ac6225"))
			n.draw_circle(Vector2(0,-2),12,Color("ffe99a"))
			n.draw_circle(Vector2(0,-2),10,Color("eda934"))
			n.draw_circle(Vector2(0,-2),7,Color("b16523"),false,2,true)
			gem(n,Vector2(0,-2),5,SUN,Color("e59422"))
		"ap": shape(n,[1,-14,11,-14,2,-2,10,-2,-6,15,-2,3,-10,3],c)
		"flag":
			n.draw_rect(Rect2(-8,-13,3,27),c)
			shape(n,[-6,-12,12,-12,7,-6,12,1,-6,1],c)
		"ridge":
			shape(n,[-18,9,-9,-6,-5,0,2,-13,9,0,12,-4,19,9],c)
			shape(n,[-4,9,2,-5,6,9],INK)
		"speed":
			for x in [-10,1]:
				shape(n,[x-2,-10,x+4,-10,x+12,0,x+4,10,x-2,10,x+6,0],c)
		"fang":
			for signum in [-1,1]:
				n.draw_set_transform(p,0.,Vector2(signum*s,s))
				shape(n,[1,11,7,4,12,-13,15,-4,14,5,9,11,4,14],c)
			shape(n,[-7,-9,0,-13,7,-9,0,6],c)
		"skull":
			shape(n,[-12,1,-12,-7,-7,-13,7,-13,12,-7,12,1,7,6,6,12,-6,12,-7,6],c)
			for side in [-1,1]:
				n.draw_circle(Vector2(side*5,-2),3.5,INK)
				n.draw_rect(Rect2(side*2-1,7,2,5),INK)
		"leaf":
			shape(n,[0,-16,10,-5,11,2,7,9,1,13,-1,-7,-2,12,-9,8,-11,0,-8,-7],c)
			for side in [-1,1]: n.draw_line(Vector2(0,6),Vector2(side*8,-2),INK,1.8,true)
		"shield":
			shape(n,[0,-14,12,-9,11,2,7,9,0,14,-7,9,-11,2,-12,-9],c)
			n.draw_rect(Rect2(-2,-7,4,14),INK)
			n.draw_rect(Rect2(-6,-3,12,3),INK)
		"cards":
			line(n,[Vector2(-10,5),Vector2(-14,-8),Vector2(-5,-12)],c,2)
			n.draw_rect(Rect2(-6,-9,18,23),c)
			gem(n,Vector2(3,2),5,INK)
		"diamond": gem(n,Vector2.ZERO,12,INK,c)
		"banner":
			shape(n,[-24,-35,24,-35,24,14,0,31,-24,14],Color("b58742"))
			shape(n,[-21,-35,21,-35,21,13,0,28,-21,13],Color("134a70"))
			line(n,[Vector2(-18,-35),Vector2(-18,11),Vector2(0,24),Vector2(18,11),Vector2(18,-35)],GOLD)
			emblem(n,"shield",p,s*1.1,SUN)
	n.draw_set_transform(Vector2.ZERO)

# Use the same lightning silhouette as the action-point balance. Measure
# the entire group so the bolt follows the caption at every UI scale.
static func ap_caption(n,title:String,cost:int,glyph:String,center:Vector2,width:float,f:Font,px:int,ink:Color,accent:Color):
	var amount=str(cost)
	var prefix=1.48 if glyph!="" else 0.
	var span=0.
	var caption=0.
	while true:
		caption=f.get_string_size(title,0,-1,px).x
		span=caption+(prefix+1.60)*px+f.get_string_size(amount,0,-1,px).x
		if span<=width or px<=11: break
		px-=1
	var x=center.x-span*.5
	var base=center.y+(f.get_ascent(px)-f.get_descent(px))*.5
	if glyph!="": emblem(n,glyph,Vector2(x+px*.53,center.y),px/26.,ink)
	x+=prefix*px
	n.draw_string(f,Vector2(x,base).round(),title,HORIZONTAL_ALIGNMENT_LEFT,-1,px,ink)
	x+=caption
	emblem(n,"ap",Vector2(x+px,center.y),px/27.,accent)
	n.draw_string(f,Vector2(x+1.60*px,base).round(),amount,HORIZONTAL_ALIGNMENT_LEFT,-1,px,ink)

static func action_face(n):
	var key="off" if n.disabled else n.get_meta("skin")
	if n.is_hovered() and not n.disabled: key="gold" if key=="on" else ("on" if key=="plain" else key)
	var style=STYLES[key]
	var r=Rect2(Vector2(1,1),n.size-Vector2(2,3))
	plate(n,Rect2(r.position+Vector2(0,2),r.size),INK,INK,Color("070e1b"))
	if n.is_pressed(): r.position.y+=1
	plate(n,r,Color(style[0]),Color(style[1]),Color(style[2]))
	n.draw_rect(Rect2(9,3,n.size.x-18,2),Color("fff4ca") if key=="gold" else Color("ffffff21"))
	if key in ["on","gold"] and n.size.x>54 and not n.text.ends_with("×"):
		for x in [10,n.size.x-10]: gem(n,Vector2(x,n.size.y/2),2.7,Color(style[2]),Color("88512b"))
	var f=n.get_theme_font("font")
	var px=n.get_theme_font_size("font_size")
	var icon=n.get_meta("glyph")
	if n.has_meta("ap_cost"):
		var ink=Color(style[3])
		ap_caption(n,n.text,n.get_meta("ap_cost"),icon,r.get_center(),n.size.x-32,f,px,ink,ink if key in ["gold","off"] else Color("80dafa"))
		return
	var extra=px*1.8 if icon!="" else 0
	while px>11 and f.get_string_size(n.text,0,-1,px).x+extra>n.size.x-16: px-=1
	var extent=f.get_string_size(n.text,0,-1,px)
	var center=r.get_center()
	var color=Color(style[3])
	if icon!="": emblem(n,icon,center-Vector2(extent.x/2+px*.25,0),minf(1.15,px/26.0),color if key in ["gold","off"] else GOLD)
	var at=center+Vector2((extra-extent.x)*.5,(f.get_ascent(px)-f.get_descent(px))*.5)
	n.draw_string(f,at.round(),n.text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func _draw():
	var r=Rect2(Vector2.ZERO,size)
	match kind:
		"head","foot":
			var bot=kind=="foot"
			draw_polygon([Vector2.ZERO,Vector2(size.x,0),size,Vector2(0,size.y)],[Color("20344a"),Color("20344a"),INK,INK])
			var y=0 if bot else size.y-2
			draw_rect(Rect2(0,y,size.x,2),GOLD)
			if bot:
				for x in [17,size.x-17]: gem(self,Vector2(x,1),5,SUN)
		"vignette":
			for edge in [0,size.y]:
				var jump=112 if edge==0 else -112
				draw_polygon([Vector2(0,edge),Vector2(size.x,edge),Vector2(size.x,edge+jump),Vector2(0,edge+jump)],[Color("06173848"),Color("06173848"),Color("06173800"),Color("06173800")])
		"frame":
			plate(self,r.grow(3),INK,INK,Color("060a12"),12)
			plate(self,r,Color("203249"),Color("0b1527"),SUN,11,2)
			plate(self,r.grow(-5),Color.TRANSPARENT,Color.TRANSPARENT,Color("dfaa54"),7)
			for a in [1,-1]:
				for b in [1,-1]:
					draw_set_transform(Vector2(0 if a==1 else size.x,0 if b==1 else size.y),0,Vector2(a,b))
					shape(self,[8,28,8,8,28,8,23,12,15,12,12,15,12,23],SUN)
					gem(self,Vector2(8,8),4,SUN,Color("6d4b2e"))
			draw_set_transform(Vector2.ZERO)
			if arrow_y!=0:
				var dir=signf(arrow_y)
				var p=Vector2(0 if dir>0 else size.x,absf(arrow_y))
				var q=[p+Vector2(dir*6,-19),p-Vector2(dir*16,0),p+Vector2(dir*6,19)]
				draw_colored_polygon(q,Color("1c2b40"))
				line(self,q,SUN,2)
		"portrait": plate(self,r,Color("367195"),Color("10203a"),tint,5)
		"tag": plate(self,r,Color("0e2037ef"),Color("081428ef"),tint,4,1.3)
		_: emblem(self,kind,size*.5,icon_scale,tint)
