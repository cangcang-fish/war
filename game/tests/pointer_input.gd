extends SceneTree

# Exercise Viewport mouse capture, not direct callbacks. The original Button
# must receive its release even when a cancelled deployment keeps the UI alive.
const Main = preload("../main.gd")
const CARD = Vector2(432,808)
const FRONT_CARD = Vector2(609,843)
const PAUSE = Vector2(1068,30)
const END_TURN = Vector2(1280,38)
const CLOSE = Vector2(1200,120)
var game
var held = false
var checks = 0
var errors = 0

func _initialize():
	run.call_deferred()

func check(ok,label):
	checks+=1
	if not ok:
		errors+=1
		push_error(label)
	return ok

func motion(point:Vector2):
	var ev = InputEventMouseMotion.new()
	ev.button_mask=MOUSE_BUTTON_MASK_LEFT if held else 0
	ev.position=(point*.8).round()
	ev.global_position=ev.position
	root.push_input(ev,false)

func mouse(point:Vector2,down:bool):
	motion(point)
	held=down
	var ev = InputEventMouseButton.new()
	ev.pressed=down
	ev.button_index=MOUSE_BUTTON_LEFT
	ev.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	ev.position=(point*.8).round()
	ev.global_position=ev.position
	root.push_input(ev,false)

func click(point):
	mouse(point,true)
	mouse(point,false)

func key(code):
	for down in [true,false]:
		var ev = InputEventKey.new()
		ev.pressed=down
		ev.keycode=code
		root.push_input(ev)

func retry(cancel_at,slot,reason):
	var b = game.b
	var count = b.hand.H11
	var owner = b.owner(game.ui.slot_at(cancel_at))
	mouse(CARD,true)
	var button = root.gui_get_hovered_control()
	check(button is Button and button.is_pressed() and b.dragging and game.card=="H11",reason+" press")
	key(KEY_F1)
	check(game.mode=="battle" and b.dragging,reason+" F1 during drag")
	motion(cancel_at)
	await process_frame
	mouse(cancel_at,false)
	await process_frame
	check(not b.dragging and b.hand.H11==count and b.owner(game.ui.slot_at(cancel_at))==owner,reason+" invalid drop")
	check(not is_instance_valid(button) or (button is Button and not button.is_pressed()),reason+" missing button release")
	mouse(CARD,true)
	check(b.dragging and game.card=="H11",reason+" missed next press")
	var at = game.ui.cell_center(slot)
	motion(at)
	await process_frame
	check(game.hover==slot and b.owner(slot)==-1,reason+" target")
	mouse(at,false)
	await process_frame
	check(not b.dragging and b.hand.H11==count-1 and b.slots.get(slot,{}).get("code")=="H11",reason+" retry")

func delayed_frame():
	var initial=game.b.tick
	game.set_speed(2.)
	key(KEY_SPACE)
	game._process(.25)
	check(game.b.tick==initial+6 and is_equal_approx(game.accumulator,.2),"frame step budget")
	key(KEY_SPACE)
	game._process(.45)
	check(game.b.paused and game.b.tick==initial+6,"pause with pending simulation time")
	mouse(FRONT_CARD,true)
	game._process(.3)
	check(game.b.dragging and game.b.tick==initial+6,"paused drag with pending time")
	key(KEY_SPACE)
	game._process(.04)
	check(game.b.tick==initial+6,"no previous 2x steps during drag")
	game._process(.06)
	check(game.b.tick==initial+7 and game.b.rate()==.5,"drag clock runs at 0.5x")
	mouse(FRONT_CARD,false)
	game._process(.025)
	check(game.b.tick==initial+12 and game.b.rate()==2.,"resume all outstanding time")
	game._process(.015)
	game.toggle_model()
	game._process(.01)
	check(game.b.tick==initial+13,"view changes retain partial ticks")
	game._process(.25)
	await process_frame

func check_grid(visible_now,reason):
	var full=visible_now and not game.field.front
	check(game.grid_labels.visible==full and game.field.grid_lines.visible==full and game.field.overlay.show_grid==visible_now,reason)

