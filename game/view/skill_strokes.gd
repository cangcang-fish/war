extends RefCounted

# One leading gesture per release. Auxiliary marks are drawn only from
# the ordered victim samples; no rendering function searches for neighbours.
const Style=preload("strike_style.gd")
const DARK=Color("2b1420")
const SUN=Color("ffedaa")
const MOON=Color("c0fbff")
var hud
var rich:bool
var elite:bool
var c:Color
var k:float
var light:Color
var seed:int

func begin(canvas,route:String,tier:int,scale:float,tag:int,full:bool):
	hud=canvas
	rich=full
	elite=tier>=4 and full
	k=scale
	c=Style.STYLES[route][3]
	light=MOON.lerp(c,.23) if c.b>c.r or c.g>c.r else SUN.lerp(c,.19)
	seed=tag

func _line(a:Vector2,b:Vector2,col:Color,w:float,alpha:float):
	if alpha<.015 or a.distance_squared_to(b)<.16: return
	hud.draw_line(a,b,Color(col,alpha),maxf(.82,w*k),true)

# Sweep a shaded leading edge along a curved spine. Width tapers at each
# end, with a hard lip on the outside and a translucent wake inside.
func _ribbon(from:Vector2,bend:Vector2,to:Vector2,w:float,alpha:float,skew=1.):
	if alpha<.03 or from.distance_squared_to(to)<1.: return
	var last=from
	var rim=from
	var n=16 if rich else 9
	for j in range(1,n+1):
		var v=j/float(n)
		var a=from.lerp(bend,v)
		var b=bend.lerp(to,v)
		var p=a.lerp(b,v)
		var width=sin(PI*(v-.5/n))*w
		var edge=p+(b-a).normalized().orthogonal()*skew*width*k*.36
		var ash=.45+.32*sin(seed+v*22.+alpha*9.)+.23*sin(v*37.-alpha*11.)
		var energy=alpha*(.36+v*.64)*smoothstep(.56-alpha,.8-alpha,v+.32*ash)
		if elite and w>4. and j%3==1 and ash>.19:
			var chip=p-(edge-p)*(1.1+ash*1.65)+Vector2.UP*(1.-alpha)*14.*k
			_line(chip,chip+(b-a).normalized()*k*(1.+2.*ash),light,1.1,energy)
		if rich: _line(last,p,c,width*1.63,energy*.18)
		_line(last,p,c,width*.64,energy*.92)
		_line(rim,edge,light,width*.15,energy)
		last=p
		rim=edge

func _fissure(src:Vector2,tip:Vector2,t:float,roots=false):
	var d=src.direction_to(tip)
	if d.is_zero_approx(): return
	var n=d.orthogonal()
	var lead=1.-pow(1.-minf(1.,t*3.7),2.)
	var a=1.-smoothstep(.34,.97,t)
	var prev=src
	var segments=clampi(ceili(src.distance_to(tip)/7.),6,21)
	for i in range(1,segments+1):
		var v=minf(lead,i/float(segments))
		var pos=src.lerp(tip,v)+n*(sin(seed+i*13.11+i*i*5.31)*2.95*k*sin(PI*v))
		var width=1.-v*.51
		_line(prev,pos,DARK,6.1*width,a*.94)
		_line(prev,pos,c,2.1*width,a*.89)
		_line(prev,pos,light,.86,a*(1.-t))
		if i%3==1 and rich and v<lead:
			var spur=(n*(1. if i%2 else -1.)+d*.79)*k
			var branch=pos+spur*(5.+5.*sin(PI*v))*smoothstep(v,v+.26,lead)
			_line(pos,branch,DARK,2.8,a*.9)
			_line(pos,branch,c,1.28,a)
			if roots or elite: _line(branch,branch+Vector2.UP*(9. if roots else 4.)*k,light,1.,a*.74)
		prev=pos
		if v>=lead: break
	hud._glow(prev,14.*k,c,a*.6)

