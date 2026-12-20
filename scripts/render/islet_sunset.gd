extends Node3D

enum Shadows { OFF, LOW, BALANCED, HIGH }

var sky_material := ShaderMaterial.new()
var cloud_phase := Vector2.ZERO
var streak_speed := 1.0
var _last_light := Vector3(-1, -1, -1)
var _last_hour := -1.0
var _last_pulse := -1.0
var _base_key := 0.0
var _base_fill := 0.0
var _base_color := Color.WHITE
var _rain_phase := 0.73
var _rain_intensity := 0.0
var _grade: ShaderMaterial
var _environment: Environment
var _sun: DirectionalLight3D
var _camera: Camera3D
var _water_level: float


static func weather_profile(settings: Dictionary, preset: String) -> Dictionary:
	var profile: Dictionary = settings["sunset"].duplicate()
	if preset == "rainy":
		profile.merge(settings["rainy"], true)
	return profile


func configure(settings: Dictionary, animate: bool, fall_rate: float) -> void:
	streak_speed = maxf(fall_rate, 0.0)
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
	# Keep occlusion local to contacts. Leave direct light and existing material AO alone.
	_environment.ssao_enabled = true
	_environment.ssao_radius = 0.32
	_environment.ssao_intensity = 1.1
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
	set_process(false)


func set_shadows(quality: Shadows) -> void:
	_sun.shadow_enabled = quality != Shadows.OFF
	if not _sun.shadow_enabled:
		return
	var high := quality == Shadows.HIGH
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if high \
			else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	# Keep a detailed first cascade around the player and the full 30 m reach on Balanced.
	_sun.directional_shadow_max_distance = 18.0 if quality == Shadows.LOW else 30.0
	_sun.directional_shadow_split_1 = 0.1 if high else 8.1 / _sun.directional_shadow_max_distance
	var filter := RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
	if high:
		filter = RenderingServer.SHADOW_QUALITY_SOFT_HIGH
	elif quality == Shadows.LOW:
		filter = RenderingServer.SHADOW_QUALITY_SOFT_LOW
	RenderingServer.directional_soft_shadow_filter_set_quality(filter)


func sun_direction() -> Vector3:
	return _sun.global_basis.z.normalized()


func apply_profile(settings: Dictionary) -> void:
	_rain_intensity = clampf(float(settings.get("rain_intensity", 0.0)), 0.0, 1.0)
	sky_material.set_shader_parameter("overcast", _rain_intensity)
	sky_material.set_shader_parameter("cloud_coverage", float(settings.get("cloud_coverage", 0.35)))
	_grade.set_shader_parameter("rain_intensity", _rain_intensity)
	_environment.ambient_light_sky_contribution = float(settings.get("fill_sky_share", 0.6))
	_environment.ambient_light_color = Color(settings["fill_color"])
	_base_fill = settings["fill_energy"]
	_environment.ambient_light_energy = _base_fill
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
	_base_color = Color(settings["key_color"])
	_base_key = settings["key_energy"]
	_sun.light_color = _base_color
	_sun.light_energy = _base_key
	_sun.light_angular_distance = float(settings.get("sun_angular_deg", 0.78))
	_sun.shadow_blur = float(settings.get("shadow_blur", 1.5))


func track_camera(camera: Camera3D, water_level: float) -> void:
	_camera = camera
	_water_level = water_level


