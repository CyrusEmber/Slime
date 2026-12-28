extends "res://tests/batch_case.gd"

const Follower := preload("res://scripts/slime_forms/space_slime.gd")
var _passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, result: bool) -> void:
	print("PASS_", label, "=", result)
	_passed = _passed and result


func _run() -> void:
	var at_60 := _pursuit(60)
	var at_120 := _pursuit(120)
	_check("tick_rates", absf(at_60 - at_120) < 0.04)
	var entry := _start_play()
	var course: Node3D = entry.get_node("Islet").course
	var companion := course.get_node("SpaceSlime") as Follower
	for i in 12:
		await physics_frame
	var phase := companion._clock
	var before := companion.global_position
	paused = true
	for i in 4:
		await physics_frame
	_check("pause", phase == companion._clock and before == companion.global_position)
	paused = false
	var open := false
	var closed := false
	var reopened := false
	var turned := false
	for i in 120:
		await physics_frame
		var eyes: Vector2 = companion._material.get_shader_parameter("eyes")
		var gaze: Vector3 = companion._material.get_shader_parameter("look")
		if eyes.x > 0.9 and gaze.y > 0.0 and absf(companion._roll) > 0.2:
			turned = true
		if eyes.x > 0.9:
			if eyes.y > 0.95:
				open = true
				reopened = reopened or closed
			elif open and eyes.y < 0.1:
				closed = true
	_check("blink", reopened)
	_check("look_around", turned)
	var center: Vector3 = course.player_state.body.body_center()
	var start := companion.global_position
	for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		companion.global_position = center + side * 0.9
		var offset := companion._anchor(center) - companion.global_position
		_check("free_side", Vector2(offset.x, offset.z).is_zero_approx())
	companion.global_position = start
	var floor_y: float = course.player_state.body.body_center().y
	var hover_y := companion.global_position.y
	Input.action_press("jump")
	for i in 42:
		await physics_frame
	Input.action_release("jump")
	var peaks := Vector2.ZERO
	var peak_frames := Vector2i.ZERO
	for i in 75:
		await physics_frame
		var rise: float = course.player_state.body.body_center().y - floor_y
		if rise > peaks.x:
			peaks.x = rise
			peak_frames.x = i
		if companion.global_position.y - hover_y > peaks.y:
			peaks.y = companion.global_position.y - hover_y
			peak_frames.y = i
	print("JUMP_PEAKS=", peaks, " frames=", peak_frames)
	_check("jump_lag", peaks.x > 0.1 and peaks.y > 0.05 and peak_frames.y > peak_frames.x)
	companion.global_position += Vector3.RIGHT * 20.0
	await physics_frame
	_check("recovery", companion.velocity.is_zero_approx() and companion.global_position.distance_to(
			course.player_state.body.body_center()) < 1.5)
	companion.velocity = Vector3.FORWARD
	course.resources.respawn()
	_check("respawn", companion.velocity.is_zero_approx() and companion.global_position.is_equal_approx(
			companion._anchor(course.player_state.checkpoint)))
	_check("independent", course.colony.residents.is_empty() and entry.find_children(
			"*", "", true, false).filter(func(n): return n is Follower).size() == 1)
	# Nonfatal respawn uses the resource default, not the survival preset.
	course.player_state.volume_ratio = course.colony.settings.player_start_volume
	_case_done(0 if _passed else 1)


func _pursuit(hz: int) -> float:
	var slime := Follower.new()
	root.add_child(slime)
	var delta := 1.0 / hz
	var target := Vector3(3, 1, 0)
	slime._approach(target, delta)
	var initial := slime.velocity.length()
	for i in hz / 2 - 1:
		slime._approach(target - slime.position, delta)
	var halfway := slime.position.x
	var speed := slime.velocity.length()
	_check("accelerate_%d" % hz, initial > 0 and speed > initial and slime.position.y > 0)
	for i in hz * 2:
		slime._approach(target - slime.position, delta)
	_check("settle_%d" % hz, slime.position.distance_to(target) < 0.002 and slime.velocity.length() < 0.01)
	target.y = -2.0
	for i in hz:
		slime._approach(target - slime.position, delta)
	_check("dive_%d" % hz, slime.position.y < -1.9)
	slime.free()
	return halfway