# A single curved leading edge, anchored at the recorded first contact.
# The two wakes erode in opposite directions and shed rising gold flecks.
func _gilt(src:Vector2,at:Vector2,d:Vector2,t:float,hammer:bool):
	var a=1.-smoothstep(.14,.83,t)
	var side=d.orthogonal()
	var span=k*(31. if elite else 25.)
	var start=src-d*span*.24+Vector2.UP*span*1.18 if hammer else at-side*span-d*span*.68
	var end=at+d*span*.08 if hammer else at+side*span-d*span*.47
	var ctrl=at+Vector2.UP*span*1.22 if hammer else at+d*span*.64
	var head=.55+.49*smoothstep(.0,.22,t)
	var prev=start
	var last=start
	var n=24 if rich else 12
	for i in range(1,n+1):
		var u=i/float(n)
		if u>head: break
		var l=start.lerp(ctrl,u)
		var r=ctrl.lerp(end,u)
		var p=l.lerp(r,u)
		var tangent=l.direction_to(r)
		var thick=sin(PI*(u-.38/n))*(7. if hammer else 4.6)
		var grain=.49+.28*sin(seed+u*24.-t*11.)+.23*cos(seed+u*48.+t*17.)
		var heat=a*smoothstep(t*1.6-.31,t*1.6+.06,u+grain*.31)
		var inside=p+tangent.orthogonal()*k*thick*(.71+.45*grain)
		_line(prev,p,c,thick*2.49,heat*.17)
		_line(prev,p,c,thick*.7,heat*.74)
		_line(prev,p,light,1.34,heat)
		if rich:
			_line(last,inside,SUN,1.08,heat*grain)
			if i%3==1:
				var spray=inside.lerp(p,-grain)-Vector2.DOWN*k*t*(12.+21.*grain)
				_line(spray,spray+tangent*k*(.83+grain*2.1),SUN,.98,a*grain)
		prev=p
		last=inside

func _shield(at:Vector2,d:Vector2,t:float,king:bool):
	var n=d.orthogonal()
	var a=1.-smoothstep(.18,.83,t)
	var push=at+d*k*(10.*smoothstep(0.,.28,t))
	for j in ([-1,0,1] if rich else [0]):
		var p=push+n*j*k*14.-d*absf(j)*k*4.
		var rim=n*(9. if king else 7.)*k
		_ribbon(p-rim,p+d*k*9.,p+rim,6.4,a)
		if elite or king:
			_ribbon(p-rim-d*4.*k,p+d*4.*k,p+rim-d*4.*k,1.95,a*.7)
			_line(p-d*9.*k,p+d*3.*k,light,1.15,a*.74)

func _spear(src:Vector2,tip:Vector2,rank:int,t:float):
	var d=src.direction_to(tip)
	if d.is_zero_approx(): return
	var n=d.orthogonal()
	var a=1.-smoothstep(.15,.65,t)
	for j in range(-rank,rank+1):
		var offset=n*j*6.*k
		var back=src.lerp(tip,smoothstep(.04,.75,t))
		var end=tip+offset*.55-d*k*absf(j)*5.
		_line(back+offset,end,c,3.8,a*.46)
		_line(back+offset,end,light,1.24,a)
		if rich:
			for side in [-1.,1.]:
				_line(end,end-d*k*7.+n*side*k*2.,c,1.42,a)

func _eruption(p:Vector2,t:float,rock:bool):
	var a=1.-smoothstep(.24,.89,t)
	var rise=1.-pow(1.-minf(1.,t*1.65),2.)
	if not rock:
		hud._glow(p,k*(22.+14.*rise),c,.29*a)
	for i in (11 if elite else (8 if rich else 4)):
		var v=i*2.4+seed
		var rand=.5+.5*sin(7.1*i+seed)
		var age=clampf((t-.075*rand)*1.26,0.,1.)
		if age<=0.: continue
		var d=Vector2(cos(v),.46*sin(v))
		var land=p+d*k*(11.+rand*26.)*rise
		var lift=4.*age*(1.-age)*(9.+15.*absf(sin(v*3.7)))*k
		var q=land+Vector2.UP*lift
		var spin=Vector2.from_angle(v+age*7.)
		var length=k*(1.85+rand*2.7)*a
		if length<.42: continue
		var across=spin.orthogonal()*length*.52
		var tip=q+spin*length
		var dark=Color("593633") if rock else Color("9a3218")
		var sun=Color("e8aa68") if rock else light
		hud._fill([tip,q+across,q-spin*length,q-across],Color(dark,a))
		hud._fill([tip,q+across,q-spin*length*.57],Color(sun,a*(.63+.31*cos(v+age*9.))))
		if rock:
			hud._glow(land,8.*k,Color("936040"),a*.47)
		else:
			hud._glow(q,k*8.,c,a*.65)
			var trail=(d+Vector2.UP*(1.-age*2.)).normalized()
			_line(q-trail*length*2.4,q,c,1.05,a*.81)

