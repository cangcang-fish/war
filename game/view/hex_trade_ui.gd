extends Control

# Purchases go to the hand. Deployment owns all card interactions.
const HUD=preload("hud.gd")
const SpellFace=preload("spell_card.gd")
const Trade=preload("../core/map/hex_trade.gd")
const Spells=Trade.Spells
const EDGE=Color("516c82")
const MINT=Color("83efd1")
static var textures={}

var app
var w
var ui
var k=-1
var shop=0
var chosen=""
var note=""

func open(game,city:int):
	app=game
	w=app.w
	ui=app.ui
	k=city
	app.mode="hex_trade"
	ui.place(self,0,0,1440,900)
	_render()

func _input(event):
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()

func _back():
	if not is_inside_tree(): return
	visible=false
	app.map_ui()

func _player():
	return w.parties[w.player]

func _present():
	return w.turn==w.player and Trade.stationed(w,k)

func _clear(root):
	for child in root.get_children():
		root.remove_child(child)
		child.queue_free()

func _plate(x,y,width,height,edge=HUD.GOLD,parent=null):
	var node=ui.place(Control.new(),x,y,width,height,self if parent==null else parent)
	node.mouse_filter=MOUSE_FILTER_IGNORE
	node.draw.connect(func():
		HUD.Deco.plate(node,Rect2(Vector2.ZERO,node.size),Color("1e3850f7"),Color("0a192bf9"),edge,8))
	return node

func _txt(value,x,y,width,height,sz=17,col=HUD.PALE,align=1,parent=null,face="bold"):
	return ui.text(value,x,y,width,height,sz,col,align,self if parent==null else parent,face)

func _act(value,x,y,width,height,callback,skin="plain",sz=17,parent=null):
	var btn=ui.action(value,x,y,width,height,callback,skin,"",sz,self if parent==null else parent)
	btn.disabled=not callback.is_valid()
	return btn

func _image(key,x,y,width,height,parent):
	if not textures.has(key):
		var path="res://view/promotions/%s.png"%key
		if ResourceLoader.exists(path): textures[key]=load(path)
		else:
			var img=Image.new()
			if img.load_png_from_buffer(FileAccess.get_file_as_bytes(path))!=OK: return
			img.generate_mipmaps()
			textures[key]=ImageTexture.create_from_image(img)
	var face=TextureRect.new()
	face.texture=textures[key]
	face.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.mouse_filter=MOUSE_FILTER_IGNORE
	face.texture_filter=TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ui.place(face,x,y,width,height,parent)

func _promotion(code,x,y,width,count,marked):
	var tile=ui.button("",x,y,width,width*1.4,Callable(),Color("102338"),HUD.PALE,16,self)
	tile.mouse_default_cursor_shape=CURSOR_POINTING_HAND
	tile.tooltip_text=Trade.title(code)+"  ·  可用于任意符合条件的军团"
	_image(code,0,0,width,width*1.4,tile)
	if count>0:
		var badge=ui.rect(width-33,3,30,24,HUD.INK,HUD.GOLD,2,tile)
		_txt("×%d"%count,0,0,30,24,13,HUD.PALE,1,badge)
	if marked: _mark(tile)
	return tile

func _mark(node):
	var glow=ui.rect(-4,-4,node.size.x+8,node.size.y+8,Color.TRANSPARENT,HUD.SUN,4,node)
	glow.get_theme_stylebox("panel").set_border_width_all(3)

func _spell(code,x,y,width,priced,marked,callback):
	var face=SpellFace.new()
	face.configure(ui,code,priced)
	face.marked=marked
	ui.place(face,x,y,width,width*1.4,self)
	if marked: _mark(face)
	face.pressed.connect(callback)
	return face

