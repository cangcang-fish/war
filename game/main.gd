extends Node3D

const Campaign=preload("core/hex_campaign.gd")
const HexMap=preload("view/hex_map.gd")
const HexTradeUI=preload("view/hex_trade_ui.gd")
var camp_ids=[]
var hex_before={}
var hex_quote={}
var watch_camera={}
const Board=preload("core/board.gd")
const Legion=preload("core/legion.gd")
const HUD=preload("view/hud.gd")
const Guide=preload("view/field_guide.gd")
const Continent=preload("view/continent.gd")
const TurnWatch=preload("view/turn_watch.gd")
const Deploy=preload("view/deploy.gd")
const FormationDrag=preload("view/formation_drag.gd")
const Outcome=preload("view/outcome.gd")
const HandStrip=preload("view/hand_strip.gd")
const Recruitment=preload("view/recruitment.gd")
const FrontHUD=preload("view/front_hud.gd")
const KingdomMenu=preload("view/kingdom_menu.gd")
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
var turn_watch
var continue_order=false
const HEX_BAR_Y=818
var map_camera={}
var map_status
var map_costs
var kingdom_menu
var menu_message
var campaign_players=4
var campaign_scales=[]
const REGION_NAMES={2:["西境","东境"],3:["西北","东北","南境"],4:["西北","东北","东南","西南"]}
const DisplaySettings=preload("view/display_settings.gd")
var options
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
const SPEED_FILE="user://battle_preferences.cfg"
var speed_choice=Board.DEFAULT_SPEED
var labels={}
var card=""
var origin=-1
var hover=-1
var expected=-1
var marker
var formation_drag
var deployment_bar
var retreating=[]
const DeployCards=preload("view/deploy_cards.gd")
const FormationPin=preload("view/formation_pin.gd")
var battle_hand
var grid_labels: Control
var view_mode=0
var front_hud
const SpellHand=preload("view/spell_hand.gd")
const AutoSpells=preload("view/auto_spells.gd")
const SpellShop=preload("view/spell_shop.gd")
var spell_hand
var spell_zone=-1
var spell_panel
var remaining_route=[]
var siege_destination=-1
var visited_shops=[]
var deploy_controls=[]
var air_hint
var hand_index=0
var raised
var king_group
var king_hp
var king_meter
var counters=[]
var speed_button
var subhint
var clock_label
var map_hand
var map_panel
var shop_page=0
var recruit_selection=""
var map_offset=0
var siege=false
var menu_open=false
var purchase=""
var purchase_cost=0
var notice_text=""
var hover_panel
var selected=0
var tab=-1
var processed=-1
var after=0.0


func _ready():
	var label=ProjectSettings.get_setting("application/config/release_label","")
	if label!="": get_window().title=label
	DisplaySettings.restore(get_window())
	var prefs=ConfigFile.new()
	if FileAccess.file_exists(SPEED_FILE) and prefs.load(SPEED_FILE)==OK:
		var saved=prefs.get_value("battle","speed",Board.DEFAULT_SPEED)
		if saved in Board.SPEEDS: speed_choice=float(saved)
	get_window().focus_exited.connect(release_pointer)
	campaign_scales=w.db.read("maps/campaign_scales").campaigns
	add_child(field)
	add_child(portraits)
	add_child(ui)
	ui.stage=field
	get_viewport().size_changed.connect(window_changed)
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
	var ok=b.db.units.size()==120 and b.counts==[50,50] and field.models.used.size()==100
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
		if clean.has_lair()!=(n>=3) or clean.cities.size()+clean.sites.size()+int(clean.has_lair())+n!=scale_info.parcels: ok=false
		if clean.parties[0].gold!=530 or not clean.invade(1) or not clean.resolve_ai(): ok=false
	if clean.db.units.size()!=131: ok=false
	for i in range(1,12):
		if not field.models.prepare("N%02d"%i): ok=false
	if field.road.get_child_count()==0: ok=false
	if ok and count==116 and monarchs==4:
		print("PACKAGE_OK profile=",default_preset," units=",count," kings=",monarchs," sizes=24/36/48 roads=35/54/72 neutral=11 gold=530 legacy=420 scenery=dusk guide=4")
		get_tree().quit(0)
	else:
		printerr("PACKAGE_FAILED models=",count)
		get_tree().quit(3)

func open_atlas():
	if b.dragging or aiming(): return
	if mode=="battle": hand_index=battle_hand.offset
	if mode=="map" and is_instance_valid(map_hand): map_offset=map_hand.offset
	return_mode=mode
	mode="atlas"
	var catalog=b.db if return_mode=="battle" else w.db
	if return_mode=="menu":
		catalog=preload("core/catalog.gd").new(new_preset)
		if catalog.enable_neutrals(): catalog.enable_combat()
	atlas.open(field,ui,catalog)

func close_atlas():
	if return_mode=="battle": battle_ui()
	elif return_mode=="map":
		field.hide()
		map_ui()
	else: menu()

func show_guide():
	if mode=="map" and not w.hex.is_empty():
		hex_panel(8)
		return
	if mode not in ["menu","map","battle"]: return
	if mode=="battle" and (b.dragging or aiming()): return
	if mode=="map" and is_instance_valid(map_view) and map_view.moving: return
	if mode=="map": map_view.mouse_filter=Control.MOUSE_FILTER_IGNORE
	guide=Guide.new()
	guide.closed.connect(close_guide,CONNECT_ONE_SHOT)
	guide.modern=mode=="menu" or (b.db.combat_v2 if mode=="battle" else w.db.combat_v2)
	if mode=="menu" or (mode=="battle" and (training or not w.hex.is_empty())): guide.hex_ap=Campaign.ROUND_AP
	guide.open(ui,mode,campaign_players==2 if mode=="menu" else (w.duel and (mode=="map" or not training)))
	mode="guide"
	if guide.previous=="battle": sync_battle_grid()

func close_guide():
	if mode!="guide": return
	mode=guide.previous
	if mode=="battle": sync_battle_grid()
	if mode=="map":
		map_view.mouse_filter=Control.MOUSE_FILTER_STOP
		position_popup()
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
	field.muster.elapsed=field.muster.OPEN
	field.muster.clock=0.
	field.muster.clear()
	retreating.clear()
	b.speed=speed_choice
	field.battle_fx.reset()
	field.aftermath.reset()
	after=0.
	view_mode=0
	field.lens.reset()
	field.director.reset()
	hand_index=0
	accumulator=0.0
	battle_ui()

func aiming():
	return is_instance_valid(spell_hand) and spell_hand.is_inside_tree() and spell_hand.active()

func battle_ui(launch=false):
	spell_hand=null
	mode="battle"
	card=""
	origin=-1
	hover=-1
	observed=-1
	raised=null
	b.dragging=false
	processed=-1
	if b.winner<0: after=0.0
	field.show()
	field.set_view(b,false,view_mode)
	if launch: field.muster.transfer(field.models,b)
	else:
		field.muster.clear()
		field.models.clear()
		field.muster.elapsed=field.muster.OPEN
	field.overlay.grid_opacity=1.
	field.set_preview(b,"",-1)
	field.highlight=-1
	ui.clean()
	labels.clear()
	bars()
	deployment_bar=null
	if field.mustering:
		ui.panel.get_node("Top").hide()
		ui.panel.get_node("Bottom").modulate.a=.87
		deployment_bar=ui.place(FrontHUD.new(),0,0,1440,900)
		deployment_bar.build(self,true)
	else: battle_header()
	battle_slots()
	battle_footer()
	deploy_controls.clear()
	front_hud=null
	if b.running:
		for node in ui.panel.get_children():
			if node!=battle_hand and node!=grid_labels: deploy_controls.append(node)
		front_hud=ui.place(FrontHUD.new(),0,0,1440,900)
		front_hud.build(self)
		ui.panel.move_child(battle_hand,-1)
		switch_presentation(true)
	if shared_deployment():
		spell_hand=ui.place(DeployCards.new(),0,0,1440,900)
		spell_hand.build(self)
	elif b.running or b.magic.automatic:
		spell_hand=ui.place(AutoSpells.new() if b.magic.automatic else SpellHand.new(),0,0,1440,900)
		spell_hand.build(self)
	marker=Deploy.new()
	ui.place(marker,0,0,1440,900)
	marker.hide()
	formation_drag=ui.place(FormationDrag.new(),0,0,1440,900)
	result=ui.place(Control.new(),467,0,506,391)
	result.mouse_filter=Control.MOUSE_FILTER_IGNORE
	result.hide()
	if launch: field.open_view(b)
	refresh_battle()

func reset_overview():
	if mode!="battle" or not field.front or b.winner>=0: return
	field.zoom_overview(b,0)
	front_hud.refresh()

func choose_camera(index):
	if mode!="battle" or b.dragging or b.winner>=0 or view_mode==index: return
	view_mode=index
	if index==0: field.director.reset()
	field.set_view(b,true,view_mode)
	field.sync(b)
	front_hud.refresh()

func switch_presentation(watching):
	if not b.running: return
	for control in deploy_controls: control.visible=not watching
	front_hud.visible=watching
	if front_hud.actions.visible: front_hud._menu()
	if b.db.combat_v2 and watching:
		battle_hand.hide()
	else: battle_hand.set_compact(watching)
	field.set_view(b,watching,view_mode)
	if not watching:
		for k in labels: update_tag(k,b.slots.get(k),{})

func bars(bottom=678):
	for pos in [0,bottom]:
		var band=ui.art("head" if pos==0 else "foot",0,pos,1440,72 if pos==0 else 900-bottom)
		band.name="Top" if pos==0 else "Bottom"
	resize_bars()

func resize_bars():
	var margin=ui.panel.position
	for key in ["Top","Bottom"]:
		var band=ui.panel.get_node_or_null(key)
		if band:
			band.position.x=-margin.x
			band.size.x=1440+2*margin.x
			if key=="Top": band.position.y=-margin.y
			band.size.y=(72 if key=="Top" else 900-band.position.y)+margin.y

func battle_header():
	var title="演武场" if training else w.engagement_name()
	ui.text(title,8,7,126,55,26 if title.length()<=4 else 19,HUD.SUN,1,null,"title")
	if b.site.defender>=0:
		ui.label("第 %d 轮"%w.cycle,135,8,92,25,15,MUTED)
		ui.label(b.site.support_name(),135,33,92,25,16,HUD.SUN)
	else:
		ui.label(("原案" if b.db.profile=="original" else "初版") if training else "第 %d 轮"%w.cycle,135,14,88,44,16,MUTED)
	counters=[]
	for team in 2:
		var color=ICE if team==0 else PINK
		ui.icon("shield" if team==0 else "swords",249+team*159,35,.8,color)
		counters.append(ui.text("",269+team*159,14,138,44,20,color,0))
	ui.art("tag",588,10,264,49,Color("a07b47"))
	info=ui.text("",591,10,131,49,24,HUD.SUN,1,null,"title")
	clock_label=ui.text("",720,10,124,49,20,HUD.PALE,1,null,"number")
	var x=866 if training else 928
	pause_btn=ui.action("暂停",x,16,66,40,toggle_pause,"plain","",15)
	speed_button=speed_control(x+75,16)
	if training:
		ui.action("布阵",1217,16,69,40,exercise.bind(false,true))
		ui.action("百人" if stress else "五百人",1294,16,127,40,exercise.bind(not stress))

func sync_battle_grid():
	# Use the actual card hit, excluding gaps, paging controls and other panels.
	var hovered=get_viewport().gui_get_hovered_control()
	var on_card=mode=="battle" and b.winner<0 and hovered is HUD.CardFace and hovered.get_parent()==battle_hand and hovered.is_visible_in_tree()
	var show_grid=mode=="battle" and not aiming() and b.winner<0 and (not b.running or b.dragging or on_card)
	if field.mustering:
		var selecting=spell_hand is DeployCards and spell_hand.selecting()
		field.overlay.focus_cell(b.dragging or selecting,hover if b.dragging else (-1 if selecting else observed))
		show_grid=b.winner<0
	if field.front:
		battle_hand.expand_card(hovered if on_card else null)
		front_hud.tracked.visible=on_card
	grid_labels.visible=show_grid and not field.front
	field.set_grid_visible(show_grid)

func battle_slots():
	grid_labels=ui.place(Control.new(),0,0,1440,900)
	grid_labels.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var red=Board.Arena.ENEMY if b.db.combat_v2 else 5
	for col in b.arena_width:
		if field.mustering and col in [4,6]: continue
		var p=field.project_ground(Vector2(col+.5,0))
		var color=ICE if col<4 else (MUTED if col<red else PINK)
		var tag=ui.art("tag",p.x-25,p.y-33,50,21,INK,grid_labels)
		ui.text("交战区" if col==5 and b.db.combat_v2 else ("过渡" if col==4 and not b.db.combat_v2 else char(65+col)),0,0,50,21,13,color,1,tag)
	for row in 6:
		var p=field.project_ground(Vector2(0,row+.5))
		ui.icon("diamond",p.x,p.y,.95,Color("71b0cc"),grid_labels)
		ui.text(str(row+1),p.x-10,p.y-10,20,20,12,HUD.PALE,1,grid_labels,"number")
	if field.mustering:
		for k in 48:
			var pin=ui.place(FormationPin.new(),0,0,40,20,grid_labels)
			pin.hide()
			labels[k]=pin
		return
	for k in 54:
		var col=ICE if k>=48 or k%8<4 else PINK
		var tag=ui.art("tag",0,0,94,20,Color("326981") if col==ICE else Color("924b41"),grid_labels)
		var label=ui.text("",0,0,94,20,13,col,1,tag)
		labels[k]=label

func shared_deployment():
	return not training and not b.running and b.winner<0 and not w.hex.is_empty() and w.attack.get("involved",false)

func battle_footer():
	var king_code="" if training else w.cfg.codes[w.player]+"K"
	king_group=null
	for g in b.groups:
		if g.team==0 and g.kind=="king":
			king_group=g
			king_code=g.code
			break
	if shared_deployment():
		if king_code!="":
			ui.portrait(portraits,field.models,king_code,22,704,92,99)
			ui.text(b.db.units[king_code].name,5,805,126,31,17,HUD.SUN)
			king_hp=ui.label("未参战",2,838,132,28,13,HUD.PALE)
			king_meter=ui.rect(20,870,96,5,Color("63d3aa"),Color.TRANSPARENT,0)
			king_meter.visible=king_group!=null
		battle_hand=ui.place(HandStrip.new(),155,721,338,158)
		battle_hand.build(ui,b.db,b.hand,3,118,hand_index,start_drag)
		if battle_hand.page: battle_hand.page.modulate.a=0
		hint=ui.text("",0,0,310,94,15,HUD.PALE)
		subhint=ui.label("",0,0,310,27,15,MUTED)
		air_hint=ui.label("",0,0,1,1,14,HUD.ICE)
		for node in [hint,subhint,air_hint]: node.hide()
		ui.action("开 战",1256,712,164,65,begin,"gold","swords",22)
		ui.action("兵种图鉴",1256,789,164,42,open_atlas,"plain","",16)
		if not w.attack.reverse:
			ui.action("放弃反攻" if w.parties[w.player].counter>=0 else "返回整备",1256,840,164,42,cancel_orders)
		elif not b.groups.any(func(g): return g.team==0 and g.kind!="king"):
			ui.action("放弃守城",1256,840,164,42,concede,"danger")
		return
	if king_code!="":
		var portrait=ui.portrait(portraits,field.models,king_code,25,706,126,149)
		ui.icon("crown",182,729,.74)
		ui.text(b.db.units[king_code].name,203,710,121,40,20,HUD.SUN,0)
		king_hp=ui.label("",171,758,152,37,15,HUD.PALE,0)
		if king_group:
			ui.rect(171,803,132,12,INK)
			king_meter=ui.rect(173,805,128,8,Color("63d3aa"),Color.TRANSPARENT,0)
			ui.label("阵位锁定" if b.running or b.db.combat_v2 else "国王不能备战",171,827,152,31,15,MUTED,0)
		else:
			portrait.modulate=Color("777c8a")
			king_hp.text="未参战"
			ui.label("驻地  "+(w.cities[w.parties[w.player].king].name if w.parties[w.player].king>=0 else "野外"),171,816,154,38,15,MUTED,0)
	else:
		ui.icon("swords",75,777,1.95)
		ui.text("演武训练",126,725,185,50,23,HUD.SUN,0,null,"title")
		ui.label("独立阵容 · 不计战损",126,785,190,46,16,MUTED,0)
	ui.rect(327,700,1,178,Color("4c647b"),Color.TRANSPARENT,0)
	var count=0
	var kinds=0
	for n in b.hand.values():
		count+=n
		if n>0: kinds+=1
	var expanded=kinds>=3
	var capacity=clampi(kinds,2,4)
	var spacing=132 if capacity==4 else 157
	var width=capacity*spacing-16
	battle_hand=ui.place(HandStrip.new(),(618-width*.5) if expanded else 362,710 if capacity==4 else 692,width,196)
	battle_hand.build(ui,b.db,{} if b.running and b.db.combat_v2 else b.hand,capacity,spacing,hand_index,start_drag)
	var detail_x=907 if expanded else 700
	ui.icon("cards",detail_x+17,712 if expanded else 731,.84)
	ui.text("手牌   %d 张"%count,detail_x+41,690 if expanded else 709,151,44,19,HUD.PALE,0)
	hint=ui.text("",detail_x,731 if expanded else 752,259,91,16,HUD.AQUA,0)
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_constant_override("line_spacing",0)
	subhint=ui.label("",detail_x,812 if expanded else 844,264,32,14,MUTED,0)
	if expanded:
		ui.action("手册 F1",906,846,119,38,show_guide,"plain","book",15)
		ui.action("兵种图鉴",1032,846,131,38,open_atlas,"plain","",15)
		air_hint=ui.label("",1051,683,134,55,12,HUD.ICE)
	else:
		ui.action("行军手册  F1",970,706,187,43,show_guide,"plain","book",16)
		ui.action("兵种图鉴",970,759,187,43,open_atlas)
		air_hint=ui.label("",960,808,206,52,15,HUD.ICE)
	if not b.running:
		ui.action("开 战",1189,706,224,83,begin,"gold","swords",24)
		if not training:
			if not w.attack.reverse: ui.action("放弃反攻" if not w.hex.is_empty() and w.parties[w.player].counter>=0 else "返回整备",1189,804,224,51,cancel_orders)
			elif not b.groups.any(func(g): return g.team==0 and g.kind!="king"):
				ui.action("放弃守城",1189,804,224,51,concede,"danger")
	elif training: ui.action("重新演武",1189,706,224,83,exercise.bind(stress),"gold","swords",21)
	else: ui.label("空格暂停   ·   F 特效",1189,751,224,51,17,MUTED)
	if training: ui.action("返回主菜单",1189,804,224,51,menu)

