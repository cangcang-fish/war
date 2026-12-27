extends RefCounted
# Small reusable procedural brushes in ground space, before camera projection.
# No baked battle layouts. Only dry blood and the cold crater enter the tiles.
const STONE=[Color("1d1920f0"),Color("413532fa"),Color("75604cec")]
const CHAR=[Color("16151bee"),Color("271e21ed"),Color("4a3930dc")]
var rng=RandomNumberGenerator.new()
var canvas:Image
var center:Vector2
var tilt:float
var scale_px:float
var cache={}

func get_stamp(kind:String,variant:int,grass:bool=false,scorched:bool=false)->Image:
	var key=[kind,variant,grass,scorched]
	if cache.has(key): return cache[key]
	rng.seed=124912+1369*variant+kind.hash()
	var size=66 if kind=="blood" else (88 if kind=="pit" else 112)
	canvas=Image.create(size,size,false,Image.FORMAT_RGBA8)
	center=Vector2.ONE*size*.5
	tilt=variant*TAU/16.
	scale_px=size/2.
	match kind:
		"blood": _blood(grass)
		"pit": _pit(grass)
		"wet": _wet()
		"embers": _embers()
		"ice": _ice()
		"bolt": _bolt()
		"axe": _axe()
		"bone","ash": _debris(kind=="bone")
	if scorched:
		var data=canvas.get_data()
		for i in range(3,data.size(),4): data[i]=roundi(data[i]*.32)
		canvas.set_data(size,size,false,Image.FORMAT_RGBA8,data)
	cache[key]=canvas
	return canvas

func _r(lo=0.,hi=1.):
	return rng.randf_range(lo,hi)

func _spot(p:Vector2,r:float,c:Color,ratio=1.):
	var a=Vector2i((center+p.rotated(tilt)*scale_px).round())
	var w=maxf(.55,r*scale_px)
	var h=maxf(.55,w*ratio)
	for y in range(-floori(h),floori(h)+1):
		if a.y+y<0 or a.y+y>=canvas.get_height(): continue
		var span=floori(w*sqrt(maxf(0.,1.-y*y/(h*h))))
		var low=maxi(0,a.x-span)
		var high=mini(canvas.get_width()-1,a.x+span)
		if high>=low: canvas.fill_rect(Rect2i(low,a.y+y,high-low+1,1),c)

func _line(a:Vector2,b:Vector2,r:float,c:Color,tip=.18):
	var n=maxi(1,ceili(a.distance_to(b)*scale_px))
	for i in n+1:
		var t=float(i)/n
		_spot(a.lerp(b,t),r*lerpf(1.,tip,t),c)

func _blood(grass):
	var stretch=_r(.85,1.06)*(.79 if grass else 1.)
	for layer in 3:
		for i in 11:
			var p=Vector2(_r(-.54,.44)*stretch,_r(-.18,.18))*(1.-.19*layer)
			var color=[Color("2c0b18a4"),Color("580713e7"),Color("710919ed")][layer]
			_spot(p,_r(.09,.21)-layer*.018,color,_r(.64,1.))
	for i in 8:
		var p=Vector2(_r(-.21,.13),_r(-.16,.16))
		var end=p+Vector2(stretch*_r(.4,.92),_r(-.14,.14))
		_line(p,end,_r(.024,.063),Color("680816e3"))
	for i in (37 if grass else 24):
		var p=Vector2.from_angle(_r(0.,TAU))*_r(.35,.94)
		_spot(p*Vector2(.97,.65),_r(.009,.052),Color("5b0714e3"))

func _wet():
	for i in 15:
		var p=Vector2(_r(-.36,.19),_r(-.14,.14))
		_line(p,p+Vector2(_r(.08,.32),_r(-.07,.07)),_r(.018,.11),Color("901021dc"))
	for i in 6:
		var p=Vector2(_r(-.28,.23),_r(-.1,.1))
		_line(p,p+Vector2(.14,-.02),.013,Color("dd4b42ba"))

