extends Node3D

## Shared tileable density field. Every body owns its materials and clock.
static var _noise: NoiseTexture3D
static var _bake: ImageTexture3D
var intensity := 0.4
var _heat := 0.4
var _radius: float
var _gel: ShaderMaterial
var _plume := ShaderMaterial.new()
var _volume := MeshInstance3D.new()
var _light := OmniLight3D.new()
var ground: GeometryInstance3D
var _sparks := GPUParticles3D.new()
var _time := 0.0
var _lean := Vector2.ZERO


static func _load_bake() -> ImageTexture3D:
	var atlas := Image.new()
	var bytes := FileAccess.get_file_as_bytes("res://assets/textures/slime_fire.png")
	if atlas.load_png_from_buffer(bytes) != OK or atlas.get_size() != Vector2i(3072, 2816):
		push_error("Expected 48 frames of 32 fire slices at 64 x 88.")
		return null
	atlas.convert(Image.FORMAT_R8)
	var slices: Array[Image] = []
	for frame in 48:
		for z in 32:
			slices.append(atlas.get_region(Rect2i(frame * 64, z * 88, 64, 88)))
	var texture := ImageTexture3D.new()
	if texture.create(Image.FORMAT_R8, 64, 88, slices.size(), false, slices) != OK:
		push_error("Could not create fire volume")
		return null
	return texture


func setup(gel: ShaderMaterial, radius: float) -> void:
	_radius = radius
	_gel = gel
	if _bake == null:
		_bake = _load_bake()
	if _noise == null:
		var field := FastNoiseLite.new()
		field.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		field.frequency = 0.075
		field.fractal_octaves = 3
		_noise = NoiseTexture3D.new()
		_noise.width = 64
		_noise.height = 64
		_noise.depth = 64
		_noise.seamless = true
		_noise.noise = field
	_plume.shader = preload("res://assets/shaders/fire_plume.gdshader")
	for material in [_gel, _plume]:
		material.set_shader_parameter("fire_noise", _noise)
		material.set_shader_parameter("fire_bake", _bake)
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 3.06
	_volume.mesh = box
	_volume.material_override = _plume
	_volume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_volume.visible = false
	add_child(_volume)
	_light.light_color = Color("ff8036")
	_light.shadow_enabled = false
	_light.light_specular = 0.0
	add_child(_light)
	_setup_sparks()


func _setup_sparks() -> void:
	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	motion.emission_sphere_radius = _radius * 0.34
	motion.direction = Vector3.UP
	motion.spread = 24.0
	motion.initial_velocity_min = _radius * 1.4
	motion.initial_velocity_max = _radius * 3.2
	motion.gravity = Vector3.UP * _radius
	var fade := GradientTexture1D.new()
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color(1, 0.88, 0.32), Color(1, 0.14, 0.02, 0)])
	motion.color_ramp = fade
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.014, 0.036) * _radius
	var ember := StandardMaterial3D.new()
	ember.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	ember.vertex_color_use_as_albedo = true
	ember.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ember.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ember.albedo_color = Color(3.0, 1.9, 1.0)
	mesh.material = ember
	_sparks.draw_pass_1 = mesh
	_sparks.process_material = motion
	_sparks.amount = 12
	_sparks.lifetime = 0.95
	_sparks.local_coords = false
	_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sparks)


func _process(delta: float) -> void:
	var body := get_parent()
	var points: PackedVector3Array = body.body_surface_points()
	if points.is_empty():
		return
	var bounds := AABB(points[0], Vector3.ZERO)
	for point in points:
		bounds = bounds.expand(point)
	var extent := (bounds.size * 0.5).max(Vector3.ONE * _radius * 0.2)
	global_position = bounds.get_center()
	var velocity: Vector3 = body.body_velocity()
	_lean = _lean.lerp(Vector2(velocity.x, velocity.z).limit_length(3.0) * -0.15, 1.0 - exp(-8.0 * delta))
	_heat = move_toward(_heat, intensity, delta * 2.0)
	_time += delta * (0.75 + _heat * 0.45)
	_volume.scale = extent
	_volume.visible = _heat > 0.001
	_sparks.position.y = extent.y * 0.78
	_sparks.amount_ratio = _heat * _heat
	var pulse := 1.0 + 0.07 * sin(_time * 16.0) + 0.05 * sin(_time * 23.0)
	for material in [_gel, _plume]:
		material.set_shader_parameter("fire_origin", global_position)
		material.set_shader_parameter("fire_extent", extent)
		material.set_shader_parameter("burn", _heat)
		material.set_shader_parameter("fire_time", _time)
		material.set_shader_parameter("flicker", pulse)
	_plume.set_shader_parameter("lean", _lean)
	_light.position.y = -extent.y * 0.18
	_light.omni_range = _radius * (2.8 + 3.0 * _heat)
	_light.light_energy = _heat * (1.8 + 2.6 * _heat) * pulse
	# Nearby props receive the point light. The island terrain has a separate contact tint.
	if is_instance_valid(ground):
		var pos := global_position
		ground.set_instance_shader_parameter("fire_light", Vector4(pos.x, pos.y, pos.z, _heat * pulse))


func _exit_tree() -> void:
	if is_instance_valid(ground):
		ground.set_instance_shader_parameter("fire_light", Vector4.ZERO)
