extends RefCounted
# One vertex-colour batch per layer, with real flat normals for every facet.
# Positions in the artwork's horizontal plane are (x, z) in Godot.
var vertices=PackedVector3Array()
var normals=PackedVector3Array()
var colors=PackedColorArray()

func triangle(a:Vector3,b:Vector3,c:Vector3,tint:Color):
	gradient(a,b,c,tint,tint,tint)

func gradient(a:Vector3,b:Vector3,c:Vector3,ca:Color,cb:Color,cc:Color):
	var n=(c-a).cross(b-a)
	if n.length_squared()<.000001: return
	n=n.normalized()
	vertices.append(a)
	vertices.append(b)
	vertices.append(c)
	normals.append(n)
	normals.append(n)
	normals.append(n)
	colors.append(ca)
	colors.append(cb)
	colors.append(cc)

func quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,tint:Color):
	triangle(a,b,c,tint)
	triangle(c,d,a,tint)

func cap(loop:PackedVector3Array,tint:Color):
	for i in range(2,loop.size()): triangle(loop[0],loop[i-1],loop[i],tint)

func join_rings(low:PackedVector3Array,high:PackedVector3Array,tint):
	for i in low.size():
		var j=(i+1)%low.size()
		quad(low[i],low[j],high[j],high[i],tint[i%tint.size()] if tint is Array else tint)

func cone(p:Vector2,y:float,r:float,tip:float,h:float,tint:Color,sides:int=8,angle:float=0):
	var low=PackedVector3Array()
	var high=PackedVector3Array()
	for i in sides:
		var v=Vector2.from_angle(angle+TAU*i/sides)
		low.append(Vector3(p.x+v.x*r,y,p.y+v.y*r))
		if tip>0: high.append(Vector3(p.x+v.x*tip,y+h,p.y+v.y*tip))
	if tip>0:
		join_rings(low,high,tint)
		cap(high,tint)
	else:
		var apex=Vector3(p.x,y+h,p.y)
		for i in sides: triangle(low[i],low[(i+1)%sides],apex,tint)

func box(p:Vector2,y:float,width:float,depth:float,h:float,tint:Color,angle:float=0):
	var u=Vector2.from_angle(angle)
	var v=Vector2(-u.y,u.x)*(depth*.5)
	u*=width*.5
	var low=PackedVector3Array()
	var high=PackedVector3Array()
	for q in [p+u+v,p-u+v,p-u-v,p+u-v]:
		low.append(Vector3(q.x,y,q.y))
		high.append(Vector3(q.x,y+h,q.y))
	join_rings(low,high,tint)
	cap(high,tint)

func commit(material:Material)->ArrayMesh:
	var mesh=ArrayMesh.new()
	if not vertices.is_empty():
		var arrays=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=vertices
		arrays[Mesh.ARRAY_NORMAL]=normals
		arrays[Mesh.ARRAY_COLOR]=colors
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		mesh.surface_set_material(0,material)
		vertices=PackedVector3Array()
		normals=PackedVector3Array()
		colors=PackedColorArray()
	return mesh
