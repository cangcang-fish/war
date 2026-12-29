extends MultiMeshInstance3D
# A single batch of depth-tested strips. The path is wound in world space,
# so the far half disappears behind the victim and never covers its face.
const Style=preload("strike_style.gd")
const LIMIT=192
const STEPS=38
enum {VINE,SCARLET,SOUL,HEX,WATER,SPLIT}
const COLORS=[Color("a9ee49"),Color("ff214b"),Color("4dfaca"),Color("c791ff"),Color("67deff"),Color("ff9137")]
var active=[]
var models

func setup(view):
	models=view.models
	var tool=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in STEPS+1:
		for side in 2:
			tool.set_uv(Vector2(i/float(STEPS),float(side)))
			tool.add_vertex(Vector3(i/float(STEPS),side,0.))
		if i>0:
			var idx=i*2
			for offset in [-2,-1,0,0,-1,1]: tool.add_index(idx+offset)
	var batch=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_colors=true
	batch.use_custom_data=true
	batch.instance_count=LIMIT
	batch.mesh=tool.commit()
	batch.visible_instance_count=0
	multimesh=batch
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin=2.
	var mat=ShaderMaterial.new()
	mat.shader=preload("spell_weave.gdshader")
	material_override=mat

func clear():
	active.clear()
	multimesh.visible_instance_count=0

func bind_hit(victim,point:Vector2,height:float,born:float,tag:int,kind:int,route:String,power:float,busy:bool):
	var type=-1
	if route in ["M07","U1","U6","UK","UA","E6"]: type=HEX
	elif kind==Style.LEAF: type=VINE
	elif kind==Style.BLOOD: type=SCARLET
	elif kind==Style.SOUL: type=SOUL
	elif kind==Style.TIDE: type=WATER
	if type<0: return
	var strong=route in ["M05","M09","M10"]
	var tall=clampf(victim.u.get("stature",1.),.81,2.45)
	var at=Vector3(point.x,maxf(.005,height-.107*tall) if victim.airborne else .005,point.y)
	var weight=clampf(power,.85,1.64)
	var size=Vector3(.09*tall,.19*tall,.013*weight)
	if type==VINE: size.z*=1.26
	if type==SCARLET: size.z*=1.17
	if type==SOUL: size.y*=1.31
	var count=2 if not busy and (strong or power>=1.28) else 1
	var life=.49 if strong else .38
	for i in count:
		# Only the id of the locked victim can follow a moving character.
		# On a lethal hit the last anchor is retained until the strand dies.
		var seed_angle=fposmod(tag*2.39996,TAU)+i*PI
		var tr=Transform3D(Basis.from_scale(size),at)
		_emit(tr,born+.019*i,life,seed_angle,type,victim.id if victim.hp>0 else -1)

func split(a:Vector2,b:Vector2,time:float,travel:float,tag:int,busy:bool):
	var delta=b-a
	var length=delta.length()
	if length<.01: return
	var n=clampi(ceili(length/.11),3,29)
	if busy: n=mini(n,17)
	var side=delta.normalized().orthogonal()
	for i in n:
		var u=(i+.5)/n
		var seed_angle=fposmod(i*2.399+tag*.52,TAU)
		var p=a+delta*u+side*sin(seed_angle*3.)*.042
		var height=.17+.21*(.5+.5*sin(i*13.31+tag))
		var basis=Basis(Vector3.UP,-delta.angle())*Basis.from_scale(Vector3(length/n,height,.11))
		_emit(Transform3D(basis,Vector3(p.x,.008,p.y)),time+travel*u,.31+.082*cos(i*6.91),seed_angle,SPLIT,-1)

func _emit(tr:Transform3D,t:float,life:float,key:float,type:int,id:int):
	if active.size()>=LIMIT: active.pop_front()
	active.append({tr=tr,t=t,life=life,key=key,type=type,id=id})

func present(seconds:float,soldiers):
	if active.is_empty(): return
	var count=0
	for i in range(active.size()-1,-1,-1):
		var strip=active[i]
		var u=(seconds-strip.t)/strip.life
		if u>=1.:
			active.remove_at(i)
			continue
		if u<0.: continue
		if strip.id>=0 and strip.id<soldiers.size():
			var soldier=soldiers[strip.id]
			if soldier.hp<=0: strip.id=-1
			else:
				var pos=models.displayed(soldier)
				strip.tr.origin.x=pos.x
				strip.tr.origin.z=pos.y
		multimesh.set_instance_transform(count,strip.tr)
		multimesh.set_instance_color(count,COLORS[strip.type])
		multimesh.set_instance_custom_data(count,Color(u,strip.key,strip.type,0.))
		count+=1
	multimesh.visible_instance_count=count
