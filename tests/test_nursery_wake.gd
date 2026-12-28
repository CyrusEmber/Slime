extends "res://tests/test_phase_three.gd"


func _run() -> void:
	seed(732)
	var route: Node3D = _start_nursery()
	var family: Node3D = route.colony
	await _ticks(45)
	_check("grown", route.player_state.resize(1.2))
	await _ticks(12)
	await _press(&"core_interact")
	_check("ready", route.player_state.resize(1.8))
	await _ticks(12)
	for i in 6:
		await _press(&"core_interact")
	var yard: Node3D = family.nursery
	var rider: Node3D = family.residents[2]
	var start := Vector3.INF
	var travel := 0.0
	var kept_sleeping := true
	var nap := 0.0
	var blinks := 0
	var opened := false
	var stretched := false
	var relaxed := false
	var down := false
	# Walk for one second, then keep checking support as the body coasts to rest.
	var walk_start := 336
	for tick in 960:
		if tick == walk_start:
			start = route.player_state.body.body_center()
			Input.action_press("move_right")
		if tick == walk_start + Engine.physics_ticks_per_second:
			Input.action_release("move_right")
		await physics_frame
		var mind = yard.minds[rider]
		var ride = mind.ride
		if tick >= walk_start and tick < 480:
			travel = maxf(travel, start.distance_to(route.player_state.body.body_center()))
			kept_sleeping = kept_sleeping and ride != null and ride.asleep and ride.supported and rider.mood == yard.Mood.ASLEEP
		if ride != null:
			nap = maxf(nap, ride.nap)
			if ride.waking:
				var eye: float = rider._eyes[0].scale.y
				if ride.wake_time < 0.82:
					if eye > 0.45:
						opened = true
					elif opened and eye < 0.24:
						blinks += 1
						opened = false
				if blinks == 2 and rider._body.scale.y > rider._radius * 1.1 and rider._mouth.visible:
					stretched = true
				if stretched and eye > 1.4 and rider._body.scale.y < rider._radius * 0.86:
					relaxed = true
		elif mind.activity == yard.Activity.DOWN:
			down = true
			break
	Input.action_release("move_right")
	print("ride= travel ", travel, " nap ", nap, " blinks ", blinks)
	_check("walk_asleep", travel > 0.45 and kept_sleeping)
	_check("long_nap", nap >= 8.0 and nap < 8.1)
	_check("two_blinks", blinks == 2)
	_check("stretch_then_release", stretched and relaxed and down)
	_case_done(0 if _passed else 1)
