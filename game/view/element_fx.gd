extends Node2D
# The simulation supplies immutable impacts. Reproject them after camera
# motion and drive both the shader and foreground from the battle clock.
const SURFACE=preload("res://view/element_surface.gdshader")
const KINDS={"M01":1,"M02":2,"M03":3,"M09":9,"M04":4,"M05":5,"M06":6,"M07":7,"M08":8,"M10":10}
const LIMIT=4
const DURATION=.70
const LINE_TIME=.44
static var noise_tile:Texture2D
var layers=[]
var casts=[]
var field
var compact=false
var squash=.72
var lift=1.
var soldiers=[]
var last_time=-1.
var last_camera=Transform3D.IDENTITY
var last_extent=Vector2i.ZERO
var last_serial=-1

func setup(view):
	field=view
	show_behind_parent=true
	if noise_tile==null:
		var noise=FastNoiseLite.new()
		noise.frequency=.25
		noise.fractal_type=FastNoiseLite.FRACTAL_NONE
		noise.seed=214
		noise_tile=ImageTexture.create_from_image(noise.get_seamless_image(128,128))
	for i in LIMIT:
		var plate=ColorRect.new()
		plate.mouse_filter=Control.MOUSE_FILTER_IGNORE
		plate.show_behind_parent=true
		plate.material=ShaderMaterial.new()
		plate.material.shader=SURFACE
		plate.material.set_shader_parameter("turbulence",noise_tile)
		plate.hide()
		add_child(plate)
		layers.append(plate)

func present(board,enabled,extra):
	var events=board.magic.events
	if not enabled or events.is_empty() or (board.tick-events.back().tick)*board.dt+extra>=DURATION:
		if casts.is_empty(): return
		for i in casts.size(): layers[i].hide()
		casts.clear()
		last_serial=-1
		queue_redraw()
		return
	# Paused frames reuse their canvas commands until a zoom, a resize or a new cast.
	var clock=board.tick*board.dt+extra
	if clock==last_time and last_serial==events.back().serial and last_camera==field.camera.transform and last_extent==field.stage.size:
		return
	last_time=clock
	last_serial=events.back().serial
	last_camera=field.camera.transform
	last_extent=field.stage.size
	soldiers=board.soldiers
	var previous=casts.size()
	casts.clear()
	var visible_rect=field.image.get_global_rect()
	visible_rect.position-=global_position
	for i in range(events.size()-1,-1,-1):
		var e=events[i]
		var t=((board.tick-e.tick)*board.dt+extra)/DURATION
		if t>=1. or casts.size()>=LIMIT: break
		if t<=0. or not KINDS.has(e.code) or e.positions.is_empty(): continue
		var at=e.positions[0] if e.code in ["M03","M04","M07","M10"] else e.point
		if e.code in ["M07","M10"]:
			# Keep the shared crest over the affected formation. No unhit
			# members, hand slots or later arrivals influence its position.
			at=Vector2.ZERO
			for point in e.positions: at+=point
			at/=float(e.positions.size())
		if field.camera.is_position_behind(field.world(at,0.)): continue
		var p=_screen(at)
		var pixel=_screen(at+Vector2(.1,0.)).distance_to(p)
		var k=clampf(pixel/15.,.68,1.78)
		var rect=Rect2(p-Vector2(220.,277.)*k,Vector2(440.,455.)*k)
		var angle=0.
		# Godot orthogonal() gives the local negative Y in the rotated plane.
		if e.code=="M08":
			var line=_screen(e.tip)-p
			if line.length_squared()<1.: continue
			angle=line.angle()
			rect=Rect2(p+line.normalized().orthogonal()*51.*k,Vector2(line.length(),96.*k))
		elif not visible_rect.intersects(rect):
			continue
		# Fade overlapping casts first. Distant concurrent spells keep
		# their contrast even when both players cast in one step.
		var gain=1.
		for newer in casts:
			if newer.point.distance_squared_to(p)<pow(108.*k,2.): gain*=.42
		var tilt=clampf(_screen(at+Vector2(0.,.1)).distance_to(p)/maxf(pixel,.001),.45,.89)
		var rise=clampf((p.y-88.)/(k*(123. if e.code=="M09" else 198.)),.32,1.)
		var plate=layers[casts.size()]
		plate.rotation=angle
		plate.position=rect.position
		plate.size=rect.size
		var mat=plate.material
		mat.set_shader_parameter("family",KINDS[e.code])
		mat.set_shader_parameter("t",t)
		mat.set_shader_parameter("lift",rise)
		mat.set_shader_parameter("squash",tilt)
		mat.set_shader_parameter("gain",gain)
		if e.code=="M08": mat.set_shader_parameter("travel_time",LINE_TIME)
		plate.show()
		casts.append({event=e,point=p,scale=k,time=t,gain=gain,tilt=tilt,lift=rise})
	for i in range(casts.size(),previous): layers[i].hide()
	if previous or not casts.is_empty(): queue_redraw()

