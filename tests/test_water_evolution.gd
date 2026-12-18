extends "res://tests/test_phase_three.gd"


func _run() -> void:
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	await _ticks(45)
	var route: Node3D = entry.get_node("Islet").course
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
		_check("blocked_" + mode, z > -route.config.slot.length)
		_check("withdraw_" + mode, await _move(&"move_back", func(): return state.body.body_center().z > route.origin.z + 2.0, 240))
	print("same_walk=", amounts)
	_check("retention", is_equal_approx(amounts[0], amounts[1]) and amounts[2] > amounts[1])
	await _ticks(35)
	await _key(KEY_B)
	core.gui_input.emit(click)
	_check("missing_food", not paused and hud._confirm.disabled and hud._water_info.text.contains("Sunberry"))
	var remaining: float = state.gel_time_left
	var stored: float = state.water_amount
	await _ticks(45)
	_check("live_digest", state.gel_time_left < remaining and state.water_amount < stored)
	await _key(KEY_B)
	var berry: Node = bag.add_item("berry", state.checkpoint)
	bag.collect_item(berry)
	var quote: Dictionary = state.water_preview()
	state.water_amount = 0.0
	_check("low", not state.queue_water(quote, true))
	state.water_amount = settings.capacity
	_check("queued", state.queue_water(quote, true) and not state.queue_water(quote, true))
	bag.exchange_space_item(berry.get_instance_id(), 0)
	bag.collect_item(bag.add_item("berry", state.checkpoint))
	await _ticks(2)
	_check("stale", not state.water_learned and bag.carried.size() == 1 and state.gel_time_left > 0)
	var block: StaticBody3D = route.add_box("FitCheck", state.body.body_center() + Vector3.UP * 0.44, Vector3.ONE * 0.2, Color.WHITE)
	_check("blocked_queue", state.queue_water(state.water_preview(), true))
	await _ticks(2)
	_check("blocked_fit", not state.water_learned and bag.carried.size() == 1
			and route.colony._hint() == "Move to open space")
	block.queue_free()
	await _ticks(25)
	await _key(KEY_B)
	core.gui_input.emit(click)
	await _shot("choice")
	stored = state.water_amount
	hud._confirm.pressed.emit()
	_check("defer", not paused and not state.water_learned)
	await physics_frame
	await physics_frame
	_check("learned", state.water_learned and state.form_id == "water" and state.gel_time_left == 0.0
			and absf(state.water_amount - stored + settings.water_cost) < 0.02 and bag.carried.is_empty()
			and state.volume_ratio == 1.0 and bag.space_bag[0] == berry)
	await _ticks(20)
	_check("retry_hint", route.colony._hint().contains("Water ready"))
	await _shot("assimilated")
	_check("resize", state.resize(1.05) and state.water_learned and bag.carried.is_empty())
	await _ticks(25)
	bag.respawn()
	_check("respawn", state.water_learned and state.water_amount == 0.0 and state.form_id == "water")
	await _ticks(30)
	_check("leave", state.request_form("primitive"))
	await _ticks(30)
	_check("unpaid", not state.request_form("water"))
	bag.exchange_space_item(0, 0)
	state.water_amount = settings.capacity
	_check("rebuild", state.request_form("water") and bag.carried.is_empty()
			and state.water_amount == settings.capacity - settings.water_cost and not state.request_form("water"))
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
	quit(0 if _passed else 1)
