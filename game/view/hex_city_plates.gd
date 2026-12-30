extends RefCounted
# Figure 57B. Local specialty and allegiance are independent.
const Art=preload("regalia.gd")
const Insignia=preload("map_insignia.gd")
const Marks=preload("card_marks.gd")
const Realm=preload("landmark.gd")
const CRESTS={"H":"shield","O":"fang","E":"leaf","U":"skull","C":"castle"}
const FULL=2.35
const DELAY=.18
const INK=Color("091425")
const CREAM=Color("fff0ce")
const GOLD=Color("ffd47d")
const TYPES=["兵营","军械所","空港",Marks.GROUND_NAME]
const SILK=[
	[Color("ad462e"),Color("64202b"),Color("ffdf99")],
	[Color("4469a1"),Color("18294c"),Color("cbebff")],
	[Color("198279"),Color("073837"),Color("9dffea")],
	[Color("94632d"),Color("4e331e"),Color("fff1bd")]]
var boxes={}
var hovered=-1
var elapsed=0.

func bind():
	hovered=-1
	elapsed=0.
	boxes.clear()

func allowed(n):
	return n.app.mode=="map" and not n.app.options and not n.app.menu_open and n.app.tab<0 and not n.down and not n.dragging and not n.planning and not n.moving and n.target<0

func point(n,pos,cell):
	var next=-1
	if cell>=0 and allowed(n):
		var city=n.w.map_snapshot.cells[cell].city
		if boxes.has(city) and boxes[city].has_point(pos): next=city
	if next!=hovered:
		hovered=next
		elapsed=0.
		n.queue_redraw()

func clear(n):
	if hovered<0: return
	hovered=-1
	elapsed=0.
	n.queue_redraw()

func advance(n,delta):
	if hovered<0: return
	if not allowed(n):
		clear(n)
	elif elapsed<DELAY:
		elapsed+=delta
		if elapsed>=DELAY: n.queue_redraw()

func _text(n,center:Vector2,caption:String,px:int,color:Color):
	var font=n.app.ui.bold
	var width=font.get_string_size(caption,0,-1,px).x
	var pos=(center+Vector2(-width*.5,px*.36)).round()
	n.draw_string_outline(font,pos,caption,0,-1,px,2,INK)
	n.draw_string(font,pos,caption,0,-1,px,color)

