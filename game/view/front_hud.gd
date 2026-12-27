extends Control

const Art=preload("regalia.gd")
const Radar=preload("front_radar.gd")
const EDGE=Color("b3854d")
var game
var radar
var clock
var counts=[]
var pause
var speeds=[]
var readouts=[]
var overview
var marks
var actions
var status
var extra
var tracked
var finish_button
var quick
var menu_btn
var total=0

func build(app):
	game=app
	var ui=game.ui
	var sim=game.b
	mouse_filter=MOUSE_FILTER_IGNORE
	marks=ui.place(preload("army_marks.gd").new(),0,0,1440,900,self)
	marks.build(game)
	var place="演武场" if game.training else game.w.cities[game.w.attack.city].name
	var round_name="训练" if game.training else "第 %d 轮"%game.w.cycle
	ui.icon("castle",37,31,.93,ui.SUN,self)
	ui.text(place,65,4,124,53,26 if place.length()<=4 else 20,ui.SUN,0,self,"title")
	ui.text(round_name,187,3,93,54,17,ui.PALE,1,self)
	# The crown menu keeps secondary controls off the battlefield.
	menu_btn=ui.action("战况",302,10,82,39,_menu,"plain","crown",15,self)
	ui.icon("shield",511,22,.78,ui.ICE,self)
	ui.icon("swords",929,22,.78,ui.PINK,self)
	for side in 2:
		var tint=ui.PINK if side else ui.ICE
		ui.label("敌军" if side else "我方",851 if side else 537,2,51,39,17,tint,1,self)
		counts.append(ui.text("",793 if side else 586,0,61,45,26,ui.PALE,1,self,"number"))
	clock=ui.text("",651,1,138,53,30,ui.PALE,1,self,"number")
	pause=ui.action("Ⅱ",1044,10,48,40,game.toggle_pause,"plain","",18,self)
	pause.tooltip_text="暂停 / 继续   空格"
	for i in 3:
		speeds.append(ui.action(["0.5×","1×","2×"][i],1098+i*65,10,59,40,game.set_speed.bind([.5,1.,2.][i]),"plain","",15,self))
	if game.training:
		quick=ui.action("重新演武",1295,10,128,40,game.exercise.bind(game.stress),"plain","",16,self)
	else:
		quick=ui.action("快速结算",1295,10,128,40,game.fast_forward,"plain","",16,self)
	radar=ui.place(Radar.new(),21,726,230,149,self)
	for n in sim.hand.values(): total+=n
	if total>0:
		ui.icon("cards",403,871,.8,ui.GOLD,self)
		ui.text("手牌  %d"%total,424,851,91,39,17,ui.PALE,0,self)
	var guide=ui.action("F1",483,852,37,35,game.show_guide,"plain","",13,self)
	guide.tooltip_text="行军手册"
	ui.label("军团人数",914,812,76,45,16,ui.MUTED,1,self)
	for i in 3:
		var btn=ui.action(game.field.BAR_NAMES[i],999+89*i,812,84,45,game.toggle_vitals.bind(i),"plain","",16,self)
		btn.tooltip_text=["每团显示当前人数，悬停看详情，点击锁定","指向或锁定军团时展开人数","仅保留王冠和顶部汇总"][i]+"   ·   H 切换"
		readouts.append(btn)
	overview=ui.action("全场总览",1275,812,120,45,game.reset_overview,"on","",16,self)
	overview.tooltip_text="滚轮缩放战场   ·   Home 恢复自动取景"
	tracked=ui.art("tag",483,675,474,52,ui.ICE,self)
	ui.text("按住手牌拖至战场  ·  松手部署  ·  Esc 取消",0,0,474,52,17,ui.PALE,1,tracked)
	tracked.hide()
	actions=ui.art("frame",17,74,304,333,ui.GOLD,self)
	actions.mouse_filter=MOUSE_FILTER_STOP
	status=ui.text("",14,17,276,38,18,ui.SUN,1,actions)
	ui.action("行军手册  F1",19,69,127,43,game.show_guide,"plain","",15,actions)
	ui.action("兵种图鉴",156,69,127,43,game.open_atlas,"plain","",15,actions)
	extra=ui.label("",15,121,274,37,15,ui.ICE,1,actions)
	ui.action("人数  H",19,167,127,43,game.toggle_vitals,"plain","",15,actions)
	ui.action("特效  F",156,167,127,43,game.toggle_effects,"plain","",15,actions)
	ui.action("收起",19,220,264,42,_menu,"on","",15,actions)
	if game.training:
		ui.action("布阵",19,272,75,40,game.exercise.bind(false,true),"plain","",14,actions)
		ui.action("百人" if game.stress else "五百人",102,272,84,40,game.exercise.bind(not game.stress),"plain","",14,actions)
		ui.action("主菜单",194,272,89,40,game.menu,"plain","",14,actions)
	else: ui.label("按空格暂停或继续",18,268,266,41,16,ui.MUTED,1,actions)
	actions.hide()
	finish_button=ui.action("战后结算",615,413,210,61,game.finish,"gold","flag",21,self)
	finish_button.hide()

func _menu():
	actions.visible=not actions.visible
	_style(menu_btn,actions.visible)
	refresh()

func _style(button,active):
	var skin="on" if active else "plain"
	if button.get_meta("skin")!=skin:
		button.set_meta("skin",skin)
		button.queue_redraw()

func refresh():
	var sim=game.b
	var ended=sim.winner>=0
	clock.text=game.clock_label.text
	pause.text="▶" if sim.paused else "▮▮"
	pause.disabled=ended
	if not game.training: quick.disabled=ended
	finish_button.visible=not game.training and ended
	for side in 2: counts[side].text=str(sim.counts[side])
	for i in 3:
		_style(speeds[i],sim.speed==[.5,1.,2.][i])
		_style(readouts[i],game.field.bar_mode==i)
		readouts[i].disabled=ended
	overview.disabled=ended
	if actions.visible:
		status.text="演武场  ·  独立阵容" if game.training else ("国王   "+game.king_hp.text)
		extra.text="人数  %s       特效  %s"%[game.field.BAR_NAMES[game.field.bar_mode],"开" if game.field.show_effects else "关"]
	radar.sync(game.field,sim)
	marks.sync()

func _draw():
	var ink=Color("091427f5")
	Art.plate(self,Rect2(-10,-12,299,72),Color("122238"),ink,EDGE,9,1.6)
	draw_line(Vector2(181,16),Vector2(181,43),Color("455974"))
	var wing=[Vector2(446,0),Vector2(994,0),Vector2(974,50),Vector2(466,50),Vector2(446,0)]
	draw_colored_polygon(wing,ink)
	Art.line(self,wing,EDGE,1.7)
	for side in 2:
		draw_set_transform(Vector2(720,0),0,Vector2(-1 if side else 1,1))
		Art.shape(self,[-241,44,-66,44,-66,47,-237,47],Color("69d8fc") if not side else Color("ff8765"))
	draw_set_transform(Vector2.ZERO)
	Art.plate(self,Rect2(650,-12,140,78),Color("2b4561"),ink,Art.GOLD,10,1.7)
	draw_line(Vector2(684,64),Vector2(756,64),Art.GOLD,1)
	Art.gem(self,Vector2(720,64),7,Art.GOLD)
	Art.gem(self,Vector2(720,64),4,Art.INK)
