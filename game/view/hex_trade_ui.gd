extends Control

# Shared v3 city / field overlay. The map remains behind the scrim.
const HUD=preload("hud.gd")
const SpellFace=preload("spell_card.gd")
const Trade=preload("../core/map/hex_trade.gd")
const Spells=Trade.Spells
const Legion=Trade.Legion
const EDGE=Color("516c82")
const MINT=Color("83efd1")
const NAVY=Color("162b41")
const PAGES=["units","army","magic"]
const TABS=["城内商店","随军编队","魔法装配"]
static var textures={}

var app
var w
var ui
var k=-1
var page="units"
var shop=0
var chosen=""
var source=-1
var replace_slot=-1
var note=""
var card=""
var target=-1
var hand_tab=0
var hand_offset=0
var roster_page=0
var targets={}
var held=""
var origin=Vector2.ZERO
var ghost
var preview
var hover_id=-1

func open(game,city:int,section:String,focus_card:String=""):
	app=game
	w=app.w
	ui=app.ui
	k=city
	app.mode="hex_trade"
	ui.place(self,0,0,1440,900)
	if section=="army" and focus_card!="":
		chosen=focus_card
		shop=1 if focus_card in Trade.PRICES else 0
	_tab(section)

func _back():
	if not is_inside_tree(): return
	visible=false
	app.map_ui()

func _player():
	return w.parties[w.player]

func _present():
	return w.turn==w.player and Trade.stationed(w,k)

func _tab(section):
	var purchased=chosen if page=="units" else ""
	page=section
	if page=="units" and k<0: page="army"
	# A remote shop preview never changes which garrison the king can edit.
	if page!="units": k=_player().king
	chosen=""
	note=""
	source=-1
	replace_slot=-1
	target=-1
	card=""
	hand_offset=0
	hand_tab=0 if not _stock(_player().promotions).is_empty() else 1
	if page=="army" and purchased!="" and shop!=2:
		var stock=_stock(_player().hand if shop==0 else _player().promotions)
		if purchased in stock:
			card=purchased
			hand_tab=1-shop
			hand_offset=maxi(0,stock.find(card)-7)
	if page=="magic" and purchased in _player().spells:
		source=4+_player().spells.find(purchased)
	_render()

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
	held=""
	ghost=null
	hover_id=-1
	targets.clear()
	_clear(self)
	ui.rect(-2000,-1200,5440,3300,Color("051020aa"),Color.TRANSPARENT,0,self).mouse_filter=MOUSE_FILTER_STOP
	if page=="units":
		_plate(31,30,1378,807)
		ui.rect(40,41,1360,67,Color("07152887"),Color.TRANSPARENT,0,self)
		ui.icon("banner",79,73,.83,HUD.GOLD,self)
	else:
		_plate(42,22,1356,74)
		ui.icon("shield",86,59,1.5,HUD.GOLD,self)
	var c=w.cities[k] if k>=0 else {}
	if page=="units":
		_txt("%s  ·  %s"%[c.name,w.specialty(k)],116,44,276,57,27,HUD.SUN,0,null,"title")
		_txt("%d 级城池   /   %s"%[c.level,"国王驻守" if _present() else "商店预览"],397,48,244,51,17,HUD.MUTED,0)
	else:
		var title="野外行军" if c.is_empty() else "%s · %s  %d级"%[c.name,w.specialty(k),c.level]
		_txt(title,118,30,355,56,25,HUD.SUN,0,null,"title")
	for i in 3:
		if (k<0 or page=="units") and i==0: continue
		_act(TABS[i],(580 if page=="units" else 480)+144*i,52 if page=="units" else 38,135,42,_tab.bind(PAGES[i]),"on" if page==PAGES[i] else "plain")
	var hy=73 if page=="units" else 59
	ui.icon("coin",1110,hy,.95,HUD.GOLD,self)
	_txt("%d"%_player().gold,1133,hy-21,92,42,23,HUD.PALE,0,null,"number")
	_act("返回沙盘",1240,hy-21,132,42,_back)
	match page:
		"units": _shop()
		"army": _army()
		"magic": _magic()
	_txt(note,44,860,1352,34,16,HUD.SUN)

