extends Control

const Isles=preload("kingdom_isles.gd")
const Art=preload("regalia.gd")
const Face=preload("card_face.gd")
const GOLD=Color("f3cd83")
const SUN=Color("ffe8af")
const DIM=Color("adbfcb")
const WHITE=Color("fff0d3")
const TINT=[Color("64cbff"),Color("ff9a66"),Color("b8a4ff"),Color("71e9b8")]
const BASE=[Color("0f4571"),Color("792c1d"),Color("41356f"),Color("145140")]
const RESUME=Rect2(69,752,310,68)
const TRAIN=Rect2(58,852,153,56)
const ATLAS=Rect2(218,852,176,56)
const GUIDE=Rect2(1367,52,172,43)
const LINEUP=Rect2(480,891,1069,79)
# Preview only the new sandbox. Historical campaigns still use their own
# saved layout, catalog and legacy scale table when the player resumes.
const SCALES=[
	{name="小型",players=2,cities=12,habitats=5,lairs=0},
	{name="中型",players=3,cities=18,habitats=5,lairs=1},
	{name="大型",players=4,cities=24,habitats=5,lairs=1}]
var stage=Isles.new()
var app
var ui
var kings=[]
var tabs=[]
var resume_button:Button
var current
var hot=-1
var down=-1

func _action(id,rect,callback,tip=""):
	var b=Button.new()
	b.name=id
	b.focus_mode=FOCUS_NONE
	b.mouse_default_cursor_shape=CURSOR_POINTING_HAND
	b.tooltip_text=tip
	for state in ["normal","hover","pressed","disabled","focus"]:
		b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	b.pressed.connect(callback)
	b.mouse_entered.connect(queue_redraw)
	b.mouse_exited.connect(queue_redraw)
	b.button_down.connect(queue_redraw)
	b.button_up.connect(queue_redraw)
	ui.place(b,rect.position.x*.9,rect.position.y*.9,rect.size.x*.9,rect.size.y*.9)
	return b

func build(game):
	app=game
	ui=app.ui
	size=Isles.DESIGN
	scale=Vector2.ONE*.9
	add_child(stage)
	stage.build()
	for layer in [stage.terrain,stage]:
		var view=TextureRect.new()
		view.mouse_filter=MOUSE_FILTER_IGNORE
		view.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		view.size=size
		view.texture=layer.get_texture()
		view.show_behind_parent=true
		add_child(view)
	# A resumed save can use an older unit profile. Preview what new_game will load.
	var roster=app.w.db
	if roster.profile!=app.default_preset or not roster.combat_v2:
		roster=preload("../core/catalog.gd").new(app.default_preset)
		if roster.enable_neutrals(): roster.enable_combat()
	var world=roster.world
	for i in 4:
		var code=Isles.CODES[i]
		var side=world.codes.find(code)
		var king=roster.units[code+"K"]
		var pt=Isles.center(i)+Vector2(-95,105)
		var army=[]
		for u in roster.units.values():
			if u.tier==1 and u.id[0]==code: army.append(u)
		kings.append({side=side,race=world.races[side],title=king.name,face=pt,plate=Rect2(pt+Vector2(-12,-34),Vector2(244,68)),army=army,behavior=king.behavior})
		var face=TextureRect.new()
		face.mouse_filter=MOUSE_FILTER_IGNORE
		face.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		face.texture=app.portraits.texture(king.id,app.field.models)
		face.material=ShaderMaterial.new()
		face.material.shader=preload("kingdom_portrait.gdshader")
		var crop=[Vector3(.53,.36,.315),Vector3(.5,.413,.323),Vector3(.49,.354,.302),Vector3(.502,.413,.309)]
		face.material.set_shader_parameter("crop",crop[i])
		face.material.set_shader_parameter("top",TINT[i])
		face.material.set_shader_parameter("bottom",BASE[i].darkened(.64))
		ui.place(face,pt.x-56,pt.y-56,112,112,self)
	for j in SCALES.size():
		var entry=SCALES[j]
		var rect=Rect2(75,390+75*j,298,65)
		var tip=["双方直接敌对，无龙巢。","可与一方结盟，首座被攻下的核心城控制龙巢。","四方争夺，首座被攻下的核心城控制龙巢。"][j]
		tip+="\n你从一座二级主城出发，每个对手控制三座城。"
		var b=_action("Scale%d"%entry.players,rect,app.select_scale.bind(int(entry.players)),tip)
		tabs.append({entry=entry,rect=rect,button=b})
	resume_button=_action("Continue",RESUME,app.resume)
	resume_button.disabled=not app.has_campaign()
	resume_button.tooltip_text="还没有战役存档，选择一位国王出征。" if resume_button.disabled else "继续上次的地图与兵力。"
	if resume_button.disabled: resume_button.mouse_default_cursor_shape=CURSOR_ARROW
	_action("Exercise",TRAIN,app.exercise.bind(false))
	_action("Atlas",ATLAS,app.open_atlas)
	_action("OpenGuide",GUIDE,app.show_guide)
	mouse_exited.connect(highlight.bind(-1))
	select_scale(app.campaign_players)

