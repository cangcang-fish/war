extends Node3D

const Campaign=preload("core/campaign.gd")
const Board=preload("core/board.gd")
const Legion=preload("core/legion.gd")
const HUD=preload("view/hud.gd")
const INK=HUD.INK
const GOLD=HUD.GOLD
const ICE=HUD.ICE
const PINK=HUD.PINK
const MUTED=HUD.MUTED
const ACTIVE=Color("17615e")

var w=Campaign.new()
var b=Board.new()
var atlas=preload("view/atlas.gd").new()
var return_mode=""
var default_preset=preload("core/catalog.gd").new().profile
var new_preset=default_preset
var field=preload("view/field.gd").new()
var ui=HUD.new()
var portraits=preload("view/portraits.gd").new()
var observed=-1
var mode=""
var training=true
var stress=false
var accumulator=0.0
var info
var result
var hint
var pause_btn
var hp_btn
var labels={}
var card=""
var origin=-1
var hover=-1
var expected=-1
var marker
var selected=0
var tab=0
var processed=-1
var after=0.0


func _ready():
	add_child(field)
	add_child(portraits)
	add_child(ui)
	add_child(atlas)
	atlas.closed.connect(close_atlas)
	w.autosave=true
	exercise(false)
	if "--verify-package" in OS.get_cmdline_user_args():
		verify_package.call_deferred()

# Headless release verification. No save or game state is written to user data.
func verify_package():
	set_process(false)
	var ok=b.db.units.size()==112 and b.counts==[50,50] and field.models.used.size()==100
	var count=0
	for code in b.db.units:
		if code.length()!=3: continue
		if not field.models.prepare(code):
			ok=false
			continue
		var view=field.models.borrow(code)
		if not view:
			ok=false
			continue
		field.models.used[-1]=view
		field.models.release(-1)
		count+=1
	var match_board=Board.new()
	for profile in ["original",default_preset]:
		if not match_board.db.select(profile):
			ok=false
			continue
		match_board.setup([match_board.make_group("H11")],[match_board.make_group("O31")],{})
		if not match_board.begin(): ok=false
		for i in 6000:
			if match_board.winner>=0: break
			match_board.step()
		if match_board.winner<0: ok=false
	var clean=Campaign.new()
	clean.start(0,4733)
	if clean.cities.size()!=20 or clean.parties[0].gold!=420 or not clean.invade(1) or not clean.resolve_ai(): ok=false
	if ok and count==108:
		print("PACKAGE_OK profile=",default_preset," units=",count," buy_start=420")
		get_tree().quit(0)
	else:
		printerr("PACKAGE_FAILED models=",count)
		get_tree().quit(3)

func open_atlas():
	if b.dragging: return
	return_mode=mode
	mode="atlas"
	var catalog=b.db if return_mode=="battle" else w.db
	if return_mode=="menu": catalog=preload("core/catalog.gd").new(new_preset)
	atlas.open(field,ui,catalog)

func close_atlas():
	if return_mode=="battle": battle_ui()
	elif return_mode=="map":
		field.hide()
		map_ui()
	else: menu()

func exercise(large,formation=false):
	training=true
	stress=large
	if b==w.b: b=Board.new()
	if b.db.profile!=new_preset: b.db.select(new_preset)
	var left=[]
	var right=[]
	for j in (5 if large else 1):
		for code in b.db.rules.left: left.append(b.make_group(code))
	if large:
		for i in 18: right.append(b.make_group(("O31" if i%2 else "O51") if i<16 else "U31"))
	else:
		for code in b.db.rules.right: right.append(b.make_group(code))
	b.setup(left,right,{"H11":3,"H22":2,"H42":2,"O22":1,"O11":1,"E11":2,"U51":1})
	if not formation: b.begin()
	field.detailed=not large
	battle_ui()

