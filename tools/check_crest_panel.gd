extends SceneTree

signal inspected(ok: bool)

var _swell_before := PackedVector4Array()
var _wind_before := Vector4.ZERO
var _clock_before := 0.0


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _run() -> void:
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	var menu := entry.get_node("Islet/WestTerrace/SlimePhysics")
	var sea := entry.get_node("Islet/Water/Sea")
	var contacts := entry.get_node("Islet/Ripples")
	if OS.get_cmdline_user_args().has("--legacy-water"):
		await process_frame
		var legacy: bool = sea.get_script() == preload("res://scripts/environment/water_animate.gd") \
				and contacts.get_script() == preload("res://scripts/environment/water_ripples.gd")
		print("LEGACY_ONLY ", legacy)
		quit(0 if legacy else 1)
		return
	if sea.get_script() != preload("res://scripts/environment/crest_host.gd") \
			or contacts.get_script() != preload("res://scripts/environment/crest_contacts.gd"):
		quit(1)
		return
	for i in 120:
		await process_frame
		if sea.crest_preview and sea.crest_preview.ready and i > 8:
			break
	if not sea.crest_preview or not sea.crest_preview.ready:
		quit(1)
		return
	menu._open()
	menu._gm._toggle_sea()
	await process_frame
	await process_frame
	var panel := menu.get_node("Overlay/SeaPanel") as Control
	var preview = sea.crest_preview
	if preview.sample_name != "Island":
		var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(preview.Data.DEFAULT_PATH))
		var expected: Array[String] = []
		for guid in source.scenes:
			if not source.paths[guid].ends_with("/" + preview.sample_name + ".unity"):
				continue
			for record in source.scenes[guid]:
				if record["class"] == "WaterRenderer":
					for key in source.order:
						if record.settings["_" + key]._Enabled:
							expected.append(key)
		var valid_sample: bool = expected == preview.enabled_layers and not expected.is_empty()
		for index in panel.PAGES.size():
			panel._select_page(index)
			await process_frame
		var fields: Dictionary = {}
		for frame in 30:
			await process_frame
			fields = preview.sample_fields(sea.get_parent(), Vector2.ZERO, 0.2)
			if not fields.is_empty():
				break
		valid_sample = valid_sample and not fields.is_empty() and fields.AnimatedWavesLod.is_finite()
		if preview.sample_name == "Waterfall" and not fields.is_empty():
			print("CREST_WATERFALL ", preview.source_inputs.size(), " ", fields.LevelLod, " ", fields.FlowLod)
			# The parent rotates the material's local +Z direction onto world +X.
			valid_sample = valid_sample and preview.source_inputs.size() == 6 and fields.LevelLod.x > 4.9
			valid_sample = valid_sample and absf(fields.FlowLod.x - 2.0) < 0.01 and absf(fields.FlowLod.y) < 0.01
		print("CREST_SOURCE ", preview.sample_name, " ", valid_sample)
		quit(int(not valid_sample))
		return
	for sun in entry.find_children("*", "DirectionalLight3D", true, false):
		print("SUN ", sun.light_cull_mask, " ", sun.light_energy, " same world ", sun.get_world_3d() == preview.visibility.find_world_3d())
	var ok := panel.is_visible_in_tree() and not paused and root.get_visible_rect().encloses(panel.get_global_rect())
	print("CREST_PANEL ", panel.size, " rect ", panel.get_global_rect())
	for i in 14:
		var check := panel.find_child("Octave%d" % i, true, false) as CheckBox
		ok = ok and check.button_pressed == (not preview.original.spectrum._PowerDisabled[i])
	var toggle := panel.find_child("Octave4", true, false) as CheckBox
	var slider := toggle.get_parent().get_child(1) as HSlider
	slider.value = -4.2
	toggle.button_pressed = false
	panel.find_child("speed", true, false).value = 37
	RenderingServer.call_on_render_thread(_inspect.bind(preview))
	var applied: bool = await inspected
	ok = ok and applied
	await process_frame
	await process_frame
	ok = ok and not slider.editable and preview.tuning.spectrum._PowerDisabled[4]
	ok = ok and is_equal_approx(preview.tuning.spectrum._PowerLogarithmicScales[4], -4.2)
	ok = ok and preview.tuning.speed == 37
	panel._select_page(10)
	panel._add_area("FlowLod")
	panel.find_child("AreaFlowX", true, false).value = 2.5
	panel.find_child("AreaCenterZ", true, false).value = -6.0
	panel.find_child("AreaWidth", true, false).value = 8
	panel._select_page(9)
	var preset_ok := _test_presets(preview)
	print("CREST_PRESETS ", preset_ok)
	ok = ok and preset_ok
	panel._reset()
	await process_frame
	ok = ok and preview.tuning == preview.original
	ok = ok and not entry.has_node("Islet/WaterReflection") and not entry.has_node("Islet/UnderwaterPost")
	ok = ok and sea.get_parent().material_override.shader.resource_path.ends_with("/crest_surface.gdshader")
	panel._select_page(8)
	panel.find_child("Advanced", true, false).button_pressed = true
	panel.find_child("_ChopScales", true, false).value = 1.21
	panel.find_child("_GravityScales", true, false).value = 0.45
	panel.find_child("Model", true, false).item_selected.emit(1)
	RenderingServer.call_on_render_thread(_inspect_advanced.bind(preview))
	var advanced_ok: bool = await inspected
	ok = ok and advanced_ok
	panel._reset_fft()
	ok = ok and preview.tuning == preview.original
	preview.select_spectrum(preview.STORM_WAVES)
	await process_frame
	RenderingServer.call_on_render_thread(_inspect_swell.bind(preview, true))
	var combined: bool = await inspected
	ok = ok and combined
	if not _swell_before.is_empty():
		preview.tuning.heading = rad_to_deg(atan2(_wind_before.y, _wind_before.x)) + 90.0
		preview.tuning.speed = _wind_before.z * 3.6 + 12.0
		preview.apply_tuning()
		for frame in 8:
			await process_frame
		RenderingServer.call_on_render_thread(_inspect_wind.bind(preview))
		var wind_ok: bool = await inspected
		ok = ok and wind_ok
	preview.select_spectrum("Storm_FFT")
	RenderingServer.call_on_render_thread(_inspect_swell.bind(preview, false))
	var fft_only: bool = await inspected
	ok = ok and fft_only
	ok = ok and preview.tuning.spectrum == preview.spectra.Storm_FFT
	preview.reset_tuning()
	for page in [6, 7, 1, 2, 4, 3]:
		panel._select_page(page)
		await process_frame
		var key: String = ["", "_Damping", "_WaveFoamStrength", "flow_x", "_CurrentFrameWeightSoft", "", "_Crest_Smoothness", "probes"][page]
		panel.find_child(key, true, false).value = 0.25
	ok = ok and preview.floating._BuoyancyForceStrength > 0
	ok = ok and sea.get_parent().material_override.get_shader_parameter("_Crest_Smoothness") == 0.25
	panel.find_child("level", true, false).value = 0.15
	panel.find_child("clip", true, false).value = 1
	panel.find_child("shore", true, false).value = 2
	panel.find_child("paint", true, false).color_changed.emit(Color(1, 0, 0, 0.6))
	panel.find_child("shore_scattering", true, false).color_changed.emit(Color(0.2, 0.8, 0.7))
	panel.find_child("absorption", true, false).color_changed.emit(Color(0.3, 0.55, 0.6, 0.1))
	preview.apply_tuning()
	var result := {}
	for i in 40:
		await process_frame
		result = preview.sample_fields(sea.get_parent(), Vector2(4, -7), 0.2)
		if not result.is_empty() and result.FlowLod.x > 0.2 and i > 10:
			break
	print("CREST_LIVE_QUERY ", result)
	ok = ok and not result.is_empty() and result.FlowLod.x > 0.2 and result.LevelLod.x > 0.1 and result.DepthLod.y > 0.0
	ok = ok and result.ClipLod.x > 0.9 and result.AlbedoLod.w > 0.5
	ok = ok and result.AbsorptionLod.x > 0 and result.ScatteringLod.z > 0
	panel._reset_page()
	var pose := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 3.0), Vector3(4, 0, -7))
	ok = ok and preview.set_inputs([
		{"layer": "FlowLod", "transform": pose, "value": Vector4(0, 0.25, 0, 0), "_Queue": 1, "_Blend": 1},
		{"layer": "FlowLod", "transform": pose, "value": Vector4(0, 0.5, 0, 0), "_Queue": 0},
		{"layer": "ClipLod", "transform": pose, "_Primitive": 5},
	])
	for i in 40:
		await process_frame
		result = preview.sample_fields(sea.get_parent(), Vector2(4, -7), 0.2)
		if not result.is_empty() and result.FlowLod.y > 0.7:
			break
	print("CREST_INPUTS ", result)
	ok = ok and not result.is_empty() and absf(result.FlowLod.y - 0.75) < 0.01 and result.ClipLod.x > 0.5
	preview.set_inputs([])
	await process_frame
	ok = ok and preview.tuning.fields.flow_x == 0 and preview.tuning.dynamic._Damping == 0.25
	panel._select_page(5)
	panel.find_child("meniscus", true, false).value = 0
	panel.find_child("mirror", true, false).value = 1
	await process_frame
	await process_frame
	ok = ok and sea.get_parent().material_override.get_shader_parameter("reflection_active") == true
	ok = ok and not sea._camera._line.visible
	var original_camera := root.get_camera_3d()
	var underwater := Camera3D.new()
	root.add_child(underwater)
	underwater.position = Vector3(4, sea.contacts.level - 0.6, -7)
	underwater.make_current()
	panel.find_child("side", true, false).value = 2
	panel.find_child("meniscus", true, false).value = 1
	await process_frame
	await process_frame
	ok = ok and sea._camera._line.visible and sea._camera._quad.visible
	ok = ok and sea._camera._volume.get_shader_parameter("crest_flow") == preview.flow
	ok = ok and sea._camera._volume.get_shader_parameter("crest_time") > 0
	ok = ok and sea.get_parent().material_override.get_shader_parameter("reflection_active") == true
	original_camera.make_current()
	underwater.queue_free()
	panel._reset_page()
	await process_frame
	await process_frame
	ok = ok and sea.get_parent().material_override.get_shader_parameter("reflection_active") == false
	var calm_test := OS.get_cmdline_user_args().has("--calm-test")
	var fft_before := 0
	if calm_test:
		preview.select_spectrum(preview.STORM_WAVES)
		panel._select_page(0)
		var calm := panel.find_child("CalmWater", true, false) as CheckBox
		if not calm or calm.button_pressed:
			quit(1)
			return
		calm.button_pressed = true
		for i in 6:
			await process_frame
		fft_before = preview._sim.fft_dispatches
		var still := 0.0
		var samples := 0
		for i in 20:
			await process_frame
			var point: Dictionary = preview.sample_fields(sea.get_parent(), Vector2(12, 12), 0.2)
			if not point.is_empty():
				samples += 1
				still = maxf(still, absf(point.AnimatedWavesLod.y))
		print("CALM_WATER samples=", samples, " max_height=", still)
		ok = ok and samples > 10 and still < 0.001 and preview.calm_water
		var picture := root.get_texture().get_image()
		picture.resize(960, 540)
		picture.save_png("res://.godot/calm-panel.png")
	var probes := []
	for i in 20:
		var probe := Node3D.new()
		root.add_child(probe)
		probes.append(probe)
	var shadows: Array[float] = []
	for frame in 24:
		await process_frame
		shadows.clear()
		for i in probes.size():
			var point := Vector2.RIGHT.rotated(i * 2.4) * (0.1 + i * 0.33)
			var sample: Dictionary = preview.sample_fields(probes[i], point, 0.2)
			if not sample.is_empty():
				shadows.append(sample.ShadowLod.y)
	print("CREST_VISIBILITY hard occlusion ", shadows)
	ok = ok and shadows.size() > 10 and shadows.min() < 0.4 and shadows.max() > 0.5
	var island := entry.get_node("Islet")
	var level: float = sea.contacts.level
	var slime = island.respawn_slime(Vector3(4, level, -7), 0.0, level)
	var peak := 0.0
	var lift := 0.0
	var valid := 0
	for frame in 60:
		await process_frame
		var position: Vector3 = slime.body_center()
		if frame == 15:
			slime.apply_central_impulse(Vector3.RIGHT * slime.total_mass)
		var sample: Dictionary = preview.sample_fields(slime, Vector2(position.x, position.z), sea.contacts.radius)
		if not sample.is_empty():
			peak = maxf(peak, absf(sample.DynamicWavesLod.x))
			lift = maxf(lift, slime.water_force.y)
			valid += 1
	print("CREST_SWIM samples=", valid, " peak=", peak, " lift=", lift, " position=", slime.body_center())
	ok = ok and peak > 0 and lift > 0 and valid > 0 and slime.body_center().is_finite()
	var hull_ok := await _check_hull(island, level, sea.contacts)
	preview.tuning.lift.model = 1
	var normal_ok := await _check_hull(island, level, sea.contacts)
	ok = ok and hull_ok and normal_ok
	if calm_test:
		var skipped: bool = preview._sim.fft_dispatches == fft_before
		panel.find_child("CalmWater", true, false).button_pressed = false
		for i in 6:
			await process_frame
		var resumed: bool = preview._sim.fft_dispatches > fft_before and preview.selected == preview.STORM_WAVES
		print("CALM_FFT skipped=", skipped, " resumed=", resumed)
		ok = ok and skipped and resumed and not preview.calm_water
	print("CREST_PANEL_PASS ", ok)
	quit(int(not ok))


