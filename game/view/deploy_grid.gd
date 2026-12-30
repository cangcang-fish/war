extends Control

# The floor markings follow the camera, but stay readable at the far edge.
# Labels and drag feedback are on the higher HUD canvas.
var field
var show_grid = true
var grid_opacity=1.
var aiming=false
var selected=-1

func focus_cell(active:bool,k:int):
	if active==aiming and selected==k: return
	aiming=active
	selected=k
	queue_redraw()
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
	if field.mustering:
		_shade(0,143,Color("071329aa"),Color("09182200"))
		_shade(558,738,Color("0b142100"),Color("071329a4"))
	elif not field.front:
		_shade(72,193,Color("090f2170"),Color("09182200"))
		_shade(556,678,Color("0b142100"),Color("07132938"))
	elif field.watch_mode==0:
		_shade(0,153,Color("071329bb"),Color("09182200"))
		_shade(727,900,Color("0b142100"),Color("071329d4"))
	if show_grid:
		if field.mustering: _deployment()
		else: _draw_grid()
	for arc in arcs: _lightning(arc.point,arc.age/DURATION)

func _deployment():
	if grid_opacity<=0.: return
	# The three central columns remain uninterrupted road, not targets.
	for side in 2:
		var x=0 if side==0 else field.Arena.ENEMY
		var tint=Color("63d5fc") if side==0 else Color("ff8960")
		var gain=grid_opacity*(.52 if aiming and side else 1.)
		var polygon=PackedVector2Array()
		for p in [Vector2(x,0),Vector2(x+4,0),Vector2(x+4,6),Vector2(x,6)]:
			polygon.append(field.project_ground(p))
		draw_colored_polygon(polygon,Color(tint,gain*(.102 if aiming and not side else .049)))
		polygon.append(polygon[0])
		draw_polyline(polygon,Color(tint,.62*gain),1.35,true)
		var line=Color(tint,gain*(.58 if aiming and not side else .29))
		for i in range(1,4):
			draw_line(field.project_ground(Vector2(x+i,0)),field.project_ground(Vector2(x+i,6)),line,1.,true)
		for row in range(1,6):
			draw_line(field.project_ground(Vector2(x,row)),field.project_ground(Vector2(x+4,row)),line,1.,true)
	if selected>=0 and selected<48 and not aiming:
		var quad=field.cell_corners(selected)
		draw_colored_polygon(quad,Color(1.,.84,.36,.1*grid_opacity))
		quad.append(quad[0])
		draw_polyline(quad,Color(1.,.82,.43,.88*grid_opacity),1.9,true)

func _draw_grid():
	# Clip against the footprint on the floor before projecting. The nearest
	# rows can be behind the tracking camera, where their projection flips.
	var low=0.
	var high=6.
	if field.front:
		var cam=field.camera
		var extent=Vector2(field.stage.size)
		var far_pt=Vector2(extent.x*.5,0)
		var near_pt=Vector2(extent.x*.5,extent.y)
		low=field.FLOOR.intersects_ray(cam.project_ray_origin(far_pt),cam.project_ray_normal(far_pt)).z
		high=field.FLOOR.intersects_ray(cam.project_ray_origin(near_pt),cam.project_ray_normal(near_pt)).z
	var columns=field.Arena.WIDTH if field.wide else 8
	for slot in (columns*6 if field.wide else 54):
		var pos=Vector2(slot%columns,floori(float(slot)/columns)) if field.wide else field._origin(slot)
		if pos.y>=high or pos.y+1<=low: continue
		var a=Vector2(pos.x,maxf(pos.y,low))
		var b=Vector2(pos.x,minf(pos.y+1,high))
		var points=PackedVector2Array([field.project_ground(a),field.project_ground(a+Vector2.RIGHT),
			field.project_ground(b+Vector2.RIGHT),field.project_ground(b)])
		var x=int(pos.x)
		var wash = Color("00599e10")
		var line = Color("bfeaff62")
		if x < 0:
			wash = Color("0e263f77")
			line = Color("819ca576")
		elif x >= 4:
			wash = Color("160e264d") if x<(field.Arena.ENEMY if field.wide else 5) else Color("9c352111")
			line = Color("f0e6b446")
		draw_colored_polygon(points,wash)
		points.append(points[0])
		draw_polyline(points,line,1.08 if x<0 else .88,false)
		if field.front:
			var at=points[0].lerp(points[2],.12)
			var title="备 %d"%(slot-47) if x<0 else char(65+x)+str(1+int(pos.y))
			if at.y<74 or at.y>770: continue
			draw_string_outline(get_theme_default_font(),at,title,0,-1,16,4,Color("061329"))
			draw_string(get_theme_default_font(),at,title,0,-1,16,Color("e5f4ff"))

func _lightning(point: Vector2,t: float):
	if field.front and not field.camera.is_position_in_frustum(field.world(point,.04)): return
	var center = field.project_ground(point)
	var fade = 1.0-t*t
	var radius = .4+.07*t
	var border = PackedVector2Array()
	if not field.front:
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