func toggle_model():
	hand_index=battle_hand.offset
	field.detailed=not field.detailed
	battle_ui()

func toggle_ranks():
	if b.running or b.dragging: return
	b.soft_ranks=not b.soft_ranks
	hand_index=battle_hand.offset
	battle_ui()

func toggle_effects():
	field.show_effects=not field.show_effects
	field.sync(b,after)
	if field.front: front_hud.refresh()

func speed_control(x,y,parent=null):
	var button=ui.action(Board.speed_label(b.speed),x,y,108,40,cycle_speed,"on","speed",17,parent)
	button.tooltip_text="点击切换战斗速度"
	return button

func cycle_speed():
	if mode!="battle" or b.winner>=0: return
	set_speed(Board.SPEEDS[(Board.SPEEDS.find(b.speed)+1)%Board.SPEEDS.size()])

func set_speed(value):
	if value not in Board.SPEEDS: return
	b.speed=value
	speed_choice=value
	var prefs=ConfigFile.new()
	prefs.set_value("battle","speed",value)
	if prefs.save(SPEED_FILE)!=OK: push_warning("无法保存战斗倍速，本次游戏内仍然有效")
	update_info()

func toggle_pause():
	if b.running and b.winner<0: b.paused=not b.paused
	update_info()

func cover_text():
	var flight=[false,false]
	var ground=[false,false]
	var incoming=b.reserve_plan()
	for g in b.groups:
		if g.kind=="king" or g.live<=0 or g.slot<0 or (g.slot>=48 and not incoming.has(g.slot)): continue
		if b.db.units[g.code].get("airborne",false): flight[g.team]=true
		else: ground[g.team]=true
	var lines=[]
	for i in 2:
		if flight[i]:
			lines.append(("我方空军" if i==0 else "敌方空军")+(" · 有地面掩护" if ground[i] else " · 无掩护低飞"))
	return "\n".join(lines) if lines else "顶栏颜色表示剩余兵力"

func update_info():
	if not b.running:
		air_hint.text=cover_text()
		if battle_hand.full_capacity>=3 and air_hint.text=="顶栏颜色表示剩余兵力": air_hint.text=""
	var counts=b.counts
	if not b.running:
		counts=[0,0]
		for g in b.groups:
			if g.kind!="king": counts[g.team]+=g.live
	if field.mustering:
		deployment_bar.preview(counts)
	else:
		pause_btn.text="继续" if b.paused else "暂停"
		pause_btn.disabled=not b.running or b.winner>=0
		info.text="布 阵" if not b.running else ("结 束" if b.winner>=0 else ("暂 停" if b.paused else "交 战"))
		clock_label.text="%02d:%02d"%[int(b.tick*b.dt/60),int(b.tick*b.dt)%60]
		for team in 2: counters[team].text=("我方  " if team==0 else "敌军  ")+str(counts[team])
		speed_button.text=Board.speed_label(b.speed)
		speed_button.disabled=b.winner>=0
	if king_group:
		var hp=remaining_hp(king_group)
		var full=king_group.get("battle_unit",b.db.units[king_group.code]).hp
		king_hp.text="生命  %d / %d"%[hp,full]
		king_meter.size.x=(96. if shared_deployment() else 128.)*clampf(hp/full,0,1)
	if field.front: front_hud.refresh()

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

func slot_name(k):
	return "备 %d"%(k-47) if k>=48 else char(65+Board.Arena.column(k,b.db.combat_v2))+str(1+(k>>3))

func update_observation():
	if field.front and observed<0: return
	if b.dragging:
		update_drag_hint()
		return
	var g=b.slots.get(observed)
	field.highlight=g.id if g else -1
	subhint.text="候补  +%d / +%d"%[b.queues[0].size(),b.queues[1].size()]
	hint.add_theme_color_override("font_color",HUD.AQUA)
	if g:
		var u=g.get("battle_unit",b.db.units[g.code])
		var advance=""
		if g.has("battle_unit"): advance="攻击 %.2f"%u.atk
		elif g.kind=="relief": advance="本战城援"
		elif g.kind=="king": advance="战中锁格" if b.running else ("单人军团" if b.db.combat_v2 else "国王不能备战")
		elif g.kind=="fixed": advance="固定守军"
		elif u.race=="中立": advance="不晋升"
		elif u.next=="": advance="满阶"
		elif not training and not w.hex.is_empty(): advance="晋升卡 → "+b.db.units[u.next].name
		else: advance="经验 %d/%d → %s"%[g.xp,u.tier+1,b.db.units[u.next].name]
		hint.text="%s  ·  %s  %d/%d 人\n生命 %d/%d   %s\n%s"%[slot_name(observed),u.name,g.live,u.count,remaining_hp(g),u.hp*u.count,advance,u.skill if b.db.combat_v2 else u.get("skill_rule",u.skill)]
		hint.add_theme_font_size_override("font_size",13 if hint.text.length()>60 else 14)
		subhint.text=""
		hint.size.y=111 if battle_hand.full_capacity>=3 else 127
	else:
		hint.add_theme_font_size_override("font_size",16)
		hint.size.y=91
		hint.text="拖动军团换位\n拖牌到己方空格或备战位" if not b.running else "悬停手牌查看格位\n拖牌增援或替换普通团\n旧团继续作战，战后离队"
		if b.db.combat_v2 and not b.running: hint.text="拖动军团换位\n左侧装配自动魔法"

func observe(k):
	if k==observed: return
	observed=k
	if k<0: field.highlight=-1
	update_observation()
	field.sync(b)

func update_tag(k,g,plan):
	var label=labels[k]
	if field.mustering:
		if not g: label.hide()
		else:
			var quad=field.cell_corners(k)
			label.bind(b.db.units[g.code],g,(quad[0]+quad[1])*.5,ui.bold)
		return
	var tag=label.get_parent()
	if b.db.combat_v2 and k>=48:
		tag.hide()
		return
	tag.visible=not b.running and (g!=null or (k>=48 and not (b.dragging and k==hover)))
	if not tag.visible: return
	var at=field.cell_center(k)
	if not g:
		tag.size=Vector2(60,28)
		label.text=slot_name(k)
		label.add_theme_font_size_override("font_size",15)
		label.add_theme_color_override("font_color",MUTED)
	else:
		var corners=field.cell_corners(k)
		at=(corners[0]+corners[1])*.5
		if g.kind=="king":
			if tag.kind!="crown":
				tag.kind="crown"
				tag.tint=GOLD
				tag.icon_scale=.8
				tag.queue_redraw()
			tag.size=Vector2(26,26)
			at.y+=6
			label.text=""
		else:
			var text="%s %d"%[b.db.units[g.code].name,g.live]
			if plan.has(k): text+=" → "+slot_name(plan[k])
			tag.size=Vector2(minf(corners[1].x-corners[0].x-5,maxi(93,text.length()*13)),20)
			label.add_theme_font_size_override("font_size",clampi(int((tag.size.x-4)/(text.length()-1.0)),11,13))
			label.text=text
	tag.position=(at-tag.size*.5).round()
	label.size=tag.size

func refresh_battle():
	if b.winner>=0 and aiming(): spell_hand.cancel()
	sync_battle_grid()
	update_observation()
	field.sync(b,after)
	update_info()
	var plan={} if b.running else b.reserve_plan()
	if not field.front:
		for k in labels: update_tag(k,b.slots.get(k),plan)
	if b.winner>=0 and not result.visible:
		Outcome.show_battle(self,result)
		field.highlight=-1
		if b.dragging: cancel_drag()
		if aiming(): spell_hand.cancel()

func begin():
	if mode!="battle" or b.running or b.dragging or aiming(): return
	if spell_hand is DeployCards and spell_hand.selecting(): return
	hand_index=battle_hand.offset
	if not b.begin():
		need_troops()
		return
	if not training: w.commit_encounter()
	if not field.mustering or b.winner>=0:
		battle_ui()
		return
	# Commit once. Retire all card input immediately, including child
	# buttons, while the existing artwork slides out of the viewport.
	mode="signal"
	field.muster.elapsed=0.
	field.lens.reset()
	retreating.clear()
	for item in ui.panel.get_children():
		_disable_deploy_input(item)
		if item==deployment_bar: continue
		if item==spell_hand and item is AutoSpells: item.stowed=true
		if item.visible:
			var motion=Vector2.ZERO
			if item.position.y>=670 or item==battle_hand: motion.y=246.
			if item==spell_hand:
				if item is AutoSpells: motion.x=-205.
				else: motion.y=246.
			retreating.append([item,item.position,item.modulate.a,motion])

func _disable_deploy_input(item):
	if item is Control:
		item.mouse_filter=Control.MOUSE_FILTER_IGNORE
		item.focus_mode=Control.FOCUS_NONE
	for child in item.get_children(): _disable_deploy_input(child)

func _signal(delta:float):
	var cue=field.muster
	cue.elapsed=minf(cue.elapsed+delta,cue.READY)
	var t=cue.elapsed/cue.READY
	var slide=t*t*(2.-t)
	for entry in retreating:
		var item=entry[0]
		item.position=entry[1]+entry[3]*slide
		item.modulate.a=entry[2]*(1.-smoothstep(.06,.95,t))
	if spell_hand is DeployCards:
		spell_hand.leaving=slide
		spell_hand.queue_redraw()
	grid_labels.modulate.a=1.-smoothstep(0.,.47,t)
	field.overlay.grid_opacity=grid_labels.modulate.a
	field.prepare_armies(delta,t)
	if t>=1.:
		retreating.clear()
		battle_ui(true)
	else: field.open_view(b)

func start_drag(code,at=Vector2.ZERO):
	if b.winner>=0 or b.dragging or aiming(): return
	b.dragging=true
	card=code
	if b.running:
		switch_presentation(false)
		field.sync(b)
	sync_battle_grid()
	observed=-1
	field.highlight=-1
	hover=-1
	expected=-1
	if card!="":
		raised=battle_hand.lift(code)
		ui.panel.move_child(marker,-1)
		position_card()
	else:
		var group=b.slots[origin]
		formation_drag.lift(ui,group,b.db.units[group.code],field.cell_corners(origin),at)
	hint.size.y=91
	hint.add_theme_font_size_override("font_size",17)
	update_drag_hint()
	update_info()

func position_card():
	if not is_instance_valid(raised): return
	battle_hand.reveal(card)
	var node=battle_hand.nodes[card]
	raised.position=battle_hand.position+node.position-Vector2(0,28)

func point(k):
	if k==hover: return
	var old=hover
	hover=k
	expected=b.owner(k)
	update_drag_hint()
	for slot in [old,k]:
		if slot>=48: update_tag(slot,b.slots.get(slot),{} if b.running else b.reserve_plan())
	field.sync(b)

func target_state():
	if hover<0: return ""
	if b.owner(hover)!=expected: return "stale"
	if not b.legal(hover): return "invalid"
	if card=="":
		if hover>=48 and b.slots[origin].kind=="king": return "invalid"
		if origin>=48 and b.slots.get(hover,{}).get("kind")=="king": return "invalid"
		return "move"
	if expected<0: return "empty"
	if hover>=48 or not b.running or b.slots[hover].kind=="king": return "invalid"
	return "replace"

func formation_hint(state):
	var group=b.slots[origin]
	var at_origin=hover==origin
	var valid=state=="move" and not at_origin
	var swap=valid and expected>=0
	var action="origin" if at_origin else ("invalid" if not valid else ("swap" if swap else "move"))
	var route=slot_name(origin)
	var caption="拖至己方格位"
	var prompt="拖动军团，松手落位"
	var corners=PackedVector2Array()
	var center=Vector2.ZERO
	if hover>=0:
		corners=field.cell_corners(hover)
		center=ui.cell_center(hover)
	if valid:
		route+=(" ⇄ " if swap else " → ")+slot_name(hover)
		caption=route+("  换位" if swap else ("  备战" if hover>=48 else "  移动"))
		prompt="与%s换位"%b.db.units[b.slots[hover].code].name if swap else "松手移至"+slot_name(hover)
	elif not at_origin:
		if state=="stale": caption="目标已变化"
		elif hover<0: caption="松手取消"
		elif b.legal(hover): caption="国王不能备战"
		elif not b.db.combat_v2 and hover%8==4: caption="过渡列不可放置"
		else: caption="敌区不可放置"
		prompt="松手返回"+route
	else: caption=route+"  已选中"
	hint.text=prompt
	hint.add_theme_color_override("font_color",FormationDrag.SWAP if swap else (PINK if action=="invalid" else HUD.AQUA))
	subhint.text="Esc  取消"
	field.highlight=-1
	marker.hide()
	field.set_preview(b,group.code if valid and not swap else "",hover,group.live)
	formation_drag.aim(center,corners,action,caption)

func update_drag_hint():
	var state=target_state()
	if card=="":
		formation_hint(state)
		return
	var valid=state in ["replace","empty"]
	field.highlight=expected if valid else -1
	marker.visible=valid or state=="invalid"
	field.set_preview(b,card if state=="empty" else "",hover)
	var color=HUD.AQUA if valid or state=="" else PINK
	if state=="replace": color=Color("ffb25b")
	hint.add_theme_color_override("font_color",color)
	subhint.text="Esc  取消"
	if is_instance_valid(raised):
		raised.visible=state!="stale"
		battle_hand.nodes[card].self_modulate.a=1 if state=="stale" else 0
	if not marker.visible:
		hint.text="目标已变化  ·  移开后重新选择" if state=="stale" else "拖至己方格位，松手部署"
		return
	position_card()
	var tail=raised.position+Vector2(raised.size.x/2,0)
	marker.update_target(tail,ui.cell_center(hover),field.cell_corners(hover),state)
	var g=b.slots.get(hover)
	var action=""
	match state:
		"invalid":
			if not b.legal(hover): action="过渡列不可部署" if not b.db.combat_v2 and hover%8==4 else "不能在敌区部署"
			elif hover>=48: action="备战位已占用"
			elif g.kind=="king": action="国王位置锁定"
			else: action="布阵时请先移开原军团"
		"replace":
			action="替换 %s\n剩余 %d 人，生命 %d"%[b.db.units[g.code].name,g.live,remaining_hp(g)]
			subhint.text="旧团战后移除    Esc 取消"
		"empty":
			action="松手部署"+b.db.units[card].name
			if hover>=48:
				var closest=b.reserve_plan(hover).get(hover,-1)
				action="进入备战位，等待空格" if closest<0 else ("预计补入 " if b.running else "开战补入 ")+slot_name(closest)
	hint.text=slot_name(hover)+"  ·  "+action

