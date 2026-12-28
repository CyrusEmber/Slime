extends "res://tests/test_phase_three.gd"


func _run() -> void:
	var entry := _start_at_den()
	await _ticks(45)
	var route: Node3D = entry.get_node("Islet").course
	# Movement is camera-relative. Face the den slot, not the opening gate.
	route.camera.reset_orbit()
	var state: Node3D = route.player_state
	var bag: Node3D = route.resources
	var hud := route.get_node("InventoryHUD")
	var core: Control = hud._grid.get_child(4)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	_check("fresh", state.form_id == "primitive" and not state.water_learned and not state.request_form("water"))
	await _key(KEY_F3)
	_check("locked", route.get_node("SlimePhysics").find_child("water", true, false).disabled)
	await _key(KEY_F3)
	var settings: Dictionary = state.evolution
	var amounts := []
	for mode in ["dry", "carry", "digest"]:
		state.spawn("primitive", state.checkpoint)
		await _ticks(30)
		if mode == "carry":
			bag.collect_item(bag.add_item("gel", state.checkpoint))
		if mode == "digest":
			_check("digestion", bag.eat_resource())
		if mode != "carry":
			bag.collect_item(bag.add_item("chia_seed", state.checkpoint))
		state.water_amount = settings.capacity
		Input.action_press("move_forward")
		await _ticks(90)
		Input.action_release("move_forward")
		amounts.append(state.water_amount)
		await _shot(mode)
		bag.consume_carried("chia_seed", 1)
		Input.action_press("crawl")
		Input.action_press("move_forward")
		await _ticks(420)
		await _shot("gap_" + mode)
		await _ticks(480)
		Input.action_release("move_forward")
		Input.action_release("crawl")
		var z: float = state.body.body_center().z - route.origin.z
		print("gap_", mode, "=", z)
		_check("approach_" + mode, z < 2.0)
		_check("blocked_" + mode, z > -route.config.slot.length)
		_check("withdraw_" + mode, await _move(&"move_back", func(): return state.body.body_center().z > route.origin.z + 2.0, 240))
	print("same_walk=", amounts)
	_check("retention", is_equal_approx(amounts[0], amounts[1]) and amounts[2] > amounts[1])
	await _ticks(35)
	await _key(KEY_TAB)
	core.gui_input.emit(click)
	_check("core_read_only", not paused and not hud.has_node("WaterPreview") and not state.water_learned)
	var remaining: float = state.gel_time_left
	var stored: float = state.water_amount
	await _ticks(45)
	_check("live_digest", state.gel_time_left < remaining and state.water_amount < stored)
	await _key(KEY_TAB)
	var station = state.station
	var menu = station.menu
	var at: Vector3 = station.global_position + Vector3(0.46, 0.53, 0.75)
	_check("no_field", not state.request_form("stone") and not station.nearby())
	state.spawn("primitive", at)
	await _ticks(30)
	await _press(&"cargo_collect")
	_check("enter", menu.visible and not paused and menu.selected == "primitive")
	menu._tabs.water.mouse_entered.emit()
	await _press(&"cargo_collect")
	_check("missing", menu.visible and not state.water_learned and state.volume_ratio == 0.8)
	var gel: Node = bag.add_item("gel", state.checkpoint)
	bag.collect_item(gel)
	var quote: Dictionary = state.form_quote("water")
	bag.exchange_space_item(gel.get_instance_id(), 0)
	bag.collect_item(bag.add_item("gel", state.checkpoint))
	_check("stale", not state.change_at_station(quote).is_empty() and not state.water_learned
			and bag.carried.size() == 1 and state.volume_ratio == 0.8)
	var block: StaticBody3D = route.add_box("FitCheck", state.body.body_center() + Vector3.UP * 0.42,
			Vector3.ONE * 0.2, Color.WHITE)
	await _ticks(2)
	await _press(&"cargo_collect")
	_check("blocked_fit", menu.visible and not state.water_learned and bag.carried.size() == 1
			and state.volume_ratio == 0.8)
	block.queue_free()
	await _ticks(25)
	await _shot("choice")
	await _press(&"cargo_collect")
	_check("learned", state.water_learned and state.form_id == "water" and state.gel_time_left == 0.0
			and not menu.visible and bag.carried.is_empty() and is_equal_approx(state.volume_ratio, 0.7)
			and bag.space_bag[0] == gel)
	await _ticks(20)
	_check("quiet_water", route.colony._hint().is_empty() and not route.colony._view._hint.visible)
	await _shot("assimilated")
	_check("resize", state.resize(1.05) and state.water_learned and bag.carried.is_empty())
	await _ticks(25)
	bag.respawn()
	_check("respawn", state.water_learned and state.water_amount == 0.0 and state.form_id == "water")
	await _ticks(30)
	state.spawn("water", at)
	await _ticks(30)
	var before: float = state.volume_ratio
	await _press(&"cargo_collect")
	menu._tabs.primitive.mouse_entered.emit()
	await _press(&"cargo_collect")
	_check("leave", state.form_id == "primitive" and state.volume_ratio == before)
	await _ticks(30)
	await _press(&"cargo_collect")
	menu._tabs.water.mouse_entered.emit()
	await _press(&"cargo_collect")
	_check("rebuild", state.form_id == "water" and bag.carried.is_empty()
			and is_equal_approx(state.volume_ratio, before - 0.05) and state.water_amount == 0.0)
	_check("reset_passage_volume", state.resize(1.0))
	await _ticks(30)
	state.spawn("water", state.checkpoint)
	await _ticks(30)
	Input.action_press("crawl")
	Input.action_press("move_forward")
	await _ticks(420)
	await _shot("gap_water")
	Input.action_release("move_forward")
	var passed_gap := await _move(&"move_forward", func(): return state.body.body_center().z < route.origin.z - 4.75, 480)
	Input.action_release("crawl")
	_check("learned_passage", passed_gap)
	state.spawn("fire", state.checkpoint)
	await _ticks(30)
	Input.action_press("crawl")
	Input.action_press("move_forward")
	await _ticks(900)
	Input.action_release("move_forward")
	Input.action_release("crawl")
	_check("fire_preview_blocked", state.body.body_center().z > route.origin.z - route.config.slot.length)
	_case_done(0 if _passed else 1)
