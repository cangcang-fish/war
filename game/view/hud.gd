extends CanvasLayer

const INK=Color("0a1324")
const GOLD=Color("edc680")
const ICE=Color("80dafa")
const PINK=Color("ff9679")
const PALE=Color("fff4d8")
const MUTED=Color("b0c1ce")
const SHADES=[Color("23557c"),Color("773d38"),Color("56467a"),Color("225f56")]
var panel=Control.new()
var font=SystemFont.new()
const Deco=preload("regalia.gd")
const CardFace=preload("card_face.gd")
const SUN=Color("ffe8ae")
const AQUA=Color("75faff")
var stage
var bold=SystemFont.new()
var title_font=SystemFont.new()
var title_weight=FontVariation.new()
var numerals=SystemFont.new()
var margin=6

func _ready():
	font.font_names=["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC","SimHei"]
	bold.font_names=font.font_names
	bold.font_weight=700
	title_font.font_names=["KaiTi","STKaiti","Microsoft YaHei"]
	title_font.font_weight=700
	title_weight.base_font=title_font
	title_weight.variation_embolden=.65
	numerals.font_names=["Georgia","Microsoft YaHei"]
	numerals.font_weight=700
	add_child(panel)
	panel.size=Vector2(1440,900)
	get_viewport().size_changed.connect(center_panel)
	center_panel()
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var style=Theme.new()
	style.default_font=font
	style.default_font_size=18
	panel.theme=style

func clean(keep=null):
	for child in panel.get_children():
		if child==keep: continue
		panel.remove_child(child)
		child.queue_free()

func frame(bg,border=Color.TRANSPARENT,r=6):
	var style=StyleBoxFlat.new()
	style.bg_color=bg
	style.border_color=border
	style.set_border_width_all(1)
	style.set_corner_radius_all(r)
	return style

func place(node,x,y,w,h,parent=null):
	if parent==null: parent=panel
	parent.add_child(node)
	node.position=Vector2(x,y)
	node.size=Vector2(w,h)
	return node

func rect(x,y,w,h,bg=INK,border=Color.TRANSPARENT,r=6,parent=null):
	var node=Panel.new()
	node.add_theme_stylebox_override("panel",frame(bg,border,r))
	node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return place(node,x,y,w,h,parent)

func label(text,x,y,w,h,sz=18,color=PALE,align=HORIZONTAL_ALIGNMENT_CENTER,parent=null):
	var node=Label.new()
	node.text=text
	node.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	node.horizontal_alignment=align
	node.add_theme_font_size_override("font_size",sz)
	node.add_theme_color_override("font_color",color)
	node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	node.clip_text=true
	return place(node,x,y,w,h,parent)

func button(text,x,y,w,h,action,bg=Color("1b354b"),color=PALE,sz=18,parent=null):
	var node=Button.new()
	node.text=text
	node.focus_mode=Control.FOCUS_NONE
	node.clip_text=true
	node.add_theme_stylebox_override("normal",frame(bg,bg.lightened(0.22)))
	node.add_theme_stylebox_override("hover",frame(bg.lightened(0.09),GOLD))
	node.add_theme_stylebox_override("pressed",frame(bg.darkened(0.2),GOLD))
	node.add_theme_color_override("font_color",color)
	node.add_theme_stylebox_override("disabled",frame(bg.darkened(0.4),bg))
	node.add_theme_color_override("font_disabled_color",MUTED)
	node.add_theme_color_override("font_hover_color",GOLD)
	node.add_theme_font_size_override("font_size",sz)
	if action.is_valid(): node.pressed.connect(action)
	return place(node,x,y,w,h,parent)

func list_area(x,y,w,h,vertical=true):
	var scroll=ScrollContainer.new()
	if vertical: scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	else: scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	place(scroll,x,y,w,h)
	var content=Control.new()
	scroll.add_child(content)
	content.custom_minimum_size=Vector2(w-18,1) if vertical else Vector2(1,h-18)
	return content

func center_panel():
	panel.position=(get_viewport().get_visible_rect().size-panel.size)*.5

func cell_center(slot): return stage.cell_center(slot)
func slot_at(p): return stage.slot_at(p)

func art(kind,x,y,w,h,col=GOLD,parent=null):
	var node=Deco.new()
	node.kind=kind
	node.tint=col
	return place(node,x,y,w,h,parent)

func icon(kind,x,y,s=1.0,col=GOLD,parent=null):
	var node=art(kind,x-16,y-16,32,32,col,parent)
	node.icon_scale=s
	return node

func text(value,x,y,w,h,sz=18,color=PALE,align=1,parent=null,face="bold"):
	var node=label(value,x,y,w,h,sz,color,align,parent)
	node.add_theme_font_override("font",title_weight if face=="title" else (numerals if face=="number" else bold))
	if face=="title":
		node.add_theme_color_override("font_outline_color",INK)
		node.add_theme_constant_override("outline_size",3)
	return node

func action(caption,x,y,w,h,callback,skin="plain",glyph="",sz=17,parent=null,ap_cost:int=0):
	var btn=Button.new()
	btn.text=caption
	btn.focus_mode=Control.FOCUS_NONE
	btn.clip_text=true
	btn.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	btn.set_meta("skin",skin)
	btn.set_meta("glyph",glyph)
	if ap_cost>0: btn.set_meta("ap_cost",ap_cost)
	for mode in ["normal","hover","pressed","disabled","hover_pressed","focus"]:
		btn.add_theme_stylebox_override(mode,StyleBoxEmpty.new())
	btn.add_theme_font_size_override("font_size",sz)
	btn.add_theme_font_override("font",font if skin=="plain" else bold)
	btn.draw.connect(Deco.action_face.bind(btn))
	if callback.is_valid(): btn.pressed.connect(callback)
	return place(btn,x,y,w,h,parent)

func card(unit,stock,x,y,width,parent=null):
	var node=CardFace.new()
	node.configure(unit,stock,bold,numerals)
	return place(node,x,y,width,width*1.4,parent)

func portrait(source,models,code,x,y,w,h,parent=null,col=GOLD):
	var box=art("portrait",x,y,w,h,col,parent)
	var clip=place(Control.new(),2,2,w-4,h-4,box)
	clip.mouse_filter=Control.MOUSE_FILTER_IGNORE
	clip.clip_contents=true
	var extent=roundi(h*2.1)
	var anchor={"HK":Vector2(.53,.185),"UK":Vector2(.51,.225),"OK":Vector2(.50,.24),"EK":Vector2(.51,.215),"H11":Vector2(.53,.187),"O11":Vector2(.51,.22),"E11":Vector2(.5,.20)}.get(code,Vector2(.5,.18))
	if code.begins_with("N"): anchor=Vector2(.5,.10)
	source.attach(clip,code,models,w*.47-extent*anchor.x-2,1-extent*anchor.y,extent)
	return box
