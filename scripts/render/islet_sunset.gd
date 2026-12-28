extends Node3D

signal grass_quality_changed(quality: int)

enum Shadows { OFF, LOW, BALANCED, HIGH }
enum Grass { LOW, MEDIUM, HIGH }

const LOCAL_LIMITS := [0, 1, 2, 4]
const GEL_LAYER := 1 << 17
# The engine reads this per-view flag above the 20 geometry layers.
const SHELTERED_VIEW := 1 << 20
const SCENE_LAYERS := SHELTERED_VIEW - 1
const Ember := preload("res://scripts/pcg/ember/ember_effects.gd")
const ReflectionScene := preload("res://scripts/render/reflection_scene.gd")
const WetPlayer := preload("res://scripts/render/wet_player.gd")
const StreetRipples := preload("res://scripts/render/street_ripples.gd")
const StreetProbe := preload("res://scripts/render/street_probe.gd")
const RoomOpenings := preload("res://scripts/render/room_openings.gd")
var _ember: Ember
var _west := Vector3.ZERO
var _daylight := false
var _street_probe: StreetProbe
var _street_probe_requested := false
var _street_ripples: StreetRipples
var _idle_buffers: IdleBuffers
var _wet_player: WetPlayer
var _wet_player_requested := false
var _shadow_limit := 4
var activity: RefCounted
var visibility := preload("res://scripts/render/room_visibility.gd").new()
var grass_quality := Grass.HIGH:
	set(value):
		if grass_quality != value:
			grass_quality = value
			grass_quality_changed.emit(value)
var _reflect_requested := false
var _reflections: ReflectionScene
var _night := 0.0
var _gel: MeshInstance3D
var shadow_subject: Node3D
var _gel_layers := 0
var _gel_probe: ReflectionProbe
var _probe_room: RoomOpenings
var _probe_revision := 0
var _probe_age := 0.0
var _probe_frames := 0
var _probe_hour := 0.0
var _probe_weather := Vector3.ZERO
var _projecting := false
var sky_material := ShaderMaterial.new()
var cloud_phase := Vector2.ZERO
var _cloud_strength := 0.0
var streak_speed := 1.0
var _last_light := Vector3(-1, -1, -1)
var _last_hour := -1.0
var _last_pulse := -1.0
var _profile: Dictionary
var _diffuse := Vector3.ZERO
var _base_key := 0.0
var _base_fill := 0.0
var _base_color := Color.WHITE
var _rain_phase := 0.73
var _rain_intensity := 0.0
var _grade: ShaderMaterial
var _environment: Environment
var _sun: DirectionalLight3D
var _sheltered_camera: Camera3D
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
	_environment.ssao_intensity = 1.32
	_environment.ssil_enabled = true
	_environment.ssil_radius = 1.6
	_environment.ssil_intensity = 0.48
	_environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_environment.glow_enabled = true
	_environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	_environment.glow_normalized = true
	var bloom := PackedFloat32Array([0.08, 0.26, 0.36, 0.18, 0.09, 0.03, 0.0])
	for level in bloom.size():
		_environment.set_glow_level(level, bloom[level])
	_environment.adjustment_enabled = true
	_environment.fog_enabled = true
	_environment.fog_mode = Environment.FOG_MODE_DEPTH
	_environment.fog_sky_affect = 0.08
	_environment.volumetric_fog_length = 30.0
	_environment.volumetric_fog_anisotropy = 0.58
	_environment.volumetric_fog_sky_affect = 0.0
	# No stale shafts when the clock seeks or the underwater camera crosses the surface.
	_environment.volumetric_fog_temporal_reprojection_enabled = false

	_sun = DirectionalLight3D.new()
	_sun.shadow_caster_mask = SCENE_LAYERS
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 30.0

	_grade = ShaderMaterial.new()
	_grade.shader = preload("res://assets/shaders/render/islet_post.gdshader")
	_grade.set_shader_parameter("blue_noise", preload("res://assets/shaders/render/dither_blue_noise.png"))
	_grade.set_shader_parameter("rain_phase", _rain_phase)
	_apply_weather(settings)
	_apply_day(settings, 18.0)
	_set_sun_energy(_base_key)
	_sun.light_color = _base_color
	_environment.ambient_light_energy = _base_fill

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
	# Sample after camera motion and the town's dusk update.
	if RenderingServer.get_rendering_device():
		process_priority = 100
	else:
		set_process(false)


