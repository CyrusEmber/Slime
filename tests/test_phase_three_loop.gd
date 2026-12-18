extends "res://tests/test_phase_three.gd"


func _run() -> void:
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	await _ticks(5)
	var island := entry.get_node("Islet")
	var route: Node3D = island.course
	var camp := route.get_node("Outpost")
	var tech := route.get_node("Resonance")
	var state: Node3D = route.player_state
	var bag: Node3D = route.resources
	route.camera.set_process_input(false)
	route.camera.reset_orbit()
	state.water_learned = true
	state.spawn("water", state.checkpoint)
	await _ticks(50)
	_check("locked", not state.profiles.has("resonance"))
	Input.action_press("crawl")
	var gap := await _move(&"move_forward", func() -> bool:
		return route.player.body_center().z < route.origin.z - 4.75, 900)
	Input.action_release("crawl")
	await _press(&"cargo_collect")
	_check("clay", gap and bag.inventory_summary().counts.get("clay", 0) == 1)
	var entered := await _move(&"move_forward", func() -> bool:
		return route.player.body_center().z < camp.global_position.z - 1.25, 300)
	_check("enter", entered)
	var resident: Node3D = camp.people[1].body
	var base: Vector3 = resident.global_position
	state.spawn("water", base + Vector3(0, 0.55, 1.1))
	await _ticks(18)
	await _press(&"use_resonance")
	_check("no_free_plans", not tech.has_plans)
	for i in 4:
		var event := InputEventAction.new()
		event.action = &"water_whip"
		event.pressed = true
		root.push_input(event, true)
		await _ticks(29)
	_check("fight", camp.plans_available and resident.rest > 0.0)
	state.spawn("water", camp.global_position + Vector3(0, 0.55, -1.85))
	await _ticks(30)
	await _shot("plans")
	await _press(&"use_resonance")
	_check("plans", tech.has_plans and not tech.unlocked)
	Input.action_press("crawl")
	var back := await _move(&"move_back", func() -> bool:
		return route.player.body_center().z > route.origin.z + 2.6, 1400)
	Input.action_release("crawl")
	await _ticks(30)
	_check("return_with_clay", back and route.colony.at_den())
	await _press(&"use_resonance")
	_check("crafted", tech.unlocked and bag.carried.is_empty())
	for id in ["stone", "rock", "resonance"]:
		await _gm_action(id)
		await _ticks(20)
	_check("new_body", state.form_id == "resonance")
	state.spawn(state.form_id, tech.pod.global_position + Vector3(0, 0.55, 1.15))
	await _ticks(40)
	await _shot("resonance")
	state.water_amount = state.evolution.capacity
	for i in int(state.evolution.berry_cost):
		_check("rebuild_cost", bag.collect_item(bag.add_item("berry", state.body.body_center())))
	await _press(&"use_resonance")
	await _press(&"use_resonance")
	_check("one_berry", bag.inventory_summary().counts.get("berry", 0) == 1 + int(state.evolution.berry_cost))
	await _gm_action("water")
	await _ticks(35)
	_check("keep_berry", state.form_id == "water" and bag.carried.size() == 1)
	var home := await _move(&"move_right", func() -> bool: return route.colony.at_den(), 260)
	await _ticks(15)
	_check("delivery", home and tech.delivered)
	var before: float = state.volume_ratio
	await _press(&"cargo_eat")
	_check("fed", bag.carried.is_empty() and state.volume_ratio > before)
	for item in bag.loose.duplicate():
		if item.kind == "clay":
			bag.loose.erase(item)
			item.queue_free()
	tech._replace_spent_clay()
	tech._replace_spent_clay()
	_check("clay_recovery", bag.loose.filter(func(item): return item.kind == "clay").size() == 1)
	quit(0 if _passed else 1)