func cancel_drag():
	b.dragging=false
	formation_drag.clear()
	if is_instance_valid(raised):
		raised.hide()
		raised.queue_free()
		raised=null
		battle_hand.restore(card)
	field.set_preview(b,"",-1)
	marker.hide()
	origin=-1
	card=""
	hover=-1
	expected=-1
	if b.running: switch_presentation(true)
	sync_battle_grid()
	update_observation()
	update_info()
	field.sync(b)
	var plan={} if b.running else b.reserve_plan()
	for k in range(48,54): update_tag(k,b.slots.get(k),plan)

func release_pointer():
	if aiming() or (mode=="battle" and shared_deployment() and is_instance_valid(spell_hand)): spell_hand.cancel()
	# A release outside the window may never reach this viewport.
	left_held=false
	if mode=="battle" and b.dragging:
		hand_index=battle_hand.offset
		battle_ui()

func _input(event):
	if mode=="signal":
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		left_held=event.pressed
	var key=event is InputEventKey and event.pressed and not event.echo
	var tools=key and event.keycode==KEY_F12 and event.ctrl_pressed and event.shift_pressed
	if options:
		if event is InputEventKey:
			get_viewport().set_input_as_handled()
			if key and (event.keycode==KEY_ESCAPE or tools): options.close()
		return
	if mode=="hex_move" and key and event.keycode==KEY_SPACE and is_instance_valid(map_view) and map_view.moving:
		map_view.anim=map_view.march.size()-1
	if mode in ["hex_trade","hex_auto","hex_move","hex_save"]: return
	if mode=="map" and not w.hex.is_empty() and key and not tools:
		match event.keycode:
			KEY_HOME: map_view.overview()
			KEY_K: locate_king()
			KEY_J: hex_rival()
			KEY_F1,KEY_L: hex_panel(8)
			KEY_ESCAPE:
				map_view.plan(false)
				close_panel()
			KEY_SPACE: map_view.terrain.skip_transition()
		return
	if tools and mode in ["map","battle"] and not left_held:
		open_options(true)
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(turn_watch) and event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_SPACE:
		turn_watch.skip()
		get_viewport().set_input_as_handled()
		return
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
	if mode=="spell_shop":
		if key and event.keycode==KEY_ESCAPE:
			close_spell_shop()
			get_viewport().set_input_as_handled()
		return
	if mode=="atlas":
		atlas.handle(event)
		return
	if mode=="map" and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_HOME: map_view.overview()
		elif event.keycode==KEY_SPACE and map_view.terrain.changing>=0:
			map_view.skip_transfer()
			get_viewport().set_input_as_handled()
		elif event.keycode==KEY_L: toggle_legend()
		elif event.keycode==KEY_K: locate_king()
		elif event.keycode==KEY_J: locate_enemy()
		elif event.keycode==KEY_A: locate_airport()
		elif event.keycode==KEY_ESCAPE: close_panel()
		return
	if mode!="battle": return
	if not b.dragging and is_instance_valid(spell_hand) and spell_hand.is_inside_tree() and spell_hand.handle(event):
		get_viewport().set_input_as_handled()
		return
	if field.front and b.winner<0 and event is InputEventMouseButton and event.pressed and get_viewport().gui_get_hovered_control()==null:
		var at=event.position-ui.panel.position
		if at.y>74 and at.y<778 and not (at.x<255 and at.y>714):
			if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
				field.zoom_overview(b,1.12 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1./1.12)
				front_hud.refresh()
				get_viewport().set_input_as_handled()
				return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_HOME: reset_overview()
		if event.keycode==KEY_SPACE: toggle_pause()
		if event.keycode==KEY_F: toggle_effects()
		if event.keycode==KEY_ESCAPE and field.front and front_hud.actions.visible: front_hud._menu()
		if event.keycode==KEY_ESCAPE and b.dragging: release_pointer()
	if event is InputEventMouseMotion:
		if b.dragging:
			if card=="": formation_drag.follow(event.position-ui.panel.position)
			point(ui.slot_at(event.position-ui.panel.position))
		elif b.winner<0 and not field.front: observe(ui.slot_at(event.position-ui.panel.position))
	if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT: return
	var k=ui.slot_at(event.position-ui.panel.position)
	if event.pressed:
		if not b.running and b.winner<0 and not b.dragging and b.legal(k) and b.slots.has(k):
			origin=k
			start_drag("",event.position-ui.panel.position)
			point(k)
	elif b.dragging:
		point(k)
		var moving=card==""
		var state=target_state()
		var other=origin if moving and expected>=0 else -1
		if moving and k==origin:
			cancel_drag()
			observe(k)
			return
		var ok=false
		if state=="move": ok=b.swap(origin,k)
		elif state in ["empty","replace"]: ok=b.drop(card,k,expected)
		if ok:
			get_viewport().set_input_as_handled()
			hand_index=battle_hand.offset
			battle_ui()
			if moving:
				formation_drag.land(field.cell_corners(k),field.cell_corners(other) if other>=0 else PackedVector2Array())
			if not moving and (not b.running or (k>=48 and b.slots.has(k))): field.summon(k)
		else:
			# Leave the original button alive to release mouse capture.
			cancel_drag()
			hint.text="目标已变化" if state=="stale" else "已取消部署"

func window_changed():
	resize_bars()
	if mode=="battle" and field.front and b.paused and not field.gallery and is_instance_valid(front_hud):
		field.follow(b,0.)
		front_hud.radar.sync(field,b)
	if is_instance_valid(map_view) and map_view.get_parent()==ui.panel:
		map_view.position.x=-ui.panel.position.x
		map_view.size.x=1440+2*ui.panel.position.x
		if is_instance_valid(turn_watch):
			map_view.frame_route(turn_watch.route)
			turn_watch.project_route()
		var shade=ui.panel.get_node_or_null("Vignette")
		if shade:
			shade.position=map_view.position
			shade.size=map_view.size
		position_popup()
	elif mode=="battle" and b.dragging and is_instance_valid(marker) and marker.is_inside_tree():
		if card=="":
			formation_drag.reproject(field.cell_corners(origin))
			formation_drag.follow(ui.panel.get_local_mouse_position())
		point(ui.slot_at(ui.panel.get_local_mouse_position()))
		update_drag_hint()

func _process(delta):
	if options or mode=="atlas": return
	if mode=="signal":
		_signal(delta)
		return
	if mode=="hex_auto":
		hex_continue()
		return
	if mode=="ai":
		if not turn_watch: run_ai()
		elif turn_watch.advance(delta):
			turn_watch=null
			if not w.attack.is_empty(): launch_defense()
			elif w.can_continue() and continue_order: proceed()
			else: next_faction()
		return
	if mode=="resolving":
		var start=Time.get_ticks_msec()
		while b.winner<0 and Time.get_ticks_msec()-start<15: b.step()
		if turn_watch:
			# Both the march and the siege must finish before changing flags.
			if turn_watch.advance(delta) and b.winner>=0:
				var city=w.attack.city
				var previous=w.cities[city].owner
				if w.finish():
					if pause_unsaved_order(): return
					turn_watch.outcome(w.cities[city].owner==w.turn,previous)
					mode="ai"
		elif b.winner>=0: finish()
		return
	if mode!="battle": return
	if field.mustering: field.prepare_armies(delta)
	# Hover remains interactive while the battle clock is paused.
	sync_battle_grid()
	if b.winner>=0 and processed==b.tick:
		if after<1.7:
			after+=delta
			field.sync(b,after)
		return
	if b.dragging:
		position_card()
		if marker.visible:
			marker.update_target(raised.position+Vector2(raised.size.x/2,0),ui.cell_center(hover),field.cell_corners(hover),target_state())
	var rate=0.5 if aiming() and not b.paused and b.winner<0 else b.rate()
	if rate>0.0:
		# A slow frame can leave complete steps in the accumulator. Pause
		# freezes them. While dragging only the half-speed clock may advance.
		var pending=floori(accumulator/b.dt+1e-8) if b.dragging or aiming() else 0
		accumulator+=delta*rate
		var due=floori(accumulator/b.dt+1e-8)-pending
		for i in mini(6,due):
			if b.winner>=0: break
			accumulator=maxf(0.0,accumulator-b.dt)
			b.step()
	if field.front:
		if rate>0.:
			field.present_walk(b,accumulator/b.dt,processed!=b.tick)
		field.follow(b,delta)
		if processed==b.tick:
			if not b.paused: front_hud.radar.sync(field,b)
	if processed!=b.tick:
		refresh_battle()
		processed=b.tick

func need_troops():
	if shared_deployment(): spell_hand._notify("请先拖一张兵牌到己方空格")
	else: hint.text="至少部署一个普通军团才能开战"

# Internal non-interactive callers only. No player control or shortcut.
func fast_forward():
	if aiming(): spell_hand.cancel()
	if not b.running and not b.begin():
		need_troops()
		return
	if not training: w.commit_encounter()
	resolving()

func resolving():
	mode="resolving"
	if turn_watch: return
	if field.overlay: field.set_grid_visible(false)
	field.battle_fx.reset()
	if field.front:
		field.front_fx.clear()
		field.director.reset()
	ui.clean()


func cancel_orders():
	if w.retreat_from_formation(): proceed()

func concede():
	if b.running or b.groups.any(func(g): return g.team==0 and g.kind!="king"): return
	b.winner=1
	finish()

func finish():
	if w.attack.is_empty(): return
	if not w.hex.is_empty():
		var number=w.attack.id
		var involved=w.attack.involved
		var card_code=""
		if not w.finish(): return
		if involved:
			var place=w.map_snapshot.cells[w.parties[w.player].king_hex]
			map_camera.focus=Vector2((place.q+place.r*.5)*42.,place.r*36.37306696)
			card_code=w.capture_card(w.last_report) if w.last_report.get("id")==number else ""
			if card_code!="": notice_text=w.db.units[card_code].name+" ×1 已加入手牌"
		proceed()
		if card_code!="" and mode=="map" and is_instance_valid(map_hand): map_hand.flash(card_code)
		return
	var id=w.attack.city
	var previous=w.cities[id].owner
	var battle_id=w.attack.id
	if not w.finish(): return
	if w.turn!=w.player and pause_unsaved_order(): return
	var reward=w.capture_card(w.last_report) if w.last_report.get("id")==battle_id else ""
	if reward!="": notice_text=w.db.units[reward].name+" ×1 已加入手牌"
	if w.turn!=w.player and not w.can_continue(): w.next()
	proceed()
	if mode=="map" and is_instance_valid(map_view):
		map_view.begin_transfer(id,previous)
		if reward!="" and is_instance_valid(map_hand): map_hand.flash(reward)

func menu():
	turn_watch=null
	field.models.clear()
	field.hide()
	mode="menu"
	ui.clean()
	ui.rect(0,0,1440,900,INK)
	kingdom_menu=KingdomMenu.new()
	ui.panel.add_child(kingdom_menu)
	kingdom_menu.build(self)
	menu_message=ui.label("",45,613,314,56,16,MUTED)
	menu_message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func select_scale(players:int):
	if mode!="menu" or players<2 or players>4 or campaign_players==players: return
	campaign_players=players
	kingdom_menu.select_scale(players)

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
	var scale_info=KingdomMenu.SCALES[campaign_players-2]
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
	if not fresh.start_sandbox(code,campaign_players,map_seed,ai_seed):
		menu_error(fresh.last_map_error)
		return
	fresh.pick_layout()
	fresh.autosave=true
	if not fresh.save():
		menu_error(fresh.last_save_error)
		return
	w=fresh
	map_camera={}
	map_offset=0
	map_hand=null
	proceed()

func resume():
	turn_watch=null
	if not w.restore():
		menu_error(w.last_save_error)
		return
	map_camera={}
	map_offset=0
	map_hand=null
	if w.map_snapshot.map_version in [2,3]: campaign_players=w.parties.size()
	b=w.b
	training=false
	if w.pending_city>=0:
		if w.pending_city>=w.cities.size() or not w.invade(w.pending_city):
			menu_error(w.last_save_error if not w.last_save_error.is_empty() else "待战城池无效，已保留存档。")
			return
		launch_order()
	else: proceed()

func proceed():
	turn_watch=null
	field.models.clear()
	b=w.b
	training=false
	field.hide()
	if not w.hex.is_empty() and w.save_blocked:
		hex_save_error()
		return
	if w.ended>=0:
		ui.clean()
		mode="end"
		Outcome.campaign(self)
	elif not w.hex.is_empty() and (not w.hex.pending.is_empty() or w.hex.phase!="player"):
		mode="hex_auto"
		hex_backdrop()
	elif w.turn==w.player:
		selected=w.parties[w.player].king
		tab=-1
		menu_open=false
		map_ui()
	else:
		mode="ai"
		if is_inside_tree(): mount_map(true)

func next_faction():
	w.next()
	proceed()

func watch_order(route:Array,action:String,details:String):
	# Campaign controllers without a scene have no presentation clock.
	if not is_inside_tree(): return false
	field.hide()
	if not is_instance_valid(map_view) or map_view.get_parent()!=ui.panel or map_view.w!=w or not map_view.observing:
		mount_map(true)
	else:
		map_view.terrain.sync_cities(w)
	turn_watch=ui.place(TurnWatch.new(),0,0,1440,900)
	turn_watch.present(ui,map_view,route,action,details)
	mode="ai"
	return true

func show_invitation():
	mode="invite"
	var role=w.personality(w.turn)
	var realm=w.cfg.races[w.turn]
	var shade=ui.rect(-ui.panel.position.x,-ui.panel.position.y,1440+2*ui.panel.position.x,900+2*ui.panel.position.y,Color("040c18aa"))
	shade.mouse_filter=Control.MOUSE_FILTER_STOP
	var box=ui.art("frame",382,291,676,318)
	box.mouse_filter=Control.MOUSE_FILTER_STOP
	var title=realm if role.is_empty() else realm+"  ·  "+role.name
	ui.icon("flag",170,54,1.08,GOLD,box)
	ui.text(title+"  邀请你结盟",192,22,460,64,29,HUD.SUN,0,box,"title")
	ui.rect(40,92,596,1,Color("766444"),Color.TRANSPARENT,0,box)
	var hint=role.get("hint","双方可借道盟城，仍各自管理军队和城池。")
	ui.label(hint,42,100,592,65,18,ICE,1,box).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	ui.label("我方 %d 城     ·     %s %d 城     ·     每国只能有一位盟友"%[w.lands(w.player).size(),realm,w.lands(w.turn).size()],34,164,608,38,17,HUD.PALE,1,box)
	ui.action("同意结盟",92,222,233,60,answer.bind(true),"gold","flag",20,box)
	ui.action("拒绝",351,222,233,60,answer.bind(false),"plain","",20,box)

func run_ai():
	# A checkpoint can fall between two orders of the same kingdom.
	if not w.can_continue():
		w.next()
		proceed()
		return
	var invite=w.invitation()
	if invite==w.player:
		show_invitation()
		return
	if invite>=0: w.pact(invite)
	var party=w.parties[w.turn]
	var origin=party.king
	var paths=w.routes()
	var before=party.ledger.duplicate()
	var guards=w.cities[origin].extra.size()
	var lair=w.lair_gate
	var remaining=party.ap
	var prepared=party.get("ai_prepared",false)
	var attacks=w.ai_action()
	continue_order=attacks or party.ap<remaining
	var details=TurnWatch.preparations(before,party,lair<0 and w.lair_gate>=0)
	if w.cities[origin].extra.size()>guards and party.ledger.stationed==before.stationed:
		details+=("、" if details!="" else "")+"分兵驻防"
	if attacks:
		launch_order(details)
	elif w.blocked_order>=0:
		pause_order()
	else:
		# Do not animate a second "rest" when the player just watched this party
		# finish its last useful order. A no-progress decision always hands off.
		if prepared and not continue_order and details=="":
			next_faction()
			return
		if continue_order and not w.save():
			mode="save_reply"
			show_reply_error()
			return
		var route=[origin]+paths.get(party.king,[])
		var action="行军 %d 步"%(route.size()-1) if route.size()>1 else ("原地整备" if details!="" else "原地驻守")
		if party.counter>=0: action="放弃反攻"
		if not watch_order(route,action,details):
			if continue_order and w.can_continue(): proceed()
			else: next_faction()