func _draw():
	for index in range(casts.size()-1,-1,-1):
		var item=casts[index]
		var e=item.event
		var p=item.point
		var k=item.scale
		var t=item.time
		squash=item.tilt
		lift=item.lift
		compact=index>=2 or item.gain<.5
		var a=smoothstep(0.,.075,t)*(1.-smoothstep(.64,.993,t))*item.gain
		if a<.012: continue
		match e.code:
			"M01": fall(p,k,t,a)
			"M03": strike(e,p,k,t,a)
			"M02": blizzard(e,p,k,t,a)
			"M09": bind_souls(e,p,k,t,a)
			"M04": chain(e,k,t,a)
			"M05": briars(e,p,k,t,a)
			"M06": melt(e,p,k,t,a)
			"M07": mute(e,p,k,t,a)
			"M08": rend(e,k,t,a)
			"M10": judgment(e,p,k,t,a)

func _screen(point):
	return field.project_ground(point)

func _line(points,c,w):
	draw_polyline(points,c,w,true)

func _glow(p,r,c,a):
	draw_texture_rect(field.battle_fx.halo,Rect2(p-Vector2.ONE*r,Vector2.ONE*2.*r),false,Color(c,clampf(a,0.,1.)))

func strip(points,width,col,a,sharp=.66):
	if a<.018 or width<.1: return
	# Submit the tapered ribbon once, even when the curve doubles back.
	var vertices=PackedVector2Array()
	var indices=PackedInt32Array()
	var last=points.size()-1
	for j in last+1:
		var dir=points[maxi(0,j-1)].direction_to(points[mini(last,j+1)])
		var n=dir.orthogonal()*width*pow(maxf(.01,sin(PI*j/last)),sharp)
		vertices.append(points[j]-n)
		vertices.append(points[j]+n)
		if j>0:
			var m=j*2
			indices.append_array([m-2,m-1,m,m,m-1,m+1])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),indices,vertices,PackedColorArray([Color(col,a)]))

func arc_points(p,rad,angle,span,tilt):
	var pts=PackedVector2Array()
	for j in 27: pts.append(p+(Vector2.from_angle(angle+span*j/26.)*rad).rotated(tilt))
	return pts

func gleam(p,r,c,a):
	if r<.6 or a<.02: return
	_glow(p,r*1.85,c,a*.67)
	for dir in [Vector2(r*1.35,0),Vector2(0,r*.85)]:
		var n=dir.orthogonal()*.069
		draw_primitive([p-dir,p+n,p+dir,p-n],[Color(c,a)],[])

func fall(p,k,t,a):
	# The stone accelerates into the same .24 contact used by the world light.
	var v=Vector2(.78,-1.).normalized()
	var u=clampf(t/.24,0.,1.)
	var q=p+v*(1.-u*u)*255.*k
	if t<.28:
		for i in (6 if compact else 13):
			var h=fposmod(t*4.6+i*.618,1.)
			var x=q+k*(v*(16.+h*141.)+v.orthogonal()*(12.+h*24.)*sin(i*6.9))
			var opacity=a*(1.-h)*(1.-smoothstep(.21,.28,t))
			draw_line(x,x+v*(6.+i%6*2.)*k,Color("ffb046",opacity),k*(.8+i%2),true)
	if t<.24: return
	var f=(t-.24)/.76
	var flash=a*exp(-f*12.)
	_glow(p,75.*k,Color("ffb132"),flash*.81)
	# Ejected soil moves along discrete jets, as the 3D chunks fall back.
	for j in (9 if compact else 21):
		var x=sin(4.87*j)
		var dir=Vector2.from_angle(j*2.399+.55*x)
		var speed=(1.-exp(-3.73*f))*(81.+x*47.)
		var rise=sin(f*PI)*(36.+19.*sin(j*8.7))
		var pos=p+k*(dir*Vector2(1.,squash)*speed-Vector2(.23*speed,rise))
		var d=(pos-p).normalized()
		var size=k*(4.+3.*x)
		_glow(pos,size*1.38,Color("ff6912"),a*.61*(1.-f))
		draw_line(pos-d*size,pos,Color("ffe385",a*(1.-f)),k*(1.17+.46*x),true)

