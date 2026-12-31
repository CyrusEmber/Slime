extends "res://tests/test_phase_three.gd"

var family: Node3D
var sites: Node3D
var bag: Node3D


func _give(kind: String) -> void:
	_check("load_" + kind, bag.collect_item(bag.add_item(kind, family.player.body.body_center())))


func _find(id: String) -> Vector3:
	for r in [3.2, 4.5, 5.6, 2.3]:
		for i in 48:
			var at: Vector3 = family._den + Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 48) * r
			at.y = bag.terrain.height_at(at.x, at.z)
			if sites.placed.is_empty():
				var camera := root.get_camera_3d()
				if not camera.is_position_in_frustum(at) or sites.menu._panel.get_global_rect().has_point(camera.unproject_position(at)):
					continue
			if sites.problem(id, at).is_empty():
				return at
	return Vector3.INF


func _mouse_click(point: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = button
		event.pressed = down
		root.push_input(event, true)
	await process_frame


func _place_first(at: Vector3, hint: Label) -> void:
	_check("site_found", at.is_finite())
	if not at.is_finite():
		return
	await _key(KEY_B)
	await _key(KEY_1)
	_check("preview_menu", sites.menu.visible and sites.menu.selected == "campfire")
	var point := root.get_camera_3d().unproject_position(at)
	sites.menu._cursor = point
	_check("valid_preview", sites.menu._update_preview())
	_check("placement_hint", hint.is_visible_in_tree() and hint.mouse_filter == Control.MOUSE_FILTER_IGNORE
			and root.get_visible_rect().encloses(hint.get_global_rect())
			and not hint.get_global_rect().intersects(sites.menu._panel.get_global_rect()))
	await _key(KEY_ENTER)
	_check("enter_does_not_place", sites.placed.is_empty())
	await _mouse_click(point)
	_check("left_click_places", sites.placed.size() == 1)
	await _mouse_click(point, MOUSE_BUTTON_RIGHT)
	_check("cancel_hides_hint", not hint.is_visible_in_tree())


func _run() -> void:
	var previous_size := root.size
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1280, 720)
	if current_scene:
		var course: Node3D = current_scene.get_node("Islet").course
		var cargo: Node3D = course.resources
		_check("unload_hunt", cargo.consume_carried("berry", 1) and cargo.carried.is_empty())
		# The hunter's delivery would take priority over the bowl interaction.
		var field: Node3D = course.colony.foraging
		_check("unload_delivery", cargo.collect_item(field.reserve) and cargo.consume_carried("berry", 1))
		var worker: Node3D = course.colony.home
		course.colony.home = null
		course.colony.residents.erase(worker)
		worker.free()
	var entry := _start_at_den(current_scene)
	await _ticks(45)
	family = entry.get_node("Islet").course.colony
	sites = family.garden.sites
	var cues := []
	sites.child_entered_tree.connect(func(node): cues.append(node.get_meta(&"cue", "")))
	bag = family.resources
	if OS.get_cmdline_user_args() == PackedStringArray(["placement"]):
		for kind in sites.costs("campfire"):
			_give(kind)
		await _place_first(_find("campfire"), sites.menu._placement_hint)
		root.size = previous_size
		_case_done(0 if _passed else 1)
		return
	family.campfire.toggle()
	await _key(KEY_B)
	var phase: float = family.campfire._phase
	await _ticks(12)
	_check("menu", not paused and sites.menu.visible and family.campfire._phase > phase)
	family.campfire.toggle()
	_check("initial_recipes", sites.menu._buttons.filter(func(b): return b.visible).size() == 1
			and sites.menu._buttons[0].visible and not bag.pickup_card.visible)
	await _key(KEY_3)
	_check("hidden_shortcut", sites.menu.selected == "campfire")
	var structures: Dictionary = family.garden._structures
	family.garden._structures = structures.duplicate(true)
	family.garden._structures.gel_nest.costs = {"gel": 3, "substrate": 2}
	_give("gel")
	_check("partial_recipe", not sites.learned("gel_nest") and sites.learned("nap_mat")
			and sites.menu._buttons[7].visible and not sites.menu._buttons[1].visible)
	_check("grouped_unlock", bag.pickup_card._buildings == ["Bounce pad", "Nap mat"])
	_give("mycelium")
	_check("process_material", bag.transform_cargo(bag.carried.duplicate(), "substrate"))
	_check("learn_without_payment", sites.learned("gel_nest") and not sites.learned("mycelium_bed")
			and bag.select_items(family.garden._structures.gel_nest.costs).is_empty())
	_check("consume_product", bag.consume_carried("substrate", 1))
	family.garden._structures = structures
	await _key(KEY_2)
	_check("missing_nest", sites.needs_nest("storage_sac") and not sites.learned("storage_sac"))
	sites.menu._cursor = sites.menu._panel.get_global_rect().get_center()
	_check("panel_blocks_placement", not sites.menu._update_preview())
	var hint: Label = sites.menu._placement_hint
	_check("panel_hides_hint", not hint.visible and not sites.menu._panel.is_ancestor_of(hint))
	_check("empty_bag", sites.menu._requirements.text.contains("0 / 1"))
	_give("gel")
	await _ticks(3)
	_check("live_cost", sites.menu._requirements.text.contains("1 / 1"))
	await _key(KEY_ESCAPE)
	_check("cancel_keeps_gel", bag.carried.size() == 1)
	_check("clear_test_gel", bag.consume_carried("gel", 1))
	_check("cancel", not paused and sites.placed.is_empty())
	var first: Vector3 = family._den + Vector3.LEFT * 2.15
	print("first site ",sites.problem("campfire", first))
	_check("out_of_range", not sites.place("campfire", family._den + Vector3.LEFT * 15))
	_check("silent_preview", not cues.has("build"))
	for id in ["campfire", "campfire", "gel_nest", "storage_sac", "storage_sac", "mycelium_bed", "mycelium_bed", "bowl"]:
		for kind in sites.costs(id):
			_give(kind)
		var at := _find(id)
		print(id, " ",at - family._den)
		if sites.placed.is_empty():
			await _place_first(at, hint)
			if sites.placed.is_empty():
				root.size = previous_size
				_case_done(1)
				return
		elif not sites.place(id, at):
			_check("placement_" + id, false)
			root.size = previous_size
			_case_done(1)
			return
		_check("paid_" + id, bag.carried.is_empty() and not sites.place("campfire", at))
		_check("placement_sound_" + id, cues.count("build") == sites.placed.size())
		if id == "gel_nest":
			_check("nest_unlocks", sites.learned("storage_sac") and sites.learned("mycelium_bed")
					and not sites.learned("nutrient_pool"))
	var records: Array = sites.placed
	await _key(KEY_B)
	for i in sites.menu.IDS.size():
		await _key(KEY_1 + i)
		_check("shortcut_%d" % i, sites.menu.selected == sites.menu.IDS[i])
		_check("usage_%d" % i, not sites.menu._usage.text.is_empty())
		_check("preview_%d" % i, sites.menu._ghost.get_child_count() > 0 and sites.placed.size() == 8
				and sites.menu._buttons[i].visible)
	await _key(KEY_3)
	var lang := root.get_node("Language")
	var original_locale := TranslationServer.get_locale()
	var energy: Control = entry.get_node("Islet").course.get_node("InventoryHUD/EnergyBar")
	for code in ["en", "zh_CN"]:
		lang.set_language(code, false)
		sites.menu._cursor = root.get_visible_rect().end - Vector2(4, 4)
		await process_frame
		await process_frame
		var bounds: Rect2 = sites.menu._panel.get_global_rect()
		_check("hint_edge_" + code, hint.is_visible_in_tree() and root.get_visible_rect().encloses(hint.get_global_rect())
				and not bounds.intersects(hint.get_global_rect()))
		print("Build ", code, " ", bounds, " energy ", energy.get_global_rect(), " viewport ", root.get_visible_rect())
		_check("build_fit_" + code, root.get_visible_rect().encloses(bounds)
				and not bounds.intersects(energy.get_global_rect()) and sites.menu.selected == "storage_sac")
	lang.set_language(original_locale, false)
	await process_frame
	_check("nest_unlocked", not sites.menu._requirements.text.contains(tr(sites.NEST_HINT)))
	_check("spent_gel", sites.menu._requirements.text.contains("0 / 1"))
	await _mouse_click(Vector2.ZERO, MOUSE_BUTTON_RIGHT)
	_check("cancel_by_mouse", not sites.menu.visible and records.size() == 8)
	family.player.spawn("primitive", records[0].at + Vector3.UP * 0.52)
	await _ticks(6)
	var nearby: Node3D = bag.reachable_pickup()
	if nearby:
		await _press(&"cargo_collect")
		_check("pickup_before_fire", records[0].node.lit and nearby in bag.carried)
		_check("clear_pickup", bag.consume_items([nearby]))
	await _press(&"cargo_collect")
	_check("independent_fire", not records[0].node.lit and records[1].node.lit)
	_check("independent_beds", not is_same(records[5].plot, records[6].plot))
	family.player.spawn("primitive", records[7].at + Vector3.UP * 0.52)
	await _ticks(6)
	_give("berry")
	await _press(&"cargo_collect")
	_check("meal", records[7].nutrition > 0 and bag.carried.is_empty())
	var food: int = records[7].nutrition
	# Clear the bowl footprint before upgrading it.
	family.player.spawn("primitive", family.player.checkpoint)
	await _ticks(6)
	_give("gel")
	_check("blocked_refund", not sites.place("storage_sac", records[3].at) and bag.carried.size() == 1)
	_check("upgrade", sites.place("nutrient_pool", records[7].at) and records.size() == 8 and records[7].nutrition == food)
	family.player.spawn("primitive", records[3].at + Vector3.UP * 0.52)
	await _ticks(6)
	_give("berry")
	await _press(&"cargo_collect")
	var storage: CanvasLayer = family.garden.storage_menu
	_check("open_storage", storage.visible and records[3].storage.is_empty() and bag.carried.size() == 1)
	await _mouse_click(storage._store.get_global_rect().get_center())
	_check("separate_storage", records[3].storage.size() == 1 and records[4].storage.is_empty())
	await _mouse_click(storage._take.get_global_rect().get_center())
	_check("take_back", records[3].storage.is_empty() and bag.carried.size() == 1)
	await _mouse_click(Vector2.ZERO, MOUSE_BUTTON_RIGHT)
	_check("close_storage", not storage.visible and not has_group(&"open_game_menu"))
	var item: Node3D = bag.add_item("berry", family.player.body.body_center())
	await _press(&"cargo_collect")
	_check("pickup_only", item in bag.carried and not storage.visible)
	while bag.carried.size() < bag.carry_slot_limit():
		var extra: Node3D = bag.add_item("berry", family.player.body.body_center())
		if not bag.collect_item(extra):
			break
	bag.add_item("berry", family.player.body.body_center())
	await _press(&"cargo_collect")
	_check("full_bag_storage", storage.visible and not bag.reachable_pickup())
	family.player.spawn("primitive", records[3].at + Vector3.UP * 5.0)
	await _ticks(4)
	_check("leave_storage", not storage.visible)
	await _key(KEY_M)
	_check("local_map", sites.mini_map.visible and not paused and not sites.menu.visible)
	await _key(KEY_M)
	_check("close_map", not sites.mini_map.visible)
	await _key(KEY_M)
	await _key(KEY_TAB)
	_check("map_to_bag", not sites.mini_map.visible and has_group(&"open_game_menu"))
	await _key(KEY_B)
	_check("bag_to_build", sites.menu.visible and not sites.mini_map.visible)
	root.size = previous_size
	_case_done(0 if _passed else 1)
