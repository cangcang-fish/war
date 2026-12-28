extends Button

# 图 39. The illustration, crest and frame are the artist's unlettered face.
const Spells=preload("../core/spells.gd")
const Art=preload("regalia.gd")
const Marks=preload("card_marks.gd")
static var textures={}
var data
var ui
var priced=false
var marked=false
var halo

static func artwork(code):
	if not textures.has(code):
		var path="res://view/spells/"+code+".png"
		var tex=null
		if ResourceLoader.exists(path): tex=load(path)
		elif FileAccess.file_exists(path):
			var image=Image.new()
			if image.load_png_from_buffer(FileAccess.get_file_as_bytes(path))==OK:
				image.generate_mipmaps()
				tex=ImageTexture.create_from_image(image)
		textures[code]=tex
	return textures[code]

func configure(hud,code,shop=false):
	ui=hud
	data=Spells.CARDS[code]
	priced=shop
	focus_mode=Control.FOCUS_NONE
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	for style in ["normal","hover","pressed","hover_pressed","focus","disabled"]:
		add_theme_stylebox_override(style,StyleBoxEmpty.new())
	queue_redraw()

func _caption(value,y,width,px,color,font):
	var scale_x=size.x/360.
	var fs=maxi(9,roundi(px*scale_x))
	while fs>9 and font.get_string_size(value,0,-1,fs).x>width*scale_x: fs-=1
	var x=(size.x-font.get_string_size(value,0,-1,fs).x)*.5
	var pt=Vector2(x,y*scale_x+(font.get_ascent(fs)-font.get_descent(fs))*.5).round()
	draw_string_outline(font,pt,value,0,-1,fs,2,Art.INK)
	draw_string(font,pt,value,0,-1,fs,color)

func _draw():
	if not data: return
	var box=Rect2(0,0,size.x,size.x*1.4)
	var hot=is_hovered() and mouse_filter!=MOUSE_FILTER_IGNORE
	if halo:
		draw_texture_rect(halo,box.grow(104),false,Color(Color(data.color),.82))
		Art.plate(self,box.grow(4),Art.INK,Art.INK,Art.SUN,7,2)
	if priced and (marked or hot):
		Art.plate(self,Rect2(Vector2.ZERO,size).grow(6),Color("4d365e") if marked else Color("353555"),Color("27233c"),Art.SUN if marked else Color(data.color),8)
	var texture=artwork(data.id)
	if texture:
		draw_texture_rect(texture,box,false)
		# Bridge the printed gold divider through the title with its neighbouring gradient.
		var w=texture.get_width()
		draw_texture_rect_region(texture,Rect2(box.size.x*.48,box.size.x*.907,box.size.x*.04,box.size.x*.159),Rect2(w*.44,w*.907,w*.04,w*.159))
	Marks.paint(self,box.size.x,Marks.MAGIC,true)
	_caption(data.kind,293,150,28,Color(data.color),ui.bold)
	_caption(data.name,356,253,37,Art.SUN,ui.title_weight)
	_caption(data.short,433,284,29,ui.PALE,ui.bold)
	if priced:
		var center=Vector2(size.x*.5,box.end.y+18)
		Art.emblem(self,"coin",center+Vector2(-16,0),.74)
		var font=ui.numerals
		draw_string(font,(center+Vector2(5,(font.get_ascent(21)-font.get_descent(21))*.5)).round(),str(data.price),0,-1,21,Art.SUN)
