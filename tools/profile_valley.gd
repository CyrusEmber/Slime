extends SceneTree

## Hidden GPU benchmark. Append -- --chia to visit the night shallows.
## For contacts use SLIME_PROBE_TIMING=1 and --fixed-fps 60 ... -- --replay.
const Regions := preload("res://scripts/gen/poi_regions.gd")
const Surface := preload("res://scripts/gen/kingdom_surface.gd")
const WARMUP := 68
const FRAMES := 192
const SHALLOWS := [Vector3(0.89, 0.65, -1.87), Vector3(0.59, 0.65, -1.54), Vector3(1.19, 0.65, -2.26)]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var replay := "--replay" in OS.get_cmdline_user_args()
	var chia := replay or "--chia" in OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or (replay and OS.get_environment("SLIME_PROBE_TIMING") != "1"):
		push_error("Use a GPU and real frame timing, or enable the fixed-step chia contact probe")
		quit(1)
		return
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	print("PROFILE ", RenderingServer.get_video_adapter_name(), " ", RenderingServer.get_current_rendering_driver_name(),
			" ", root.size, " warmup=", 74 if replay else WARMUP, " frames=", 100 if replay else FRAMES)
	# Reverse the order on the second pass to expose warmup and clock drift.
	for valley: bool in ([true] if replay else [false, true, true, false]):
		if not await _visit(valley, chia, replay):
			push_error("Valley performance sample failed")
			quit(1)
			return
		unload_current_scene()
		for frame in 12:
			await process_frame
	print("PASS_VALLEY_PROFILE=true")
	quit(0)


func _visit(valley: bool, chia: bool, replay: bool) -> bool:
	seed(2485)
	var plan := Regions.new()
	if not plan.read_file(Regions.WORLD) or not plan.valley:
		return false
	if not valley:
		plan.valley = null
		plan.regions.resize(6)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	var island := entry.get_node("Islet")
	island.pcg_plan = plan
	island.playable = true
	island.weather_seed_override = 5821
	var start := Time.get_ticks_msec()
	root.add_child(entry)
	current_scene = entry
	if "--world" in OS.get_cmdline_user_args():
		var build_ms := (Time.get_ticks_msec() - start)
		await RenderingServer.frame_post_draw
		var first_ms := Time.get_ticks_msec()
		for frame in WARMUP:
			await process_frame
		var initial := OS.get_static_memory_usage()
		for frame in FRAMES:
			await process_frame
		print("WORLD build_ms=", build_ms, " first_ms=", first_ms, " memory_mb=",
				initial / 1048576.0, " growth_mb=", (OS.get_static_memory_usage() - initial) / 1048576.0)
		return true
	var label := "valley" if valley else "control"
	print("PROFILE ", label, " load_ms=", Time.get_ticks_msec() - start, " scale=", root.scaling_3d_scale,
			" msaa=", root.msaa_3d, " shadows=", island.find_child("Shadows", true, false).selected,
			" history=", island.find_child("SunDenoise", true, false).selected)
	if chia:
		return await _night_shore(island, label, replay)
	island.weather.set_review_hour(15.5)
	var course: Node3D = island.course
	var gate: Vector3 = course.colony.kingdom.to_global(Vector3(0, 0.85, Surface.WAYPOST.y))
	course.player_state.spawn("primitive", gate)
	island.camera.arrive(gate, gate + Vector3.FORWARD * 3)
	if not await _sample(label + " gate"):
		return false
	if "--game" in OS.get_cmdline_user_args():
		return true
	var x: float = course.origin.x
	while x < 50 and course.resources.terrain.height_at(x, 4.35) > -0.18:
		x += 0.1
	if x >= 50:
		return false
	var bank := Vector3(x, 0.55, 4.35)
	course.player_state.spawn("primitive", bank)
	island.camera.arrive(bank, Vector3(x, 0, 0))
	island.set_weather("mist")
	if not await _sample(label + " bank"):
		return false
	if valley:
		island.set_weather("sunset")
		island.weather.set_review_hour(15.5)
		# Keep the initial four visits in the same order as the baseline.
		for id in [7, 8, 11, 12, 9, 10]:
			if not plan.valley.routes.access.has(id):
				return false
			var at: Vector2 = plan.valley.routes.access[id]
			var spawn := Vector3(at.x, island.height_at(at.x, at.y) + 0.85, at.y)
			course.player_state.spawn("primitive", spawn)
			island.camera.arrive(spawn, spawn + Vector3(-4, -0.4, 5 if id == 11 else -4))
			if not await _sample("site%d" % id):
				return false
	return true


