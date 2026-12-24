extends "res://tests/test_phase_three.gd"


func _run() -> void:
	seed(732)
	var route: Node3D = _start_at_den().get_node("Islet").course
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
	var asking := false
	var asleep := false
	var hops := 0
	var rider: Node3D
	for i in 720:
		if i in [128, 225]:
			Input.action_press("jump")
		if i in [160, 258]:
			Input.action_release("jump")
		await physics_frame
		if yard.visitor == null:
			continue
		var ride = yard.minds[yard.visitor].ride
		if not ride:
			continue
		if rider == null:
			rider = yard.visitor
		if rider != yard.visitor:
			continue
		asking = asking or ride.asking
		hops = maxi(hops, ride._hops)
		var height: float = rider._body.scale.y / rider._radius
		asleep = ride.asleep and ride.nap >= 0.3 and rider.mood == yard.Mood.ASLEEP and height >= 0.72 and height < 0.82
		if asleep:
			_check("sleep_tilt", absf(rider._body.rotation.z) > 0.06)
			break
	_check("asks_again", asking and hops == 2)
	_check("sleeps_on_head", asleep)
	var reached := false
	var blink := false
	var retry := false
	Input.action_press("roll")
	Input.action_press("move_right")
	for i in 220:
		await physics_frame
		if i == 36:
			Input.action_release("move_right")
			Input.action_release("roll")
		if rider == null or yard.visitor != rider:
			continue
		var mind = yard.minds[rider]
		if i % 15 == 0:
			print("ride=", i, " action=", mind.activity, " lean=", mind.ride.lean if mind.ride else 0.0)
		if mind.ride and mind.ride.reach > 0.0:
			reached = true
		if mind.activity == yard.Activity.DAZED and mind.time > 0.24 and rider.mood == yard.Mood.SQUISHED:
			blink = true
		if mind.retried and mind.activity == yard.Activity.CUDDLE and rider.mood == yard.Mood.COZY:
			retry = true
	_check("balance", reached)
	_check("blink_after_slip", blink)
	_check("cuddle_again", retry)
	quit(0 if _passed else 1)
