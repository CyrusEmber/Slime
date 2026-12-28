extends "res://tests/test_island_cycle.gd"

var _passed := true


func _gm_action(button_name: String) -> void:
	var menu := current_scene.get_node("Islet/WestTerrace/SlimePhysics")
	await _key(KEY_F3)
	var button := menu.find_child(button_name, true, false) as Button
	_check("gm_" + button_name, button.is_visible_in_tree() and not button.disabled)
	if button.is_visible_in_tree() and not button.disabled:
		button.pressed.emit()
	await _key(KEY_F3)
	await _ticks(4)


func _check(label: String, result: bool) -> void:
	print("PASS_", label, "=", result)
	_passed = _passed and result


func _check_brains(label: String, actors: Array) -> void:
	var boards := []
	var instances := []
	var updates := []
	var record := func(_status: int, actor: Node): updates.append(actor)
	var tree: BehaviorTree = actors[0].brain.behavior_tree
	for actor in actors:
		var brain: BTPlayer = actor.brain
		var instance := brain.get_bt_instance()
		_check(label + "_manual", brain.update_mode == BTPlayer.MANUAL
				and brain.behavior_tree == tree and instance.get_agent() == actor
				and instance.get_last_status() == BTTask.SUCCESS)
		_check(label + "_private", not boards.has(brain.blackboard) and not instances.has(instance))
		boards.append(brain.blackboard)
		instances.append(instance)
		brain.updated.connect(record.bind(actor))
	await physics_frame
	for actor in actors:
		actor.brain.updated.disconnect(record.bind(actor))
		_check(label + "_one_update_" + actor.name, updates.count(actor) == 1)


func _shot(label: String) -> void:
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var folder := "res://screenshots/islet/"
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--round="):
				folder += arg.trim_prefix("--round=").validate_filename() + "/"
				_check("capture_dir", DirAccess.make_dir_recursive_absolute(folder) == OK)
		_check(label, image.save_png(folder + "phase3_" + label + ".png") == OK)


## The kingdom map starts at the gate. These scenarios exercise the den,
## its crawl slot and the routes that begin at the original home checkpoint.
func _start_at_den(entry: Node = null, form := "") -> Node:
	if not entry:
		entry = _start_play()
	var course: Node3D = entry.get_node("Islet").course
	var player: Node3D = course.player_state
	player.checkpoint = course.origin + course._vector(course._den.spawn)
	player.spawn(form if form else player.form_id, player.checkpoint)
	return entry


func _start_nursery() -> Node3D:
	if current_scene:
		var course: Node3D = current_scene.get_node("Islet").course
		var family: Node3D = course.colony
		# Ride and wake end with three children and no placed furniture.
		# Replace just their play group so the next test still checks every birth.
		if not family.residents.is_empty():
			_check("nursery_handoff", family.residents.size() == 3 and family.garden.sites.placed.is_empty())
			family.nursery.free()
			family.nursery = preload("res://scripts/slime_forms/nursery.gd").new()
			family.add_child(family.nursery)
			family.home = null
			for child in family.residents:
				child.free()
			family.residents.clear()
			family.mature = false
			family.resources.settings.maximum_volume = family._split_volume()
			family.resources.capacity_changed.emit()
		course.player_state.volume_ratio = family.settings.player_start_volume
	return _start_at_den(current_scene).get_node("Islet").course


