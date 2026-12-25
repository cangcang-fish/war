extends Control
# The radar only visualizes active soldiers and the camera's footprint.
const Art=preload("regalia.gd")
const Marks=preload("map_camera_marks.gd")
var enemy=Vector2.INF
const GROUND=Plane(Vector3.UP,0)
const EXTENT=Vector2(8,6)
const SIDES=[Color("80dafa"),Color("ff9679")]
const CORNERS=Color("ffe5a7")
var _dots=[PackedVector2Array(),PackedVector2Array()]
var _footprint=PackedVector2Array()

func _init():
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	size=Vector2(230,149)

func sync(field,sim):
	var inner=Rect2(Vector2(6,6),size-Vector2(12,12))
	var scale_xz=inner.size/EXTENT
	for dots in _dots: dots.clear()
	enemy=Vector2.INF
	for s in sim.alive:
		_dots[s.team].append(inner.position+s.pos*scale_xz)
		if s.team==1 and s.hp>0 and s.group.get("kind")=="king": enemy=s.pos
	_footprint.clear()
	# Account for the actual image offset, viewport scale and any clipping
	# rather than assuming that all four camera rays land on the battlefield.
	var image=field.image.get_global_rect()
	var visible_area=image.intersection(field.get_viewport().get_visible_rect())
	if visible_area.has_area():
		var rect=Rect2((visible_area.position-image.position)/image.size,visible_area.size/image.size)
		var hull=PackedVector2Array()
		var camera=field.camera
		for p in [rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)]:
			var px=p*Vector2(field.stage.size)
			var ground=GROUND.intersects_ray(camera.project_ray_origin(px),camera.project_ray_normal(px))
			if ground!=null: hull.append(Vector2(ground.x,ground.z))
		if hull.size()==4:
			var border=PackedVector2Array([Vector2.ZERO,Vector2(8,0),EXTENT,Vector2(0,6)])
			var pieces=Geometry2D.intersect_polygons(hull,border)
			if not pieces.is_empty():
				for p in pieces[0]: _footprint.append(inner.position+p*scale_xz)
	queue_redraw()

func _draw():
	Art.plate(self,Rect2(Vector2.ONE,size-Vector2.ONE*2),Color("0b172bf7"),Color("0a1324f5"),Color("cea45d"),7,1.6)
	var r=Rect2(Vector2(6,6),size-Vector2(12,12))
	for x in 9:
		var start=r.position+Vector2(r.size.x*x/8.0,0)
		draw_line(start,start+Vector2(0,r.size.y),Color("91b4d82f"),1)
	for z in 7:
		var start=r.position+Vector2(0,r.size.y*z/6.0)
		draw_line(start,start+Vector2(r.size.x,0),Color("91b4d82f"),1)
	if _footprint.size()>=3: draw_colored_polygon(_footprint,Color("ffdb9010"))
	var radius=1.6 if _dots[0].size()+_dots[1].size()>180 else 2.25
	for team in 2:
		for p in _dots[team]: draw_circle(p,radius,SIDES[team],true,-1,true)
	if enemy!=Vector2.INF:
		var p=r.position+enemy*r.size/EXTENT
		draw_circle(p,5.,Color("311424"))
		draw_circle(p,3.,Art.SUN)
		var pin=p-Vector2(10,24)
		pin.x=clampf(pin.x,3,size.x-23)
		if pin.y<3: pin.y=p.y+5
		Marks.royal_pin(self,Rect2(pin,Vector2(20,21)),false)
	if _footprint.size()<3: return
	for i in _footprint.size():
		var p=_footprint[i]
		var before=_footprint[i-1]
		var after=_footprint[(i+1)%_footprint.size()]
		var ends=PackedVector2Array([p.move_toward(before,minf(8,p.distance_to(before)*.4)),p,
			p.move_toward(after,minf(8,p.distance_to(after)*.4))])
		draw_polyline(ends,Color("111424b9"),5,true)
		draw_polyline(ends,CORNERS,3,true)