func launch_order(details=""):
	continue_order=true
	if w.turn==w.player:
		field.detailed=true
		enter_battle()
		return
	var origin=w.parties[w.turn].king
	var city=w.attack.city
	var route=[origin] if city==origin else [origin,city]
	var action="反攻" if w.parties[w.turn].counter>=0 else ("进攻我城" if w.attack.reverse else "攻城")
	var watching=watch_order(route,action,details)
	if w.undefended():
		if not watching: concede()
		else:
			b.winner=1
			resolving()
	elif w.attack.reverse:
		if not watching: launch_defense()
	else:
		if not b.begin(): b.winner=1
		resolving()

func launch_defense():
	field.detailed=true
	enter_battle()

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
		show_reply_error()
		return
	proceed()

func pause_unsaved_order():
	if w.last_save_error=="": return false
	mode="save_reply"
	turn_watch=null
	show_reply_error()
	return true

func show_reply_error():
	ui.clean()
	ui.rect(0,0,1440,900,INK)
	ui.label(w.last_save_error+"，本次行动尚未保存",0,370,1440,80,25,PINK)
	ui.label("重试只会保存已有结果。继续本局后，退出前请确保存档已恢复。",200,442,1040,40,18,HUD.PALE)
	ui.button("重试存档",487,510,210,60,save_reply,ACTIVE,GOLD)
	ui.button("继续本局",743,510,210,60,proceed)

func mount_map(watching:bool):
	var reuse=is_instance_valid(map_view) and map_view.get_parent()==ui.panel and map_view.w==w
	if is_instance_valid(map_hand): map_offset=map_hand.offset
	if not reuse:
		ui.clean()
		map_view=Continent.new()
		map_view.king_pressed.connect(toggle_king)
		map_view.city_pressed.connect(select.bind(0))
		map_view.site_pressed.connect(select.bind(3))
		map_view.lair_pressed.connect(open_lair)
		map_view.spell_pressed.connect(open_spell_shop)
		map_view.hover_changed.connect(hover_city)
		map_view.blank_pressed.connect(close_panel)
		map_view.camera_changed.connect(position_popup)
		ui.place(map_view,-ui.panel.position.x,72,1440+2*ui.panel.position.x,606)
	else: ui.clean(map_view)
	# Spectating must never replace the player's pan or zoom, even on resize.
	if watching: map_view.camera=map_view.camera.duplicate()
	map_view.position.y=0 if watching else 72
	map_view.size.y=900 if watching else 606
	if watching:
		map_view.bind_world(w,-1,map_view.camera,true)

func map_ui():
	mode="map"
	if not w.hex.is_empty():
		hex_ui()
		return
	mount_map(false)
	map_panel=null
	siege=false
	var p=w.parties[w.player]
	var c=w.cities[selected]
	var own=c.owner==w.player
	if not own and tab in [1,2]: tab=0
	if tab!=1 or menu_open: recruit_selection=""
	map_view.bind_world(w,selected if tab in [0,1,2] else -1,map_camera)
	ui.art("vignette",map_view.position.x,72,map_view.size.x,606).name="Vignette"
	bars()
	map_header(p)
	if tab!=1 or menu_open: map_footer(p)
	hover_panel=ui.art("tag",0,0,328,106,GOLD)
	map_status=ui.label("",8,5,312,62,15,HUD.PALE,1,hover_panel)
	map_costs=ui.text("",8,65,312,32,15,HUD.MUTED,1,hover_panel)
	map_costs.draw.connect(draw_order_costs.bind(map_costs))
	hover_city(-1)
	if menu_open: map_menu(p)
	elif tab==4 and w.has_lair(): lair_panel(p)
	elif tab==3: site_panel(w.site_at(selected),own,p)
	elif tab>=0:
		if own: own_city(c,p)
		else: attack_panel(c)
	if purchase!="":
		if is_instance_valid(map_hand): map_hand.flash(purchase)
		purchase=""
		purchase_cost=0
	var warning=w.last_save_error if w.last_save_error!="" else notice_text
	if warning=="" and p.counter>=0: warning="仅可反攻"+w.cities[p.counter].name+"，放弃或失利将退出战役"
	if warning!="":
		var banner_width=clampf(ui.font.get_string_size(warning,0,-1,16).x+54,322,704)
		var crown=map_view.crown_rect()
		crown.position+=map_view.position
		var bx=720-banner_width*.5
		if crown.grow(8).intersects(Rect2(bx,82,banner_width,42)):
			bx=32 if crown.get_center().x>=720 else 1408-banner_width
		var banner=ui.art("tag",bx,82,banner_width,42,PINK if w.last_save_error!="" else GOLD)
		ui.label(warning,9,1,banner_width-18,40,16,HUD.PALE,1,banner)
		if w.last_save_error=="" and p.counter<0:
			var tween=banner.create_tween()
			tween.tween_interval(2.0)
			tween.tween_property(banner,"modulate:a",0.0,.35)
			tween.tween_callback(banner.queue_free)
	notice_text=""

func toggle_legend():
	if not w.hex.is_empty():
		hex_panel(8)
		return
	map_camera.legend=not map_camera.get("legend",false)
	map_ui()

func map_header(p):
	ui.icon("banner",43,33,1.05)
	ui.text(REGION_NAMES[w.parties.size()][w.player],75,7,80,39,27,HUD.SUN,1,null,"title")
	ui.label(w.cfg.races[w.player],75,42,80,23,14,ICE)
	for x in [165,319,496,665]: ui.rect(x,15,1,41,Color("394759"),Color.TRANSPARENT,0)
	ui.label("第",180,14,30,43,17,MUTED)
	ui.text(str(w.cycle),210,8,62,52,28,GOLD,1,null,"number")
	ui.label("轮",273,14,30,43,17,MUTED)
	ui.icon("coin",350,34,1.06)
	ui.text("%d"%p.gold,374,3,117,35,25 if p.gold<100000 else 21,HUD.SUN,0,null,"number")
	var income=int(p.get("tax_base",0))+int(p.get("tax_lands",0))
	var tax_label=ui.label("购入  −%d"%purchase_cost if purchase!="" else "税收  +%d"%income,374,38,119,25,15,PINK if purchase!="" else Color("7dedbd"),0)
	if not w.hex.is_empty() and purchase=="":
		var q=w.Budget.quote(w,w.player)
		tax_label.text="实收  +%d"%income
		tax_label.mouse_filter=Control.MOUSE_FILTER_PASS
		tax_label.tooltip_text="本轮实收 %d 金，新增补兵抵扣 %d\n军费 %d / %d，抵扣余额 %d\n按当前兵力和城池，下轮预计实收 %d 金，新增抵扣 %d"%[income,p.recovery.received,q.used,q.cap,q.carry,q.net,q.grant]
		tax_label.tooltip_text+="\n"+w.Budget.status_text(p,q)
	elif w.duel and purchase=="":
		tax_label.mouse_filter=Control.MOUSE_FILTER_PASS
		tax_label.tooltip_text="本轮底薪 %d 金  ·  城税 %d 金\n前两城各 80 金，第 3～6 城各 60 金，之后各 40 金。\n按当前领地，下轮预计收入 %d 金。"%[p.tax_base,p.tax_lands,w.income(w.player)]
	ui.icon("ap",537,35,.96,ICE)
	ui.text(str(p.ap),558,14,36,43,21,HUD.PALE,1,null,"number")
	ui.label("/  %d"%w.cfg.ap,597,14,47,43,18,MUTED)
	var opponents=w.living()-1
	var counters_left=0
	for i in w.parties.size():
		if i!=w.player and w.parties[i].counter>=0: counters_left+=1
	ui.icon("castle",699,36,.86)
	ui.text("占城 %d"%w.lands(w.player).size(),720,7,102,30,17,HUD.PALE,1)
	ui.label("待反攻 %d 方"%opponents if opponents==counters_left else "对手 %d 方"%opponents,717,36,108,27,15,PINK)
	ui.action("图例",835,15,78,41,toggle_legend,"on" if map_camera.get("legend",false) else "plain","",16).tooltip_text="L  展开图例与近景地名"
	ui.action("收支",921,15,95,41,show_ledger,"plain","coin",16)
	ui.action("图鉴",1024,15,95,41,open_atlas,"plain","book",16)
	ui.action("菜单",1127,15,83,41,toggle_menu,"on" if menu_open else "plain","",16)
	ui.action("结束回合" if p.counter<0 else ("继续返程" if not w.hex.is_empty() else "放弃反攻"),1219,10,200,50,end_turn,"on" if p.counter<0 else "danger","flag",20)

func map_footer(p):
	if w.hex.is_empty() and map_camera.get("legend",false): Continent.Insignia.legend(ui,w.map_snapshot.map_version==2)
	if tab<0 and not menu_open and w.map_snapshot.map_version==2:
		var zone=w.shop_zone(p.king)
		var nearest=zone
		if nearest<0:
			var dist=w.cities.size()+1
			for i in w.parties.size():
				if not w.shop_edge(i): continue
				var d=mini(w.roads.distance(p.king,i*12+2),w.roads.distance(p.king,i*12+5))
				if d<dist:
					dist=d
					nearest=i
		if nearest>=0:
			var magic=ui.button("✦  魔法 %d/4   %s"%[p.spells.size(),"进入商店" if zone>=0 else "查看商店"],1035,855,361,34,open_spell_shop.bind(nearest),Color("412d61"),HUD.PALE,15)
			magic.tooltip_text="王国共用四格，走到紫色摊位旁的任一端即可购买。"
	var king=w.cfg.codes[w.player]+"K"
	ui.portrait(portraits,field.models,king,22,718,99,137)
	ui.text("随军",140,716,58,41,20,HUD.SUN,0)
	ui.label("%d 团"%p.army.size(),199,716,60,41,17,MUTED,0)
	ui.label("军力 %d"%roundi(w.power(p.army)),266,716,114,41,16,ICE,2)
	for i in mini(4,p.army.size()):
		var g=p.army[i]
		var x=139+i*63
		var box=ui.portrait(portraits,field.models,g.code,x,769,55,65,null,Color("5d8199"))
		box.mouse_filter=Control.MOUSE_FILTER_STOP
		box.tooltip_text="%s  ·  生命 %d"%[w.db.units[g.code].name,Legion.health(g)]
		ui.text(str(g.hp.size()),x,839,55,29,16,HUD.PALE,1,null,"number")
	if p.army.size()>4: ui.label(("另有 %d 团  ·  布阵查看" if not w.hex.is_empty() else "另有 %d 团  ·  整备查看")%(p.army.size()-4),137,868,248,24,13,MUTED)
	ui.rect(404,698,1,179,Color("4c647b"),Color.TRANSPARENT,0)
	if not w.hex.is_empty():
		var count=hex_card_count(p)
		ui.action("收起手牌  ▼",837,681,136,31,hex_toggle_hand,"plain","",15)
		ui.label("手牌 %d · 布阵时使用"%count,417,685,175,25,14,MUTED)
		map_hand=ui.place(preload("view/hex_hand.gd").new(),437,715,536,172)
		map_hand.populate(self,p,map_offset)
		hex_footer(p)
		return
	ui.icon("cards",435,757,.81)
	ui.text("手牌",454,740,64,36,18,HUD.SUN)
	ui.text("%d"%w.cards(p),412,789,69,51,30,HUD.PALE,1,null,"number")
	ui.label("张",479,791,27,46,16,MUTED)
	map_hand=ui.place(HandStrip.new(),540,691,446,194)
	map_hand.build(ui,w.db,p.hand,3,154,map_offset)
	if tab in [3,4] or (tab>=0 and w.cities[selected].owner==w.player) or menu_open: return
	ui.action("定位我王",1035,725,173,57,locate_king,"on","crown",18)
	var ready=ui.action("整备",1221,725,175,57,prepare_home,"plain","shield",18)
	ready.disabled=not w.can_manage(p.king)
	var air=not w.specialties.is_empty()
	if air:
		ui.action("手册",1035,798,78,49,show_guide,"plain","book",15)
		ui.action("找空港",1218,798,96,49,locate_airport,"plain","",16).tooltip_text="A  优先定位己方空港，再按路程查找其他空港"
	else:
		ui.action("行军手册",1035,798,127,49,show_guide,"plain","book",16)
	var find=ui.action("找敌王",1120 if air else 1171,798,91 if air else 127,49,locate_enemy,"danger","crown",16)
	find.tooltip_text="J  依次定位仍有驻地的敌方国王"
	find.disabled=map_view.enemy_seats().is_empty()
	ui.action("全图",1321 if air else 1307,798,75 if air else 89,49,map_view.overview)

func prepare_home():
	var id=w.parties[w.player].king
	if w.can_manage(id): select(id,0)

func toggle_king():
	var enable=not map_view.planning
	if tab>=0 or menu_open: close_panel()
	map_view.plan(enable)

func locate_king():
	if not w.hex.is_empty():
		map_view.center_cell(w.parties[w.player].king_hex)
		map_view.plan(true,false)
		close_panel()
		return
	close_panel()
	map_view.center_on(w.parties[w.player].king)
	map_view.plan(true)

func locate_enemy():
	var seats=map_view.enemy_seats()
	if seats.is_empty(): return
	var index=(seats.find(map_camera.get("last_rival",-1))+1)%seats.size()
	var side=seats[index]
	var city=w.parties[side].king
	map_camera.last_rival=side
	close_panel()
	map_view.center_on(city)
	var stay="驻守" if w.cities[city].owner==side else "借驻"
	var text="%s  ·  %s %s %s     %d / %d"%[w.cfg.races[side],w.db.units[w.cfg.codes[side]+"K"].name,stay,w.cities[city].name,index+1,seats.size()]
	location_banner(city,text,PINK)

func locate_airport():
	if w.specialties.is_empty(): return
	var ports=[]
	var distances=w.roads.distances(w.parties[w.player].king)
	for k in w.specialties.size():
		if w.specialty(k)=="空港": ports.append(k)
	if ports.is_empty(): return
	ports.sort_custom(func(a,b):
		var own=w.cities[a].owner==w.player
		if own!=(w.cities[b].owner==w.player): return own
		return distances[a]<distances[b] if distances[a]!=distances[b] else a<b)
	var index=(ports.find(map_camera.get("last_airport",-1))+1)%ports.size()
	var city=ports[index]
	var c=w.cities[city]
	map_camera.last_airport=city
	close_panel()
	map_view.bind_world(w,city,map_camera)
	map_view.center_on(city)
	var note="升至Ⅳ可招募" if c.level<4 else "占领后驻城招募"
	if c.owner==w.player and c.level>=4: note="可招募空军" if w.can_recruit(city) else "国王驻城招募"
	location_banner(city,"%s空港 · %s %s · %s   %d/%d"%[w.cfg.races[c.local],c.name,Continent.TIERS[c.level],note,index+1,ports.size()],HUD.ICE)

func location_banner(city,text,color):
	var left=map_view.city_anchor(city).x<map_view.size.x*.5
	var banner=ui.art("tag",962 if left else 32,145,446,44,color)
	ui.label(text,8,0,430,44,17,HUD.PALE,1,banner)
	var tween=banner.create_tween()
	tween.tween_interval(2.2)
	tween.tween_property(banner,"modulate:a",0.0,.35)
	tween.tween_callback(banner.queue_free)

func close_panel():
	menu_open=false
	tab=-1
	map_ui()

func toggle_menu():
	menu_open=not menu_open
	tab=-1
	map_ui()