func battle():
	click(Vector2(384,694)) # Exercise
	await process_frame
	if not check(game.mode=="battle" and game.b.running,"exercise button"): return
	mouse(PAUSE,true)
	key(KEY_F1)
	await process_frame
	check(game.mode=="battle" and not game.b.paused,"held pause opened guide")
	mouse(PAUSE,false)
	check(game.mode=="battle" and game.b.paused,"pause must toggle once")
	var tick = game.b.tick
	key(KEY_F1)
	click(PAUSE)
	game._process(.2)
	check(game.mode=="guide" and game.b.paused and game.b.tick==tick,"pause through guide")
	key(KEY_ESCAPE)
	check(game.mode=="battle" and game.b.paused,"paused return")
	check_grid(false,"paused combat has no deployment marks")
	var lens=game.field.camera.transform
	motion(FRONT_CARD)
	game._process(0.0)
	check_grid(true,"card hover shows the grid without advancing the clock")
	check(game.field.front and game.field.camera.transform==lens and not game.battle_hand.nodes.H11.folded,"hover preserves the lens")
	motion(Vector2(664,844))
	game._process(0.0)
	check_grid(false,"the gap between cards is not a card")
	mouse(FRONT_CARD,true)
	check(not game.field.front and not game.front_hud.visible,"cards switch to full deployment")
	motion(game.ui.cell_center(12))
	game._process(0.0)
	check_grid(true,"drag keeps all deployment layers visible")
	mouse(game.ui.cell_center(12),false)
	game._process(0.0)
	check_grid(false,"invalid release hides all deployment layers")
	check(game.field.front and game.field.camera.transform==lens and game.front_hud.visible,"cancel restores the paused front")
	await delayed_frame()
	click(Vector2(343,28)) # Battle options
	click(Vector2(74,366)) # Formation
	await process_frame
	if not check(not game.b.running and game.b.hand.get("H11")==3,"training formation"): return
	check_grid(true,"formation keeps its grid")
	for slot in 54:
		var center=game.field.cell_center(slot)
		check(game.ui.slot_at(center)==slot,"projected center %d"%slot)
		for corner in game.field.cell_corners(slot):
			check(game.ui.slot_at(corner.lerp(center,.06))==slot,"corner inside %d"%slot)
			check(game.ui.slot_at(corner.lerp(center,-.06))!=slot,"corner outside %d"%slot)
	check(game.ui.slot_at(Vector2(720,680))==-1,"hand blocks picks")
	check(game.ui.slot_at(Vector2(720,42))==-1,"header blocks picks")
	check(game.accumulator==0.,"a new battle does not inherit the previous clock")
	mouse(CARD,true)
	key(KEY_ESCAPE)
	mouse(game.ui.cell_center(0),false)
	await process_frame
	check(not game.b.dragging and game.b.hand.H11==3 and game.b.owner(0)==-1,"Esc cancellation")
	mouse(CARD,true)
	motion(game.ui.cell_center(0))
	check(game.b.dragging and game.left_held,"held card before focus change")
	root.focus_exited.emit()
	await process_frame
	check(not game.b.dragging and not game.left_held,"focus change resets pointer")
	key(KEY_F1)
	check(game.mode=="guide","missed outside release cannot block guide")
	key(KEY_ESCAPE)
	mouse(game.ui.cell_center(0),false)
	await process_frame
	check(game.b.hand.H11==3 and game.b.owner(0)==-1,"late release cannot deploy")
	await retry(CARD,0,"card tray")
	await retry(game.ui.cell_center(12),1,"transition E2")
	await retry(game.ui.cell_center(19),2,"occupied D3")

func campaign():
	var w = game.w
	var snapshot = w.Regions.generate(w.db,20261225,"HOUE",2)
	if not check(w.start(0,114,"HOUE",snapshot),"map fixture"): return
	game.proceed()
	await process_frame
	var before = JSON.stringify([w.turn,w.cycle,w.parties,w.cities,w.sites])
	click(Vector2(1120,822))
	check(game.mode=="guide","map guide button")
	click(CLOSE)
	check(game.mode=="map" and game.guide==null,"return to map")
	key(KEY_F1)
	click(END_TURN)
	game._process(.2)
	check(game.mode=="guide" and before==JSON.stringify([w.turn,w.cycle,w.parties,w.cities,w.sites]),"end turn through guide")
	key(KEY_F1)
	check(game.mode=="map" and game.guide==null,"F1 return")
	mouse(END_TURN,true)
	key(KEY_F1)
	await process_frame
	check(game.mode=="map" and w.turn==0 and game.guide==null,"held end turn opened guide")
	mouse(END_TURN,false)
	check(game.mode=="ai" and w.turn==1 and w.cycle==1 and w.parties[1].gold==530,"one end turn")
	var with_hotkey = JSON.stringify([w.turn,w.cycle,w.parties,w.cities,w.sites])
	if not check(w.start(0,114,"HOUE",snapshot),"end turn control fixture"): return
	game.proceed()
	await process_frame
	click(END_TURN)
	check(game.mode=="ai" and with_hotkey==JSON.stringify([w.turn,w.cycle,w.parties,w.cities,w.sites]),"plain end turn control")

func run():
	root.size=Vector2i(1152,720)
	await process_frame
	game=Main.new()
	game.w.save_name="pointer_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	root.add_child(game)
	game.set_process(false)
	game.w.autosave=false
	await process_frame
	check(root.get_visible_rect().size==Vector2(1440,900) and root.size==Vector2i(1152,720),"startup scaling")
	click(Vector2(1185,109))
	check(game.mode=="guide","menu guide")
	key(KEY_ESCAPE)
	check(game.mode=="menu","menu return")
	await battle()
	if not errors: await campaign()
	check(not game.has_campaign(),"unexpected save")
	print("pointer input ",root.size," checks=",checks," errors=",errors)
	quit(int(errors>0))
