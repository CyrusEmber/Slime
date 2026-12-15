extends Node
## Dedicated island host. No comparison renderer or legacy wave queries.
const Preview := preload("res://scripts/environment/crest_preview.gd")
const AFTER_ANIMATED_WAVES := 1
var crest_preview := Preview.new()
var contacts: Node
var regions: Array = []
const Stream := preload("res://scripts/environment/island_stream.gd")
var stream: Stream
var river_levels := PackedFloat32Array()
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
	crest_preview.set_river_levels(river_levels, stream)
	crest_preview.start(_surface, self, regions)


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
		for key in ["displacement", "absorption", "scattering", "albedo", "flow", "foam_map"]:
			_surface.set_shader_parameter("crest_" + key, crest_preview.get(key))
		_surface.set_shader_parameter("crest_shore", crest_preview.shore_history)
		var sand := get_node_or_null("../../SandPoint") as MeshInstance3D
		if sand and sand.material_override:
			var width: float = _surface.get_shader_parameter("water_extent")
			sand.material_override.set_shader_parameter("shore_history", crest_preview.shore_history)
			sand.material_override.set_shader_parameter("shore_rect", Vector4(-width * 0.5, -width * 0.5, width, width))
		var water := get_parent() as MeshInstance3D
		water.mesh = preload("res://scripts/environment/crest_mesh.gd").new().build(crest_preview.renderer)
		water.ignore_occlusion_culling = true
		water.show()
		add_child(_camera)
		_camera.setup(_surface, crest_preview)
		if crest_preview.sample_name == "Island":
			contacts.bind_surface(_surface)
	var controls: Dictionary = crest_preview.tuning.camera.duplicate()
	controls.level = crest_preview.tuning.fields.level
	_surface.set_shader_parameter("_Crest_FoamBioluminescenceEnabled", bool(controls.glow))
	_elapsed += minf(delta, 0.1)
	_surface.set_shader_parameter("crest_time", _elapsed)
	var camera := get_viewport().get_camera_3d()
	if camera:
		controls.surface_y = crest_preview.follow_view(camera, delta, contacts.level)
		var center := crest_preview.view_center
		get_parent().global_position = Vector3(center.x, 0, center.y)
		var far := camera.far
		get_parent().custom_aabb = AABB(Vector3(-far, -far, -far), Vector3.ONE * (2.0 * far))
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
	if crest_preview.sample_name == "Island":
		contacts.advance(delta)
	crest_preview.step(delta, contacts)


func sample(body: Node3D, at: Vector2, radius: float, include_clipped := false) -> Dictionary:
	var point_y: float = body.body_center().y if body == contacts.target else body.global_position.y
	var result := crest_preview.sample_fields(body, at, radius, -1, point_y)
	if result.is_empty():
		return {"valid": false, "status": "unavailable", "height": 0.0, "slope": Vector2.ZERO,
				"normal": Vector3.UP, "velocity": Vector2.ZERO, "depth": 0.0, "tick": -1}
	var state: Dictionary = crest_preview._probes[body.get_instance_id()]
	var sample_data := describe(result, state, contacts.level, point_y, Engine.get_physics_frames(), include_clipped)
	if body == contacts.target:
		contacts.lift = sample_data.height
		if crest_preview.sample_name == "Island" and crest_preview.floating_box._Layer == AFTER_ANIMATED_WAVES:
			# FloatingObject defaults to AfterAnimatedWaves. Keep the full
			# displacement for crossings, optics and SphereWaterInteraction.
			sample_data.support_height = result.after_animated.y
			sample_data.support_velocity = support_velocity(result, state)
	return sample_data


static func support_velocity(result: Dictionary, state: Dictionary) -> Vector3:
	# FloatingObject.cs 252–267. Advance only once per accepted sample.
	if state.get("support_time", -1.0) != result.time:
		var wave: Vector3 = result.incident_velocity
		var selected := wave
		var history: PackedVector3Array = state.get("velocities", PackedVector3Array([Vector3.ZERO, Vector3.ZERO]))
		for previous in history:
			if previous.length_squared() < selected.length_squared():
				selected = previous
		state.velocities = PackedVector3Array([wave, history[0]])
		state.support_time = result.time
		state.support_velocity = selected + result.flow_velocity
	return state.support_velocity


static func describe(result: Dictionary, state: Dictionary, level: float, point_y: float,
		tick: int, include_clipped := false) -> Dictionary:
	var wave: Vector4 = result.AnimatedWavesLod
	var depth := maxf(0.0, result.DepthLod.x + wave.y)
	var wet: bool = depth > 0.0 and (include_clipped or result.ClipLod.x < 0.5)
	var sampled_y: float = result.get("point_y", NAN)
	if not is_finite(sampled_y):
		sampled_y = point_y
	var immersed: bool = wet and sampled_y < level + wave.y
	var fresh: bool = tick - result.tick <= Preview.FRESH_TICKS
	var crossing := ""
	if fresh and result.time > state.get("confirmed_time", -1.0):
		if state.get("immersed", immersed) != immersed:
			crossing = "entry" if immersed else "exit"
		state.immersed = immersed
		state.confirmed_time = result.time
	var status := "wet" if wet else "dry"
	return {"valid": wet and fresh, "estimate": wet and not fresh,
			"status": status if fresh else "unavailable", "crossing": crossing,
			"immersed": immersed and fresh, "bed_y": level - result.DepthLod.x, "shore_distance": result.DepthLod.y,
			"surface_y": level + wave.y if wet else NAN, "clearance": sampled_y - level - wave.y if wet else NAN,
			"height": wave.y if wet else 0.0, "depth": depth if wet else 0.0,
			"slope": result.slope if wet else Vector2.ZERO, "normal": result.normal if wet else Vector3.UP,
			"shallow_discharge": result.get("shallow_discharge", Vector2.ZERO) if wet else Vector2.ZERO,
			"shallow_depth": result.get("shallow_depth", 0.0) if wet else 0.0,
			"shallow_weight": result.get("shallow_weight", 0.0) if wet else 0.0,
			"wave_velocity": result.wave_velocity, "flow_velocity": result.flow_velocity,
			"surface_velocity": result.surface_velocity, "velocity": Vector2(result.FlowLod.x, result.FlowLod.y),
			"tick": result.tick, "time": result.time, "position": result.position, "point_y": sampled_y, "width": result.width,
			"body": result.body, "probe": result.probe, "generation": result.generation,
			"domain": result.domain, "revision": result.revision}


func _exit_tree() -> void:
	crest_preview.close()
