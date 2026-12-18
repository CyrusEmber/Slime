extends SceneTree

## Exercise the explicit playground entry and the controls used during play.
const PLAYGROUND := preload("res://scenes/play_test.tscn")
const REVIEW := preload("res://scenes/pcg_test.tscn")
const SLIME_WATER_SHADER := preload("res://assets/shaders/slime_jelly_water.gdshader")


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var review := REVIEW.instantiate()
	root.add_child(review)
	var clean := (
		review.find_child("SpaceSlime", true, false) == null
		and not review.has_node("PlaygroundTools") and not review.has_node("Slime")
		and review.has_node("Water") and _has_inspection_props(review) and root.get_camera_3d() != null
	)
	var first_view: Transform3D = review.camera.transform
	var key := InputEventKey.new()
	key.pressed = true
	for view in [KEY_2, KEY_3, KEY_4, KEY_1]:
		key.keycode = view
		var before: Transform3D = review.camera.transform
		review._unhandled_input(key)
		clean = clean and not before.is_equal_approx(review.camera.transform)
	clean = clean and first_view.is_equal_approx(review.camera.transform)
	review.free()

	var entry := PLAYGROUND.instantiate()
	root.add_child(entry)
	current_scene = entry
	await process_frame
	if not _is_gameplay(entry):
		push_error("play_test must start directly in survival on the PCG island.")
		quit(1)
		return
	if "--capture" in OS.get_cmdline_user_args():
		for frame in 40:
			await physics_frame
		await RenderingServer.frame_post_draw
		var folder := "res://screenshots/islet/island_playground"
		if DirAccess.make_dir_recursive_absolute(folder) != OK or root.get_texture().get_image().save_png(
				folder.path_join("start.png")) != OK:
			quit(1)
			return
	await _press(KEY_F3)
	var gm := entry.get_node("Islet/WestTerrace/SlimePhysics")
	gm.find_child("Weather", true, false).pressed.emit()
	var entry_ok: bool = entry.get_node("Islet").weather_preset == "rainy"
	var slope_ok := _check_sand_slope(entry.get_node("Islet"))
	print("PASS_sand_slope=", slope_ok)
	entry_ok = entry_ok and slope_ok
	var restart := gm.find_child("Restart", true, false) as Button
	restart.pressed.emit()
	entry_ok = entry_ok and not entry.get_node("Islet").restart_pending
	restart.pressed.emit()
	await process_frame
	await process_frame
	await process_frame
	entry_ok = entry_ok and not is_instance_valid(entry) and _is_gameplay(current_scene)
	var restarted := current_scene
	current_scene = null
	if restarted != null:
		restarted.free()

	var island := preload("res://tests/shore_fixture.gd").new()
	root.add_child(island)
	current_scene = island
	await process_frame
	entry_ok = entry_ok and island.has_node("Water") and island.has_node("PlaygroundTools")
	entry_ok = entry_ok and not island.has_node("BeachPatch") and island.has_node("Palms")
	await _press(KEY_T)
	var grade: ShaderMaterial = island.get_node("WeatherRig")._grade
	var rainy: bool = island.weather_preset == "rainy" and float(grade.get_shader_parameter("rain_intensity")) > 0.0
	await _press(KEY_T)
	var clear: bool = island.weather_preset == "sunset" and is_zero_approx(float(grade.get_shader_parameter("rain_intensity")))

	await _press(KEY_3)
	var end_first := island.get_node("WaterTestLog") as RigidBody3D
	var end_height: float = end_first.water_body.lowest_height()
	var vertical := absf(end_first.global_basis.z.y) > 0.95
	await _press(KEY_4)
	var broadside := island.get_node("WaterTestLog") as RigidBody3D
	var broad_height: float = broadside.water_body.lowest_height()
	var same_drop := (
			vertical and absf(broadside.global_basis.z.y) < 0.05
			and absf(end_height - broad_height) < 0.025)
	await _press(KEY_5)
	var wake := island.get_node("WaterTestLog") as RigidBody3D
	var wake_ok := wake.linear_velocity.x > 0.6

	var first_slime: SoftBody3D = island.player
	var blue_spawn := _is_blue_player(first_slime)
	var first_density: float = first_slime.buoyancy_density()
	await _press(KEY_6)
	var test_density: float = first_slime.buoyancy_density()
	await _press(KEY_2)
	var next_slime: SoftBody3D = island.player
	var blue_respawn := _is_blue_player(next_slime)
	var drop_y: float = next_slime.body_center().y
	var respawn_ok: bool = (
			not is_instance_valid(first_slime) and next_slime.is_inside_tree()
			and (not island.has_node("Ripples") or island.get_node("Ripples").target == next_slime)
			and not is_equal_approx(test_density, first_density)
			and is_equal_approx(next_slime.buoyancy_density(), test_density) and drop_y > 0.7)

	await _press(KEY_7)
	await _press(KEY_7)
	var underwater: bool = island.camera.global_position.y < 0.0
	await _press(KEY_1)
	var follow_ok: bool = (
			island.camera.is_physics_processing()
			and island.camera._target == island.player)
	print("PASS_playground_entry=", clean and entry_ok)
	print("PASS_weather_switch=", rainy and clear)
	print("PASS_drop_stations=", same_drop and wake_ok)
	print("PASS_slime_density=", respawn_ok)
	print("PASS_blue_player=", blue_spawn and blue_respawn)
	print("PASS_camera_views=", underwater and follow_ok)
	var ok := clean and entry_ok and rainy and clear and same_drop and wake_ok
	var passed := ok and respawn_ok and blue_spawn and blue_respawn and underwater and follow_ok
	if passed and OS.get_cmdline_user_args().has("--capture"):
		passed = await _capture()
	quit(0 if passed else 1)


