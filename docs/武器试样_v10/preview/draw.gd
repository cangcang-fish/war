extends SceneTree
var w=ProjectSettings.globalize_path("res://../")
var out=w+"../../docs/武器试样_v10/"
var data=w+"../../模型交付/武器试样_v10/"
var originals=w+"release/game/models/"
var files={}
var codes=["E11","H11","U25","H84"]
var names=["林地弓手","剑盾民兵","霜冕大巫妖","雷霆火炮"]
var times=[.6665,.6,.86,.86]
var moments=[[34./60,.6665,.915],[.39,.6,.89],[.56,.86,1.25],[.78,.86,1.15]]
var scales=[1.40,1.13,1.35,1.29]
var shifts=[-62,-37,-53,0]
var pins=[]
var cam
var gold="e9c993"
var jade="74ddcd"
var white="eaf3fc"
var soft="a2b4c8"
var page
var ui
var cache={}
var card
var font=SystemFont.new()
func _initialize(): prepare.call_deferred()
func label(s,x,y,width,h,pt,col,align=1):
	var l=Label.new()
	l.text=s
	l.position=Vector2(x,y)
	l.size=Vector2(width,h)
	l.add_theme_font_override("font",font)
	l.add_theme_font_size_override("font_size",pt)
	l.add_theme_color_override("font_color",Color(col))
	l.horizontal_alignment=align
	l.vertical_alignment=1
	ui.add_child(l)
	return l
func line(x,y,width,height,col):
	var r=ColorRect.new()
	r.color=Color(col)
	r.position=Vector2(x,y);r.size=Vector2(width,height)
	ui.add_child(r)
	return r
func plane(x,y,width,height,current):
	var n=MeshInstance3D.new()
	n.mesh=QuadMesh.new()
	n.mesh.size=Vector2(width,height)*.01
	n.position=Vector3((x-720)*.01,(450-y)*.01,-4.)
	n.material_override=card
	n.set_instance_shader_parameter("new_pose", float(current))
	page.add_child(n)
	line(x-width/2,y-height/2,width,2,jade if current else "6a7580")
func actor(code,version,x,baseline,heading,elevation,sz):
	var id=code+str(version)
	if not cache.has(id):
		var doc=GLTFDocument.new()
		var state=GLTFState.new()
		state.bake_fps=60.
		var err=doc.append_from_file(files[code][version],state)
		if err:push_error(files[code][version]);quit(1)
		var model=doc.generate_scene(state)
		for o in model.find_children("*","MeshInstance3D",true,false):
			for surface in o.mesh.get_surface_count():
				var mat=o.get_active_material(surface)
				if mat is BaseMaterial3D:mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_NEAREST
		cache[id]=model
	var ob=cache[id].duplicate()
	page.add_child(ob)
	ob.position=Vector3((x-720)*.01,(450-baseline)*.01,0)
	ob.basis=Basis(Vector3.RIGHT,deg_to_rad(elevation))*Basis(Vector3.UP,deg_to_rad(heading))*Basis.from_scale(Vector3.ONE*sz)
	var player=ob.find_child("AnimationPlayer",true,false)
	player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	return player
func pose(p,clip,t):
	if p.current_animation!=clip:p.play(clip)
	p.seek(t,true)
func clear_sheet():
	if page:page.free()
	page=Node3D.new();root.add_child(page)
	ui=CanvasLayer.new();page.add_child(ui)
	line(0,0,1440,4,gold)
func snap(name):
	for j in 3: await RenderingServer.frame_post_draw
	var img=root.get_texture().get_image()
	img.save_png(out+name+".png")
	print(name," ",img.get_size())


func socket(p,i,v,key):
	var ob=p.get_node(p.root_node)
	var sk=ob.find_children("*","Skeleton3D",true,false)[0]
	var spec=pins[v][codes[i]][key]
	var a=spec.offset
	return sk.global_transform*sk.get_bone_global_pose(sk.find_bone(spec.bone))*Vector3(a[0],a[1],a[2])
