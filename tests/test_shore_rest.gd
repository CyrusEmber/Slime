extends "res://tests/test_phase_three.gd"


class WaveSample extends Node:
	var contacts := preload("res://scripts/environment/crest_contacts.gd").new()
	var crest_preview := {"floating_box": {"_ObjectWidth": 1.0, "_CenterToBottomOffset": -1.0,
			"_MaximumBuoyancyForce": 100.0, "_BuoyancyForceStrength": 10.0,
			"_Drag": {"x": 2.0, "y": 3.0, "z": 1.0}}}
	var height := 0.0

	func sample(_body: Node, _at: Vector2, _radius: float) -> Dictionary:
		contacts.wet = true
		contacts.lift = height
		return {"valid": true, "height": height, "surface_velocity": Vector3.ZERO}


func _run() -> void:
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	await _ticks(180)
	var course: Node = entry.get_node("Islet").course
	var slime: SoftBody3D = course.player_state.body.get_node("Slime")
	var motion := course.get_node("CourseAudio/Motion") as AudioStreamPlayer3D
	var ground := course.get_node("CourseAudio/GroundTrail") as AudioStreamPlayer3D
	Input.action_press("move_forward")
	await _ticks(60)
	Input.action_release("move_forward")
	# Keep the solver active without imparting momentum. Sleep must not mask
	# friction noise when the belly sticks to the sloping beach.
	var quiet := true
	var dry := true
	var loaded := false
	for tick in 360:
		slime.apply_force(0, Vector3.ZERO)
		await physics_frame
		if tick >= 300:
			dry = dry and not slime.touches_water() and slime.water_force == Vector3.ZERO
			quiet = quiet and not motion.playing and not ground.playing
			loaded = loaded or slime.get_metrics().floor_work > 0.0
	_check("dry_shore_no_buoyancy", dry)
	_check("static_contact_silent_while_awake", loaded and quiet)
	await _ticks(90)
	var steps: int = slime.get_metrics().steps
	await _ticks(30)
	_check("shore_sleep", slime.get_metrics().steps == steps and slime.motion_sample.is_empty())
	_check_waterline(slime)
	entry.queue_free()
	await create_timer(0.2).timeout
	quit(0 if _passed else 1)


func _check_waterline(slime: SoftBody3D) -> void:
	# Put the waterline between the proxy sphere and the actual shell.
	var settings: Dictionary = slime._water
	var sampler: Node = slime.water_sampler
	var radius := pow(3.0 * slime.volume() / (4.0 * PI), 1.0 / 3.0)
	var bottom: float = slime.body_center().y - radius
	var level := lerpf(bottom, slime._lowest_point.y, 0.5)
	_check("sphere_below_dry_shell", bottom < level and level < slime._lowest_point.y)
	slime._water = settings.merged({"level": level}, true)
	slime.water_sampler = null
	slime._step_water(Vector3.ZERO, false)
	_check("dry_flat_proxy", not slime.touches_water() and slime.water_force == Vector3.ZERO)
	var wave := WaveSample.new()
	wave.contacts.level = level
	slime.water_sampler = wave
	slime._step_water(Vector3.ZERO, false)
	_check("dry_wave_proxy", not slime.touches_water() and slime.water_force == Vector3.ZERO)
	wave.height = slime.body_center().y - level
	slime._step_water(Vector3.ZERO, false)
	_check("rising_wave_lifts", slime.touches_water() and slime.water_force.y > 0.0)
	wave.height = 0.0
	slime._step_water(Vector3.ZERO, false)
	_check("receding_wave_releases", not slime.touches_water() and slime.water_force == Vector3.ZERO)
	slime.water_sampler = sampler
	slime._water = settings
	wave.contacts.free()
	wave.free()
