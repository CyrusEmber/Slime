extends "res://tests/batch_case.gd"

const Course := preload("res://scripts/gen/phase_one.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var course := Course.new()
	course.phase_two = true
	course.with_view = false
	root.add_child(course)
	_case_done(0 if await _kiln_trip(course, Vector3.ZERO) else 1)


func _kiln_trip(course: Node3D, origin: Vector3) -> bool:
	var kiln := course.get_node("Kiln")
	await _ticks(30)
	# The pottery and lock can already have fired shells on their shelves.
	var initial_shells := _loose_shells(course)
	var reached_kiln := await _move(&"move_right", func() -> bool:
		return (course.player.body_center() - origin).x > 1.1, 120)
	await _press(&"cargo_collect")
	var missing: bool = reached_kiln and kiln._remaining == 0.0 and not is_instance_valid(kiln._finished)
	missing = missing and _loose_shells(course) == initial_shells
	await _move(&"move_left", func() -> bool:
		return (course.player.body_center() - origin).x < 0.06, 120)
	Input.action_press("crawl")
	var shore := await _move(&"move_forward", func() -> bool:
		return (course.player.body_center() - origin).z < -4.75, 900)
	Input.action_release("crawl")
	await _press(&"cargo_collect")
	var clay: bool = course.resources.carried.size() == 1 and course.resources.carried[0].kind == "clay"
	Input.action_press("crawl")
	var returned := await _move(&"move_back", func() -> bool:
		var distance: float = (course.player.body_center() - origin).z
		if distance > 0.8:
			Input.action_release("crawl")
		return distance > 3.9, 900)
	Input.action_release("crawl")
	var home := await _move(&"move_right", func() -> bool:
		return (course.player.body_center() - origin).x > 1.07, 120)
	# After crawling back, residual motion can leave the player beyond pickup
	# reach. Walk up to the output shelf before trying to fire the kiln.
	if (course.player.body_center() - origin).z > 3.95:
		await _move(&"move_forward", func() -> bool:
			return (course.player.body_center() - origin).z < 3.74, 90)
	await _press(&"cargo_collect")
	var started: bool = kiln._remaining > 0.0 and course.resources.carried.is_empty()
	await _press(&"cargo_collect")
	var duration: float = kiln._settings.firing_seconds
	await _ticks(ceili(duration * float(Engine.physics_ticks_per_second)) + 15)
	var shell: RigidBody3D = kiln._finished
	var produced := is_instance_valid(shell) and _loose_shells(course) == initial_shells + 1
	produced = produced and course.resources.loose.has(shell)
	await _press(&"cargo_collect")
	var picked: bool = course.resources.carried.size() == 1
	picked = picked and course.resources.carried[0].kind == "fired_shell" and course.resources.carried[0] == shell
	var hauled: bool = shore and clay and returned and home
	print("PASS_missing_clay=", missing)
	print("PASS_haul_to_kiln=", hauled)
	print("PASS_fire_and_pick_up=", started and produced and picked)
	print("firing_s=", duration, " shore=", shore, " clay=", clay, " returned=", returned,
			" home=", home, " started=", started, " produced=", produced, " picked=", picked,
			" end=", course.player.body_center())
	return missing and hauled and started and produced and picked


func _loose_shells(course: Node3D) -> int:
	var count := 0
	for item in course.resources.loose:
		if item.kind == "fired_shell":
			count += 1
	return count


func _move(action: StringName, reached: Callable, frame_limit: int) -> bool:
	Input.action_press(action)
	for frame in frame_limit:
		if reached.call():
			break
		await physics_frame
	Input.action_release(action)
	return reached.call()


func _press(action: StringName) -> void:
	Input.action_press(action)
	await _ticks(2)
	Input.action_release(action)
	await _ticks(2)


func _ticks(count: int) -> void:
	for frame in count:
		await physics_frame
