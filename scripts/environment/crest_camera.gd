extends Node
## Forward+ camera bindings for WaterReflections and UnderwaterRenderer.
const Waterline := preload("res://scripts/environment/crest_waterline.gd")
const SkyView := preload("res://scripts/environment/crest_sky.gd")
const Cards := preload("res://scripts/render/crown_impostors.gd")
const WATER_LAYER := 1 << 4
const SPATIAL_FIELDS := ["ClipLod", "AlbedoLod", "AbsorptionLod", "ScatteringLod", "ShadowLod"]
var shore_materials: Array[ShaderMaterial] = []
var _shore_base: Dictionary[ShaderMaterial, Shader] = {}
var _shore_mirror: Dictionary[ShaderMaterial, Shader] = {}
var _clipping := false
var _surface: ShaderMaterial
var optics := preload("res://scripts/environment/optical_layers.gd").new()
var _volume := ShaderMaterial.new()
var _quad := MeshInstance3D.new()
var _line := MeshInstance3D.new()
var _meniscus: ShaderMaterial
var _mirror: Camera3D
var _target: SubViewport
var _eco_frame := -2
var _eco_pose := Transform3D.IDENTITY
var _eco_height := 0.0
var _settings: Dictionary
var _copy_keys: Array[String] = []
var _level := 0.0
var _line_map: Waterline
var _sky_key: Array = []
var _sky_pending := false
var _sky_probe := Vector3.ZERO
var _environment: Environment
var _sun: DirectionalLight3D
var _multiplier := 1.0
var _saved := Vector4.ONE
var _restore_pending := false
var underwater_shafts := 1.0
var specialize_underwater := true
var skip_covered_sky := true
var _island_water := false
var _general_shader: Shader
var _above_shader: Shader
var _shallow_shader: Shader
var _submerged_shader: Shader
var _sky_view: SkyView


static func has_spatial_fields(layers: Array) -> bool:
	return SPATIAL_FIELDS.any(func(key): return layers.has(key))


static func environmental_multiplier(absorption: Vector3, height: float, factor: float, weight: float) -> float:
	var average := (absorption.x + absorption.y + absorption.z) / 3.0
	return exp(average * minf(height * 0.25 * factor, 0.0) * weight)


func _before_draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera and not is_queued_for_deletion():
		var count := optics.bind(camera, [_surface, _volume])
		_quad.visible = count > 0 or _surface.get_shader_parameter("crest_underwater_enabled")
	if _multiplier >= 1.0 or not _environment or _restore_pending or is_queued_for_deletion():
		return
	_saved = Vector4(_environment.ambient_light_energy, _environment.background_energy_multiplier,
			_environment.fog_density, _sun.light_energy if is_instance_valid(_sun) else 0.0)
	_restore_pending = true
	_environment.ambient_light_energy = _saved.x * _multiplier
	# Forward+ uses background radiance for sky reflections.
	if _environment.reflected_light_source == Environment.REFLECTION_SOURCE_SKY or (
			_environment.reflected_light_source == Environment.REFLECTION_SOURCE_BG
			and _environment.background_mode == Environment.BG_SKY):
		_environment.background_energy_multiplier = _saved.y * _multiplier
	_environment.fog_density = _saved.z * _multiplier
	if is_instance_valid(_sun):
		_sun.light_energy = _saved.w * _multiplier


func _restore_lighting() -> void:
	if not _restore_pending:
		return
	_environment.ambient_light_energy = _saved.x
	_environment.background_energy_multiplier = _saved.y
	_environment.fog_density = _saved.z
	if is_instance_valid(_sun):
		_sun.light_energy = _saved.w
	_restore_pending = false


