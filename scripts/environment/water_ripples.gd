extends Node

## Draws short-lived, world-space waves into a texture around the player.
const STEP := 1.0 / 60.0
const MAX_SOURCES := 64
const MAX_FOAM_SOURCES := 4
const MAX_BOW_FACES := 4
const RAIN_LIFETIME := 0.75
const WAKE_LIFETIME := 1.65
# The ring profile starts at 60% of its source radius. Put the initial
# slime crest near the edge of the body, with room to expand past it.
const SLIME_CONTACT_RADIUS_SCALE := 1.0 / 0.6
const SLIME_CONTACT_STRENGTH := 2.0
const MIN_SPLASH_SPEED := 1.35
const MIN_WADE_SPRAY_SPEED := 1.50
const WADE_SPRAY_INTERVAL := 0.24

enum Kind { IMPACT, WAKE, RAIN, SLIME_SPLASH, SLIME_EXIT, PUSH }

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
	_view.transparent_bg = true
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
	_spray.clear_push()
	_level = level
	if not _spray_bound and _surface != null:
		_spray.bind(self, _surface)
		_spray_bound = true
	_player_radius = pow(float(slime.volume()) * 3.0 / (4.0 * PI), 1.0 / 3.0)
	var wake := _wake_config.duplicate()
	wake["radius_m"] = _player_radius * 0.67
	wake["amplitude"] = 1.5 * float(wake.get("amplitude", 0.35))
	_player_wake = preload("res://scripts/environment/ripple_wake.gd").new(self, wake, _player_wake_sample)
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


func _player_wake_sample(at: Vector2, motion: Vector2, radius: float, amplitude: float) -> void:
	add_wake(at, motion, radius, amplitude)
	var bow = _spray._bow
	if bow != null and bow.strength > 0.035:
		_add(Wave.new(at, bow.radius, bow.strength * 0.016, 1.75, bow.bias * _wave_speed, Kind.PUSH))


func _waterline_contact(center: Vector2, motion: Vector2, delta: float) -> Vector4:
	# Sample a narrow band of the deformed skin. Its centre and RMS radius
	# estimate the position and equivalent area of the wetted cross-section.
	var weight_sum := 0.0
	var offset_sum := Vector2.ZERO
	var squared_sum := 0.0
	var front_sum := 0.0
	var outward_flux := 0.0
	var heading := motion.normalized()
	var points: PackedVector3Array = target.body_surface_points()
	var prior: PackedVector3Array = target.body_surface_points(true)
	for i in points.size():
		var point := points[i]
		var weight := 1.0 - smoothstep(0.0, 0.34 * _player_radius, absf(point.y - _level))
		var offset := Vector2(point.x, point.z) - center
		offset_sum += offset * weight
		squared_sum += weight * offset.length_squared()
		weight_sum += weight
		if weight > 0.0 and prior.size() == points.size():
			var normal := offset.normalized()
			var facing := maxf(0.0, normal.dot(heading))
			var step := point - prior[i]
			outward_flux += weight * facing * normal.dot(Vector2(step.x, step.z)) / delta
			front_sum += weight * facing * facing
	if weight_sum < 0.001:
		return Vector4(center.x, center.y, 0.0, 0.0)
	var mean := offset_sum / weight_sum
	var radius := sqrt(maxf(0.0, squared_sum / weight_sum - mean.length_squared()))
	var speed := motion.length()
	if front_sum > 0.001:
		speed = clampf(outward_flux / front_sum, 0.0, speed * 1.5)
	return Vector4(center.x + mean.x, center.y + mean.y, radius, speed)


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
	_draw()
	_spray.draw()


func _process(delta: float) -> void:
	if follow_player and is_instance_valid(target):
		var center: Vector3 = target.body_center()
		follow(Vector2(center.x, center.z))
	step(delta)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target):
		_spray.clear_push()
		return
	var center: Vector3 = target.body_center()
	var at := Vector2(center.x, center.z)
	if _has_previous_center:
		# A wading slime can still push water while in contact with the bed.
		var motion := (at - _previous_center) / delta
		var patch := _waterline_contact(at, motion, delta)
		var wetted := patch.z > _player_radius * 0.28 and absf(center.y - _level) < _player_radius
		var location := Vector2(patch.x, patch.y)
		_step_wade_spray(delta, location, motion.normalized() * patch.w, wetted, patch.z)
		_player_wake.step(delta, location, motion, wetted)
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


