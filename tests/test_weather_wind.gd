extends SceneTree

const State := preload("res://scripts/environment/weather_state.gd")
const Preview := preload("res://scripts/environment/crest_preview.gd")
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(id: String, passed: bool) -> void:
	print("PASS_", id, "=", passed)
	failed = failed or not passed


func _run() -> void:
	var state := State.new()
	state.configure(JSON.parse_string(FileAccess.get_file_as_string("res://data/render.json")), "sunset", 0.0)
	_check("default_mean", is_equal_approx(state.wind().x * 3.6, 10.0) and is_zero_approx(state.wind().y))
	state.adjust({"wind_speed": 8.0, "gust": 0.7})
	var upwind := state.local_wind(Vector3.ZERO)
	state.step(0.25, Vector3.ZERO)
	_check("travelling_gust", upwind.is_equal_approx(state.local_wind(Vector3(2, 0, 0)))
			and state.quick_wind.x > state.slow_wind.x and state.slow_wind.x > 0)
	state.adjust({"heading": 180.0})
	state.step(0.09, Vector3.ZERO)
	_check("reversal", state.quick_wind.x < 0 and state.slow_wind.x > 0)
	state.adjust({"wind_speed": 0.0})
	state.step(5.0, Vector3.ZERO)
	_check("recovery", state.local_wind(Vector3.ONE) == Vector3.ZERO and state.slow_wind.length() < 0.001)
	var preview := Preview.new()
	preview.sample_name = "Wakes"
	preview.receive_wind(20.0, 270.0)
	_check("reference", not preview.follows_weather() and preview._island_wind == Vector2(20, -90))
	preview.sample_name = "Island"
	preview.wind_override = true
	preview.receive_wind(10.0, 90.0)
	_check("water_override", not preview.follows_weather())
	preview.follow_weather()
	_check("water_release", preview.follows_weather() and preview._island_wind == Vector2(10, 90))
	if DisplayServer.get_name() != "headless":
		await _play()
	quit(int(failed))


func _play() -> void:
	seed(2485)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	entry.get_node("Islet").pilgrim_armor = true
	root.add_child(entry)
	current_scene = entry
	var island := entry.get_node("Islet")
	var sea := island.get_node("Water/Sea")
	# Isolate the undisturbed basin from local floating items. Keep the sea,
	# player, wind, terrain, depth and all water simulation steps live.
	var isolate := func():
		var hulls: Dictionary = sea.contacts.hulls
		for id in hulls.keys():
			var at: Vector3 = hulls[id].position
			if Vector2(at.x, at.z).distance_to(island.ORIGIN) < 5.0:
				hulls.erase(id)
	process_frame.connect(isolate)
	var start: Preview = sea.crest_preview
	for frame in 120:
		await process_frame
		if start.ready:
			break
	_check("live", start.ready and start.has_fft)
	if not start.ready:
		return
	var knight := island.course.get_node("Hero1") as Node3D
	var kiln := island.course.get_node("Kiln") as Node3D
	# The renderer can be ready before the streamed knight has settled its
	# initial pose. Compare exact transforms only after that startup phase.
	for tick in 45:
		await physics_frame
	var home := knight.global_transform
	var hearth := kiln.global_transform
	var spectrum := start.selected
	var swell: int = start._sim.config.swell_waves.size()
	island.adjust_weather({"heading": 90.0, "gust": 1.0})
	await process_frame
	await RenderingServer.frame_post_draw
	var spectrum_data: Dictionary = start._sim.config.renderer
	_check("sea_turn", is_equal_approx(spectrum_data._WindSpeed, 10.0)
			and is_equal_approx(spectrum_data._WindDirection, 90.0)
			and start.selected == spectrum and start._sim.config.swell_waves.size() == swell)
	for direction in [0, 180]:
		island.adjust_weather({"wind_speed": 8.0, "heading": direction, "gust": 0.0})
		for frame in 45:
			await process_frame
		var sign_x := 1.0 if direction == 0 else -1.0
		_check("kiln_%d" % direction, knight.wind_receiver != null and knight.wind_receiver.cape.wind.x * sign_x > 0.0
				and kiln._flames[0].rotation.z * sign_x < 0.0 and kiln.has_node("Smoke")
				and knight.global_transform == home and kiln.global_transform == hearth)
	start.wind_override = true
	island.adjust_weather({"wind_speed": 0.0, "heading": 90.0})
	await process_frame
	_check("independent", is_equal_approx(start.tuning.speed, 28.8) and knight.wind_receiver.cape.wind.length() < 0.001)
	start.follow_weather()
	_check("return", is_zero_approx(start.tuning.speed) and start.tuning.heading == 90.0)
	var regions := island.get_node("OceanRegions")
	for speed in [0.0, 8.0]:
		island.adjust_weather({"wind_speed": speed})
		var lake := {}
		var peak := Vector2.ZERO
		for frame in 90:
			await physics_frame
			lake = start.sample_fields(regions, island.ORIGIN, 0.2, 760)
			if not lake.is_empty():
				peak.x = maxf(peak.x, absf(lake.AnimatedWavesLod.y))
				peak.y = maxf(peak.y, Vector2(lake.FlowLod.x, lake.FlowLod.y).length())
		print("LAKE m/s=", speed, " peak (m, m/s)=", peak)
		_check("protected_lake_%d" % int(speed), not lake.is_empty() and peak.x < 0.01 and peak.y < 0.01)
	var player: Node3D = island.course.player_state
	process_frame.disconnect(isolate)
	player.spawn("water", Vector3(island.ORIGIN.x, 0.85, island.ORIGIN.y))
	island.adjust_weather({"rain": 0.9, "heading": 0.0})
	var local_wake := 0.0
	var incoming := 0.0
	for frame in 110:
		await physics_frame
		if frame == 52:
			island.adjust_weather({"wind_speed": 0.0, "rain": 0.0})
		var sample := start.sample_fields(regions, island.ORIGIN, 0.2, 760)
		if frame >= 52 and not sample.is_empty():
			incoming = maxf(incoming, absf(sample.after_animated.y))
			local_wake = maxf(local_wake, absf(sample.AnimatedWavesLod.y))
	_check("swim_after_rain", local_wake > 0.0 and incoming < 0.01 and island.weather.precipitation._tail == 0)
	var reach: Vector3 = regions.river.global_position + Vector3(-7, 0, -0.9)
	player.spawn("water", reach + Vector3.UP * 1.9)
	island.adjust_weather({"rain": 0.9, "heading": 0.0, "wind_speed": 8.0})
	for frame in 70:
		await physics_frame
	for direction in [0, 180]:
		island.adjust_weather({"heading": direction})
		var before: Vector3 = player.body.body_center()
		var river := {}
		var wake := 0.0
		for frame in 90:
			await physics_frame
			river = start.sample_fields(regions, Vector2(reach.x, reach.z), 0.2, 761)
			var position: Vector3 = player.body.body_center()
			var sample := start.sample_fields(regions, Vector2(position.x, position.z), 0.2, 762)
			if not sample.is_empty():
				wake = maxf(wake, absf(sample.DynamicWavesLod.x))
		var after: Vector3 = player.body.body_center()
		print("RIVER ", direction, " ", before, " -> ", after, " flow=", river.get("FlowLod"), " wake=", wake)
		_check("current_%d" % direction, not river.is_empty() and river.FlowLod.x > 0.01 and after.x > before.x
				and wake > 0.0 and island.weather.precipitation._tail > 0)
	island.adjust_weather({"rain": 0.0, "temperature": -3.0, "snow": 1.0})
	player.spawn("primitive", reach + Vector3.UP * 1.9)
	for frame in 68:
		await physics_frame
	# Keep the original full-volume drop at the split. Its 0.5 m radius
	# intersects the 0.695 m bed, so it can rebound above the raised
	# surface before the first GPU result. Check every wet observation.
	player.spawn("primitive", reach + Vector3.UP * 0.82)
	var full := await _snow_window(island, player)
	_check("raised_river_contact", full.touched > 0 and full.clear)
	# A half-volume primitive fits under the water just upstream of the
	# centre rock without penetrating the bed. Require real immersion.
	_check("river_resize", player.resize(0.5))
	var pool: Vector3 = regions.river.global_position + Vector3(-0.25, 0.82, -0.12)
	_check("river_spawn_clear", player._fits("primitive", pool, player.volume_ratio))
	player.spawn("primitive", pool)
	var split := await _snow_window(island, player)
	_check("raised_river_no_snow", split.submerged > 0 and split.clear)
	var bank: ShaderMaterial = regions.river.terrain_mesh.material_override
	_check("bank_local_waterline", bank == island._material_library.get_material("river_bank")
			and bank.get_shader_parameter("has_waves")
			and bank.get_shader_parameter("crest_displacement") == island.get_node("Water").material_override.get_shader_parameter("crest_displacement"))


func _snow_window(island: Node3D, player: Node3D) -> Dictionary:
	var surfaces = island.weather.surfaces
	var contacts = surfaces._contacts
	var touched := 0
	var submerged := 0
	var clear := true
	for frame in 45:
		await physics_frame
		var sample = surfaces.moving[player.body.get_instance_id()]
		var height: float = sample.position().y - surfaces._water_level
		if contacts.lift > 0.0 and player.body.touches_water():
			touched += 1
		if contacts.wet and height > 0.0 and height <= contacts.lift:
			submerged += 1
			clear = clear and not sample.exposed and sample.snow == 0.0
	print("RIVER snow volume=", player.volume_ratio, " touched=", touched, " submerged=", submerged)
	return {"touched": touched, "submerged": submerged, "clear": clear}
