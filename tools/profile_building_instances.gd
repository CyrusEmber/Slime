extends SceneTree

## Use tools/profile-building-instances.ps1 for equal isolated uniform budgets.
## Append -- --auto for shared MeshInstance3D nodes. --capture records after timing.
const Entry := preload("res://scenes/play_test.tscn")
const SAMPLES := 90
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(2485)
	var entry := Entry.instantiate()
	var island := entry.get_node("Islet")
	island.weather_seed_override = 5821
	root.add_child(entry)
	current_scene = entry
	var city: Node3D = island.course.colony.kingdom
	var gate: Vector3 = island.course.player_state.body.body_center()
	var bridge := Vector3.INF
	for link in island.pcg_plan.valley.routes.bridges:
		if link.causeway:
			bridge = link.start + Vector3.UP * 0.85
			break
	var yard := city.get_node_or_null("Surface/Courtyard") as Node3D
	if not yard or not bridge.is_finite() or not RenderingServer.get_rendering_device() or not root.use_occlusion_culling:
		push_error("Requires playable city, GPU and native occlusion")
		quit(1)
		return
	island.set_weather("sunset")
	island.weather.set_review_hour(14.0)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for n in 8:
		await process_frame
	var auto := "--auto" in OS.get_cmdline_user_args()
	var capacity: int = ProjectSettings.get_setting("rendering/limits/global_shader_variables/buffer_size")
	print("COUNT capacity=", capacity)
	if capacity < 262144:
		push_error("Run the profile with the isolated buffer override")
		quit(1)
		return
	print("MODE auto=", auto, " method=", RenderingServer.get_current_rendering_method())
	if not _compare(city, yard, auto):
		push_error("Incomplete architectural instance data")
		quit(1)
		return
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var court := yard.global_position
	var views := [
		["gate", gate + Vector3(5, 4, 11), gate + Vector3(0, 1, -8)],
		["street", gate + Vector3(-5, 1, -10), gate + Vector3(-14, 1, -11)],
		["court", court + Vector3(4, 6, 10), court + Vector3(0, 2, -5)],
		["bridge", bridge + Vector3(0, 2, 3), gate + Vector3(0, 1, -8)],
	]
	camera.look_at_from_position(views[0][1], views[0][2], Vector3.UP)
	for n in 80:
		await process_frame
	print("COUNT nodes=", get_node_count())
	print("COLUMNS view frame_ms p95_ms render_cpu_ms gpu_ms draws primitives main_draws shadow_draws")
	for k in [0, 1, 2, 3, 3, 2, 1, 0]:
		var view: Array = views[k]
		camera.look_at_from_position(view[1], view[2], Vector3.UP)
		for n in 40:
			await process_frame
		await _sample(view[0])
	if "--capture" in OS.get_cmdline_user_args():
		await _capture(camera, views)
	camera.queue_free()
	unload_current_scene()
	for n in 5:
		await process_frame
	quit(1 if _failed else 0)


func _sample(label: String) -> void:
	var rid := root.get_viewport_rid()
	var frame := []
	var cpu := []
	var gpu := []
	var draws := 0.0
	var primitives := 0.0
	var visible := 0.0
	var shadow := 0.0
	var t := Time.get_ticks_usec()
	for n in SAMPLES:
		await process_frame
		var now := Time.get_ticks_usec()
		frame.append((now - t) * 0.001)
		t = now
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		visible += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
				RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		shadow += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,
				RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	frame.sort()
	cpu.sort()
	gpu.sort()
	var mid := SAMPLES >> 1
	if gpu[mid] <= 0 or draws == 0 or primitives == 0:
		_failed = true
	print("DATA %s %.3f %.3f %.3f %.3f %.1f %.0f %.1f %.1f" % [label, frame[mid],
			frame[floori(SAMPLES * 0.95)], cpu[mid], gpu[mid], draws / SAMPLES, primitives / SAMPLES,
			visible / SAMPLES, shadow / SAMPLES])


