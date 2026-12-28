extends "res://tests/test_action_audio.gd"
## Use the real form factory and spatial mixer on a quiet stretch of the course.

func _run() -> void:
	# The cage captures this switch at construction. Keep timed runs free of reference work.
	var timed := OS.get_environment("SLIME_PROBE_TIMING") == "1"
	OS.set_environment("SLIME_VERIFY_FEM", "0" if timed else "1")
	var course := Course.new()
	root.add_child(course)
	OS.unset_environment("SLIME_VERIFY_FEM")
	var audio := course.get_node("CourseAudio")
	var motion := audio.get_node("Motion") as AudioStreamPlayer3D
	var press := audio.get_node("Press") as AudioStreamPlayer3D
	var peel := audio.get_node("Peel") as AudioStreamPlayer3D
	var slime: SoftBody3D = course.player.get_node("Slime")
	var builds := 0
	for tick in 90:
		await physics_frame
		if timed:
			var initial: Dictionary = slime.get_metrics().get("ns", {})
			builds += int(initial.get("batching", 0) > 0)
	var rest: Dictionary = slime.get_metrics()
	_check("native_cage", slime.get_class() == "SlimeCage3D" and rest.cells == 3478
			and rest.fem_cells == rest.cells and rest.particles == 925 and rest.steps > 0 and rest.supported)
	_check("fem_batches", rest.fem_batches * 4 >= rest.fem_cells and rest.fem_batches < rest.fem_cells)
	if timed:
		_check("single_fem_build", builds == 1)
		var ns: Dictionary = rest.get("ns", {})
		_check("player_timing", ns.get("fem_forward", 0) > 0 and ns.get("fem_reverse", 0) > 0
				and ns.fem == ns.fem_forward + ns.fem_reverse and ns.iteration > 0 and ns.drive > 0
				and ns.process_group == 0 and ns.balance == 0 and ns.internal >= ns.iteration + ns.fem + ns.drive)
	else:
		_check("no_player_timing", not rest.has("ns"))
		_check("fem_reference_rest", rest.get("fem_checks", 0) > 0)
	_check("rest", not motion.playing and not press.playing and not peel.playing)
	var record: AudioEffectRecord
	if "--record" in OS.get_cmdline_user_args():
		record = _start_recording()
	var start: Vector3 = slime.body_center()
	var grip := false
	var release := false
	var work := 0.0
	var deformation := 0.0
	var refreshed := false
	var timings_ok := true
	Input.action_press("move_forward")
	for tick in 115:
		await physics_frame
		var sample: Dictionary = slime.get_metrics()
		if timed:
			var ns: Dictionary = sample.ns
			refreshed = refreshed or (ns.shape > 0 and ns.gradients > 0 and ns.edges > 0)
			timings_ok = timings_ok and ns.batching == 0 and ns.targets == ns.shape + ns.gradients + ns.edges \
					and sample.fem_visits == 10 * sample.fem_cells and sample.fem_collapsed >= 0 \
					and sample.fem_collapsed <= sample.fem_visits
		work += sample.floor_work
		deformation = maxf(deformation, sample.length_delta)
		grip = grip or press.playing
		release = release or peel.playing
	Input.action_release("move_forward")
	if timed:
		_check("player_preparation", refreshed and timings_ok)
	_check("face_forward", cos(slime.face_yaw) < -0.99)
	var distance: float = start.z - slime.body_center().z
	_check("driven_rest_lengths", distance > 2.0 and deformation > 0.01)
	_check("slip", work > 0.1 and motion.playing and motion.volume_linear > 0.01)
	_check("patch", grip and release)
	await _ticks(65)
	_check("braked", not motion.playing and not press.playing and not peel.playing)

	# Changing shape on the spot also does frictional work.
	var before: Vector3 = slime.body_center()
	var compressed := false
	Input.action_press("crawl")
	for tick in 46:
		await physics_frame
		compressed = compressed or (motion.playing and slime.get_metrics().strain_rate > 0.5)
	Input.action_release("crawl")
	_check("stationary_squeeze", compressed and absf(before.z - slime.body_center().z) < 0.1)
	await _ticks(75)

	# A lateral kick with no input must be audible only during floor contact.
	slime.apply_central_impulse(Vector3.RIGHT * slime.total_mass * 2.0)
	await _ticks(5)
	_check("external_slide", motion.playing and slime.get_metrics().floor_work > 0.0)
	await _ticks(55)
	slime.apply_central_impulse(Vector3(1.2, 3.2, 0) * slime.total_mass)
	await _ticks(14)
	_check("airborne", slime.body_velocity().x > 0.5 and not motion.playing
			and slime.get_metrics().contact_fraction == 0.0)
	_check("keep_heading_in_air", cos(slime.face_yaw) < -0.99)
	await _ticks(90)
	var result: Dictionary = slime.get_metrics()
	if not timed:
		_check("fem_reference_motion", result.get("fem_checks", 0) > rest.get("fem_checks", 0))
	_check("intact", result.min_volume > 0.0 and result.min_total_volume > 0.85)
	print("travel_m=%.3f work_J=%.3f min_cell=%.3f min_volume=%.3f" % [
			distance, work, result.min_volume, result.min_total_volume])
	if record:
		_finish_recording(record, "xpbd")
	course.player_state.spawn("stone", course.player_state.checkpoint)
	await _ticks(2)
	_check("rigid_reset", not press.playing and not peel.playing and motion.stream == Sounds.roll)
	course.queue_free()
	await create_timer(0.2).timeout
	quit(0 if _passed else 1)
