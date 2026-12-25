extends Node3D

const Campaign=preload("core/campaign.gd")
const Board=preload("core/board.gd")
const Legion=preload("core/legion.gd")
const HUD=preload("view/hud.gd")
const Guide=preload("view/field_guide.gd")
const Continent=preload("view/continent.gd")
const Terrain=preload("view/terrain.gd")
const INK=HUD.INK
const GOLD=HUD.GOLD
const ICE=HUD.ICE
const PINK=HUD.PINK
const MUTED=HUD.MUTED
const ACTIVE=Color("17615e")

var w=Campaign.new()
var b=Board.new()
var atlas=preload("view/atlas.gd").new()
var guide
var left_held=false
var return_mode=""
var default_preset=preload("core/catalog.gd").new().profile
var new_preset=default_preset
var map_view
var map_camera={}
var map_status
var menu_message
var campaign_players=4
var campaign_scales=[]
const REGION_NAMES={2:["西境","东境"],3:["西北","东北","南境"],4:["西北","东北","东南","西南"]}
var terrain_button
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
	get_window().focus_exited.connect(release_pointer)
	campaign_scales=w.db.read("maps/campaign_scales").campaigns
	add_child(field)
	add_child(portraits)
	add_child(ui)
	add_child(atlas)
	atlas.closed.connect(close_atlas)
	w.autosave=true
	if "--verify-package" in OS.get_cmdline_user_args():
		exercise(false)
		verify_package.call_deferred()
	else:
		menu()

# Headless release verification. No save or game state is written to user data.
func verify_package():
	set_process(false)
	var ok=b.db.units.size()==112 and b.counts==[50,50] and field.models.used.size()==100
	var prior_tick=b.tick
	show_guide()
	if mode!="guide": ok=false
	else:
		for i in 4:
			guide.show_page(i)
			guide.flip()
		guide.close()
	if mode!="battle" or b.tick!=prior_tick: ok=false
	var count=0
	var monarchs=0
	for code in b.db.units:
		if not field.models.prepare(code):
			ok=false
			continue
		var view=field.models.borrow(code)
		if not view:
			ok=false
			continue
		field.models.used[-1]=view
		field.models.release(-1)
		if b.db.units[code].tier==0: monarchs+=1
		else: count+=1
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
	if not clean.start_continent("H",3103,7221,"HOUE") or clean.cities.size()!=24 or clean.parties[0].gold!=530 or clean.map_snapshot.edges.size()!=36: ok=false
	if clean.neighbors(3).find(22)<0 or not clean.invade(1) or not clean.resolve_ai(): ok=false
	if campaign_scales.size()!=3: ok=false
	for scale_info in campaign_scales:
		var n=int(scale_info.players)
		if not clean.start_regions("E",n,20261225,713):
			ok=false
			continue
		if clean.parties.size()!=n or clean.seats[clean.player]!="E" or clean.cities.size()!=scale_info.cities: ok=false
		if clean.map_snapshot.edges.size()!=scale_info.roads or clean.sites.size()!=scale_info.habitats: ok=false
		if clean.has_lair()!=(n>=3) or clean.cities.size()+clean.sites.size()+int(clean.has_lair())!=scale_info.parcels: ok=false
		if clean.parties[0].gold!=530 or not clean.invade(1) or not clean.resolve_ai(): ok=false
	if clean.db.units.size()!=123: ok=false
	for i in range(1,12):
		if not field.models.prepare("N%02d"%i): ok=false
	if field.road.get_child_count()==0: ok=false
	if ok and count==108 and monarchs==4:
		print("PACKAGE_OK profile=",default_preset," units=",count," kings=",monarchs," sizes=24/36/48 roads=35/54/72 neutral=11 gold=530 legacy=420 scenery=dusk guide=4")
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

func show_guide():
	if mode not in ["menu","map","battle"]: return
	if mode=="battle" and b.dragging: return
	if mode=="map" and is_instance_valid(map_view) and map_view.moving: return
	guide=Guide.new()
	guide.closed.connect(close_guide,CONNECT_ONE_SHOT)
	guide.open(ui,mode)
	mode="guide"

func close_guide():
	if mode!="guide": return
	mode=guide.previous
	guide=null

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
	enter_battle()

func enter_battle():
	accumulator=0.0
	battle_ui()

func battle_ui():
	mode="battle"
	card=""
	origin=-1
	hover=-1
	observed=-1
	b.dragging=false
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
	ui.button("手册  F1",21,749,118,38,show_guide,Color("1c3a4e"),GOLD,17)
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

func remaining_hp(group):
	# Once deployed, persistent HP is still the pre-battle record. Only the
	# solver's surviving soldiers know the current value until settlement.
	var total=0
	if group.entered:
		for s in b.alive:
			if is_same(s.group,group): total+=s.hp
	else:
		for hp in group.hp: total+=hp
	return total

