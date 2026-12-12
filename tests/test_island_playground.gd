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
		not review.has_node("PlaygroundTools") and not review.has_node("Slime")
		and review.has_node("Water") and root.get_camera_3d() != null
	)
	review.free()

	var entry := PLAYGROUND.instantiate()
	root.add_child(entry)
	current_scene = entry
	await process_frame
	var island := entry.get_node_or_null("Islet")
	if island == null or not island.has_node("PlaygroundTools"):
		push_error("The playground did not open the playable island.")
		quit(1)
		return
	var entry_ok := not entry.has_node("Course") and island.has_node("Water")
	await _press(KEY_T)
	var field := island.get_node("Ripples")
	var rainy: bool = island.weather_preset == "rainy" and field._rain_rate > 0.0
	await _press(KEY_T)
	var clear: bool = island.weather_preset == "sunset" and is_zero_approx(field._rain_rate)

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
			not is_instance_valid(first_slime) and field.target == next_slime
			and not is_equal_approx(test_density, first_density)
			and is_equal_approx(next_slime.buoyancy_density(), test_density) and drop_y > 0.7)

	await _press(KEY_7)
	await _press(KEY_7)
	var underwater: bool = island.camera.global_position.y < 0.0
	await _press(KEY_1)
	var follow_ok: bool = (
			island.camera.is_physics_processing() and field.follow_player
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
