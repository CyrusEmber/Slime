extends SceneTree

const Course := preload("res://scripts/gen/phase_one.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var course := Course.new()
	course.with_view = false
	course.slot_fixture = true
	root.add_child(course)
	var water := course.player
	var slot: Dictionary = course.config.slot
	await _ticks(60)
	var start: Vector3 = water.body_center()
	Input.action_press("crawl")
	await _ticks(45)
	var free_width: float = water.body_extent(Vector3.LEFT) + water.body_extent(Vector3.RIGHT)
	Input.action_press("move_forward")
	var elapsed := 0
	var exit_z: float = float(slot.entrance_z) - float(slot.length)
	var inside_width := 0.0
	var max_wall_overlap := 0.0
	var nearest_z := start.z
	var blocked_in_slot := false
	while elapsed < 900:
		await physics_frame
		elapsed += 1
		var center: Vector3 = water.body_center()
		nearest_z = minf(nearest_z, center.z)
		if center.z < float(slot.entrance_z) - 0.5 and center.z > exit_z + 0.5:
			var left: float = water.body_extent(Vector3.LEFT)
			var right: float = water.body_extent(Vector3.RIGHT)
			inside_width = maxf(inside_width, left + right)
			max_wall_overlap = maxf(max_wall_overlap, maxf(left - center.x, right + center.x) - float(slot.width) * 0.5)
			if not blocked_in_slot:
				blocked_in_slot = not course.player_state.request_form("stone")
				if not blocked_in_slot:
					push_error("Stone fit inside the physical slot")
					quit(1)
					return
		if center.z + water.body_extent(Vector3.BACK) < exit_z:
			break
	Input.action_release("move_forward")
	Input.action_release("crawl")
	await _ticks(120)
	var recovery_width: float = water.body_extent(Vector3.LEFT) + water.body_extent(Vector3.RIGHT)
	var seconds := float(elapsed) / Engine.physics_ticks_per_second
	var passed := elapsed < 900 and blocked_in_slot and inside_width > 0.0 and recovery_width > inside_width + 0.15
	passed = passed and max_wall_overlap <= 0.06
	course.player_state.spawn("stone", start)
	await _ticks(45)
	Input.action_press("move_forward")
	await _ticks(240)
	Input.action_release("move_forward")
	var stone_z: float = course.player.body_center().z
	passed = passed and stone_z >= float(slot.entrance_z)
	print("PASS_phase_one_slot=", passed)
	print("slot_time_s=%.3f free_width_m=%.3f inside_width_m=%.3f recovery_width_m=%.3f wall_overlap_m=%.3f water_z=%.3f stone_z=%.3f"
			% [seconds, free_width, inside_width, recovery_width, max_wall_overlap, nearest_z, stone_z])
	quit(0 if passed else 1)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame
