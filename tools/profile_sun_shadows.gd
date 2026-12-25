extends SceneTree

## Hidden Forward+ comparison. Run via tools/profile-sun-shadows.ps1.
const Entry := preload("res://scenes/play_test.tscn")
const SAMPLES := 40
const MODES := ["base", "off", "24m", "18m", "12m", "four", "one", "small", "combo"]
var _failed := false
var _sun: DirectionalLight3D
var _parts := []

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
	_sun = island._weather_rig._sun
	print("INFO ", root.size, " ", RenderingServer.get_current_rendering_method(),
			" distance=", _sun.directional_shadow_max_distance, " mode=", _sun.directional_shadow_mode,
			" split=", _sun.directional_shadow_split_1, " fade=", _sun.directional_shadow_fade_start)
	if not _sun.shadow_enabled or _sun.directional_shadow_mode != DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS \
			or not is_equal_approx(_sun.directional_shadow_max_distance, 30.0):
		push_error("Expected Balanced shadows")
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
	print("COLUMNS view mode cpu_ms gpu_ms draws shadow_draws shadow_primitives")
	var capture := "--capture" in OS.get_cmdline_user_args()
	for k in 4:
		var view: Array = views[k]
		camera.look_at_from_position(view[1], view[2], Vector3.UP)
		for n in 60:
			await process_frame
		# Hold moving pieces and game state identical across all modes.
		paused = true
		_split(city, yard)
		if _parts.is_empty():
			push_error("No small pieces")
			quit(1)
			return
		for direction in [1, -1]:
			for j in MODES.size():
				var mode: String = MODES[j if direction == 1 else -1 - j]
				_apply(mode)
				for n in 20:
					await process_frame
				await _sample(view[0], mode)
		if capture:
			for i in MODES.size():
				_apply(MODES[i])
				camera.look_at_from_position(view[1], view[2], Vector3.UP)
				for n in 18:
					await process_frame
				for n in 8:
					camera.look_at_from_position(view[1].lerp(view[2], n * 0.018), view[2], Vector3.UP)
					for q in 2:
						await process_frame
					await RenderingServer.frame_post_draw
					var file := OS.get_environment("TMP").path_join("v%d-%03d.png" % [i + 1, k * 8 + n])
					if root.get_texture().get_image().save_png(file) != OK:
						_failed = true
		_apply("base")
		for part in _parts:
			part.extra.free()
		_parts.clear()
		paused = false
	camera.queue_free()
	unload_current_scene()
	for n in 5:
		await process_frame
	quit(1 if _failed else 0)


func _apply(mode: String) -> void:
	_sun.shadow_enabled = mode != "off"
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	var distance := float({"24m": 24, "18m": 18, "12m": 12, "combo": 18}.get(mode, 30))
	_sun.directional_shadow_max_distance = distance
	_sun.directional_shadow_split_1 = 8.1 / distance
	if mode == "four":
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		_sun.directional_shadow_split_1 = 0.1
	elif mode == "one":
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	var split := mode in ["small", "combo"]
	for part in _parts:
		part.node.multimesh = part.large if split else part.source
		part.extra.visible = split


func _sample(view: String, mode: String) -> void:
	var rid := root.get_viewport_rid()
	var cpu := []
	var gpu := []
	var draws := 0.0
	var shadow := 0.0
	var primitives := 0.0
	for n in SAMPLES:
		await process_frame
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		shadow += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,
				RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		primitives += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,
				RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	cpu.sort()
	gpu.sort()
	var mid := SAMPLES >> 1
	if gpu[mid] <= 0 or cpu[mid] <= 0 or draws <= 0 or (mode != "off" and primitives <= 0):
		_failed = true
	print("DATA %s %s %.3f %.3f %.1f %.1f %.0f" % [view, mode, cpu[mid], gpu[mid],
			draws / SAMPLES, shadow / SAMPLES, primitives / SAMPLES])


func _split(city: Node3D, yard: Node3D) -> void:
	var count := 0
	for host: Node3D in [city.get_node("Surface"), yard]:
		var motion = city._courtyard_motion if host == yard else city._motion
		var slots := {}
		for joint in motion.joints:
			for piece in joint.pieces:
				slots.get_or_add(piece.mesh, {})[piece.index] = true
		for node in host.get_children():
			if not node is MultiMeshInstance3D or not node.has_meta("surface") or not node.visible:
				continue
			var family: String = node.get_meta("surface")
			var shape := String(node.name).get_slice("__", 0).trim_prefix(family + "_")
			if family not in ["outpost_masonry", "outpost_wood"] or shape not in ["box", "block", "rock", "shaft", "cap", "bell", "spire", "gable"]:
				continue
			var source: MultiMesh = node.multimesh
			if not node.cast_shadow or source.use_custom_data or not source.use_colors:
				continue
			var animated: Dictionary = slots.get(source, {})
			var small := []
			var large := []
			for i in source.instance_count:
				var extent: Vector3 = (node.global_transform * source.get_instance_transform(i)).basis.get_scale().abs() * source.mesh.get_aabb().size
				if not animated.has(i) and extent[extent.max_axis_index()] <= 0.6 and extent[extent.min_axis_index()] <= 0.15:
					small.append(i)
				else:
					large.append(i)
			if small.is_empty():
				continue
			var extra := MultiMeshInstance3D.new()
			extra.visible = false
			extra.transform = node.transform
			extra.multimesh = _subset(source, small)
			extra.material_override = node.material_override
			extra.layers = node.layers
			extra.gi_mode = node.gi_mode
			extra.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			host.add_child(extra)
			count += small.size()
			_parts.append({"node": node, "source": source, "large": _subset(source, large), "extra": extra})
	print("INFO small=", count, " batches=", _parts.size())


func _subset(source: MultiMesh, indices: Array) -> MultiMesh:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = source.mesh
	multi.instance_count = indices.size()
	for j in indices.size():
		multi.set_instance_transform(j, source.get_instance_transform(indices[j]))
		multi.set_instance_color(j, source.get_instance_color(indices[j]))
	return multi
