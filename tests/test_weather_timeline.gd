extends SceneTree

const State := preload("res://scripts/environment/weather_state.gd")
const Schedule := preload("res://scripts/environment/weather_schedule.gd")
var failed := false
var sounds := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(id: String, passed: bool) -> void:
	print("PASS_", id, "=", passed)
	failed = failed or not passed


func _check_routes(settings: Dictionary) -> void:
	var invalid := settings.duplicate(true)
	invalid.weather_routes.sunset.next = {"missing": 1}
	_check("reject_route", not Schedule.new().configure(invalid, 1))
	var covered := {}
	for seed_value in [532, 1092, 5821]:
		var state := State.new()
		state.configure(settings, "sunset", 0.0)
		var schedule := Schedule.new()
		_check("valid_routes", schedule.configure(settings, seed_value))
		schedule.start(state)
		var other := Schedule.new()
		other.configure(settings, seed_value)
		var second := State.new()
		second.configure(settings, "sunset", 0.0)
		other.start(second)
		var consistent := true
		for i in 500:
			var previous := schedule.phase
			schedule.step(state)
			other.step(second)
			covered[schedule.phase] = true
			consistent = consistent and schedule.snapshot() == other.snapshot()
			if i == 0 and seed_value == 532:
				_check("no_opening_gate", schedule.phase == "cloudy")
			if previous == "storm":
				consistent = consistent and state.air.lightning == 0.0 and schedule.phase == "easing"
			if schedule.phase == "blizzard":
				consistent = consistent and previous == "snowfall" and state.air.rain == 0
			var duration: float = schedule.deadline - state.time
			state.step(duration, Vector3.ZERO)
			second.step(duration, Vector3.RIGHT * i)
			consistent = consistent and state.air == second.air and duration > 0
			if schedule.phase == "cold_clear":
				consistent = consistent and state.air.snow == 0 and state.air.temperature < 0
			if schedule.phase == "mist":
				consistent = consistent and state.air.rain == 0 and state.air.snow == 0
		_check("seeded_routes_%d" % seed_value, consistent)
	_check("route_coverage", covered.size() == settings.weather_routes.size())


func _check_long_weather(settings: Dictionary) -> void:
	var config := settings.duplicate(true)
	config.weather_routes.sunset.next = {"sunset": 1, "mist": 0}
	config.weather_routes.rainy.next = {"rainy": 1}
	for preset in ["sunset", "rainy"]:
		var state := State.new()
		state.configure(config, preset, 0.0)
		var schedule := Schedule.new()
		schedule.configure(config, 532)
		schedule.start(state)
		var stable := true
		for second in 2881:
			schedule.step(state)
			state.step(1.0, Vector3.ZERO)
			stable = stable and schedule.phase == preset and (state.air.rain > 0) == (preset == "rainy")
		_check("two_days_" + preset, stable)
	var cold := State.new()
	cold.configure(config, "blizzard", 0.0)
	var snow := Schedule.new()
	snow.configure(config, 532)
	snow.start(cold)
	var ground := preload("res://scripts/environment/weather_surfaces.gd").Deposit.new(0.075)
	var retained := false
	for i in 240:
		snow.step(cold)
		cold.step(1.0, Vector3.ZERO)
		ground.advance(cold.air, 1.0)
		if snow.phase == "cold_clear" and cold.air.snow == 0:
			retained = ground.snow > 0
		if retained and ground.snow == 0:
			break
	_check("cold_recovery", retained and ground.snow == 0 and ground.wet > 0)


