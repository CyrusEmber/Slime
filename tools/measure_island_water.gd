extends SceneTree
## Run with capture.py --fixed-fps 60 --script ... -- label

const Data := preload("res://scripts/environment/crest_data.gd")
const Solver := preload("res://scripts/environment/crest_simulation.gd")
const RUNS := "res://docs/performance/water/runs/"
var _gpu_frames: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var label := args[0] if not args.is_empty() else ""
	var render_profile := "baseline"
	for arg in args:
		if arg.begins_with("--render-profile="):
			render_profile = arg.trim_prefix("--render-profile=")
	if not label.is_valid_filename() or label in ["", ".", ".."] or label.begins_with("--"):
		push_error("Supply a fresh water measurement label.")
		quit(1)
		return
	if (args.size() == 1 or args.has("--wake-benchmark")) and FileAccess.file_exists(RUNS + label + ".json"):
		push_error("Water record already exists for " + label)
		quit(1)
		return
	if args.has("--wake-benchmark"):
		var single := _measure_wakes(false)
		var broad := _measure_wakes(true)
		var ok := not single.is_empty() and not broad.is_empty() and _save_run(label, {
			"kind": "local_solver", "step_hz": 60, "queries": 3, "scale": 4,
			"warmup_steps_per_path": 100, "alternating_batch_size": 50,
			"single_sphere": single, "broad_source": broad})
		quit(int(not ok))
		return
	seed(2485)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	var profile_gpu := args.has("--gpu-stages")
	if profile_gpu:
		entry.get_node("Islet").weather_preset = "sunset"
	var lighting := OS.get_cmdline_user_args().has("--lighting")
	root.add_child(entry)
	current_scene = entry
	var sea := entry.get_node("Islet/Water/Sea")
	if not sea:
		quit(1)
		return
	if lighting:
		# The restoration check compares two different frames. Hold the source
		# illumination constant while the camera and ocean keep moving.
		var island := entry.get_node("Islet")
		island.set_weather("sunset")
		island.weather.set_review_hour(18.0)
	var preview = sea.crest_preview
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for i in 180:
		await process_frame
		if preview.ready:
			break
	if not preview.ready:
		quit(1)
		return
	if render_profile != "baseline":
		_configure_render_profile(sea, render_profile)
	print("ISLAND_LIVE damping=", preview.tuning.dynamic._Damping, " horizontal=",
			preview.tuning.dynamic._HorizontalDisplace, " foam=", preview.tuning.foam._WaveFoamStrength)
	var layers := ["DepthLod", "FlowLod", "DynamicWavesLod", "AnimatedWavesLod", "FoamLod"]
	if lighting:
		preview.tuning.camera.environment = 1.0
		sea.island_shadows = true
		if not await sea.switch_water("Island", null, ""):
			quit(1)
			return
		preview = sea.crest_preview
		layers.append("ShadowLod")
	if preview.enabled_layers != layers \
			or preview.tuning.dynamic._Damping != 0.05 or preview.tuning.dynamic._HorizontalDisplace != 3.0 \
			or preview.tuning.foam._WaveFoamStrength != 1.0 or preview.tuning.speed != 10.0 \
			or preview.tuning.interaction._Radius != 1.0 or preview.tuning.interaction._Weight != 1.0:
		quit(1)
		return
	if OS.get_cmdline_user_args().has("--dive"):
		var ok := await _dive(entry.get_node("Islet"), sea, label)
		quit(int(not ok))
		return
	if OS.get_cmdline_user_args().has("--surface"):
		var ok := await _surface(entry.get_node("Islet"), sea, label)
		await process_frame
		entry.queue_free()
		await process_frame
		await process_frame
		quit(int(not ok))
		return
	if OS.get_cmdline_user_args().has("--calm-entry") or OS.get_cmdline_user_args().has("--contact-entry"):
		var stable := await _calm_entry(entry.get_node("Islet"), sea)
		quit(int(not stable))
		return
	if OS.get_cmdline_user_args().has("--steering") or OS.get_cmdline_user_args().has("--wake-views"):
		var passed := await _steering(entry.get_node("Islet"), sea, label)
		quit(int(not passed))
		return
	var cpu := []
	var gpu := []
	var ages := []
	var peak := 0
	if profile_gpu:
		entry.get_node("Islet").set_weather("sunset")
		if args.has("--shallow-steps"):
			RenderingServer.call_on_render_thread(preview._sim.shallow.solver.set.bind("profile_steps", true))
		RenderingServer.call_on_render_thread(preview._sim.set.bind("profile_gpu", true))
	for i in 180:
		await process_frame
		if profile_gpu:
			RenderingServer.call_on_render_thread(_read_gpu_frame)
		var result: Dictionary = preview.sample_fields(sea.get_parent(), Vector2(12, 12), 0.2)
		if i < 60:
			continue
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		peak = maxi(peak, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
		if not result.is_empty():
			ages.append(Engine.get_physics_frames() - result.tick)
	print("ISLAND ", RenderingServer.get_video_adapter_name(), " ", root.size, " ", entry.get_node("Islet").weather_preset,
			" peak bytes ", peak, " samples ", ages.size(), " phase ", sea._elapsed)
	print("ISLAND_GPU buffer_bytes=", preview._sim.buffer_bytes, " fft=", preview._sim.fft_dispatches,
			" rejected=", preview.rejected, " dropped=", preview.dropped)
	var stages := {}
	var beach_steps := {}
	if profile_gpu:
		RenderingServer.call_on_render_thread(preview._sim.set.bind("profile_gpu", false))
		if args.has("--shallow-steps"):
			RenderingServer.call_on_render_thread(preview._sim.shallow.solver.set.bind("profile_steps", false))
		await process_frame
		if _gpu_frames.size() < 120:
			push_error("Incomplete water timestamp frames: %d" % _gpu_frames.size())
			quit(1)
			return
		var frames := _gpu_frames.slice(-120)
		for stage in frames[0]:
			var values := []
			for sample in frames:
				if not sample.has(stage) or sample[stage] < 0:
					push_error("Invalid water stage " + stage)
					quit(1)
					return
				values.append(sample[stage])
			var stats := _series(values)
			if stage.begins_with("Beach/"):
				beach_steps[stage.trim_prefix("Beach/")] = stats
			else:
				stages[stage] = stats
			print("WATER_STAGE ", stage, " ", stats.p50, " ", stats.p95)
		if args.has("--shallow-steps") and beach_steps.size() != 7:
			push_error("Missing shallow water GPU steps")
			quit(1)
			return
	var path := "res://screenshots/islet/" + label + ".png"
	if FileAccess.file_exists(path) or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir())) != OK:
		quit(1)
		return
	var saved := root.get_texture().get_image().save_png(path)
	var ok := saved == OK and ages.size() == 120 and _save_run(label, {
		"kind": "island_viewport", "resolution": [root.size.x, root.size.y], "seed": 2485,
		"weather": entry.get_node("Islet").weather_preset, "layers": layers, "warmup_frames": 60,
		"render_profile": render_profile,
		"cpu_ms": _series(cpu), "gpu_ms": _series(gpu), "query_age_ticks": _series(ages),
		"peak_video_memory_bytes": peak, "solver_buffer_bytes": preview._sim.buffer_bytes,
		"fft_dispatches": preview._sim.fft_dispatches, "rejected": preview.rejected,
		"dropped": preview.dropped, "screenshot": path, "compute_stages_ms": stages,
		"beach_steps_ms": beach_steps})
	quit(int(not ok))


