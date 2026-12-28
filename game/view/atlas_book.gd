extends RefCounted
# Illustration, in-world descriptions, promotion track and the optional comparison page.
# This view owns no battle, map or inventory. All selections are local to the atlas.
const HUD=preload("hud.gd")
const Ink=preload("atlas_ink.gd")
const Notes=preload("atlas_notes.gd")
const SpellCard=preload("spell_card.gd")
const Spells=preload("../core/spells.gd")
const World=preload("../core/world.gd")
const GOLD=HUD.GOLD
const PALE=HUD.PALE
const ICE=HUD.ICE
const MUTED=HUD.MUTED
const SUN=HUD.SUN
const ROMAN=["","I","II","III","IV","V"]
const ATTRS=["hp","atk","armor","range","interval","speed"]
const STATS=["生命","基础攻击","护甲","射程","攻击间隔","移速"]
const SUFFIX=["","","","格","秒","格/秒"]
var atlas
var db
var ui
var portraits
var index
var tint
var shops

func render(controller):
	atlas=controller
	db=atlas.db
	ui=atlas.ui
	portraits=atlas.get_parent().get("portraits")
	if shops==null: shops=db.read("profiles/campaign/shops_v1").shops
	var code=atlas.current
	index=5 if atlas.spell!="" else (4 if code[0]=="N" else atlas.SIDES.find(code[0]))
	tint=Ink.TINT[index]
	if atlas.gallery:
		ui.rect(0,82,324,818,HUD.INK)
		ui.rect(1116,82,324,818,HUD.INK)
	else:
		var bg=Ink.canvas(ui,0,0,1440,900)
		bg.draw.connect(Ink.sheet.bind(bg,index))
	header()
	roster()
	if index==5:
		spell_page(Spells.CARDS[atlas.spell])
		return
	var u=db.units[code]
	if atlas.gallery:
		animation_page(u)
		return
	portrait_page(u)
	var note=Notes.LINES.get(u.route,["战法",u.get("role",""),u.behavior])
	heading(u.name,"国王" if u.tier==0 else u.role,note[1])
	if atlas.compare: compare_page(u)
	else: unit_page(u,note)
	footer(u)

func header():
	ui.art("head",0,0,1440,82)
	ui.icon("book",53,41,1.24,SUN)
	ui.text("军团图鉴",88,9,208,60,36,SUN,0,null,"title")
	var names=db.world.races+["中立","魔法"]
	for i in names.size():
		if i==4 and not atlas.show_sites: continue
		var callback=atlas.choose_spell.bind(atlas.last_spell) if i==5 else atlas.choose_race.bind(i)
		var x=302+148*i
		var tab=ui.action(names[i],x,15,136,52,callback,"on" if index==i else "plain","",21)
		if i==4: tab.tooltip_text="小图 2 方 34 块   /   中图 3 方 52 块   /   大图 4 方 69 块"
		ui.rect(x+34,65,68,3,Ink.TINT[i] if i!=index else SUN)
	ui.action("返回图鉴" if atlas.gallery else "返  回",1250,15,157,52,atlas.toggle_gallery if atlas.gallery else atlas.close,"plain","",19)

func slot(caption,x,y,w,h,callback,active):
	var b=ui.button(caption,x,y,w,h,callback)
	# Button text remains available to keyboard/assistive clients. The skin draws a
	# miniature and two aligned text fields in its place.
	for state in ["normal","hover","pressed","focus","hover_pressed"]:
		b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	for state in ["font_color","font_pressed_color","font_hover_color","font_hover_pressed_color"]:
		b.add_theme_color_override(state,Color.TRANSPARENT)
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.draw.connect(Ink.row.bind(b,active,tint))
	return b

func route_units(prefix):
	var result=[]
	for tier in range(1,6):
		var code=prefix+str(tier)
		if db.units.has(code): result.append(code)
	return result

