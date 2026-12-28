extends Control
# Only used when lifting an existing formation, never when spending a card.
const Art=preload("regalia.gd")
const Face=preload("card_face.gd")
const MOVE=Color("6bfff2")
const SWAP=Color("ffda81")
const BLOCK=Color("ff8d76")
const LIGHT=Color("fff5db")
const DARK=Color("071427")
var source:PackedVector2Array
var target:PackedVector2Array
var cursor:Vector2
var src:Vector2
var dst:Vector2
var mode=""
var name_text=""
var name_size=17
var caption=""
var portrait:Texture2D
var font:Font
var phase=0.
var landing=false
var exchanged=false

func _init():
	mouse_filter=MOUSE_FILTER_IGNORE
	hide()

func _ready():
	set_process(false)

func lift(hud,group,data,origin_quad,at):
	font=hud.bold
	reproject(origin_quad)
	portrait=null if group.kind=="king" else Face.artwork(group.code)
	name_text=data.name+"   %d 人"%group.live
	name_size=17
	while name_size>12 and font.get_string_size(name_text,0,-1,name_size).x>140: name_size-=1
	cursor=at
	phase=0.
	landing=false
	modulate.a=1.
	show()
	set_process(true)

func reproject(origin_quad:PackedVector2Array):
	source=origin_quad
	src=(source[0]+source[1]+source[2]+source[3])*.25

func follow(at:Vector2):
	cursor=at
	queue_redraw()

func aim(to:Vector2,corners:PackedVector2Array,action:String,note:String):
	dst=to
	target=corners
	mode=action
	caption=note
	queue_redraw()

func clear():
	hide()
	set_process(false)
	portrait=null

func land(corners:PackedVector2Array,other:PackedVector2Array):
	landing=true
	exchanged=not other.is_empty()
	target=corners
	source=other
	phase=0.
	show()
	set_process(true)

func _process(delta):
	phase+=delta
	if landing and phase>=.28: clear()
	else: queue_redraw()

func _outline(quad:PackedVector2Array,tint:Color,fill:float,weight:float):
	if quad.size()!=4: return
	draw_colored_polygon(quad,Color(tint,fill))
	# Unit labels sit astride the horizontal seams. Leave their centres clear.
	for i in [1,3]:
		var a=quad[i]
		var b=quad[(i+1)%4]
		draw_line(a,b,Color(DARK,.86),weight+2,true)
		draw_line(a,b,Color(tint,.16),weight+10,true)
		draw_line(a,b,tint,weight,true)
	for i in [0,2]:
		draw_line(quad[i],quad[i+1],Color(tint,.42),weight*.6,true)
	for i in 4:
		var p=quad[i]
		var edge=PackedVector2Array([p+p.direction_to(quad[(i+3)%4])*15,p,p+p.direction_to(quad[(i+1)%4])*15])
		draw_polyline(edge,DARK,6,true)
		draw_polyline(edge,LIGHT,3,true)

func _route(a:Vector2,b:Vector2,tint:Color,paired=false,blocked=false):
	var distance=a.distance_to(b)
	if distance<42: return
	var axis=a.direction_to(b)
	var normal=axis.orthogonal()
	var gap=clampf(distance*.19,14.,34.)
	var start=a+axis*gap
	var end=b-axis*gap
	var bend=normal*minf(49.,distance*(.26 if paired else .15))
	if not paired and bend.y>0: bend=-bend
	var path=PackedVector2Array()
	for j in 25:
		var t=j/24.
		path.append(start.lerp(end,t)+bend*(4*t*(1.-t)))
	var s=clampf(distance/150.,.64,1.)
	if blocked:
		for i in range(0,24,3):
			draw_line(path[i],path[i+2],DARK,4,true)
			draw_line(path[i],path[i+2],tint,2,true)
		return
	for line in [[15.,Color(tint,.11)],[8.,DARK],[5.,tint],[1.7,LIGHT]]:
		draw_polyline(path,line[1],s*line[0],true)
	for i in (2 if distance>160 else 1):
		var t=fmod(phase*1.23+i*.5,1.)
		var j=mini(23,floori(t*24))
		var p=path[j].lerp(path[j+1],t*24-j)
		draw_circle(p,6*s,Color(tint,.38),true,-1,true)
		draw_circle(p,3*s,Color.WHITE,true,-1,true)
	draw_set_transform(end,(end-path[21]).angle(),Vector2.ONE*s*(1.07 if paired else 1.34))
	Art.shape(self,[6,0,-19,-13,-13,0,-19,13],DARK)
	Art.shape(self,[2,0,-15,-9,-10,0,-15,9],tint)
	Art.shape(self,[2,0,-15,-9,-10,0],Color.WHITE)
	draw_set_transform(Vector2.ZERO)

