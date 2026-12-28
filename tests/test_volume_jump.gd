extends "res://tests/slime_physics_fixture.gd"


func _run() -> void:
	var settings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/phase_three.json"))
	var profile := Profiles.load_form("primitive")
	profile.body.radius_m *= pow(settings.player_body_volume_scale, 1.0 / 3.0)
	profile.body.soft_stiffness_change_per_volume = settings.soft_stiffness_change_per_volume
	profile.volume_motion = preload("res://data/SlimeMotion.tres").volume_defaults()
	_add_floor(Vector3(0, -0.5, 0), Vector3(18, 1, 18))
	for ratio: float in [0.2, 1.0, 1.8]:
		var motion := Profiles.ground_motion(profile, ratio)
		for mode in ["tap", "full", "run"]:
			await _jump(profile, ratio, motion, mode)
	var previous := Vector2.ZERO
	for ratio: float in [0.2, 0.8, 1.0, 1.8]:
		var result := await _pounce(profile, ratio, Profiles.ground_motion(profile, ratio))
		_check(result.x > previous.x and result.y > previous.y, "pounce_growth_%d" % roundi(100 * ratio))
		previous = result
	_case_done(1 if _failed else 0)


func _jump(profile: Dictionary, ratio: float, motion: Dictionary, mode: String) -> void:
	var form := WaterForm.new()
	form.setup(profile, Vector3(-4, 0.6, 0), Vector3.ZERO, ratio, {})
	root.add_child(form)
	await _ticks(90)
	var cage := form.get_node("Slime") as SoftBody3D
	var rest := form.body_center().y
	var label := "%s_%d" % [mode, roundi(ratio * 100)]
	if mode == "run":
		Input.action_press("move_right")
		Input.action_press("roll")
		await _ticks(90)
	Input.action_press("jump")
	var ticks := Engine.physics_ticks_per_second
	if mode == "full":
		await _ticks(roundi(motion.charge * ticks * 0.5))
		_check(absf(cage.jump_charge_fraction() - 0.5) < 0.06, "duration_" + label)
		await _ticks(roundi(motion.charge * ticks * 0.5) + 3)
	else:
		await _ticks(3 if mode == "tap" else ticks + 1)
	if mode != "tap":
		_check(is_equal_approx(cage.jump_charge_fraction(), 1.0), "charged_" + label)
	Input.action_release("jump")
	var start := form.body_center().x
	var peak := 0.0
	var landed := false
	for t in 2 * ticks:
		await physics_frame
		if mode == "full" and t == 14:
			Input.action_press("move_left")
		if mode == "full" and t == 20:
			Input.action_release("move_left")
			_check(absf(form.body_velocity().x + 5.0 * motion.air * 6 / ticks) < 0.12, "air_" + label)
		peak = maxf(peak, form.body_center().y - rest)
		if t > 10 and form.body_is_grounded():
			landed = true
			break
	Input.action_release("move_left")
	Input.action_release("move_right")
	Input.action_release("roll")
	var travel := form.body_center().x - start
	print(label, " height=", peak, " distance=", travel)
	_check(landed and cage.get_metrics().min_volume > 0.0, "stable_" + label)
	if mode == "run":
		_check(absf(travel - 0.43 * motion.distance) < 0.045, "distance_" + label)
	else:
		var expected: float = 0.18 if mode == "tap" else 0.44 * motion.height
		_check(absf(peak - expected) < 0.02, "height_" + label)
	form.queue_free()
	await physics_frame


func _pounce(profile: Dictionary, ratio: float, motion: Dictionary) -> Vector2:
	var form := WaterForm.new()
	form.setup(profile, Vector3(-4, 0.6, 0), Vector3.ZERO, ratio, {})
	root.add_child(form)
	await _ticks(90)
	var cage := form.get_node("Slime") as SoftBody3D
	var start := form.body_center().x
	var frames := roundi(motion.pounce_charge * Engine.physics_ticks_per_second)
	cage.aim_pounce(Vector3.RIGHT, true)
	await _ticks(floori(frames * 0.5))
	_check(absf(cage.jump_charge_fraction() - 0.5) < 0.07, "pounce_charge_%d" % roundi(ratio * 100))
	await _ticks(ceili(frames * 0.5) + 2)
	cage.aim_pounce(Vector3.RIGHT, false)
	var speed := 0.0
	for i in 90:
		await physics_frame
		if i == 13:
			speed = form.body_velocity().x
	var distance := form.body_center().x - start
	# Compare the same head-on contact at the same tick without interrupting travel.
	var target := preload("res://scripts/slime_forms/practice_cap.gd").new()
	root.add_child(target)
	var damage: float = target.impact_damage(cage.total_mass, speed, Vector3.LEFT) * motion.pounce_damage
	target.free()
	print("POUNCE ", ratio, " travel=", distance, " speed=", speed, " damage=", damage, " min=", cage.get_metrics().min_volume)
	_check(cage.get_metrics().min_volume > 0.0, "pounce_stable_%d" % roundi(ratio * 100))
	form.queue_free()
	await physics_frame
	return Vector2(distance, damage)
