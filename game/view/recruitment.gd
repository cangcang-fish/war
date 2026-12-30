extends Control
# Figure 34. Only the stock strip may scroll. The shop grid never changes
# order or loses a slot when stock, affordability or the selection changes.
const HUD=preload("hud.gd")
const Deco=preload("regalia.gd")
const MINT=Color("7dedbd")
const EDGE=Color("475d72")
const RIGHT=1416
const TOP=86
const GRID_END=1114

var app
var ui
var city
var party
var tiles={}
var detail
var hand

class ShopCard extends "card_face.gd":
	var priced=false
	var sold=false
	var shortfall=0
	var selected=false

	func _draw():
		var r=Rect2(Vector2.ZERO,size)
		if selected or is_hovered():
			var edge=SUN if selected else AQUA
			if selected:
				for i in range(9,3,-2): draw_rect(r.grow(i),Color(edge,.12),false,3)
			Deco.plate(self,r.grow(2),Deco.INK,Deco.INK,edge,5,3 if selected else 1)
		if face: draw_texture_rect(face,r,false)
		var s=size.x/360.
		if fallback:
			for box in [Rect2(14,16,68,76),Rect2(272,16,74,76),Rect2(18,345,324,134)]:
				Deco.plate(self,Rect2(box.position*s,box.size*s),Color("17293e"),Deco.INK,Deco.GOLD,4,1)
		if priced and (sold or shortfall>0):
			draw_rect(Rect2(6*s,6*s,348*s,330*s),Color("051322a8") if sold else Color("07142676"))
			var y=277 if marks else (169 if sold else 247)
			draw_rect(Rect2(6*s,(y-40)*s,348*s,80*s),Color("111925ed") if sold else Color("301723ec"))
			lettering("本轮已售" if sold else "缺 %d 金"%shortfall,180,y,46,328,PAPER if sold else HUD.PINK,bold)
		lettering(["","I","II","III","IV","V"][int(unit.tier)],48,53,42,60,PAPER,numbers)
		Marks.paint(self,size.x,marks)
		if stock>0: lettering("×%d"%stock,309,53,41,69,MINT,bold)
		lettering(unit.name,180,375,44,268,PAPER,bold)
		if not priced:
			lettering("%d 人"%unit.count,180,443,42,228,PAPER,bold)
			return
		lettering("%d人"%unit.count,88,440,42,117,PAPER,bold)
		if sold:
			lettering("已售",250,440,42,119,HUD.MUTED,bold)
		else:
			Deco.emblem(self,"coin",Vector2(191,441)*s,s*1.57)
			lettering(str(int(unit.price)),264,440,45,111,HUD.PINK if shortfall>0 else SUN,numbers)

# Kept separate from the store so large mixed hands can still be inspected.
class StockStrip extends Control:
	var offset=0
	var slots={}
	var capacity=0
	var step
	var previous
	var next
	var hud
	var units

	func build(h,db,p,wide,start):
		hud=h
		units=db.units
		var ids=[]
		for id in p.hand:
			if p.hand[id]>0: ids.append(id)
		if ids.is_empty():
			hud.label("暂无手牌",0,0,size.x,size.y,16,HUD.MUTED,1,self)
			return
		var compact=ids.size()>floori(size.x/(142. if wide else 92.))
		step=82 if compact else (142 if wide else 92)
		capacity=floori(size.x/step)
		if ids.size()>capacity:
			previous=hud.action("‹",-28,34,25,42,shift.bind(-1),"plain","",17,self)
			next=hud.action("›",size.x,34,25,42,shift.bind(1),"plain","",17,self)
		for id in ids:
			var u=units[id]
			var node
			if wide or compact:
				node=hud.art("tag",0,0,step-9,104,EDGE,self)
				var image=HUD.CardFace.artwork(id)
				var flags=HUD.CardFace.Marks.for_unit(u)
				if image:
					var crop=AtlasTexture.new()
					crop.atlas=image
					crop.region=Rect2(0,0,image.get_width(),image.get_width())
					var icon=TextureRect.new()
					icon.texture=crop
					icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
					icon.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
					icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
					var edge=61 if compact else 71
					hud.place(icon,(node.size.x-edge)*.5,7,edge,edge,node)
					if flags:
						icon.draw.connect(HUD.CardFace.Marks.paint.bind(icon,edge,flags))
				if compact:
					hud.text("×%d"%p.hand[id],1,70,node.size.x-2,27,16,MINT,1,node)
				else:
					hud.text("×%d"%p.hand[id],94,14,37,31,15,MINT,1,node)
					hud.text(u.name,6,76,node.size.x-12,24,14 if u.name.length()<8 else 12,HUD.PALE,1,node)
				var tag="　"+HUD.CardFace.Marks.GROUND_NAME if flags==HUD.CardFace.Marks.GROUND else ""
				node.tooltip_text="%s　×%d%s\n%s"%[u.name,p.hand[id],tag,HUD.CardFace.skill_text(u)]
			else:
				node=ShopCard.new()
				node.configure(u,p.hand[id],hud.bold,hud.numerals)
				hud.place(node,0,0,77,107.8,self)
			node.mouse_filter=Control.MOUSE_FILTER_PASS
			node.mouse_default_cursor_shape=Control.CURSOR_HELP
			slots[id]=node
		shift(start)

	func _gui_input(event):
		if event is InputEventMouseButton and event.pressed:
			if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_LEFT]: shift(-1)
			if event.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_RIGHT]: shift(1)

	func shift(by):
		offset=clampi(offset+by,0,maxi(0,slots.size()-capacity))
		if previous:
			previous.disabled=offset==0
			next.disabled=offset+capacity>=slots.size()
		var i=-offset
		for slot in slots.values():
			slot.visible=i>=0 and i<capacity
			slot.position.x=i*step
			i+=1

	func highlight(code):
		var i=slots.keys().find(code)
		if i>=0:
			if i<offset: shift(i-offset)
			elif i>=offset+capacity: shift(i-offset-capacity+1)
		for id in slots:
			var slot=slots[id]
			if slot is ShopCard: slot.selected=id==code
			else: slot.tint=MINT if id==code else EDGE
			slot.queue_redraw()

	func flash(id):
		if not slots.has(id): return
		highlight(id)
		var slot=slots[id]
		var tag=hud.art("tag",slot.position.x-5,-31,maxf(slot.size.x+10,111),29,HUD.GOLD,self)
		hud.text("%s +1"%units[id].name,1,0,tag.size.x-2,29,14,HUD.SUN,1,tag)
		var tween=create_tween()
		tween.tween_property(slot,"modulate",Color(1.35,1.26,1.05),.1)
		tween.tween_property(slot,"modulate",Color.WHITE,.22)
		tween.tween_interval(.49)
		tween.tween_property(tag,"modulate:a",0.,.25)
		tween.tween_callback(tag.queue_free)

