extends Node
# Uses actual battle models and clips. Opening the atlas never touches board or campaign state.
signal closed
const HUD=preload("hud.gd")
const Catalog=preload("../core/catalog.gd")
const World=preload("../core/world.gd")
const GOLD=HUD.GOLD
const PALE=HUD.PALE
const MUTED=HUD.MUTED
const ICE=HUD.ICE
const EDGE=Color("446073")
const DEEP=Color("102435")
const ACTIVE=Color("17615e")
const SIDES="HOUE"
const CLIPS=["Move","Attack","Death"]
const ACTIONS=["行进","攻击","阵亡"]
var field
var ui
var db
var original=Catalog.new("original")
var show_sites=false
var current="H11"
var action=0
var complete=false
var playing=true
var clock=0.0
var heading=-0.45
var view_transform
var view_size
var marker
var time_label
var rotating=false

func open(stage,hud,catalog):
	field=stage
	ui=hud
	# The atlas can show continent-only recruits even in a legacy campaign.
	# Keep both comparison catalogs private to avoid changing battle rosters.
	db=Catalog.new(catalog.profile)
	show_sites=db.enable_neutrals() and original.enable_neutrals()
	if not show_sites and current.begins_with("N"): current="H11"
	view_transform=field.camera.transform
	view_size=field.camera.size
	field.set_gallery(true)
	field.batches.ground.visible_instance_count=0
	field.road.hide()
	field.show()
	field.models.clear()
	field.camera.size=5.8
	select(current)

func close():
	field.ox_wave.begin_frame()
	field.models.clear()
	field.batches.ground.visible_instance_count=field.batches.ground.get_meta("used")
	field.road.show()
	field.batches.units.visible_instance_count=0
	field.camera.transform=view_transform
	field.camera.size=view_size
	field.set_gallery(false)
	rotating=false
	closed.emit()

func select(code):
	if field.OX_EDGE.has(code)!=field.OX_EDGE.has(current):
		heading=.04 if field.OX_EDGE.has(code) else -.45
	current=code
	clock=0.0
	rotating=false
	field.models.clear()
	make_ui()
	platform()
	advance(0)

func choose_race(index):
	if index==4:
		if show_sites: select(db.site_defs[0].units[0])
	else: select(SIDES[index]+"11")

func choose_action(i):
	action=i
	clock=0.0
	playing=true
	make_ui()
	advance(0)

func toggle_count():
	complete=not complete
	select(current)

func toggle_play():
	playing=not playing
	make_ui()
	advance(0)

func make_routes(code):
	ui.label("晋升路线",20,171,108,34,16,MUTED,0)
	for j in 5:
		ui.label(["Ⅰ","Ⅱ","Ⅲ","Ⅳ","Ⅴ"][j],103+53*j,170,46,32,16,MUTED)
	for i in 10:
		var route=code+"123456789A"[i]
		# Some ground routes begin at II. Air routes only have a single IV card.
		var first
		for tier in range(1,6):
			first=db.units.get(route+str(tier))
			if first!=null: break
		if first==null: continue
		var active=current.left(2)==route
		var air=first.get("airborne",false)
		var y=213+i*61
		ui.rect(13,y-3,356,55,Color("203b50") if active else Color("132b3e"))
		ui.label(first.line,21,y,80,49,15 if first.line.length()>4 else 18,GOLD if active else PALE,0)
		if air: ui.label("空军 · 空港专属",103,y,151,49,16,ICE)
		for j in range(1,6):
			var key=route+str(j)
			if db.units.has(key):
				var btn=ui.button(key,102+(j-1)*53,y+2,47,45,select.bind(key),ACTIVE if key==current else Color("203c52"),GOLD if key==current else PALE,15)
				btn.tooltip_text=db.units[key].name
			elif not air or j>4: ui.label("·",103+(j-1)*53,y+2,46,44,20,EDGE)
	var royal=code+"K"
	var view_king=ui.button("国王     "+db.units[royal].name,14,825,355,51,select.bind(royal),ACTIVE if current==royal else Color("203c52"),GOLD,18)
	view_king.name="Monarch"+code

