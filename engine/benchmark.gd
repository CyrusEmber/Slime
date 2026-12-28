extends "probe.gd"

const SAMPLES := 180


func _water_surface() -> ArrayMesh:
	var water: Mesh = load("res://skin.mesh")
	var arrays := water.surface_get_arrays(0)
	points = arrays[Mesh.ARRAY_VERTEX]
	var scale := 2 * RADIUS / water.get_aabb().size.y
	for i in points.size():
		points[i] *= scale
	arrays[Mesh.ARRAY_VERTEX] = points
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return surface


func _run() -> void:
	var patched := custom
	custom = args[0] == "cage"
	var player := args[0] == "player"
	var mode := args[1]
	var dense := mode == "dense"
	var pairs := mode == "pairs"
	var count := 2 if push else (8 if mode in ["isolated", "dense", "pairs"] else 1)
	PhysicsServer3D.area_set_param(root.world_3d.space, PhysicsServer3D.AREA_PARAM_GRAVITY, 0.0)
	if push:
		_make_block()
	var holder := Node3D.new()
	var water: Mesh
	if player:
		for action in ["move_left", "move_right", "move_forward", "move_back", "crawl", "jump", "roll"]:
			if not InputMap.has_action(action):
				InputMap.add_action(action)
		water = _water_surface()
	for i in count:
		var body := _make_body(-1 if i == 0 else 1, holder, water)
		if player:
			body.set_script(load("res://scripts/slime/slime_controller.gd"))
			body.set("resist_folds", true)
			body.set("crawl_enabled", true)
			for sound in ["SquishSound", "JumpSound"]:
				var audio := AudioStreamPlayer3D.new()
				audio.name = sound
				body.add_child(audio)
		if pairs:
			body.position = Vector3(-1 if i % 2 == 0 else 1, 0, (floori(i / 2.0) - 1.5) * 3)
		elif not push:
			var spacing := 0.92 if dense else SPEED * SAMPLES / 60.0 + 3 * RADIUS
			body.position.x = (i - 0.5 * (count - 1)) * spacing
		bodies.append(body)
	root.add_child(holder)
	# Jolt 5.5 checks the per-body flag for native soft bodies. Keep the
	# six stationary members of the isolated and dense fixtures awake too.
	for b in bodies:
		PhysicsServer3D.soft_body_set_state(b.get_physics_rid(), PhysicsServer3D.BODY_STATE_CAN_SLEEP, false)
	for tick in 30:
		await physics_frame

	var start_steps := []
	var start_contacts := 0
	if custom:
		for b in bodies:
			var m: Dictionary = b.call("get_metrics")
			start_steps.append(m.steps)
			start_contacts += m.contacts
	for i in count:
		if push:
			bodies[i].apply_central_impulse((Vector3.FORWARD + Vector3.RIGHT * (1 - 2 * i) * INWARD_RATIO) * SPEED)
		elif pairs:
			bodies[i].apply_central_impulse(Vector3.RIGHT * (SPEED if i % 2 == 0 else -SPEED))
		elif mode != "active" and (i == 0 or i == count - 1):
			bodies[i].apply_central_impulse(Vector3.RIGHT * (SPEED if i == 0 else -SPEED))

	var durations := []
	var samples := []
	var trace := PackedFloat32Array()
	var valid := true
	var contacts := 0
	var writes := 0
	var grouped := 0
	var peak_groups := 0
	var workers := int(ProjectSettings.get_setting("threading/worker_pool/max_threads"))
	# Pre-step snapshots trail the simulation by one tick. Drain the last
	# one without adding another interval to the wall-time sample.
	for tick in SAMPLES + 1:
		if mode == "active" and tick % 60 == 0 and tick < SAMPLES:
			bodies[0].call("set_stretch", [0.65, 1.25, 1.0][tick / 60], 1.0)
		var start := Time.get_ticks_usec()
		await physics_frame
		var elapsed := Time.get_ticks_usec() - start
		if tick < SAMPLES:
			durations.append(elapsed)
			for b in bodies:
				var p := b.get_point_transform(0)
				valid = valid and not PhysicsServer3D.soft_body_get_state(
						b.get_physics_rid(), PhysicsServer3D.BODY_STATE_SLEEPING)
				valid = valid and p.is_finite()
				trace.append_array([p.x, p.y, p.z])
		if not custom or tick == 0:
			continue
		var totals := {}
		var groups := {}
		var tick_writes := 0
		var before := contacts
		contacts = -start_contacts
		for i in count:
			var state: Dictionary = bodies[i].call("get_metrics")
			valid = valid and _valid_cage(state)
			valid = valid and state.steps - start_steps[i] == 5 * (tick + 1) and state.workers == workers
			contacts += state.contacts
			tick_writes += state.reactions.size()
			if state.schedule[3] > 1:
				groups[state.schedule[1]] = true
				valid = valid and (not pairs or state.schedule[3] == 2)
			for key in state.ns:
				var ns: int = state.ns[key]
				if key == "wait" or key == "update":
					totals[key] = maxi(totals.get(key, 0), ns)
				else:
					totals[key] = int(totals.get(key, 0)) + ns
		if not groups.is_empty():
			grouped += 1
			peak_groups = maxi(peak_groups, groups.size())
		writes += tick_writes
		totals.corrected = contacts > before
		totals.writes = tick_writes
		samples.append(totals)
	if custom:
		valid = valid and ((dense or pairs or push) == (contacts > 0)) and ((contacts > 0) == (grouped > 0))
		valid = valid and (not pairs or peak_groups == 4)
		valid = valid and push == (writes > 0)
	print("BENCH ", JSON.stringify({"patched": patched, "workers": workers, "count": count, "valid": valid,
			"vertices": points.size(), "contacts": contacts, "writes": writes, "grouped": grouped,
			"peak_groups": peak_groups, "us": durations, "ns": samples, "trace": trace}))
	quit(0 if valid else 1)
