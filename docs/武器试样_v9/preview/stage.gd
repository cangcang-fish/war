extends SceneTree
var path=OS.get_environment("OUT")+"/"
var mode=OS.get_environment("TAKE")
var repo_root=OS.get_environment("ROOT")+"/"
var model_root=OS.get_environment("ASSETS")+"/"
var marks
var camera=Camera3D.new()
var scene=Node3D.new()
var overlay=Node2D.new()
var hero
var guard
var code
var anchor
var stop
var pos
var spot
var target
var trail=[]
var t=0.
var dt=0.
var scale_px=1.
var sky
var key
var rim
var flash
var fill
var ground
var accent
var material_shader
var sun
var meta
var halo
var lightbanks=[]
var wide=false
var raw=false
var peak=0.
var launch
var release
var standing
const codes=["O84","O15","U84"]
const colors=["ff711e","758eff","20ffca"]
func _initialize():
	main.call_deferred()

func shader_from(file):
	var s=Shader.new()
	s.code=FileAccess.get_file_as_string(path+file)
	return s

func direct(rot,col,energy,shadows=false):
	var l=DirectionalLight3D.new()
	scene.add_child(l)
	l.rotation_degrees=rot
	l.light_color=Color(col)
	l.light_energy=energy
	l.shadow_enabled=shadows
	l.directional_shadow_max_distance=21.
	l.shadow_bias=.031
	l.shadow_normal_bias=.86
	return l

func light(p,c,r,energy):
	var l=OmniLight3D.new()
	scene.add_child(l)
	l.position=p
	l.light_color=c
	l.omni_range=r
	l.light_energy=energy
	return l

func setup():
	meta=JSON.parse_string(FileAccess.get_file_as_string(repo_root+"game/data/models.json"))
	marks=JSON.parse_string(FileAccess.get_file_as_string(path+"v8-centers.json" if mode=="before" else model_root+"anchors.json"))
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d=Viewport.MSAA_4X
	root.add_child(scene)
	scene.add_child(camera)
	root.add_child(overlay)
	overlay.draw.connect(paint)
	material_shader=shader_from("surface.gdshader")
	sky=Environment.new()
	sky.background_mode=Environment.BG_COLOR
	sky.background_color=Color("0f1529")
	sky.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color=Color("a4b8ef")
	sky.ambient_light_energy=.47
	camera.environment=sky
	key=direct(Vector3(-48,51,0),"ffe4bf",1.44,true)
	rim=direct(Vector3(-19,-130,0),"86bfff",1.76)
	sun=direct(Vector3(-39,-53,0),"ffe1bd",1.54,true)
	flash=light(Vector3.ZERO,Color.WHITE,2.8,1.)
	fill=light(Vector3.ZERO,Color.WHITE,2.4,1.)
	ground=MeshInstance3D.new()
	ground.mesh=PlaneMesh.new()
	ground.mesh.size=Vector2(140.,140.)
	ground.material_override=ShaderMaterial.new()
	ground.material_override.shader=shader_from("floor.gdshader")
	var noise=FastNoiseLite.new()
	noise.frequency=.045
	noise.fractal_octaves=5
	var img=noise.get_seamless_image(512,512)
	img.generate_mipmaps()
	ground.material_override.set_shader_parameter("stone",ImageTexture.create_from_image(img))
	scene.add_child(ground)
	for v in [Vector3(-4.4,1.,-1.),Vector3(3.8,1.,-3.5)]:
		lightbanks.append(light(v,Color("ff8a38"),4.1,1.9))
	halo=GradientTexture2D.new()
	halo.fill=GradientTexture2D.FILL_RADIAL
	halo.width=128
	halo.height=128
	halo.fill_from=Vector2(.5,.5)
	halo.fill_to=Vector2(1.,.5)
	halo.gradient=Gradient.new()
	halo.gradient.offsets=PackedFloat32Array([0.,.13,.42,1.])
	halo.gradient.colors=PackedColorArray([Color.WHITE,Color(1,1,1,.84),Color(1,1,1,.31),Color(1,1,1,0.)])

