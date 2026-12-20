extends "res://tests/test_phase_three.gd"


func _run() -> void:
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	await _ticks(5)
	var route: Node3D = entry.get_node("Islet").course
	var family: Node3D = route.colony
	var field: Node3D = family.foraging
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
	_check("six_plus_one", _loose(bag) == 7)
	# Use normal split and feeding inputs, skipping only the trips for ingredients.
	_check("resize", state.resize(family.settings.initial_limit))
	await _ticks(12)
	for i in 3:
		await _press(&"core_interact")
	await _ticks(85)
	_check("juvenile", family.home != null and field.fruit != null and field.cargo == null)
	await _ticks(135)
	await _shot("forage_rabbit")
	await _ticks(100)
	_check("rabbit_eats", field.fruit == null and _loose(bag) == 6 and field.reserve == null)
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
	await _ticks(90)
	await _shot("forage_race")
	await _ticks(140)
	_check("early_rabbit", field.fruit == null and field.cargo == null and field.reserve == null)
	await _ticks(90)
	field._regrow = 0.02
	await _ticks(12)
	var berry: Node3D = field.fruit
	await _ticks(180)
	_check("real_cargo", field.cargo == berry and not bag.loose.has(berry))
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
	_check("take_hint", family._hint().contains("Take the sunberry"))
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
	state.spawn("water", field.bush + Vector3(0, 0.55, 0.98))
	await _ticks(20)
	_check("scared", field.fled and field.fruit != null)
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
	quit(0 if _passed else 1)


func _loose(bag: Node3D) -> int:
	return bag.loose.filter(func(item): return item.kind == "berry").size()
