extends Control
const Book=preload("../core/spells.gd")
const Face=preload("spell_card.gd")
const FX=preload("spell_fx.gd")
const GOLD=Color("f6d896")
const CYAN=Color("8febe3")
const MUTED=Color("8ea5bb")
const PAPER=Color("f4f4ec")
var app
var ui
var board
var magic
var source=-1
var confirm=-1
var hover=-1
var press=-1
var stamp=-1
var expanded=false
var stowed=false

func build(game):
	app=game
	ui=game.ui
	board=game.b
	magic=board.magic
	mouse_filter=MOUSE_FILTER_IGNORE
	if board.running:
		var fx=ui.place(FX.new(),0,0,1440,900)
		ui.panel.move_child(fx,0)
		fx.bind_game(app)
		# Keep automatic casting and the world effects, retire the slot controls.
		if board.db.combat_v2:
			hide()
			set_process(false)
	queue_redraw()

func active(): return false
func cancel():
	source=-1
	confirm=-1
	press=-1
	expanded=false
	queue_redraw()

func _box(i:int)->Rect2:
	if board.running and not stowed: return Rect2(918+i*88,774,84,115)
	if i<4: return Rect2(18,192+90*i,161,84)
	return Rect2(202+(i-4)*104,230,98,136)

func _hit(pos:Vector2)->int:
	for i in 4:
		if _box(i).has_point(pos): return i
	if Rect2(18,555,161,45).has_point(pos): return 8
	if expanded:
		for i in magic.hands[0].size():
			if _box(i+4).has_point(pos): return i+4
		if Rect2(189,167,440,269).has_point(pos): return 9
	return -1

func _accept(dest):
	if dest>=magic.unlocked[0]: return
	if source<0:
		expanded=true
		if magic.equipped[0][dest]!="": source=dest
	elif source==dest: cancel()
	elif source>=4 and magic.equipped[0][dest]!="" and confirm!=dest:
		confirm=dest
	elif magic.arrange(source,dest,confirm==dest): cancel()

func handle(event):
	if board.running or board.winner>=0: return false
	if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE and expanded:
		cancel()
		return true
	if not event is InputEventMouse: return false
	hover=_hit(event.position-ui.panel.position)
	queue_redraw()
	if event is InputEventMouseMotion: return hover>=0 or press>=0
	if not event is InputEventMouseButton: return false
	if event.button_index==MOUSE_BUTTON_RIGHT and expanded:
		cancel()
		return true
	if event.button_index!=MOUSE_BUTTON_LEFT: return false
	if event.pressed:
		if hover<0:
			if expanded:
				cancel()
				return true
			return false
		press=hover
		if hover==8:
			if expanded: cancel()
			else: expanded=true
		elif hover>=4 and hover<8:
			source=hover
			confirm=-1
		elif hover<4: _accept(hover)
		return true
	if press<0: return hover>=0
	if press!=hover and hover>=0 and hover<4 and source>=0: _accept(hover)
	press=-1
	return true

func _process(_dt):
	if stowed: return
	if board.running and board.tick!=stamp:
		stamp=board.tick
		queue_redraw()
	visible=app.mode=="battle" and not board.dragging and board.winner<0 and not app.field.gallery

func _plate(rect:Rect2,on=false):
	draw_rect(rect,Color("122537f7") if not on else Color("21475bf7"))
	draw_rect(rect,GOLD if on else Color("516982"),false,1.5)

func _text(value,x,y,w,color=PAPER,px=15):
	draw_string(ui.bold,Vector2(x,y),value,HORIZONTAL_ALIGNMENT_CENTER,w,px,color)

func _draw():
	if not magic: return
	if board.running and board.db.combat_v2 and not stowed: return
	if not board.running or stowed:
		_plate(Rect2(15,148,167,459))
		_text("自动魔法",15,177,167,GOLD,20)
		_plate(Rect2(18,555,161,45),expanded or hover==8)
		_text(("收起" if expanded else "装配")+"  ·  手牌 %d"%magic.hands[0].size(),18,584,161,CYAN)
	for i in 4:
		var box=_box(i)
		var x=box.position.x
		var y=box.position.y
		var code=magic.equipped[0][i]
		var live=i<magic.unlocked[0]
		var used=magic.spent[0][i]
		_plate(box,source==i or confirm==i or hover==i)
		var status=Book.TIMES[i]
		if not live: status="%d 级城解锁"%(i+2)
		elif used and code!="": status="本战已用"
		elif board.running and i==3 and code!="":
			var fraction=float(board.tick%(board.tps*8))/(board.tps*8)
			status="%.1f 秒"%(8.*(1.-fraction))
			draw_arc(Vector2(x+42,y+40),33,-PI*.5,TAU*fraction-PI*.5,36,CYAN,2.,true)
		var title=Book.CARDS[code].name if code!="" else ("待装配" if live else "未解锁")
		var tint=GOLD if live and not used else MUTED
		if code!="":
			var r=Rect2(x+23,y+10,38,54) if board.running else Rect2(x+5,y+6,51,72)
			draw_texture_rect(Face.artwork(code),r,false,Color.WHITE if live and not used else Color("8591a0"))
		if board.running and not stowed:
			_text(title,x,y+86,84,PAPER if live else MUTED,13)
			_text(status,x,y+105,84,tint,13)
		else:
			_text(status,x+55,y+32,105,tint,14)
			_text(title,x+55,y+59,105,PAPER if live else MUTED,15)
	if not expanded or board.running: return
	_plate(Rect2(189,167,440,269))
	_text("魔法手牌   ·   战后保留",189,205,440,GOLD,19)
	for i in magic.hands[0].size():
		var rect=_box(i+4)
		var code=magic.hands[0][i]
		draw_texture_rect(Face.artwork(code),rect,false)
		draw_rect(rect,GOLD if i+4 in [source,hover] else MUTED,false,2.)
		_text(Book.CARDS[code].name,rect.position.x,389,98)
	if magic.hands[0].is_empty(): _text("暂无手牌，已装备的魔法仍可换位。",189,300,440,MUTED)
	var message="拖牌或先选牌再点槽位，选中两格可交换。"
	if confirm>=0: message="再次点击确认替换，将永久失去「%s」。"%Book.CARDS[magic.equipped[0][confirm]].name
	elif hover>=4 and hover-4<magic.hands[0].size(): message=Book.AIM_TEXT[magic.hands[0][hover-4]]
	_text(message,189,419,440,CYAN if confirm<0 else Color("ffad8c"))
