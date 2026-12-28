extends Node3D
# One static draw for the outer landscape. The host kit owns the fort
# and the six tents on either flank. Everything here is outside the eight by six board.
var st=SurfaceTool.new()
var rng=RandomNumberGenerator.new()

func tri(a,b,c,tone):
	st.set_color(tone)
	for v in [a,b,c]: st.add_vertex(v)

func bank(at,r,h,n,tone,lean):
	var ring=[]
	for j in n:
		var a=TAU*j/n
		var d=r*rng.randf_range(.83,1.12)
		ring.append(at+Vector3(d*cos(a),0,d*sin(a)*.82))
	for j in n:
		var l=ring[j]
		var m=ring[(j+1)%n]
		tri(l,at+Vector3(lean,h,0),m,tone.lightened(rng.randf_range(.0,.075)))

func build():
	rng.seed=48877
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	# Irregular silhouettes and forest layers behind the ramparts.
	for j in 21:
		var x=-9.+1.21*j
		bank(Vector3(x,-1.4,-4.6-rng.randf()),2.13,2.47+1.46*rng.randf(),7,Color("3a4456"),rng.randf_range(-.65,.55))
	for j in 90:
		var x=rng.randf_range(-6.,14.)
		var z=rng.randf_range(-3.25,-1.61)
		var h=rng.randf_range(.56,1.92)
		for layer in 3:
			bank(Vector3(x,h*layer*.22,z),(.32-layer*.058)*h,h*.57,6,Color("233c3f").lightened(layer*.024),.023)
	for side in 2:
		var sign_x=1 if side else -1
		var rim=8. if side else 0.
		for i in 34:
			var z=rng.randf_range(-1.25,7.55)
			var x=rim+sign_x*rng.randf_range(1.92,3.48)
			var tall=rng.randf_range(.53,1.95)
			for k in 3:
				bank(Vector3(x,.03+tall*k*.22,z),(.33-.07*k)*tall,.52*tall,6,Color("1e3435"),.012)
	# Keep the warm treeline behind the stonework, even at the gate.
	for j in 47:
		var x=-4.+j*.36
		var z=rng.randf_range(-2.38,-1.62)
		var h=rng.randf_range(.64,1.52)
		var tint=Color(["6e4530","614431","5a392d","43513d","374737"][j%5])
		for k in 3:
			bank(Vector3(x,h*.205*k,z),(.36-.063*k)*h,h*.62,7,tint.lightened(.022*k),.043)
	# Frame the near bank with low roots and backlit undergrowth.
	for i in 148:
		var o=Vector3(rng.randf_range(-3.,11.),-.023,rng.randf_range(6.43,7.70))
		bank(o,rng.randf_range(.09,.35),rng.randf_range(.085,.27),6,Color("2b3030"),.02)
		for j in 4:
			var p=o+Vector3(rng.randf_range(-.19,.19),0,.036*j)
			tri(p,p+Vector3(rng.randf_range(-.17,.17),rng.randf_range(.13,.32),.02),p+Vector3(.063,0,.02),Color("635333" if j==3 else "343c28"))
	st.generate_normals()
	var mesh=MeshInstance3D.new()
	mesh.mesh=st.commit()
	var mat=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.roughness=.97
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mesh.material_override=mat
	mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)
	st.clear()