func update_observation():
	if b.dragging:
		update_drag_hint()
		return
	var g=b.slots.get(observed)
	field.highlight=g.id if g else -1
	if g:
		var u=b.db.units[g.code]
		var place="备 %d"%(observed-47) if observed>=48 else char(65+observed%8)+str(1+(observed>>3))
		var advance=""
		if g.kind=="king": advance="国王锁格"
		elif g.kind=="fixed": advance="固定守军"
		elif u.race=="中立": advance="不晋升"
		elif u.next=="": advance="满阶"
		else: advance="经验 %d/%d → %s"%[g.xp,u.tier+1,b.db.units[u.next].name]
		hint.text="%s  ·  %s  %d/%d 人  ·  生命 %d/%d  ·  %s  ·  %s"%[place,u.name,g.live,u.count,remaining_hp(g),u.hp*u.count,advance,u.skill]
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
		update_drag_hint()
	else: hint.text="此处不可部署"

func update_drag_hint():
	if card=="" or not b.legal(hover): return
	# Never accept a new owner without leaving and re-entering this slot.
	if b.owner(hover)!=expected:
		field.highlight=-1
		marker.hide()
		hint.text="目标已变化  ·  松手取消，移开后可重新选择"
		return
	var action="松手投放"
	if expected>=0:
		var g=b.slots[hover]
		if hover>=48: action="备战位已占用"
		elif g.kind=="king": action="国王位置锁定"
		elif not b.running: action="布阵时请先移开原军团"
		else: action="替换 %s（剩余 %d 人，生命 %d），旧团战后移除"%[b.db.units[g.code].name,g.live,remaining_hp(g)]
	elif hover>=48:
		var closest=b.reserve_plan(hover).get(hover,-1)
		if closest>=0: action="预计补位到 "+char(65+closest%8)+str((closest>>3)+1)
	hint.text=b.db.units[card].name+"  ·  "+action

func release_pointer():
	# A release outside the window may never reach this viewport.
	left_held=false
	if mode=="battle" and b.dragging: battle_ui()

func _input(event):
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		left_held=event.pressed
	if mode=="guide":
		if event is InputEventKey:
			get_viewport().set_input_as_handled()
			if event.pressed and not event.echo: guide.handle(event.keycode)
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F1:
		# A button pressed before the modal opened would still receive the
		# release, even through an opaque, input-blocking overlay.
		if left_held or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): return
		show_guide()
		if mode=="guide": get_viewport().set_input_as_handled()
		return
	if mode=="atlas":
		atlas.handle(event)
		return
	if mode=="map" and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_HOME: map_view.overview()
		elif event.keycode==KEY_K: locate_king()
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
		point(k)
		var ok=b.swap(origin,k) if card=="" else b.drop(card,k,expected)
		b.dragging=false
		var stale=b.owner(k)!=expected
		if ok:
			get_viewport().set_input_as_handled()
			battle_ui()
		else:
			# The original button is still alive. Let it receive the release
			# so the next attempt on this very card starts on the first press.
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
	var rate=b.rate()
	if rate>0.0:
		# A slow frame can leave complete steps in the accumulator. Pause
		# freezes them. While dragging only the half-speed clock may advance.
		var pending=floori(accumulator/b.dt+1e-8) if b.dragging else 0
		accumulator+=delta*rate
		var due=floori(accumulator/b.dt+1e-8)-pending
		for i in mini(6,due):
			if b.winner>=0: break
			accumulator=maxf(0.0,accumulator-b.dt)
			b.step()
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
	# A decorative chart, independent of the next campaign's map and AI stream.
	var backdrop=Terrain.new()
	backdrop.scale=Vector2(1.44,1.44)
	backdrop.position=Vector2(0,-18)
	ui.panel.add_child(backdrop)
	backdrop.configure({edges=[],map_version=1,map_seed=131},PackedVector2Array(),true)
	ui.rect(0,0,1440,900,Color("071728cd"),Color.TRANSPARENT,0)
	ui.rect(98,59,1244,782,Color("0d1f2fdb"),Color("867754"),12)
	ui.label("军  团  征  战",120,69,1200,80,48,GOLD)
	ui.button("行军手册    F1",1100,87,176,43,show_guide,Color("213d50"),GOLD,17).name="OpenGuide"
	var chosen=campaign_scales[campaign_players-2]
	for j in campaign_scales.size():
		var entry=campaign_scales[j]
		var on=entry.players==campaign_players
		var line="%s    %d 方   ·   %d 城"%[entry.name,entry.players,entry.cities]
		var option=ui.button(line,158+j*382,160,360,56,select_scale.bind(int(entry.players)),ACTIVE if on else Color("1e3443"),GOLD if on else HUD.PALE,20)
		option.name="Scale%d"%entry.players
		if on:
			ui.rect(16,51,328,3,GOLD,Color.TRANSPARENT,0,option)
		option.tooltip_text=["双线争夺，双方直接敌对，不开放龙巢。","三座核心城互通，最多可与一方结盟。","四座核心城围成内环，可形成两对盟友。"][j]
	var lair="共用 1 座龙巢" if chosen.lairs else "无龙巢，双方直接敌对"
	ui.label("选择国王开始征战    ·    %d 座城    /    %d 处栖息地    /    %s"%[chosen.cities,chosen.habitats,lair],120,227,1200,44,18,HUD.PALE)
	var base=w.db.world
	for i in 4:
		var race=base.codes[i]
		var king=w.db.units[race+"K"]
		var color=Continent.faction_color(race)
		var bg=HUD.SHADES[i].darkened(.38)
		var btn=ui.button("",158+i*286,285,266,290,choose_side.bind(i),bg)
		ui.rect(9,9,248,3,color,Color.TRANSPARENT,0,btn)
		ui.label(base.races[i],6,24,254,37,22,color,1,btn)
		for j in 3:
			var index=[1,4,2][j]
			var width=116 if j==1 else 72
			var px=[12,75,182][j]
			if j==1 and portraits.attach(btn,king.id,field.models,px,76,width): continue
			portraits.attach(btn,base.guards[i][index],field.models,px,76 if j==1 else 113,width)
		ui.label(king.name,6,200,254,39,24,HUD.PALE,1,btn)
		ui.label("率领 "+base.races[i]+" 军团",6,245,254,27,16,MUTED,1,btn)
		btn.tooltip_text=king.skill+" · "+king.behavior+"\n开局随军为四种本族一级兵。"
	ui.label("每回合有 2 点行动力。沿路行军消耗 1 点，攻城消耗 2 点。占领各族城池，就能招募当地兵种。",145,592,1150,46,17,MUTED)
	ui.button("演武场",242,664,294,61,exercise.bind(false))
	var resume_btn=ui.button("继续战役",562,664,316,61,resume,ACTIVE,GOLD,22)
	resume_btn.disabled=not has_campaign()
	ui.button("军团图鉴",904,664,294,61,open_atlas)
	menu_message=ui.label("战役在出征前和战后自动保存。继续战役会沿用原地图与兵力。" if has_campaign() else "还没有战役存档。选择上方任一国王出征，或进入演武场练习。",159,749,1122,56,16,MUTED)
	menu_message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func select_scale(players:int):
	if mode!="menu" or players<2 or players>4 or campaign_players==players: return
	campaign_players=players
	menu()

