extends SceneTree

## Run through capture.py. Use --fixed-fps 60 for paired stills and movies only.
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(2485)
	var args := OS.get_cmdline_user_args()
	var output := args[0]
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	var island := entry.get_node("Islet")
	island.weather_preset = "sunset"
	island.weather_seed_override = 2485
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.add_child(entry)
	current_scene = entry
	for i in 120:
		await process_frame
	island.set_weather("sunset")
	island.weather.set_review_hour(15.0)
	var origin: Vector3 = island.pcg_plan.valley.mainland.cave.frame.origin
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = island.camera.fov
	camera.far = island.camera.far
	camera.position = origin + Vector3(112, 53, -104)
	camera.look_at(origin + Vector3(0, 75, 0))
	camera.make_current()
	var dragon := island.get_node_or_null("Dragon")
	if args.has("distant"):
		if not dragon:
			quit(1)
			return
		dragon.set_process(false)
		dragon.seek_flight(3.0)
		var focus: Vector3 = dragon.body.global_position
		for metres in [350, 2000, 3000, 900]:
			camera.position = focus + Vector3(0.82, 0, -0.57).normalized() * metres - Vector3.UP * 44
			camera.look_at(focus)
			for i in 8:
				dragon.seek_flight(3.0)
				await RenderingServer.frame_post_draw
			print("DRAGON_DISTANCE ", metres, " far=", camera.far)
			if not args.has("measure"):
				var path := output.path_join("range_%dm.png" % metres)
				if root.get_texture().get_image().save_png(path) != OK:
					quit(1)
					return
	print("DRAGON_VIEW ", origin, " ", camera.fov, " ", root.size, " ", RenderingServer.get_video_adapter_name())
	for i in 60:
		await process_frame
	if args.has("measure"):
		await _measure(dragon, output)
		return
	if args.has("candidate") and not dragon:
		push_error("Dragon missing from candidate")
		quit(1)
		return
	if dragon:
		dragon.set_process(false)
	var frames := 360 if args.has("movie") else 1
	for i in frames:
		if dragon:
			dragon.seek_flight(i / 60.0 if frames > 1 else 3.0)
		await RenderingServer.frame_post_draw
		if i % 2 == 0:
			var file := "%04d.png" % (i / 2) if frames > 1 else "flight.png"
			if root.get_texture().get_image().save_png(output.path_join(file)) != OK:
				quit(1)
				return
	print("DRAGON_DONE")
	quit()


func _measure(dragon: Node, output: String) -> void:
	if not dragon:
		quit(1)
		return
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	dragon.set_process(false)
	var data := [[], [], []]
	var passes := [0, 1, 2, 2, 0, 1, 1, 2, 0]
	var count := 360 if OS.get_cmdline_user_args().has("dense") else 180
	# Balance first, second and last place across the three rounds.
	for mode in passes:
		dragon.visible = mode != 0
		for i in count + 60:
			var start := Time.get_ticks_usec()
			if mode:
				dragon.seek_flight(maxi(i - 60, 0) * 6.0 / count)
				if mode == 1:
					dragon.wake.visible = false
					dragon.trails.visible = false
			await RenderingServer.frame_post_draw
			if i >= 60:
				data[mode].append([Time.get_ticks_usec() - start,
					RenderingServer.viewport_get_measured_render_time_gpu(rid),
					RenderingServer.viewport_get_measured_render_time_cpu(rid),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	var summary := {}
	for mode in 3:
		var rows: Array = data[mode]
		var columns := ["frame_us", "viewport_gpu_ms", "viewport_cpu_ms", "draws", "primitives"]
		var result := {}
		for index in columns.size():
			var values := []
			for row in rows:
				values.append(row[index])
			values.sort()
			result[columns[index]] = [values[values.size() / 2], values[int(values.size() * 0.95)]]
			if index == 0:
				result["fps"] = 1.0e6 * values.size() / values.reduce(func(a, b): return a + b)
		summary[["off", "body", "full"][mode]] = result
		print("DRAGON_PERF ", mode, " ", result)
	if summary.full.viewport_gpu_ms[0] <= 0.0:
		push_error("Missing viewport timestamps")
		quit(1)
		return
	var file := FileAccess.open(output.path_join("frames.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"adapter": RenderingServer.get_video_adapter_name(),
			"size": str(root.size), "median_p95": summary, "samples": data,
			"order": passes, "frames_per_pass": count}))
	file.close()
	print("DRAGON_DONE")
	quit()
