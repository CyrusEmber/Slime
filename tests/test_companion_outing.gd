extends "res://tests/test_phase_three.gd"

const Snapshot := preload("res://scripts/slime_forms/survival_snapshot.gd")


func _invite_key() -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_I
		event.pressed = down
		Input.parse_input_event(event)
		await _ticks(3)


func _run() -> void:
	var route: Node3D = _start_at_den().get_node("Islet").course
	var family: Node3D = route.colony
	var trip: RefCounted = family.outing
	var bag: Node3D = route.resources
	var player: Node3D = route.player_state
	await _ticks(45)
	var oldest: Node3D = family.add_resident(family._den)
	var second: Node3D = family.add_resident(family._den)
	var youngest: Node3D = family.add_resident(family._den)
	await _press(&"companion_cycle")
	_check("juvenile", trip.adult == null)
	oldest.grow(1.2 - oldest.volume)
	var dinner: Node3D = bag.add_item("oil_fruit", family._den)
	bag.loose.erase(dinner)
	family.dinner_cargo.append(dinner)
	trip.cycle()
	_check("finish_delivery", trip.adult == null and family.dinner_cargo == [dinner])
	family.dinner_cargo.clear()
	dinner.queue_free()
	second.grow(1.2 - second.volume)
	await _invite_key()
	_check("oldest", trip.adult == oldest and not family.in_nursery(oldest))
	await _press(&"companion_cycle")
	_check("second", trip.adult == second and second not in family.nursery.group and family.in_nursery(youngest))
	await _press(&"companion_cycle")
	_check("solo", trip.adult == null and second in family.nursery.group)
	await _press(&"companion_cycle")
	await _check_brains("travel", family.residents)
	_check("separate_choices", oldest.ai != youngest.ai and oldest.ai.current == &"Travel"
			and youngest.ai.current == &"Roam")
	oldest.thermal.sense(Vector3.RIGHT)
	await _ticks(2)
	_check("travel_interrupted", oldest.ai.current == &"Escape" and trip.adult == oldest)
	oldest.thermal.sense(Vector3.INF)
	await _ticks(15)
	_check("travel_resumed", oldest.ai.current == &"Travel" and youngest.ai.current == &"Roam")
	var language := root.get_node("Language")
	language.set_language("en", false)
	_check("en", trip.summary().contains("Companion #1") and trip.summary().contains("Cargo 0/1"))
	language.set_language("zh_CN", false)
	_check("zh", trip.summary().contains("同行伙伴 #1") and trip.summary().contains("载货 0/1"))
	var spot: Vector3 = family.garden.crops.quotas[0].spots[0]
	player.spawn("primitive", spot + Vector3(0, 0.58, 0.8))
	await _ticks(50)
	await _press(&"companion_cycle")
	_check("away", trip.adult == oldest and family.foraging.cargo == null)
	_check("gather", trip.cargo.size() == 1 and trip.cargo[0] not in bag.loose)
	if trip.cargo.is_empty():
		quit(1)
		return
	var berry: RigidBody3D = trip.cargo.front()
	_check("unique", not trip.pickup(berry))
	_check("handoff", trip.pickup(null) and berry in bag.carried and not berry.visible)
	_check("ordinary", trip.SEARCH_RADIUS == 2.5 and trip.adult == oldest)
	await _ticks(45)
	var spare_food: Node3D = bag.add_item("grain", player.body.body_center())
	_check("one_slot", trip.cargo.size() == 1 and not trip.pickup(spare_food) and spare_food in bag.loose)
	var save := Snapshot.new(route)
	var data: Dictionary = JSON.parse_string(JSON.stringify(save.capture()))
	_check("checkpoint", save.valid(data) and data.traveler == 0 and data.travel_cargo.size() == 1)
	var broken := data.duplicate(true)
	broken.traveler = 2
	_check("reject_juvenile", not save.valid(broken))
	broken.traveler = 0
	broken.travel_cargo.append({"kind": "grain", "pending": false})
	_check("reject_overload", not save.valid(broken))
	var camp: Node3D = route.get_node("Outpost")
	player.spawn("primitive", camp.global_position + Vector3(-1.05, 0.55, -1.7))
	await _ticks(52)
	var total := 0.0
	for person in camp.people:
		total += person.body.MAX_HEALTH - person.body.health
	_check("one_strike", total == 1.0 and trip._cooldown > 0.0)
	player.spawn("primitive", player.checkpoint)
	await _ticks(25)
	var load_item: RigidBody3D = trip.cargo.back()
	await _press(&"companion_cycle")
	_check("unload", trip.adult == second and bag.loose.count(load_item) == 1 and trip.cargo.is_empty())
	await _press(&"companion_cycle")
	await _press(&"companion_cycle")
	_check("reinvite", trip.adult == oldest and trip.CARGO_LIMIT == 1)
	# Exercise the real handoff path with a full backpack, including retrieval and death.
	bag.consume_items(bag.carried.duplicate())
	for i in bag.carry_slot_limit():
		if not bag.collect_item(bag.add_item("berry", player.checkpoint)):
			break
	var extra: Node3D = bag.add_item("clay", player.body.body_center())
	_check("overflow", bag.collect_nearest() and extra in trip.cargo and extra not in bag.loose)
	_check("no_room", not trip.pickup(null) and extra in trip.cargo)
	bag.consume_items(bag.carried.duplicate())
	_check("take_back", bag.collect_nearest() and extra in bag.carried and not extra.visible)
	var spare: Node3D = bag.add_item("clay", player.body.body_center())
	_check("before_death", trip.pickup(spare))
	bag.respawn(true)
	_check("dropped_once", bag.loose.count(spare) == 1 and trip.cargo.is_empty())
	current_scene.queue_free()
	await process_frame
	await process_frame
	var fresh: Node3D = _start_at_den().get_node("Islet").course
	await _ticks(8)
	var reader := Snapshot.new(fresh)
	reader.restore(data)
	await _ticks(10)
	trip = fresh.colony.outing
	_check("restore", trip.adult == fresh.colony.home and trip.cargo.size() == 1
			and trip.cargo[0].kind == "berry" and trip.cargo[0].visible
			and trip.cargo[0] not in fresh.resources.loose)
	quit(0 if _passed else 1)