func diplomacy_rows(box,p):
	var styled=w.parties.any(func(other): return other.has("sandbox_role"))
	var tip="悬停查看性格" if styled else ""
	if w.living()<=2: tip="仅剩两国，不能结盟" if w.parties.size()>2 else "两国对战，不能结盟"
	elif p.invited and p.ally<0: tip="本轮已处理外交"
	ui.label(tip,103,236,280,40,15,MUTED,2,box)
	for i in w.parties.size():
		var other=w.parties[i]
		var role=w.personality(i)
		var state="敌对"
		var active=false
		if other.out: state="出局"
		elif other.counter>=0: state="待反攻"
		elif i==w.player: state="我方"
		elif i==p.ally:
			state="解盟"
			active=true
		elif other.ally>=0: state="有盟"
		elif w.can_invite(i):
			state="邀盟"
			active=true
		var row=ui.action("",23,285+i*58,363,48,diplomacy.bind(i),"plain","",16,box)
		row.disabled=not active
		row.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if active else Control.CURSOR_ARROW
		var color=ICE if i==w.player else (Color("7dedbd") if i==p.ally else HUD.PALE)
		if other.out: color=MUTED
		ui.label(REGION_NAMES[w.parties.size()][i],12,1,47,45,15,MUTED,1,row)
		ui.text(w.cfg.races[i],58,1,57,45,17,color,1,row)
		ui.label("%d 城"%w.lands(i).size(),117,1,62,45,16,color,1,row)
		if not role.is_empty():
			ui.art("tag",186,8,75,32,Color("877047"),row)
			ui.text(role.name,186,7,75,34,16,HUD.SUN,1,row)
		ui.rect(271,12,1,24,Color("597187"),Color.TRANSPARENT,0,row)
		var action_color=(PINK if i==p.ally else HUD.AQUA) if active else color
		ui.text(state,274,1,80,45,16,action_color,1,row)
		var tips=PackedStringArray()
		if other.ally>=0: tips.append("盟友为"+w.cfg.races[other.ally])
		if not role.is_empty(): tips.append(role.name+" · "+role.hint)
		if active and i==p.ally: tips.append("已结盟，点击解除盟约")
		row.tooltip_text="\n".join(tips)

func map_menu(p):
	var box=side_frame("战役菜单","",false)
	ui.action("行军手册  F1",23,93,175,46,show_guide,"plain","book",16,box)
	ui.action("上场战报",211,93,175,46,show_report,"plain","",16,box).disabled=w.last_report.is_empty()
	ui.action("全图  Home",23,153,175,46,map_view.overview,"plain","",16,box)
	ui.action("分辨率",211,153,175,46,open_options,"plain","",16,box)
	ui.label("其他王国全部出局即胜，无需占领中立城",17,203,376,34,15,ICE,1,box)
	ui.text("外交",25,234,350,44,21,GOLD,0,box)
	diplomacy_rows(box,p)
	if p.ally>=0:
		ui.label(("盟城可借驻，无法交易或参与守城。\n解盟或失守时优先撤到安全格。" if not w.hex.is_empty() else "每步 1 点可借道盟城，不参与守城。\n解盟或借驻城失守，国王返回最近的己城。"),17,517,376,58,15,ICE,1,box)
	ui.label("地图 %s %d   ·   座次 %s"%[w.layout_id,w.map_snapshot.map_seed,w.seats],22,575,366,30,15,MUTED,1,box)
	ui.action("定位国王  K",23,613,363,45,locate_king,"on","crown",17,box)
	ui.action("返回选王",23,688,363,52,menu,"plain","",17,box)

func toggle_terrain():
	map_view.toggle_detail()

func open_options(developer=false):
	if options or mode not in ["map","battle"]: return
	if mode=="map" and map_view.moving: return
	if mode=="battle" and (b.dragging or aiming() or b.winner>=0): return
	options=DisplaySettings.new()
	options.open(self,developer)

func draw_order_costs(row):
	var actions=row.get_meta("orders",[])
	if actions.is_empty(): return
	var width=120. if actions.size()==2 else row.size.x
	for i in actions.size():
		var item=actions[i]
		var center=row.size*.5+Vector2((i-(actions.size()-1)*.5)*width,0)
		var ink=HUD.PALE if item[1].legal else Color("8998aa")
		HUD.Deco.ap_caption(row,item[0],item[1].cost,"",center,width,ui.bold,16,ink,HUD.ICE if item[1].legal else ink)

func hover_city(id:int):
	if mode!="map" or not is_instance_valid(map_status): return
	if id<0 or map_view.planning:
		hover_panel.hide()
		return
	var k=id
	var c=w.cities[k]
	var ruler=w.cfg.races[c.owner] if c.owner>=0 else "中立"
	var guests=PackedStringArray()
	for side in map_view.king_pins:
		if w.parties[side].king==k: guests.append(w.db.units[w.cfg.codes[side]+"K"].name)
	if guests.size()==1: ruler+="  ·  "+guests[0]
	var order=w.action_at(k)
	var actions=[]
	var here=k==w.parties[w.player].king
	if c.owner==-1 and order.kind=="invade" and not here:
		var transit=w.action_at(k,true)
		actions.append([w.order_label(k,transit),transit])
		actions.append([w.order_label(k,order),order])
	elif order.cost>0:
		actions.append([w.order_label(k,order),order])
	if actions.is_empty() and not here and w.parties[w.player].counter<0:
		var path=w.routes().get(k,[])
		var fare=w.route_cost(path)
		if path.size()>1 and (w.duel or fare<=w.parties[w.player].ap):
			actions.append(["途经商店" if route_store(path)>=0 else "行军",{cost=fare,legal=fare<=w.parties[w.player].ap}])
	map_costs.text=order.reason if actions.is_empty() else ""
	map_costs.set_meta("orders",actions)
	map_costs.queue_redraw()
	if guests.size()>1: ruler+=" · %d 王同城"%guests.size()
	var affiliation=Continent.Landmark.allegiance(w,c.owner)
	var owner=Continent.Insignia.LABELS[affiliation]+(" · "+ruler if c.owner>=0 else "")
	if c.owner==-1 and guests.size()>0: owner+=" · "+(guests[0]+"借驻" if guests.size()==1 else "%d 王借驻"%guests.size())
	map_status.text="%s  %s    ·    %s\n%s%s    ·    守军 %d 团    ·    军力 %d"%[c.name,Continent.TIERS[c.level],owner,w.cfg.races[c.local],Continent.Insignia.specialty(w,c.id),w.defense(c).size(),roundi(w.power(w.defense(c)))]
	hover_panel.visible=id>=0 and (tab<0 or selected!=id)
	if hover_panel.visible:
		place_near(hover_panel,id,false)
		if is_instance_valid(map_panel) and map_panel.visible and map_panel.get_rect().intersects(hover_panel.get_rect()):
			place_near(hover_panel,id,false,true)

func position_popup():
	if mode!="map" or not w.hex.is_empty(): return
	if siege and is_instance_valid(map_panel): place_near(map_panel,selected,true)
	if is_instance_valid(hover_panel): hover_city(map_view.hot)

func place_near(box,id,pointer,flip=false):
	var p=map_view.position+map_view.city_anchor(id)
	var r=map_view.city_radius(id)
	var crown=map_view.crown_rect()
	crown.position+=map_view.position
	var bounds=Rect2(map_view.position,map_view.size).grow(-12)
	var visible_area=Rect2(p-Vector2(r,2*r),Vector2(2*r,2.7*r))
	box.visible=bounds.intersects(visible_area)
	if not box.visible: return
	var y=clampf(p.y-box.size.y*.45,bounds.position.y,bounds.end.y-box.size.y)
	var side=1 if p.x+r+box.size.x+24<bounds.end.x else -1
	var best=INF
	var preview=PackedVector2Array()
	if not pointer and map_view.orders[id].legal:
		preview=map_view.road_line(w.parties[w.player].king,id)
	for d in [side,-side]:
		var x=p.x+r+24 if d>0 else p.x-r-24-box.size.x
		var left=clampf(x,bounds.position.x,bounds.end.x-box.size.x)
		for top in [y,crown.end.y+14,crown.position.y-box.size.y-14]:
			var rect=Rect2(Vector2(left,clampf(top,bounds.position.y,bounds.end.y-box.size.y)),box.size)
			var score=absf(rect.position.y-y)+absf(left-x)
			if crown.has_area() and rect.grow(6).intersects(crown): score+=4000
			if map_view.over_rival(Rect2(rect.position-map_view.position,rect.size).grow(5)): score+=3500
			if rect.intersects(visible_area): score+=8000
			for sample in preview:
				if rect.has_point(sample+map_view.position):
					score+=1500
					break
			if flip and rect.intersects(map_panel.get_rect()): score+=6000
			if score<best:
				best=score
				box.position=rect.position.round()
				if pointer: box.arrow_y=d*clampf(p.y-box.position.y,28,box.size.y-28)
	box.queue_redraw()

func attack_panel(c):
	var orders=w.action_at(selected)
	var troops=w.defense(c)
	var ruler=w.cfg.races[c.owner] if c.owner>=0 else "中立"
	siege=true
	var can_loot=w.first_capture_available(c) and not c.neutral.is_empty()
	var order_y=180 if can_loot else 146
	var route=route_to_selected()
	var quote=map_view.planner.quotes.get(selected,{})
	var combined=quote.get("battle",false) and quote.get("reason","") == "" and not quote.launch.is_empty()
	var approach=quote.launch if combined else []
	var stop_for_attack=route_store(approach)>=0
	var stop_for_march=route_store(route)>=0
	var via=stop_for_attack or stop_for_march or (selected==w.parties[w.player].king and w.shop_zone(selected)>=0)
	map_panel=ui.art("frame",0,0,304,order_y+62+(44 if via else 0))
	var box=map_panel
	box.mouse_filter=Control.MOUSE_FILTER_STOP
	ui.text(c.name,21,8,116,47,26 if c.name.length()<5 else 21,HUD.SUN,0,box,"title")
	ui.text(Continent.TIERS[c.level],134,9,38,46,19,GOLD,0,box)
	ui.label(ruler,169,5,70,24,14,MUTED,1,box)
	var source=Continent.Insignia.specialty(w,c.id)
	if w.specialty(c.id)!="": source=w.cfg.races[c.local]+source
	ui.text(source,166,29,82,24,14,HUD.ICE,1,box)
	ui.action("×",248,16,37,33,close_panel,"plain","",20,box)
	ui.rect(20,56,264,1,Color("4c647b"),Color.TRANSPARENT,0,box)
	var summary=PackedStringArray()
	for g in troops: summary.append("%s  %d 人"%[w.db.units[g.code].name,g.hp.size()])
	if troops.size()>0: ui.portrait(portraits,field.models,troops[0].code,21,68,62,65,box,Color("6e83a1"))
	var caption="无守军" if troops.is_empty() else (w.db.units[troops[0].code].name if troops.size()==1 else "守军 %d 团"%troops.size())
	if map_view.king_pins.has(c.owner) and w.parties[c.owner].king==selected: caption=w.db.units[w.cfg.codes[c.owner]+"K"].name+"驻守"
	var n=0
	for g in troops: n+=g.hp.size()
	ui.text(caption,98,69,127,33,17,HUD.PALE,0,box)
	ui.label("%d 人"%n,217,69,61,33,16,PINK,2,box)
	ui.label("守军军力",98,103,100,31,16,MUTED,0,box)
	ui.text(str(roundi(w.power(troops))),198,103,80,31,17,PINK,2,box,"number")
	if can_loot:
		ui.rect(21,140,262,1,Color("4c647b"),Color.TRANSPARENT,0,box)
		ui.icon("cards",42,159,.72,GOLD,box)
		var offer="首次攻占可获得一张参战守军卡"
		if troops.size()==1: offer="首次攻占可获得"+w.db.units[troops[0].code].name+" ×1"
		ui.text(offer,62,143,226,31,15,HUD.SUN,0,box)
	box.tooltip_text="\n".join(summary)
	var mover=w.parties[w.player]
	if combined:
		if route.size()>1:
			ui.action("只借道",20,order_y,128,44,march,"on","",17,box,w.route_cost(route))
		var x=156 if route.size()>1 else 20
		var strike=ui.action("行军攻城",x,order_y,284-x,44,route_siege.bind(false),"gold","" if x>20 else "swords",17,box,quote.total)
		strike.tooltip_text="行军到"+w.cities[approach.back()].name+"，再花 %d 点攻城。"%quote.step
		if stop_for_attack and stop_for_march:
			ui.button("✦  进店借道",20,order_y+49,128,37,route_order.bind(true),Color("4c3174"),HUD.PALE,15,box)
			ui.button("✦  进店攻城",156,order_y+49,128,37,route_siege.bind(true),Color("4c3174"),HUD.PALE,15,box)
		elif stop_for_attack:
			ui.button("✦  途经进店，继续后攻城",20,order_y+49,264,37,route_siege.bind(true),Color("4c3174"),HUD.PALE,15,box)
		elif via: route_option(box,route,order_y+49,264)
		position_popup()
		return
	if via: route_option(box,route,order_y+49,264)
	if route.size()>1:
		var walk=ui.action("行军 %d 步"%route.size(),20,order_y,264,44,march,"on","flag",17,box,w.route_cost(route))
		var path_names=[]
		for k in route: path_names.append(w.cities[k].name)
		walk.tooltip_text=" → ".join(path_names)+"\n借道，不占城。"
		position_popup()
		return
	if c.owner==-1 and orders.kind=="invade" and selected!=mover.king:
		var step=w.action_at(selected,true)
		var pass_btn=ui.action(w.order_label(selected,step),20,order_y,128,44,march,"on","" if w.duel else "flag",17,box,step.cost)
		pass_btn.disabled=not step.legal
		pass_btn.tooltip_text="只赶路，不战斗、不占城。可停留或继续行军。" if step.legal else step.reason
		if step.cost>1: pass_btn.tooltip_text+="\n距最近己城至少三段或补给不通，借道需 2 点。"
		var siege_btn=ui.action(w.order_label(selected,orders),156,order_y,128,44,invade,"gold","" if w.duel else "swords",17,box,orders.cost)
		siege_btn.disabled=not orders.legal
		siege_btn.tooltip_text="与守军交战，获胜后占城。" if orders.legal else orders.reason
		position_popup()
		return
	if c.owner>=0 and c.owner==mover.ally:
		var visiting=mover.king==selected and mover.counter<0
		var label="借道盟城" if orders.kind=="march" else ("我王借驻  ·  不参与守城" if visiting else orders.reason)
		var move_btn=ui.action(label,20,146,264,44,march,"on","flag" if orders.kind=="march" else "",18,box,orders.cost if orders.kind=="march" else 0)
		move_btn.disabled=not orders.legal or orders.kind!="march"
		move_btn.tooltip_text="只借道，不接管城池或参与守城。\n解盟或此城失守，借驻国王返回最近的己城。"
		position_popup()
		return
	var action=w.order_label(selected,orders)
	var btn=ui.action(action if orders.cost>0 else orders.reason,20,order_y,264,44,invade,"gold","swords" if orders.cost>0 else "",18,box,orders.cost)
	btn.disabled=not orders.legal
	btn.tooltip_text="随军军力 %d  ·  城内可见军力 %d\n双方均可用全局手牌增援"%[roundi(w.power(w.parties[w.player].army)),roundi(w.power(troops))]
	if not orders.legal: btn.tooltip_text=orders.reason
	elif c.owner==-1: btn.tooltip_text="与本城守军交战，获胜后占城。"
	position_popup()

func side_frame(title,level,home):
	map_panel=ui.art("frame",1010,94,410,786)
	var box=map_panel
	box.mouse_filter=Control.MOUSE_FILTER_STOP
	ui.text(title,26,14,139,54,28 if title.length()<=4 else 22,HUD.SUN,0,box,"title")
	ui.text(level,161,14,51,54,21,GOLD,0,box)
	if home:
		ui.icon("crown",246,41,.74,ICE,box)
		ui.label("驻地",265,14,59,54,17,ICE,1,box)
	ui.action("×",349,22,39,37,close_panel,"plain","",21,box)
	return box

func own_city(c,p):
	if tab==1:
		map_panel=Recruitment.new()
		map_panel.build(self,c,p)
		return
	var box=side_frame(c.name,Continent.TIERS[c.level],selected==p.king)
	for i in 3:
		ui.action(["守军","招募","驻防"][i],20+i*125,81,119,44,select.bind(selected,i),"on" if tab==i else "plain","",17,box)
	if tab==0:
		garrison_panel(box,c,p)
		return
	var ids=[]
	for u in w.db.units.values():
		if u.tier>0 and p.hand.get(u.id,0)>0: ids.append(u.id)
	if ids.is_empty():
		ui.label("暂无手牌，招募后可在这里驻防",20,311,370,85,17,MUTED,1,box)
		return
	var pages=ceili(ids.size()/3.0)
	shop_page=clampi(shop_page,0,pages-1)
	for i in 3:
		var index=3*shop_page+i
		if index>=ids.size(): break
		var id=ids[index]
		var u=w.db.units[id]
		var reason="" if w.can_manage(selected) else "当前不可操作"
		offer(box,u,p,146+i*185,reason,true)
	ui.action("‹",65,720,57,40,turn_page.bind(-1),"plain","",19,box).disabled=shop_page==0
	ui.text("%d / %d"%[shop_page+1,pages],149,720,112,40,18,HUD.PALE,1,box)
	ui.action("›",288,720,57,40,turn_page.bind(1),"plain","",19,box).disabled=shop_page+1>=pages

