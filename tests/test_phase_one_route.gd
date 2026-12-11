extends SceneTree

const Course := preload("res://scripts/gen/phase_one.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var course := Course.new()
	course.with_view = false
	root.add_child(course)
	var original_drops: int = course.resources.loose.size()
	await _ticks(45)
	var switched := course.player_state.request_form("stone")
	Input.action_press("move_forward")
	var ticks := 0
	while is_instance_valid(course.wall) and ticks < 330:
		await physics_frame
		ticks += 1
	Input.action_release("move_forward")
	var wall_broken := not is_instance_valid(course.wall)
	var at_wall: Vector3 = course.player.body_center()
	var drops: int = course.resources.loose.size()
	var wall_passed: bool = switched and wall_broken and drops - original_drops == course.config.route.wall.drops.size()
	print("PASS_phase_one_wall=", wall_passed)
	if not wall_passed:
		print("wall_diagnostic switched=", switched, " broken=", wall_broken, " drops=", drops - original_drops,
				" course_position=", at_wall, " velocity=", course.player.body_velocity())
		quit(1)
		return
	await _move_until(course, func() -> bool: return course.player.body_center().z < 2.8, 240)
	var water_after_wall := course.player_state.request_form("water")
	Input.action_press("crawl")
	var slot_passed := await _move_until(course, func() -> bool: return course._exited_slot, 900)
	Input.action_release("crawl")
	await _ticks(12)
	var stone_before_lake := course.player_state.request_form("stone")
	var bottom := await _move_until(course, func() -> bool: return course._visited_lake_bottom, 720)
	var bed_center: Vector3 = course.player.body_center()
	var water_in_lake := course.player_state.request_form("water")
	var surfaced := await _move_until(course, func() -> bool: return course._visited_lake_surface, 720)
	var exit := await _move_until(course, func() -> bool: return course._completed, 1100)
	var passed := water_after_wall and slot_passed and stone_before_lake and bottom and water_in_lake and surfaced and exit
	print("PASS_phase_one_route=", passed)
	print("route_wall_ticks=%d wall_contact_z=%.3f slot=%s mid_switch=%s bed_y=%.3f bottom=%s water_in_lake=%s surface=%s exit=%s end=%s"
			% [ticks, at_wall.z, slot_passed, stone_before_lake, bed_center.y, bottom,
				water_in_lake, surfaced, exit, str(course.player.body_center()).replace(" ", "")])
	quit(0 if passed else 1)


func _move_until(course: Node3D, is_done: Callable, limit: int) -> bool:
	Input.action_press("move_forward")
	for index in limit:
		await physics_frame
		if not is_instance_valid(course.player) or is_done.call():
			break
	Input.action_release("move_forward")
	return is_done.call()


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame
