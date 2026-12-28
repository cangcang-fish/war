extends Control
# 图 42. The cards live in the same HUD coordinate system as the projected floor.
# Item indexes, not the artwork IDs, distinguish repeated copies of a spell.
const Face=preload("spell_card.gd")
const FX=preload("spell_fx.gd")
const Spells=preload("../core/spells.gd")
const PURPLE=Color("deb6ff")
var app
var ui
var board
var fx
var rack
var strip
var popup
var raised
var hint
var stack=[]
var tiles=[]
var slot=-1
var code=""
var anchor=Vector2.INF
var selecting_start=false
var sample_tick=-1
var pointer=Vector2.INF
var viewport_size=Vector2.ZERO

func build(game):
	app=game
	ui=game.ui
	board=game.b
	stack=board.magic.hands[0]
	mouse_filter=MOUSE_FILTER_IGNORE
	fx=ui.place(FX.new(),0,0,1440,900)
	ui.panel.move_child(fx,0)
	fx.bind_game(app)
	_rebuild()

func active():
	return slot>=0

func _layer():
	var layer=ui.place(Control.new(),0,0,1440,900,self)
	layer.mouse_filter=MOUSE_FILTER_IGNORE
	return layer

func _remove(control):
	if is_instance_valid(control):
		control.hide()
		remove_child(control)
		control.queue_free()

func _card(id,x,y,w,parent):
	var card=ui.place(Face.new(),x,y,w,w*1.4,parent)
	card.configure(ui,id)
	card.mouse_filter=MOUSE_FILTER_IGNORE
	return card

func _rebuild():
	_remove(rack)
	rack=_layer()
	tiles.clear()
	if stack.is_empty(): return
	ui.art("tag",916,759,344,146,Color("80659d"),rack)
	ui.text("魔法    %d / 4"%stack.size(),922,760,328,25,15,PURPLE,1,rack)
	for i in Spells.CAPACITY:
		var x=927+i*82
		if i>=stack.size():
			ui.art("tag",x,787,76,106,Color("524464"),rack)
			continue
		var card=_card(stack[i],x,787,76,rack)
		card.mouse_filter=MOUSE_FILTER_STOP
		tiles.append(card)
		card.mouse_entered.connect(_inspect.bind(i))
		card.mouse_exited.connect(_hide_popup)

func _inspect(index):
	if not rack.visible or active() or app.mode!="battle" or board.dragging or board.winner>=0: return
	_hide_popup()
	popup=_layer()
	var spell=Spells.CARDS[stack[index]]
	var panel=ui.art("tag",803,551,457,212,Color(spell.color),popup)
	_card(spell.id,11,8,140,panel)
	ui.text(spell.name,166,13,276,35,21,Color(spell.color),0,panel)
	ui.label(spell.scope,166,48,279,41,14,ui.MUTED,0,panel).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	ui.label(spell.detail,166,89,279,67,16,ui.PALE,0,panel).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var instructions="点牌后在场内拖一条线" if spell.id=="M08" else "拖向地面敌军，松手施放"
	ui.text(instructions,166,164,276,32,15,PURPLE,0,panel)

func _hide_popup():
	_remove(popup)
	popup=null

func _expand():
	strip=_layer()
	ui.art("foot",-ui.panel.position.x,678,1440+2*ui.panel.position.x,222+ui.panel.position.y,ui.GOLD,strip)
	ui.text("兵团",10,741,87,68,23,ui.PALE,1,strip,"title")
	var n=0
	for id in app.battle_hand.nodes:
		if not app.battle_hand.nodes[id].visible: continue
		var troop=ui.card(board.db.units[id],board.hand[id],107+n*142,695,131,strip)
		troop.mouse_filter=MOUSE_FILTER_IGNORE
		n+=1
	if n==0: ui.label("暂无兵牌",128,752,323,55,17,ui.MUTED,1,strip)
	ui.rect(556,700,1,178,Color("52647b"),Color("52647b"),0,strip)
	ui.text("魔法",570,735,91,63,24,PURPLE,1,strip,"title")
	ui.text("%d / 4"%stack.size(),570,796,91,33,17,ui.MUTED,1,strip)
	for i in Spells.CAPACITY:
		var x=678+i*146
		if i>=stack.size(): ui.art("tag",x,695,132,185,Color("524464"),strip)
		elif i!=slot: _card(stack[i],x,695,132,strip)
	raised=_card(code,674+slot*146,638,140,strip)
	raised.halo=app.field.battle_fx.halo
	hint=ui.text("",1264,718,168,89,17,ui.PALE,1,strip)
	ui.label("Esc  取消",1264,812,168,40,15,ui.MUTED,1,strip)
	_instructions()

