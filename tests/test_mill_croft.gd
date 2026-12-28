extends "res://tests/batch_case.gd"

const Croft := preload("res://scripts/pcg/mill_croft.gd")
var room: Croft
var state: Node3D
var island: Node3D
var bag: Node3D
var passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS_", label, "=", ok, " at=", _point(), " reaction=", room.reaction,
			" resident=", room.resident.position, " guard=", room.guard.people[0].body.position)
	if not ok:
		passed = false
		push_error(label)


func _point() -> Vector3:
	return room.to_local(state.body.body_center())


func _wait(count: int) -> void:
	for tick in count:
		await physics_frame


func _place(at: Vector3, form := "primitive") -> void:
	var point := room.to_global(at)
	state.spawn(form, point)
	island.camera.arrive(point, room.global_position)
	await _wait(45)


func _walk(action: String, limit: int, done: Callable) -> void:
	Input.action_press(action)
	for tick in limit:
		await physics_frame
		if done.call():
			break
	Input.action_release(action)


func _collect() -> void:
	Input.action_press("cargo_collect")
	await _wait(2)
	Input.action_release("cargo_collect")
	await _wait(2)


func _start_mill() -> void:
	seed(2485)
	var entry := current_scene if current_scene else _start_play()
	island = entry.get_node("Islet")
	state = island.course.player_state
	bag = island.course.resources
	room = island.valley_region.places[7].get_node("Croft")


func _finish_mill() -> void:
	if not batch_finished.is_valid():
		unload_current_scene()
		await _wait(5)
	_case_done(0 if passed else 1)


func _run() -> void:
	var after_neighbors := current_scene != null
	_start_mill()
	if after_neighbors:
		# The night attack can still be reported after the wake-up assertions.
		# Let the alarm expire before starting the timed morning departure.
		for tick in 900:
			if room.guard.alarm == 0 and room.reaction == Croft.Reaction.CALM and room._asleep:
				break
			await physics_frame
		_check(room.guard.alarm == 0 and room.reaction == Croft.Reaction.CALM and room._asleep, "quiet_before_work")
	state.water_learned = true
	island.weather.set_review_hour(9.0)
	await _wait(300)
	_check(room.door.visible and room.activity == Croft.Activity.WORK, "leave_and_lock")
	_check(room.door.collision_layer == PhysicsLayers.SOLID_WORLD
			and room.door.collision_mask == PhysicsLayers.WORLD, "closed_door_blocks_camera")
	_check(room.resident.ai.current == &"daily", "daily_score")
	_check(not room.guard.heard_call(Vector3(0, 0, 1.0)), "closed_door_muffles_call")
	_check(Croft.schedule(6.5) == Croft.Activity.COOK and Croft.schedule(14) == Croft.Activity.GARDEN,
			"cook_and_garden")
	await _place(Vector3(0, 0.68, 3.35))
	await _walk("move_forward", 120, func(): return _point().z < 1.2)
	_check(_point().z > 2 and room.guard.alarm == 0, "locked")
	await _place(Vector3(3.92, 0.68, 0))
	await _walk("move_forward", 150, func(): return _point().x < 2)
	_check(_point().x > 2.45, "standing_blocked")
	await _place(Vector3(3.92, 0.68, 0), "water")
	Input.action_press("crawl")
	await _walk("move_forward", 310, func(): return _point().x < 1.25)
	Input.action_release("crawl")
	_check(_point().x < 1.4, "water_entry")
	await _wait(45)
	_check(island.camera.interior_weight > 0.9 and island.camera.is_position_in_frustum(state.body.body_center()),
			"indoor_follow")
	await _walk("move_right" if island.camera.global_basis.x.dot(room.global_basis.z) < 0 else "move_left",
			75, func(): return bag.reachable_pickup() == room.supplies.mycelium)
	await _collect()
	_check(room.supplies.mycelium in bag.carried, "take_culture")
	Input.action_press("crawl")
	await _walk("move_back", 340, func(): return _point().x > 3.45)
	Input.action_release("crawl")
	_check(_point().x > 3.1 and room.guard.alarm == 0, "loaded_exit")
	_check(is_zero_approx(island.camera.interior_weight), "outdoor_follow")
	var arrival_ratio: float = state.volume_ratio
	await _production()
	_check(is_equal_approx(state.volume_ratio, island.course.colony.settings.player_revive_volume),
			"fatal_revive_volume")
	# Keep the delivery cargo, but restore the arrival size for the
	# independent doorway, theft and guard-contact checks.
	_check(state.resize(arrival_ratio), "arrival_size")
	await _household()
	print("PASS_MILL_CROFT=", passed)
	await _finish_mill()


