extends SceneTree

## Run with capture.py --fixed-fps 60 for the image checks.
const FRAME := Vector2i(1280, 720)
const LUMA := Vector3(0.2126, 0.7152, 0.0722)
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	print("PASS_", label, "=", ok)
	failed = failed or not ok


func _run() -> void:
	var gpu := RenderingServer.get_rendering_device() != null
	if gpu:
		root.mode = Window.MODE_WINDOWED
		root.size = FRAME
		_check("main_msaa", root.msaa_3d == Viewport.MSAA_4X)
	_check("island_msaa", ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d") == Viewport.MSAA_4X)
	var island := preload("res://scenes/pcg_test.tscn").instantiate()
	island.weather_preset = "sunset"
	island.weather_seed_override = 5821
	root.add_child(island)
	var rig: Node = island.get_node("WeatherRig")
	var env: Environment = rig._environment
	_check("contact_ambient", env.ssao_enabled and env.ssao_radius < 0.5
			and env.ssao_light_affect == 0.0 and env.ssao_ao_channel_affect == 0.0)
	var grade: ShaderMaterial = rig._grade
	var direction: Vector3 = rig.sun_direction()
	_check("sunny_grade", is_equal_approx(grade.get_shader_parameter("clear_light"), 1.0))
	if gpu:
		await _check_shore(island, rig._sun)
	island.set_weather("rainy")
	_check("overcast_grade", is_zero_approx(grade.get_shader_parameter("clear_light")))
	island.set_weather("sunset")
	island.adjust_weather({"fog": 0.75})
	_check("fog_grade", is_equal_approx(grade.get_shader_parameter("clear_light"), 0.25))
	island.adjust_weather({"fog": 0.0})
	_check("clear_grade", is_equal_approx(grade.get_shader_parameter("clear_light"), 1.0)
			and direction.is_equal_approx(rig.sun_direction()))
	_check_day(island, rig)
	if gpu:
		await _check_rain_at_night(island, rig)
		island.queue_free()
		for i in 5:
			await process_frame
	else:
		# The headless preview has never drawn. Release it before its first tick.
		island.free()
	quit(int(failed))


func _check_day(island: Node, rig: Node) -> void:
	var clock: Node = island.weather
	var sun: DirectionalLight3D = rig._sun
	var evening: Vector3 = rig.sun_direction()
	var energy := sun.light_energy
	var sunset_color := sun.light_color
	var exposure: float = rig._environment.tonemap_exposure
	var start_drift: Vector2 = clock.state.drift
	var phase: Vector2 = rig.cloud_phase
	var transmission: Vector3 = rig.sky_material.get_shader_parameter("sun_transmission")
	clock.advance(0.5)
	clock.publish()
	_check("fixed_hour", clock.hour() == 18.0 and evening.is_equal_approx(rig.sun_direction()))
	clock.set_review_hour(6.0)
	_check("cooler_dawn", sun.light_color.b > sunset_color.b)
	clock.set_review_hour(7.0)
	var morning: Vector3 = rig.sun_direction()
	clock.set_review_hour(12.0)
	var noon: Vector3 = rig.sun_direction()
	_check("noon_exposure", rig._environment.tonemap_exposure < exposure)
	var high_sun: Vector3 = rig.sky_material.get_shader_parameter("sun_transmission")
	_check("noon_transmission", high_sun.z > transmission.z and high_sun.x > high_sun.z)
	_check("cloud_projection", rig._cloud_strength > 0.0 and rig._environment.ssil_enabled)
	clock.set_review_hour(23.999)
	var before_midnight: Vector3 = rig.sun_direction()
	clock.set_review_hour(0.001)
	_check("midnight_continuity", before_midnight.distance_to(rig.sun_direction()) < 0.001)
	_check("moving_shadows", noon.y > maxf(morning.y, evening.y)
			and Vector2(morning.x, morning.z).dot(Vector2(evening.x, evening.z)) < 0.0)
	clock.set_review_hour(0.0)
	var moon := sun.light_energy
	_check("moon", moon > 0.0 and moon < energy and sun.light_color.b > sun.light_color.r)
	island.set_weather("rainy")
	_check("clouded_moon", clock.hour() == 0.0 and sun.light_energy < moon)
	_check("rain_volume", rig._environment.volumetric_fog_enabled and rig._cloud_strength == 0.0)
	island.set_weather("sunset")
	_check("clear_volume_off", not rig._environment.volumetric_fog_enabled)
	rig.set_shadows(preload("res://scripts/render/islet_sunset.gd").Shadows.OFF)
	for h in [4.0, 20.0]:
		clock.set_review_hour(h)
		_check("twilight_%d" % h, is_zero_approx(sun.light_energy)
				and rig._environment.ambient_light_energy > 0.0 and not sun.shadow_enabled
				and is_zero_approx(rig._cloud_strength))
	clock.set_review_hour(18.0)
	_check("sky_seek", rig.sky_material.get_shader_parameter("sun_transmission") == transmission
			and rig.cloud_phase.is_equal_approx(phase + (clock.state.drift - start_drift) * 0.032))
	_check("sunset_anchor", evening.is_equal_approx(rig.sun_direction())
			and is_equal_approx(energy, sun.light_energy) and not sun.shadow_enabled
			and is_equal_approx(exposure, rig._environment.tonemap_exposure))


func _check_rain_at_night(island: Node, rig: Node) -> void:
	# Exercise the sky probe after simultaneous changes of weather and daylight.
	var sea := island.get_node("Water/Sea")
	# No rendered frame between samples. A cache waiting for stable inputs goes stale here.
	var camera: Node = sea._camera
	var env: Environment = rig._environment
	var samples: Array[Vector3] = []
	for hour in [12.0, 0.0, 12.0]:
		island.weather.set_review_hour(hour)
		var ambient: Vector3 = camera._volume_ambient(env, Vector3.ZERO, rig.sun_direction())
		samples.append(ambient / env.ambient_light_energy)
	_check("immediate_sky", samples[0].is_equal_approx(samples[2])
			and samples[0].length() > samples[1].length() and samples[1].length() > 0.0)
	_check("no_probe_wait", not camera._sky_pending and camera._sky_key.is_empty())
	for cycle in 3:
		for hour in [12.0, 0.0]:
			island.set_weather("rainy" if hour == 0.0 else "sunset")
			island.weather.set_review_hour(hour)
			for frame in 8:
				await RenderingServer.frame_post_draw
			var direction: Vector3 = sea._surface.get_shader_parameter("sun_direction")
			var ambient: Vector3 = sea._surface.get_shader_parameter("crest_underwater_ambient")
			_check("water_light_%d_%d" % [cycle, hour], direction.is_equal_approx(rig.sun_direction())
					and ambient.is_finite() and ambient.length() > 0 and not rig._sun.shadow_enabled)


func _check_shore(island: Node, sun: DirectionalLight3D) -> void:
	var shots := {}
	for shot in island.camera_settings.shots:
		shots[shot.name] = shot
	island.aim_camera(shots.hero)
	var image := await _frame()
	if image == null:
		return
	# Same height band immediately to the left of the two shoreline rocks.
	var exposed := _mean(image, Rect2i(460, 238, 48, 19))
	var shaded := _mean(image, Rect2i(556, 238, 48, 19))
	sun.shadow_enabled = false
	var unshadowed := await _frame()
	sun.shadow_enabled = true
	if unshadowed == null:
		return
	var open := _mean(unshadowed, Rect2i(556, 238, 48, 19))
	print("SAND exposed=", exposed, " shaded=", shaded, " without_shadow=", open)
	_check("cast_on_sand", (exposed - shaded).dot(LUMA) > 0.08 and (open - shaded).dot(LUMA) > 0.08)
	_check("sky_fill", shaded.z > shaded.x and exposed.x > exposed.z)
	var sea := island.get_node("Water/Sea")
	var controls: Dictionary = sea.crest_preview.tuning.camera
	var mirror_layer := preload("res://scripts/environment/island_props.gd").SHORE_MASK
	controls.mirror = 1.0
	await _frame()
	var mirror: Camera3D = sea._camera._mirror
	_check("shore_mirror", mirror != null and mirror.cull_mask == mirror_layer
			and (island.camera.cull_mask & mirror_layer) == 0
			and is_equal_approx(mirror.global_position.y, -island.camera.global_position.y))
	await _check_mirror_plane(sea, island.camera)
	controls.mirror = 0.0
	island.aim_camera(shots.beach)
	var beach := await _frame()
	if beach == null:
		return
	# Adjacent rows across the exposed inner bank, clear of foliage and cast shadows.
	var steps := PackedFloat32Array()
	for y in range(476, 559):
		for x in range(90, 250):
			var delta := beach.get_pixel(x, y).get_luminance() - beach.get_pixel(x, y - 1).get_luminance()
			steps.append(absf(delta))
	steps.sort()
	var step_p99 := steps[floori(steps.size() * 0.99)]
	print("SAND_STEP_P99=", step_p99)
	_check("sand_rings", step_p99 < 0.04)
	island.aim_camera(shots.beach_props)
	island.set_weather("rainy")
	for i in 240:
		island.weather.advance(1.0 / 60.0)
	island.weather.publish()
	var rain := await _frame()
	if rain == null:
		return
	print("MIRROR active=", island.get_node("Water").material_override.get_shader_parameter("reflection_active"),
			" update_mode=", sea._camera._target.render_target_update_mode if sea._camera._target else -1)
	_check("mirror_off", sea._camera._target != null
			and not island.get_node("Water").material_override.get_shader_parameter("reflection_active")
			and sea._camera._target.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	# The far rock at the right of beach_props should still have readable planes.
	var levels := PackedFloat32Array()
	for y in range(227, 404, 2):
		for x in range(960, 1279, 2):
			levels.append(rain.get_pixel(x, y).get_luminance())
	levels.sort()
	var span := levels[floori(levels.size() * 0.9)] - levels[floori(levels.size() * 0.1)]
	print("RAIN_ROCK_SPAN=", span)
	_check("mist_detail", span > 0.15)


func _check_mirror_plane(sea: Node, camera: Camera3D) -> void:
	# Hold the wave simulation while injecting a known sampled surface height.
	sea.set_process(false)
	var controls: Dictionary = sea.crest_preview.tuning.camera.duplicate()
	controls.level = sea.crest_preview.tuning.fields.level
	controls.side = 0
	for below in [false, true]:
		var eye := Vector3(8.4, -0.36 if below else 0.72, -10.2)
		camera.look_at_from_position(eye, Vector3(7.8, 0, -5.5))
		var height := 0.03 if below else 0.21
		controls.surface_y = height
		sea._camera.update_view(camera, controls, sea._sun, sea.crest_preview.volume_absorption)
		await RenderingServer.frame_post_draw
		var expected := Vector2(height, -1.0 if below else 1.0)
		var matches: bool = not sea.shore_materials.is_empty()
		for material: ShaderMaterial in sea.shore_materials:
			var plane: Vector2 = material.get_shader_parameter("shore_mirror_plane")
			matches = matches and plane.is_equal_approx(expected)
		var mirror: Camera3D = sea._camera._mirror
		_check("mirror_plane_below" if below else "mirror_plane_above",
				matches and is_equal_approx(mirror.global_position.y, 2.0 * height - eye.y))
		# The top of this mirrored view contains seabed only from below.
		var image: Image = sea._camera._target.get_texture().get_image()
		var sample := _mean(image, Rect2i(280, 12, 50, 32))
		_check("mirror_bed" if below else "mirror_air", sample.z > 0.03 if below else sample.z < 0.01)
	await _check_mirror_reuse(sea, camera, controls)
	sea.set_process(true)


func _check_mirror_reuse(sea: Node, camera: Camera3D, controls: Dictionary) -> void:
	var target: SubViewport = sea._camera._target
	var size := target.size
	var eye := camera.global_transform
	var fov := camera.fov
	controls.mirror = 2.0
	for step: String in ["enable", "reuse", "refresh", "move", "fov", "wave", "cross", "off", "resume"]:
		match step:
			"move": camera.position.x += 0.02
			"fov": camera.fov -= 1.0
			"wave": controls.surface_y += 0.025
			"cross": controls.surface_y = camera.global_position.y - 0.02
			"off": controls.mirror = 0.0
			"resume": controls.mirror = 2.0
		sea._camera.update_view(camera, controls, sea._sun, sea.crest_preview.volume_absorption)
		var refresh := step != "reuse" and step != "off"
		var expected := SubViewport.UPDATE_ONCE if refresh else SubViewport.UPDATE_DISABLED
		_check("mirror_eco_" + step, target.render_target_update_mode == expected and target.size == size)
		if step == "cross":
			var plane: Vector2 = sea.shore_materials[0].get_shader_parameter("shore_mirror_plane")
			_check("eco_clip_cross", plane.is_equal_approx(Vector2(controls.surface_y, 1.0)))
		await RenderingServer.frame_post_draw
	camera.global_transform = eye
	camera.fov = fov


func _frame() -> Image:
	for i in 30:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.get_size() != FRAME:
		_check("frame_size", false)
		return null
	return image


func _mean(image: Image, rect: Rect2i) -> Vector3:
	var total := Vector3.ZERO
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var rgb := image.get_pixel(x, y)
			total += Vector3(rgb.r, rgb.g, rgb.b)
	return total / rect.get_area()
