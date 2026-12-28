extends Control
# 图 40. A modal on the live campaign map. The stall owns no inventory.
const Spells=preload("../core/spells.gd")
const Face=preload("spell_card.gd")
const MINT=Color("76efc2")
var app
var ui
var zone:int
var chosen=""
var cards={}
var badge
var held
var title_text
var scope
var effect
var buy
var pockets=[]
var notice
var shield

func build(game,q:int,selected_code="M01",on_route=false):
	app=game
	ui=app.ui
	zone=q
	mouse_filter=Control.MOUSE_FILTER_STOP
	# Catch input in the extra margins of wide or tall displays, too.
	shield=Control.new()
	shield.mouse_filter=Control.MOUSE_FILTER_STOP
	add_child(shield)
	_fit()
	get_viewport().size_changed.connect(_fit)
	var frame=ui.art("frame",394,86,1026,790,ui.GOLD,self)
	ui.rect(13,11,1000,756,Color("24193642"),Color.TRANSPARENT,0,frame)
	ui.text("魔法商店",43,16,180,54,27,ui.SUN,0,frame,"title")
	ui.text("魔法",232,20,102,47,21,ui.GOLD,1,frame)
	ui.rect(232,69,102,2,ui.GOLD,ui.GOLD,0,frame)
	ui.label("消耗品    ·    仅消耗金币",381,18,329,54,17,ui.MUTED,0,frame)
	badge=ui.text("",724,18,196,54,19,MINT,2,frame)
	ui.action("×",951,23,45,42,app.close_spell_shop.bind(false),"plain","",20,frame)
	var i=0
	for code in Spells.CARDS:
		var tile=ui.place(Face.new(),46+193*(i%5),91+281*floori(i/5.),160,259,frame)
		tile.configure(ui,code,true)
		tile.pressed.connect(_choose.bind(code))
		cards[code]=tile
		i+=1
	ui.rect(42,668,943,1,Color("a87846"),Color("a87846"),0,frame)
	title_text=ui.text("",47,679,137,41,21,ui.SUN,0,frame)
	scope=ui.label("",184,679,546,41,17,ui.MUTED,0,frame)
	effect=ui.label("",47,717,670,43,18,ui.PALE,0,frame)
	buy=ui.action("",742,693,242,65,_confirm,"gold","",18,frame)
	var purse=ui.art("tag",25,745,338,116,ui.GOLD,self)
	held=ui.text("",21,3,175,37,18,ui.SUN,0,purse)
	ui.label("同名可带",184,3,126,37,15,ui.MUTED,2,purse)
	for n in Spells.CAPACITY:
		var slot=ui.art("portrait",17+n*80,43,60,60,Color("586d86"),purse)
		var empty=ui.text("＋",0,0,60,60,19,ui.MUTED,1,slot)
		var image=ui.place(TextureRect.new(),4,4,52,52,slot)
		image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		image.mouse_filter=Control.MOUSE_FILTER_IGNORE
		pockets.append([empty,image])
	if on_route:
		ui.action("留在这里",25,681,157,48,app.close_spell_shop.bind(false),"plain","",17,self)
		ui.action("继续行军",193,681,170,48,app.close_spell_shop.bind(true),"on","",17,self)
	notice=ui.art("tag",25,614 if on_route else 680,338,55,ui.PINK,self)
	ui.label("",9,1,320,53,15,ui.PALE,1,notice).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_choose(selected_code if Spells.CARDS.has(selected_code) else "M01")

func _fit():
	if is_inside_tree():
		shield.position=-ui.panel.position
		shield.size=get_viewport().get_visible_rect().size

func _confirm():
	if not buy.disabled: app.buy_spell(chosen)

func _choose(code):
	chosen=code
	for id in cards:
		cards[id].marked=id==code
		cards[id].queue_redraw()
	refresh()

func refresh(message=""):
	var party=app.w.parties[app.w.player]
	var stack=party.spells
	var full=stack.size()>=Spells.CAPACITY
	badge.text="已带满" if full else "已携带   %d / 4"%stack.size()
	badge.add_theme_color_override("font_color",Color("ffb050") if full else MINT)
	held.text="已携带  %d/4"%stack.size()
	for i in pockets.size():
		var image=pockets[i][1]
		pockets[i][0].visible=i>=stack.size()
		image.visible=i<stack.size()
		if not image.visible: continue
		var crop=AtlasTexture.new()
		crop.atlas=Face.artwork(stack[i])
		crop.region=Rect2(152,87,416,416)
		image.texture=crop
	var spell=Spells.CARDS[chosen]
	title_text.text=spell.name
	title_text.add_theme_color_override("font_color",Color(spell.color))
	scope.text=spell.scope
	effect.text=spell.detail
	var reason=""
	if not app.w.can_buy_spell(zone): reason="国王到路口后可购买"
	elif full: reason="已带满"
	elif party.gold<spell.price: reason="金币不足"
	buy.disabled=reason!=""
	buy.text=reason if buy.disabled else "购买    %d 金"%spell.price
	buy.queue_redraw()
	notice.visible=message!=""
	notice.get_child(0).text=message
