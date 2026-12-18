extends "res://tests/test_phase_three.gd"

## Ordinary inputs only. Use --fixed-fps 60 to replay long growth cycles.
var route: Node3D
var bag: Node3D
var state: Node3D
var garden: Node3D


func _run() -> void:
	await _learn_water()
	if not _passed:
		quit(1)
		return
	await _go(0, 4.1)
	_check("kiln", await _kiln_trip(route, route.origin))
	await _go(-0.6, 3.8)
	await _press(&"bowl_interact")
	_check("bowl", route.colony.bowl_ready)
	await _go(1.92, 1.45)
	await _go(1.92, -4.85)
	await _go(0.96, -4.85)
	for i in 2:
		await _press(&"cargo_collect")
	_check("picked_food", _count("berry") == 2)
	await _go(1.92, -4.85)
	await _go(1.92, 1.45)
	for i in 2:
		await _press(&"cargo_eat")
		await _ticks(25)
	_check("ate", is_equal_approx(state.volume_ratio, 1.2))
	await _go(-0.6, 3.8)
	for i in 3:
		await _press(&"core_interact")
	await _ticks(30)
	_check("split", is_instance_valid(route.colony.home))
	await _mill_berries()
	await _go(-0.6, 3.8)
	await _press(&"bowl_interact")
	await _ticks(120)
	_check("pulp_fed", is_instance_valid(route.colony.home)
			and is_equal_approx(route.colony.home.volume, 0.65))
	if not _passed:
		quit(1)
		return
	await _storage_trip()
	await _garden_trip()
	await _second_hill()
	print("home=", route.colony.home.volume, " remaining=", garden.nutrition)
	quit(0 if _passed else 1)


func _learn_water() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1280, 720)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	await _ticks(35)
	route = entry.get_node("Islet").course
	state = route.player_state
	bag = route.resources
	garden = route.colony.garden
	route.camera.set_process_input(false)
	route.camera.reset_orbit()
	await _go(-4.3, 4.45)
	await _press(&"cargo_collect")
	_check("food", _count("berry") == 1)
	await _go(3.2, 4.1)
	await _go(6.4, 1.35)
	var gels: Array = bag.loose.filter(func(item): return item.kind == "gel")
	_check("fallen_gel", gels.size() == 1)
	if gels.is_empty():
		return
	var where: Vector3 = gels.front().position - route.origin
	print("gel=", where)
	await _go(where.x - 0.36, where.z)
	await _shot("bank")
	await _press(&"cargo_collect")
	_check("carried", _count("gel") == 1 and state.gel_time_left == 0.0)
	if "--build-first" in OS.get_cmdline_user_args():
		await _go(4.0, 1.35)
		await _go(0, 4.1)
		await _press(&"nest_use")
		_check("first_gel_spent", garden.installed.has("gel_nest") and _count("gel") == 0)
		await _go(2.25, 0.1)
		await _press(&"cargo_collect")
		_check("dry_seed", _count("chia_seed") == 1)
		await _go(5.0, 1.35)
		await _go(9.6, 1.35)
		await _ticks(35)
		await _press(&"cargo_release")
		await _ticks(ceili(bag.hydrate.required_work * Engine.physics_ticks_per_second) + 150)
		var retry: Array = bag.loose.filter(func(item): return item.kind == "gel")
		_check("dropped_seed_soaked", retry.size() == 1 and _count("chia_seed") == 0)
		if retry.is_empty():
			return
		where = retry.front().position - route.origin
		await _go(where.x, where.z)
		await _press(&"cargo_collect")
		_check("retry_gel", _count("gel") == 1 and state.form_id == "primitive")
	await _press(&"cargo_eat")
	_check("digested", state.gel_time_left > 0 and _count("berry") == 1)
	await _go(8.9, 1.35)
	await _ticks(180)
	_check("filled", state.water_amount == state.evolution.capacity)
	var start := Engine.get_physics_frames()
	await _go(4.0, 1.35)
	await _go(0, 1.25)
	print("walk_s=", float(Engine.get_physics_frames() - start) / Engine.physics_ticks_per_second,
			" remaining=", state.water_amount, " gel_s=", state.gel_time_left)
	await _shot("return")
	await _key(KEY_B)
	var hud := route.get_node("InventoryHUD")
	await _click_control(hud._grid.get_child(4))
	await _shot("preview_water")
	await _click_control(hud._confirm)
	await _ticks(30)
	_check("assimilated", state.water_learned and state.form_id == "water" and bag.carried.is_empty())


