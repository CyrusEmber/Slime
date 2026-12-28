extends "res://tests/test_phase_three.gd"

const Cap := preload("res://scripts/slime_forms/practice_cap.gd")


func _attack(action: StringName) -> void:
	if DisplayServer.get_name() == "headless":
		var event := InputEventAction.new()
		event.action = action
		event.pressed = true
		root.push_input(event, true)
	else:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT if action == &"water_whip" else MOUSE_BUTTON_RIGHT
		click.pressed = true
		root.push_input(click, true)
		click.pressed = false
		root.push_input(click, true)
	await _ticks(2)


func _run() -> void:
	if current_scene:
		var course: Node3D = current_scene.get_node("Islet").course
		_check("unload_gel", course.resources.exchange_space_item(0, 0)
				and course.resources.consume_carried("gel", 1))
		course.player_state.volume_ratio = course.colony.settings.player_start_volume
	var entry := _start_at_den(current_scene)
	await _ticks(5)
	var island := entry.get_node("Islet")
	var route: Node3D = island.course
	# Keep desktop mouse motion out of the fixed lane while replaying button events.
	route.camera.set_process_input(false)
	route.camera.reset_orbit()
	var combat := route.get_node("WaterCombat")
	var state: Node3D = route.player_state
	state.water_learned = true
	state.spawn("water", state.checkpoint)
	var caps := combat.get_children().filter(func(item): return item is Cap)
	var cap: Area3D = caps.front()
	var base := cap.global_position
	await _ticks(45)
	for button in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		var click := InputEventMouseButton.new()
		click.button_index = button
		click.pressed = true
		var action := &"water_whip" if button == MOUSE_BUTTON_LEFT else &"water_marble"
		_check(String(action), click.is_action_pressed(action))
	_check("water_input", not state.body.has_node("Slime/Interaction"))
	await _shot("combat_start")
	# Face the first cap from outside whip reach, then close the gap.
	state.spawn("water", base + Vector3(0, 0.54, 3.75))
	await _ticks(52)
	await _attack(&"water_whip")
	await _ticks(30)
	_check("short_reach", cap.health == 4)
	await _attack(&"water_marble")
	await _ticks(12)
	_check("travel", cap.health == 4 and combat._marbles.size() == 1)
	await _shot("marble")
	await _attack(&"water_marble")
	await _ticks(22)
	_check("marble_once", cap.health == 3 and caps.back().health == 4 and combat._marbles.is_empty())
	state.spawn("water", base + Vector3(0, 0.54, 1.8))
	await _ticks(48)
	await _attack(&"water_whip")
	await _ticks(7)
	await _shot("whip")
	await _ticks(6)
	await _shot("whip_hit")
	await _ticks(15)
	_check("whip_once", cap.health == 1 and not combat._swing)
	await _attack(&"water_marble")
	await _ticks(25)
	_check("flattened", cap.health == 0)
	await _ticks(130)
	_check("regrown", cap.health == 4 and cap.collision_layer == PhysicsLayers.TARGET)
	_check("no_cost", is_equal_approx(state.volume_ratio, 0.8) and route.resources.carried.is_empty())
	# A solid obstacle must block both actions even if the cap is in range.
	var obstacle := route.add_box("TestWall", base + Vector3(0, 0.6, 0.9),
			Vector3(3, 1.2, 0.15), Color.WHITE) as StaticBody3D
	obstacle.set_meta(&"surface_material", &"wood")
	var wall_cues := []
	route.get_node("CourseAudio/Impacts").child_entered_tree.connect(func(node: Node):
		wall_cues.append(node.get_meta(&"cue", ""))
	)
	await _ticks(4)
	for action in [&"water_whip", &"water_marble"]:
		wall_cues.clear()
		await _attack(action)
		await _ticks(32)
		_check("blocked_" + String(action), cap.health == 4 and combat._marbles.is_empty())
		_check("wall_audio_" + String(action), wall_cues.count("water_hit") == 1
				and wall_cues.count("impact_wood") == 1)
	obstacle.queue_free()
	await _ticks(4)
	await _gm_action("stone")
	await _attack(&"water_marble")
	_check("stone_locked", state.form_id == "stone" and combat._marbles.is_empty())
	state.spawn("water", state.checkpoint)
	await _ticks(45)
	await _key(KEY_TAB)
	var bag_open: bool = route.get_node("InventoryHUD/InventoryMenu").visible and not paused
	var click := InputEventAction.new()
	click.action = &"water_whip"
	click.pressed = true
	root.push_input(click, true)
	await _key(KEY_TAB)
	await _ticks(3)
	_check("inventory_blocks_attack", bag_open and not paused and not combat._swing)
	state.resize(1.2)
	await _ticks(35)
	await _press(&"core_interact")
	await _press(&"core_interact")
	await _attack(&"water_whip")
	_check("preview_locked", route.colony.preview and not combat._swing)
	await _press(&"split_later")
	var middle := base.lerp(caps.back().global_position, 0.5)
	state.spawn("water", middle + Vector3(0, 0.56, 1.55))
	await _ticks(50)
	await _attack(&"water_whip")
	await _ticks(16)
	await _shot("sweep")
	await _ticks(12)
	_check("both_caps", cap.health == 2 and caps.back().health == 2)
	await _shot("sweep_pair")
	state.spawn("water", state.checkpoint)
	await _ticks(40)
	await _press(&"core_interact")
	await _press(&"core_interact")
	await _ticks(75)
	var home: Node3D = route.colony.home
	if not is_instance_valid(home):
		_check("rescue_companion", false)
		_case_done(1)
		return
	# Match the campfire dinner fixture. A newborn stays in the nursery
	# and its rinse area sits below the horizontal marble path.
	home.grow(route.colony.settings.initial_limit - home.volume)
	_check("adult_diner", home.adult)
	var oil: RefCounted = home.oil_reaction
	for action in [&"water_whip", &"water_marble"]:
		oil.reset()
		oil.start_meal()
		oil.step(oil.settings.film_onset_s)
		state.spawn("water", home.global_position + Vector3(0, 0.2, 1.45))
		await _ticks(30)
		var before: float = home.volume
		_check("ignite_" + String(action), oil.ignite(Vector3.UP))
		if action == &"water_marble":
			_check("rescue_marble_aim", combat._view.aim.on_target)
		await _attack(action)
		await _ticks(33)
		_check("rescue_" + String(action), not oil.burning and not oil.exposed() and home.volume == before
				and oil.digesting and not oil.ignite(Vector3.UP) and combat._rinse_target.collision_layer == PhysicsLayers.NONE)
	oil.reset()
	oil.start_meal()
	oil.step(oil.settings.film_onset_s)
	state.spawn("water", home.global_position + Vector3(0, 0.2, 1.45))
	await _ticks(30)
	_check("exposed", oil.exposed())
	_check("prevent_ignition_aim", combat._view.aim.on_target)
	await _attack(&"water_marble")
	await _ticks(33)
	_check("rinse_before_ignition", oil.digesting and not oil.exposed() and not oil.ignite(Vector3.UP))
	_case_done(0 if _passed else 1)