func lightning_path(p,q,amount,seed_id,levels):
	var pts=PackedVector2Array([p,q])
	for j in levels:
		var next=PackedVector2Array([p])
		for i in pts.size()-1:
			var u=pts[i]
			var v=pts[i+1]
			var d=sin(i*7.27+j*14.7+seed_id*53.7)
			next.append(u.lerp(v,.47)+u.direction_to(v).orthogonal()*amount*d)
			next.append(v)
		pts=next
		amount*=.51
	return pts

const Discharge=preload("discharge.gd")

func strike(e,p,k,t,a):
	var at=p+Vector2.UP*12.*k
	var top=p+Vector2(3.,-198.*lift)*k
	var age=(t-impact_delay(e,0))*DURATION
	if age<-.026: return
	var after=age-.333
	var weight=1.-smoothstep(.043,.193,age)
	var echo=smoothstep(-.044,.0,after)*(1.-smoothstep(.0,.119,after))
	var light=a*(weight+echo*.79)*smoothstep(-.026,.0,age)
	if light<.013: return
	var seed=e.serial*5+(2 if echo>0. else 0)
	var time=maxf(0.,after if echo>0. else age)
	Discharge.draw(self,top,at,Color("697cff"),k*1.53,time,seed,light,not compact)
	_glow(at,31.*k,Color("9be9ff"),light*.8)
	for j in (2 if compact else 5):
		var v=Vector2.from_angle(j*2.4+sin(float(seed)))
		var end=p+v*Vector2(31.,31.*squash)*k*(.73+.42*sin(3.3*j))
		var arc=lightning_path(at,end,5.*k,j*3+seed,3)
		_line(arc,Color("94c6ff",light*.75),1.16*k)

func blizzard(e,p,k,t,a):
	# Ice has actual volume in the scene. Let only thin frost and
	# windblown grains drift across the transition between contacts.
	for i in e.positions.size():
		var local=t-impact_delay(e,i)
		if local<0. or local>.57: continue
		var start=_screen(e.positions[i])
		var gust=sin(i*11.3+e.serial)
		var f=smoothstep(.0,.33,local)
		var fade=a*(1.-smoothstep(.07,.57,local))
		var dir=Vector2.from_angle(5.1*i+gust)*Vector2(1.,squash)
		var end=start+dir*k*(13.+9.*gust)*f
		if f>.02:
			var path=lightning_path(start,end,3.6*k*f,i+12,3)
			_line(path,Color("116080",fade*.51),1.61*k)
			_line(path,Color("b7faff",fade*.55),.86)
		for j in (2 if compact else 5):
			var h=sin(j*3.73+i*4.07)
			var q=start+k*Vector2((h*22.+gust*9.)*sqrt(f)-17.*local,-(11.+8.*gust)*sin(f*2.3)+h*7.)
			draw_line(q,q+Vector2.UP.rotated(h+local*3.)*k*(1.84+h),Color("c7f9ff",fade),k,true)

func silk(points,width,a):
	if a<.012: return
	_line(points,Color("aa003e",a*.19),width*3.8)
	strip(points,width*1.08,Color("1a031e"),a)
	strip(points,width*.71,Color("820031"),a)
	_line(points,Color("ff264e",a*.95),maxf(.84,width*.38))

