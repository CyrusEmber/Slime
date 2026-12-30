extends "res://tests/test_phase_three.gd"

const Snapshot := preload("res://scripts/slime_forms/survival_snapshot.gd")


func _invite_key() -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_I
		event.pressed = down
		Input.parse_input_event(event)
		# Deliver the physical I release before simulating the next cycle action.
		Input.flush_buffered_events()
		await _ticks(3)


func _run() -> void:
	if current_scene:
		var course: Node3D = current_scene.get_node("Islet").course
		_check("empty_arrival", course.resources.carried.is_empty())
		course.camera.reset_orbit()
		course.player_state.water_learned = false
	var route: Node3D = _start_at_den(current_scene, "primitive").get_node("Islet").course
	var family: Node3D = route.colony
	var trip: RefCounted = family.outing
	var bag: Node3D = route.resources
	var player: Node3D = route.player_state
	await _ticks(45)
	var oldest: Node3D = family.add_resident(family._den)
	var second: Node3D = family.add_resident(family._den)
	var youngest: Node3D = family.add_resident(family._den)
	var expect_phase := not OS.has_environment("SLIME_ECS_ACTOR_PHASE") or OS.get_environment(
			"SLIME_ECS_ACTOR_PHASE") in ["default", "companion"]
	for member in [oldest, second, youngest]:
		_check("companion_phase", member.lod.phase_family == &"companion"
				and (member.lod._binding != null) == expect_phase)
	await _press(&"companion_cycle")
	_check("juvenile", trip.adult == null)
	oldest.grow(1.2 - oldest.volume)
	var dinner: Node3D = bag.add_item("oil_fruit", family._den)
	_check("claim_dinner", bag.hold_loose(dinner, family))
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
	var original := TranslationServer.get_locale()
	language.set_language("en", false)
	_check("en", trip.summary().contains("Companion #1") and trip.summary().contains("Cargo 0/1"))
	language.set_language("zh_CN", false)
	_check("zh", trip.summary().contains("同行伙伴 #1") and trip.summary().contains("载货 0/1"))
	language.set_language(original, false)
	var spot: Vector3 = family.garden.crops.quotas[0].spots[0]
	player.spawn("primitive", spot + Vector3(0, 0.58, 0.8))
	await _ticks(50)
	await _press(&"companion_cycle")
	_check("away", trip.adult == oldest and family.foraging.cargo == null)
	_check("gather", trip.cargo.size() == 1 and trip.cargo[0] not in bag.loose)
	if trip.cargo.is_empty():
		_case_done(1)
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
	var saved_key: String = trip.cargo[0].object_key
	var legacy := data.duplicate(true)
	legacy.travel_cargo[0].erase("object_key")
	_check("legacy_cargo", save.valid(legacy))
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
	_check("overflow target", bag.reachable_pickup() == extra)
	bag._pickup_light.step(0.15, player.body.body_center(), bag.loose, bag.reachable_pickup())
	var visual := extra.get_child(1) as MeshInstance3D
	_check("overflow glow", visual.material_overlay == null and visual.material_override is ShaderMaterial)
	_check("overflow", bag.collect_nearest() and extra in trip.cargo and extra not in bag.loose)
	_check("companion cargo has no glow", visual.material_overlay == null and visual.material_override == null)
	_check("overflow discovery", bag.visited.has("item/clay"))
	_check("no_room", not trip.pickup(null) and extra in trip.cargo)
	bag.consume_items(bag.carried.duplicate())
	_check("take_back", bag.collect_nearest() and extra in bag.carried and not extra.visible)
	var spare: Node3D = bag.add_item("clay", player.body.body_center())
	_check("before_death", trip.pickup(spare))
	bag.respawn(true)
	_check("dropped_once", bag.loose.count(spare) == 1 and trip.cargo.is_empty())
	bag._pickup_light.step(0.15, spare.global_position, [spare], null)
	visual = spare.get_child(1)
	_check("released glow", visual.material_overlay == null and visual.material_override is ShaderMaterial)
	var level: float = bag._pickup_light.water_level
	bag._pickup_light.water_level = visual.global_position.y
	bag._pickup_light.step(0.15, spare.global_position, [spare], spare)
	_check("post-refraction glow", visual.material_overlay != null and visual.material_override == null)
	bag._pickup_light.water_level = level
	bag._pickup_light.step(0.15, spare.global_position + Vector3.RIGHT * 7.0, [spare], null)
	_check("out of range", visual.material_overlay == null and visual.material_override == null)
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
			and trip.cargo[0].object_key == saved_key and not saved_key.is_empty()
			and trip.cargo[0].kind == "berry" and trip.cargo[0].visible
			and trip.cargo[0] not in fresh.resources.loose)
	_measured_goal(fresh)
	_case_done(0 if _passed else 1)


func _measured_goal(route: Node3D) -> void:
	var family: Node3D = route.colony
	var trip: RefCounted = family.outing
	var member: Node3D = trip.adult
	var at: Vector3 = member.global_position
	var leader: Vector3 = route.player_state.body.body_center()
	var dt := 1.0 / Engine.physics_ticks_per_second
	trip._threat = leader + Vector3.FORWARD
	var remaining: float = trip._search
	var invalid: Vector3 = trip.travel_goal(null, leader, at, dt)
	_check("obsolete_traveler", not invalid.is_finite() and trip._search == remaining and trip._threat.is_finite())
	var alert: Vector3 = trip.travel_goal(member, leader, at, dt)
	var right: Vector3 = trip.travel_goal(member, leader, leader + Vector3.RIGHT * 3.0, dt)
	var left: Vector3 = trip.travel_goal(member, leader, leader + Vector3.LEFT * 3.0, dt)
	_check("one_turn_alert", alert.is_equal_approx(leader + Vector3.FORWARD * 1.15) and not trip._threat.is_finite())
	_check("measured_follow_side", right.is_equal_approx(leader + Vector3.RIGHT * 1.45)
			and left.is_equal_approx(leader + Vector3.LEFT * 1.45) and member.global_position == at)
	trip._target = trip.cargo.front()
	trip._threat = leader + Vector3.RIGHT
	_check("escape_stale_claim", trip._target_id != 0 and trip._threat.is_finite())
	trip.evade(Vector3.RIGHT, dt)
	_check("escape_interrupts_food", not trip._target_id and not trip._threat.is_finite())
