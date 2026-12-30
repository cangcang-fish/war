extends RefCounted
const Art=preload("regalia.gd")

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
	var w=game.w
	var b=game.b
	var scene="演武场" if game.training else w.engagement_name()
	var lost=[0,0]
	for group in b.groups:
		if group.kind not in ["king","relief"]: lost[group.team]+=group.hp.size()-group.live
	var code="" if game.training else w.preview_capture()
	var card=w.db.units[code] if code!="" else null
	var callback=game.exercise.bind(game.stress) if game.training else game.finish
	battle_panel(game.ui,box,b.winner,scene,b.tick*b.dt,lost,card,callback,game.training,b.relief.report(b.groups) if b.relief else {})

static func _medal(node,winner):
	var metal=[Art.SUN,Color("ff957c"),Color("b2cee7")][winner]
	var dark=[Color("183653"),Color("65292b"),Color("314457")][winner]
	var center=node.size*.5
	for side in [-1,1]:
		node.draw_set_transform(center,0.,Vector2(side,1))
		for i in 3:
			var y=-22+i*12
			var x=107-i*18
			Art.shape(node,[24,y,x,y-6,x-14,y+4,24,y+10],Art.INK)
			Art.shape(node,[25,y+1,x-4,y-5,x-15,y+3,25,y+9],metal.darkened(.17*i))
	node.draw_set_transform(center)
	Art.shape(node,[0,-39,32,-25,29,14,0,39,-29,14,-32,-25],metal)
	Art.shape(node,[0,-35,28,-23,25,12,0,34,-25,12,-28,-23],dark)
	Art.emblem(node,["crown","swords","castle"][winner],center,1.32,metal)

static func battle_panel(ui,box,winner,scene,seconds,lost,card,callback,training=false,relief={}):
	var ink=[ui.SUN,Color("ffab91"),Color("c8dff2")][winner]
	var h=402 if card else (324 if relief else 286)
	box.position=Vector2(440,464-h*.5)
	box.size=Vector2(560,h)
	var shade=ui.rect(-2440,-1700,5440,3600,Color("030916a0"),Color.TRANSPARENT,0,box)
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE if training else Control.MOUSE_FILTER_STOP
	ui.art("frame",0,0,560,h,ui.GOLD,box)
	var seal=ui.place(Control.new(),163,-42,234,84,box)
	seal.mouse_filter=Control.MOUSE_FILTER_IGNORE
	seal.draw.connect(_medal.bind(seal,winner))
	for x in [135,354]: ui.rect(x,74,71,1,Color("96866d"),Color.TRANSPARENT,0,box)
	ui.text(["胜 利","战 败","平 局"][winner],140,44,280,58,39,ink,1,box,"title")
	ui.text("%s    ·    %02d:%02d"%[scene,int(seconds/60),int(seconds)%60],10,100,540,36,18,ui.PALE,1,box)
	ui.rect(54,143,452,1,Color("49505b"),Color.TRANSPARENT,0,box)
	for side in 2:
		var col=ui.ICE if side==0 else ui.PINK
		var x=96+side*222
		ui.icon("shield" if side==0 else "swords",x,170,.8,col,box)
		ui.text("我方损失" if side==0 else "敌方损失",x+17,149,84,42,18,ui.PALE,1,box)
		ui.text("%d 人"%lost[side],x+105,148,83,44,20,ui.PALE,0,box)
	ui.icon("diamond",280,170,.46,ui.GOLD,box)
	if relief:
		ui.label("守方城援   %d 波   ·   到场 %d 人   ·   损失 %d 人"%[relief.waves,relief.arrived,relief.lost],28,196,504,38,17,ui.SUN,1,box)
	if card:
		var row=ui.rect(49,201,462,102,Color("182b39"),Color("a78d5e"),7,box)
		var face=ui.card(card,null,21,6,64,row)
		face.mouse_filter=Control.MOUSE_FILTER_IGNORE
		ui.text("战斗奖励",113,11,91,37,18,ui.SUN,0,row)
		ui.label("·   首次攻占这座城池",204,11,240,37,16,ui.MUTED,0,row)
		ui.text(card.name,111,44,259,48,24 if card.name.length()<=9 else 20,ui.PALE,0,row)
		ui.text("×1",365,44,70,48,24,ui.SUN,1,row,"number")
	ui.action("重新演武" if training else "继续",175,h-75,210,49,callback,"on","",21,box)
	box.move_to_front()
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
