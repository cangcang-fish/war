extends SceneTree
func _initialize():
	check.call_deferred()

func check():
	var game=preload("../main.gd").new()
	root.add_child(game)
	game.set_process(false)
	assert(game.mode=="menu")
	game.exercise(false)
	assert(game.b.counts==[50,50] and game.battle_hand.nodes.size()==7)
	var first=game.battle_hand.nodes.H11.face
	assert(first and not game.battle_hand.nodes.H11.fallback)
	assert(game.field.camera.projection==Camera3D.PROJECTION_PERSPECTIVE)
	game.observe(19)
	assert(game.field.highlight==game.b.owner(19) and game.hint.text.contains("D3"))
	var group=game.b.slots[19]
	var hp=game.remaining_hp(group)
	assert(hp==group.live*game.b.db.units[group.code].hp and game.hint.text.contains("生命 %d/"%hp))
	var soldier=game.b.alive.filter(func(s): return is_same(s.group,group))[0]
	soldier.hp-=13
	game.refresh_battle()
	assert(game.hint.text.contains("生命 %d/"%(hp-13)) and game.remaining_hp(group)==hp-13)
	soldier.hp+=13
	game.observe(-1)
	assert(game.field.highlight==-1)
	game.set_speed(2)
	game.start_drag("H11")
	game.point(0)
	assert(game.b.rate()==.5)
	var escape=InputEventKey.new()
	escape.pressed=true
	escape.keycode=KEY_ESCAPE
	game._input(escape)
	assert(game.b.hand.H11==3 and game.b.rate()==2 and not game.b.dragging)
	assert(game.battle_hand.nodes.H11.face==first)
	game.toggle_model()
	assert(not game.field.detailed and game.field.models.used.is_empty())
	game.toggle_model()
	assert(game.field.detailed and game.field.models.used.size()==100)
	game.exercise(true)
	assert(game.b.counts==[250,250])
	game.exercise(false,true)
	var b=game.b
	assert(b.swap(19,51))
	game.begin()
	assert(b.counts==[50,50])
	game.toggle_pause()
	game.start_drag("H11")
	game.point(11)
	var e=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.position=game.ui.cell_center(11)+game.ui.panel.position
	game._input(e)
	assert(b.hand.H11==2 and b.paused and b.counts[0]==64)
	game.start_drag("H11")
	game.point(12)
	e.position=game.ui.cell_center(12)+game.ui.panel.position
	game._input(e)
	assert(b.hand.H11==2 and b.paused and not b.dragging)
	for s in b.alive:
		if s.id<100: continue
		for t in b.alive:
			if t!=s: assert(s.pos.distance_to(t.pos)>=0.15599)
	# Stay on one slot while the original troop loses a soldier and is
	# automatically replaced. The first observed ID must stay locked.
	var front=[]
	for i in 24:
		var g=b.make_group("H11")
		if i>0: g.hp.resize(1)
		front.append(g)
	b.setup(front,[b.make_group("O11")],{"H11":3,"H22":1})
	game.begin()
	group=b.slots[19]
	var live=group.live
	game.start_drag("H11")
	game.point(19)
	var target=game.expected
	for s in b.alive:
		if is_same(s.group,group):
			s.pending=s.hp
			break
	b.step()
	game.refresh_battle()
	assert(game.expected==target and game.hint.text.contains("剩余 %d 人"%(live-1)))
	assert(b.drop("H22",48,-1))
	for s in b.alive:
		if is_same(s.group,group): s.pending=s.hp
	b.step()
	game.refresh_battle()
	var newcomer=b.owner(19)
	assert(newcomer!=-1 and newcomer!=target and game.expected==target)
	assert(game.hint.text.contains("目标已变化") and not game.marker.visible)
	e.position=game.ui.cell_center(19)+game.ui.panel.position
	game._input(e)
	assert(b.hand.H11==3 and b.owner(19)==newcomer and not b.dragging)
	game.menu()
	game.open_atlas()
	assert(game.atlas.db.profile==game.default_preset)
	game.atlas.close()
	assert(game.new_preset==game.default_preset)
	game.w.autosave=false
	game.w.start(0)
	game.proceed()
	game.show_ledger()
	assert(game.mode=="ledger")
	game.map_ui()
	game.select(0,1)
	game.recruit("H11")
	game.select(0,2)
	game.recruit("H11")
	game.select(0,0)
	assert(game.w.cities[0].extra.size()==1)
	game.select(1,0)
	game.invade()
	game.cancel_orders()
	assert(game.mode=="map" and game.w.parties[0].ap==2)
	game.select(1,0)
	game.invade()
	game.begin()
	game.fast_forward()
	while game.mode=="resolving": game._process(0.016)
	assert(game.mode=="map" and game.w.parties[0].king==1)
	game.show_report()
	assert(game.mode=="report" and game.w.last_report.groups.size()==4)
	game.map_ui()
	game.end_turn()
	for j in 2000:
		if game.mode=="invite": game.answer(false)
		elif game.mode=="battle": game.fast_forward()
		elif game.mode=="map": break
		else: game._process(0.016)
	assert(game.mode=="map" and game.w.cycle==2)
	var save=game.w.save_name
	game.w.save_name="test_full_round"
	game.w.autosave=true
	game.w.save()
	var cycle=game.w.cycle
	var gold=game.w.parties[0].gold
	game.menu()
	game.resume()
	assert(game.mode=="map" and game.w.cycle==cycle and game.w.parties[0].gold==gold)
	game.show_ledger()
	game.map_ui()
	game.show_report()
	game.map_ui()
	game.w.autosave=false
	game.w.save_name=save
	print("headless UI, illustrated cards, tracking, drag cancellation, report, ledger, save and full round OK")
	quit()
