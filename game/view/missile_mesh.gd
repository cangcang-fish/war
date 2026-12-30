extends RefCounted

# Static, two-sided facets. The leading point is the local origin. The
# shaft extends down -X so it cannot cross the target before arrival.
var faces=SurfaceTool.new()
var edge:Color
var core:Color
var shade:Color
var rim:Color

func _face(a:Vector3,b:Vector3,c:Vector3,color:Color):
	faces.set_color(color)
	faces.add_vertex(a)
	faces.add_vertex(b)
	faces.add_vertex(c)

# Creased, asymmetric vanes keep a dark underside even over pale ground.
func _vane(a:Vector3,b:Vector3,c:Vector3,bright:Color,base:Color):
	var peak=(a+b+c)/3.+Vector3.UP*.012
	_face(a,b,peak,bright)
	_face(b,c,peak,base)
	_face(c,a,peak,bright.lerp(base,.42))
	_face(a,c,b,base.darkened(.24))

func _spike(a:Vector3,b:Vector3,width:float,bright:Color,base:Color,bulge=.39):
	var axis=a.direction_to(b)
	var side=axis.cross(Vector3.UP)
	if side.length_squared()<.001: side=axis.cross(Vector3.BACK)
	side=side.normalized()*width
	var up=side.cross(axis)*.83
	var p=a.lerp(b,bulge)
	var ring=[p+up,p+side,p-up,p-side]
	var colors=[bright,base,base.lerp(bright,.24),bright.lerp(base,.48)]
	for i in 4:
		var j=(i+1)%4
		_face(a,ring[i],ring[j],colors[i])
		_face(b,ring[j],ring[i],colors[i].darkened(.29))

func _feather():
	# Split primary feather, dark blue rachis, alternating broken barbs.
	_spike(Vector3.ZERO,Vector3(-.37,0,0),.026,rim,shade)
	for sign_z in [-1.,1.]:
		for i in 3:
			var x=-.018-.062*i
			var y=.012*sign_z
			var z=sign_z*(.078-.011*i)
			var point=Vector3(x-.191-.013*sign_z,y,z)
			var root=Vector3(x-.131,0.,sign_z*.006)
			_vane(Vector3(x,0.,0.),point,root,edge if i==0 else core,shade)
			_spike(Vector3(x,0.,0.),point,.009,rim if i==0 else edge,core)
	_spike(Vector3(-.026,.014,0),Vector3(-.294,.024,0),.012,rim,core)

func _blade():
	var c=Vector3(-.115,0,0)
	for k in 3:
		var r=Vector3.RIGHT.rotated(Vector3.UP,k*TAU/3.)
		var t=r.rotated(Vector3.UP,.92)
		_vane(c,c+r*.116,c+t*.073,edge,shade)
		_spike(c+r*.116,c+t*.073,.013,rim,core)
	_spike(c+Vector3.UP*.028,c-Vector3.UP*.028,.036,rim,shade)

func _spark():
	for k in 3:
		var n=Vector3.BACK.rotated(Vector3.RIGHT,k*TAU/3.)
		var last=Vector3.ZERO
		for i in 4:
			var p=Vector3(-.073*(i+1),0,0)+n*[.028,.012,.054,.037][i]
			_spike(last,p,.018-.0019*i,rim if k==0 else edge,core)
			last=p
	_spike(Vector3.ZERO,Vector3(-.163,0,0),.031,edge,shade)

func _shape(kind:String):
	var tip=Vector3.ZERO
	match kind:
		"quill": _feather()
		"shard":
			_spike(tip,Vector3(-.28,0,0),.059,rim,shade)
			for i in 3:
				var arm=Vector3.BACK.rotated(Vector3.RIGHT,i*2.094)
				_spike(Vector3(-.056,0,0),Vector3(-.21-.032*i,0,0)+arm*.071,.024,edge,core)
		"spark": _spark()
		"disc": _blade()
		"hatchet":
			_spike(Vector3(-.06,0,0),Vector3(-.261,0,0),.019,Color("efc477"),Color("67291c"))
			for s in [-1.,1.]:
				_vane(Vector3(-.07,0,0),Vector3(-.015,0,.097*s),Vector3(-.141,0,.085*s),rim,core)
		"shell","rock":
			_spike(tip,Vector3(-.158,0,0),.067,Color("8e6452"),Color("301d26"),.52)
			if kind=="shell":
				_spike(Vector3(-.048,0,0),Vector3(-.318,0,0),.064,Color("ffbe28"),Color("e93b08"))
			for i in 5:
				var n=Vector3.BACK.rotated(Vector3.RIGHT,i*TAU/5.)
				var p=Vector3(-.079,0,0)+n*.057
				if kind=="rock":
					_spike(p+Vector3.RIGHT*.054,p-Vector3.RIGHT*.067,.024,edge,shade)
				else:
					_spike(p+Vector3.RIGHT*.054,p-Vector3.RIGHT*(.105+.067*(i%2)),.019,Color("ffdf6c"),core)
		"jet","wisp","pollen","star":
			_spike(tip,Vector3(-.195,0,0),.043,rim,shade)
			for i in (5 if kind=="star" else 3):
				var n=Vector3.BACK.rotated(Vector3.RIGHT,i*TAU/(5. if kind=="star" else 3.))
				var fin=n*(.103 if kind=="star" else .056)
				var p=Vector3(-.097,0,0)+fin
				var end=Vector3(-.156 if kind=="star" else -.307+.032*i,0,0)+n*.021
				_spike(Vector3(-.025,0,0),p,.018,edge,core)
				_spike(p,end,.015,core,shade)
		_:
			var shaft=.47 if kind=="javelin" else .239
			_spike(tip,Vector3(-shaft,0,0),.016,rim,shade,.24)
			for s in [-1.,1.]:
				_vane(tip,Vector3(-.113,0,s*.038),Vector3(-.08,0,0),edge,shade)
				_vane(Vector3(.089-shaft,0,0),Vector3(-shaft,0,s*.031),Vector3(.019-shaft,0,0),core,shade)

func make(kind:String,tint:Color)->ArrayMesh:
	faces.begin(Mesh.PRIMITIVE_TRIANGLES)
	edge=tint
	core=Color.from_hsv(fposmod(tint.h+.045,1.),.91,.85)
	shade=core.darkened(.67)
	rim=tint.lerp(Color("ffffec"),.56)
	match kind:
		"quill":
			core=Color("197edb")
			shade=Color("102d67")
			edge=Color("5cdaff")
		"spark": core=Color("704be8")
		"shard": shade=Color("115eab")
		"shell": core=Color("e53912")
		"rock": edge=Color("deb080")
	_shape(kind)
	return faces.commit()