func _run() -> void:
	var entry := _start_at_den(current_scene)
	await _ticks(5)
	var island := entry.get_node("Islet")
	var route: Node3D = island.course
	var family: Node3D = route.colony
	if family == null:
		_case_done(1)
		return
	var origin: Vector3 = route.origin
	var state: Node3D = route.player_state
	var bag: Node3D = route.resources
	await _ticks(40)
	_check("primitive_start", state.form_id == "primitive" and family.at_den()
			and not state.water_learned and not family._view._hint.visible)
	var bar: ProgressBar = route.get_node("InventoryHUD/EnergyBar")
	_check("starting_volume", state.volume_ratio == 0.8 and bar.value == 80 and bar.max_value == 100)
	_check_soft_response(state, "start", 1.17)
	for id in state.profiles:
		var base: Dictionary = state.Profiles.load_form(id)
		var radius: float = state.profiles[id].body.radius_m
		_check("body_scale_" + id, is_equal_approx(pow(radius / base.body.radius_m, 3), 0.5))
	_check("no_controls_card", not family.hud.has_node("TopLeft/Controls"))
	await _shot("start")
	state.water_learned = true
	await _ticks(3)
	_check("learned_primitive_no_guidance", state.form_id == "primitive"
			and family._hint().is_empty() and not family._view._hint.visible)
	state.spawn("water", state.checkpoint)
	await _ticks(40)
	await _press(&"core_interact")
	_check("needs_growth", not family.mature and not family.preview)
	# The kiln and berry routes use camera-relative input against world axes.
	route.camera.reset_orbit()
	_check("kiln_trip", await _kiln_trip(route, origin))
	await _press(&"cargo_eat")
	_check("shell_not_food", bag.inventory_summary().counts.has("fired_shell") and state.volume_ratio == 0.8)
	# Isolate the core and feeding checks from minor differences in driving the soft body.
	state.spawn("water", state.checkpoint)
	await _ticks(35)
	await _press(&"bowl_interact")
	_check("install", family.bowl_ready and bag.carried.is_empty())
	for kind in ["water", "stone", "clay"]:
		bag.add_item(kind, route.player.body_center() + Vector3.FORWARD * 0.6)
		var collected: bool = bag.collect_nearest()
		_check(kind + "_material", collected and not bag.eat_resource() and state.volume_ratio == 0.8
				and bag.consume_carried(kind, 1))
	await _forage(route)
	for i in 2:
		await _press(&"cargo_eat")
		await _ticks(28)
	_check("first_limit", is_equal_approx(state.volume_ratio, 1.0))
	_check_soft_response(state, "standard", 1.0)
	var before: int = bag.carried.size()
	await _press(&"cargo_eat")
	_check("cap_no_waste", bag.carried.size() == before and before > 0)
	await _press(&"core_interact")
	_check("breakthrough", family.mature and is_equal_approx(state.volume_ratio, 1.0)
			and bag.settings.maximum_volume == 1.8 and bar.max_value == 180)
	await _press(&"core_interact")
	_check("preview", family.preview)
	await _shot("preview")
	await _press(&"split_later")
	_check("later", not family.preview and family.home == null and is_equal_approx(state.volume_ratio, 1.0))
	await _press(&"core_interact")
	await _press(&"core_interact")
	_check("born_at_den", is_instance_valid(family.home) and family.home.position.distance_to(state.checkpoint) < 1.0)
	await _ticks(90)
	if not is_instance_valid(family.home):
		_case_done(1)
		return
	_check("home", family.residents.size() == 1 and is_equal_approx(state.volume_ratio + family.home.volume, 1.0))
	await _shot("birth")
	await _press(&"bowl_interact")
	await _ticks(80)
	_check("feed", not family.bowl_full and is_equal_approx(family.home.volume, 0.45)
			and is_equal_approx(state.volume_ratio, 0.65) and bag.carried.is_empty())
	await _press(&"core_interact")
	_check("reserve", not family.preview and family.residents.size() == 1)
	await _ticks(ceili(family.settings.regrow_seconds * Engine.physics_ticks_per_second))
	_check("no_repeat_split_goal", family._hint().is_empty())
	await _shot("after_tutorial")
	await _forage(route)
	for i in 3:
		await _press(&"cargo_eat")
		await _ticks(24)
	_check("optional_split", family._hint().is_empty())
	await _press(&"core_interact")
	_check("below_split_limit", is_equal_approx(state.volume_ratio, 0.95) and not family.preview
			and family._hint().contains("100"))
	for i in 2:
		bag.add_item("berry", route.player.body_center() + Vector3.FORWARD * 0.6)
		await _press(&"cargo_eat")
		await _ticks(24)
	await _press(&"core_interact")
	_check("second_home_preview", family.preview and family._hint().contains("2/3"))
	await _press(&"core_interact")
	await _ticks(59)
	if family.residents.size() != 2:
		_case_done(1)
		return
	var child := family.get_node("HomeSlime2")
	var resident := family.get_node("HomeSlime")
	await _check_brains("companions", [child, resident])
	var remaining: float = state.volume_ratio
	await _press(&"core_interact")
	_check("reserve_after_second", not family.preview and is_equal_approx(remaining, 0.8)
			and state.volume_ratio == remaining and child == family.residents[1] and resident == family.home)
	await _shot("family")
	await _gm_action("stone")
	await _ticks(35)
	_check("keep_roles", state.form_id == "stone" and child == family.residents[1] and resident == family.home)
	state.spawn("water", state.checkpoint)
	await _ticks(40)
	Input.action_press("crawl")
	var entering := await _move(&"move_forward", func() -> bool:
		return route.player.body_center().z < origin.z - 2.4, 900)
	_check("stay_at_den", entering and child.position.distance_to(family._den) < 4.0)
	await _shot("slot")
	var away := await _move(&"move_forward", func() -> bool:
		return route.player.body_center().z < origin.z - 4.75, 900)
	Input.action_release("crawl")
	await _ticks(40)
	_check("both_stay", away and child.position.distance_to(family._den) < 4.0
			and resident.position.distance_to(family._den) < 4.0)
	await _shot("gather")
	# The clay is left of the exit and the sunberries are on the right.
	for i in 4:
		await _press(&"cargo_collect")
		if bag.inventory_summary().counts.has("berry"):
			break
	_check("picked_food", bag.inventory_summary().counts.has("berry"))
	Input.action_press("crawl")
	var clear := await _move(&"move_back", func() -> bool:
		return route.player.body_center().z > origin.z + 1.2, 900)
	Input.action_release("crawl")
	var back := await _move(&"move_back", func() -> bool:
		return route.player.body_center().z > origin.z + 3.85, 220)
	await _ticks(30)
	await _press(&"bowl_interact")
	await _ticks(90)
	_check("home_again", clear and back and child.position.distance_to(family._den) < 4.0
			and is_equal_approx(resident.volume, 0.55))
	# Exercise the last partial meal, then try to feed the full resident again.
	resident.grow(family.settings.initial_limit - resident.volume - family.settings.growth_per_berry * 0.5)
	for i in 2:
		bag.add_item("berry", route.player.body_center() + Vector3.FORWARD * 0.6)
		_check("collect_meal", bag.collect_nearest())
	# The first resident just ate. The next berry goes to its sibling.
	_check("hungry_sibling", family.next_diner() == child)
	await _press(&"bowl_interact")
	await _ticks(120)
	_check("second_meal", is_equal_approx(child.volume, 0.45))
	await _press(&"bowl_interact")
	await _ticks(90)
	_check("grown", is_equal_approx(resident.volume, family.settings.initial_limit)
			and not family.bowl_full and family.next_diner() == child)
	child.grow(family.settings.initial_limit - child.volume)
	_check("adult_before_decision", child.adult)
	_check("no_adult_diner", family.next_diner() == null and family.all_grown())
	_check("only_eldest_works", not family.in_nursery(resident) and family.in_nursery(child))
	await _ticks(3)
	bag.add_item("berry", route.player.body_center() + Vector3.FORWARD * 0.6)
	_check("full_bowl_setup", bag.collect_nearest() and family._view._sign.text.contains("grown"))
	var berries: int = bag.inventory_summary().counts.get("berry", 0)
	await _press(&"bowl_interact")
	_check("grown_no_waste", berries > 0 and bag.inventory_summary().counts.get("berry", 0) == berries
			and not family.bowl_full)
	await _shot("grown")
	var held: Dictionary = bag.inventory_summary().counts
	for i in 5:
		bag.add_item("berry", route.player.body_center() + Vector3.FORWARD * 0.6)
		await _press(&"cargo_eat")
		await _ticks(20)
	_check("beyond_old_limit", state.volume_ratio > 1.2 and state.volume_ratio <= 1.8)
	_check_soft_response(state, "grown", 1.0 - (state.volume_ratio - 1.0) * 0.85)
	await _gm_action("stone")
	_check("carry_after_change", state.form_id == "stone" and held == bag.inventory_summary().counts)
	print("parent=", state.volume_ratio, " home=", resident.volume, " second=", child.volume)
	bag.take_damage(state.volume_ratio - 0.01)
	await _ticks(24)
	_check("last_point", is_equal_approx(state.volume_ratio, 0.01) and bar.value == 1
			and state.body.body_extent(Vector3.RIGHT) > 0.1
			and is_equal_approx(state.body_radius(state.form_id, 0.0), state.body_radius(state.form_id, 0.05)))
	bag.take_damage(0.01)
	await _ticks(40)
	_check("revive", family.at_den() and is_equal_approx(state.volume_ratio, 0.2)
			and bar.value == 20 and bar.max_value == 180)
	await _press(&"core_interact")
	_check("no_split_on_revive", not family.preview and family._hint().contains("100"))
	bag.add_item("berry", route.player.body_center() + Vector3.FORWARD * 0.6)
	await _press(&"cargo_eat")
	await _ticks(28)
	_check("recover_after_revive", is_equal_approx(state.volume_ratio, 0.3) and bar.value == 30)
	_case_done(0 if _passed else 1)