func build(game,c,p):
	app=game
	ui=app.ui
	city=c
	party=p
	var units=[]
	for id in app.w.shop_codes(c.id):
		units.append(app.w.db.units[id])
	units.sort_custom(func(a,b): return a.tier<b.tier if a.tier!=b.tier else a.id<b.id)
	var cols=maxi(4,ceili(units.size()/3.))
	var wide=cols>4
	var x=613 if not wide else maxi(24,1094-cols*119)
	var divider=1134-x
	if wide:
		ui.rect(-ui.panel.position.x,72,1440+ui.panel.position.x*2,828,Color("071222b8"),Color.TRANSPARENT,0)
	else:
		_army()
	ui.place(self,x,TOP,RIGHT-x,787)
	ui.art("frame",0,0,size.x,size.y,HUD.GOLD,self)
	_header(units.size(),wide)
	ui.rect(divider,96,1,664,EDGE,EDGE,0,self)
	ui.rect(22,619,divider-45,1,EDGE,EDGE,0,self)
	var step=(GRID_END-x-20.)/cols
	var width=minf(111.,step-7)
	for i in units.size():
		var u=units[i]
		var tile=_card(u,20+i%cols*step+(step-width)*.5,103+floori(float(i)/cols)*172,width,self)
		tile.priced=true
		tile.sold=c.sold.has(u.id)
		tile.shortfall=maxi(0,u.price-p.gold)
		tile.pressed.connect(_choose.bind(u.id))
		tiles[u.id]=tile
	ui.text("手牌",26,638,70,39,18,HUD.SUN,1,self)
	ui.text("%d"%app.w.cards(p),22,675,78,45,28,MINT,1,self,"number")
	hand=ui.place(StockStrip.new(),114,643,divider-153,109,self)
	hand.build(ui,app.w.db,p,wide,app.map_offset)
	app.map_hand=hand
	if not units.is_empty():
		_choose(app.recruit_selection if tiles.has(app.recruit_selection) else units[0].id)

func _card(u,x,y,width,parent):
	var face=ShopCard.new()
	face.configure(u,party.hand.get(u.id,0),ui.bold,ui.numerals)
	return ui.place(face,x,y,width,width*1.4,parent)

