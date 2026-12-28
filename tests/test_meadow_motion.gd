extends "res://tests/batch_case.gd"

const Animal := preload("res://scripts/ai/meadow_animal.gd")
const Motion := preload("res://scripts/ai/action_motion.gd")
const Pose := preload("res://scripts/environment/meadow_pose.gd")
const STEP := 1.0 / 60.0
var _recipes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/meadow_animals.json"))
var _passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	print("PASS_", label, "=", ok)
	_passed = _passed and ok


func _run() -> void:
	var backend := Animal.Queries.simulation
	if OS.get_environment("SLIME_REQUIRE_ACTIVITY_NATIVE") == "1":
		_check("native_simulation", backend != null)
	for hz in [30, 60, 120]:
		_check("steering_%d" % hz, _steering(hz))
		if backend:
			_check("native_steering_%d" % hz, _same_steering(backend, hz))
	_landing()
	await _departure()
	for mode in ["finish", "lost", "danger", "interrupted", "distracted"]:
		_pair(mode)
	_case_done(0 if _passed else 1)


func _same_steering(backend: RefCounted, hz: int) -> bool:
	var motion := Motion.new()
	var dt := 1.0 / hz
	for i in hz * 3:
		var offset := Vector3(sin(i * 0.13), 0, cos(i * 0.17)) if i % 11 else Vector3.ZERO
		var pace := 0.0 if i % 7 == 0 else 2.31
		var ramp := 0.068 if i % 3 else 0.12
		var result: PackedFloat64Array = backend.animal_steer(offset, motion.heading, motion.speed,
				motion.turn_speed, pace, 5.2, 7.4, dt, ramp)
		var step := motion.steer(offset, pace, 5.2, 7.4, dt, ramp)
		if result != PackedFloat64Array([motion.heading, motion.speed, motion.turn_speed, step.x, step.z]):
			return false
	return true


func _steering(hz: int) -> bool:
	var motion := Motion.new()
	var dt := 1.0 / hz
	var offset := Vector3.FORWARD * 3.0
	var travel := Vector3.ZERO
	var top := 0.0
	for i in hz * 2:
		var yaw := motion.heading
		var speed := motion.speed
		var step := motion.steer(offset - travel, 1.0 if i < hz else 0.0, 5.0, 7.4, dt, 0.12)
		if absf(angle_difference(yaw, motion.heading)) > 7.4 * dt + 0.00001 \
				or absf(speed - motion.speed) > 5.0 * dt + 0.00001:
			return false
		if i == 0 and (absf(motion.heading) >= 7.4 * dt or step.length() > 0.0):
			return false
		if not step.is_zero_approx() and step.normalized().dot(Vector3.BACK.rotated(Vector3.UP, motion.heading)) < 0.999:
			return false
		travel += step
		top = maxf(top, motion.speed)
	return travel.z < -0.45 and top == 1.0 and motion.speed == 0.0


func _landing() -> void:
	var bunny := Pose.new()
	bunny.assemble("rabbit", _recipes.rabbit, 0)
	bunny.hop(0.2, PI / 10.0, false)
	var apex := bunny.position.y
	bunny.position.y = 0.0
	bunny.hop(STEP, 0.0, true)
	_check("hop_release", bunny.position.y > 0.0 and bunny.position.y < apex
			and bunny.parts.head.rotation.x > -0.35)
	for i in 12:
		bunny.position.y = 0.0
		bunny.hop(STEP, 0.0, true)
	_check("hop_settled", bunny.position.y == 0.0 and bunny.parts.head.rotation.x < -0.35)
	bunny.free()
	var fox := Pose.new()
	fox.assemble("red_fox", _recipes.red_fox, 0)
	var pounce := Motion.new()
	pounce.begin(&"hunt", 0.0, 0.0)
	pounce.speed = 2.0
	pounce.advance(0.215)
	fox.advance(0.2, 0.2, &"hunt")
	fox.fox_focus(pounce, Vector3.BACK, 0.0, 0.2)
	apex = fox.position.y
	pounce.cancel()
	fox.advance(STEP, 0.0, &"flee")
	fox.fox_focus(pounce, Vector3.ZERO, 0.0, STEP)
	_check("interrupted_bound", fox.position.y > 0.0 and fox.position.y < apex)
	fox.free()


