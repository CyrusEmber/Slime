extends Node

## Draws short-lived, world-space waves into a texture around the player.
const STEP := 1.0 / 60.0
const MAX_SOURCES := 64
const RAIN_LIFETIME := 0.75
const WAKE_LIFETIME := 1.65
# The ring profile starts at 60% of its source radius. Put the initial
# slime crest near the edge of the body, with room to expand past it.
const SLIME_CONTACT_RADIUS_SCALE := 1.0 / 0.6
const SLIME_CONTACT_STRENGTH := 2.0
const MIN_SPLASH_SPEED := 1.35
const MIN_WADE_SPRAY_SPEED := 1.50
const WADE_SPRAY_INTERVAL := 0.24

enum Kind { IMPACT, WAKE, RAIN, SLIME_SPLASH, SLIME_EXIT }

class Wave:
	var center: Vector2
	var age := 0.0
	var radius: float
	var amplitude: float
	var lifetime: float
	var velocity: Vector2
	var half_span := Vector2.ZERO
	var splash_bias := Vector2.ZERO
	var kind: Kind

	func _init(
			at: Vector2, width: float, height: float, seconds: float,
			motion: Vector2, type: Kind) -> void:
		center = at
		radius = width
		amplitude = height
		lifetime = seconds
		velocity = motion
		kind = type


var target: SoftBody3D
var follow_player := true
var _waves: Array[Wave] = []
var _rng := RandomNumberGenerator.new()
var _rain_rate := 0.0
var _rain_wait := INF
var _is_wet: Callable
var _depth_at: Callable
var _extent := 16.0
var _resolution := 256
var _capacity := MAX_SOURCES
var _wave_speed := 1.35
var _origin := Vector2.ZERO
var _accumulator := 0.0
var _dirty := false
var _view: SubViewport
var _surface: ShaderMaterial
var _field: ShaderMaterial
var _player_wake: RefCounted
var _spray := preload("res://scripts/environment/water_spray.gd").new()
var _spray_bound := false
var _last_motion := Vector2.ZERO
var _wade_cooldown := 0.0
var _player_radius := 0.0
var _previous_center: Vector2
var _has_previous_center := false
var _level: float
var _wake_config: Dictionary


func configure(
		ripple: Dictionary, is_wet: Callable = Callable(),
		depth_at: Callable = Callable()) -> void:
	_extent = float(ripple.get("extent_m", 16.0))
	_resolution = int(ripple.get("resolution", 256))
	_capacity = clampi(int(ripple.get("max_sources", MAX_SOURCES)), 1, MAX_SOURCES)
	_wave_speed = float(ripple.get("speed", 1.35))
	_is_wet = is_wet
	_depth_at = depth_at
	_wake_config = ripple.get("wake", {})
	_rng.seed = 4113
	follow(Vector2.ZERO)


func bind_surface(material: ShaderMaterial) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_surface = material
	_view = SubViewport.new()
	_view.size = Vector2i(_resolution, _resolution)
	_view.disable_3d = true
	_view.use_hdr_2d = true
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var quad := ColorRect.new()
	quad.size = Vector2(_view.size)
	_field = ShaderMaterial.new()
	_field.shader = preload("res://assets/shaders/environment/ripple_field.gdshader")
	quad.material = _field
	_view.add_child(quad)
	add_child(_view)
	_surface.set_shader_parameter("height_field", _view.get_texture())
	_surface.set_shader_parameter("ripple_enabled", false)


func track_player(slime: SoftBody3D, level: float) -> void:
	if is_instance_valid(target):
		target.water_surface_crossed.disconnect(_on_player_crossing)
	target = slime
	_has_previous_center = false
	_last_motion = Vector2.ZERO
	_wade_cooldown = 0.0
	_level = level
	if not _spray_bound and _surface != null:
		_spray.bind(self)
		_spray_bound = true
	_player_radius = pow(float(slime.volume()) * 3.0 / (4.0 * PI), 1.0 / 3.0)
	var wake := _wake_config.duplicate()
	wake["radius_m"] = _player_radius * 0.67
	wake["amplitude"] = 1.5 * float(wake.get("amplitude", 0.35))
	_player_wake = preload("res://scripts/environment/ripple_wake.gd").new(self, wake)
	slime.water_surface_crossed.connect(_on_player_crossing)


func set_rain(rate: float) -> void:
	_rain_rate = maxf(rate, 0.0)
	_rain_wait = _next_drop() if _rain_rate > 0.0 else INF


func follow(center: Vector2) -> void:
	var cell := _extent / float(_resolution)
	var corner := center - Vector2.ONE * (_extent * 0.5)
	var snapped := corner.snapped(Vector2.ONE * cell)
	if snapped != _origin:
		_origin = snapped
		_dirty = true


func rect() -> Vector4:
	return Vector4(_origin.x, _origin.y, _extent, _extent)


func add_impact(
		at: Vector2, radius: float, mass: float, speed: float,
		half_span: Vector2 = Vector2.ZERO, strength: float = 1.0,
		kind: Kind = Kind.IMPACT) -> Wave:
	if speed <= 0.8 or not _wet(at):
		return null
	var height := minf(0.009, 0.0018 * speed * pow(mass, 1.0 / 3.0) * strength)
	var expansion := clampf(speed * 0.5, 0.4, 3.0) * (_wave_speed / 1.35)
	var wave := Wave.new(
			at, radius, height, 0.95 + (radius + half_span.length()) * 0.65,
			Vector2(expansion, 0.0), kind)
	wave.half_span = half_span
	_add(wave)
	return wave


