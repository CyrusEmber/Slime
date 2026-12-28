extends SceneTree
## Run with capture.py --fixed-fps 60 --script res://tools/check_ocean_regions.gd
const CrestData := preload("res://scripts/environment/crest_data.gd")

var failed := false


func _initialize() -> void:
	create_timer(180.0).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failed = true


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	_check(image.save_png("res://.godot/ocean-" + label + ".png") == OK, label)


func _run() -> void:
	seed(2485)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	var island := entry.get_node("Islet")
	var regions := island.get_node("OceanRegions")
	var sea := island.get_node("Water/Sea")
	var menu := island.get_node("WestTerrace/SlimePhysics")
	var player: Node3D = island.course.player_state
	for frame in 120:
		await process_frame
		if sea.crest_preview.ready and sea.get_parent().visible:
			break
	_check(regions.districts.size() == 30 and regions.presets.size() == 31, "Missing districts")
	_check(not regions.visible and sea.get_parent().visible, "Kingdom has the ocean without F3 fixtures")
	var flow_side: int = sea.crest_preview._sim.config.layers[CrestData.FLOW].size_px
	var flow_map: Texture2DArrayRD = sea.crest_preview.flow
	_check(flow_map.get_width() == flow_side and flow_map.get_height() == flow_side,
			"FlowLod must reach the material at its own resolution")
	_check(is_instance_valid(regions.helm), "Missing controllable boat")
	var boat: RigidBody3D = regions.helm
	var river_state: RID = sea.river.solver.state[0]
	print("BOAT ", boat.global_position)
	menu._open()
	menu._gm._toggle_water()
	await process_frame
	await RenderingServer.frame_post_draw
	var window: Window = menu._gm._water_window
	_check(not window.is_embedded() and window.visible, "Native water window")
	_check(window.get_texture().get_image().save_png("res://.godot/ocean-menu.png") == OK, "Water menu")
	var gain := menu._gm._ocean.find_child("ShallowFoamGain", true, false) as HSlider
	_check(is_equal_approx(gain.value, 100.0), "Default shallow foam gain")
	var shore := menu._gm._ocean.find_child("ShallowShoreFoam", true, false) as HSlider
	_check(is_equal_approx(shore.value, 7.5), "Default shallow shore foam")
	menu._gm._places.select(regions.destinations.find("Lake"))
	menu._gm._travel()
	var lake := {}
	for i in 90:
		await physics_frame
		lake = sea.crest_preview.sample_fields(regions, island.ORIGIN, 0.2)
	print("LAKE ", player.body.body_center(), " ", lake.get("AnimatedWavesLod"), " ", lake.get("FlowLod"))
	var bank: Vector3 = player.body.body_center()
	_check(Vector2(bank.x, bank.z).distance_to(island.ORIGIN) < 5.0 and bank.y > 0, "Lake travel")
	_check(not lake.is_empty() and lake.DepthLod.x > 1.0 and absf(lake.AnimatedWavesLod.y) < 0.01
			and Vector2(lake.FlowLod.x, lake.FlowLod.y).length() < 0.01, "Calm central lake")
	await _shot("lake")
	regions.travel("Beach")
	# Sample the shallow sand strip. Depth-based shoreline foam alone used to average >1.
	var density := 0.0
	var samples := 0
	for frame in 110:
		await physics_frame
		for k in 12:
			var at := Vector2(6, -5 + (k - 6) * 0.4)
			var q: Dictionary = sea.crest_preview.sample_fields(regions, at, 0.2, 880 + k)
			if frame > 60 and not q.is_empty() and q.DepthLod.x > 0.0 and q.DepthLod.x < 0.65:
				density += q.FoamLod.x
				samples += 1
	print("BEACH foam ", density / maxi(samples, 1), " samples ", samples)
	_check(samples > 0 and density > 0.0 and density / samples < 0.5, "Beach foam overlap")
	menu._open()
	menu._gm._places.select(regions.destinations.find("River"))
	menu._gm._travel()
	var sample := {}
	var gauge := Vector2(regions.river.global_position.x - 7, regions.river.global_position.z - 0.9)
	for i in 240:
		await physics_frame
		sample = sea.crest_preview.sample_fields(regions, gauge, 0.2)
	print("RIVER ", player.body.body_center(), " ", sample.get("FlowLod"), " ", sample.get("AnimatedWavesLod"))
	_check(player.body.body_center().distance_to(regions.river.position) < 15, "River travel")
	_check(not sample.is_empty() and sample.FlowLod.x > 0.01, "No downstream current")
	await _shot("river")
	menu._open()
	gain.value = 180.0
	shore.value = 35.0
	menu._gm._water_options.select(regions.presets.keys().find("Wakes"))
	await menu._gm._apply_water()
	_check(sea.crest_preview.sample_name == "Wakes", "GM water selection")
	_check(is_equal_approx(sea.get_parent().material_override.get_shader_parameter("shallow_shore_share"),
			0.35), "Shallow shore foam survives water switch")
	_check(is_equal_approx(sea.crest_preview._sim.shallow_foam_gain, 1.8), "Solver foam survives switch")
	gain.value = 100.0
	shore.value = 7.5
	window.close_requested.emit()
	_check(not window.visible, "Close water window")
	menu._close()
	for id in regions.presets:
		if id == "Island":
			continue
		var ok: bool = await regions.select_water(id)
		_check(ok and sea.crest_preview.sample_name == id, "Water " + id)
		_check(current_scene == entry and regions.helm == boat and sea.crest_preview._sim._beach, "World changed")
		_check(sea.crest_preview._sim.river.solver.state[0] == river_state, "River restarted")
		if not ok:
			break
		await physics_frame
		regions.travel(id)
		var district: Node3D = regions.districts[id]
		var peak := 0.0
		var result := {}
		var at := Vector2(district.position.x, district.position.z)
		var frames := 180 if not district.actors.is_empty() else (120 if id == "Ripples" else 60)
		for i in frames:
			await physics_frame
			if i == 11:
				_check(island.camera.global_position.distance_to(player.body.body_center()) < 12.0, "Follow " + id)
			result = sea.crest_preview.sample_fields(regions, at, 0.1)
			if not result.is_empty():
				peak = maxf(peak, absf(result.DynamicWavesLod.x))
		_check(district.is_visible_in_tree() and _sample_ok(district, sea, result, peak), "Sample " + id)
		print("VISIT ", id, " ", player.body.body_center(), " eye=", island.camera.global_position)
		_check(island.camera.global_position.distance_to(player.body.body_center()) < 12.0, "Follow " + id)
		_check(player.body.body_center().distance_to(regions.districts[id].position) < 160, id)
		if id in ["Main", "Wakes", "Boats", "Stylized", "Waterfall"]:
			await _shot(id)
		if id == "Boat":
			await _shot("Boat")
			menu._open()
			menu._gm._helm()
			var forward := -boat.global_basis.z
			var speed := boat.linear_velocity.dot(forward)
			var key := InputEventKey.new()
			key.keycode = KEY_W
			key.pressed = true
			Input.parse_input_event(key)
			for i in 90:
				await physics_frame
			key.pressed = false
			Input.parse_input_event(key)
			print("HELM speed ", speed, " -> ", boat.linear_velocity.dot(forward))
			_check(boat.linear_velocity.dot(forward) > speed, "Forward thrust")
			_check(boat.player and boat.was_wet, "Boat control and buoyancy")
			await _shot("helm")
			menu._open()
			menu._gm._helm()
			_check(not boat.player and island.camera.is_physics_processing(), "Release helm")
	_check(await regions.select_water("Island"), "Restore island")
	await physics_frame
	regions.travel("Home")
	for i in 12:
		await physics_frame
	_check(player.body.body_center().distance_to(player.checkpoint) < 3.0, "Home")
	_check(not regions.visible, "No F3 test geometry on return")
	# The stretched west beach crosses the old x=-64 bed edge and the valley tile.
	player.spawn("primitive", Vector3(-72.51, 3.34, 43.31))
	var west := PackedVector2Array()
	for anchor in [Vector2(-65, 30), Vector2(-68, 26), Vector2(-73, 18), Vector2(-79, 8)]:
		var closest := Vector2.INF
		for point: Vector2 in island._coastline:
			if point.distance_squared_to(anchor) < closest.distance_squared_to(anchor):
				closest = point
		west.append(closest)
	var depths := {}
	var speed := 0.0
	for frame in 150:
		await physics_frame
		for k in west.size():
			var point := west[k]
			var q: Dictionary = sea.crest_preview.sample_fields(regions, point, 0.125, 970 + k)
			if frame > 60 and not q.is_empty():
				depths[k] = q.DepthLod.x
				speed = maxf(speed, Vector2(q.FlowLod.x, q.FlowLod.y).length())
	print("WEST depths ", depths, " peak speed ", speed)
	for k in west.size():
		_check(absf(depths.get(k, INF)) < 0.05, "West island waterline %d" % k)
	_check(speed > 0.0, "West island shallow flow")
	print("OCEAN_REGIONS_PASS ", not failed)
	quit(int(failed))