func setup(surface: ShaderMaterial, preview: RefCounted) -> void:
	RenderingServer.frame_pre_draw.connect(_before_draw)
	RenderingServer.frame_post_draw.connect(_restore_lighting)
	tree_exiting.connect(_restore_lighting)
	_surface = surface
	# All ordinary transparent attachments follow the water. Depth and
	# the shared optical pass resolve bodies, independent of form IDs.
	_surface.render_priority = -1
	_settings = preview.reflection
	_island_water = preview.sample_name == "Island" and preview.example_guid.is_empty()
	_general_shader = surface.shader
	if _island_water and not has_spatial_fields(preview.enabled_layers):
		# Keep the same uniforms, textures and optical inputs on both sides of the transition.
		var uniform_fields := "#define ISLAND_UNIFORM_FIELDS\n" + _general_shader.code
		_above_shader = Shader.new()
		_above_shader.code = "#define ISLAND_ABOVE_WATER\n" + uniform_fields
		_shallow_shader = Shader.new()
		_shallow_shader.code = uniform_fields
		_submerged_shader = Shader.new()
		_submerged_shader.code = "#define ISLAND_SUBMERGED\n" + uniform_fields
	_level = surface.get_shader_parameter("water_level")
	_volume.shader = preload("res://assets/shaders/environment/crest_volume.gdshader")
	_volume.render_priority = -100
	var surface_keys := {}
	for info in surface.shader.get_shader_uniform_list():
		surface_keys[info.name] = true
	for info in _volume.shader.get_shader_uniform_list():
		var key: String = info.name
		if key.begins_with("_Crest_") and surface_keys.has(key) and not preview.meniscus.has(key):
			_copy_keys.append(key)
		if preview.volume.has(key):
			var value = preview.volume[key]
			if key in ["_Crest_DitheringEnabled", "_Crest_CausticsEnabled"]:
				value = bool(value)
			_volume.set_shader_parameter(key, value)
			if surface_keys.has(key) and not preview.properties.has(key):
				surface.set_shader_parameter(key, value)
		elif key.begins_with("crest_") or key in ["water_level", "bed_height", "water_extent"]:
			_volume.set_shader_parameter(key, surface.get_shader_parameter(key))
	_line_map = preview.waterline
	surface.set_shader_parameter("crest_shadow_lod", preview.enabled_layers.has("ShadowLod"))
	var shadow: Dictionary = preview.renderer._ShadowLod
	var factor := float(shadow._SoftJitterExtinctionFactor) if shadow._Enabled and shadow._DynamicSoftShadows else 1.0
	_surface.set_shader_parameter("crest_soft_shadow_factor", factor)
	_volume.set_shader_parameter("crest_soft_shadow_factor", factor)
	_surface.set_shader_parameter("crest_waterline", _line_map.texture)
	_volume.set_shader_parameter("crest_waterline", _line_map.texture)
	var rect := QuadMesh.new()
	rect.size = Vector2(2, 2)
	_quad.mesh = rect
	_quad.layers = WATER_LAYER
	_quad.material_override = _volume
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad.extra_cull_margin = 16384
	add_child(_quad)
	_meniscus = _volume.duplicate()
	_meniscus.render_priority = 100
	_meniscus.set_shader_parameter("meniscus_pass", true)
	for key in ["_Crest_RefractionEnabled", "_Crest_LightingEnabled"]:
		_meniscus.set_shader_parameter(key, bool(preview.meniscus[key]))
	_line.mesh = rect
	_line.layers = WATER_LAYER
	_line.material_override = _meniscus
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_line.extra_cull_margin = 16384
	add_child(_line)


func draw_waterline(camera: Camera3D) -> void:
	var width := 1.0 + 2.0 * camera.near
	var side := mini(2048, ceili(width / Waterline.TEXEL))
	var texel := maxf(Waterline.TEXEL, width / side)
	var eye := Vector2(camera.global_position.x, camera.global_position.z)
	var center := (eye / texel).floor() * texel
	var origin: Vector2 = _surface.get_shader_parameter("crest_center")
	var params := PackedFloat32Array([origin.x, origin.y, center.x, center.y, eye.x, eye.y,
			_surface.get_shader_parameter("crest_base_scale"), _surface.get_shader_parameter("crest_mesh_alpha"),
			_surface.get_shader_parameter("crest_mesh_density"), _surface.get_shader_parameter("crest_lod_black_point"),
			_surface.get_shader_parameter("crest_last_pair"), width])
	RenderingServer.call_on_render_thread(_line_map.draw.bind(side, params.to_byte_array()))
	for material in [_surface, _volume, _meniscus]:
		material.set_shader_parameter("crest_line_center", center)
		material.set_shader_parameter("crest_line_texel", texel)


