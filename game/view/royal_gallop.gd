extends RefCounted

# Bake the gait once per combined rig. The body travels along +X. A support
# foot moves backwards at one stride per cycle until it leaves the ground.
const FRAMES=48
const PERIOD=.36
const STRIDE={"HK":2.96,"OK":2.54,"EK":3.12,"UK":3.06}
const NECK={"HK":"HorseNeck","OK":"Head","EK":"Neck","UK":"HorseNeck"}
static var clips={}

var clip=Animation.new()
var prefix:String
var tracks={}
var time:float

func install(code:String,player:AnimationPlayer):
	if not clips.has(code):
		var root=player.get_node(player.root_node)
		var rig:Skeleton3D=root.find_children("*","Skeleton3D",true,false)[0]
		prefix=str(root.get_path_to(rig))+":"
		_bake(code,rig)
		clips[code]=clip
	var library=AnimationLibrary.new()
	library.add_animation("Gallop",clips[code])
	player.add_animation_library("March",library)

func _key(bone:String,value):
	var type=Animation.TYPE_POSITION_3D if value is Vector3 else Animation.TYPE_ROTATION_3D
	var path=prefix+bone
	var id=path+str(type)
	if not tracks.has(id):
		var index=clip.add_track(type)
		clip.track_set_path(index,NodePath(path))
		tracks[id]=index
	clip.track_insert_key(tracks[id],time,value)

func _bake(code:String,rig:Skeleton3D):
	clip.length=PERIOD
	clip.loop_mode=Animation.LOOP_LINEAR
	var neck=NECK[code]
	var root=rig.get_bone_parent(rig.find_bone(neck))
	var base=rig.get_bone_rest(root).origin
	var wolf=code=="OK"
	var stag=code=="EK"
	var lift=.143 if stag else (.079 if wolf else .108)
	var legs=[]
	for joint in rig.get_bone_children(root):
		var shin=rig.get_bone_children(joint)
		if shin.size()!=1 or rig.get_bone_name(joint)=="Socket_Saddle": continue
		var foot=rig.get_bone_children(shin[0])[0]
		var a=rig.get_bone_rest(joint).origin
		var b=rig.get_bone_rest(shin[0]).origin
		var c=rig.get_bone_rest(foot).origin
		# Hind pair pushes off first, then the fore pair takes the weight.
		# The wolf bounds with closer contacts and the stag stays airborne longer.
		var contact=(.35 if wolf else .39) if a.x>0. else 0.
		if a.z>0.: contact+=.063 if wolf or stag else .105
		legs.append([rig.get_bone_name(joint),rig.get_bone_name(shin[0]),
			rig.get_bone_name(foot),a,b,c,contact])
	for frame in FRAMES+1:
		time=PERIOD*frame/FRAMES
		var phase=float(frame%FRAMES)/FRAMES
		var q=TAU*phase
		var rise=lift*cos(q-TAU*.855)-.015
		var pitch=(.126 if stag else .098)*cos(q-TAU*.135)
		_key(rig.get_bone_name(root),base+Vector3.UP*rise)
		_key(rig.get_bone_name(root),Quaternion(Vector3.BACK,pitch))
		_key(neck,Quaternion(Vector3.BACK,-.09+.088*sin(q-.4)-pitch*.55))
		_key("Rider_Spine",Quaternion(Vector3.BACK,(-.35 if wolf else -.285)-pitch*.7+.052*sin(q)))
		_key("Rider_Head",Quaternion(Vector3.BACK,.206-.035*sin(q)))
		_key("Rider_Mantle",Quaternion(Vector3.BACK,-.29+.13*sin(q-1.3)))
		_key("Tail",Quaternion(Vector3.UP,.13*sin(q-1.))*Quaternion(Vector3.BACK,-.28+.12*sin(q+.35)))
		for leg in legs:
			_leg(leg,fposmod(phase-leg[6],1.),rise,pitch,STRIDE[code],.19 if stag else .228)

func _leg(leg:Array,t:float,rise:float,pitch:float,stride:float,stance:float):
	var a:Vector3=leg[3]
	var b:Vector3=leg[4]
	var c:Vector3=leg[5]
	var swing=maxf(0.,(t-stance)/(1.-stance))
	var fold=sin(PI*swing)
	var dx=stride*(stance*.5-t+smoothstep(0.,1.,swing))
	var dy=fold*(b.length()+c.length())*(.41 if a.x>0. else .355)
	var ankle=a+b+c+Vector3(dx,dy-rise,0.)
	var reach=ankle-a.rotated(Vector3.BACK,pitch)
	# Two-link knee solution in the sagittal plane, with opposite bends
	# for fore and hind legs. Keep the sole horizontal under load.
	var length=reach.length()
	var along=(length*length+b.length_squared()-c.length_squared())/(2.*length)
	var bend=sqrt(maxf(.0,b.length_squared()-along*along))
	var axis=reach/length
	var upper=axis*along+Vector3(-axis.y,axis.x,0.)*bend*signf(a.x)
	var lower=reach-upper
	var u=atan2(upper.y,upper.x)-atan2(b.y,b.x)
	var l=atan2(lower.y,lower.x)-atan2(c.y,c.x)
	_key(leg[0],Quaternion(Vector3.BACK,u-pitch))
	_key(leg[1],upper.rotated(Vector3.BACK,-u))
	_key(leg[1],Quaternion(Vector3.BACK,l-u))
	_key(leg[2],lower.rotated(Vector3.BACK,-l))
	_key(leg[2],Quaternion(Vector3.BACK,-l-.32*fold))