func _stock(inv):
	var ids=[]
	for code in inv:
		if inv[code]>0: ids.append(code)
	ids.sort()
	return ids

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
		hint=spell.detail
		if p.spells.size()>=4: caption="魔法手牌已满"
	else:
		cost=Trade.price(w,id)
		if shop==1:
			title=Trade.title(id)
			sub="全军通用    ·    沿原兵种路线升一阶"
			var count=0
			for g in Trade.groups(w):
				if Trade.eligible(w,g,id): count+=1
			status="可用军团  %d 团    ·    已持有 %d 张"%[count,p.promotions.get(id,0)]
			if id=="T5": status+="    ·    本轮限购 1 张"
			hint="买入后，在随军编队中拖至亮起的军团格，确认晋升。"
		else:
			var u=w.db.units[id]
			title=u.name
			sub="%d 阶    ·    %s    ·    %d 人"%[u.tier,u.role,u.count]
			status="兵牌持有  %d 张    ·    驻城可编入随军"%p.hand.get(id,0)
			hint=u.skill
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
	if page!="units" or code!=chosen or cycle!=w.cycle or not _present(): return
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

func _pair(old,u,y,parent,x=0):
	_image("badge%d"%old.tier,x+43,y,104,99,parent)
	_image("badge%d"%u.tier,x+243,y,104,99,parent)
	_txt("»",x+169,y+16,52,62,40,HUD.GOLD,1,parent)
	_txt(old.name,x+7,y+104,176,34,17,HUD.PALE,1,parent)
	_txt(u.name,x+207,y+104,176,34,17,MINT,1,parent)

func _army():
	var p=_player()
	var ids=_stock(p.promotions if hand_tab==0 else p.hand)
	if card not in ids:
		card=ids.front() if not ids.is_empty() else ""
		target=-1
	_plate(42,111,895,516)
	_plate(951,111,447,516)
	_plate(42,641,1356,213)
	var troops=Trade.groups(w)
	var pages=maxi(1,ceili(troops.size()/24.0))
	roster_page=clampi(roster_page,0,pages-1)
	_txt("随军 %d 团    ·    本城额外驻军 %d 团"%[p.army.size(),troops.size()-p.army.size()],69,120,539,43,17,HUD.ICE,0)
	if pages>1:
		_act("‹",727,121,47,34,_roster.bind(-1))
		_txt("%d / %d"%[roster_page+1,pages],776,121,85,34,16)
		_act("›",861,121,47,34,_roster.bind(1))
	# List actual groups only. The list does not assign combat slots.
	for i in 24:
		var x=66+(i%4)*214
		var y=170+floori(i/4.)*74
		var pos=24*roster_page+i
		if pos>=troops.size():
			ui.rect(x,y,204,65,Color("08172880"),Color("385066"),4,self)
			_txt("·",x,y,204,65,20,EDGE)
			continue
		var g=troops[pos]
		var u=w.db.units[g.code]
		var ok=hand_tab==0 and Trade.eligible(w,g,card)
		var box=ui.button("",x,y,204,65,_select_group.bind(g.id),Color("1a534f") if ok else NAVY,HUD.PALE,15,self)
		box.tooltip_text="%s  #%d\n%s"%["驻军" if g.kind=="extra" else "随军",g.id,u.skill]
		_image("badge%d"%u.tier,8,12,43,42,box)
		_txt(u.name,57,4,140,29,16,MINT if ok else HUD.PALE,0,box)
		_txt("%s %d/%d"%["驻" if g.kind=="extra" else "军",g.hp.size(),u.count],57,31,79,26,14,HUD.MUTED,0,box)
		ui.rect(137,41,55,5,HUD.INK,Color.TRANSPARENT,2,box)
		ui.rect(137,41,55.0*Legion.health(g)/(u.count*u.hp),5,MINT,Color.TRANSPARENT,2,box)
		if ok and target==g.id: _mark(box)
		targets[g.id]=box
	_act("晋升卡",68,669,113,42,_hand.bind(0),"on" if hand_tab==0 else "plain")
	_act("兵牌",187,669,105,42,_hand.bind(1),"on" if hand_tab==1 else "plain")
	_txt("拖至亮起的军团格" if hand_tab==0 else "选择兵牌，编入随军",67,738,240,39,17,HUD.PALE,0)
	_txt("确认后消耗一张卡" if hand_tab==0 else "须国王驻守己城",67,778,240,37,15,HUD.MUTED,0)
	hand_offset=clampi(hand_offset,0,maxi(0,ids.size()-8))
	if ids.size()>8:
		_act("‹",302,715,35,52,_shift.bind(-1))
		_act("›",1342,715,35,52,_shift.bind(1))
	if ids.is_empty():
		_txt("尚未持有晋升卡" if hand_tab==0 else "尚未持有兵牌",344,704,959,67,19,HUD.MUTED)
	for i in mini(8,ids.size()):
		var id=ids[hand_offset+i]
		var x=353+i*123 if hand_tab!=0 else 368+i*178
		if hand_tab==0:
			var tile=_promotion(id,x,662,106,p.promotions[id],card==id)
			tile.button_down.connect(_hold.bind(id))
			_txt(Trade.title(id),x-7,811,120,30,15)
		else:
			var tile=ui.card(w.db.units[id],p.hand[id],x,662,106,self)
			tile.pressed.connect(_pick.bind(id))
			if id==card: _mark(tile)
	preview=ui.place(Control.new(),979,132,390,468,self)
	_preview(target)

