extends GPUParticles3D
## A passive listener on the mainland Beach field. World cells rearm on retreat.
signal struck(point: Vector3, normal: Vector3, speed: float)

const Sounds := preload("res://data/GameAudio.tres")
const Budget := preload("res://scripts/activity/particles.gd")
const FLAGS := EMIT_FLAG_POSITION | EMIT_FLAG_VELOCITY | EMIT_FLAG_CUSTOM | EMIT_FLAG_COLOR
const STRIKE := 0.55
const RELEASE := 0.24

var _voice: AudioStreamPlayer3D
var _budget: Budget
var _ticket: Budget.Claim
var _tail: Timer
var _held := {}
var _rng := RandomNumberGenerator.new()
var _motion := ShaderMaterial.new()
var _origin := Vector2.ZERO


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	emitting = false
	local_coords = false
	amount = 1536
	lifetime = 1.2
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_motion.shader = preload("res://assets/shaders/environment/rock_spray.gdshader")
	process_material = _motion
	var surface := ShaderMaterial.new()
	surface.shader = preload("res://assets/shaders/environment/rock_droplet.gdshader")
	surface.set_shader_parameter("airborne_quad", true)
	var quad := QuadMesh.new()
	quad.material = surface
	draw_pass_1 = quad
	_voice = Sounds.voice(self, "RockImpact", "pile_slap")
	var activity := preload("res://scripts/activity/runtime.gd").find(self)
	if activity:
		_budget = activity.particles
		_ticket = _budget.register(self, Budget.Tier.CONTACT, 0)
		_tail = Timer.new()
		_tail.one_shot = true
		_tail.timeout.connect(_budget.resize.bind(_ticket, 0))
		add_child(_tail)
	_voice.max_distance = 16.0


func follow(center: Vector2, patch: Vector2, tuning: Dictionary) -> void:
	if patch != _origin:
		_held.clear()
		if _voice.playing and center.distance_to(Vector2(_voice.global_position.x, _voice.global_position.z)) > _voice.max_distance:
			_voice.stop()
		_origin = patch
	visibility_aabb = AABB(Vector3(center.x - 22, -6, center.y - 22), Vector3(44, 14, 44))
	var wind := Vector2.from_angle(deg_to_rad(tuning.heading)) * float(tuning.speed) / 3.6
	_motion.set_shader_parameter("wind", Vector3(wind.x, 0, wind.y))


func receive(bytes: PackedByteArray, patch: Vector2) -> void:
	if patch != _origin or not is_inside_tree():
		return
	var samples := bytes.to_float32_array()
	var held := {}
	var peaks: Array[int] = []
	for i in range(0, samples.size(), 8):
		var speed := samples[i + 3]
		if speed < RELEASE:
			continue
		var cell := Vector2i(floori(samples[i]), floori(samples[i + 2]))
		if _held.has(cell):
			held[cell] = true
		elif speed >= STRIKE:
			held[cell] = true
			peaks.append(i)
	_held = held
	peaks.sort_custom(func(a, b): return samples[a + 3] > samples[b + 3])
	var emitted: Array[Vector3] = []
	for i in peaks:
		var point := Vector3(samples[i], samples[i + 1], samples[i + 2])
		if emitted.any(func(other): return point.distance_squared_to(other) < 2.25):
			continue
		var normal := Vector3(samples[i + 4], 0, samples[i + 5])
		var along := Vector3(samples[i + 6], 0, samples[i + 7])
		_burst(point, normal, along, samples[i + 3])
		emitted.append(point)
		if emitted.size() >= 4:
			break


func _burst(point: Vector3, normal: Vector3, along: Vector3, speed: float) -> void:
	struck.emit(point, normal, speed)
	var power := smoothstep(0.4, 1.8, speed)
	var tangent := normal.cross(Vector3.UP)
	var lift := minf(4.7, speed * 2.6)
	# Keep the physical strike and independent sound when the pool is full.
	if _ticket:
		_budget.resize(_ticket, amount)
		_tail.start(lifetime)
	for i in int(24 + 60 * power):
		var fine := i % 3 == 0
		var size := _rng.randf_range(0.006, 0.014) if fine else 0.012 + 0.026 * pow(_rng.randf(), 2)
		var custom := Color(size, point.y, 1.7 if fine else 0.46, 0.86 if fine else 1.0)
		var start := point + tangent * _rng.randfn(0, 0.15)
		var velocity := Vector3.UP * lift * _rng.randf_range(0.48, 1.0)
		velocity += along * 0.45 + tangent * _rng.randfn(0, 0.65)
		velocity -= normal * lift * _rng.randf_range(0.12, 0.46)
		if not _ticket or _ticket.granted:
			emit_particle(Transform3D(Basis.IDENTITY, start), velocity, Color.WHITE, custom, FLAGS)
	var camera := get_viewport().get_camera_3d()
	if camera and not _voice.playing and power > 0.45 \
			and point.distance_to(camera.global_position) < _voice.max_distance:
		_voice.global_position = point
		_voice.volume_linear = db_to_linear(_voice.get_meta(&"mix_db")) * power
		_voice.play()