func roster():
	var title="魔法卡" if index==5 else ("栖息地" if index==4 else "兵种名册")
	ui.text(title,28,98,146,42,22,GOLD,0)
	var neutral=index==4
	var is_spell=index==5
	var codes=[]
	if is_spell: codes=Spells.CARDS.keys()
	elif neutral:
		for s in db.site_defs: codes.append_array(s.units)
	else:
		var faction=atlas.SIDES[index]
		for line in "123456789A":
			var family=route_units(faction+line)
			if not family.is_empty(): codes.append(atlas.current if atlas.current in family else family[0])
		codes.append(faction+"K")
	var sub="共 %d 张"%codes.size() if is_spell else ("共 %d 种"%codes.size() if neutral else "%d 系 · 1 王"%(codes.size()-1))
	ui.label(sub,162,99,132,40,16,MUTED,2)
	for i in codes.size():
		var id=codes[i]
		var data=Spells.CARDS[id] if is_spell else db.units[id]
		var king=id.ends_with("K")
		var air=data.get("airborne",false)
		var active=id==(atlas.spell if is_spell else atlas.current)
		var title_text=data.name if king or is_spell or neutral else data.line
		var detail=data.kind if is_spell else ("国王" if king else (data.line if neutral else ("空军" if air else data.role)))
		var callback=atlas.choose_spell.bind(id) if is_spell else atlas.select.bind(id)
		var b=slot(title_text,19,149+i*(71 if is_spell else 65),283,60,callback,active)
		if king:
			king_portrait(b,id,9,5,50)
		elif neutral and portraits:
			portraits.attach(b,id,atlas.field.models,7,2,55)
		else:
			var texture=SpellCard.artwork(id) if is_spell else HUD.CardFace.artwork(id)
			Ink.miniature(ui,b,texture,9,6,48,is_spell)
		if king: b.name="Monarch"+id[0]
		var main_color=SUN if active or king else PALE
		ui.text(title_text,69,2,129,56,19 if title_text.length()<5 else 18,main_color,0,b)
		ui.label(detail,171,2,91,56,16,tint if active or air else MUTED,2,b)
		if is_spell: b.tooltip_text=data.short+"  ·  %d 金"%data.price
		elif king: b.tooltip_text=Notes.KINGS[id][1]
		elif neutral: b.tooltip_text=data.role+"  ·  %s   ·   %d 只   ·   %d 金"%[data.line,data.count,data.price]
		elif air: b.tooltip_text=data.role+"\n"+data.skill_rule
		else:
			var names=PackedStringArray()
			for key in route_units(data.route): names.append(db.units[key].name)
			b.tooltip_text=" → ".join(names)

func king_portrait(parent,id,x,y,size):
	var side=atlas.SIDES.find(id[0])
	var emblem=Ink.canvas(ui,x,y,size,size,parent)
	emblem.draw.connect(Ink.medallion.bind(emblem,Ink.TINT[side]))
	if not portraits: return
	var face=TextureRect.new()
	face.mouse_filter=Control.MOUSE_FILTER_IGNORE
	face.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	face.texture=portraits.texture(id,atlas.field.models)
	face.material=ShaderMaterial.new()
	face.material.shader=preload("kingdom_portrait.gdshader")
	# The same head anchors as the kingdom selector, widened to show the shoulders.
	var crop=[Vector3(.53,.36,.315),Vector3(.5,.413,.323),Vector3(.49,.354,.302),Vector3(.502,.413,.309)][side]
	var pad=4
	if size>180:
		pad=24
		crop.y+=.042
		crop.z+=.115
	face.material.set_shader_parameter("crop",crop)
	face.material.set_shader_parameter("top",Ink.TINT[side])
	face.material.set_shader_parameter("bottom",HUD.SHADES[side].darkened(.64))
	ui.place(face,pad,pad,size-2*pad,size-2*pad,emblem)