func _configure_render_profile(sea: Node, profile: String) -> void:
	var surface := sea.get_parent().material_override as ShaderMaterial
	match profile:
		"foam":
			surface.set_shader_parameter("_Crest_FoamEnabled", false)
			surface.set_shader_parameter("_Crest_ShorelineFoam", false)
		"reflection":
			surface.set_shader_parameter("reflection_active", false)
			if sea._camera and sea._camera._target:
				sea._camera._target.render_target_update_mode = SubViewport.UPDATE_DISABLED
		"caustics":
			surface.set_shader_parameter("_Crest_CausticsEnabled", false)
		"optics":
			surface.set_shader_parameter("_Crest_RefractionEnabled", false)
			surface.set_shader_parameter("_Crest_RefractionStrength", 0.0)
		"normals":
			surface.set_shader_parameter("_Crest_NormalMapEnabled", false)
		"surface-off":
			sea.get_parent().mesh = null
		"volume-off":
			if sea._camera:
				sea._camera._quad.visible = false
				sea._camera._line.visible = false
		_:
			push_error("Unknown water render profile: " + profile)


func _read_gpu_frame() -> void:
	var rd := RenderingServer.get_rendering_device()
	var start := -1
	var last := -1
	var beach_mark := -1
	var sample := {}
	for i in rd.get_captured_timestamps_count():
		var marker := rd.get_captured_timestamp_name(i)
		if marker.begins_with("Beach/") and beach_mark >= 0:
			# The 100 Hz beach clock can advance twice in one 60 Hz frame.
			var now := rd.get_captured_timestamp_gpu_time(i)
			sample[marker] = sample.get(marker, 0.0) + (now - beach_mark) / 1e6
			beach_mark = now
			continue
		if not marker.begins_with("Water/"):
			continue
		var stamp := rd.get_captured_timestamp_gpu_time(i)
		if marker == "Water/Begin":
			start = stamp
		elif start >= 0:
			if marker == "Water/BeachInput":
				beach_mark = stamp
			elif marker == "Water/Beach" and beach_mark > last:
				sample["Beach/Expansion"] = (stamp - beach_mark) / 1e6
			sample[marker.trim_prefix("Water/")] = (stamp - last) / 1e6
			if marker == "Water/Publish":
				sample.Total = (stamp - start) / 1e6
				_gpu_frames.append.call_deferred(sample)
				return
		last = stamp


