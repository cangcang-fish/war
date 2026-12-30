extends Control

# 图 51. The troop strip still uses the board's normal deployment path.
# This view owns promotion and spell drags only, never a combat clock.
const HUD=preload("hud.gd")
const Face=preload("spell_card.gd")
const Trade=preload("../core/map/hex_trade.gd")
const Book=Trade.Spells
const GOLD=Color("ffda83")
const LIGHT=Color("9be9ff")
const RED=Color("ff947d")
const DARK=Color("0a1829f5")
const EDGE=Color("49647d")
const ROW=Rect2(12,143,152,460)
var app
var ui
var b
var magic
var stock
var cards=[]
var held={}
var dest=-1
var expected=-1
var pointer=Vector2.ZERO
var confirm=-1
var toast=""
var until=0
var first=0
var spell_nodes=[]
var back
var next
var last_slot=-2
var last_drag=false
var leaving=0.

func build(game):
	app=game
	b=app.b
	ui=app.ui
	magic=b.magic
	stock=app.w.parties[app.w.player].promotions
	mouse_filter=MOUSE_FILTER_IGNORE
	var available=Trade.PRICES.keys().filter(func(code): return stock.get(code,0)>0)
	for i in available.size():
		var code=available[i]
		var rect=Rect2(526+(4-available.size())*57+i*114,721,102,143)
		var tex=load("res://view/promotions/%s.png"%code)
		cards.append({box=rect,code=code,source=-1,tex=tex})
	for i in magic.hands[0].size():
		var spell=Face.new()
		spell.configure(ui,magic.hands[0][i])
		spell.mouse_filter=MOUSE_FILTER_IGNORE
		ui.place(spell,0,721,102,143,self)
		spell_nodes.append(spell)
	if spell_nodes.size()>2:
		back=ui.action("‹",968,772,23,42,_page.bind(-1),"plain","",18,self)
		next=ui.action("›",1223,772,23,42,_page.bind(1),"plain","",18,self)
	_page(0)

func _page(by):
	first=clampi(first+by,0,maxi(0,spell_nodes.size()-2))
	for i in spell_nodes.size():
		var node=spell_nodes[i]
		node.visible=i>=first and i<first+2
		node.position.x=996+(i-first)*114+(57 if spell_nodes.size()==1 else 0)
	if back:
		back.disabled=first==0
		next.disabled=first+2>=spell_nodes.size()
	queue_redraw()

func selecting():
	return not held.is_empty()

func active():
	# Reserved for live combat targeting, which advances the combat clock.
	return false

func cancel():
	for node in spell_nodes: node.modulate=Color.WHITE
	held={}
	dest=-1
	expected=-1
	confirm=-1
	queue_redraw()

func _slot(i):
	return Rect2(16,188+i*91,144,86)

func _hit(pos):
	for i in 4:
		if _slot(i).has_point(pos): return i
	return -1

func _take(pos):
	for c in cards:
		if c.box.has_point(pos): return c
	for i in spell_nodes.size():
		var node=spell_nodes[i]
		if node.visible and node.get_rect().has_point(pos):
			node.modulate.a=.38
			return {box=node.get_rect(),code=magic.hands[0][i],source=i+4}
	var i=_hit(pos)
	if i>=0 and i<magic.unlocked[0] and magic.equipped[0][i]!="":
		return {box=_slot(i),code=magic.equipped[0][i],source=i}
	return {}

func _can(k):
	return b.legal(k) and b.slots.has(k) and b.slots[k].team==0 and Trade.eligible(app.w,b.slots[k],held.code)

func _aim(pos):
	pointer=pos
	var k=ui.slot_at(pos) if held.source<0 else _hit(pos)
	if held.source<0 and ROW.has_point(pos): k=-1
	if k!=dest:
		dest=k
		expected=b.owner(k)
	queue_redraw()

func _notify(message):
	toast=message
	until=Time.get_ticks_msec()+1600
	queue_redraw()

func _finish():
	var ok=false
	var note=""
	var cell=-1
	if held.source<0:
		if dest>=0 and _can(dest):
			ok=Trade.deploy_promotion(app.w,held.code,dest,expected)
			if ok:
				cell=dest
				note=app.slot_name(cell)+"  ·  已晋升为"+b.db.units[b.slots[cell].code].name
	elif dest>=0 and dest<magic.unlocked[0] and dest!=held.source:
		if held.source>=4 and magic.equipped[0][dest]!="" and confirm!=dest:
			confirm=dest
			queue_redraw()
			return
		ok=magic.arrange(held.source,dest,confirm==dest)
		if ok: note=Book.TIMES[dest]+"  ·  "+Book.CARDS[held.code].name
	cancel()
	if ok:
		app.hand_index=app.battle_hand.offset
		app.battle_ui()
		if cell>=0: app.field.summon(cell)
		app.spell_hand._notify(note)
	else:
		_notify("未使用，卡牌已退回")