func portrait_page(u):
	var king=u.tier==0
	var frame=Ink.canvas(ui,364,130,390,442)
	var tex=HUD.CardFace.artwork(u.id) if not king else null
	if tex:
		# Keep the crest and tier tabs of the real card, separating the bottom
		# nameplate from the picture so the atlas doesn't repeat the title.
		Ink.image_rect(ui,frame,tex,Rect2(0,0,720,694),Rect2(0,0,390,376))
		ui.text(ROMAN[int(u.tier)],15,22,76,64,37,PALE,1,frame,"number")
		var badges=Ink.canvas(ui,0,0,390,376,frame)
		badges.draw.connect(Ink.class_badges.bind(badges,u))
	elif king:
		king_portrait(frame,u.id,20,6,350)
	else:
		ui.art("portrait",4,6,382,376,tint,frame)
		if portraits: portraits.attach(frame,u.id,atlas.field.models,8,7,374)
	var bar=Ink.canvas(ui,0,370,390,70,frame)
	bar.draw.connect(Ink.price_band.bind(bar))
	ui.icon("flag",35,35,.87,GOLD,bar)
	ui.text("编制  1 人" if king else "满编  %d %s"%[u.count,"只" if index==4 else "人"],57,8,139,51,20,PALE,0,bar)
	ui.icon("crown" if king else "coin",233,35,.88,GOLD,bar)
	ui.text("不可招募" if king else "招募  %d 金"%u.price,254,8,130,51,20,SUN,0,bar)
	ui.action("动作预览",366,588,186,54,atlas.toggle_gallery,"plain","swords",18)
	ui.action("兵种介绍" if atlas.compare else "数值对比",562,588,191,54,atlas.toggle_compare,"on" if atlas.compare else "plain","book",18)

func heading(title,role,description):
	ui.text(title,789,126,410,66,45,SUN,0,null,"title")
	ui.art("tag",1209,139,169,42,tint)
	ui.text(role,1210,139,167,42,19,tint)
	ui.label(description,793,195,593,44,20,PALE,0)
	ui.rect(792,246,593,1,Ink.EDGE)

func short(value):
	return String.num(float(value),4).trim_suffix(".0")

func info_line(y,label,value,col=GOLD):
	ui.text(label,792,y,108,58,19,col,0)
	# Prefer a clause boundary to splitting a unit like “2.4 格” across two lines.
	if ui.font.get_string_size(value,0,-1,18).x>478:
		var cut=0
		for i in range(1,value.length()-1):
			if not value[i] in ["，","。"]: continue
			if ui.font.get_string_size(value.left(i+1),0,-1,18).x>478: continue
			if ui.font.get_string_size(value.substr(i+1),0,-1,18).x>478: continue
			if abs(2*(i+1)-value.length())<abs(2*cut-value.length()): cut=i+1
		if cut: value=value.insert(cut,"\n")
	var body=ui.label(value,905,y-1,480,60,18,PALE,0)
	body.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func unit_page(u,note):
	var king=u.tier==0
	var air=u.get("airborne",false)
	var mark=HUD.CardFace.Marks.describe(HUD.CardFace.Marks.for_unit(u))
	var kind=("近战" if u.range<2 else "远程") if not air else "空军"
	if king: kind=db.world.races[index]+"  ·  "+kind
	if index==4: kind=u.line+"  ·  "+kind
	var caption=(mark+"  ·  " if mark!="" else "")+kind
	if air: caption=mark+"  ·  空港专属"
	ui.text("单兵属性" if not king else "国王属性",792,253,182,44,21,GOLD,0)
	ui.label(caption,982,253,401,44,17,tint,2)
	var table=Ink.canvas(ui,792,307,593,133)
	table.draw.connect(Ink.stat_table.bind(table))
	for i in ATTRS.size():
		var x=51+i%3*198
		var y=int(i/3)*66
		ui.label(STATS[i],x,y+3,137,25,16,MUTED,0,table)
		var val=short(u[ATTRS[i]])
		ui.text(val,x,y+25,138,35,24,PALE,0,table)
		var w=ui.bold.get_string_size(val,0,-1,24).x
		ui.label(SUFFIX[i],x+w+7,y+28,75,29,15,MUTED,0,table)
	var skill=note[0]
	var effect=Notes.skill_text(u.skill)
	if king: effect=Notes.KINGS[u.id][0]
	elif air:
		skill=u.skill
		effect=u.skill_rule
	elif index==4:
		skill=u.skill.get_slice("｜",0).strip_edges()
		effect=u.skill.get_slice("｜",1).strip_edges()
		if effect=="":
			skill="战法"
			effect=u.skill
	info_line(449,skill,effect)
	var behavior=Notes.KINGS[u.id][1] if king else u.behavior
	if air:
		behavior={"优先空中":"优先攻击空中目标。","优先远程":"优先攻击敌方远程兵。","护甲最高":"优先炮击护甲最高的敌人。","最快":"优先瞄准移动最快的敌人。","最近":"攻击最近的敌人。","优先空中，再选残血":"优先攻击空中目标，再追击残血敌人。"}.get(u.behavior,u.behavior)
	info_line(515,"随军光环" if king else "攻击目标",behavior,ICE)
	ui.rect(791,580,594,1,Ink.EDGE)
	info_line(590,"布阵建议",note[2],Color("9ce3bf"))

