extends "res://tests/test_phase_three.gd"

const UtilitySelector := preload("res://scripts/ai/utility_selector.gd")

var _independent_berries: Array = []


func _check_selector() -> void:
	var ai := UtilitySelector.new()
	var scores := [1.0, 1.0]
	var calls := []
	ai.register(&"first", func(): return scores[0], func(dt): calls.append(dt))
	ai.register(&"second", func(): return scores[1], func(dt): calls.append(-dt))
	ai.step(0.5)
	_check("first_wins_tie", calls == [0.5])
	var evaluated := []
	var blocked_score := func():
		evaluated.append(true)
		return 100.0
	ai.register(&"blocked", blocked_score, func(_dt): calls.append("blocked"), func(): return false)
	ai.register(&"invalid", func(): return INF, func(_dt): calls.append("invalid"))
	ai.register(&"new", func(): return scores[1] * 2, func(dt): calls.append(dt * 2))
	_check("preview_only", ai.evaluate() == &"new" and ai.evaluate() == &"new"
			and ai.current == &"first" and calls == [0.5] and evaluated.is_empty())
	ai.step(0.5)
	_check("new_action_only", calls == [0.5, 1.0] and ai.current == &"new" and evaluated.is_empty())
	scores.fill(0.0)
	ai.step(0.5)
	_check("no_eligible_action", calls.size() == 2 and ai.current == &"")


