extends Node3D

# One shell can be in flight. The fuse and tail use battle time, including
# pause, fast forward and fractional ticks. No animation advances the sim.
var trail=MultiMesh.new()
var lamp=OmniLight3D.new()
const COUNT=24

func _ready():
	var ember=SphereMesh.new()
	ember.radius=1.
	ember.height=2.
	ember.radial_segments=10
	ember.rings=5
	var mat=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo=true
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	ember.material=mat
	var streak=MultiMeshInstance3D.new()
	trail.transform_format=MultiMesh.TRANSFORM_3D
	trail.use_colors=true
	trail.instance_count=COUNT
	trail.visible_instance_count=0
	trail.mesh=ember
	streak.multimesh=trail
	streak.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(streak)
	add_child(lamp)
	lamp.light_color=Color("ff8837")
	lamp.omni_range=1.19
	hide()

func _arc(start:Vector3,end:Vector3,u:float,height:float):
	return start.lerp(end,u)+Vector3.UP*(4.*u*(1.-u)*height)

func present(stage,site,time:float,dt:float):
	if site.shot.is_empty():
		hide()
		return
	var shot=site.shot
	var age=time-shot.start*dt
	var travel=(shot.due-shot.start)*dt
	if age<0. or age>travel+.23:
		stage.gun.position=stage.origin
		hide()
		return
	show()
	stage.aim(shot.point)
	var origin=stage.nozzle
	var end=Vector3(shot.point.x,.044,shot.point.y)
	var h=clampf(origin.distance_to(end)*.127+.26,.44,1.34)
	var u=age/travel
	var pulse=maxf(0.,1.-age/.17)
	var after=maxf(0.,1.-(age-travel)/.23) if u>=1. else 0.
	var recoil=clampf(age/.044,0.,1.)*maxf(0.,1.-age/.36)
	stage.gun.position=stage.origin+stage.gun.basis.z*(.09*recoil)
	var head=_arc(origin,end,minf(1.,u),h)
	lamp.position=origin if pulse>.68 else head+Vector3.UP*.09
	lamp.light_energy=(1.35 if u<1. else 0.)+pulse*4.+after*4.3
	trail.visible_instance_count=COUNT
	for i in COUNT:
		var k=float(i)/(COUNT-1)
		var sample=u-k*.21
		var point=_arc(origin,end,clampf(sample,0.,1.),h)
		var radius=.073*(1.-k*.89)
		var tint=Color("fff493").lerp(Color("ff480c"),sqrt(k))
		tint.a=pow(1.-k,1.67) if sample>=0. and sample<=1. else 0.
		if i>5: point+=Vector3(.0,sin(i*8.17+age*4.5),cos(2.21*i))*k*.043
		if i>=COUNT-3:
			var power=maxf(after,pulse)
			point=origin if u<1. else end+Vector3.UP*.077
			radius=.012+(.073+.063*(i-COUNT+3))*power
			tint=Color(1.,.55,.11,power*(.85-.34*(i-COUNT+3)))
		trail.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ONE*radius),point))
		trail.set_instance_color(i,tint)
