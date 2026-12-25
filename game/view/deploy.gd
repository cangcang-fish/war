extends Control

# Screen-space deployment feedback. All lengths are in the HUD's 1440x900
# coordinates. Never infer a slot from a screen-space bounding rectangle.
const CYAN = Color("75faff")
const ORANGE = Color("ffb25b")
const RED = Color("ff9679")
const WHITE = Color("edffff")
const DARK = Color("042139")
const GOLD = Color("ffe8ae")
const STEPS = 84
var start: Vector2
var end: Vector2
var quad: PackedVector2Array
var mode = ""
var p1: Vector2
var p2: Vector2
var unit = .9
var ink: Color
var core: Color

func _init():
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func update_target(tail: Vector2,tip: Vector2,corners: PackedVector2Array,state: String):
	if start == tail and end == tip and quad == corners and mode == state: return
	start = tail
	end = tip
	quad = corners
	mode = state
	ink = ORANGE if mode=="replace" else CYAN
	core = Color("c25b18") if mode=="replace" else Color("019fb8")
	if mode=="invalid": ink = RED
	queue_redraw()

func _draw():
	if quad.size()!=4: return
	var outline = quad.duplicate()
	outline.append(quad[0])
	draw_colored_polygon(quad,Color(ink,.13 if mode=="invalid" else .19))
	for width in [15,10,6]:
		draw_polyline(outline,Color(ink,.07),width,true)
	draw_polyline(outline,ink,2.7,true)
	if mode=="invalid":
		draw_circle(end,20,Color(DARK,.85))
		draw_arc(end,16,0,TAU,40,RED,3.8,true)
		draw_line(end-Vector2(11,11),end+Vector2(11,11),RED,3.8,true)
		return
	for i in 4:
		var corner = quad[i]
		var edge = PackedVector2Array([corner+corner.direction_to(quad[(i+3)%4])*17,
			corner,corner+corner.direction_to(quad[(i+1)%4])*17])
		draw_polyline(edge,DARK,7.2,true)
		draw_polyline(edge,GOLD,3.6,true)
	if mode=="move": return
	_glow(end,43,ink,.41)
	draw_set_transform(end,0,Vector2(1,.69))
	draw_arc(Vector2.ZERO,24.3,0,TAU,56,WHITE,1.35,true)
	draw_arc(Vector2.ZERO,29.7,0,TAU,56,ink,1.3,true)
	draw_set_transform(Vector2.ZERO)
	if start.distance_to(end)>4: _beam()

func _glow(center: Vector2,radius: float,color: Color,power: float):
	for i in range(12,0,-1):
		draw_circle(center,radius*i/12.0,Color(color,power/12.0))

func _point(t: float) -> Vector2:
	return start.bezier_interpolate(p1,p2,end,t)

func _tangent(t: float) -> Vector2:
	return start.bezier_derivative(p1,p2,end,t).normalized()

