extends Node3D
# One field standard per marching column. The pole is attached to the
# leading escort and the split fly ripples along the direction of travel.
const COLORS={"HK":"1456b9","OK":"b21e19","EK":"037151","UK":"6731ae"}

func _pole(height:float,radius:float,at:float,gold:bool):
	var piece=MeshInstance3D.new()
	var rod=CylinderMesh.new()
	rod.radial_segments=6
	rod.rings=1
	rod.height=height
	rod.top_radius=0. if gold else radius
	rod.bottom_radius=radius
	var metal=StandardMaterial3D.new()
	metal.albedo_color=Color("ffcf65" if gold else "714420")
	metal.metallic=.42
	rod.material=metal
	piece.mesh=rod
	piece.position.y=at
	add_child(piece)

var cloth=ShaderMaterial.new()

func sew(code:String):
	_pole(19.,.24,14.,false)
	_pole(2.2,.71,24.45,true)
	var banner=MeshInstance3D.new()
	var fabric=ImmediateMesh.new()
	cloth.shader=preload("march_banner.gdshader")
	cloth.set_shader_parameter("livery",Color(COLORS[code]))
	fabric.surface_begin(Mesh.PRIMITIVE_TRIANGLES,cloth)
	for x in 14:
		for y in 4:
			for offset in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
				var uv=(Vector2(x,y)+offset)/Vector2(14.,4.)
				var notch=3.8*(1.-absf(2.*uv.y-1.))*uv.x**4
				fabric.surface_set_uv(uv)
				fabric.surface_add_vertex(Vector3(-14.*uv.x+notch,22.9-7.1*uv.y,0.))
	fabric.surface_end()
	banner.mesh=fabric
	banner.extra_cull_margin=3.
	add_child(banner)
	rotation.z=.076
	hide()

func fly(at:Vector3,yaw:float,weight:float,seconds:float):
	visible=weight>.02
	if not visible: return
	position=at+Vector3.UP*(.35*sin(seconds*17.))
	rotation.y=yaw
	scale=Vector3.ONE*minf(1.,weight*1.65)
	cloth.set_shader_parameter("seconds",seconds)
