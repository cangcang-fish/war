extends Node3D
# The wall is authored in battlefield units. Front faces look down +Z.
# Nothing here owns a combatant, a pickable surface or a deployment cell.
const Batch=preload("landscape_mesh.gd")
const Finish=preload("gatehouse.gdshader")
# wall, stone trim, inlay, banner, fire
const HOUSES={
	"H":["555968","9597a0","e6ab50","19478a","ff7621"],
	"O":["59352d","99624b","e59046","a32212","ff4517"],
	"E":["435f60","a5b9a0","f3cf83","0f664d","73f6ce"],
	"U":["373446","666480","a4a1ce","46215f","64cfff"]
}
const IRON=Color("292431")
const OAK=Color("512914")
const R=1.09
const SPRING=.94
var mesh=MeshInstance3D.new()
var coat=ShaderMaterial.new()
var lamps=[]
var leaves=[MeshInstance3D.new(),MeshInstance3D.new()]
var grille=MeshInstance3D.new()
var passage=OmniLight3D.new()
var at_rest=false
var batch
var race:String
var level:int
var wall:Color
var stone:Color
var trim:Color
var cloth:Color
var fire:Color
const CENTER=0.
var rng=RandomNumberGenerator.new()

func _init():
	add_child(mesh)
	for part in leaves+[grille]:
		add_child(part)
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(passage)
	passage.position=Vector3(0.,.71,-.49)
	passage.omni_range=1.56
	passage.omni_attenuation=1.56
	passage.light_energy=0.
	# A whole city casting one directional shadow would dim the entire board.
	# The contact shading is applied at the foot of the wall in field_soil.
	mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	coat.shader=Finish
	for i in 2:
		var lamp=OmniLight3D.new()
		lamp.omni_range=1.38
		lamp.omni_attenuation=1.42
		add_child(lamp)
		lamps.append(lamp)
	hide()

func dress(site,width:float,cloud:Texture2D):
	race=site.keep
	level=site.level
	var swatch=HOUSES[race]
	wall=Color(swatch[0])
	stone=Color(swatch[1])
	trim=Color(swatch[2])
	cloth=Color(swatch[3])
	fire=Color(swatch[4])
	coat.set_shader_parameter("noise_map",cloud)
	coat.set_shader_parameter("ember",fire)
	passage.light_color=fire.lerp(Color("ffdda0"),.33)
	at_rest=false
	sally(-1.)
	rng.seed=8541+level*3+race.unicode_at(0)
	var side=site.defender*2.-1.
	# Local +Z faces the advancing army, local X spans the six deployment rows.
	# Rotate the complete structure (including flames and gun socket) about
	# the middle of the defender's rear edge. The playable grid stays clear.
	position=Vector3(site.defender*width+side*.157,0.,3.)
	rotation.y=-side*PI*.5
	scale=Vector3(.91,1.10,.73)
	batch=Batch.new()
	_curtain()
	_portal()
	for sign_x in [-1.,1.]:
		_bastion(sign_x)
		_brazier(CENTER+sign_x*1.44,-.19,0 if sign_x<0. else 1)
	var mount=_battery(-side) if site.spell=="" else _lookout(-side)
	mesh.mesh=batch.commit(coat)
	batch=null
	present(0.)
	show()
	return transform*mount

func present(t:float):
	coat.set_shader_parameter("clock",t)
	for i in 2:
		lamps[i].light_energy=1.29+.18*sin(t*8.1+i*4.)+.11*cos(t*21.7+i)