func _render():
	_clear(self)
	ui.rect(-2000,-1200,5440,3300,Color("051020aa"),Color.TRANSPARENT,0,self).mouse_filter=MOUSE_FILTER_STOP
	_plate(31,30,1378,807)
	ui.rect(40,41,1360,67,Color("07152887"),Color.TRANSPARENT,0,self)
	ui.icon("banner",79,73,.83,HUD.GOLD,self)
	var c=w.cities[k]
	_txt("%s  ·  %s"%[c.name,w.specialty(k)],116,44,276,57,27,HUD.SUN,0,null,"title")
	_txt("%d 级城池   /   %s"%[c.level,"国王驻守" if _present() else "商店预览"],397,48,244,51,17,HUD.MUTED,0)
	if w.sites.has(str(k)) and c.owner==w.player:
		_act("生物招募",892,52,158,42,app.select.bind(k,3),"on")
	ui.icon("coin",1110,73,.95,HUD.GOLD,self)
	_txt("%d"%_player().gold,1133,52,92,42,23,HUD.PALE,0,null,"number")
	_act("返回沙盘",1240,52,132,42,_back)
	_shop()
	_txt(note,44,860,1352,34,16,HUD.SUN)

func _choose(index,id):
	shop=index
	chosen=id
	note=""
	_render()

func _section(x,y,width,title,tint):
	var mid=x+width*.5
	var edge=Color(tint,.45)
	ui.rect(x,y,width*.5-55,1,edge,Color.TRANSPARENT,0,self)
	ui.rect(mid+55,y,width*.5-55,1,edge,Color.TRANSPARENT,0,self)
	for end in [x,x+width]:
		var dot=ui.rect(end,y-2,4,4,tint,Color.TRANSPARENT,0,self)
		dot.rotation=PI/4
	_txt(title,mid-56,y-19,112,38,18,tint)

func _shop():
	# Figure 51/07. Entire inventory, including the two independent spells,
	# stays visible even in a fully upgraded city. No scrolling or page swap.
	var c=w.cities[k]
	var p=_player()
	var classes=[[],Trade.promotion_stock(c.level),[]]
	for code in w.shop_codes(k):
		if Trade.previous(w,code)=="": classes[0].append(code)
	for offer in c.magic_stock: classes[2].append(offer.code)
	if chosen not in classes[shop]:
		shop=0 if not classes[0].is_empty() else 2
		chosen=classes[shop].front()
	_section(82,134,852,"兵 种",HUD.ICE)
	_section(976,134,380,"✦  魔法",Color("e1afff"))
	_section(82,413,1276,"⬆  晋升",HUD.GOLD)
	ui.rect(955,128,1,248,EDGE,Color.TRANSPARENT,0,self)
	if classes[1].is_empty():
		_txt("升至二级城池后可购买通用晋升卡",100,517,1240,48,19,HUD.MUTED)
	for index in 3:
		var ids=classes[index]
		var lane=[850.,1280.,364.][index]
		var step=lane/maxi(1,ids.size())
		if index==1: step=minf(246.,step)
		var width=mini(136,floori(step)-15)
		var y=157 if index!=1 else 439
		for i in ids.size():
			var id=ids[i]
			var mid=[83,80,984][index]+(lane-step*ids.size())*.5+step*(i+.5)
			var x=mid-width*.5
			var sold=c.sold.has(id)
			var cost
			var tile
			if index==2:
				sold=c.magic_stock[i].sold
				cost=Spells.CARDS[id].price
				tile=_spell(id,x,y,width,false,false,_choose.bind(index,id))
			else:
				cost=Trade.price(w,id)
				if index==0:
					tile=ui.card(w.db.units[id],p.hand.get(id,0),x,y,width,self)
				else:
					tile=_promotion(id,x,y,width,p.promotions.get(id,0),false)
					_txt(Trade.title(id),x-3,y+width*1.4+4,width-52,28,16,HUD.PALE,0)
				tile.pressed.connect(_choose.bind(index,id))
			if index==0 and w.recruit_cost(k,id)<cost:
				_txt("断兵抵扣",0,width*.55,width,36,16,HUD.SUN,1,tile)
			if id==chosen: _mark(tile)
			if sold:
				ui.rect(0,0,width,width*1.4,Color("08162ab8"),EDGE,4,tile)
				_txt("本轮已售",0,width*.5,width,40,18,HUD.MUTED,1,tile)
			var py=y+width*1.4+4
			var px=x+width-45 if index==1 else mid-31
			ui.icon("coin",px,py+15,.59,HUD.GOLD,self)
			_txt(str(cost) if index==1 else "%d 金"%cost,px+12,py,53,28,16,HUD.PINK if p.gold<cost else HUD.SUN,0)
	_shop_detail()