func turn_page(by):
	shop_page+=by
	map_ui()

func offer(box,u,p,y,reason,station=false):
	var stock=p.hand.get(u.id,0)
	var face=ui.card(u,stock,28,y,119,box)
	face.mouse_default_cursor_shape=Control.CURSOR_HELP
	ui.text(u.name,167,y+3,212,42,22 if u.name.length()<8 else 18,HUD.PALE,0,box)
	ui.label("%s  ·  %d 人"%[u.role,u.count],167,y+44,217,36,16,MUTED,0,box)
	ui.label("已持有 %d 张"%stock if stock else "未持有",167,y+79,212,32,16,Color("7dedbd") if stock else MUTED,0,box)
	var caption="驻防  1 张" if station else "购买 %d"%u.price
	if reason!="": caption=reason+(" · %d"%u.price if reason=="金币不足" else "")
	var callback=recruit.bind(u.id,selected,tab)
	if u.id==w.DRAGON and tab==4: callback=recruit_dragon
	var btn=ui.action(caption,167,y+121,211,44,callback,"on","shield" if station else "coin",17,box)
	btn.disabled=reason!=""
	btn.tooltip_text=face.tooltip_text
	ui.rect(23,y+175,365,1,Color("4c647b"),Color.TRANSPARENT,0,box)

func garrison_panel(box,c,p):
	var army=w.defense(c)
	var order=w.action_at(selected) if w.hex.is_empty() else {}
	var fee=w.cfg.upgrade[c.level] if c.level<5 else 0
	var up="已满级" if not fee else ("本轮已升级" if c.up==w.cycle else "升级 %d"%fee)
	var total=0
	for g in army:
		if g.kind!="fixed": total+=Legion.cost(g,w.db)
	ui.label("守备 %d 团  ·  军力 %d  ·  %s%s"%[army.size(),roundi(w.power(army)),w.cfg.races[c.local],Continent.Insignia.specialty(w,c.id)],20,137,370,38,17,ICE,1,box)
	var via=false
	if w.hex.is_empty():
		var route=route_to_selected()
		via=route_store(route)>=0 or (selected==p.king and w.shop_zone(selected)>=0)
		ui.action("行军" if not route.is_empty() else order.reason,20,186,115,41,march,"on","",16,box,w.route_cost(route)).disabled=route.is_empty()
		if via: route_option(box,route,235,368)
	else:
		ui.action("兵种图鉴",20,186,115,41,open_atlas,"plain","book",15,box)
	ui.action(up,143,186,121,41,upgrade,"on","",15,box).disabled=fee==0 or p.gold<fee or c.up==w.cycle or not w.can_manage(selected)
	var sandbox=not w.hex.is_empty()
	var credit=p.recovery.credit if sandbox else 0
	var lost=p.recovery.fallen if sandbox else []
	var cash=maxi(0,total-credit)
	var all_btn=ui.action("全补 %d"%cash if total else "无需补给",271,186,117,41,supply_all,"on","",15,box)
	all_btn.disabled=total<=0 or cash>p.gold or not w.can_manage(selected)
	if sandbox:
		all_btn.tooltip_text="补给 %d  ·  抵扣 %d  ·  实付 %d 金"%[total,total-cash,cash]
		ui.label("全补 %d   ·   抵 %d   ·   付 %d 金   ·   待重建 %d 团"%[total,total-cash,cash,lost.size()],14,230,382,32,15,HUD.SUN,1,box)
		ui.label(w.relief_text(c),14,262,382,28,14,ICE,1,box)
	var top=296 if sandbox else (278 if via else 249)
	var area=ui.place(ScrollContainer.new(),22,top,367,691-top,box)
	area.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var list=Control.new()
	area.add_child(list)
	list.custom_minimum_size=Vector2(348,maxi(100,(army.size()+lost.size())*91))
	for i in lost.size():
		var item=lost[i]
		var u=w.db.units[item.code]
		var y=i*91
		var paid=maxi(0,int(u.price)-credit)
		ui.portrait(portraits,field.models,item.code,1,y+6,55,68,list,GOLD)
		ui.text("%s  ·  %d 阶  ·  满编 %d 人"%[u.name,u.tier,u.count],68,y,278,34,16,HUD.SUN,0,list)
		ui.label("费用 %d   抵 %d\n实付 %d 金"%[u.price,u.price-paid,paid],68,y+33,157,46,14,HUD.PALE,0,list)
		var restore_btn=ui.action("重建原团",227,y+37,115,38,hex_rebuild.bind(item.id),"on","",15,list)
		restore_btn.disabled=not w.Recovery.affordable(w,item)
		restore_btn.tooltip_text="重建后直接加入随军" if not restore_btn.disabled else ("还需 %d 金，可等下轮抵扣"%(paid-p.gold) if paid>p.gold else "已持有同种唯一兵")
		ui.rect(0,y+85,346,1,Color("776340"),Color.TRANSPARENT,0,list)
	for i in army.size():
		var g=army[i]
		var u=w.db.units[g.code]
		var kind={"army":"随军","fixed":"守军","extra":"驻军"}[g.kind]
		var y=(i+lost.size())*91
		ui.portrait(portraits,field.models,g.code,1,y+6,55,68,list,ICE)
		ui.text("%s   %s   %d/%d 人"%[kind,u.name,g.hp.size(),u.count],68,y,278,36,16,HUD.PALE,0,list)
		var xp="固定编制" if g.kind=="fixed" else ("满阶" if u.next=="" else "经验 %d/%d"%[g.xp,u.tier+1])
		if not w.hex.is_empty() and g.kind!="fixed":
			var fee_each=Legion.cost(g,w.db)
			xp="费用 %d  抵 %d"%[fee_each,mini(fee_each,credit)] if fee_each>0 else "已满编"
		if g.get("home_guard",false): xp="主城增援"
		ui.label("生命 %d\n%s"%[Legion.health(g),xp],68,y+35,114,44,13,MUTED,0,list)
		if g.kind!="fixed":
			var cost=Legion.cost(g,w.db)
			var paid=maxi(0,cost-credit)
			var btn=ui.action("补给 %d"%paid,182,y+37,93,36,supply.bind([g]),"plain","",14,list)
			btn.disabled=cost<=0 or paid>p.gold
			if sandbox:
				btn.tooltip_text="补给 %d  ·  抵扣 %d  ·  实付 %d 金"%[cost,cost-paid,paid]
			if p.king==selected: ui.action("驻扎" if g.kind=="army" else "随军",281,y+37,64,36,transfer.bind(g),"plain","",14,list)
		ui.rect(0,y+85,346,1,Color("4c647b"),Color.TRANSPARENT,0,list)
	if army.is_empty() and lost.is_empty(): ui.label("城中暂无守军",0,9,346,68,17,MUTED,1,list)
	var site=w.site_at(selected)
	if not site.is_empty():
		ui.action("生物招募  ·  "+site.name,22,710,365,48,select.bind(selected,3),"on","",17,box)
	else:
		var names=[]
		for k in w.neighbors(selected): names.append(w.cities[k].name)
		var routes=ui.label("直达   "+"  /  ".join(names),21,700,368,68,15,MUTED,1,box)
		routes.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func site_panel(site,own,p):
	if site.is_empty(): return
	var box=side_frame(site.name,"",false)
	ui.label("所属城池    "+w.cities[selected].name,21,84,368,37,19,ICE,1,box)
	var note="先占领 "+w.cities[selected].name+("  ·  本轮已售" if site.sold else "")
	if own:
		note="本轮已售  ·  下轮恢复招募" if site.sold else "随城开放   ·   本轮可招募 1 团"
	ui.label(note,23,136,364,45,17,GOLD,1,box)
	if own:
		for i in 2:
			var u=w.db.units[site.units[i]]
			var reason="本轮已售" if site.sold else ("金币不足" if p.gold<u.price else "")
			if not site.sold and (p.king!=selected or not w.can_recruit(selected)): reason="驻城可购 · %d"%u.price
			offer(box,u,p,211+i*190,reason)
	else:
		ui.icon("flag",205,317,2.1)
		ui.text("攻下"+w.cities[selected].name+"后开放招募",19,374,372,72,20,HUD.SUN,1,box)
	ui.label("栖息地随城池转移，国王驻城可按卡价招募。\n两种生物每轮共用 1 个名额。\n换主不重置名额，已招募的生物保留。",14,587,382,105,15,MUTED,1,box)
	ui.action("返回城池",23,706,173,50,select.bind(selected,0),"plain","",17,box)
	if w.has_lair() and selected in w.Sites.cores(w.map_snapshot):
		ui.action("查看龙巢",210,706,177,50,open_lair,"plain","",17,box)

func open_lair():
	if not w.has_lair(): return
	menu_open=false
	tab=4
	map_ui()

func recruit_dragon():
	if tab!=4 or w.lair_owner()!=w.player: return
	purchase_card(w.lair_gate,w.DRAGON)

func lair_panel(p):
	var box=side_frame("龙巢","Ⅴ",false)
	var ruler=w.lair_owner()
	var held=ruler==w.player
	var status="尚未占领" if ruler<0 else w.cfg.races[ruler]+"控制   ·   守城 "+w.cities[w.lair_gate].name
	if w.dragon_ready>w.cycle: status+="  ·  冷却 %d 轮"%(w.dragon_ready-w.cycle)
	ui.label(status,15,81,380,40,16,ICE,1,box)
	var u=w.db.units[w.DRAGON]
	var core_ids=w.Sites.cores(w.map_snapshot)
	if held:
		var reason=""
		if w.dragon_ready>w.cycle: reason="第 %d 轮恢复招募"%w.dragon_ready
		elif p.king!=w.lair_gate: reason="驻守可购 · %d"%u.price
		elif w.dragon_owned(w.player): reason="已持有一只古龙"
		elif p.gold<u.price: reason="金币不足"
		offer(box,u,p,138,reason)
	else:
		ui.portrait(portraits,field.models,u.id,24,143,110,139,box)
		ui.text(u.name,152,154,235,41,22,HUD.SUN,0,box)
		ui.label("巨型外援   ·   单独占一格\n生命 %d   攻击 %.2f"%[u.hp,u.atk],152,204,238,66,16,MUTED,0,box)
	var skill=ui.label(u.skill,21,321,368,69,15,HUD.PALE,0,box)
	skill.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	ui.text("核心城",21,396,368,38,18,GOLD,0,box)
	for i in core_ids.size():
		var id=core_ids[i]
		var c=w.cities[id]
		var prefix="守城 " if id==w.lair_gate else ("驻地 " if id==p.king else "")
		ui.action(prefix+c.name,21+i%2*188,440+(i>>1)*48,180,41,select.bind(id,0),"on" if c.owner==w.player else "plain","",16,box)
	var gate="第一座被攻下的核心城将成为守城"
	if w.lair_gate>=0: gate="守城  ·  "+w.cities[w.lair_gate].name+"   /   "+("我方控制" if held else "夺下此城即可控制龙巢")
	ui.label(gate,21,552,369,49,16,GOLD,1,box)
	var note=ui.label("龙巢随守城转移，国王驻守时可花 %d 金招募。全图每 3 轮可招一只，每方限一只。易主不重置冷却。"%u.price,23,622,365,125,16,MUTED,0,box)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func select(k,index):
	if not w.hex.is_empty() and index==1:
		hex_trade()
		return
	if k<0 or k>=w.cities.size(): return
	if not w.hex.is_empty() and index==0 and not w.can_manage(k):
		hex_click(w.cities[k].cell)
		return
	if selected!=k or tab!=index: recruit_selection=""
	selected=k
	tab=index
	menu_open=false
	shop_page=0
	map_ui()

func done(ok):
	if not ok:
		notice_text="操作未生效，请核对金钱、城权、道路或本轮额度"
		w.note(notice_text)
	elif not w.save() and not w.hex.is_empty(): w.rollback(hex_before)
	map_ui()

func open_spell_shop(zone:int,choice="M01",en_route=false):
	if mode not in ["map","spell_shop"] or w.turn!=w.player or not w.shop_edge(zone): return
	if not en_route:
		siege_destination=-1
		remaining_route=[]
		visited_shops=[]
	spell_zone=zone
	tab=-1
	menu_open=false
	mount_map(false)
	map_view.bind_world(w,-1,map_camera)
	map_panel=null
	map_view.exit_hover()
	bars()
	map_header(w.parties[w.player])
	mode="spell_shop"
	map_view.mouse_filter=Control.MOUSE_FILTER_IGNORE
	spell_panel=ui.place(SpellShop.new(),0,0,1440,900)
	spell_panel.build(self,zone,choice,en_route and (siege_destination>=0 or not remaining_route.is_empty()))

func buy_spell(code:String):
	if mode!="spell_shop" or w.turn!=w.player or not w.SpellBook.CARDS.has(code): return
	if w.buy_spell(spell_zone,code):
		open_spell_shop(spell_zone,code,not visited_shops.is_empty())
	else:
		spell_panel.refresh(w.last_save_error)

func close_spell_shop(resume_route=false):
	if mode!="spell_shop": return
	mode="map"
	spell_zone=-1
	if resume_route and (siege_destination>=0 or not remaining_route.is_empty()):
		travel(true)
		return
	remaining_route=[]
	siege_destination=-1
	visited_shops=[]
	selected=w.parties[w.player].king
	tab=-1
	map_ui()

func route_to_selected()->Array:
	var p=w.parties[w.player]
	if p.counter>=0 or w.turn!=w.player or p.king==selected: return []
	var route=w.routes().get(selected,[])
	return route if w.route_cost(route)<=p.ap else []

func route_store(route:Array)->int:
	for k in route:
		var zone=w.shop_zone(k)
		if zone>=0: return zone
	return -1

func travel(stop_at_shop:bool):
	if mode!="map" or w.turn!=w.player: return
	var p=w.parties[w.player]
	var path=remaining_route
	var goal=siege_destination
	siege_destination=-1
	remaining_route=[]
	while not path.is_empty():
		var dest=path.pop_front()
		var origin=p.king
		var points=p.ap
		if not w.march(dest):
			goal=-1
			notice_text="路线已变化或行动力不足，停在"+w.cities[p.king].name
			break
		if not w.save():
			p.king=origin
			p.ap=points
			goal=-1
			break
		var zone=w.shop_zone(dest)
		if stop_at_shop and zone>=0 and zone not in visited_shops:
			visited_shops.append(zone)
			remaining_route=path
			siege_destination=goal
			selected=dest
			map_view.center_on(dest)
			open_spell_shop(zone,"M01",true)
			return
	visited_shops=[]
	if goal>=0 and path.is_empty() and p.king in w.neighbors(goal):
		var order=w.action_at(goal)
		if order.legal and order.kind=="invade":
			selected=goal
			tab=0
			invade()
			return
	selected=p.king
	tab=-1
	map_view.center_on(selected)
	if notice_text=="": notice_text="已抵达"+w.cities[selected].name
	map_ui()

func route_siege(stop_at_shop:bool):
	if mode!="map" or w.turn!=w.player: return
	var quote=map_view.planner.quotes.get(selected,{})
	if not quote.get("battle",false) or quote.reason!="" or quote.launch.is_empty(): return
	remaining_route=quote.launch.duplicate()
	siege_destination=selected
	visited_shops=[]
	travel(stop_at_shop)

func route_order(stop_at_shop:bool):
	siege_destination=-1
	if mode!="map": return
	remaining_route=route_to_selected().duplicate()
	if remaining_route.is_empty(): return
	visited_shops=[]
	travel(stop_at_shop)

func route_option(box,route:Array,y:float,width:float):
	var here=w.shop_zone(w.parties[w.player].king)
	var zone=route_store(route)
	var color=Color("4c3174")
	var n=w.parties[w.player].spells.size()
	if zone>=0:
		var btn=ui.button("✦  途经时进店   %d/4"%n,20,y,width,37,route_order.bind(true),color,HUD.PALE,16,box)
		var names=[]
		for k in route: names.append(w.cities[k].name)
		btn.tooltip_text=" → ".join(names)+"\n沿途商店暂停，购物不花行动力。"
	elif here>=0 and selected==w.parties[w.player].king:
		ui.button("✦  魔法商店   %d/4"%n,20,y,width,37,open_spell_shop.bind(here),color,HUD.PALE,16,box)

