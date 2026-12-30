extends "scenery48.gd"
# One local stream per vent. Append to the terrain batches without advancing
# the map's RNG, the district art stream or any neighbouring volcano.
const SIDES=21
const RADII=[7.3,9.1,11.6,13.4,16.3,19.4,22.4]
const PROFILE=[1.,.86,.64,.48,.27,.10,-.04]
const BASALT=[Color("413038"),Color("503942"),Color("392d36"),Color("67413f"),Color("533333")]

func emit_crater(terrain,cell:int,p:Vector2,art_seed:int):
	b=terrain.b
	effects=terrain.effects
	R.seed=art_seed*100003+cell*9437+2077
	var mouth=p+dir(TAU*r())*2.6
	var facing=1.08+r()*1.04
	var height=17.6+2.3*r()
	var streams={0:6, (3 if facing<1.5 else SIDES-4):4, 9+int(r()*4.):3}
	var rim=[]
	var slopes=[]
	var bend=(r()-.5)*1.5
	for i in SIDES:
		var angle=facing+(i-.5+r()*.32)*TAU/SIDES
		var ray=dir(angle)
		var split=streams.has(i) or streams.has((i+SIDES-1)%SIDES)
		var reach=.91+.17*r()
		var crest=height+(.06 if split else 1.2+4.3*r())
		var ridge=0. if split else r()*3.8-.7
		var side=[]
		var radius=(4.5+.78*cos(angle*2.+facing))*reach+.88*r()
		rim.append(to3(mouth+ray*radius,height-.35))
		for j in RADII.size():
			var t=j/float(RADII.size()-1)
			var away=dir(angle+bend*t*.3+(r()-.5)*.14)
			var xy=mouth.lerp(p,t)+away*(RADII[j]*reach+.77*r())
			var rise=crest*PROFILE[j]+sin(t*PI)*(ridge+1.6*r()-.8)
			side.append(to3(xy,rise))
		slopes.append(side)
	var hot=to3(mouth+dir(facing)*1.2,height)
	for i in SIDES:
		var k=(i+1)%SIDES
		var left=slopes[i]
		var right=slopes[k]
		var lava=streams.has(i)
		var rock=pick(BASALT)
		b.gradient(hot,rim[i],rim[k],Color("fff58a"),Color("ff851d"),Color("ffb328"))
		b.quad(rim[i],left[0],right[0],rim[k],Color("ff701b") if lava else Color("9e3926"))
		for j in RADII.size()-1:
			var shade=rock.lerp(pick(BASALT),.41)
			# The channel is a strip of the mountain surface itself. Adjacent
			# bands share cross sections, so no caps float above the slope.
			if lava and j<streams[i]:
				_channel(left,right,j,streams[i],shade,false)
			elif i==1 and j>=2 and j<5:
				_channel(left,right,j,5,shade,true)
			else:
				b.triangle(left[j+1],right[j+1],right[j],shade)
				b.triangle(left[j+1],right[j],left[j],shade.lightened(.026+r()*.082))
		if i%3==0: fx(Vector2(rim[i].x,rim[i].z),height+.9,1.1,1.65,Color("ffb64e"),1.16,"ember",.55)
		# Rounded fans of weathered scree follow the buttresses to ground.
		if lava or r()<.27: continue
		var foot=Vector2(left[-1].x,left[-1].z)
		var radial=(foot-p).normalized()
		for n in 4:
			var point=foot-radial*(2.6-.87*n)+radial.orthogonal()*(r()-.5)*5.
			var width=(4.3-n)*(.46+.6*r())
			b.cone(point,-.53,width,width*(.12+.46*r()),.72+width*(.73+.74*r()),pick(BASALT),5,r()*TAU)
	fx(mouth,height+.5,18.,14.,Color("ff7830"),.29)
	fx(mouth+dir(facing)*1.2,height+.7,3.6,2.,Color("ffe075"),.63)
	fx(mouth,height+.7,6.,5.,Color("ff6d1c"),.65,"fire")
	fx(mouth,height+5.,15.,20.,Color("766267"),.46,"smoke",.25)