func _test_presets(preview: RefCounted) -> bool:
	var store := preload("res://scripts/environment/crest_presets.gd")
	var renderer: String = preview.sample_name
	preview.sample_name = "Probe%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var path := store.path_for(preview, 0)
	var ok := store.save(preview, 0) == OK
	var inspector := preload("res://scripts/environment/crest_water_preset.gd").new()
	inspector.renderer = preview.sample_name
	ok = ok and inspector.read_slot() and inspector._get_property_list().size() > 14
	inspector.set("tuning/spectrum/_PowerLogarithmicScales/4", -3.25)
	ok = ok and inspector.write_slot()
	preview.set_inputs([])
	preview.reset_tuning()
	ok = ok and store.load_slot(preview, 0) and preview.tuning.speed == 37
	ok = ok and preview.tuning.spectrum._PowerDisabled[4]
	ok = ok and preview.tuning.spectrum._PowerLogarithmicScales[4] == -3.25
	ok = ok and preview.area_inputs.size() == 1
	ok = ok and preview.area_inputs[0].value == Vector4(2.5, 0, 0, 0)
	ok = ok and preview.area_inputs[0].transform.origin == Vector3(0, 0, -6)
	ok = ok and preview.area_inputs[0].transform.basis.get_scale() == Vector3(8, 4, 4)
	preview.set_inputs([])
	var bad := store.snapshot(preview)
	bad.tuning.spectrum._PowerDisabled.clear()
	ok = ok and not store.restore(preview, bad)
	ok = ok and preview.tuning.spectrum._PowerDisabled.size() == 14
	preview.sample_name = renderer
	ok = ok and not store.restore(preview, bad)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	return ok


