extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1280, 720)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	var course: Node3D = entry.get_node("Islet/WestTerrace")
	var menu := course.get_node("SlimePhysics")
	var state: Node3D = course.player_state
	var path := "user://test_water_menu_%d.cfg" % OS.get_process_id()
	menu.profile_path = path
	for i in 40:
		await physics_frame
	await _key(KEY_TAB)
	if paused or not menu.get_node("Overlay").visible:
		push_error("Tab did not open water physics")
		quit(1)
		return
	var pressure := menu.get_node("%Fields/pressure_coefficient") as SpinBox
	var target := 2.5 if pressure.value != 2.5 else 3.0
	var original: Node3D = state.body
	menu.find_child("Pressure", true, false).value = target
	await process_frame
	var live := is_equal_approx(original.get_node("Slime").configured_pressure(), target)
	var panel := menu.get_node("Overlay/Center/Panel") as Control
	var layout_ok: bool = menu.get_node("Overlay").scale == Vector2.ONE
	layout_ok = layout_ok and root.get_visible_rect().encloses(panel.get_global_rect())
	live = live and not FileAccess.file_exists(path)
	print("PASS_live_pressure=", live)
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		var folder := "res://screenshots/islet/island_playground"
		if DirAccess.make_dir_recursive_absolute(folder) != OK or root.get_texture().get_image().save_png(
				folder.path_join("water_menu.png")) != OK:
			quit(1)
			return
	menu.get_node("%Apply").pressed.emit()
	await process_frame
	var saved := ConfigFile.new()
	var ok := saved.load(path) == OK
	if ok:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		ok = is_equal_approx(saved.get_value("water_slime", "pressure_coefficient"), target)
	ok = ok and live and original == state.body and not paused and is_equal_approx(state.body.get_node("Slime").pressure_coefficient, target)
	print("PASS_pressure_applied=", ok)
	await _click(menu.find_child("stone", true, false))
	await physics_frame
	await physics_frame
	ok = ok and state.form_id == "stone" and not paused and menu.get_node("Overlay").visible
	for i in 35:
		await physics_frame
	await _click(menu.find_child("water", true, false))
	await physics_frame
	await physics_frame
	ok = ok and state.form_id == "water" and not paused and is_equal_approx(pressure.value, target)
	ok = ok and is_equal_approx(state.body.get_node("Slime").configured_pressure(), target)
	await _key(KEY_B)
	ok = ok and paused and not menu.get_node("Overlay").visible
	await _key(KEY_B)
	await _key(KEY_TAB)
	await _click(menu.get_node("%ShowJump"))
	ok = ok and not paused and menu.get_node("%JumpPage").is_visible_in_tree()
	layout_ok = layout_ok and root.get_visible_rect().encloses(menu.get_node("%JumpPage").get_global_rect())
	print("PASS_gm_layout=", layout_ok)
	ok = ok and layout_ok
	for i in 50:
		await physics_frame
	var before: Vector3 = state.body.body_center()
	Input.action_press("move_right")
	Input.action_press("jump")
	for i in 30:
		await physics_frame
	Input.action_release("jump")
	Input.action_release("move_right")
	for i in 12:
		await physics_frame
	var delta: Vector3 = state.body.body_center() - before
	print("GM movement=", delta)
	ok = ok and delta.x > 0.1 and delta.y > 0.1 and menu.get_node("Overlay").visible
	await _key(KEY_TAB)
	print("PASS_water_menu=", ok and not paused)
	quit(0 if ok and not paused else 1)


func _click(button: Button) -> void:
	await process_frame
	var point := button.get_global_transform_with_canvas() * (button.size * 0.5)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event, true)
	await process_frame