func pin(pt,col,desc,r):
	var xy=cam.unproject_position(pt)
	var side=1 if desc=="盾心" else -1
	var path=Line2D.new()
	path.width=2;path.default_color=Color(col);path.antialiased=true
	for j in 25:path.add_point(xy+Vector2.from_angle(TAU*j/24.)*9)
	ui.add_child(path)
	var end=xy+Vector2(18*side,-94 if r<0 else 86)
	var lead=Line2D.new()
	lead.points=PackedVector2Array([xy+Vector2(7*side,-7),end,end+Vector2(20*side,0)])
	lead.width=1.7;lead.default_color=Color(col);lead.antialiased=true;ui.add_child(lead)
	label(desc,end.x+(22 if side>0 else -81),end.y-16,59,32,18,col,0 if side>0 else 2)
func header(s,note):
	clear_sheet()
	label(s,38,13,700,56,31,gold,0)
	label(note,628,17,775,46,20,soft,2)
	line(40,81,1360,1,"34455a")
func segment(a,b,r,col):
	var ob=MeshInstance3D.new()
	ob.mesh=CylinderMesh.new()
	ob.mesh.top_radius=r;ob.mesh.bottom_radius=r
	ob.mesh.radial_segments=6;ob.mesh.height=a.distance_to(b)
	ob.position=(a+b)*.5
	ob.quaternion=Quaternion(Vector3.UP,(b-a).normalized())
	ob.material_override=StandardMaterial3D.new()
	ob.material_override.albedo_color=Color(col)
	page.add_child(ob)
func arrow(p,sz):
	var tail=socket(p,0,0,"release")
	var aim=(socket(p,0,0,"arrow_rest")-tail).normalized()*sz
	segment(tail,tail+aim*.96,.013*sz,"b88854")
	segment(tail+aim*.02,tail+aim*.14,.027*sz,"d5c9a0")
	segment(tail+aim*.96,tail+aim*1.047,.029*sz,"8e9fb3")
	page.get_child(-1).mesh.top_radius=0.
func audit(p,i):
	var ob=p.get_node(p.root_node)
	for k in pins[0][codes[i]]:
		var spec=pins[0][codes[i]][k]
		if not spec.has("at_release"):continue
		var a=spec.at_release
		var pt=ob.global_transform.affine_inverse()*socket(p,i,0,k)
		print(codes[i]," ",k," delta ",pt.distance_to(Vector3(a[0],a[1],a[2])))
func board(i):
	header(codes[i]+"    "+names[i]+"     /     动作对照","56°    ·    正交俯视      /      同机位     同时刻       •       V10")
	var release
	for j in 3:
		var x=264+j*456
		label(["蓄力","出手","收势"][j],x-197,90,126,38,21,gold,0)
		label("%.4f s"%moments[i][j],x+33,90,164,38,18,soft,2)
		for v in 2:
			var y=301+348*v
			plane(x,y,443,332,v==1)
			var p=actor(codes[i],v,x+shifts[i],y+[73,59,66,54][i],19 if i==3 else 0,56,scales[i])
			pose(p,"Attack",moments[i][j])
			if v==1 and j==1:release=p
			if i==0 and v==1 and j<=1:arrow(p,scales[i])
			label("V10" if v else "05.18",x-205,y-161,90,34,17,jade if v else soft,0)
	for j in 2:await RenderingServer.frame_post_draw
	audit(release,i)
	label(["弓弦随指拉满    /    弓梢回弹    /    下排箭杆仅作挂点示意","浅金盾沿与深色木胎分层    /    提盾护身    /    右手沿外侧落剑","霜冠与杖头分离    /    晶心和外缘可独立受光    /    无发光烘焙","炮膛压暗    /    炮管沿膛线后坐    /    炮架与轮轴固定    /    外部偏航 19°"][i],42,830,1290,49,20,white,0)
	await snap(codes[i])