func has_campaign():
	return FileAccess.file_exists("user://"+w.save_name+".json") or FileAccess.file_exists("user://"+w.save_name+".bak")

func menu_error(message):
	if mode!="menu": menu()
	menu_message.text=message
	menu_message.add_theme_color_override("font_color",PINK)

func choose_side(side):
	if not has_campaign():
		new_game(side)
		return
	mode="confirm"
	ui.clean()
	ui.rect(0,0,1440,900,INK)
	var scale_info=campaign_scales[campaign_players-2]
	ui.label("%s出征   ·   %s战役   %d 城"%[w.db.world.races[side],scale_info.name,scale_info.cities],200,264,1040,78,34,GOLD)
	ui.label("开始后会覆盖当前的自动存档。",200,360,1040,48,21,HUD.PALE)
	ui.button("返回选王",470,469,231,58,menu)
	ui.button("确认新战役",738,469,231,58,new_game.bind(side),ACTIVE,GOLD)

func new_game(side):
	# Keep both the live world and the previous save on any validation failure.
	var fresh=Campaign.new()
	fresh.save_name=w.save_name
	if not fresh.configure(default_preset):
		menu_error("数值配置不可用，未开始新战役。")
		return
	var code=fresh.db.world.codes[side]
	var map_seed=randi_range(0,2147483647)
	var ai_seed=randi_range(1,1073741823)
	if not fresh.start_regions(code,campaign_players,map_seed,ai_seed):
		menu_error(fresh.last_map_error)
		return
	fresh.autosave=true
	if not fresh.save():
		menu_error(fresh.last_save_error)
		return
	w=fresh
	map_camera={}
	proceed()