func _offer_index(id):
	return 0 if w.cities[k].magic_stock[0].code==id else 1

func _shop_detail():
	var p=_player()
	var c=w.cities[k]
	var id=chosen
	var cost
	var sold=c.sold.has(id)
	var caption=""
	var title=""
	var sub=""
	var status=""
	var hint=""
	_plate(65,692,1310,117,Color("a08a5f"))
	ui.rect(404,714,1,73,Color("847555"),Color.TRANSPARENT,0,self)
	if shop==2:
		var spell=Spells.CARDS[id]
		cost=spell.price
		sold=c.magic_stock[_offer_index(id)].sold
		title=spell.name
		sub=spell.scope
		status="魔法手牌  %d / 4    ·    本轮限购 1 张"%p.spells.size()
		hint="布阵时拖至左侧触发格。"+spell.detail
		if p.spells.size()>=4: caption="魔法手牌已满"
	else:
		cost=Trade.price(w,id)
		if shop==1:
			title=Trade.title(id)
			sub="全军通用    ·    沿原兵种路线升一阶"
			var count=0
			for g in Trade.groups(w):
				if Trade.eligible(w,g,id): count+=1
			status="可用军团 %d 团    ·    已持有 %d 张"%[count,p.promotions.get(id,0)]
			if id=="T5": status+="    ·    本轮限购 1 张"
			hint="布阵时拖到亮起的己方军团，松手原位晋升。"
		else:
			var u=w.db.units[id]
			title=u.name
			sub="%d 阶    ·    %s    ·    %d 人"%[u.tier,u.role,u.count]
			status="兵牌持有  %d 张    ·    布阵时拖至己方空格"%p.hand.get(id,0)
			hint=u.skill
			var payable=w.recruit_cost(k,id)
			if payable<cost:
				hint="断兵招募  ·  原价 %d 金  ·  城池抵扣 %d 金  ·  实付 %d 金"%[cost,cost-payable,payable]
				cost=payable
			elif p.army.is_empty() and p.recovery.fallen.any(func(item): return w.Recovery.affordable(w,item)):
				hint="可在己城守备面板重建阵亡军团，优先抵扣补兵费。"
	if p.gold<cost: caption="缺 %d 金"%(cost-p.gold)
	if sold: caption="本轮已售"
	if not _present(): caption="须国王驻守己城"
	_txt(title,96,707,296,42,24,HUD.SUN,0,null,"title")
	_txt(sub,95,755,298,34,16,HUD.MUTED,0)
	_txt(status,443,709,633,40,19,MINT,0)
	_txt(hint,443,752,628,45,16,HUD.MUTED,0).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var buy=_purchase.bind(id,w.cycle) if caption=="" else Callable()
	ui.action("%d    购买"%cost if caption=="" else caption,1096,724,246,55,buy,"on","coin" if caption=="" else "",20,self).disabled=not buy.is_valid()

func _purchase(code,cycle):
	if code!=chosen or cycle!=w.cycle or not _present(): return
	match shop:
		0: _commit(w.buy.bind(k,code),"获得兵牌 · "+w.db.units[code].name)
		1: _commit(Trade.buy_promotion.bind(w,k,code),"获得"+Trade.title(code)+"卡")
		2: _commit(Trade.buy_magic.bind(w,k,_offer_index(code),code,cycle),"获得魔法 · "+Spells.CARDS[code].name)

func _commit(change:Callable,success:String):
	if not is_inside_tree() or w.turn!=w.player or not Trade.active(w): return
	var before=w.checkpoint()
	if not change.call():
		note="条件已变化，请重新选择"
	elif w.save():
		note=success
	else:
		w.rollback(before)
		note="保存失败，已撤销本次操作"
	_render()