## Apply the landing camera's lighting before the first paused world submission.
## A sheltered view uses a different opaque pipeline from the outdoor view.
func prepare_entry_view() -> bool:
	_sync_camera_lighting(0.0)
	if _shadow_limit > 0:
		_update_local_shadows()
	return is_instance_valid(_sheltered_camera)


func _sync_camera_lighting(delta: float) -> void:
	if visibility.enabled:
		visibility.update(get_viewport(), get_viewport().get_camera_3d())
	_update_shelter()
	_position_ember()
	_update_gel_probe(delta)
	_update_gel_focus()


func _process(delta: float) -> void:
	_sync_camera_lighting(delta)
	if _wet_player:
		_wet_player.advance(_environment.ssr_enabled, _wet_player_requested)
		if _street_probe:
			_street_probe.advance(_street_probe_requested and _wet_player.enabled, _last_hour, _last_light)
	if _idle_buffers and is_instance_valid(_camera) and _camera.current:
		_idle_buffers.advance(delta, _wet_player, _environment)
	if _shadow_limit > 0:
		_update_local_shadows()
	if _reflect_requested and not _reflections and is_instance_valid(_camera):
		_reflections = ReflectionScene.new()
		if not _reflections.attach(get_parent(), _camera):
			_reflections = null
			_reflect_requested = false
	if _reflections:
		if _reflections.effect.failed:
			set_ray_reflections(false)
		else:
			_reflections.advance(_sun, _environment)


func _update_shelter() -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera or camera.projection != Camera3D.PROJECTION_PERSPECTIVE \
			or camera.cull_mask & ~SCENE_LAYERS:
		_set_sheltered_camera(null)
		return
	var eye := camera.get_camera_transform().origin
	for node in get_tree().get_nodes_in_group(&"sun_shelters"):
		var shelter := node as Node3D
		if shelter.get_viewport() != get_viewport() or not shelter.is_visible_in_tree():
			continue
		var bounds: AABB = shelter.get_meta(&"bounds")
		var point := shelter.to_local(eye)
		if bounds.has_point(point):
			# Restore light over the last metre toward the stairs. The smaller
			# margins keep the follow camera fully sheltered beside the rear wall.
			var low := (point - bounds.position) / Vector3(0.5, 0.12, 1.0)
			var high := (bounds.end - point) / Vector3(0.5, 0.2, 0.2)
			var depth := low.min(high)
			var exposure := 1.0 - smoothstep(0.0, 1.0, depth[depth.min_axis_index()])
			_set_sheltered_camera(camera, roundi(exposure * 127.0))
			return
	_set_sheltered_camera(null)


func _set_sheltered_camera(camera: Camera3D, exposure := 0) -> void:
	# Keep the public mask unchanged. Mirrors copying it must not inherit the flag.
	if is_instance_valid(_sheltered_camera) and _sheltered_camera != camera:
		RenderingServer.camera_set_cull_mask(_sheltered_camera.get_camera_rid(), _sheltered_camera.cull_mask)
	_sheltered_camera = camera
	if camera:
		var mask := camera.cull_mask | SHELTERED_VIEW | (exposure << 21)
		RenderingServer.camera_set_cull_mask(camera.get_camera_rid(), mask)