func resume():
	if not w.restore():
		menu_error(w.last_save_error)
		return
	map_camera={}
	if w.map_snapshot.map_version==2: campaign_players=w.parties.size()
	b=w.b
	training=false
	if w.pending_city>=0:
		if w.pending_city>=w.cities.size() or not w.invade(w.pending_city):
			menu_error(w.last_save_error if not w.last_save_error.is_empty() else "待战城池无效，已保留存档。")
			return
		launch_order()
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
	# A post-battle checkpoint can still point to the finished AI turn.
	# Resume its hand-off without another invitation, purchase or siege.
	if w.parties[w.turn].out or w.parties[w.turn].ap<=0:
		w.next()
		proceed()
		return
	var invite=w.invitation()
	if invite==w.player:
		mode="invite"
		info.text=w.cfg.races[w.turn]+" 邀请你结盟"
		ui.button("同意",487,510,210,60,answer.bind(true),ACTIVE,GOLD)
		ui.button("拒绝",743,510,210,60,answer.bind(false))
		return
	if invite>=0: w.pact(invite)
	if w.ai_action():
		launch_order()
	elif w.blocked_order>=0:
		pause_order()
	else:
		w.next()
		proceed()

func launch_order():
	if w.undefended():
		concede()
	elif w.turn==w.player or w.attack.reverse:
		field.detailed=true
		enter_battle()
	else:
		if not b.begin(): b.winner=1
		resolving()

func pause_order():
	mode="save_order"
	ui.clean()
	ui.rect(0,0,1440,900,INK)
	ui.label(w.last_save_error+"，攻城指令已暂停",90,330,1260,80,26,PINK)
	ui.label("修复存档目录后重试，可保留本回合的征募和行动力。返回选王会放弃尚未保存的操作。",92,414,1256,58,19,HUD.PALE)
	ui.button("重试存档",487,510,210,60,retry_order,ACTIVE,GOLD)
	ui.button("返回选王",743,510,210,60,menu)

func retry_order():
	if mode!="save_order" or w.blocked_order<0: return
	# The AI already recruited, supplied, negotiated and picked its target.
	if w.invade(w.blocked_order): launch_order()
	elif w.blocked_order>=0: pause_order()
	else: menu_error("待战目标无效，已保留原存档。")

func answer(yes):
	if mode!="invite": return
	if yes: w.pact(w.player)
	else: w.parties[w.turn].invited=true
	mode="save_reply"
	save_reply()

func save_reply():
	if mode!="save_reply": return
	# Retrying must not toggle an alliance or advance an AI twice.
	if not w.save():
		ui.clean()
		ui.label(w.last_save_error+"，结盟答复尚未保存",0,380,1440,100,25,PINK)
		ui.button("重试存档",487,510,210,60,save_reply,ACTIVE,GOLD)
		ui.button("继续本局",743,510,210,60,proceed)
		return
	proceed()