func fighter(id,at,angle):
	var f=repo_root+"game/models/H11.glb" if id=="H11" else model_root+id+"/"+id+".glb"
	var doc=GLTFDocument.new()
	var state=GLTFState.new()
	state.bake_fps=60.
	if doc.append_from_file(f,state)!=OK:
		push_error(f)
		quit(2)
		return
	var node=doc.generate_scene(state)
	scene.add_child(node)
	node.position=at
	node.rotation.y=angle
	var pl=node.find_child("AnimationPlayer",true,false)
	var sk=node.find_children("*","Skeleton3D",true,false)[0]
	pl.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var mats=[]
	var meshes=node.find_children("*","MeshInstance3D",true,false)
	for m in meshes:
		var base=m.get_active_material(0)
		base.texture_filter=BaseMaterial3D.TEXTURE_FILTER_NEAREST
		var mat=ShaderMaterial.new()
		mat.shader=material_shader
		mat.set_shader_parameter("tint_map",base.albedo_texture)
		mat.set_shader_parameter("metal_map",base.roughness_texture if base.roughness_texture else base.metallic_texture)
		mat.set_shader_parameter("accent",accent)
		var is_focus=m.name.ends_with("Greataxe") or m.name.ends_with("StormStaff") or m.name.ends_with("SoulLamp")
		mat.set_shader_parameter("trim",1. if is_focus else 0.)
		mat.set_shader_parameter("kind",2. if m.name.ends_with("ColdFlame") else 1. if m.name.ends_with("StormStaff") else .0)
		if m.name.ends_with("StormStaff"):
			var tex=Image.load_from_file(model_root+"O15/O15_CoreMask.png")
			mat.set_shader_parameter("crystal_mask",ImageTexture.create_from_image(tex))
		mats.append(mat)
		m.material_override=mat
	return {node=node,sk=sk,pl=pl,mats=mats,meshes=meshes}

func pose(item,clip,sec):
	if item.pl.current_animation!=clip: item.pl.play(clip)
	item.pl.seek(sec,true)
	item.sk.force_update_all_bone_transforms()

func socket(item,bone):
	return item.sk.global_transform*item.sk.get_bone_global_pose(item.sk.find_bone(bone))

func weapon(_part,bone):
	var a=marks[code].release
	assert(a.bone==bone)
	return {index=hero.sk.find_bone(bone),local=Vector3(a.offset[0],a.offset[1],a.offset[2])}

func tip():
	return hero.sk.global_transform*hero.sk.get_bone_global_pose(anchor.index)*anchor.local

func project(p): return camera.unproject_position(p)
func update_camera():
	var melee=code=="O84"
	var center=Vector3(.0,2.12 if melee else 1.07,.0)
	var dist=(15.55 if melee else 10.35)
	camera.fov=23.
	if wide:
		dist=16.1
		camera.rotation_degrees=Vector3(-56,0,0)
		center=Vector3(0,.86,0)
	else:
		camera.rotation_degrees=Vector3(-30. if melee else -21.,20. if melee else 19.,0.)
	camera.position=center+camera.basis.z*dist
	scale_px=project(center).distance_to(project(center+camera.basis.x))

func cast(index):
	if hero:
		hero.node.free()
		guard.node.free()
	code=codes[index]
	accent=Color(colors[index])
	var x=1.28 if index==0 else 2.33
	hero=fighter(code,Vector3(-x,0,0),0)
	guard=fighter("H11",Vector3(x+.32,0.,.74) if index==0 else Vector3(x,0.,-.33),PI)
	anchor=weapon(["Greataxe","StormStaff","ColdFlame"][index],["Haft","Hand.R","Coldflame"][index])
	stop=meta[code].hit
	pose(hero,"Attack",stop)
	pose(guard,"Move",.26)
	launch=tip()
	target=socket(guard,"Spine").origin+Vector3(-.25,.25,.0)
	standing=guard.node.position
	release=launch
	print(code," release ",launch," target ",target," guardHead ",socket(guard,"Head").origin)
	update_camera()

	trail.clear()
	if code=="O84":
		for j in 64:
			pose(hero,"Attack",stop-(63-j)*.004)
			trail.append([tip(),socket(hero,"Haft").origin])
		pose(hero,"Attack",stop)