func _instructions():
	if code=="M08":
		hint.text="拖出方向\n松手施放" if anchor.is_finite() else "选择起点\n拖出方向"
	else: hint.text="松手施放\n使用后消耗"

func pick(index):
	if active() or app.mode!="battle" or not board.running or board.winner>=0 or board.dragging: return
	if index<0 or index>=stack.size(): return
	slot=index
	sample_tick=-1
	code=stack[slot]
	anchor=Vector2.INF
	selecting_start=false
	_hide_popup()
	rack.hide()
	if app.front_hud.actions.visible: app.front_hud._menu()
	# Pull back to the uncropped playable area while keeping the live header.
	# Do not start a troop drag or ask the field to show deployment cells.
	app.field.set_view(board,false,0)
	app.field.set_grid_visible(false)
	app.field.sync(board)
	app.battle_hand.hide()
	_expand()

func _ground(at):
	var field=app.field
	if at.y<72 or at.y>=678: return Vector2.INF
	if Rect2(raised.position,raised.size).has_point(at): return Vector2.INF
	var local=at+field.overlay.position-field.image.position
	if not Rect2(Vector2.ZERO,field.image.size).has_point(local): return Vector2.INF
	var pixel=local*Vector2(field.stage.size)/field.image.size
	var hit=field.FLOOR.intersects_ray(field.camera.project_ray_origin(pixel),field.camera.project_ray_normal(pixel))
	if hit==null: return Vector2.INF
	var point=Vector2(hit.x,hit.z)
	if point.x<0 or point.x>8 or point.y<0 or point.y>6: return Vector2.INF
	return point

func aim_at(at):
	if not active(): return
	# A stationary pointer can still acquire a different target on the next
	# step. Paused frames reuse their projection until the pointer or size changes.
	var canvas=get_viewport().get_visible_rect().size
	if sample_tick==board.tick and at==pointer and viewport_size==canvas: return
	viewport_size=canvas
	sample_tick=board.tick
	pointer=at
	var target=_ground(at)
	if not target.is_finite():
		fx.clear_aim()
		return
	var start=anchor if anchor.is_finite() else target
	var plan=board.magic.preview(board,0,code,start,target)
	fx.aim(plan,raised.position+Vector2(raised.size.x*.5,1))

func cancel():
	if not active(): return
	slot=-1
	anchor=Vector2.INF
	selecting_start=false
	fx.clear_aim()
	_remove(strip)
	strip=null
	raised=null
	app.field.set_view(board,true,app.view_mode)
	app.field.sync(board)
	app.battle_hand.visible=not app.battle_hand.nodes.is_empty()
	app.front_hud.refresh()
	_rebuild()

func handle(event):
	if not active():
		if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and rack.visible and board.winner<0:
			var at=event.position-ui.panel.position
			for i in tiles.size():
				if tiles[i].get_rect().has_point(at):
					pick(i)
					return active()
		return false
	if event is InputEventKey:
		if event.pressed and event.keycode==KEY_ESCAPE: cancel()
		return event.keycode not in [KEY_SPACE,KEY_F]
	if event is InputEventMouseMotion:
		aim_at(event.position-ui.panel.position)
		return true
	if not event is InputEventMouseButton: return false
	if event.canceled or (event.button_index==MOUSE_BUTTON_RIGHT and event.pressed):
		cancel()
		return true
	if event.button_index!=MOUSE_BUTTON_LEFT: return true
	var at=event.position-ui.panel.position
	var target=_ground(at)
	# The line needs two world positions. Either drag the card to its origin
	# and then choose an end point, or click it and drag on the ground.
	if code=="M08" and not anchor.is_finite():
		if target.is_finite():
			anchor=target
			sample_tick=-1
			_instructions()
			aim_at(at)
		elif not event.pressed and not selecting_start and at.y>=678:
			selecting_start=true
		else: cancel()
		return true
	if not event.pressed:
		if target.is_finite():
			var start=anchor if anchor.is_finite() else target
			board.magic.cast(board,0,slot,code,start,target)
		cancel()
	return true

func _process(_delta):
	if app.mode!="battle" or board.winner>=0 or board.dragging:
		if active(): cancel()
		rack.hide()
		_hide_popup()
		return
	if active():
		app.front_hud.refresh()
		aim_at(get_local_mouse_position())
	else:
		rack.visible=app.field.front and not stack.is_empty()
