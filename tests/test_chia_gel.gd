extends "res://tests/test_phase_three.gd"


func _run() -> void:
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	await _ticks(8)
	var route: Node3D = entry.get_node("Islet").course
	var bag: Node3D = route.resources
	var state: Node3D = route.player_state
	var gel: Dictionary = route.catalog.items.gel
	_check("edible_material", gel.label == "Chia gel" and gel.nutrition == 0 and "edible" in gel.tags
			and "material" in gel.tags and gel.mass_kg == 0.06 and gel.radius_m == 0.145)
	var wet: Array = bag.loose.filter(func(item): return item.kind == "chia_seed" and not item.freeze)
	_check("fallen_harvest", wet.size() == 1 and wet[0].wet_time > 0.0)
	if wet.is_empty():
		quit(1)
		return
	var seed: RigidBody3D = wet.front()
	var shore := seed.position
	var dry: RigidBody3D = bag.add_item("chia_seed", state.checkpoint)
	var duration := roundi(bag.hydrate.required_work * Engine.physics_ticks_per_second)
	await _ticks(30)
	var elapsed: float = seed.wet_time
	paused = true
	await _ticks(20)
	_check("pause", elapsed > 0.0 and seed.wet_time == elapsed)
	paused = false
	await _ticks(duration - 35)
	var gels: Array = bag.loose.filter(func(item): return item.kind == "gel")
	_check("natural_soak", not is_instance_valid(seed) and gels.size() == 1 and dry.wet_time == 0.0)
	if gels.is_empty():
		print("soak_at=", shore, " now=", seed.position, " wet=", seed.wet_time)
		quit(1)
		return
	_check("real_build", bag.collect_item(gels.front()) and route.colony.garden.build("gel_nest"))
	var collision: RigidBody3D = bag.add_item("chia_seed", shore)
	await _ticks(duration - 28)
	state.spawn("primitive", collision.position + Vector3.UP * 0.4)
	await _ticks(26)
	Input.action_press("cargo_collect")
	await physics_frame
	_check("last_wet_tick", collision.wet_time >= bag.hydrate.required_work - 0.02 and bag._nearby([]) == collision)
	await physics_frame
	Input.action_release("cargo_collect")
	_check("pickup_wins", collision in bag.carried and collision.wet_time == 0.0
			and not bag.loose.any(func(item): return item.kind == "gel"))
	bag.consume_carried("chia_seed", 1)
	state.spawn("primitive", state.checkpoint)
	await _ticks(30)
	var retry: RigidBody3D = bag.add_item("chia_seed", shore)
	await _ticks(duration - 1)
	_check("early_pickup", retry.wet_time > 0.0 and bag.collect_item(retry) and retry.wet_time == 0.0)
	_check("release", bag.release_last())
	retry.global_position = shore
	retry.linear_velocity = Vector3.ZERO
	await _ticks(10)
	_check("no_inherited_time", retry in bag.loose and retry.wet_time > 0.0 and retry.wet_time < 0.3)
	await _ticks(duration)
	gels = bag.loose.filter(func(item): return item.kind == "gel")
	_check("one_output", gels.size() == 1 and not is_instance_valid(retry))
	if gels.is_empty():
		quit(1)
		return
	var unit: Node = gels.front()
	bag.collect_item(unit)
	bag.collect_item(bag.add_item("berry", state.checkpoint))
	await _ticks(3)
	_check("shown", bag.eat_target == unit and state.gel_time_left == 0.0)
	_check("space", bag.exchange_space_item(unit.get_instance_id(), 0) and not bag.eat_resource())
	bag.exchange_space_item(0, 0)
	await _ticks(2)
	var storage := []
	_check("storage", bag.store_last(storage, 1) and not bag.eat_resource())
	bag.retrieve_last(storage)
	bag.settings.maximum_volume = state.volume_ratio
	await _ticks(2)
	var signals := []
	bag.inventory_changed.connect(func(summary): signals.append(summary))
	_check("meal", bag.eat_resource() and state.gel_time_left == state.evolution.digestion_s
			and state.volume_ratio == 1.0 and bag.carried.size() == 1 and bag.carried.front().kind == "berry"
			and signals.size() == 1 and not bag.eat_resource())
	bag.collect_item(bag.add_item("gel", state.checkpoint))
	await _ticks(3)
	var left: float = state.gel_time_left
	_check("no_refresh", not bag.eat_resource() and state.gel_time_left == left and bag.carried.size() == 2)
	state.water_amount = state.evolution.capacity
	var quote: Dictionary = state.water_preview()
	_check("core_only", state.water_requirement(quote, true).is_empty() and not state.queue_water(quote, false))
	await _ticks(ceili(left * Engine.physics_ticks_per_second) + 1)
	_check("expired", state.gel_time_left == 0.0 and not state.water_learned and bag.carried.size() == 2)
	_check("expired_quote", state.water_amount >= state.evolution.reserve + state.evolution.water_cost
			and not state.queue_water(quote, true))
	var stored: float = state.water_amount
	await _ticks(30)
	_check("ordinary_loss_resumed", is_equal_approx(stored - state.water_amount,
			state.evolution.loss_per_s * 30.0 / Engine.physics_ticks_per_second))
	var crop: Dictionary = route.colony.garden.crops.plots.filter(func(p): return p.id == "chia").back()
	_check("renewal", crop.items.size() == 1 and crop.items.front().freeze and crop.items.front().wet_time == 0.0)
	_check("retry_meal", bag.eat_resource() and state.gel_time_left > 0.0)
	state.water_learned = true
	state.spawn("water", state.checkpoint)
	await _ticks(30)
	bag.collect_item(bag.add_item("gel", state.checkpoint))
	bag.collect_item(bag.add_item("mycelium", state.checkpoint))
	await _ticks(3)
	_check("substrate_pending", not bag.processing._batches.is_empty())
	_check("switch_out", state.request_form("primitive"))
	await _ticks(3)
	_check("cancel_substrate", bag.eat_resource() and bag.processing._batches.is_empty()
			and bag.inventory_summary().counts.has("mycelium"))
	quit(0 if _passed else 1)
