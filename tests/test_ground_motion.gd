extends "res://tests/test_phase_three.gd"

const Motion := preload("res://scripts/ai/action_motion.gd")
const Friend := preload("res://scripts/slime_forms/companion.gd")
const Animal := preload("res://scripts/ai/meadow_animal.gd")


func _run() -> void:
	for rate in [30, 60, 120]:
		_check("slime_stride_%d" % rate, _straight_route(rate))
	_meadow()
	await _worker()
	_case_done(0 if _passed else 1)


func _straight_route(rate: int) -> bool:
	var child := Friend.new()
	child.setup(Vector3.ZERO, 0.35, 0, 1.2)
	var body := child._body.transform
	var dt := 1.0 / rate
	var goal := Vector3(-1.2, 0.2, 0.3)
	var at := Vector3.ZERO
	var braking := false
	var valid := true
	for i in rate * 2:
		var before := at
		var speed := child.locomotion.speed
		at = child.ground_step(at, goal, 2.0, dt)
		if i == 0:
			valid = child.locomotion.phase == Motion.Phase.PREPARE and at.length() > 0.0 and at.length() < 2.0 * dt
		if at != goal and child.locomotion.speed < speed:
			braking = true
		valid = valid and before.distance_to(at) <= 2.0 * dt + 0.00001 and at.cross(goal).length() < 0.00001
	valid = valid and braking and at == goal and child.locomotion.phase == Motion.Phase.IDLE
	# Calculating a step must not rotate or deform the body.
	valid = valid and child.transform == Transform3D.IDENTITY and child._body.transform == body
	child.free()
	return valid


func _meadow() -> void:
	var recipes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/meadow_animals.json"))
	var dt := 1.0 / 60.0
	for species in ["fawn", "red_squirrel", "hen", "hedgehog", "raccoon", "tortoise"]:
		var animal := Animal.new()
		root.add_child(animal)
		animal.settle(species, recipes, Vector3.ZERO, 4.0, func(_at, _radius): return 0.0)
		animal.sense(Vector3.INF, {})
		animal.step(dt, RID(), {})
		var motion := animal.locomotion
		_check(species + "_start", motion.phase == Motion.Phase.PREPARE and motion.action == &"roam")
		var elapsed := motion.elapsed
		animal.ai.evaluate()
		_check(species + "_preview", motion.elapsed == elapsed)
		animal.sense(animal.position - animal.basis.z, {})
		animal.step(dt, RID(), {})
		var response: StringName = recipes[species].reaction
		var phase := Motion.Phase.ACTIVE if response == &"flee" else Motion.Phase.IDLE
		_check(species + "_danger", animal.ai.current == response and motion.phase == phase)
		animal.free()


func _worker() -> void:
	seed(732)
	var route: Node3D = _start_at_den().get_node("Islet").course
	var family: Node3D = route.colony
	await _ticks(12)
	route.player_state.spawn("primitive", route.origin + Vector3(0, 0.65, -4.45))
	var worker: Friend = family.add_resident(family.foraging.leaf)
	worker.grow(family.settings.initial_limit - worker.volume)
	await _ticks(2)
	var motion := worker.locomotion
	var start := worker.position
	var clock := motion.elapsed
	_check("worker_preview", worker.ai.evaluate() == &"Gather" and motion.action == &"Gather"
			and motion.phase == Motion.Phase.PREPARE and motion.elapsed == clock and worker.position == start)
	worker.thermal.sense(Vector3.RIGHT)
	family.step_residents(1.0 / 60.0, 20.0)
	_check("immediate_escape", motion.action == &"Escape" and motion.phase == Motion.Phase.ACTIVE
			and worker.position.x < start.x and family.foraging.cargo == null)
	# Parent and companion centers can differ in height on the same flat floor.
	family.outing.adult = worker
	var target := worker.position + Vector3.UP * 0.6
	for i in 12:
		family.outing._move(target, target, 1.0 / 60.0)
	var settled := worker.position
	family.outing._move(target, target, 1.0 / 60.0)
	_check("planted", worker.position.is_equal_approx(settled) and motion.speed == 0.0)
	family.outing.adult = null
