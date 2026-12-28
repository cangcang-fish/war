extends RefCounted
const Art=preload("regalia.gd")
const Guards=preload("../core/map/garrisons.gd")

static func _seal(node,won):
	var p=node.size*.5
	var metal=Art.SUN if won else Color("ffab88")
	for d in [-1,1]:
		node.draw_set_transform(p,0,Vector2(d,1))
		for i in 3:
			var y=-18+i*10
			var x=92-i*17
			Art.shape(node,[20,y,x,y-5,x-13,y+3,20,y+7],metal.darkened(i*.15))
	node.draw_set_transform(Vector2.ZERO)
	node.draw_circle(p,34,Art.INK)
	node.draw_circle(p,31,metal,false,2,true)
	node.draw_circle(p,27,Color("254d65") if won else Color("61272a"))
	Art.emblem(node,"crown" if won else "swords",p,1.18,metal)

static func crest(ui,parent,x,y,won):
	var badge=ui.place(Control.new(),x-102,y-36,204,72,parent)
	badge.mouse_filter=Control.MOUSE_FILTER_IGNORE
	badge.draw.connect(_seal.bind(badge,won))

static func show_battle(game,box):
	var ui=game.ui
	var w=game.w
	var b=game.b
	var scene="演武场" if game.training else w.cities[w.attack.city].name
	var lost=[0,0]
	for group in b.groups:
		if group.kind!="king": lost[group.team]+=group.hp.size()-group.live
	var reward=""
	if b.winner==0 and not game.training and w.attack.get("first_capture",false):
		var city=w.cities[w.attack.city]
		if w.first_capture_available(city):
			# Same local seeded draw as World.finish. No credit before settlement.
			reward=Guards.draw_card(w.campaign_seed,city.id,Guards.pool(city.neutral,b.groups))
	battle_panel(ui,box,b.winner,scene,b.tick*b.dt,lost,w.db.units[reward].name if reward else "")

static func battle_panel(ui,box,winner,scene,seconds,lost,reward):
	var won=winner==0
	var label=["我方胜利","战斗失利","双方同灭"][winner]
	var h=194 if reward else 152
	var top=391-h
	ui.art("frame",0,top,506,h,ui.GOLD if won else ui.PINK,box)
	crest(ui,box,253,top,won)
	ui.text(label,12,top+31,482,48,34,ui.SUN if won else ui.PINK,1,box,"title")
	ui.text("%s    ·    %.1f 秒"%[scene,seconds],18,top+80,470,30,18,ui.PALE,1,box)
	ui.text("我方阵亡  %d"%lost[0],29,top+109,215,28,17,ui.ICE,1,box)
	ui.text("敌方阵亡  %d"%lost[1],262,top+109,215,28,17,ui.PINK,1,box)
	ui.icon("diamond",253,top+123,.41,ui.GOLD,box)
	if reward:
		ui.rect(45,top+142,416,1,Color("987f51"),Color("987f51"),0,box)
		ui.icon("cards",110,top+164,.76,ui.SUN,box)
		ui.text("首占奖励   %s ×1"%reward,135,top+147,300,35,18,ui.SUN,0,box)
	box.show()

static func campaign(game):
	var w=game.w
	var ui=game.ui
	var won=w.ended==w.player
	var color=ui.SUN if won else ui.PINK
	var history=w.parties[w.player].ledger
	var king=w.cfg.codes[w.player]+"K"
	var field=ui.art("foot",0,0,1440,900)
	# Use real surviving formations, once per type, on the flanks of the ledger.
	var seen=[]
	for group in w.parties[w.player].army:
		if group.code in seen or group.kind=="king": continue
		var i=seen.size()
		seen.append(group.code)
		var side=-1 if i%2==0 else 1
		var row=i>>1
		var card=ui.card(w.db.units[group.code],null,632+side*582,181+row*283,176,field)
		card.mouse_filter=Control.MOUSE_FILTER_IGNORE
		card.modulate=Color("c7d4e0")
		if seen.size()==4: break
	var box=ui.art("frame",275,154,890,592)
	crest(ui,box,445,0,won)
	ui.text("战役胜利" if won else "王国覆灭",0,47,890,76,50,color,1,box,"title")
	ui.portrait(game.portraits,game.field.models,king,263,137,86,102,box)
	ui.text(w.cfg.races[w.player]+"   ·   "+w.db.units[king].name,379,139,437,48,26,ui.SUN,0,box,"title")
	ui.label("其他王国已全部出局" if won else "我方已失去最后一座城池",379,191,437,39,19,ui.PALE,0,box)
	for y in [267,414]:
		ui.rect(82,y,726,2,Color("96774d"),Color("96774d"),0,box)
		ui.icon("diamond",445,y,.53,ui.GOLD,box)
	var stats=[w.cycle,w.lands(w.player).size(),history.conquests,history.holds,history.supply]
	for i in stats.size():
		var x=70+150*i
		if i: ui.rect(x,304,2,71,Color("3a5268"),Color("3a5268"),0,box)
		ui.label(["战役轮数","现有城池","攻城胜次","守城胜次","补给耗金"][i],x,296,150,34,18,ui.MUTED,1,box)
		ui.text("%d"%stats[i],x,334,150,52,32,ui.SUN,1,box,"number")
	var report=not w.last_report.is_empty()
	if report: ui.action("最后一战",193,462,233,60,game.show_report,"plain","book",20,box)
	ui.action("返回选王",464 if report else 329,462,233,60,game.menu,"gold","crown",20,box)
