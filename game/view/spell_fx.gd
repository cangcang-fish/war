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
const EFFECT_TIME=.64
const STATUS={"M02":"frost_until","M03":"stun_until","M05":"root_until","M06":"shred_until","M07":"silence_until"}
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
	var live=show_battle and (not preview.is_empty() or
		(field.show_effects and not b.magic.events.is_empty() and b.tick-b.magic.events.back().tick<=100))
	if active or live: queue_redraw()
	active=live

func _draw():
	if not game or game.mode!="battle" or field.gallery: return
	var b=game.b
	if not b.running: return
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
			var t=((b.tick-e.tick)*b.dt+extra)/EFFECT_TIME
			if t>=0. and t<1.: _impact(e,t,latest-i)
	if not preview.is_empty() and b.winner<0: _target(b,preview)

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

func _bolt(from:Vector2,to:Vector2,c:Color,w:float,t:float,a:float,seed_id:int):
	var delta=to-from
	var normal=delta.normalized().orthogonal()
	var path=PackedVector2Array([from])
	var sway=minf(delta.length()*.2,14.)
	var count=clampi(ceili(delta.length()/11.),5,18)
	for j in range(1,count):
		var f=float(j)/count
		var phase=seed_id+7.73*j+floorf(t*16.)*2.4
		var offset=(sin(phase)*.64+(.37 if j%2 else -.37))*sway
		path.append(from+delta*f+normal*offset)
	path.append(to)
	_laser(path,c,w,a)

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

func _meteor(point:Vector2,k:float,c:Color,a:float,t:float,detail:bool):
	var at=_screen(point)
	var air=maxf(0.,1.-t*3.75)
	var p=at+Vector2(104,-172)*k*air
	var d=Vector2(.51,-.86)
	var n=d.orthogonal()
	var r=24.*k*(1.-smoothstep(.26,.57,t))
	if r>.4:
		_glow(p,3.35*r,c,a)
		var tail=d*r*(1.+4.*clampf(air*3.,0.,1.))
		_fill([p-n*r,p+tail,p+n*r],Color(c,.75*a))
		_fill([p-n*r*.74,p+tail*.82,p+n*r*.72],Color("ffe16a",a))
		_fill([p-n*r*.41,p+tail*.6,p+n*r*.39],Color("fff6bf",a))
		draw_circle(p,r,Color("611923",a),true,-1,true)
		draw_circle(p,r,Color("ffe886",a),false,minf(r,maxf(1.,r*.12)),true)
		_laser([p+Vector2(-.7,-.53)*r,p-r*Vector2(.19,.08),p+r*Vector2(.48,-.21),p+r*Vector2(.64,.55)],c,2.,a)
		_star(p+Vector2(-.25,.04)*r,r*.86,c,a)
	var f=clampf((t-.18)/.82,0.,1.)
	if f<=0.: return
	var wave=PackedVector2Array()
	for j in 41: wave.append(_screen(point+Vector2.from_angle(j*TAU/40.)*lerpf(.08,.91,sqrt(f))))
	_laser(wave,c,4.*k*(1.-f)+1.,a*(1.-f))
	_glow(at,84.*k,Color("ff6c10"),(1.-f)*a)
	if detail:
		for j in 19:
			var v=Vector2.from_angle(2.4*j)
			var h=4.*f*(1.-f)
			var pos=_screen(point+v*f*(.42+.12*(j%5)))+Vector2.UP*k*h*(19.+j%6*6.)
			var axis=Vector2.from_angle(j+f*11.)*k*(1.1+2.6*h)
			var side=axis.orthogonal()
			_fill([pos-axis,pos+side,pos+axis*1.3,pos-.65*side],Color("852a1e" if j%3 else "ffca5a",a),Color(c,a),1.)

func _fissure(e,c,k,t,a):
	var start=_screen(e.point)
	var stop=_screen(e.tip)
	var travel=start.distance_to(stop)
	if travel<1.: return
	var n=start.direction_to(stop).orthogonal()
	var count=clampi(ceili(travel/12.),3,60)
	var front=clampf(t*3.6+.05,0.,1.)
	var path=PackedVector2Array()
	for j in count+1:
		var f=float(j)/count
		if f>front: break
		var p=start.lerp(stop,f)+n*sin(j*2.5)*4.*k
		path.append(p)
		var size=sin(PI*clampf((t-f*.22)*1.3+.05,0.,1.))
		if size<.02: continue
		var h=size*k*(17.+22.*absf(sin(j*3.49+t*6.)))
		var top=p+Vector2(4.,-h)
		draw_polygon(PackedVector2Array([p+Vector2(-9,4)*k,top,p+Vector2(7,3)*k]),
			PackedColorArray([Color("ffeca6",a),Color("ff7500",a*.22),Color("ff9b24",a*.78)]))
		_glow(p,16.*k,c,a*.72)
	if path.size()>1:
		_line(path,Color("5b101a",a),11.*k)
		_laser(path,c,4.*k,a)