# The wall faces +Z in its own space on either side of the arena. Lift the
# ironwork first, let the two doors swing clear, then drop the locking seal.
func sally(age:float):
	var idle=age<0. or age>=1.83
	if idle and at_rest: return
	at_rest=idle
	var lift=smoothstep(.0,.42,age)*(1.-smoothstep(1.47,1.78,age))
	var recoil=.042*sin(PI*smoothstep(.42,.57,age))-.017*sin(PI*smoothstep(1.76,1.83,age))
	grille.position.y=maxf(0.,lift*2.02+recoil)
	var glow=smoothstep(.03,.45,age)*(1.-smoothstep(1.14,1.61,age))
	passage.light_energy=glow*(1.06+.09*sin(22.*age))
	passage.visible=glow>0.
	for i in 2:
		var side=2.*i-1.
		var t=age-.046*i
		var hinge=Vector3(side*R,.0,-.838)
		var swing=smoothstep(.067,.46,t)*(1.-smoothstep(1.01,1.52,t))
		var angle=1.36*swing+.037*sin(PI*smoothstep(.46,.61,t))
		var turn=Basis(Vector3.UP,side*angle)
		leaves[i].transform=Transform3D(turn,hinge-turn*hinge)

# Colour alpha is a surface tag, never opacity.
func _block(x,y,z,w,h,d,c:Color,tag=.0):
	batch.box(Vector2(x,z-d*.5),y,w,d,h,Color(c,tag))

func _beam(a:Vector2,b:Vector2,z:float,w:float,c:Color,tag=.4):
	var n=a.direction_to(b).orthogonal()*w*.5
	_panel([a-n,a+n,b+n,b-n],z,.033,c,tag)

func _panel(loop:Array,z:float,depth:float,c:Color,tag=.4):
	var face=PackedVector3Array()
	var back=PackedVector3Array()
	for p in loop:
		face.append(Vector3(p.x,p.y,z))
		back.append(Vector3(p.x,p.y,z-depth))
	var col=Color(c,tag)
	batch.cap(face,col)
	batch.join_rings(back,face,col.darkened(.24))

func _diamond(x,y,z,w,h,c:Color,tag=.4):
	_panel([Vector2(x-w,y),Vector2(x,y+h),Vector2(x+w,y),Vector2(x,y-h)],z,.056,c,tag)

func _curtain():
	# The connecting ramparts recede behind the two gatehouse drums.
	var cap=1.04+.09*level
	# Overlapping silhouettes continue through the top of the frame.
	var distant=wall.lerp(Color("21283b"),.37)
	_block(0.,-.25,-3.64,38.,6.8,1.,distant.darkened(.5))
	for k in 23:
		var col=(k-11)*1.86
		var tower=2.45+rng.randf_range(-.23,.55)
		var tone=distant.darkened(rng.randf_range(.08,.39))
		_block(col,-.14,-2.81,1.86,tower,.84,tone)
		_block(col,tower-.41,-2.67,1.923,.097,.97,distant)
		_block(col,tower-.258,-2.69,1.923,.18,.93,tone)
		for i in 5:
			_block(col+.372*(i-2),tower-.09,-2.698,.204,.241,.78,tone)
		for i in [-1.,1.]:
			_block(col+i*.21,tower-1.19,-2.78,.105,.492,.076,IRON,.4)
			_block(col+i*.21,tower-1.142,-2.775,.038,.332,.029,fire.darkened(.41),.4)

	# Leave a vaulted passage behind the doors instead of a solid wall.
	for side in [-1.,1.]:
		_block(side*9.33,-.13,-1.12,16.34,cap+.13,.8,wall.darkened(.18))
		for i in 10:
			var x=CENTER+side*(3.99+2.35*i)
			_block(x,.0,-1.03,2.35,.18,.22,stone.darkened(.43))
			_block(x,cap-.18,-1.035,2.35,.087,.19,stone.darkened(.19),.4)
			for j in 5:
				var dx=x+.47*(j-2)
				_block(dx,cap-.018,-1.095,.269,.259,.55,wall)
				_block(dx,cap+.236,-1.078,.30,.044,.59,stone.darkened(.26),.4)
				if race in ["O","U"]:
					batch.cone(Vector2(dx,-1.24),cap+.27,.097,0.,.31,Color(IRON,.4),5)
			if i%2==1:
				_block(x,.81,-1.044,.36,.608,.09,cloth.darkened(.19),.6)
				_panel([Vector2(x-.18,.81),Vector2(x,.627),Vector2(x+.18,.81)],-1.044,.08,cloth.darkened(.19),.6)
				_diamond(x,1.028,-1.009,.081,.193,trim.darkened(.23))
			# Deep piers, recessed arrow loops, metal lintels.
			for dx in [-.44,.44]:
				_block(x+dx,.52,-1.09,.107,.48,.084,stone.darkened(.39))
				_block(x+dx,.556,-1.077,.057,.37,.04,IRON.darkened(.65),.4)
				_block(x+dx,.87,-1.061,.148,.049,.068,trim.darkened(.27),.4)
			var p=Vector2(x,-1.10)
			batch.cone(p,-.04,.48,.337,.52,Color(wall,.0),8,PI/8.)
			batch.cone(p,.47,.35,.35,cap+.16,Color(wall,.0),8,PI/8.)
			for k in 14:
				var toe=Vector2(x+rng.randf_range(-1.16,1.16),rng.randf_range(-.913,-.24))
				if absf(toe.x-CENTER)<3.51: continue
				var r=rng.randf_range(.028,.119)
				batch.cone(toe,-.073,r*1.43,r*.88,r+.068,Color(wall.darkened(.36),.0),6,k)
				if k%2:
					var c=Color(stone.lerp(Color("51512e"),.62).darkened(.25),.2)
					var pos=Vector3(toe.x,0.,toe.y)
					for j in 7:
						var a=j*2.4
						batch.triangle(pos,pos+Vector3(.031,.0,.028),pos+Vector3(.165*cos(a),.145+.067*sin(8.1*a),.093*sin(a)),c)

			for y in [.43,cap+.125,cap+.51]:
				batch.cone(p,y,.401,.401,.092,Color(stone.darkened(.21),.4),8,PI/8.)
			for k in 6:
				var q=p+Vector2.from_angle(k*TAU/6.)*.29
				batch.box(q,cap+.595,.166,.155,.231,Color(wall,0.),k*TAU/6.)

