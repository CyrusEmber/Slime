extends SceneTree

const Course := preload("res://scripts/gen/phase_one.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var course := Course.new()
	course.phase_two = true
	root.add_child(course)
	var hud := course.get_node("InventoryHUD")
	var menu := hud.find_child("InventoryMenu", true, false) as Control
	var energy := hud.find_child("EnergyBar", true, false) as ProgressBar
	var value := hud.find_child("EnergyValue", true, false) as Label
	var slots := menu.find_child("Slots", true, false) as Label
	var empty := menu.find_child("Empty", true, false) as Label
	var water := menu.find_child("Water", true, false) as Control
	var stone := menu.find_child("Stone", true, false) as Control

	course.player_state.spawn("water", Vector3(0.0, 0.53, 11.5))
	for frame in 36:
		await physics_frame
	await _key(KEY_TAB)
	var opened := menu.visible and paused and empty.is_visible_in_tree()
	opened = opened and slots.text == "0 / 5 slots"
	await _key(KEY_TAB, true)
	opened = opened and menu.visible and paused
	await _key(KEY_TAB)
	opened = opened and not menu.visible and not paused

	var collected := true
	for kind in ["water", "water", "stone"]:
		var center: Vector3 = course.player.body_center()
		course.resources.add_item(kind, center + Vector3(0.0, 0.0, -0.60))
		collected = course.resources.collect_nearest() and collected
	await physics_frame
	await physics_frame
	var material: ShaderMaterial = course.player.body_surface_material()
	var backpack: Vector4 = material.get_shader_parameter("backpack")
	var cargo_count: int = material.get_shader_parameter("carried_count")
	collected = collected and backpack.w > 0.0 and cargo_count == 0
	Input.action_press("switch_form")
	await physics_frame
	await physics_frame
	Input.action_release("switch_form")
	var switched := course.player_state.form_id == "stone"
	await _key(KEY_TAB)
	var counted := menu.visible and slots.text == "3 / 5 slots" and not empty.visible
	counted = counted and water.is_visible_in_tree() and stone.is_visible_in_tree()
	counted = counted and water.get_node("Count").text == "2"
	counted = counted and stone.get_node("Count").text == "1"
	await _key(KEY_ESCAPE)
	counted = counted and not menu.visible and not paused

	var updated := energy.value == 100 and value.text == "100 / 250"
	updated = course.player_state.resize(0.60) and updated
	updated = updated and energy.value == 60 and value.text == "60 / 250"
	updated = course.resources.eat_resource() and updated
	updated = updated and energy.value == 62 and value.text == "62 / 250"
	course.resources.respawn()
	updated = updated and value.text == "100 / 250" and slots.text == "0 / 5 slots"

	course.resources.settings.carry_slots = 6
	course.player_state.spawn("water", Vector3(0.0, 0.53, 11.5))
	await physics_frame
	await physics_frame
	var expanded := true
	for i in 6:
		course.resources.add_item("water", course.player.body_center() + Vector3.FORWARD * 0.5)
		expanded = course.resources.collect_nearest() and expanded
	await physics_frame
	await physics_frame
	var summary: Dictionary = course.resources.inventory_summary()
	expanded = expanded and summary.used == 6 and slots.text == "6 / 6 slots"
	expanded = expanded and summary.is_read_only() and summary.counts.is_read_only()
	expanded = expanded and summary.mass_kg > 0 and summary.displaced_m3 > 0
	expanded = expanded and course.player.body_surface_material().get_shader_parameter("carried_count") == 0
	print("PASS_CONFIGURED_CAPACITY=", expanded)
	print("PASS_TAB_TOGGLE=", opened)
	print("PASS_BACKPACK_VISUAL=", collected)
	print("PASS_FORM_AND_COUNTS=", switched and counted)
	if not switched or not counted:
		print("form=", course.player_state.form_id, " switched=", switched, " counted=", counted)
	print("PASS_ENERGY_UPDATES=", updated)
	quit(0 if expanded and opened and collected and switched and counted and updated else 1)


func _key(code: Key, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	event.echo = echo
	Input.parse_input_event(event)
	for frame in 3:
		await process_frame
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	release.echo = false
	Input.parse_input_event(release)
	await process_frame