func _actor(host: Node3D, id: String, point: Vector3) -> Animal:
	var animal := Animal.new()
	host.add_child(animal)
	animal.settle(id, _recipes, point, 5.0, func(_at, _radius): return 0.0)
	return animal


func _departure() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var hen := _actor(host, "hen", Vector3.ZERO)
	hen.rotation.y = 0.0
	hen._target = Vector3.RIGHT * 1.4
	var locations: Dictionary[String, Vector3] = {"hen": hen.position}
	var actors := {"hen": hen}
	Animal.step_group(actors, locations, Vector3.INF, RID(), STEP)
	_check("look_first", hen.pose._lead > hen.rotation.y and hen.rotation.y > 0.0
			and hen.locomotion.speed < 0.1)
	var top := 0.0
	var slowed := false
	for i in 210:
		Animal.step_group(actors, locations, Vector3.INF, RID(), STEP)
		if hen.ai.current != &"roam":
			break
		top = maxf(top, hen.locomotion.speed)
		if top > 0.6 and hen.locomotion.speed < 0.3:
			slowed = true
	_check("brake_before_rest", slowed and hen.ai.current == &"peck" and hen.position.distance_to(hen._target) <= 0.08)
	var stop := hen.position
	for i in 24:
		Animal.step_group(actors, locations, Vector3.INF, RID(), STEP)
	_check("planted", hen.position == stop and hen.locomotion.speed == 0.0 and hen.pose._settle == 0.0)
	hen._pause = 0.0
	hen._target = stop + Vector3.RIGHT
	var near := stop + Vector3.RIGHT * 12.0
	Animal.step_group(actors, locations, near, RID(), STEP)
	var roam := hen.ai.selected
	var score: float = roam.target.score
	roam.target.score = 0.0
	await physics_frame
	Animal.step_group(actors, locations, near, RID(), STEP)
	_check("roam_score_edit", hen.ai.current == &"")
	roam.target.score = score
	host.free()


func _pair(mode: String) -> void:
	var host := Node3D.new()
	root.add_child(host)
	var leader := _actor(host, "fawn", Vector3.ZERO)
	var follower := _actor(host, "rabbit", Vector3.FORWARD * 2.5)
	leader._target = Vector3.BACK * 4.0
	var actors := {"fawn": leader, "rabbit": follower}
	var locations: Dictionary[String, Vector3] = {"fawn": leader.position, "rabbit": follower.position}
	for i in 40:
		Animal.step_group(actors, locations, Vector3.INF, RID(), STEP)
	if mode == "interrupted":
		Animal.step_group(actors, locations, leader.position + Vector3.BACK, RID(), STEP)
	elif mode == "distracted":
		Animal.step_group(actors, locations, leader.position + Vector3.BACK * 3.7, RID(), STEP)
		_check("distracted", leader.ai.current == &"observe" and follower.ai.current == &"greet")
	for i in 55:
		Animal.step_group(actors, locations, Vector3.INF, RID(), STEP)
	if mode in ["interrupted", "distracted"]:
		_check("no_pair_" + mode, follower.ai.current != &"accompany")
	else:
		_check("roles_" + mode, follower.ai.current == &"accompany" and leader.ai.current == &"roam")
		var before := follower.position
		var left := follower._social_left
		var speed := follower.locomotion.speed
		_check("preview_" + mode, follower.ai.evaluate() == &"accompany" and follower._social_left == left
				and follower.position == before and follower.locomotion.speed == speed)
		if mode == "lost":
			actors.erase("fawn")
			locations.erase("fawn")
		var safe := true
		for i in 144:
			var threat := before + Vector3.RIGHT if mode == "danger" and i == 0 else Vector3.INF
			Animal.step_group(actors, locations, threat, RID(), STEP)
			if mode == "danger" and i == 0:
				_check("break_away", follower.ai.current == &"flee")
			if mode != "finish":
				safe = safe and follower.ai.current != &"accompany"
			else:
				safe = safe and leader.position.distance_to(follower.position) >= leader._radius + follower._radius
		_check("end_" + mode, safe and follower.ai.current != &"accompany")
		if mode == "finish":
			_check("travel_together", follower.position.z > before.z + 1.0)
	host.free()
