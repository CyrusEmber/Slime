extends "res://tools/measure_island_water.gd"
## Paired visibility scheduling, with the live kingdom and its remote floaters.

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
	if not sea.crest_preview.ready:
		quit(1)
		return
	island.set_weather("sunset")
	island.weather.set_review_hour(14.0)
	# The kingdom view can include small openings. Aim above the horizon to
	# exercise verified occlusion independently of scenery edits.
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.global_transform = island.camera.global_transform
	camera.rotation_degrees = Vector3(56, 0, 0)
	camera.make_current()
	if args.has("--deep"):
		var log_body := island.find_child("Driftwood", true, false) as RigidBody3D
		var passed := await _deep_drift(sea, camera, log_body, args[0])
		quit(int(not passed))
		return
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var preview = sea.crest_preview
	RenderingServer.call_on_render_thread(preview._sim.set.bind("profile_gpu", true))
	for i in 60:
		await process_frame
	var stats := [{}, {}]
	var compare_local := args.has("--local")
	var publications := [0, 0]
	var updates := [0, 0]
	var max_age := 0
	var center_replies := 0
	var center_ticks := 0
	var wet_owner = null
	for id in preview._samples:
		var value: Dictionary = preview._samples[id]
		var body := instance_from_id(value.body) as RigidBody3D
		if value.DepthLod.x > 0.1 and body and body.name == "Driftwood" and id is int and id == value.body:
			wet_owner = id
			break
	if wet_owner == null:
		push_error("Missing remote floating object")
		quit(1)
		return
	for row in stats:
		for key in ["Total", "Publish", "FoamLod", "Viewport"]:
			row[key] = []
	for batch in 4:
		for mode in ([0, 1] if batch % 2 == 0 else [1, 0]):
			sea.schedule_water = compare_local or mode == 1
			sea.local_floaters = mode == 1
			for i in 60:
				await process_frame
			var submits: int = preview.simulation_frames
			var published: int = preview.published_frames
			var old := _gpu_frames.size()
			var last_tick: int = preview._samples[wet_owner].tick
			for i in 60:
				await process_frame
				RenderingServer.call_on_render_thread(_read_gpu_frame)
				stats[mode].Viewport.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
				var sample: Dictionary = preview._samples.get(wet_owner, {})
				if sample.is_empty() or not sample.AnimatedWavesLod.is_finite():
					push_error("Missing remote observation")
					quit(1)
					return
				max_age = maxi(max_age, Engine.get_physics_frames() - sample.tick)
				if mode == 1 and preview._local_bodies.has(wet_owner):
					center_ticks += 1
					if sample.tick != last_tick and sample.center_only:
						center_replies += 1
					for request in preview._requests.values():
						if request.body == wet_owner and request.probe >= 0:
							push_error("Scheduled log still has auxiliary probes")
							quit(1)
							return
				last_tick = sample.tick
			updates[mode] += preview.simulation_frames - submits
			publications[mode] += preview.published_frames - published
			for i in 3:
				await process_frame
			if _gpu_frames.size() - old != 60:
				push_error("Missing water GPU samples")
				quit(1)
				return
			for sample in _gpu_frames.slice(old):
				for key in ["Total", "Publish", "FoamLod"]:
					stats[mode][key].append(sample.get(key, 0.0))
	sea.schedule_water = true
	sea.local_floaters = true
	print("SCHEDULE updates=", updates, " publications=", publications, " age=", max_age, " center_ticks=", center_ticks, " replies=", center_replies)
	var expected := [4, 4] if compare_local else [240, 4]
	if center_ticks == 0 or center_replies == 0 or center_replies > center_ticks:
		push_error("Missing single-centre buoyancy")
		quit(1)
		return
	if updates[0] != 240 or updates[1] < 120 or updates[1] >= 240 or publications != expected or max_age > 7:
		push_error("Hidden water or live query cadence failed")
		quit(1)
		return
	var log_body := instance_from_id(wet_owner) as RigidBody3D
	log_body.sleeping = true
	if not log_body.water_body._remote_rest() or preview._requests.has(wet_owner):
		push_error("Hidden sleeping log retained water probes")
		quit(1)
		return
	log_body.sleeping = false
	if log_body.water_body._remote_rest():
		push_error("Awake log did not resume buoyancy")
		quit(1)
		return
	camera.fov = 45.0
	var high := Vector3(26, sea.contacts.level + 72, -46)
	camera.look_at_from_position(high, high + Vector3(0.2, -0.20, -1))
	for i in 48:
		await process_frame
		if i == 0 and sea.presentation_interval != 1:
			push_error("Stale observation after camera cut")
			quit(1)
			return
	print("DISTANT interval=", sea.presentation_interval, " cm=", sea._visibility._distance)
	if sea.presentation_interval != 2:
		push_error("Distant view did not select the far cadence")
		quit(1)
		return
	var distant_start: int = preview.simulation_frames
	for i in 60:
		await process_frame
	var distant_updates: int = preview.simulation_frames - distant_start
	print("DISTANT updates=", distant_updates)
	if distant_updates < 30 or distant_updates >= 60:
		push_error("Distant simulation cadence failed")
		quit(1)
		return
	var material: ShaderMaterial = sea.get_parent().material_override
	var held := 0
	for i in 24:
		var before := _grid(material, sea)
		var publications_before: int = preview.published_frames
		camera.global_position.x += 0.008
		await process_frame
		if preview.published_frames == publications_before:
			held += 1
			if before != _grid(material, sea):
				push_error("Display grid moved without new wave textures")
				quit(1)
				return
		elif material.get_shader_parameter("crest_center") != preview.view_center:
			push_error("Fresh wave textures retained an old grid")
			quit(1)
			return
	if held == 0:
		push_error("Did not exercise any held distant frames")
		quit(1)
		return
	camera.global_position.y = sea.contacts.level + 2.4
	await process_frame
	if sea.presentation_interval != 1:
		push_error("Did not resume near water")
		quit(1)
		return
	camera.global_position = log_body.global_position + Vector3(0, 1, -2)
	for i in 6:
		await process_frame
	if sea.remote_floater(log_body) or not preview._samples.has(wet_owner) \
			or log_body.water_body._crest.using_local_samples or preview._samples[wet_owner].center_only:
		push_error("Close-up must use current detailed buoyancy")
		quit(1)
		return
	for i in preview.floating._Probes.size():
		var key: Vector2i = preview.probe_key(log_body, i)
		if not preview._samples.has(key) or preview._samples[key].tick != preview._samples[wet_owner].tick:
			push_error("Close-up lost detailed probe %d" % i)
			quit(1)
			return
	for mode in 2:
		for key in stats[mode]:
			var series := _series(stats[mode][key])
			stats[mode][key] = series
			print("SCHEDULE ", mode, " ", key, " ", series.p50, " ", series.mean, " ", series.p95)
	var saved := _save_run(args[0], {"kind": "island_schedule", "seed": 2485, "hour": 14,
			"control": "full_buoyancy_hidden_1hz" if compare_local else "full_rate",
			"distant_updates_per_second": distant_updates,
			"held_grid_frames": held,
			"resolution": [root.size.x, root.size.y], "full_ms": stats[0], "scheduled_ms": stats[1],
			"center_ticks": center_ticks, "center_replies": center_replies,
			"submissions": updates, "publications": publications, "remote_age_ticks": max_age,
			"visibility_sha256": FileAccess.get_sha256("res://scripts/environment/water_visibility.gd")})
	quit(int(not saved))