func _roster(move):
	var pages=maxi(1,ceili(Trade.groups(w).size()/24.0))
	roster_page=posmod(roster_page+move,pages)
	target=-1
	_render()

func _shift(move):
	hand_offset+=move
	_render()

func _hand(which):
	hand_tab=which
	hand_offset=0
	_pick("")

func _pick(id):
	card=id
	target=-1
	note=""
	_render()

func _select_group(gid):
	for g in Trade.groups(w):
		if g.id!=gid: continue
		if hand_tab==0 and Trade.eligible(w,g,card):
			target=gid
			note=""
		else:
			target=-1
			note="请先选中与该军团下一阶匹配的晋升卡"
		break
	_render()

func _preview(gid):
	_clear(preview)
	if card=="":
		_txt("暂无可用卡牌",0,165,390,46,23,HUD.SUN,1,preview)
		_txt("前往己方城池购买兵牌或晋升卡",0,237,390,37,16,HUD.MUTED,1,preview)
		return
	if hand_tab==1:
		var u=w.db.units[card]
		_txt("编入随军",0,7,390,45,25,HUD.SUN,1,preview,"title")
		_txt("%s    ·    %d 人"%[u.name,u.count],0,98,390,40,21,MINT,1,preview)
		_txt(u.skill,22,153,346,106,17,HUD.PALE,1,preview).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		_txt("兵牌将转为一支独立的现役军团",0,313,390,42,16,HUD.MUTED,1,preview)
		var enlist=_enlist.bind(card) if _present() else Callable()
		_act("编入随军" if _present() else "须国王驻守己城",27,405,336,50,enlist,"on",18,preview)
		return
	var count=0
	var current=null
	for g in Trade.groups(w):
		if Trade.eligible(w,g,card):
			count+=1
			if g.id==gid: current=g
	_txt(Trade.title(card),0,0,390,39,22,HUD.SUN,1,preview,"title")
	if current==null:
		var tier=int(card[1])
		_pair({tier=tier-1,name="一二三四五"[tier-2]+"阶军团"},{tier=tier,name="一二三四五"[tier-1]+"阶军团"},58,preview)
		_txt("可晋升 %d 团"%count,0,230,390,45,21,MINT,1,preview)
		_txt("选择亮起的军团，查看晋升效果" if count else "没有能升到该阶的军团",0,290,390,45,17,HUD.MUTED,1,preview)
		_txt("全军通用   ·   每次升一阶",0,373,390,41,16,HUD.ICE,1,preview)
		return
	var old=w.db.units[current.code]
	var promoted=w.db.units[old.next]
	_pair(old,promoted,58,preview)
	var health=Trade.promoted_hp(w,current)
	var a="%d 人"%current.hp.size()
	var b="%d 人"%health.size()
	var before="%.1f%%"%(100.0*Legion.health(current)/(old.count*old.hp))
	var after="%.1f%%"%(100.0*Legion.health({hp=health})/(promoted.count*promoted.hp))
	var rows=[["人数",a,b],["总生命",before,after],["主动技",old.active.name,promoted.active.name]]
	for i in 3:
		var y=208+i*43
		_txt(rows[i][0],5,y,70,36,16,HUD.MUTED,0,preview)
		_txt(rows[i][1],76,y,129,36,16,HUD.PALE,1,preview)
		_txt("»",203,y,31,36,21,HUD.GOLD,1,preview)
		_txt(rows[i][2],235,y,150,36,16,MINT,1,preview)
	_txt("可晋升 %d 团    ·    %s"%[count,"保留生命比例，最低一半" if w.duel else "晋升后补满"],0,351,390,34,15,HUD.ICE,1,preview)
	_act("确认晋升   ·   消耗 1 张",27,405,336,50,_promote.bind(card,gid),"on",18,preview)

func _enlist(id):
	if page!="army" or hand_tab!=1 or card!=id or not _present(): return
	_commit(Trade.enlist.bind(w,k,id),"已编入随军 · "+w.db.units[id].name)

