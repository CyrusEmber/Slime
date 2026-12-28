extends Node3D

const Optics := preload("res://scripts/environment/optical_layers.gd")
const Water := preload("res://scripts/environment/crest_contacts.gd")
const Budget := preload("res://scripts/activity/particles.gd")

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
var ocean: ShaderMaterial
var contacts: Node
var _boiling: GPUParticles3D
var _submerged := 0.0
var _steam: GPUParticles3D
var _mist: ShaderMaterial
var _bubbles: ShaderMaterial
var _sparks := GPUParticles3D.new()
var _budget: Budget
var _spark_ticket: Budget.Claim
var _bubble_ticket: Budget.Claim
var _steam_ticket: Budget.Claim
var _time := 0.0
var _lean := Vector2.ZERO
var _wind := Vector3.ZERO
var _rest := PackedVector3Array()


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


func _ready() -> void:
	var activity := preload("res://scripts/activity/runtime.gd").find(self)
	if activity:
		_budget = activity.particles
		_spark_ticket = _budget.register(_sparks, Budget.Tier.LOCAL, _sparks.amount)


static func _share(ticket: Budget.Claim) -> float:
	return ticket.granted / float(ticket.demand) if ticket else 1.0


func setup(gel: ShaderMaterial, radius: float) -> void:
	add_to_group(&"weather_flames")
	add_to_group(Optics.GROUP)
	_radius = radius
	_gel = gel
	setup_plume(_volume, _plume)
	_gel.set_shader_parameter("fire_noise", _noise)
	_gel.set_shader_parameter("fire_bake", _bake)
	add_child(_volume)
	_light.light_color = Color("ff8036")
	_light.shadow_enabled = false
	_light.light_specular = 0.0
	add_child(_light)
	_setup_sparks()


static func fire_bake() -> ImageTexture3D:
	if _bake == null:
		_bake = _load_bake()
	return _bake


static func fire_noise() -> NoiseTexture3D:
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
	return _noise


static func setup_plume(volume: MeshInstance3D, plume: ShaderMaterial) -> void:
	plume.shader = preload("res://assets/shaders/fire_plume.gdshader")
	plume.set_shader_parameter("fire_noise", fire_noise())
	plume.set_shader_parameter("fire_bake", fire_bake())
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 3.06
	volume.mesh = box
	volume.material_override = plume
	volume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	volume.visible = false
	Optics.register_air(volume, true)


func set_weather_wind(velocity: Vector3) -> void:
	_wind = velocity.limit_length(12.0)
	if _steam:
		_steam.process_material.gravity = Vector3.UP * _radius * 0.75 + _wind * 0.27
	if _sparks.process_material:
		_sparks.process_material.gravity = Vector3.UP * _radius + _wind * 0.17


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


func _setup_steam() -> void:
	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	motion.emission_ring_axis = Vector3.UP
	motion.emission_ring_height = 0.035 * _radius
	motion.emission_ring_inner_radius = 1.01 * _radius
	motion.emission_ring_radius = 1.52 * _radius
	motion.direction = Vector3.UP
	motion.spread = 20.0
	motion.initial_velocity_min = 1.1 * _radius
	motion.initial_velocity_max = 2.1 * _radius
	motion.gravity = Vector3.UP * _radius * 0.75
	_mist = ShaderMaterial.new()
	_mist.shader = preload("res://assets/shaders/fire_steam.gdshader")
	_mist.set_shader_parameter("mist_noise", _noise)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * _radius * 1.28
	quad.material = _mist
	_steam = GPUParticles3D.new()
	_steam.draw_pass_1 = quad
	_steam.process_material = motion
	_steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_steam.amount = 84
	_steam.lifetime = 1.06
	_steam.local_coords = false
	_steam.emitting = false
	Optics.register_air(_steam, true)
	add_child(_steam)

	# World-space particles keep rising after the body moves away.
	_bubbles = ShaderMaterial.new()
	_bubbles.shader = preload("res://assets/shaders/fire_bubbles.gdshader")
	var bubble := QuadMesh.new()
	bubble.size = Vector2.ONE * _radius * 0.15
	bubble.material = _bubbles
	var emission := ParticleProcessMaterial.new()
	emission.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	emission.emission_sphere_radius = _radius
	emission.gravity = Vector3.UP * _radius * 1.55
	emission.direction = Vector3.UP
	emission.spread = 12.0
	emission.initial_velocity_min = _radius * 0.7
	emission.initial_velocity_max = _radius * 1.7
	_boiling = GPUParticles3D.new()
	_boiling.process_material = emission
	_boiling.draw_pass_1 = bubble
	_boiling.amount = 160
	_boiling.lifetime = 2.3
	_boiling.local_coords = false
	_boiling.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_boiling.visibility_aabb = AABB(Vector3(-2,-2,-2), Vector3(4,9,4))
	# Keep released particles alive when the player changes form.
	_boiling.top_level = true
	get_parent().get_parent().add_child(_boiling)
	if _budget:
		# Bubble particles can outlive the fire body. Hold that reservation
		# through their tail. Resizing a live GPU pool would erase the effect.
		_bubble_ticket = _budget.register(_boiling, Budget.Tier.LOCAL, _boiling.amount)
		_steam_ticket = _budget.register(_steam, Budget.Tier.LOCAL, _steam.amount)


func optical_field(view: Transform3D) -> PackedVector4Array:
	if _submerged <= 0.0:
		return PackedVector4Array()
	var center := view * global_position
	var up := view.basis * Vector3.UP
	return PackedVector4Array([
		Vector4(center.x, center.y, center.z, _radius * 1.65),
		Vector4(up.x, up.y, up.z, _submerged),
		Vector4.ZERO,
		Vector4(_time, 0, 1, 0),
	])