func _check_sand_slope(island: Node3D) -> bool:
	# Follow the open sand beyond the reef, where the old shelf was nearly flat.
	var space := island.get_world_3d().direct_space_state
	var center: Vector2 = island.ORIGIN
	if island.height_at(center.x, center.y) >= -1.0:
		return false
	for axis in [Vector2(3.65, 0), Vector2(0, 2.75), Vector2(-3.65, 0), Vector2(0, -2.75)]:
		var shore: Vector2 = center + axis
		var bank: Vector2 = center + 1.5 * axis
		if absf(island.height_at(shore.x, shore.y)) > 0.01 or island.height_at(bank.x, bank.y) < 0.5:
			return false
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				Vector3(shore.x, 2, shore.y), Vector3(shore.x, -2, shore.y)))
		if hit.is_empty() or absf(hit.position.y) > 0.1:
			return false
	var previous := 0.0
	for z in [-8, -12, -16, -20]:
		var point: Vector2 = island.scale_point(Vector2(4, z))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				Vector3(point.x, 0, point.y), Vector3(point.x, -12, point.y)))
		if hit.is_empty() or not island.get_node("SandPoint").is_ancestor_of(hit.collider):
			return false
		var y: float = hit.position.y
		print("Sand z=", z, " collision=", y, " bed=", island.height_at(point.x, point.y))
		if y > previous - 0.5 or absf(y - island.height_at(point.x, point.y)) > 0.1:
			return false
		previous = y
	return true


func _is_gameplay(entry: Node) -> bool:
	if entry == null or entry.has_node("Course") or not entry.has_node("Islet"):
		return false
	var island := entry.get_node("Islet")
	return (
		island.has_node("SurvivalLandscape/BeachPatch") and island.has_node("Water")
		and island.has_node("WestTerrace/Colony") and island.course.active
		and island.course.player_state.form_id == "primitive" and island.camera._target == island.course.player
		and not island.has_node("Palms") and not island.has_node("SlimeCargo") and not island.has_node("Slime")
	)


func _has_inspection_props(island: Node) -> bool:
	if island.has_node("Palms"):
		return false
	for label in ["BeachPatch", "Meadow", "Strandline", "Wall", "Reef", "SeabedDetail"]:
		var region := island.get_node_or_null(label)
		if region == null or region.get_child_count() == 0:
			return false
		for child in region.get_children():
			var batch := child as MultiMeshInstance3D
			if batch == null or batch.multimesh == null or batch.multimesh.instance_count == 0:
				return false
			var material := batch.material_override as ShaderMaterial
			if material == null or material.shader == null:
				return false
			if not material.shader.resource_path.get_file().begins_with("beach_"):
				return false
	return true


func _is_blue_player(slime: SoftBody3D) -> bool:
	var material := slime.get_surface_override_material(0) as ShaderMaterial
	if material == null or material.shader != SLIME_WATER_SHADER:
		return false
	var tint: Color = material.get_shader_parameter("base_color")
	return (
			tint.b > tint.g and tint.g > tint.r
			and material.get_shader_parameter("rest_positions") is Texture2D
			and slime.water_enabled and not slime.charged_jump_enabled)


func _capture() -> bool:
	var directory := ProjectSettings.globalize_path("res://screenshots/islet/island_playground")
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		return false
	await _press(KEY_T)
	await _press(KEY_4)
	for frame in 32:
		await physics_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.save_png(directory.path_join("rainy_drop.png")) != OK:
		return false
	await _press(KEY_7)
	await _press(KEY_7)
	for frame in 4:
		await RenderingServer.frame_post_draw
	image = root.get_texture().get_image()
	return image != null and image.save_png(directory.path_join("underwater.png")) == OK


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.physical_keycode = key
	root.push_input(event, true)
	await process_frame
	await process_frame
