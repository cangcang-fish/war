extends RefCounted

# Contact material for standard attacks and releases, weapon silhouette,
# edge colour. Use combat routes, including the two-letter air routes.
enum {STEEL, AXE, WOOD, EMBER, FROST, VOLT, BLOOD, LEAF, SOUL, STONE, BONE, TIDE}
const STYLES={
	"H1":[STEEL,STEEL,"sword",Color("ffd487")],
	"H2":[STEEL,STEEL,"lance",Color("ffbc58")],
	"H3":[STEEL,STEEL,"pike",Color("ffeab3")],
	"H4":[WOOD,STEEL,"bolt",Color("e1c691")],
	"H5":[WOOD,LEAF,"bow",Color("a8da7b")],
	"H6":[STONE,AXE,"hammer",Color("ffad43")],
	"H7":[STEEL,STEEL,"hook",Color("ffe7ac")],
	"H8":[EMBER,EMBER,"shell",Color("ff8230")],
	"O1":[VOLT,VOLT,"spark",Color("af88ff")],
	"O2":[STONE,STONE,"hammer",Color("f68738")],
	"O3":[AXE,AXE,"twin",Color("ff803b")],
	"O4":[BONE,BONE,"javelin",Color("ffd193")],
	"O5":[BLOOD,BLOOD,"fang",Color("ff6855")],
	"O6":[STEEL,STONE,"shield",Color("fdb151")],
	"O7":[STONE,STONE,"rock",Color("d99759")],
	"O8":[AXE,AXE,"axe",Color("ff711f")],
	"E1":[WOOD,SOUL,"bow",Color("63e3db")],
	"E2":[STEEL,FROST,"lance",Color("78e5ff")],
	"E3":[STEEL,SOUL,"twin",Color("69efca")],
	"E4":[VOLT,VOLT,"dagger",Color("b99aff")],
	"E5":[LEAF,LEAF,"pike",Color("a6e962")],
	"E6":[WOOD,VOLT,"bolt",Color("bfa8ff")],
	"E7":[SOUL,SOUL,"disc",Color("77efee")],
	"E8":[LEAF,LEAF,"hammer",Color("b8e644")],
	"U1":[BONE,BONE,"sword",Color("ede1ac")],
	"U2":[FROST,FROST,"shard",Color("67ceff")],
	"U3":[BONE,SOUL,"bow",Color("ae88ea")],
	"U4":[BLOOD,BLOOD,"hook",Color("ff3658")],
	"U5":[BLOOD,BLOOD,"claw",Color("df4548")],
	"U6":[SOUL,VOLT,"claw",Color("ab74fc")],
	"U7":[BONE,BONE,"pike",Color("c4eaba")],
	"U8":[SOUL,SOUL,"wisp",Color("47e8c2")],
	"H9":[STEEL,STEEL,"quill",Color("aff3ff")],
	"HA":[EMBER,EMBER,"shell",Color("ff9444")],
	"O9":[AXE,AXE,"hatchet",Color("ff863d")],
	"OA":[VOLT,VOLT,"spark",Color("b084ff")],
	"E9":[LEAF,LEAF,"dart",Color("b0ec52")],
	"EA":[SOUL,SOUL,"pollen",Color("68f6d6")],
	"U9":[BLOOD,BLOOD,"quill",Color("ea415d")],
	"UA":[VOLT,VOLT,"wisp",Color("9e75fa")],
	"N01":[STEEL,STEEL,"pincer",Color("ffab60")],
	"N02":[TIDE,TIDE,"jet",Color("5ccfff")],
	"N03":[LEAF,LEAF,"dart",Color("9adb38")],
	"N04":[BLOOD,BLOOD,"fang",Color("ef5961")],
	"N05":[FROST,FROST,"horn",Color("8ae4ff")],
	"N06":[FROST,FROST,"quill",Color("90dcff")],
	"N07":[STONE,STONE,"shield",Color("ecbb72")],
	"N08":[EMBER,EMBER,"shell",Color("ff6624")],
	"N09":[STONE,STONE,"horn",Color("f9c26f")],
	"N10":[VOLT,VOLT,"spark",Color("9382ff")],
	"N11":[EMBER,EMBER,"fang",Color("ff6419")],
	"HK":[STEEL,STEEL,"shield",Color("ffda69")],
	"OK":[AXE,BLOOD,"axe",Color("ff5933")],
	"EK":[SOUL,SOUL,"star",Color("9ffdd5")],
	"UK":[VOLT,VOLT,"wisp",Color("be84fb")]}

static func tier(unit)->int:
	return int(unit.tier) if unit.tier>0 else 4

static func spatial_swing(unit)->bool:
	return unit.route in ["O8","OK","H6","E8","O2","O3","E3","H7","U4"] or (unit.route=="H1" and tier(unit)>=4)

static func heavy(route:String)->bool:
	return STYLES[route][2] in ["axe","hammer","horn","shell"] or route=="N11"

const POWER=[0.,.83,.94,1.04,1.23,1.41]

static func weight(unit)->float:
	var rank=tier(unit)
	return POWER[rank]*(1.12 if heavy(unit.route) else 1.)

static func moving_head(hud,p:Vector2,dir:Vector2,route:String,k:float,age:float,gain:float):
	var style=STYLES[route]
	var c:Color=style[3]
	var normal=dir.orthogonal()
	var back=p-dir*k*8.
	var lit=Color(c.lerp(Color("fff2cb"),.39),gain)
	var edge=Color(c,gain*.83)
	match style[2]:
		"javelin","quill","dart","shard","jet":
			var length=(17. if style[2]=="javelin" else 9.)*k
			var side=normal*k*(2.7 if style[2]=="shard" else 1.6)
			hud.draw_colored_polygon([p,p-dir*length+side,p-dir*length-side],edge)
			hud.draw_line(p-dir*length,p,lit,k,true)
			if style[2]=="jet" or style[2]=="quill":
				for d in [-1.,1.]:
					hud.draw_line(back+normal*d*4.*k,p-dir*3.*k,edge,k,true)
		"disc","hatchet":
			var angle=age*25.
			hud.draw_arc(p,4.6*k,angle,angle+4.5,12,edge,1.7*k,true)
			hud.draw_line(p,p+Vector2.from_angle(angle)*5.*k,lit,1.2*k,true)
		"rock","shell":
			hud.draw_circle(p,3.7*k,Color("553739",gain),true,-1.,true)
			hud.draw_arc(p,3.4*k,dir.angle()-1.55,dir.angle()+1.55,9,lit,k*1.35,true)
		"wisp","spark","pollen","star":
			for sign_dir in [-1.,1.]:
				var q=p-dir*4.*k+normal*sign_dir*(2.+sin(age*38.))*k
				hud.draw_polyline([back,q,p],edge,1.2*k,true)
			hud.draw_circle(p,1.6*k,lit,true,-1.,true)
		_: hud.draw_line(back,p,lit,1.45*k,true)
