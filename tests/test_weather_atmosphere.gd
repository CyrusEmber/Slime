extends SceneTree

const State := preload("res://scripts/environment/weather_state.gd")
var failed := false
var sounds := []


func _initialize() -> void:
	_run.call_deferred()


func _check(id: String, passed: bool) -> void:
	print("PASS_", id, "=", passed)
	failed = failed or not passed


func _run() -> void:
	var settings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/render.json"))
	var state := State.new()
	state.configure(settings, "storm", 0.0)
	state.thunder.connect(func(at: Vector3): sounds.append([state.time, at]))
	var near_point := Vector3(34.3, 0, 0)
	var far_point := Vector3(343, 0, 0)
	state.strike(near_point, Vector3.ZERO)
	state.step(0.05, Vector3.ZERO)
	var peak := state.flash_strength()
	state.reduced_flash = true
	_check("lower_peak", peak > state.flash_strength() and state.flash_strength() > 0.0)
	state.step(0.06, Vector3(100, 0, 0))
	_check("near_delay", sounds.size() == 1 and sounds[0][1] == near_point)
	state.strike(far_point, Vector3.ZERO)
	state.select("sunset")
	state.step(0.48, far_point)
	var pending := state.snapshot()
	state.held = true
	state.step(3.0, Vector3.ZERO)
	_check("flash_over", sounds.size() == 1 and state.flash_strength() == 0.0 and state.pending.size() == 1)
	state.held = false
	state.step(0.51, far_point)
	_check("far_wait", sounds.size() == 1)
	state.step(0.01, far_point)
	state.step(12.0, Vector3.ZERO)
	_check("end_storm", sounds.size() == 2 and sounds[1][1] == far_point and state.events.size() == 2)
	state.restore(pending)
	state.step(0.51, Vector3.ZERO)
	state.step(0.01, Vector3.ZERO)
	_check("replay_pending", sounds.size() == 3 and sounds[2] == sounds[1])
	var game := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await physics_frame
	await process_frame
	await process_frame
	var island := game.get_node("Islet")
	var rig := island.get_node("WeatherRig")
	var clock: Node = island.weather
	var effects: Node = clock.atmosphere
	# The expected storm blend below is calibrated against the sunset profile.
	clock.set_review_hour(18.0)
	var direction: Vector3 = rig.sun_direction()
	clock.set_physics_process(false)
	clock.change({}, 1.2, "mist")
	clock.advance(0.32)
	clock.publish()
	var listener: Vector3 = island.camera.global_position
	var directions := island.find_children("*", "DirectionalLight3D", true, false)
	var bounce := island.get_node_or_null("WestTerrace/Hero1/ArmorBounce") as DirectionalLight3D
	var fill_energy := bounce.light_energy if bounce else 0.0
	_check("vegetation_shadow_light", rig._sun.shadow_enabled and directions.filter(func(light: Node) -> bool: return light.shadow_enabled) == [rig._sun])
	clock.strike(listener + far_point)
	var normal_energy: float = rig._sun.light_energy
	var normal_arc: float = effects._arc.get_shader_parameter("pulse")
	clock.inspect("reduced_flash", 1.0)
	_check("reduced_bolt", effects._arc.get_shader_parameter("reduced_flash")
			and effects._arc.get_shader_parameter("pulse") < normal_arc)
	_check("single_rig", directions == island.find_children("*", "DirectionalLight3D", true, false)
			and directions.filter(func(light): return light.shadow_enabled) == [rig._sun]
			and (not bounce or (not bounce.shadow_enabled and bounce.light_energy == fill_energy))
			and rig.find_children("*", "ColorRect", true, false).size() == 1 and effects.bolt.visible
			and effects.bolt.mesh.get_surface_count() == 1 and rig._sun.light_energy < normal_energy)
	_check("mist_without_rain", effects.mist.visible and not clock.precipitation._rain.visible
			and not clock.precipitation._snow.visible)
	clock.advance(0.5)
	clock.publish()
	var expected := lerpf(settings.sunset.key_energy, settings.rainy.key_energy, clock.state.air.cloud)
	_check("blend_resumes", not effects.bolt.visible and is_equal_approx(rig._sun.light_energy, expected)
			and directions == island.find_children("*", "DirectionalLight3D", true, false)
			and (not bounce or bounce.light_energy == fill_energy)
			and rig.sun_direction().is_equal_approx(direction) and is_zero_approx(rig._grade.get_shader_parameter("pulse")))
	clock.advance(0.51)
	clock.publish()
	_check("positional_sound", effects._voices.size() == 1
			and effects._voices[0].global_position.is_equal_approx(listener + far_point)
			and effects._sound.data.size() > 32000 and effects._sound.data.count(0) < effects._sound.data.size())
	clock.inspect("held", 1.0)
	await physics_frame
	await physics_frame
	_check("hold_audio", effects._voices[0].stream_paused)
	clock.inspect("held", 0.0)
	clock.change({}, 0, "sleet")
	clock.advance(1.0)
	clock.publish()
	_check("sleet_layers", clock.precipitation._rain.visible and clock.precipitation._snow.visible
			and clock.state.wetness > 0 and clock.state.cover > 0)
	var rain: MultiMesh = clock.precipitation._rain.multimesh
	var snow: MultiMesh = clock.precipitation._snow.multimesh
	var ledger: RefCounted = island.activity.particles
	_check("full_sleet", rain.visible_instance_count == clock.precipitation.PARTICLES
			and snow.visible_instance_count == clock.precipitation.PARTICLES)
	ledger.configure(16384)
	_check("sleet_budget", ledger.requested > ledger.limit and ledger.used == ledger.limit
			and mini(rain.visible_instance_count, snow.visible_instance_count) >= 4000)
	var prior: Dictionary = clock.precipitation.snapshot()
	ledger.configure(64)
	_check("pressure", ledger.used <= ledger.limit and clock.precipitation.snapshot() == prior)
	ledger.configure(island.activity.profile.particle_limit)
	clock.change({}, 0, "blizzard")
	clock.advance(1.0)
	clock.publish()
	_check("blizzard_layers", not clock.precipitation._rain.visible and clock.precipitation._snow.visible
			and clock.precipitation._tail == 0 and clock.state.cover > 0 and effects.mist.visible)
	_check("snow_restored", rain.visible_instance_count == 0
			and snow.visible_instance_count == clock.precipitation.PARTICLES
			and clock.precipitation._impacts.multimesh.visible_instance_count == 0)
	clock.strike(listener + far_point)
	var old: RefCounted = clock.state
	game.free()
	_check("teardown", old.pending.is_empty() and old.thunder.get_connections().is_empty())
	var review := preload("res://scenes/pcg_test.tscn").instantiate()
	root.add_child(review)
	review.set_weather("storm")
	review.weather.advance(30.0)
	review.weather.publish()
	var frozen: Dictionary = review.weather.state.snapshot()
	for frame in 4:
		await physics_frame
	_check("frozen_sample", review.weather.state.snapshot() == frozen
			and review.weather.atmosphere._voices.is_empty() and not frozen.events.is_empty())
	review.free()
	quit(int(failed))
