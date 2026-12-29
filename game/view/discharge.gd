extends RefCounted

# Stable endpoints and large bends through the whole discharge. Only the
# finer structure changes on a return pulse. No global time or gameplay RNG.
static func _strand(p:Vector2,q:Vector2,seed:float,phase:float,steps:int,spread:float):
	var line=PackedVector2Array([p,q])
	for depth in steps:
		var out=PackedVector2Array([p])
		for i in line.size()-1:
			var a=line[i]
			var b=line[i+1]
			var key=seed*5.72+i*23.76+depth*7.11
			var u=.48+.141*sin(key*6.7)
			var flicker=phase*(.042 if depth<2 else .63)
			var h=sin(key+flicker)*.72+cos(key*5.92-flicker*1.41)*.45
			var offset=clampf(spread*h,-a.distance_to(b)*.48,a.distance_to(b)*.48)
			out.append(a.lerp(b,u)+a.direction_to(b).orthogonal()*offset)
			out.append(b)
		line=out
		spread*=.563
	return line

static func draw(layer,p:Vector2,q:Vector2,tint:Color,k:float,age:float,key:float,gain:float,rich:bool):
	var length=p.distance_to(q)
	if length<1.5 or gain<.025: return
	var axis=(q-p)/length
	var side=axis.orthogonal()
	var d=clampf(length/125.,.32,1.65)
	var pulse=exp(-age*21.)+.69*exp(-absf(age-.114)*43.)
	var phase=age*29.+smoothstep(.08,.126,age)*3.
	var width=clampf(k,.56,1.84)*(.67+.43*pulse)
	var steps=6 if length>148. and rich else (5 if length>67. else (4 if length>25. else 3))
	var line=_strand(p,q,key,phase,steps,minf(33.*k,length*.174))
	var hot=PackedColorArray()
	var cold=PackedColorArray()
	var color=tint.lerp(Color("629aff"),.31)
	var light=Color("e4faff")
	var count=line.size()-1
	for i in line.size():
		var u=float(i)/count
		var leader=exp(-absf(u-1.+fmod(age*8.8,1.))*7.)
		var power=.51+.17*sin(u*14.6+key+phase)+.27*leader+.35*pulse
		hot.append(Color(light,gain*clampf(power,.03,1.)))
		cold.append(Color(color,gain*(.39+.39*power)))
	if rich:
		layer.draw_polyline(line,Color(color,gain*.092),width*10.,true)
		var count_branches=clampi(int(length/27.),1,7)
		for j in count_branches:
			var seed=key*1.53+j*7.35
			var off=.5+.5*sin(seed*2.972)
			var index=clampi(roundi((j+.14+.64*off)*count/count_branches),1,count-1)
			var root=line[index]
			var extent=minf(length*.32,47.*k)*(.49+.64*off)
			var end=root+(side*signf(cos(seed*1.35))*.83+axis*(.57+.51*sin(seed)))*extent
			var branch=_strand(root,end,seed,phase*1.32,3,extent*.31)
			var glow=gain*(.48+.52*absf(sin(seed+phase*.62)))
			var tone=PackedColorArray()
			for n in branch.size():
				var f=n/float(branch.size()-1)
				tone.append(Color(light.lerp(color,f),glow*(1.-f*f)))
			layer.draw_polyline_colors(branch,tone,maxf(.79,width*1.12),true)
			if off>.54 and d>.52:
				layer.draw_polyline(branch,Color(color,.16*glow),width*2.3,true)
			if d>.76 and off>.36:
				var split=branch[3]
				var spur=split+axis*extent*.48-side*extent*.16
				layer.draw_polyline(_strand(split,spur,key+j,phase,2,extent*.09),Color(color,glow*.78),.94,true)
		if length>95. and pulse>.14:
			# A narrow return stroke weaves in and out of the existing channel.
			var back=PackedVector2Array()
			var opacity=PackedColorArray()
			for i in range(0,count+1,2):
				var u=i/float(count)
				var drift=sin(u*12.+key)*sin(u*PI)*width
				back.append(line[i]+side*(drift*4.6+sin(i*17.2+age*34.)*drift))
				opacity.append(Color(light,gain*pulse*absf(drift)*.53))
			layer.draw_polyline_colors(back,opacity,.94*width,true)
	layer.draw_polyline(line,Color(color,gain*.184),width*5.6,true)
	layer.draw_polyline_colors(line,cold,width*2.42,true)
	layer.draw_polyline_colors(line,hot,maxf(.81,width*1.08),true)