func _grid(material: ShaderMaterial, sea: Node) -> Array:
	return [sea.get_parent().global_position, material.get_shader_parameter("crest_center"),
			material.get_shader_parameter("crest_base_scale"), material.get_shader_parameter("crest_mesh_alpha"),
			material.get_shader_parameter("crest_far_normals")]


# Move the existing physics fixture to the open-water benchmark site once.
# From then on its pose and velocity belong to Jolt and the real island waves.
func _deep_drift(sea: Node, camera: Camera3D, body: RigidBody3D, label: String) -> bool:
	if not body or Engine.physics_ticks_per_second != 60:
		push_error("Deep drift requires Driftwood and 60 Hz physics")
		return false
	var preview = sea.crest_preview
	var owner := body.get_instance_id()
	var site := Vector3(26, sea.contacts.level, -46)
	preview.forget_body(body)
	body.global_position = site
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.sleeping = false
	var hidden := camera.global_transform
	camera.fov = 45.0
	camera.look_at_from_position(site + Vector3(0, 72, 120), site)
	var report := {"kind": "deep_drift", "seed": 2485, "hour": 14, "physics_hz": 60}
	for mode in ["far", "hidden"]:
		if mode == "hidden":
			camera.global_transform = hidden
		for i in 120:
			await physics_frame
		var period: float = preview.FAR_SECONDS if mode == "far" else preview.HIDDEN_SECONDS
		var ticks := roundi(period * Engine.physics_ticks_per_second)
		var row := {"ticks": 0, "replies": 0, "steady_intervals": 0, "max_age": 0,
				"max_spin": 0.0, "max_drop": 0.0, "distance": 0.0}
		var last: int = preview._samples.get(owner, {}).get("tick", -1)
		var previous := body.global_position
		var consecutive := 0
		for i in 1800:
			await physics_frame
			var sample: Dictionary = preview._samples.get(owner, {})
			if sample.is_empty() or sample.DepthLod.x < 0.7 or not body.global_transform.is_finite() \
					or not body.angular_velocity.is_finite() or not sample.AnimatedWavesLod.is_finite():
				push_error("Missing or invalid deep-water state at %s tick %d" % [mode, i])
				return false
			row.max_spin = maxf(row.max_spin, body.angular_velocity.length())
			row.max_drop = maxf(row.max_drop, site.y - body.global_position.y)
			row.distance += Vector2(body.global_position.x - previous.x, body.global_position.z - previous.z).length()
			previous = body.global_position
			var tier: float = preview._local_bodies.get(owner, {}).get("period", 0.0)
			if tier != period:
				consecutive = 0
				last = sample.tick
				continue
			row.ticks += 1
			consecutive += 1
			row.max_age = maxi(row.max_age, Engine.get_physics_frames() - sample.tick)
			if sample.center_only and sample.tick != last:
				if consecutive > ticks + 7:
					if absi(sample.tick - last - ticks) > 3:
						push_error("Wrong %s cadence: %d ticks" % [mode, sample.tick - last])
						return false
					row.steady_intervals += 1
				last = sample.tick
				row.replies += 1
		print("DRIFT ", mode, " ", row)
		if row.steady_intervals < (120 if mode == "far" else 5) \
				or row.max_age > ticks + 7 or row.max_spin >= 8.0 \
				or row.max_drop >= 0.7 or row.distance <= 0.0:
			push_error("Invalid drift or insufficient coverage in " + mode)
			return false
		report[mode] = row
	camera.look_at_from_position(body.global_position + Vector3(0, 1, -2), body.global_position)
	for i in 60:
		await physics_frame
		if not body.global_transform.is_finite() or body.angular_velocity.length() >= 8.0 \
				or site.y - body.global_position.y >= 0.7:
			push_error("Unstable return to detailed buoyancy")
			return false
		if i >= 7:
			var center: Dictionary = preview._samples.get(owner, {})
			if center.is_empty() or center.center_only or body.water_body._crest.using_local_samples:
				push_error("Deep log failed to return to full rate")
				return false
			for probe in preview.floating._Probes.size():
				var key: Vector2i = preview.probe_key(body, probe)
				if preview._samples.get(key, {}).get("tick", -1) != center.tick:
					push_error("Missing detailed deep-water probe")
					return false
	return _save_run(label, report)