func _update_local_shadows(quality_changed := false) -> void:
	var camera := get_viewport().get_camera_3d()
	var candidates: Array[OmniLight3D] = []
	var selected: Array[OmniLight3D] = []
	var weights := PackedFloat32Array()
	var lamps := get_tree().get_nodes_in_group(&"room_shadow_candidates")
	# Low reserves one room shadow. Include outdoor lamps on a quality
	# change as well, so previously selected fixtures release their slots.
	if quality_changed or _shadow_limit > 1:
		lamps.append_array(get_tree().get_nodes_in_group(&"kingdom_shadow_candidates"))
	if lamps.is_empty():
		return
	var center: Vector3 = shadow_subject.body_center() if is_instance_valid(shadow_subject) else Vector3.INF
	var interior: RoomOpenings
	var checked_room := false
	var enclosed := false
	var room_box := AABB()
	for node in lamps:
		var lamp := node as OmniLight3D
		if not lamp or lamp.get_viewport() != get_viewport():
			continue
		candidates.append(lamp)
		if not camera or not _shadow_limit or not lamp.is_visible_in_tree() or lamp.light_energy <= 0.0:
			continue
		var room := lamp.is_in_group(&"room_shadow_candidates")
		if _shadow_limit == 1 and not room:
			continue
		var offset := lamp.global_position - camera.global_position
		var cutoff := lamp.distance_fade_shadow + lamp.distance_fade_length
		if lamp.distance_fade_enabled:
			cutoff = minf(cutoff, lamp.distance_fade_begin + lamp.distance_fade_length)
		if offset.length_squared() >= cutoff * cutoff or offset.dot(camera.global_basis.z) > lamp.omni_range:
			continue
		# Do this lazily. Most views have no nearby town lamps. The room
		# test never changes the direct light, camera layers or probe mask.
		if not room:
			if not checked_room:
				checked_room = true
				interior = RoomOpenings.at(get_viewport(), camera.get_camera_transform().origin)
				enclosed = interior != null and not interior.sees_opening(camera)
				if enclosed:
					room_box = interior.world_bounds()
			if enclosed and not room_box.grow(lamp.omni_range + camera.near).has_point(lamp.global_position):
				continue
		# Prefer lights covering more of the view. Incumbents retain a slot
		# through small camera movements at the boundary between two lamps.
		var score := lamp.light_energy * lamp.omni_range * lamp.omni_range / maxf(0.01, offset.length_squared())
		if lamp.shadow_enabled:
			score *= 1.18
		# Keep the original ranking within each tier. Inside a shelter first
		# protect room lighting, then the lights reaching the player's body.
		score = score / (1.0 + score)
		if center.is_finite() and lamp.global_position.distance_to(center) <= lamp.omni_range + 0.5:
			score += 1.0
		if camera == _sheltered_camera and room:
			score += 2.0
		var slot := 0
		while slot < weights.size() and weights[slot] >= score:
			slot += 1
		if slot >= _shadow_limit:
			continue
		weights.insert(slot, score)
		selected.insert(slot, lamp)
		if selected.size() > _shadow_limit:
			selected.pop_back()
			weights.resize(_shadow_limit)
	for lamp in candidates:
		if lamp.shadow_enabled and lamp not in selected:
			lamp.shadow_enabled = false
	for lamp in selected:
		# Keep the live shadow from the first frame. Only defer moving a
		# fixture into the static depth cache, never a player's projection.
		if lamp.has_meta(&"pending_depth_cache") and (not activity or activity.allow(&"shadow_cache")):
			lamp.remove_meta(&"pending_depth_cache")
			if lamp.shadow_caster_mask == 0xffffffff:
				lamp.shadow_caster_mask = SCENE_LAYERS
			if activity:
				activity.complete(&"shadow_cache")
		if not lamp.shadow_enabled:
			lamp.shadow_enabled = true


func set_ray_shadows(enabled: bool) -> void:
	if _environment and _environment.sky:
		_environment.sky.set_meta(&"kingdom_rt", enabled and preload("res://scripts/render/lamp_visibility.gd").supported())


func set_ray_reflections(enabled: bool) -> void:
	_reflect_requested = enabled and preload("res://scripts/render/lamp_visibility.gd").supported()
	if not _reflect_requested and _reflections:
		_reflections.detach()
		_reflections = null


func set_slime_ssr(enabled: bool) -> void:
	var island := get_parent()
	if island and island.has_method("set_slime_ssr"):
		island.set_slime_ssr(enabled)


func setup_wet_player(island: Node) -> StreetRipples:
	if RenderingServer.get_rendering_device():
		_street_ripples = StreetRipples.new()
		_street_ripples.setup(island)
	if RenderingServer.get_rendering_device() and island.course.colony.kingdom:
		if not island.course.colony.kingdom.paving.is_empty():
			_street_probe = StreetProbe.new(island.course.colony.kingdom, island.course.player_state)
		_wet_player = WetPlayer.new()
		_wet_player.setup(island, _camera)
	return _street_ripples


func set_wet_surface_ssr(enabled: bool, include_player := true, include_probe := false) -> void:
	_street_probe_requested = enabled and include_probe
	if _street_probe and not _street_probe_requested:
		_street_probe.clear()
	_wet_player_requested = enabled and include_player
	_environment.ssr_enabled = enabled
	_environment.ssr_max_steps = 48
	_environment.ssr_fade_in = 0.12
	_environment.ssr_fade_out = 2.0
	_environment.ssr_depth_tolerance = 0.32


func track_gel(skin: MeshInstance3D) -> void:
	if is_instance_valid(_gel) and _gel == skin:
		return
	if is_instance_valid(_gel) and _gel_probe:
		_gel.layers = _gel_layers
	if _gel_probe:
		_gel_probe.hide()
		_gel_probe.queue_free()
		_gel_probe = null
	_gel = skin
	_probe_room = null
	_clear_gel_focus()


func _update_gel_probe(delta: float) -> void:
	if not is_instance_valid(_gel):
		if _gel_probe:
			track_gel(null)
		return
	var material := _gel.material_override as ShaderMaterial
	if not material or not _gel.is_visible_in_tree():
		return
	var center = material.get_shader_parameter("face_center")
	if not center is Vector3 or not center.is_finite():
		return
	if _gel_probe:
		_probe_age += delta
		_probe_frames += 1
		# UPDATE_ONCE spreads faces and roughness filtering across frames.
		if _probe_frames < 16:
			return
	var capture_room: RoomOpenings = RoomOpenings.at(get_viewport(), center)
	if not _gel_probe:
		_gel_layers = _gel.layers
		_gel.layers = GEL_LAYER
		_gel_probe = ReflectionProbe.new()
		_gel_probe.name = "GelEnvironment"
		_gel_probe.reflection_mask = GEL_LAYER
		# Opaque scenery and the RT-lit town. Exclude the gel and water passes.
		_gel_probe.cull_mask = 1 | preload("res://scripts/render/kingdom_ray_shadows.gd").RECEIVER
		_gel_probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		_gel_probe.size = Vector3.ONE * 6.0
		_gel_probe.max_distance = 24.0
		_gel_probe.enable_shadows = false
		add_child(_gel_probe)
	else:
		var moved := _gel_probe.global_position.distance_squared_to(center) > 0.36 * 0.36
		var relit := absf(_probe_hour - _last_hour) > 0.25 or _probe_weather.distance_to(_last_light) > 0.10
		if _probe_age < 1.0 and not moved and not relit and capture_room == _probe_room \
				and (not capture_room or capture_room.revision == _probe_revision):
			return
		# Only a periodic refresh can wait. A cut, change of light or
		# opening must reach this probe on its original frame.
		var critical := moved or relit or capture_room != _probe_room \
				or (capture_room != null and capture_room.revision != _probe_revision)
		if activity and not activity.allow(&"probe", critical):
			return
	_probe_room = capture_room
	_probe_revision = capture_room.revision if capture_room else 0
	# Indirect specular occlusion in Forward+ attenuates the night capture.
	_gel_probe.intensity = lerpf(3.0, 5.6, _night)
	_gel_probe.global_position = center
	# Mark a stationary capture dirty as well when scenery or the light changes.
	_gel_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_probe_hour = _last_hour
	_probe_weather = _last_light
	_probe_frames = 0
	_probe_age = 0.0