func _section(left,right,j:int,end:int,fork:bool):
	var mid=[.48,.39,.94,.49,.27,.61,.32][j]
	var width=[.47,.39,.18,.23,.16,.09,0.][j]
	if fork:
		mid=[0.,0.,0.,.46,.38,.81][j]
		width=[0.,0.,.12,.13,.08,0.][j]
	elif end<6:
		mid=.51+.24*sin(3.8*j)
		width*=.72
	if j==end: width=0.
	var row=[left[j]]
	for ratio in [-1.,-.52,0.,.52,1.]:
		row.append(left[j].lerp(right[j],clampf(mid+ratio*width,0.,1.)))
	row.append(right[j])
	return row

func _channel(left,right,j:int,end:int,stone:Color,fork:bool):
	var upper=_section(left,right,j,end,fork)
	var lower=_section(left,right,j+1,end,fork)
	var core=Color("ffdf46").lerp(Color("f6550e"),float(j)/end)
	var palette=[stone,Color("b53118"),Color("ff6512"),core,Color("ff8218"),Color("af2919"),stone]
	for i in 6:
		if i==0 or i==5:
			b.quad(lower[i],lower[i+1],upper[i+1],upper[i],stone)
		else:
			b.gradient(lower[i],lower[i+1],upper[i+1],palette[i],palette[i+1],palette[i+1])
			b.gradient(lower[i],upper[i+1],upper[i],palette[i],palette[i+1],palette[i])

# N07 uses the existing landmark base, bounds, paint clock and site ID.
# This mesh is in Habitat pivot units, not the world units of the peaks.
func make_spring(surface:Material,seed_value:int)->ArrayMesh:
	R.seed=seed_value
	var inner=[]
	var rim=[]
	var bank=[]
	var center=Vector2(-.06,-.02)
	var fire=to3(center+Vector2(.12,-.1),.23)
	var edge_heat=[]
	var stone=Color("462e39").srgb_to_linear()
	var crust=Color("8e4832").srgb_to_linear()
	for i in 22:
		var a=TAU*i/22.
		var axis=dir(a)
		var radius=.44+.075*r()+.05*cos(3.*a)
		edge_heat.append(Color("fc4110").lerp(Color("ff9617"),.44+.4*sin(3.*a-.83)).srgb_to_linear())
		inner.append(to3(center+axis*radius,.225))
		rim.append(to3(center+axis*(radius+.14),.25+.1*r()-.07*sin(a)))
		bank.append(to3(axis*(.89+.09*r()),.015))
	for i in 22:
		var k=(i+1)%22
		b.gradient(fire,inner[i],inner[k],Color("ffdc5e").srgb_to_linear(),edge_heat[i],edge_heat[k])
		b.gradient(inner[i],rim[i],rim[k],edge_heat[i],crust,stone)
		b.gradient(inner[i],rim[k],inner[k],edge_heat[i],stone,edge_heat[k])
		b.quad(bank[i],bank[k],rim[k],rim[i],pick(BASALT).srgb_to_linear())
		if i%3==1:
			b.cone(dir(TAU*i/22.)*.91,.01,.11+.08*r(),.025,.14+.12*r(),stone,5,r())
	# Basalt rafts give the molten surface an irregular waterline.
	for i in [1,4,9,13,15,20]:
		var offset=dir(i*TAU/22.)
		b.cone(center+offset*(.26+r()*.15),.19,.06+.064*r(),.053,.075+r()*.036,stone,5,r())
	# Leave the front open. Three carved markers have different heights
	# and narrow, inlaid gold chevrons facing the viewing side.
	for i in 3:
		var at=dir([3.47,4.87,5.96][i])*.78
		var h=.91 if i==1 else .64
		var low=PackedVector3Array()
		var top=PackedVector3Array()
		for j in 5:
			var u=dir(TAU*j/5.+.93)
			low.append(to3(at+u*.195,.03))
			top.append(to3(at+u*.118,h+.04*u.x))
		b.join_rings(low,top,stone)
		var gold=Color("ffc15f").srgb_to_linear()
		for j in 5:
			b.triangle(top[j],top[(j+1)%5],to3(at,h+.09),gold)
		for sign_x in [-1.,1.]:
			var tip=to3(at+Vector2(0.,.145),h-.25)
			var wing=tip+Vector3(.103*sign_x,.121,-.01)
			b.quad(tip,wing,wing+Vector3.UP*.054,tip+Vector3.UP*.054,gold)
	return b.commit(surface)