func _run() -> void:
	_check_selector()
	var entry := _start_at_den(current_scene)
	await _ticks(5)
	var route: Node3D = entry.get_node("Islet").course
	var family: Node3D = route.colony
	var field: Node3D = family.foraging
	# Isolate the original rabbit/slime race. test_meadow_hunt starts with a hungry fox.
	field._fox_rest = field._hunt.fed_s
	_check("waiting_at_home", field.rabbit_ai.current == &"rest" and field.rabbit == field.burrow)
	var bunny: Node3D = field._view._rabbit
	_check("hidden_at_home", not bunny.visible and bunny.parts.size() == 9)
	var cues := []
	for parent in [family, field]:
		parent.child_entered_tree.connect(func(node): cues.append(node.get_meta(&"cue", "")))
	var bag: Node3D = route.resources
	var state: Node3D = route.player_state
	var camera: Camera3D = route.camera
	camera.set_process_input(false)
	camera.reset_orbit()
	camera._orbit_yaw = 1.04
	camera._orbit_pitch = 0.3
	await _ticks(25)
	# Individual mainland plots are independent of the six quota berries and contested crop.
	for plot in family.garden.crops.plots:
		for item in plot.items:
			if is_instance_valid(item) and item.kind == "berry":
				_independent_berries.append(item)
	# The laboratory has three fixed pickups outside the garden plots.
	# Track their identities too, so losing a cave berry cannot mask a duplicate.
	var mainland: Variant = route.get_parent().pcg_plan.valley.mainland
	if mainland:
		const Nest := preload("res://scripts/pcg/mainland/nest.gd")
		var frame: Transform3D = mainland.cave.frame
		var stock := [Vector2(8.3, Nest.DRAIN_Z), Vector2(-1.1, 2), Vector2(-1.1, 5)]
		var before := _independent_berries.size()
		for spot: Vector2 in stock:
			var expected := frame * Vector3(spot.x, 0, spot.y)
			for item in bag.loose:
				if item.kind != "berry" or not item.freeze:
					continue
				var delta: Vector3 = item.position - expected
				if Vector2(delta.x, delta.z).length() < 0.001:
					_independent_berries.append(item)
					break
		_check("cave_stock", _independent_berries.size() == before + stock.size())
	_check("six_plus_one", _loose(bag) == 7)
	# Use normal split and feeding inputs, skipping only the trips for ingredients.
	_check("resize", state.resize(family.settings.initial_limit))
	await _ticks(12)
	for i in 3:
		await _press(&"core_interact")
	await _ticks(85)
	_check("juvenile", family.home != null and field.fruit != null and field.cargo == null)
	if family.home == null:
		_case_done(1)
		return
	await _ticks(135)
	await _shot("forage_rabbit")
	await _ticks(100)
	_check("rabbit_eats", field.fruit == null and _loose(bag) == 6 and field.reserve == null)
	_check("search_empty_bush", field.rabbit_ai.current == &"search_food" and field._rabbit_food == null)
	_check("cooldown", field._regrow > 28.0 and field._regrow < 30.0)
	_check("shell", bag.collect_item(bag.add_item("fired_shell", state.checkpoint)))
	await _press(&"bowl_interact")
	family.home.grow(family.settings.initial_limit - family.home.volume - 0.05)
	_check("meal", bag.collect_item(bag.add_item("berry", state.checkpoint)))
	await _press(&"bowl_interact")
	await _ticks(100)
	_check("grown", family._home_grown())
	# Advance just the long interval between crops, keeping the actual race timings.
	field._regrow = 0.02
	await _ticks(2)
	_check("discover_and_move", field.rabbit_ai.current == &"search_food"
			and field._rabbit_food == field.fruit and field.rabbit != field.burrow)
	_check("rabbit_hop", bunny.visible and bunny.position.y > field.rabbit.y
			and bunny.position.y <= field.rabbit.y + 0.13)
	await _ticks(88)
	await _shot("forage_race")
	await _ticks(140)
	_check("early_rabbit", field.fruit == null and field.cargo == null and field.reserve == null)
	await _ticks(90)
	field._regrow = 0.02
	await _ticks(12)
	var berry: Node3D = field.fruit
	await _ticks(180)
	_check("real_cargo", field.cargo == berry and not bag.loose.has(berry))
	_check("delivery_score", family.home.ai.current == &"Deliver")
	_check("lost_target", field._rabbit_food == null and field._bite == 0.0)
	_check("same_transport_mesh", berry.get_child(1).mesh == bag.pickup_mesh("berry"))
	await _shot("forage_carry")
	await _ticks(175)
	_check("delivered_once", field.reserve == berry and _loose(bag) == 7)
	_check("family_audio", cues.count("birth") == 1 and cues.count("delivery") == 1)
	_check("same_leaf_mesh", field.reserve != null and field.reserve.get_child(1).mesh == bag.pickup_mesh("berry"))
	await _shot("forage_leaf")
	field._regrow = 0.02
	await _ticks(160)
	_check("one_slot", field.reserve == berry and field.cargo == null and field.fruit == null)
	state.water_learned = true
	state.spawn("water", field.leaf + Vector3(0.36, 0.55, 0.16))
	await _ticks(32)
	_check("quiet_pickup", field.reserve == berry and family._hint().is_empty()
			and not family._view._hint.visible)
	await _shot("forage_take")
	await _press(&"cargo_eat")
	_check("protected", field.reserve == berry)
	for i in bag.carry_slot_limit():
		_check("fill", bag.collect_item(bag.add_item("stone", state.checkpoint)))
	await _press(&"cargo_collect")
	_check("full_bag", field.reserve == berry and bag.loose.has(berry))
	_check("eight_visible", bag._cargo_material.get_shader_parameter("carried_count") == 8)
	bag.consume_carried("stone", bag.carry_slot_limit())
	await _press(&"cargo_collect")
	_check("take", field.reserve == null and bag.carried.has(berry))
	await _press(&"cargo_eat")
	await _ticks(25)
	_check("eat", bag.carried.is_empty() and is_equal_approx(state.volume_ratio, 0.95))
	state.spawn("water", field.bush + Vector3(0.46, 0.55, 0.32))
	field._regrow = 0.02
	await _ticks(26)
	var picked: Node3D = field.fruit
	await _press(&"cargo_collect")
	await _ticks(200)
	_check("player_first", bag.carried.has(picked) and field.reserve == null and field.cargo == null)
	# Intervene during the bite, without pressing an attack or pickup action.
	state.spawn("water", state.checkpoint)
	await _ticks(35)
	field._regrow = 0.02
	await _ticks(90)
	_check("biting", field._bite > 0.0)
	_check("eat_action", field.rabbit_ai.current == &"eat" and field._rabbit_food == field.fruit)
	_check("nibble", bunny.parts.head.rotation.x < -0.35 and bunny.position == field.rabbit)
	state.spawn("water", field.bush + Vector3(0, 0.55, 0.98))
	await _ticks(20)
	_check("scared", field.fled and field.fruit != null)
	_check("bite_cancelled", field._bite == 0.0 and field._rabbit_food == null
			and field.rabbit_ai.current == &"rest")
	await _ticks(265)
	family._regrow_food()
	_check("saved", field.reserve != null and _loose(bag) == 7 and bag.carried.size() == 1)
	# The bush is also edible directly. Resizing replaces the player's soft body.
	field._regrow = 0.02
	await _ticks(12)
	await _press(&"cargo_eat")
	await _ticks(12)
	_check("eat_bush", field.fruit == null and field._regrow > 29.0
			and is_equal_approx(state.volume_ratio, 1.05) and bag.carried.has(picked))
	# Interrupt a delivery after the adult has taken ownership of a real pickup.
	_check("clear_leaf", bag.collect_item(field.reserve))
	field._regrow = 0.02
	await _ticks(190)
	var cargo: Node3D = field.cargo
	_check("returning_loaded", cargo != null)
	if cargo != null:
		var direction: Vector3 = (field.leaf - field.bush).normalized()
		var wall := route.add_box("BlockedDelivery", family.home.position + direction * 0.4,
				Vector3(0.3, 1.0, 0.3), Color.WHITE) as StaticBody3D
		await _ticks(5)
		_check("drop_once", field.cargo == null and field.reserve == null
				and bag.loose.count(cargo) == 1 and not cargo.freeze)
		wall.queue_free()
		field._regrow = 0.02
		await _ticks(10)
		_check("retry_delay", field.fruit != null and not field.can_gather()
				and field._retry > 1.7 and field._retry < 2.0)
		# A pickup can leave the bush even while the rabbit is chewing.
		var contested: Node3D = field.fruit
		# Include the late crop's departure delay before advancing the approach.
		var wait_ticks := ceili(field._wait * 60.0)
		for i in wait_ticks + 100:
			if field._bite > 0.0:
				break
			field.step_rabbit(1.0 / 60.0, state.checkpoint, true)
		_check("chewing_contested", field._bite > 0.0 and field._rabbit_food == contested)
		field._retry = 0.0
		_check("gather_before_transfer", field.can_gather())
		var before: Vector3 = family.home.position
		_check("preview_gather", family.home.ai.evaluate() == &"Gather" and family.home.ai.current == &"ReturnHome")
		_check("take_during_bite", bag.collect_item(contested))
		_check("preview_return", family.home.ai.evaluate() == &"ReturnHome" and family.home.position == before
				and family.home.ai.current == &"ReturnHome" and field.cargo == null)
		# Ownership changes before the next scheduled fruit refresh.
		_check("gather_rechecks_owner", not field.can_gather())
		_check("preview_lost_target", field.rabbit_ai.evaluate() == &"search_food"
				and field._rabbit_food == contested and field._bite > 0.0)
		field.step_rabbit(field._settings.bite_s, state.checkpoint, true)
		_check("rabbit_rechecks_owner", field._bite == 0.0 and field._rabbit_food == null
				and field.rabbit_ai.current == &"search_food" and not contested.is_queued_for_deletion())
		await _ticks(2)
		_check("no_stale_bite", field._bite == 0.0 and field._rabbit_food == null
				and field.fruit == null and bag.carried.has(contested))
	_case_done(0 if _passed else 1)


func _loose(bag: Node3D) -> int:
	for item in _independent_berries:
		if not is_instance_valid(item) or bag.loose.count(item) != 1 or not item.freeze:
			return -1
	return bag.loose.filter(func(item): return item.kind == "berry").size() - _independent_berries.size()
