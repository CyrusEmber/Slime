extends SceneTree


func _initialize() -> void:
	var driver := Batch.new()
	set_meta(&"batch_driver", driver)
	driver.start.call_deferred(self)


# Keep the driver outside the tree script so each fixture gets new members.
class Batch:
	const NEXT_STOP := {
		"test_action_motion": ["test_outpost", "test_guard_contact"],
		"test_outpost": ["test_guard_contact"],
		"test_guard_contact": ["test_mill_foraging"],
		"test_mill_foraging": ["test_mill_neighbors"],
		"test_mill_neighbors": ["test_mill_croft"],
		"test_settlement_life": ["test_valley_crafts"],
		"test_valley_crafts": ["test_homestead"],
		"test_space_slime": ["test_bridge_camera"],
		"test_bridge_camera": ["test_tunnel_camera"],
		"test_tunnel_camera": ["test_tunnel_side"],
		"test_tunnel_side": ["test_primitive_guard"],
		"test_fire_damage": ["test_fire_form"],
		"test_fire_form": ["test_oil_digestion"],
		"test_water_evolution": ["test_water_combat"],
		"test_ground_motion": ["test_chia_gel"],
		"test_meadow_animals": ["test_nursery_ride"],
		"test_nursery_ride": ["test_nursery_wake"],
		"test_nursery_wake": ["test_nursery_mat"],
		"test_wildlife_encounters": ["test_space_bag"],
		"test_phase_three_loop": ["test_slime_interactions"],
		"test_pounce": ["test_nursery"],
		"test_form_station": ["test_home_berry_care"],
		"test_survival_transactions": ["test_vegetation_contact"],
		"test_vegetation_contact": ["test_foraging"],
		"test_meadow_hunt": ["test_build_menu"],
		"test_valley_play": ["test_companion_outing"],
		"test_driftwood": ["test_mainland_dragon"],
		"test_mainland_dragon": ["test_phase_three"],
		"test_valley_travel": ["test_campfire_dinner"],
		"test_campfire_dinner": ["test_region_jobs"],
	}

	var tree: SceneTree
	var keep: Array[Node]
	var cases := OS.get_cmdline_user_args()
	var index := 0
	var started: int
	var probes := {}
	var den_frame: int

	func start(main: SceneTree) -> void:
		tree = main
		if cases[0].begins_with("--play-cache="):
			tree.set_meta(&"play_cache_folder", cases[0].trim_prefix("--play-cache="))
			cases.remove_at(0)
		keep = tree.root.get_children(true)
		_next()

	func _next() -> void:
		started = Time.get_ticks_msec()
		var script := load("res://tests/%s.gd" % cases[index]) as GDScript
		if not script or not script.can_instantiate():
			tree.quit(1)
			return
		tree.set_script(script)
		if tree.has_method("_prepare_den"):
			_run_probe()
			return
		tree.set("batch_finished", _finish.bind(index))
		tree.call("_initialize")

	func _run_probe() -> void:
		if probes.is_empty():
			await tree.call("_prepare_den")
			den_frame = Engine.get_physics_frames()
		probes[cases[index]] = true
		var passed = await tree.call("_probe", tree.current_scene)
		if passed == true and Engine.get_physics_frames() == den_frame and index + 1 < cases.size():
			var following := cases[index + 1]
			if not probes.has(following) and following in [
					"test_background_simulation", "test_wildlife", "test_world_surface_play"]:
				# No deferred calls here. All probes see exactly the same physics frame.
				_report(0)
				_next()
				return
		probes.clear()
		_finish.call_deferred(0 if passed == true else 1, index)

	func _finish(code: int, expected: int) -> void:
		if expected != index:
			tree.quit(1)
			return
		tree.paused = false
		if code == 0 and tree.current_scene and index + 1 < cases.size() \
				and cases[index + 1] in NEXT_STOP.get(cases[index], []):
			# Both combat stops take damage. The next stop immediately spawns a new body.
			if cases[index] in ["test_outpost", "test_guard_contact"]:
				var course: Node3D = tree.current_scene.get_node("Islet").course
				course.player_state.volume_ratio = course.colony.settings.player_start_volume
				course.player_state.water_learned = false
			_report(code)
			_next()
			return
		var fixture = tree.get_meta(&"play_fixture") if tree.has_meta(&"play_fixture") else null
		var end := Time.get_ticks_usec()
		tree.current_scene = null
		for child in tree.root.get_children(true):
			if is_instance_valid(child) and child not in keep:
				child.free()
		if fixture:
			fixture.finish_scene(end)
		tree.set_script(null)
		if index + 1 < cases.size():
			# Drain deferred frees and clear just-pressed input before the next fixture.
			for action in InputMap.get_actions():
				if Input.is_action_pressed(action):
					Input.action_release(action)
			await tree.process_frame
			await tree.process_frame
		_report(code)
		if index == cases.size():
			tree.quit()
		else:
			_next.call_deferred()

	func _report(code: int) -> void:
		print("SLIME_CASE ", cases[index], " ", code, " ", Time.get_ticks_msec() - started)
		index += 1