func _check_day_controls(menu: Node, weather: Node) -> void:
	var slider := menu.find_child("DayTime", true, false) as HSlider
	var pause := menu.find_child("DayPause", true, false) as Button
	var speed := menu.find_child("DaySpeed", true, false) as OptionButton
	var start: float = weather.state.time
	pause.pressed.emit()
	slider.value = 1439
	speed.select(speed.get_item_index(60))
	speed.item_selected.emit(speed.selected)
	menu._close()
	for i in 4:
		await physics_frame
	menu._open()
	_check("gm_clock_pause", weather.day_paused and weather.state.time > start
			and slider.value == 1439 and speed.get_selected_id() == 60 and pause.button_pressed)
	weather.begin_recording()
	await physics_frame
	slider.value = 360
	await physics_frame
	pause.pressed.emit()
	await physics_frame
	var end_hour: float = weather.hour()
	_check("gm_clock_speed", is_equal_approx(end_hour, 6.0 + 1.0 / Engine.physics_ticks_per_second))
	weather.stop()
	pause.pressed.emit()
	slider.value = 720
	weather.replay()
	menu._gm._process(0)
	_check("gm_clock_lock", not slider.editable and speed.disabled and pause.disabled)
	weather.set_day_minute(0)
	weather.set_day_speed(1)
	weather.toggle_day_pause()
	await physics_frame
	_check("gm_clock_replay_pause", is_equal_approx(weather.hour(), 1439.0 / 60.0))
	await physics_frame
	_check("gm_clock_replay_seek", weather.hour() == 6.0)
	await physics_frame
	_check("gm_clock_replay_speed", weather.hour() == end_hour)
	weather.stop()
	menu._gm._process(0)
	_check("gm_clock_return", weather.hour() == 12.0 and weather.day_paused
			and weather.day_speed == 60 and slider.editable and not pause.disabled and not speed.disabled)
	slider.value = 1439
	pause.pressed.emit()
	weather.tick_day(0.05)
	_check("gm_clock_rollover", is_equal_approx(weather.hour(), 2.0 / 60.0))
	speed.item_selected.emit(speed.get_item_index(1))
	slider.value = 1080


