extends SceneTree

const Course := preload("res://scripts/gen/phase_one.gd")
const RockSurface := preload("res://scripts/slime_forms/rock_surface.gd")

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var course := Course.new()
	root.add_child(course)
	var state := course.player_state
	state.switch_blocked.connect(func(id: String) -> void: print("rock_switch_blocked=", id))
	await _ticks(45)
	await _switch()
	_check(state.form_id == "stone", "first_switch_selects_armor")
	await _switch()
	if not _check(state.form_id == "rock", "second_switch_selects_rock"):
		quit(1)
		return
	state.spawn("rock", Vector3(0.0, 0.53, 17.5))
	await _ticks(30)
	var body := state.body as RigidBody3D
	var visual := body.get_node_or_null("RockSurface") as RockSurface.Surface
	if not _check(visual != null and not body.has_node("StoneCore"), "has_solid_surface"):
		quit(1)
		return
	var material := visual.stone.get_surface_override_material(0) as StandardMaterial3D
	var appearance: Dictionary = state.profiles.rock.visual.solid
	_check(material.albedo_texture != null and material.normal_enabled and material.vertex_color_use_as_albedo
			and is_equal_approx(material.roughness, appearance.material.roughness),
			"configured_rock_material")
	var invalid := appearance.duplicate(true)
	invalid.material.roughness = 1.1
	_check(RockSurface.invalid_field(invalid) == "material.roughness", "invalid_rock_field")

	var start := body.position
	_press_key(KEY_SPACE)
	Input.action_press("crawl")
	var jump_rise := 0.0
	for i in 30:
		await physics_frame
		jump_rise = maxf(jump_rise, body.position.y - start.y)
	_press_key(KEY_SPACE, false)
	Input.action_release("crawl")
	_check(jump_rise < 0.02 and body.position.distance_to(start) < 0.02, "no_jump_or_squeeze")

	var resources: Node3D = course.resources
	resources.add_item("stone", start + Vector3(0.0, -0.16, 0.55))
	await _ticks(25)
	_check(resources.collect_nearest() and resources.carried[0].kind == "stone", "collects_stone")
	_check(resources._cargo_material == null, "hides_carried_stone")
	body.rotation.z = 0.38
	var pose := body.quaternion
	_check(resources.eat_resource() and resources.carried.is_empty(), "eats_carried_stone")
	var resized := state.body as RigidBody3D
	var new_visual := resized.get_node("RockSurface") as RockSurface.Surface
	_check(is_equal_approx(state.volume_ratio, 1.02) and resized.quaternion.is_equal_approx(pose)
			and is_equal_approx(new_visual.scale.x, resized.body_extent(Vector3.UP)), "rebuild_keeps_pose_and_scale")

	var drops: int = resources.loose.size()
	_check(await _move_until(func() -> bool: return not is_instance_valid(course.wall), 330)
			and resources.loose.size() == drops + course.config.route.wall.drops.size(), "rock_breaks_wall")
	await _move_until(func() -> bool: return course.player.body_center().z < 2.8, 240)
	await _switch()
	_check(state.form_id == "water", "third_switch_returns_to_water")
	Input.action_press("crawl")
	_check(await _move_until(func() -> bool: return course._exited_slot, 900), "water_passes_slot")
	Input.action_release("crawl")
	var exit_z := float(course.config.route.lake.ramp_end_z) - 0.8
	_check(await _move_until(func() -> bool: return course.player.body_center().z < exit_z, 1800),
			"water_reaches_exit")
	await _ticks(2)
	_check(course._visited_lake_surface and not course._visited_lake_bottom and not course._completed
			and tr("Reach the lakebed as stone or rock") in course._status.text
			and not tr("Float near the lake surface as water") in course._status.text, "exit_shows_missing_lakebed")
	_check(await _move_until(func() -> bool: return course.player.body_center().z > -24.0, 720, "move_back"),
			"can_return_to_lake")
	await _switch()
	await _switch()
	_check(state.form_id == "rock", "rock_in_lake")
	_check(await _move_until(func() -> bool: return course._visited_lake_bottom, 850, "move_back"),
			"rock_reaches_lake_bed")
	var bottom_y: float = course.player.body_center().y
	_check(await _move_until(func() -> bool: return course._completed, 1200)
			and state.form_id == "rock" and course._status.text == "Phase 1 complete", "rock_finishes_after_water")
	var final_y: float = course.player.body_center().y
	print("rock_jump_rise_m=%.4f bottom_y_m=%.3f ramp_exit_y_m=%.3f" % [jump_rise, bottom_y, final_y])
	quit(1 if _failed else 0)


func _move_until(done: Callable, limit: int, action := "move_forward") -> bool:
	Input.action_press(action)
	for i in limit:
		await physics_frame
		if done.call():
			break
	Input.action_release(action)
	return done.call()


func _switch() -> void:
	await process_frame
	_press_key(KEY_F)
	await _ticks(2)
	_press_key(KEY_F, false)
	await _ticks(2)


func _press_key(key: Key, pressed := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _check(passed: bool, label: String) -> bool:
	print("PASS_", label, "=", passed)
	_failed = _failed or not passed
	return passed
