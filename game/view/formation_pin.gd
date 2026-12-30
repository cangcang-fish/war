extends Control

# Small regimental badges leave the silhouettes and the terrain uncovered.
const Art=preload("regalia.gd")
var unit
var count:int
var team:int
var font:Font

func bind(data,group,anchor:Vector2,face:Font):
	unit=data
	count=group.live
	team=group.team
	font=face
	mouse_filter=MOUSE_FILTER_IGNORE
	size=Vector2(28. if group.kind=="king" else (44. if count>=10 else 37.),19.)
	position=(anchor-size*.5).round()
	show()
	queue_redraw()

func _draw():
	if not unit: return
	if unit.tier==0:
		Art.emblem(self,"crown",Vector2(14,9),.84,Color("ffdc7a"))
		return
	var edge=Color("59c9ed") if team==0 else Color("f39a7a")
	var base=Color("112e46e8") if team==0 else Color("501f26e8")
	var lit=Color("c8f7ff") if team==0 else Color("ffdfc8")
	Art.plate(self,Rect2(Vector2.ZERO,size),base,Color("071521ec"),Color(edge,.78),4,1.)
	draw_string(font,Vector2(17,14),str(count),HORIZONTAL_ALIGNMENT_CENTER,size.x-18.,13,lit)
	var p=Vector2(10,9)
	var route=unit.route
	if unit.get("airborne",false):
		Art.shape(self,[3,4,10,7,17,4,14,10,10,14,6,10],edge)
	elif route in ["H2","E2","N09","O5"]:
		Art.shape(self,[4,12,8,8,4,4,9,4,14,8,9,13],edge)
	elif route in ["H5","E1","E6","E9","U3","N03","N06"]:
		draw_arc(p+Vector2(-4,0),6.,-1.32,1.32,10,edge,1.7,true)
		Art.line(self,[Vector2(7,3),Vector2(5,9),Vector2(7,15)],lit,1.)
		draw_line(Vector2(5,9),Vector2(16,9),lit,1.4,true)
	elif unit.range>=2.: Art.emblem(self,"ap",p,.48,edge)
	elif route in ["H1","O6","U1","N07"]: Art.emblem(self,"shield",p,.48,edge)
	else: Art.emblem(self,"swords",p,.43,edge)
