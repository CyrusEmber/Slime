extends "res://tools/measure_island_water.gd"
## Run with capture.py --fixed-fps 60 --script res://tools/check_underwater_shafts.gd -- fresh_label
## Append --passes to measure the full viewport with one water draw or feature omitted at a time.

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_valid_filename() or args[0] in ["", ".", ".."]:
		quit(1)
		return
	seed(2485)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	var island := entry.get_node("Islet")
	island.weather_preset = "sunset"
	root.add_child(entry)
	current_scene = entry
	var sea := island.get_node("Water/Sea")
	for frame in 180:
		await process_frame
		if sea.crest_preview.ready and sea._camera:
			break
	if not sea.crest_preview.ready or not sea._camera:
		quit(1)
		return
	island.set_weather("sunset")
	island.weather.set_review_hour(14.0)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 62.0
	camera.near = island.camera.near
	camera.make_current()
	var level: float = sea.contacts.level
	var eye := Vector3(26, level - 3.6, -46)
	camera.look_at_from_position(eye, eye + Vector3(0.47, 0.29, 0.38))
	if args.has("--player"):
		var target := eye + Vector3(1.4, 3.45, 1.2)
		island.course.player_state.water_learned = true
		island.course.player_state.spawn("water", target)
		camera.look_at(target)
	var surface: ShaderMaterial = sea.get_parent().material_override
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for frame in 60:
		await process_frame
	if args.has("--specialization") or args.has("--coverage"):
		var ok := await _measure_specialization(sea, camera, args[0], args.has("--coverage"))
		quit(int(not ok))
		return
	if args.has("--passes"):
		var ok := await _measure_passes(sea, camera, args[0])
		quit(int(not ok))
		return
	# Exclude only the fullscreen volume from the diagnostic view. The camera
	# updates visibility every frame, so exclude its mesh via the layer mask.
	var quad: MeshInstance3D = sea._camera._quad
	var layers := quad.layers
	var samples := [[], [], []]
	for batch in 6:
		for mode in ([0, 1, 2] if batch % 2 == 0 else [2, 1, 0]):
			quad.layers = 0 if mode == 0 else layers
			sea._camera.underwater_shafts = float(mode == 2)
			for frame in 32:
				await process_frame
				if frame >= 12:
					var ms := RenderingServer.viewport_get_measured_render_time_gpu(viewport)
					if not is_finite(ms) or ms <= 0:
						push_error("Invalid viewport GPU time")
						quit(1)
						return
					samples[mode].append(ms)
			if not _check_strength(surface, sea._camera._volume, mode == 2) \
					or ((quad.layers & camera.cull_mask) != 0) != (mode > 0):
				push_error("Underwater benchmark mode failed")
				quit(1)
				return
	quad.layers = layers
	sea._camera.underwater_shafts = 1.0
	island.weather.set_review_hour(0.0)
	for frame in 8:
		await process_frame
	if not _check_strength(surface, sea._camera._volume, false):
		quit(1)
		return
	island.weather.set_review_hour(14.0)
	camera.global_position.y = level + 2.0
	for frame in 8:
		await process_frame
	if not _check_strength(surface, sea._camera._volume, false):
		quit(1)
		return
	var no_volume := _series(samples[0])
	var off := _series(samples[1])
	var on := _series(samples[2])
	print("SHAFT_GPU volume_delta_ms=", off.p50 - no_volume.p50, " shaft_delta_ms=", on.p50 - off.p50)
	var saved := _save_run(args[0], {"kind": "underwater_shafts", "seed": 2485, "hour": 14,
			"resolution": [root.size.x, root.size.y], "depth_m": 3.6, "no_volume_ms": no_volume,
			"off_ms": off, "on_ms": on,
			"shader_sha256": FileAccess.get_sha256("res://assets/shaders/environment/crest_underwater.gdshaderinc")})
	quit(int(not saved))


func _check_strength(surface: ShaderMaterial, volume: ShaderMaterial, enabled: bool) -> bool:
	var strength: float = surface.get_shader_parameter("shaft_strength")
	if (strength > 0.0) != enabled or strength != volume.get_shader_parameter("shaft_strength"):
		push_error("Incorrect shaft strength on the surface or in the volume")
		return false
	return true


