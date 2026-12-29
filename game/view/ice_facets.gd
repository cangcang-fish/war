extends MultiMeshInstance3D

# Broken quartz with an uneven shoulder and a sheared point. One surface,
# independent delayed growth and collapse at the sampled victim position.
const LIMIT=224
var shards=[]
var material=ShaderMaterial.new()

func _ready():
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh=MultiMesh.new()
	mesh.transform_format=MultiMesh.TRANSFORM_3D
	mesh.use_custom_data=true
	mesh.instance_count=LIMIT
	mesh.visible_instance_count=0
	mesh.mesh=_quartz()
	multimesh=mesh
	material.shader=preload("ice_facets.gdshader")
	material_override=material

func _quartz():
	var tool=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foot=[]
	var rim=[]
	var tip=Vector3(.38,1.,-.41)
	for j in 5:
		var f=Vector2.from_angle(j*TAU/5.+.22*sin(7.7*j))
		foot.append(Vector3(f.x*.62,-.15,f.y*.72))
		var r=f.rotated(.32)*(.81+.17*cos(j*2.7))
		rim.append(Vector3(r.x,.43+.17*sin(3.7*j),r.y))
	for i in 5:
		var j=(i+1)%5
		for tri in [[rim[i],rim[j],tip],[foot[i],rim[j],rim[i]],[foot[i],foot[j],rim[j]],[foot[j],foot[i],Vector3(0.,-.15,0.)]]:
			var normal=(tri[2]-tri[0]).cross(tri[1]-tri[0]).normalized()
			for n in 3:
				tool.set_normal(normal)
				tool.set_color([Color.RED,Color.GREEN,Color.BLUE][n])
				tool.add_vertex(tri[n])
	return tool.commit()

func clear():
	shards.clear()
	multimesh.visible_instance_count=0

func emit(at:Vector3,t:float,key:float,power:float,big:bool,rain:bool,air:bool):
	var count=4 if big else 2
	for i in count:
		if shards.size()>=LIMIT: shards.pop_front()
		var r=.5+.5*sin(key*3.31+i*17.1)
		var v=.5+.5*cos(key*5.73+i*9.81)
		var a=key*2.32+i*2.4+.54*v
		var dir=Vector3(cos(a),0.,sin(a))
		var origin=at+dir*(.046+.069*r if big else .047)
		if not air: origin.y=.006
		var main=i==0
		var h=(.214 if big else .092)*sqrt(power)*(.86+.28*v if main else .31+.49*r)
		var width=h*(.116+.109*v)
		var lean=(.18+.39*r if main else .39+.89*v)
		var when=t+(0. if main else .022+.058*v)
		var life=(.36+.17*r if big else .19+.074*r)
		shards.append({at=origin,dir=dir,spin=key+i,tilt=lean,w=width,h=h,t=when,life=life,fall=rain and main,
			pivot=dir.cross(Vector3.UP),air=air})

func present(clock:float):
	if shards.is_empty(): return
	var n=0
	for i in range(shards.size()-1,-1,-1):
		var s=shards[i]
		var elapsed=clock-s.t
		var u=elapsed/s.life
		if u>=1.:
			shards.remove_at(i)
			continue
		var pos=s.at
		var tilt=s.tilt
		var twist=s.spin
		var height=s.h
		var width=s.w
		if u<0.:
			if not s.fall or elapsed<-.134: continue
			var flight=1.+elapsed/.134
			pos+=Vector3(.37,1.01,0.)*(1.-flight*flight)
			tilt=.11
			twist+=flight*2.2
			width*=.67
			height*=.98
		else:
			var rise=smoothstep(-.024,.205,u)
			var fracture=smoothstep(.36,.97,u)
			tilt*=rise*(.83+.44*fracture)
			twist+=fracture*1.35
			pos+=s.dir*fracture*.072
			if s.air: pos.y-=.14*fracture
			height*=rise*(1.-smoothstep(.46,1.,u))
			width*=sqrt(rise)*(1.-smoothstep(.7,1.,u))
		if height<.004 or width<.001: continue
		var basis=Basis(s.pivot,-tilt)*Basis(Vector3.UP,twist)*Basis.from_scale(Vector3(width,height,width))
		multimesh.set_instance_transform(n,Transform3D(basis,pos))
		multimesh.set_instance_custom_data(n,Color(u,s.spin,s.h,0.))
		n+=1
	multimesh.visible_instance_count=n