func battle_ui():
	mode="battle"
	card=""
	origin=-1
	hover=-1
	observed=-1
	b.dragging=false
	accumulator=0
	processed=-1
	after=0.0
	field.show()
	field.models.clear()
	field.highlight=-1
	ui.clean()
	labels.clear()
	ui.rect(0,0,1440,74,INK,Color("4b534d"),0)
	ui.rect(0,732,1440,168,INK,Color("475867"),0)
	var title=("演武 · "+("原案" if b.db.profile=="original" else "初版")) if training else w.cities[w.attack.city].name
	ui.label("军团征战",16,4,166,42,28,GOLD)
	ui.label(title,16,43,166,23,15,MUTED)
	info=ui.label("",194,10,538,51,22,ICE)
	pause_btn=ui.button("暂停",753,15,90,43,toggle_pause)
	for i in 3:
		var value=[0.5,1,2][i]
		ui.button(str(value)+"×",850+i*66,15,60,43,set_speed.bind(value))
	ui.button("方块" if field.detailed else "模型",1055,15,83,43,toggle_model)
	if training:
		ui.button("布阵",1146,15,75,43,exercise.bind(false,true))
		ui.button("百人" if stress else "五百人",1228,15,91,43,exercise.bind(not stress))
		ui.button("沙盘",1326,15,96,43,menu,ACTIVE,GOLD)
	else:
		ui.label("第 %d 轮"%w.cycle,1148,15,118,43,18,GOLD)
		ui.button("快速结算",1268,15,148,43,fast_forward)
	for k in 54:
		var at=ui.cell_center(k)
		var text=ui.label("",at.x-56,at.y-49,112,24,14,ICE if k>=48 or k%8<4 else PINK)
		text.add_theme_stylebox_override("normal",ui.frame(Color("bc0d1c27")))
		labels[k]=text
	marker=ui.rect(0,0,118,106,Color("4025ccff"),ICE)
	marker.hide()
	ui.label("增 援",19,755,125,38,24,GOLD)
	hp_btn=ui.button("血条 开 · H" if field.health_bars else "血条 关 · H",21,795,118,32,toggle_vitals,Color("1c3a4e"),MUTED,14)
	ui.button("兵种图鉴",21,835,118,41,open_atlas,Color("1c3a4e"),ICE,17)
	var cards=ui.list_area(154,752,1064,135,false)
	var index=0
	for code in b.hand:
		if b.hand[code]<=0: continue
		var u=b.db.units[code]
		var btn=ui.button("",index*150,0,141,107,Callable(),Color("203c56"),HUD.PALE,17,cards)
		if not portraits.attach(btn,code,field.models,3,3,68):
			ui.label(code,5,5,66,61,18,ICE,1,btn)
		var rank_color=GOLD if u.tier>=4 else ICE
		ui.label(["Ⅰ","Ⅱ","Ⅲ","Ⅳ","Ⅴ"][int(u.tier)-1]+"  ×"+str(int(b.hand[code])),68,7,68,33,17,rank_color,1,btn)
		ui.label("%d 人"%u.count,68,38,68,26,15,MUTED,1,btn)
		for rank in int(u.tier):
			ui.rect(10+rank*24,71,20,3,rank_color,Color.TRANSPARENT,0,btn)
		ui.label(u.name,4,74,133,30,17,HUD.PALE,1,btn)
		btn.tooltip_text=u.skill+"\n"+u.behavior+"\n生命 %d　攻击 %.2f　射程 %.2f"%[u.hp,u.atk,u.range]
		btn.button_down.connect(start_drag.bind(code))
		index+=1
	cards.custom_minimum_size.x=maxi(1,index*150)
	if index==0: ui.label("暂无手牌",170,777,350,40,20,MUTED)
	hint=ui.label("",155,868,1060,28,16,GOLD)
	if not b.running:
		ui.button("开 战",1235,761,178,62,begin,ACTIVE,GOLD,22)
		if not training:
			if not w.attack.reverse: ui.button("返回整备",1235,832,178,40,cancel_orders)
			elif not b.groups.any(func(g): return g.team==0 and g.kind!="king"):
				ui.button("放弃守城",1235,832,178,40,concede)
	elif training: ui.button("重新演武",1236,776,174,55,exercise.bind(stress),ACTIVE,GOLD)
	else: ui.label("空格键暂停",1235,777,172,50,17,MUTED)
	result=ui.label("",31,370,126,117,20,GOLD)
	result.add_theme_stylebox_override("normal",ui.frame(Color("e4122332"),GOLD))
	result.hide()
	refresh_battle()

