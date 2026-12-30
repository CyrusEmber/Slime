extends "res://tests/test_mainland_play.gd"
## Fixed-input traversal with real gameplay owners. Capture frames OR measure, never both.
const Surface := preload("res://scripts/gen/kingdom_surface.gd")
const SEED_VALUE := 2485
const LOOK_FRAMES := 144
const CAPTURE_STRIDE := 3

var _samples := []
var _markers := []
var _segment := ""
var _segment_start := 0
var _previous := 0
var _directory := ""
var _capture_error := false
var _raw := false
var _viewport: RID
var _forest_center: Vector3
var _checkpoints: Array[String] = []
var _ledger: RefCounted
var _residency: Array[Dictionary] = []
var _shore: RefCounted


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var capture := args.find("--capture")
	var memory := "--residency" in args
	var dry_control := "--dry-control" in args
	if dry_control and "--shore" not in args:
		push_error("The dry control is only available for shore diagnostics")
		quit(1)
		return
	if "--shore" in args:
		if memory or capture >= 0 or root.size != Vector2i(3840, 2160):
			push_error("Shore profiling requires a separate 4K run")
			quit(1)
			return
		_shore = preload("res://tools/shore_probe.gd").new()
	if memory and capture >= 0:
		push_error("Record memory and images in separate processes")
		quit(1)
		return
	if capture >= 0 and capture + 1 < args.size():
		_directory = args[capture + 1]
		_raw = "--raw" in args
	if DisplayServer.get_name() == "headless" or (capture >= 0 and not DirAccess.dir_exists_absolute(_directory)):
		push_error("A GPU and an existing capture directory are required")
		quit(1)
		return
	var run_seed := SEED_VALUE
	var terrain_seed := -1
	for arg in args:
		if arg.begins_with("--seed=") or arg.begins_with("--terrain-seed="):
			var number := arg.get_slice("=", 1)
			if not number.is_valid_int() or int(number) < 0 or int(number) > 2147483647:
				quit(1)
				return
			if arg.begins_with("--seed="):
				run_seed = int(number)
			else:
				terrain_seed = int(number)
	seed(run_seed)
	var plan := Rules.new()
	if not plan.read_file(Rules.WORLD):
		quit(1)
		return
	var data := plan.draft()
	data.valley.mode = "mainland"
	if terrain_seed >= 0:
		data.valley.terrain_seed = terrain_seed
	if not plan.parse(data):
		quit(1)
		return
	var entry := Entry.instantiate()
	island = entry.get_node("Islet")
	island.pcg_plan = plan
	island.playable = true
	island.weather_seed_override = run_seed
	_viewport = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_viewport, not memory)
	root.add_child(entry)
	current_scene = entry
	if not island.opening.layer:
		push_error(plan.valley.mainland.error)
		quit(1)
		return
	body = island.course.player_state.body
	if memory:
		_ledger = island.activity.residency
	frame = plan.valley.mainland.cave.frame
	# Locate the sweep before starting the clock. A full tree search at the
	# gate otherwise becomes part of the last frame at this waypoint.
	var dense: Node3D
	for grove in island.find_children("ForestHLOD", "Node3D", true, false):
		if not dense or grove._poses.size() > dense._poses.size():
			dense = grove
	if not dense or dense._centers.is_empty():
		push_error("forest not found")
		quit(1)
		return
	_forest_center = dense.global_transform * dense._centers[0]
	# Direct traversal bypasses the journal's paused loading draws.
	var air_warmed := false
	var warm_compiles := 0
	if _shore:
		await _draw(12)
		var before := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)
		air_warmed = island.get_node("Water/Sea").warm_air_view()
		await _draw(63)
		warm_compiles = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW) - before
	else:
		await _draw(75)
	var graphics := island.find_child("Graphics", true, false)
	var options := {}
	for child in graphics.get_children():
		if child is OptionButton:
			options[child.name] = child.selected
	var settings := {"seed": run_seed, "size": str(root.size), "device": RenderingServer.get_video_adapter_name(),
			"api": RenderingServer.get_video_adapter_api_version(), "renderer": RenderingServer.get_current_rendering_method(),
			"terrain_seed": plan.valley.terrain_seed, "profile": island.activity.profile, "profile_version": island.activity.version,
			"options": options, "camera_fov": island.camera.fov, "rule_revision": FileAccess.get_sha256(Rules.WORLD),
			"route_revision": FileAccess.get_sha256(get_script().resource_path),
			"msaa": root.msaa_3d, "scale": root.scaling_3d_scale, "rate": Engine.physics_ticks_per_second,
			"shadows": island.find_child("Shadows", true, false).selected, "version": Engine.get_version_info().string}
	var physics := preload("res://tools/profile_spawn.gd").new() if "--timed-steps" in args else null
	if physics:
		physics.connect_steps(self)
	_previous = Time.get_ticks_usec()
	RenderingServer.frame_post_draw.connect(_record)
	var complete := await _traverse()
	if physics:
		physics.disconnect_steps(self)
	_check(settings.profile_version == island.activity.version and not graphics.policy.automatic
			and root.msaa_3d == settings.msaa and is_equal_approx(root.scaling_3d_scale, settings.scale),
			"stable quality and activity configuration")
	RenderingServer.frame_post_draw.disconnect(_record)
	if _shore:
		_check(_shore.finish(self) and root.msaa_3d == Viewport.MSAA_4X and root.scaling_3d_scale == 1.0
				and Engine.physics_ticks_per_second == 60, "native shore diagnostics")
		settings["diagnostics"] = "shore"
		settings["dry_control"] = dry_control
		settings["air_warmed"] = air_warmed
		settings["initial_draw_compiles"] = warm_compiles
	for checkpoint in _checkpoints:
		print(checkpoint)
	_check(complete and not _capture_error and not _samples.is_empty(), "completed activity route")
	if passed and memory:
		await _repeat_visits()
	elif passed:
		if physics:
			_check(not physics._steps.is_empty(), "physics intervals")
			physics.print_steps()
		settings["frames"] = _samples.size()
		settings["protocol"] = 2
		settings["capture"] = not _directory.is_empty()
		print("ROUTE_META ", JSON.stringify(settings))
		print("ROUTE_MARKERS ", JSON.stringify(_markers))
		for start in range(0, _samples.size(), 100):
			print("ROUTE_FRAMES ", JSON.stringify(_samples.slice(start, start + 100)))
	unload_current_scene()
	for i in 6:
		await process_frame
	if memory:
		_sample_memory("unloaded")
		var end: Dictionary = _residency.back()
		_check(end.reserved_cpu == 0 and end.reserved_gpu == 0, "no reads left after world exit")
		if passed:
			print("ROUTE_RESIDENCY ", JSON.stringify({"environment": settings, "samples": _residency}))
		print("PASS_ACTIVITY_RESIDENCY=", passed)
	else:
		print("PASS_ACTIVITY_ROUTE=", passed)
	quit(0 if passed else 1)