func _click_control(control: Control, drop: Control = null) -> void:
	await process_frame
	var mouse := InputEventMouseMotion.new()
	mouse.position = control.get_global_transform_with_canvas() * (control.size * 0.5)
	root.push_input(mouse, true)
	await process_frame
	for down in [true, false]:
		if not down and drop:
			var drag := InputEventMouseMotion.new()
			drag.position = drop.get_global_transform_with_canvas() * (drop.size * 0.5)
			drag.relative = drag.position - mouse.position
			drag.button_mask = MOUSE_BUTTON_MASK_LEFT
			root.push_input(drag, true)
			mouse = drag
			await process_frame
		var click := InputEventMouseButton.new()
		click.position = mouse.position
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		root.push_input(click, true)
		await process_frame


func _gel_trip() -> void:
	await _go(2.25, 0.1)
	await _wait_for("chia")
	await _press(&"cargo_collect")
	_check("seed", _count("chia_seed") == 1)
	await _go(-0.6, 3.8)
	await _ticks(90)
	_check("gel", _count("gel") == 1)


func _wait_for(id: String) -> void:
	for plot in garden.crops.plots:
		if plot.id == id:
			for tick in 2400:
				if not plot.items.is_empty():
					return
				await physics_frame
	_check("maturity_" + id, false)


func _storage_trip() -> void:
	await _gel_trip()
	await _press(&"nest_use")
	await _gel_trip()
	await _press(&"nest_use")
	_check("lined_and_built", garden.installed.has("storage_sac"))
	var held: Array = bag.carried.duplicate()
	await _press(&"nest_use")
	await _go(1.92, 1.45)
	await _go(1.92, -4.85)
	await _go(0.96, -4.85)
	await _press(&"cargo_collect")
	held.append_array(bag.carried)
	await _go(1.92, -4.85)
	await _go(1.92, 1.45)
	await _go(-0.6, 3.8)
	await _press(&"nest_use")
	_check("deposited", garden.storage == held and held.size() == 2)
	await _go(-3.6, 3.8)
	await _go(-0.6, 3.8)
	for i in 2:
		await _press(&"nest_take")
	held.reverse()
	_check("same_cargo", bag.carried == held and _count("berry") == 1 and _count("stone") == 1)
	await _press(&"cargo_eat")
	await _ticks(24)


func _garden_trip() -> void:
	await _gel_trip()
	await _go(2.25, 0.1)
	await _go(2.57, -2.7)
	await _press(&"cargo_collect")
	_check("wild", _count("mycelium") == 1)
	await _go(2.25, 0.6)
	await _go(-0.6, 3.8)
	_check("substrate", _count("substrate") == 1)
	await _press(&"bed_plant")
	_check("planted", garden.installed.has("mycelium_bed"))
	await _gel_trip()
	await _press(&"pool_build")
	_check("pool", garden.installed.has("nutrient_pool"))
	for i in 2:
		await _wait_for("mycelium_bed")
		await _go(-2.7, 5.34)
		await _press(&"cargo_collect")
		_check("harvest", _count("mushroom") == 1)
		await _go(-0.6, 3.8)
		await _press(&"bowl_interact")
		await _ticks(90)
	_check("two_meals", is_equal_approx(route.colony.home.volume, 0.85))


