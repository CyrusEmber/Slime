extends SceneTree
## Fixed-step island replay. Pass a fresh label and --crest-water or --legacy-water.
const STEP := 1.0 / 60.0

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_valid_filename() or args[0] in [".", ".."]:
		quit(1)
		return
	var folder := ProjectSettings.globalize_path("res://screenshots/islet/" + args[0])
	if DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_recursive_absolute(folder) != OK:
		quit(1)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var view := SubViewport.new()
	view.size = Vector2i(1280, 720)
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
	var timings := PackedFloat32Array()
	var island = preload("res://scenes/pcg_test.tscn").instantiate()
	island.force_ripples = true
	view.add_child(island)
	if "spray_enabled" in island.get_node("Ripples"):
		island.get_node("Ripples").spray_enabled = false
	var sea = island.get_node("Water/Sea")
	var material: ShaderMaterial = sea.get_parent().material_override
	var level: float = material.get_shader_parameter("water_level")
	var camera: Camera3D = island.camera
	camera.fov = 34.0
	camera.look_at_from_position(Vector3(12.3, level + 1.35, -13.6), Vector3(11.2, level, -16.8))
	var slime = island.respawn_slime(Vector3(8.4, level, -8.2), 0.0, level)
	var previous: Vector3 = slime.body_center()
	var high := -INF
	var low := INF
	for tick in 360:
		await physics_frame
		var pos: Vector3 = slime.body_center()
		var velocity := (pos - previous) / STEP
		previous = pos
		velocity.y = 0
		if tick >= 120:
			var desired := Vector3.RIGHT * 2.2 if tick < 240 else Vector3.ZERO
			slime.apply_central_impulse((desired - velocity).limit_length(0.30) * slime.total_mass)
		if tick == 120:
			var focus := Vector3(10.8, level + 0.02, -8.2)
			camera.look_at_from_position(focus + Vector3(0.35, 2.2, 3.6) * 1.35, focus)
		if tick >= 60 and tick % 2 == 0:
			await RenderingServer.frame_post_draw
			if args.has("--crest-water"):
				if not sea.crest_preview or not sea.crest_preview.ready:
					push_error("Missing live Crest surface")
					quit(1)
					return
				var sample: Dictionary = sea.sample(camera, Vector2(pos.x, pos.z), 0.3)
				if sample.valid:
					high = maxf(high, sample.height)
					low = minf(low, sample.height)
			timings.append(RenderingServer.viewport_get_measured_render_time_gpu(view.get_viewport_rid()))
			var image := view.get_texture().get_image()
			if image.save_jpg(folder.path_join("%03d.jpg" % tick), 0.98) != OK:
				quit(1)
				return
	if args.has("--crest-water"):
		print("CREST_LIVE_QUERY range_m=", low, " to ", high)
		if not (is_finite(low) and is_finite(high) and high > low):
			quit(1)
			return
	timings.sort()
	print("CREST_VIEWPORT median_ms=", timings[75], " p95_ms=", timings[142])
	view.queue_free()
	for i in 6:
		await process_frame
	quit(0)