func contacts():
	header("出手与受击位置","V10     /     56°      ·      攻击时刻定位")
	for i in 4:
		var x=207+342*i
		plane(x,461,332,688,true)
		var p=actor(codes[i],1,x+shifts[i]*.83,527,19 if i==3 else 0,56,[1.32,0.87,1.04,.99][i])
		pose(p,"Attack",times[i])
		label(codes[i]+"    "+names[i],x-161,137,322,48,23,white)
		label(["Nock","Sword","IceScepter","Barrel"][i],x-152,696,304,32,19,gold)
		label("Carriage" if i==3 else "Spine",x-152,734,304,32,19,jade)
		pin(socket(p,i,0,"chest"),jade,"受击",-1)
		pin(socket(p,i,0,"release"),gold,["搭箭","刃尖","晶心","炮口"][i],1)
		if i==1:pin(socket(p,i,0,"shield"),"d0c3ff","盾心",-1)
	label("仅标示程序挂点     /     不含打击反馈或发射特效",42,830,1240,50,20,soft,0)
	await snap("anchors")
func lineup():
	header("方阵    /    全场比例取样","V10     ·     56°     /     14 × 4     /     每组末排居中")
	for i in 4:
		var x=381+i%2*676
		var y=278+int(i/2)*364
		plane(x,y,664,348,true)
		label(codes[i]+"   "+names[i],x-303,y-155,421,42,21,white,0)
		for col in 4:
			var count=4 if col<3 else 2
			for row in count:
				var p=actor(codes[i],1,x+(1.5-col)*85,y+54+(row-(count-1)*.5)*62,19 if i==3 else 0,56,[.32,.32,.33,.28][i])
				pose(p,"Attack",times[i]-.012*col)
	label("实际尺寸查看   /   静态摆拍，未加入程序弹道与命中特效",42,826,1280,53,19,soft,0)
	await snap("formation")
func movie():
	header("四兵种    /    出手与回收","V10      ·      56°     /     0.5 × 慢放     /     出手时刻对齐")
	var ps=[]
	var labels=[]
	for i in 4:
		var x=381+i%2*676
		var y=275+int(i/2)*361
		plane(x,y,664,348,true)
		label(codes[i],x-305,y-156,110,42,26,gold,0)
		label(names[i],x-305,y-112,180,40,20,white,0)
		var p=actor(codes[i],1,x+shifts[i]+41,y+[88,59,63,54][i],19 if i==3 else 0,56,[1.46,1.18,1.4,1.38][i])
		ps.append(p)
		labels.append(label("",x+166,y+110,140,43,19,soft,2))
	label("单次攻击    /    弓箭仅示意离弦前定位    /    未加入程序打击特效",42,822,1250,54,20,soft,0)
	line(39,885,1360,4,"283948")
	var bar=line(39,885,1,4,jade)
	line(39+1360*54/129.,880,3,14,gold)
	var dir=w+"animation/"
	DirAccess.make_dir_recursive_absolute(dir)
	for f in 130:
		var dt=(f-54)/60.
		bar.size.x=1360.*f/129.
		for i in 4:
			var t=clampf(times[i]+dt,0.,ps[i].get_animation("Attack").length)
			pose(ps[i],"Attack",t)
			labels[i].text="%.4f s"%t
			labels[i].add_theme_color_override("font_color",Color(gold if abs(dt)<.045 else soft))
		var stamp=page.get_child_count()
		if f<=54:arrow(ps[0],1.46)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(dir+"%03d.jpg"%f,.975)
		while page.get_child_count()>stamp:page.get_child(-1).free()
func recoil():
	header("H84    雷霆火炮    /    炮管复位","外部偏航  19°      ·      56° 俯视      /      原位固定机架")
	for j in 3:
		var x=264+j*456
		plane(x,458,443,624,true)
		var p=actor("H84",1,x,510,19,56,1.49)
		var at=[.86,59./60,87./60][j]
		pose(p,"Attack",at)
		label(["出膛","后坐最远","复位"][j],x-200,178,400,44,25,white)
		label("%.4f s"%at,x-200,690,400,42,20,soft)
		var barrel=cam.unproject_position(socket(p,3,0,"release"))
		line(x+199.5,277,1,295,"908568")
		line(barrel.x-2,273,4,30,gold)
		line(x-36,646,80,2,jade)
	label("金色短线为当前炮口横坐标    /    冷色短线为轮轴参照    /    仅炮管沿炮膛方向后坐",42,814,1330,58,20,white,0)
	await snap("recoil")