func _banner(n,at,scale,key):
	if key<0: return
	var silk=SILK[key]
	var bright=silk[2]
	n.draw_set_transform(at,0.,Vector2.ONE*scale)
	var outline=PackedVector2Array([Vector2(-19,-25),Vector2(19,-25),Vector2(19,16),Vector2(0,27),Vector2(-19,16)])
	n.draw_polygon(outline,PackedColorArray([silk[0],silk[0],silk[1],silk[1],silk[1]]))
	outline.append(outline[0])
	Art.line(n,outline,INK,4.)
	Art.line(n,outline,Color("eac280"),1.55)
	Art.line(n,[Vector2(-15,-22),Vector2(15,-22),Vector2(15,14),Vector2(0,23),Vector2(-15,14),Vector2(-15,-22)],Color("ffde925e"),.9)
	Art.shape(n,[-15,-22,15,-22,15,-9,-15,5],Color("d3eff816"))
	n.draw_line(Vector2(-16,-25),Vector2(16,-25),Color("ffedb4"),1.8,true)
	for x in [-15,15]: n.draw_circle(Vector2(x,-21),1.5,Color("ffdd8e"))
	var origin=at-Vector2(0,4)*scale
	n.draw_set_transform(origin,0.,Vector2.ONE*scale)
	match key:
		0:
			Art.shape(n,[-11,1,-10,-5,-6,-10,1,-12,7,-10,11,-5,12,0,1,0,1,6,9,3,9,8,0,13,-6,9,-6,2,-10,2],bright)
			Art.shape(n,[-12,0,-3,0,-3,5,-6,9,-10,7],bright)
			n.draw_rect(Rect2(-13,-2,26,3),Color("fff3c7"))
			Art.shape(n,[-10,-9,-14,-11,-10,-14,0,-15,5,-13,2,-9,0,-11,-6,-12],Color("ffaf5e"))
			Art.shape(n,[1,-10,4,-9,5,-2,1,-2],Color("bd7530"))
			Art.line(n,[Vector2(-7,1),Vector2(-2,1),Vector2(-2,7)],silk[1],1.7)
		1:
			Art.shape(n,[-14,-4,-8,-3,-8,-6,14,-6,14,0,9,0,4,5,4,8,9,10,9,12,-10,12,-10,10,-5,8,-5,4,-12,1],bright)
			n.draw_line(Vector2(-7,-5),Vector2(13,-5),Color("effbff"),2.3)
			Art.shape(n,[-10,-3,12,-3,9,-1,-8,-1],Color("71acd8"))
			Art.gem(n,Vector2(10,-11),2.7,CREAM,CREAM)
			n.draw_set_transform(origin+Vector2(-4,-10)*scale,-.52,Vector2.ONE*.83*scale)
			n.draw_rect(Rect2(-1.7,-1,3.4,9),Color("e4ba79"))
			Art.shape(n,[-9,-3,6,-3,9,0,9,4,-9,4],Color("ffe4a5"))
		3:
			n.draw_set_transform(origin,0.,Vector2.ONE*scale*1.14)
			Marks.boot(n,bright,silk[1])
		2:
			for side in [-1,1]:
				n.draw_set_transform(origin,0.,Vector2(side,1)*scale)
				Art.shape(n,[1,-3,7,-5,15,-10,13,-4,6,0,11,-1,8,4,3,6,7,6,2,11,0,10],bright)
				Art.line(n,[Vector2(2,-2),Vector2(8,-5),Vector2(14,-9)],Color("f2ffe8"))
			Art.shape(n,[0,-9,3,-4,0,6,-3,-4],Color("ffeda7"))
	n.draw_set_transform(at,0.,Vector2.ONE*scale)
	Art.gem(n,Vector2(0,16),2.6,CREAM,CREAM)
	n.draw_set_transform(Vector2.ZERO)

# Segment versus box on the two box axes and the line normal.
func _crosses(box:Rect2,a:Vector2,b:Vector2):
	var half=box.size*.5
	var leg=(b-a)*.5
	var delta=(a+b)*.5-box.get_center()
	var reach=leg.abs()+half
	if absf(delta.x)>reach.x or absf(delta.y)>reach.y: return false
	return absf(delta.cross(leg))<=half.x*absf(leg.y)+half.y*absf(leg.x)

# The hit box includes the hanging tip. Reserve the whole silhouette when
# routing around other labels, party markers and the previewed march.
func place(n,c,pos,foot,obstacles,segments):
	var large=n.camera.zoom>=FULL
	var half=Vector2(66,22) if large else Vector2(58,18)
	var y=foot*n.slope*.97+half.y
	var side=foot*.78+half.x+6.
	var best=INF
	var result
	for shift in [Vector2.ZERO,Vector2(0,32),Vector2(-52,0),Vector2(52,0),Vector2(-side,-y),Vector2(side,-y),Vector2(0,-y-foot*1.48-32)]:
		var margin=half+Vector2(5,5)
		var center=(pos+Vector2(0,y)+shift).clamp(margin,n.size-margin)
		var box=Rect2((center-half).round(),half*2.)
		var score=shift.length()
		for area in obstacles:
			score+=box.grow(3).intersection(area).get_area()
		for seg in segments:
			if _crosses(box.grow(4),seg[0],seg[1]): score+=800.
		if score<best:
			result=box
			best=score
		if score==0.: break
	boxes[c.id]=result
	var closest=pos.clamp(result.position,result.end)
	if closest.distance_to(pos)>foot+6.:
		n.draw_line(pos.move_toward(closest,foot*.55),closest,Color("ead598ac"),1.4,true)
	return result

