extends "landscape_mesh.gd"
# The keep, watchtowers and gatehouse follow the proportions in plates 13–14.
# Model-space foundation radius 81. Top of roof 135, flag finial 162.
const STONE=Color("e8d7ab")
const LEDGE=Color("a58463")
const DEEP=Color("48384a")
const GOLD=Color("ffbc3e")
const KEEP=Vector2(0,-10)
const SPIRE=Vector2(0,-15)
var roof:Color
var trim:Color

func build(level:int,royal:bool,tiles:Color,flag:Color):
	roof=tiles
	trim=flag.lightened(.22) if flag.a>0 else Color("dca456")
	cone(Vector2.ZERO,-11,81,77,15,Color("7e715c"),12)
	cone(Vector2.ZERO,4,77,75,4,Color("b2a27d"),12)
	cone(Vector2.ZERO,8,74,73,1,Color("968565"),12)
	box(KEEP,5,58,53,54,STONE)
	box(KEEP,56,64,59,5,LEDGE)
	box(KEEP,61,65,59,6,STONE)
	for i in 7:
		box(KEEP,67+i*4,68-7*i,62-7*i,4,roof.lightened(.065) if i%2 else roof)
	tower(SPIRE,92,15,true)
	for side in [-1,1]:
		box(Vector2(42*side,0),5,10,74,30,STONE)
		box(Vector2(27*side,37),4,31,11,33,STONE)
		for i in 8: box(Vector2(42*side,-33+9*i),34,12,5,6,STONE)
		for i in 4: box(Vector2((14+8*i)*side,37),36,5,12,6,STONE)
		tower(Vector2(41*side,-35),45 if level==1 else 62,13,level>1)
		tower(Vector2(41*side,35),39 if level==1 else 46,15,level>1)
		if royal or level>=3: tower(Vector2(23*side,-8),75,11,true)
		if level>=4: tower(Vector2(42*side,0),59,12,true)
		if level==5: box(Vector2(42*side,0),53,26,26,3,GOLD)
		box(Vector2(20*side,44),18,10,2,19,roof)
		box(Vector2(20*side,45.2),25,3,1,7,Color("ffd16c"))
		box(Vector2(16*side,17),39,6,2,11,DEEP)
	box(Vector2(0,39),5,30,20,42,STONE)
	box(Vector2(0,50),10,19,3,19,DEEP)
	box(Vector2(0,50),28,14,3,5,DEEP)
	box(Vector2(0,50),33,9,3,3,DEEP)
	box(Vector2(0,39),47,35,23,4,LEDGE)
	for i in range(-2,3): box(Vector2(i*7,48),51,4,6,5,STONE)
	for i in 8: box(Vector2(0,53+i*4),8-i,21,4,2,Color("a97140") if i%2 else Color("744734"))
	if flag.a>0:
		cone(SPIRE,122,1.4,1.4,37,Color("362437"),6)
		cone(SPIRE,159,2,1,3,GOLD,6)
		for i in 6: box(Vector2(i*6+3,-15+3*sin(i)),139+2*sin(i),6.1,3,17,flag)

func tower(p:Vector2,h:float,r:float,pointed:bool):
	cone(p,3,r+2,r+1,9,LEDGE,8,PI/8)
	cone(p,10,r,r,h-10,STONE,8,PI/8)
	cone(p,h-6,r,r+3,5,LEDGE,8,PI/8)
	cone(p,h-1,r+3,r+3,4,STONE,8,PI/8)
	for j in 8:
		var angle=TAU*j/8
		var pos=p+Vector2.from_angle(angle)*r*.9
		box(pos,h-20,3,3,10,DEEP,angle)
		if not pointed: box(pos,h+2,5,6,7,STONE,angle)
	if pointed:
		cone(p,h+3,r+5,r+4,3,DEEP,8,PI/8)
		cone(p,h+6,r+5,r*.64,r*.84,roof,8,PI/8)
		cone(p,h+6+r*.84,r*.69,1,r*1.26,roof,8,PI/8)
		cone(p,h+6+r*2.1,2,1,6,GOLD,8,PI/8)
		cone(p,h+4,r+5,r+5,1.7,trim,8,PI/8)
