extends SceneTree

## Exercise the same weather selection that creates the playable render rig.
const REVIEW := preload("res://scenes/pcg_test.tscn")
const PLAYABLE := preload("res://scenes/play_test.tscn")


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var clear := REVIEW.instantiate()
	clear.weather_preset = "sunset"
	root.add_child(clear)
	var clear_rig := clear.get_node("WeatherRig")
	var clear_water: ShaderMaterial = clear.get_node("Water").material_override
	var clear_fog: float = clear.get_world_3d().environment.fog_density
	var clear_ok: bool = (
			not clear.has_node("Ripples")
			and is_zero_approx(clear_rig._grade.get_shader_parameter("rain_intensity"))
			and is_zero_approx(clear_water.get_shader_parameter("caustic_overcast")))
	clear.free()

	var wet := REVIEW.instantiate()
	wet.weather_preset = "rainy"
	root.add_child(wet)
	var wet_rig := wet.get_node("WeatherRig")
	var wet_water: ShaderMaterial = wet.get_node("Water").material_override
	var frozen := wet.get_node("Ripples")
	var intensity: float = wet_rig._grade.get_shader_parameter("rain_intensity")
	var wet_ok: bool = (
			intensity > 0.0 and wet.get_world_3d().environment.fog_density > clear_fog
			and is_equal_approx(wet_water.get_shader_parameter("caustic_overcast"), intensity)
			and frozen._waves.size() > 0 and not frozen.is_processing()
			and not wet_rig.is_processing())
	var frozen_count: int = frozen._waves.size()
	wet.free()

	var entry := PLAYABLE.instantiate()
	var play := entry.get_node("Islet")
	play.weather_preset = "rainy"
	root.add_child(entry)
	var play_rig := play.get_node("WeatherRig")
	var field := play.get_node("Ripples")
	var first_phase: float = play_rig._grade.get_shader_parameter("rain_phase")
	for frame in 30:
		await physics_frame
	var phase: float = play_rig._grade.get_shader_parameter("rain_phase")
	var play_ok: bool = phase > first_phase and field._waves.size() > 0
	var play_water: ShaderMaterial = play.get_node("Water").material_override
	play.set_weather("sunset")
	var clear_caustics: float = play_water.get_shader_parameter("caustic_overcast")
	var clear_radius: float = play_water.get_shader_parameter("sun_radius_rad")
	var sun_ok := is_equal_approx(clear_radius, deg_to_rad(play_rig._sun.light_angular_distance) * 0.5)
	var clear_direction: Vector3 = play_water.get_shader_parameter("sun_direction_world")
	sun_ok = sun_ok and clear_direction.is_equal_approx(play_rig._sun.global_basis.z)
	play.set_weather("rainy")
	var rainy_caustics: float = play_water.get_shader_parameter("caustic_overcast")
	var rainy_radius: float = play_water.get_shader_parameter("sun_radius_rad")
	sun_ok = sun_ok and is_equal_approx(rainy_radius, deg_to_rad(play_rig._sun.light_angular_distance) * 0.5)
	var rainy_direction: Vector3 = play_water.get_shader_parameter("sun_direction_world")
	sun_ok = sun_ok and rainy_direction.is_equal_approx(play_rig._sun.global_basis.z)
	var caustics_ok := is_zero_approx(clear_caustics) and is_equal_approx(rainy_caustics, intensity)
	print("rain_intensity=%.2f review_drops=%d live_drops=%d" % [
		intensity, frozen_count, field._waves.size(),
	])
	print("PASS_clear_preset=", clear_ok)
	print("PASS_rainy_capture=", wet_ok)
	print("PASS_rainy_play=", play_ok)
	print("PASS_caustic_weather_switch=", caustics_ok)
	print("PASS_water_sun_radius=", sun_ok)
	quit(0 if clear_ok and wet_ok and play_ok and caustics_ok and sun_ok else 1)