func _check_hull(island: Node, level: float, contacts: Node) -> bool:
	var hull := RigidBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 0.3, 1.2)
	collider.shape = box
	hull.add_child(collider)
	hull.collision_mask = 0
	hull.collision_layer = 0
	hull.position = Vector3(4, level - 0.12, -7)
	hull.rotation.x = 0.32
	hull.linear_velocity = Vector3.RIGHT
	var buoyancy := preload("res://scripts/environment/rigid_water_body.gd").new()
	buoyancy.configure(hull, collider, {"level": level}, 0.5, 0.0, null)
	island.add_child(hull)
	var wet := 0
	var pitch := 0.0
	var submitted := false
	for frame in 30:
		await physics_frame
		if buoyancy.step(1.0 / Engine.physics_ticks_per_second):
			wet += 1
		pitch = maxf(pitch, absf(hull.angular_velocity.x))
		var id := hull.get_instance_id() & 0x7fffffff
		if contacts.hulls.has(Vector2i(id, 1000)) and contacts.hulls.has(Vector2i(id, 1001)):
			var stern: Dictionary = contacts.hulls[Vector2i(id, 1000)]
			var bow: Dictionary = contacts.hulls[Vector2i(id, 1001)]
			submitted = submitted or (stern.position != bow.position and stern._Radius > 0 and bow._Radius > 0)
	print("CREST_HULL model=", contacts.sea.crest_preview.tuning.lift.model, " wet=", wet, " pitch_rate=", pitch, " submitted=", submitted)
	hull.queue_free()
	return wet > 0 and pitch > 0.001 and is_finite(pitch) and submitted