func _ticket(tint):
	# Keep the pointer itself, the selected cell and the arrowhead clear.
	var left=cursor.x>1128 or (cursor.x>=314 and cursor.x<src.x-22)
	var x=cursor.x+78 if not left else cursor.x-300
	var y=cursor.y-68-10*minf(1.,phase/.12)
	# At the reserve edge the only side with room can be across the arrow.
	if (not left and cursor.x<src.x-22) or (left and cursor.x>src.x+22):
		y=cursor.y+63 if cursor.y>src.y and cursor.y<521 else cursor.y-140
		if y<79: y=cursor.y+63
	var pos=Vector2(clampf(x,14,1205),clampf(y,79,592)).round()
	draw_set_transform(pos)
	Art.plate(self,Rect2(0,5,222,72),Color("020813ad"),Color("020813ad"),Color.TRANSPARENT,8)
	Art.plate(self,Rect2(0,0,222,72),Color("1b334a"),Color("081527"),tint,7,2)
	Art.plate(self,Rect2(5,5,62,62),DARK,DARK,Art.GOLD,4,1)
	if portrait:
		var w=portrait.get_width()
		draw_texture_rect_region(portrait,Rect2(7,7,58,58),Rect2(w*.12,w*.15,w*.76,w*.76))
	else:
		Art.emblem(self,"crown",pos+Vector2(36,35),1.13)
		draw_set_transform(pos)
	draw_string(font,Vector2(77,28),name_text,0,140,name_size,LIGHT)
	draw_line(Vector2(77,36),Vector2(210,36),Color("496077"))
	var sz=16
	while sz>12 and font.get_string_size(caption,0,-1,sz).x>140: sz-=1
	draw_string(font,Vector2(77,58),caption,0,141,sz,tint)
	draw_set_transform(Vector2.ZERO)

func _draw():
	if landing:
		modulate.a=1.-phase/.28
		_outline(target,SWAP if exchanged else MOVE,.13,2.)
		if exchanged: _outline(source,SWAP,.12,2.)
		return
	if source.size()!=4: return
	var tint=SWAP if mode=="swap" else (BLOCK if mode=="invalid" else MOVE)
	draw_colored_polygon(source,Color("0a2339a8"))
	_outline(source,Art.GOLD,.035,1.8)
	var lifted=Vector2(src.x,src.y-6*minf(1.,phase/.1))
	for side in [-1,1]:
		var p=lifted+Vector2(side*31,5)
		Art.line(self,[p+Vector2(-6,3),p+Vector2(0,-3),p+Vector2(6,3)],Art.SUN,2.8)
	if mode!="origin" and target.size()==4:
		_outline(target,tint,.15 if mode!="invalid" else .09,2.8)
		_route(src,dst,tint,mode=="swap",mode=="invalid")
		if mode=="swap":
			_route(dst,src,Color("ffecc3"),true)
		elif mode=="invalid":
			draw_circle(dst,20,DARK)
			draw_arc(dst,16,0,TAU,36,BLOCK,3.4,true)
			draw_line(dst-Vector2(11,11),dst+Vector2(11,11),BLOCK,3,true)
		else:
			draw_set_transform(dst,0,Vector2(1,.58))
			draw_arc(Vector2.ZERO,26,0,TAU,40,Color(tint,.83),2.,true)
			draw_set_transform(Vector2.ZERO)
	elif mode=="invalid":
		_route(src,cursor,tint,false,true)
	_ticket(tint)
