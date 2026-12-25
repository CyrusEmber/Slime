extends SceneTree

## GPU check. Exercise the actual F3 binding and the rendered player skin.
const GelSkin := preload("res://scripts/slime_forms/gel_skin.gd")
const Graphics := preload("res://scripts/render/game_graphics.gd")
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	print("PASS_", label, "=", ok)
	failed = failed or not ok


func _frames(count: int) -> void:
	for i in count:
		await RenderingServer.frame_post_draw


func _choose(button: OptionButton, index: int) -> void:
	button.select(index)
	button.item_selected.emit(index)


func _check_environment(camera: Camera3D, skin: MeshInstance3D, probe: ReflectionProbe) -> void:
	# Look out to sea. The gate behind the camera can only reach the gel
	# through the probe. Keep SSR and the surface finish identical in both views.
	var center: Vector3 = skin.material_override.get_shader_parameter("face_center")
	var saved := camera.global_transform
	var fov := camera.fov
	var mask := probe.cull_mask
	paused = true
	camera.fov = 36.0
	camera.look_at_from_position(center + Vector3(0.0, 0.36, -2.12), center)
	var views: Array[Image] = []
	for layers in [0, mask]:
		probe.cull_mask = layers
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		await _frames(32)
		views.append(root.get_texture().get_image())
	camera.global_transform = saved
	camera.fov = fov
	paused = false
	var detail := 0
	var outside := 0
	for y in range(280, 440, 2):
		for x in range(540, 740, 2):
			var change := views[1].get_pixel(x, y) - views[0].get_pixel(x, y)
			if maxf(absf(change.r), maxf(absf(change.g), absf(change.b))) > 0.04:
				detail += 1
			var background := views[1].get_pixel(x - 500, y) - views[0].get_pixel(x - 500, y)
			if absf(background.get_luminance()) > 0.04:
				outside += 1
	print("GEL_REFLECTION center=", detail, " outside=", outside)
	_check("offscreen_scenery", detail > 800 and outside < 80)


func _run() -> void:
	var temp := DirAccess.create_temp("gel-graphics")
	if not temp or not RenderingServer.get_rendering_device():
		quit(1)
		return
	root.size = Vector2i(1280, 720)
	root.msaa_3d = Viewport.MSAA_4X
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	var island := entry.get_node("Islet")
	island.weather_preset = "sunset"
	island.weather_seed_override = 421
	root.add_child(entry)
	var clock: Node = island.weather
	clock.set_physics_process(false)
	island.set_weather("sunset")
	clock.set_review_hour(12.0)
	var rig := island.get_node("WeatherRig")
	rig.set_ray_shadows(false)
	rig.set_ray_reflections(false)
	var state: Node = island.course.player_state
	var button := island.find_child("SlimeSSR", true, false) as OptionButton
	if not button:
		quit(1)
		return
	button.get_parent().profile_path = temp.get_current_dir().path_join("graphics.cfg")
	_choose(button, 0)
	await _frames(65)
	var skin := state.body.get_node("GelSkin") as MeshInstance3D
	var original_layers := skin.layers
	var material := skin.material_override as ShaderMaterial
	_check("player_skin", material == state.body.body_surface_material() and skin.is_visible_in_tree())
	_check("off", material.get_shader_parameter("slime_ssr_enabled") == 0.0)
	_check("basic_shader", material.shader == GelSkin.BODY and not Graphics.saved_slime_ssr(button.get_parent().profile_path))
	var cage: Texture2D = material.get_shader_parameter("cage_positions")
	clock.inspect("wetness", 1.0)
	_choose(button, 1)
	await _frames(4)
	_check("on", material.get_shader_parameter("slime_ssr_enabled") == 1.0)
	_check("reflective_shader", material.shader == GelSkin.REFLECTIVE and Graphics.saved_slime_ssr(button.get_parent().profile_path))
	_check("live_binding", cage != null and skin.material_override == material and material.get_shader_parameter("cage_positions") == cage)
	var weather: Vector4 = skin.get_instance_shader_parameter("receiver_weather")
	_check("skin_weather", weather.x > 0.0 and weather == state.body.get_node("Slime").get_instance_shader_parameter("receiver_weather"))
	_check("day_focus", rig._projecting)
	var probe := rig._gel_probe as ReflectionProbe
	if not probe:
		_check("gel_probe_created", false)
		quit(1)
		return
	_check("probe_isolated", probe.reflection_mask == skin.layers and (probe.cull_mask & skin.layers) == 0)
	var initial: Vector3 = material.get_shader_parameter("face_extent")
	Input.action_press("jump")
	await _frames(24)
	Input.action_release("jump")
	var pressed: Vector3 = material.get_shader_parameter("face_extent")
	_check("real_squash", pressed.is_finite() and initial.y - pressed.y > 0.015)
	await _frames(22)
	var airborne: Vector3 = material.get_shader_parameter("face_extent")
	_check("recover", airborne.y > pressed.y and airborne.is_finite())
	clock.set_review_hour(0.0)
	await _frames(48)
	_check("night_focus_off", not rig._projecting)
	_check("probe_relights", is_zero_approx(rig._probe_hour))
	await _check_environment(island.camera, skin, probe)
	_choose(button, 0)
	await _frames(2)
	_check("probe_released", skin.layers == original_layers and not is_instance_valid(probe))
	_choose(button, 1)
	state.water_learned = true
	for kind in ["water", "fire", "primitive"]:
		state.spawn(kind, state.checkpoint)
		await _frames(5)
		var current: ShaderMaterial = state.body.body_surface_material()
		_check("form_" + kind, state.form_id == kind and current != material and current.shader.get_shader_uniform_list().size() > 0)
		if kind != "fire":
			_check("reflective_" + kind, current.shader == GelSkin.REFLECTIVE)
			_check("inherit_" + kind, current.get_shader_parameter("slime_ssr_enabled") == 1.0)
			_check("probe_" + kind, is_instance_valid(rig._gel_probe)
					and state.body.get_node("GelSkin").layers == rig._gel_probe.reflection_mask)
		else:
			_check("fire_excluded", not is_instance_valid(rig._gel) and not is_instance_valid(rig._gel_probe))
	_choose(button, 0)
	await _frames(2)
	_check("reset", state.body.body_surface_material().get_shader_parameter("slime_ssr_enabled") == 0.0
			and state.body.body_surface_material().shader == GelSkin.BODY
			and not rig._projecting)
	quit(int(failed))