func _chip(p,d,palette):
	var v=Vector2.from_angle(_r(-.55,.55))*d
	var n=v.orthogonal()
	_spot(p+Vector2(.012,.022),d*1.14,palette[0],.64)
	_line(p-v,p+v,d*.76,palette[1],.24)
	_line(p-v*.76-n*.36,p+v*.65-n*.18,d*.34,palette[2],.18)

func _fracture(angle:float,reach:float,r:float,c:Color):
	var p=Vector2.ZERO
	for j in 5:
		var q=p+Vector2.from_angle(angle+_r(-.6,.6))*reach*.2
		_line(p,q,r*(1.-j*.14),c,.8)
		if j==2: _line(p,p+Vector2.from_angle(angle+1.1)*reach*.27,r*.56,c)
		p=q

func _pit(grass):
	for i in 16:
		var a=i*TAU/16.
		var d=Vector2.from_angle(a)
		_spot(d*_r(.3,.46),_r(.18,.32),Color("17131b80"))
		_fracture(a,_r(.59,.99),.024,Color("1c131adc"))
	_spot(Vector2.ZERO,.53,Color("21191ded"),.93)
	for i in 31:
		var d=Vector2.from_angle(i*2.4)
		if grass:
			var p=d*_r(.43,.7)
			_line(p,p+d.rotated(_r(-.7,.7))*_r(.07,.25),.036,Color("231a17ba"))
		else: _chip(d*_r(.48,.82),_r(.022,.086),STONE)
	for i in 27:
		_spot(Vector2.from_angle(i*2.4)*_r(.07,.35),_r(.09,.16),Color("160f18e8"))
	for i in 32:
		_chip(Vector2.from_angle(i*2.4)*_r(.03,.42),_r(.015,.044),CHAR)

func _embers():
	for i in 18:
		_spot(Vector2.from_angle(i*2.4)*_r(.03,.27),_r(.08,.16),Color("ae43156f"))
	for i in 9:
		_fracture(i*TAU/9.,_r(.3,.59),.022,Color("ff7421ee"))
	for i in 23:
		_spot(Vector2.from_angle(i*2.4)*_r(.05,.34),_r(.01,.033),Color("ffb535f0"))

func _ice():
	for i in 15:
		var d=Vector2.from_angle(i*2.4)
		_line(d*.1,d*_r(.48,.92),_r(.12,.24),Color("65bfde6e"))
		_fracture(i*2.4,_r(.48,.88),.012,Color("c1ecfabe"))
	for i in 14:
		_chip(Vector2.from_angle(i*2.4)*_r(.15,.65),_r(.027,.081),[Color("254863af"),Color("79bdcfcf"),Color("d8fbffe9")])

func _bolt():
	_spot(Vector2.ZERO,.46,Color("3718485b"))
	for i in 11:
		_fracture(i*TAU/11.,_r(.55,1.),.028,Color("21162cd7"))
	for i in 7:
		_fracture(i*TAU/7.,_r(.19,.5),.017,Color("ad74d2ba"))

func _axe():
	for side in [-1,1]:
		_line(Vector2.ZERO,Vector2(.92*side,.03),.137,Color("a17c55d3"))
		_line(Vector2.ZERO,Vector2(.96*side,0),.119,Color("261b16f8"))
		_line(Vector2.ZERO,Vector2(.84*side,-.01),.06,Color("120e16eb"))
		for i in 13:
			_chip(Vector2(_r(-.75,.75),side*_r(.12,.29)),_r(.026,.092),STONE)

func _debris(bone):
	for i in 41:
		var p=Vector2.from_angle(i*2.4)*_r(.04,.85)
		_chip(p,_r(.016,.07),CHAR)
	if bone:
		_line(Vector2(-.51,.1),Vector2(-.05,.04),.058,Color("a69b7fda"),.6)
		_line(Vector2(.1,-.11),Vector2(.68,-.3),.096,Color("8799a7db"))
		_line(Vector2(.14,-.17),Vector2(.66,-.31),.029,Color("ded5bddd"))