func _step_wade_spray(delta: float, at: Vector2, motion: Vector2, wetted: bool, footprint := -1.0) -> void:
	_wade_cooldown = maxf(0.0, _wade_cooldown - delta)
	var speed := motion.length()
	var turning := (
			speed >= 0.9 and _last_motion.length() >= 0.9
			and motion.normalized().dot(_last_motion.normalized()) < 0.50)
	_last_motion = motion
	var contact := wetted and _wet(at)
	if contact and _depth_at.is_valid():
		contact = float(_depth_at.call(at)) >= 0.06
	var radius := _player_radius if footprint < 0.0 else footprint
	var relative := motion
	if contact and speed > 0.01:
		# Recently displaced water within the footprint carries some forward
		# momentum. Re-entering it changes the incoming speed at the contact.
		var drift := Vector2.ZERO
		for w in _waves:
			if w.kind == Kind.PUSH:
				var reach := w.radius + w.age * w.velocity.length()
				var gap := at.distance_to(w.center) - reach
				drift += w.velocity * (w.amplitude * 4.0 * exp(-12.0 * gap * gap - 2.0 * w.age))
		relative -= drift.limit_length(minf(speed, 0.55))
	var released = _spray.update_push(delta, at, radius, relative if contact else Vector2.ZERO, _level)
	if released != null:
		_add(Wave.new(released.center, released.radius, 0.026 * released.strength,
				1.9, released.bias * _wave_speed, Kind.PUSH))
	if not contact or _wade_cooldown > 0.0 or not _spray._crowns.is_empty():
		return
	if speed >= MIN_WADE_SPRAY_SPEED or turning:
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
	if _surface == null:
		return
	var attached := int(_spray._bow != null)
	var face_count := mini(MAX_BOW_FACES, _spray._released_bows.size() + attached)
	if not _dirty and face_count == 0:
		return
	_dirty = false
	_surface.set_shader_parameter("ripple_enabled", not _waves.is_empty() or face_count > 0)
	if _waves.is_empty() and face_count == 0:
		_surface.set_shader_parameter("splash_foam_count", 0)
		return
	_field.set_shader_parameter("bow_count", face_count)
	if face_count > 0:
		_dirty = true
		var sites := PackedVector4Array()
		var headings := PackedVector2Array()
		sites.resize(MAX_BOW_FACES)
		headings.resize(MAX_BOW_FACES)
		for i in face_count:
			var face = _spray._bow
			if i >= attached:
				face = _spray._released_bows[-1 - (i - attached)]
			sites[i] = Vector4(face.center.x, face.center.y, face.radius, face.strength)
			headings[i] = face.bias
		_field.set_shader_parameter("bow_sites", sites)
		_field.set_shader_parameter("bow_headings", headings)

	var positions := PackedVector4Array()
	var shapes := PackedVector4Array()
	positions.resize(MAX_SOURCES)
	shapes.resize(MAX_SOURCES)
	var footprints := PackedVector2Array()
	footprints.resize(MAX_SOURCES)
	var foam_sites := PackedVector4Array()
	var foam_motion := PackedVector4Array()
	foam_sites.resize(MAX_FOAM_SOURCES)
	foam_motion.resize(MAX_FOAM_SOURCES)
	var foam_count := 0
	for i in _waves.size():
		var w := _waves[i]
		var fade := 1.0 - smoothstep(0.12, w.lifetime, w.age)
		positions[i] = Vector4(w.center.x, w.center.y, w.age, w.amplitude * fade)
		shapes[i] = Vector4(w.radius, w.velocity.x, w.velocity.y, float(w.kind))
		var slime_contact := w.kind == Kind.SLIME_SPLASH or w.kind == Kind.SLIME_EXIT
		footprints[i] = w.splash_bias if slime_contact else w.half_span
		if (
				w.kind == Kind.SLIME_SPLASH and w.age >= 0.16 and w.age < 0.76
				and foam_count < MAX_FOAM_SOURCES
		):
			foam_sites[foam_count] = Vector4(w.center.x, w.center.y, w.age, w.radius * 0.6)
			foam_motion[foam_count] = Vector4(w.velocity.x, w.splash_bias.x, w.splash_bias.y, 0.0)
			foam_count += 1
	var area := rect()
	_field.set_shader_parameter("area", area)
	_field.set_shader_parameter("source_count", _waves.size())
	_field.set_shader_parameter("sources", positions)
	_field.set_shader_parameter("shapes", shapes)
	_field.set_shader_parameter("footprints", footprints)
	_surface.set_shader_parameter("ripple_rect", area)
	_surface.set_shader_parameter("splash_foam_count", foam_count)
	if foam_count > 0:
		_surface.set_shader_parameter("splash_foam_sites", foam_sites)
		_surface.set_shader_parameter("splash_foam_motion", foam_motion)
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
