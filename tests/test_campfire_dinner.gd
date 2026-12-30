extends "res://tests/test_phase_three.gd"


class ContestedMeal extends "res://scripts/slime_forms/oil_reaction.gd":
	var contender: Callable

	func can_eat() -> bool:
		var allowed := super.can_eat()
		if allowed and contender.is_valid():
			var claim := contender
			contender = Callable()
			claim.call()
		return allowed


func _toggle() -> void:
	Input.action_press("campfire_toggle")
	await _ticks(3)
	Input.action_release("campfire_toggle")
	await _ticks(2)


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		var review := preload("res://scenes/pcg_test.tscn").instantiate()
		root.add_child(review)
		_check("review", review.find_child("Campfire", true, false) == null)
		review.queue_free()
		await process_frame
	var entry := current_scene if current_scene else _start_play()
	entry.get_node("Islet").camera.reset_orbit()
	await _ticks(45)
	var island := entry.get_node("Islet")
	var route: Node3D = island.course
	var family: Node3D = route.colony
	var fire: Node3D = family.campfire
	var state: Node3D = route.player_state
	var oil: RefCounted = route.resources.oil_reaction
	var site := fire.global_position
	var up := Vector3.UP * 0.46
	var edge: Vector3 = fire.safe_edge + up
	var seat: Vector3 = fire.warming + up
	_check("cold", not fire.lit and not fire.built and not fire.contact_local(site + up, 0.5).is_finite())
	_check("binding", InputMap.action_get_events("campfire_toggle").is_empty() and InputMap.action_get_events("cargo_collect")[0].physical_keycode == KEY_E)
	var fruit: Vector3 = route.origin + route._vector(route.catalog.habitats.oil_fruit.anchors[0])
	var path := [family._den, fire.safe_edge, fruit, fire.dinner, fire.warming, fire.escape]
	var clear := true
	for i in range(1, path.size()):
		for j in 11:
			var at: Vector3 = path[i - 1].lerp(path[i], j / 10.0)
			clear = clear and absf(island.height_at(at.x, at.z) - site.y) < 0.08
		var query := PhysicsRayQueryParameters3D.create(path[i - 1] + up, path[i] + up)
		query.collision_mask = state.body.body_collision_mask()
		query.exclude = [state.body.body_rid()]
		var hit := fire.get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			print("Approach segment ", i, " hit ", hit.collider, " at ", hit.position)
			clear = false
	_check("walkable", clear)
	state.spawn("primitive", edge)
	await _ticks(20)
	_check("quiet_campfire", fire.in_reach(edge) and not fire.built and not family._view._hint.visible)
	if "--capture" in OS.get_cmdline_user_args():
		route.camera.set_physics_process(false)
		route.camera.set_process(false)
		route.camera.look_at_from_position(site + Vector3(2.4, 2.5, 3.6), site + Vector3(0.3, 0.3, -0.45))
		await _ticks(10)
		await _shot("campfire_cold")
	await _toggle()
	_check("light", fire.lit and fire.built and fire._spark.visible and not family._view._hint.visible)
	_check("warm_only", fire.warm_at(seat) and not fire.contact_local(seat, 0.53).is_finite())
	_check("surface", fire.contact_local(site + up + Vector3.LEFT * 0.73, 0.5).is_finite()
			and not fire.contact_local(site + up + Vector3.LEFT * 0.73, 0.4).is_finite())
	var crossed := false
	var safe := true
	for i in 50:
		await physics_frame
		if not crossed and fire.contact_local(seat, 0.53).is_finite():
			crossed = true
			await _shot("campfire_spark")
		safe = safe and not fire.contact_local(edge, 0.65).is_finite() and not fire.contact_local(fire.dinner + up, 0.53).is_finite()
	_check("spark", crossed and safe)
	await _toggle()
	_check("extinguish", not fire.lit and not fire._spark.visible and not family._view._hint.visible)
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.SOLID_WORLD
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.06, 1.5, 1.0)
	collider.shape = box
	wall.add_child(collider)
	wall.position = site + Vector3(0.5, 0.75, 0)
	entry.add_child(wall)
	await _toggle()
	var stopped := true
	for i in 45:
		await physics_frame
		stopped = stopped and not fire.contact_local(seat, 0.53).is_finite()
	_check("blocked", stopped and fire._blocked)
	wall.queue_free()
	await _toggle()
	_check("meal", oil.start_meal())
	await _ticks(10)
	var elapsed: float = oil.elapsed
	paused = true
	await _ticks(5)
	_check("pause", elapsed > 0 and oil.elapsed == elapsed)
	paused = false
	await _ticks(ceili(oil.settings.film_onset_s * Engine.physics_ticks_per_second))
	_check("no_contact", oil.exposed() and not oil.burning)
	await _toggle()
	state.spawn("primitive", site + up)
	await _ticks(6)
	_check("late_ignition", oil.burning and oil.contact_local.length() > 0.1)
	await _toggle()
	var volume: float = state.volume_ratio
	await _ticks(ceili(oil.settings.burn_s * Engine.physics_ticks_per_second) + 15)
	_check("burnout", not fire.lit and oil.scorched and not oil.burning
			and is_equal_approx(state.volume_ratio, volume - 4 * oil.settings.loss_per_tick))
	await _home_dinner(route, edge)
	_case_done(0 if _passed else 1)