func _talons(p:Vector2,d:Vector2,t:float,paired:bool):
	var n=d.orthogonal()
	var a=1.-smoothstep(.17,.83,t)
	for i in ([-1,1] if paired else [-1,0,1]):
		var spread=12.-8.*smoothstep(.0,.33,t) if paired else 5.
		var q=p+n*i*k*spread
		var bend=q+n*k*(14.*i if paired else 6.)
		_ribbon(q-d*16.*k,bend,q+d*10.*k,4.,a,-1. if i<0 else 1.)

func _surge(p:Vector2,t:float,reverse:bool):
	var a=1.-smoothstep(.37,.93,t)
	var radius=(1.-t if reverse else .29+.71*t)*k*26.
	for i in (4 if rich else 2):
		var d=Vector2.from_angle(i*PI*.5+seed+t*3.)*Vector2(1.,.65)
		_ribbon(p+d*radius,p+(d+d.orthogonal())*radius,p+d.orthogonal()*radius*.37,3.4,a)

func _throw(src:Vector2,end:Vector2,t:float,route:String):
	var d=src.direction_to(end)
	if d.is_zero_approx(): return
	var side=d.orthogonal()
	var a=1.-smoothstep(.28,.82,t)
	var front=src.lerp(end,smoothstep(0.,.35,t))
	var tail=src.lerp(front,smoothstep(.15,.74,t))
	if route=="E7":
		front=src.lerp(end,sin(minf(t*1.19,1.)*PI))+side*k*9.*sin(t*TAU)
		_ribbon(src,src.lerp(front,.5)+side*16.*k,front,4.,a)
	else:
		var rear=front.move_toward(tail,k*34.)
		_line(rear,front,c,4.1,a*.40)
		_line(rear.lerp(front,.16),front,light,1.21,a)
		if elite:
			for j in [-1.,1.]: _line(rear+side*k*j*4.,front,c,1.06,a*.68)
	Style.moving_head(hud,front,d,route,k,t*.5,a)

# The main stroke is depth tested. Keep only the low, trailing breakup.
func after_cut(route:String,start:Vector2,aim:Vector2,tip:Vector2,t:float):
	if t<.065 or not rich: return
	var progress=(t-.065)/.935
	match route:
		"O8","OK":
			_fissure(start,tip,progress)
			if elite: _eruption(start.lerp(tip,.23),progress,true)
		"H6","O2": _eruption(aim,progress,true)
		"E8": _eruption(start,progress,false)