func toggle_model():
	field.detailed=not field.detailed
	battle_ui()

func toggle_vitals():
	field.health_bars=not field.health_bars
	hp_btn.text="血条 开 · H" if field.health_bars else "血条 关 · H"
	field.sync(b,after)

func set_speed(value):
	b.speed=value
	update_info()

func toggle_pause():
	if b.running and b.winner<0: b.paused=not b.paused
	update_info()

func update_info():
	pause_btn.text="继续" if b.paused else "暂停"
	info.text="我方  %d     /     敌军  %d       %02d:%02d    %s"%[b.counts[0],b.counts[1],int(b.tick*b.dt/60),int(b.tick*b.dt)%60,("布阵" if not b.running else ("暂停" if b.paused else str(b.rate())+"×"))]

func update_observation():
	if b.dragging: return
	var g=b.slots.get(observed)
	field.highlight=g.id if g else -1
	if g:
		var u=b.db.units[g.code]
		var place="备 %d"%(observed-47) if observed>=48 else char(65+observed%8)+str(1+(observed>>3))
		var advance=""
		if g.kind=="king": advance="国王锁格"
		elif g.kind=="fixed": advance="固定守军"
		elif u.next=="": advance="满阶"
		else: advance="经验 %d/%d → %s"%[g.xp,u.tier+1,b.db.units[u.next].name]
		hint.text="%s  ·  %s  %d/%d 人  ·  %s  ·  %s"%[place,u.name,g.live,u.count,advance,u.skill]
	else:
		hint.text=("拖动军团换位，拖牌到空格或备战列" if not b.running else "悬停格位追踪军团  ·  拖牌增援  ·  替换的旧团战后离队  ·  空格暂停")+"    候补  +%d / +%d"%[b.queues[0].size(),b.queues[1].size()]

func observe(k):
	if k==observed: return
	observed=k
	update_observation()
	field.sync(b)

func refresh_battle():
	update_observation()
	field.sync(b)
	update_info()
	var plan={} if b.running else b.reserve_plan()
	for k in labels:
		var node=labels[k]
		var g=b.slots.get(k)
		node.visible=g!=null or k>=48 or not b.running
		if g:
			node.text="%s %d/%d"%[b.db.units[g.code].name,g.live,b.db.units[g.code].count]
			if plan.has(k): node.text+=" → "+char(65+plan[k]%8)+str((plan[k]>>3)+1)
		elif k>=48: node.text="备 %d"%(k-47)
		else: node.text="过渡" if k%8==4 else char(65+k%8)+str((k>>3)+1)
	if b.winner>=0 and not result.visible:
		result.text=["我方胜利","敌军胜利","双方同灭"][b.winner]+"\n%.1f 秒"%(b.tick*b.dt)
		result.show()
		field.highlight=-1
		b.dragging=false
		marker.hide()
		if not training: ui.button("战后结算",1230,770,184,62,finish,ACTIVE,GOLD)

func begin():
	if b.begin(): battle_ui()
	else: hint.text="至少部署一个普通军团才能开战"

func start_drag(code):
	if b.winner>=0: return
	b.dragging=true
	card=code
	observed=-1
	field.highlight=-1
	hover=-1
	expected=-1

func point(k):
	if k==hover: return
	hover=k
	expected=b.owner(k)
	field.highlight=expected if b.legal(k) else -1
	field.sync(b)
	marker.visible=b.legal(k)
	if marker.visible:
		marker.position=ui.cell_center(k)-Vector2(59,53)
		var warn=expected>=0 and card!=""
		marker.add_theme_stylebox_override("panel",ui.frame(Color("44ffbc55") if warn else Color("5025ccff"),GOLD if warn else ICE))
		if card!="":
			var action="松手投放"
			if warn:
				if k>=48: action="备战位已占用"
				elif b.slots[k].kind=="king": action="国王位置锁定"
				elif not b.running: action="布阵时请先移开原军团"
				else: action="替换 %s（剩余 %d 人），旧团战后移除"%[b.db.units[b.slots[k].code].name,b.slots[k].live]
			elif k>=48:
				var closest=b.reserve_plan(k).get(k,-1)
				if closest>=0: action="预计补位到 "+char(65+closest%8)+str((closest>>3)+1)
			hint.text=b.db.units[card].name+"  ·  "+action
	else: hint.text="此处不可部署"