func _until(label: String, condition: Callable, seconds: float) -> bool:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		if condition.call():
			_check(label, true)
			return true
		await physics_frame
	_check(label, false)
	return false


func _home_dinner(route: Node3D, edge: Vector3) -> void:
	var family: Node3D = route.colony
	var fire: Node3D = family.campfire
	var state: Node3D = route.player_state
	var bag: Node3D = route.resources
	state.spawn("primitive", edge)
	await _ticks(12)
	_check("resize_parent", state.resize(family.settings.initial_limit))
	await _ticks(12)
	for i in 3:
		await _press(&"core_interact")
	if not await _until("split_home", func(): return family.home != null, 1):
		return
	var home: Node3D = family.home
	var oil: RefCounted = home.oil_reaction
	_check("clean_child", oil != bag.oil_reaction and oil.can_eat() and not oil.scorched)
	home.grow(family.settings.initial_limit - home.volume)
	await _toggle()
	if not await _until("ordinary_visit", func(): return family._warmed, 18):
		return
	_check("cooldown", family.visit_cooldown > 29 and oil.can_eat() and not oil.scorched)
	await _ticks(8)
	_check("routine", family.visit_cooldown > 0 and not family.can_visit())
	var plot: RefCounted = family._plot
	var units: Array = plot.items.duplicate()
	family.visit_cooldown = 0.0
	if not await _until("claimed_pair", func(): return family.dinner_cargo.size() == 2, 22):
		return
	_check("private_cargo", units == family.dinner_cargo and units.all(func(item): return item not in bag.loose))
	_check("return_all_or_none", not bag.return_dinner([units[0], units[0]], family)
			and not bag.return_dinner([units[0], null], family) and not bag.return_dinner(units, family.home)
			and units == family.dinner_cargo and units.all(func(item): return item not in bag.loose))
	state.spawn("primitive", family.foraging.bush + Vector3.UP * 0.6)
	if not await _until("served_pair", func(): return family.leftovers.size() == 2, 15):
		return
	_check("same_units", units == family.leftovers and units.all(func(item): return bag.loose.count(item) == 1))
	if not await _until("absence_timeout", func(): return family.visit_cooldown > 0, 5):
		return
	_check("untouched", oil.can_eat() and family.leftovers == units)
	state.spawn("primitive", edge)
	await _ticks(15)
	family.visit_cooldown = 0.0
	if not await _until("presentation", func(): return family._serving != null, 15):
		return
	_check("player_first", bag.collect_item(units[0]))
	await _ticks(4)
	_check("interrupted", oil.can_eat() and family.leftovers == [units[1]] and family.visit_cooldown > 0)
	family.visit_cooldown = 0.0
	if not await _until("home_meal", func(): return oil.digesting, 12):
		return
	_check("single_meal", family.leftovers.is_empty() and bag.carried.has(units[0]) and not oil.exposed())
	var full: float = home.volume
	var sounds := []
	var record := func(node): sounds.append(node.get_meta(&"cue", ""))
	family.child_entered_tree.connect(record)
	if not await _until("unattended_ignition", func(): return oil.burning, 13):
		return
	_check("child_fire_sound", home.blaze.playing)
	_check("intervention", oil.elapsed >= oil.settings.film_onset_s + oil.settings.intervention_s
			and oil.contact_local.length() > 0.4 and fire.warm_at(home.position))
	var start := home.position.distance_to(fire.global_position)
	await physics_frame
	_check("escape_next_tick", home.position.distance_to(fire.global_position) > start)
	await _until("reunion", func(): return family.reunion > 0, 5)
	_check("scorch", oil.scorched and not oil.burning and home.adult and family._home_grown()
			and is_equal_approx(home.volume, full - 4 * oil.settings.loss_per_tick))
	var distance := home.position.distance_to(edge)
	await _ticks(50)
	_check("child_burnout_sound", not home.blaze.playing and sounds.count("companion_hurt") == 4)
	family.child_entered_tree.disconnect(record)
	_check("approach_parent", home.position.distance_to(edge) < distance)
	await _until("resume", func(): return family.reunion <= 0 and oil.can_eat(), 10)
	if not await _until("regrown", func(): return plot.items.size() == 2, 20):
		return
	family.visit_cooldown = 0.0
	if not await _until("second_trip", func(): return family.dinner_cargo.size() == 2, 20):
		return
	var dropped: Array = family.dinner_cargo.duplicate()
	var direction: Vector3 = (fire.dinner - home.position).normalized()
	var wall := route.add_box("BlockOil", home.position + direction * 0.4,
			Vector3(0.3, 1.0, 0.3), Color.WHITE) as StaticBody3D
	await _ticks(5)
	_check("dropped_once", family.dinner_cargo.is_empty() and family.foraging._retry > 0
			and dropped.all(func(item): return bag.loose.count(item) == 1 and not item.freeze))
	wall.queue_free()
	plot.wait = 0.02
	await _ticks(8)
	_check("retry", not family.can_visit() and family.dinner_cargo.is_empty())
	var before: float = home.volume
	if not await _until("second_film", func(): return oil.exposed(), 30):
		return
	_check("restore", home.volume > before and home.volume <= full and family.leftovers.size() == 1)
	await _toggle()
	await _ticks(ceili(oil.settings.digestion_s * Engine.physics_ticks_per_second))
	_check("prevented", not fire.lit and oil.can_eat() and oil.burn_elapsed == 0.0)
	if family.leftovers.size() == 1:
		var extra: RigidBody3D = family.leftovers.front()
		_check("pickup_leftover", bag.collect_item(extra) and not bag.collect_item(extra))
		await _ticks(3)
		_check("cleared", family.leftovers.is_empty())
	_contested_dinner(family, bag)