func map_ui():
	mode="map"
	# Keep the cached terrain and camera when changing tabs or selecting cities.
	var reuse=is_instance_valid(map_view) and map_view.get_parent()==ui.panel and map_view.w==w
	if reuse: ui.panel.remove_child(map_view)
	ui.clean()
	var p=w.parties[w.player]
	var c=w.cities[selected]
	var n=w.cities.size()
	var owned=w.lands(w.player).size()
	var base=int(p.get("tax_base",0))
	var tax=int(p.get("tax_lands",0))
	var income_line="本轮收入   基础 %d  +  领地 %d  =  %d 金"%[base,tax,base+tax]
	if not p.has("tax_lands"): income_line="旧战役    每城 %d 金    收入从下回合起记录"%w.economy.per_city
	ui.rect(0,0,1440,900,INK,Color.TRANSPARENT,0)
	ui.rect(0,0,1440,74,Color("152c3b"),Color("35484a"),0)
	ui.button("行军手册  F1",19,14,147,46,show_guide,Color("213d50"),GOLD,17)
	ui.label("第 %d 轮    ·    %s    ·    %d / %d 城"%( [w.cycle,w.cfg.races[w.player],owned,n]),184,4,320,34,20,HUD.PALE,0)
	ui.label(income_line,184,36,450,28,16,MUTED,0)
	ui.label("%d 金"%p.gold,517,6,130,35,22,GOLD)
	ui.label("行动力   %d / %d"%[p.ap,w.cfg.ap],647,5,169,35,20,ICE if p.ap else MUTED)
	ui.label("手牌  %d      随军  %d 团"%[w.cards(p),p.army.size()],634,37,198,27,16,MUTED)
	ui.button("收支",849,15,90,43,show_ledger)
	ui.button("图鉴",948,15,90,43,open_atlas)
	ui.button("选王",1047,15,90,43,menu)
	ui.button("结束回合" if p.counter<0 else "放弃反攻",1150,13,269,47,end_turn,ACTIVE if p.counter<0 else Color("873935"),GOLD,20)
	var count=w.parties.size()
	var spacing=960/count
	for i in count:
		var other=w.parties[i]
		var race="HOUE".find(w.seats[i])
		var title=REGION_NAMES[count][i]+"  "+w.cfg.races[i]+"   %d 城"%w.lands(i).size()
		var disabled=true
		if other.out: title+="  · 出局"
		elif i==w.player: title+="  · 我方"
		elif i==p.ally:
			title+="  · 解盟"
			disabled=false
		elif other.ally>=0: title+="  · 有盟"
		elif p.ally<0 and not p.invited and w.living()>=3 and p.counter<0 and other.counter<0:
			title+="  · 邀盟"
			disabled=false
		else: title+="  · 敌对"
		var btn=ui.button(title,19+i*spacing,86,spacing-8,42,diplomacy.bind(i),HUD.SHADES[race],HUD.PALE,16)
		btn.disabled=disabled
		btn.add_theme_stylebox_override("disabled",ui.frame(HUD.SHADES[race].darkened(.19),Continent.faction_color(w.seats[i]) if i==w.player else HUD.SHADES[race]))
		btn.add_theme_color_override("font_disabled_color",MUTED if other.out else HUD.PALE)
		if other.ally>=0: btn.tooltip_text="盟友为"+w.cfg.races[other.ally]
	ui.rect(17,138,956,623,Color("112e40"),Color("95875e"),2)
	if not reuse:
		map_view=Continent.new()
		map_view.city_pressed.connect(select.bind(0))
		map_view.site_pressed.connect(select.bind(3))
		map_view.lair_pressed.connect(open_lair)
		map_view.hover_changed.connect(hover_city)
	ui.place(map_view,19,140,952,619)
	map_view.bind_world(w,selected,map_camera)
	ui.rect(18,772,954,111,Color("142638"),Color("354c5a"))
	map_status=ui.label("",35,777,598,31,16,GOLD,0)
	hover_city(-1)
	var notice=w.logbook[0] if not w.logbook.is_empty() else ("点城旁菱形查看野兽栖息地，先夺城再占领。" if not w.sites.is_empty() else "攻下邻城后，可在招募页购买当地军团。")
	if not w.last_save_error.is_empty(): notice=w.last_save_error
	if p.counter>=0: notice="本轮仅可反攻"+w.cities[p.counter].name+"，失利或放弃将退出战役。"
	ui.label(notice,35,809,593,30,16,PINK if p.counter>=0 or w.last_save_error!="" else HUD.PALE,0)
	ui.label("滚轮缩放  ·  拖动平移  ·  皇冠为国王  ·  菱形为地块  ·  青色行军  ·  橙色攻城" if not w.sites.is_empty() else "滚轮缩放  ·  拖动平移  ·  皇冠为国王  ·  青色行军  ·  橙色攻城",35,842,600,30,15,MUTED,0)
	ui.button("国王  K",640,785,98,38,locate_king,Color("264451"),ICE,16)
	ui.button("全图",746,785,94,38,map_view.overview,Color("264451"),ICE,16)
	terrain_button=ui.button("简化" if map_view.terrain.detailed else "地形",848,785,108,38,toggle_terrain,Color("264451"),HUD.PALE,16)
	var stamp="地图 %d · %s"%[w.map_snapshot.map_seed,w.map_snapshot.variant] if w.map_snapshot.map_version else "旧版大陆 · 20 城"
	var seed_tag=ui.label(stamp,638,836,178,35,14,MUTED)
	seed_tag.tooltip_text="地图版本 %d　座次 %s　生成次数 %d"%[w.map_snapshot.map_version,w.seats,w.map_snapshot.attempt]
	var last=ui.button("上场战报",824,832,132,38,show_report,ACTIVE,GOLD,16)
	last.disabled=w.last_report.is_empty()
	if tab==4 and w.has_lair(): lair_panel(p)
	else: city_panel(c,p)

func locate_king():
	var id=w.parties[w.player].king
	select(id,0)
	map_view.center_on(id)

func toggle_terrain():
	map_view.toggle_detail()
	terrain_button.text="简化" if map_view.terrain.detailed else "地形"

func hover_city(id:int):
	if mode!="map" or not is_instance_valid(map_status): return
	if id<0: id=selected
	var c=w.cities[id]
	var faction=w.cfg.races[c.owner] if c.owner>=0 else "中立"
	var order=w.action_at(id)
	var action=order.reason
	if order.legal: action="行军 1 点" if order.cost==1 else ("反攻 2 点" if order.kind=="counter" else "攻城 2 点")
	map_status.text="%s   ·   %s   ·   %s兵源   ·   %d 团   ·   军力 %d   ·   %s"%[c.name,faction,w.cfg.races[c.local],w.defense(c).size(),roundi(w.power(w.defense(c))),action]

