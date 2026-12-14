extends Node
## Forward+ camera bindings for WaterReflections and UnderwaterRenderer.
const WATER_LAYER := 1 << 4
var _surface: ShaderMaterial
var _volume := ShaderMaterial.new()
var _quad := MeshInstance3D.new()
var _line := MeshInstance3D.new()
var _meniscus: ShaderMaterial
var _mirror: Camera3D
var _target: SubViewport
var _settings: Dictionary
var _copy_keys: Array[String] = []
var _level := 0.0


func setup(surface: ShaderMaterial, preview: RefCounted) -> void:
	_surface = surface
	_settings = preview.reflection
	_level = surface.get_shader_parameter("water_level")
	_volume.shader = preload("res://assets/shaders/environment/crest_volume.gdshader")
	_volume.render_priority = -100
	var surface_keys := {}
	for info in surface.shader.get_shader_uniform_list():
		surface_keys[info.name] = true
	for info in _volume.shader.get_shader_uniform_list():
		var key: String = info.name
		if key.begins_with("_Crest_") and surface_keys.has(key):
			_copy_keys.append(key)
		if preview.volume.has(key):
			_volume.set_shader_parameter(key, preview.volume[key])
		elif key.begins_with("crest_") or key == "water_level":
			_volume.set_shader_parameter(key, surface.get_shader_parameter(key))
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


func _make_mirror() -> void:
	_target = SubViewport.new()
	_target.use_hdr_2d = bool(_settings._HDR)
	_target.transparent_bg = not _settings._Sky
	_target.canvas_cull_mask = 0
	_target.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_target)
	_mirror = Camera3D.new()
	_mirror.cull_mask = int(_settings._Layers.m_Bits) & ~WATER_LAYER
	_mirror.far = _settings._FarClipPlane
	_target.add_child(_mirror)
	_surface.set_shader_parameter("reflection_color", _target.get_texture())


func update_view(camera: Camera3D, controls: Dictionary) -> void:
	if not camera:
		return
	_quad.visible = bool(controls.volume)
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
	for key in ["sun_direction", "sun_radiance", "crest_center", "crest_base_scale", "crest_mesh_alpha", "crest_overcast"]:
		_volume.set_shader_parameter(key, _surface.get_shader_parameter(key))
		_meniscus.set_shader_parameter(key, _surface.get_shader_parameter(key))
	var environment := camera.get_world_3d().environment
	if environment:
		var c := environment.ambient_light_color.srgb_to_linear()
		_volume.set_shader_parameter("ambient_radiance", Vector3(c.r, c.g, c.b) * environment.ambient_light_energy)
		_surface.set_shader_parameter("ambient_radiance", _volume.get_shader_parameter("ambient_radiance"))
		_meniscus.set_shader_parameter("ambient_radiance", _volume.get_shader_parameter("ambient_radiance"))
	var height: float = controls.get("surface_y", _level + controls.level)
	var below := camera.global_position.y < height
	var enabled: bool = bool(controls.mirror) and (controls.side == 0 or controls.side == (2 if below else 1))
	_surface.set_shader_parameter("reflection_active", enabled)
	if not enabled:
		return
	if not _target:
		_make_mirror()
	if (Engine.get_process_frames() + int(_settings._FrameRefreshOffset)) % maxi(1, int(_settings._RefreshPerFrames)):
		return
	var size := camera.get_viewport().get_visible_rect().size
	var resolution := int(_settings._Resolution)
	_target.size = Vector2i(roundi(resolution * size.aspect()), resolution)
	var scale := 1.0 - (float(_settings._Overscan) - 1.0) * 0.5
	_surface.set_shader_parameter("reflection_overscan", scale)
	_mirror.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(camera.fov * 0.5)) / scale))
	var pose := camera.global_transform
	pose.origin.y = 2.0 * height - pose.origin.y
	var forward := (-pose.basis.z).bounce(Vector3.UP)
	var up := pose.basis.y.bounce(Vector3.UP)
	_mirror.global_transform = Transform3D(Basis.looking_at(forward, up), pose.origin)
	_target.render_target_update_mode = SubViewport.UPDATE_ONCE