func select_scale(players):
	current=SCALES[players-2]
	stage.select_lair(current.lairs>0)
	queue_redraw()

func _pick(p:Vector2)->int:
	if p.x<437 or GUIDE.has_point(p) or LINEUP.has_point(p) or Rect2(827,48,379,59).has_point(p): return -1
	for i in 4:
		var k=kings[i]
		if p.distance_to(k.face)<=61 or k.plate.has_point(p): return i
	if stage.central and (Isles.on_route(p) or ((p-Vector2(1015,500))/Vector2(92,82)).length()<1): return -1
	for i in 4:
		var v=p-Isles.center(i)
		if ((v+Vector2(0,36))/Vector2(143,129)).length()<1 or Rect2(-9,-199,54,61).has_point(v): return i
	var hit=stage.plot(p)
	return int(hit.y) if hit.x>=0 and hit.y<4 else -1

func highlight(i):
	if hot==i: return
	hot=i
	mouse_default_cursor_shape=CURSOR_POINTING_HAND if hot>=0 else CURSOR_ARROW
	stage.highlight(hot)
	queue_redraw()

func _gui_input(event):
	if app.mode!="menu": return
	if event is InputEventMouseMotion: highlight(_pick(event.position))
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		var i=_pick(event.position)
		accept_event()
		if event.pressed:
			down=i
		else:
			var start=down
			down=-1
			if i>=0 and i==start: app.choose_side(kings[i].side)

func _txt(value,x,y,sz,col=WHITE,font=null,shadow=false):
	if not font: font=ui.bold
	var at=Vector2(x-font.get_string_size(value,0,-1,sz).x*.5,y+(font.get_ascent(sz)-font.get_descent(sz))*.5).round()
	if shadow: draw_string_outline(font,at+Vector2(0,1),value,0,-1,sz,4,Art.INK)
	draw_string(font,at,value,0,-1,sz,col)

func _badge(i):
	var k=kings[i]
	var p=k.face
	var rect=k.plate
	var on=hot==i
	var edge=SUN if on else GOLD
	if on:
		Art.plate(self,rect.grow(4),Art.INK,Art.INK,SUN,10,3)
		draw_circle(p,65,SUN)
	Art.plate(self,rect,BASE[i].lightened(.21 if on else 0.),Color("07142b"),edge,10)
	Art.plate(self,rect.grow(-4),Color.TRANSPARENT,Color.TRANSPARENT,Color("e6ca8f80"),6,1)
	Art.gem(self,p+Vector2(231,0),5,edge)
	draw_circle(p,61,Art.INK)
	draw_circle(p,61,edge,false,2,true)
	draw_circle(p,56,edge,false,1.5,true)
	_txt(k.race,p.x+87,p.y,17,TINT[i])
	_txt(k.title,p.x+161,p.y,24 if k.title.length()==4 else 28,WHITE,ui.title_weight,true)

