extends Button
# Card composition uses the supplied 360 x 504 design grid, independent of HUD scale.
const Deco=preload("regalia.gd")
const Marks=preload("card_marks.gd")
var marks=0
const PAPER=Color("fff4d8")
const SUN=Color("ffe8ae")
const AQUA=Color("75faff")
static var textures={}
var unit
var stock
var bold
var numbers
var face
var fallback=false
var raised=false
var glowing=false
var folded=false

static func artwork(code):
	if not textures.has(code):
		var path="res://view/cards/"+code+".png"
		var tex=null
		if ResourceLoader.exists(path): tex=load(path)
		elif FileAccess.file_exists(path):
			# Source builds may already have a populated import cache from Demo04.
			var img=Image.new()
			if img.load_png_from_buffer(FileAccess.get_file_as_bytes(path))==OK:
				img.generate_mipmaps()
				tex=ImageTexture.create_from_image(img)
		textures[code]=tex
	return textures[code]

func configure(data,count,body,digits):
	unit=data
	marks=Marks.for_unit(unit)
	stock=count
	bold=body
	numbers=digits
	face=artwork(data.id)
	fallback=face==null
	if fallback:
		face=artwork("back")
		if marks==Marks.GROUND: marks=0
	flat=true
	focus_mode=FOCUS_NONE
	texture_filter=TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_default_cursor_shape=CURSOR_POINTING_HAND
	restore_tooltip()
	for key in ["normal","hover","pressed","focus","disabled","hover_pressed"]:
		add_theme_stylebox_override(key,StyleBoxEmpty.new())

static func skill_text(data):
	if data.has("active"): return data.skill
	if data.get("airborne",false):
		return "%s\n%s"%[data.skill,data.skill_rule]
	return data.skill

func restore_tooltip():
	var role=(Marks.describe(marks)+" · " if marks else "")+unit.role
	tooltip_text="%s　%s\n%s\n%s"%[unit.name,role,unit.behavior,skill_text(unit)]

func lettering(value,x,y,px,width,color,font):
	var ratio=size.x/360.
	var sz=roundi(px*ratio)
	while sz>9 and font.get_string_size(value,0,-1,sz).x>width*ratio: sz-=1
	var pos=Vector2(x*ratio,y*ratio)
	pos.x-=font.get_string_size(value,0,-1,sz).x*.5
	pos.y+=(font.get_ascent(sz)-font.get_descent(sz))*.5
	draw_string(font,pos.round(),value,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,color)

func _draw():
	var r=Rect2(Vector2.ZERO,size)
	if raised or glowing:
		for i in range(4,22,3):
			draw_rect(r.grow(i),Color("29deff0a") if raised else Color("ffdf6d10"),false,4)
		Deco.plate(self,r.grow(2),Deco.INK,Deco.INK,AQUA if raised else SUN,8,2)
	if face: draw_texture_rect(face,r,false)
	if fallback:
		# No unrelated unit art or 3D portrait is substituted for a missing illustration.
		var s=size.x/360.
		for box in [Rect2(14,16,68,76),Rect2(272,16,74,76),Rect2(18,345,324,134)]:
			Deco.plate(self,Rect2(box.position*s,box.size*s),Color("17293e"),Deco.INK,Deco.GOLD,4,1)
		draw_line(Vector2(32,407)*s,Vector2(328,407)*s,Deco.GOLD,1)
	lettering(["","I","II","III","IV","V"][int(unit.tier)],48,53,40,56,PAPER,numbers)
	Marks.paint(self,size.x,marks)
	if stock!=null: lettering("×"+str(int(stock)),309,53,36,65,PAPER,bold)
	if folded:
		Deco.plate(self,Rect2(-1,80,size.x+2,33),Color("122137f7"),Deco.INK,Deco.GOLD,4,1)
		lettering(unit.name,180,321,51,345,PAPER,bold)
		return
	lettering(unit.name,180,375,43,260,PAPER,bold)
	lettering("%d 人"%unit.count,180,443,41,230,SUN,bold)
	if raised or glowing or (is_hovered() and mouse_filter!=MOUSE_FILTER_IGNORE):
		for a in [1,-1]:
			for b in [1,-1]:
				draw_set_transform(Vector2(-3 if a>0 else size.x+3,-3 if b>0 else size.y+3),0,Vector2(a,b))
				var p=[Vector2(0,18),Vector2(0,4),Vector2(4,4),Vector2(4,0),Vector2(18,0)]
				Deco.line(self,p,Deco.INK,6)
				Deco.line(self,p,SUN,3)
		draw_set_transform(Vector2.ZERO)
