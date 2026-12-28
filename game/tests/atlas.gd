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
	game.atlas.toggle_gallery()
	var count=0
	for id in game.b.db.units:
		game.atlas.select(id)
		if id.ends_with("K"):
			assert(game.ui.panel.find_child("Monarch"+id[0],true,false)!=null)
			game.atlas.toggle_count()
			game.atlas.choose_action(1)
			assert(game.field.models.used[0].player.current_animation=="Attack")
			game.atlas.toggle_count()
			game.atlas.choose_action(0)
		game._process(0.11)
		assert(game.field.models.used.size()==1)
		assert(game.field.models.used[0].code==id)
		count+=1
		if count%9==0: await process_frame
	assert(count==120)
	game.atlas.toggle_count()
	game.atlas.select("U11")
	game.atlas.choose_action(1)
	game._process(.26)
	assert(game.field.models.used.size()==16)
	assert(game.field.models.used[15].player.current_animation=="Attack")
	game.atlas.close()
	assert(game.mode=="battle" and game.b.tick==tick and game.field.models.used.size()==100)
	assert(game.field.camera.transform.is_equal_approx(origin))
	assert(game.field.batches.ground.visible_instance_count==cached)
	assert(game.field.models.idle_count<=144)
	print("Atlas OK ", count, " templates; simulation unchanged; pool and camera restored")
	quit()