func add_wake(at: Vector2, motion: Vector2, radius: float, amplitude: float) -> void:
	if not _wet(at):
		return
	_add(Wave.new(at, radius, amplitude * 0.010, WAKE_LIFETIME, motion, Kind.WAKE))


func step(delta: float) -> void:
	_accumulator += delta
	while _accumulator + 1e-9 >= STEP:
		_accumulator = maxf(0.0, _accumulator - STEP)
		_dirty = _dirty or not _waves.is_empty()
		for i in range(_waves.size() - 1, -1, -1):
			var wave := _waves[i]
			wave.age += STEP
			if wave.age >= wave.lifetime:
				_waves.remove_at(i)
		_step_rain()
		_spray.advance(STEP)
	_spray.draw()
	_draw()


func _process(delta: float) -> void:
	if follow_player and is_instance_valid(target):
		var center: Vector3 = target.body_center()
		follow(Vector2(center.x, center.z))
	step(delta)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target):
		return
	var center: Vector3 = target.body_center()
	var at := Vector2(center.x, center.z)
	if _has_previous_center:
		# A wading slime can still push water while in contact with the bed.
		var wetted := absf(center.y - _level) < _player_radius * 0.8
		var motion := (at - _previous_center) / delta
		_player_wake.step(delta, at, motion, wetted)
		_step_wade_spray(delta, at, motion, wetted)
	_previous_center = at
	_has_previous_center = true


func _on_player_crossing(at: Vector2, velocity: Vector3) -> void:
	var speed := absf(velocity.y)
	var leaving := velocity.y > 0.0
	var kind := Kind.SLIME_EXIT if leaving else Kind.SLIME_SPLASH
	var wave := add_impact(
			at, _player_radius * SLIME_CONTACT_RADIUS_SCALE, target.total_mass, speed,
			Vector2.ZERO, SLIME_CONTACT_STRENGTH, kind)
	if wave == null:
		return
	var motion := Vector2(velocity.x, velocity.z)
	wave.splash_bias = (motion / speed).limit_length(0.75)
	if speed >= MIN_SPLASH_SPEED:
		_spray.crossing(at, _player_radius, speed, motion, _level, leaving)
		_wade_cooldown = WADE_SPRAY_INTERVAL


func _step_wade_spray(delta: float, at: Vector2, motion: Vector2, wetted: bool) -> void:
	_wade_cooldown = maxf(0.0, _wade_cooldown - delta)
	var speed := motion.length()
	var turning := (
			speed >= 0.9 and _last_motion.length() >= 0.9
			and motion.normalized().dot(_last_motion.normalized()) < 0.50)
	_last_motion = motion
	if not wetted or not _depth_at.is_valid() or _wade_cooldown > 0.0:
		return
	var depth: float = _depth_at.call(at)
	if depth >= 0.06 and depth <= 0.45 and (speed >= MIN_WADE_SPRAY_SPEED or turning):
		_spray.sides(at, _player_radius, motion, _level)
		_wade_cooldown = WADE_SPRAY_INTERVAL


func _next_drop() -> float:
	return -log(maxf(1e-6, 1.0 - _rng.randf())) / _rain_rate


func _wet(at: Vector2) -> bool:
	return not _is_wet.is_valid() or _is_wet.call(at)


func _step_rain() -> void:
	if _rain_rate <= 0.0:
		return
	_rain_wait -= STEP
	while _rain_wait <= 0.0:
		var at := _origin + Vector2(_rng.randf(), _rng.randf()) * _extent
		if _wet(at):
			var drop := Wave.new(
					at, 0.05, 0.0038, RAIN_LIFETIME, Vector2(0.60, 0.0), Kind.RAIN)
			drop.age = -_rain_wait
			if drop.age < drop.lifetime:
				_add(drop)
		_rain_wait += _next_drop()


func _add(wave: Wave) -> void:
	if _waves.size() >= _capacity:
		if wave.kind == Kind.RAIN:
			return
		# Keep space for impacts and wakes when rain saturates the field.
		var oldest := 0
		for i in _waves.size():
			if _waves[i].kind == Kind.RAIN:
				oldest = i
				break
		_waves.remove_at(oldest)
	_waves.append(wave)
	_dirty = true


func _draw() -> void:
	if _surface == null or not _dirty:
		return
	_dirty = false
	_surface.set_shader_parameter("ripple_enabled", not _waves.is_empty())
	if _waves.is_empty():
		return

	var positions := PackedVector4Array()
	var shapes := PackedVector4Array()
	positions.resize(MAX_SOURCES)
	shapes.resize(MAX_SOURCES)
	var footprints := PackedVector2Array()
	footprints.resize(MAX_SOURCES)
	for i in _waves.size():
		var w := _waves[i]
		var fade := 1.0 - smoothstep(0.12, w.lifetime, w.age)
		positions[i] = Vector4(w.center.x, w.center.y, w.age, w.amplitude * fade)
		shapes[i] = Vector4(w.radius, w.velocity.x, w.velocity.y, float(w.kind))
		var slime_contact := w.kind == Kind.SLIME_SPLASH or w.kind == Kind.SLIME_EXIT
		footprints[i] = w.splash_bias if slime_contact else w.half_span
	var area := rect()
	_field.set_shader_parameter("area", area)
	_field.set_shader_parameter("source_count", _waves.size())
	_field.set_shader_parameter("sources", positions)
	_field.set_shader_parameter("shapes", shapes)
	_field.set_shader_parameter("footprints", footprints)
	_surface.set_shader_parameter("ripple_rect", area)
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