func stills():
	DirAccess.make_dir_recursive_absolute(out+"frames")
	for n in root.get_children():
		if n is DirectionalLight3D and n.light_energy>1:
			n.shadow_enabled=true
			n.directional_shadow_max_distance=22
			n.shadow_bias=.18
			n.shadow_normal_bias=1.8
			n.shadow_blur=1.5
			n.shadow_opacity=.72
	var floor_mat=ShaderMaterial.new()
	floor_mat.shader=Shader.new()
	floor_mat.shader.code="""shader_type spatial;
		void fragment(){
			vec2 q=UV*21.;
			vec2 cell=floor(q);
			float h=fract(sin(dot(cell,vec2(13.,79.)))*1873.);
			float e=smoothstep(.47,.50,max(abs(fract(q.x)-.5),abs(fract(q.y)-.5)));
			float v=1.-smoothstep(.02,.28,distance(UV,vec2(.50)));
			ALBEDO=mix(vec3(.021,.026,.036),vec3(.106,.108,.115),v)*(.91+.09*h-.12*e);
			ROUGHNESS=1.;
		}"""
	for i in 4:
		for j in 3:
			clear_sheet()
			ui.visible=false
			var ground=MeshInstance3D.new()
			ground.mesh=PlaneMesh.new();ground.mesh.size=Vector2(43,43)
			ground.rotation_degrees.x=56.
			ground.position.y=-1.45
			ground.material_override=floor_mat
			ground.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			page.add_child(ground)
			var sz=[3.46,3.28,3.56,3.71][i]
			var p=actor(codes[i],1,720+[-148,-85,-120,0][i],595,19 if i==3 else 0,56,sz)
			pose(p,"Attack",moments[i][j])
			if i==0 and j<=1:arrow(p,sz)
			await snap("frames/"+codes[i]+"-"+["01-windup","02-release","03-recovery"][j])
func prepare():
	font.font_names=PackedStringArray(["Microsoft YaHei","SimHei"])
	cam=Camera3D.new()
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=9.;cam.position=Vector3(0,0,10)
	root.add_child(cam)
	var env=Environment.new()
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("d3ddff")
	env.ambient_light_energy=.69
	cam.environment=env
	for turn in [-55,138]:
		var sun=DirectionalLight3D.new()
		sun.rotation_degrees=Vector3(-39,turn,0)
		sun.light_color=Color("fff0d0" if turn==-55 else "c6daff")
		sun.light_energy=1.36 if turn==-55 else .55
		root.add_child(sun)
	card=ShaderMaterial.new()
	card.shader=Shader.new()
	card.shader.code="""shader_type spatial;
		render_mode unshaded;
		instance uniform float new_pose=0.;
		void fragment(){
			float v=clamp(1.0-length((UV-vec2(.52,.46))*1.5),0.,1.);
			vec3 tint=mix(vec3(.24,.29,.37),vec3(.16,.32,.36),new_pose);
			float shadow=1.-smoothstep(.12,.45,length((UV-vec2(.50,.82))*vec2(1.1,5.6)));
			ALBEDO=mix(vec3(.085,.13,.19),tint,v)*(1.-.06*shadow);
		}"""


	if FileAccess.file_exists(w+"anchors.json"):
		out=w
		data=w
		originals=w+"../../game/models/"
	for c in codes:
		files[c]=[originals+c+".glb",data+c+"/"+c+".glb"]
	pins.append(JSON.parse_string(FileAccess.get_file_as_string(data+"anchors.json")))
	for i in 4:await board(i)
	await contacts()
	await lineup()
	await recoil()
	if OS.get_cmdline_user_args().has("film"):await movie()
	await stills()
	for n in cache.values():n.free()
	quit()