func _beam():
	# Interpolate the two curves in drawings 11/12. Short throws contract
	# the head, and wide throws lean into the target without dipping into HUD.
	var distance = start.distance_to(end)
	unit = .9*clampf(distance/210.0,.32,1.0)
	var rise = maxf(1,start.y-end.y)
	var span = start.x-end.x
	var bend = minf(384,rise)
	var toward_reserve = clampf((span+11)/202.0,0,1)
	var reach = maxf(0,absf(span)-bend*.56)*signf(span)
	p1 = start+Vector2(-bend*lerpf(.45,.15,toward_reserve)-reach*.32,-rise*lerpf(.437,.472,toward_reserve))
	p2 = end+Vector2(-bend*lerpf(.032,.32,toward_reserve)+reach*.3,rise*lerpf(.46,.59,toward_reserve))
	p1.x = clampf(p1.x,30,1410)
	p2.x = clampf(p2.x,30,1410)
	if rise < 110 and absf(span)>80:
		p1 = start+Vector2(-span*.2,-rise*.70)
		p2 = end+Vector2(span*.23,rise*.12)
	var last = .96
	while last>.04 and _point(last).distance_to(end)<47*unit: last -= .002
	var path = PackedVector2Array()
	var normals = PackedVector2Array()
	for i in STEPS+1:
		var t = last*i/STEPS
		path.append(_point(t))
		normals.append(_tangent(t).orthogonal()*unit)
	for width in [62,50,40,32,27,23]:
		draw_polyline(path,Color(ink,.067),unit*width,true)
	_band(path,normals,6,14,DARK)
	_band(path,normals,4,12,ink)
	_band(path,normals,2,10,core)
	_band(path,normals,1,4,Color(WHITE,.9))
	draw_polyline(path,Color.WHITE,unit*1.6,true)
	_sparks(last,roundi(100*minf(distance/330,1)))
	for t in [.18,.45,.72]:
		if t>=last-.025 or (distance<145 and t!=.45): continue
		draw_set_transform(_point(t),_tangent(t).angle(),Vector2.ONE*unit)
		_shape([-12,-12,6,0,-12,12,-4,12,14,0,-4,-12],WHITE,core.darkened(.35),2)
	draw_set_transform(Vector2.ZERO)
	_glow(end-_tangent(1)*36*unit,48*unit,ink,.53)
	draw_set_transform(end,_tangent(1).angle(),Vector2.ONE*unit)
	# Inset the two borders so a sharp miter cannot extend past the target.
	_shape([0,0,-71,-33,-53,0,-71,33],DARK)
	_shape([-3,0,-67,-29,-51,0,-67,29],WHITE)
	_shape([-10,0,-61,-24,-47,0,-61,24],ink)
	_shape([-10,0,-61,24,-47,0],core)
	_shape([-10,0,-61,-24,-47,-8],WHITE)
	_shape([-10,0,-49,-3,-49,3],Color("fff4d8"))
	draw_set_transform(Vector2.ZERO)
	_glow(start,28,ink,.9)
	draw_set_transform(start,0,Vector2(.9,.9))
	_shape([0,-14,14,0,0,14,-14,0],GOLD,DARK,1.6)
	_shape([0,-10,10,0,0,10,-10,0],core,WHITE,1.6)
	_shape([0,-5,5,0,0,5,-5,0],WHITE,ink,1.5)
	draw_set_transform(Vector2.ZERO)

func _shape(coords: Array,color: Color,border=Color.TRANSPARENT,width=1.0):
	var points = PackedVector2Array()
	for i in range(0,coords.size(),2):
		points.append(Vector2(coords[i],coords[i+1]))
	draw_colored_polygon(points,color)
	if border.a>0:
		points.append(points[0])
		draw_polyline(points,border,width,true)

func _band(path: PackedVector2Array,normals: PackedVector2Array,thin: float,thick: float,color: Color):
	# Draw a ribbon as adjacent quads to avoid triangulating a long concave
	# polygon that can fold back at a very tight bend.
	var first = path[0]+normals[0]*thin
	var second = path[0]-normals[0]*thin
	var colors = PackedColorArray([color,color,color,color])
	var uv = PackedVector2Array()
	for i in range(1,path.size()):
		var normal = normals[i]*lerpf(thin,thick,float(i)/STEPS)
		var a = path[i]+normal
		var b = path[i]-normal
		draw_primitive(PackedVector2Array([first,second,b,a]),colors,uv)
		first = a
		second = b

func _sparks(last: float,count: int):
	var rng = RandomNumberGenerator.new()
	rng.seed = 271
	for i in count:
		var t = rng.randf()*last
		var d = (-1 if i%2==0 else 1)*(10+pow(rng.randf(),2)*21)
		var pos = _point(t)+_tangent(t).orthogonal()*d*unit
		if i%11==0:
			draw_set_transform(pos,0,Vector2.ONE*unit*.35)
			_shape([0,-15,3,-3,12,0,3,3,0,15,-3,3,-12,0,-3,-3],WHITE)
			draw_set_transform(Vector2.ZERO)
		else:
			draw_rect(Rect2(pos,Vector2(1+3*rng.randf(),2)*unit),Color(ink,.2+rng.randf()*.7))
