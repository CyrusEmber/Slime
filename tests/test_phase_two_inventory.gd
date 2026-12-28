extends "res://tests/batch_case.gd"

const Course := preload("res://scripts/gen/phase_one.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var course := Course.new()
	course.phase_two = true
	root.add_child(course)
	var language := root.get_node("Language")
	var initial_locale := TranslationServer.get_locale()
	language.set_language("zh_CN", false)
	await process_frame
	var instructions := course._status.text
	language.set_language("en", false)
	await process_frame
	var translated := "WASD Move" in course._status.text and "WASD Move" not in instructions
	language.set_language("zh_CN", false)
	await process_frame
	translated = translated and course._status.text == instructions
	language.set_language(initial_locale, false)
	if not translated:
		push_error("Course instructions must change language without switching form.")
		quit(1)
		return
	var hud := course.get_node("InventoryHUD")
	var hint: Control = course.resources.pickup_hint
	hint.present("Stone", "E", Vector3.ZERO)
	hint._process(0.075)
	var fades := is_equal_approx(hint.modulate.a, 0.5)
	hint.present("Water", "E", Vector3.ONE)
	hint._process(0.075)
	fades = fades and is_equal_approx(hint.modulate.a, 1.0) and hint.item_name == "Water"
	hint.confirm()
	hint.active = false
	hint._process(0.05)
	fades = fades and hint._press > 0.0 and is_equal_approx(hint.modulate.a, 0.5)
	hint._process(0.05)
	if not fades or hint.visible:
		push_error("Pickup cue must fade, stay stable on retarget and react to collection.")
		quit(1)
		return
	var menu := hud.find_child("InventoryMenu", true, false) as Control
	var energy := hud.find_child("EnergyBar", true, false) as ProgressBar
	if energy.get_parent() != hud or energy.show_percentage or hud.find_child("EnergyValue", true, false):
		push_error("The volume bar must stand alone without a panel or numeric readout.")
		quit(1)
		return
	var grid := menu.get_node("Grid") as GridContainer

	course.player_state.spawn("water", Vector3(0.0, 0.53, 11.5))
	for frame in 36:
		await physics_frame
	await _key(KEY_F3)
	var opened := not menu.visible and not paused
	var mouse := Input.mouse_mode
	await _key(KEY_TAB)
	opened = opened and grid.is_visible_in_tree() and not paused and not energy.is_visible_in_tree()
	opened = opened and grid.columns == 3 and _matches(grid, [])
	opened = opened and grid.get_global_rect().get_center().distance_to(menu.size / 2.0) <= 1.0
	opened = opened and menu.find_children("*", "Label", true, false).is_empty()
	await _key(KEY_TAB, true)
	opened = opened and menu.visible and not paused
	await _key(KEY_TAB)
	opened = opened and not menu.visible and not paused and energy.is_visible_in_tree()
	opened = opened and Input.mouse_mode == mouse

	var collected := true
	for kind in ["water", "water", "stone"]:
		var center: Vector3 = course.player.body_center()
		var item: Node3D = course.resources.add_item(kind, center + Vector3(0.0, 0.0, -0.60))
		var mesh := item.get_child(1) as MeshInstance3D
		var original := mesh.mesh
		await physics_frame
		await physics_frame
		collected = collected and not mesh.material_overlay and mesh.material_override is ShaderMaterial \
				and mesh.mesh == original
		collected = collected and course.resources._pickup_light._lit[mesh].focus > 0.0
		collected = course.resources.collect_nearest() and collected
		collected = collected and not mesh.material_overlay and not mesh.material_override and not item.visible
	var card: Control = course.resources.pickup_card
	if not card.visible or card._title.text != course.resources.item_label("water") \
			or card._description.text != course.resources.settings.types.water.description:
		push_error("First pickup must show the item and its use.")
		quit(1)
		return
	card._process(card.DURATION)
	if not card.visible or card._title.text != course.resources.item_label("stone"):
		push_error("Only distinct discoveries should queue behind the first card.")
		quit(1)
		return
	card._process(card.DURATION)
	if card.visible or card.is_processing():
		push_error("The final discovery card must dismiss itself.")
		quit(1)
		return
	await physics_frame
	await physics_frame
	var material: ShaderMaterial = course.player.body_surface_material()
	var backpack: Vector4 = material.get_shader_parameter("backpack")
	var cargo_count: int = material.get_shader_parameter("carried_count")
	collected = collected and backpack.w > 0.0 and cargo_count == 0
	await _key(KEY_TAB)
	await _tab(hud, 1)
	await process_frame
	var guide := hud.get_node("WorldGuide")
	collected = collected and guide.visible and not menu.visible and guide._known.size() == 2
	collected = collected and guide._tiles.size() == 4 and guide._meter.value == 2
	collected = collected and guide._meter.max_value == 4 and guide._selected == "stone"
	await _tab(hud, 0)
	collected = collected and menu.visible and not guide.visible and not energy.visible
	await _tab(hud, 1)
	guide._filters.get_child(2).pressed.emit()
	collected = collected and guide._tiles.size() == 2 and not guide._tiles.has("stone")
	guide._tiles.clay.pressed.emit()
	collected = collected and guide._title.text == "Undiscovered"
	collected = collected and guide._description.text == tr("Pick up an item to add it here.")
	guide._groups.get_child(1).pressed.emit()
	collected = collected and guide._empty.visible and guide._tiles.is_empty()
	guide._filters.get_child(1).pressed.emit()
	collected = collected and guide._tiles.keys() == ["water"]
	guide._groups.get_child(3).pressed.emit()
	await _tab(hud, 0)
	await _tab(hud, 1)
	for locale in ["zh_CN", "en", "zh_CN"]:
		language.set_language(locale, false)
		await process_frame
		collected = collected and guide._selected == "stone" and guide.visible
		collected = collected and guide._category == 4 and guide._status == 1
		collected = collected and guide._tiles.keys() == ["stone"]
		collected = collected and tr(course.resources.item_label("stone")) == tr(guide._title.text)
		collected = collected and tr(course.resources.settings.types.stone.description) == guide._description.text
	language.set_language(initial_locale, false)
	await _key(KEY_ESCAPE)
	collected = collected and not guide.visible and energy.is_visible_in_tree()
	Input.action_press("switch_form")
	await physics_frame
	await physics_frame
	Input.action_release("switch_form")
	var switched := course.player_state.form_id == "stone"
	await _key(KEY_TAB)
	var counted := menu.visible and _matches(grid, ["water", "water", "stone"])
	counted = counted and course.resources.inventory_summary().counts == {"water": 2, "stone": 1}
	await _key(KEY_ESCAPE)
	counted = counted and not menu.visible and not paused

	var updated := energy.value == 100 and energy.max_value == 250
	updated = course.player_state.resize(0.60) and updated
	updated = updated and energy.value == 60 and energy.max_value == 250
	updated = course.resources.eat_resource() and updated
	updated = updated and energy.value == 62 and energy.max_value == 250
	updated = updated and _matches(grid, ["water", "water"])
	course.resources.respawn()
	updated = updated and energy.value == 100 and energy.max_value == 250 and _matches(grid, [])
	await _key(KEY_TAB)
	await _tab(hud, 1)
	await process_frame
	updated = updated and guide.visible and guide._known.size() == 2 and guide._tiles.size() == 4
	await _key(KEY_TAB)
	updated = updated and not guide.visible

	course.player_state.spawn("water", Vector3(0.0, 0.53, 11.5))
	await physics_frame
	await physics_frame
	var organized := await _check_drag(course.resources, hud, grid)
	print("PASS_INVENTORY_DRAG=", organized)
	var expanded: bool = course.resources.carry_slot_limit() == 8
	var loadout := ["clay", "water", "stone", "fired_shell", "water", "stone", "water", "clay"]
	for kind in loadout:
		var item: Node = course.resources.add_item(kind, course.player.body_center())
		expanded = course.resources.collect_item(item) and expanded
	var extra: Node = course.resources.add_item("water", course.player.body_center())
	expanded = expanded and not course.resources.collect_item(extra) and course.resources.loose.has(extra)
	await physics_frame
	await physics_frame
	expanded = expanded and not course.resources.pickup_hint.active
	var summary: Dictionary = course.resources.inventory_summary()
	await _key(KEY_TAB)
	expanded = expanded and summary.used == 8 and summary.slots == 8 and _matches(grid, loadout)
	expanded = expanded and summary.kinds.is_read_only() and summary.kinds == loadout
	await _key(KEY_TAB)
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
	quit(0 if expanded and opened and collected and switched and counted and updated and organized else 1)


func _check_drag(bag: Node, hud: Node, grid: GridContainer) -> bool:
	for kind in ["clay", "stone", "clay"]:
		bag.collect_item(bag.add_item(kind, bag.player.body.body_center()))
	var original: Dictionary = bag.inventory_summary()
	await _key(KEY_TAB)
	var first := grid.get_child(0) as Control
	var stone := grid.get_child(1) as Control
	var core := grid.get_child(4) as Control
	var last := grid.get_child(8) as Control
	await _hover(first)
	var ok: bool = hud._details.visible and hud._title.text == "Lake clay" and hud._stats.text.contains("200 g")
	ok = ok and hud._description.text == tr(bag.settings.types.clay.description) and original.ids.is_read_only()
	await _drag(first, last)
	ok = ok and first.kind == "" and last.kind == "clay"
	await _drag(stone, last)
	ok = ok and stone.kind == "clay" and last.kind == "stone"
	await _drag(last, core)
	ok = ok and not hud._details.visible and last.kind == "stone" and core.kind == ""
	await _key(KEY_TAB)
	await _key(KEY_TAB)
	ok = ok and last.kind == "stone" and original == bag.inventory_summary()
	await _hover(last)
	await _button(last, true)
	await _hover(first, true)
	ok = ok and root.gui_is_dragging()
	await _key(KEY_ESCAPE)
	await _button(first, false)
	ok = ok and not root.gui_is_dragging() and not paused and not hud._details.visible
	bag.consume_carried("clay", 1)
	ok = ok and stone.kind == "" and grid.get_child(2).kind == "clay" and last.kind == "stone"
	bag.collect_item(bag.add_item("water", bag.player.body.body_center()))
	ok = ok and first.kind == "water" and last.kind == "stone"
	bag.consume_items(bag.carried.duplicate())
	return ok and _matches(grid, [])


func _tab(hud: Node, index: int) -> void:
	var button: Button = hud._tabs.get_child(index)
	await _hover(button)
	await _button(button, true)
	await _button(button, false)


func _drag(source: Control, target: Control) -> void:
	await _hover(source)
	await _button(source, true)
	await _hover(target, true)
	await _button(target, false)


func _hover(cell: Control, held := false) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = cell.get_global_rect().get_center()
	motion.relative = motion.position - root.get_mouse_position()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(motion, true)
	await process_frame
	await process_frame


func _button(cell: Control, pressed: bool) -> void:
	var click := InputEventMouseButton.new()
	click.position = cell.get_global_rect().get_center()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = pressed
	root.push_input(click, true)
	await process_frame
	await process_frame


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