func _series(samples: Array) -> Dictionary:
	var ordered := samples.duplicate()
	ordered.sort()
	var count := ordered.size()
	var p50 = ordered[count / 2]
	var p95 = ordered[floori(0.95 * count)]
	print("p50/p95/max ", p50, " ", p95, " ", ordered.back())
	return {"count": count, "p50": p50, "p95": p95, "max": ordered.back(),
			"mean": float(samples.reduce(func(a, b): return a + b)) / count, "samples": samples}


func _save_run(label: String, report: Dictionary) -> bool:
	var path := RUNS + label + ".json"
	if FileAccess.file_exists(path) or DirAccess.make_dir_recursive_absolute(RUNS) != OK:
		push_error("Cannot create a fresh water record at " + path)
		return false
	var hashes := {}
	for source in [Data.ISLAND_PATH, "res://scripts/environment/crest_simulation.gd",
			"res://scripts/environment/crest_data.gd", Solver.FFT.resource_path,
			Solver.FIELDS.resource_path, "res://scripts/environment/crest_shallow.gd",
			"res://assets/shaders/environment/crest_shallow.glsl", get_script().resource_path]:
		hashes[source] = FileAccess.get_sha256(source)
	report.merge({"schema": 1, "label": label, "utc": Time.get_datetime_string_from_system(true) + "Z",
			"godot": Engine.get_version_info().string, "gpu": RenderingServer.get_video_adapter_name(),
			"driver": RenderingServer.get_current_rendering_driver_name(),
			"renderer": RenderingServer.get_current_rendering_method(), "source_sha256": hashes})
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		push_error("Cannot open " + path)
		return false
	file.store_line(JSON.stringify(report))
	file.flush()
	var saved := file.get_error() == OK
	file.close()
	if saved:
		print("WATER_RECORD ", path)
	return saved


func _measure_wakes(broad: bool) -> Dictionary:
	var profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Data.ISLAND_PATH))
	var solvers: Array[Solver] = [Solver.new(), Solver.new()]
	var report := _compare_wakes(profile, solvers, broad)
	for sim in solvers:
		sim.close()
	return report