func _input(event):
	if mode=="atlas":
		atlas.handle(event)
		return
	if mode!="battle": return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_SPACE: toggle_pause()
		if event.keycode==KEY_H: toggle_vitals()
		if event.keycode==KEY_F:
			field.show_effects=not field.show_effects
			field.sync(b,after)
		if event.keycode==KEY_ESCAPE and b.dragging: battle_ui()
	if event is InputEventMouseMotion:
		if b.dragging: point(ui.slot_at(event.position))
		elif b.winner<0: observe(ui.slot_at(event.position))
	if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT: return
	var k=ui.slot_at(event.position)
	if event.pressed:
		if not b.running and b.legal(k) and b.slots.has(k):
			origin=k
			start_drag("")
			point(k)
	elif b.dragging:
		get_viewport().set_input_as_handled()
		point(k)
		var ok=b.swap(origin,k) if card=="" else b.drop(card,k,expected)
		b.dragging=false
		var stale=b.owner(k)!=expected
		if ok: battle_ui()
		else:
			field.highlight=-1
			field.sync(b)
			marker.hide()
			hint.text="目标已变化" if stale else "已取消部署"
			origin=-1
			card=""
			hover=-1

func _process(delta):
	if mode=="atlas":
		atlas.advance(delta)
		return
	if mode=="ai":
		run_ai()
		return
	if mode=="resolving":
		var start=Time.get_ticks_msec()
		while b.winner<0 and Time.get_ticks_msec()-start<15: b.step()
		info.text="正在模拟战斗   %.1f 秒"%(b.tick*b.dt)
		if b.winner>=0: finish()
		return
	if mode!="battle": return
	if b.winner>=0 and processed==b.tick:
		if after<1.5:
			after+=delta
			field.sync(b,after)
		return
	accumulator+=delta*b.rate()
	var steps=0
	while accumulator>=b.dt and steps<6 and b.winner<0:
		accumulator-=b.dt
		b.step()
		steps+=1
	if processed!=b.tick:
		refresh_battle()
		processed=b.tick

func fast_forward():
	if not b.running and not b.begin():
		hint.text="至少部署一个普通军团才能开战"
		return
	resolving()

func resolving():
	mode="resolving"
	ui.clean()
	ui.rect(469,370,502,140,INK,GOLD)
	info=ui.label("战斗结算中",470,385,500,110,24,GOLD)

func cancel_orders():
	if w.retreat_from_formation(): proceed()

func concede():
	if b.running or b.groups.any(func(g): return g.team==0 and g.kind!="king"): return
	b.winner=1
	finish()

func finish():
	if not w.finish(): return
	if w.turn!=w.player: w.next()
	proceed()

func menu():
	field.models.clear()
	field.hide()
	mode="menu"
	ui.clean()
	ui.rect(0,0,1440,900,INK)
	ui.label("军 团 征 战",0,135,1440,96,52,GOLD)
	ui.label("四方起兵    /    二十城归一",0,230,1440,55,22,MUTED)
	for i in 4:
		var code=w.cfg.codes[i]+"K"
		ui.button(w.cfg.races[i]+"\n"+w.db.units[code].name+"\n"+w.cfg.cities[int(w.cfg.start[i])],184+i*272,361,248,182,choose_side.bind(i),HUD.SHADES[i],HUD.PALE,24)
	ui.label("选择势力开始战役。数值切换适用于新战役、演武和图鉴，继续战役沿用存档设置。",0,542,1440,45,17,MUTED)
	var preset_name="原始策划" if new_preset=="original" else "第一版平衡"
	ui.button("当前数值   ·   "+preset_name,525,594,390,43,toggle_preset,Color("1e3647"),ICE,17)
	ui.button("军团图鉴",590,751,260,56,open_atlas)
	ui.button("返回演武",457,655,245,60,exercise.bind(false))
	ui.button("继续战役",738,655,245,60,resume,ACTIVE,GOLD)

