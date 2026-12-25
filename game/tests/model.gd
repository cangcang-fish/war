extends SceneTree

func _initialize():
	check.call_deferred()

func check():
	var models = preload("../view/models.gd").new()
	root.add_child(models)
	var sim = preload("../core/battle.gd").new()
	var count=0
	var proxies=0
	var meshes=0
	var textures=0
	var skeletons=0
	var tracks=0
	var diagnostics=[]
	for u in sim.db.units.values():
		sim.reset()
		sim.spawn(0,u.id,Vector2.ONE)
		var s=sim.soldiers.front()
		var meta=models.manifest[u.id]
		var proxy=meta.get("source")=="royal_guard"
		if proxy:
			assert(u.tier==0 and models.manifest.has(meta.proxy))
			proxies+=1
		else:
			assert(FileAccess.get_sha256("res://models/"+u.id+".glb")==meta.sha256)
		s.moving=true
		assert(models.pose(s,sim))
		var item=models.used[s.id]
		var sk=item.node.find_child("Skeleton3D",true,false)
		assert(sk and sk.get_bone_count()>0)
		skeletons+=1
		for mesh in item.node.find_children("*","MeshInstance3D",true,false):
			if proxy and mesh.name=="Regalia": continue
			meshes+=1
			var material=mesh.get_active_material(0)
			if not material is BaseMaterial3D or not material.albedo_texture:
				diagnostics.append([u.id,mesh.name,"no texture"])
			elif material.albedo_texture.get_width()<=0:
				diagnostics.append([u.id,mesh.name,"empty texture"])
			else: textures+=1
		for name in ["Move","Attack","Death"]:
			var clip=item.player.get_animation(name)
			assert(absf(clip.length-meta.seconds[name])<=0.035)
			for j in clip.get_track_count():
				var path=clip.track_get_path(j)
				var node=item.node.get_node_or_null(NodePath(path.get_concatenated_names()))
				assert(node!=null,"%s %s missing track %s"%[u.id,name,path])
				if node==sk and path.get_subname_count()>0:
					assert(sk.find_bone(path.get_subname(0))>=0)
				tracks+=1
		assert(item.player.current_animation=="Move")
		s.moving=false
		s.cooldown=0.1
		sim.tick=31
		assert(models.pose(s,sim) and item.player.current_animation=="Attack")
		assert(item.player.current_animation_position<meta.hit)
		s.attack=sim.tick
		assert(models.pose(s,sim))
		assert(absf(item.player.current_animation_position-meta.hit)<0.001)
		s.hp=0
		s.death=sim.tick
		assert(models.pose(s,sim) and item.player.current_animation=="Death")
		models.pose(s,sim,meta.seconds.Death+0.01)
		assert(models.used.is_empty())
		assert(models.preview(0,u.id,Vector2.ONE,1))
		assert(models.used[0].node==item.node and item.player.current_animation=="Move")
		models.clear()
		count+=1
	print("Models=",count," proxies=",proxies," skeletons=",skeletons," clips=",count*3," tracks=",tracks," textured=",textures,"/",meshes," issues=",diagnostics.slice(0,5))
	assert(count==112 and count-proxies>=108 and models.missing.is_empty() and diagnostics.is_empty())
	print("Model validation OK")
	quit()