func _compare_wakes(profile: Dictionary, solvers: Array[Solver], broad: bool) -> Dictionary:
	var points := PackedVector4Array([Vector4(7.25, -1.5, 0, 0), Vector4.ZERO, Vector4(1.25, 2.75, 0, 0)])
	var pulse := [{"position": Vector3.ZERO, "velocity": Vector3(1, -1, 0), "radius": 1.0}]
	for idx in 2:
		var data := Data.new()
		if not data.configure_island(profile) or not solvers[idx].start(data, 1, false, idx == 1):
			push_error("Wake benchmark setup failed")
			return {}
		if broad:
			solvers[idx].set_inputs([{"layer": "DynamicWavesLod", "value": Vector4(0.02, 0, 0, 0),
					"transform": Transform3D.IDENTITY.scaled(Vector3.ONE * 8192.0)}])
	var samples := [[], []]
	for batch in 22:
		for idx in ([0, 1] if batch % 2 == 0 else [1, 0]):
			var sim := solvers[idx]
			for step in 50:
				var begin := Time.get_ticks_usec()
				if not sim.submit(1.0 / 60, Vector2.ZERO, 4.0, points, pulse):
					push_error("Wake benchmark submission failed")
					return {}
				var values := sim.fetch()
				var elapsed := Time.get_ticks_usec() - begin
				if values.size() != points.size() or not values[0].AnimatedWavesLod.is_finite():
					push_error("Wake benchmark readback failed")
					return {}
				if batch >= 2:
					samples[idx].append(elapsed)
	print("WAKE_BENCHMARK broad=", broad, " dense then automatic in microseconds")
	return {"dense_us": _series(samples[0]), "automatic_us": _series(samples[1]),
			"dense_buffer_bytes": solvers[0].buffer_bytes, "automatic_buffer_bytes": solvers[1].buffer_bytes}


func _dive(island: Node, sea: Node, label: String) -> bool:
	var level: float = sea.contacts.level
	island.course.player_state.water_learned = true
	island.course.player_state.spawn("water", Vector3(11.2, level - 0.2, -16.8))
	var slime: SoftBody3D = sea.contacts.target
	var camera: Camera3D = island.camera
	for i in 150:
		await physics_frame
	var start: float = slime.body_center().y
	var ctrl := InputEventKey.new()
	ctrl.physical_keycode = KEY_CTRL
	ctrl.pressed = true
	Input.parse_input_event(ctrl)
	Input.flush_buffered_events()
	# Background captures leave the mouse uncaptured, so orbit input is ignored.
	camera._orbit_pitch = -150.0 * camera.ORBIT_SENSITIVITY
	var grounded := 0
	var saved := true
	for frame in 180:
		await physics_frame
		if slime.is_grounded():
			grounded += 1
		if frame in [15, 179]:
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			image.resize(800, 450, Image.INTERPOLATE_LANCZOS)
			if image.save_png("res://.godot/%s-%d.png" % [label, frame]) != OK:
				saved = false
	var bottom: float = slime.body_center().y
	var up := -camera.global_basis.z.y
	var distance := camera.global_position.distance_to(slime.body_center())
	print("DIVE start=", start, " bottom=", bottom, " grounded=", grounded,
			" camera=", camera.global_position, " up=", up, " held=", Input.is_action_pressed("crawl"))
	ctrl = ctrl.duplicate()
	ctrl.pressed = false
	Input.parse_input_event(ctrl)
	Input.flush_buffered_events()
	for i in 180:
		await physics_frame
	var center: Vector3 = slime.body_center()
	var water: Dictionary = sea.sample(slime, Vector2(center.x, center.z), sea.crest_preview.floating_box._ObjectWidth * 0.5)
	print("DIVE released=", center.y, " support=", water.get("support_height"), " distance=", distance)
	return saved and grounded > 0 and bottom < level - 0.5 and up > 0.0 and distance > 0.5 \
			and water.valid and absf(center.y - level - water.support_height) < 0.2


func _quiet_fixture(preview: RefCounted) -> void:
	preview._sim.config.shape._Weight = 0.0