func bind_souls(e,p,k,t,a):
	var red=Color("ff1745")
	var moon=p-Vector2(0.,85.+t*37.)*k*lift
	var pull=smoothstep(.32,.84,t)
	# Uneven solar prominences peel away from the eclipse.
	for j in (2 if compact else 5):
		var angle=e.serial+j*2.41+t*(2.4+.66*sin(j))
		var r=k*(41.+sin(t*9.+j)*4.)*smoothstep(-.06,.26,t)*(1.-smoothstep(.76,.995,t))
		if r<1.: continue
		var arc=arc_points(moon,Vector2(1.17,.97)*r,angle,.62+.34*cos(j),-.29)
		strip(arc,1.38*k,red,a*.76)
	for i in e.positions.size():
		var soldier=soldiers[e.targets[i]]
		var pos=field.models.displayed(soldier) if soldier.hp>0 else e.positions[i]
		var q=_screen(pos)+Vector2.UP*11.*k
		var heavy=e.damage[i]==200
		var grow=smoothstep(.015+.022*i,.27+.023*i,t)
		if grow<.02: continue
		var reach=clampf(.24+grow*.83,0.,1.)
		var side=1 if i%2 else -1
		var stalk=PackedVector2Array()
		for j in 22:
			var u=j/21.*reach
			var twist=sin(PI*u)
			var bend=Vector2(side*(50+6*i)*sin(u*3.2+t*4.+i*.72),17.*cos(u*8.-t*6.+i))*k
			stalk.append(moon.lerp(q,u)+twist*bend*(1.-.64*pull))
		silk(stalk,k*(3.4 if heavy else 1.95),a*(.91 if heavy else .66))
		if not compact and t>.39:
			var pulse=PackedColorArray()
			for j in stalk.size():
				var u=j/21.
				var glow=exp(-absf(u-1.+pull)*11.)
				pulse.append(Color("ffbc91",a*glow))
			draw_polyline_colors(stalk,pulse,maxf(1.,k*1.39),true)
		var bead=stalk[clampi(roundi((1.-pull)*21.),0,21)]
		_glow(bead,k*13,red,a*.9)
		if heavy: gleam(bead,k*4.,Color("ff9567"),a)
		# A small secondary stream peels from the same tether on execute.
		# Contact wraps are depth-tested world strips in spell_weave.
		if heavy and not compact and t>.29:
			var ribbon=PackedVector2Array()
			for j in stalk.size():
				var u=j/21.
				ribbon.append(stalk[j]+Vector2.from_angle(t*16.+u*8.+i)*k*5.8*sin(PI*u))
			strip(ribbon,k*1.23,Color("ff7180"),a*.78)
	var finish=smoothstep(.43,.71,t)
	var slash=a*smoothstep(.39,.51,t)*(1.-smoothstep(.69,.86,t))
	if slash>.01:
		for i in e.positions.size():
			if e.damage[i]!=200: continue
			var pos=_screen(e.positions[i])+Vector2.UP*13.*k
			var ribbon=arc_points(pos,Vector2(21.,10.)*k,finish*3.9-1.61-i*.53,2.67,-.61+i*.29)
			silk(ribbon,k*2.66,slash*.72)
			gleam(ribbon[-1],6.4*k,Color("ffb0a1"),slash)
	for j in (9 if compact else 29):
		var u=fposmod(j*.618+t*.84,1.)
		var rad=Vector2.from_angle(u*4.+j*2.401)*Vector2(1.,.58)*(1.-u*.78)*k*113.
		var q=p.lerp(moon,u)+rad
		_glow(q,6.*k,red,a*.61)
		draw_line(q,q+Vector2(-rad.y,rad.x)*.019+Vector2.UP*3*k,Color(red,a*.82),1.65,true)

# Each effect uses only the locked recipients or the clipped line provided
# by the cast event. Secondary strokes are visual and never select targets.
func chain(e,k,t,a):
	var previous=Vector2.ZERO
	for i in e.positions.size():
		var local=t-i*.083
		if local<0.: break
		var q=_screen(e.positions[i])+Vector2.UP*13.*k
		var pulse=1.-smoothstep(.044,.38,local)
		if pulse>.015:
			if i>0 and previous.distance_squared_to(q)>1.:
				Discharge.draw(self,previous,q,Color("468aff"),k*1.22,local*DURATION,e.serial+i*5,a*pulse,not compact)
			_glow(q,(9.+15.*pulse)*k,Color("69d2ff"),a*pulse)
		previous=q