# Unity SHEvalLinearL0L1 at direction zero returns the packed SH A.w.
# Only Y00 and the constant part of Y20 survive. Project raw sky radiance
# with the Lambert L2 factor 1/4, without filtering it a second time.
static func probe_at_zero(sky: Image, rotation := Basis.IDENTITY) -> Vector3:
	var size := sky.get_size()
	var sum := Vector3.ZERO
	var total := 0.0
	for y in size.y:
		var ring := sin(PI * (y + 0.5) / size.y)
		for x in size.x:
			var angle := TAU * (x + 0.5) / size.x
			var ray := Vector3(-ring * sin(angle), cos(PI * (y + 0.5) / size.y), -ring * cos(angle))
			var z := (rotation * ray).z
			var weight := ring * (1.0 - (5.0 / 16.0) * (3.0 * z * z - 1.0))
			var color := sky.get_pixel(x, y)
			sum += Vector3(color.r, color.g, color.b) * weight
			total += weight
	return sum / total


func _volume_ambient(environment: Environment, fill: Vector3, radiance: Vector3) -> Vector3:
	if environment.ambient_light_source == Environment.AMBIENT_SOURCE_DISABLED:
		return Vector3.ZERO
	var use_sky := environment.ambient_light_source == Environment.AMBIENT_SOURCE_SKY or (
			environment.ambient_light_source == Environment.AMBIENT_SOURCE_BG
			and environment.background_mode == Environment.BG_SKY)
	if not use_sky or not environment.sky:
		return fill
	# The island publishes its linear sky estimate in the same step as the key.
	# External panoramas still need the SH projection below.
	if environment.sky.has_meta(&"island_diffuse"):
		var diffuse: Vector3 = environment.sky.get_meta(&"island_diffuse")
		var energy := environment.ambient_light_energy * environment.background_energy_multiplier
		return fill.lerp(diffuse * energy, environment.ambient_light_sky_contribution)
	# Cache diffuse sky samples in small steps. The direct glint still moves every frame.
	var direction: Vector3 = _surface.get_shader_parameter("sun_direction")
	var key := [environment.sky, environment.sky_rotation, environment.background_energy_multiplier,
			radiance.snapped(Vector3.ONE * 0.05), direction.snapped(Vector3.ONE * 0.025)]
	var material := environment.sky.sky_material as ShaderMaterial
	if material:
		key.append(material.get_shader_parameter("overcast"))
		key.append(material.get_shader_parameter("cloud_coverage"))
	# The sky texture still holds the previous lighting (black at startup)
	# until Forward+ has drawn a frame with the new profile.
	if _sky_key != key:
		_sky_key = key
		_sky_pending = true
		if _sky_probe == Vector3.ZERO:
			return fill
	elif _sky_pending:
		var sky := RenderingServer.sky_bake_panorama(environment.sky.get_rid(), 1.0, false, Vector2i(32, 16))
		if not sky or sky.is_empty():
			return fill
		_sky_probe = probe_at_zero(sky, Basis.from_euler(environment.sky_rotation))
		_sky_pending = false
	var contribution := _sky_probe * environment.ambient_light_energy * environment.background_energy_multiplier
	return fill.lerp(contribution, environment.ambient_light_sky_contribution)


# Keep the opaque depth and shadow passes free of discard when the mirror is off.
func set_shore_clip(active: bool) -> void:
	if active == _clipping:
		return
	_clipping = active
	if active and _shore_mirror.is_empty():
		for material in shore_materials:
			if not material.shader.code.contains("#ifdef SHORE_MIRROR_CLIP"):
				continue
			var clipped := Shader.new()
			clipped.code = "#define SHORE_MIRROR_CLIP\n" + material.shader.code
			_shore_base[material] = material.shader
			_shore_mirror[material] = clipped
	var variants := _shore_mirror if active else _shore_base
	for material in variants:
		material.shader = variants[material]


