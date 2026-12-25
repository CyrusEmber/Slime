extends SceneTree

## Fixed 60 Hz GPU check on the generated High Street, with optional output directory.
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	print("PASS_", label, "=", ok)
	failed = failed or not ok


func _frames(count: int) -> void:
	for i in count:
		await RenderingServer.frame_post_draw


func _changed(a: Image, b: Image, area: Rect2i) -> int:
	var count := 0
	for y in range(area.position.y, area.end.y, 2):
		for x in range(area.position.x, area.end.x, 2):
			var diff := a.get_pixel(x, y) - b.get_pixel(x, y)
			if maxf(absf(diff.r), maxf(absf(diff.g), absf(diff.b))) > 0.04:
				count += 1
	return count


func _contact_stripes(scene: Image, gel: Image) -> float:
	# Isolate only the player's reflected light on the first slab under the gel.
	# Repeated samples of the bright underside produce alternating horizontal bands.
	var total := 0.0
	var area := Rect2i(600, 388, 68, 20)
	for x in range(area.position.x, area.end.x):
		var prev := 0.0
		var slope := 0.0
		for y in range(area.position.y - 2, area.end.y):
			var light := gel.get_pixel(x, y).get_luminance() - scene.get_pixel(x, y).get_luminance()
			if y >= area.position.y:
				total += absf(light - prev - slope)
			slope = light - prev
			prev = light
	return total * 255.0 / area.get_area()


func _run() -> void:
	if not RenderingServer.get_rendering_device():
		quit(1)
		return
	seed(2485)
	var view := SubViewport.new()
	view.size = Vector2i(1280, 720)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	var island := entry.get_node("Islet")
	island.weather_preset = "sunset"
	island.weather_seed_override = 421
	view.add_child(entry)
	view.msaa_3d = Viewport.MSAA_4X
	view.scaling_3d_scale = 1.0
	var rig := island.get_node("WeatherRig")
	rig.set_shadows(2)
	rig.set_ray_shadows(false)
	rig.set_ray_reflections(false)
	rig.set_indirect_light(false)
	rig.set_slime_ssr(true)
	rig.set_wet_surface_ssr(true)
	var clock: Node = island.weather
	clock.set_physics_process(false)
	island.set_weather("sunset")
	clock.set_review_hour(18.0)
	clock.inspect("wetness", 0.0)
	clock.publish()
	var state: Node = island.course.player_state
	var city: Node3D = island.course.colony.kingdom
	for layer in entry.find_children("*", "CanvasLayer", true, false):
		if layer.layer >= 0:
			layer.hide()
	await _frames(45)
	Input.action_press("move_forward")
	for i in 300:
		await RenderingServer.frame_post_draw
		if city.to_local(state.body.body_center()).z < 6.5:
			break
	Input.action_release("move_forward")
	await _frames(32)
	var origin: Vector3 = state.body.body_center()
	_check("street", city.to_local(origin).z < 8.0 and not city.paving.is_empty())
	var effect: CompositorEffect = rig._wet_player
	_check("dry", not effect.enabled and effect.dispatches == 0)
	var camera: Camera3D = island.camera
	camera.set_process(false)
	camera.set_physics_process(false)
	camera.fov = 48.0
	camera.look_at_from_position(origin + Vector3(0, 0.46, 3.1), origin - Vector3.UP * 0.4)
	clock.inspect("wetness", 1.0)
	clock.publish()
	await _frames(25)
	_check("wet", effect.enabled and effect.dispatches > 0)
	if failed:
		quit(1)
		return
	paused = true
	var images: Array[Image] = []
	var args := OS.get_cmdline_user_args()
	for mode: String in ["off", "native", "scene", "gel"]:
		rig.set_wet_surface_ssr(mode != "off", mode == "gel")
		effect.advance(mode in ["scene", "gel"], mode == "gel")
		await _frames(15)
		if mode == "off":
			_check("all_off", not effect.enabled and effect.target.render_target_update_mode == SubViewport.UPDATE_DISABLED)
			_check("discard_history", not effect._prior_texture.is_valid())
		elif mode == "scene":
			_check("native_hits", effect.scene_dispatches > 0 and not effect.player_active)
		images.append(view.get_texture().get_image())
		if args.size():
			_check(mode, images.back().save_png(args[0].path_join(mode + ".png")) == OK)
	var street := Rect2i(240, 400, 650, 210)
	var scene := _changed(images[0], images[2], street)
	var actor := _changed(images[2], images[3], Rect2i(505, 405, 270, 195))
	var above := _changed(images[2], images[3], Rect2i(505, 110, 270, 245))
	var detail := _changed(images[1], images[2], Rect2i(195, 260, 880, 290))
	var sky := _changed(images[1], images[2], Rect2i(0, 0, 1280, 220))
	print("WET_DETAIL samples=", detail, " sky=", sky, " history=", effect.history_frames)
	_check("street_detail", detail > 200 and sky < 150 and effect.history_frames > 0)
	print("WET_PIXELS scene=", scene, " actor=", actor, " above=", above)
	_check("scene_contribution", scene > 200)
	_check("reflection_local", actor > 1200 and above < 150)
	var stripes := _contact_stripes(images[2], images[3])
	print("WET_CONTACT second_difference=", stripes)
	_check("contact_bands", stripes < 3.0)
	paused = false
	await _check_puddles(rig, clock, city, view)
	rig.set_wet_surface_ssr(true, false)
	await _frames(3)
	_check("scene_only", effect.enabled and rig._environment.ssr_enabled and not effect.player_active)
	rig.set_wet_surface_ssr(true)
	view.scaling_3d_scale = 2.0 / 3.0
	await _frames(5)
	_check("scaled", effect.enabled and effect.target.size == Vector2i(853, 480))
	var previous: int = effect.history_frames
	camera.rotate_y(PI)
	await _frames(1)
	_check("camera_cut", effect.history_frames == previous)
	await _frames(2)
	_check("offscreen", effect.enabled and not effect.player_active)
	camera.rotate_y(-PI)
	state.spawn("stone", origin)
	await _frames(5)
	_check("rigid", state.form_id == "stone" and not effect.player_active)
	state.water_learned = true
	state.spawn("water", origin)
	await _frames(5)
	_check("rebind", effect.player_active and camera.compositor.compositor_effects.count(effect) == 1)
	await _check_street_probe(rig, clock, city, view, camera)
	print("WET_CHECK_DONE")
	quit(int(failed))