func _steering(island: Node, sea: Node, label: String) -> bool:
	var preview = sea.crest_preview
	var views := OS.get_cmdline_user_args().has("--wake-views")
	for frame in 240:
		await process_frame
	if not views:
		RenderingServer.call_on_render_thread(_quiet_fixture.bind(preview))
	island.course.player_state.water_learned = true
	island.course.player_state.spawn("water", Vector3(11.2, sea.contacts.level - 0.215, -16.8))
	var slime: SoftBody3D = sea.contacts.target
	var headings := PackedVector3Array()
	var foam := 0.0
	var wake := 0.0
	var outside := 0.0
	var released := 0.0
	var slope := 0.0
	for frame in 240:
		await physics_frame
		if views:
			var center: Vector3 = slime.body_center()
			var at := Vector2(center.x, center.z)
			# Sample the same camera cascades outside the player.
			for i in 24:
				var offset := Vector2.RIGHT.rotated(i * TAU / 12.0) * (0.85 if i < 12 else 1.4)
				var point: Dictionary = preview.sample_fields(sea.get_parent(), at + offset, 0.04, 600 + i)
				if frame < 45 or point.is_empty() or point.ClipLod.x >= 0.5:
					continue
				var height := absf(point.AnimatedWavesLod.y - point.after_animated.y)
				if frame >= 150:
					released = maxf(released, height)
				else:
					outside = maxf(outside, height)
				slope = maxf(slope, point.slope.length())
			if frame in [74, 119, 160, 220]:
				print("WAKE frame=", frame, " view_offset=", at - preview.view_center,
						" scale=", preview.base_scale, " outside=", outside, " released=", released, " slope=", slope)
				var image := root.get_texture().get_image()
				image.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
				if image.save_png("res://.godot/%s-%d.png" % [label, frame]) != OK:
					return false
		if frame == 30:
			Input.action_press("move_right")
		if frame == 75:
			Input.action_release("move_right")
			Input.action_press("move_forward")
		if frame == 120:
			Input.action_release("move_forward")
		if frame in [74, 119, 239]:
			var motion: Vector3 = slime.body_velocity()
			headings.append(Vector3(motion.x, 0, motion.z))
		var sample: Dictionary = preview._samples.get(slime.get_instance_id(), {})
		if not sample.is_empty():
			foam = maxf(foam, sample.FoamLod.x)
			wake = maxf(wake, absf(sample.DynamicWavesLod.x))
	print("STEERING velocities=", headings, " foam=", foam, " wake=", wake)
	if views and (outside <= 0.0 or released <= 0.0):
		return false
	return headings[0].length() > 0.0 \
			and headings[1].length() > headings[2].length() and headings[0].dot(headings[1].normalized()) < 0.5 \
			and foam > 0 and wake > 0