func toggle_preset():
	new_preset="original" if new_preset!= "original" else default_preset
	menu()

func choose_side(side):
	if not FileAccess.file_exists("user://campaign.json") and not FileAccess.file_exists("user://campaign.bak"):
		new_game(side)
		return
	mode="confirm"
	ui.clean()
	ui.rect(0,0,1440,900,INK)
	ui.label("以"+w.cfg.races[side]+"开启新战役",200,264,1040,78,34,GOLD)
	ui.label("开始后会覆盖当前的自动存档。",200,360,1040,48,21,HUD.PALE)
	ui.button("返回选王",470,469,231,58,menu)
	ui.button("确认新战役",738,469,231,58,new_game.bind(side),ACTIVE,GOLD)

func new_game(side):
	w=Campaign.new()
	if not w.configure(new_preset): return
	w.autosave=true
	w.start(side,randi_range(1,1073741823))
	w.save()
	proceed()

func resume():
	if not w.restore():
		ui.label("暂无可用存档",530,825,380,40,17,PINK)
		return
	b=w.b
	training=false
	if w.pending_city>=0 and w.pending_city<w.cities.size() and w.invade(w.pending_city):
		if w.turn==w.player or w.attack.reverse:
			field.detailed=true
			battle_ui()
		else:
			if not b.begin(): b.winner=1
			resolving()
	else: proceed()

func proceed():
	field.models.clear()
	b=w.b
	training=false
	field.hide()
	ui.clean()
	if w.ended>=0:
		mode="end"
		ui.rect(0,0,1440,900,INK)
		ui.label("统一 %d 城"%w.cities.size() if w.ended==w.player else "王国覆灭",0,225,1440,100,48,GOLD)
		var history=w.parties[w.player].ledger
		ui.label("第 %d 轮    /    攻下 %d 城次    /    守住 %d 次进攻    /    补给耗费 %d 金"%[w.cycle,history.conquests,history.holds,history.supply],34,350,1372,64,21,HUD.PALE)
		ui.button("返回选王",590,510,260,60,menu,ACTIVE,GOLD)
		if not w.last_report.is_empty(): ui.button("最后一战",590,592,260,51,show_report)
	elif w.turn==w.player:
		selected=w.parties[w.player].king
		tab=0
		map_ui()
	else:
		mode="ai"
		info=ui.label(w.cfg.races[w.turn]+" 正在行动",0,380,1440,100,30,GOLD)

func run_ai():
	var invite=w.invitation()
	if invite==w.player:
		mode="invite"
		info.text=w.cfg.races[w.turn]+" 邀请你结盟"
		ui.button("同意",487,510,210,60,answer.bind(true),ACTIVE,GOLD)
		ui.button("拒绝",743,510,210,60,answer.bind(false))
		return
	if invite>=0: w.pact(invite)
	if w.ai_action():
		if w.attack.reverse:
			field.detailed=true
			battle_ui()
		else:
			if not b.begin(): b.winner=1
			resolving()
	else:
		w.next()
		proceed()

func answer(yes):
	if yes: w.pact(w.player)
	else: w.parties[w.turn].invited=true
	proceed()

