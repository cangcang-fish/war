extends RefCounted
# Figure 48 I. The picker owns selection. A single cropped silhouette is
# shared by the visible parts of that selection, including the outer walls.
const NONE=-1
const FADE_IN=.115
const FADE_OUT=.095

var _key=NONE
var _strength=0.
var _mask=SubViewport.new()
var _lens=Camera3D.new()
var _rim=ShaderMaterial.new()
var _stall=ColorRect.new()
var _silk=ShaderMaterial.new()
var _parts:Array[MeshInstance3D]=[]
var _copies:Array[MeshInstance3D]=[]
var _saved:Array[Material]=[]
var _landmark
var _scale=0.
var _kind=0
var _clock=0.

func setup(n):
	_mask.name="HoverSilhouette"
	_mask.size=Vector2i(384,384)
	_mask.world_3d=World3D.new()
	_mask.gui_disable_input=true
	_mask.transparent_bg=true
	_mask.render_target_update_mode=SubViewport.UPDATE_DISABLED
	n.viewport.add_child(_mask)
	_lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	_lens.near=n.lens.near
	_lens.far=n.lens.far
	_mask.add_child(_lens)
	_lens.current=true
	_rim.shader=preload("map_outline.gdshader")
	_rim.set_shader_parameter("silhouette",_mask.get_texture())
	# The stall uses the original HUD sprite. Draw its alpha dilation
	# between the landscape and the HUD so its labels always stay clear.
	_stall.name="StallSilhouette"
	_stall.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_silk.shader=preload("map_shop_outline.gdshader")
	_silk.set_shader_parameter("stall",n.stalls.STALL)
	_stall.material=_silk
	_stall.hide()
	n.picture.add_child(_stall)

func _picked(n)->int:
	if n.stalls.hot>=0: return n.stalls.KEY-n.stalls.hot
	if n.wild_hot==n.DRAGON: return n.DRAGON
	if n.wild_hot>=0: return n.points.size()+n.wild_hot
	return n.hot

func update(n,delta:float):
	if n.observing or (n.moving and n.dragged) or n.terrain.changing>=0:
		clear_target(n)
		return
	var hit=_picked(n)
	if hit!=NONE and hit!=_key:
		clear_target(n)
		_key=hit
		if hit>n.stalls.KEY:
			_landmark=n.terrain.landmark(hit)
			_kind=_landmark._paint.get_shader_parameter("kind")
			_rim.set_shader_parameter("kind",_kind)
			var root=_landmark.keep
			if not root: root=_landmark.get_child(0).get_node_or_null("Habitat")
			if root: _include(root)
	if _key==NONE: return
	var old=_strength
	_strength=move_toward(old,0. if hit==NONE else 1.,delta/(FADE_OUT if hit==NONE else FADE_IN))
	if _strength<=0.:
		clear_target(n)
		return
	if _key<=n.stalls.KEY:
		var q=n.stalls.KEY-_key
		if not n.stalls.boxes.has(q):
			clear_target(n)
			return
		if old!=_strength:
			_silk.set_shader_parameter("strength",smoothstep(0.,1.,_strength))
			draw_stall(n,q,n.stalls.boxes[q],n.stalls.mini)
		return
	if _parts.is_empty() or not is_instance_valid(_landmark) or not _landmark.is_visible_in_tree():
		clear_target(n)
		return
	if old!=_strength:
		_rim.set_shader_parameter("strength",smoothstep(0.,1.,_strength))
		n.viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	if n.viewport.render_target_update_mode!=SubViewport.UPDATE_DISABLED:
		_frame_mask(n)

func _include(part:Node):
	if part.get_meta("skip_outline",false): return
	if part is MeshInstance3D and part.mesh and part.is_visible_in_tree():
		var index=_parts.size()
		if _copies.size()<=index:
			var copy=MeshInstance3D.new()
			copy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_mask.add_child(copy)
			_copies.append(copy)
		# Share the animated source surfaces but never copy their overlays.
		var proxy=_copies[index]
		proxy.mesh=part.mesh
		proxy.material_override=part.material_override
		for i in part.mesh.get_surface_count():
			proxy.set_surface_override_material(i,part.get_surface_override_material(i))
		_parts.append(part)
		_saved.append(part.material_overlay)
		part.material_overlay=_rim
	for child in part.get_children(): _include(child)

func _frame_mask(n):
	# Panning the map does not change a landmark's local silhouette.
	# Re-render only on a new target, zoom or a change in its animation.
	var scale_factor:float=n.scale_factor()
	var tick=_landmark._paint.get_shader_parameter("clock") if _kind>0 else 0.
	var time:float=tick if tick!=null else 0.
	if _scale==scale_factor and _clock==time: return
	_scale=scale_factor
	_clock=time
	_rim.set_shader_parameter("clock",time)
	# Fit in the orthographic camera's plane. The extra room covers moving
	# wingtips and flames beyond the imported mesh's resting AABB.
	var view:Transform3D=n.lens.global_transform
	var inverse=view.affine_inverse()
	var bounds=AABB()
	for i in _parts.size():
		var part=_parts[i]
		var model=part.global_transform
		_copies[i].transform=model
		var box=inverse*model*part.get_aabb()
		bounds=box if i==0 else bounds.merge(box)
	var center=view*bounds.get_center()
	var span=maxf(bounds.size.x,bounds.size.y)*1.20
	_lens.transform=Transform3D(view.basis,center+view.basis.z*1350.)
	_lens.size=span
	_rim.set_shader_parameter("center",center)
	_rim.set_shader_parameter("span",span)
	_rim.set_shader_parameter("pixel",1./(1.2*scale_factor*span))
	_mask.render_target_update_mode=SubViewport.UPDATE_ONCE

func draw_stall(n,q:int,box:Rect2,mini:bool):
	if _key!=n.stalls.KEY-q: return
	_stall.position=box.position-Vector2(4,4)
	_stall.size=box.size+Vector2(8,8)
	_silk.set_shader_parameter("size",box.size)
	_silk.set_shader_parameter("mini",mini)
	_stall.show()

func clear_target(n):
	if _key==NONE: return
	_stall.hide()
	for i in _parts.size():
		var part=_parts[i]
		if is_instance_valid(part) and part.material_overlay==_rim:
			part.material_overlay=_saved[i]
		_copies[i].material_override=null
		_copies[i].mesh=null
	if not _parts.is_empty():
		n.viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	_mask.render_target_update_mode=SubViewport.UPDATE_DISABLED
	_parts.clear()
	_saved.clear()
	_landmark=null
	_scale=0.
	_strength=0.
	_key=NONE