func _second_hill() -> void:
	await _stow_tool()
	await _go(-4.7, 5.55)
	await _go(-7.55, 5.55)
	await _go(-7.37, 1.9)
	await _press(&"cargo_collect")
	_check("grain", _count("grain") == 1)
	await _go(-7.55, 5.55)
	await _hill()
	_check("flour", _count("flour") == 1)
	await _go(-0.6, 3.8)
	for i in 2:
		await _press(&"nest_use")
	await _mill_berries()
	await _go(-0.6, 3.8)
	for i in 2:
		await _press(&"nest_take")
	await _go(-3.5, 4.2)
	await _go(-0.6, 3.8)
	_check("mash", _count("mash") == 1)
	await _press(&"bowl_interact")
	await _ticks(90)
	_check("last_meal", route.colony._home_grown() and garden.nutrition == 5)


func _mill_berries() -> void:
	await _go(-1.7, 1.6)
	await _go(-1.7, -4.1)
	await _go(-3.38, -3.55)
	for i in 3:
		await _press(&"cargo_collect")
	_check("berries", _count("berry") == 3)
	await _go(-3.4, -4.45)
	await _press(&"cargo_collect")
	_check("tool", _count("stone") == 1)
	await _stow_tool()
	await _go(-1.7, -4.35)
	await _go(-1.7, 5.6)
	await _hill()
	_check("pulp", _count("pulp") == 1 and _count("stone") == 1)


func _stow_tool() -> void:
	var hud := route.get_node("InventoryHUD")
	await _key(KEY_B)
	for slot in hud._slots:
		if slot.kind == "stone":
			await _click_control(slot, hud._space_slots[0])
			break
	await _key(KEY_B)
	_check("stowed_tool", _count("stone") == 0 and hud._space_slots[0].kind == "stone")


func _hill() -> void:
	await _go(-9.8, 5.6)
	await _go(-9.8, -1.42)
	_check("climbed", _at().y > 1.0)
	_check("intact_at_top", _count("berry") == 3 or _count("grain") == 1)
	var hud := route.get_node("InventoryHUD")
	await _key(KEY_B)
	for slot in hud._slots:
		if slot.kind.is_empty():
			await _click_control(hud._space_slots[0], slot)
			break
	await _key(KEY_B)
	_check("water", state.form_id == "water" and _count("stone") == 1)
	await _go(-9.8, 5.55)
	_check("milled_at_bottom", _count("flour") == 1 or _count("pulp") == 1)
	await _go(-4.7, 5.55)


func _count(kind: String) -> int:
	return bag.inventory_summary().counts.get(kind, 0)


func _at() -> Vector3:
	return state.body.body_center() - route.origin


func _go(x: float, z: float) -> void:
	var target := Vector2(x, z)
	var rigid: bool = state.form_id not in ["water", "primitive"]
	for tick in 750:
		var pos := _at()
		var offset := target - Vector2(pos.x, pos.z)
		var velocity: Vector3 = state.body.body_velocity()
		var speed := Vector2(velocity.x, velocity.z)
		if offset.length() < (0.29 if rigid else 0.17):
			break
		var axis := offset.normalized()
		if rigid:
			var desired := axis * minf(2.4, sqrt(2.0 * offset.length()))
			axis = (desired - speed * 0.5).normalized() * (0.22 + desired.length() * 0.16)
		_drive(axis)
		await physics_frame
	_drive(Vector2.ZERO)
	await _ticks(36 if rigid else 12)
	var end := _at()
	print("target=", target, " actual=", end, " ", state.form_id, " ", bag.inventory_summary().counts)
	if target.distance_to(Vector2(end.x, end.z)) > 0.62:
		printerr("Missed waypoint ", target)
		quit(1)
		await process_frame


func _drive(axis: Vector2) -> void:
	for key in [&"move_left", &"move_right", &"move_forward", &"move_back"]:
		Input.action_release(key)
	if absf(axis.x) > 0.001:
		Input.action_press("move_left" if axis.x < 0 else "move_right", absf(axis.x))
	if absf(axis.y) > 0.001:
		Input.action_press("move_forward" if axis.y < 0 else "move_back", absf(axis.y))
