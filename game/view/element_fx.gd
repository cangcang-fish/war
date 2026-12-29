extends Node2D
# The simulation supplies immutable impacts. Reproject them after camera
# motion and drive both the shader and foreground from the battle clock.
const SURFACE=preload("res://view/element_surface.gdshader")
const KINDS={"M01":1,"M02":2,"M03":3,"M09":9,"M04":4,"M05":5,"M06":6,"M07":7,"M08":8,"M10":10}
const LIMIT=4
const DURATION=.70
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
	var orbit=31.*k*smoothstep(0.,.25,t)
	var angle=t*8.
	if orbit>1.:
		for j in 3:
			var arc=arc_points(moon,Vector2(1.34,.67)*orbit,angle+j*2.095,1.87,-.35)
			strip(arc,1.45*k,red,a*.89)
	for i in e.positions.size():
		var soldier=soldiers[e.targets[i]]
		var pos=field.models.displayed(soldier) if soldier.hp>0 else e.positions[i]
		var q=_screen(pos)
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
		silk(stalk,k*(3.7 if heavy else 2.05),a*(.94 if heavy else .77))
		var bead=stalk[clampi(roundi((1.-pull)*21.),0,21)]
		_glow(bead,k*13,red,a*.9)
		if heavy: gleam(bead,k*4.,Color("ff9567"),a)
		# The spiral follows the same soldier as they move. Keep a gap
		# on the back half-turn so the torso occludes each loop.
		var meta=field.models.manifest.get(soldier.u.id)
		var height=clampf(meta.height*meta.scale if meta else .19,.13,.31)
		var radius=(.112-.042*pull)*clampf(height/.19,.85,1.35)
		var angle0=t*12.+i*2.42
		var spin=(11.1+1.72*sin(i*4.8)+1.5*pull)*side
		var turns=28 if compact else 40
		var path=PackedVector2Array()
		var length=smoothstep(.2,1.,grow)
		if length<.02: continue
		for j in turns+1:
			var h=float(j)/turns*length
			var ang=angle0+h*spin+.55*sin(h*6.+i)
			var front=sin(ang)
			var r=radius*(1.05-.26*h)
			var v=Vector3(pos.x+r*cos(ang),height*(.065+h*.94),pos.y+r*front)
			var point=field.camera.unproject_position(v)*field.image.size/Vector2(field.stage.size)+field.image.position-field.overlay.position
			if front>-.72: path.append(point)
			if front<=-.72 or j==turns:
				if path.size()>=2:
					_line(path,Color("240318",.91*a),3.3*k)
					_line(path,Color("ff174a" if not heavy else "ff7375",a),1.62*k)
				path.clear()
	var finish=smoothstep(.43,.71,t)
	var slash=a*smoothstep(.39,.51,t)*(1.-smoothstep(.69,.86,t))
	if slash>.01:
		for j in 2:
			var ribbon=arc_points(p,Vector2(116-j*16,53-j*9)*k,finish*3.9-1.61-j*.46,3.62,-.48)
			silk(ribbon,k*(5.-2.*j),slash*.86)
			gleam(ribbon[-1],11*k,Color("ffb0a1"),slash)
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
	var leaf=Color("bafe7a")
	for i in e.positions.size():
		var q=_screen(e.positions[i])
		var u=smoothstep(.02+i*.017,.49+i*.017,t)
		if u<.03: continue
		var root=p.lerp(q,.43)
		var tendril=PackedVector2Array([root])
		for h in 12:
			var f=h/11.*u
			tendril.append(root.lerp(q,f)+Vector2.from_angle(f*8.+i)*7.*k*sin(f*PI))
		_line(tendril,Color("102618",a),4.*k)
		_line(tendril,Color("83c842",a),1.3*k)
		for side in [-1,1]:
			var pts=PackedVector2Array()
			for j in 15:
				var h=u*j/14.
				var d=cos(h*4.8+i*.77)
				var x=q+Vector2(side*(14.-h*5.+3.6*d),-(33.+6.*d)*h+sin(h*7.+i)*4.)*k
				pts.append(x)
				if j in [5,10,14]:
					var tip=x+Vector2(side*(7.+3.*d),-7.)*k*u
					draw_primitive([x-Vector2.UP*3.*k,x+Vector2.UP*3.*k,tip],[Color("305622",a),Color("88cd42",a),Color(leaf,a)],[])
			strip(pts,2.95*k,Color("0d2916"),a)
			strip(pts,1.95*k,Color("518531"),a)
			_line(pts,Color(leaf,a*.82),1.1*k)
			_glow(pts[-1],9.*k,leaf,a*.78)

