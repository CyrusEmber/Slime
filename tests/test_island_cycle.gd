extends "res://tests/test_phase_two_kiln.gd"


func _run() -> void:
	var island := preload("res://tests/shore_fixture.gd").new()
	root.add_child(island)
	current_scene = island
	await _ticks(5)
	if not island.has_node("PlaygroundTools") or not is_instance_valid(island.weather):
		push_error("Shore weather and playground tools must initialize without a PCG plan.")
		quit(1)
		return
	await _key(KEY_9)
	var course: Node3D = island.course
	if not course.active or island.height_at(course.origin.x, course.origin.z) <= 0.0:
		quit(1)
		return
	var origin: Vector3 = course.origin
	if "--capture" in OS.get_cmdline_user_args():
		await _ticks(45)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://screenshots/islet/west_play.png")
	await _key(KEY_Z)
	var slime := course.player.get_node("Slime") as SoftBody3D
	var mobility: bool = slime.anchor_crawl_enabled and course.has_node("TunnelRoof")
	mobility = mobility and course.has_node("UphillRamp") and course.has_node("Step")
	mobility = mobility and course.get_node_or_null("Box") is RigidBody3D
	await _key(KEY_Z)
	mobility = mobility and not slime.anchor_crawl_enabled
	print("PASS_island_mobility=", mobility)
	var cycle := await _kiln_trip(course, origin)
	var state: Node3D = course.player_state
	await _key(KEY_TAB)
	var inventory: bool = not paused and course.get_node("InventoryHUD/InventoryMenu").visible
	inventory = inventory and not slime.anchor_crawl_enabled
	await _key(KEY_TAB)
	if paused:
		quit(1)
		return
	await _key(KEY_0)
	await _ticks(135)
	var damage: bool = state.volume_ratio < 1.0
	var low_energy: float = state.volume_ratio
	await _move(&"move_left", func() -> bool:
		return course.player.body_center().x < origin.x - 1.2, 100)
	# Let the soft body settle after the drop and lateral movement before growing.
	await _ticks(12)
	await _press(&"cargo_eat")
	var healed: bool = state.volume_ratio > low_energy
	var lane: float = course.wall.position.x
	await _move(&"move_left", func() -> bool:
		return course.player.body_center().x < lane + 0.08, 180)
	await _ticks(12)
	await _press(&"switch_form")
	var stone: bool = state.form_id == "stone" and island.camera._target == course.player
	var broken := await _move(&"move_forward", func() -> bool:
		return not is_instance_valid(course.wall), 300)
	var seabed := await _move(&"move_forward", func() -> bool:
		return course._visited_lake_bottom, 900)
	await _press(&"switch_form")
	var rock: bool = state.form_id == "rock"
	await _press(&"switch_form")
	await _ticks(180)
	var water: bool = state.form_id == "water" and course._visited_lake_surface
	await _key(KEY_9)
	await _ticks(40)
	var returned: bool = course.player.body_center().distance_to(state.checkpoint) < 0.65
	var retained: bool = course.resources.inventory_summary().counts.has("fired_shell")
	print("PASS_island_kiln=", returned and cycle and course._exited_slot and inventory and retained)
	print("PASS_island_fall=", damage and healed)
	print("PASS_island_ram=", stone and broken)
	print("PASS_island_sea=", seabed and rock and water)
	print("end=", course.player.body_center(), " stone=", stone, " seabed=", seabed,
			" rock=", rock, " water=", water, " energy=", state.volume_ratio)
	var passed: bool = returned and mobility and cycle and course._exited_slot and inventory and retained and damage and healed
	quit(0 if passed and stone and broken and seabed and rock and water else 1)


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event, true)
	await process_frame
	await process_frame
