extends "res://tests/test_phase_three.gd"

var route: Node3D
var state: Node3D
var bag: Node3D
var garden: Node3D


func _run() -> void:
	var entry := current_scene
	if entry:
		var cargo: Node3D = entry.get_node("Islet").course.resources
		for kind in ["pine_resin", "glazed_ring", "native_copper", "river_pearl", "lock_token"]:
			_check("unload_" + kind, cargo.consume_carried(kind, 1))
		_check("empty_on_return", cargo.carried.is_empty())
	entry = _start_at_den(entry)
	await _ticks(6)
	route = entry.get_node("Islet").course
	bag = route.resources
	var cues := []
	bag.child_entered_tree.connect(func(node):
		if node.has_meta(&"cue"):
			cues.append(node.get_meta(&"cue")))
	state = route.player_state
	state.water_learned = true
	garden = route.colony.garden
	route.camera.set_process_input(false)
	route.camera.reset_orbit()
	await _ticks(34)
	var debug := route.get_node("SlimePhysics").find_child("Debug", true, false) as Button
	debug.button_pressed = true
	debug.pressed.emit()
	var marker := route.find_children("*", "Label3D", true, false).filter(
			func(label): return label.is_visible_in_tree()).front() as Label3D
	var shown := marker.visible
	await _key(KEY_TAB)
	_check("inventory_only", not paused and not route.colony.hud.visible and not marker.visible)
	await _shot("inventory_empty")
	await _key(KEY_TAB)
	_check("restore_hud", not paused and route.colony.hud.visible and marker.visible == shown)
	debug.button_pressed = false
	debug.pressed.emit()
	_check("no_free_build", not garden.build("gel_nest") and garden.installed.is_empty())
	await _pick("chia", "chia_seed")
	await _shot("crops")
	await _ticks(50)
	await _gm_action("HUD")
	var progress: float = bag.processing.progress
	_check("started_soak", progress > 0.0 and progress < 1.0)
	await _key(KEY_TAB)
	await _ticks(15)
	_check("live_soak", not paused and bag.processing.progress > progress)
	await _key(KEY_TAB)
	_check("keep_hidden", not route.colony.hud.visible and not route.anchor_crawl)
	await _gm_action("HUD")
	await _gm_action("stone")
	progress = bag.processing.progress
	await _ticks(190)
	_check("suspended", state.form_id != "water" and _count("gel") == 0
			and bag.processing.progress == progress)
	await _return_home()
	Input.action_press("move_left")
	await _ticks(95)
	Input.action_release("move_left")
	await _ticks(15)
	_check("travel_soak", _count("gel") == 1 and _count("chia_seed") == 0)
	await _return_home()
	await _press(&"nest_use")
	_check("lined", garden.installed.size() == 1 and bag.carried.is_empty())
	await _gel()
	await _press(&"pool_build")
	_check("missing_shell", _count("gel") == 1 and not garden.installed.has("nutrient_pool"))
	await _pick("fungi", "mycelium")
	_check("wild_remaining", _plot("fungi").items.size() == 1)
	await _stir("substrate")
	await _return_home()
	await _press(&"bed_plant")
	_check("bed_first", garden.installed.has("mycelium_bed") and bag.carried.is_empty())
	await _gel()
	await _press(&"nest_use")
	_check("sac", garden.installed.has("storage_sac") and bag.carried.is_empty())
	await _pick("wheat", "grain")
	_take("stone")
	await _hill("grain", "flour")
	await _return_home()
	await _press(&"nest_use")
	_check("stored", garden.storage.size() == 1 and _count("flour") == 0)
	if not bag.carried.is_empty():
		bag.consume_carried("stone", 1)
	for kind in ["berry", "berry", "berry", "stone"]:
		_take(kind)
	await _hill("berry", "pulp")
	await _return_home()
	await _press(&"nest_take")
	_check("retrieved", garden.storage.is_empty() and _count("flour") == 1)
	await _stir("mash")
	_check("mixed", _count("pulp") == 0 and _count("flour") == 0)
	for id in ["substrate", "grind", "pulp", "blend", "pack_store", "pack_take", "plant_bed"]:
		_check("sound_" + id, cues.count(id) == 1)
	for id in ["soak", "pick_fruit", "pick_fungus", "pick_grain", "pick_stone"]:
		_check("sound_" + id, cues.has(id))
	await _return_home()
	_check("shell", bag.collect_item(bag.add_item("fired_shell", state.checkpoint)))
	await _press(&"bowl_interact")
	await _gel()
	await _press(&"pool_build")
	await _press(&"bowl_interact")
	_check("pool", garden.nutrition == 40 and _count("mash") == 0 and _count("stone") == 1)
	route.camera._orbit_pitch = 0.55
	await _ticks(20)
	await _shot("garden")
	_check("grow_parent", state.resize(route.colony.settings.initial_limit))
	await _ticks(14)
	for i in 3:
		await _press(&"core_interact")
	await _ticks(155)
	_check("auto_feed", is_instance_valid(route.colony.home) and is_equal_approx(route.colony.home.volume, 0.75)
			and garden.nutrition == 0 and not route.colony.bowl_full)
	if not garden.bed:
		_case_done(1)
		return
	_check("growing", garden.bed.wait > 0 and garden.bed.visual.get_node("Heads").visible)
	for i in 2:
		if garden.bed.items.is_empty():
			garden.bed.wait = 0.02
			await _ticks(8)
		_check("cultivated", garden.bed.items.size() == 1 and garden.bed.items.front().kind == "mushroom")
		if i == 0:
			await _shot("ripe")
		await _pick("mycelium_bed", "mushroom")
		_check("independent", _plot("fungi").items.size() == 1 and garden.bed.wait > 34.0)
		await _return_home()
		await _press(&"bowl_interact")
		await _ticks(80)
		_check("feed_crop", is_equal_approx(route.colony.home.volume, 0.85 + 0.1 * i))
	_check("harvest_sounds", cues.count("ripe") == 2 and cues.count("harvest") == 2)
	_case_done(0 if _passed else 1)