func _height(u:float):
	var x=absf(u)
	match race:
		"O": return 1.-.29*x-.71*maxf(0.,(x-.67)/.33)
		"E": return pow(1.-x,.68)
		"U": return (1.-x)*(.96+.42*x)
	return sqrt(maxf(0.,1.-x*x))

func _arch(u:float,r:float):
	return Vector2(CENTER+u*r,SPRING+_height(u)*(r-.217+.024*level))

func _portal():
	var masonry=batch
	var bars=Batch.new()
	# Three receding stone ribs. Keep the surface below the contact quads
	# and set the innermost course back into the tower's shadow.
	_block(CENTER,-.12,-2.36,3.6,5.8,.48,Color("07070d"))
	_block(CENTER,2.06,-.535,3.6,3.62,1.85,wall)
	_block(CENTER,-.1,-.008,2.55,.1,2.38,stone.darkened(.68))
	for i in 8:
		var z=-.013-i*.29
		_block(CENTER,-.049,z,2.44,.05,.275,stone.darkened(.47+.057*i))
	for i in 3:
		var z=-1.15-.47*i
		var radius=1.03-.13*i
		var color=stone.darkened(.43+.145*i)
		for sign_x in [-1.,1.]:
			var post=sign_x*(radius+.082)
			_block(post,.0,z,.164,SPRING,.15,color)
			for h in [.03,.73,.89]:
				_block(post,h,z+.017,.212,.056,.182,color.darkened(.29),.4)
			_block(sign_x*radius,.49,z+.012,.045,.15,.046,fire,.8)
		for k in 16:
			var a=k/8.-1.
			var b=(k+.97)/8.-1.
			_panel([_arch(a,radius),_arch(a,radius+.17),_arch(b,radius+.17),_arch(b,radius)],z,.15,color.darkened(.07*(k%2)),0.)
	for i in 22:
		var a=_arch(i/11.-1.,R)
		var b=_arch((i+1)/11.-1.,R)
		_panel([a,b,Vector2(b.x,2.15),Vector2(a.x,2.15)],-.644,1.7,wall,0.)
	for i in 2:
		var sign_x=2.*i-1.
		var x=CENTER+sign_x*.538
		_block(sign_x*1.446,-.08,-.69,.72,2.24,1.66,wall.darkened(.19))
		# Each leaf is one rigid mesh. Straps and rivets follow its hinge.
		batch=Batch.new()
		for j in 11:
			var a=_arch((i*11+j)/11.-1.,R)
			var b=_arch((i*11+j+1)/11.-1.,R)
			var color=OAK.darkened(rng.randf_range(.0,.42))
			_panel([Vector2(a.x+.004,.032),a,b,Vector2(b.x-.004,.032)],-.83,.08,color,.2)
			_block(a.x,.044,-.805,.011,a.y-.062,.045,IRON,.4)
			_block(a.x,.05,-.899,.013,a.y-.066,.027,IRON,.4)
		_block(x,.034,-.853,1.071,.902,.044,OAK.darkened(.5),.2)
		for y in [.16,.52,.95,1.31]:
			var span=.96 if y<1. else .77
			_block(x,y,-.765,span,.078,.065,IRON,.4)
			_block(x,y,-.899,span,.078,.067,IRON,.4)
			for j in 3: _block(x+span*(j-1)*.38,y+.022,-.961,.029,.029,.018,trim,.4)
			_block(x,y+.063,-.751,span,.013,.043,trim.darkened(.31),.4)
			for k in 5: _diamond(x+span*(k-2)*.2,y+.033,-.735,.018,.017,trim)
		_block(CENTER+sign_x*.055,.069,-.738,.084,1.61,.071,IRON,.4)
		_block(CENTER+sign_x*.087,.069,-.711,.014,1.61,.03,trim,.4)
		_beam(Vector2(CENTER+sign_x*.069,.23),Vector2(CENTER+sign_x*.94,.975),-.736,.061,IRON)
		_beam(Vector2(CENTER+sign_x*.069,.23),Vector2(CENTER+sign_x*.94,.975),-.958,.061,IRON)
		leaves[i].mesh=batch.commit(coat)
		batch=masonry
		_block(CENTER+sign_x*1.305,0.,-.55,.45,SPRING,.487,stone)
		for k in 5:
			_block(CENTER+sign_x*1.32,.188*k,-.481,.39,.171,.22,stone.darkened(.045*(k%2)))
		for y in [.07,SPRING-.094]: _block(CENTER+sign_x*1.31,y,-.431,.568,.116,.27,trim.darkened(.23),.4)
		batch=bars
		for k in 8:
			var u=sign_x*(k+.5)/8.
			var top=_arch(u,R)
			var reach=top.y-.176 if k in [0,3,6] else .225+.062*(k%2)
			_block(top.x,top.y-reach,-.674,.041,reach,.052,IRON,.4)
			_panel([Vector2(top.x-.055,top.y-reach),Vector2(top.x+.055,top.y-reach),Vector2(top.x,top.y-reach-.123)],-.663,.038,trim.darkened(.36))
		batch=masonry
	# Voussoirs fan out from the spring line.
	var bands=[[1.018,1.10,-.608,IRON],[1.10,1.165,-.523,trim],[1.165,1.465,-.466,stone],[1.465,1.54,-.452,trim.darkened(.23)]]
	for layer in bands.size():
		var band=bands[layer]
		for i in 24:
			var a=-cos(PI*i/24.)
			var b=-cos(PI*(i+1)/24.)
			var gap=.027 if layer==2 else .0
			var l=lerpf(a,b,gap)
			var r=lerpf(b,a,gap)
			var col=band[3].darkened(rng.randf_range(.0,.19)) if layer==2 else band[3]
			_panel([_arch(l,band[0]),_arch(l,band[1]),_arch(r,band[1]),_arch(r,band[0])],band[2],.56,col,.0 if layer==2 else .4)
	batch=bars
	_block(0.,.773,-.626,1.96,.07,.048,IRON,.4)
	_diamond(CENTER,.81,-.616,.265,.313,IRON)
	_diamond(CENTER,.81,-.597,.197,.256,trim)
	_diamond(CENTER,.81,-.579,.133,.18,cloth)
	_diamond(CENTER,.81,-.558,.047,.084,fire,.8)
	grille.mesh=batch.commit(coat)
	batch=masonry
	var crown=_arch(0.,R).y+.093
	_diamond(CENTER,crown,-.38,.266,.321,IRON)
	_diamond(CENTER,crown,-.36,.18,.26,trim)
	_diamond(CENTER,crown,-.34,.092,.165,fire,.8)