func map_ui():
	mode="map"
	ui.clean()
	w.save()
	var p=w.parties[w.player]
	var c=w.cities[selected]
	ui.rect(0,0,1440,900,INK)
	ui.rect(0,0,1440,86,Color("152a3e"))
	ui.label("军团征战",24,10,170,65,29,GOLD)
	ui.label("第 %d 轮    ·    %s      城池 %d / %d      金币 %d      行动点 %d / 2"%[w.cycle,w.cfg.races[w.player],w.lands(w.player).size(),w.cities.size(),p.gold,p.ap],212,12,805,58,21,HUD.PALE,0)
	ui.button("收支",832,20,107,46,show_ledger)
	ui.button("图鉴",953,20,115,46,open_atlas)
	ui.button("选王",1080,20,118,46,menu)
	ui.button("结束回合" if p.counter<0 else "放弃反攻",1210,19,200,48,end_turn,ACTIVE,GOLD,20)
	for i in 4:
		var title=w.cfg.races[i]+"  "+str(w.lands(i).size())+" 城"
		if w.parties[i].out: title+="  出局"
		elif i==w.player: title+="  我方"
		elif i==p.ally: title+="  解盟"
		else: title+="  结盟"
		ui.button(title,29+i*208,111,197,43,diplomacy.bind(i),HUD.SHADES[i],HUD.PALE,17)
	for y in 4: ui.rect(100,234+132*y,680,4,Color("675d49"))
	for x in 5: ui.rect(107+x*166,231,4,404,Color("675d49"))
	for city in w.cities:
		var k=city.id
		var ruler=w.cfg.races[city.owner] if city.owner>=0 else "中立"
		var king=city.owner>=0 and w.parties[city.owner].king==k
		var name=city.name+"  "+str(int(city.level))+"级"
		var line=("王 · " if king else "")+ruler+"   "+str(w.defense(city).size())+" 团"
		var price="军力 %d"%roundi(w.power(w.defense(city)))
		if k==selected: name="〈"+name+"〉"
		var color=HUD.SHADES[city.owner] if city.owner>=0 else Color("334354")
		var button=ui.button(name+"\n"+line+"\n"+price,32+k%5*166,188+(k/5)*132,151,95,select.bind(k,0),color,GOLD if selected==k else HUD.PALE,16)
		button.tooltip_text="%s兵源   %s统治\n国王与未打出的手牌不计入军力"%[w.cfg.races[city.local],ruler]
	ui.rect(28,717,823,157,Color("142638"))
	ui.label("战报    ·    "+("仅可反攻末城" if p.counter>=0 else "点击城市查看驻军，沿横竖道路行军"),45,723,786,38,17,GOLD,0)
	if not w.last_report.is_empty(): ui.button("查看上场战损",671,731,162,42,show_report,ACTIVE,GOLD,16)
	for i in mini(3,w.logbook.size()): ui.label(w.logbook[i],47,765+i*31,607,30,16,MUTED,0)
	if w.last_save_error!="": ui.label(w.last_save_error,525,833,310,29,17,PINK,2)
	ui.rect(874,109,538,765,Color("142638"),Color("40576b"))
	ui.label(c.name+"   "+str(int(c.level))+" 级    /    "+w.cfg.races[c.local]+" 兵源",894,121,498,53,23,GOLD)
	var own=c.owner==w.player
	if own:
		var can_walk=selected in w.neighbors(p.king) and p.ap>=1
		var walk="行军  1 点" if can_walk else ("国王驻地" if selected==p.king else ("行动点不足" if p.ap<1 else "非相邻城"))
		ui.button(walk,896,183,150,45,march).disabled=not can_walk
		var fee=w.cfg.upgrade[c.level] if c.level<5 else 0
		var up="已满级" if not fee else ("本轮已升级" if c.up==w.cycle else "升级  %d 金"%fee)
		ui.button(up,1056,183,167,45,upgrade).disabled=fee==0 or p.gold<fee or c.up==w.cycle
		var total=0
		for g in w.defense(c):
			if g.kind!="fixed": total+=Legion.cost(g,w.db)
		ui.button("全补 %d 金"%total if total else "无需补给",1233,183,158,45,supply_all).disabled=total<=0 or total>p.gold
	else:
		var reason=""
		if p.counter>=0 and p.counter!=selected: reason="仅可反攻 "+w.cities[p.counter].name
		elif p.ap<2: reason="本回合行动点不足"
		elif c.owner>=0 and c.owner==p.ally: reason="盟友城池  ·  解盟后可攻打"
		elif p.counter<0 and not selected in w.neighbors(p.king): reason="沿道路移动至相邻己城后再出兵"
		elif p.army.is_empty() and w.cards(p)==0: reason="至少需要一支随军或一张手牌"
		var caption="反攻末城" if p.counter>=0 else "出兵攻城   2 点"
		var atk=ui.button(caption if reason.is_empty() else reason,896,183,495,45,invade,ACTIVE,GOLD)
		atk.disabled=not reason.is_empty()
		atk.tooltip_text="当前随军军力 %d  ·  城内可见军力 %d\n双方均可用全局手牌增援"%[roundi(w.power(p.army)),roundi(w.power(w.defense(c)))]
	for i in 3:
		ui.button(["部队","招募","手牌"][i],896+i*167,245,160,45,select.bind(selected,i),ACTIVE if tab==i else Color("233e54"))
	var content=ui.list_area(895,305,500,545)
	var row=0
	if tab==0:
		for g in w.defense(c):
			var u=w.db.units[g.code]
			var kind={"army":"随军","fixed":"守军","extra":"驻军"}[g.kind]
			ui.label(kind+"   "+u.name+"   %d/%d"%[g.hp.size(),u.count],0,row,261,35,17,HUD.PALE,0,content)
			ui.label("生命 %d     经验 %d"%[Legion.health(g),g.xp],0,row+31,255,29,14,MUTED,0,content)
			if own and g.kind!="fixed":
				ui.button("补给 %d"%Legion.cost(g,w.db),260,row+6,109,46,supply.bind([g]),Color("234c55"),GOLD,16,content)
				if p.king==selected: ui.button("驻扎" if g.kind=="army" else "随军",377,row+6,99,46,transfer.bind(g),Color("274460"),HUD.PALE,16,content)
			row+=69
	else:
		for u in w.db.units.values():
			if u.tier==0: continue
			if tab==1 and (u.id[0]!=w.cfg.codes[c.local] or u.tier>c.level): continue
			if tab==2 and p.hand.get(u.id,0)<=0: continue
			var title="%s  ·  %d阶  ·  %d人"%[u.name,u.tier,u.count]
			if tab==2: title+="  × %d"%p.hand[u.id]
			var line=ui.label(title,0,row,301,34,17,HUD.PALE,0,content)
			line.tooltip_text=u.behavior
			ui.label(u.skill,0,row+33,438,31,14,MUTED,0,content)
			if own:
				var sold=tab==1 and c.sold.has(u.id)
				var text=("本轮已售" if sold else "购买 %d"%u.price) if tab==1 else "驻防"
				var purchase=ui.button(text,314,row,159,36,recruit.bind(u.id),Color("234c55"),GOLD,16,content)
				purchase.disabled=sold or (tab==1 and p.gold<u.price)
				purchase.tooltip_text=u.behavior
			row+=73
	if row==0: ui.label("暂无记录",0,34,474,40,18,MUTED,1,content)
	content.custom_minimum_size.y=maxi(100,row)