func present(sec):
	t=sec
	dt=t-stop
	pose(hero,"Attack",t)
	pos=tip()
	spot=project(pos)
	var lag=.0 if code!="U84" else .21
	var f=maxf(0.,dt-lag)
	var charge=smoothstep(-.42,-.025,dt)*(1.-smoothstep(-.01,.19,dt))
	peak=exp(-f*5.)*smoothstep(-.017,.019,dt-lag)
	if code=="O15":
		peak=maxf(peak,.78*exp(-absf(dt-.168)*28.))
	if code=="U84":
		peak=maxf(peak,smoothstep(.08,.33,dt)*(1.-smoothstep(.53,.81,dt))*.67)
	var recoil=sin(minf(1.,f/.43)*PI)*exp(-f*5.)*peak
	var weight=1. if code=="O84" else .48
	guard.node.rotation.z=-recoil*.45*weight
	guard.node.position=standing+Vector3.RIGHT*recoil*.25*weight
	for item in [hero,guard]:
		for m in item.mats.size():
			var mat=item.mats[m]
			item.meshes[m].material_override=null if raw else mat
			mat.set_shader_parameter("charged",charge if item==hero else .0)
			mat.set_shader_parameter("power",peak if item==guard else charge*.36)
	key.visible=not raw
	rim.visible=not raw
	sun.visible=raw
	sky.ambient_light_energy=.76 if raw else .48
	for l in lightbanks: l.visible=not raw
	flash.visible=not raw
	fill.visible=not raw
	fill.position=pos+Vector3(.05,.05,.25)
	fill.light_color=accent
	fill.light_energy=(.5 if code=="U84" else .0)+charge*(2.32 if code=="U84" else 4.1)
	flash.position=target+Vector3(-.4,.05,.44)
	if code=="O84": flash.position=launch+Vector3(-.21,.25,.34)
	flash.light_color=accent
	flash.light_energy=peak*(8.1 if code!="U84" else 5.8)
	overlay.queue_redraw()

func glow(at,r,col,a):
	if a<.005 or r<.3: return
	overlay.draw_texture_rect(halo,Rect2(at-Vector2.ONE*r,Vector2.ONE*r*2.),false,Color(col,minf(1.,a)))

func stroke(pts,c,width,a):
	if a>.004: overlay.draw_polyline(pts,Color(c,a),width,true)

func shine(p,size,c,a):
	if a<.02: return
	glow(p,size*1.6,c,a*.44)
	for v in [Vector2.RIGHT,Vector2.DOWN*.73]:
		var w=v.orthogonal()*size*.061
		overlay.draw_primitive([p-v*size,p+w,p+v*size,p-w],[Color(c,a)],[])

func ribbon(pts,w,c,a):
	if a<.012 or pts.size()<2: return
	var prev
	var edge
	var mid
	var count=pts.size()-1
	for j in count+1:
		var p=pts[j]
		var f=j/float(count)
		var n=pts[maxi(j-1,0)].direction_to(pts[mini(j+1,count)]).orthogonal()*w*pow(maxf(.0,sin(f*PI)),.71)
		var col=Color(c,a*minf(1.,f*5.))
		if j>0: overlay.draw_primitive([edge,p-n,p+n,mid],[prev,col,col,prev],[])
		prev=col
		edge=p-n
		mid=p+n

func spark(at,seed_id,age,col,count,power):
	if age<=0.: return
	for j in count:
		var life=.13+.39*fmod((seed_id+j)*.61803,1.)
		var u=age/life
		if u>=1.: continue
		var dir=Vector3(cos(j*2.4),.38+absf(sin(j*1.76))*1.35,sin(j*2.4))
		var v=dir*power*(.5+.49*sin(j*7.8)*sin(j*7.8))
		var p=at+v*age+Vector3.DOWN*(6.*age*age)
		if p.y<.0: continue
		var q=project(p)
		var opacity=1.-u*u
		if j%3==0: glow(q,10.,col,opacity*.76)
		var delta=project(p-(v-Vector3.UP*12.*age)*.024)
		overlay.draw_line(q,delta,Color(col,opacity),1.2+j%3*.57,true)