func city_panel(c,p):
	ui.rect(987,86,434,797,Color("142638"),Color("40576b"))
	var owner=w.cfg.races[c.owner] if c.owner>=0 else "中立"
	var place="#%d"%selected
	if w.map_snapshot.map_version==1: place="%d%s"%[selected/6,Continent.SLOTS[selected%6]]
	elif w.map_snapshot.map_version==2: place="%s · %02d"%[REGION_NAMES[w.parties.size()][selected/12],selected%12]
	var shade=Continent.faction_color(w.seats[c.owner]) if c.owner>=0 else MUTED
	ui.label(place+"   "+c.name+"    "+Continent.TIERS[c.level]+" 级",1003,96,310,46,24,GOLD,0)
	ui.label(owner,1311,98,93,41,19,shade,2)
	var defending=w.defense(c)
	ui.label("%s兵源   ·   守备 %d 团   ·   可见军力 %d"%[w.cfg.races[c.local],defending.size(),roundi(w.power(defending))],1004,144,399,32,16,HUD.PALE,0)
	var neighbors=[]
	for k in w.neighbors(selected): neighbors.append(w.cities[k].name)
	ui.label("直达   "+"  /  ".join(neighbors),1004,176,402,31,15,MUTED,0)
	var own=c.owner==w.player
	var order=w.action_at(selected)
	if own:
		var walk="行军 1 点" if order.legal else order.reason
		var can_walk=order.legal and order.kind=="march"
		ui.button(walk,1003,217,121,42,march,ACTIVE,ICE,16).disabled=not can_walk
		var fee=w.cfg.upgrade[c.level] if c.level<5 else 0
		var up="已满级" if not fee else ("本轮已升级" if c.up==w.cycle else "升级 %d 金"%fee)
		ui.button(up,1131,217,134,42,upgrade,Color("264451"),GOLD,16).disabled=fee==0 or p.gold<fee or c.up==w.cycle
		var total=0
		for g in defending:
			if g.kind!="fixed": total+=Legion.cost(g,w.db)
		ui.button("全补 %d 金"%total if total else "无需补给",1272,217,133,42,supply_all,Color("264451"),ICE,16).disabled=total<=0 or total>p.gold
	else:
		var reason=order.reason
		if reason=="盟友城池": reason+="  ·  解盟后可攻打"
		if reason=="未连通": reason+="  ·  请先行军至相邻己城"
		if p.counter>=0 and p.counter!=selected: reason="仅可反攻 "+w.cities[p.counter].name
		var caption="反攻末城   2 点" if p.counter>=0 else "出兵攻城   2 点"
		var atk=ui.button(caption if order.legal else reason,1003,217,402,42,invade,ACTIVE,GOLD,18)
		atk.disabled=not order.legal
		atk.tooltip_text="当前随军军力 %d  ·  城内可见军力 %d\n双方均可用全局手牌增援"%[roundi(w.power(p.army)),roundi(w.power(defending))]
	var site=w.site_at(selected)
	var captions=["部队","招募" if own else "兵源","手牌 %d"%w.cards(p)]
	if not site.is_empty(): captions.append("地块")
	if tab>=captions.size(): tab=0
	var spacing=408/captions.size()
	for i in captions.size():
		ui.button(captions[i],1003+i*spacing,276,spacing-6,40,select.bind(selected,i),ACTIVE if tab==i else Color("59442c") if i==3 else Color("233e54"),GOLD if tab==i or i==3 else HUD.PALE,16)
	if tab==3:
		site_panel(site,own,p)
		return
	var content=ui.list_area(1003,329,402,525)
	var row=0
	if tab==0:
		for g in defending:
			var u=w.db.units[g.code]
			var kind={"army":"随军","fixed":"守军","extra":"驻军"}[g.kind]
			ui.label(kind+"   "+u.name+"   %d/%d"%[g.hp.size(),u.count],0,row,218,32,16,HUD.PALE,0,content)
			var xp="固定编制" if g.kind=="fixed" else ("满阶" if u.next=="" else "经验 %d/%d"%[g.xp,u.tier+1])
			ui.label("生命 %d    %s"%[Legion.health(g),xp],0,row+32,226,26,14,MUTED,0,content)
			if own and g.kind!="fixed":
				var cost=Legion.cost(g,w.db)
				ui.button("补给 %d"%cost,218,row+7,91,42,supply.bind([g]),Color("234c55"),GOLD,15,content).disabled=cost<=0 or cost>p.gold
				if p.king==selected: ui.button("驻扎" if g.kind=="army" else "随军",316,row+7,64,42,transfer.bind(g),Color("274460"),HUD.PALE,15,content)
			ui.rect(0,row+62,378,1,Color("2d414e"),Color.TRANSPARENT,0,content)
			row+=68
	else:
		for u in w.db.units.values():
			if u.tier==0: continue
			if tab==1 and (u.id[0]!=w.cfg.codes[c.local] or u.tier>c.level): continue
			if tab==2 and p.hand.get(u.id,0)<=0: continue
			var title="%s  ·  %d阶  ·  %d人"%[u.name,u.tier,u.count]
			if tab==2: title+="  × %d"%p.hand[u.id]
			ui.label(title,0,row,268,34,16,HUD.PALE,0,content)
			ui.label(u.skill,0,row+32,377,30,14,MUTED,0,content)
			if own:
				var sold=tab==1 and c.sold.has(u.id)
				var caption=("本轮已售" if sold else "购买 %d"%u.price) if tab==1 else "驻防"
				var purchase=ui.button(caption,269,row,110,35,recruit.bind(u.id),Color("234c55"),GOLD,15,content)
				purchase.disabled=sold or (tab==1 and p.gold<u.price)
				purchase.tooltip_text=u.behavior+"\n"+u.skill
			elif tab==1: ui.label("%d 金"%u.price,276,row,94,34,15,GOLD,2,content)
			ui.rect(0,row+64,378,1,Color("2d414e"),Color.TRANSPARENT,0,content)
			row+=71
	if row==0:
		var empty=["无驻守军团","暂无可招募军团","招募的军团将加入全局手牌"][tab]
		ui.label(empty,0,34,379,40,17,MUTED,1,content)
	content.custom_minimum_size.y=maxi(100,row)

