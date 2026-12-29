extends Control
# All coordinates in the event log are immutable world-space samples. The
# camera may zoom after a cast. Only ongoing status marks follow living units.
const Plate=preload("regalia.gd")
const Spells=preload("../core/spells.gd")
const INK=Color("0a1021")
const GOLD=Color("ffe8ae")
const WHITE=Color("fff7df")
const BAD=Color("ff594a")
const TINT={
	"M01":Color("ff9c49"), "M02":Color("7ce8ff"), "M03":Color("ffdf72"),
	"M04":Color("99c5ff"), "M05":Color("99ed78"), "M06":Color("ffb143"),
	"M07":Color("ebb7ff"), "M08":Color("ff7250"), "M09":Color("ff677e"),
	"M10":Color("78f5d8")
}
const Elements=preload("element_fx.gd")
const STATUS={"M02":"frost_until","M03":"stun_until","M05":"root_until","M06":"shred_until","M07":"silence_until"}
var elements=Elements.new()
var game
var field
var preview={}
var hand=Vector2.ZERO
var marked={}
var active=false

func _init():
	mouse_filter=MOUSE_FILTER_IGNORE

func bind_game(app):
	game=app
	field=app.field
	add_child(elements)
	elements.setup(field)
	queue_redraw()

func aim(sample:Dictionary,origin:Vector2):
	preview=sample
	hand=origin
	queue_redraw()

func clear_aim():
	preview={}
	queue_redraw()

func _process(_delta):
	if not game or not is_visible_in_tree(): return
	var b=game.b
	var show_battle=game.mode=="battle" and b.running and not field.gallery
	var live=show_battle and (not preview.is_empty() or (b.waves and not b.waves.markers.is_empty()) or
		(field.show_effects and not b.magic.events.is_empty() and b.tick-b.magic.events.back().tick<=100))
	if active or live:
		var extra=game.after if b.winner>=0 else clampf(game.accumulator,0.,b.dt)
		elements.present(b,show_battle and field.show_effects,extra)
		queue_redraw()
	active=live

func _draw():
	if not game or game.mode!="battle" or field.gallery: return
	var b=game.b
	if not b.running: return
	if b.waves and b.winner<0:
		for area in b.waves.markers: _warning(area,b.tick)
	if field.show_effects:
		var extra=game.after if b.winner>=0 else clampf(game.accumulator,0.,b.dt)
		var latest=b.magic.events.size()-1
		marked.clear()
		for i in range(latest,-1,-1):
			var e=b.magic.events[i]
			if b.tick-e.tick>100: break
			if b.winner<0 and STATUS.has(e.code): _status(b,e)
		for i in b.magic.events.size():
			var e=b.magic.events[i]
			var t=((b.tick-e.tick)*b.dt+extra)/Elements.DURATION
			if e.has("slot") and t>=0. and b.tick-e.tick<4:
				var col=Color(TINT[e.code],.65)
				if e.code=="M08": _zone_line(e,col)
				elif e.code in ["M07","M10"]: _outline(b,e,col)
				else: _ring(e.point,maxf(.13,Spells.CARDS[e.code].radius if e.code!="M04" else .16),col,.65,false)
			if t>=0. and t<1.: _impact(e,t,latest-i)
	if not preview.is_empty() and b.winner<0: _target(b,preview)

func _warning(a,tick):
	var c=Color("75dcff") if a.team==0 else Color("ff8961")
	var phase=clampf(float(tick-a.start)/maxi(1,a.due-a.start),0.,1.)
	var p:Vector2=a.base
	var axis:Vector2=a.axis
	var outline=PackedVector2Array()
	if a.shape in ["线","冲"]:
		var side=axis.orthogonal()*a.width*.5
		var end=p+axis*a.length
		for v in [p-side,p+side,end+side,end-side]: outline.append(_screen(v))
	else:
		var sector=a.shape=="扇"
		if sector: outline.append(_screen(p))
		var arc=deg_to_rad(a.width) if sector else TAU
		var r:float=.20 if a.shape=="链" else a.length
		for i in (33 if sector else 32):
			outline.append(_screen(p+axis.rotated(arc*(i/32.-.5))*r))
	draw_colored_polygon(outline,Color(c,.05+.1*phase))
	outline.append(outline[0])
	draw_polyline(outline,Color(c,.55+.42*phase),1.4+phase,true)
	draw_arc(_screen(p),6.,-PI/2.,-PI/2.+TAU*phase,20,c,2.,true)

func _screen(v:Vector2)->Vector2:
	return field.project_ground(v)

func _scale(at:Vector2)->float:
	return clampf(_screen(at+Vector2(.1,0.)).distance_to(_screen(at))/15.,.68,1.75)