func wheel(pos3,r,segments,start,col,width,a):
	if r<.01 or a<.02: return
	for j in segments:
		var pts=PackedVector2Array()
		for h in 17:
			var angle=start+TAU*(j+h/18.)/segments
			pts.append(project(pos3+Vector3(cos(angle),0.,sin(angle))*r))
		ribbon(pts,width,col,a)

func axe():
	var steel=Color("ffd878")
	var hot=Color("ff6217")
	var q=clampf((dt+.2)/.2,.0,1.)
	var a=smoothstep(-.22,-.07,dt)*(1.-smoothstep(.01,.157,dt))
	var k=scale_px/140.
	if a>.01:
		var last=clampi(roundi(63+dt/.004),1,63)
		var length=mini(last,roundi(32.*(1.-smoothstep(.0,.17,dt))))
		var prev_o
		var prev_i
		var prev_col
		var band=PackedVector2Array()
		for j in length+1:
			var h=float(j)/maxi(1,length)
			var shot=trail[last-length+j]
			var blade=shot[0]
			var axis=(blade-shot[1]).normalized()
			var o=project(blade+axis*.036)
			var inner=project(blade-axis*(.44*h+.04))
			band.append(o)
			var c=Color(hot,a*.94*h)
			if j>0:
				overlay.draw_primitive([prev_o,o,inner,prev_i],[prev_col,c,Color(hot,.015),Color(hot,.015)],[])
			prev_o=o
			prev_i=inner
			prev_col=c
		ribbon(band,4.4*k,hot,a)
		ribbon(band,1.75*k,steel,a)
		if dt<.015: shine(spot,26.*k,steel,a)
	if dt<0. or dt>.63: return
	var at=hero.node.position+Vector3(marks[code].landing.projected[0],.027,marks[code].landing.projected[2])
	var v=clampf(dt/.54,0.,1.)
	var wave=1.68*sqrt(v)
	var f=pow(1.-v,1.55)
	if v<.84:
		for j in 14:
			var ang=2.4*j
			var r=wave*(.8+.26*cos(2.*j))
			var cloud=project(at+Vector3(cos(ang)*r,v*.87,sin(ang)*r))
			glow(cloud,k*(16.+39.*v+9.*sin(j)),Color("e58348"),f*.24)
	for j in 14:
		var dir=Vector3(cos(j*2.4),0.,sin(j*2.4))
		var side=dir.cross(Vector3.UP)
		var extent=wave*(.53+.22*cos(j*37.))
		var pts=PackedVector2Array()
		for i in 6:
			pts.append(project(at+dir*extent*i*.2+side*extent*.069*sin(i*7.73+j)*sin(i*PI*.2)))
		stroke(pts,Color("270d16"),4.4*k,f)
		stroke(pts,hot,2.1*k,f)
		var life=.24+.24*fmod(j*.38,1.)
		var h=dt/life
		if h>=1.: continue
		var stone=project(at+dir*(.4+.7*absf(sin(j*4.2)))*h+Vector3.UP*4.*h*(1.-h)*(.2+.24*fmod(j*.31,1.)))
		var side2=Vector2.from_angle(j*2.4+h*5.)*k*(3.+j%6)*(1.-h*h)
		var n=side2.orthogonal()
		overlay.draw_primitive([stone-side2,stone+n,stone+side2*1.35,stone-n],[Color("260f12"),Color("ed5b17"),Color("422323"),Color("b53b18")],[])
	wheel(at,wave,8,dt*.7,hot,5.7*k,f*.86)
	wheel(at,wave*.995,8,dt*.7,steel,1.9*k,f)
	wheel(at,wave*.75,6,-dt,hot,2.*k,f*.6)
	glow(project(at),106*k,hot,f*.72)
	shine(project(launch),k*40.,steel,exp(-dt*17.))
	spark(at,3,dt,Color("ffba43"),43,4.1)

func zigzag(from,to,r,seed_id,n):
	var pts=PackedVector2Array([from,to])
	for i in n:
		var newer=PackedVector2Array([from])
		for j in pts.size()-1:
			var x=pts[j].lerp(pts[j+1],.47)
			var offset=sin(j*17.1+seed_id*47.23+i*5.42)
			newer.append(x+pts[j].direction_to(pts[j+1]).orthogonal()*r*offset)
			newer.append(pts[j+1])
		r*=.53
		pts=newer
	return pts