func _capture(camera: Camera3D, views: Array) -> void:
	var j := 0
	for k in 3:
		var eye: Vector3 = views[k][1]
		var target: Vector3 = views[k][2]
		for n in range(-8, 10):
			camera.look_at_from_position(eye.lerp(target, 0.026 * maxi(0, n)), target, Vector3.UP)
			for q in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			if n >= 0:
				var path := OS.get_environment("TMP").path_join("%03d.png" % j)
				if root.get_texture().get_image().save_png(path) != OK:
					_failed = true
				j += 1


## Only in this disposable play session. Pool identical kit meshes across the
## capital and courtyard. Retain moving slots in a small MultiMesh per batch.
func _compare(city: Node3D, yard: Node3D, auto: bool) -> bool:
	var meshes := {}
	var materials := {}
	var sources := 0
	var total := 0
	var moving := 0
	var started := Time.get_ticks_usec()
	for host: Node3D in [city.get_node("Surface"), yard]:
		var motion = city._courtyard_motion if host == yard else city._motion
		var slots := {}
		for joint in motion.joints:
			for piece in joint.pieces:
				slots.get_or_add(piece.mesh, {})[piece.index] = piece
		var group := Node3D.new() if auto else null
		if auto:
			host.add_child(group)
		for node in host.get_children():
			if not node is MultiMeshInstance3D or not node.has_meta("surface"):
				continue
			var family: String = node.get_meta("surface")
			var part := String(node.name).get_slice("__", 0).trim_prefix(family + "_")
			if family not in ["outpost_masonry", "outpost_wood"] or part not in [
					"box", "block", "gable", "rock", "shaft", "cap", "spire", "bell"]:
				continue
			var multi: MultiMesh = node.multimesh
			var material := node.material_override as ShaderMaterial
			if not material or multi.use_custom_data or not multi.use_colors or not node.visible:
				return false
			if materials.get_or_add(family, material) != material:
				return false
			var mesh: Mesh = meshes.get_or_add(part, multi.mesh)
			if mesh != multi.mesh and mesh.surface_get_arrays(0) != multi.mesh.surface_get_arrays(0):
				return false
			sources += 1
			var animated: Dictionary = slots.get(multi, {})
			total += multi.instance_count - animated.size()
			moving += animated.size()
			if auto and not _replace(node, group, mesh, material, animated):
				return false
	print("COUNT batches=", sources, " static=", total, " moving=", moving,
			" meshes=", meshes.size(), " materials=", materials.size(),
			" setup_ms=", (Time.get_ticks_usec() - started) * 0.001)
	return total > 0 and materials.size() == 2 and moving > 0


func _replace(node: MultiMeshInstance3D, group: Node3D, mesh: Mesh, material: ShaderMaterial,
		animated: Dictionary) -> bool:
	var source := node.multimesh
	var live := MultiMesh.new()
	if not animated.is_empty():
		live.transform_format = MultiMesh.TRANSFORM_3D
		live.use_colors = true
		live.mesh = source.mesh
		live.instance_count = animated.size()
	var slot := 0
	for i in source.instance_count:
		var pose := source.get_instance_transform(i)
		var tint := source.get_instance_color(i)
		if animated.has(i):
			live.set_instance_transform(slot, pose)
			live.set_instance_color(slot, tint)
			animated[i].mesh = live
			animated[i].index = slot
			slot += 1
			continue
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.material_override = material
		instance.transform = node.transform * pose
		instance.layers = node.layers
		instance.cast_shadow = node.cast_shadow
		instance.extra_cull_margin = node.extra_cull_margin
		instance.gi_mode = node.gi_mode
		# MultiMesh colors are already linear. The shader's source_color
		# instance uniform accepts a Color and converts it back to linear.
		instance.set_instance_shader_parameter(&"weather_tint", tint.linear_to_srgb())
		group.add_child(instance)
	if slot == 0:
		node.free()
	else:
		node.multimesh = live
	return slot == animated.size()
