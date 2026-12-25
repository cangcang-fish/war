extends Node2D
# The terrain is retained by the canvas and redrawn only on a new map or a
# change in detail. It has its own random stream and no reference to World.
const SEA=Color("112e40")
const SURF=Color("75b5ad")
const BRINK=Color("213335")
const LOAM=[Color("698366"),Color("a27950"),Color("69637b"),Color("4f7e6c")]
const FOREST=[Color("2d594b"),Color("7d4133"),Color("3c4552"),Color("184b46")]
const STONE=[Color("80949a"),Color("a18266"),Color("746d86"),Color("768b81")]
var points=PackedVector2Array()
var edges=[]
var map_seed=0
var detailed=true
var is_continent=true
var show_compass=true
var rng=RandomNumberGenerator.new()
var landforms=[]
var groves=[]

func configure(snapshot:Dictionary,cities:PackedVector2Array,detail:bool):
	points=cities.duplicate()
	edges=snapshot.edges.duplicate(true)
	map_seed=int(snapshot.map_seed)
	is_continent=snapshot.map_version>0
	detailed=detail
	landforms.clear()
	groves.clear()
	rng.seed=map_seed*1000003+8173
	var sectors=int(snapshot.get("players",4)) if is_continent else 1
	show_compass=is_continent and not (snapshot.map_version==2 and sectors>=3)
	for q in sectors:
		var center=Vector2(250 if q in [0,3] else 750,162.5 if q<2 else 487.5)
		if not is_continent: center=Vector2(500,325)
		var radius=Vector2(235,149) if is_continent else Vector2(481,304)
		if sectors==2:
			center.y=325
			radius.y=305
		elif sectors==3 and q==2:
			center=Vector2(500,496)
			radius=Vector2(477,142)
		var coast=PackedVector2Array()
		var shift=rng.randf_range(-PI,PI)
		for i in 144:
			var t=TAU*i/144.0
			var direction=Vector2.from_angle(t)
			# A softly squared coastline. Receding inner capes frame the compass.
			var factor=pow(pow(absf(direction.x),5.2)+pow(absf(direction.y),5.2),-1.0/5.2)
			var cape=direction*radius*factor
			var water=Vector2(500,325)
			var inward=clampf((130.0-(center+cape).distance_to(water))/100.0,0.0,1.0) if sectors>=3 else 0.0
			var noise=0.022*sin(t*9+shift)+0.013*cos(t*19-shift)+rng.randf_range(-.013,.013)
			coast.append(center+cape*(1+noise-0.22*inward))
		landforms.append([q,center,coast,radius])
		plant(q,center,radius,coast)
	groves.sort_custom(func(a,b): return a[0].y<b[0].y)
	queue_redraw()

func clear_for_ornament(p:Vector2,r:float)->bool:
	for point in points:
		if absf(p.x-point.x)<48+r and absf(p.y-point.y)<33+r: return false
	for pair in edges:
		var near=Geometry2D.get_closest_point_to_segment(p,points[int(pair[0])],points[int(pair[1])])
		if p.distance_squared_to(near)<(r+10)*(r+10): return false
	return true

func plant(q:int,center:Vector2,radius:Vector2,coast:PackedVector2Array):
	var groups=roundi(38.0*radius.x*radius.y/(235.0*149.0))
	for i in groups:
		var origin=center+radius*Vector2(rng.randf_range(-.93,.93),rng.randf_range(-.90,.9))
		var peak=i%6==0
		for n in (4 if peak else 8):
			var p=origin+Vector2(rng.randf_range(-29,29),rng.randf_range(-14,14))
			if not Geometry2D.is_point_in_polygon(p+Vector2(0,5),coast): continue
			var h=rng.randf_range(15,33) if peak else rng.randf_range(8,16)
			if clear_for_ornament(p-Vector2(0,h*.42),h*.5):
				groves.append([p,q,h,peak,rng.randf_range(-.22,.26)])

func shifted(poly:PackedVector2Array,center:Vector2,factor:float,offset=Vector2.ZERO):
	var result=PackedVector2Array()
	for v in poly: result.append(center+(v-center)*factor+offset)
	return result

func band(points_to_draw:PackedVector2Array,shade:Color,width:float):
	var stroke=points_to_draw.duplicate()
	stroke.append(stroke[0])
	draw_polyline(stroke,shade,width,true)

