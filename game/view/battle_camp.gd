extends Node3D
# One static draw for the outer landscape. The road and wall use their
# original meshes. Everything here is outside the eight by six board.
var st=SurfaceTool.new()
var rng=RandomNumberGenerator.new()
var beacons=[]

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

func tent(x,z,size,blue):
	var o=Vector3(x,-.015,z)
	var h=o+Vector3.UP*.46*size
	var ink=Color("375368" if blue else "783b32")
	var canvas=Color("bd8950")
	var ring=[]
	for j in 8:
		var a=TAU*j/8.+PI/8.
		ring.append(Vector3(cos(a),0,sin(a))*.35*size)
	for j in 8:
		var a=ring[j]
		var b=ring[(j+1)%8]
		var low=o+a
		var high=o+a*.84+Vector3.UP*.24*size
		var other=o+b*.84+Vector3.UP*.24*size
		tri(high,h,other,canvas if j%2 else ink)
		var cloth=Color("241d25") if j==1 else ink.darkened(.20)
		tri(low,high,other,cloth)
		tri(low,other,o+b,cloth)
	tri(h,h+Vector3.UP*.105,h+Vector3(.154,.09,0),canvas)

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
		# Leave the center, spawn lanes, flight paths and all foot rings clear.
		for i in 9:
			var z=.17+i*.69
			tent(rim+sign_x*(.75+.77*(i%2)),z,rng.randf_range(.70,1.19),side==0)
		for i in 34:
			var z=rng.randf_range(-1.25,7.55)
			var x=rim+sign_x*rng.randf_range(1.92,3.48)
			var tall=rng.randf_range(.53,1.95)
			for k in 3:
				bank(Vector3(x,.03+tall*k*.22,z),(.33-.07*k)*tall,.52*tall,6,Color("1e3435"),.012)
		for i in 3:
			beacons.append(Vector3(rim+sign_x*.41,.12,.49+i*2.32))
	for i in 14:
		var x=-1.08+i*.78
		if i%3==1: beacons.append(Vector3(x,.11,-.248))
		for j in 3:
			var at=Vector3(x+j*.15,.0,-.34-rng.randf()*.18)
			bank(at,.066,.19+rng.randf_range(.0,.13),5,Color("614731"),-.049)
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