func _clear_gel_focus() -> void:
	if _projecting:
		RenderingServer.global_shader_parameter_set(&"gel_lens_center", Vector4.ZERO)
		_projecting = false


func _update_gel_focus() -> void:
	if not is_instance_valid(_gel) or not _gel.is_visible_in_tree() or _night >= 1.0:
		_clear_gel_focus()
		return
	var material := _gel.material_override as ShaderMaterial
	var weather = _gel.get_instance_shader_parameter(&"receiver_weather")
	if not material or not weather is Vector4 or weather.z < 0.5 or material.get_shader_parameter("clear_shell"):
		_clear_gel_focus()
		return
	var center = material.get_shader_parameter("face_center")
	var axes = material.get_shader_parameter("face_extent")
	if not center is Vector3 or not axes is Vector3 or center.y < _water_level:
		_clear_gel_focus()
		return
	var ior = material.get_shader_parameter("refractive_index")
	var sunlight: float = _base_key * (1.0 - _night) * (1.0 - _last_light.x) * (1.0 - weather.y)
	RenderingServer.global_shader_parameter_set(&"gel_lens_extent",
			Vector4(axes.x, axes.y, axes.z, ior if ior is float else 1.33))
	RenderingServer.global_shader_parameter_set(&"gel_lens_center", Vector4(center.x, center.y, center.z, sunlight))
	_projecting = true


func set_indirect_light(enabled: bool) -> void:
	# Retain short-range SSIL in both modes. The two SDF cascades supply
	# off-screen bounce from static geometry as the sun and lamps change.
	if enabled:
		_environment.sdfgi_cascades = 2
		_environment.sdfgi_min_cell_size = 0.16
		_environment.sdfgi_use_occlusion = true
		_environment.sdfgi_bounce_feedback = 0.28
		_environment.sdfgi_energy = 0.85
		_environment.sdfgi_read_sky_light = true
	_environment.sdfgi_enabled = enabled
	if _grade:
		_grade.set_shader_parameter("indirect_night", _night if enabled else 0.0)


func set_shadows(quality: Shadows) -> void:
	_shadow_limit = LOCAL_LIMITS[quality]
	_update_local_shadows(true)
	_sun.shadow_enabled = quality != Shadows.OFF
	if not _profile.is_empty():
		_publish_clouds()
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


func _apply_weather(settings: Dictionary) -> void:
	_rain_intensity = clampf(float(settings.get("rain_intensity", 0.0)), 0.0, 1.0)
	sky_material.set_shader_parameter("overcast", settings.get("overcast", _rain_intensity))
	sky_material.set_shader_parameter("cloud_coverage", float(settings.get("cloud_coverage", 0.35)))
	_grade.set_shader_parameter("rain_intensity", _rain_intensity)
	_environment.ambient_light_sky_contribution = float(settings.get("fill_sky_share", 0.6))
	_environment.glow_hdr_threshold = float(settings.get("glow_threshold", 1.30))
	_environment.glow_intensity = float(settings.get("glow_intensity", 0.18))
	_environment.adjustment_saturation = float(settings.get("saturation", 0.94))
	_environment.adjustment_contrast = float(settings.get("contrast", 1.03))
	_environment.fog_depth_begin = float(settings.get("fog_depth_begin", 12.0))
	_environment.fog_depth_end = float(settings.get("fog_depth_end", 90.0))
	var mist := float(settings.get("mist", 0.0))
	_environment.volumetric_fog_enabled = mist > 0.0
	_environment.volumetric_fog_density = mist * 0.006
	_environment.fog_sun_scatter = 0.075 * (1.0 - mist)
	_sun.light_angular_distance = float(settings.get("sun_angular_deg", 0.78))
	_sun.shadow_blur = float(settings.get("shadow_blur", 1.5))