func _night_shore(island: Node3D, label: String, replay: bool) -> bool:
	island.set_weather("mist")
	island.weather.set_review_hour(22.0)
	var course: Node3D = island.course
	var player = course.player_state
	for item in course.resources.loose:
		if item.kind != "chia_seed" or item.freeze:
			continue
		var seed_position: Vector3 = item.global_position
		for tick in 16:
			await physics_frame
		if not player.resize(0.92):
			return false
		var poses := SHALLOWS.duplicate()
		if replay:
			# Same five visits every run, including sustained and intermittent ground support.
			poses = [SHALLOWS[1], SHALLOWS[0], SHALLOWS[2], Vector3(0.4, 0.55, 0), Vector3(-1.5, 0.99, 0)]
		for i in poses.size():
			var at: Vector3 = seed_position + poses[i]
			player.spawn("primitive", at)
			player.water_amount = player.evolution.capacity
			island.camera.arrive(at, seed_position + Vector3(-0.8, 0, 0.52))
			island.camera._orbit_pitch = deg_to_rad(2.2)
			if replay:
				if not await _contacts(player.body, i):
					return false
			elif not await _sample("%s chia%d" % [label, i]):
				return false
			if i < SHALLOWS.size() and not player.body.touches_water():
				return false
		return true
	return false


func _contacts(body: Node3D, index: int) -> bool:
	var cage := body.get_node("Slime")
	for frame in 74:
		await process_frame
	var steps := Engine.get_physics_frames()
	var query := PackedInt64Array()
	var update := PackedInt64Array()
	var vertices := PackedByteArray()
	var supported := 0
	for frame in 100:
		await process_frame
		var metrics: Dictionary = cage.get_metrics()
		if not metrics.has("ns"):
			return false
		query.append(metrics.ns.query)
		update.append(metrics.ns.update)
		vertices.append_array(body.body_surface_points().to_byte_array())
		supported += int(metrics.supported)
	query.sort()
	update.sort()
	print("SHORE ", index, " body=", body.body_center(), " support=", supported, " trace=", hash(vertices),
			" query_us=", query[50] / 1000.0, " update_us=", update[50] / 1000.0)
	return not vertices.is_empty() and Engine.get_physics_frames() - steps == query.size()


func _sample(label: String) -> bool:
	var viewport := root.get_viewport_rid()
	for frame in WARMUP:
		await process_frame
	var samples := PackedFloat64Array()
	var gpu := 0.0
	var steps := Engine.get_physics_frames()
	var start := Time.get_ticks_usec()
	var previous := start
	for frame in FRAMES:
		await process_frame
		var now := Time.get_ticks_usec()
		samples.append((now - previous) * 0.001)
		previous = now
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
	if gpu <= 0 or previous <= start:
		return false
	var mean := (previous - start) * 0.001 / FRAMES
	samples.sort()
	print("PERF %s fps=%.1f ms=%.2f median=%.2f p95=%.2f p99=%.2f gpu=%.2f steps=%.2f" % [label, 1000 / mean,
			mean, samples[FRAMES / 2], samples[floori(FRAMES * 0.95)], samples[floori(FRAMES * 0.99)], gpu / FRAMES,
			float(Engine.get_physics_frames() - steps) / FRAMES])
	return true
