extends "res://scripts/slime_controller.gd"
## Player input changes the stress-free dimensions of the tetrahedral body.
## The solver owns the actual surface, contact patch and reaction forces.

const SKIN := 0.029
const FACE_TURN_RATE := TAU * 2.0
const STRIDE_HZ := 3.0
const BELLY_ALIGNMENT_TIME := 0.05
const REST_POSE_TIME := 0.30
const REST_RECOVERY_TIME := 0.45
const REST_HEIGHTS := [1.0, 0.97, 0.90, 0.80, 0.75]
const STAIR_STRIDE_SCALE := 0.5
const PUSH_PHASE := TAU * 0.4
const RUN_REACH_PHASE := TAU * 0.26
const SWIM_HZ := 0.98
const KICK_FRACTION := 0.115
const JUMP_HEIGHT := 0.65
const JUMP_BELLY := 0.25
const TAP_EXTENSION := 0.18
const FULL_EXTENSION := 0.12
const PUSH_TIME := 0.10
const RECOVER_TIME := 0.15
const JUMP_INPUT_BUFFER := 0.8
const LOW_OBSTACLE_HEIGHT := 0.10
const STEP_EXTENSION := 0.21
const STEP_SPEED := 2.4

@export_group("Charged Jump")
@export_range(0.05, 3.0, 0.01, "suffix:s") var jump_charge_time := 0.65
@export_range(0.25, 4.0, 0.05) var jump_charge_exponent := 2.0
@export_range(0.0, 0.25, 0.005, "suffix:m") var jump_support_margin := 0.06
@export_range(0.0, 3.0, 0.05, "suffix:m/s") var jump_max_rising_speed := 0.8

var face_yaw := 0.0
var motion_sample: Dictionary = {}
var _last_step := -1
var _side := Vector3.RIGHT
var _belly_up := Vector3.UP
var _rest_blend := 0.0
var _width := 1.0
var _height := 1.0
var _phase := 0.0
var _stride := 0.0
var _effort := 0.0
var _shear := 0.0
var _belly := 0.0
var _swim_phase := 0.0
var _swim_effort := 0.0
var _jump_load := 0.0
var _jump_charging := false
var _jump_charge := 0.0
var _push_time := -1.0
var _extension := 0.0
var _support_wait := 0.0
var _jump_queued := false
var _stepping_over := false

@onready var _jump_sound: AudioStreamPlayer3D = $JumpSound


func _has_jump_support() -> bool:
	if not _on_ground:
		return false
	var normal: Vector3 = _ground_hit.normal
	var floor_position: Vector3 = _ground_hit.position
	for point in _points:
		if normal.dot(point - floor_position) <= jump_support_margin:
			return true
	return false


func jump_charge_fraction() -> float:
	return _jump_charge if _jump_charging else 0.0


func cancel_jump_charge() -> void:
	_jump_charging = false
	_jump_charge = 0.0
	_support_wait = 0.0
	_jump_queued = false


func _launch_jump() -> void:
	cancel_jump_charge()
	_stepping_over = false
	_absorb_left = 0.0
	_play_sound(_jump_sound)
	# A tap starts from rest, so it needs a longer reach than a loaded spring.
	_extension = lerpf(TAP_EXTENSION, FULL_EXTENSION, _jump_load)
	_push_time = 0.0
	_jump_restitution = 0.5


func _handle_jump(vertical_speed: float, delta: float) -> bool:
	if Input.is_action_just_pressed("jump"):
		# A full running hop can stay airborne longer than a walking step.
		_support_wait = JUMP_INPUT_BUFFER
		_jump_load = 0.0
		_jump_queued = true
	if not _jump_charging and not _jump_queued:
		return false

	# Let a running stroke settle. A brief gap pauses charging until contact returns.
	var settling := not _jump_charging and (absf(_shear) > 0.05 or vertical_speed > jump_max_rising_speed)
	if _push_time >= 0.0 or settling or not _has_jump_support():
		if _support_wait > 0.0:
			_support_wait = maxf(0.0, _support_wait - delta)
			return _jump_charging or _stride > 0.0
		cancel_jump_charge()
		return false

	if not _jump_charging:
		_jump_charge = 0.0
		_jump_load = 0.0
	if Input.is_action_pressed("jump") and not Input.is_action_just_released("jump"):
		_jump_charging = true
		_jump_queued = false
		_jump_charge = minf(_jump_charge + delta / jump_charge_time, 1.0)
		var fraction := pow(_jump_charge, jump_charge_exponent * 0.5)
		_jump_load = smoothstep(0.0, 1.0, fraction)
		_support_wait = 0.10
		return true

	_launch_jump()
	return true


