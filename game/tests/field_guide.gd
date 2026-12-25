extends SceneTree

var game
var pages=0
var boxes=0

func _initialize():
	go.call_deferred()

func key(k):
	var ev=InputEventKey.new()
	ev.pressed=true
	ev.keycode=k
	game._input(ev)

func geometry():
	var node=game.guide
	assert(node.get_parent()==game.ui.panel and node.get_index()==game.ui.panel.get_child_count()-1)
	assert(node.mouse_filter==Control.MOUSE_FILTER_STOP and not node.mouse_force_pass_scroll_events)
	var rect=Rect2(Vector2.ZERO,Vector2(1440,900))
	for item in node.get_children():
		assert(rect.encloses(item.get_rect()))
		if item is Label and item.name.begins_with("Description"):
			assert(item.get_visible_line_count()>=item.get_line_count(),"clip %d of %d line ht %d size %s %s"%[item.get_visible_line_count(),item.get_line_count(),item.get_line_height(),item.size,item.text])
			assert(item.get_line_count()<=3)
		if item is Button:
			assert(item.pressed.get_connections().size()==1 and not item.disabled)
		boxes+=1
	pages+=1
	return true

func cycle(start):
	assert(game.mode=="guide" and game.guide.chapter==start and not game.guide.stepped)
	for i in 4:
		assert(game.guide.chapter==(start+i)%4)
		await process_frame
		assert(geometry())
		game.guide.get_node("TryStep").pressed.emit()
		await process_frame
		assert(game.guide.stepped and geometry())
		key(KEY_ENTER)
		assert(not game.guide.stepped)
		key(KEY_RIGHT)
	assert(game.guide.chapter==start)
	key(KEY_LEFT)
	assert(game.guide.chapter==posmod(start-1,4))
	game.guide.get_node("Page0").pressed.emit()
	assert(game.guide.chapter==0)
	key(KEY_ESCAPE)
	return game.guide==null

func go():
	# Godot defaults to a 64×64 dummy window in headless mode. Recreate
	# the real starting window before measuring scaled text and controls.
	root.size=Vector2i(1152,720)
	await process_frame
	game=preload("../main.gd").new()
	root.add_child(game)
	game.set_process(false)
	var panel=game.ui.panel
	var menu_count=panel.get_child_count()
	panel.get_node("OpenGuide").pressed.emit()
	assert(await cycle(0))
	assert(game.mode=="menu" and panel.get_child_count()==menu_count)
	game.exercise(false)
	game.b.step()
	var before=[game.b.tick,game.b.speed,game.b.paused,game.b.hand.duplicate(true),game.b.counts.duplicate(),game.field.models.created]
	key(KEY_F1)
	for _n in 100: game._process(.08)
	key(KEY_SPACE)
	assert(await cycle(1))
	assert(game.mode=="battle")
	assert(before==[game.b.tick,game.b.speed,game.b.paused,game.b.hand,game.b.counts,game.field.models.created])
	game.toggle_pause()
	game.show_guide()
	key(KEY_F1)
	assert(game.mode=="battle" and game.b.paused)
	game.b.dragging=true
	game.show_guide()
	assert(game.mode=="battle")
	game.b.dragging=false
	game.w.save_name="manual_"+str(OS.get_process_id())
	game.w.autosave=true
	assert(game.w.start_regions("H",4,20261225,113))
	game.w.player=game.w.turn
	assert(game.w.save())
	game.proceed()
	var path="user://"+game.w.save_name+".json"
	var digest=FileAccess.get_sha256(path)
	var state=[game.selected,game.w.cycle,game.map_view,game.w.turn,game.w.parties.duplicate(true)]
	game.show_guide()
	for i in 3: game.guide.get_node("ContinueGuide").pressed.emit()
	assert(game.guide.chapter==3)
	game.guide.get_node("ContinueGuide").pressed.emit()
	assert(game.mode=="map" and game.guide==null)
	assert([game.selected,game.w.cycle,game.map_view,game.w.turn,game.w.parties]==state)
	assert(FileAccess.get_sha256(path)==digest)
	print("PASS field guide | ",pages," pages | ",boxes," controls | battle clock, manual pause, map, saves unchanged")
	quit()
