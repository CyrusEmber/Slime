extends "res://tests/test_phase_two_inventory.gd"

var _passed := true


func _check(label: String, ok: bool) -> void:
	print("PASS_", label, "=", ok)
	_passed = _passed and ok


func _run() -> void:
	var args := PackedStringArray() if batch_finished.is_valid() else OS.get_cmdline_user_args()
	var previous_size := root.size
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1280, 720)
	if args.size() == 2 and args[1] == "narrow":
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(800, 600)
		await process_frame
		_check("narrow", root.get_visible_rect().size == Vector2(800, 600))
	var entry := current_scene if current_scene else _start_play()
	var route := entry.get_node("Islet/WestTerrace")
	var bag: Node = route.resources
	var hud := route.get_node("InventoryHUD")
	var cues := []
	hud.child_entered_tree.connect(func(node):
		if node is AudioStreamPlayer:
			cues.append(node.get_meta(&"cue")))
	var left: Array = hud._slots
	var right: Array = hud._space_slots
	for i in 30:
		await physics_frame
	for kind in ["clay", "stone", "berry", "berry", "grain"]:
		_check("pickup", bag.collect_item(bag.add_item(kind, bag.player.body.body_center())))
	var original: Array = bag.carried.duplicate()
	var load_before: float = bag.inventory_summary().mass_kg
	_check("quiet_hud", not route.colony.hud.has_node("TopLeft") and not hud._summary.is_visible_in_tree())
	await _key(KEY_TAB)
	await process_frame
	_check("home_summary", hud._summary.is_visible_in_tree() and hud._summary.text == route.colony.bag_summary())
	_check("summary_bounds", root.get_visible_rect().encloses(hud._summary.get_global_rect())
			and not hud._summary.get_global_rect().intersects(hud._grid.get_global_rect()))
	_check("paired", not paused and right.size() == 8 and hud._space_grid.columns == 4
			and hud._grid.get_global_rect().end.x < hud._space_grid.global_position.x)
	var bounds: Rect2 = hud._grid.get_global_rect().merge(hud._space_grid.get_global_rect())
	_check("on_screen", root.get_visible_rect().encloses(bounds))
	await _drag(left[2], right[7])
	_check("deposit", bag.space_bag[7] == original[2] and not bag.carried.has(original[2])
			and left[2].kind == "" and left[3].kind == "berry" and right[7].kind == "berry"
			and is_equal_approx(bag.inventory_summary().mass_kg, load_before - original[2].mass))
	await _drag(right[7], right[0])
	await _drag(left[1], right[0])
	_check("bag_audio", cues == ["pack_open", "pack_space", "pack_move", "pack_space"])
	_check("exchange", bag.space_bag[0] == original[1] and bag.carried.back() == original[2]
			and right[0].kind == "stone" and left[1].kind == "berry")
	await _drag(right[0], hud._grid.get_child(4))
	_check("core", bag.space_bag[0] == original[1] and hud._grid.get_child(4).kind == "")
	await _drag(right[0], left[7])
	_check("withdraw", bag.space_bag[0] == null and left[7].kind == "stone"
			and left[2].kind == "" and is_equal_approx(load_before, bag.inventory_summary().mass_kg))
	await _drag(left[7], right[0])
	await _drag(left[4], right[1])
	await _hover(right[0])
	_check("details", hud._details.visible and hud._title.text == bag.item_label("stone"))
	await _key(KEY_ESCAPE)
	_check("summary_closed", not hud._summary.is_visible_in_tree() and not hud.is_processing())
	_check("escape_sound", cues.count("pack_close") == 1)
	await _key(KEY_TAB)
	_check("reopen", right[0].kind == "stone" and right[1].kind == "grain" and left[3].kind == "berry")
	if not args.is_empty() and args[0].is_valid_filename():
		await _hover(right[7])
		await RenderingServer.frame_post_draw
		var path := "res://screenshots/" + args[0] + ".png"
		_check("capture", not FileAccess.file_exists(path) and root.get_texture().get_image().save_png(path) == OK)
	var capacity: float = bag.settings.capacity_ratio
	bag.settings.capacity_ratio = 0.0
	var before: Dictionary = bag.inventory_summary()
	cues.clear()
	await _drag(right[0], left[1])
	await _drag(right[0], left[7])
	_check("rejected_audio", cues == ["ui_deny", "ui_deny"])
	_check("rejected", before == bag.inventory_summary() and bag.space_bag[0] == original[1]
			and left[1].kind == "berry" and left[7].kind == "")
	bag.settings.capacity_ratio = capacity
	bag.settings.carry_slots = 3
	hud._update_inventory(bag.inventory_summary())
	await _drag(right[0], left[7])
	_check("locked", left[7]._locked and bag.space_bag[0] == original[1])
	bag.settings.carry_slots = 8
	hud._update_inventory(bag.inventory_summary())
	await _hover(right[0])
	await _button(right[0], true)
	await _hover(left[2], true)
	await _key(KEY_ESCAPE)
	await _button(left[2], false)
	_check("cancel", not paused and not root.gui_is_dragging() and bag.space_bag[0] == original[1])
	bag.respawn()
	_check("respawn", bag.carried.is_empty() and bag.space_bag[0] == original[1]
			and not bag.loose.has(original[1]))
	root.size = previous_size
	_case_done(0 if _passed else 1)
