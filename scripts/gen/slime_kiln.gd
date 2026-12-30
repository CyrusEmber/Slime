extends Node3D

const Overhead := preload("res://scripts/ui/overhead_text.gd")

const Sounds := preload("res://data/GameAudio.tres")

var _settings: Dictionary
var _resources: Node3D
var _flames: Array[MeshInstance3D] = []
var _light: OmniLight3D
var _prompt: Overhead
var _finished: RigidBody3D
var _remaining := 0.0
var _fire_time := 0.0
var _wind := Vector3.ZERO
var _missing_clay := false
var _built_in := false


func setup(settings: Dictionary, resources: Node3D, built_in := false) -> void:
	_built_in = built_in
	add_to_group(&"weather_flames")
	_settings = settings
	_resources = resources
	resources.kilns.append(self)


func _exit_tree() -> void:
	if is_instance_valid(_resources):
		_resources.kilns.erase(self)


func emit_heat(field: RefCounted) -> void:
	field.add_flame(to_global(Vector3(-0.15, 0.26, 0.54)), to_global(Vector3(0.15, 0.26, 0.54)),
			0.14, field.settings.kiln_heat)


func _ready() -> void:
	add_to_group(preload("res://scripts/slime_forms/heat_field.gd").GROUP)
	if not _built_in:
		_build_chamber()
		_build_hearth()
	Sounds.hearth(self, Vector3(0.0, 0.26, 0.54))
	preload("res://scripts/environment/weather_wind.gd").add_smoke(self, Vector3(0.14, 1.44, -0.06))
	_prompt = Overhead.new()
	_prompt.position.y = 1.83
	_prompt.pixel_size = 0.003
	_prompt.font_size = 40
	_prompt.outline_size = 10
	add_child(_prompt)


func firing_state() -> float:
	if is_instance_valid(_finished) and _finished in _resources.loose:
		return -1.0
	return _remaining


func restore_firing(seconds: float) -> void:
	_remaining = maxf(0.0, seconds)
	if seconds < 0.0:
		_make_shell()


func _make_shell() -> void:
	var offset: Array = _settings.output_offset
	_finished = _resources.add_item(
			_settings.output, to_global(Vector3(offset[0], offset[1], offset[2])))


func reach_distance(center: Vector3) -> float:
	var distance := center.distance_to(to_global(Vector3(0.0, 0.5, 0.35)))
	return distance if distance <= float(_settings.reach_m) else INF


func _physics_process(delta: float) -> void:
	if not _built_in:
		_update_fire(delta)
	if _remaining > 0.0:
		_remaining = maxf(0.0, _remaining - delta)
		if _remaining <= 0.0:
			_make_shell()
			Sounds.play_at(self, "ceramic", global_position)
	if is_instance_valid(_finished) and _finished not in _resources.loose:
		_finished = null
	var center: Vector3 = _resources.player.body.body_center()
	var nearby := is_finite(reach_distance(center))
	if nearby and _resources.player.accepts_actions() and Input.is_action_just_pressed("den_interact"):
		_try_fire()
	if not nearby:
		_missing_clay = false
	_prompt.visible = nearby and (_remaining > 0.0 or _missing_clay)
	if _prompt.visible:
		_prompt.text = tr("Kiln  ·  Firing %.1fs") % _remaining if _remaining > 0.0 else "Lake clay needed"


func _try_fire() -> void:
	if _remaining > 0.0 or is_instance_valid(_finished):
		return
	_missing_clay = not _resources.consume_carried(_settings.ingredient, 1)
	if not _missing_clay:
		_remaining = float(_settings.firing_seconds)
		Sounds.play_at(self, "kiln", global_position)


