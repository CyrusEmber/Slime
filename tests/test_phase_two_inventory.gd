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
	var grid := menu.get_node("Grid") as GridContainer

	course.player_state.spawn("water", Vector3(0.0, 0.53, 11.5))
	for frame in 36:
		await physics_frame
	await _key(KEY_TAB)
	var opened := not menu.visible and not paused
	var mouse := Input.mouse_mode
	await _key(KEY_B)
	opened = opened and grid.is_visible_in_tree() and paused and not energy.is_visible_in_tree()
	opened = opened and grid.columns == 3 and _matches(grid, [])
	opened = opened and grid.get_global_rect().get_center().distance_to(menu.size / 2.0) <= 1.0
	opened = opened and menu.find_children("*", "Label", true, false).is_empty()
	await _key(KEY_B, true)
	opened = opened and menu.visible and paused
	await _key(KEY_B)
	opened = opened and not menu.visible and not paused and energy.is_visible_in_tree()
	opened = opened and Input.mouse_mode == mouse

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
	await _key(KEY_B)
	var counted := menu.visible and _matches(grid, ["water", "water", "stone"])
	counted = counted and course.resources.inventory_summary().counts == {"water": 2, "stone": 1}
	await _key(KEY_ESCAPE)
	counted = counted and not menu.visible and not paused

	var updated := energy.value == 100 and value.text == "100 / 250"
	updated = course.player_state.resize(0.60) and updated
	updated = updated and energy.value == 60 and value.text == "60 / 250"
	updated = course.resources.eat_resource() and updated
	updated = updated and energy.value == 62 and value.text == "62 / 250"
	updated = updated and _matches(grid, ["water", "water"])
	course.resources.respawn()
	updated = updated and value.text == "100 / 250" and _matches(grid, [])

	course.player_state.spawn("water", Vector3(0.0, 0.53, 11.5))
	await physics_frame
	await physics_frame
	var expanded: bool = course.resources.carry_slot_limit() == 8
	var loadout := ["clay", "water", "stone", "fired_shell", "water", "stone", "water", "clay"]
	for kind in loadout:
		var item: Node = course.resources.add_item(kind, course.player.body_center())
		expanded = course.resources.collect_item(item) and expanded
	var extra: Node = course.resources.add_item("water", course.player.body_center())
	expanded = expanded and not course.resources.collect_item(extra) and course.resources.loose.has(extra)
	await physics_frame
	await physics_frame
	var summary: Dictionary = course.resources.inventory_summary()
	await _key(KEY_B)
	expanded = expanded and summary.used == 8 and summary.slots == 8 and _matches(grid, loadout)
	expanded = expanded and summary.kinds.is_read_only() and summary.kinds == loadout
	await _key(KEY_B)
	expanded = expanded and summary.is_read_only() and summary.counts.is_read_only()
	expanded = expanded and summary.mass_kg > 0 and summary.displaced_m3 > 0
	expanded = expanded and course.player.body_surface_material().get_shader_parameter("carried_count") == 0
	course.resources.settings.carry_slots = 6
	expanded = expanded and course.resources.consume_carried("clay", 2)
	expanded = expanded and not course.resources.collect_item(extra) and _matches(grid, loadout.slice(1, 7))
	print("PASS_CONFIGURED_CAPACITY=", expanded)
	print("PASS_B_TOGGLE=", opened)
	print("PASS_BACKPACK_VISUAL=", collected)
	print("PASS_FORM_AND_COUNTS=", switched and counted)
	if not switched or not counted:
		print("form=", course.player_state.form_id, " switched=", switched, " counted=", counted)
	print("PASS_ENERGY_UPDATES=", updated)
	quit(0 if expanded and opened and collected and switched and counted and updated else 1)


func _matches(grid: GridContainer, items: Array) -> bool:
	if grid.get_child_count() != 9:
		return false
	var at := 0
	for i in 9:
		var cell := grid.get_child(i)
		if cell.is_core != (i == 4):
			return false
		if i == 4:
			if not cell.kind.is_empty():
				return false
			continue
		if cell.kind != (items[at] if at < items.size() else ""):
			return false
		at += 1
	return true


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
