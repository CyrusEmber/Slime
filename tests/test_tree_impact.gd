extends "res://tests/test_mainland_play.gd"


func _attack(down: bool) -> void:
	var event := InputEventAction.new()
	event.action = &"water_marble"
	event.pressed = down
	root.push_input(event, true)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _run() -> void:
	seed(2485)
	var entry := Entry.instantiate()
	island = entry.get_node("Islet")
	var plan := Rules.new()
	_check(plan.read_file(Rules.WORLD), "world")
	var data := plan.draft()
	data.valley.mode = "mainland"
	_check(plan.parse(data), "mainland")
	plan.valley.mainland.provider = Provider
	island.pcg_plan = plan
	island.playable = true
	island.weather_seed_override = 2485
	root.add_child(entry)
	current_scene = entry
	await _ticks(16)
	var region: Node = island.valley_region
	var fork: Vector2 = plan.valley.routes.access[plan.valley.mainland.cave.id]
	var approach := Vector3(fork.x, 1.0, fork.y)
	var tree: StaticBody3D
	for cell in region.cells.values():
		var host: Node = cell.get_node_or_null("Cover/Trees")
		if not host:
			continue
		for node in host.get_children():
			if node is StaticBody3D and (not tree or node.global_position.distance_to(approach) < tree.global_position.distance_to(approach)):
				tree = node
	if not tree:
		push_error("no trunk near fork")
		quit(1)
		return
	var target := tree.global_position
	var front := ((approach - target) * Vector3(1,0,1)).normalized()
	var start := target + front * 2.55
	start.y = island.height_at(start.x,start.z) + 0.65
	var player: Node = island.course.player_state
	var bag: Node = island.course.resources
	var detector: Node = island.course.tree_impacts
	var hits := []
	detector.struck.connect(func(point, strength): hits.append([point, strength]))
	var original: Array = bag.loose.duplicate()
	for attempt in 3:
		player.spawn("primitive", start)
		body = player.body
		island.camera.arrive(start, target)
		await _ticks(70)
		if attempt == 0:
			Input.action_press("move_forward")
			await _ticks(145)
			Input.action_release("move_forward")
			_check(hits.is_empty() and detector.remaining().is_empty(), "walking into bark does not harvest")
			continue
		_attack(true)
		await _ticks(44)
		_attack(false)
		var rebound := 0.0
		for tick in 90:
			await physics_frame
			rebound = maxf(rebound, body.body_velocity().dot(front))
		var loot: Array = bag.loose.filter(func(item): return item.kind == "wood" and item not in original)
		print("TREE ",attempt," hits=",hits," drops=",loot.size()," rebound=",rebound)
		_check(hits.size() == attempt and rebound > 0.5, "one contact and solver rebound per pounce")
		_check(loot.size() == 2, "strong hit drops two, immediate repeat gives no more")
		if attempt == 1:
			var world := preload("res://scripts/slime_forms/survival_world.gd").new(island.course)
			var saved: Dictionary = world.capture()
			_check(world.valid(saved) and saved.branches.size() == 1, "cooldown saved")
			detector.restore(saved.branches)
		elif not loot.is_empty():
			_check(bag.collect_item(loot[0]) and loot[0] in bag.carried, "real wood fits inventory")
	unload_current_scene()
	await _ticks(5)
	print("PASS_TREE_IMPACT=", passed)
	quit(0 if passed else 1)