func _check_soft_response(state: Node3D, label: String, factor: float) -> void:
	var cage: Node = state.body.get_node("Slime")
	var base: Dictionary = state.Profiles.load_form(state.form_id)
	var rebound: float = base.body.landing_restitution
	if label == "standard":
		_check("standard_landing", is_equal_approx(cage.landing_restitution, rebound) and cage.belly_load == 0.0)
		_check("standard_motion", cage.ground_motion == state.volume_motion.standard)
	elif label == "start":
		_check("small_rebound", cage.landing_restitution > rebound and cage.belly_load == 0.0)
		_check("small_motion", cage.ground_motion.start > 1.0 and cage.ground_motion.turn > 1.0
				and cage.ground_motion.brake > 1.0 and cage.ground_motion.speed == 1.0)
	else:
		_check("large_spread", cage.landing_restitution < rebound and cage.belly_load > 0.0)
		_check("large_motion", cage.ground_motion.start < 1.0 and cage.ground_motion.turn < 1.0
				and cage.ground_motion.brake < 1.0 and cage.ground_motion.speed > 1.0)
	_check("soft_response_" + label, is_equal_approx(cage.linear_stiffness, base.body.linear_stiffness * factor)
			and is_equal_approx(cage.sway_frequency_scale, sqrt(factor))
			and is_equal_approx(state.profiles[state.form_id].body.linear_stiffness, base.body.linear_stiffness))


func _forage(route: Node3D) -> void:
	var state: Node3D = route.player_state
	state.spawn("water", route.origin + Vector3(0.96, 0.55, -4.86))
	await _ticks(28)
	for i in 3:
		await _press(&"cargo_collect")
	_check("harvest", route.resources.inventory_summary().counts.get("berry", 0) == 3)
	state.spawn("water", state.checkpoint)
	await _ticks(38)