func melt(e,p,k,t,a):
	var amber=Color("ffba43")
	var fire=Color("ff4710")
	var f=smoothstep(.01,.24,t)
	if f<1.:
		var d=Vector2(-.48,-1.).normalized()
		var x=p+d*159.*k*(1.-f)
		_glow(x,39.*k,fire,a)
		strip(PackedVector2Array([x+d*90.*k,x+d*16.*k,x]),10.*k,amber,a)
		draw_circle(x,10.*k,Color("702422",a))
		draw_arc(x,10.*k,t*11.,t*11.+4.9,19,Color(amber,a),2.8*k,true)
	var u=smoothstep(.18,.53,t)
	if u<.02: return
	for i in e.positions.size():
		var x=_screen(e.positions[i])+Vector2.UP*14.*k
		var d=Vector2.from_angle(i*2.4)*k
		var crack=lightning_path(x-d*11.,x+d*11.,6.*k,i+7,3)
		_line(crack,Color("4a1512",a*u),5.*k)
		_line(crack,Color(amber,a*u),1.65*k)
		_glow(x,24.*k,fire,a*u*.8)
		for j in (2 if compact else 5):
			var v=d.rotated(j*1.24)
			var tip=x+(v*(18.+j*3.)+Vector2.UP*k*(32.+j*4.)*(1.-t))*u
			var n=v.rotated(7.*t)*6.2*u
			draw_primitive([tip+n,tip+n.orthogonal()*.8,tip-n],[Color(amber,a),Color("4e393d",a),Color("a7998d",a)],[])
			draw_line(tip+n,tip-n,Color(fire,a),k,true)

func mute(e,p,k,t,a):
	var violet=Color("bd7aff")
	var cut=smoothstep(.25,.45,t)
	var width=k*(49.+10.*sin(t*PI))
	var center=p+Vector2.UP*46.*k*lift
	for j in 2:
		var ring=arc_points(center,Vector2(1.,.78)*width,t*3.+j*PI,2.75,-.44)
		strip(ring,3.6*k,Color("30134e"),a)
		_line(ring,Color(violet,a),1.2*k)
	for j in range(-2,3):
		var x=center+Vector2(11.*j,0.)*k
		for side in [-1,1]:
			var b=x+Vector2(0.,side*(38.-absf(j)*4.))*k
			var snap=x+Vector2(cut*side*11.,side*cut*30.-j*6.)*k
			_line([b,b.lerp(snap,.51)+Vector2(sin(t*39.+j)*cut*4.,0)*k,snap],Color("ebceff",a*(1.-.63*cut)),1.5*k)
			_glow(snap,7.*k,violet,a*cut)
	var d=Vector2(.87,-.52)*82.*k
	if cut>.0:
		var slice=PackedVector2Array([center-d,center-d*.12,center+d*cut])
		strip(slice,5.6*k,violet,a)
		_line(slice,Color("ffdcff",a),1.5*k)
		gleam(slice[-1],13.*k,violet,a)
	for i in e.positions.size():
		var q=_screen(e.positions[i])+Vector2.UP*21.*k
		var r=6.8*k*smoothstep(.1,.31,t)
		if r<1.: continue
		draw_arc(q,r,0.,TAU,20,Color("301342",a),3.1*k,true)
		draw_arc(q,r,0.,TAU,20,Color(violet,a),1.15*k,true)
		draw_line(q-Vector2(.9,-.68)*r*cut,q+Vector2(.9,-.68)*r*cut,Color("ffe1ff",a),1.9*k,true)

