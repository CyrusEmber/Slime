extends Node3D

var sky_material := ShaderMaterial.new()
var cloud_phase := 0.0
var elapsed := 0.0

func configure(settings: Dictionary, animate: bool) -> void:
	sky_material.shader = preload("res://assets/shaders/render/islet_sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL if animate else Sky.PROCESS_MODE_QUALITY

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# Sky ambient pulls shadow hue toward the blue upper sky; the fill colour keeps it from going grey.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = float(settings.get("fill_sky_share", 0.6))
	env.ambient_light_color = Color(settings["fill_color"])
	env.ambient_light_energy = settings["fill_energy"]
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = settings["white_point"]
	env.tonemap_exposure = settings["exposure"]
	env.glow_enabled = true
	env.glow_hdr_threshold = float(settings.get("glow_threshold", 1.30))
	env.glow_intensity = float(settings.get("glow_intensity", 0.18))
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.adjustment_enabled = true
	env.adjustment_saturation = float(settings.get("saturation", 0.94))
	env.adjustment_contrast = float(settings.get("contrast", 1.03))
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 12.0
	env.fog_depth_end = 90.0
	env.fog_light_color = Color("ffd3a8")
	env.fog_density = 0.004
	env.fog_sky_affect = 0.08
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-float(settings["elevation_deg"]), settings["azimuth_deg"], 0)
	sun.light_color = Color(settings["key_color"])
	sun.light_energy = settings["key_energy"]
	sun.light_angular_distance = float(settings.get("sun_angular_deg", 0.78))
	sun.shadow_enabled = true
	sun.shadow_blur = float(settings.get("shadow_blur", 1.5))
	sun.directional_shadow_max_distance = 30.0
	add_child(sun)

	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	var grade := ColorRect.new()
	grade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/render/islet_post.gdshader")
	material.set_shader_parameter("blue_noise", preload("res://assets/shaders/render/dither_blue_noise.png"))
	grade.material = material
	layer.add_child(grade)
	grade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(animate)

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= 0.5:
		cloud_phase += elapsed * 0.012
		sky_material.set_shader_parameter("cloud_phase", cloud_phase)
		elapsed = 0.0