func _bastion(sign_x:float):
	var x=CENTER+sign_x*2.09
	var n=12 if race in ["H","E"] else 8
	var p=Vector2(x,-.91)
	var face=PI/n
	batch.cone(p,-.105,.908,.767,.62,Color(wall,0.),n,face)
	batch.cone(p,.502,.765,.732,4.52,Color(wall,0.),n,face)
	for y in [.035,.34,.532,1.737,2.29,3.82]:
		var radius=.814+(.105 if y<.5 else 0.)
		batch.cone(p,y,radius,radius-.012,.097,Color(stone.darkened(.2),.4),n,face)
		batch.cone(p,y+.094,radius-.009,radius-.064,.048,Color(trim.darkened(.19),.4),n,face)
	for i in [-1.,1.]:
		var offset=x+i*.413
		_block(offset,.06,-.235,.176,3.44,.24,stone.darkened(.18))
		_block(offset,.14,-.222,.055,3.4,.08,trim.darkened(.25),.4)
		if race=="O":
			# Inward-curving tusks braced into the stonework.
			var base=Vector2(offset,.54)
			var mid=Vector2(offset+i*.126,1.)
			_panel([base+Vector2(-.108,0),base+Vector2(.108,0),mid+Vector2(.074,0),mid-Vector2(.074,0)],-.094,.138,Color("caa47e"))
			_panel([mid-Vector2(.074,0),mid+Vector2(.074,0),Vector2(offset+i*.048,1.41)],-.094,.121,Color("ecdcb4"))
		elif race=="U":
			_diamond(offset,1.14,-.125,.105,.558,IRON)
			_diamond(offset,1.14,-.106,.041,.27,fire,.8)
		elif race=="E":
			for j in 3:
				var root=Vector2(offset,.56+j*.406)
				_beam(root,root+Vector2(i*.182,.28),-.16,.035,trim)
				_diamond(offset+i*.182,root.y+.275,-.145,.059,.154,cloth.lightened(.18))
		else:
			for j in 4:
				_diamond(offset,.69+j*.317,-.17,.059,.079,trim)
	_banner(x)
	for i in level:
		_diamond(x+(i-(level-1)*.5)*.094,.374,-.025,.029,.043,trim)