func march():
	if mode=="map" and selected not in w.neighbors(w.parties[w.player].king):
		route_order(false)
		return
	if mode!="map" or w.turn!=w.player: return
	var p=w.parties[w.player]
	var origin=p.king
	var ap=p.ap
	if not w.march(selected):
		done(false)
		return
	if not w.save():
		p.king=origin
		p.ap=ap
	elif w.cities[selected].owner!=w.player:
		tab=-1
		notice_text="已借驻"+w.cities[selected].name+("  ·  城池仍为中立" if w.cities[selected].owner==-1 else "")
		if p.ap==0: notice_text+="  ·  下回合可继续行动"
	map_ui()

func upgrade(): done(w.upgrade(selected))
func transfer(g): done(w.transfer(selected,g))
func supply(groups):
	if not w.can_manage(selected): return
	if not w.hex.is_empty():
		done(w.Recovery.supply(w,groups.map(func(g):return g.id)))
	else: done(Legion.supply(groups,w.parties[w.player],w.db))

func hex_rebuild(id:int):
	if mode!="map" or w.hex.is_empty() or not w.can_manage(selected): return
	done(w.Recovery.rebuild(w,id))

func supply_all():
	var army=w.cities[selected].extra.duplicate()
	if selected==w.parties[w.player].king: army+=w.parties[w.player].army
	supply(army)

func recruit(code,source=-1,source_tab=-1):
	if mode!="map" or (source>=0 and (source!=selected or source_tab!=tab)): return
	if not w.can_manage(selected): return
	if tab==2: done(w.station(selected,code))
	elif tab in [1,3]: purchase_card(selected,code)

func purchase_card(city,code):
	# Only present the new stock after the campaign checkpoint succeeds.
	# Preserve dictionary identity for the hand shared with the board.
	var p=w.parties[w.player]
	var c=w.cities[city]
	var previous=[p.gold,p.hand.duplicate(),p.ledger.duplicate(true),c.sold.duplicate(),
		w.sites.duplicate(true),w.dragon_ready,w.logbook.duplicate()]
	if not w.buy(city,code):
		done(false)
		return
	if w.save():
		purchase=code
		purchase_cost=previous[0]-p.gold
	elif not w.hex.is_empty(): w.rollback(hex_before)
	else:
		p.gold=previous[0]
		p.hand.assign(previous[1])
		p.ledger.assign(previous[2])
		c.sold.assign(previous[3])
		w.sites.assign(previous[4])
		w.dragon_ready=previous[5]
		w.logbook.assign(previous[6])
	map_ui()

func diplomacy(i):
	if mode!="map" or w.turn!=w.player or i==w.player or i<0 or i>=w.parties.size(): return
	var p=w.parties[w.player]
	if p.ally!=i and not w.can_invite(i): return
	# A refusal still spends this turn's invitation. Persist the outcome once.
	w.pact(i)
	notice_text=w.logbook[0] if not w.logbook.is_empty() else ""
	if not w.save():
		if not w.hex.is_empty():
			w.rollback(hex_before)
			map_ui()
			return
		mode="save_reply"
		show_reply_error()
		return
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
	var spent=ledger.recruit+ledger.upgrade+ledger.supply+ledger.get("site",0)+ledger.get("magic",0)
	var opening=p.gold+spent-ledger.income
	var troops=0
	for k in w.lands(w.player): troops+=w.cities[k].extra.size()
	ui.rect(0,0,1440,900,INK)
	ui.label("王国收支    /    "+w.cfg.races[w.player],80,58,914,67,33,GOLD,0)
	ui.button("返回沙盘",1150,64,205,53,map_ui,ACTIVE,GOLD)
	ui.label("第 %d 轮   ·   %s   ·   地图 %d   ·   AI %d   ·   座次 %s   ·   %s"%[w.cycle,w.db.profile_name,w.map_snapshot.map_seed,w.campaign_seed,w.seats,w.map_snapshot.variant],82,132,1186,38,18,MUTED,0)
	var left=[["期初金币",opening],["累计税收",ledger.income],["购入军团",-ledger.recruit],["城市升级",-ledger.upgrade],["补给军费",-ledger.supply],["现有金币",p.gold]]
	var right=[["城池",w.lands(w.player).size()],["下轮预计收入" if w.duel else "当前每轮税收",w.income(w.player)],["随军 / 驻军","%d / %d"%[p.army.size(),troops]],["未使用手牌",w.cards(p)],["夺城 / 进攻","%d / %d"%[ledger.conquests,ledger.attacks]],["守住 / 防守","%d / %d"%[ledger.holds,ledger.defenses]]]
	if ledger.get("site",0)>0: left.insert(5,["历史地块支出",-ledger.site])
	left.insert(left.size()-1,["购入魔法",-ledger.get("magic",0)])
	right.insert(4,["携带魔法","%d / 4"%p.spells.size()])
	right.append(["已占地块",w.sites.values().filter(func(s): return s.owner==w.player).size()+int(w.lair_owner()==w.player)])
	var q={}
	if not w.hex.is_empty():
		q=w.Budget.quote(w,w.player)
		var r=p.recovery
		left[2][0]="购兵与晋升牌"
		left[4][0]="补给与重建实付"
		if left.size()<8: left.insert(6,["累计使用补兵抵扣",r.spent])
		right=[["本轮实收  ·  基础 %d + 城税 %d"%[p.tax_base,p.tax_lands],p.tax_base+p.tax_lands],
			["下轮预计实收  ·  袭扰扣 %d"%q.raid,q.net],["国库 / 实兵（含外派）","%d / %d"%[q.cash,q.troops]],
			["库存兵牌 / 晋升牌","%d / %d"%[q.cards,q.promotions]],["军费已用 / 额度","%d / %d"%[q.used,q.cap]],
			["本轮新增 / 预计下轮新增抵扣","%d / %d"%[r.received,q.grant]],["待重建原团","%d 团"%r.fallen.size()],
			["抵扣余额 / 待补费用","%d / %d"%[q.carry,q.missing]]]
	for side in 2:
		var x=80+side*651
		var table=left if side==0 else right
		for i in table.size():
			var y=195+i*71
			ui.rect(x,y,626,69,Color("142638") if i%2==0 else Color("183043"))
			ui.label(table[i][0],x+25,y,372,68,22,HUD.PALE,0)
			var amount=table[i][1]
			ui.label(str(amount) if amount is String else "%d"%amount,x+388,y,209,68,24,GOLD if i==7 else ICE,2)
	if q:
		var rule=w.Budget.status_text(p,q)
		ui.label(rule,82,773,1276,40,18,HUD.SUN,0)
		ui.label("超出额度的税款只抵真实战损。扎营或驻城补给时先抵后付，整团阵亡可在己城「守军」重建原团。",82,815,1276,41,17,MUTED,0)
		return
	ui.label("本轮实收 %d 金（底薪 %d，城税 %d）。前两城各 80 金，第 3～6 城各 60 金，之后各 40 金。"%[p.tax_base+p.tax_lands,p.tax_base,p.tax_lands] if w.duel else "收入按回合开始时的领地结算。旧版存档从首次载入时起记账。",82,771,1220,54,18,MUTED,0)

func show_report():
	mode="report"
	ui.clean()
	var r=w.last_report
	var title=("守城" if r.defense else "攻城") if r.city>=0 else "野战"
	var outcome=["胜利","战败","平局"][int(r.winner)]
	ui.rect(0,0,1440,900,INK)
	ui.label("第 %d 轮   /   %s   /   %s%s"%[r.cycle,w.cities[int(r.city)].name if r.city>=0 else "野外",title,outcome],52,39,1086,63,30,GOLD,0)
	ui.button("返回沙盘" if w.ended<0 else "返回结局",1190,47,193,50,map_ui if w.ended<0 else proceed,ACTIVE,GOLD)
	ui.label("战斗 %.1f 秒     我方损失 %d 人     敌方损失 %d 人     战斗编号 %d"%[r.seconds,r.losses[0],r.losses[1],r.id],55,105,1324,55,20,ICE,0)
	var reward=w.capture_card(r)
	if r.has("relief"):
		var a=r.relief
		ui.label("守方城援   %d 波   ·   到场 %d 人   ·   损失 %d 人"%[a.waves,a.arrived,a.lost],774,149,594,31,16,HUD.SUN,2)
	if r.get("spells",[]).size()+r.get("enemy_spells",[]).size()>0:
		ui.label("施放魔法    我方 %d 次    对方 %d 次"%[r.spells.size(),r.enemy_spells.size()],55,149,710,31,16,HUD.MUTED,0)
	if reward!="":
		ui.icon("cards",987,132,.83,GOLD)
		ui.text("战斗奖励  ·  "+w.db.units[reward].name+" ×1",1010,107,372,50,19,HUD.SUN,0)
	var xs=[19,253,478,706,956,1123]
	var titles=["参战军团","出战  →  生还","处理结果","保留军团","当前经验" if w.hex.is_empty() else "剩余生命","补给费用"]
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
			elif line.final!=line.code: columns[2]="晋升  ·  生命 %d"%line.health if w.duel else "整团晋升"
			elif not line.entered: columns[2]="未上场"
			elif line.fought: columns[2]="交战幸存"
			else: columns[2]="未交战"
			columns[3]=final.name+"   %d/%d"%[line.count,final.count]
			if line.kind!="fixed":
				columns[4]="满阶" if final.next=="" else "%d / %d"%[line.new_xp,final.tier+1]
				if not w.hex.is_empty(): columns[4]=str(line.health)
				columns[5]=str(int(line.cost))+" 金"
		ui.rect(0,y,1328,62,Color("142638"),Color.TRANSPARENT,5,list)
		for i in columns.size():
			var color=HUD.PALE
			if i==2: color=PINK if line.replaced or not line.remaining else ICE
			ui.label(columns[i],xs[i],y,220,60,17,color,0,list)
		y+=67
	list.custom_minimum_size.y=maxi(70,y)
	ui.label("晋升保留总生命比例，最低 50%。未晋升的军团保留逐人伤势。" if w.duel else "未晋升的军团保留逐人伤势。补给费用按结算时的伤势计算。",55,838,1318,42,16,MUTED,0)

func end_turn():
	if not w.hex.is_empty():
		if w.end_orders(): hex_commit()
		return
	if w.parties[w.player].counter>=0:
		mode="surrender"
		ui.clean()
		ui.label("放弃反攻后，你将退出本次战役。",200,336,1040,68,27,GOLD)
		ui.button("返回沙盘",471,440,231,53,map_ui,ACTIVE)
		ui.button("确认放弃",738,440,231,53,confirm_turn)
	else: confirm_turn()

func confirm_turn():
	if not w.hex.is_empty():
		w.eliminate(w.player)
		w.check_end()
		w.Raids.reconcile(w)
		hex_commit()
		return
	w.next()
	proceed()

# The old atlas and its saves retain their original routes and interfaces.
func hex_ui():
	var reuse=is_instance_valid(map_view) and map_view is HexMap and map_view.get_parent()==ui.panel and map_view.w==w
	if is_instance_valid(map_hand): map_offset=map_hand.offset
	map_hand=null
	var bottom=678 if map_camera.get("hand_open",false) else HEX_BAR_Y
	if reuse: ui.clean(map_view)
	else:
		ui.clean()
		map_view=ui.place(HexMap.new(),-ui.panel.position.x,72,1440+2*ui.panel.position.x,HEX_BAR_Y-72)
	map_panel=null
	hover_panel=null
	siege=false
	hex_before=w.checkpoint()
	var p=w.parties[w.player]
	map_view.size.y=bottom-72
	map_view.bind(self)
	bars(bottom)
	map_header(p)
	if bottom==HEX_BAR_Y: hex_compact(p)
	else: map_footer(p)
	var district=w.map_snapshot.cells[p.king_hex].district
	var count=0
	for i in 3:
		if w.cities[3*district+i].owner==w.player: count+=1
	var banner=ui.art("tag",22,91,233,42,GOLD)
	map_view.district_tag=banner
	map_view.place_district()
	ui.icon("shield",25,21,.71,ICE,banner)
	ui.label(w.cities[3*district].name+"辖区    %d / 3"%count,45,1,177,40,16,HUD.SUN,1,banner)
	if menu_open: map_menu(p)
	elif tab==4: lair_panel(p)
	elif tab==3: site_panel(w.site_at(selected),w.cities[selected].owner==w.player,p)
	elif tab==5: hex_preview()
	elif tab==6: hex_camp(p)
	elif tab==7: hex_dispatch()
	elif tab==8: hex_manual()
	elif tab>=0 and w.can_manage(selected): own_city(w.cities[selected],p)
	else:
		tab=-1
		if map_view.planning:
			var bar=ui.art("tag",1140,90,278,45,GOLD)
			ui.label("可达   ·   余 %d 点"%p.ap,12,1,159,43,16,Color("8ff5c8"),1,bar)
			ui.icon("swords",187,22,.68,PINK,bar)
			ui.label("交战",202,1,56,43,16,HUD.PALE,1,bar)
		else:
			for a in w.hex.armies:
				if a.victim==w.player and not a.returning:
					var warning_button=ui.action(hex_title(a)+" → "+w.cities[a.target].name+"  ·  "+w.Raids.status(w,a),985,91,433,44,hex_track.bind(a.id),"danger","swords",16)
					warning_button.tooltip_text="%s  ·  %d 团，军力 %d\n%s"%[hex_destination(a),a.troops.size(),roundi(w.power(a.troops)),hex_progress(a)]
					break
	if purchase!="":
		if is_instance_valid(map_hand): map_hand.flash(purchase)
		purchase=""
		purchase_cost=0
	var warning=w.last_save_error if w.last_save_error!="" else notice_text
	if p.counter>=0: warning="末城反攻  ·  自动返回%s，每轮最多 %d 点"%[w.cities[p.counter].name,w.cfg.ap]
	if warning!="":
		var note=ui.art("tag",303,92,633,42,GOLD)
		ui.label(warning,7,0,619,42,16,HUD.PALE,1,note)
		if p.counter<0:
			var tween=note.create_tween()
			tween.tween_interval(2.5)
			tween.tween_property(note,"modulate:a",0.,.35)
			tween.tween_callback(note.queue_free)
	notice_text=""

func hex_card_count(p):
	var count=w.cards(p)+p.spells.size()
	for amount in p.promotions.values(): count+=amount
	return count

func hex_toggle_hand():
	map_camera.hand_open=not map_camera.get("hand_open",false)
	map_ui()

func hex_compact(p):
	var y=HEX_BAR_Y
	ui.portrait(portraits,field.models,w.cfg.codes[w.player]+"K",19,y+11,46,61)
	ui.text("随军 %d 团"%p.army.size(),78,y+9,112,32,17,HUD.SUN,0)
	ui.label("军力 %d"%roundi(w.power(p.army)),78,y+40,112,30,16,ICE,0)
	for i in mini(4,p.army.size()):
		var g=p.army[i]
		var x=192+i*54
		var box=ui.portrait(portraits,field.models,g.code,x,y+13,45,55,null,Color("5d8199"))
		box.mouse_filter=Control.MOUSE_FILTER_STOP
		box.tooltip_text="%s  ·  %d 名  ·  生命 %d"%[w.db.units[g.code].name,g.hp.size(),Legion.health(g)]
	ui.rect(417,y+15,1,54,Color("4c647b"),Color.TRANSPARENT,0)
	ui.action("手牌  %d 张  ▲"%hex_card_count(p),437,y+18,189,48,hex_toggle_hand,"on","cards",17)
	hex_footer(p,true)

func hex_footer(p,compact=false):
	if tab>=0 or menu_open: return
	var y=HEX_BAR_Y+18 if compact else 711
	if p.counter>=0:
		ui.action("定位国王",1035,y,172,51,locate_king,"on","crown",18)
		ui.action("放弃反攻",1222,y,174,51,hex_surrender,"danger","",17)
		ui.label("反攻期间不能采购、扎营或改变目的地",630 if compact else 1018,y+4 if compact else 802,396,42,16,MUTED)
		return
	var x=739 if compact else 1035
	var h=48 if compact else 51
	ui.action("定位国王",x,y,153 if compact else 173,h,locate_king,"on","crown",17)
	x=902 if compact else 1220
	if w.can_manage(p.king):
		ui.action("城内商店",x,y,176,h,hex_trade,"plain","coin",17)
	else:
		ui.action("扎营补给",x,y,176,h,hex_panel.bind(6),"plain","",17,null,1).disabled=p.king>=0 or p.camped or p.ap<1
	x=1088 if compact else 1035
	if not compact: y=776
	var step=111 if compact else 123
	ui.action("军情  %d"%w.hex.armies.size(),x,y,step-10,h if compact else 43,hex_panel.bind(7),"plain","",16)
	ui.action("找敌王",x+step,y,step-10,h if compact else 43,hex_rival,"plain","",16)
	ui.action("全图",x+2*step,y,step-8,h if compact else 43,map_view.overview,"plain","",16)
	var hint_text="点击王冠规划路线" if not map_view.planning else "选择目的地  ·  右键取消"
	if compact: hint_text="点王冠规划" if not map_view.planning else "右键取消"
	if p.camped: hint_text="本轮已扎营"
	if compact: ui.label(hint_text,627,y+4,111,40,15,MUTED)
	else: ui.label(hint_text,1035,831,361,40,15,MUTED)

