extends Node3D

var sky_material := ShaderMaterial.new()
var cloud_phase := 0.0
var elapsed := 0.0
var _rain_phase := 0.73
var _rain_intensity := 0.0
var _streak_speed := 1.0
var _grade: ShaderMaterial
var _environment: Environment
var _sun: DirectionalLight3D
var _camera: Camera3D
var _water_level: float
var _below_surface := false


static func weather_profile(settings: Dictionary, preset: String) -> Dictionary:
	var profile: Dictionary = settings["sunset"].duplicate()
	if preset == "rainy":
		profile.merge(settings["rainy"], true)
	return profile


func configure(settings: Dictionary, animate: bool, streak_speed: float) -> void:
	_streak_speed = maxf(streak_speed, 0.0)
	sky_material.shader = preload("res://assets/shaders/render/islet_sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL if animate else Sky.PROCESS_MODE_QUALITY

	_environment = Environment.new()
	_environment.background_mode = Environment.BG_SKY
	_environment.sky = sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_environment.glow_enabled = true
	_environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	_environment.adjustment_enabled = true
	_environment.fog_enabled = true
	_environment.fog_mode = Environment.FOG_MODE_DEPTH
	_environment.fog_sky_affect = 0.08

	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 30.0

	_grade = ShaderMaterial.new()
	_grade.shader = preload("res://assets/shaders/render/islet_post.gdshader")
	_grade.set_shader_parameter("blue_noise", preload("res://assets/shaders/render/dither_blue_noise.png"))
	_grade.set_shader_parameter("rain_phase", _rain_phase)
	apply_profile(settings)

	var world := WorldEnvironment.new()
	world.environment = _environment
	add_child(world)
	add_child(_sun)

	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	var grade := ColorRect.new()
	grade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grade.material = _grade
	layer.add_child(grade)
	grade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(animate)


func sun_direction() -> Vector3:
	return _sun.global_basis.z.normalized()


func apply_profile(settings: Dictionary) -> void:
	_rain_intensity = clampf(float(settings.get("rain_intensity", 0.0)), 0.0, 1.0)
	sky_material.set_shader_parameter("overcast", _rain_intensity)
	sky_material.set_shader_parameter("cloud_coverage", float(settings.get("cloud_coverage", 0.35)))
	_grade.set_shader_parameter("rain_intensity", _rain_intensity)
	_environment.ambient_light_sky_contribution = float(settings.get("fill_sky_share", 0.6))
	_environment.ambient_light_color = Color(settings["fill_color"])
	_environment.ambient_light_energy = settings["fill_energy"]
	_environment.tonemap_white = settings["white_point"]
	_environment.tonemap_exposure = settings["exposure"]
	_environment.glow_hdr_threshold = float(settings.get("glow_threshold", 1.30))
	_environment.glow_intensity = float(settings.get("glow_intensity", 0.18))
	_environment.adjustment_saturation = float(settings.get("saturation", 0.94))
	_environment.adjustment_contrast = float(settings.get("contrast", 1.03))
	_environment.fog_depth_begin = float(settings.get("fog_depth_begin", 12.0))
	_environment.fog_depth_end = float(settings.get("fog_depth_end", 90.0))
	_environment.fog_light_color = Color(settings.get("fog_color", "#ffd3a8"))
	_environment.fog_density = float(settings.get("fog_density", 0.004))
	_sun.rotation_degrees = Vector3(-float(settings["elevation_deg"]), settings["azimuth_deg"], 0)
	_sun.light_color = Color(settings["key_color"])
	_sun.light_energy = settings["key_energy"]
	_sun.light_angular_distance = float(settings.get("sun_angular_deg", 0.78))
	_sun.shadow_blur = float(settings.get("shadow_blur", 1.5))


func track_camera(camera: Camera3D, water_level: float) -> void:
	_camera = camera
	_water_level = water_level


func _process(delta: float) -> void:
	if _camera != null:
		var below := _camera.global_position.y < _water_level
		if below != _below_surface:
			_below_surface = below
			_grade.set_shader_parameter("rain_streaks_visible", not below)
	if _rain_intensity > 0.0:
		# Wrap after both layers have returned to the same screen pattern.
		_rain_phase = fposmod(_rain_phase + delta * _streak_speed, 30.0)
		_grade.set_shader_parameter("rain_phase", _rain_phase)
	elapsed += delta
	if elapsed >= 0.5:
		cloud_phase += elapsed * 0.012
		sky_material.set_shader_parameter("cloud_phase", cloud_phase)
		elapsed = 0.0