func _calm_entry(island: Node, sea: Node) -> bool:
	var preview = sea.crest_preview
	var level: float = sea.contacts.level
	RenderingServer.call_on_render_thread(_quiet_fixture.bind(preview))
	var profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/island_water/settings.json"))
	var wake: Dictionary = profile.wakes[profile.player_interaction]
	if preview.tuning.interaction != wake or preview.floating_box != profile.floating_box:
		push_error("Island contact parameters differ from the island profile")
		return false
	print("CREST_CONTACT preset=", profile.player_interaction, " radius=", wake._Radius,
			" weight=", wake._Weight, " support_width=", preview.floating_box._ObjectWidth)
	for i in 10:
		await physics_frame
	island.course.player_state.spawn("water", Vector3(11.2, level + 0.75, -16.8))
	var slime: SoftBody3D = sea.contacts.target
	var peak := 0.0
	var late := 0.0
	var lift := 0.0
	var samples := 0
	var low := INF
	var high := -INF
	var raw_peak := 0.0
	var support_peak := 0.0
	var speed_peak := 0.0
	var filtered_speed_peak := 0.0
	var last_tick := -1
	var observations := 0
	var player_width := 0.0
	var support_id := Vector2i(slime.get_instance_id() & 0x7fffffff, 0)
	var support_observations := 0
	for frame in 360:
		await physics_frame
		if frame in [22, 28, 45, 330] and OS.get_cmdline_user_args().has("--entry-views"):
			var view := root.get_texture().get_image()
			view.resize(960, 540, Image.INTERPOLATE_LANCZOS)
			if view.save_png("res://.godot/entry-%d.png" % frame) != OK:
				return false
		var center: Vector3 = slime.body_center()
		var point := Vector2(center.x, center.z)
		# Observe the player's existing query without registering or moving a probe.
		var player: Dictionary = preview._samples.get(slime.get_instance_id(), {})
		if not player.is_empty() and player.tick > last_tick:
			last_tick = player.tick
			observations += 1
			player_width = player.width
			raw_peak = maxf(raw_peak, absf(player.DynamicWavesLod.x))
			var state: Dictionary = preview._probes.get(support_id, {})
			var support: Dictionary = preview._samples.get(support_id, {})
			if state.has("support_velocity") and not support.is_empty():
				if not is_equal_approx(2.0 * support.width, preview.floating_box._ObjectWidth):
					return false
				support_observations += 1
				var incident: bool = preview.floating_box._Layer == preload("res://scripts/environment/crest_host.gd").AFTER_ANIMATED_WAVES
				var support_wave: Vector4 = support.after_animated if incident else support.AnimatedWavesLod
				support_peak = maxf(support_peak, absf(support_wave.y))
				filtered_speed_peak = maxf(filtered_speed_peak, state.support_velocity.length())
			speed_peak = maxf(speed_peak, player.wave_velocity.length())
		var sample: Dictionary = preview.sample_fields(sea.get_parent(), point, 0.2)
		if sample.is_empty():
			continue
		samples += 1
		var height := absf(sample.AnimatedWavesLod.y)
		peak = maxf(peak, height)
		lift = maxf(lift, slime.water_force.y)
		if frame >= 240:
			late = maxf(late, height)
			low = minf(low, center.y)
			high = maxf(high, center.y)
	print("CALM_ENTRY samples=", samples, " peak=", peak, " late=", late, " body_range=", high-low, " lift=", lift)
	print("CALM_PLAYER observations=", observations, " width=", player_width, " raw_peak=", raw_peak,
			" support_peak=", support_peak, " speed_peak=", speed_peak, " support_speed=", filtered_speed_peak)
	if preview.dropped or support_observations < 350 or not is_equal_approx(player_width, wake._Radius):
		return false
	if OS.get_cmdline_user_args().has("--contact-entry"):
		return samples >= 350 and peak > 0 and peak <= 0.06 and late < 0.01 and lift > 0 and high-low < 0.01 \
				and observations >= 350 and raw_peak > 0 and support_peak <= 0.0001 and filtered_speed_peak <= 0.0001
	return samples >= 350 and peak <= 0.0001 and lift > 0.0 and high-low < 0.01