func make_sites():
	# Reuse the same one-frame model portraits as hand cards and the map shop.
	var portraits=get_parent().get("portraits")
	for i in db.site_defs.size():
		var site=db.site_defs[i]
		var y=165+i*92
		var active=current in site.units
		var lair="N11" in site.units
		var badge="中图和大图限定" if lair else ("核心城 · 全尺寸" if i==4 else "边境城 · 全尺寸")
		var w=338 if lair else 166
		ui.rect(13,y,356,87,Color("203b50") if active else Color("132b3e"))
		ui.label(site.name,24,y,196,28,17,GOLD if active else PALE,0)
		ui.label(badge,221,y,137,28,15,GOLD if lair else MUTED,2)
		for j in site.units.size():
			var key=site.units[j]
			var unit=db.units[key]
			var idle=Color("6d3637") if lair else Color("203c52")
			var btn=ui.button(unit.name,22+j*172,y+28,w,34,select.bind(key),ACTIVE if current==key else idle,GOLD if current==key else PALE,16)
			if portraits: portraits.attach(btn,key,field.models,83 if lair else 4,1,32)
			btn.tooltip_text="%s  ·  %s\n%s\n%s"%[key,unit.role,unit.skill,unit.behavior]
			ui.label("%d 阶    %d 只    %d 金"%[unit.tier,unit.count,unit.price],22+j*172,y+62,w,24,14,ICE if current==key else MUTED)
	ui.rect(13,718,356,164,HUD.INK,EDGE)
	var dragon=current=="N11"
	ui.label("龙巢    /    每方限有一条" if dragon else "每区 12 城   ·   3 处边境地块和 1 处草原",26,726,334,31,17,GOLD,0)
	var rules="每区有四种边境地块中的三种，全图齐备。\n夺城后，在「地块」页支付 %d 金占领。\n每处每轮限购一张，易主不重置名额。\n丢城后停止招募，手牌和已招兽群保留。"%World.site_cost
	if dragon:
		rules="中图、大图各有一座龙巢。国王在己方\n核心城花 2 点行动力占领，失城后解除。\n全图每隔 3 轮可售一张，易主不重置。\n手牌、随军和驻军中的古龙合计限一条。"
	ui.label(rules,26,760,334,113,15,PALE,0)

func make_ui():
	ui.clean()
	var u=db.units[current]
	var code=current[0]
	var king=u.tier==0
	var air=u.get("airborne",false)
	var idx=4 if code=="N" else SIDES.find(code)
	var meta=field.models.manifest.get(current,{})
	ui.rect(0,0,1440,87,HUD.INK,EDGE,0)
	ui.rect(0,86,384,814,DEEP,EDGE,0)
	ui.rect(1056,86,384,814,DEEP,EDGE,0)
	ui.label("军团图鉴",24,13,187,56,31,GOLD,0)
	var title="四族 40 条路线   /   116 种形态（含空军 8 种）"
	if idx==4: title="小图 2 方 32 块   /   中图 3 方 49 块   /   大图 4 方 65 块"
	elif show_sites: title+="   /   中立野兽 11 种"
	ui.label(title,198,15,540,54,18,MUTED,0)
	ui.label("当前数值  ·  "+db.profile_name,794,15,446,54,18,ICE,2)
	ui.button("返 回",1265,16,148,52,close,ACTIVE,GOLD)
	var step=72 if show_sites else 89
	for i in 4:
		ui.button(db.world.races[i],14+i*step,110,step-6,43,choose_race.bind(i),HUD.SHADES[i],GOLD if i==idx else PALE,17)
	if show_sites:
		ui.button("中立",14+4*step,110,step-6,43,choose_race.bind(4),Color("715330"),GOLD if idx==4 else PALE,17)
	if idx==4: make_sites()
	else: make_routes(code)
	ui.label(u.name if idx==4 else meta.get("name",u.name),396,107,648,64,36,GOLD)
	if king:
		var identity="%s    /    %s    /    国王    /    不计入胜负"%[current,db.world.races[idx]]
		ui.label(identity,394,176,652,32,18,PALE)
	else:
		var source=u.race+" · "+u.line if idx==4 else u.race
		var tier="第 %d 阶"%u.tier
		if idx==4 or air: tier+=" · 不晋升"
		if air: source+=" · 空军"
		ui.label("%s    /    %s    /    %s    /    %s"%[current,source,tier,u.role],394,176,652,32,18,PALE)
	if air:
		# The atlas is shared by menus and campaigns. No hand count here.
		var face=ui.card(u,null,406,232,132)
		face.mouse_filter=Control.MOUSE_FILTER_IGNORE
		face.focus_mode=Control.FOCUS_NONE
	ui.label("按住模型左右拖动可旋转",393,674 if field.OX_EDGE.has(current) else 657,654,31,15,MUTED)
	ui.rect(440,710,560,5,Color("25435b"))
	marker=ui.rect(440,708,4,9,GOLD)
	if action==1 and meta.has("seconds"):
		var x=440+560*meta.hit/meta.seconds.Attack
		ui.rect(x-1,701,2,23,HUD.PINK)
	time_label=ui.label("",415,729,610,35,17,ICE)
	for i in 3:
		ui.button(ACTIONS[i],415+i*121,783,112,55,choose_action.bind(i),ACTIVE if action==i else Color("203c54"),GOLD if action==i else PALE)
	ui.button("暂停" if playing else "播放",778,783,112,55,toggle_play)
	var single="单只" if idx==4 else "单兵"
	if king: ui.label("仅一人",899,783,121,55,17,MUTED)
	else: ui.button(single if complete else "满编",899,783,121,55,toggle_count)
	ui.label("兵种属性",1081,107,310,47,23,GOLD,0)
	ui.label("当前",1226,166,86,36,16,ICE)
	ui.label("原案",1332,166,80,36,16,MUTED)
	var orig=original.units[current]
	var rows=[["编制",u.count,orig.count],["生命",u.hp,orig.hp],["基础攻击",u.atk,orig.atk],["伤害系数",u.damage,orig.damage],["护甲",u.armor,orig.armor],["攻击间隔 / 秒",u.interval,orig.interval],["射程 / 格",u.range,orig.range],["移速 / 格",u.speed,orig.speed],["招募 / 金",u.price,orig.price]]
	if king: rows[-1]=["招募","不可购","不可购"]
	for i in rows.size():
		var y=208+i*44
		var r=rows[i]
		if i%2==0: ui.rect(1071,y,353,42,Color("172e41"))
		ui.label(r[0],1083,y,151,42,17,PALE,0)
		ui.label(str(r[1]),1228,y,85,42,17,ICE if r[1]!=r[2] else PALE)
		ui.label(str(r[2]),1324,y,93,42,17,MUTED)
	var headings=["技能","索敌偏好"]
	var descriptions=[u.skill,u.behavior]
	if air:
		headings=["%s   ·   %s"%[u.skill,u.behavior],"招募   ·   %s四级或五级空港"%u.race]
		descriptions=[u.skill_rule,"国王驻守己方空港时可购买。\n地面兵掩护时免受近战，失去掩护后 3 秒降至低空。纯空军开场即低飞。"]
	for i in 2:
		var y=629+123*i
		ui.label(headings[i],1081,y,332,34,18,GOLD,0)
		var line=ui.label(descriptions[i],1082,y+34,326,83,16 if air else 17,PALE,0)
		line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		line.vertical_alignment=VERTICAL_ALIGNMENT_TOP

