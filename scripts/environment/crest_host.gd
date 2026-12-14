extends Node
## Dedicated island host. No comparison renderer or legacy wave queries.
const Preview := preload("res://scripts/environment/crest_preview.gd")
var crest_preview := Preview.new()
var contacts: Node
var current := Vector2.ZERO
var profile: RefCounted
var _surface: ShaderMaterial
var _bound := false
var _elapsed := 0.0
var _sun: DirectionalLight3D
var _camera := preload("res://scripts/environment/crest_camera.gd").new()


func _ready() -> void:
	get_parent().layers = _camera.WATER_LAYER
	_surface = get_parent().material_override
	contacts.level = _surface.get_shader_parameter("water_level")
	if not RenderingServer.get_rendering_device():
		push_error("Crest requires a RenderingDevice.")
		return
	crest_preview.start(_surface, self)


func _process(delta: float) -> void:
	if not crest_preview.ready:
		return
	if not is_instance_valid(_sun):
		for light in get_parent().get_parent().find_children("*", "DirectionalLight3D", true, false):
			_sun = light
			break
	if _sun:
		var rgb := _sun.light_color.srgb_to_linear()
		_surface.set_shader_parameter("sun_direction", _sun.global_basis.z.normalized())
		_surface.set_shader_parameter("sun_radiance", Vector3(rgb.r, rgb.g, rgb.b) * _sun.light_energy)
	if not _bound:
		_bound = true
		for key in ["displacement", "slopes", "absorption", "scattering", "albedo", "flow"]:
			_surface.set_shader_parameter("crest_" + key, crest_preview.get(key))
		get_parent().show()
		add_child(_camera)
		_camera.setup(_surface, crest_preview)
	var controls: Dictionary = crest_preview.tuning.camera.duplicate()
	controls.level = crest_preview.tuning.fields.level
	_surface.set_shader_parameter("_Crest_FoamBioluminescenceEnabled", bool(controls.glow))
	_elapsed += minf(delta, 0.1)
	_surface.set_shader_parameter("crest_time", _elapsed)
	var camera := get_viewport().get_camera_3d()
	if camera and OS.get_cmdline_user_args().has("--crest-scene"):
		crest_preview.view_center = Vector2(camera.global_position.x, camera.global_position.z)
		_surface.set_shader_parameter("crest_center", crest_preview.view_center)
		get_parent().global_position = Vector3(camera.global_position.x, 0, camera.global_position.z)
	if camera and _sun and crest_preview.enabled_layers.has("ShadowLod"):
		var vp := camera.get_camera_projection() * Projection(camera.get_camera_transform().affine_inverse())
		var eye := camera.global_position
		var distance := _sun.directional_shadow_max_distance
		crest_preview.shadow_view = PackedVector4Array([vp.x, vp.y, vp.z, vp.w,
				Vector4(eye.x, eye.y, eye.z, distance), Vector4(_sun.directional_shadow_fade_start, 0, 0, 0)])
		crest_preview.visibility.follow(crest_preview.view_center)
	_camera.update_view(camera, controls)
	current = Vector2(crest_preview.tuning.fields.flow_x, crest_preview.tuning.fields.flow_z)
	if is_instance_valid(contacts.target):
		contacts.radius = pow(3.0 * contacts.target.volume() / (4.0 * PI), 1.0 / 3.0)
	crest_preview.step(delta, contacts)


func sample(body: Node3D, at: Vector2, radius: float, include_clipped := false) -> Dictionary:
	var result := crest_preview.sample_fields(body, at, radius)
	if result.is_empty() or (not include_clipped and result.ClipLod.x >= 0.5):
		return {"valid": false, "height": 0.0, "slope": Vector2.ZERO, "normal": Vector3.UP,
				"velocity": current, "depth": 0.0, "tick": -1}
	var wave: Vector4 = result.AnimatedWavesLod
	var slope: Vector2 = result.slope
	if body == contacts.target:
		contacts.lift = wave.y
	return {"valid": true, "surface_velocity": result.surface_velocity, "height": wave.y, "slope": slope,
			"normal": result.normal,
			"velocity": Vector2(result.FlowLod.x, result.FlowLod.y),
			"depth": result.DepthLod.x + result.LevelLod.x, "tick": result.tick}


func _exit_tree() -> void:
	crest_preview.close()
