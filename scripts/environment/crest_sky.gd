extends SubViewport
## Sun-centred HDR sky. The centre is perspective so the real solar meshes
## project unchanged. The annulus holds all remaining sky directions.
const Ember := preload("res://scripts/pcg/ember/ember_effects.gd")
const LIGHT_PARAMS := [&"daylight", &"eclipse_gain", &"dawn", &"sun_transmission", &"night", &"cloud_coverage"]
var _camera := Camera3D.new()
var _light := DirectionalLight3D.new()
var _material := ShaderMaterial.new()
var _orb: MeshInstance3D
var _halo: MeshInstance3D
var _source_id := 0
var _last_frame := -1
var _last_update := 0.0
var _last_sky: ShaderMaterial
var _last_phase := Vector2.ZERO
var _last_cloud := 0.0
var _last_flash := false
var _last_sun := Vector3.ZERO


func suspend() -> void:
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	_last_frame = -1


func _init() -> void:
	size = Vector2i(512, 512)
	use_hdr_2d = true
	own_world_3d = true
	canvas_cull_mask = 0
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.radiance_size = Sky.RADIANCE_SIZE_32
	_material.shader = Shader.new()
	_material.shader.code = "#define WATER_SKY\n" + preload("res://assets/shaders/render/islet_sky.gdshader").code
	env.sky.sky_material = _material
	_camera.environment = env
	# Keep the entire 15 x 7 corona quad inside the perspective region.
	_camera.fov = 120.0
	add_child(_camera)
	add_child(_light)


func _lighting_matches(source: Environment, sky: ShaderMaterial, sun: DirectionalLight3D) -> bool:
	# Compare against the rendered snapshot so small changes accumulate.
	var env := _camera.environment
	if source.fog_enabled != env.fog_enabled or source.fog_mode != env.fog_mode:
		return false
	if source.fog_enabled and (absf(source.fog_density - env.fog_density) > 0.0001 \
			or source.fog_sky_affect != env.fog_sky_affect or source.fog_sun_scatter != env.fog_sun_scatter \
			or absf(source.fog_light_energy - env.fog_light_energy) > 0.001 \
			or not _close_color(source.fog_light_color, env.fog_light_color)):
		return false
	if absf(sun.light_energy - _light.light_energy) > 0.001 or not _close_color(sun.light_color, _light.light_color):
		return false
	for key in LIGHT_PARAMS:
		var value = sky.get_shader_parameter(key)
		var cached = _material.get_shader_parameter(key)
		if value is Vector3:
			if value.distance_squared_to(cached) > 0.000001:
				return false
		elif absf(value - cached) > 0.001:
			return false
	return true


func _close_color(a: Color, b: Color) -> bool:
	return maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))) <= 0.001


func follow(view: Camera3D, source: Environment, ember: Ember, sun: DirectionalLight3D, surface: ShaderMaterial) -> void:
	# This texture and outer_axes form one world-space snapshot. Turning
	# the view alone never changes it. Invalidate on cuts and weather jumps.
	var frame := Engine.get_frames_drawn()
	var sky := source.sky.sky_material as ShaderMaterial
	var phase: Vector2 = sky.get_shader_parameter("cloud_phase")
	var cloud: float = sky.get_shader_parameter("overcast")
	var lightning: float = sky.get_shader_parameter("pulse")
	# Ember only sets the shared shell pulse after its first activation.
	var pulse = ember.shell.get_shader_parameter("pulse")
	var flash: bool = lightning > 0.0 or (pulse != null and pulse > 0.0)
	var axis := sun.global_basis.z
	if _last_frame >= 0 and frame - _last_frame < 4 and ember.elapsed - _last_update < 1.0 / 15.0 \
			and _source_id == ember.get_instance_id() and sky == _last_sky and _orb.visible == ember.orb.visible \
			and _halo.visible == ember.halo.visible and not flash and not _last_flash and absf(cloud - _last_cloud) < 0.01 \
			and phase.distance_squared_to(_last_phase) < 0.000004 and axis.distance_squared_to(_last_sun) < 0.000004 \
			and view.global_position.distance_squared_to(_camera.position) < 0.36 * 0.36 and view.far == _camera.far \
			and _lighting_matches(source, sky, sun):
		return
	_last_frame = frame
	_last_update = ember.elapsed
	_last_sky = sky
	_last_phase = phase
	_last_cloud = cloud
	_last_flash = flash
	_last_sun = axis
	if _source_id != ember.get_instance_id():
		if _orb:
			_orb.free()
			_halo.free()
		_source_id = ember.get_instance_id()
		_orb = ember.orb.duplicate(0)
		_halo = ember.halo.duplicate(0)
		add_child(_orb)
		add_child(_halo)
	_orb.visible = ember.orb.visible
	_halo.visible = ember.halo.visible
	_orb.transform = ember.orb.global_transform
	_halo.transform = ember.halo.global_transform
	_light.transform = sun.global_transform
	_light.light_color = sun.light_color
	_light.light_energy = sun.light_energy
	var axes := ember.halo.global_basis.orthonormalized() if _orb.visible else Basis.IDENTITY
	_camera.transform = Transform3D(axes, view.global_position)
	_camera.far = view.far
	var env := _camera.environment
	env.fog_enabled = source.fog_enabled
	env.fog_mode = source.fog_mode
	env.fog_sky_affect = source.fog_sky_affect
	env.fog_density = source.fog_density
	env.fog_light_color = source.fog_light_color
	env.fog_light_energy = source.fog_light_energy
	env.fog_sun_scatter = source.fog_sun_scatter
	for key in LIGHT_PARAMS:
		_material.set_shader_parameter(key, sky.get_shader_parameter(key))
	_material.set_shader_parameter("cloud_phase", phase)
	_material.set_shader_parameter("overcast", cloud)
	_material.set_shader_parameter("pulse", lightning)
	_material.set_shader_parameter("strike_direction", sky.get_shader_parameter("strike_direction"))
	_material.set_shader_parameter("sky_axes", axes)
	surface.set_shader_parameter("outer_axes", axes.transposed())
	render_target_update_mode = SubViewport.UPDATE_ONCE