func _banner(x:float):
	# Folded cloth with a stitched hem and a different embossed house device.
	var length=1.43+.04*level
	var base=2.18-length
	for j in 16:
		var l=j*.0375-.30
		var r=l+.0375
		var a=base+.63*absf(l)
		var b=base+.63*absf(r)
		var depth=-.092+.026*cos(l*43.)
		var col=cloth.lightened(.05*(1.+cos(l*43.)))
		_panel([Vector2(x+l,a),Vector2(x+l,2.21),Vector2(x+r,2.21),Vector2(x+r,b)],depth,.05,trim if j in [0,15] else col,.6)
		_beam(Vector2(x+l,a),Vector2(x+r,b),-.050,.019,trim)
	_block(x,2.15,-.045,.798,.063,.083,trim,.4)
	var y=1.223
	match race:
		"H":
			for i in [-1.,0.,1.]:
				_panel([Vector2(x+i*.134-.059,y-.075),Vector2(x+i*.185,y+.16+.072*(1.-absf(i))),Vector2(x+i*.134+.059,y-.075)],-.035,.04,trim)
			_block(x,y-.137,-.022,.393,.047,.05,trim,.4)
		"O":
			for dir in [-1.,1.]:
				_beam(Vector2(x-dir*.159,y-.192),Vector2(x+dir*.152,y+.163),-.034,.053,trim)
				_diamond(x+dir*.133,y+.116,-.026,.091,.104,trim)
		"E":
			_diamond(x,y,-.04,.129,.296,trim)
			_diamond(x,y,-.018,.091,.203,cloth)
			for dir in [-1.,1.]:
				_beam(Vector2(x,y-.195),Vector2(x+dir*.212,y+.107),-.023,.031,trim)
		"U":
			_diamond(x,y,-.032,.216,.131,trim)
			_diamond(x,y,-.012,.125,.093,cloth)
			_diamond(x,y,.009,.045,.243,fire,.8)

