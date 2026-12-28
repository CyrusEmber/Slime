extends "res://tests/slime_physics_fixture.gd"

const Contact := preload("res://scripts/slime_forms/head_contact.gd")
const STEP := 1.0 / 60.0
const MASS := 0.35


func _run() -> void:
	_add_floor(Vector3(0, -0.5, 0), Vector3(40, 1, 40))
	var body := WaterForm.new()
	body.setup(Profiles.load_form("primitive"), Vector3.UP * 0.55, Vector3.ZERO, 0.75, {})
	root.add_child(body)
	# Let the unloaded body settle before measuring the reference height.
	await _ticks(240)
	var rest := _height(body)
	var rider := Contact.new()
	rider.land(_top(body), Vector3.DOWN * 3.0)
	var load_sum := 0.0
	for i in 100:
		await physics_frame
		rider.step(body, _top(body), 0.21, MASS, STEP)
		if i >= 70:
			load_sum += rider.load_n
	var loaded := _height(body)
	print("height=", rest, " loaded=", loaded, " force=", load_sum / 30.0)
	_check(absf(load_sum / 30.0 - MASS * 9.81) < 0.2, "support")
	_check(loaded < rest * 0.98 and loaded > rest * 0.75, "squash")
	await _ticks(65)
	_check(absf(_height(body) - rest) < 0.02 and is_equal_approx(body._slime.total_mass, 0.75), "recovery")
	await _jump(body, 2)
	rider = await _jump(body, 36)
	body._slime.apply_central_impulse(Vector3.RIGHT * body._slime.total_mass * 5.0)
	var lag := 0.0
	for i in 18:
		await physics_frame
		rider.step(body, _top(body), 0.21, MASS, STEP)
		lag = maxf(lag, body.body_center().x - rider.feet.x)
	print("lag=", lag)
	_check(rider.slipped and rider.load_n == 0.0 and lag > 0.25, "slip")
	body.queue_free()
	await process_frame
	await _start_trial(false)
	await _start_trial(true)
	quit(1 if _failed else 0)


func _jump(body: WaterForm, charge: int) -> Contact:
	var rider := Contact.new()
	rider.land(_top(body), Vector3.ZERO)
	var peak := 0.0
	var caught := false
	var clear := true
	var unloaded := true
	for i in 190:
		if i == 35:
			Input.action_press("jump")
		if i == 35 + charge:
			Input.action_release("jump")
		await physics_frame
		var head := _top(body)
		rider.step(body, head, 0.21, MASS, STEP)
		if not rider.supported:
			unloaded = unloaded and rider.load_n == 0.0
		if i >= 35 + charge:
			peak = maxf(peak, rider.feet.y - head.y)
			caught = caught or (peak > 0.12 and rider.supported)
			clear = clear and rider.feet.y >= head.y - 0.03
	print("gap=", peak, " caught=", caught, " clear=", clear, " offset=", rider.feet - _top(body))
	_check(peak > 0.12 and unloaded, "launch_%d" % charge)
	_check(caught and clear and not rider.slipped, "catch_%d" % charge)
	return rider


func _start_trial(run: bool) -> void:
	var body := WaterForm.new()
	body.setup(Profiles.load_form("primitive"), Vector3.UP * 0.55, Vector3.ZERO, 0.75, {})
	root.add_child(body)
	await _ticks(75)
	var rider := Contact.new()
	rider.land(_top(body), Vector3.ZERO)
	var peak := 0.0
	var max_speed := 0.0
	var min_lag := 0.0
	for tick in 105:
		if tick == 60:
			if run:
				Input.action_press("roll")
			Input.action_press("move_right")
		await physics_frame
		var head := _top(body)
		rider.step(body, head, 0.21, MASS, STEP)
		max_speed = maxf(max_speed, body.body_velocity().x)
		peak = maxf(peak, rider.lean)
		min_lag = minf(min_lag, rider.feet.x - head.x)
	Input.action_release("roll")
	Input.action_release("move_right")
	print("start=", run, " speed=", max_speed, " lag=", min_lag, " lean=", peak, " slipped=", rider.slipped)
	_check(run == rider.slipped, "sprint_slip" if run else "walking_grip")
	body.queue_free()
	await process_frame


func _top(body: WaterForm) -> Vector3:
	return body.body_center() + Vector3.UP * body.body_extent(Vector3.UP)


func _height(body: WaterForm) -> float:
	return body.body_extent(Vector3.UP) + body.body_extent(Vector3.DOWN)