func briars(e,p,k,t,a):
	# Short roots burrow into the target's feet. The vertical coil lives
	# in 3D, so these splinters need not be drawn over a soldier's body.
	for i in e.positions.size():
		var q=_screen(e.positions[i])
		var seed=e.serial*3.27+i*5.73
		var elapsed=t-impact_delay(e,i)
		var reach=smoothstep(-.23,.0,elapsed)
		if reach<.015: continue
		var from=p.lerp(q,.42)+Vector2.from_angle(seed)*16.*k
		var root=lightning_path(from,q,4.7*k,seed,3)
		var count=clampi(ceili(reach*(root.size()-1))+1,2,root.size())
		var path=root.slice(0,count)
		strip(path,2.7*k,Color("15260d"),a*.93)
		_line(path,Color("85bf47",a*.78),1.26*k)
		if elapsed<.0: continue
		var lift=smoothstep(.0,.22,elapsed)
		for j in (2 if compact else 4):
			var spin=seed+j*2.39
			var d=Vector2.from_angle(spin)*Vector2(1.,squash)
			var v=d.orthogonal()
			var foot=q+d*k*(7.+2.*sin(spin))
			var bud=foot+k*lift*(d*(9.+5.*cos(spin))-Vector2.DOWN*(5.+7.*absf(cos(spin))))
			var feather=v*(2.4+sin(spin))*k*lift
			if lift<.1: continue
			var joint=foot.lerp(bud,.29)
			var fade=a*(1.-smoothstep(.27,.59,elapsed))
			draw_primitive([foot,joint+feather,bud,joint-feather],[Color("213a15",fade),Color("31571f",fade),Color("d7ff72",fade),Color("7baa2f",fade)],[])
			draw_line(joint,bud,Color("c3ed66",fade),.94*k,true)
			_glow(bud,6.*k,Color("b7fa66"),.53*fade)

func melt(e,p,k,t,a):
	var amber=Color("ffba43")
	var fire=Color("ff4710")
	var elapsed=t-impact_delay(e,0)
	var f=clampf(t/.21,0.,1.)
	if elapsed<0.:
		var d=Vector2(-.48,-1.).normalized()
		var x=p+d*159.*k*(1.-f*f)
		_glow(x,28.*k,fire,a)
		var tail=lightning_path(x+d*67.*k,x,3.4*k,e.serial,3)
		strip(tail,7.*k,fire,a*.83)
		strip(tail,2.45*k,amber,a)
		var v=Vector2.from_angle(f*4.7)*k*7.6
		draw_primitive([x+v,x+.78*v.orthogonal(),x-v,x-.78*v.orthogonal()],[Color(amber,a),Color(fire,a),Color("351719",a),Color("642b24",a)],[])
		return
	for i in e.positions.size():
		var x=_screen(e.positions[i])+Vector2.UP*14.*k
		var salt=e.serial+i*2.731
		var d=Vector2.from_angle(salt)
		var hot=exp(-elapsed*4.48)
		var grow=smoothstep(-.024,.17,elapsed)
		var crack=lightning_path(x-d*9.*k,x+d*9.*k,4.*k,salt,3)
		_line(crack,Color("441818",a*grow),3.6*k)
		_line(crack,Color(amber,a*grow*(.53+hot*.47)),1.53*k)
		_glow(x,27.*k,fire,a*hot*.88)
		for j in (2 if compact else 4):
			var v=d.rotated(j*2.39)
			var f1=clampf(elapsed*(1.63+.29*cos(j+salt)),0.,1.)
			var tip=x+k*(v*(12.+j*6.)*sqrt(f1)+Vector2.UP*((34.+6.*j)*sin(PI*f1)-14.*f1))
			var n=v.rotated(salt+14.*f1)*k*(2.+1.37*sin(j+salt))*grow
			if n.length_squared()<.04: continue
			var cold=Color("ffab38").lerp(Color("51464a"),smoothstep(.0,.43,f1))
			draw_primitive([tip+n,tip+n.orthogonal()*.76,tip-n],[Color(cold,a),Color("331b1c",a),Color("94827b",a)],[])
			draw_line(tip+n,tip-n,Color(fire,a*hot),k,true)