func site_panel(site,own,p):
	var state="本轮已售" if site.sold else ("已占领" if site.claimed else "未占领")
	ui.rect(1003,334,402,103,Color("24394a"),Color("546676"))
	ui.label(site.name,1019,341,228,41,23,GOLD,0)
	ui.label(state,1232,345,155,34,17,ICE,2)
	var text="先攻下这座城，才能占领地块"
	if own and not site.claimed:
		text="占领地块  ·  %d 金"%w.site_cost
		if site.sold: text="占领 %d 金  ·  下轮起招募"%w.site_cost
		if p.gold<w.site_cost: text="占领需 %d 金  ·  金币不足"%w.site_cost
	if own and site.claimed: text="下轮恢复招募" if site.sold else "本轮可招募 1 团"
	ui.button(text,1017,386,374,39,claim_land,ACTIVE,GOLD,17).disabled=not own or site.claimed or p.gold<w.site_cost
	for i in 2:
		var u=w.db.units[site.units[i]]
		var y=450+i*152
		ui.rect(1003,y,402,142,Color("192f40"),Color("345062"))
		portraits.attach(ui.panel,u.id,field.models,1011,y+5,70)
		ui.label(u.name,1089,y+5,186,34,20,HUD.PALE,0)
		ui.label("%s 阶  ·  %d 只  ·  %s"%[Continent.TIERS[u.tier],u.count,u.role],1089,y+40,289,25,15,ICE,0)
		var btn=ui.button("招募 %d"%u.price,1284,y+9,109,36,recruit.bind(u.id),ACTIVE,GOLD,15)
		btn.disabled=not own or not site.claimed or site.sold or p.gold<u.price
		btn.tooltip_text=u.behavior+"\n生命 %d   攻击 %.2f   射程 %.2f"%[u.hp,u.atk,u.range]
		var desc=ui.label(u.skill,1018,y+74,371,57,15,HUD.PALE,0)
		desc.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	ui.label("每处地块每轮二选一，易主不会重置名额。\n失城即失去招募权，已买的手牌和部队保留。",1006,764,399,59,15,MUTED,0)
	if w.has_lair() and selected in w.Sites.cores(w.map_snapshot):
		ui.button("查看五级龙巢",1003,831,400,37,open_lair,Color("65342f"),GOLD,16)

func claim_land(): done(w.claim_site(selected))

func open_lair():
	if not w.has_lair(): return
	tab=4
	map_ui()

func bind_lair(): done(w.claim_lair())
func recruit_dragon(): done(w.buy(w.lair_gate,w.DRAGON))