func compare_page(u):
	var lower=u
	var upper=db.units.get(u.next)
	if upper==null and u.tier>1 and index!=4:
		var previous=db.units.get(u.route+str(int(u.tier)-1))
		if previous and previous.next==u.id:
			lower=previous
			upper=u
	var has_step=upper!=null
	var original=atlas.baseline or not has_step
	if original:
		lower=atlas.original.units[u.id]
		upper=u
	ui.text("原案对照" if original else "晋升对比",791,250,147,47,20,GOLD,0)
	if has_step:
		ui.action("查看晋升" if original else "查看原案",1228,253,153,40,atlas.toggle_baseline,"plain","",16)
	ui.label("原案" if original else lower.name,947,297,149,32,17,MUTED if original else GOLD)
	ui.label("当前" if original else upper.name,1095,297,149,32,17,ICE)
	ui.label("变化",1257,297,108,32,17,MUTED)
	var keys=ATTRS+["damage","count","price"]
	for i in keys.size():
		var key=keys[i]
		var y=330+i*32
		var caption=STATS[i]+(" / "+SUFFIX[i] if SUFFIX[i]!="" else "") if i<6 else ["伤害系数","满编人数","招募 / 金"][i-6]
		if i%2==0: ui.rect(791,y,594,32,Color("0c1b2e"),Color.TRANSPARENT,2)
		ui.label(caption,803,y,167,32,17,MUTED,0)
		var locked=key=="price" and u.tier==0
		ui.text("不可购" if locked else short(lower[key]),947,y,149,32,18,PALE)
		ui.text("不可购" if locked else short(upper[key]),1095,y,149,32,18,ICE)
		var diff=upper[key]-lower[key]
		var change=("+" if diff>0 else "")+short(diff)
		ui.text("—" if diff==0 or locked else change,1257,y,108,32,17,MUTED if diff==0 else GOLD)
	ui.label("当前配置  ·  "+db.profile_name if original else "晋升自动完成，招募价差仅供比较。战斗伤害另计技能、光环和护甲。",792,620,592,32,15,MUTED,0)

func recruitment(u):
	var places=PackedStringArray()
	for place in shops[u.id[0]]:
		if u.id in shops[u.id[0]][place]: places.append(place)
	var site="兵营、军械所或空港" if places.size()==3 else "、".join(places)
	return "招募地点   ·   己方%s%s（%d 级起）  ·  国王须驻城"%[u.race,site,u.tier]

