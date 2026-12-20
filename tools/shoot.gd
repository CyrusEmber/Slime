extends SceneTree

## Render named islet views. User arguments: output label, then optional shot names.
const ISLET := preload("res://scenes/pcg_test.tscn")
const FRAME := Vector2i(1280, 720)
const WeatherState := preload("res://scripts/environment/weather_state.gd")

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
	var settings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/render.json"))
	if not requested_weather.is_empty() and WeatherState.resolve(settings, requested_weather).is_empty():
		push_error("Unknown SLIME_WEATHER preset '%s'." % requested_weather)
		quit(1)
		return
	scene.weather_preset = requested_weather
	var weather_seed := OS.get_environment("SLIME_WEATHER_SEED")
	if weather_seed != "":
		if not weather_seed.is_valid_int():
			push_error("Invalid SLIME_WEATHER_SEED")
			quit(1)
			return
		# Configure storm timing and both particle fields from the same seed on entry.
		scene.weather_seed_override = int(weather_seed)
	viewport.add_child(scene)
	if viewport.get_camera_3d() == null:
		push_error("Graybox scene did not finish building its camera.")
		quit(1)
		return
	if not _sample_weather(scene, directory):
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


func _sample_weather(scene: Node3D, directory: String) -> bool:
	var clock: Node = scene.weather
	var hour := OS.get_environment("SLIME_DAY_HOUR")
	if hour != "":
		if not hour.is_valid_float() or not is_finite(float(hour)) or float(hour) < 0 or float(hour) >= 24:
			push_error("SLIME_DAY_HOUR must be in [0, 24).")
			return false
		clock.set_review_hour(float(hour))
	var state: WeatherState = clock.state
	var input := OS.get_environment("SLIME_WEATHER_INPUTS")
	var seconds := OS.get_environment("SLIME_WEATHER_TIME")
	if input != "":
		var fields: Variant = JSON.parse_string(input)
		if not fields is Dictionary:
			push_error("Invalid SLIME_WEATHER_INPUTS")
			return false
		var initial := {}
		for key in ["wetness", "cover"]:
			if fields.has(key):
				var value: Variant = fields[key]
				if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(value) or value < 0 or value > 1:
					push_error("Invalid SLIME_WEATHER_INPUTS." + key)
					return false
				initial[key] = value
				fields.erase(key)
		if not fields.is_empty() and not scene.adjust_weather(fields):
			return false
		for key in initial:
			clock.inspect(key, initial[key])
	if seconds != "" and (not seconds.is_valid_float() or not is_finite(float(seconds)) or float(seconds) < 0 or float(seconds) > 3600):
		push_error("SLIME_WEATHER_TIME must be between 0 and 3600 seconds.")
		return false
	var sample := float(seconds) if seconds != "" else (0.0 if state.preset == "sunset" else 4.0)
	var start := state.snapshot()
	start.surfaces = clock.surfaces.snapshot()
	var ticks := floori(sample * 60.0)
	for step in ticks:
		clock.advance(1.0 / 60.0)
	clock.advance(sample - ticks / 60.0)
	clock.publish()
	var report := {"initial": start, "sample": state.snapshot(), "time": sample, "hour": clock.hour(),
			"island_seed": scene._environment_settings.beach_seed}
	report.sample.surfaces = clock.surfaces.snapshot()
	var file := FileAccess.open(directory.path_join("weather.json"), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(report, "  ", true, true))
	file.close()
	return true