func _check_ground(c: Vector3) -> void:
	super._check_ground(c)
	# A seam may lie under the center while the belly is supported on both sides.
	var cage: SoftBody3D = self
	if _on_ground or not cage.get_metrics().supported:
		return
	# On steep flights the contact patch sits uphill of the lowest particle.
	var support_end := Vector3(c.x, _lowest_point.y - _rest_diameter * 0.25, c.z)
	var query := PhysicsRayQueryParameters3D.create(c, support_end,
			collision_mask, [get_physics_rid()])
	var below := get_world_3d().direct_space_state.intersect_ray(query)
	if not below.is_empty() and below.collider.is_in_group("stair_flights"):
		_ground_hit = below
		_on_ground = true
		return
	for point in _points:
		if point.y <= _lowest_point.y + SKIN:
			super._check_ground(Vector3(point.x, c.y, point.z))
			if _on_ground:
				break


func _control(vel: Vector3, delta: float) -> void:
	var cage: SoftBody3D = self
	var sample: Dictionary = cage.get_metrics()
	# A sleeping cage publishes no new work. Don't replay the last impulse.
	motion_sample = sample if sample.steps != _last_step else {}
	_last_step = sample.steps

	var dir := _movement_direction()
	var held := Input.is_action_pressed("crawl")
	var diving := held and _can_dive(_center)
	var current := _step_water(vel, diving)
	var wet := touches_water()
	var floating := wet and not _on_ground
	if floating:
		cancel_jump_charge()
	var jump_requested := not floating and _handle_jump(vel.y, delta)
	var jumping := _push_time >= 0.0 or jump_requested
	var squeeze := crawl_enabled and held and not diving and not jumping
	var partial := partial_squeeze and held and not jumping and not diving
	var roof := crawl_enabled and _under_low_roof()
	var moving := not dir.is_zero_approx()
	if moving:
		face_yaw = rotate_toward(face_yaw, atan2(dir.x, dir.z), FACE_TURN_RATE * delta)
	if moving and _width >= 0.9 and not roof:
		var side := Vector3.UP.cross(dir).normalized()
		# Reversing a loaded stroke in one tick can invert the belly tetrahedra.
		if absf(_shear) > 0.001:
			var turn := _side.signed_angle_to(side, Vector3.UP)
			var limit := FACE_TURN_RATE * delta
			side = _side.rotated(Vector3.UP, clampf(turn, -limit, limit))
		_side = side

	# Opposing flanks require a different contraction from a low ceiling.
	# Keep the axis while turning or releasing Ctrl inside a passage.
	var gap := 1.0
	if not roof and (squeeze or _width < 0.9):
		gap = _side_gap(dir)
	var width := 1.0
	var height := 1.0
	var confined := gap < 1.0 or roof or squeeze or partial
	# Buoyancy unloads the contact patch. Keep the shore drive until clear of the water.
	var wading := wet and _on_ground
	var swimming := wet and not (wading or confined or jumping)
	var on_stairs: bool = _on_ground and not (confined or wet or jumping) \
			and _ground_hit.collider.is_in_group("stair_flights")
	if on_stairs:
		_drive_stairs(dir, vel, delta)
	elif moving and _on_ground and _stride > 0.0 and not (confined or wet or jumping) \
			and _low_obstacle_ahead(dir):
		# Keep the push separate from manual jumps and their landing restitution.
		_jump_load = 0.0
		_push_time = 0.0
		# A stride already moving upward needs less extension for the same clearance.
		_extension = STEP_EXTENSION - 0.02 * clampf(vel.y, -0.1, 0.8)
		_stepping_over = true
		_absorb_left = 0.0
		jumping = true
	# Carry the belly past the trailing edge before it unfolds. Only assist
	# forward motion while there is still ground to push against.
	if _stepping_over and _on_ground and moving and not (wet or confined) \
			and _push_time < PUSH_TIME and vel.dot(dir) < STEP_SPEED:
		_handle_movement(dir, vel, STEP_SPEED, false)
	# A hop may lift the belly clear during recovery.
	var stepping: bool = moving and not (confined or wet or jumping) and (
			on_stairs or sample.supported or _stride > 0.0)
	var running := stepping and Input.is_action_pressed("roll")
	_effort = move_toward(_effort, float(running), 3.0 * delta)
	var compression := 0.0
	var belly_start := 0.0
	if not swimming and _swim_effort > 0.0:
		_swim_phase = 0.0
		_swim_effort = 0.0
		_shear = 0.0
	if not stepping:
		_phase = TAU * 0.1
		_stride = 0.0
		_shear = move_toward(_shear, 0.0, 4.0 * delta)
	if gap < 1.0:
		width = gap
		height = minf(1.6, 1.0 / sqrt(gap))
	elif roof or ((squeeze or partial) and _on_ground):
		var strength := 0.24 if partial and not squeeze and not roof else 1.0
		height = lerpf(1.0, 0.41, strength)
		width = lerpf(1.0, 1.22, strength)
	elif jumping:
		var load_fraction := _jump_load
		var reach := 1.0
		if _push_time >= 0.0:
			_push_time += delta
			load_fraction *= 1.0 - minf(_push_time / PUSH_TIME, 1.0)
			reach += _extension * (1.0 - smoothstep(PUSH_TIME, PUSH_TIME + RECOVER_TIME, _push_time))
			if _push_time >= PUSH_TIME + RECOVER_TIME:
				_push_time = -1.0
				_stepping_over = false
		# Only the lower half shortens independently. Compensate the overall
		# height so full charge retains 65% of the resting silhouette.
		height = lerpf(reach, JUMP_HEIGHT / (1.0 - 0.5 * JUMP_BELLY), load_fraction)
		if moving and _push_time >= 0.0:
			# The loaded belly needs time to unfold before it sweeps back.
			var tap := 0.50 * minf(_push_time / 0.033, 1.0)
			var loaded := 0.36 * smoothstep(0.025, PUSH_TIME, _push_time)
			var recovery := smoothstep(PUSH_TIME, PUSH_TIME + RECOVER_TIME, _push_time)
			_shear = lerpf(tap, loaded, _jump_load) * (1.0 - recovery)
		compression = JUMP_BELLY * load_fraction
		width = 1.0 / sqrt(height)
	elif swimming:
		var level := float(_water.level)
		if is_instance_valid(water_sampler):
			level = water_sampler.contacts.level + water_sampler.contacts.lift
		belly_start = clampf((_center.y - level) / body_extent(Vector3.DOWN), 0.20, 1.0)
		_shear = _swim_stroke(moving, delta)
		if moving:
			_catch_water(_side.cross(Vector3.UP), level, current, delta)
	elif stepping:
		# Hold the running reach near maximum extension until landing.
		# Switching to Shift in flight must never rewind the stroke.
		var next_phase := _phase + delta * TAU * STRIDE_HZ
		if not sample.supported and _phase <= PUSH_PHASE:
			var hold := RUN_REACH_PHASE if running else PUSH_PHASE
			next_phase = maxf(_phase, minf(next_phase, hold))
		elif running and sample.supported and _phase >= PUSH_PHASE:
			# Landing damping must not cancel the next active takeoff.
			_absorb_left = 0.0
		_phase = fmod(next_phase, TAU)
		_stride = minf(1.0, _stride + delta * 8.5)
		var reach := sin(_phase)
		_shear = -lerpf(0.36, 0.53, _effort) * _stride * reach
		compression = lerpf(0.016, 0.078, _effort) * _stride * (1.0 - cos(_phase + TAU / 3.0))
		compression += 0.10 * (1.0 - _stride)
		# A loaded forward reach pushes the body backwards. Shorten the belly
		# as the contact patch grows from 2% to 5% of the surface particles.
		var load_fraction := smoothstep(0.02, 0.05, sample.contact_fraction)
		compression += 0.10 * load_fraction * maxf(0.0, reach)
		# Shorter strokes keep the belly loaded against the slope while traction brakes.
		if on_stairs:
			_shear *= STAIR_STRIDE_SCALE
			compression *= STAIR_STRIDE_SCALE

	if gap < 1.0 or roof:
		_push_time = -1.0
		_stepping_over = false
		_jump_restitution = 0.0
	# Allow a tap's reach, but never snap straight out of a deep Ctrl squeeze.
	var blend := TAP_EXTENSION if _push_time >= 0.0 else squeeze_blend_rate * delta
	if _stepping_over and vel.y >= 0.0:
		# Ease the switch from a loaded walking stroke to the step.
		blend = lerpf(0.14, TAP_EXTENSION, smoothstep(0.45, 0.65, vel.y))
	_width = move_toward(_width, width, blend)
	_height = move_toward(_height, height, blend)
	_belly = move_toward(_belly, compression, blend)
	# Keep the support frame through short stride hops. Grip uses the raw hit.
	var ground_normal := Vector3.ZERO
	var resting := false
	if on_stairs or confined or wet or jumping:
		_belly_up = Vector3.UP
		_rest_blend = 0.0
	elif _on_ground:
		var normal: Vector3 = _ground_hit.normal
		resting = not moving and _ground_hit.collider is StaticBody3D \
				and normal.y > 0.55 and normal.y < 1.0
		if stepping:
			ground_normal = normal
		if normal.y > 0.0:
			_belly_up = _align_support(_belly_up, normal, delta)
	elif not moving and not sample.floor_support.is_zero_approx():
		# Steep contact patches can sit uphill of every ground ray.
		# Use the solver support only for the pose, never to grant a jump.
		var support: Vector3 = sample.floor_support.normalized()
		if support.y > 0.55 and support.y < 1.0:
			_belly_up = _align_support(_belly_up, support, delta)
			resting = true
	# Unfold more slowly so the normal expansion does not launch the first stride.
	var duration := REST_POSE_TIME if resting else REST_RECOVERY_TIME
	_rest_blend = move_toward(_rest_blend, float(resting), delta / duration)
	var rest_height := 1.0
	if _rest_blend > 0.0:
		rest_height = lerpf(1.0, _slope_rest_height(_belly_up), smoothstep(0.0, 1.0, _rest_blend))
	cage.set_drive(_side, _width, _height, _shear, _belly, 0.0, belly_start, ground_normal, _belly_up, rest_height)
	var pressure := minf(CONFINED_PRESSURE, _configured_pressure) if gap < 1.0 or roof else _configured_pressure
	pressure_coefficient = move_toward(pressure_coefficient, pressure, PRESSURE_CHANGE_RATE * delta)
	if confined or wading:
		_handle_movement(dir, vel, squeeze_speed if squeeze or gap < 1.0 else target_speed, roof)
	_absorb_rebound(vel, delta)


static func _slope_rest_height(normal: Vector3) -> float:
	# Reference heights are spaced at ten-degree intervals, capped at 40 degrees.
	var index := minf(rad_to_deg(normal.angle_to(Vector3.UP)) / 10.0, REST_HEIGHTS.size() - 1)
	var lower := mini(floori(index), REST_HEIGHTS.size() - 2)
	return lerpf(REST_HEIGHTS[lower], REST_HEIGHTS[lower + 1], index - lower)


static func _align_support(up: Vector3, normal: Vector3, delta: float) -> Vector3:
	var weight := 1.0 - exp(-delta / BELLY_ALIGNMENT_TIME)
	# On a long level run the squared length of the rotation axis can
	# underflow. Use the small-angle limit with the same time constant.
	if up.is_equal_approx(normal):
		return up.lerp(normal, weight).normalized()
	return up.slerp(normal, weight).normalized()


func _low_obstacle_ahead(dir: Vector3) -> bool:
	var floor_point: Vector3 = _ground_hit.position
	var start := floor_point + Vector3.UP * SKIN
	var query := PhysicsRayQueryParameters3D.create(start, start + dir * _rest_diameter * 0.60,
			collision_mask, [get_physics_rid()])
	var space := get_world_3d().direct_space_state
	var face := space.intersect_ray(query)
	if face.is_empty() or not face.collider is StaticBody3D or absf(face.normal.y) > 0.2:
		return false
	query.to = face.position + dir * SKIN
	query.from = query.to + Vector3.UP * LOW_OBSTACLE_HEIGHT
	var top := space.intersect_ray(query)
	return not top.is_empty() and top.rid == face.rid and top.normal.y > 0.9 \
			and top.position.y - floor_point.y <= LOW_OBSTACLE_HEIGHT + 0.0001


func _drive_stairs(dir: Vector3, vel: Vector3, delta: float) -> void:
	# Limit traction to the support plane, including braking against downhill drift.
	var normal: Vector3 = _ground_hit.normal
	var target := dir.slide(normal).normalized() * minf(1.5, target_speed)
	var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	var change := target - (vel + Vector3.DOWN * gravity * delta).slide(normal)
	# Dissipate residual bounce as the loaded belly relaxes after release.
	if dir.is_zero_approx():
		change -= normal * maxf(vel.dot(normal), 0.0)
	apply_central_impulse(change.limit_length(accel * delta) * total_mass)


func _swim_stroke(moving: bool, delta: float) -> float:
	_swim_effort = move_toward(_swim_effort, float(moving), 5.0 * delta)
	if _swim_effort == 0.0:
		_swim_phase = 0.0
		return 0.0
	# Enter late in recovery so the belly reaches forward before the first kick.
	_swim_phase = fmod(_swim_phase + SWIM_HZ * delta, 1.0)
	var t := fposmod(_swim_phase - 0.15, 1.0)
	var kick := smoothstep(0.0, KICK_FRACTION, t)
	var recover := smoothstep(KICK_FRACTION, 1.0, t)
	return 0.44 * _swim_effort * (2.0 * (kick - recover) - 1.0)