func handle(event):
	if b.running or b.winner>=0: return false
	if not held.is_empty() and (event.is_action_pressed("ui_cancel") or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT)):
		cancel()
		return true
	if not event is InputEventMouse: return false
	var pos=event.position-ui.panel.position
	if confirm>=0:
		if event is InputEventMouseButton and event.pressed:
			if event.button_index==MOUSE_BUTTON_LEFT and _hit(pos)==confirm: _finish()
			else: cancel()
		return true
	if event is InputEventMouseMotion:
		if not held.is_empty():
			_aim(pos)
			return true
		return ROW.has_point(pos)
	if not event is InputEventMouseButton: return false
	if event.button_index!=MOUSE_BUTTON_LEFT: return not held.is_empty()
	if event.pressed:
		held=_take(pos)
		if held.is_empty(): return ROW.has_point(pos)
		toast=""
		_aim(pos)
		return true
	if held.is_empty(): return false
	_aim(pos)
	_finish()
	return true

func _process(_delta):
	if not toast.is_empty() and Time.get_ticks_msec()>until:
		toast=""
		queue_redraw()
	var slot=app.hover if b.dragging else app.observed
	if last_slot!=slot or last_drag!=b.dragging:
		last_slot=slot
		last_drag=b.dragging
		queue_redraw()

func _plate(rect,col=EDGE):
	HUD.Deco.plate(self,rect,Color("20374c"),DARK,col,5,1.4)

func _text(value,pos,width,tint,px=16):
	draw_string(ui.bold,pos,value,HORIZONTAL_ALIGNMENT_CENTER,width,px,tint)

func _head(x,w,title,col):
	draw_line(Vector2(x,700),Vector2(x+w*.5-39,700),Color(col,.48),1.5)
	draw_line(Vector2(x+w*.5+39,700),Vector2(x+w,700),Color(col,.48),1.5)
	_text(title,Vector2(x,707),w,col,17)

func _tip(pos,title,line,col):
	var pt=Vector2(clampf(pos.x,173.,1130.),clampf(pos.y,84.,592.))
	_plate(Rect2(pt,Vector2(294,73)),col)
	_text(title,pt+Vector2(4,28),286,col,17)
	_text(line,pt+Vector2(4,55),286,HUD.PALE,15)

func _draw():
	if not magic: return
	_head(155,338,"兵 牌",LIGHT)
	_head(526,444,"晋 升",GOLD)
	_head(997,216,"魔 法",Color("ddb6ff"))
	if cards.is_empty(): _text("暂无晋升卡",Vector2(526,802),444,HUD.MUTED)
	if spell_nodes.is_empty(): _text("暂无魔法手牌",Vector2(997,802),216,HUD.MUTED)
	for c in cards:
		var tint=Color(1,1,1,.35) if held.get("code")==c.code else Color.WHITE
		draw_texture_rect(c.tex,c.box,false,tint)
		var p=c.box.position+Vector2(69,3)
		_plate(Rect2(p,Vector2(31,23)),GOLD)
		_text("×%d"%stock[c.code],p+Vector2(0,17),31,HUD.PALE,13)
	if leaving>0.: draw_set_transform(Vector2(-193.*leaving,-246.*leaving))
	_plate(ROW)
	_text("自动施法",Vector2(12,174),152,GOLD,20)
	for i in 4:
		var box=_slot(i)
		var pos=box.position
		var code=magic.equipped[0][i]
		var unlocked=i<magic.unlocked[0]
		var marked=held.get("source",-1)>=0 and dest==i
		_plate(box,(GOLD if unlocked else RED) if marked else EDGE)
		if code!="":
			draw_texture_rect(Face.artwork(code),Rect2(pos+Vector2(5,10),Vector2(46,65)),false)
		else:
			_text("✦" if unlocked else "－",pos+Vector2(0,52),55,LIGHT if unlocked else EDGE,25)
		_text(["开战","首次受伤","第 10 秒","每 8 秒"][i],pos+Vector2(50,34),92,GOLD if unlocked else HUD.MUTED,14)
		var name=Book.CARDS[code].name if code!="" else "待装配"
		_text(name if unlocked else "%d 级城解锁"%(i+2),pos+Vector2(50,61),92,HUD.PALE if unlocked else HUD.MUTED,14)
	_text("魔法手牌  %d / 4"%magic.hands[0].size(),Vector2(12,586),152,LIGHT,15)
	if leaving>0.: return
	if b.dragging and app.card!="":
		for k in b.vacancies():
			if k==app.hover: continue
			var poly=app.field.cell_corners(k)
			draw_colored_polygon(poly,Color(LIGHT,.12))
			var p=app.field.cell_center(k)
			draw_line(p-Vector2(7,0),p+Vector2(7,0),LIGHT,2.,true)
			draw_line(p-Vector2(0,7),p+Vector2(0,7),LIGHT,2.,true)
	if not held.is_empty():
		_drag_feedback()
	elif b.dragging and app.card!="" and app.hover>=0:
		var valid=app.target_state()=="empty"
		var pos=app.field.cell_center(app.hover)
		_tip(pos+Vector2(42,-87),app.slot_name(app.hover)+"  ·  "+b.db.units[app.card].name,
			"%d 人  ·  松开布阵"%b.db.units[app.card].count if valid else "需要己方空格",GOLD if valid else RED)
	elif not toast.is_empty():
		_plate(Rect2(491,612,458,51),GOLD)
		_text(toast,Vector2(491,645),458,GOLD,17)
	elif app.observed>=0 and not b.dragging and b.slots.has(app.observed):
		var g=b.slots[app.observed]
		var u=g.get("battle_unit",b.db.units[g.code])
		var pt=app.field.cell_center(app.observed)+Vector2(48,-83)
		var skill="攻击 %.2f"%u.atk if g.has("battle_unit") else u.get("active",{}).get("name","")
		_tip(pt,u.name+"  ·  %d / %d 人"%[g.live,u.count],"生命 %d / %d   %s"%[app.remaining_hp(g),u.hp*u.count,skill],LIGHT)
	elif not b.dragging and app.w.attack.get("city",-1)>=0 and app.w.cities[app.w.attack.city].owner>=0:
		_plate(Rect2(470,600,500,39),GOLD)
		_text(app.w.relief_text(app.w.cities[app.w.attack.city]),Vector2(470,626),500,GOLD,16)
		if not app.air_hint.text.begins_with("顶栏"): _text(app.air_hint.text.replace("\n","    "),Vector2(235,659),970,LIGHT,15)
	elif app.air_hint.text!="" and not b.dragging and not app.air_hint.text.begins_with("顶栏"):
		_text(app.air_hint.text.replace("\n","    "),Vector2(235,659),970,LIGHT,15)

func _drag_feedback():
	var promotion=held.source<0
	if confirm>=0:
		_tip(_slot(confirm).position+Vector2(157,2),"替换后原魔法将消失","再次点击此格替换，右键取消",GOLD)
		return
	var valid=false
	var title=Trade.title(held.code) if promotion else Book.CARDS[held.code].name
	var line="拖到己方可晋升的军团" if promotion else "拖到左侧触发格"
	if promotion:
		for k in b.slots:
			if _can(k):
				var poly=app.field.cell_corners(k)
				draw_colored_polygon(poly,Color(GOLD,.13))
				poly.append(poly[0])
				draw_polyline(poly,GOLD,2.,true)
		if dest>=0:
			valid=_can(dest) and b.owner(dest)==expected
			if valid:
				var g=b.slots[dest]
				var u=b.db.units[g.code]
				title=u.name+"  →  "+b.db.units[u.next].name
				line="%d 人  →  %d 人   ·   松开晋升"%[g.live,Trade.promoted_hp(app.w,g).size()]
			else:
				var g=b.slots.get(dest)
				line="需要己方"+"一二三四"[int(held.code[1])-2]+"阶可晋升军团"
				if g and g.team!=0: line="不能晋升敌军"
				elif g and g.kind=="king": line="国王不能使用晋升卡"
				elif g and g.kind=="fixed": line="固定守军不能晋升"
				elif g and not b.db.units.has(b.db.units[g.code].next): line="该军团没有下一阶"
				draw_colored_polygon(app.field.cell_corners(dest),Color(RED,.23))
	elif dest>=0:
		valid=dest<magic.unlocked[0] and dest!=held.source
		line="松开装配  ·  "+Book.TIMES[dest] if valid else "请选择其他已解锁格"
		if valid and magic.equipped[0][dest]!="": line="松开交换位置" if held.source<4 else "松开后确认替换"
	var tint=RED if dest>=0 and not valid else GOLD
	var start=held.box.get_center()
	var d=pointer-start
	if d.length()>24:
		var arc=PackedVector2Array()
		for j in 33:
			var t=j/32.
			arc.append(start.lerp(pointer,t)+Vector2(0,-sin(t*PI)*minf(78.,d.length()*.18)))
		draw_polyline(arc,DARK,6.,true)
		draw_polyline(arc,tint,2.6,true)
		var tip=pointer.direction_to(arc[30])
		draw_colored_polygon(PackedVector2Array([pointer,pointer+tip*19.+tip.orthogonal()*7.,pointer+tip*19.-tip.orthogonal()*7.]),tint)
	_tip(pointer+Vector2(30,-81),title,line,tint)