func rend(e,k,t,a):
	var p=_screen(e.point)
	var q=_screen(e.tip)
	if p.distance_squared_to(q)<1.: return
	var u=smoothstep(0.,.54,t)
	var n=p.direction_to(q).orthogonal()
	var count=clampi(ceili(p.distance_to(q)/(9.*k)),3,62)
	var fissure=PackedVector2Array([p])
	for j in range(1,count+1):
		var f=float(j)/count
		if f>u: break
		var pos=_screen(e.point.lerp(e.tip,f))+n*(4.*sin(j*27.+e.serial)*k*sin(f*PI))
		fissure.append(pos)
		var h=sin(PI*clampf((t-f*.4)*1.56,0.,1.))
		if h<.03: continue
		var tip=pos+Vector2(12.*sin(j+t*9.),-32.-15.*cos(j*2.1)-10.*sin(17.*t+j))*h*k
		draw_primitive([pos-Vector2(9.,1.)*k,tip,pos+Vector2(9.,1.)*k],[Color("ed3b0a",a),Color("ffbe45",a*.34),Color("ff6812",a)],[])
		draw_line(pos,pos.lerp(tip,.55),Color("ffde68",a),2.1*k,true)
		if j%3==0:
			var spark=tip+Vector2(7.*cos(j),-14.*sin(5.*t+j))*k
			_glow(spark,6.*k,Color("ff8320"),a)
			draw_line(spark,spark+Vector2.UP*4.*k,Color("ffdf83",a),1.3*k,true)
		if j%2==0:
			var v=n*(19.+j%4*4.)*k*signf(cos(j))
			_line(lightning_path(pos,pos+v,5.*k,j,3),Color("ff5f12",a*.8),1.3*k)
	if fissure.size()<2: return
	_line(fissure,Color("2a101b",a*.91),10.*k)
	_line(fissure,Color("ff5413",a),5.*k)
	_line(fissure,Color("ffe271",a),1.6*k)
	gleam(fissure[-1],18.*k,Color("ff9436"),a*(1.-smoothstep(.55,.83,t)))

func judgment(e,p,k,t,a):
	var gold=Color("ffde82")
	var jade=Color("40ffdc")
	var center=p+Vector2.UP*(68.+27.*smoothstep(.03,.6,t))*k*lift
	var bar=Vector2(49.,sin(t*TAU)*9.)*k
	var arms=[center-bar,center+bar]
	_line([center+Vector2.DOWN*32.*k,center-Vector2.DOWN*17.*k],Color("35203d",a),7.*k)
	_line([center+Vector2.DOWN*32.*k,center-Vector2.DOWN*17.*k],Color(gold,a),2.7*k)
	_line(arms,Color("3c2035",a),6.*k)
	_line(arms,Color(gold,a),2.7*k)
	for i in e.positions.size():
		var q=_screen(e.positions[i])
		var u=smoothstep(.03+.018*(i%6),.77+.02*(i%5),t)
		var end=arms[i%2]+Vector2.DOWN*24.*k
		var curve=q.lerp(end,.48)+Vector2(37.*sin(i*6.8+t*4.),-12.)*k
		var pts=PackedVector2Array()
		for j in 14:
			var f=lerpf(maxf(0.,u-.31),u,j/13.)
			pts.append(q.lerp(curve,f).lerp(curve.lerp(end,f),f))
		var ring=arc_points(q,Vector2(14.,14.*squash)*k,t*4.,5.73,0.)
		_line(ring,Color(jade,a*(1.-u)),1.5*k)
		strip(pts,k*2.6,Color("0dc1b1"),a*.85)
		gleam(pts[-1],6.*k,jade,a)
	for arm in arms:
		var pan=arm+Vector2.DOWN*25.*k
		_line([pan-Vector2.RIGHT*14.*k,arm,pan+Vector2.RIGHT*14.*k],Color(gold,a),1.2*k)
		var bowl=arc_points(pan,Vector2(15.,8.)*k,0.,PI,0.)
		strip(bowl,3.8*k,gold,a)
		_glow(pan,20.*k,jade,a)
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
		"M08": delay=.44*e.point.distance_to(e.positions[i])/maxf(.01,e.point.distance_to(e.tip))
		"M09": delay=.39
		"M10": delay=.06+.018*(i%6)
	return delay
