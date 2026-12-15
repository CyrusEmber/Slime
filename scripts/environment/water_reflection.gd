extends Node

## Half-resolution shoreline reflection. Layer 2 contains the shore meshes.
const SHORE_MASK := preload("res://scripts/environment/island_props.gd").SHORE_MASK

var enabled := true
var active := false
var viewport: SubViewport
var mirror: Camera3D
var _source: Camera3D
var _material: ShaderMaterial
var _level: float
var min_fresnel: float


func setup(source: Camera3D, material: ShaderMaterial, settings: Dictionary) -> void:
	_source = source
	_material = material
	_level = float(settings["level"])
	min_fresnel = float(settings["planar_min_fresnel"])
	# Update after the follow camera has moved.
	process_priority = 10
	_process(0.0)


func _process(_delta: float) -> void:
	var forward := -_source.global_basis.z
	var pitch := asin(clampf(-forward.y, -1.0, 1.0))
	var half_fov := deg_to_rad(_source.fov * 0.5)
	var top := maxf(pitch - half_fov, 0.0)
	var fresnel := 0.02 + 0.98 * pow(1.0 - sin(top), 5.0)
	var wanted := enabled and _source.global_position.y > _level and pitch + half_fov > 0.0 and fresnel >= min_fresnel
	if wanted != active:
		if wanted and viewport == null:
			_build_viewport()
		active = wanted
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
		_material.set_shader_parameter("planar_enabled", active)
	if not active:
		return

	viewport.size = (Vector2i(_source.get_viewport().get_visible_rect().size) / 2).max(Vector2i(2, 2))
	var eye := _source.global_position
	eye.y = 2.0 * _level - eye.y
	# Reflect both axes. look_at rebuilds a right-handed basis, so the water
	# shader reverses X when sampling the resulting image.
	mirror.look_at_from_position(eye, eye + forward.bounce(Vector3.UP), _source.global_basis.y.bounce(Vector3.UP))
	mirror.fov = _source.fov
	mirror.near = _source.near
	mirror.far = _source.far


func _build_viewport() -> void:
	viewport = SubViewport.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.use_hdr_2d = true
	viewport.canvas_cull_mask = 0
	add_child(viewport)
	mirror = Camera3D.new()
	mirror.cull_mask = SHORE_MASK
	viewport.add_child(mirror)
	refresh_environment()
	_material.set_shader_parameter("reflect_tex", viewport.get_texture())


func refresh_environment() -> void:
	if mirror == null:
		return
	var environment := _source.get_world_3d().environment.duplicate() as Environment
	environment.fog_enabled = false
	environment.glow_enabled = false
	environment.adjustment_enabled = false
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.tonemap_exposure = 1.0
	mirror.environment = environment