func _promote(id,gid):
	if page!="army" or hand_tab!=0 or card!=id or gid!=target: return
	target=-1
	_commit(Trade.promote.bind(w,id,gid),Trade.title(id)+"完成")

func _hold(id):
	held=id
	origin=get_local_mouse_position()

func _input(event):
	if not visible or app.mode!="hex_trade": return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if held!="": _render()
		else: _back()
		return
	if held=="": return
	var pos=get_local_mouse_position()
	if event is InputEventMouseMotion:
		if ghost==null:
			if pos.distance_to(origin)<6: return
			var id=held
			_pick(id)
			held=id
			ghost=ui.place(Control.new(),0,0,90,126,self)
			ghost.mouse_filter=MOUSE_FILTER_IGNORE
			ghost.modulate.a=.78
			_image(held,0,0,90,126,ghost)
		ghost.position=pos+Vector2(14,10)
		var gid=_under_pointer(pos)
		if hover_id!=gid:
			hover_id=gid
			_preview(gid)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
		var id=held
		held=""
		var gid=_under_pointer(pos)
		get_viewport().set_input_as_handled()
		if ghost==null: _pick(id)
		elif gid<0: _render()
		else: _select_group(gid)

func _under_pointer(pos):
	for gid in targets:
		if targets[gid].get_rect().has_point(pos): return gid
	return -1

func _magic():
	var p=_player()
	var unlocked=w.open_slots(w.player)
	_plate(42,111,1356,743)
	_txt("自动施法    ·    已解锁 %d / 4"%unlocked,84,130,720,40,21,HUD.SUN,0)
	_txt("己方最高城级每升一级，解锁一个施法位",80,175,771,33,16,HUD.MUTED,0)
	_txt("魔法手牌    ·    %d / 4"%p.spells.size(),84,516,700,39,21,HUD.SUN,0)
	for i in 4:
		var x=99+214*i
		var slot=p.spell_slots[i]
		var col=HUD.SUN if i<unlocked else HUD.MUTED
		_txt("%d    ·    %s"%[i+1,Spells.TIMES[i]],x,219,160,39,18,col)
		if i>=unlocked:
			_act("%d 级城解锁"%(i+2),x,266,160,224,Callable())
		elif slot=="":
			_act("空位",x,266,160,224,_arrange.bind(i),"on" if source>=0 else "plain")
		else:
			_spell(slot,x,266,160,false,i==source or i==replace_slot,_arrange.bind(i))
		if i<p.spells.size():
			_spell(p.spells[i],x,572,160,false,source==4+i,_select_spell.bind(i+4))
		else: ui.rect(x,572,160,224,Color("0c1929a6"),EDGE,4,self)
	_plate(961,156,398,640,EDGE)
	if source<0:
		_txt("魔法装配",980,226,360,57,27,HUD.SUN,1,null,"title")
		_txt("选择一张手牌，再点上方的施法位。\n已装配的魔法也可互换位置。",980,335,360,105,17)
		_txt("已装配的魔法可在多场战斗中使用",978,510,364,46,16,MINT)
		return
	var code=p.spell_slots[source] if source<4 else p.spells[source-4]
	var spell=Spells.CARDS[code]
	_txt(spell.name,980,200,360,48,25,HUD.SUN,1,null,"title")
	_txt(spell.detail,985,275,350,110,17).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_txt(Spells.AIM_TEXT[code],985,391,350,88,16,HUD.MUTED).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if replace_slot>=0:
		var lost=Spells.CARDS[p.spell_slots[replace_slot]].name
		_txt("替换将永久失去「%s」"%lost,975,517,370,52,17,HUD.PINK)
		_act("确认替换",1014,603,292,47,_arrange.bind(replace_slot,true),"danger")
	else:
		_txt("点选目标施法位",980,553,360,54,18,MINT)
	_act("取消选择",1014,681,292,45,_select_spell.bind(-1))

func _select_spell(index):
	note=""
	source=index
	replace_slot=-1
	_render()

func _arrange(dest,confirmed=false):
	if w.turn!=w.player or page!="magic" or not Trade.active(w): return
	var slot=_player().spell_slots[dest]
	if source<0:
		if slot!="": _select_spell(dest)
		return
	if source==dest:
		_select_spell(-1)
		return
	if source>=4 and slot!="" and not (confirmed and replace_slot==dest):
		replace_slot=dest
		_render()
		return
	note="装配已保存" if w.arrange_spell(source,dest,confirmed) else "未能保存，原装配保持不变"
	source=-1
	replace_slot=-1
	_render()
