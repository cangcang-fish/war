extends RefCounted

# Fit the living armies rather than an individual target. Coordinates are XZ.
const ANGLE=56.
const HALF_TAN=.305731
var center=Vector2(4,3)
var distance=11.
var zoom=1.
var aim=Vector2(4,3)
var ready=false
var manual=false
var bounds=Rect2()
var sample=-1

func reset():
	ready=false
	manual=false
	zoom=1.
	sample=-1

func wheel(factor:float,point:Vector2):
	if not manual:
		aim=center
		manual=true
	var previous=zoom
	zoom=clampf(zoom*factor,.75,1.85)
	if zoom>previous: aim=aim.lerp(point,1.-previous/zoom).clamp(Vector2.ZERO,Vector2(8,6))

func apply(camera,sim,delta:float):
	if not ready or (not sim.paused and sim.winner<0 and delta>0 and sample!=sim.tick):
		sample=sim.tick
		bounds=Rect2(0,0,8,6)
		if not sim.alive.is_empty():
			bounds=Rect2(sim.alive[0].pos,Vector2.ZERO)
			for s in sim.alive: bounds=bounds.expand(s.pos)
	var middle=bounds.get_center()
	# Project the near rank at its own depth. Leave the top bar and hand clear.
	var depth=bounds.size.y*.5+.30
	var half_width=bounds.size.x*.5+.36
	var span=maxf(half_width/(HALF_TAN*1.6*.81),depth*sin(deg_to_rad(ANGLE))/(HALF_TAN*.79))
	var fit=maxf(5.1,span+depth*cos(deg_to_rad(ANGLE))*.72)
	middle.y+=depth*depth*cos(deg_to_rad(ANGLE))/fit+.14
	var target=middle
	if manual:
		target=middle.lerp(aim,clampf((zoom-1.)*1.45,0,1))
		fit=clampf(fit/zoom,3.45,15.5)
	if not ready or (sim.paused and delta<0):
		center=target
		distance=fit
		ready=true
	elif delta>0 and not sim.paused and sim.winner<0:
		var t=1.-exp(-delta*3.4)
		center=center.lerp(target,t)
		distance=lerpf(distance,fit,t)
	camera.keep_aspect=Camera3D.KEEP_HEIGHT
	camera.rotation_degrees=Vector3(-ANGLE,0,0)
	camera.position=Vector3(center.x,.09,center.y)+camera.basis.z*distance
