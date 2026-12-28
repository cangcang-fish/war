extends SceneTree
func _initialize():
	check.call_deferred()

func check():
	var game=preload("../main.gd").new()
	root.add_child(game)
	game.set_process(false)
	assert(game.mode=="menu")
	game.exercise(false)
	game.b.step()
	var tick=game.b.tick
	var cached=game.field.batches.ground.visible_instance_count
	var origin=game.field.camera.transform
	game.open_atlas()
	assert(game.mode=="atlas")
	assert(game.field.models.used.is_empty())
	var count=0
	for id in game.b.db.units:
		game.atlas.select(id)
		if id.ends_with("K"):
			assert(game.ui.panel.find_child("Monarch"+id[0],true,false)!=null)
		assert(game.atlas.current==id and not game.field.image.visible)
		assert(game.field.models.used.is_empty())
		count+=1
		if count%9==0: await process_frame
	assert(count==game.b.db.units.size() and count>=120)
	game.atlas.select("U11")
	game.atlas.toggle_compare()
	assert(game.atlas.compare)
	var key=InputEventKey.new()
	key.pressed=true
	key.keycode=KEY_SPACE
	game.atlas.handle(key)
	game._process(.26)
	assert(game.atlas.compare and game.field.models.used.is_empty())
	key.keycode=KEY_ESCAPE
	game.atlas.handle(key)
	assert(not game.atlas.compare and game.mode=="atlas")
	assert(game.field.camera.transform.is_equal_approx(origin))
	game.atlas.close()
	assert(game.mode=="battle" and game.b.tick==tick and game.field.models.used.size()==100)
	assert(game.field.camera.transform.is_equal_approx(origin))
	assert(game.field.batches.ground.visible_instance_count==cached)
	assert(game.field.models.idle_count<=144)
	print("Atlas OK ", count, " templates; simulation unchanged; pool and camera restored")
	quit()
