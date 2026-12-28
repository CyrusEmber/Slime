extends SceneTree
## Cross-view control. Deliberately omit one *visible* existing batch to prove
## that only its color geometry disappears and all native shadow counts survive.
const Entry := preload("res://scenes/play_test.tscn")
const Room := preload("res://scripts/render/room_openings.gd")
const VISIBLE := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
const SHADOW := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW
const DRAWS := RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
const PRIMITIVES := RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME

var _secondary := SubViewport.new()
var _lease: RefCounted


func _initialize() -> void:
	_run.call_deferred()


func _info(view: Viewport) -> Vector4i:
	var vp := view.get_viewport_rid()
	return Vector4i(RenderingServer.viewport_get_render_info(vp, VISIBLE, DRAWS),
			RenderingServer.viewport_get_render_info(vp, VISIBLE, PRIMITIVES),
			RenderingServer.viewport_get_render_info(vp, SHADOW, DRAWS),
			RenderingServer.viewport_get_render_info(vp, SHADOW, PRIMITIVES))


func _measure() -> Array:
	for i in 10:
		await RenderingServer.frame_post_draw
	return [_info(root), _info(_secondary)]


func _exclude(eye: Camera3D, target: RID) -> void:
	var volume := AABB(eye.global_position - 0.1 * Vector3.ONE, 0.2 * Vector3.ONE)
	_lease.publish(eye.get_viewport().get_viewport_rid(), eye.get_camera_transform(), eye.get_camera_projection(),
			volume, target)


func _run() -> void:
	if not ClassDB.class_exists(&"SlimeRoomView") or root.size != Vector2i(3840, 2160):
		push_error("Requires 4K and the project engine")
		quit(1)
		return
	_lease = ClassDB.instantiate(&"SlimeRoomView")
	seed(2485)
	var entry := Entry.instantiate()
	var island := entry.get_node("Islet")
	island.weather_seed_override = 2485
	root.add_child(entry)
	current_scene = entry
	island._weather_rig.visibility.enabled = false
	island.set_weather("sunset")
	island.weather.set_review_hour(14.0)
	for i in 60:
		await RenderingServer.frame_post_draw
	paused = true
	var main := Camera3D.new()
	root.add_child(main)
	main.fov = island.camera.fov
	main.make_current()
	_secondary.size = Vector2i(640, 360)
	_secondary.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_secondary.use_occlusion_culling = true
	_secondary.world_3d = root.world_3d
	root.add_child(_secondary)
	var other := Camera3D.new()
	_secondary.add_child(other)
	other.fov = main.fov
	other.make_current()
	var ok := false
	var candidates := []
	for node in island.course.colony.find_children("*", "GeometryInstance3D", true, false):
		if node is not MeshInstance3D and node is not MultiMeshInstance3D:
			continue
		if not node.is_visible_in_tree() or node.ignore_occlusion_culling or not node.cast_shadow:
			continue
		var bounds: AABB = node.global_transform * node.get_aabb()
		if bounds.size.length() < 0.5 or bounds.size.length() > 6:
			continue
		var d := bounds.get_center().distance_to(Vector3(2.878, 2.361, -23.327))
		candidates.append([d, node])
	candidates.sort_custom(func(a, b): return a[0] < b[0])
	print("CANDIDATES ", candidates.size())
	for candidate in candidates.slice(0, 6):
		var mesh := candidate[1] as GeometryInstance3D
		if not mesh.is_visible_in_tree() or mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		var target := mesh.global_transform * mesh.get_aabb().get_center()
		main.look_at_from_position(target + Vector3(0, 1.7, 2.5), target)
		other.transform = main.transform
		await _measure()
		var base := await _measure()
		_exclude(main, mesh.get_instance())
		var hidden := await _measure()
		_lease.clear()
		var back := await _measure()
		_exclude(other, mesh.get_instance())
		var reflected := await _measure()
		_lease.clear()
		var end := await _measure()
		print("CONTROL ", mesh.get_path(), " at=", target, " base=", base, " main=", hidden,
				" back=", back, " secondary=", reflected, " end=", end)
		if hidden == base and reflected == base:
			continue
		ok = base == back and base == end and base[0].z > 0 and base[1].z > 0
		for id in 2:
			var result: Array = reflected if id else hidden
			var diff: Vector4i = base[id] - result[id]
			ok = ok and diff.x > 0 and diff.y > 0 and diff.z == 0 and diff.w == 0 and result[1-id] == base[1-id]
		break
	_lease.clear()
	main.free()
	_secondary.free()
	paused = false
	unload_current_scene()
	for i in 6:
		await process_frame
	print("PASS_room_visibility=", ok)
	quit(0 if ok else 1)
