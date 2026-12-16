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
			clear_water.shader == preload("res://assets/shaders/environment/crest_surface.gdshader")
			and is_zero_approx(clear_rig._grade.get_shader_parameter("rain_intensity")))
	clear.free()

	var wet := REVIEW.instantiate()
	wet.weather_preset = "rainy"
	root.add_child(wet)
	var wet_rig := wet.get_node("WeatherRig")
	var wet_water: ShaderMaterial = wet.get_node("Water").material_override
	var intensity: float = wet_rig._grade.get_shader_parameter("rain_intensity")
	var wet_ok: bool = (
			intensity > 0.0 and wet.get_world_3d().environment.fog_density > clear_fog
			and wet_water.shader == clear_water.shader and not wet_rig.is_processing())
	wet.free()

	var entry := PLAYABLE.instantiate()
	var play := entry.get_node("Islet")
	play.weather_preset = "rainy"
	root.add_child(entry)
	var play_rig := play.get_node("WeatherRig")
	var first_phase: float = play_rig._grade.get_shader_parameter("rain_phase")
	for frame in 30:
		await physics_frame
	var phase: float = play_rig._grade.get_shader_parameter("rain_phase")
	var play_ok: bool = phase > first_phase and play.get_node("Water").material_override.shader == clear_water.shader
	play.set_weather("sunset")
	var switched := is_zero_approx(float(play_rig._grade.get_shader_parameter("rain_intensity")))
	play.set_weather("rainy")
	switched = switched and is_equal_approx(float(play_rig._grade.get_shader_parameter("rain_intensity")), intensity)
	print("PASS_clear_preset=", clear_ok)
	print("PASS_rainy_capture=", wet_ok)
	print("PASS_rainy_play=", play_ok)
	print("PASS_weather_switch=", switched)
	quit(0 if clear_ok and wet_ok and play_ok and switched else 1)