func _boil(extent: Vector3) -> void:
	var level: float = contacts.level + contacts.lift
	var depth := (level - global_position.y) / extent.y
	_submerged = _heat * smoothstep(-1.0, -0.42, depth) if contacts.wet else 0.0
	var strength := _submerged * (1.0 - smoothstep(0.8, 1.0, depth))
	if _submerged > 0.01 and not _boiling:
		_setup_steam()
	if _boiling:
		_boiling.global_position = global_position
		_boiling.emitting = _submerged > 0.01
		_boiling.amount_ratio = _submerged * _share(_bubble_ticket)
		_bubbles.set_shader_parameter("emitter", Vector4(global_position.x, global_position.y, global_position.z, _radius))
		_bubbles.set_shader_parameter("extent", extent)
	contacts.boiling.clear()
	ocean.set_shader_parameter("fire_foam", Vector4(global_position.x, global_position.z, _radius, strength))
	if strength < 0.01:
		if _steam:
			_steam.emitting = false
		return
	_steam.position.y = level - global_position.y
	_steam.amount_ratio = strength * _share(_steam_ticket)
	_steam.emitting = true
	# Alternating vertical impulses let the wave solver propagate the disturbance.
	for i in 5:
		var phase := _time * (13.0 + i * 1.7) + i * 2.4
		var angle := TAU * i / 5.0 + 0.34 * sin(phase * 0.15)
		var point := _steam.global_position + Vector3(cos(angle), 0, sin(angle)) * _radius * 1.12
		contacts.boiling.append({"position": point, "radius": _radius * 0.26,
				"velocity": Vector3.UP * sin(phase) * 4.8 * strength, "water_height": level,
				"_Weight": 2.2, "_WeightVerticalMultiplier": 1.0})


func _process(delta: float) -> void:
	var body := get_parent()
	var points: PackedVector3Array = body.body_surface_points()
	if points.is_empty():
		return
	if _rest.is_empty():
		_rest = body.body_surface_mesh().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	# Jolt moves the vertices, not the node transform. Track the rolling material axes.
	var bounds := AABB(points[0], Vector3.ZERO)
	var center: Vector3 = body.body_center()
	var right := Vector3.ZERO
	var up := Vector3.ZERO
	for i in points.size():
		bounds = bounds.expand(points[i])
		var offset := points[i] - center
		right += offset * _rest[i].x
		up += offset * _rest[i].y
	var forward := right.cross(up)
	if not forward.is_zero_approx():
		var orientation := Basis(right, up, forward).orthonormalized()
		_gel.set_shader_parameter("fire_to_body", orientation.transposed())
	var extent := (bounds.size * 0.5).max(Vector3.ONE * _radius * 0.2)
	global_position = bounds.get_center()
	var velocity: Vector3 = body.body_velocity()
	_lean = _lean.lerp(Vector2(velocity.x, velocity.z).limit_length(3.0) * -0.15, 1.0 - exp(-8.0 * delta))
	_heat = move_toward(_heat, intensity, delta * 2.0)
	_time += delta * (0.75 + _heat * 0.45)
	if is_instance_valid(contacts):
		if is_instance_valid(contacts.sea):
			ocean = contacts.sea.get_parent().material_override
		_boil(extent)
	_volume.scale = extent
	var exposed: bool = not is_instance_valid(contacts) or not contacts.wet \
			or global_position.y + extent.y * 1.52 > contacts.level + contacts.lift
	_volume.visible = _heat > 0.001 and exposed
	if _steam:
		_steam.visible = exposed
	_sparks.position.y = extent.y * 0.78
	_sparks.visible = exposed
	_sparks.amount_ratio = _heat * _heat * (1.0 - _submerged / maxf(_heat, 0.001)) * _share(_spark_ticket)
	var pulse := 1.0 + 0.07 * sin(_time * 16.0) + 0.05 * sin(_time * 23.0)
	for material in [_gel, _plume]:
		material.set_shader_parameter("fire_origin", global_position)
		material.set_shader_parameter("fire_extent", extent)
		material.set_shader_parameter("burn", _heat)
		material.set_shader_parameter("fire_time", _time)
		material.set_shader_parameter("flicker", pulse)
	_plume.set_shader_parameter("lean", _lean + Vector2(_wind.x, _wind.z) * 0.055)
	if ocean:
		var materials := [_plume]
		if _bubbles:
			materials.append_array([_bubbles, _mist])
		var waves := Water.bind_view(ocean, materials)
		var wet: bool = waves and is_instance_valid(contacts) and contacts.wet
		_plume.set_shader_parameter("has_surface", wet)
	_light.position.y = -extent.y * 0.18
	_light.omni_range = _radius * (2.8 + 3.0 * _heat)
	_light.light_energy = _heat * (1.8 + 2.6 * _heat) * pulse
	# Nearby props receive the point light. The island terrain has a separate contact tint.
	if is_instance_valid(ground):
		var pos := global_position
		ground.set_instance_shader_parameter("fire_light", Vector4(pos.x, pos.y, pos.z, _heat * pulse))


func _exit_tree() -> void:
	if is_instance_valid(_boiling):
		_boiling.emitting = false
		_bubbles.set_shader_parameter("detached", true)
		get_tree().create_timer(_boiling.lifetime, false).timeout.connect(_boiling.queue_free)
	if ocean:
		ocean.set_shader_parameter("fire_foam", Vector4.ZERO)
	if is_instance_valid(contacts):
		contacts.boiling.clear()
	if is_instance_valid(ground):
		ground.set_instance_shader_parameter("fire_light", Vector4.ZERO)