func select(k,index):
	selected=k
	tab=index
	map_ui()

func done(ok):
	if not ok: w.note("操作未生效，请核对金钱、城权、道路或本轮额度")
	map_ui()

func march(): done(w.march(selected))
func upgrade(): done(w.upgrade(selected))
func transfer(g): done(w.transfer(selected,g))
func supply(groups): done(Legion.supply(groups,w.parties[w.player],w.db))
func supply_all():
	var army=w.cities[selected].extra.duplicate()
	if selected==w.parties[w.player].king: army+=w.parties[w.player].army
	supply(army)

func recruit(code):
	done(w.buy(selected,code) if tab==1 else w.station(selected,code))

func diplomacy(i):
	if i!=w.player:
		w.pact(i)
		map_ui()

func invade():
	if w.invade(selected):
		field.detailed=true
		battle_ui()
	else: done(false)

func show_ledger():
	mode="ledger"
	ui.clean()
	var p=w.parties[w.player]
	var ledger=p.ledger
	var spent=ledger.recruit+ledger.upgrade+ledger.supply
	var opening=p.gold+spent-ledger.income
	var troops=0
	for k in w.lands(w.player): troops+=w.cities[k].extra.size()
	ui.rect(0,0,1440,900,INK)
	ui.label("王国收支    /    "+w.cfg.races[w.player],80,58,914,67,33,GOLD,0)
	ui.button("返回沙盘",1150,64,205,53,map_ui,ACTIVE,GOLD)
	ui.label("第 %d 轮     ·     %s     ·     本局种子 %d"%[w.cycle,w.db.profile_name,w.campaign_seed],82,132,1186,38,18,MUTED,0)
	var left=[["期初金币",opening],["累计税收",ledger.income],["购入军团",-ledger.recruit],["城市升级",-ledger.upgrade],["补给军费",-ledger.supply],["现有金币",p.gold]]
	var right=[["城池",w.lands(w.player).size()],["当前每轮税收",w.income(w.player)],["随军 / 驻军","%d / %d"%[p.army.size(),troops]],["未使用手牌",w.cards(p)],["夺城 / 进攻","%d / %d"%[ledger.conquests,ledger.attacks]],["守住 / 防守","%d / %d"%[ledger.holds,ledger.defenses]]]
	for side in 2:
		var x=80+side*651
		var table=left if side==0 else right
		for i in table.size():
			var y=212+i*86
			ui.rect(x,y,626,79,Color("142638") if i%2==0 else Color("183043"))
			ui.label(table[i][0],x+25,y,372,78,22,HUD.PALE,0)
			ui.label(str(table[i][1]),x+388,y,209,78,24,GOLD if i==5 else ICE,2)
	ui.label("收入按回合开始时的领地结算。旧版存档从首次载入时起记账。",82,771,1220,54,18,MUTED,0)

