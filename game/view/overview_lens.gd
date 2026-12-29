extends RefCounted

# Perspective overview, never lock to a single victim or damage event.
const PITCH=37.
const HEIGHT=.10
const NEAREST=3.05
const SIN_PITCH=sin(deg_to_rad(PITCH))
const COS_PITCH=cos(deg_to_rad(PITCH))
var field_width=8.
var center=Vector2(4,3)
var distance=11.
var zoom=1.
var aim=Vector2(4,3)
var ready=false
var sample=-1
var extent=Vector2i.ZERO
var frame_center=Vector2(4,3)
var frame_distance=11.

func reset():
	ready=false
	zoom=1.
	sample=-1

func wheel(factor:float,point:Vector2):
	var previous=zoom
	zoom=clampf(zoom*factor,.80,minf(2.6,frame_distance/2.18))
	if is_equal_approx(zoom,1.): zoom=1.
	# Zoom towards the pointer on the focal plane. Unwind to the live
	# overview as the player scrolls back, even if the armies moved.
	if zoom<=1.:
		aim=frame_center
	elif zoom>previous:
		var origin=aim if previous>1. else center
		var ratio=maxf(frame_distance/zoom,2.18)/maxf(frame_distance/previous,2.18)
		aim=origin.lerp(point,1.-ratio).clamp(Vector2.ZERO,Vector2(field_width,6))
	elif zoom<previous:
		aim=aim.lerp(frame_center,1.-(zoom-1.)/(previous-1.))

func _fit(sim,aspect:float,fov:float):
	field_width=sim.arena_width
	# Fit each rank at its own depth. For a point (x, y, z), camera
	# depth is distance + cos(pitch)*(center.y-z) - sin(pitch)*(y-HEIGHT).
	# Solve the four frustum inequalities with space above for the clock
	# and below for the radar, cards and spell slots.
	var half=tan(deg_to_rad(fov*.5))
	var side=half*aspect*.93
	var upper=COS_PITCH-SIN_PITCH/(half*.79)
	var lower=COS_PITCH+SIN_PITCH/(half*.55)
	var head=SIN_PITCH+COS_PITCH/(half*.79)
	var foot=SIN_PITCH-COS_PITCH/(half*.55)
	# Keep both deployment edges in frame even after the lines meet.
	# Reserve the near corners and the tower silhouettes separately so a
	# wider display doesn't shrink the army to fit empty space behind it.
	var edge=.24+side*(6.05*COS_PITCH+.21*SIN_PITCH)
	var tower=1.04+side*(2.96*COS_PITCH+.86*SIN_PITCH)
	var left=-maxf(edge,tower)
	var right=field_width-left
	var top=upper*(-.43)+head*.80
	var bottom=lower*6.05-foot*HEIGHT
	for s in sim.alive:
		var p:Vector2=s.pos
		var high=.265-HEIGHT
		if s.airborne: high+=.40+.28*s.altitude
		var margin=.18 if not s.airborne else .30
		if s.u.has("stature"):
			high=maxf(high,.1822*s.u.stature+.055-HEIGHT)
			margin=maxf(margin,.14*s.u.stature)
		var width=margin+side*(COS_PITCH*p.y+SIN_PITCH*high)
		left=minf(left,p.x-width)
		right=maxf(right,p.x+width)
		top=maxf(top,upper*(p.y-.09)+head*high)
		bottom=maxf(bottom,lower*(p.y+.11)-foot*HEIGHT)
	# The intersection gives the tightest vertical fit. If width wins,
	# spend the spare height on even margins inside the playable area.
	var z=(bottom-top)/(lower-upper)
	var vertical=bottom-lower*z
	var horizontal=(right-left)*.5/side-COS_PITCH*z
	var extra=maxf(0.,maxf(horizontal,NEAREST)-vertical)
	z+=extra*half*.12/SIN_PITCH
	frame_center=Vector2((left+right)*.5,z)
	frame_distance=1.02*maxf(NEAREST,maxf(top-upper*z,(right-left)*.5/side-COS_PITCH*z))

func apply(camera:Camera3D,sim,delta:float):
	var size=camera.get_viewport().size
	var resized=extent!=size
	if not ready or resized or (not sim.paused and sim.winner<0 and sample!=sim.tick):
		sample=sim.tick
		extent=size
		_fit(sim,float(size.x)/maxi(size.y,1),camera.fov)
	var target=aim if zoom>1. else frame_center
	var fit=maxf(frame_distance/zoom,2.18)
	if not ready or resized or (sim.paused and delta<0.):
		center=target
		distance=fit
		ready=true
	elif delta>0. and not sim.paused and sim.winner<0:
		# Real-time easing independent of game speed. Back out faster for
		# reinforcements than we close in after a casualty.
		var weight=1.-exp(-delta*(7.5 if fit>distance else 3.8))
		center=center.lerp(target,weight)
		distance=lerpf(distance,fit,weight)
	camera.keep_aspect=Camera3D.KEEP_HEIGHT
	camera.rotation_degrees=Vector3(-PITCH,0,0)
	camera.position=Vector3(center.x,HEIGHT,center.y)+camera.basis.z*distance