func _build_chamber() -> void:
	var clay := _material(Color(_settings.clay_tint))
	var lip := _material(Color(_settings.lip_tint))
	var dark := _material(Color("372923"))
	_cylinder(Vector3(0, 0.49, 0), 0.52, 0.59, 0.14, lip)
	_cylinder(Vector3(0, 0.81, 0), 0.55, 0.53, 0.53, clay)
	_cylinder(Vector3(0, 1.16, 0), 0.32, 0.56, 0.19, clay)
	_cylinder(Vector3(0.14, 1.31, -0.06), 0.15, 0.17, 0.22, clay)
	_cylinder(Vector3(0.14, 1.42, -0.06), 0.14, 0.14, 0.045, dark)
	var door := _cylinder(Vector3(0, 0.84, 0.54), 0.29, 0.29, 0.045, dark)
	door.rotation.x = PI * 0.5
	var rim := TorusMesh.new()
	rim.outer_radius = 0.34
	rim.inner_radius = 0.255
	rim.rings = 24
	rim.ring_segments = 8
	var ring := _mesh(rim, Vector3(0, 0.84, 0.563), lip)
	ring.rotation.x = PI * 0.5
	var base := StaticBody3D.new()
	base.collision_layer = PhysicsLayers.SOLID_WORLD
	base.position.y = 0.56
	var collider := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.height = 1.08
	shape.radius = 0.54
	collider.shape = shape
	base.add_child(collider)
	add_child(base)


func _build_hearth() -> void:
	var stone := _material(Color(_settings.stone_tint))
	var charcoal := _material(Color("392a25"))
	_cylinder(Vector3(0, 0.04, 0), 0.61, 0.63, 0.08, stone)
	_cylinder(Vector3(0, 0.086, 0.16), 0.33, 0.38, 0.055, charcoal)
	for point in [Vector3(-0.43, 0.26, 0.19), Vector3(0.43, 0.26, 0.19), Vector3(0, 0.26, -0.38)]:
		_cylinder(point, 0.15, 0.18, 0.42, stone)
	var outer := _material(Color(_settings.fire_outer), true)
	var inner := _material(Color(_settings.fire_inner), true)
	for index in 5:
		var tongue := SphereMesh.new()
		tongue.radius = 0.105 if index < 3 else 0.068
		tongue.height = 0.33 if index < 3 else 0.21
		tongue.radial_segments = 12
		tongue.rings = 8
		var x := (index - 1) * 0.15 if index < 3 else (index - 3.5) * 0.17
		var z := 0.24 if index < 3 else 0.35
		_flames.append(_mesh(tongue, Vector3(x, 0.21, z), outer if index < 3 else inner))
	_light = OmniLight3D.new()
	_light.position = Vector3(0, 0.22, 0.38)
	_light.light_color = Color(_settings.fire_inner)
	_light.omni_range = 2.6
	add_child(_light)
	var offset: Array = _settings.output_offset
	_cylinder(Vector3(offset[0], 0.04, offset[2]), 0.22, 0.24, 0.08, stone)


func set_weather_wind(velocity: Vector3) -> void:
	_wind = global_basis.inverse() * velocity.limit_length(12.0)


func _update_fire(delta: float) -> void:
	_fire_time += delta
	for index in _flames.size():
		var flame := _flames[index]
		var sway := sin(_fire_time * (8.0 + index * 1.3) + index * 2.1)
		flame.rotation.z = sway * 0.26 - _wind.x * 0.046
		flame.rotation.x = _wind.z * 0.046
		flame.scale.y = 0.91 + 0.19 * sway
	_light.light_energy = 1.3 + 0.18 * sin(_fire_time * 11.0)


func _cylinder(at: Vector3, top: float, bottom: float, height: float,
		material: StandardMaterial3D) -> MeshInstance3D:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = top
	cylinder.bottom_radius = bottom
	cylinder.height = height
	cylinder.radial_segments = 16
	return _mesh(cylinder, at, material)


func _mesh(primitive: PrimitiveMesh, at: Vector3,
		material: StandardMaterial3D) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	primitive.material = material
	model.mesh = primitive
	model.position = at
	add_child(model)
	return model


func _material(tint: Color, glowing := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.92
	if glowing:
		material.emission_enabled = true
		material.emission = tint
		material.emission_energy_multiplier = 1.4
	return material
