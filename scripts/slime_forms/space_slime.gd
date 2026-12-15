extends Node3D

const ACCELERATION_RATE := 10.0
const BRAKE_RATE := 17.0
const APPROACH_GAIN := 4.0
const MAX_SPEED := 7.0
const RECOVERY_DISTANCE := 8.0
const QUAD_MARGIN := 1.4

var velocity := Vector3.ZERO
var _player: Node3D
var _idle := 0.0
var _turn := 1.0
var _roll := 0.0
var _lens: MeshInstance3D
var _ocean: ShaderMaterial
var _material := ShaderMaterial.new()
var _clock := 0.0
var _glance := 0.0
var _arc := -0.85
var _pulse := 0.0
var _stretch := 0.0
var _axis := Vector3.RIGHT
var _rng := RandomNumberGenerator.new()


func setup(player: Node3D, water_level: float, ocean: ShaderMaterial = null) -> void:
	_ocean = ocean
	_player = player
	var quad := QuadMesh.new()
	var diameter := float(player.profiles.water.body.radius_m) * 2.0 * 0.35
	quad.size = Vector2.ONE * diameter * QUAD_MARGIN
	_lens = MeshInstance3D.new()
	_lens.mesh = quad
	_lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material.shader = preload("res://assets/shaders/space_slime.gdshader")
	_material.render_priority = 1
	_material.set_shader_parameter("water_level", water_level)
	_material.set_shader_parameter("radius", diameter * 0.5)
	_material.set_shader_parameter("margin", QUAD_MARGIN)
	_lens.material_override = _material
	add_child(_lens)
	player.spawned.connect(_recover)
	_recover(player.checkpoint)
	_pulse = 0.0


func _process(_delta: float) -> void:
	if not _ocean:
		return
	var waves: TextureLayered = _ocean.get_shader_parameter("crest_displacement")
	_material.set_shader_parameter("has_surface", waves != null)
	if waves:
		_material.set_shader_parameter("crest_displacement", waves)
		for key in ["crest_center", "crest_base_scale", "crest_mesh_alpha", "crest_last_pair"]:
			_material.set_shader_parameter(key, _ocean.get_shader_parameter(key))


func _anchor(center: Vector3) -> Vector3:
	var profile: Dictionary = _player.profiles[_player.form_id]
	var radius := float(profile.body.radius_m) * pow(_player.volume_ratio, 1.0 / 3.0)
	# Keep the current side. Inside this band only the height needs correcting.
	var side := global_position - center
	side.y = 0.0
	var distance := side.length()
	if distance < 0.001 or global_position.distance_to(center) > RECOVERY_DISTANCE:
		side = Vector3(0.78, 0.0, 0.42)
	else:
		side *= clampf(distance, radius + 0.22, radius + 0.58) / distance
	return center + Vector3.UP * (radius + 0.26) + side


func _recover(center: Vector3) -> void:
	_idle = 0.0
	_roll = 0.0
	global_position = _anchor(center)
	velocity = Vector3.ZERO
	_stretch = 0.0
	_pulse = 1.0
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	var center: Vector3 = _player.body.body_center()
	if global_position.distance_to(center) > RECOVERY_DISTANCE:
		_recover(center)
	else:
		_approach(_anchor(center) - global_position, delta)
	_animate(center, delta)


func _approach(offset: Vector3, delta: float) -> void:
	var desired := (offset * APPROACH_GAIN).limit_length(MAX_SPEED)
	var braking := velocity.dot(desired - velocity) < 0.0
	var rate := BRAKE_RATE if braking else ACCELERATION_RATE
	var previous_speed := velocity.length()
	velocity = velocity.lerp(desired, 1.0 - exp(-rate * delta))
	global_position += velocity * delta
	var speed := velocity.length()
	if speed > 0.1:
		_axis = velocity / speed
	var acceleration := (speed - previous_speed) / delta
	var deformation := clampf(0.019 * speed + 0.012 * acceleration, -0.14, 0.20)
	_stretch = lerpf(_stretch, deformation, 1.0 - exp(-14.0 * delta))


func _animate(center: Vector3, delta: float) -> void:
	_clock += delta
	_glance += delta
	_arc += delta
	_pulse = maxf(0.0, _pulse - 3.0 * delta)
	if _glance > 2.6:
		_glance = -_rng.randf_range(1.6, 4.0)
		_turn = -signf(_turn) * _rng.randf_range(0.75, 1.1)
	if _arc > 1.0:
		_arc = -_rng.randf_range(3.0, 6.0)
	_lens.position.y = 0.045 * sin(_clock * 2.4)
	var gaze := smoothstep(0.0, 0.32, _glance) * (1.0 - smoothstep(2.15, 2.6, _glance))
	var blink := smoothstep(0.0, 0.095, absf(_glance - 1.38))
	_material.set_shader_parameter("eyes", Vector2(gaze, blink))
	var travel: Vector3 = _player.body.body_velocity()
	var still := velocity.length() < 0.22 and Vector2(travel.x, travel.z).length() < 0.25
	_idle = move_toward(_idle, 1.0 if still else 0.0, delta * 2.5)
	var scan := smoothstep(0.52, 1.25, _glance) * (1.0 - smoothstep(1.92, 2.6, _glance))
	var turn := _turn * scan * _idle
	var look := (center - _lens.global_position).normalized()
	look = look.rotated(Vector3.UP, turn * 1.95)
	look.y = lerpf(look.y, 0.20, minf(absf(turn), 1.0))
	_roll = lerpf(_roll, 0.40 * turn, 1.0 - exp(-6.0 * delta))
	_material.set_shader_parameter("look", look.normalized())
	_material.set_shader_parameter("roll", _roll)
	_material.set_shader_parameter("motion", Vector4(_axis.x, _axis.y, _axis.z, _stretch))
	_material.set_shader_parameter("breath", 1.0 + 0.05 * sin(_clock * TAU / 4.0))
	_material.set_shader_parameter("arc", sin(PI * maxf(_arc, 0.0)))
	_material.set_shader_parameter("pulse", _pulse)