func _line(points,c,width):
	draw_polyline(PackedVector2Array(points),c,width,true)

func _stroke(points,c,width=2.):
	_line(points,INK,width+2.7)
	_line(points,c,width)

func _fill(points,c,edge=Color.TRANSPARENT,w=1.):
	var polygon=PackedVector2Array(points)
	draw_colored_polygon(polygon,c)
	if edge.a>0.:
		polygon.append(polygon[0])
		_line(polygon,edge,w)

func _glow(p:Vector2,r:float,c:Color,a:float):
	draw_texture_rect(field.battle_fx.halo,Rect2(p-Vector2.ONE*r,Vector2.ONE*2.*r),false,Color(c,clampf(a,0.,1.)))

func _oval(p:Vector2,r:Vector2,c:Color,width:float,fill=Color.TRANSPARENT,edge=false):
	var pts=PackedVector2Array()
	for k in 24: pts.append(p+Vector2.from_angle(k*TAU/24.)*r)
	if fill.a>0.: draw_colored_polygon(pts,fill)
	pts.append(pts[0])
	if edge: _line(pts,INK,width+2.1)
	_line(pts,c,width)

func _ring(center:Vector2,r:float,c:Color,opacity:float,diamonds:bool):
	var pts=PackedVector2Array()
	for j in 56: pts.append(_screen(center+Vector2.from_angle(j*TAU/56.)*r))
	draw_colored_polygon(pts,Color(c if diamonds else Color("ff650b"),opacity))
	pts.append(pts[0])
	_stroke(pts,c,2.45)
	if diamonds:
		for j in [0,14,28,42]: Plate.gem(self,pts[j],8,GOLD,INK)

func _sight(p:Vector2,c:Color,r=14.):
	for x in [-1,1]:
		for y in [-1,1]:
			var q=p+Vector2(x,y)*r
			_stroke([q-Vector2(x,0)*r*.5,q,q-Vector2(0,y)*r*.5],c,2.5)

func _skull(p:Vector2,r:float,c:Color):
	var shadow=Color(INK,c.a)
	draw_circle(p,r*1.13,shadow,true,-1,true)
	draw_circle(p,r,c,true,-1,true)
	draw_rect(Rect2(p+Vector2(-.56,.6)*r,Vector2(1.12,.69)*r),c)
	for s in [-1,1]:
		draw_rect(Rect2(p+Vector2(s*.41-.23,-.19)*r,Vector2(.46,.48)*r),shadow)
		draw_line(p+Vector2(s*.21,.81)*r,p+Vector2(s*.21,1.32)*r,shadow,maxf(1.,r*.1))

func _zone_line(e,c):
	# Planar, flat-ended strip, not a screen-space stroke with round caps.
	var v=e.tip-e.point
	var n=v.normalized().orthogonal()*Spells.CARDS.M08.radius
	var pts=PackedVector2Array([_screen(e.point-n),_screen(e.point+n),_screen(e.tip+n),_screen(e.tip-n)])
	draw_colored_polygon(pts,Color(c,.31))
	pts.append(pts[0])
	_stroke(pts,c,2.)
	var start=_screen(e.point)
	var stop=_screen(e.tip)
	var along=(stop-start).normalized()
	var count=floori(start.distance_to(stop)/46.)
	for j in count:
		var m=start.lerp(stop,(j+.5)/count)
		var side=along.orthogonal()*7.
		_stroke([m-along*5.+side,m+along*3.,m-along*5.-side],WHITE,1.8)
	Plate.gem(self,start,8,GOLD)
	Plate.gem(self,stop,8,GOLD)

func _outline(b,e,c):
	# The complete visible group is outlined, including non-selected M07
	# archers. Only the locked recipients get the bright foot and arrow.
	var cloud=PackedVector2Array()
	for id in e.group_ids:
		var pos=b.soldiers[id].pos
		for j in 8: cloud.append(_screen(pos+Vector2.from_angle(j*TAU/8.)*.18))
	if cloud.size()<3: return
	var hull=Geometry2D.convex_hull(cloud)
	if hull.size()<4: return
	hull.remove_at(hull.size()-1)
	draw_colored_polygon(hull,Color(c,.16))
	for j in hull.size():
		var a=hull[j]
		var z=hull[(j+1)%hull.size()]
		if a.distance_squared_to(z)>.1:
			draw_dashed_line(a,z,INK,3.5,8.)
			draw_dashed_line(a,z,c,1.75,8.)

func _arrow(p:Vector2,c:Color):
	var dist=hand.distance_to(p)
	if dist<16.: return
	var bend=(hand+p)*.5+hand.direction_to(p).orthogonal()*minf(180.,dist*.57)
	if absf(hand.y-p.y)<absf(hand.x-p.x)*.5:
		bend.y=minf(hand.y,p.y)-minf(85.,dist*.38)
	var tip_dir=(p-bend).normalized()
	var tip=p-tip_dir*7.
	var end=tip-tip_dir*18.
	var path=PackedVector2Array()
	for k in 37:
		var t=k/36.
		path.append(hand.lerp(bend,t).lerp(bend.lerp(end,t),t))
	_line(path,INK,9.5)
	_line(path,c,6.2)
	_line(path,WHITE,1.6)
	var n=tip_dir.orthogonal()*12.
	_fill([tip,tip-tip_dir*27.+n,end,tip-tip_dir*27.-n],GOLD,INK,2.8)

func _tag(message:String,c:Color,mark:Vector2):
	var font=game.ui.bold
	var width=font.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+42.
	var x=hand.x-128.-width*.5
	var y=hand.y-78.
	if mark.distance_to(Vector2(x,y))<width*.7:
		x=hand.x+70.+width*.5
	var p=Vector2(clampf(x,21.+width*.5,1419.-width*.5),clampf(y,112.,719.)).round()
	Plate.plate(self,Rect2(p-Vector2(width*.5,21.),Vector2(width,42)),Color("1b1b34fa"),Color("101323fa"),c,5)
	draw_string(font,p+Vector2(-width*.5,7.),message,HORIZONTAL_ALIGNMENT_CENTER,width,18,WHITE)

func _target(b,e):
	if not e.point.is_finite() or not TINT.has(e.code): return
	var n=e.targets.size()
	var c=TINT[e.code]
	var p=_screen(e.point)
	var line=e.code=="M08"
	if line and e.tip.is_finite(): p=_screen(e.tip)
	if n==0:
		var waiting=line and (not e.tip.is_finite() or e.point.is_equal_approx(e.tip))
		if line and not waiting: _zone_line(e,BAD)
		_arrow(p,BAD)
		_oval(p,Vector2(32,20),BAD,2.4,Color(BAD,.2),true)
		for s in [-1,1]:
			var d=Vector2(12,12*s)
			_stroke([p-d,p+d],BAD,4.)
		_tag("目标无效 · 拖出方向" if waiting else "目标无效",BAD,p)
		return
	var radius=Spells.CARDS[e.code].radius
	if line:
		_zone_line(e,c)
	elif e.code in ["M07","M10"]:
		_outline(b,e,c)
	elif radius>0. and e.code!="M04":
		_ring(e.point,radius,c,.19,true)
		if e.code=="M01": _ring(e.point,Spells.INNER,GOLD,.43,false)
	var strong=0
	var centers=PackedVector2Array()
	for j in n:
		var pos=e.positions[j]
		var hard=(e.code=="M01" and e.damage[j]==140) or (e.code=="M09" and e.damage[j]==200)
		if hard: strong+=1
		var col=(Color("fff48c") if e.code=="M01" else Color("ff5361")) if hard else c
		var anchor=_screen(pos)
		var k=_scale(pos)
		var r=Vector2(12.,5.8)*k
		var head=anchor-Vector2(0,24.)*k
		centers.append(anchor-Vector2(0,11.)*k)
		_glow(anchor-Vector2(0,8.)*k,21.*k,col,.41)
		_oval(anchor,r,col,1.9,Color(col,.35),true)
		if hard: _oval(anchor,r+Vector2(2.8,2.),WHITE,1.4)
		var w=(7.1 if hard else 5.)*k
		_fill([head+Vector2(-w,-w),head+Vector2(w,-w),head],col,INK,1.55)
		if hard and e.code=="M09": _skull(head-Vector2(0,w+6.),5.6*k,WHITE)
	if e.code in ["M03","M04","M07","M10"]: p=centers[0]
	_arrow(p,c)
	if e.code=="M04":
		if n>1: _stroke(centers,c,2.)
		for j in n:
			draw_circle(centers[j],8.7,INK,true,-1,true)
			draw_circle(centers[j],8.7,c,false,1.6,true)
			draw_string(game.ui.bold,centers[j]+Vector2(-10,4.4),str(j+1),HORIZONTAL_ALIGNMENT_CENTER,20,12,WHITE)
	else:
		_sight(p,c if e.code=="M03" else WHITE)
	var message="预计命中 %d 人"%n
	if e.code=="M01": message="内圈 %d 人   /   外圈 %d 人"%[strong,n-strong]
	if e.code=="M09": message+="   /   残血 %d 人"%strong
	_tag(message,c,p)

func _star(p:Vector2,r:float,col:Color,gain:float):
	if r<.6 or gain<.03: return
	_glow(p,r*2.,col,gain*.87)
	var points=PackedVector2Array()
	for j in 8:
		var direction=Vector2.from_angle(j*TAU/8.)
		points.append(p+direction*Vector2(.74,1.)*r*(1. if j%2==0 else .23))
	draw_colored_polygon(points,Color(WHITE,gain))

func _laser(points,c,w,a):
	_line(points,Color(c,.16*a),w*4.2)
	_line(points,Color(c,.43*a),w*2.2)
	_line(points,Color(c,a),w)
	_line(points,Color(WHITE,a),maxf(.8,w*.45))

func _ice(p:Vector2,k:float,angle:float,c:Color,a:float):
	var d=Vector2.UP.rotated(angle)*k
	var n=d.orthogonal()*.36
	var tip=p+d
	var base=p-.69*d
	var mid=p+.06*d
	_fill([tip,mid+n,base,mid-n],Color("388ada",a),Color(c,a),1.)
	_fill([tip,mid+n,mid-n],Color("e8feff",a))
	_fill([tip,base,mid-n],Color(c,a*.74))
	draw_line(tip,base,Color(WHITE,a),1.,true)

func _bramble(p:Vector2,k:float,c:Color,a:float):
	for s in [-1,1]:
		var d=Vector2(s,1)*k
		var path=[p+Vector2(4,2)*d,p+Vector2(13,-9)*d,p+Vector2(9,-25)*d,p+Vector2(2,-13)*d]
		_line(path,Color(INK,a),4.2*k)
		_line(path,Color(c,a),2.1*k)
		_fill([path[1],p+Vector2(22,-20)*d,path[1]+d*Vector2(1.,4.)],Color(c,a))

func _seal(p:Vector2,k:float,c:Color,a:float):
	draw_circle(p,12.*k,Color("462466",a*.89),true,-1,true)
	draw_circle(p,12.*k,Color(c,a),false,1.5*k,true)
	var offset=Vector2(6,6)*k
	draw_line(p-offset,p+offset,Color(WHITE,a),1.5*k,true)
	_fill([p+offset,p+offset*Vector2(.93,.08),p+offset*Vector2(.08,.93)],Color(WHITE,a))
	_laser([p+Vector2(-10,10)*k,p+Vector2(10,-10)*k],c,2.7*k,a)

func _status(b,e):
	var c=TINT[e.code]
	for id in e.targets:
		var s=b.soldiers[id]
		if s.hp<=0 or b.tick>=s.get(STATUS[e.code]): continue
		var key=Vector2i(id,int(e.code.right(2)))
		if marked.has(key): continue
		marked[key]=true
		var p=_screen(s.pos)
		var k=_scale(s.pos)
		match e.code:
			"M02":
				for side in [-1,1]: _ice(p+Vector2(side*6.,-.8)*k,4.4*k,side*.46,c,.92)
			"M03":
				var center=p+Vector2.UP*24.*k
				_oval(center,Vector2(9.,3.)*k,c,1.5)
				_star(center+Vector2.from_angle(b.tick*.51)*Vector2(9.,3.)*k,4.*k,c,.95)
			"M05": _bramble(p,.48*k,c,.9)
			"M06": _laser([p+Vector2(-4,-16)*k,p+Vector2(1,-12)*k,p+Vector2(-2,-10)*k,p+Vector2(3,-6)*k],c,1.5,.92)
			"M07": _seal(p+Vector2(7,-10)*k,.47*k,c,.95)

func _impact(e,t:float,order:int):
	# Retain one cue per locked target, including overflow casts.
	var a=(1.-smoothstep(.47,.92,t))/(1.+order*.56)
	if a<.035: return
	for i in e.positions.size():
		var delay=.15
		match e.code:
			"M01": delay=.24
			"M02": delay=.22+fmod(i*.133,.258)
			"M03": delay=.13
			"M04": delay=.083*i
			"M05": delay=.24+.017*i
			"M06": delay=.21
			"M07": delay=.31
			"M08": delay=.44*e.point.distance_to(e.positions[i])/maxf(.01,e.point.distance_to(e.tip))
			"M09": delay=.39
			"M10": delay=.06+.018*(i%6)
		var gain=a*smoothstep(delay,delay+.075,t)*(1.-smoothstep(delay+.1,delay+.34,t))
		if gain<.02: continue
		var m=_scale(e.positions[i])
		var chest=_screen(e.positions[i])+Vector2.UP*11.*m
		var c=TINT[e.code]
		if e.code=="M09" or e.code=="M07" or e.code=="M05":
			_glow(chest,(15. if e.damage[i]==200 else 9.)*m,c,gain*.55)
		else:
			_star(chest,(12. if e.code=="M01" and e.damage[i]==140 else 5.)*m,c,gain*.82)
