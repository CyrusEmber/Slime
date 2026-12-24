extends "res://tests/test_build_menu.gd"


func _start_mat_nap() -> Node3D:
	seed(732)
	var route: Node3D = _start_at_den().get_node("Islet").course
	family = route.colony
	bag = route.resources
	sites = family.garden.sites
	await _ticks(45)
	_check("grown", route.player_state.resize(1.2))
	await _ticks(12)
	await _press(&"core_interact")
	_check("ready", route.player_state.resize(1.8))
	await _ticks(12)
	_give("gel")
	var point := _find("nap_mat")
	_check("mat", point.is_finite() and sites.place("nap_mat", point))
	for i in 6:
		await _press(&"core_interact")
	_check("family", family.residents.size() == 3)
	if not _passed:
		return null
	var sleepy: Node3D = family.residents[1]
	for tick in 420:
		await physics_frame
		var mind = family.nursery.minds[sleepy]
		if mind.activity == family.nursery.Activity.NAP and mind.settled >= 1.5:
			print("sleep ", mind.duration, " at ", mind.feet, " mat ", point)
			return sleepy
	_check("settled", false)
	return null


func _run() -> void:
	var child := await _start_mat_nap()
	if child == null:
		quit(1)
		return
	var yard: Node3D = family.nursery
	var mind = yard.minds[child]
	_check("sleepy_mat", mind.on_mat and is_finite(mind.turn_at))
	var first_side: float = child._body.rotation.z
	var rolls := 0
	var rolling := false
	var rested := false
	var blinks := 0
	var open := false
	var yawn := false
	var relaxed := false
	var independent := false
	var sibling: Node3D = family.residents[0]
	var start := sibling.position
	for tick in 510:
		await physics_frame
		if mind.activity != yard.Activity.NAP:
			break
		var wake: float = mind.settled - mind.duration
		var angle: float = child._body.rotation.z
		var eye: float = child._eyes[0].scale.y
		if wake < 0.0:
			if angle < -0.5 and not rolling:
				rolls += 1
			rolling = angle < -0.5
			if mind.settled > mind.turn_at + 2.0:
				rested = rested or (angle < -0.15 and eye < 0.24 and child.mood == yard.Mood.ASLEEP)
			var visitor = yard.minds[family.residents[2]]
			if visitor.activity == yard.Activity.RIDE and sibling.position.distance_to(start) > 0.2:
				independent = true
		elif wake < 0.82:
			if eye > 0.45:
				open = true
			elif open and eye < 0.24:
				blinks += 1
				open = false
		elif child._mouth.visible and child._body.scale.y > child._radius * 1.1:
			yawn = true
		elif yawn and eye > 1.4 and child._body.scale.y < child._radius * 0.86:
			relaxed = true
	_check("roll_once", first_side > 0.05 and rolls == 1 and rested)
	_check("siblings_play", independent)
	_check("wake_then_leave", blinks == 2 and yawn and relaxed and mind.activity != yard.Activity.NAP)
	_check("reset", not mind.on_mat and is_inf(mind.turn_at))
	# Exercise independent decisions without moving a resident or changing its RNG.
	for kid in family.residents:
		var naps := 0
		var extensions := 0
		for sample in 30:
			var plan = yard.Intent.new()
			plan.rng.seed = sample + 1
			plan.choices = 1
			plan.energy = 0.0
			yard._choose(kid, plan)
			if plan.on_mat:
				naps += 1
			if is_finite(plan.turn_at):
				extensions += 1
		_check("occasional_%d" % kid.birth_order, naps == 30 and (extensions == 0 if kid.eager else extensions > 0 and extensions < naps))
	quit(0 if _passed else 1)