func _scales(p:Vector2,k:float,c:Color,a:float,t:float):
	_glow(p,72.*k,c,.48*a)
	var brass=Color("ffda8b",a)
	var bar=Vector2(36,5.*sin(t*TAU))*k
	var foot=p+Vector2(0,33)*k
	_line([foot,p-Vector2(0,8)*k],Color(INK,a),5.*k)
	_line([foot,p-Vector2(0,8)*k],brass,2.4*k)
	_fill([foot,foot+Vector2(-15,7)*k,foot+Vector2(15,7)*k],brass,Color(INK,a))
	for s in [-1,1]:
		var hinge=p+bar*s
		var arm=[p,p.lerp(hinge,.65)+Vector2(0,-5)*k,hinge,hinge+Vector2(s*5,-5)*k]
		_line(arm,Color(INK,a),5.*k)
		_line(arm,brass,2.6*k)
		var pan=hinge+Vector2(0,25)*k
		var h=Vector2(12,0)*k
		_line([pan-h,hinge,pan+h],Color(c,a),1.6*k)
		_fill([pan-h,pan+h,pan+Vector2(6,6)*k,pan+Vector2(-6,6)*k],brass,Color(INK,a))
		_skull(pan-Vector2(0,6)*k,4.1*k,Color(c,a))
	_star(p,12.*k,c,a)

func _moon(p:Vector2,k:float,c:Color,a:float):
	_glow(p,75.*k,c,a*.65)
	draw_circle(p,32.*k,Color(c,a),true,-1,true)
	var center=p+Vector2(7,-7)*k
	draw_circle(center,28.*k,Color("40102c",a),true,-1,true)
	_skull(center,9.2*k,Color("ffc1a7",a))

func _impact(e,t:float,order:int):
	if e.targets.is_empty(): return
	var c=TINT[e.code]
	var detail=order<2
	var a=(1.-smoothstep(.43,1.,t))/(1.+order*.56)
	if a<.04: return
	var k=_scale(e.point)
	var center=_screen(e.point)
	var emblem=center+Vector2.UP*(60.+20.*t)*k
	emblem.y=maxf(119.,emblem.y)
	match e.code:
		"M01": _meteor(e.point,k,c,a,t,detail)
		"M08": _fissure(e,c,k,t,a)
		"M09": _moon(emblem,k,c,a)
		"M10": _scales(emblem,k,c,a,t)
	var previous=Vector2.ZERO
	for i in e.positions.size():
		var base=_screen(e.positions[i])
		var m=_scale(e.positions[i])
		var chest=base-Vector2(0,11)*m
		var heavy=(e.code=="M01" and e.damage[i]==140) or (e.code=="M09" and e.damage[i]==200)
		var gain=a
		match e.code:
			"M01": gain*=smoothstep(.08,.24,t)
			"M02":
				var f=clampf(t*2.6-fmod(i*.17,.53),0.,1.)
				var shard=base+Vector2(22,-92)*m*(1.-f)
				if f<1.:
					_laser([shard+Vector2(8,-31)*m,shard],c,1.4,gain)
					_ice(shard,13.*m,.27,c,gain)
				if f>.62:
					for s in [-1,1]: _ice(base+Vector2(s*8.,-5)*m,8.*m,s*.37,c,gain)
				gain*=smoothstep(.55,.88,f)
			"M03":
				var peak=Vector2(chest.x+29.*m,maxf(54.,chest.y-184.*m))
				var split=peak.lerp(chest,.56)
				_bolt(peak,split,c,3.2*m,t,a,1)
				_bolt(split,chest,c,3.*m,t,a,2)
				_bolt(split+Vector2(-44,-24)*m,chest,c,1.7*m,t,a*.84,3)
				_oval(chest+Vector2(0,-25)*m,Vector2(13.,4.)*m,Color(GOLD,a),2.)
				_glow(chest,48.*m,c,.85*a)
			"M04":
				if i>0 and t>=i*.053: _bolt(previous,chest,c,2.7*m,t,a,i)
				previous=chest
				gain*=smoothstep(i*.053,i*.053+.08,t)
			"M05": _bramble(base,m*(.42+.68*smoothstep(0.,.31,t)),c,gain)
			"M06":
				_glow(chest,26.*m,Color("ff600d"),gain)
				_laser([chest+Vector2(-6,-9)*m,chest+Vector2(2,-4)*m,chest+Vector2(-1,-1)*m,chest+Vector2(4,7)*m],c,2.,gain)
				if detail:
					for j in 4:
						var v=Vector2.from_angle(1.57*j+i*.34+t*.88)*m
						var q=chest+v*(5+18*t)
						_fill([q,q+v*7.,q+v.orthogonal()*5.],Color("667185",gain),Color(GOLD,gain),1.)
			"M07": _seal(chest,m,c,gain)
			"M08": gain*=smoothstep(0.,.15,t)
			"M09":
				var x=Vector2(1.-t*.26,1.)*m
				_fill([chest+Vector2(-15,6)*x,chest+Vector2(2,-1)*x,chest+Vector2(16,-19)*x,
					chest+Vector2(8,0)*x,chest+Vector2(-12,11)*x],Color(GOLD if heavy else c,gain))
				if heavy: _laser([chest,chest.lerp(emblem,.45)+Vector2(9.,-8.),emblem],c,1.2,gain*.69)
			"M10":
				var bend=chest.lerp(emblem,.45)+Vector2(18.*sin(i),-16.)
				var soul=chest.lerp(bend,t).lerp(bend.lerp(emblem,t),t)
				_line([chest,soul,emblem],Color(c,gain*.5),1.4)
				_star(soul,6.*m,c,gain)
		if gain<.04: continue
		if e.code!="M07":
			_star(chest,(31. if e.code=="M03" else (17. if heavy else 9.))*m,c,gain)
		if detail:
			for j in 4:
				var angle=i*2.7+e.serial+j*2.4
				var pos=chest+Vector2.from_angle(angle)*(7.+t*16.)*m+Vector2.UP*(25.*t-8.*t*t)
				draw_rect(Rect2(pos,Vector2(2.,3.)*m),Color(WHITE if j%2 else c,gain))
