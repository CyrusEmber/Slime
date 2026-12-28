extends SceneTree

## Follow the generated market street both ways without warping the body.
var city: Node3D
var course: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var entry := preload("res://scenes/pcg_test.tscn").instantiate()
	entry.pcg_plan = preload("res://scripts/gen/poi_regions.gd").new()
	if not entry.pcg_plan.read_file(entry.pcg_plan.WORLD):
		quit(1)
		return
	entry.playable = true
	change_scene_to_node(entry)
	await scene_changed
	city = current_scene.get_node("Kingdom6")
	course = current_scene.course
	await _ticks(30)
	var body: Node3D = course.player
	var passed := await _trip()
	passed = passed and is_instance_valid(body) and course.player == body
	print("PASS_KINGDOM_DEPTHS=", passed)
	unload_current_scene()
	await _ticks(30)
	quit(0 if passed else 1)


func _trip() -> bool:
	if not await _walk(Vector2(0, -17.46), 1100) or _position().y > -3.0:
		return false
	if not await _walk(Vector2(-3.56, -17.46), 160):
		return false
	if not await _run_straight(Vector2(-3.56, -4.63), 480):
		return false
	var cage := course.player.get_node("Slime") as SoftBody3D
	var empty_mass := cage.total_mass
	await _press("cargo_collect")
	var cargo: Dictionary = course.resources.inventory_summary()
	if cargo.counts.get("clay", 0) != 1 or cargo.mass_kg <= 0.0:
		return false
	var loaded_mass: float = empty_mass + cargo.mass_kg
	if not is_equal_approx(cage.total_mass, loaded_mass):
		push_error("Clay did not load the player body")
		return false
	for goal in [Vector2(-3.56, -17.46), Vector2(0, -17.46)]:
		if not await _walk(goal, 820):
			return false
	if not await _run_straight(Vector2(0, 3.93), 820) or _position().y < 0:
		return false
	if course.resources.inventory_summary().ids != cargo.ids or not is_equal_approx(cage.total_mass, loaded_mass):
		push_error("Lost clay or its mass on the market ramp")
		return false
	# Wait by the shell outlet, clear of the heat at the mouth of the kiln.
	for goal in [Vector2(3.7, 3.85), Vector2(6.6, 2.2), Vector2(8.56, 2.1), Vector2(8.56, 1.22)]:
		if not await _walk(goal, 220):
			return false
	await _press("den_interact")
	var kiln := city.get_node("Smithy")
	if kiln._remaining <= 0.0:
		return false
	await _ticks(ceili(kiln._remaining * Engine.physics_ticks_per_second) + 12)
	await _press("cargo_collect")
	return course.resources.inventory_summary().counts.get("fired_shell", 0) == 1


## Exercise the running stroke on the two long straights, keeping the same time limits.
func _run_straight(goal: Vector2, ticks: int) -> bool:
	Input.action_press("roll")
	var reached := await _walk(goal, ticks)
	Input.action_release("roll")
	return reached


func _position() -> Vector3:
	return city.to_local(course.player.body_center())


func _walk(goal: Vector2, ticks: int) -> bool:
	for i in ticks:
		await physics_frame
		var p := _position()
		var delta := goal - Vector2(p.x, p.z)
		if delta.length() < 0.16:
			for action in ["move_forward", "move_back", "move_left", "move_right"]:
				Input.action_release(action)
			print("Reached ", p, " in ", i + 1, "/", ticks, " ticks")
			return true
		var d := delta.normalized()
		for pair in [["move_right", d.x], ["move_left", -d.x], ["move_forward", -d.y], ["move_back", d.y]]:
			if pair[1] > 0.01:
				Input.action_press(pair[0], pair[1])
			else:
				Input.action_release(pair[0])
	push_error("Could not reach %s from %s" % [goal, _position()])
	return false


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _press(action: String) -> void:
	Input.action_press(action)
	await physics_frame
	Input.action_release(action)
	await physics_frame