func _check_street_probe(rig: Node, clock: Node, city: Node3D, view: Viewport, camera: Camera3D) -> void:
	view.scaling_3d_scale = 1.0
	var street: RefCounted = rig._street_probe
	_check("probe_opt_in", not street.probe)
	rig.set_wet_surface_ssr(true, true, true)
	await _frames(40)
	var probe: ReflectionProbe = street.probe
	if not probe:
		_check("street_probe_created", false)
		return
	var gel: ReflectionProbe = rig._gel_probe
	var walls := city.get_node("Surface").find_children("outpost_masonry_block*", "MultiMeshInstance3D", false, false)
	_check("probe_mask", probe.box_projection and (probe.reflection_mask & city.paving_batch.layers) != 0
			and not walls.is_empty() and walls.all(func(w): return (probe.reflection_mask & w.layers) == 0)
			and (probe.reflection_mask & gel.reflection_mask) == 0)
	var requests: int = street.requests
	# Look down at the pavement. Compare the sky alone with the same probe including scenery.
	camera.look_at_from_position(city.to_global(Vector3(0.35, 1.36, 9.2)), city.to_global(Vector3(0.0, 0.08, 7.7)))
	await _frames(12)
	_check("turn_reuses_street", street.requests == requests and rig._gel_probe == gel)
	paused = true
	var layers := probe.cull_mask
	var images: Array[Image] = []
	for source in [0, layers]:
		probe.cull_mask = source
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		await _frames(36)
		images.append(view.get_texture().get_image())
	var detail := _changed(images[0], images[1], Rect2i(235, 300, 800, 390))
	print("WET_PROBE samples=", detail)
	_check("probe_scenery", detail > 400)
	paused = false
	clock.set_review_hour(0.0)
	clock.publish()
	await _frames(4)
	_check("probe_relight", street.requests == requests + 1)
	clock.inspect("wetness", 0.0)
	clock.publish()
	await _frames(3)
	_check("dry_releases_probe", not street.probe and not is_instance_valid(probe))
	clock.inspect("wetness", 1.0)
	clock.publish()
	await _frames(4)
	_check("wet_recreates_probe", is_instance_valid(street.probe))
	rig.set_wet_surface_ssr(true)
	await _frames(3)
	_check("probe_toggle", not street.probe and rig._environment.ssr_enabled)


