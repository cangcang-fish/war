extends RefCounted
# Ambient details only. MapOutline owns hover feedback and MapOrders owns routes.
const Mark=preload("map_camera_marks.gd")
const Art=preload("regalia.gd")
var phase=0.
var active=false

func reset(n):
	n.terrain.still()
	active=false

func advance(_n,time:float,_delta:float):
	active=true
	phase=time*TAU/7.92

static func glow(n,p:Vector2,r:float,col:Color):
	for j in 8:
		n.draw_circle(p,r*(1.-.108*j),Color(col,col.a*(.055+.017*j)),true,-1,true)

static func star(n,p:Vector2,d:float,col:Color):
	glow(n,p,d*2.2,Color(col,col.a*.69))
	n.draw_set_transform(p,0.,Vector2.ONE*d)
	Art.shape(n,[-1,0,-.17,-.14,0,-1.45,.17,-.14,1,0,.17,.14,0,1.45,-.17,.14],col)
	n.draw_set_transform(Vector2.ZERO)

func crown(n,box:Rect2):
	if not active:
		Mark.crown(n,box)
		return
	var s=box.size.x/84.
	box.position.y+=4.6*s*sin(phase*3.)
	glow(n,box.get_center(),(65.+9.*cos(phase*3.))*s,Color("ffbd4855"))
	Mark.crown(n,box)
	star(n,box.get_center()+Vector2(-27,-25)*s,(5.+3.*sin(phase*6.))*s,Color("fffbd5"))

func draw(n):
	var view=Rect2(Vector2.ZERO,n.size)
	for id in n.bases.size():
		var p=n.bases[id]
		var r=n.radii[id]
		if not view.grow(r).has_point(p): continue
		var code=n.terrain.landmark(id).code
		if code in ["U","O"]:
			var fire=Color("ffa1365c" if code=="O" else "c667ff71")
			glow(n,p+Vector2(.11,-.29)*r,r*(.18+.046*sin(phase*4.)),fire)
	for id in n.sites:
		var p=n.sites[id]
		var r=n.wild_radius(id)
		if not view.grow(r).has_point(p) or n.terrain.habitats[id].code!="N01": continue
		for j in 3:
			var b=fposmod(j/3.+phase*4./TAU,1.)
			n.draw_set_transform(p-Vector2(.067,.01)*r,0.,Vector2(1.,.52+.11*b))
			n.draw_arc(Vector2.ZERO,r*(.26+.26*b),-.35,1.97,24,Color(.87,1.,1.,.7*sin(b*PI)),1.7,true)
		n.draw_set_transform(Vector2.ZERO)