func _draw():
	draw_rect(Rect2(0,0,1000,650),SEA)
	rng.seed=map_seed*524287+11003
	if detailed:
		for i in 1400:
			var p=Vector2(rng.randf_range(0,1000),rng.randf_range(0,650))
			var length=rng.randf_range(3,17)
			draw_line(p,p+Vector2(length,0),Color(SURF,rng.randf_range(.09,.34)),1)
	for item in landforms:
		var coast=item[2]
		band(coast,Color("1e4655"),27)
		band(coast,Color("31616b"),18)
		band(coast,Color("4c8788"),10)
		band(coast,Color("99bb9e"),5)
	for item in landforms:
		var q=item[0]
		var center=item[1]
		var coast=item[2]
		draw_colored_polygon(shifted(coast,center,1,Vector2(0,6)),BRINK)
		draw_colored_polygon(shifted(coast,center,1,Vector2(0,3)),Color("706045"))
		draw_colored_polygon(coast,Color("c8ac74"))
		draw_colored_polygon(shifted(coast,center,.98),LOAM[q].darkened(.18))
		draw_colored_polygon(shifted(coast,center,.94),LOAM[q])
		if detailed:
			for i in range(1,7):
				var ridge=shifted(coast,center,.95-i*.135,Vector2(6*i,-i*2))
				draw_colored_polygon(ridge,Color(LOAM[q].lightened(.31),.13))
				band(ridge,Color("24563a31"),1.25)
			var radius:Vector2=item[3]
			for i in roundi(430.0*radius.x*radius.y/(235.0*149.0)):
				var p=center+Vector2(rng.randf_range(-1,1),rng.randf_range(-1,1))*radius
				if not Geometry2D.is_point_in_polygon(p,coast): continue
				var length=rng.randf_range(1.8,10)
				var stroke=Color(LOAM[q].darkened(.42) if i%2 else Color("ffe6aa"),rng.randf_range(.08,.26))
				draw_line(p,p+Vector2(length,0),stroke,1.5)
				if i%6==0: draw_line(p+Vector2(4,3),p+Vector2(length+10,3),stroke,1)
	if detailed:
		for tree in groves:
			if tree[3]: mountain(tree[0],tree[1],tree[2],tree[4])
			else: pine(tree[0],tree[1],tree[2],tree[4])
	if show_compass: rose(Vector2(500,325))

func mountain(p:Vector2,q:int,h:float,tint:float):
	var left=p-Vector2(h*.89,0)
	var right=p+Vector2(h*.86,0)
	var top=p+Vector2(tint*h,-h)
	var ridge=p-Vector2(h*.12,h*.14)
	var rock=STONE[q].lightened(tint*.4)
	draw_colored_polygon([left,top,right+Vector2(h*.27,h*.16),p+Vector2(-4,h*.11)],Color("23313050"))
	draw_colored_polygon([left,top,right,ridge],rock.darkened(.43))
	draw_colored_polygon([left,top,ridge],rock.lightened(.12))
	draw_colored_polygon([top,ridge,right],rock.darkened(.27))
	draw_colored_polygon([top.lerp(left,.38),top,top.lerp(right,.38),top.lerp(ridge,.28),top.lerp(ridge,.49)],Color("e8dcb8"))
	draw_line(top.lerp(left,.50),left,Color("b7b098"),1.4)

func pine(p:Vector2,q:int,h:float,v:float):
	var green=FOREST[q].lightened(v)
	draw_colored_polygon([p-Vector2(h*.33,1),p+Vector2(h*.64,h*.11),p+Vector2(h*.23,-h*.28)],Color("20332c57"))
	draw_line(p-Vector2(0,h*.48),p,Color("4d4130"),1.8)
	for i in 2:
		var top=p+Vector2(0,-h*(.76+i*.27))
		var base=p-Vector2(0,h*(.12+.29*i))
		var width=Vector2((.35-.07*i)*h,0)
		draw_colored_polygon([base-width,top,base+width],green.darkened(.13))
		draw_colored_polygon([base-width,top,base],green.lightened(.27))

func rose(p:Vector2):
	# A compass on the water has no endpoints and grants no passage.
	draw_circle(p,38,Color("1a3543e2"))
	draw_arc(p,38,0,TAU,64,Color("c6a86d"),1.25,true)
	draw_arc(p,32,0,TAU,64,Color("618485"),1,true)
	for i in 16:
		var d=Vector2.from_angle(i*TAU/16)
		draw_line(p+d*33,p+d*36,Color("c6a86d"),1)
		if i%2: continue
		var point=p+d*(30 if i%4==0 else 17)
		var side=d.orthogonal()*5
		draw_colored_polygon([p,point,p+side],Color("ffdfa2") if i==12 else Color("d3af6a"))
		draw_colored_polygon([p,point,p-side],Color("875333") if i==12 else Color("5e716a"))
	draw_circle(p,4,Color("ffe8ad"))