func _run() -> void:
	var settings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/render.json"))
	_check_routes(settings)
	_check_long_weather(settings)
	var state := State.new()
	state.configure(settings, "sunset", 0.7)
	var initial := state.snapshot()
	_check("invalid", State.resolve(settings, "unknown").is_empty()
			and not state.adjust({"rain": 0.2, "snow": NAN}) and not state.select("typo")
			and not state.adjust({"wind": 2.0}) and not state.adjust({"fog": -0.1})
			and state.snapshot() == initial)
	state.select("sleet")
	_check("sleet", state.air.rain > 0 and state.air.snow > 0 and state.wetness == 0.7)
	state.adjust({"rain": 0.0, "snow": 0.0, "heading": 350.0})
	state.adjust({"rain": 1.0, "heading": 10.0}, 1.0)
	state.step(0.5, Vector3.ZERO)
	_check("short_heading", is_zero_approx(state.air.heading) and state.air.rain == 0.5)
	state.adjust({"rain": 0.0}, 0.5)
	state.step(0.25, Vector3.ZERO)
	_check("retarget", state.air.rain == 0.25 and state.air.heading == 5.0)
	state.step(0.25, Vector3.ZERO)
	_check("endpoint", state.air.rain == 0.0 and state.air.heading == 10.0)
	state.thunder.connect(func(_at): sounds += 1)
	state.strike(Vector3(343, 0, 0), Vector3.ZERO)
	state.step(0.5, Vector3.ZERO)
	state.held = true
	var held := state.snapshot()
	state.step(4, Vector3.ONE)
	_check("hold", state.snapshot() == held and sounds == 0)
	state.held = false
	state.step(0.51, Vector3.ZERO)
	state.step(0.1, Vector3.ZERO)
	_check("one_thunder", sounds == 1)
	state.select("storm")
	var before := state.snapshot()
	for i in 1800:
		state.step(1.0 / 60, Vector3(i, 0, 0))
	var after := state.snapshot()
	state.restore(before)
	for i in 1800:
		state.step(1.0 / 60, Vector3(i, 0, 0))
	_check("events", state.snapshot() == after and state.events.size() > 2)

	var game := preload("res://scenes/play_test.tscn").instantiate()
	game.get_node("Islet").weather_seed_override = 1092
	root.add_child(game)
	await physics_frame
	var island := game.get_node("Islet")
	var weather: Node = island.weather
	_check("auto_start", weather.schedule.automatic and weather.schedule.sequence_seed() == 1092)
	var initial_schedule: Dictionary = weather.schedule.snapshot()
	_check("invalid_auto", not weather.change({"rain": 2.0}) and not weather.change({}, 1.0, "missing")
			and initial_schedule == weather.schedule.snapshot())
	var mainland_nest: bool = island.trial_region == -1 and island.pcg_plan.valley and island.pcg_plan.valley.mainland
	var expected_hour := (17 * 60 + 40) / 60.0 if mainland_nest else 18.0
	_check("day_start", is_equal_approx(weather.hour(), expected_hour))
	var rain: Node = weather.precipitation
	_check("shared_seed", weather.state.snapshot().seed == 1092
			and rain._rain.material_override.get_shader_parameter("particle_seed") == 95.5
			and rain._snow.material_override.get_shader_parameter("particle_seed") == 126.75)
	var rig: Node = island.get_node("WeatherRig")
	rig.streak_speed = 0.25
	weather.change({"rain": 1.0, "snow": 0.25})
	weather.advance(0.0)
	_check("onset_no_rings", rain._tail == 0)
	for i in 60:
		weather.advance(1.0 / 60.0)
	weather.publish()
	var drops: ShaderMaterial = rain._rain.material_override
	_check("roof_runoff", rain._runoff.visible and rain._runoff.mesh.get_surface_count() == 1
			and is_equal_approx(rain._runoff.material_override.get_shader_parameter("fall_phase"), 0.25))
	var flakes: ShaderMaterial = rain._snow.material_override
	var rebound: ShaderMaterial = rain._impacts.material_override
	var contacts: Texture2D = rebound.get_shader_parameter("contact_planes")
	_check("shared_contact_planes", contacts != null and contacts == drops.get_shader_parameter("contact_planes")
			and contacts.get_size() == Vector2(17, 17)
			and rain._impacts.multimesh.instance_count == contacts.get_width() * contacts.get_height() * rebound.get_shader_parameter("drops_per_cell")
			and rebound.get_shader_parameter("fall_rate") == 0.25)
	var impacts: Node = rain._impacts
	var eye: Vector3 = island.camera.global_position
	for tick in ceili(float(impacts.SIDE * impacts.SIDE) / impacts.BUDGET):
		impacts._physics_process(0.0)
	var rays: int = impacts.ray_count
	for rise in [1.1, 2.2, -1.1, 0.0]:
		island.camera.global_position = eye + Vector3.UP * rise
		impacts._physics_process(0.0)
		_check("rain_vertical_cache_%s" % rise, impacts._pending.is_empty()
				and impacts._cells.size() == impacts.SIDE * impacts.SIDE and impacts.ray_count == rays)
	var row: PackedVector3Array = island._sand_rows[2]
	var a: Vector3 = island._sand_rows[1][0]
	var sand_point := (a + row[0] + row[1]) / 3.0
	var sand: Plane = island.sand_plane(Vector2(sand_point.x, sand_point.z))
	_check("rain_generated_triangle", sand.normal.y > 0 and absf(sand.distance_to(sand_point)) < 0.0001)
	_check("rain_impact_field", rain._impacts.visible and rain._impacts.is_physics_processing()
			and rebound.get_shader_parameter("rebound") == true
			and rebound.get_shader_parameter("weather_shelter") == drops.get_shader_parameter("weather_shelter")
			and rebound.get_shader_parameter("wind") == drops.get_shader_parameter("wind"))
	_check("rain_rate", is_equal_approx(drops.get_shader_parameter("fall_phase"), 0.25)
			and drops.get_shader_parameter("fall_rate") == 0.25
			and is_equal_approx(flakes.get_shader_parameter("fall_phase"), weather.state.time)
			and flakes.get_shader_parameter("fall_rate") == 1.0)
	rig.streak_speed = 0.0
	weather.publish()
	_check("still_rain", drops.get_shader_parameter("fall_phase") == 0.0
			and drops.get_shader_parameter("fall_rate") == 0.0 and rain._tail == rain.RING_TICKS)
	rig.streak_speed = 1.0
	var established: Dictionary = rain.snapshot()
	weather.change({"rain": 0.0, "snow": 0.0})
	weather.advance(1.0 / 60.0)
	_check("rain_outlasts_drops", established.tail == rain.RING_TICKS and rain._tail == rain.RING_TICKS - 1
			and not rain._runoff.visible
			and not rain._impacts.visible and not rain._impacts.is_physics_processing()
			and not rain._rain.visible and rain._rainfall[rain._tick % rain.RING_TICKS] == 0)
	weather.advance(1.0)
	_check("rings_expire", rain._tail == 0 and not rain._rainfall.has(1.0))
	var menu := island.get_node("WestTerrace/SlimePhysics")
	menu._open()
	await _check_day_controls(menu, weather)
	var auto := menu.find_child("AutoWeather", true, false) as Button
	var manual := menu.find_child("ManualWeather", true, false) as Button
	var hold := menu.find_child("HoldWeather", true, false) as Button
	var quick := menu.find_child("Weather", true, false) as Button
	_check("gm_manual", manual.is_visible_in_tree() and manual.button_pressed and not auto.button_pressed)
	auto.pressed.emit()
	hold.pressed.emit()
	_check("gm_auto_hold", weather.schedule.automatic and auto.button_pressed and not manual.button_pressed
			and weather.state.held and hold.button_pressed)
	hold.pressed.emit()
	manual.pressed.emit()
	_check("gm_manual_release", not weather.schedule.automatic and manual.button_pressed and not weather.state.held)
	auto.pressed.emit()
	quick.pressed.emit()
	_check("gm_quick_rain", manual.button_pressed and weather.state.air.rain > 0.0)
	quick.pressed.emit()
	_check("gm_quick_clear", weather.state.air.rain == 0.0 and not auto.button_pressed)
	menu.find_child("WeatherPanel", true, false).pressed.emit()
	var panel := menu.find_child("WeatherControls", true, false)
	panel._mode_button.pressed.emit()
	menu._gm._process(0)
	_check("resume_auto", weather.schedule.automatic and auto.button_pressed)
	weather.inspect("held", 1.0)
	var frozen: Dictionary = weather.schedule.snapshot()
	weather.advance(400.0)
	_check("auto_hold", frozen == weather.schedule.snapshot())
	weather.inspect("held", 0.0)
	panel._move(0.3, "fog")
	menu._gm._process(0)
	_check("manual_takeover", not weather.schedule.automatic and manual.button_pressed)
	panel._move(36.0, "wind_speed")
	_check("controls", weather.state.air.fog == 0.3 and weather.state.air.wind_speed == 10.0
			and weather.state.air.rain == 0.0)
	menu._close()
	menu._open()
	panel._process(0)
	_check("panel_reopen", panel.visible and is_equal_approx(panel._sliders.fog.value, 0.3)
			and is_equal_approx(panel._sliders.wind_speed.value, 36.0))
	panel._presets.select(1)
	panel._apply(true)
	_check("preset", island.weather_preset == "rainy")
	menu._close()
	weather.set_automatic(true)
	weather.schedule.deadline = weather.state.time + 0.04
	weather.begin_recording()
	for i in 6:
		await physics_frame
	var chosen: Dictionary = weather.schedule.snapshot()
	weather.change({"fog": 0.15})
	var air: Dictionary = weather.state.air.duplicate()
	for i in 4:
		await physics_frame
	_check("manual_stable", weather.state.air == air)
	weather.set_automatic(true)
	for i in 5:
		await physics_frame
	weather.stop()
	var auto_goal: Dictionary = weather.schedule.snapshot()
	var auto_state: Dictionary = weather.state.snapshot()
	weather.replay()
	for i in 6:
		await physics_frame
	_check("replay_choice", chosen == weather.schedule.snapshot())
	for i in 9:
		await physics_frame
	_check("replay_auto", auto_goal == weather.schedule.snapshot() and auto_state == weather.state.snapshot())
	weather.stop()
	_check("auto_return", auto_goal == weather.schedule.snapshot())
	island.set_weather("rainy")
	weather.begin_recording()
	var start_hour: float = weather.hour()
	island.adjust_weather({"rain": 0.0, "heading": 90.0}, 0.4)
	for i in 12:
		await physics_frame
	weather.inspect("held", 1.0)
	var midpoint: float = weather.state.time
	var held_hour: float = weather.hour()
	for i in 5:
		await physics_frame
	_check("weather_hold", weather.state.time == midpoint)
	_check("day_during_hold", weather.hour() > held_hour)
	weather.inspect("held", 0.0)
	island.strike_weather(Vector3(110, 0, 0))
	for i in 16:
		await physics_frame
	weather.stop()
	var goal: Dictionary = weather.state.snapshot()
	var ring_goal: Dictionary = rain.snapshot()
	var count: int = weather._frames.size()
	var return_view: Transform3D = island.camera.global_transform
	var return_fov: float = island.camera.fov
	var recorded_hour: float = weather.hour()
	weather.replay()
	_check("start_hour", is_equal_approx(weather.hour(), start_hour))
	for i in count:
		await physics_frame
	for key in goal:
		if weather.state.snapshot()[key] != goal[key]:
			print("REPLAY_MISMATCH ", key, " ", goal[key], " -> ", weather.state.snapshot()[key])
	_check("replay", weather.state.snapshot() == goal and is_zero_approx(weather.state.air.rain))
	_check("rain_replay", rain.snapshot() == ring_goal)
	_check("replay_hour", is_equal_approx(weather.hour(), recorded_hour))
	weather.stop()
	_check("live_hour", weather.hour() > recorded_hour)
	_check("camera_return", island.camera.global_transform.is_equal_approx(return_view) and island.camera.fov == return_fov)
	menu._open()
	panel._replay.pressed.emit()
	menu._gm._process(0)
	_check("gm_replay_lock", auto.disabled and manual.disabled and hold.disabled and quick.disabled)
	menu._close()
	_check("playing_from_menu", weather.replaying and not island.camera.is_physics_processing())
	for i in count + 2:
		await physics_frame
	_check("orbit_after_replay", not weather.replaying and island.camera.is_processing_input()
			and island.camera.is_physics_processing())
	menu._open()
	panel._replay.pressed.emit()
	panel._replay.pressed.emit()
	_check("menu_keeps_input", not weather.replaying and not island.camera.is_processing_input())
	menu._close()
	paused = true
	var paused_at: float = weather.state.time
	var paused_hour: float = weather.hour()
	for i in 5:
		await physics_frame
	_check("pause", weather.state.time == paused_at)
	_check("day_pause", weather.hour() == paused_hour)
	paused = false
	weather.inspect("held", 1.0)
	for fps in [30, 120]:
		weather._live_minutes = 1080.0
		for sample in [[120, 20], [240, 0], [240, 4], [840, 18]]:
			for step in sample[0] * fps:
				weather.tick_day(1.0 / fps)
			var error := wrapf(weather.hour() - sample[1] + 12.0, 0.0, 24.0) - 12.0
			_check("day_%d_%d" % [fps, sample[1]], absf(error) < 0.000001)
	game.free()
	quit(1 if failed else 0)
