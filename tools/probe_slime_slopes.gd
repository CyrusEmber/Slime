extends "res://tests/slime_physics_fixture.gd"


func _run() -> void:
	var profile := Profiles.load_form("water")
	for degrees in [0, 3, 5, 6, 7, 8, 10, 15, 18, 20, 25, 30]:
		var pitch := Basis(Vector3.RIGHT, deg_to_rad(degrees))
		var ramp := _add_floor(-pitch.y * 0.5, Vector3(8, 1, 80))
		ramp.basis = pitch
		var form := WaterForm.new()
		form.setup(profile, pitch.y * 0.55, Vector3.ZERO, 1.0, {})
		root.add_child(form)
		await _ticks(90)
		var start := form.body_center()
		var peak := 0.0
		var rollback := 0.0
		var travel := 0.0
		Input.action_press("move_forward")
		for tick in 300:
			await physics_frame
			travel = (form.body_center() - start).dot(-pitch.z)
			peak = maxf(peak, travel)
			rollback = maxf(rollback, peak - travel)
		Input.action_release("move_forward")
		var release := form.body_center()
		await _ticks(120)
		var drift := (form.body_center() - release).dot(-pitch.z)
		print("slope=%d travel=%.3f rollback=%.3f coast=%.3f" % [degrees, travel, rollback, drift])
		var end := form.body_center()
		_check(end.is_finite() and absf(end.dot(pitch.z)) < 40.0 and absf(end.x) < 4.0
				and end.dot(pitch.y) > 0.0, "on_ramp")
		if degrees == 0:
			_check(travel > 0.0, "flat_forward")
		form.queue_free()
		ramp.queue_free()
		await _ticks(2)
	quit(1 if _failed else 0)