func lead(route:String,source:Vector2,start:Vector2,aim:Vector2,tip:Vector2,dir:Vector2,t:float):
	if t>=.96: return
	var n=dir.orthogonal()
	var p=source.lerp(aim,.62)
	var a=1.-smoothstep(.14,.79,t)
	var w=(21.+7.*t)*k
	match route:
		"H1","O6","U1","HK":
			if route=="H1" and elite: _gilt(source,aim,dir,t,false)
			else: _shield(p,dir,t,route=="HK")
			if route=="U1": _talons(p,dir,t,true)
			if route=="O6": _eruption(aim,t,true)
		"H2","E2","N07","N09","O5","N04","U5","U6","E4":
			if start.distance_squared_to(source)>1.:
				_ribbon(start,start.lerp(source,.61)+n*k*6.,source,6.,a)
				if elite: _ribbon(start,start.lerp(source,.61)-n*k*8.,source,3.,a,-1.)
			if route in ["H2","E2","N09"]: _spear(source-dir*k*9.,source+dir*w,1 if elite else 0,t)
			elif route=="N07": _eruption(source,t,true)
			else: _talons(source+dir*8.*k,dir,t,route in ["N04","O5"])
		"H3": _spear(source,tip,1 if rich else 0,t)
		"H4","H9","O4","E7","U3","U9","N02":
			_throw(source,tip,t,route)
		"O8","OK":
			_ribbon(source-dir*w*.3+Vector2.UP*w*1.43,source+dir*w+Vector2.UP*w,p,10.,a)
			_fissure(start,tip,t)
			if elite: _eruption(start.lerp(tip,.23),t,true)
		"E5":
			_spear(source,tip,0,t)
			_fissure(start,tip,t,true)
		"H6","E8":
			if route=="H6":
				_gilt(source,aim,dir,t,true)
				_eruption(aim,t,true)
			else:
				_ribbon(source+Vector2.UP*w,source+dir*w,p,9.,a)
				_eruption(start,t,false)
		"O3","E3","H7","O2","U4":
			var wide=route in ["O2","U4"]
			var span=w*(1.56 if wide else 1.)
			_ribbon(p-n*span-dir*w*.55,p+dir*w*1.12,p+n*span-dir*w*.45,10. if wide else 6.,a)
			if route=="O3": _ribbon(source+n*w,source-dir*w*1.8,source-n*w,6.,a)
			if route=="E3" or (elite and t>.085):
				_ribbon(p+n*w,p+dir*w*.63,p-n*w,3.7,a*.92,-1.)
		"N01": _talons(p,dir,t,true)
		"N05","U7","O9":
			_spear(source,aim,1 if rich else 0,t)
		"H8","HA","N08","O7":
			_eruption(aim,t,route=="O7")
			if route!="O7":
				hud._glow(aim,32.*k,c,.72*a)
				if elite: _surge(aim,t,false)
		"EA","UA","U8","UK":
			_surge(source if route=="UK" else aim,t,route in ["U8","UK"])
		"O1","OA","N10":
			_surge(source,t,true)
		"H5","E1","E6","E9","N03","N06","EK","U2":
			# Volley release at the bow or focus. The falling elements are
			# tied to the actual recipients, including on a partial miss.
			for sign_dir in [-1.,1.]:
				var end=source+Vector2.UP*w+dir*.34*w
				_ribbon(source,source+n*k*sign_dir*11.+Vector2.UP*w*.59,end,2.8,a)

func hit(route:String,source:Vector2,prev:Vector2,p:Vector2,d:Vector2,u:float,index:int):
	if u<0. or u>.91: return
	var a=1.-smoothstep(.16,.79,u)
	var n=d.orthogonal()
	var salt=seed+index*7
	match route:
		"H5","E1","E6","E9","N03","N06","EK":
			var height=(36.+10.*sin(salt))*k
			var slant=Vector2(-d.x*.54,-1.)*height
			if route in ["E9","N03"]: slant=-d*height
			var tail=p+slant*(1.-smoothstep(.0,.38,u))
			if u<.38:
				_line(tail,p,c,3.,a*.44)
				_line(tail.lerp(p,.31),p,light,1.12,a)
			if route=="H5":
				for i in [-1.,1.]:
					_ribbon(p+Vector2(10.,-8.*i)*k,p+Vector2(0.,12.*i)*k,p-Vector2(10.,-8.*i)*k,1.9,a)
			elif route in ["E1","EK","E6"]:
				var bend=sin(u*PI)*8.*k
				for i in [-1.,1.]:
					_ribbon(p,p+Vector2(bend*i,-6.*k),p+Vector2(2.*i,-15.)*k,2.2,a)
		"E5","E8": hud._bramble(p,k*.72*sin(PI*u),c,a)
		"O9","U7","N05":
			_line(source.lerp(p,smoothstep(.02,.43,u)),p,c,2.3,a*.66)
			if route=="O9": Style.moving_head(hud,p,d,route,k,u,a)
		"UA","U8","UK":
			_ribbon(p-n*8.*k,p+Vector2.UP*22.*k,p+n*8.*k,2.6,a)
		"N02","E7","H4","H9","O4","U3","U9":
			var dir=prev.direction_to(p)
			if not dir.is_zero_approx(): _line(p-dir*6.*k,p+dir*9.*k,c,2.,a)