func track_camera(camera: Camera3D, water_level: float) -> void:
	_camera = camera
	_water_level = water_level
	if camera and RenderingServer.get_rendering_device():
		if not camera.compositor:
			camera.compositor = Compositor.new()
		var effects := camera.compositor.compositor_effects
		_idle_buffers = IdleBuffers.new()
		effects.append(_idle_buffers)
		camera.compositor.compositor_effects = effects


func set_ember(layer: Node3D, west: Vector3) -> void:
	if is_instance_valid(_ember) and _ember.get_parent() == self:
		_ember.free()
	if layer and layer.has_method("solar_effects"):
		_ember = layer.solar_effects()
	else:
		# Legacy valley plans have no churches but use the same sky.
		_ember = Ember.new()
		add_child(_ember)
		_ember.build({"corona_radius": 1.0, "corona_center": Vector3.ZERO}, [])
	_west = west.normalized()
	_environment.sky.set_meta(&"island_ember", weakref(_ember))
	if _last_hour >= 0:
		_apply_day(_profile, _last_hour)
		_publish_clouds()


func _position_ember() -> void:
	if is_instance_valid(_ember) and is_instance_valid(_camera):
		var sun := sun_direction()
		_ember.place_sun(_camera, sun, _daylight, clampf(_last_light.x, 0.0, 1.0))
		var source := Vector3.ZERO
		if _daylight and sun.y > 0.0 and sun.dot(-_camera.global_basis.z) > 0.1:
			var screen := _camera.get_viewport().get_visible_rect().size
			var uv := _camera.unproject_position(_camera.global_position + sun * 50.0) / screen
			source = Vector3(uv.x, uv.y, smoothstep(0.0, 0.14, sun.y))
		_grade.set_shader_parameter("solar_source", source)