func _plot(id: String) -> RefCounted:
	for plot in garden.crops.plots:
		if plot.id == id:
			return plot
	return null


func _pick(id: String, kind: String) -> void:
	var where: Vector3 = _plot(id).at
	for item in _plot(id).items:
		if item.kind == kind:
			where = item.position
	state.spawn("water", where + Vector3(0.12, 0.34, 0.12))
	await _ticks(32)
	await _press(&"cargo_collect")
	_check("pickup_" + kind, _count(kind) == 1)


func _gel() -> void:
	if _plot("chia").items.is_empty():
		_plot("chia").wait = 0.02
		await _ticks(5)
	await _pick("chia", "chia_seed")
	await _ticks(190)
	_check("soaked", _count("gel") == 1)
	await _return_home()


func _take(kind: String) -> void:
	for item in bag.loose:
		if item.kind == kind and item != route.colony.foraging.fruit:
			_check("load_" + kind, bag.collect_item(item))
			return
	_check("missing_" + kind, false)


func _hill(kind: String, product: String) -> void:
	route.camera._orbit_yaw = PI
	state.spawn("water", route.origin + Vector3(-9.8, 1.58, -1.55))
	await _ticks(40)
	var start: Vector3 = state.body.body_center()
	if kind == "berry":
		_check("intact", _count("berry") == 3 and bag.processing.progress == 0.0)
		await _shot("whole")
		await _key(KEY_TAB)
		var grid := route.get_node("InventoryHUD/InventoryMenu/Grid")
		_check("harvest_icons", grid.get_child(0).kind == "berry" and grid.get_child(0)._tile > 0
				and grid.get_child(3).kind == "stone" and grid.get_child(4).is_core)
		await _shot("inventory_loaded")
		await _key(KEY_TAB)
	var load_before: float = bag.inventory_summary().mass_kg
	var stone: Node = bag.carried.back()
	Input.action_press("move_forward")
	await _ticks(65)
	print(kind, "_fraction=", bag.processing.progress)
	_check("partial_" + kind, bag.processing.progress > 0.0 and bag.processing.progress < 1.0)
	if kind == "berry":
		_check("partial_view", bag.carried[0].crush == bag.processing.progress)
		await _shot("grinding")
	# Carve across the slope so the stone keeps sliding against the ingredients.
	for side in [&"move_left", &"move_right"]:
		Input.action_press(side)
		await _ticks(30)
		Input.action_release(side)
	await _ticks(65)
	Input.action_release("move_forward")
	await _ticks(35)
	var stop: Vector3 = state.body.body_center()
	print(kind, "_downhill_m=", start.distance_to(stop), " drop_m=", start.y - stop.y,
			" fraction=", bag.processing.progress)
	_check("ground_" + kind, bag.carried.has(stone) and _count(product) == 1 and _count(kind) == 0
			and stop.y < start.y - 0.45 and is_equal_approx(load_before, bag.inventory_summary().mass_kg))
	var mat: ShaderMaterial = state.body.body_surface_material()
	_check("visible_" + product, mat.get_shader_parameter("carried_count") == 2)
	if kind == "berry":
		_check("settled_view", bag.carried.back().kind == "pulp" and bag.carried.back().crush == 1.0)
		var grid := route.get_node("InventoryHUD/InventoryMenu/Grid")
		_check("ground_icons", grid.get_child(0).kind == "stone" and grid.get_child(1).kind == "pulp"
				and grid.get_child(2).kind.is_empty() and grid.get_child(3).kind.is_empty())
		await _shot("pulp")
	route.camera.reset_orbit()


func _stir(product: String) -> void:
	await _ticks(60)
	_check("still_" + product, _count(product) == 0)
	# Turn while moving. Reversing on one axis can stop the body and reset its heading.
	for action in [&"move_left", &"move_forward", &"move_right", &"move_back", &"move_left"]:
		Input.action_press(action)
		await _ticks(28)
		Input.action_release(action)
		if _count(product) == 1:
			break
	await _ticks(25)
	_check("mixed_" + product, _count(product) == 1)


func _count(kind: String) -> int:
	return bag.inventory_summary().counts.get(kind, 0)


func _return_home() -> void:
	state.spawn("water", state.checkpoint)
	await _ticks(35)