func _banner(rect,caption,glyph,id):
	var b=ui.panel.get_node(id)
	var on=b.is_hovered() and not b.disabled
	var large=rect==RESUME
	var bright=large and not b.disabled
	var edge=SUN if bright or on else Color("475972" if b.disabled else "b78b45")
	var top=Color("ffeeb0") if bright else Color("243850")
	var end=Color("c78034") if bright else Color("0b192a")
	if b.disabled: top=Color("233246")
	if on: top=top.lightened(.2)
	var ink=Color("452312") if bright else Color("8094a4") if b.disabled else WHITE
	var c=rect.get_center()
	var v=rect.position
	var e=rect.end
	var q=PackedVector2Array([v+Vector2(13,0),Vector2(e.x-13,v.y),Vector2(e.x,c.y),e-Vector2(13,0),Vector2(v.x+13,e.y),Vector2(v.x,c.y)])
	draw_polygon(q,PackedColorArray([top,top,top.lerp(end,.5),end,end,top.lerp(end,.5)]))
	for inset in [0,5]:
		var line=PackedVector2Array()
		for pt in q: line.append(pt+(c-pt).sign()*inset)
		line.append(line[0])
		Art.line(self,line,edge if not inset else Color("885028" if bright else "776344"),2 if not inset else 1)
	Art.emblem(self,glyph,Vector2(c.x-62 if large else v.x+32,c.y),1.05 if large else .91,ink if large else GOLD)
	_txt(caption,c.x+17 if large else c.x+15,c.y,24 if large else 21,ink)
	for x in ([v.x+16,e.x-16] if large else [e.x-16]): Art.gem(self,Vector2(x,c.y),4,ink if bright else GOLD,edge if bright else Art.INK)

func _ornament():
	var origin=Vector2(220,225)
	var line=Color("dbb97326")
	for radius in [158,181,192,351]: draw_arc(origin,radius,0,TAU,140,line,1.5,true)
	for i in 60:
		var dir=Vector2.from_angle(i*TAU/60)
		draw_line(origin+dir*158,origin+dir*(191 if i%5==0 else 170),line,1.2,true)
	var r=RandomNumberGenerator.new()
	r.seed=872
	for i in 165:
		draw_circle(Vector2(r.randf()*432,r.randf()*1000),r.randf_range(.3,1.1),Color(1,.88,.6,r.randf_range(.2,.8)))
	for x in [424,432,436]: draw_line(Vector2(x,0),Vector2(x,1000),GOLD,3 if x==432 else 1)
	for y in [162,495,828]:
		Art.gem(self,Vector2(432,y),12,GOLD)
		Art.gem(self,Vector2(432,y),7,Color("153952"))
	draw_rect(Rect2(22,22,1556,955),Color("dfb86e80"),false,1)
	for sx in [-1,1]:
		for sy in [-1,1]:
			draw_set_transform(Vector2(22 if sx==1 else 1578,22 if sy==1 else 977),0,Vector2(sx,sy))
			Art.shape(self,[0,0,110,0,32,5,6,32,0,110],Color("c8a466"))
			Art.shape(self,[4,4,17,4,4,17],Art.INK)
			Art.line(self,[Vector2(8,78),Vector2(8,37),Vector2(37,8),Vector2(90,8)],GOLD)
			Art.gem(self,Vector2(24,24),6,GOLD)
		draw_set_transform(Vector2(224,91),0,Vector2(sx,1))
		Art.shape(self,[14,-6,75,-12,42,5,18,12],GOLD)
		Art.shape(self,[15,5,42,3,22,18,14,13],GOLD)
		draw_set_transform(Vector2(224,257),0,Vector2(sx,1))
		draw_line(Vector2(12,0),Vector2(148,0),GOLD,1)
		Art.shape(self,[28,0,40,-3,76,0,40,3],GOLD)
		for dx in [24,81]: Art.gem(self,Vector2(dx,0),3,GOLD)
	draw_set_transform(Vector2.ZERO)
	Art.emblem(self,"crown",Vector2(224,92),1.39)
	Art.gem(self,Vector2(224,257),7,GOLD)
	Art.gem(self,Vector2(224,257),3,Art.INK)
	for i in 4:
		var ch="军团征战"[i]
		var x=90+89*i
		_txt(ch,x,184,78,Color("7c451e"),ui.title_weight,true)
		_txt(ch,x,181,78,Color("c48238"),ui.title_weight)
		_txt(ch,x,177,78,Color("ffda86"),ui.title_weight)