func hex_panel(index):
	tab=index
	menu_open=false
	if index==6: camp_ids=[]
	map_ui()

func hex_trade():
	var k=w.parties[w.player].king
	if w.can_manage(k): HexTradeUI.new().open(self,k)

func hex_rival():
	var n=w.parties.size()
	for j in range(1,n+1):
		var i=(map_camera.get("last_rival",w.player)+j)%n
		if i==w.player or w.parties[i].out: continue
		map_camera.last_rival=i
		notice_text=w.cfg.races[i]+"国王  ·  "+("野外" if w.parties[i].king<0 else w.cities[w.parties[i].king].name)
		close_panel()
		map_view.center_cell(w.parties[i].king_hex)
		return

func hex_click(k):
	if k<0:
		close_panel()
		return
	var p=w.parties[w.player]
	var t=w.map_snapshot.cells[k]
	if k==p.king_hex:
		if w.can_manage(t.city): select(t.city,0)
		else: locate_king()
		return
	if t.city<0 and not map_view.planning and w.occupant(k).is_empty() and w.crown(k)<0:
		close_panel()
		return
	selected=t.city
	map_camera.target=k
	hex_quote=map_view.routes.get(k,{}).duplicate(true)
	hex_panel(5)

func hex_preview():
	var k=map_camera.target
	var t=w.map_snapshot.cells[k]
	var p=w.parties[w.player]
	var city=t.city>=0
	var c=w.cities[t.city] if city else {}
	var a=w.occupant(k)
	var rival=w.crown(k)
	var title=c.name if city else (hex_title(a) if a else HexMap.TYPES[t.kind])
	var box=side_frame(title,Continent.TIERS[c.level] if city else "",false)
	var guards=w.defense(c) if city else (w.parties[rival].army if rival>=0 else [])
	if a: guards=guards+a.troops
	var hostile=hex_quote.get("hostile",false)
	var color=PINK if hostile else ICE
	var caption="野外停留" if t.cost>0 else "禁止通行"
	if city: caption=("中立" if c.owner<0 else w.cfg.races[c.owner])+"   ·   "+Continent.Insignia.specialty(w,c.id)
	elif a: caption="野战拦截  ·  "+w.Raids.status(w,a)
	elif t.cost>0: caption+="   ·   进入需 %d 点"%t.cost
	ui.label(caption,17,79,376,42,18,color,1,box)
	var limit=p.ap
	var stop=p.king_hex
	for cell in hex_quote.get("path",[]):
		var fee=w.map_snapshot.cells[cell].cost
		if fee>limit: break
		limit-=fee
		stop=cell
	var cost=hex_quote.get("cost",0)
	var fits=stop==k
	if city or not guards.is_empty():
		ui.label("我方随军  %d 团                    对方  %d 团"%[p.army.size(),guards.size()],18,135,374,35,16,HUD.PALE,1,box)
		var mine=roundi(w.power(p.army))
		var theirs=roundi(w.power(guards))
		ui.text(str(mine),26,173,145,48,27,ICE,0,box,"number")
		ui.text(str(theirs),230,173,154,48,27,color,2,box,"number")
		var split=roundi(358.*mine/maxi(1,mine+theirs))
		ui.rect(26,224,358,6,color,Color.TRANSPARENT,2,box)
		if split: ui.rect(26,224,split,6,ICE,Color.TRANSPARENT,2,box)
		var reward=city and hostile and w.first_capture_available(c) and (not c.neutral.is_empty() or (a and a.pack>=0 and not a.troops.is_empty()))
		var owned=city and c.owner>=0
		if owned: ui.label(w.relief_text(c),14,237,382,35,15,HUD.SUN,1,box)
		var list=hex_scroll(box,278 if owned else 245,181 if owned else (173 if reward else 214),guards.size()*52)
		if reward:
			ui.icon("cards",42,443,.68,GOLD,box)
			ui.text("首次攻占可获得一张参战守军卡",62,422,326,40,16,HUD.SUN,0,box)
		for i in guards.size():
			var g=guards[i]
			ui.portrait(portraits,field.models,g.code,4,i*52,37,46,list,ICE)
			ui.label("%s     %d 人"%[w.db.units[g.code].name,g.hp.size()],53,i*52,285,48,16,HUD.PALE,0,list)
	elif t.cost>0:
		ui.icon("flag",205,251,2.1,GOLD,box)
		ui.label("可以在此结束行动\n野外过夜不回血，扎营只补随军",18,304,374,91,17,HUD.PALE,1,box)
	if city and w.sites.has(str(c.id)): ui.action("生物招募  ·  "+w.site_at(c.id).name,23,469,364,40,select.bind(c.id,3),"plain","",16,box)
	var msg="没有可通行路线" if t.cost>0 else "不可通行"
	if not w.can_fight(w.player) and (city or a): msg="需要随军或兵牌才能接战"
	if cost>0: msg="合计 %d 点    ·    本轮消耗 %d    ·    余 %d"%( [cost,p.ap-limit,limit] )
	ui.label(msg,20,525,370,43,17,GOLD,1,box)
	if cost>0:
		var tip="只走到本轮落点，下轮重新下令" if not fits else ("取消布阵不扣最后一步" if hostile else "抵达后仍可使用剩余行动力")
		ui.label(tip,17,575,376,43,16,MUTED,1,box)
		if not fits:
			ui.action("查看本轮落点",25,625,362,44,map_view.center_cell.bind(stop),"plain","flag",16,box)
	var action=("进攻" if city else "截击") if hostile and fits else ("行军" if fits else "走到本轮落点")
	ui.action(action,23,690,364,60,hex_confirm,"danger" if hostile and fits else "on","",20,box,p.ap-limit).disabled=stop==p.king_hex or p.counter>=0

func hex_scroll(box,y,height,total):
	var area=ui.place(ScrollContainer.new(),22,y,367,height,box)
	area.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var list=Control.new()
	area.add_child(list)
	list.custom_minimum_size=Vector2(346,maxi(1,total))
	return list

func hex_camp(p):
	var box=side_frame("扎营补给","",false)
	ui.label("每轮一次   ·   选择缺员随军",15,88,380,40,17,ICE,1,box)
	var groups=p.army.filter(func(g): return Legion.cost(g,w.db)>0)
	var list=hex_scroll(box,148,418,groups.size()*78)
	var sum=0
	for i in groups.size():
		var g=groups[i]
		var fee=Legion.cost(g,w.db)
		var chosen=g.id in camp_ids
		if chosen: sum+=fee
		var y=i*78
		ui.portrait(portraits,field.models,g.code,1,y,51,64,list,ICE)
		ui.label(w.db.units[g.code].name,62,y,175,34,16,HUD.PALE,0,list)
		ui.label("生命 %d / %d"%[Legion.health(g),w.db.units[g.code].hp*w.db.units[g.code].count],62,y+32,170,28,14,MUTED,0,list)
		ui.action("%d 金"%fee,231,y+10,106,44,hex_pick.bind(g.id),"on" if chosen else "plain","",16,list)
	if groups.is_empty(): ui.label("随军已满员",20,285,370,64,18,MUTED,1,box)
	var discount=mini(sum,p.recovery.credit)
	ui.label("已选 %d 团    ·    补给费 %d    ·    可抵 %d"%[camp_ids.size(),sum,p.recovery.credit],20,578,370,41,16,ICE,1,box)
	ui.label("抵扣 %d    ·    实付 %d 金"%[discount,sum-discount],20,623,370,43,18,GOLD,1,box)
	ui.action("确认补给",24,686,362,58,hex_supply,"on","",20,box,1).disabled=sum<=0 or sum-discount>p.gold or p.ap<1 or p.camped

func hex_pick(id):
	if id in camp_ids: camp_ids.erase(id)
	else: camp_ids.append(id)
	map_ui()

func hex_supply():
	var ok=w.camp(camp_ids)
	if ok:
		notice_text="随军补给完毕"
		tab=-1
	done(ok)

func hex_title(a):
	return (w.cfg.races[a.owner]+"军" if a.owner>=0 else w.db.site_defs[a.pack].name+"兽群")

func hex_track(id):
	map_camera.track=id
	map_camera.plan=false
	var a=w.column(id)
	if a: notice_text=hex_destination(a)+"   ·   "+hex_progress(a)
	close_panel()
	if a: map_view.center_cell(a.cell)

func hex_destination(a):
	var dest=a.home if a.returning else a.target
	var goal=w.cities[dest].name if dest>=0 else "待命"
	return "撤回 "+goal if a.returning else w.cities[a.origin].name+" → "+goal

func hex_progress(a):
	var walked="已走 %d 格，"%a.steps if a.has("steps") else ""
	return "%s余 %d 格  ·  %s"%[walked,a.path.size(),w.Raids.status(w,a)]

func hex_dispatch():
	var box=side_frame("军情","",false)
	ui.label("点选部队查看行军路线",18,84,374,38,17,ICE,1,box)
	var list=hex_scroll(box,150,584,w.hex.armies.size()*134+w.logbook.size()*60+58)
	var y=0
	for a in w.hex.armies:
		var color=PINK if a.victim==w.player and not a.returning else ICE
		var next="待命"
		if a.path:
			var tile=w.map_snapshot.cells[a.path[0]]
			next=HexMap.TYPES[tile.kind]+" (%d,%d)"%[tile.q,tile.r]
		ui.action(hex_title(a)+"  "+hex_destination(a),4,y,333,42,hex_track.bind(a.id),"plain","swords",16,list)
		var detail="%d 团  ·  军力 %d  ·  下一格 %s\n%s"%[a.troops.size(),roundi(w.power(a.troops)),next,hex_progress(a)]
		var line=ui.label(detail,6,y+42,330,85,15,color,1,list)
		line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		y+=134
	if y==0: ui.label("目前没有在途部队",5,0,334,50,17,MUTED,1,list)
	y+=51
	for line in w.logbook:
		var txt=ui.label(line,7,y,330,58,15,HUD.PALE,0,list)
		txt.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		y+=60

func hex_manual():
	var box=side_frame("行军图例","",false)
	var entries=[
		["出发","每轮 %d 点行动力。点王冠查看可达范围，按 K 保持倍率定位选王。悬停查看路线总消耗。"%w.cfg.ap],
		["地形","所有可通行地块每格 1 点。山脉、火山、深水不可走，过河需走桥梁或浅滩。"],
		["接敌","交叉双剑表示要战斗。王国城池每轮首次守城可获 1～3 波临时援军。军团全灭立即战败。"],
		["补给","野外扎营花 1 点。补兵先抵扣再付金币。驻己城点「守军」可重建原团，抵扣余额见「收支」。"],
		["军情","发令当轮出发。新派王国军每轮 4 格，兽群 2 格。沿红色虚线截击，按 J 找敌王。"],
		["领土","占齐辖区三城会改变地貌。其他王国全部出局即胜，末城反攻仍算在场。"]]
	for i in entries.size():
		var y=86+i*96
		ui.label(entries[i][0],28,y,353,32,18,GOLD,0,box)
		var line=ui.label(entries[i][1],28,y+30,351,74,16,HUD.PALE,0,box)
		line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

	for i in 5:
		var code="HOUEC"[i]
		var title=["人类","兽人","亡灵","精灵","中立"][i]
		var col=HexMap.Realm.COLORS[code]
		var key=ui.art("tag",25+i*73,684,68,46,col,box)
		ui.icon(HexMap.Plates.CRESTS[code],16,23,.56,col,key)
		ui.text(title,28,0,38,46,14,col,1,key)

func hex_confirm():
	var start=w.parties[w.player].king_hex
	if not w.command(map_camera.target,hex_quote):
		notice_text="路线已改变，请重新选择"
		close_panel()
		return
	if not w.save():
		w.rollback(hex_before)
		close_panel()
		return
	var steps=[start]
	for k in hex_quote.path:
		if not w.hex.pending.is_empty() and k==w.hex.pending.target: break
		if w.parties[w.player].king_hex==start: break
		steps.append(k)
		if k==w.parties[w.player].king_hex: break
	mode="hex_move"
	hex_march_hud()
	map_view.play_path(steps)
	if not map_view.moving: hex_arrived()

func hex_march_hud():
	ui.clean(map_view)
	map_view.size.y=HEX_BAR_Y-72
	bars(HEX_BAR_Y)
	ui.label("国王行军     ·     剩余 %d 点行动力"%w.parties[w.player].ap,20,9,1400,54,21,HUD.SUN)
	ui.label("空格跳过行军动画",20,HEX_BAR_Y+18,1400,46,18,MUTED)

func hex_arrived():
	map_camera.plan=false
	map_camera.target=-1
	map_camera.focus=map_view._world(w.parties[w.player].king_hex)
	proceed()

func hex_commit():
	if not w.save():
		w.rollback(hex_before)
		map_ui()
		return
	map_camera.plan=false
	map_camera.track=-1
	proceed()

func hex_backdrop():
	if not is_instance_valid(map_view) or map_view.get_parent()!=ui.panel or not map_view is HexMap:
		ui.clean()
		map_view=ui.place(HexMap.new(),-ui.panel.position.x,72,1440+2*ui.panel.position.x,HEX_BAR_Y-72)
	else: ui.clean(map_view)
	map_view.size.y=HEX_BAR_Y-72
	map_view.bind(self)
	bars(HEX_BAR_Y)
	var p=w.parties[w.player]
	ui.label("第 %d 轮     ·     %s     ·     %d 座城池"%[w.cycle,w.cfg.races[w.player],w.lands(w.player).size()],20,9,1400,54,21,HUD.SUN)
	ui.label(w.logbook[0] if w.logbook else "各国动向",20,HEX_BAR_Y+10,1400,60,21,HUD.PALE)

func hex_continue():
	if w.hex.pending.is_empty():
		w.advance_phase()
		if not w.save():
			w.save_blocked=true
			hex_save_error()
			return
		if map_camera.get("motion",true) and not w.trails.is_empty() and w.ended<0:
			var ids=[]
			for id in w.trails:
				var unit=w.column(id)
				if not unit or w.trails[id].size()<2: continue
				if unit.victim==w.player and not unit.returning: ids.push_front(id)
				else: ids.append(id)
			if ids:
				var a=w.column(ids[0])
				mode="hex_move"
				watch_camera=map_camera.duplicate()
				map_view.watch_columns(ids)
				var title=hex_title(a)+"   "+hex_destination(a)
				if ids.size()>1: title+="   ·   共 %d 支军队行军"%ids.size()
				var strip=ui.art("tag",181,747,1078,58,GOLD)
				ui.text(title+"    "+hex_progress(a)+"    ｜    空格跳过",8,2,1062,54,17,ICE,1,strip)
				return
	hex_after_watch()

func hex_after_watch():
	if watch_camera:
		map_camera.assign(watch_camera)
		watch_camera={}
		map_view._project()
	if w.ended>=0 or w.hex.pending.is_empty():
		if w.logbook and w.logbook!=hex_before.get("logbook",[]): notice_text=w.logbook[0]
		proceed()
		return
	w.deploy_pending()
	if w.attack.involved:
		if w.undefended(): concede()
		else: launch_defense()
		return
	if not b.begin(): b.winner=1
	w.commit_encounter()
	mode="resolving"

func hex_save_error():
	mode="hex_save"
	ui.clean()
	ui.label(w.last_save_error,200,355,1040,62,22,PINK)
	ui.action("重试保存",597,446,246,56,hex_retry,"on","",19)

func hex_retry():
	if w.save():
		w.save_blocked=false
		proceed()
	else: hex_save_error()

func hex_surrender():
	mode="surrender"
	ui.clean()
	ui.label("确认放弃末城反攻并退出本次战役？",160,324,1120,66,25,GOLD)
	ui.button("返回沙盘",471,440,231,58,map_ui,ACTIVE)
	ui.button("放弃反攻",738,440,231,58,confirm_turn)
