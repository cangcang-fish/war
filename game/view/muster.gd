extends RefCounted

# Only samples the models already in the deployment pool. No battle clock,
# pathfinding, group creation or gameplay random numbers are needed here.
const READY=.18
const OPEN=.46
const PITCH=40.
const DISTANCE=15.82
# Shift down along the camera up axis to clear the hand without cropping the render.
const FOCUS=Vector3(4.72,-.742,3.623)
var clock=0.
var elapsed=OPEN
var wait=0.
var poses=[]
var ranks={}

func clear():
	poses.clear()
	ranks.clear()
	wait=1.

func remember(pool,id,group,index:int):
	var item=pool.used[id]
	var meta=item.meta
	var phase=group.id*.887+index*1.61
	var air=meta.has("high")
	var rider=meta.get("proxy",item.code).left(2) in ["H2","E2","O5","N09"]
	var king=group.kind=="king"
	var clip=item.player.current_animation
	if not air and item.player.has_animation("Idle"): clip="Idle"
	elif not air and item.player.has_animation("Attack"): clip="Attack"
	poses.append({item=item,phase=phase,air=air,rider=rider,king=king,
		height=item.node.position.y,clip=clip,home=item.node.scale})
	if not ranks.has(group.id): ranks[group.id]=[]
	ranks[group.id].append(id)

func animate(delta:float,ready:float=0.):
	clock+=delta
	wait+=delta
	if ready<=0. and wait<(1./18. if poses.size()>150 else 1./30.): return
	wait=0.
	for pose in poses:
		var actor=pose.item
		var node=actor.node
		var player=actor.player
		var phase=pose.phase
		var breath=sin(phase+clock*(2.78 if pose.rider else 2.06))
		var clip=pose.clip
		var sample=0.
		if pose.air or clip.begins_with("Idle"):
			sample=fposmod(clock+phase,actor.meta.seconds.get(clip,1.))
		elif clip=="Attack":
			# Stay on the guard side of the contact marker. Small breaths
			# are staggered, the king gives the first signal on confirmation.
			var cue=smoothstep(0. if pose.king else .22,1.,ready)
			sample=actor.meta.hit*(.075+.048*breath+cue*(.54 if pose.king else .27))
		else: sample=.08+.043*breath
		if player.current_animation!=clip: player.play(clip)
		player.seek(sample,true)
		if not pose.air:
			node.scale.y=pose.home.y*(1.+breath*.013)
			if pose.rider: node.position.y=pose.height+.003*absf(sin(clock*3.6+phase))

func transfer(pool,sim):
	# The board assigns new soldier IDs in deployment order. Reuse the
	# staged skeletons by group, even if that order differs from slot order.
	var cursor={}
	for s in sim.soldiers:
		var key=s.group.get("id",-1)
		if not ranks.has(key): continue
		var i=cursor.get(key,0)
		cursor[key]=i+1
		if i>=ranks[key].size(): continue
		var id=ranks[key][i]
		var item=pool.used.get(id)
		if not item or item.code!=s.u.id or pool.used.has(s.id): continue
		item.node.scale=Vector3.ONE*item.meta.scale
		pool.used.erase(id)
		pool.used[s.id]=item
	for id in pool.used.keys():
		if id<0: pool.release(id)
	clear()

func blend(camera:Camera3D,lens):
	var t=smoothstep(0.,OPEN,elapsed)
	var target=Vector3(lens.center.x,lens.HEIGHT,lens.center.y)
	camera.rotation_degrees=Vector3(-lerpf(PITCH,lens.PITCH,t),0.,0.)
	camera.position=FOCUS.lerp(target,t)+camera.basis.z*lerpf(DISTANCE,lens.distance,t)