func footer_text(title,tag,line1,line2):
	ui.text(title,371,679,436,43,22,GOLD,0)
	ui.label(tag,808,679,568,43,17,tint,2)
	ui.icon("castle",389,760,.82,GOLD)
	ui.label(line1,421,737,949,46,19,PALE,0)
	ui.icon("book",389,812,.82,GOLD)
	ui.label(line2,421,789,949,46,19,PALE,0)

func footer(u):
	if u.get("airborne",false):
		footer_text("空港招募","Ⅳ 阶空军  ·  不晋升","国王驻守己方%s四级或五级空港时可招募。地面士兵掩护时，高空飞行免受近战攻击。"%u.race,"失去掩护 3 秒后降至低空，增援地面士兵可回升。纯空军开场就低飞，国王不提供掩护。")
		return
	if index==4:
		if u.id=="N11":
			footer_text("龙巢    /    每方限有一条","中图和大图限定","国王在己方核心城花 2 点行动力占领龙巢。失去该城，龙巢恢复中立。","全图每 3 轮可售一张，易主不重置。手牌、随军和驻军合计限一条，古龙不晋升。")
		else:
			var zone="核心城 · 全尺寸" if u.line=="草原" else "边境城 · 全尺寸"
			footer_text(u.line+"  ·  栖息地招募",zone,"夺取有%s的城池后，花 %d 金认领栖息地。国王驻城时，另付招募费用购买。"%[u.line,World.site_cost],"每处每轮限购一张，换主人也不重置。失城后已经招募的生物保留，中立生物不晋升。")
		return
	var family=[]
	var king=u.tier==0
	var meta="国王锁定布阵格，不计入胜负。单独剩下国王也会败阵。"
	if king:
		for s in atlas.SIDES: family.append(s+"K")
	else:
		family=route_units(u.route)
		meta="本路线已达最高阶" if u.next=="" else "交战并存活，每战最多 1 经验   ·   累计 %d 经验晋升并恢复满编"%(u.tier+1)
		var app=atlas.get_parent()
		if u.next!="" and (app.campaign_players==2 if app.return_mode=="menu" else (app.w.duel and (app.return_mode=="map" or not app.training))):
			meta="交战存活每战最多 1 经验   ·   满 %d 经验晋升，保留生命比例，最低 50%%"%(u.tier+1)
	ui.text("四族国王" if king else "晋升路线",370,680,141,43,22,GOLD,0)
	ui.label(meta,505,680,873,43,17,MUTED,2)
	var step=1032.0/family.size()
	for i in family.size():
		var key=family[i]
		var peer=db.units[key]
		var active=key==u.id
		var x=368+i*step
		var b=slot(peer.name,x,738,step-24,94,atlas.select.bind(key),active)
		if king: king_portrait(b,key,9,11,71)
		else: Ink.miniature(ui,b,HUD.CardFace.artwork(key),11,14,66)
		var small=db.world.races[i] if king else "%s阶 · %d人"%[ROMAN[int(peer.tier)],peer.count]
		ui.label(small,84,13,step-110,30,16,tint if active else MUTED,0,b)
		ui.text(peer.name,84,41,step-110,37,18 if family.size()==5 else 20,SUN if active else PALE,0,b)
		b.tooltip_text=Notes.KINGS[key][1] if king else recruitment(peer)
		if not king and i<family.size()-1:
			ui.text("›",x+step-24,744,24,77,32,GOLD)
	if not king:
		var text=recruitment(u)
		if u.tier==5: text+="  ·  每城每轮限购一张同兵种卡"
		ui.label(text,370,832,1000,34,16,MUTED,0)