func _surface(island: Node, sea: Node, label: String) -> bool:
	var level: float = sea.contacts.level
	var directory := "res://screenshots/islet/" + label
	var path := ProjectSettings.globalize_path(directory)
	if DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path) != OK:
		return false
	island.course.player_state.spawn("water", Vector3(11.2, level, -16.8))
	var body: SoftBody3D = sea.contacts.target
	var gel := body.get_surface_override_material(0) as ShaderMaterial
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	camera.fov = 42
	camera.near = island.camera.near
	var heights := [0.85, 0.16, 0.0, -0.24, 0.85, 8.0, 0.85, 8.0, 24.0, 0.85]
	var underwater := OS.get_cmdline_user_args().has("--underwater")
	if underwater:
		heights = [0.85, 0.16, 0.0, -0.24, -0.8, -1.1, -1.1, -1.1, -0.45, 0.85]
	var line_min := INF
	var line_max := -INF
	var deep := Color.BLACK
	var shallow := Color.BLACK
	var samples := 0
	for frame in 12 * (heights.size() + 1):
		await physics_frame
		var center: Vector3 = body.body_center()
		var index := clampi((frame - 12) / 12, 0, heights.size() - 1)
		var y: float = heights[index]
		var at := Vector3(11.2, level + y, -16.8 + (10.0 if y > 2 else 2.3))
		camera.look_at_from_position(at, Vector3(11.2, level, -16.8))
		if underwater and index in [5, 6, 7, 8]:
			camera.rotation_degrees.x = [0.0, 30.0, 65.0, 65.0][index - 5]
		gel.set_shader_parameter("cargo_sphere", Vector4(center.x + 0.15, center.y - 0.1, center.z, 0.12))
		gel.set_shader_parameter("cargo_color", Color("ffc04e"))
		if frame == 84 and not underwater:
			island.set_weather("rainy")
		var sample: Dictionary = sea.crest_preview.sample_fields(island, Vector2(center.x, center.z), 0.2)
		if not sample.is_empty() and sample.AnimatedWavesLod.is_finite():
			samples += 1
		if frame >= 23 and frame % 12 == 11:
			await RenderingServer.frame_post_draw
			var view := root.get_texture().get_image()
			view.resize(960, 540, Image.INTERPOLATE_LANCZOS)
			if view.save_png(directory.path_join("%d.png" % index)) != OK:
				return false
			if underwater:
				var line: Image = sea.crest_preview.waterline.texture.get_image()
				if not line or line.get_format() != Image.FORMAT_RF:
					push_error("Missing R32F waterline")
					return false
				var h := line.get_pixelv(line.get_size() / 2).r
				line_min = minf(line_min, h)
				line_max = maxf(line_max, h)
				if index == 2:
					var lower := view.get_region(Rect2i(200, 345, 560, 75))
					lower.resize(1, 1, Image.INTERPOLATE_LANCZOS)
					var submerged := lower.get_pixel(0, 0)
					print("WATER_SPLIT near=", camera.near, " lower=", submerged)
					if submerged.b <= submerged.r:
						push_error("Meniscus obscures the submerged part of the split view")
						return false
				if index == 5:
					# At 1.1 m depth with a level camera the distant water is
					# optically opaque. Warm sky reflections must not leak through.
					var leaks := 0
					for row in range(250, 285):
						for col in range(300, 660):
							if view.get_pixel(col, row).r > 0.2:
								leaks += 1
					print("WATER_HORIZON bright_pixels=", leaks)
					if leaks > 0:
						push_error("Sky reflection visible through opaque water fog")
						return false
				if index in [7, 8]:
					var sky := view.get_region(Rect2i(200, 80, 560, 320))
					sky.resize(1, 1, Image.INTERPOLATE_LANCZOS)
					if index == 7:
						deep = sky.get_pixel(0, 0)
					else:
						shallow = sky.get_pixel(0, 0)
			print("SURFACE ", index, " camera=", y, " scale=", sea.crest_preview.base_scale,
					" body=", center, " weather=", island.weather_preset)
	if underwater:
		var surface: ShaderMaterial = sea.get_parent().material_override
		var ambient: Vector3 = surface.get_shader_parameter("crest_underwater_ambient")
		var limit: float = surface.get_shader_parameter("crest_extinction_length")
		print("WATER_LIGHT ambient=", ambient, " extinction_length=", limit)
		var environment := camera.get_world_3d().environment
		var fill := environment.ambient_light_color.srgb_to_linear()
		var fixed := Vector3(fill.r, fill.g, fill.b) * environment.ambient_light_energy \
				* (1.0 - environment.ambient_light_sky_contribution)
		if not ambient.is_finite() or ambient.x <= fixed.x or ambient.y <= fixed.y or ambient.z <= fixed.z \
				or not is_finite(limit) or limit <= 0.0:
			push_error("Missing sky contribution to water lighting or invalid extinction length")
			return false
		print("WATERLINE range=", line_min, "..", line_max, " deep=", deep, " shallow=", shallow)
		if not (line_min < 0.0 and line_max > 0.0 and deep.r < shallow.r and deep.b > deep.r):
			push_error("Expected a moving signed waterline and stronger red absorption at depth")
			return false
	if OS.get_cmdline_user_args().has("--lighting"):
		if not await _check_lighting(sea, camera, level, directory):
			return false
	return samples > 100