func _inspect_swell(preview: RefCounted, enabled: bool) -> void:
	var waves: PackedVector4Array = preview._sim.config.swell_waves
	if enabled and preview._sim.config.source_path == preview.Data.ISLAND_PATH:
		_swell_before = waves.duplicate()
		_wind_before = preview._sim._before[341]
		_clock_before = preview._sim.time
	print("CREST_SWELL packed=", waves.size())
	inspected.emit.call_deferred(waves.size() > 14 if enabled else waves.is_empty())


func _inspect_wind(preview: RefCounted) -> void:
	var wind: Vector4 = preview._sim._before[341]
	var turn := wrapf(atan2(wind.y, wind.x) - atan2(_wind_before.y, _wind_before.x), -PI, PI)
	var stable: bool = preview._sim.config.swell_waves == _swell_before
	print("CREST_WIND degrees=", rad_to_deg(turn), " swell_stable=", stable)
	inspected.emit.call_deferred(stable and preview._sim.time > _clock_before
			and turn > 0.0 and turn < PI / 2 and wind.z > _wind_before.z and wind.z < _wind_before.z + 12.0 / 3.6)


func _inspect_advanced(preview: RefCounted) -> void:
	var params: PackedVector4Array = preview._sim.config.fft_parameters()
	inspected.emit.call_deferred(is_equal_approx(params[3].y, 1.21) and is_equal_approx(params[3].z, 0.45)
			and is_finite(params[8].x) and params[8].x > 0)


func _inspect(preview: RefCounted) -> void:
	var params: PackedVector4Array = preview._sim.config.fft_parameters()
	inspected.emit.call_deferred(is_equal_approx(params[0].z, 37.0 / 3.6) and params[7].x == 0.0)
