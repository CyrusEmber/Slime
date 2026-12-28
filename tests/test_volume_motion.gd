extends "res://tests/slime_physics_fixture.gd"
## Same floor, release phase and run input at each survival volume.


func _run() -> void:
	var settings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/phase_three.json"))
	var profile := Profiles.load_form("primitive")
	profile.body.radius_m *= pow(settings.player_body_volume_scale, 1.0 / 3.0)
	profile.body.soft_stiffness_change_per_volume = settings.soft_stiffness_change_per_volume
	profile.volume_motion = preload("res://data/SlimeMotion.tres").volume_defaults()
	_add_floor(Vector3(0, -0.5, 0), Vector3(18, 1, 18))
	var small := await _run_on_floor(profile, 0.2)
	var standard := await _run_on_floor(profile, 1.0)
	var large := await _run_on_floor(profile, 1.8)
	_check(small.start > standard.start and standard.start > large.start, "start_response")
	_check(small.coast < standard.coast and standard.coast < large.coast, "braking_distance")
	_check(absf(small.speed - standard.speed) < standard.speed * 0.1
			and large.speed > standard.speed * 1.05, "cruising_speed")
	await _run_on_floor(profile, 0.05)
	var tuning := preload("res://data/SlimeMotion.tres")
	var local := tuning.volume_defaults()
	local.standard.charge = 0.3
	_check(tuning.volume_defaults().standard.charge == profile.volume_motion.standard.charge,
			"motion_defaults_isolated")
	for ratio in [0.2, 0.4, 0.8, 1.0, 1.4, 1.8]:
		var walk := await _cruise(profile, ratio, false)
		var charged := await _cruise(profile, ratio, true)
		print("ratio=", ratio, " walk=", walk, " charged=", charged)
		_check(walk > 0.0 and absf(charged / walk - 0.5) < 0.03,
				"half_walk_%d" % roundi(100 * ratio))
		if ratio == 0.8:
			var saved := tuning.pounce_walk_percent
			tuning.pounce_walk_percent = 25.0
			var slow := await _cruise(profile, ratio, true)
			tuning.pounce_walk_percent = saved
			_check(absf(slow / walk - 0.25) < 0.03, "inspector_charge_speed")
	_case_done(1 if _failed else 0)


func _cruise(profile: Dictionary, ratio: float, charged: bool) -> float:
	var form := WaterForm.new()
	form.setup(profile, Vector3(0, 0.6, 0), Vector3.ZERO, ratio, {})
	root.add_child(form)
	await _ticks(90)
	var cage := form.get_node("Slime")
	if charged:
		cage.aim_pounce(Vector3.RIGHT, true)
	await _ticks(45)
	Input.action_press("move_right")
	await _ticks(45)
	var start := form.body_center().x
	await _ticks(2 * Engine.physics_ticks_per_second)
	var speed := (form.body_center().x - start) / 2.0
	Input.action_release("move_right")
	_check(not charged or cage.pounce_charge_fraction() == 1.0, "held_during_cruise")
	form.queue_free()
	await physics_frame
	return speed


func _run_on_floor(profile: Dictionary, ratio: float) -> Dictionary:
	var form := WaterForm.new()
	form.setup(profile, Vector3(-4, 0.6, 0), Vector3.ZERO, ratio, {})
	root.add_child(form)
	await _ticks(100)
	var cage := form.get_node("Slime") as SoftBody3D
	if ratio == 1.8:
		var radius := float(profile.body.radius_m) * pow(ratio, 1.0 / 3.0)
		var crown := form.body_extent(Vector3.UP)
		var contact: float = cage.get_metrics().contact_fraction
		_check(crown > radius * 0.9 and form.body_extent(Vector3.DOWN) < crown * 0.85
				and contact > 0.0 and contact < 0.1, "rounded_crown_and_contact")
	var start := form.body_center().x
	Input.action_press("roll")
	Input.action_press("move_right")
	await _ticks(18)
	var initial := form.body_center().x - start
	await _ticks(32)
	var x := form.body_center().x
	await _ticks(Engine.physics_ticks_per_second)
	var release := form.body_center().x
	Input.action_release("move_right")
	Input.action_release("roll")
	await _ticks(60)
	var result := {"start": initial, "speed": release - x, "coast": form.body_center().x - release}
	print("volume=", ratio, " motion=", result)
	_check(release > x and cage.get_metrics().min_volume > 0.0, "stable_stride_%d" % roundi(100 * ratio))
	form.queue_free()
	await physics_frame
	return result