func _measure_specialization(sea: Node, camera: Camera3D, label: String, coverage: bool) -> bool:
	var rig: Node = sea._camera
	var surface := sea.get_parent().material_override as ShaderMaterial
	var viewport := root.get_viewport_rid()
	var samples := [[], []]
	var with_player := OS.get_cmdline_user_args().has("--player")
	if not rig._submerged_shader or rig._submerged_shader.get_shader_uniform_list().is_empty():
		push_error("Missing underwater shader")
		return false
	for layer in ["ClipLod", "AlbedoLod", "AbsorptionLod", "ScatteringLod", "ShadowLod"]:
		if not rig.has_spatial_fields([layer]):
			push_error("Specialization would ignore " + layer)
			return false
	for batch in 6:
		for mode in ([0, 1] if batch % 2 == 0 else [1, 0]):
			rig.specialize_underwater = coverage or mode == 1
			rig.skip_covered_sky = coverage and mode == 1
			for frame in 32:
				await process_frame
				if frame < 12:
					continue
				var ms := RenderingServer.viewport_get_measured_render_time_gpu(viewport)
				if with_player and int(surface.get_shader_parameter("optical_count")) == 0:
					push_error("Missing player optics")
					return false
				var skipping := float(rig._volume.get_shader_parameter("covered_sky_slope")) > 0
				if ms <= 0 or not is_finite(ms) or skipping != (coverage and mode == 1) \
						or (surface.shader == rig._submerged_shader) != (coverage or mode == 1) \
						or not _check_strength(surface, rig._volume, true):
					push_error("Invalid underwater comparison frame")
					return false
				samples[mode].append(ms)
	rig.specialize_underwater = true
	rig.skip_covered_sky = true
	for depth in [3.6, 1.0, -1.0, -6.0, -1.0, 6.0, 3.6]:
		camera.global_position.y = sea.contacts.level - depth
		for i in 10:
			await process_frame
		var skipping := float(rig._volume.get_shader_parameter("covered_sky_slope")) > 0
		var expected: Shader = rig._general_shader
		if depth < -2.0:
			expected = rig._above_shader
		elif depth > 0:
			expected = rig._submerged_shader if depth > 2.0 else rig._shallow_shader
		if surface.shader != expected or skipping != (depth == 3.6 or depth == 1.0):
			push_error("Unexpected shader while crossing the waterline")
			return false
	var general := _series(samples[0])
	var specialized := _series(samples[1])
	print("SUBMERGED_GPU coverage=", coverage, " before=", general.p50, " after=", specialized.p50)
	var shader_path: String = rig._general_shader.resource_path
	# Rebuild while submerged. A new preset must not inherit the old variant.
	sea.island_shadows = true
	if not await sea.switch_water("Island", null, ""):
		return false
	for i in 10:
		await process_frame
	if not sea.crest_preview.enabled_layers.has("ShadowLod") or sea._camera._submerged_shader or sea._camera._above_shader \
			or sea.get_parent().material_override.shader.resource_path != shader_path:
		push_error("ShadowLod requires the general shader")
		return false
	var report := {"kind": "underwater_sky_coverage" if coverage else "underwater_specialization",
			"seed": 2485, "hour": 14, "resolution": [root.size.x, root.size.y], "depth_m": 3.6,
			"with_player": with_player, "volume_sha256": FileAccess.get_sha256("res://assets/shaders/environment/crest_volume.gdshader"),
			"surface_sha256": FileAccess.get_sha256(shader_path),
			"fog_sha256": FileAccess.get_sha256("res://assets/shaders/environment/crest_underwater.gdshaderinc")}
	report["full_ms" if coverage else "general_ms"] = general
	report["skip_ms" if coverage else "specialized_ms"] = specialized
	return _save_run(label, report)


func _measure_passes(sea: Node, camera: Camera3D, label: String) -> bool:
	var water := sea.get_parent() as MeshInstance3D
	var surface := water.material_override as ShaderMaterial
	var quad: MeshInstance3D = sea._camera._quad
	var line: MeshInstance3D = sea._camera._line
	var layers := water.layers
	var viewport := root.get_viewport_rid()
	var options := {"normals": "_Crest_NormalMapEnabled", "foam": "_Crest_FoamEnabled",
			"caustics": "_Crest_CausticsEnabled"}
	var defaults := {}
	for key in options:
		defaults[key] = surface.get_shader_parameter(options[key])
	var modes := ["full", "surface", "volume", "meniscus", "all_draws", "normals", "foam", "caustics"]
	var samples := {}
	for mode in modes:
		samples[mode] = []
	for batch in 4:
		for mode in modes:
			# Host updates visibility and replaces the mesh each frame. Exclude
			# individual draws by layer while leaving the simulation running.
			water.layers = 0 if mode in ["surface", "all_draws"] else layers
			quad.layers = 0 if mode in ["volume", "all_draws"] else layers
			line.layers = 0 if mode in ["meniscus", "all_draws"] else layers
			for key in options:
				surface.set_shader_parameter(options[key], false if mode == key else defaults[key])
			for frame in 39:
				await process_frame
				if frame >= 9:
					var ms := RenderingServer.viewport_get_measured_render_time_gpu(viewport)
					if not is_finite(ms) or ms <= 0.0:
						push_error("Invalid underwater timing")
						return false
					samples[mode].append(ms)
			if not camera.is_current() or (camera.cull_mask & layers) == 0 \
					or not _check_strength(surface, sea._camera._volume, true) \
					or (water.layers == 0) != (mode in ["surface", "all_draws"]) \
					or (quad.layers == 0) != (mode in ["volume", "all_draws"]) \
					or (line.layers == 0) != (mode in ["meniscus", "all_draws"]):
				push_error("Water draw selection changed")
				return false
			for key in options:
				if surface.get_shader_parameter(options[key]) != (false if mode == key else defaults[key]):
					push_error("Water material changed during " + mode)
					return false
		modes.reverse()
	var stats := {}
	for mode in modes:
		stats[mode] = _series(samples[mode])
		print("UNDERWATER ", mode, " ", stats[mode].p50, " ", stats[mode].p95)
	return _save_run(label, {"kind": "underwater_draws", "seed": 2485, "hour": 14, "depth_m": 3.6,
			"resolution": [root.size.x, root.size.y], "defaults": defaults, "viewport_ms": stats,
			"surface_sha256": FileAccess.get_sha256(sea._camera._general_shader.resource_path),
			"volume_sha256": FileAccess.get_sha256(quad.material_override.shader.resource_path),
			"cascade_sha256": FileAccess.get_sha256("res://assets/shaders/environment/crest_cascade.gdshaderinc"),
			"caustics_sha256": FileAccess.get_sha256("res://assets/shaders/environment/crest_caustics.gdshaderinc"),
			"fog_sha256": FileAccess.get_sha256("res://assets/shaders/environment/crest_underwater.gdshaderinc")})