func draw_plate(n,c,col,box):
	var large=n.camera.zoom>=FULL
	var hot=c.id==hovered
	var center=box.get_center()
	var left=box.position.x
	var body=box.grow_individual(-12.,-7. if large else -5.,0.,-7. if large else -5.)
	Art.plate(n,body.grow(1.5),INK,INK,Color("07102199"),5)
	var code=Realm.realm(n.w,c.owner)
	var base=Realm.BASES[code]
	Art.plate(n,body,base.lightened(.21 if hot else .08),base.darkened(.52),GOLD if hot else col,4,1.8 if hot else 1.55)
	n.draw_line(body.position+Vector2(19,1),Vector2(body.end.x-5,body.position.y+1),Color("f4dba668"))
	if hot: n.draw_line(Vector2(body.position.x+19,body.end.y-1),body.end-Vector2(5,1),Color("ffe199"),1.4,true)
	_banner(n,Vector2(left+(15 if large else 12),center.y+1),.78 if large else .63,TYPES.find(Insignia.specialty(n.w,c.id)))
	Art.emblem(n,CRESTS[code],Vector2(left+(41 if large else 35),center.y),.58 if large else .48,CREAM)
	_text(n,center+Vector2(10 if large else 7,-1),c.name,15 if large else 13,CREAM)
	var level=Vector2(box.end.x-(16 if large else 14),center.y)
	n.draw_set_transform(level,0.,Vector2.ONE*(.91 if large else .78))
	var shape=PackedVector2Array([Vector2(-11,-9),Vector2(-7,-11),Vector2(7,-11),Vector2(11,-9),Vector2(11,6),Vector2(0,12),Vector2(-11,6)])
	n.draw_colored_polygon(shape,Color("392b24"))
	shape.append(shape[0])
	Art.line(n,shape,Color("dab67b"),1.2)
	n.draw_set_transform(Vector2.ZERO)
	_text(n,level-Vector2(0,1),str(c.level),14 if large else 13,GOLD)

func draw_hint(n):
	if hovered<0 or elapsed<DELAY or not boxes.has(hovered) or not allowed(n): return
	var anchor=boxes[hovered]
	var city=n.w.cities[hovered]
	var kind=Insignia.specialty(n.w,city.id)
	var label="%s · %s"%[n.w.cfg.races[city.local],kind]
	if city.owner>=0:
		var relation=["我方","敌方","盟友"][Realm.allegiance(n.w,city.owner)]
		label="%s · %s王国   |   %s"%[relation,n.w.cfg.races[city.owner],label]
	var half=Vector2(ceil(n.app.ui.bold.get_string_size(label,0,-1,14).x*.5)+13.,13.)
	var gap=anchor.size*.5+half+Vector2(6,7)
	var best=INF
	var result
	for shift in [Vector2(0,gap.y),Vector2(gap.x,0),Vector2(-gap.x,0),Vector2(0,-gap.y)]:
		var center=(anchor.get_center()+shift).clamp(half+Vector2(4,4),n.size-half-Vector2(4,4))
		var box=Rect2((center-half).round(),half*2.)
		if box.intersects(anchor): continue
		var score=0.
		for pin in n.pins: score+=box.grow(2.).intersection(pin[0]).get_area()
		if score<best:
			best=score
			result=box
		if score==0.: break
	if result:
		Art.plate(n,result,Color("20364b"),INK,Color("d1ad6c"),4,1.1)
		var dir=(anchor.get_center()-result.get_center()).normalized()
		var tip=result.get_center()+dir*half
		n.draw_colored_polygon(PackedVector2Array([tip+dir*5,tip+dir.orthogonal()*5,tip-dir.orthogonal()*5]),Color("e2c28d"))
		_text(n,result.get_center()-Vector2(0,1),label,14,SILK[TYPES.find(kind)][2])