func _make_mirror() -> void:
	_target = SubViewport.new()
	_target.use_hdr_2d = bool(_settings._HDR)
	_target.transparent_bg = not _settings._Sky
	_target.canvas_cull_mask = 0
	_target.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_target)
	_mirror = Camera3D.new()
	_mirror.cull_mask = int(_settings._Layers.m_Bits) & ~WATER_LAYER & ~optics.AIR_MASK
	_mirror.far = _settings._FarClipPlane
	_target.add_child(_mirror)
	_surface.set_shader_parameter("reflection_color", _target.get_texture())


func update_view(camera: Camera3D, controls: Dictionary, sun: DirectionalLight3D, absorption: Vector3) -> void:
	_multiplier = 1.0
	if not camera:
		return
	var depth: float = _surface.get_shader_parameter("crest_view_depth")
	var immersed := bool(controls.volume) and depth > 0.0
	if _submerged_shader:
		# At exactly -2 the near-plane mask can still see a wave crest.
		var shader := _general_shader
		if depth < -2.0:
			shader = _above_shader
		elif specialize_underwater and immersed:
			shader = _submerged_shader if depth > 2.0 else _shallow_shader
		if _surface.shader != shader:
			_surface.shader = shader
	_surface.set_shader_parameter("crest_underwater_enabled", bool(controls.volume))
	var slope := 0.0
	if skip_covered_sky and _submerged_shader and immersed \
			and camera.projection == Camera3D.PROJECTION_PERSPECTIVE:
		slope = controls.get("sky_slope", 0.0)
	_volume.set_shader_parameter("covered_sky_slope", slope)
	_volume.set_shader_parameter("crest_view_depth", depth)
	var wet_view := bool(controls.volume) and depth > -2.0 * camera.near
	# Within one near-plane distance of re-entry, keep an existing target briefly.
	# This never enables the pass or allocates a target on a dry frame.
	optics.prepare_air(self, camera, _surface, wet_view,
			controls.volume and not wet_view and depth > -3.0 * camera.near)
	_volume.set_shader_parameter("crest_underwater_enabled", bool(controls.volume))
	_quad.global_position = camera.global_position
	_line.global_position = camera.global_position
	_line.visible = bool(controls.meniscus)
	_meniscus.set_shader_parameter("_Crest_Radius", controls.radius)
	_meniscus.set_shader_parameter("_Crest_RefractionStrength", controls.refraction)
	_volume.set_shader_parameter("crest_time", _surface.get_shader_parameter("crest_time"))
	for key in _copy_keys:
		var value = _surface.get_shader_parameter(key)
		if value != null:
			_volume.set_shader_parameter(key, value)
			_meniscus.set_shader_parameter(key, value)
	# Both passes consume the same snapshot. Sun radiance is published once
	# below, after applying the current environment multiplier.
	for key in ["sun_direction", "crest_soft_shadow_factor", "crest_extinction_length", "crest_center", "crest_base_scale", "crest_mesh_alpha"]:
		var shared = _surface.get_shader_parameter(key)
		_volume.set_shader_parameter(key, shared)
		_meniscus.set_shader_parameter(key, shared)
	var height: float = controls.get("surface_y", _level + controls.level)
	var environment := camera.environment if camera.environment else camera.get_world_3d().environment
	_environment = environment
	_sun = sun
	var ember
	if _island_water and controls.volume and is_instance_valid(sun) and environment and environment.sky \
			and camera.projection == Camera3D.PROJECTION_PERSPECTIVE \
			and depth > -2.0 * camera.near \
			and environment.sky.has_meta(&"island_ember"):
		ember = environment.sky.get_meta(&"island_ember").get_ref()
	if ember:
		if not _sky_view:
			_sky_view = SkyView.new()
			add_child(_sky_view)
			_surface.set_shader_parameter("outer_sky", _sky_view.get_texture())
		_sky_view.follow(camera, environment, ember, sun, _surface)
	elif _sky_view:
		_sky_view.suspend()
	_surface.set_shader_parameter("outer_active", ember != null)
	if environment and controls.volume and controls.environment:
		_multiplier = environmental_multiplier(absorption, camera.global_position.y - height,
				_volume.get_shader_parameter("_Crest_OutScatteringFactor"), controls.weight)
	var radiance: Vector3 = _surface.get_shader_parameter("sun_radiance")
	var shafts := 0.0
	if _island_water and controls.volume and underwater_shafts > 0.0 and camera.global_position.y < height \
			and environment and environment.sky:
		var sky := environment.sky.sky_material as ShaderMaterial
		if sky:
			var daylight = sky.get_shader_parameter("daylight")
			var overcast = sky.get_shader_parameter("overcast")
			if daylight != null and overcast != null:
				shafts = underwater_shafts * float(daylight) * (1.0 - float(overcast))
	_surface.set_shader_parameter("shaft_strength", shafts)
	_volume.set_shader_parameter("shaft_strength", shafts)
	for material in [_surface, _volume, _meniscus]:
		material.set_shader_parameter("crest_environment_weight", 1.0 - _multiplier)
		material.set_shader_parameter("sun_radiance", radiance * _multiplier)
	if environment:
		var c := environment.ambient_light_color.srgb_to_linear()
		var fill := Vector3(c.r, c.g, c.b) * environment.ambient_light_energy
		var fog := environment.fog_light_color.srgb_to_linear()
		_surface.set_shader_parameter("crest_air_color", Vector3(fog.r, fog.g, fog.b) * environment.fog_light_energy)
		_surface.set_shader_parameter("crest_air_depth", Vector4(environment.fog_depth_begin,
				environment.fog_depth_end, environment.fog_depth_curve,
				environment.fog_density * _multiplier if environment.fog_enabled else 0.0))
		var ambient := _volume_ambient(environment, fill, radiance) * _multiplier
		for material in [_surface, _volume, _meniscus]:
			material.set_shader_parameter("crest_underwater_ambient", ambient)
	var below := camera.global_position.y < height
	var enabled: bool = bool(controls.mirror) and (controls.side == 0 or controls.side == (2 if below else 1))
	if enabled and not _target:
		_make_mirror()
	var clip_shore := enabled and _mirror.cull_mask == preload("res://scripts/environment/island_props.gd").SHORE_MASK
	set_shore_clip(clip_shore)
	_surface.set_shader_parameter("reflection_active", enabled)
	if not enabled:
		_eco_frame = -2
		if _target and _target.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			_target.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	var size := camera.get_viewport().get_visible_rect().size
	var resolution := int(_settings._Resolution)
	var pixels := Vector2i(roundi(resolution * size.aspect()), resolution)
	var scale := 1.0 - (float(_settings._Overscan) - 1.0) * 0.5
	var fov := rad_to_deg(2.0 * atan(tan(deg_to_rad(camera.fov * 0.5)) / scale))
	var frame := Engine.get_process_frames()
	if _island_water and controls.mirror == 2.0:
		# Keep the sampled plane and its clipped texture together for at most one frame.
		var tolerance := minf(0.01, absf(camera.global_position.y - height) * 0.02)
		if frame == _eco_frame + 1 and camera.global_transform == _eco_pose \
				and pixels == _target.size and is_equal_approx(fov, _mirror.fov) \
				and below == (camera.global_position.y < _eco_height) and absf(height - _eco_height) <= tolerance:
			_target.render_target_update_mode = SubViewport.UPDATE_DISABLED
			return
		_eco_frame = frame
		_eco_pose = camera.global_transform
		_eco_height = height
	else:
		_eco_frame = -2
		if (frame + int(_settings._FrameRefreshOffset)) % maxi(1, int(_settings._RefreshPerFrames)):
			return
	_target.size = pixels
	_surface.set_shader_parameter("reflection_overscan", scale)
	_mirror.fov = fov
	var pose := camera.global_transform
	pose.origin.y = 2.0 * height - pose.origin.y
	var forward := (-pose.basis.z).bounce(Vector3.UP)
	var up := pose.basis.y.bounce(Vector3.UP)
	_mirror.global_transform = Transform3D(Basis.looking_at(forward, up), pose.origin)
	# Clip on the same plane and frame as this reflection. Keep the viewer's half-space.
	if clip_shore:
		var plane := Vector2(height, -1.0 if below else 1.0)
		for material in shore_materials:
			material.set_shader_parameter("shore_mirror_plane", plane)
			if material.has_meta(Cards.KEY):
				material.get_meta(Cards.KEY).uniform(&"shore_mirror_plane", plane)
	_target.render_target_update_mode = SubViewport.UPDATE_ONCE