func _sample_ok(district: Node3D, sea: Node, result: Dictionary, peak: float) -> bool:
	var sample: String = district.sample
	var actors: Array = district.actors
	var emitter: Node = district.emitter
	var events: Node = district.events
	var tracks: Dictionary = district.tracks
	var sockets: Array = district.sockets
	var ok: bool = not result.is_empty() and sea.get_parent().visible and root.get_camera_3d() != null
	if sample.begins_with("Examples_"):
		var current: RefCounted = sea.crest_preview
		match current.sample_name:
			"Examples_TrailRenderer", "Examples_ParticlesRenderer":
				ok = ok and is_instance_valid(emitter) and emitter.published
			"Examples_ShaderGraphInput":
				ok = ok and current.source_inputs.any(func(item): return item.layer == "AnimatedWavesLod" and item.value.w == 6)
			"Examples_Wake":
				ok = ok and tracks.size() == 2 and sockets.size() == 1 and "DynamicWavesLod" in current.enabled_layers
			"Examples_Color":
				ok = ok and current.source_inputs.size() >= 2 and "AbsorptionLod" in current.enabled_layers and "ScatteringLod" in current.enabled_layers
			"Examples_Albedo":
				ok = ok and "AlbedoLod" in current.enabled_layers and not current.source_inputs.is_empty()
			"Examples_OverrideGlobalWaves":
				ok = ok and current.source_inputs.any(func(item): return item.layer == "AnimatedWavesLod" and item.value.w == 7)
			"Examples_WavePatch":
				ok = ok and current.has_fft and current.selected == "Wind Waves"
			"Examples_VaryingWaterLevel":
				ok = ok and "LevelLod" in current.enabled_layers and not current.source_inputs.is_empty()
	if sample.begins_with("Examples_") and sea.crest_preview.sample_name.begins_with("Examples_Audio"):
		ok = ok and events.updates > 0 and not events.audio.is_empty()
		print("CREST_AUDIO ", events.audio.size(), " streams, ", events.updates, " updates")
	if sample == "Ripples":
		ok = ok and peak > 0.0
	if sample == "Wakes":
		ok = ok and sockets.size() == 5 and tracks.size() == 1
		ok = ok and tracks.values()[0].pivot.position.z < tracks.values()[0].origin.z - 1.0
	if sample in ["Boats", "Boat"]:
		ok = ok and actors.size() == 5 and actors.any(func(body): return body.was_wet)
		for body in actors:
			print("CREST_BODY ", body.name, " wet=", body.was_wet, " position=", body.global_position,
					" control=", body.control, " player=", body.player)
			ok = ok and body.global_position.is_finite() and not body.freeze and body.was_wet
			ok = ok and not body.find_children("*", "CollisionShape3D", false, false).is_empty()
	if sample == "Boat":
		print("CREST_BOAT_INPUTS ", sea.crest_preview.source_inputs.size(), " attached=", district.attached.size())
		ok = ok and sea.crest_preview.source_inputs.size() == 4 and district.attached.size() == 1
	if sample == "Waterfall":
		ok = ok and sea.crest_preview.source_inputs.size() == 6 and result.get("LevelLod", Vector4.ZERO).x > 4.9
	if sample == "Main":
		ok = ok and district.meshes == 2
	if sample in ["Main", "Stylized"]:
		ok = ok and district.captured
	print("SAMPLE ", sample, " peak=", peak, " level=", result.get("LevelLod"), " ", ok)
	return ok
