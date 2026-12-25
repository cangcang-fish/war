extends CanvasLayer

const INK=Color("0c1927")
const GOLD=Color("f3c779")
const ICE=Color("90dffc")
const PINK=Color("ff9881")
const PALE=Color("e5ebdf")
const MUTED=Color("97afbd")
const SHADES=[Color("23557c"),Color("773d38"),Color("56467a"),Color("225f56")]
var panel=Control.new()
var font=SystemFont.new()
var margin=6

func _ready():
	font.font_names=["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC","SimHei"]
	add_child(panel)
	panel.size=Vector2(1440,900)
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var style=Theme.new()
	style.default_font=font
	style.default_font_size=18
	panel.theme=style

func clean():
	for child in panel.get_children():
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

func cell_center(slot):
	if slot>=48: return Vector2(240,129.2+(slot-48)*108.76)
	return Vector2(360+slot%8*120,129.2+(slot>>3)*108.76)

func slot_at(p):
	var x=floori((p.x-180)/120.0)
	var y=floori((p.y-74.8)/108.76)
	if x<0 or x>8 or y<0 or y>5: return -1
	return 48+y if x==0 else y*8+x-1
