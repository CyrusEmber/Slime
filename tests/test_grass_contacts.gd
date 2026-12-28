extends "res://tests/batch_case.gd"

const Contacts := preload("res://scripts/environment/surface_contacts.gd")
const Animal := preload("res://scripts/ai/meadow_animal.gd")
const Life := preload("res://scripts/ai/settlement_life.gd")
const Motion := preload("res://scripts/gen/kingdom_motion.gd")
var _field := Contacts.new()
var _passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	print("PASS_", label, "=", ok)
	_passed = _passed and ok


func _sample(point: Vector3, lifted := false) -> Color:
	var offset := Vector2(point.x, point.z) - _field.corner
	var cell := Vector2i(offset / Contacts.PITCH)
	if lifted:
		cell.y += Contacts.SIDE
	return _field.field.get_pixelv(cell)


func _run() -> void:
	root.add_child(_field)
	_field.set_process(false)
	var recipes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/meadow_animals.json"))
	var fawn := Animal.new()
	root.add_child(fawn)
	fawn.settle("fawn", recipes, Vector3.ZERO, 5.0, func(_p, _r): return 0.0)
	var legs := fawn.pose.locomotion.legs
	var foot := legs[0].rig.to_global(legs[0].sole)
	var back := legs[1].rig.to_global(legs[1].sole)
	_field.collect(Vector3.ZERO)
	_check("separate_hooves", _sample(foot).a > 0.0 and _sample(back).a > 0.0)
	# The neighboring forehoof still reaches the inside of the lifted hoof.
	var neighbor := legs[2].rig.to_global(legs[2].sole)
	var outside := foot + (foot - neighbor).normalized() * 0.20
	_check("loaded_edge", _sample(outside).a > 0.0)
	var host := Life.new()
	root.add_child(host)
	var motion := Motion.new()
	var frame := Transform3D(Basis.IDENTITY, Vector3.RIGHT * 2.0)
	motion.begin_worker(frame, &"COURIER")
	host._add_worker(motion.worker)
	var worker := host.workers[0]
	var body := motion.pivot(Motion.Action.WALK, frame, Vector3.ZERO)
	for side in [-1, 1]:
		motion.pivot(Motion.Action.BOOT, frame, Vector3(side * Motion.STANCE, 0.084, 0), side, body)
	worker.rig.moving = true
	worker.rig.feet = 2.5 * Motion.STEP_TIME
	motion.advance(0.016, 0.0)
	legs[0].support = 0.0
	_field.collect(Vector3.ZERO)
	_check("unload_one_hoof", _sample(outside).a == 0.0 and _sample(back).a > 0.0)
	_check("lifted_hoof_reach", _sample(outside, true).a > 0.0)
	var remaining := _sample(foot)
	var source := _field.corner + Vector2(remaining.r, remaining.b)
	_check("neighbor_remains", remaining.a > 0.0 and source.distance_to(Vector2(neighbor.x, neighbor.z)) < 0.02)
	var left: Vector3 = worker.rig.boots[0].origin
	var right: Vector3 = worker.rig.boots[1].origin
	var a := _sample(left, left.y > right.y)
	var b := _sample(right, right.y > left.y)
	_check("human_stride", a.a > 0.0 and b.a > 0.0 and absf(a.g - b.g) > 0.10)
	_check("body_scale", a.a > _sample(back).a)
	var water := Contacts.Ripples.new()
	water.enabled = true
	water.snow.advance(0.1, true, 0.0)
	water.impacts.contact.connect(water.snow.record)
	_field._ripples = water
	_field.collect(Vector3.ZERO)
	legs[0].support = 1.0
	water.impacts.advance(0.1)
	_field.collect(Vector3.ZERO)
	var hoof := water.impacts.waves[water.impacts.PLAYER_SLOTS]
	_check("hoof_water", water.impacts.active == 1 and Vector3(hoof.x, hoof.y, hoof.z).distance_to(foot) < 0.02)
	_check("hoof_snow", water.snow.feet.back().style == water.snow.Style.HOOF
			and water.snow.feet.back().at.distance_to(foot) < 0.02)
	worker.rig.feet += Motion.STEP_TIME
	motion.advance(0.016, 0.0)
	water.impacts.advance(0.1)
	_field.collect(Vector3.ZERO)
	_check("boot_water", water.impacts.active == 2 and water.impacts.waves[water.impacts.PLAYER_SLOTS + 1].x > 1.5)
	_check("boot_snow", water.snow.feet.back().style == water.snow.Style.BOOT)
	# Exercise the pose solver as well as the isolated overlap case above.
	var stride := false
	fawn._target = Vector3.RIGHT * 1.3
	var locations: Dictionary[String, Vector3] = {}
	for tick in 90:
		fawn.sense(Vector3.INF, locations)
		fawn.step(1.0 / 60.0, RID(), locations)
		if legs.any(func(leg): return leg.support < 0.1) and legs.any(func(leg): return leg.support > 0.9):
			stride = true
			break
	_check("animated_hoof_release", stride)
	fawn.hide()
	worker.hide()
	_field.collect(Vector3.ZERO)
	_check("release_hidden", _sample(back).a == 0.0 and _sample(worker.rig.boots[0].origin).a == 0.0)
	_check("release_lifted", not _field._active and _sample(foot, true).a == 0.0)
	host.free()
	fawn.free()
	_check_companion(water)
	_case_done(0 if _passed else 1)


func _check_companion(water: Contacts.Ripples) -> void:
	var child := preload("res://scripts/slime_forms/companion.gd").new()
	root.add_child(child)
	var floor_point := Vector3(1, 3, 1)
	child.setup(floor_point, 0.35, 0, 1.2)
	child.ground_y = floor_point.y
	water.impacts.clear()
	child.pose(floor_point, 0.84, Vector3.BACK, 0.1)
	_field.collect(floor_point)
	_check("child_ground", _sample(floor_point).a > 0.0)
	var tracks := water.snow.feet.size()
	for i in 3:
		water.impacts.advance(0.1)
		var at := floor_point + Vector3(0.2 * i, 0.08 + 0.3 * i, 0)
		child.pose(at, 0.96, Vector3.BACK, 0.1)
		_field.collect(at)
		_check("child_air_%d" % i, _sample(at).a == 0.0 and water.impacts.active == 0)
		var tip := _sample(at, true)
		_check("child_height_%d" % i, tip.a > 0.0 and absf(tip.g - at.y) < 0.003)
	water.impacts.advance(0.1)
	child.pose(floor_point, 0.56, Vector3.BACK, 0.1)
	_field.collect(floor_point)
	_check("child_land", _sample(floor_point).a > 0.0 and water.impacts.active == 1)
	_check("child_snow", water.snow.feet.size() == tracks + 1 and water.snow.feet.back().style == water.snow.Style.LAND)
	child._body.position.y = 0.05
	water.impacts.advance(0.1)
	_field.collect(floor_point)
	_check("child_greet", _sample(floor_point).a == 0.0 and water.impacts.active == 1)
	_check("child_greet_tip", _sample(floor_point, true).a > 0.0)
	child.pose(floor_point, 0.73, Vector3.BACK, 0.1, child.Mood.ASLEEP)
	child.turn_in_sleep(0.5)
	_field.collect(floor_point)
	_check("child_sleep_turn", _sample(child.position).a > 0.0)
	child.free()