func beam(pts,c,k,a):
	stroke(pts,c,17.*k,a*.12)
	stroke(pts,c,7.4*k,a*.41)
	stroke(pts,Color("a5deff"),3.6*k,a*.93)
	stroke(pts,Color("f1faff"),1.65*k,a)

func storm():
	var k=scale_px/168.
	var charge=smoothstep(-.56,-.08,dt)*(1.-smoothstep(.18,.42,dt))
	var lilac=Color("7952ff")
	var electric=Color("55bfff")
	if charge>.01:
		glow(spot,84*k,accent,charge*.61)
		for j in 5:
			var axis=Vector2.from_angle(t*7.+j*1.257)
			var q=spot+axis*k*(32.+25.*sin(t*13.+j*2.4))
			beam(zigzag(spot,q,k*13.,floorf(t*18.)+j,4),lilac,.43*k,charge*.84)
			glow(q,10*k,electric,charge)
		shine(spot,k*28.,Color("b2ffff"),charge)
	if dt<0.: return
	var hit=project(target)
	var power=exp(-dt*11.)+exp(-absf(dt-.165)*25.)
	var a=clampf(1.47*power,0,1)
	var seed_id=5 if dt<.125 else 19
	if a>.035:
		var len2=spot.distance_to(hit)
		var mainray=zigzag(spot,hit,len2*.118,seed_id,6)
		for j in range(1,64): mainray[j]+=Vector2.DOWN*2.8*sin(t*73.+j*.69)
		for i in [6,10,17,23,31,42,49,50,55]:
			var start=mainray[i]
			var end=start+Vector2(44.+23.*sin(i*1.75),(-1 if i%2==0 else 1)*(24.+42.*absf(sin(i*9.))))*k
			var branch=zigzag(start,end,15.*k,i+floorf(dt*14.),4)
			beam(branch,accent,k*.38,a*.83)
			for m in [6,11]: stroke(zigzag(branch[m],branch[m]+Vector2(19.,signf(end.y-start.y)*14.)*k,k*5.,m,3),electric,.9*k,a*.86)
		beam(mainray,lilac,k*1.19,a)
		glow(hit,118*k,lilac,.79*a)
		shine(hit,k*46.,Color("9ffaff"),a)
		for j in 5:
			var q=hit+Vector2.from_angle(j*2.4+dt*2.)*k*(45.+25.*absf(cos(j*5.)))
			beam(zigzag(hit,q,k*14.,j+seed_id,4),electric,k*.45,a*.92)
	spark(target,2,dt,Color("a4dbff"),25,4.)
	spark(target,6,dt-.16,Color("cdacff"),17,3.)

