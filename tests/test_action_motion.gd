extends "res://tests/test_phase_three.gd"

const Motion := preload("res://scripts/ai/action_motion.gd")


func _run() -> void:
	var motion := Motion.new()
	motion.begin(&"test", 0.2, 0.0)
	motion.advance(0.21)
	_check("carry_time", motion.phase == Motion.Phase.ACTIVE and is_equal_approx(motion.elapsed, 0.01))
	motion.recover(0.25)
	motion.advance(0.125)
	_check("recovery", motion.progress() == 0.5 and Motion.new().phase == Motion.Phase.IDLE)
	motion.advance(0.125)
	_check("end", motion.phase == Motion.Phase.IDLE and motion.action == &"")
	for rate in [30, 60, 120]:
		_check("steer_%d" % rate, _steering(rate))
	await _hunt()
	_case_done(0 if _passed else 1)


func _steering(rate: int) -> bool:
	var dt := 1.0 / rate
	var motion := Motion.new()
	motion.begin(&"run", 0.0, 0.0)
	var distance := 0.0
	for i in rate:
		var speed := motion.speed
		var yaw := motion.heading
		var offset := Vector3.BACK * 10.0 if i < rate * 0.5 else Vector3.FORWARD * 10.0
		var step := motion.steer(offset, 3.0, 6.0, 4.0, dt)
		if absf(motion.speed - speed) > 6.0 * dt + 0.00001 \
				or absf(angle_difference(yaw, motion.heading)) > 4.0 * dt + 0.00001:
			return false
		if i < rate * 0.5:
			distance += step.length()
	return absf(distance - 0.75) <= 1.51 * dt and motion.speed < 0.5 and absf(motion.heading) > 1.0


func _hunt() -> void:
	seed(732)
	var route: Node3D = _start_at_den().get_node("Islet").course
	var field: Node3D = route.colony.foraging
	var fox: Node3D = field.animals.red_fox
	var away: Vector3 = route.origin + Vector3(0, 0.65, -4.45)
	await _ticks(12)
	route.player_state.spawn("primitive", away)
	# The first (late) release can put the rabbit within a single stride.
	# Exercise the early release here so stalking and recovery both occur.
	field._wait = 0.0
	var stalk := false
	var leap := false
	var brace := false
	var run := false
	var search := 0
	var peek := false
	for i in 600:
		await physics_frame
		var hunt: Motion = fox.pursuit
		var rabbit: Motion = field.rabbit_motion
		if hunt.phase == Motion.Phase.PREPARE and fox.pose._crouch > 0.5 and not stalk:
			var before := hunt.elapsed
			var facing := rabbit.heading
			fox.ai.evaluate()
			field.rabbit_ai.evaluate()
			_check("readonly", hunt.elapsed == before and rabbit.heading == facing)
			stalk = true
		if rabbit.phase == Motion.Phase.PREPARE and rabbit.action == &"flee":
			brace = field._rabbit_food == null and field._bite == 0.0 and rabbit.speed == 0.0
		if brace and rabbit.action == &"flee" and rabbit.speed > 1.0:
			run = true
		if stalk and hunt.phase == Motion.Phase.ACTIVE and fox.pose.position.y > 0.05:
			leap = true
		if fox.ai.current == &"search":
			search += 1
		if run and field.rabbit == field.burrow and field._hide_time > 0.0 and field._view._rabbit.visible:
			peek = true
		if peek and field._bite > 0.0:
			break
	_check("pounce", stalk and leap)
	_check("brace_escape", brace and run)
	var duration: float = float(search) / Engine.physics_ticks_per_second
	_check("search", absf(duration - field._hunt.search_s) <= 1.01 / Engine.physics_ticks_per_second
			and fox.pursuit.phase == Motion.Phase.IDLE)
	_check("peek_retry", peek and field._bite > 0.0)
	if not _passed:
		return
	# Start another pursuit while the rabbit is eating, then interrupt it with player danger.
	var crop: Node3D = field.fruit
	var dt := 1.0 / Engine.physics_ticks_per_second
	field._fox_rest = 0.0
	fox.position = field.rabbit - (field.bush - field.burrow).normalized() * 1.6
	field.step_animals(dt, away)
	_check("restart", fox.pursuit.phase == Motion.Phase.PREPARE)
	field.step_animals(dt, fox.position + Vector3.BACK)
	_check("interrupt", fox.ai.current == &"flee" and fox.pursuit.phase == Motion.Phase.IDLE and field._chase == 0.0)
	field.step_animals(dt, away)
	_check("no_stale_search", fox.ai.current != &"search" and field.fruit == crop and field.rabbit != field.burrow)
	# A scare at the burrow must not leave a pending dash for the next outing.
	field.rabbit = field.burrow
	field.step_rabbit(dt, field.burrow, false)
	_check("already_safe", field.fled and field.rabbit_motion.phase == Motion.Phase.IDLE)