func _apply_day(profile: Dictionary, hour: float) -> void:
	var distance := absf(hour - 12.0)
	var noon := 1.0 - smoothstep(0.0, 6.0, distance)
	var dawn := smoothstep(3.0, 5.5, hour) * (1.0 - smoothstep(6.0, 10.0, hour))
	var night := smoothstep(6.0, 9.0, distance)
	_night = night
	if _environment.sdfgi_enabled:
		_grade.set_shader_parameter("indirect_night", night)
	var twilight := smoothstep(6.0, 8.0, distance)
	var direct := 1.0 - twilight
	# The solar path stays below the horizon throughout the moonless night.
	var azimuth: float = profile.azimuth_deg + (hour - 18.0) * 15.0
	var horizon: float = profile.elevation_deg
	_daylight = distance < 8.0
	if is_instance_valid(_ember):
		if _west != Vector3.ZERO:
			azimuth = rad_to_deg(atan2(_west.x, _west.z)) + (hour - 18.0) * 15.0
		horizon = 21.0
	var elevation := lerpf(lerpf(horizon, 66.0, noon), -10.0, twilight)
	_sun.rotation_degrees = Vector3(-elevation, azimuth, 0.0)
	_position_ember()
	# Relative optical path at sea level, regularized at the horizon.
	var sine := maxf(0.0, sin(deg_to_rad(elevation)))
	var air_mass := 1.0 / sqrt(sine * sine + 0.0025)
	var transmission := Vector3(exp(-0.055 * air_mass), exp(-0.11 * air_mass), exp(-0.22 * air_mass))
	sky_material.set_shader_parameter("sun_transmission", transmission)
	_base_key = profile.key_energy * direct * (1.0 + 0.06 * noon)
	if is_instance_valid(_ember):
		_base_key *= smoothstep(-6.0, 6.0, elevation)
	var warm := Color(profile.key_color).lerp(Color("ffd6b5"), dawn)
	_base_color = warm.lerp(Color("fff3df"), noon).lerp(Color("a0c4ff"), night)
	_base_fill = profile.fill_energy * (1.06 - 0.64 * night)
	# Leave dawn, sunset and starlight intact. Cloud already attenuates the key.
	var eclipse := noon * (1.0 - 0.7 * clampf(_last_light.x, 0.0, 1.0)) if is_instance_valid(_ember) else 0.0
	_base_key *= 1.0 - 0.35 * eclipse
	_base_fill *= 1.0 - 0.15 * eclipse
	var sky_gain := Vector3.ONE.lerp(Vector3(0.58, 0.65, 0.76), eclipse)
	sky_material.set_shader_parameter("eclipse_gain", sky_gain)
	var fill := Color(profile.fill_color).lerp(Color("93b8e0"), noon)
	_environment.ambient_light_color = fill.lerp(Color("547aba"), night)
	var haze := Color(profile.get("fog_color", "#ffd3a8")).lerp(Color("ffe3ca"), dawn)
	_environment.fog_light_color = haze.lerp(Color("bed8ef"), noon).lerp(Color("263959"), night)
	_environment.fog_density = lerpf(0.048 + dawn * 0.065 + direct * (1.0 - noon) * 0.021, profile.get("fog_density", 0.66),
			profile.get("mist", 0.0))
	# Use the recorded sun position so a seek gives the same exposure as playback.
	_environment.tonemap_exposure = profile.exposure * (1.0 - 0.31 * noon + 0.09 * night)
	_environment.tonemap_white = profile.white_point + 0.5 * noon
	_grade.set_shader_parameter("low_sun", (1.0 - noon) * (1.0 - twilight))
	# Approximate linear hemispherical averages of the clear, overcast and starry sky.
	var clear := Vector3(0.447, 0.258, 0.231).lerp(Vector3(0.41, 0.31, 0.29), dawn)
	clear = clear.lerp(Vector3(0.25, 0.36, 0.51), noon)
	var cloud: float = profile.get("overcast", _rain_intensity)
	_cloud_strength = direct * (1.0 - night) * (1.0 - cloud) * (0.025 + 0.33 * noon)
	clear += (Vector3.ONE - transmission) * 0.045
	_diffuse = clear.lerp(Vector3(0.23, 0.26, 0.31), cloud) * sky_gain
	_diffuse = _diffuse.lerp(Vector3(0.042, 0.070, 0.134) * (1.0 - 0.55 * cloud), night)
	_environment.sky.set_meta(&"island_diffuse", _diffuse)
	_environment.sky.set_meta(&"island_dusk", smoothstep(5.0, 8.0, distance))
	sky_material.set_shader_parameter("dawn", dawn)
	sky_material.set_shader_parameter("daylight", noon)
	sky_material.set_shader_parameter("night", night)


func resume_cloud_shadows() -> void:
	# A simultaneous scene change can remove the sun before the menu finishes exiting.
	if is_instance_valid(_sun) and _sun.is_inside_tree():
		_publish_clouds()


func _publish_clouds() -> void:
	var strength := _cloud_strength if _sun.shadow_enabled else 0.0
	RenderingServer.global_shader_parameter_set(&"island_sun", sun_direction())
	RenderingServer.global_shader_parameter_set(&"island_clouds",
			Vector4(cloud_phase.x, cloud_phase.y, _profile.cloud_coverage, strength))


func _exit_tree() -> void:
	visibility.clear()
	_set_sheltered_camera(null)
	if _street_probe:
		_street_probe.clear()
	_clear_gel_focus()
	set_ray_reflections(false)
	if _wet_player:
		_wet_player.enabled = false
		RenderingServer.call_on_render_thread(_wet_player.release)
	set_slime_ssr(false)
	RenderingServer.global_shader_parameter_set(&"island_clouds", Vector4.ZERO)


func _set_sun_energy(energy: float) -> void:
	# A dark key still supplies the sky direction. Exclude it from scene lighting
	# and cascade rendering without touching the player's shadow settings.
	var mode := DirectionalLight3D.SKY_MODE_SKY_ONLY if energy == 0.0 \
			else DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY
	if _sun.sky_mode != mode:
		_sun.sky_mode = mode
	_sun.light_energy = energy


