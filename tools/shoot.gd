extends SceneTree

## Render named islet views. User arguments: output label, then optional shot names.
const ISLET := preload("res://scenes/pcg_test.tscn")
const FRAME := Vector2i(1280, 720)

func _initialize() -> void:
	_capture.call_deferred()

func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	var label := args[0] if args.size() else "latest"
	if not label.is_valid_filename() or label in [".", ".."]:
		push_error("Supply a filename-safe capture label.")
		quit(1)
		return
	var directory := ProjectSettings.globalize_path("res://screenshots/islet/" + label)
	if FileAccess.file_exists(directory.path_join("shots.json")):
		push_error("Capture already exists. Choose a fresh label: " + label)
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		push_error("Could not create " + directory)
		quit(1)
		return
	var viewport := SubViewport.new()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	viewport.size = FRAME
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var scene := ISLET.instantiate()
	var requested_weather := OS.get_environment("SLIME_WEATHER")
	if not requested_weather.is_empty() and requested_weather not in ["sunset", "rainy"]:
		push_error("SLIME_WEATHER must be sunset or rainy.")
		quit(1)
		return
	scene.weather_preset = requested_weather
	viewport.add_child(scene)
	if viewport.get_camera_3d() == null:
		push_error("Graybox scene did not finish building its camera.")
		quit(1)
		return
	var shots: Array = scene.camera_settings["shots"]
	var requested := args.slice(1)
	for name_arg in requested:
		if not shots.any(func(shot): return shot["name"] == name_arg):
			push_error("Unknown shot: " + name_arg)
			quit(1)
			return
	var report := {}
	var metrics := {}
	for shot in shots:
		var shot_name: String = shot["name"]
		if not requested.is_empty() and not requested.has(shot_name):
			continue
		scene.aim_camera(shot)
		for frame in 30:
			await process_frame
		var start_usec := Time.get_ticks_usec()
		for frame in 60:
			await RenderingServer.frame_post_draw
		var frame_ms := (Time.get_ticks_usec() - start_usec) / 60000.0
		await RenderingServer.frame_post_draw
		var shot_image := viewport.get_texture().get_image()
		if shot_image == null or shot_image.save_png(directory.path_join(shot_name + ".png")) != OK:
			push_error("Capture failed for " + shot_name)
			quit(1)
			return
		var pos: Vector3 = scene.camera.global_position
		report[shot_name] = {"eye": [pos.x, pos.y, pos.z], "target_xz": shot["target_xz"],
			"fov_deg": scene.camera.fov, "resolution": [FRAME.x, FRAME.y],
			"weather": scene.weather_preset}
		metrics[shot_name] = {
			"frame_ms": frame_ms,
			"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			"primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		}
		print("METRIC ", shot_name, " ", metrics[shot_name])
	var file := FileAccess.open(directory.path_join("shots.json"), FileAccess.WRITE)
	if file == null:
		push_error("Could not write shot settings.")
		quit(1)
		return
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	var metrics_file := FileAccess.open(directory.path_join("render_metrics.json"), FileAccess.WRITE)
	if metrics_file == null:
		push_error("Could not write render metrics.")
		quit(1)
		return
	metrics_file.store_string(JSON.stringify(metrics, "  "))
	metrics_file.close()
	print("ISLET_CAPTURE ", directory, " ", report.keys())
	quit()