func lair_panel(p):
	ui.rect(987,86,434,797,Color("192634"),Color("9b663e"))
	ui.label("Ⅴ   龙巢",1007,100,275,42,26,GOLD,0)
	ui.button("返回城池",1291,100,112,43,select.bind(selected,0),Color("30404e"),HUD.PALE,16)
	var ruler=w.lair_owner()
	var held=ruler==w.player
	var status="尚未占领" if ruler<0 else w.cfg.races[ruler]+"控制   ·   守城 "+w.cities[w.lair_gate].name
	ui.label(status,1008,149,392,34,17,ICE,0)
	var u=w.db.units[w.DRAGON]
	ui.rect(1005,196,398,226,Color("351e24"),Color("95563d"))
	portraits.attach(ui.panel,u.id,field.models,1016,203,125)
	ui.label(u.name,1145,219,230,46,25,GOLD,0)
	ui.label("巨型外援    /    单只占一格",1146,265,245,34,16,HUD.PALE,0)
	ui.label("生命 %d    攻击 %.2f"%[u.hp,u.atk],1146,297,245,31,16,ICE,0)
	var info_line=ui.label(u.skill,1022,338,363,68,16,HUD.PALE,0)
	info_line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	ui.label("核心城",1007,433,383,34,17,GOLD,0)
	var core_ids=w.Sites.cores(w.map_snapshot)
	for i in core_ids.size():
		var id=core_ids[i]
		var c=w.cities[id]
		var prefix="守城 " if id==w.lair_gate else ("我方 " if c.owner==w.player else "")
		ui.button(prefix+c.name,1006+i%2*202,473+(i>>1)*46,194,40,select.bind(id,0),ACTIVE if c.owner==w.player else Color("314253"),GOLD if id==w.lair_gate else HUD.PALE,16)
	var eligible=p.king in core_ids and w.can_manage(p.king)
	var claim="派国王驻守任一己方核心城"
	if eligible: claim="从"+w.cities[p.king].name+"占领   ·   2 行动力" if p.ap>=2 else "行动力不足，需 2 点"
	if ruler>=0: claim="已占领，守住"+w.cities[w.lair_gate].name if held else "夺取"+w.cities[w.lair_gate].name+"，解除对方控制"
	ui.button(claim,1006,583,395,47,bind_lair,ACTIVE,GOLD,17).disabled=ruler>=0 or not eligible or p.ap<2
	var ready=w.dragon_ready<=w.cycle
	var has_dragon=w.dragon_owned(w.player)
	var buy_text="招募烬天古龙   ·   %d 金"%u.price
	if not ready: buy_text="第 %d 轮恢复招募"%w.dragon_ready
	elif has_dragon: buy_text="已持有一只古龙"
	elif held and p.gold<u.price: buy_text="招募需 %d 金   ·   金币不足"%u.price
	ui.button(buy_text,1006,640,395,50,recruit_dragon,Color("80382a"),GOLD,18).disabled=not held or not ready or has_dragon or p.gold<u.price
	var explanation=ui.label("国王在核心城用 2 点行动力占领龙巢。失去这座城，龙巢就恢复中立。\n全图每 3 轮可招一只，易主不重置。每方最多持有一只，手牌、随军、驻军合计。",1009,705,388,149,16,MUTED,0)
	explanation.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func select(k,index):
	selected=k
	tab=index
	map_ui()

func done(ok):
	if not ok: w.note("操作未生效，请核对金钱、城权、道路或本轮额度")
	else: w.save()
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
	done(w.buy(selected,code) if tab in [1,3] else w.station(selected,code))

func diplomacy(i):
	if i!=w.player:
		w.pact(i)
		w.save()
		map_ui()

func invade():
	if w.invade(selected):
		field.detailed=true
		enter_battle()
	else: done(false)

func show_ledger():
	mode="ledger"
	ui.clean()
	var p=w.parties[w.player]
	var ledger=p.ledger
	var spent=ledger.recruit+ledger.upgrade+ledger.supply+ledger.get("site",0)
	var opening=p.gold+spent-ledger.income
	var troops=0
	for k in w.lands(w.player): troops+=w.cities[k].extra.size()
	ui.rect(0,0,1440,900,INK)
	ui.label("王国收支    /    "+w.cfg.races[w.player],80,58,914,67,33,GOLD,0)
	ui.button("返回沙盘",1150,64,205,53,map_ui,ACTIVE,GOLD)
	ui.label("第 %d 轮   ·   %s   ·   地图 %d   ·   AI %d   ·   座次 %s   ·   %s"%[w.cycle,w.db.profile_name,w.map_snapshot.map_seed,w.campaign_seed,w.seats,w.map_snapshot.variant],82,132,1186,38,18,MUTED,0)
	var left=[["期初金币",opening],["累计税收",ledger.income],["购入军团",-ledger.recruit],["城市升级",-ledger.upgrade],["补给军费",-ledger.supply],["现有金币",p.gold]]
	var right=[["城池",w.lands(w.player).size()],["当前每轮税收",w.income(w.player)],["随军 / 驻军","%d / %d"%[p.army.size(),troops]],["未使用手牌",w.cards(p)],["夺城 / 进攻","%d / %d"%[ledger.conquests,ledger.attacks]],["守住 / 防守","%d / %d"%[ledger.holds,ledger.defenses]]]
	left.insert(5,["占领地块",-ledger.get("site",0)])
	right.append(["已占地块",w.sites.values().filter(func(s): return s.owner==w.player).size()+int(w.lair_owner()==w.player)])
	for side in 2:
		var x=80+side*651
		var table=left if side==0 else right
		for i in table.size():
			var y=195+i*81
			ui.rect(x,y,626,79,Color("142638") if i%2==0 else Color("183043"))
			ui.label(table[i][0],x+25,y,372,78,22,HUD.PALE,0)
			ui.label(str(table[i][1]),x+388,y,209,78,24,GOLD if i==6 else ICE,2)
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