func _apply_day(profile: Dictionary, hour: float) -> void:
	# One continuous revolution keeps the light direction stable at both handoffs.
	# Fold around noon so midnight wraps without a change in colour or height.
	var distance := absf(hour - 12.0)
	var noon := 1.0 - smoothstep(0.0, 6.0, distance)
	var night := smoothstep(6.0, 9.0, distance)
	var moon := smoothstep(8.0, 12.0, distance)
	var twilight := smoothstep(6.0, 8.0, distance)
	var direct := 1.0 - twilight + 0.18 * smoothstep(8.0, 9.5, distance)
	profile.azimuth_deg += (hour - 18.0) * 15.0
	profile.elevation_deg = lerpf(profile.elevation_deg, 66.0, noon)
	profile.elevation_deg = lerpf(profile.elevation_deg, 5.0, twilight) + 40.0 * moon
	profile.key_energy *= direct * (1.0 + 0.18 * noon)
	profile.key_color = Color(profile.key_color).lerp(Color("fff3df"), noon).lerp(Color("adcaff"), night)
	profile.fill_energy *= 1.0 + 0.12 * noon - 0.70 * night
	profile.fill_color = Color(profile.fill_color).lerp(Color("93b8e0"), noon).lerp(Color("547aba"), night)
	profile.fog_color = profile.fog_color.lerp(Color("bed8ef"), noon).lerp(Color("263959"), night)
	sky_material.set_shader_parameter("daylight", noon)
	sky_material.set_shader_parameter("night", night)
	sky_material.set_shader_parameter("celestial_energy", direct)


func sample(state: RefCounted, hour := 18.0) -> void:
	var light := Vector3(state.air.cloud, state.air.fog, state.air.rain)
	if light != _last_light or hour != _last_hour:
		_last_light = light
		_last_hour = hour
		var settings: Dictionary = get_parent()._render_settings
		var profile: Dictionary = settings.sunset.duplicate()
		var overcast: Dictionary = settings.rainy
		for field in ["key_energy", "fill_sky_share", "white_point", "saturation", "sun_angular_deg", "glow_intensity"]:
			profile[field] = lerpf(settings.sunset[field], overcast[field], light.x)
		profile.cloud_coverage = lerpf(0.35, overcast.cloud_coverage, light.x)
		profile.fog_depth_begin = lerpf(12.0, overcast.fog_depth_begin, light.y)
		profile.fog_depth_end = lerpf(90.0, overcast.fog_depth_end, light.y)
		profile.fog_density = lerpf(0.004, overcast.fog_density, light.y)
		profile.fog_color = Color("ffd3a8").lerp(Color(overcast.fog_color), light.y)
		profile.rain_intensity = light.z
		_apply_day(profile, hour)
		apply_profile(profile)
		# Diffuse weather already raises the midtones through fog and sky fill.
		_grade.set_shader_parameter("clear_light", 1.0 - maxf(light.x, light.y))
		_last_pulse = -1.0
		sky_material.set_shader_parameter("overcast", light.x * float(overcast.rain_intensity))
	var pulse: float = state.flash_strength()
	if pulse != _last_pulse or pulse > 0.0:
		_last_pulse = pulse
		# Crest temporarily scales these values between pre- and post-draw.
		# Compose over the current blend, including on the final frame.
		_sun.light_energy = _base_key + 1.85 * pulse
		_sun.light_color = _base_color.lerp(Color("e1ecff"), pulse)
		_environment.ambient_light_energy = _base_fill + 0.62 * pulse
		_environment.fog_light_energy = 1.0 + 0.56 * pulse
		sky_material.set_shader_parameter("pulse", pulse)
		_grade.set_shader_parameter("pulse", pulse)
		if pulse > 0.0:
			var cloud: Vector3 = state.flash_point + Vector3.UP * 18
			sky_material.set_shader_parameter("strike_direction", _camera.global_position.direction_to(cloud))
	if _rain_intensity > 0.0:
		# Only the legacy inspection reading wraps. Each world-space drop has its own period.
		_rain_phase = fposmod(0.73 + state.rain_time * streak_speed, 30.0)
		_grade.set_shader_parameter("rain_phase", _rain_phase)
	# Shift the density field downwind. Quantize updates for the sky probe.
	var phase: Vector2 = (state.drift * 0.00432).snapped(Vector2.ONE * 0.006)
	if phase != cloud_phase:
		cloud_phase = phase
		sky_material.set_shader_parameter("cloud_phase", cloud_phase)