func _brazier(x:float,z:float,index:int):
	var p=Vector2(x,z)
	batch.cone(p,.02,.197,.12,.502,Color(stone,0.),8)
	batch.cone(p,.52,.12,.215,.14,Color(IRON,.4),8)
	batch.cone(p,.64,.228,.229,.044,Color(trim,.4),8)
	batch.cone(p,.685,.185,.13,.061,Color(fire,.8),8)
	for i in 7:
		var tip=p+Vector2.from_angle(i*2.4)*.077
		batch.cone(tip,.718,.071,0.,.157+.12*sin(i*4.7),Color(fire,1.),6)
	lamps[index].position=Vector3(x,.858,z+.16)
	lamps[index].light_color=fire

func _lookout(side:float):
	# The caster stands on an open machicolation. Leave the front free
	# so the full staff stroke stays visible from the overview camera.
	var x=CENTER+side*2.94
	_block(x,-.093,-.186,1.26,1.105,1.186,wall)
	for dx in [-.397,.397]:
		_block(x+dx,.12,.023,.177,.81,.451,stone)
		_diamond(x+dx,.65,.052,.057,.167,trim)
	for y in [.21,.856,1.006]:
		_block(x,y,.25,1.244,.116,.965,stone.darkened(.27))
		_block(x,y+.09,.264,1.266,.033,.99,trim,.4)
	_block(x,1.124,.283,1.266,.056,1.16,IRON,.4)
	_block(x,1.18,-.55,1.25,.286,.273,stone)
	for dx in [-.507,.507]:
		_block(x+dx,1.163,.19,.18,.183,.77,wall)
		_block(x+dx,1.344,.22,.211,.042,.81,trim,.4)
	return Vector3(x,1.189,.155)

func _battery(side:float):
	# A recessed opening beside the outer pier and a projecting gun shelf.
	var x=CENTER+side*2.97
	_block(x,-.06,-.215,1.077,1.862,.956,wall)
	_block(x,.404,-.18,.815,.728,.135,IRON.darkened(.7),.4)
	for j in 10:
		_block(x+.076*(j-4.5),.469,-.168,.038,.625,.035,IRON.darkened(.34),.4)
	for dx in [-.34,.34]:
		_block(x+dx,.454,-.132,.043,.67,.05,trim.darkened(.52),.4)
		_diamond(x+dx,.915,-.103,.043,.074,trim)
	_beam(Vector2(x-.393,.932),Vector2(x-.193,1.109),-.106,.112,IRON)
	_beam(Vector2(x+.393,.932),Vector2(x+.193,1.109),-.106,.112,IRON)
	for dx in [-.442,.442]:
		_block(x+dx,.352,-.134,.112,.85,.21,stone)
	for y in [.102,.42,1.14,1.635]:
		_block(x,y,-.076,1.138,.103,.32,stone)
		_block(x,y+.086,-.068,1.15,.028,.35,trim,.4)
	_block(x,.436,.104,.904,.137,.516,wall)
	for dx in [-.132,.132]: _block(x+dx,.566,.025,.084,.205,.286,trim.darkened(.46),.4)
	return Vector3(x,.769,-.026)
