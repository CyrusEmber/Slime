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
	state.water_learned = true
	# Use the same open ground as the survival movement checks.
	state.checkpoint = course.origin + course._vector(course._den.spawn)
	state.spawn("water", state.checkpoint)
	for i in 40:
		await physics_frame
	await _key(KEY_TAB)
	if menu.get_node("Overlay").visible:
		push_error("Tab still opens GM")
		quit(1)
		return
	var performance := menu.get_node("Performance") as Label
	var headless := DisplayServer.get_name() == "headless"
	var diagnostics_ok := performance.visible == (not headless)
	if headless:
		performance.show()
	await process_frame
	menu._gm._sample_start_usec = Time.get_ticks_usec() - 300_000
	await process_frame
	diagnostics_ok = diagnostics_ok and performance.is_visible_in_tree() and menu._gm._frames == 0
	var readings: Array = performance.get_node("LocalizedText").values
	diagnostics_ok = diagnostics_ok and readings.size() == 16
	if readings.size() == 16:
		diagnostics_ok = diagnostics_ok and readings[12] == readings[14] + readings[15]
		diagnostics_ok = diagnostics_ok and readings[13] >= readings[12] and (headless or readings[12] > 0)
		var center: Vector3 = state.body.body_center()
		diagnostics_ok = diagnostics_ok and Vector3(readings[5], readings[6], readings[7]).distance_to(center) < 0.1
		diagnostics_ok = diagnostics_ok and readings[8] >= 0 and readings[8] < 360
		diagnostics_ok = diagnostics_ok and not String(readings[11]).is_empty()
	var island: Node3D = entry.get_node("Islet")
	island.weather.set_review_hour(22.5)
	island.set_weather("mist")
	menu._gm._sample_start_usec = Time.get_ticks_usec() - 300_000
	await process_frame
	diagnostics_ok = diagnostics_ok and performance.text.contains("22:30")
	await _key(KEY_F3)
	var engines := menu.get_node("%Engine") as OptionButton
	var uses_jolt := engines.get_item_text(engines.selected) == "Jolt Physics" and engines.is_item_disabled(1)
	print("PASS_xpbd_engine=", uses_jolt)
	if paused or not menu.get_node("Overlay").visible or not menu.find_child("VSync", true, false):
		push_error("F3 did not open water physics with VSync")
		quit(1)
		return
	var stats := menu.find_child("AIStats", true, false) as Label
	await physics_frame
	await physics_frame
	var report: Dictionary = island.activity.snapshot().audit
	diagnostics_ok = diagnostics_ok and not report.is_empty() and report.routine.visits > 0 \
			and report.pickups.batches > 0 and report.owners.size() > 0 and not report.owners.has("")
	if not report.is_empty():
		print("GM_SAMPLING steps=", report.steps, " actors=", report.routine.visits,
				" pickups=", report.pickups.batches, " owners=", report.owners.size())
	var activity: Array = stats.get_node("LocalizedText").values
	var agents := get_nodes_in_group(&"island_ai_lod")
	var registered: Array = island.activity.schedulers()
	for agent in agents:
		if island.is_ancestor_of(agent) and agent not in registered:
			push_error("Missing scheduler %s" % agent.get_path())
			diagnostics_ok = false
	for brain in entry.find_children("*", "BTPlayer", true, false):
		var host := brain.get_parent()
		diagnostics_ok = diagnostics_ok and agents.any(func(agent): return agent.get_parent() == host)
	diagnostics_ok = diagnostics_ok and activity[0] > 30 and activity[3] > 0 and activity[4] > 0
	var culling := menu.find_child("Occlusion", true, false) as Button
	var proxies := menu.find_child("Occluders", true, false) as Button
	var initial := root.use_occlusion_culling
	diagnostics_ok = diagnostics_ok and culling.button_pressed == initial and not proxies.button_pressed
	await _click(culling)
	diagnostics_ok = diagnostics_ok and root.use_occlusion_culling != initial
	await _click(proxies)
	var previews := island.find_children("OcclusionPreview", "MeshInstance3D", true, false)
	diagnostics_ok = diagnostics_ok and previews.size() > 1 and root.use_occlusion_culling != initial
	for mesh in previews:
		diagnostics_ok = diagnostics_ok and mesh.ignore_occlusion_culling and mesh.get_parent() is OccluderInstance3D
	await _click(culling)
	diagnostics_ok = diagnostics_ok and root.use_occlusion_culling == initial and proxies.button_pressed
	await _click(proxies)
	diagnostics_ok = diagnostics_ok and island.find_children("OcclusionPreview", "MeshInstance3D", true, false).is_empty()
	var pressure := menu.get_node("%Fields/pressure_coefficient") as SpinBox
	var debug := menu.find_child("Debug", true, false) as Button
	var labels := entry.find_children("*", "Label3D", true, false)
	var prompt: Control = course.resources.pickup_hint
	var overhead := labels.filter(func(label): return label.billboard != BaseMaterial3D.BILLBOARD_DISABLED)
	var fixed := labels.filter(func(label): return label.billboard == BaseMaterial3D.BILLBOARD_DISABLED)
	diagnostics_ok = diagnostics_ok and not debug.button_pressed and overhead.is_empty()
	diagnostics_ok = diagnostics_ok and prompt.get_parent() is CanvasLayer and prompt.get_parent().visible
	diagnostics_ok = diagnostics_ok and fixed.all(func(label): return label.layers != 0)
	const Overhead := preload("res://scripts/ui/overhead_text.gd")
	var late := Overhead.new()
	course.add_child(late)
	late.text = "!"
	late.hide()
	await process_frame
	diagnostics_ok = diagnostics_ok and late.label == null
	await _click(debug)
	var anchors := get_nodes_in_group(Overhead.GROUP)
	diagnostics_ok = diagnostics_ok and anchors.size() > 1 and anchors.all(func(a): return a.label != null)
	diagnostics_ok = diagnostics_ok and late.label.text == "!" and not late.label.is_visible_in_tree()
	var live_anchor := Overhead.new()
	course.add_child(live_anchor)
	live_anchor.font_size = 55
	await process_frame
	live_anchor.text = "?"
	diagnostics_ok = diagnostics_ok and live_anchor.label.font_size == 55 and live_anchor.label.text == "?"
	await _click(debug)
	diagnostics_ok = diagnostics_ok and prompt.get_parent().visible and live_anchor.label == null
	diagnostics_ok = diagnostics_ok and anchors.all(func(a): return a.label == null)
	diagnostics_ok = diagnostics_ok and entry.find_children("*", "Label3D", true, false).size() == fixed.size()
	late.queue_free()
	live_anchor.queue_free()
	var forces := menu.get_node("ForceDebug") as Control
	var toggle := menu.find_child("Forces", true, false) as Button
	var forces_ok := not forces.visible
	toggle.pressed.emit()
	await physics_frame
	await physics_frame
	forces_ok = forces_ok and forces.visible and forces._sample.has("floor_grip")
	toggle.pressed.emit()
	if not forces_ok or forces.visible:
		push_error("F3 force overlay did not toggle or sample the selected body")
		quit(1)
		return
	print("PASS_force_overlay=true")
	var target := 2.5 if pressure.value != 2.5 else 3.0
	var original: Node3D = state.body
	menu.find_child("Pressure", true, false).value = target
	await process_frame
	var live := is_equal_approx(original.get_node("Slime").configured_pressure(), target)
	var panel := menu.get_node("Overlay/Center/Panel") as Control
	await process_frame
	await process_frame
	var layout_ok: bool = menu.get_node("Overlay").scale == Vector2.ONE
	layout_ok = layout_ok and root.get_visible_rect().encloses(panel.get_global_rect())
	var lang := root.get_node("Language")
	var original_locale := TranslationServer.get_locale()
	for code in ["en", "zh_CN"]:
		lang.set_language(code, false)
		for frame in 4:
			await process_frame
		diagnostics_ok = diagnostics_ok and stats.text.contains("Near" if code == "en" else "近距")
		var details := stats.get_tooltip()
		diagnostics_ok = diagnostics_ok and details.contains("L0") and details.contains("L4")
		diagnostics_ok = diagnostics_ok and details.contains("Selected" if code == "en" else "重选")
		diagnostics_ok = diagnostics_ok and performance.text.contains("XYZ")
		diagnostics_ok = diagnostics_ok and performance.text.contains("VRAM" if code == "en" else "显存")
		diagnostics_ok = diagnostics_ok and performance.text.contains("View" if code == "en" else "视角")
		diagnostics_ok = diagnostics_ok and performance.text.contains("Mist" if code == "en" else "薄雾")
		layout_ok = layout_ok and root.get_visible_rect().encloses(panel.get_global_rect())
		layout_ok = layout_ok and root.get_visible_rect().encloses(performance.get_global_rect())
		layout_ok = layout_ok and not panel.get_global_rect().intersects(performance.get_global_rect())
		layout_ok = layout_ok and is_equal_approx(pressure.value, target) and panel.is_visible_in_tree()
	lang.set_language(original_locale, false)
	layout_ok = layout_ok and performance.is_visible_in_tree()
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
	var ok := saved.load(path) == OK and uses_jolt
	if ok:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		ok = is_equal_approx(saved.get_value("water_slime", "pressure_coefficient"), target)
	ok = ok and live and original == state.body and not paused and is_equal_approx(state.body.get_node("Slime").pressure_coefficient, target)
	print("PASS_pressure_applied=", ok)
	var precision := menu.get_node("%Fields/simulation_precision") as SpinBox
	var saved_precision := precision.value
	state.water_amount = state.evolution.capacity
	var rebuild_center: Vector3 = state.body.body_center()
	precision.get_line_edit().text = "6" if saved_precision != 6 else "5"
	menu.get_node("%Apply").pressed.emit()
	var same_center := rebuild_center.is_equal_approx(state.body.body_center())
	var retained: bool = original != state.body and state.water_amount == state.evolution.capacity
	precision.get_line_edit().text = str(int(saved_precision))
	menu.get_node("%Apply").pressed.emit()
	same_center = same_center and rebuild_center.is_equal_approx(state.body.body_center())
	print("PASS_reset_retains_center=", same_center)
	retained = retained and state.form_id == "water" and state.water_amount == state.evolution.capacity
	print("PASS_reset_retains_water=", retained)
	ok = ok and retained and same_center
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	await _click(menu.find_child("stone", true, false))
	await physics_frame
	await physics_frame
	var stone: bool = state.form_id == "stone" and not paused and menu.get_node("Overlay").visible
	print("PASS_gm_stone=", stone, " form=", state.form_id, " paused=", paused)
	ok = ok and stone
	for i in 35:
		await physics_frame
	state.water_amount = state.evolution.capacity
	var bag: Node3D = course.resources
	if ok:
		ok = bag.collect_item(bag.add_item("berry", state.checkpoint))
		if not ok:
			print("PASS_gm_pickup=false")
	await process_frame
	await process_frame
	await _click(menu.find_child("water", true, false))
	await physics_frame
	await physics_frame
	var water: bool = state.form_id == "water" and not paused and is_equal_approx(pressure.value, target) \
			and is_equal_approx(state.body.get_node("Slime").configured_pressure(), target)
	print("PASS_gm_water=", water, " form=", state.form_id, " paused=", paused, " pressure=", pressure.value, " target=", target)
	ok = ok and water
	await _key(KEY_TAB)
	var inventory: bool = not paused and course.get_node("InventoryHUD/InventoryMenu").visible \
			and not menu.get_node("Overlay").visible
	print("PASS_gm_inventory=", inventory, " paused=", paused, " overlay=", menu.get_node("Overlay").visible)
	ok = ok and inventory
	diagnostics_ok = diagnostics_ok and not island.activity.audit
	await _key(KEY_TAB)
	diagnostics_ok = diagnostics_ok and performance.is_visible_in_tree()
	print("PASS_persistent_performance=", diagnostics_ok)
	ok = ok and diagnostics_ok
	if headless:
		performance.hide()
	await _key(KEY_F3)
	await _click(menu.get_node("%ShowJump"))
	var jump_page: bool = not paused and menu.get_node("%JumpPage").is_visible_in_tree()
	print("PASS_gm_jump_page=", jump_page, " paused=", paused)
	ok = ok and jump_page
	layout_ok = layout_ok and root.get_visible_rect().encloses(menu.get_node("%JumpPage").get_global_rect())
	print("PASS_gm_layout=", layout_ok)
	ok = ok and layout_ok
	for i in 50:
		await physics_frame
	var before: Vector3 = state.body.body_center()
	# This assertion measures camera-right travel along world X.
	course.camera.reset_orbit()
	Input.action_press("move_right")
	Input.action_press("jump")
	for i in 30:
		await physics_frame
	Input.action_release("jump")
	# Directional traction is applied during extension, after jump release.
	for i in 12:
		await physics_frame
	Input.action_release("move_right")
	var delta: Vector3 = state.body.body_center() - before
	var moved: bool = delta.x > 0.1 and delta.y > 0.1 and menu.get_node("Overlay").visible
	print("PASS_gm_movement=", moved, " delta=", delta, " overlay=", menu.get_node("Overlay").visible)
	ok = ok and moved
	await _click(menu.get_node("%ShowPhysics"))
	await _click(menu.find_child("MotionPanel", true, false))
	var editor: PanelContainer = menu._motion_page
	var motion_ok := editor.is_visible_in_tree() and root.get_visible_rect().encloses(editor.get_global_rect())
	for size_id in ["small", "standard", "large"]:
		editor._fields[size_id + "_charge"].value = 0.52
	await _click(editor._combat)
	motion_ok = motion_ok and editor._fields.small_pounce_charge.is_visible_in_tree() \
			and not editor._fields.small_charge.is_visible_in_tree() and root.get_visible_rect().encloses(editor.get_global_rect())
	for size_id in ["small", "standard", "large"]:
		editor._fields[size_id + "_pounce_charge"].value = 0.43
		editor._fields[size_id + "_guard_wave"].value = 137
	var cage: Node = state.body.get_node("Slime")
	motion_ok = motion_ok and is_equal_approx(cage.ground_motion.guard_wave, 1.37)
	motion_ok = motion_ok and is_equal_approx(cage.ground_motion.charge, 0.52)
	await _click(editor.find_child("Save", true, false))
	var motion_config := ConfigFile.new()
	motion_ok = motion_ok and motion_config.load(path) == OK \
			and is_equal_approx(motion_config.get_value("volume_motion", "standard_charge"), 0.52)
	await _click(editor.find_child("Defaults", true, false))
	motion_ok = motion_ok and is_equal_approx(state.volume_motion.standard.charge, 0.65)
	motion_ok = motion_ok and is_equal_approx(state.volume_motion.standard.guard_wave, 1.0)
	editor._load_values(true)
	motion_ok = motion_ok and is_equal_approx(cage.ground_motion.pounce_charge, 0.43) \
			and is_equal_approx(cage.ground_motion.guard_wave, 1.37)
	await _click(editor._movement)
	motion_ok = motion_ok and is_equal_approx(cage.ground_motion.charge, 0.52)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("PASS_motion_editor=", motion_ok)
	ok = ok and motion_ok
	await _key(KEY_F3)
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
