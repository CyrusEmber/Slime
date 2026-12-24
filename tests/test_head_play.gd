extends "res://tests/test_head_contact.gd"

const Play := preload("res://scripts/slime_forms/head_play.gd")


func _run() -> void:
	_add_floor(Vector3(0, -0.5, 0), Vector3(40, 1, 40))
	for index in 3:
		await _try_ride(index)
	quit(1 if _failed else 0)


func _try_ride(index: int) -> void:
	var body := WaterForm.new()
	body.setup(Profiles.load_form("primitive"), Vector3.UP * 0.55, Vector3.ZERO, 0.75, {})
	root.add_child(body)
	await _ticks(75)
	var rider := Play.new(index)
	rider.land(_top(body), Vector3.ZERO)
	var braced := 1.0
	var hops := 0
	var sleep_at := -1
	var min_height := 1.0
	var max_height := 0.0
	for tick in 635:
		if tick in [30, 128]:
			Input.action_press("jump")
		if tick in [62, 160]:
			Input.action_release("jump")
		await physics_frame
		var grounded := rider.supported
		rider.play(body, _top(body), 0.21, MASS, STEP)
		if rider.asking and not grounded and rider.supported:
			_check(rider.catches == 2 and tick > 190, "two_real_catches")
		if tick < 62 and rider.brace > 0.95:
			braced = minf(braced, rider.stretch)
		if grounded and not rider.supported and rider.asking:
			hops += 1
			_check(rider.load_n == 0.0 and rider.mood == Play.Mood.HAPPY, "happy_hop_%d" % hops)
		if rider.asleep and sleep_at < 0:
			sleep_at = tick
		if rider.asleep and rider.nap >= 0.75:
			min_height = minf(min_height, rider.stretch)
			max_height = maxf(max_height, rider.stretch)
	print("ride=", index, " catches=", rider.catches, " hops=", hops, " asleep=", sleep_at, " brace=", braced)
	_check(braced < (0.55 if index == 0 else 0.65), "brace_%d" % index)
	_check(hops == (2 if index == 2 else 0) and not rider.asking, "invitation_%d" % index)
	_check(sleep_at > 160 and rider.asleep and rider.mood == Play.Mood.ASLEEP, "sleep_%d" % index)
	_check(min_height > braced and min_height >= 0.72 and max_height < 0.82, "rounded_%d" % index)
	_check(max_height - min_height > 0.04 and max_height - min_height < 0.08, "breathing_%d" % index)
	var walking_nap := true
	var start := _top(body)
	Input.action_press("move_right")
	for tick in 105:
		if tick == 48:
			Input.action_release("move_right")
		await physics_frame
		rider.play(body, _top(body), 0.21, MASS, STEP)
		walking_nap = walking_nap and rider.asleep and rider.supported
	_check(walking_nap and _top(body).distance_to(start) > 0.45, "walking_nap_%d" % index)
	var slept_through := true
	var airborne := false
	for tick in 65:
		if tick == 0:
			Input.action_press("jump")
		elif tick == 2:
			Input.action_release("jump")
		await physics_frame
		rider.play(body, _top(body), 0.21, MASS, STEP)
		airborne = airborne or not rider.supported
		slept_through = slept_through and rider.asleep
	_check(airborne and slept_through == (index == 1), "light_toss_%d" % index)
	body.queue_free()
	await process_frame