func _draw(count: int) -> void:
	for i in count:
		await RenderingServer.frame_post_draw


# Reading memory counters can synchronize with the renderer. Never take
# these samples in a timing run or emit them as a frame-time reference.
func _sample_memory(label: String) -> void:
	var row: Dictionary = _ledger.metrics()
	row.stage = label
	row.tick = Engine.get_physics_frames()
	row.static_bytes = OS.get_static_memory_usage()
	row.peak_static_bytes = OS.get_static_memory_peak_usage()
	row.renderer_bytes = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	row.resources_loaded = int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
	_residency.append(row)


func _repeat_visits() -> void:
	_sample_memory("checkpoint")
	var city: Node3D = island.course.colony.kingdom
	var gate := city.to_global(Vector3(0, 0.85, Surface.WAYPOST.y))
	var player: Node3D = island.course.player_state
	for cycle in 3:
		player.spawn("primitive", gate)
		body = player.body
		island.camera.arrive(gate, gate + Vector3.FORWARD * 3)
		await _draw(120)
		_check(body.body_center().distance_to(gate) < 3.0, "gate return")
		_sample_memory("gate_%d" % (cycle + 1))
		island.course.resources.respawn()
		body = player.body
		await _draw(120)
		_check(body.body_center().distance_to(player.checkpoint) < 3.0, "checkpoint return")
		_sample_memory("checkpoint_%d" % (cycle + 1))


func _mark(label: String) -> void:
	if _shore and label == "bank":
		_shore.start(self, island)
	elif _shore and label == "gate":
		_shore.stop(self)
	if _ledger:
		_sample_memory(label)
	_segment = label
	_segment_start = _samples.size()
	_markers.append([_segment_start, label])
	_checkpoints.append(str("CHECKPOINT ", label, " ", _segment_start, " ", body.body_center()))


