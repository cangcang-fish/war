extends Control

const Art=preload("regalia.gd")
const Card=preload("card_face.gd")
const WIDTH=204
const ROW=49
const LIMIT=11
const TOP=85
var game
var troops=[{},{}]
var pages=[0,0]
var arrows=[]

func build(app):
	game=app
	mouse_filter=MOUSE_FILTER_IGNORE
	for side in 2:
		var x=left_edge(side)
		for direction in [-1,1]:
			var btn=game.ui.action("‹" if direction<0 else "›",x+(10 if direction<0 else WIDTH-48),TOP+49+LIMIT*ROW,38,30,turn.bind(side,direction),"plain","",18,self)
			btn.hide()
			arrows.append(btn)

func left_edge(side):
	return 16 if side==0 else 1440-WIDTH-16

func turn(side,direction):
	pages[side]=posmod(pages[side]+direction,ceili(troops[side].size()/float(LIMIT)))
	queue_redraw()

func sync():
	visible=game.show_rosters
	if not visible: return
	# Replaced groups keep fighting. A reserve only counts from its first deployment.
	var next=[{},{}]
	for g in game.b.groups:
		if not g.entered or g.kind=="king": continue
		var team=next[g.team]
		team[g.code]=team.get(g.code,Vector2i.ZERO)+Vector2i(g.live,g.hp.size())
	for team in next:
		for code in team.keys():
			if team[code].x==0: team.erase(code)
	if troops==next: return
	troops=next
	for side in 2:
		var count=troops[side].size()
		pages[side]=mini(pages[side],maxi(0,ceili(count/float(LIMIT))-1))
		for i in 2: arrows[side*2+i].visible=count>LIMIT
	queue_redraw()

func _draw():
	for side in 2:
		draw_set_transform(Vector2(left_edge(side),TOP))
		draw_side(side)
	draw_set_transform(Vector2.ZERO)

func draw_side(side):
	var ui=game.ui
	var tint=ui.ICE if side==0 else ui.PINK
	var shade=Color("204469") if side==0 else Color("663333")
	var list=troops[side].keys()
	var first=pages[side]*LIMIT
	var n=mini(LIMIT,list.size()-first)
	var height=52+maxi(1,n)*ROW+(36 if list.size()>LIMIT else 0)
	Art.plate(self,Rect2(0,0,WIDTH,height),Color("101f30ed"),Color("081322e3"),Color("b18b55"),8,1.3)
	Art.plate(self,Rect2(4,4,WIDTH-8,36),shade,shade.darkened(.4),Color(tint,.44),5,1)
	Art.gem(self,Vector2(16,22),5,tint)
	draw_string(ui.bold,Vector2(28,29),"我方兵力" if side==0 else "敌方兵力",0,100,18,ui.PALE)
	draw_string(ui.bold,Vector2(128,28),"%d 种"%list.size(),2,59,15,tint)
	if n==0: draw_string(ui.bold,Vector2(0,75),"无存活士兵",1,WIDTH,16,ui.MUTED)
	for i in n:
		var code=list[first+i]
		var stat=troops[side][code]
		var title=game.b.db.units[code].name
		var y=46+i*ROW
		var frame=Rect2(11,y+3,37,37)
		var image=Card.artwork(code)
		if image:
			var w=image.get_width()
			draw_texture_rect_region(image,frame,Rect2(0,0,w,w))
		else:
			draw_rect(frame,shade)
			draw_string(ui.bold,Vector2(11,y+28),title.left(1),1,37,19,tint)
		draw_rect(frame,Color("c5a56c"),false,1)
		draw_string(ui.bold,Vector2(57,y+23),title,0,94,clampi(floori(94./title.length()),11,16),ui.PALE)
		draw_string(ui.numerals,Vector2(148,y+23),str(stat.x),2,43,21 if stat.x<100 else 18,tint)
		draw_rect(Rect2(58,y+32,132,4),Color("405061"))
		draw_rect(Rect2(58,y+32,maxf(1,132.*stat.x/stat.y),4),tint)
		if i>0: draw_line(Vector2(11,y-3),Vector2(WIDTH-11,y-3),Color("ffffff22"))
	if list.size()>LIMIT:
		draw_string(ui.numerals,Vector2(0,70+LIMIT*ROW),"%d / %d"%[pages[side]+1,ceili(list.size()/float(LIMIT))],1,WIDTH,15,ui.PALE)