func _lineup():
	# Keep the preview on the water margin, outside all four castle hit areas.
	var k=kings[hot]
	var edge=TINT[hot]
	Art.plate(self,LINEUP,BASE[hot].darkened(.39),Color("071224"),GOLD,8)
	Art.emblem(self,"shield",Vector2(516,930),1.13,edge)
	_txt("开局随军",590,917,21,SUN)
	_txt("点击领地出征" if resume_button.disabled else "确认后出征",590,945,16,DIM,ui.font)
	for i in k.army.size():
		var u=k.army[i]
		var x=677+i*216
		draw_line(Vector2(x-12,907),Vector2(x-12,953),Color("dabe8057"))
		var image=Face.artwork(u.id)
		if image:
			var w=image.get_width()
			var box=Rect2(x,902,56,56)
			draw_texture_rect_region(image,box,Rect2(w*.13,w*.14,w*.73,w*.73))
			draw_rect(box,GOLD,false,1.7)
		_txt(u.name,x+131,916,20,WHITE)
		_txt("%d 人"%u.count,x+131,945,18,edge)
	if not is_instance_valid(app.menu_message) or app.menu_message.text=="":
		_txt("每轮 %d 点   ·   每格 1～2 点   ·   扎营 1 点"%app.Campaign.ROUND_AP,220,705,17,WHITE)

func _draw():
	if not current: return
	for i in 4: _badge(i)
	var dark=Color("0a1729f3")
	Art.plate(self,Rect2(827,48,379,59),dark,dark,GOLD,8)
	if hot>=0:
		Art.emblem(self,"crown",Vector2(859,78),.97,TINT[hot])
		_txt(kings[hot].title,938,78,23,SUN)
		_txt("目标 · "+kings[hot].behavior,1110,78,18,WHITE)
	else:
		Art.emblem(self,"crown",Vector2(899,78),.98)
		_txt("选择国王出征",1038,78,26,SUN)
	var hover=ui.panel.get_node("OpenGuide").is_hovered()
	Art.plate(self,GUIDE,Color("243850") if hover else dark,dark,SUN if hover else Color("bf914d"))
	Art.emblem(self,"book",Vector2(1394,75),.8,SUN)
	_txt("行军手册",1451,75,17,WHITE,ui.font)
	_txt("F1",1516,75,16,GOLD,ui.numerals)
	draw_polygon(PackedVector2Array([Vector2.ZERO,Vector2(432,0),Vector2(432,1000),Vector2(0,1000)]),PackedColorArray([Color("18374b"),Color("163046"),Color("081425"),Color("081425")]))
	_ornament()
	_txt("战 役 规 模",224,343,22,GOLD)
	for tab in tabs:
		var e=tab.entry
		var on=e.players==current.players
		var c=tab.rect.get_center()
		var fill=Color("21567c") if on else Color("0c1d2e")
		var lit=tab.button.is_hovered()
		Art.plate(self,tab.rect,fill.lightened(.11 if lit else 0.),Color("0b3856") if on else fill,GOLD if on or lit else Color("536e82"),6,2)
		if on:
			Art.plate(self,tab.rect.grow(-4),Color.TRANSPARENT,Color.TRANSPARENT,GOLD,3,1)
			for x in [78,370]: Art.gem(self,Vector2(x,c.y),4,GOLD)
		draw_line(Vector2(195,c.y-10),Vector2(195,c.y+10),Color("b89668" if on else "466072"))
		_txt(e.name,147,c.y,21,SUN if on else WHITE)
		_txt("%d 方  ·  %d 城"%[e.players,e.cities],276,c.y,17,SUN if on else DIM,ui.font)
	Art.emblem(self,"castle",Vector2(104,653),.77)
	_txt("%d 座城可招募生物   ·   %s"%[current.habitats,("%d 座龙巢"%current.lairs) if current.lairs else "无龙巢"],241,653,17,DIM,ui.font)
	_banner(RESUME,"继续战役","flag","Continue")
	_banner(TRAIN,"演武场","swords","Exercise")
	_banner(ATLAS,"军团图鉴","cards","Atlas")
	if hot>=0: _lineup()