func platform():
	var group=complete and db.units[current].tier>0
	field.camera.rotation_degrees.x=-46 if group else -30
	var focus=0.38 if group else 0.75
	if db.units[current].get("airborne",false): focus=.72 if group else 1.02
	# The lifted axe adds almost a full body length to the minotaur's reach.
	var center_x=0.0
	if field.OX_EDGE.has(current):
		focus=0.36 if complete else .71
		center_x=.12 if complete else .26
	field.camera.position=Vector3(center_x,focus,0)+field.camera.basis.z*12
	field.batches.units.visible_instance_count=0
	var size=3.12 if group else 2.6
	if field.OX_EDGE.has(current): size=3.52 if complete else 3.3
	for i in 3:
		var c=[Color("1c202b"),Color("84613b"),Color("353641")][i]
		field.box("units",Vector3(center_x,-0.27+i*0.1,0),Vector3(size-i*0.11,0.12,size-i*0.11),c)
	if not field.models.prepare(current):
		field.box("units",Vector3(0,.65,0),Vector3.ONE*1.3,ICE)

func advance(delta):
	field.ox_wave.begin_frame()
	if not field.models.prepare(current): return
	var meta=field.models.manifest[current]
	var clip=CLIPS[action]
	var length=meta.seconds[clip]
	if playing: clock=fmod(clock+delta,length+(0.7 if action==2 else 0.0))
	var t=minf(clock,length)
	var n=int(db.units[current].count) if complete else 1
	var width=ceili(sqrt(n))
	var rows=ceili(float(n)/width)
	var gap=2.65/width
	var size=gap/0.24 if complete else 9.7
	if db.units[current].tier==0:
		size=9.7*.093/meta.scale
	if current.begins_with("N"):
		size=4.3 if current=="N11" else (gap/0.25 if complete else 10.5)
	if field.OX_EDGE.has(current):
		size=gap/0.46 if complete else 5.65
	var air=db.units[current].get("airborne",false)
	var altitude=0.
	if air:
		# Air meshes are rooted at body center and use their actual wingspan in cells.
		size=(gap*.81 if complete else 1.92)/meta.width
		altitude=maxf(meta.low*size,.75 if complete else 1.23)
		if action==2:
			altitude=lerpf(altitude,.25*meta.height*size,smoothstep(.06,.88,t/length))
	for i in n:
		var row=int(i/width)
		var cols=mini(width,n-row*width)
		var p=Vector3(i%width-(cols-1)*0.5,0,row-(rows-1)*0.5)*gap
		p.y=altitude
		field.models.draw_model(i,current,p,heading,clip,t,size)
		if action==1 and field.show_effects and field.OX_EDGE.has(current):
			var center=field.ox_center(current,p,heading,size)
			field.ox_wave.impact(center,t-meta.hit,size*.204,i)
	marker.position.x=440+556*t/length
	time_label.text="%.2f / %.2f 秒"%[t,length]
	if action==1: time_label.text+=("      发射标记 %.2f 秒" if air else "      命中标记 %.2f 秒")%meta.hit

func handle(event):
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_ESCAPE: close()
		if event.keycode==KEY_SPACE: toggle_play()
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		rotating=event.pressed and Rect2(385,206,670,450).has_point(event.position-ui.panel.position)
	elif event is InputEventMouseMotion and rotating:
		heading+=event.relative.x*0.01
		advance(0)

