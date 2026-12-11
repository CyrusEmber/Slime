extends SceneTree

const Course := preload("res://scripts/gen/phase_one.gd")
const Resources := preload("res://scripts/slime_forms/resources.gd")

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var course := Course.new()
	course.with_view = false
	course.slot_fixture = true
	root.add_child(course)
	var state := course.player_state
	var resources := Resources.new()
	course.add_child(resources)
	resources.setup(state, {})
	var start := Vector3(0.0, 0.55, 6.0)
	state.checkpoint = start
	state.spawn("stone", start)
	await _ticks(60)
	var empty_speed := await _step_right(course)
	state.spawn("stone", start)
	await _ticks(60)
	for i in 5:
		resources.add_item("water", start + Vector3((i - 2) * 0.15, 0.0, 0.65))
	await _ticks(24)
	for i in 5:
		_check(resources.collect_nearest(), "collect_%d" % i)
	_check(resources.carried.size() == 5, "five_items")
	var full_speed := await _step_right(course)
	var ratio := full_speed / maxf(empty_speed, 0.001)
	_check(ratio <= 0.85, "carrying_slows_acceleration")
	_check(resources._cargo_material == null, "stone_hides_cargo")
	_check(state.request_form("water"), "switch_preserves_load")
	await _ticks(30)
	_check(resources.carried.size() == 5, "load_kept_after_switch")
	_check(resources._cargo_material.get_shader_parameter("carried_count") == 5, "water_shows_five_slots")
	for i in 30:
		var action := "move_left" if i % 2 == 0 else "move_right"
		Input.action_press(action)
		await _ticks(Engine.physics_ticks_per_second)
		Input.action_release(action)
	_check(resources.carried.size() == 5 and resources.loose.is_empty(), "retains_five_items_for_30_seconds")
	for i in 3:
		_check(resources.eat_resource(), "eat_%d" % i)
		await _ticks(20)
	_check(absf(state.volume_ratio - 1.06) < 0.001, "three_items_add_six_percent")
	state.spawn("water", start + Vector3.UP * 10.0)
	await _ticks(160)
	var after_fall: float = state.volume_ratio
	_check(1.06 - after_fall >= 0.10, "ten_meter_fall")
	state.volume_ratio = 0.31
	state.spawn("water", start + Vector3.UP * 10.0)
	await _ticks(160)
	_check(is_equal_approx(state.volume_ratio, 1.0), "death_restores_volume")
	_check(resources.carried.is_empty() and resources.loose.size() == 2, "death_drops_load")
	_check(course.player.body_center().distance_to(state.checkpoint) < 0.5, "death_returns_to_checkpoint")
	state.volume_ratio = 0.4
	state.spawn("water", start)
	await _ticks(60)
	for i in 20:
		var x := (float(i % 5) - 2.0) * 0.17
		var z := 0.25 + floorf(float(i) / 5.0) * 0.15
		resources.add_item("water", start + Vector3(x, 0.01, z))
	await _ticks(25)
	for i in 20:
		var ate := resources.eat_resource()
		if not ate:
			print("recovery_attempt=", i, " remaining=", resources.loose.size(), " center=", course.player.body_center(),
					" grounded=", course.player.body_is_grounded(), " volume=", state.volume_ratio)
		_check(ate, "recovery_eat_%d" % i)
		await _ticks(16)
	var recovery_seconds := 345.0 / Engine.physics_ticks_per_second
	_check(recovery_seconds <= 60.0 and state.volume_ratio >= 0.799, "recovery_within_60_seconds")
	print("loaded_speed_ratio=%.3f empty_start_speed=%.3f loaded_start_speed=%.3f drop_loss=%.3f recovery_s=%.2f"
			% [ratio, empty_speed, full_speed, 1.06 - after_fall, recovery_seconds])
	quit(1 if _failed else 0)


func _step_right(course: Node3D) -> float:
	Input.action_press("move_right")
	await _ticks(12)
	Input.action_release("move_right")
	return course.player.body_velocity().x


func _check(passed: bool, id: String) -> void:
	_failed = _failed or not passed
	print("PASS_phase_one_", id, "=", passed)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame
