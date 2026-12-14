extends Node

## Draws short-lived, world-space waves into a texture around the player.
const WaterFlow := preload("res://scripts/environment/water_flow.gd")
const STEP := 1.0 / 60.0
const MAX_SOURCES := 64
const MAX_FOAM_SOURCES := 4
const MAX_BOW_FACES := 4
const FOOT_SAMPLES := 25
const RAIN_LIFETIME := 0.75
const WAKE_LIFETIME := 1.65
const FLOW_LIFETIME := 4.8
# The ring profile starts at 60% of its source radius. Put the initial
# slime crest near the edge of the body, with room to expand past it.
const SLIME_CONTACT_RADIUS_SCALE := 1.0 / 0.6
const SLIME_CONTACT_STRENGTH := 2.0
const MIN_SPLASH_SPEED := 1.35
const MIN_WADE_SPRAY_SPEED := 1.50
const MIN_TURN_SPEED := 0.9
const WADE_SPRAY_INTERVAL := 0.24

enum Kind { IMPACT, WAKE, RAIN, SLIME_SPLASH, SLIME_EXIT, PUSH, FLANK }

class Wave:
	var center: Vector2
	var age := 0.0
	var radius: float
	var amplitude: float
	var lifetime: float
	var velocity: Vector2
	var half_span := Vector2.ZERO
	var splash_bias := Vector2.ZERO
	var push_speed := 0.0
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
var spray_enabled := true
var sea: Node
var _surface_offset := 0.0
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
var _flow: WaterFlow
var _drive := Vector4.ZERO
var _flow_left := 0.0
var _player_wake: RefCounted
var _spray := preload("res://scripts/environment/water_spray.gd").new()
var _spray_bound := false
var _last_motion := Vector2.ZERO
var _trailing_motion := Vector2.ZERO
var _sway := Vector3.ZERO
var _sway_velocity := Vector3.ZERO
var _skin_spin := Vector3.ZERO
var _bend_rate := 0.0
var _wade_cooldown := 0.0
var _player_radius := 0.0
var _previous_center: Vector2
var _previous_height := 0.0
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
	_flow = WaterFlow.new()
	_flow.initialize(material, _resolution, _extent, _wave_speed)


func _exit_tree() -> void:
	_clear_sway()
	if _flow != null:
		_flow.close()


func track_player(slime: SoftBody3D, level: float) -> void:
	_clear_sway()
	if is_instance_valid(target):
		target.water_surface_crossed.disconnect(_on_player_crossing)
	target = slime
	if is_instance_valid(sea) and "water_sampler" in slime:
		slime.water_sampler = sea
	_has_previous_center = false
	_last_motion = Vector2.ZERO
	_trailing_motion = Vector2.ZERO
	_skin_spin = Vector3.ZERO
	_bend_rate = 0.0
	_wade_cooldown = 0.0
	_spray.clear_push()
	_drive = Vector4.ZERO
	if _flow != null:
		_flow.forget_crest()
	_level = level
	if spray_enabled and not _spray_bound and _surface != null:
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
	if is_instance_valid(sea) or speed <= 0.8 or not _wet(at):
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
	if is_instance_valid(sea) or not _wet(at):
		return
	_add(Wave.new(at, radius, amplitude * 0.010, WAKE_LIFETIME, motion, Kind.WAKE))


func _player_wake_sample(at: Vector2, motion: Vector2, radius: float, amplitude: float) -> void:
	if _flow != null and _flow.ready:
		# The solver carries the broad swell. Short waves only bend the
		# reflection, leaving the displacement and pressure samples intact.
		if _drive.w > 0.0 and _wet(at):
			var spacing := motion.length() * float(_wake_config.get("interval_s", 0.1))
			var height := 0.013 * amplitude * _drive.w * minf(1.0, spacing / 0.46)
			_add(Wave.new(at, _drive.z, height, WAKE_LIFETIME, motion, Kind.FLANK))
		return
	add_wake(at, motion, radius, amplitude)
	var bow = _spray._bow
	if bow != null and bow.strength > 0.035:
		var wave := Wave.new(at, bow.radius, bow.strength * 0.016, 1.75, bow.bias * _wave_speed, Kind.PUSH)
		wave.push_speed = motion.length()
		_add(wave)


func _waterline_contact(
		center: Vector2, motion: Vector2, delta: float,
		points: PackedVector3Array, prior: PackedVector3Array) -> Vector4:
	# Sample a narrow band of the deformed skin. Its centre and RMS radius
	# estimate the position and equivalent area of the wetted cross-section.
	var weight_sum := 0.0
	var offset_sum := Vector3.ZERO
	var squares := Vector3.ZERO
	var products := Vector3.ZERO
	var step_sum := Vector3.ZERO
	var moment := Vector3.ZERO
	var front_sum := 0.0
	var contour := PackedFloat32Array()
	var weights := PackedFloat32Array()
	contour.resize(16)
	weights.resize(16)
	var outward_flux := 0.0
	var heading := motion.normalized()
	var origin := Vector3(center.x, _level + _surface_offset, center.y)
	for i in points.size():
		var point := points[i]
		var weight := 1.0 - smoothstep(0.0, 0.34 * _player_radius, absf(point.y - origin.y))
		if weight <= 0.0:
			continue
		var r := point - origin
		var radial := Vector2(r.x, r.z)
		var sector := roundi(radial.angle() * 16.0 / TAU) & 15
		contour[sector] += weight * radial.length()
		weights[sector] += weight
		offset_sum += r * weight
		squares += r * r * weight
		products += Vector3(r.y * r.z, r.z * r.x, r.x * r.y) * weight
		weight_sum += weight
		if prior.size() == points.size():
			var normal := Vector2(r.x, r.z).normalized()
			var facing := maxf(0.0, normal.dot(heading))
			var step := point - prior[i]
			step_sum += step * weight
			moment += r.cross(step) * weight
			outward_flux += weight * facing * normal.dot(Vector2(step.x, step.z)) / delta
			front_sum += weight * facing * facing
	if weight_sum < 0.001:
		_skin_spin = Vector3.ZERO
		return Vector4(center.x, center.y, 0.0, 0.0)
	# Fit v = translation + omega cross r on the wet band. Centring both
	# moments cancels heave and travel even on an asymmetric waterline.
	var mean := offset_sum / weight_sum
	var s := squares / weight_sum - mean * mean
	var p := products / weight_sum - Vector3(mean.y * mean.z, mean.z * mean.x, mean.x * mean.y)
	var inertia := Basis(Vector3(s.y + s.z, -p.z, -p.y), Vector3(-p.z, s.x + s.z, -p.x),
			Vector3(-p.y, -p.x, s.x + s.y))
	var radius := sqrt(maxf(0.0, s.x + s.z))
	if _flow != null:
		for i in 16:
			contour[i] = contour[i] / weights[i] if weights[i] > 0.001 else radius
		_flow.contour.resize(16)
		for i in 16:
			_flow.contour[i] = (contour[(i + 15) & 15] + 2.0 * contour[i] + contour[(i + 1) & 15]) * 0.25
	if prior.size() == points.size() and inertia.determinant() > 0.000001:
		var spin := inertia.inverse() * (moment - mean.cross(step_sum)) / (weight_sum * delta)
		_skin_spin = _skin_spin.lerp(spin.limit_length(12.0), 1.0 - exp(-28.0 * delta))
	else:
		_skin_spin = Vector3.ZERO
	var speed := motion.length()
	if front_sum > 0.001:
		speed = clampf(outward_flux / front_sum, 0.0, speed * 1.5)
		# At high spin, tumbling skin can recede even as the body advances.
		speed = lerpf(speed, motion.length(), smoothstep(0.45, 1.35, _skin_spin.length() * radius))
	return Vector4(center.x + mean.x, center.y + mean.z, radius, speed)


func step(delta: float) -> void:
	_advance(delta)
	_draw()
	_spray.draw()


func _advance(delta: float) -> void:
	_accumulator += delta
	if not is_instance_valid(target):
		_drive = Vector4.ZERO
		_skin_spin = Vector3.ZERO
	if _flow_left > 0.0 and delta >= _flow_left and _drive.w == 0.0 and _skin_spin.is_zero_approx():
		_flow.reset()
		_clear_sway()
		_flow_left = 0.0
		_dirty = true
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
		if _flow != null and _flow.ready:
			_step_flow()
		_spray.returns.clear()


func _following_current() -> Vector2:
	# The water carried along the flanks lags the contact. Only a loss
	# of speed lets it overtake the body, along the previous track.
	if _drive.z <= 0.0:
		_trailing_motion = Vector2.ZERO
		return Vector2.ZERO
	# The bow unloads as soon as we slow down. Water already moving
	# alongside the body arrives before this tick's motion takes effect.
	var arriving := _trailing_motion
	var travel_time := clampf(_drive.z / _wave_speed, 0.18, 0.40)
	_trailing_motion = _trailing_motion.lerp(
			_last_motion.limit_length(2.6), 1.0 - exp(-STEP / travel_time))
	var excess := arriving.length() - _last_motion.length()
	if excess <= 0.16:
		return Vector2.ZERO
	return arriving * (0.65 * smoothstep(0.16, 0.85, excess))


func _clear_sway() -> void:
	if is_instance_valid(target) and _sway != Vector3.ZERO:
		target.set_instance_shader_parameter("wake_plane", Vector3.ZERO)
	_sway = Vector3.ZERO
	_sway_velocity = Vector3.ZERO


func _step_sway() -> void:
	if _drive.z <= 0.0 or target.is_grounded():
		_clear_sway()
		return
	# Follow returning waves, not the high crest we are currently pushing.
	# This damped displacement belongs to the visible gel only.
	var goal := _flow.support.limit_length(0.026) * (1.0 - _drive.w)
	# The volume response already carries slow heave. Let the residual skin
	# deformation relax once the flow has caught up with the body.
	goal.y *= lerpf(0.5, 1.0, smoothstep(0.02, 0.24, _last_motion.length()))
	_sway_velocity += ((goal - _sway) * 144.0 - _sway_velocity * 16.0) * STEP
	_sway += _sway_velocity * STEP
	var tilt := Vector2(_sway.x, _sway.z) / maxf(0.1, _drive.z + _extent / _resolution)
	var offset := _sway.y - tilt.dot(Vector2(_drive.x, _drive.y))
	target.set_instance_shader_parameter("wake_plane", Vector3(tilt.x, offset, tilt.y))


func submit_hull(body: RigidBody3D, pose: Transform3D, size: Vector3, wet: float) -> void:
	if not _flow or not is_instance_valid(sea):
		return
	var at := Vector2(pose.origin.x, pose.origin.z)
	# Crest subtracts the sampled current in the interaction kernel.
	var drift: Vector2 = Vector2.ZERO if sea.crest_preview else sea.current
	var velocity := Vector2(body.linear_velocity.x, body.linear_velocity.z) - drift
	if not Rect2(_origin, Vector2.ONE * _extent).has_point(at):
		return
	var axis := pose.basis[size.max_axis_index()]
	var heading := Vector2(axis.x, axis.z).normalized()
	if heading.is_zero_approx():
		heading = Vector2.RIGHT
	var side := Vector3(-heading.y, 0, heading.x)
	var width := 0.0
	for i in 3:
		width += absf(side.dot(pose.basis[i])) * size[i]
	_flow.hulls[body.get_instance_id()] = PackedFloat32Array([
		at.x, at.y, maxf(0.08, size[size.max_axis_index()] * 0.5), maxf(0.06, width * 0.5),
		heading.x, heading.y, velocity.x, velocity.y])
	var packet: PackedFloat32Array = _flow.hulls[body.get_instance_id()]
	packet.append_array(PackedFloat32Array([
		body.linear_velocity.y, body.angular_velocity.x, body.angular_velocity.y, body.angular_velocity.z,
		_level - pose.origin.y, axis.y, wet, 0.0]))
	_flow.hulls[body.get_instance_id()] = packet


func _step_flow() -> void:
	if is_instance_valid(sea) and sea.crest_preview:
		return
	if is_instance_valid(sea):
		_flow.native_sea = true
		_flow.drift = sea.current
		if _surface.get_shader_parameter("sea_debug") and is_instance_valid(target):
			_surface.set_shader_parameter("sea_body", _drive)
			_surface.set_shader_parameter("sea_stream", Vector3(sea.current.x, sea.current.y, _flow._depth))
			_surface.set_shader_parameter("sea_force", target.water_force / (target.total_mass * 9.81))
	# At azimuth n the downward component of omega cross r is dot(down, n).
	var down := (Vector2(-_skin_spin.z, _skin_spin.x) * _drive.z).limit_length(3.4)
	down *= smoothstep(0.42, 1.16, down.length())
	var swirl := clampf(_skin_spin.y * _drive.z, -3.4, 3.4)
	swirl *= smoothstep(0.42, 1.16, absf(swirl))
	var rotation := Vector3(down.x, down.y, swirl)
	if _drive.w > 0.0 or not rotation.is_zero_approx() or not _spray.returns.is_empty() \
			or not _flow.hulls.is_empty() or not _flow.drift.is_zero_approx() or _flow.incident.is_valid():
		_flow_left = FLOW_LIFETIME
	if _flow_left <= 0.0:
		return
	_dirty = true
	_flow_left -= STEP
	if _flow_left <= 1e-9:
		_flow_left = 0.0
		_flow.reset()
		_clear_sway()
		return
	# Fade the simulated state itself. A new push during the fade must not
	# restore old waves that have already disappeared.
	var contact := _drive
	if _flow_left < 1.25:
		contact.w = -8.0 * (1.0 - smoothstep(0.0, 1.25, _flow_left))
	_step_sway()
	_flow.advance(_origin, contact, _last_motion, _spray.returns, rotation, _following_current())
	_flow.hulls.clear()


func _process(_delta: float) -> void:
	_draw()
	_spray.draw()


func _physics_process(delta: float) -> void:
	_sample_player(delta)
	# Advance once for every measured contact, including catch-up ticks.
	# Fixed camera probes disable processing and advance explicitly via step().
	if is_processing():
		_advance(delta)


func _sample_player(delta: float) -> void:
	if not is_instance_valid(target):
		_spray.clear_push()
		return
	var center: Vector3 = target.body_center()
	var at := Vector2(center.x, center.z)
	if follow_player and is_processing():
		follow(at)
	if _has_previous_center:
		# A wading slime can still push water while in contact with the bed.
		var motion := (at - _previous_center) / delta
		var drift := Vector2.ZERO
		if is_instance_valid(sea):
			drift = sea.current
			var water: Dictionary = sea.sample(target, at, _player_radius)
			_surface_offset = lerpf(_surface_offset, water.height, 1.0 - exp(-delta * 18.0))
		var patch := _waterline_contact(at, motion, delta,
				target.body_surface_points(), target.body_surface_points(true))
		var wetted := patch.z > _player_radius * 0.28 and absf(center.y - _level - _surface_offset) < _player_radius
		var location := Vector2(patch.x, patch.y)
		var exposure := 1.0
		if wetted and center.y < _level:
			var height: float = center.y + target.body_extent(Vector3.UP) - _level
			exposure = smoothstep(0.0, 0.8 * _player_radius, height)
		if not is_instance_valid(sea):
			_step_wade_spray(delta, location, motion.normalized() * patch.w - drift, wetted, patch.z, exposure)
		if is_instance_valid(sea) and _flow:
			var vertical := (center.y - _previous_height) / delta
			var relative := Vector3(motion.x, vertical, motion.y)
			if relative.length() > 500.0 / 3.6:
				relative = Vector3.ZERO
			relative = relative.limit_length(100.0 / 3.6)
			var depth_ratio := (_level + _surface_offset - center.y) / _player_radius
			_flow.sphere_weight = immersion_weight(depth_ratio)
			_flow.sphere_velocity = relative.y * 0.5
			_last_motion = Vector2(relative.x, relative.z) - drift
			var r := patch.z if wetted else _player_radius
			var origin := location if wetted else at
			var moving := _last_motion.length_squared() > 0.000001 or absf(vertical) > 0.001
			_drive = Vector4(origin.x, origin.y, r, _flow.sphere_weight if moving else 0.0)
		else:
			_player_wake.step(delta, location, motion - drift, wetted)
	_previous_height = center.y
	_previous_center = at
	_has_previous_center = true


# SphereWaterInteraction.LateUpdateSphereWeight with unit gravity and input weight.
static func immersion_weight(depth_over_radius: float) -> float:
	if depth_over_radius >= 0.0:
		return 0.75 * exp(-0.25 * depth_over_radius * depth_over_radius)
	return 0.75 * sqrt(maxf(0.0, 1.0 + depth_over_radius))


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
	if spray_enabled and speed >= MIN_SPLASH_SPEED:
		_spray.crossing(at, _player_radius, speed, motion, _level, leaving)
		_wade_cooldown = WADE_SPRAY_INTERVAL


func _step_wade_spray(
		delta: float, at: Vector2, motion: Vector2, wetted: bool,
		footprint := -1.0, exposure := 1.0) -> void:
	_wade_cooldown = maxf(0.0, _wade_cooldown - delta)
	var speed := motion.length()
	var turning := (
			speed >= MIN_TURN_SPEED and _last_motion.length() >= MIN_TURN_SPEED
			and motion.normalized().dot(_last_motion.normalized()) < 0.50)
	# A sustained curved swim also pushes water sideways. Ignore reversals
	# through zero and single-frame changes in heading.
	var bend := 0.0
	if not turning and minf(speed, _last_motion.length()) > MIN_TURN_SPEED:
		bend = clampf(motion.angle_to(_last_motion) / delta, -4.0, 4.0)
	_bend_rate = lerpf(_bend_rate, bend, 1.0 - exp(-11.0 * delta))
	_last_motion = motion
	var contact := wetted and _wet(at)
	if contact and _depth_at.is_valid():
		contact = float(_depth_at.call(at)) >= 0.06
	var radius := _player_radius if footprint < 0.0 else footprint
	var spin := _skin_spin
	if not contact or not _spray._crowns.is_empty():
		_skin_spin = Vector3.ZERO
		_bend_rate = 0.0
		spin = Vector3.ZERO
	elif absf(spin.y) < absf(_bend_rate):
		spin.y = _bend_rate
	var simulated := _flow != null and _flow.ready
	if simulated:
		var pushing := contact and _spray._crowns.is_empty()
		var min_speed := float(_wake_config.get("min_speed_mps", 0.15))
		var load_factor := smoothstep(min_speed, maxf(min_speed + 0.01, 1.85), speed) if pushing else 0.0
		if turning or (_drive.w > 0.0 and load_factor == 0.0) or (_drive.z > 0.0 and not pushing):
			_flow.forget_crest()
		_drive = Vector4(at.x, at.y, radius if pushing else 0.0, load_factor)
	# The submerged body still drives the current with spray disabled.
	if not spray_enabled:
		return
	var spray_scale := sqrt(exposure)
	_spray.spin_water(delta, at, radius, motion, spin * radius * spray_scale, _level)
	var relative := motion
	if simulated:
		_spray.crest = _flow.crest
		if not _spray.crest.is_empty() and speed > 0.01:
			var k := (WaterFlow.SECTORS >> 1) * 4
			var current := Vector2(_spray.crest[k + 1], _spray.crest[k + 2])
			relative -= current.limit_length(minf(speed * 0.35, 0.45)) * 0.45
	elif contact and speed > 0.01:
		# Recently displaced water within the footprint carries some forward
		# momentum. Re-entering it changes the incoming speed at the contact.
		var drift := Vector2.ZERO
		for w in _waves:
			if w.kind == Kind.PUSH:
				var reach := w.radius + w.age * w.velocity.length()
				var gap := at.distance_to(w.center) - reach
				drift += w.velocity * (w.amplitude * 4.0 * exp(-12.0 * gap * gap - 2.0 * w.age))
		relative -= drift.limit_length(minf(speed, 0.55))
	var released = _spray.update_push(
			delta, at, radius, relative if contact else Vector2.ZERO, _level, spray_scale)
	if released != null and not simulated:
		_add(Wave.new(released.center, released.radius, 0.026 * released.strength,
				1.9, released.bias * _wave_speed, Kind.PUSH))
	if not contact or _wade_cooldown > 0.0 or not _spray._crowns.is_empty():
		return
	var burst_threshold := MIN_TURN_SPEED if turning else MIN_WADE_SPRAY_SPEED
	if speed * spray_scale >= burst_threshold:
		_spray.sides(at, minf(radius, _player_radius), motion * spray_scale, _level)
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
	if is_instance_valid(sea) and sea.crest_preview:
		return
	if _surface == null:
		return
	var attached := int(_spray._bow != null)
	var face_count := mini(MAX_BOW_FACES, _spray._released_bows.size() + attached)
	if not _dirty and face_count == 0:
		return
	_dirty = false
	var active := not _waves.is_empty() or face_count > 0 or _flow_left > 0.0
	_surface.set_shader_parameter("ripple_enabled", active)
	if not active:
		_surface.set_shader_parameter("splash_foam_count", 0)
		_surface.set_shader_parameter("flow_active", false)
		return
	_field.set_shader_parameter("dynamic_waves", is_instance_valid(sea))
	_field.set_shader_parameter("bow_count", face_count)
	_field.set_shader_parameter("flow_active", _flow_left > 0.0)
	_surface.set_shader_parameter("flow_active", _flow_left > 0.0)
	if _flow_left > 0.0:
		_field.set_shader_parameter("flow_field", _flow.texture)
		_field.set_shader_parameter("flow_origin", _flow.tile_origin)
		_surface.set_shader_parameter("flow_field", _flow.texture)
		_surface.set_shader_parameter("flow_transport", _flow.transport)
		_surface.set_shader_parameter("flow_origin", _flow.tile_origin)
		_surface.set_shader_parameter("active_depth", _wave_speed * _wave_speed / WaterFlow.GRAVITY)
	if face_count > 0:
		_dirty = true
		var sites := PackedVector4Array()
		var headings := PackedVector2Array()
		var feet := PackedVector2Array()
		if _flow_left > 0.0:
			feet.resize(FOOT_SAMPLES * MAX_BOW_FACES)
		sites.resize(MAX_BOW_FACES)
		headings.resize(MAX_BOW_FACES)
		for i in face_count:
			var face = _spray._bow
			if i >= attached:
				face = _spray._released_bows[-1 - (i - attached)]
			# Hand the pressure off to the free wave as its first crest builds.
			var pressure: float = face.strength * (1.0 - 0.88 * smoothstep(0.0, 0.075, face.drift_time))
			sites[i] = Vector4(face.center.x, face.center.y, face.radius, pressure)
			headings[i] = face.bias
			if not feet.is_empty():
				# Sample the section where it emerges through the local surface.
				# Both the film and water mesh follow the resulting displacement.
				for j in FOOT_SAMPLES:
					var arc: float = face.rim.HALF_ARC * (2.0 * j / (FOOT_SAMPLES - 1) - 1.0)
					var tip: Vector3 = face.rim.offset(arc)
					var rise := clampf(0.04 / maxf(0.04, tip.y), 0.0, 0.48)
					var p: Vector3 = face.bow_point(face.bias.rotated(arc), rise)
					var span := Vector2(p.x, p.z).distance_to(face.center)
					feet[i * FOOT_SAMPLES + j] = Vector2(span, tip.y)
		if not feet.is_empty():
			_field.set_shader_parameter("bow_feet", feet)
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
		if w.kind == Kind.PUSH:
			footprints[i] = Vector2(w.push_speed, 0.0)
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
