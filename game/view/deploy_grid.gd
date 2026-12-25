extends Control

# The floor markings follow the camera, but stay readable at the far edge.
# Labels and drag feedback are on the higher HUD canvas.
var field
var show_grid = true
var seen = []
var arcs = []
const DURATION = .18

func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)

func track(board,enabled: bool):
	if not enabled and not arcs.is_empty(): stop()
	for event in board.flashes:
		if not enabled or seen.any(func(old): return is_same(old,event)): continue
		flash(event[0])
	seen = board.flashes.duplicate()

func flash(point: Vector2):
	arcs.append({point=point,age=0.0})
	set_process(true)
	queue_redraw()

func stop():
	set_process(false)
	arcs.clear()
	queue_redraw()

func _process(delta):
	# A paused placement still needs to finish its effect. Do not step,
	# remove or otherwise modify the board's flash events.
	for arc in arcs: arc.age += delta
	while not arcs.is_empty() and arcs[0].age > DURATION:
		arcs.pop_front()
	set_process(not arcs.is_empty())
	queue_redraw()

func _shade(top: float,bottom: float,first: Color,last: Color):
	var left = -position.x
	var right = size.x+position.x
	draw_polygon(PackedVector2Array([Vector2(left,top),Vector2(right,top),Vector2(right,bottom),Vector2(left,bottom)]),
		PackedColorArray([first,first,last,last]))

func _draw():
	_shade(72,193,Color("090f2170"),Color("09182200"))
	_shade(556,678,Color("0b142100"),Color("07132938"))
	if show_grid: _draw_grid()
	for arc in arcs: _lightning(arc.point,arc.age/DURATION)

func _draw_grid():
	for slot in 54:
		var points = field.cell_corners(slot)
		var x = slot%8 if slot < 48 else -1
		var wash = Color("00599e10")
		var line = Color("bfeaff62")
		if x < 0:
			wash = Color("0e263f77")
			line = Color("819ca576")
		elif x >= 4:
			wash = Color("160e264d") if x==4 else Color("9c352111")
			line = Color("f0e6b446")
		draw_colored_polygon(points,wash)
		points.append(points[0])
		draw_polyline(points,line,1.08 if x<0 else .88,false)

func _lightning(point: Vector2,t: float):
	var center = field.project_ground(point)
	var fade = 1.0-t*t
	var radius = .4+.07*t
	var border = PackedVector2Array()
	for corner in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1),Vector2(-1,-1)]:
		border.append(field.project_ground(point+corner*radius))
	draw_polyline(border,Color(Color("ffdd79"),fade),2.7,true)
	var bolt = PackedVector2Array([center])
	var height = minf(132,center.y-74)
	for i in range(1,12):
		var x = sin((i+floorf(t*6))*2.37+point.x)*(.7+i*.62)
		bolt.append(center+Vector2(x,-height*i/11.0))
	draw_polyline(bolt,Color(1,.72,.17,.27*fade),9,true)
	draw_polyline(bolt,Color(1,1,.90,fade),2.2,true)
	for i in 10:
		var ray = Vector2.RIGHT.rotated(i*TAU/10.0)
		draw_line(center+ray*27*t,center+ray*(27*t+7),Color(1,.93,.6,fade),1.8,true)