func _check_puddles(rig: Node, clock: Node, city: Node3D, view: Viewport) -> void:
	var ripples: RefCounted = rig._street_ripples
	var blocks: MultiMeshInstance3D = city.paving_batch
	var batch := blocks.multimesh
	var marked := 0
	for i in batch.instance_count:
		if batch.get_instance_custom_data(i).r > 0.5:
			marked += 1
	var walls := city.get_node("Surface").find_children("outpost_masonry_block*", "MultiMeshInstance3D", false, false)
	_check("paving_only", marked == city.paving.size() and marked == batch.instance_count
			and not walls.is_empty() and walls.all(func(w):
				return not w.multimesh.use_custom_data and w.multimesh.instance_count > 0))
	rig.set_wet_surface_ssr(false)
	await _frames(6)
	# The approach can end in a joint. Walk onto a slab before testing a landing.
	var on_slab := false
	for step in 8:
		var local := city.to_local(ripples._player.body.body_center())
		for pose: Transform3D in city.paving:
			var hit := pose.affine_inverse() * local
			if absf(hit.x) < 0.42 and absf(hit.z) < 0.42:
				on_slab = true
				break
		if on_slab:
			break
		Input.action_press("move_left")
		await _frames(4)
		Input.action_release("move_left")
		await _frames(32)
	_check("jump_from_slab", on_slab)
	var initial: int = ripples._index
	Input.action_press("jump")
	await _frames(23)
	Input.action_release("jump")
	await _frames(22)
	_check("no_airborne_wave", ripples._airborne > 0.0 and ripples._index == initial)
	var landed := false
	for i in 65:
		await RenderingServer.frame_post_draw
		if ripples._index != initial:
			landed = true
			break
	print("WET_LANDING local=", city.to_local(ripples._player.body.body_center()),
			" air=", ripples._airborne, " landed=", landed, " ssr=", rig._environment.ssr_enabled)
	_check("landing_wave", landed and not rig._environment.ssr_enabled)
	await _frames(110)
	_check("wave_decay", ripples._waves.all(func(w): return w == Vector4.ZERO))
	paused = true
	var changes: Array[int] = []
	var moisture: Array[float] = []
	for ticks in [0, 60, 110, 500]:
		for i in ticks:
			clock.advance(1.0 / 60.0)
		clock.publish()
		moisture.append(blocks.material_override.get_shader_parameter("weather_history").x)
		var pair: Array[Image] = []
		for flag in [0.0, 1.0]:
			blocks.set_instance_shader_parameter(&"street_paving", flag)
			await _frames(8)
			pair.append(view.get_texture().get_image())
		changes.append(_changed(pair[0], pair[1], Rect2i(140, 410, 920, 285)))
	print("WET_DRYING samples=", changes, " moisture=", moisture)
	_check("evaporation", changes[0] > changes[1] and changes[1] > changes[2] and changes[3] < 120
			and moisture[1] > moisture[2] and moisture[2] > 0.0 and is_zero_approx(moisture[3]))
	clock.inspect("wetness", 1.0)
	clock.publish()
	# Freeze airborne particles and vary only the surface impact clock.
	var samples: Array[Image] = []
	for phase in [0.0, 0.0, 0.15]:
		RenderingServer.global_shader_parameter_set(&"weather_precipitation",
				Vector4(1.0, 0.0, phase, clock.precipitation._level))
		await _frames(8)
		samples.append(view.get_texture().get_image())
	var pavement := Rect2i(140, 440, 920, 255)
	var still := _changed(samples[0], samples[1], pavement)
	var rain := _changed(samples[1], samples[2], pavement)
	print("WET_RAIN still=", still, " moving=", rain)
	_check("rain_ripples", rain > still + 100)
	clock.publish()
	paused = false
