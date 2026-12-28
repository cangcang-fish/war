extends Node
# Single-frame cache for the campaign, king selector and atlas.
const SIZE=160
var cache={}
var pending=[]

func texture(code,models):
	if cache.has(code): return cache[code].get_texture()
	if not models.prepare(code): return null
	var meta=models.manifest[code]
	var viewport=SubViewport.new()
	var pixels=384 if code.ends_with("K") else SIZE
	viewport.size=Vector2i(pixels,pixels)
	viewport.transparent_bg=true
	viewport.world_3d=World3D.new()
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	viewport.handle_input_locally=false
	add_child(viewport)
	var camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	var height=maxf(0.4,meta.height)
	camera.size=height*(1.65 if code.left(2)=="H8" else 1.4)
	var creature=code.begins_with("N")
	if meta.has("high"):
		camera.size=1.16*maxf(meta.width,meta.height)
		height=0.
	camera.rotation_degrees.x=-22 if meta.has("high") else -7
	camera.position=Vector3(0,height*.56,0)+camera.basis.z*10
	viewport.add_child(camera)
	var env=Environment.new()
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("d2e4ff")
	env.ambient_light_energy=.77
	camera.environment=env
	var sun=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-34,-33,0)
	sun.light_color=Color("fff0d4")
	sun.light_energy=1.2
	viewport.add_child(sun)
	var model=models.templates[code].instantiate()
	viewport.add_child(model)
	# Keep both axe faces visible at the selector's shallow angle.
	model.rotation_degrees.y=(-19 if code=="OK" else -69)+meta.yaw
	if creature:
		camera.rotation_degrees.x=-19
		model.rotation_degrees.y=meta.yaw-39
	var animator=model.find_child("AnimationPlayer",true,false)
	if animator:
		animator.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		animator.play("Move")
		animator.seek(.15,true)
	var meshes=model.find_children("*","MeshInstance3D",true,false)
	if creature and not meshes.is_empty():
		# Fit the posed parts in camera space so wings and horns fit the square.
		var axes=Transform3D(camera.basis.transposed(),Vector3.ZERO)
		var bounds=axes*meshes[0].global_transform*meshes[0].get_aabb()
		for part in meshes:
			bounds=bounds.merge(axes*part.global_transform*part.get_aabb())
		var center=bounds.get_center()
		camera.size=maxf(bounds.size.x,bounds.size.y)*1.07
		camera.position=camera.basis*Vector3(center.x,center.y,10.)
	for mesh in meshes:
		for i in mesh.mesh.get_surface_count():
			var material=mesh.get_active_material(i)
			if material is BaseMaterial3D: material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_NEAREST
	cache[code]=viewport
	# Keep the small viewport texture. Release the temporary rig after its only draw.
	pending.append(viewport)
	if not RenderingServer.frame_post_draw.is_connected(release_rigs):
		RenderingServer.frame_post_draw.connect(release_rigs,CONNECT_ONE_SHOT)
	return viewport.get_texture()

func release_rigs():
	for viewport in pending:
		if not is_instance_valid(viewport): continue
		viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
		for child in viewport.get_children(): child.queue_free()
	pending.clear()

func attach(parent,code,models,x,y,size):
	var tex=texture(code,models)
	if not tex: return false
	var face=TextureRect.new()
	face.texture=tex
	face.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	face.mouse_filter=Control.MOUSE_FILTER_IGNORE
	face.position=Vector2(x,y)
	face.size=Vector2(size,size)
	parent.add_child(face)
	return true