func _header(count,wide):
	ui.icon("castle",41,43,.95,HUD.GOLD,self)
	ui.text(city.name,69,14,111,57,mini(29,floori(110./city.name.length())),HUD.SUN,0,self,"title")
	ui.text(app.Continent.TIERS[city.level],171,17,39,52,22,HUD.GOLD,1,self,"number")
	var specialty=app.w.specialty(city.id)
	var source=app.w.cfg.races[city.local]+(specialty if specialty!="" else "兵源")
	if wide:
		ui.label(source,215,21,91,47,16,HUD.MUTED,1,self)
		var prefix="全部" if app.w.can_recruit(city.id) else "预览"
		ui.text("%s %d 种"%[prefix,count],312,21,110,47,17,HUD.PALE,1,self)
	elif specialty!="":
		ui.label(source,489,16,112,27,16,HUD.ICE,1,self)
		ui.label("%d 种 · %s"%[count,"驻城" if app.w.can_recruit(city.id) else "预览"],489,43,112,24,14,HUD.MUTED,1,self)
	else:
		ui.label("%d 种"%count,504,20,62,47,15,HUD.MUTED,1,self)
	for i in 3:
		ui.action(["守军","招募","驻防"][i],(451 if wide else 231)+i*86,22,80,44,app.select.bind(city.id,i),"on" if i==1 else "plain","",16,self)
	ui.icon("coin",size.x-171,44,.97,HUD.GOLD,self)
	ui.text("%d"%party.gold,size.x-152,16,80,55,24 if party.gold<10000 else 18,HUD.SUN,1,self,"number")
	ui.action("×",size.x-67,22,44,43,app.close_panel,"plain","",24,self)
	ui.rect(16,82,size.x-32,1,Color("647389"),Color("647389"),0,self)

func _army():
	ui.icon("shield",60,774,1.27,HUD.ICE)
	ui.text("随军",77,755,70,40,21,HUD.PALE)
	ui.label("%d 团"%party.army.size(),76,796,70,39,18,HUD.MUTED)
	for i in mini(4,party.army.size()):
		var troop=party.army[i]
		var unit=app.w.db.units[troop.code]
		var face=_card(unit,181+i*100,739,86,null)
		face.stock=0
		face.mouse_default_cursor_shape=Control.CURSOR_HELP
		face.tooltip_text="%s　现有 %d/%d 人"%[unit.name,troop.hp.size(),unit.count]

func _choose(code):
	if not is_inside_tree() or not tiles.has(code): return
	if app.recruit_selection in tiles:
		var old=tiles[app.recruit_selection]
		old.selected=false
		old.queue_redraw()
	app.recruit_selection=code
	var tile=tiles[code]
	tile.selected=true
	tile.queue_redraw()
	hand.highlight(code)
	if detail:
		remove_child(detail)
		detail.queue_free()
	detail=ui.place(Control.new(),size.x-282,96,271,664,self)
	var u=tile.unit
	ui.text("招募详情",0,5,271,37,18,HUD.GOLD,1,detail)
	ui.rect(31,44,209,1,EDGE,EDGE,0,detail)
	ui.art("tag",130,39,11,11,HUD.GOLD,detail)
	var face=_card(u,46,67,179,detail)
	face.mouse_default_cursor_shape=Control.CURSOR_HELP
	var air=u.get("airborne",false)
	var role="空军 · "+(u.active.name if u.has("active") else u.skill) if air else u.role
	ui.text("%s   ·   %d 人"%[role,u.count],10,327,251,45,17,HUD.ICE,1,detail)
	# Prefer a natural line break between the trigger and its multiplier.
	var description=u.skill_rule if air else u.skill
	if not air:
		description=description.trim_suffix("。").replace("×"," ×").replace("后的","后\n")
		var pause=description.find("，")
		if pause>=5 and pause<=12: description=description.replace("，","\n")
	var skill=ui.label(description,16,372,239,80,16 if air else 17,HUD.PALE,1,detail)
	skill.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var reason=""
	if not app.w.can_recruit(city.id): reason="须国王驻城"
	elif tile.sold: reason="本轮已售"
	elif tile.shortfall>0: reason="缺 %d 金"%tile.shortfall
	var available=reason==""
	ui.art("tag",24,466,223,83,EDGE,detail)
	ui.label("手牌",43,471,46,35,15,HUD.MUTED,0,detail)
	ui.text("%d → %d 张"%[tile.stock,tile.stock+1] if available else "%d 张"%tile.stock,89,471,138,35,17,MINT,2,detail)
	ui.label("金币",43,507,46,35,15,HUD.MUTED,0,detail)
	ui.text("%d → %d"%[party.gold,party.gold-u.price] if available else "%d"%party.gold,85,507,142,35,16 if party.gold>9999 else 18,HUD.SUN,2,detail,"number")
	var buy=ui.action("购买   %d"%u.price if available else reason,22,572,227,67,_buy.bind(code),"gold","",22,detail)
	buy.disabled=not available
	if u.tier==5: ui.label("本城每轮限购 1 团",10,640,251,23,14,HUD.MUTED,1,detail)
	elif app.w.specialty(city.id)=="空港" and city.level<4:
		ui.label("空港升至四级可招募空军",10,640,251,23,14,HUD.MUTED,1,detail)

func _buy(code):
	# Stale buttons from a detached panel must not commit a new selection.
	if not is_inside_tree() or app.map_panel!=self or app.recruit_selection!=code: return
	if not app.w.can_recruit(city.id): return
	app.recruit(code,city.id,1)