func _catch_water(forward: Vector3, level: float, current: Vector3, delta: float) -> void:
	# Only submerged points sweeping back relative to the water generate thrust.
	var normal := (forward - Vector3.UP * 0.58).normalized()
	var mass := total_mass / _points.size()
	var paddle_speed := 0.0
	var push := 0.0
	for i in _points.size():
		var depth := minf(level, _center.y) - _points[i].y
		if depth <= 0.0:
			continue
		var velocity := (_points[i] - _prev_points[i]) / delta - current
		paddle_speed = maxf(paddle_speed, absf(velocity.dot(forward)))
		var speed := maxf(0.0, -velocity.dot(normal))
		var drag := 58.0 * _areas[i] * smoothstep(0.0, 0.26, depth) * speed * _swim_effort
		# Limit the reaction as the sweep speeds up.
		var force := drag * speed / (1.0 + 0.33 * drag * delta / mass)
		apply_force(i, normal * force)
		push += force
	motion_sample.paddle_speed = paddle_speed
	motion_sample.swim_push = push / total_mass


func _side_gap(dir: Vector3) -> float:
	var forward := _side.cross(Vector3.UP)
	if forward.dot(dir) < 0.0:
		forward = -forward
	var space := get_world_3d().direct_space_state
	var gap := 1.0
	# Look ahead of the leading edge. Keep the rear probe within the tail
	# so the cage can round out once it clears the passage, even at rest.
	var lead := 0.7 if dir.is_zero_approx() else 1.0
	for offset in [-0.7, 0.0, lead]:
		var at: Vector3 = _center + forward * offset * _rest_diameter
		var width := 0.0
		for side: Vector3 in [_side, -_side]:
			var ray := PhysicsRayQueryParameters3D.create(at, at + side * _rest_diameter * 0.6,
					collision_mask, [get_physics_rid()])
			var hit := space.intersect_ray(ray)
			if hit.is_empty() or not hit.collider is StaticBody3D or hit.normal.dot(side) > -0.8:
				width = INF
				break
			width += at.distance_to(hit.position)
		gap = minf(gap, (width - 2.0 * SKIN) / _rest_diameter)
	return maxf(0.3, gap)
