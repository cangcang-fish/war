extends SceneTree
func _initialize(): verify.call_deferred()
func verify():
	var models=preload("../view/models.gd").new()
	root.add_child(models)
	var total=0
	var errors=[]
	var textures={}
	for id in models.manifest:
		var source=String(models.manifest[id].source)
		if not (source.contains("_v3/") or source.contains("_v4/") or source.contains("_v5/")): continue
		models.preview(0,id,Vector2.ZERO,0)
		var item=models.used[0]
		for node in item.node.find_children("*","MeshInstance3D",true,false):
			for surface in node.mesh.get_surface_count():
				var mat=node.get_active_material(surface)
				total+=1
				if not mat.albedo_texture or not mat.metallic_texture or not mat.roughness_texture:
					errors.append([id,"missing texture"])
					continue
				for tex in [mat.albedo_texture,mat.metallic_texture,mat.roughness_texture]:
					textures[tex.resource_path]=true
					if tex.get_width()!=128 or tex.get_height()!=128: errors.append([id,"size"])
				if mat.metallic_texture_channel!=BaseMaterial3D.TEXTURE_CHANNEL_BLUE or mat.roughness_texture_channel!=BaseMaterial3D.TEXTURE_CHANNEL_GREEN: errors.append([id,"MR channels"])
				if not mat.vertex_color_use_as_albedo or mat.emission_enabled: errors.append([id,"vertex or emission"])
				if mat.texture_filter!=BaseMaterial3D.TEXTURE_FILTER_NEAREST: errors.append([id,"filter"])
				if (node.mesh.surface_get_format(surface)&Mesh.ARRAY_FORMAT_COLOR)==0: errors.append([id,"color channel"])
		models.clear()
	print("v3/v4/v5 surfaces=",total," texture files=",textures.size()," issues=",errors.size()," ",errors.slice(0,3))
	assert(total>0)
	assert(errors.is_empty())
	print("Material validation OK")
	quit()