func souls():
	var jade=Color("24fbc6")
	var cold=Color("c1ffec")
	var k=scale_px/168.
	var charge=smoothstep(-.58,-.1,dt)*(1.-smoothstep(.42,.74,dt))
	glow(spot,81.*k,jade,charge*.63)
	if charge>.01:
		for i in 7:
			var v=Vector2.from_angle(i*2.4+dt*4.)
			var q=spot+v*Vector2(43,26)*k*charge
			glow(q,10*k,jade,charge*.79)
			shine(q,6*k,cold,.72*charge)
	if dt<-.05 or dt>.91: return
	var a=smoothstep(-.05,.09,dt)*(1.-smoothstep(.51,.86,dt))
	var travel=smoothstep(-.05,.21,dt)
	var pull=smoothstep(.34,.81,dt)
	var end=project(target)
	var pathdir=spot.direction_to(end)
	for j in 3:
		var pts=PackedVector2Array()
		for i in 42:
			var f=i/41.*travel
			var wiggle=sin(PI*f)*(sin(f*(6.2+j*1.65)-dt*(7.+j*3.)+TAU*j/3.)*(62.-pull*31.)+cos(f*15.+j*5.-dt*7.)*11.-18.*cos(j*4.))*k
			var p=spot.lerp(end,f)+pathdir.orthogonal()*wiggle+pathdir*37.*sin(PI*f)*sin(dt*8.+f*9.+j)
			pts.append(p)
		stroke(pts,Color("049b8a"),k*16.,a*.071)
		ribbon(pts,k*(11.-j*2.),Color("071427"),a*.74)
		ribbon(pts,k*(6.-j*1.3),Color("05746b"),a)
		ribbon(pts,k*(2.45-.44*j),jade,a)
		for m in 6:
			var u=fposmod(.165*m-dt*.96+.07*j,1.)
			var x=pts[roundi(41*u)]
			glow(x,11*k,jade,a*.81)
			overlay.draw_circle(x,k*(1.+1.57*absf(sin(m*1.4+dt*16.))),Color(cold,a*.8),true,-1.,true)
		var head=pts[roundi((1.-pull)*41)]
		glow(head,k*33,jade,a*.82)
		shine(head,k*13,cold,a*.92)
	if dt<.17: return
	var rise=smoothstep(.17,.43,dt)
	var r=(.66-.29*pull)
	var center=guard.node.position
	for j in 2:
		var prev
		for i in 86:
			var f=i/85.*rise
			var angle=PI*j+t*6.+f*TAU*1.57+.36*sin(f*9.+t*4.)
			var ring=r*(.99+.19*sin(f*7.1+t*8.+j))
			var offset=Vector3(cos(angle)*ring,f*1.97+.16*sin(angle*2.1)+.08,sin(angle)*ring)
			var p=project(center+offset)
			var front=offset.dot(camera.basis.z)
			var visible_part=front>-.04 or absf(offset.dot(camera.basis.x))>.36
			if i>0 and visible_part:
				var opacity=a*clampf(.67+front,.19,.95)
				overlay.draw_line(prev,p,Color("061427",opacity*.83),7.8*k,true)
				overlay.draw_line(prev,p,Color(jade,opacity),2.37*k,true)
				if i%13==0: glow(p,k*16.,jade,opacity*.81)
			prev=p
	glow(end,k*97,jade,a*.33)
	wheel(center,.73*rise,5,t*1.73,jade,k*1.78,a*.62)
	for i in 17:
		var f=fmod(i*.618+dt,1.)
		var p=project(center+Vector3(cos(i*2.4)*r,2.28*f,sin(i*2.4)*r))
		glow(p,9.*k,jade,a*.66)
		shine(p,k*4.,cold,a*.79)

func paint():
	if not hero or spot==null: return
	if raw: return
	for i in 56:
		var f=fposmod(.067*t+.618*i,1.)
		var p=Vector2(640.+610.*sin(i*3.45)+12.*sin(i*7.+t*1.4),660.-f*643.)
		var alpha=sin(PI*f)*(.22+.13*cos(i*11.+t*3.))
		var c=accent if i%3==0 else Color("ffbe69")
		glow(p,4.+i%6,c,alpha)
		overlay.draw_line(p,p+Vector2(.45,-1.8),Color(c,alpha*1.54),1.17,true)
	match code:
		"O84": axe()
		"O15": storm()
		"U84": souls()

func main():
	setup()
	await process_frame
	for i in 3:
		cast(i)
		for take in (["before"] if mode=="before" else ["hero","high","original"]):
			if not mode in ["film","keys",take]: continue
			raw=take in ["original","before"]
			wide=take=="high"
			update_camera()
			var frames=roundi(meta[code].seconds.Attack*60.)
			var folder=path+code+"_"+take+"/"
			DirAccess.make_dir_recursive_absolute(folder)
			for j in frames:
				if mode=="keys" and not j in [27,38,43,45,47,48,52,60,71]:continue
				present(j/60.)
				await RenderingServer.frame_post_draw
				if j==0: await RenderingServer.frame_post_draw
				var image=root.get_texture().get_image()
				if image.save_jpg(folder+"%04d.jpg"%j,.982)!=OK:
					push_error("Frame write failed")
					quit(2)
					return
				if take=="hero" and j==[52,48,71][i]: image.save_png(path+code+"-key.png")
			print(code," / ",take," / ",frames)
	quit()