func _contested_dinner(family: Node3D, bag: Node3D) -> void:
	var home: Node3D = family.home
	var original: RefCounted = home.oil_reaction
	var oil := ContestedMeal.new(original.settings)
	home.oil_reaction = oil
	oil.elapsed = 8.0
	oil.burn_elapsed = 0.75
	var previous: float = home.volume
	var growth: float = family.catalog.items.oil_fruit.nutrition / 100.0
	home.grow(-2.0 * growth)
	var before: float = home.volume
	var winner := []
	var served := []
	for i in 3:
		var serving: RigidBody3D = bag.add_item("oil_fruit", family.campfire.dinner)
		serving.freeze = true
		family.leftovers.append(serving)
	var first: RigidBody3D = family.leftovers[0]
	var second: RigidBody3D = family.leftovers[1]
	var last: RigidBody3D = family.leftovers[2]
	var on_meal := func(item):
		served.append(item)
		_check("published_after_effects", item == second and item not in bag.loose
				and family.leftovers == [last] and oil.digesting and oil.elapsed == 0.0
				and is_equal_approx(home.volume, before + growth) and family.visit == family.Visit.DIGEST)
		family._present(0.0)
		_check("reentrant_claim_rejected", not bag.collect_item(item) and not bag.consume_loose(item))
	family.meal_eaten.connect(on_meal)
	oil.contender = func():
		_check("winner_after_precheck", bag.pack_loose(first, winner, 1))
		family._present(0.0)
	family.visit = family.Visit.PRESENT
	family._present(0.0)
	_check("lost_meal_no_effect", winner == [first] and not oil.digesting and oil.elapsed == 8.0
			and oil.burn_elapsed == 0.75 and home.volume == before and served.is_empty()
			and family.leftovers == [first, second, last] and bag.is_loose(second) and bag.is_loose(last))
	# The normal colony step removes the prior winner before the next turn.
	family.leftovers.erase(first)
	family.visit = family.Visit.PRESENT
	family._present(0.0)
	_check("one_serving_one_effect", served == [second] and family.leftovers == [last]
			and is_equal_approx(home.volume, before + growth) and bag.is_loose(last))
	family.meal_eaten.disconnect(on_meal)
	family._end_visit()
	family.leftovers.clear()
	_check("remaining_serving", bag.consume_loose(last))
	first.queue_free()
	home.grow(previous - home.volume)
	home.oil_reaction = original