func _record() -> void:
	var now := Time.get_ticks_usec()
	var camera := root.get_camera_3d()
	if not camera or not is_instance_valid(body):
		_capture_error = true
		return
	var eye := camera.global_position
	var forward := -camera.global_basis.z
	var at: Vector3 = body.body_center()
	var index := _samples.size() - _segment_start
	_samples.append([now - _previous, RenderingServer.viewport_get_measured_render_time_gpu(_viewport),
			eye.x, eye.y, eye.z, forward.x, forward.z, at.x, at.y, at.z, Engine.get_physics_frames()])
	_previous = now
	if _shore and _segment in ["bank", "dry"]:
		_shore.record(_samples.size() - 1, _segment, _viewport)
	if _directory.is_empty() or index % CAPTURE_STRIDE or index >= LOOK_FRAMES:
		return
	var image := root.get_texture().get_image()
	var path := _directory.path_join("%s-%03d" % [_segment, index / CAPTURE_STRIDE])
	if _raw:
		# Avoid blocking simulation on the cost of hundreds of 4K PNG encodes.
		image.convert(Image.FORMAT_RGB8)
		var file := FileAccess.open(path + ".rgb", FileAccess.WRITE)
		if not file or not file.store_buffer(image.get_data()):
			_capture_error = true
	elif image.save_png(path + ".png") != OK:
		_capture_error = true


func _traverse() -> bool:
	_mark("spawn")
	await _draw(48)
	if _local().z < 5.0 or island.opening.responded:
		return false
	_mark("climb")
	if not await _walk(Vector2(0, -22)):
		return false
	await _draw(18)
	_check(island.opening.responded and _local().z < -20.0, "outside the cave")
	_mark("return")
	if not await _walk(Vector2(0, 5)):
		return false
	_mark("bank")
	if not await _walk(Vector2(-3.8, 4)):
		return false
	await _draw(125)
	_check(island.course.player_state.water_amount >= 50.0, "shore reached water")
	_mark("dry")
	# The original return is on the ford, just 0.54 m from the cross drain.
	# Only the separate diagnostic control aims beyond its bank.
	var control := _shore != null and "--dry-control" in OS.get_cmdline_user_args()
	if not await _walk(Vector2(0, 4) if control else Vector2(0, 5)):
		return false
	await _draw(24)
	_check(_local().x > -1.0, "returned from water")
	var city: Node3D = island.course.colony.kingdom
	var gate := city.to_global(Vector3(0, 0.85, Surface.WAYPOST.y))
	var player: Node3D = island.course.player_state
	_mark("gate")
	player.spawn("primitive", gate)
	body = player.body
	island.camera.arrive(gate, gate + Vector3.FORWARD * 3)
	island.weather.set_review_hour(14.0)
	await _draw(90)
	_check(body.body_center().distance_to(gate) < 3.0, "gate landing")
	var focus := _forest_center
	var view := Camera3D.new()
	view.fov = island.camera.fov
	root.add_child(view)
	view.make_current()
	_mark("town")
	await _sweep(view, gate + Vector3(0, 2, -9), Vector3(12, 6, 19), Vector3(45, 34, 96))
	_mark("grove")
	await _sweep(view, focus, Vector3(5, 1, 12), Vector3(52, 37, 115))
	island.set_weather("rainy")
	island.weather.set_review_hour(22.0)
	_mark("weather")
	await _sweep(view, gate + Vector3(0, 1, -6), Vector3(1, 1, 9), Vector3(-6, 3, 13))
	view.free()
	island.camera.make_current()
	_mark("revive")
	island.course.resources.respawn()
	body = player.body
	await _draw(90)
	_check(body.body_center().distance_to(player.checkpoint) < 3.0, "checkpoint respawn")
	return passed


func _sweep(camera: Camera3D, focus: Vector3, near: Vector3, far: Vector3) -> void:
	for i in LOOK_FRAMES:
		var fraction := float(i) / (LOOK_FRAMES - 1)
		var distance := 0.5 - 0.5 * cos(TAU * fraction)
		var offset := near.lerp(far, distance).rotated(Vector3.UP, 0.32 * sin(TAU * fraction))
		camera.look_at_from_position(focus + offset, focus, Vector3.UP)
		await RenderingServer.frame_post_draw
	_check(root.get_camera_3d() == camera and camera.global_position.distance_to(focus + near) < 0.01,
			"return to close view " + _segment)
