extends RefCounted
# Fig. 37A. Each faction shares one low-poly enceinte. The siege transition
# is driven by the same material and transform as the inner keep.
const Batch=preload("landscape_mesh.gd")
static var walls={}
static func mesh(code:String)->ArrayMesh:
	if walls.has(code): return walls[code]
	var b=Batch.new()
	var palette={
		"H":["b8aa97","ffe6ad","1247ae"],"O":["673432","be8451","a62915"],
		"E":["729779","cee5aa","108f73"],"U":["524b69","9992b2","372453"],
		"C":["b99f79","f7e0b0","723e29"]}[code]
	var stone=Color(palette[0]).srgb_to_linear()
	var trim=Color(palette[1]).srgb_to_linear()
	var roof=Color(palette[2]).srgb_to_linear()
	for i in 32:
		var angle=i*TAU/32.
		var p=Vector2.from_angle(angle)*.96
		if p.y>0 and absf(p.x)<.24: continue
		b.box(p,.106,.136,.206,.203,stone.darkened(.09 if i%2 else .0),angle)
		b.box(p,.307,.15,.205,.042,trim.darkened(.17),angle)
		if code=="O":
			b.cone(p,.323,.083,.005,.155,trim,5)
		else:
			b.box(p,.344,.112,.106,.083,trim,angle)
	for side in [-1,1]:
		b.box(Vector2(side*.156,.921),.138,.12,.238,.371,stone)
		b.box(Vector2(side*.156,1.028),.15,.078,.059,.37,trim)
		b.box(Vector2(side*.156,1.041),.29,.048,.045,.073,roof)
	b.box(Vector2(0,.913),.165,.211,.132,.25,Color("25141e").srgb_to_linear())
	b.box(Vector2(0,.92),.417,.417,.238,.098,stone)
	b.box(Vector2(0,1.05),.408,.065,.05,.074,Color("ffce55").srgb_to_linear())
	for step in 4:
		b.box(Vector2(0,.915),.507+step*.044,.515-step*.065,.355-step*.066,.052,roof.lightened(.034*step))
	for step in 5:
		b.box(Vector2(0,1.14-step*.042),.055,.23,.051,.031+step*.021,trim.darkened(.12*(step%2)))
	walls[code]=b.commit(null)
	return walls[code]