func mute(e,p,k,t,a):
	var violet=Color("bd7aff")
	var cut=smoothstep(.24,.41,t)
	var center=p+Vector2.UP*46.*k*lift
	for j in range(-2,3):
		var x=center+Vector2(9.*j,-j*4.)*k
		var r=(32.-absf(j)*4.+cos(j*2.7)*5.)*k
		for side in [-1,1]:
			var end=x+Vector2(1.,side*r)
			var snap=x+Vector2(k*cut*side*(10.+sin(j)*5.),side*cut*r*.9)
			var tug=Vector2(sin(t*47.+j*3.4)*cut*8.3*k,0.)
			var path=PackedVector2Array([end,end.lerp(snap,.52)+tug,snap])
			_line(path,Color(violet,a*.63),3.1*k)
			_line(path,Color("f4d7ff",a*(1.-cut*.58)),1.1*k)
			_glow(snap,8.*k,violet,a*cut)
	if t>.21 and t<.65:
		var dir=Vector2(.87,-.52)*67.*k
		var u=smoothstep(.21,.44,t)
		var slash=PackedVector2Array()
		for j in 13:
			var f=lerpf(smoothstep(.32,.64,t),u,j/12.)
			slash.append(center+dir*(2.*f-1.)+Vector2.UP*k*9.*sin(f*PI))
		strip(slash,5.8*k,Color("7537c2"),a)
		strip(slash,1.53*k,Color("f9d9ff"),a)
		_glow(slash[-1],13.*k,violet,a)
	for i in e.positions.size():
		var local=t-impact_delay(e,i)
		if local<0.: continue
		var q=_screen(e.positions[i])+Vector2.UP*16.*k
		var u=smoothstep(.0,.17,local)
		var d=Vector2(.89,-.62)*k*12.
		var fade=a*(1.-smoothstep(.09,.4,local))
		if u<.02: continue
		var tip=q-d+d*2.*u
		_line([q-d,tip],Color("451c65",fade),3.17*k)
		_line([q-d,tip],Color("f9ceff",fade),1.22*k)
		_glow(tip,9.*k,violet,fade)

func rend(e,k,t,a):
	var p=_screen(e.point)
	var q=_screen(e.tip)
	if p.distance_squared_to(q)<1.: return
	# Sample the projected ground, never a fixed-pixel empty line.
	var lead=clampf(t/LINE_TIME,0.,1.)
	var tail=smoothstep(.38,1.,t)
	var n=p.direction_to(q).orthogonal()
	var count=clampi(ceili(e.point.distance_to(e.tip)*16.),6,56)
	var fissure=PackedVector2Array()
	var hot=PackedColorArray()
	var inner=PackedColorArray()
	for j in count+1:
		var f=float(j)/count
		if f>lead or f<tail: continue
		var salt=e.serial+j*3.823
		var edge=(5.1*sin(salt*.295)+2.19*cos(j*j+e.serial)+1.78*sin(salt*4.2))*k*sin(f*PI)
		var pos=_screen(e.point.lerp(e.tip,f))+n*edge
		fissure.append(pos)
		var elapsed=t-f*LINE_TIME
		var glow=(.83+.17*cos(salt*4.-elapsed*12.))*(1.-smoothstep(.072,.45,elapsed))
		hot.append(Color("ff5613",a*(.21+glow*.79)))
		inner.append(Color("ffdf66",a*glow))
		if elapsed<.008: continue
		var burst=clampf(elapsed*2.33,0.,1.)
		if j%3==0:
			var spur=n*(11.+9.*absf(sin(salt)))*k*signf(cos(salt))
			var crack=lightning_path(pos,pos+spur*smoothstep(.0,.15,elapsed),4.*k,salt,3)
			_line(crack,Color("3e1614",a*(1.-burst)),2.6*k)
			_line(crack,Color("ff8316",a*(1.-burst)),1.12*k)
		if j%2==1 and burst<1.:
			var v=Vector2(13.*cos(salt),-32.-18.*cos(j*2.1))*k
			var spark=pos+v*sin(PI*burst)+Vector2.LEFT*burst*16.*k
			_glow(spark,5.*k,Color("ff7318"),a*.72)
			draw_line(spark,spark+v*.11,Color("ffe783",a),1.4*k,true)
	if fissure.size()<2: return
	_line(fissure,Color("301118",a*.76),5.84*k)
	draw_polyline_colors(fissure,hot,3.16*k,true)
	draw_polyline_colors(fissure,inner,1.28*k,true)
	_glow(fissure[-1],23.*k,Color("ff992a"),a*(1.-smoothstep(.39,.67,t)))

