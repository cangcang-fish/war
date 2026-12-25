extends SceneTree

const Guard = preload("../view/royal_guard.gd")
const Models = preload("../view/models.gd")
const Battle = preload("../core/battle.gd")
const WEAPONS = {"HK":["Shield","Sword"],"OK":["TwinAxes"],"EK":["Longbow"],"UK":["Scepter"]}
var models = Models.new()
var sim = Battle.new()
var poses = 0
var failures = 0

func _initialize():
	run.call_deferred()

func check(ok,label):
	if not ok:
		failures+=1
		push_error(label)

func geometry(code,mesh):
	var surface = mesh.surface_get_arrays(0)
	var vertices = surface[Mesh.ARRAY_VERTEX]
	var normals = surface[Mesh.ARRAY_NORMAL]
	var indices = surface[Mesh.ARRAY_INDEX]
	check(vertices.size()>0 and indices.size()<=512*3,code+" regalia triangle budget")
	check(surface[Mesh.ARRAY_COLOR].size()==vertices.size(),code+" missing vertex colors")
	for i in range(0,indices.size(),3):
		var a = vertices[indices[i]]
		var b = vertices[indices[i+1]]
		var c = vertices[indices[i+2]]
		# Godot treats clockwise triangles as front-facing.
		if (c-a).cross(b-a).normalized().dot(normals[indices[i]])<.999:
			check(false,code+" degenerate or inverted face")
			break

func binding(item,clip):
	await process_frame
	var root_node = item.node
	var sk = root_node.find_child("Skeleton3D",true,false)
	var mount = sk.get_node("RoyalMount")
	var crown = mount.get_node("Regalia")
	var head = sk.find_bone("Head")
	var transform = sk.global_transform*sk.get_bone_global_pose(head)
	check(mount.bone_name=="Head" and mount.bone_idx==head,item.code+" head binding")
	check(mount.global_transform.is_equal_approx(transform),item.code+" crown drift "+clip)
	check(crown.transform.origin.is_zero_approx() and crown.global_transform.is_finite(),item.code+" crown axes")
	check(item.player.current_animation==clip,item.code+" wrong clip "+clip)
	poses+=1
	return mount.transform