func show_report():
	mode="report"
	ui.clean()
	var r=w.last_report
	var title="守城" if r.defense else "攻城"
	var outcome=["胜利","战败","双方同灭"][int(r.winner)]
	ui.rect(0,0,1440,900,INK)
	ui.label("第 %d 轮   /   %s   /   %s%s"%[r.cycle,w.cities[int(r.city)].name,title,outcome],52,39,1086,63,30,GOLD,0)
	ui.button("返回沙盘" if w.ended<0 else "返回结局",1190,47,193,50,map_ui if w.ended<0 else proceed,ACTIVE,GOLD)
	ui.label("战斗 %.1f 秒     我方阵亡 %d 人     对手阵亡 %d 人     结算编号 %d"%[r.seconds,r.losses[0],r.losses[1],r.id],55,105,1324,55,20,ICE,0)
	var xs=[19,253,478,706,956,1123]
	var titles=["参战军团","出战  →  生还","处理结果","保留军团","当前经验","补给费用"]
	ui.rect(45,187,1350,58,Color("233b4e"))
	for i in titles.size(): ui.label(titles[i],45+xs[i],188,207,56,18,GOLD,0)
	var list=ui.list_area(45,250,1350,574)
	var y=0
	for line in r.groups:
		var columns=["#%d  %s"%[line.id,w.db.units[line.code].name],"%d  →  %d"%[line.start,line.remaining],"","—","—","—"]
		if line.replaced: columns[2]="已替换 · 离队"
		elif line.remaining==0: columns[2]="全灭"
		elif line.has("final"):
			var final=w.db.units[line.final]
			if line.kind=="fixed": columns[2]="固定守军"
			elif line.final!=line.code: columns[2]="整团晋升"
			elif not line.entered: columns[2]="未上场"
			elif line.fought: columns[2]="交战幸存"
			else: columns[2]="未交战"
			columns[3]=final.name+"   %d/%d"%[line.count,final.count]
			if line.kind!="fixed":
				columns[4]="满阶" if final.next=="" else "%d / %d"%[line.new_xp,final.tier+1]
				columns[5]=str(int(line.cost))+" 金"
		ui.rect(0,y,1328,62,Color("142638"),Color.TRANSPARENT,5,list)
		for i in columns.size():
			var color=HUD.PALE
			if i==2: color=PINK if line.replaced or not line.remaining else ICE
			ui.label(columns[i],xs[i],y,220,60,17,color,0,list)
		y+=67
	list.custom_minimum_size.y=maxi(70,y)
	ui.label("未晋升的军团保留逐人伤势。补给费用按结算时的伤势计算。",55,838,1318,42,16,MUTED,0)

func end_turn():
	if w.parties[w.player].counter>=0:
		mode="surrender"
		ui.clean()
		ui.label("放弃反攻后，你将退出本次战役。",200,336,1040,68,27,GOLD)
		ui.button("返回沙盘",471,440,231,53,map_ui,ACTIVE)
		ui.button("确认放弃",738,440,231,53,confirm_turn)
	else: confirm_turn()

func confirm_turn():
	w.next()
	proceed()

