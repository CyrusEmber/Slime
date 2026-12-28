extends SceneTree

const Course := preload("res://scripts/gen/phase_one.gd")
const SINK_LIMIT_S := 12.0
const EXIT_LIMIT_S := 25.0
const FLOOR_TOLERANCE_M := 0.08


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var course := Course.new()
	course.with_view = false
	root.add_child(course)
	var lake: Dictionary = course.config.route.lake
	var ramp := course.get_node("LakeRamp") as StaticBody3D
	var shore := course.get_node("Exit") as StaticBody3D
	var ramp_size: Vector3 = ramp.get_child(0).shape.size
	var shore_size: Vector3 = shore.get_child(0).shape.size
	var crest := ramp.to_global(Vector3(0, ramp_size.y, -ramp_size.z) * 0.5)
	var edge := shore.to_global(Vector3(0, shore_size.y, shore_size.z) * 0.5)
	var flush := crest.is_equal_approx(edge)
	print("PASS_lake_ramp_flush=", flush)
	var level: float = lake.level
	var radius: float = course.player_state.profiles.stone.body.radius_m
	var start_z := float(lake.entry_z) - 2.5
	course.player_state.spawn("stone", Vector3(0.0, level + radius + 0.12, start_z))
	var stone := course.player
	var ticks_per_second := Engine.physics_ticks_per_second
	var expected_bottom_y := level - float(lake.depth) + radius
	var sink_ticks := 0
	var settled := false
	while sink_ticks < roundi(SINK_LIMIT_S * ticks_per_second):
		await physics_frame
		sink_ticks += 1
		var center: Vector3 = stone.body_center()
		var velocity: Vector3 = stone.body_velocity()
		var bottom_error := absf(center.y - expected_bottom_y)
		if bottom_error <= FLOOR_TOLERANCE_M and stone.body_is_grounded() and absf(velocity.y) < 0.1:
			settled = true
			break

	var bottom_depth := level - float(stone.body_center().y)
	var ramp_start_tick := -1
	var exit_ticks := 0
	var reached_shore := false
	Input.action_press("move_forward")
	while settled and exit_ticks < roundi(EXIT_LIMIT_S * ticks_per_second):
		await physics_frame
		exit_ticks += 1
		var center: Vector3 = stone.body_center()
		if ramp_start_tick < 0 and center.z <= float(lake.flat_end_z):
			ramp_start_tick = exit_ticks
		if center.z < float(lake.ramp_end_z) - radius and center.y - radius >= level - FLOOR_TOLERANCE_M:
			reached_shore = true
			break
	Input.action_release("move_forward")
	var final_position: Vector3 = stone.body_center()
	var ramp_seconds := float(exit_ticks - ramp_start_tick) / ticks_per_second if ramp_start_tick >= 0 else INF
	var passed := settled and reached_shore and ramp_start_tick >= 0 and course.player == stone
	print("stone_lake_depth_m=%.3f sink_s=%.3f ramp_s=%.3f exit_s=%.3f final_y_m=%.3f final_z_m=%.3f" %
			[bottom_depth, float(sink_ticks) / ticks_per_second, ramp_seconds,
			float(exit_ticks) / ticks_per_second, final_position.y, final_position.z])
	print("PASS_phase_one_stone_lake=", passed)
	var water_passed := await _check_water_dive(course, lake, start_z)
	quit(0 if flush and passed and water_passed else 1)


func _check_water_dive(course: Node3D, lake: Dictionary, start_z: float) -> bool:
	var level := float(lake.level)
	course.player_state.spawn("water", Vector3(0.0, level - 0.4, start_z))
	var water: Node3D = course.player
	var ticks_per_second := Engine.physics_ticks_per_second
	var launch_speed := 0.0
	for i in 3 * ticks_per_second:
		await physics_frame
		if i < 3:
			launch_speed = maxf(launch_speed, water.body_velocity().length())
	var stable_launch := launch_speed < 1.0
	print("PASS_water_spawn_at_rest=", stable_launch, " peak_mps=", launch_speed)
	var start_depth := level - float(water.body_center().y)
	_press_ctrl(true)
	var dive_ticks := 0
	var reached_bed := false
	for i in 8 * ticks_per_second:
		await physics_frame
		dive_ticks += 1
		if water.body_is_grounded() and level - float(water.body_center().y) >= float(lake.depth) - 0.65:
			reached_bed = true
			break
	var dive_depth := level - float(water.body_center().y)
	_press_ctrl(false)
	var rise_ticks := 0
	var resurfaced := false
	for i in 15 * ticks_per_second:
		await physics_frame
		rise_ticks += 1
		var depth := level - float(water.body_center().y)
		if depth >= 0.3 and depth <= 0.7 and absf(water.body_velocity().y) < 0.1:
			resurfaced = true
			break
	var passed := stable_launch and start_depth >= 0.3 and start_depth <= 0.7 and reached_bed and resurfaced
	print("water_dive_depth_m=%.3f dive_s=%.2f rise_s=%.2f water_resurfaced=%s"
			% [dive_depth, float(dive_ticks) / ticks_per_second, float(rise_ticks) / ticks_per_second, resurfaced])
	print("PASS_phase_one_water_dive=", passed)
	return passed


func _press_ctrl(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_CTRL
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()
