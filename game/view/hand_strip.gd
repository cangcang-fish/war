extends Control
# Whole-card scrolling keeps both the face and the drag origin visible.
var offset=0
var capacity=0
var step=0
var nodes={}
var locked=false
var previous
var next
var page
var ui
var units
var stock
var full_capacity=0
var center_x=0.

func build(hud,db,hand,count,spacing,start,drag=Callable()):
	ui=hud
	units=db.units
	stock=hand
	full_capacity=count
	center_x=position.x+size.x*.5
	step=spacing
	mouse_filter=MOUSE_FILTER_STOP
	for id in hand:
		if hand[id]<=0: continue
		var node=hud.card(units[id],hand[id],0,0,spacing-16,self)
		node.name=id
		if drag.is_valid(): node.button_down.connect(drag.bind(id))
		else: node.mouse_default_cursor_shape=CURSOR_ARROW
		node.mouse_filter=MOUSE_FILTER_PASS
		nodes[id]=node
	if nodes.size()>=count:
		previous=hud.action("‹",-25,77,24,44,shift.bind(-1),"plain","",20,self)
		next=hud.action("›",size.x+1,77,24,44,shift.bind(1),"plain","",20,self)
		page=hud.label("",0,-17,size.x,17,12,hud.SUN,1,self)
		page.add_theme_stylebox_override("normal",hud.frame(hud.INK))
	if nodes.is_empty():
		hud.label("暂无手牌",0,0,size.x,size.y,18,hud.MUTED,1,self)
	offset=start
	resize_strip()
	get_viewport().size_changed.connect(resize_strip)

func resize_strip():
	capacity=full_capacity-1 if get_window().size.x<1050 else full_capacity
	size.x=step*capacity-16
	position.x=center_x-size.x*.5
	if previous:
		next.position.x=size.x+1
		page.size.x=size.x
		previous.visible=nodes.size()>capacity
		next.visible=previous.visible
		page.visible=previous.visible and not locked
	scroll_to(offset)
	if locked:
		for id in nodes:
			if nodes[id].self_modulate.a==0: reveal(id)

func _gui_input(event):
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_LEFT]: shift(-1)
		if event.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_RIGHT]: shift(1)

func shift(by):
	if not locked: scroll_to(offset+by)

func scroll_to(index):
	offset=clampi(index,0,maxi(0,nodes.size()-capacity))
	if previous:
		previous.disabled=offset==0
		next.disabled=offset+capacity>=nodes.size()
		page.text="%d – %d  /  %d"%[offset+1,offset+capacity,nodes.size()]
	var i=-offset
	for node in nodes.values():
		node.visible=i>=0 and i<capacity
		node.position=Vector2(step*i,0)
		i+=1

func reveal(id):
	var i=nodes.keys().find(id)
	if i<0: return
	if i<offset: scroll_to(i)
	elif i>=offset+capacity: scroll_to(i-capacity+1)

func lift(id):
	reveal(id)
	locked=true
	if page: page.hide()
	nodes[id].self_modulate.a=0
	nodes[id].tooltip_text=""
	var raised=ui.card(units[id],stock[id],0,0,step-16)
	raised.mouse_filter=MOUSE_FILTER_IGNORE
	raised.raised=true
	return raised

func restore(id):
	locked=false
	if page: page.visible=nodes.size()>capacity
	if not nodes.has(id): return
	var node=nodes[id]
	node.self_modulate.a=1
	node.tooltip_text="%s　%s\n%s\n%s"%[node.unit.name,node.unit.role,node.unit.behavior,node.unit.skill]

func flash(id):
	if not nodes.has(id): return
	reveal(id)
	var node=nodes[id]
	node.glowing=true
	node.queue_redraw()
	var banner=ui.art("tag",-8,-73,node.size.x+16,43,ui.GOLD,node)
	ui.text(units[id].name+"  +1",4,0,banner.size.x-8,42,16,ui.SUN,1,banner)
	var tween=create_tween()
	tween.tween_property(banner,"position:y",-83.0,.25)
	tween.tween_interval(.75)
	tween.tween_property(banner,"modulate:a",0.0,.32)
	tween.tween_callback(banner.queue_free)
	tween.tween_callback(func():
		node.glowing=false
		node.queue_redraw()
	)
