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
const Board=preload("../core/board.gd")
var overview
var remaining=Vector2.ZERO
var actions
var status
var extra
var tracked
var finish_button
var quick
var menu_btn
var total=0
var preparing=false

func build(app,deploy=false):
	game=app
	preparing=deploy
	var ui=game.ui
	var sim=game.b
	mouse_filter=MOUSE_FILTER_IGNORE
	var place="演武场" if game.training else game.w.engagement_name()
	var round_name="训练" if game.training else "第 %d 轮"%game.w.cycle
	ui.icon("castle",37,31,.93,ui.SUN,self)
	ui.text(place,65,4,124,53,26 if place.length()<=4 else 20,ui.SUN,0,self,"title")
	if sim.site.defender>=0:
		ui.text(round_name,178,3,115,25,15,ui.PALE,1,self)
		ui.text(sim.site.support_name(),178,27,115,26,16,ui.SUN,1,self)
	else:
		ui.text(round_name,187,3,93,54,17,ui.PALE,1,self)
	# The crown menu keeps secondary controls off the battlefield.
	if preparing:
		if game.training: ui.action("换阵",302,10,82,39,game.exercise.bind(false,true),"plain","",15,self)
		else: ui.label("列阵待命",301,9,121,42,18,ui.SUN,1,self)
	else:
		menu_btn=ui.action("战况",302,10,82,39,_menu,"plain","crown",15,self)
	for side in 2:
		var tint=Color("ffcfbb") if side else Color("bcf2ff")
		ui.icon("swords" if side else "shield",929 if side else 511,22,.78,tint,self)
		var title=ui.label("敌军" if side else "我方",851 if side else 537,2,51,39,17,tint,1,self)
		counts.append(ui.text("",793 if side else 586,0,61,45,26,ui.PALE,1,self,"number"))
		for label in [title,counts[side]]:
			label.add_theme_color_override("font_outline_color",Color("071222"))
			label.add_theme_constant_override("outline_size",3)
	clock=ui.text("",651,1,138,53,30,ui.PALE,1,self,"number")
	pause=ui.action("Ⅱ",998,10,41,40,game.toggle_pause,"plain","",18,self)
	pause.tooltip_text="暂停 / 继续   空格"
	for i in Board.SPEEDS.size():
		var value=Board.SPEEDS[i]
		speeds.append(ui.action(Board.speed_label(value),1045+i*68,10,64,40,game.set_speed.bind(value),"plain","",15,self))
	if preparing:
		clock.text="布 阵"
		clock.add_theme_font_size_override("font_size",23)
		pause.disabled=true
		if game.training: ui.action("百人" if game.stress else "五百人",1319,10,106,40,game.exercise.bind(not game.stress),"plain","",16,self)
		else: ui.action("快速结算",1319,10,106,40,game.fast_forward,"plain","",16,self)
		return
	if game.training:
		quick=ui.action("重新演武",1319,10,106,40,game.exercise.bind(game.stress),"plain","",16,self)
	else:
		quick=ui.action("快速结算",1319,10,106,40,game.fast_forward,"plain","",16,self)
	radar=ui.place(Radar.new(),21,726,230,149,self)
	if not sim.db.combat_v2:
		for n in sim.hand.values(): total+=n
	if total>0:
		ui.icon("cards",403,871,.8,ui.GOLD,self)
		ui.text("手牌  %d"%total,424,851,91,39,17,ui.PALE,0,self)
	var guide=ui.action("F1",483,852,37,35,game.show_guide,"plain","",13,self)
	guide.tooltip_text="行军手册"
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
	ui.action("战斗特效  F",19,167,264,43,game.toggle_effects,"plain","",15,actions)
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

func preview(numbers):
	for side in 2:
		counts[side].text=str(numbers[side])
		remaining[side]=1. if numbers[side]>0 else 0.
	for i in speeds.size(): _style(speeds[i],game.b.speed==Board.SPEEDS[i])
	queue_redraw()

func refresh():
	var sim=game.b
	var ended=sim.winner>=0
	clock.text=game.clock_label.text
	pause.text="▶" if sim.paused else "▮▮"
	pause.disabled=ended
	if not game.training: quick.disabled=ended
	finish_button.visible=not game.training and ended
	for side in 2: counts[side].text=str(sim.counts[side])
	for i in speeds.size():
		_style(speeds[i],sim.speed==Board.SPEEDS[i])
	overview.disabled=ended
	if actions.visible:
		status.text="演武场  ·  独立阵容" if game.training else ("国王   "+game.king_hp.text)
		extra.text="战斗特效已"+("开启" if game.field.show_effects else "关闭")
	radar.sync(game.field,sim)
	# Each wing measures survivors against soldiers actually deployed on that side.
	var deployed=Vector2.ZERO
	for group in sim.groups:
		if group.entered and group.kind!="king": deployed[group.team]+=group.hp.size()
	var next=Vector2.ZERO
	for side in 2:
		if deployed[side]>0: next[side]=clampf(sim.counts[side]/deployed[side],0.,1.)
	if next!=remaining:
		remaining=next
		queue_redraw()

func draw_strength(side):
	var ratio=remaining[side]
	var light=Color("69d8fc") if side==0 else Color("ff8765")
	var top=Color("2076ad") if side==0 else Color("b8412d")
	var bottom=Color("103952") if side==0 else Color("602329")
	# Mirror the slanted outer edge. Each half drains towards the clock.
	var start=Vector2(-69,0)
	var end=Vector2(-69,49)
	var a=start.lerp(Vector2(-273,0),ratio)
	var b=end.lerp(Vector2(-253,49),ratio)
	if ratio>0.:
		draw_polygon([start,a,b,end],[top,top,bottom,bottom])
		if ratio<1.: draw_line(a,b,Color(light,.85),1.5,true)
	draw_rect(Rect2(-249,44,180,3),Color("364353"))
	if ratio>0.: draw_rect(Rect2(-69-180*ratio,44,180*ratio,3),light)

func _draw():
	var ink=Color("091427f5")
	Art.plate(self,Rect2(-10,-12,299,72),Color("122238"),ink,EDGE,9,1.6)
	draw_line(Vector2(181,16),Vector2(181,43),Color("455974"))
	var wing=[Vector2(446,0),Vector2(994,0),Vector2(974,50),Vector2(466,50),Vector2(446,0)]
	draw_colored_polygon(wing,ink)
	for side in 2:
		draw_set_transform(Vector2(720,0),0,Vector2(-1 if side else 1,1))
		draw_strength(side)
	draw_set_transform(Vector2.ZERO)
	Art.line(self,wing,EDGE,1.7)
	Art.plate(self,Rect2(650,-12,140,78),Color("2b4561"),ink,Art.GOLD,10,1.7)
	draw_line(Vector2(684,64),Vector2(756,64),Art.GOLD,1)
	Art.gem(self,Vector2(720,64),7,Art.GOLD)
	Art.gem(self,Vector2(720,64),4,Art.INK)