func animation_page(u):
	var meta=atlas.field.models.manifest.get(u.id,{})
	ui.text(u.name,347,90,748,70,38,SUN,1,null,"title")
	ui.label("按住模型左右拖动可旋转",359,145,725,33,16,MUTED)
	ui.rect(440,734,560,5,Color("25435b"))
	atlas.marker=ui.rect(440,732,4,9,GOLD)
	if atlas.action==1 and meta.has("seconds"):
		var x=440+560*meta.hit/meta.seconds.Attack
		ui.rect(x-1,725,2,23,HUD.PINK)
	atlas.time_label=ui.label("",415,746,610,35,17,ICE)
	for i in 3:
		ui.action(atlas.ACTIONS[i],412+i*126,799,117,55,atlas.choose_action.bind(i),"on" if atlas.action==i else "plain")
	ui.action("暂停" if atlas.playing else "播放",790,799,117,55,atlas.toggle_play)
	if u.tier==0: ui.label("仅一人",916,799,117,55,17,MUTED)
	else: ui.action(("单只" if index==4 else "单兵") if atlas.complete else "满编",916,799,117,55,atlas.toggle_count)
	ui.text("动作预览",1143,103,269,46,25,GOLD)
	if u.tier>0 and index!=4:
		var card=ui.card(u,null,1151,164,253)
		card.mouse_filter=Control.MOUSE_FILTER_IGNORE
	elif index==4:
		Ink.image_rect(ui,ui.panel,HUD.CardFace.artwork(u.id),Rect2(0,0,720,690),Rect2(1151,170,253,242))
		ui.text(ROMAN[int(u.tier)],1158,182,53,42,24,PALE,1,null,"number")
		ui.text("%s   ·   满编 %d 只"%[u.line,u.count],1134,437,285,53,19,SUN)
	elif portraits:
		portraits.attach(ui.panel,u.id,atlas.field.models,1136,175,282)
	var skill=Notes.KINGS[u.id][0] if u.tier==0 else Notes.skill_text(HUD.CardFace.skill_text(u))
	var desc=ui.label(skill,1151,535,255,139,18,PALE,0)
	desc.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if u.tier>0 and not u.get("airborne",false) and index!=4:
		var family=route_units(u.route)
		for i in family.size():
			var other=family[i]
			var x=1279-26*family.size()+i*52
			var b=ui.action(ROMAN[int(db.units[other].tier)],x,675,49,42,atlas.select.bind(other),"on" if u.id==other else "plain")
			b.tooltip_text=db.units[other].name
	ui.label("空格  暂停或播放",1142,726,271,40,17,MUTED)
	ui.action("返回对比" if atlas.compare else "返回介绍",1154,799,247,55,atlas.toggle_gallery,"on","book")

func spell_page(card):
	var face=SpellCard.new()
	face.configure(ui,card.id)
	face.mouse_filter=Control.MOUSE_FILTER_IGNORE
	ui.place(face,378,124,363,508.2)
	var accent=Color(card.color)
	heading(card.name,card.kind,Notes.SPELLS[card.id])
	ui.icon("coin",816,289,1.0)
	ui.text("%d 金"%card.price,846,262,142,52,25,SUN,0)
	ui.text(card.short,989,258,390,61,26,accent,2)
	var plan=Ink.canvas(ui,792,326,593,128)
	plan.draw.connect(Ink.spell_diagram.bind(plan,card))
	info_line(461,"作用范围",card.scope)
	info_line(525,"法术效果",card.detail,accent)
	var aim="指向一名敌方地面士兵。" if card.id in ["M03","M04","M07","M10"] else "将圆心放在敌军聚集处。"
	if card.id=="M08": aim="从起点向目标方向拖出直线。"
	if card.id=="M07": aim="点中敌方远程团内的一名地面射手。"
	info_line(590,"瞄准方式",aim,ICE)
	footer_text("魔法商店","战斗消耗品  ·  最多携带 %d 张"%Spells.CAPACITY,"国王到达紫星道路的任一端即可购买，不消耗行动力。可重复持有同名魔法。","仅作用于敌方地面士兵，国王和空军不受影响。暂停时可以施放，右键取消不消耗卡牌。")