func inspect(code):
	var meta = models.manifest[code]
	var base = meta.proxy
	var unit = sim.db.units[code]
	var source = sim.db.units[base]
	check(meta.name==unit.name and source.next=="" and base[0]==code[0],code+" identity")
	check((unit.range>=2)==(source.range>=2) and (unit.range>=2)==(code in ["EK","UK"]),code+" range")
	check(meta.seconds==models.manifest[base].seconds and meta.hit==models.manifest[base].hit,code+" timing")
	sim.reset()
	sim.spawn(0,code,Vector2.ONE,{kind="king"})
	var s = sim.soldiers[0]
	s.moving=true
	if not models.pose(s,sim):
		check(false,code+" missing model")
		return
	var item = models.used[s.id]
	var instance = item.node
	var player = item.player
	var sk = instance.find_child("Skeleton3D",true,false)
	var mount = instance.find_child("RoyalMount",true,false)
	if not sk or not mount:
		check(false,code+" missing skeleton attachment")
		models.clear()
		return
	var crown = mount.get_node("Regalia")
	check(crown.mesh.get_surface_count()==1 and crown.get_active_material(0).vertex_color_use_as_albedo,code+" crown surface")
	geometry(code,crown.mesh)
	for weapon in WEAPONS[code]:
		check(instance.find_child(base+"_"+weapon,true,false)!=null,code+" missing "+weapon)
	for clip in ["Move","Attack","Death"]:
		var anim = player.get_animation(clip)
		check(absf(anim.length-meta.seconds[clip])<=.035,code+" duration "+clip)
		for i in anim.get_track_count():
			var target = anim.track_get_path(i)
			check(instance.has_node(NodePath(target.get_concatenated_names())),code+" missing track "+str(target))
	var start = await binding(item,"Move")
	sim.tick=6
	check(models.pose(s,sim),code+" moving")
	var step = await binding(item,"Move")
	check(not step.is_equal_approx(start),code+" static walk")
	s.moving=false
	s.cooldown=.1
	check(models.pose(s,sim) and player.current_animation_position<meta.hit,code+" anticipation")
	await binding(item,"Attack")
	s.attack=sim.tick
	check(models.pose(s,sim) and absf(player.current_animation_position-meta.hit)<.001,code+" hit frame")
	var impact = await binding(item,"Attack")
	check(not impact.is_equal_approx(step),code+" static attack")
	s.hp=0
	s.death=sim.tick
	check(models.pose(s,sim,meta.seconds.Death*.92),code+" fall")
	var fall = await binding(item,"Death")
	check(fall.origin.y<start.origin.y-.3,code+" floating crown after death")
	check(models.pose(s,sim,meta.seconds.Death+.01) and models.used.is_empty(),code+" release")
	check(not instance.visible and not player.is_playing(),code+" pooled pose")
	var before = models.created
	check(models.preview(s.id,code,Vector2(5,2),1),code+" reuse")
	check(models.used[s.id].node==instance and models.created==before and instance.visible,code+" reuse instance")
	var reset = await binding(item,"Move")
	check(reset.is_equal_approx(start),code+" old animation remained")
	# Match portraits.gd's single-frame selection card, including its tilt.
	check(models.draw_model(s.id,code,Vector3.ZERO,deg_to_rad(-56.),"Move",.15,1./meta.scale),code+" portrait")
	await process_frame
	var eye = Transform3D(Basis(Vector3.RIGHT,deg_to_rad(-16.)),Vector3.UP*meta.height*.52)
	var projection = eye.inverse()*crown.global_transform
	var limit = meta.height*1.12*.5
	var margin = limit
	for point in crown.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var v = projection*point
		margin=minf(margin,limit-maxf(absf(v.x),absf(v.y)))
	check(margin>0,code+" crown clipped in portrait")
	check(models.preview(11,code,Vector2.ZERO,0),code+" second king")
	var copy = models.used[11].node
	check(copy!=instance and copy.find_child("Regalia",true,false).mesh==crown.mesh,code+" shared template")
	check(copy.find_child("Skeleton3D",true,false)!=sk,code+" shared skeleton")
	check(models.preview(s.id,base,Vector2.ONE,0),code+" ordinary soldier")
	check(models.used[s.id].node.find_child("RoyalMount",true,false)==null,code+" crown on ordinary soldier")
	models.clear()
	print(code," ",base," ",WEAPONS[code]," triangles=",crown.mesh.surface_get_array_index_len(0)/3,
		" drop=%.3f portrait_margin=%.2fpx" % [start.origin.y-fall.origin.y,margin*36/limit])

func run():
	root.add_child(models)
	var stats = JSON.stringify(sim.db.units)
	var originals = sim.db.read("models")
	var probe = originals.duplicate(true)
	probe.HK={source="dedicated.glb"}
	probe.erase("OK")
	probe.erase("O33")
	Guard.add_manifest(probe)
	check(probe.HK=={source="dedicated.glb"} and not probe.has("OK"),"override or missing base")
	check(Guard.create("HK",probe.HK)==null and Guard.create("XXX",{})==null,"unrelated models")
	for code in WEAPONS:
		if originals.has(code): continue
		if not models.manifest.has(code):
			check(false,code+" no royal template")
			continue
		await inspect(code)
		check(models.manifest[Guard.COURT[code].proxy]==originals[Guard.COURT[code].proxy],code+" original metadata changed")
	check(JSON.stringify(sim.db.units)==stats,"catalog changed")
	check(models.used.is_empty() and models.missing.is_empty() and models.idle_count==models.created,"model pool")
	print("Royal guard poses=",poses," pooled=",models.idle_count," errors=",failures)
	quit(int(failures>0))