func _check_lighting(sea: Node, camera: Camera3D, level: float, directory: String) -> bool:
	var preview = sea.crest_preview
	var surface: ShaderMaterial = sea.get_parent().material_override
	var rig := sea.get_parent().get_parent().get_node("WeatherRig")
	if sea._sun != rig._sun or sea._camera._sun != rig._sun:
		push_error("Water surface and underwater lighting must use the weather key")
		return false
	var energy: float = sea._sun.light_energy
	var env := camera.get_world_3d().environment
	var original := Vector3(env.ambient_light_energy, env.background_energy_multiplier, env.fog_density)
	camera.look_at(Vector3(0, level, 0))
	for i in 12:
		await RenderingServer.frame_post_draw
	var receiver: Image = preview.visibility.get_texture().get_image()
	if not receiver:
		return false
	receiver.save_png(directory.path_join("visibility.png"))
	var soft: Image = preview.absorption.get_layer_data(2)
	var hard: Image = preview.scattering.get_layer_data(2)
	if not soft or not hard:
		return false
	var peak := Vector2.ZERO
	for y in soft.get_height():
		for x in soft.get_width():
			peak = peak.max(Vector2(soft.get_pixel(x, y).a, hard.get_pixel(x, y).a))
	print("WATER_SHADOW max=", peak)
	camera.position.y = level - 6.0
	camera.rotation_degrees = Vector3(75, 0, 0)
	for i in 8:
		await RenderingServer.frame_post_draw
	var weight: float = surface.get_shader_parameter("crest_environment_weight")
	var count: int = sea._tiles.culled
	print("WATER_CULL deep=", count, " weight=", weight)
	if count == 0 or count >= sea._tiles._bounds.size() or weight <= 0.0 or weight >= 1.0:
		return false
	if not original.is_equal_approx(Vector3(env.ambient_light_energy, env.background_energy_multiplier, env.fog_density)) \
			or not is_equal_approx(energy, sea._sun.light_energy):
		push_error("Underwater lighting leaked past frame_post_draw")
		return false
	root.get_texture().get_image().save_png(directory.path_join("deep.png"))
	camera.position.y = level + 1.0
	camera.rotation_degrees.x = -45
	for i in 5:
		await RenderingServer.frame_post_draw
	if sea._tiles.culled or surface.get_shader_parameter("crest_environment_weight") != 0.0:
		return false
	# Freeze water and isolate the additional term from ordinary GGX and foam lighting.
	sea.set_process(false)
	var lamp := OmniLight3D.new()
	lamp.light_cull_mask = sea._camera.WATER_LAYER
	lamp.light_energy = 10
	lamp.omni_range = 6
	root.add_child(lamp)
	lamp.global_position = camera.global_position - camera.global_basis.z * 1.2 + Vector3.UP
	var intensity := []
	for term in [0.0, 1.0]:
		surface.set_shader_parameter("_Crest_DirectTermAdditional", term)
		for i in 3:
			await RenderingServer.frame_post_draw
		var view := root.get_texture().get_image()
		view.resize(960, 540, Image.INTERPOLATE_LANCZOS)
		view.save_png(directory.path_join("lamp%d.png" % int(term)))
		var sample := view.get_region(Rect2i(370, 210, 220, 120))
		sample.resize(1, 1, Image.INTERPOLATE_LANCZOS)
		intensity.append(sample.get_pixel(0, 0).b)
	lamp.queue_free()
	sea.set_process(true)
	print("WATER_ADDITIONAL blue=", intensity)
	sea.island_shadows = false
	if not await sea.switch_water("Island", null, ""):
		return false
	return not sea.crest_preview.enabled_layers.has("ShadowLod") and intensity[1] > intensity[0] \
			and peak.x > 0.0 and peak.y > 0.0