func _production() -> void:
	var family: Node3D = island.course.colony
	var crops = family.garden.crops
	var bed: RefCounted = crops.plant_plot(family.catalog.structures.mycelium_bed, family.garden._bed, false)
	var sample = room.supplies.mycelium
	_check(not crops.mill_culture, "no_remote_unlock")
	if sample not in bag.carried:
		return
	bag.respawn(true)
	await _wait(15)
	_check(sample in bag.loose and not crops.mill_culture, "no_death_delivery")
	bag.collect_item(bag.add_item("mycelium", family._den))
	state.spawn("primitive", family._den + Vector3.UP * 0.6)
	await _wait(5)
	_check(not crops.mill_culture, "wild_sample")
	bag.collect_item(sample)
	await _wait(3)
	_check(crops.mill_culture and sample in bag.carried, "delivery")
	var future: RefCounted = crops.plant_plot(family.catalog.structures.mycelium_bed, family.garden._bed + Vector3.RIGHT * 2, false)
	var before: float = bed.wait
	crops.step(1.0)
	_check(is_equal_approx(bed.wait, before - 2) and is_equal_approx(future.wait, future.duration - 2)
			and crops.growth_rate({"cultivated": false}) == 1.0, "both_beds")
	crops.step(future.wait * 0.5)
	_check(future.items.size() == future.kinds.size() and future.items[0] in bag.loose, "real_harvest")


func _household() -> void:
	island.weather.set_review_hour(23.0)
	await _wait(1200)
	_check(room._asleep and not room.door.visible, "sleep")
	_check(room.door.collision_layer == PhysicsLayers.NONE, "open_door_clears_camera")
	room._refresh_stock(60, false)
	_check(room.supplies.mycelium in bag.carried, "no_restock_in_sight")
	room._refresh_stock(0, true)
	_check(room.supplies.mycelium in bag.loose and room.supplies.mycelium.freeze, "fresh_sample")
	var inside := room.to_global(Vector3(0.65, 0.6, 0.83))
	state.spawn("primitive", inside)
	island.camera.arrive(inside, room.to_global(Vector3(0.54, 0, -1.3)))
	await _wait(35)
	var camera: Vector3 = island.camera.global_position
	for side in [-1, 1]:
		var edge: Vector3 = state.body.body_center() + room.global_basis.x * side * 0.42
		var ray := PhysicsRayQueryParameters3D.create(camera, edge, PhysicsLayers.WORLD, [state.body.body_rid()])
		_check(room.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(),
				"visible_past_jamb_%d" % side)
	await _place(Vector3(0, 0.55, 3.25))
	await _walk("move_forward", 170, func(): return _point().z < 0.35)
	_check(_point().z < 0.35 and room.guard.alarm == 0.0, "door_entry")
	# The oatcake is on the worktop at z = -1.15. Entering the room alone
	# cannot put it within the 1.1 m reach of the player's centre.
	await _walk("move_forward", 60, func(): return bag.reachable_pickup() == room.supplies.oatcake)
	_check(bag.reachable_pickup() == room.supplies.oatcake and room.reaction == Croft.Reaction.CALM,
			"worktop_reach")
	await _collect()
	_check(room.supplies.oatcake in bag.carried and room.reaction == Croft.Reaction.INVESTIGATE, "hear_theft")
	_check(room.resident.ai.evaluate() == &"investigate", "investigate_score")
	await _walk("move_back", 160, func(): return _point().z > 3.0)
	await _wait(280)
	_check(_point().z > 2 and room.guard.alarm == 0 and room.reaction == Croft.Reaction.CALM, "escape_unseen")
	island.weather.set_review_hour(12.0)
	await _wait(140)
	await _place(Vector3(0, 0.53, 0.6), "water")
	await _wait(55)
	_check(room.reaction == Croft.Reaction.WARN and room.guard.alarm == 0, "warning_before_alarm")
	_check(room.resident.ai.current == &"warn", "warning_score")
	var before: float = state.volume_ratio
	await _wait(230)
	_check(room.guard.alarm > 0 and state.volume_ratio < before, "evict_then_call")
	before = state.volume_ratio
	await _wait(170)
	_check(room.guard.people[0].state == "alert" and state.volume_ratio < before, "guard_contact")
	var guard = room.guard.people[0].body
	_check(guard.ai.current == &"Alert" and room.resident.ai.current == &"shelter", "independent_choices")
	var alarm := room.guard.alarm
	room.guard.alarm = 1.0
	_check(guard.ai.evaluate() == &"Alert" and room.guard.alarm == 1.0, "preview_keeps_alarm")
	room.guard.alarm = alarm
	for strike in 4:
		island.camera.arrive(state.body.body_center(), guard.global_position)
		await _wait(3)
		var event := InputEventAction.new()
		event.action = &"water_whip"
		event.pressed = true
		root.push_input(event, true)
		await _wait(28)
	_check(guard.rest > 0, "counterattack")
	await _place(Vector3(3.8, 0.68, 0))
	await _wait(580)
	_check(room.guard.alarm == 0 and room.reaction == Croft.Reaction.CALM, "local_reset")
	await _wait(150)
	room.resident.water_hit(1, Vector3.FORWARD)
	_check(room.reaction == Croft.Reaction.FLEE and room.guard.alarm == 0, "attack_starts_flight")
	await _wait(130)
	_check(room.guard.alarm > 0 and room.guard.people[0].state != "alert", "search_without_wall_sight")
