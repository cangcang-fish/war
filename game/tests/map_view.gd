extends SceneTree
const View=preload("../view/continent.gd")
const Campaign=preload("../core/campaign.gd")
var choice=-1

func _initialize():
	test.call_deferred()

func clicked(id:int):
	choice=id

func tap(at:Vector2,pressed:bool):
	var e=InputEventMouseButton.new()
	e.position=at
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=pressed
	return e

func test():
	var view=View.new()
	root.add_child(view)
	view.size=Vector2(1440,606)
	view.city_pressed.connect(clicked)
	var w=Campaign.new()
	var checks=0
	for seed_value in range(-1,8):
		if seed_value<0: w.start(0)
		else: assert(w.start_continent("H",seed_value,43,"HOUE"))
		var before=JSON.stringify([w.map_snapshot,w.parties,w.cities,w.campaign_seed])
		var cam={}
		view.bind_world(w,0,cam)
		view.overview()
		await process_frame
		assert(view.links==w.neighbors(0))
		assert(view.snapshot.edges==w.map_snapshot.edges and view.points.size()==w.cities.size())
		assert(view.terrain is Node3D and view.lens.projection==Camera3D.PROJECTION_ORTHOGONAL)
		var places=[]
		for c in w.cities:
			var pos=view.to_screen(view.points[c.id])
			assert(view.city_at(pos)==c.id and view._get_tooltip(pos).contains(c.name))
			var radius=view.city_radius(c.id)
			var hit=Rect2(pos-Vector2(radius,0),Vector2(radius*2,radius*View.SLOPE)).expand(view.spires[c.id])
			assert(Rect2(Vector2.ZERO,view.size).encloses(hit))
			for other in places: assert(not hit.intersects(other))
			places.append(hit)
			choice=-1
			view._gui_input(tap(pos,true))
			view._gui_input(tap(pos,false))
			assert(choice==c.id)
			checks+=1
		for c in w.cities:
			view.center_on(c.id)
			var pos=view.to_screen(view.points[c.id])
			assert(view.city_at(pos)==c.id)
			view.change_zoom(2.5,pos)
			assert(view.city_at(pos)==c.id)
			view.overview()
		view.set_hover(3)
		view.toggle_detail()
		await process_frame
		assert(before==JSON.stringify([w.map_snapshot,w.parties,w.cities,w.campaign_seed]))
		assert(view.terrain.detailed==false)
		if seed_value>=0:
			view.bind_world(w,3,cam)
			assert(22 in view.links)
			view.center_on(22)
			view.bind_world(w,22,cam)
			assert(cam.zoom>1 and view.city_at(view.to_screen(view.points[22]))==22)
		await process_frame
	print("Map controls OK | legacy and four road types | ",checks," selections, tooltip, clipping, zoom, state isolation")
	quit()