func sample(state: RefCounted, hour := 18.0) -> void:
	var light := Vector3(state.air.cloud, state.air.fog, state.air.rain)
	var weather_changed := light != _last_light
	if weather_changed:
		_last_light = light
		var settings: Dictionary = get_parent()._render_settings
		var profile: Dictionary = settings.sunset.duplicate()
		var overcast: Dictionary = settings.rainy
		for field in ["key_energy", "fill_sky_share", "white_point", "saturation", "sun_angular_deg", "glow_intensity"]:
			profile[field] = lerpf(settings.sunset[field], overcast[field], light.x)
		profile.cloud_coverage = lerpf(0.35, overcast.cloud_coverage, light.x)
		profile.fog_depth_begin = lerpf(12.0, overcast.fog_depth_begin, light.y)
		profile.fog_depth_end = lerpf(90.0, overcast.fog_depth_end, light.y)
		profile.mist = light.y
		profile.fog_density = overcast.fog_density
		profile.fog_color = Color("ffd3a8").lerp(Color(overcast.fog_color), light.y)
		profile.rain_intensity = light.z
		profile.overcast = light.x * float(overcast.rain_intensity)
		_profile = profile
		_apply_weather(profile)
		# Diffuse weather already raises the midtones through fog and sky fill.
		_grade.set_shader_parameter("clear_light", 1.0 - maxf(light.x, light.y))
	var changed := weather_changed or hour != _last_hour
	if changed:
		_last_hour = hour
		_apply_day(_profile, hour)
	var pulse: float = state.flash_strength()
	if changed or pulse != _last_pulse or pulse > 0.0:
		# Crest temporarily scales these values between pre- and post-draw.
		# Compose over the current blend, including on the final frame.
		_set_sun_energy(_base_key + 1.85 * pulse)
		_sun.light_color = _base_color.lerp(Color("e1ecff"), pulse)
		_environment.ambient_light_energy = _base_fill + 0.62 * pulse
	if pulse != _last_pulse or pulse > 0.0:
		_last_pulse = pulse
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
	# Same world-space drift for cloud volume and receivers. Match CLOUD_SCALE.
	var phase: Vector2 = state.drift * 0.032
	if changed or phase != cloud_phase:
		cloud_phase = phase
		sky_material.set_shader_parameter("cloud_phase", cloud_phase)
		_publish_clouds()


# Keep allocations through brief crossings. Only request a render callback on expiry.
class IdleBuffers extends CompositorEffect:
	const GRACE := 2.0
	var _wet := 0.0
	var _ssr := 0.0
	var _gi := 0.0
	var _expired: Array[StringName] = []

	func _init() -> void:
		effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
		enabled = false

	func advance(delta: float, wet: WetPlayer, env: Environment) -> void:
		var expired: Array[StringName] = []
		if wet and wet.enabled:
			_wet = GRACE
		elif _wet > 0.0:
			_wet -= delta
			if _wet <= 0.0:
				wet.target.size = Vector2i(2, 2)
				expired.append(&"wet_street")
		if env.ssr_enabled:
			_ssr = GRACE
		elif _ssr > 0.0:
			_ssr -= delta
			if _ssr <= 0.0:
				expired.append(&"rb_ssr")
		if env.sdfgi_enabled:
			_gi = GRACE
		elif _gi > 0.0:
			_gi -= delta
			if _gi <= 0.0:
				# Forward+ shares these outputs with VoxelGI, unused by this rig.
				expired.append(&"rbgi")
		if not expired.is_empty():
			RenderingServer.call_on_render_thread(set.bind("_expired", expired))
			enabled = true
		elif enabled:
			enabled = false

	func _render_callback(_type: int, data: RenderData) -> void:
		var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
		if buffers:
			for context in _expired:
				buffers.clear_context(context)