func judgment(e,p,k,t,a):
	var gold=Color("ffde82")
	var jade=Color("40ffdc")
	var center=p+Vector2.UP*(68.+27.*smoothstep(.03,.6,t))*k*lift
	var bar=Vector2(43.,sin(t*TAU*1.36)*13.*exp(-t*1.03))*k
	var arms=[center-bar,center+bar]
	_line([center+Vector2.DOWN*32.*k,center-Vector2.DOWN*17.*k],Color("35203d",a),7.*k)
	_line([center+Vector2.DOWN*32.*k,center-Vector2.DOWN*17.*k],Color(gold,a),2.7*k)
	_line(arms,Color("3c2035",a),6.*k)
	_line(arms,Color(gold,a),2.7*k)
	for i in e.positions.size():
		var local=t-impact_delay(e,i)
		if local<=.01: continue
		var q=_screen(e.positions[i])+Vector2.UP*13.*k
		var u=smoothstep(.0,.71,local)
		var end=arms[1 if q.x>center.x else 0]+Vector2.DOWN*24.*k
		var curve=q.lerp(end,.48)+Vector2(39.*sin(i*6.8+t*4.),-19.)*k
		var pts=PackedVector2Array()
		for j in 19:
			var f=lerpf(maxf(0.,u-.44),u,j/18.)
			var sway=sin(PI*f)*Vector2.from_angle(f*8.31+i*1.39+t*6.)*k*12.
			pts.append(q.lerp(curve,f).lerp(curve.lerp(end,f),f)+sway)
		strip(pts,k*4.5,Color("005a73"),a*.65)
		strip(pts,k*1.96,Color("26edcb"),a*.87)
		var energy=a*(1.-smoothstep(.56,.81,local))
		_line(pts,Color("c5fff0",energy*.85),1.03*k)
		_glow(pts[-1],12.*k,jade,energy)
		if not compact:
			var speck=pts[12]+Vector2.from_angle(t*13.+i)*8.*k
			draw_line(speck,speck+Vector2.UP*2.64*k,Color("f6ffb7",energy),1.24*k,true)
	for arm in arms:
		var pan=arm+Vector2.DOWN*25.*k
		_line([pan-Vector2.RIGHT*14.*k,arm,pan+Vector2.RIGHT*14.*k],Color(gold,a),1.2*k)
		var bowl=arc_points(pan,Vector2(15.,8.)*k,0.,PI,0.)
		strip(bowl,3.8*k,gold,a)
		_glow(pan,(9.+20.*smoothstep(.3,.77,t))*k,jade,a)
		_line([pan-Vector2.RIGHT*13.*k,pan+Vector2.RIGHT*13.*k],Color("baffe7",a),1.16*k)
	gleam(center+Vector2.UP*15.*k,13.*k,gold,a)

# Fraction of DURATION shared by the contact glow and the 3D ejecta.
static func impact_delay(e,i:int)->float:
	var delay=.15
	match e.code:
		"M01": delay=.24
		"M02": delay=.22+fmod(i*.133,.258)
		"M03": delay=.13
		"M04": delay=.083*i
		"M05": delay=.24+.017*i
		"M06": delay=.21
		"M07": delay=.31
		"M08":
			var delta:Vector2=e.tip-e.point
			var along=delta.dot(e.positions[i]-e.point)/maxf(.000001,delta.length_squared())
			delay=LINE_TIME*clampf(along,0.,1.)
		"M09": delay=.39
		"M10": delay=.06+.018*(i%6)
	return delay
