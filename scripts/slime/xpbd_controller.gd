extends "res://scripts/slime/slime_controller.gd"
## Motion input changes the stress-free dimensions of the tetrahedral body.
## The solver owns the actual surface, contact patch and reaction forces.

signal pounced

const SKIN := 0.029
const FACE_TURN_RATE := TAU * 2.0
const STRIDE_TURN_TIME := 0.06
const SWAY_STIFFNESS := 15500.0
const CORNER_DAMPING := 0.19
const CORNER_RELEASE_RATE := 1.5
const BELLY_ALIGNMENT_TIME := 0.05
const GROUND_COMPLIANCE := 0.8
const GROUND_YIELD_LIMIT := 0.11
const GROUND_YIELD_TIME := 0.28
const WALK_YIELD := 0.08
const GROUND_RELEASE_RATE := 0.45
const REST_POSE_TIME := 0.40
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
# Measured dry walking cruise (m/s) at 20-point volume intervals, divided
# by the project speed multiplier. The soft contact response is non-linear.
const WALK_CRUISE := [1.305, 1.577, 1.475, 1.312, 1.186, 1.084, 1.087, 1.264, 1.182]
const POUNCE_SHEAR := 0.20
const POUNCE_COMPRESSION := 0.023
const LOW_OBSTACLE_HEIGHT := 0.10
const STEP_EXTENSION := 0.21
const STEP_SPEED := 2.4

@export_group("Charged Jump")
@export_range(0.05, 3.0, 0.01, "suffix:s") var jump_charge_time := 0.65
@export_range(0.25, 4.0, 0.05) var jump_charge_exponent := 2.0
@export_range(0.0, 0.25, 0.005, "suffix:m") var jump_support_margin := 0.06
@export_range(0.0, 3.0, 0.05, "suffix:m/s") var jump_max_rising_speed := 0.8

var motion_input := preload("res://scripts/slime/motion_input.gd").new():
	set(source):
		if source != motion_input:
			cancel_jump_charge()
			motion_input = source
var face_yaw := 0.0
var guarding := false
var guard_facing := Vector3.ZERO
var _brace := 0.0
var _guard_impact := 0.0
var motion_sample: Dictionary = {}
var _last_step := -1
var _side := Vector3.RIGHT
var _belly_up := Vector3.UP
var _run_ramp_normal := Vector3.ZERO
var _rest_blend := 0.0
var _width := 1.0
var _height := 1.0
var _phase := 0.0
var _stride := 0.0
var _stride_load := 1.0
var _last_travel := Vector3.ZERO
var _corner_load := 0.0
var sway_frequency_scale := 1.0
var belly_load := 0.0
var ground_motion := {"start": 1.0, "turn": 1.0, "brake": 1.0, "speed": 1.0}
var stride_size := 0.0
var short_stride := 0.0
var _sway := Vector3.ZERO
var _sway_speed := Vector3.ZERO
var _effort := 0.0
var _shear := 0.0
var _belly := 0.0
var _swim_phase := 0.0
var _swim_effort := 0.0
var last_jump_frame := -1000
var _jump_load := 0.0
var _takeoff_y := 0.0
var _takeoff_xz := Vector3.ZERO
var _run_up := false
var _adjust_launch := false
var _steering := false
var _launch_dir := Vector3.ZERO
var _rider_load := 0.0
var _rider_tick := -1
var _rider_squash := 0.0
var _ground_yield := 0.0
var _jump_charging := false
var _jump_charge := 0.0
var _push_time := -1.0
var _extension := 0.0
var _support_wait := 0.0
var _jump_queued := false
var _creep_correction := 0.0
var _pounce_held := false
var _pounce_aim := Vector3.ZERO
var _push_direction := Vector3.ZERO
var _stepping_over := false

@onready var _jump_sound: AudioStreamPlayer3D = $JumpSound


## Spread the contact reaction without multiplying it by the mesh resolution.
func support_rider(at: Vector3, radius: float, reaction: Vector3) -> void:
	_sample_points()
	var reach := maxf(radius * 1.45, _rest_diameter * 0.29)
	var weights := PackedFloat32Array()
	weights.resize(_points.size())
	var total := 0.0
	for i in _points.size():
		var d := _points[i].distance_squared_to(at) / (reach * reach)
		if d < 1.0:
			weights[i] = (1.0 - d) * (1.0 - d)
			total += weights[i]
	if total <= 0.0:
		return
	for i in weights.size():
		if weights[i] > 0.0:
			apply_force(i, reaction * (weights[i] / total))
	_rider_tick = Engine.get_physics_frames()
	_rider_load = maxf(0.0, -reaction.y) / (total_mass * GRAVITY)


func absorb_strike(incoming: Vector3) -> void:
	guard_facing = -incoming.slide(Vector3.UP).normalized()
	_guard_impact = 0.13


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


func pounce_charge_fraction() -> float:
	return jump_charge_fraction() if _pounce_held else 0.0


## The lightweight ground motor has no solver history for these interactions.
func can_release_ground_body() -> bool:
	return _initialized and _on_ground and _was_on_ground and not touches_water() \
			and not _launch_pending and _absorb_left <= 0.0 and _guard_impact <= 0.0 \
			and not _jump_queued and not _jump_charging and _push_time < 0.0 and _pounce_aim.is_zero_approx() \
			and not guarding and not _stepping_over and not motion_input.crawl and _width >= 0.9 \
			and Engine.get_physics_frames() - _rider_tick > 1 and not _under_low_roof()


func cancel_jump_charge() -> void:
	_pounce_held = false
	_pounce_aim = Vector3.ZERO
	_jump_charging = false
	_jump_charge = 0.0
	_support_wait = 0.0
	_jump_queued = false


func aim_pounce(forward: Vector3, held: bool) -> void:
	if _pounce_aim.is_zero_approx():
		if not held or _jump_charging or _jump_queued or _push_time >= 0.0:
			return
		# A stride can momentarily lift the belly. Only load once support returns.
		if _stride <= 0.0 and not _has_jump_support():
			return
		_jump_queued = true
		_support_wait = motion_tuning.jump_input_buffer if _stride > 0.0 else motion_tuning.pounce_buffer
	_pounce_held = held
	_pounce_aim = forward


func cancel_pounce() -> void:
	if not _pounce_aim.is_zero_approx():
		cancel_jump_charge()


func _launch_jump() -> void:
	last_jump_frame = Engine.get_physics_frames()
	_push_direction = Vector3.ZERO
	if not _pounce_aim.is_zero_approx():
		_push_direction = motion_input.direction
		if _push_direction.is_zero_approx():
			_push_direction = _pounce_aim
		# Redirect the loaded jump along the ground. Only the supported
		# release adds traction, never the airborne recovery.
		# Scale launch energy, leaving floor friction and carried mass in control of travel.
		var scale_speed := sqrt(float(ground_motion.get("pounce_range", 1.0)))
		var kick := lerpf(motion_tuning.pounce_tap, motion_tuning.pounce_full, _jump_load) * scale_speed
		var speed := _velocity.dot(_push_direction)
		var gain := clampf(motion_tuning.pounce_full * scale_speed - speed, 0.0, kick)
		var impulse := _limit_wall_push(_push_direction * gain) if gain > 0.0 else Vector3.ZERO
		apply_central_impulse(impulse * (total_mass - _cargo_mass))
		# A shallower preload keeps the stroke low and reduces friction loss.
		_jump_load *= 0.55
		pounced.emit()
	cancel_jump_charge()
	_stepping_over = false
	_absorb_left = 0.0
	_play_sound(_jump_sound, _jump_load)
	# A tap starts from rest, so it needs a longer reach than a loaded spring.
	_extension = lerpf(TAP_EXTENSION, FULL_EXTENSION, _jump_load)
	if not _push_direction.is_zero_approx():
		# Keep taps low. A loaded stroke needs clearance for the rebound
		# before the belly meets the floor and loses horizontal momentum.
		_extension *= 0.5 + 1.5 * _jump_load
	_push_time = 0.0
	_jump_restitution = 0.5 * motion_tuning.landing_bounce
	_adjust_launch = _push_direction.is_zero_approx() and ground_motion.has("charge") and not touches_water()
	_steering = false
	if _adjust_launch:
		_takeoff_xz = _center.slide(Vector3.UP)
		_launch_dir = motion_input.direction if _run_up else Vector3.ZERO
		_jump_restitution = minf(1.0, clampf(0.5 - 0.35 * stride_size, 0.15, 0.85) * motion_tuning.landing_bounce)


func _jump_flight(vel: Vector3, dir: Vector3, delta: float) -> void:
	if _adjust_launch and _push_time >= PUSH_TIME + 0.033 + 0.033 * belly_load:
		# Correct the remaining rise once, after the belly has delivered its stroke.
		_adjust_launch = false
		var load := smoothstep(0.05, 1.0, _jump_load)
		var height := lerpf(motion_tuning.tap_height, motion_tuning.jump_height * float(ground_motion.height), load)
		var rise := maxf(0.0, _takeoff_y + height - _center.y)
		var up := sqrt(2.0 * GRAVITY * rise) + 0.5 * GRAVITY * delta
		var correction := Vector3.UP * (up - vel.y)
		if _run_up and not _launch_dir.is_zero_approx() and load > 0.0:
			var flight := (up + sqrt(2.0 * GRAVITY * height)) / GRAVITY
			var travelled := (_center - _takeoff_xz).dot(_launch_dir)
			var speed := (0.43 * float(ground_motion.distance) - travelled) / flight
			correction += _launch_dir * (speed - vel.dot(_launch_dir)) * load
		apply_central_impulse(correction * (total_mass - _cargo_mass))
		_steering = true
	if _steering:
		if _on_ground and vel.y <= 0.0:
			_steering = false
		elif not dir.is_zero_approx() and not dir.is_equal_approx(_launch_dir):
			_launch_dir = Vector3.ZERO
			var change := dir * target_speed - vel.slide(Vector3.UP)
			apply_central_impulse(change.limit_length(motion_tuning.air_steering * ground_motion.air * delta) * (total_mass - _cargo_mass))


func _handle_jump(vertical_speed: float, delta: float) -> bool:
	if motion_input.jump_pressed and _pounce_aim.is_zero_approx():
		_run_up = _stride > 0.0 and motion_input.roll
		# A full running hop can stay airborne longer than a walking step.
		_support_wait = motion_tuning.jump_input_buffer
		_jump_load = 0.0
		_jump_queued = true
	if not _jump_charging and not _jump_queued:
		return false

	# Let a running stroke settle. A brief gap pauses charging until contact returns.
	var settling := not _jump_charging and (absf(_shear) > 0.05 or vertical_speed > jump_max_rising_speed)
	if _push_time >= 0.0 or settling or not _has_jump_support():
		if _support_wait > 0.0:
			_support_wait = maxf(0.0, _support_wait - delta)
			return _jump_charging or _stride > 0.0 or _pounce_held
		cancel_jump_charge()
		return false

	if not _jump_charging:
		_takeoff_y = _center.y
		_jump_charge = 0.0
		_jump_load = 0.0
	var held := motion_input.jump_held and not motion_input.jump_released
	if not _pounce_aim.is_zero_approx():
		held = _pounce_held
	if held:
		_jump_charging = true
		_jump_queued = false
		var duration := jump_charge_time
		if not _pounce_aim.is_zero_approx():
			duration = ground_motion.get("pounce_charge", duration)
		elif ground_motion.has("charge"):
			duration *= float(ground_motion.charge) / 0.65
		_jump_charge = minf(_jump_charge + delta / duration, 1.0)
		var fraction := pow(_jump_charge, jump_charge_exponent * 0.5)
		_jump_load = smoothstep(0.0, 1.0, fraction)
		_support_wait = motion_tuning.contact_grace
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

	motion_input.sample(self)
	var dir := motion_input.direction
	var held := motion_input.crawl
	var diving := held and _can_dive(_center)
	var current := _step_water(vel, diving)
	var wet := touches_water()
	var floating := wet and not _on_ground
	if floating:
		cancel_jump_charge()
	var jump_requested := not guarding and not floating and _handle_jump(vel.y, delta)
	if _push_time >= 0.0 and not _push_direction.is_zero_approx():
		dir = _push_direction
	else:
		_push_direction = Vector3.ZERO
	var jumping := _push_time >= 0.0 or jump_requested
	_guard_impact = maxf(0.0, _guard_impact - delta)
	var bracing := guarding or _guard_impact > 0.0
	if not bracing:
		guard_facing = Vector3.ZERO
	_brace = move_toward(_brace, float(guarding), delta * (5.0 if guarding else 12.0))
	var squeeze := crawl_enabled and held and not diving and not jumping
	var partial := (guarding or (partial_squeeze and held)) and not jumping and not diving
	var roof := crawl_enabled and _under_low_roof()
	var moving := not dir.is_zero_approx()
	var facing := guard_facing if bracing and not guard_facing.is_zero_approx() else dir
	if not facing.is_zero_approx():
		face_yaw = rotate_toward(face_yaw, atan2(facing.x, facing.z), FACE_TURN_RATE * delta)
	# Opposing flanks require a different contraction from a low ceiling.
	# Keep the axis while turning or releasing Ctrl inside a passage.
	var can_turn := moving and _width >= 0.9 and not roof
	if can_turn and squeeze:
		_turn_belly(dir, delta, false)
	var gap := 1.0
	if not roof and (squeeze or _width < 0.9):
		gap = _side_gap(dir)
	var width := 1.0
	var height := 1.0
	var confined := gap < 1.0 or roof or squeeze or partial
	if confined or wet or bracing or _stepping_over or not _pounce_aim.is_zero_approx():
		_adjust_launch = false
		_steering = false
	elif _adjust_launch or _steering:
		_jump_flight(vel, dir, delta)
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
		# Unfolding the wider stance supplies part of the step, especially
		# on an upward stroke. Don't add the full extension on top of it.
		_extension -= _ground_yield * lerpf(0.2, 0.96, smoothstep(0.62, 0.74, vel.y))
		_ground_yield = 0.0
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
	var creeping: bool = moving and _pounce_held and _jump_charging and _on_ground \
			and sample.supported and not (confined or wet)
	if not creeping:
		_creep_correction = 0.0
	if can_turn and not squeeze:
		_turn_belly(dir, delta, (stepping or creeping) and not on_stairs and _stride > 0.0,
				motion_tuning.pounce_turn if creeping else (
				ground_motion.turn * motion_tuning.turn_response if stepping and not on_stairs else 1.0))
	var running := stepping and motion_input.roll
	# Keep the same ramp through the airborne part of a running stroke.
	if not running:
		_run_ramp_normal = Vector3.ZERO
	elif _on_ground:
		_run_ramp_normal = _ground_hit.normal if _ground_hit.collider.is_in_group("grip_ramps") else Vector3.ZERO
	_effort = move_toward(_effort, float(running), 3.0 * delta)
	var compression := 0.0
	var belly_start := 0.0
	if not swimming and _swim_effort > 0.0:
		_swim_phase = 0.0
		_swim_effort = 0.0
		_shear = 0.0
	if not (stepping or creeping):
		_phase = TAU * 0.1
		_stride = 0.0
		_shear = move_toward(_shear, 0.0, 4.0 * delta)
	if gap < 1.0:
		width = gap
		height = minf(1.6, 1.0 / sqrt(gap))
	elif bracing and not (roof or squeeze or jumping or swimming or diving) \
			and (_on_ground or _guard_impact > 0.0):
		# Load the belly progressively. Reserve the full-body squash for contact.
		var brace := smoothstep(0.0, 1.0, _brace)
		var impact := smoothstep(0.0, 0.08, _guard_impact)
		compression = lerpf(0.18 * brace, 0.23, impact)
		height = lerpf(1.0 - 0.04 * brace, 0.70, impact)
		width = 1.0 / sqrt(height)
	elif roof or ((squeeze or partial) and _on_ground):
		var strength := 0.24 if partial and not squeeze and not roof else 1.0
		height = lerpf(1.0, 0.41, strength)
		width = lerpf(1.0, 1.22, strength)
	elif jumping:
		var load_fraction := _jump_load
		if _pounce_aim.is_zero_approx() and _push_direction.is_zero_approx():
			load_fraction *= 1.0 - 0.35 * belly_load
		if not _pounce_aim.is_zero_approx():
			load_fraction *= 0.55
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
		if not _push_direction.is_zero_approx():
			# The loaded kick already supplies forward motion. A second belly sweep
			# can fold the floor contact patch during the first few ticks.
			_shear *= 1.0 - smoothstep(0.0, 0.55, _jump_load)
		compression = JUMP_BELLY * load_fraction
		if creeping:
			# Keep the preload while the belly grips and recovers at walking cadence.
			_phase = fmod(_phase + delta * TAU * motion_tuning.stride_hz, TAU)
			_stride = minf(1.0, _stride + delta * 3.5 * motion_tuning.pounce_start)
			var stroke := _stride * _stride_load * minf(1.0, motion_tuning.pounce_walk_percent / 50.0)
			_drive_charge(dir, vel, delta)
			_shear = POUNCE_SHEAR * stroke * sin(_phase)
			compression += POUNCE_COMPRESSION * stroke * cos(_phase + TAU / 6.0)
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
		var cadence: float = 1.0 if on_stairs else ground_motion.speed
		if not on_stairs and stride_size < 0.0:
			cadence += 0.3 * _effort * stride_size * stride_size
		if not on_stairs:
			cadence *= lerpf(motion_tuning.walk_speed, motion_tuning.run_speed, _effort)
		var next_phase := _phase + delta * TAU * motion_tuning.stride_hz * cadence
		if not sample.supported and _phase <= PUSH_PHASE:
			var hold := RUN_REACH_PHASE if running else PUSH_PHASE
			next_phase = maxf(_phase, minf(next_phase, hold))
		elif running and sample.supported and _phase >= PUSH_PHASE:
			# Landing damping must not cancel the next active takeoff.
			_absorb_left = 0.0
		_phase = fmod(next_phase, TAU)
		var start_rate: float = 1.0 if on_stairs else ground_motion.start * motion_tuning.start_response
		_stride = minf(1.0, _stride + delta * 8.5 * start_rate)
		var reach := sin(_phase)
		# Recover lost travel from a shorter belly or a softer contact patch.
		# Running already has a longer stroke; limit its extra reach.
		if not on_stairs:
			var small := pow(maxf(0.0, -stride_size), 2.0)
			var large := maxf(0.0, stride_size)
			reach *= 1.0 + small * lerpf(0.78, 0.68, _effort) + large * lerpf(0.5, 0.18, _effort)
			reach *= (1.0 - 0.5 * short_stride) * motion_tuning.stride_reach
			if sample.supported and not bracing and _belly_up.y > 0.995:
				_assist_stride(dir, vel, delta)
		_shear = -lerpf(0.36, 0.53, _effort) * _stride * reach * _stride_load
		# Shorten the uphill walking stroke. A full forward reach pushes a
		# loaded contact patch downhill before the first backward sweep.
		if not running and not on_stairs:
			var uphill := maxf(0.0, -dir.dot(_belly_up))
			_shear *= maxf(0.5, 1.0 - 2.0 * uphill * uphill)
		compression = lerpf(0.016, 0.078, _effort) * _stride * (1.0 - cos(_phase + TAU / 3.0))
		compression += 0.10 * (1.0 - _stride)
		# A loaded forward reach pushes the body backwards. Shorten the belly
		# as the contact patch grows from 2% to 5% of the surface particles.
		var load_fraction := smoothstep(0.02, 0.05, sample.contact_fraction)
		compression += 0.10 * load_fraction * maxf(0.0, reach)
		# Reduce lift in proportion to the uphill grade so the belly regains traction sooner.
		compression *= 1.0 + minf(0.0, dir.dot(_run_ramp_normal))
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
	if _guard_impact > 0.0 and not (confined or wet or jumping):
		blend = maxf(blend, 6.0 * delta)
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
	# The active cage yields slightly under a supported rider. Relax when
	# contact stops, including meals, form changes and interrupted visits.
	var load := _rider_load if Engine.get_physics_frames() - _rider_tick <= 1 else 0.0
	var yield_height := minf(0.10, load * 0.12)
	_rider_squash = move_toward(_rider_squash, yield_height, delta * 0.72)
	# Keep the standing compression through the low pounce stroke. Unfolding it
	# during push-off adds vertical drive and loses forward speed to floor friction.
	if running or (jumping and _push_time >= 0.0 and _push_direction.is_zero_approx()):
		_ground_yield = move_toward(_ground_yield, 0.0, delta * GROUND_RELEASE_RATE)
	elif not jumping:
		var supported: bool = sample.supported and not (confined or wet or on_stairs or bracing)
		_update_ground_yield(supported, moving, delta)
	# Redirect large resting bodies' compression to the lower slices. The native
	# belly drive widens each slice in proportion to its depth, leaving the crown free.
	var lower := _ground_yield * belly_load
	var compression_scale := (1.0 - _rider_squash) * (1.0 - (_ground_yield - lower))
	var belly := _belly + minf(lower, maxf(0.0, 0.30 - _belly))
	cage.set_drive(_side, _width / sqrt(compression_scale), _height * compression_scale,
			_shear, belly, 0.0, belly_start, ground_normal, _belly_up, rest_height)
	if not (moving or wet or confined or jumping or bracing or on_stairs) and not motion_sample.is_empty():
		_adjust_braking(vel, delta)
	var pressure := minf(CONFINED_PRESSURE, _configured_pressure) if gap < 1.0 or roof else _configured_pressure
	pressure_coefficient = move_toward(pressure_coefficient, pressure, PRESSURE_CHANGE_RATE * delta)
	if confined or wading:
		var speed := squeeze_speed if squeeze or gap < 1.0 else target_speed
		_handle_movement(dir, vel, speed * motion_tuning.guard_speed if guarding else speed, roof)
	_absorb_rebound(vel, delta)
	_sway_gel(dir, vel, delta, not (confined or wet or jumping or on_stairs or bracing))


func _drive_charge(dir: Vector3, velocity: Vector3, delta: float) -> void:
	# Dry level cruise reference in m/s. Compensate for contact losses without
	# storing a burst of speed when pressing against a wall.
	var sample := (stride_size + 1.0) * 4.0
	var index := mini(floori(sample), WALK_CRUISE.size() - 2)
	var walk := lerpf(WALK_CRUISE[index], WALK_CRUISE[index + 1], sample - index)
	walk *= motion_tuning.walk_speed * ground_motion.speed * motion_tuning.stride_hz / 3.0
	var target := walk * motion_tuning.pounce_walk_percent * 0.01 * _stride * _stride_load
	var error := target - velocity.dot(dir)
	_creep_correction = clampf(_creep_correction + error * delta * 8.0, -0.2, 0.2)
	var push := clampf(error + _creep_correction, -12.0 * delta, 12.0 * delta)
	apply_central_impulse(_limit_wall_push(dir * push) * (total_mass - _cargo_mass))


func _assist_stride(dir: Vector3, velocity: Vector3, delta: float) -> void:
	# Limit traction to the portion of the stroke lost to a very short or soft belly.
	var effort := _effort * _effort if stride_size > 0.0 else _effort
	var strength := maxf(short_stride, absf(stride_size) * effort * 0.2)
	if strength <= 0.0:
		return
	var speed_limit: float = target_speed * ground_motion.speed * lerpf(0.55, 0.92, _effort)
	var room := speed_limit - velocity.dot(dir)
	if room > 0.0:
		var push := minf(room, 12.0 * strength * delta * _stride * _stride_load)
		apply_central_impulse(_limit_wall_push(dir * push) * (total_mass - _cargo_mass))


func _adjust_braking(velocity: Vector3, delta: float) -> void:
	if ground_motion.brake * motion_tuning.braking == 1.0 or not motion_sample.supported or _belly_up.y < 0.995:
		return
	var travel := velocity.slide(Vector3.UP)
	var speed := travel.length()
	if speed < 0.05:
		return
	# Small bodies actively brake on contact. Large ones retain part of the
	# momentum just lost to friction. Never reverse or launch from rest.
	var direction := travel / speed
	var loss := maxf(0.0, -direction.dot(motion_sample.floor_friction)) * delta
	if ground_motion.brake * motion_tuning.braking > 1.0:
		loss = maxf(loss, movement_brake_accel * delta * (total_mass - _cargo_mass))
	var correction := minf(loss, total_mass * speed) * (1.0 - float(ground_motion.brake) * motion_tuning.braking)
	apply_central_impulse(direction * correction)


func _update_ground_yield(supported: bool, moving: bool, delta: float) -> void:
	var target := 0.0
	if supported and _rest_diameter > 0.0:
		if moving:
			# Water spreads through a stride. Firmer gel needs its full reach
			# on approach as well as in the turn, before corner load builds.
			if get_meta(&"surface_material", &"gel") == &"water":
				target = WALK_YIELD
		else:
			# Follow part of the measured compression. Widening both horizontal
			# axes in set_drive preserves the target volume.
			var span := body_extent(Vector3.UP) + _center.y - _lowest_point.y
			var strain := maxf(0.0, 1.0 - span / _rest_diameter)
			target = minf(GROUND_YIELD_LIMIT, GROUND_COMPLIANCE * strain) + belly_load * 0.10
		# Hand over to the existing slope pose by its first ten-degree sample.
		target *= smoothstep(cos(deg_to_rad(10.0)), 1.0, _belly_up.y)
	_ground_yield = lerpf(_ground_yield, target, 1.0 - exp(-delta / GROUND_YIELD_TIME))
	if is_zero_approx(_ground_yield):
		_ground_yield = 0.0


func _sway_gel(dir: Vector3, vel: Vector3, delta: float, enabled: bool) -> void:
	if not enabled or _rest_diameter <= 0.0:
		_corner_load = 0.0
		_last_travel = Vector3.ZERO
		_sway = Vector3.ZERO
		_sway_speed = Vector3.ZERO
		return
	var travel := vel.slide(Vector3.UP)
	var lost := _last_travel - travel
	# Only excite the mode when braking or turning, not on each straight stride.
	var speed := _last_travel.length()
	_corner_load = move_toward(_corner_load, 0.0, CORNER_RELEASE_RATE * delta)
	if speed > 0.35 and _last_travel.dot(dir) < speed * 0.96 and _last_travel.dot(lost) > 0.0:
		# Hold the lateral part of the turn through the first recoil. A straight
		# stop or reversal has no cross component, even at full speed.
		var lateral := absf(_last_travel.cross(dir).y) / speed
		_corner_load = maxf(_corner_load, smoothstep(0.1, 1.0, lateral))
		_sway_speed += lost.limit_length(24.0 * delta)
	_last_travel = travel if not dir.is_zero_approx() or speed > 0.35 else Vector3.ZERO
	var damping := lerpf(motion_tuning.sway_damping, CORNER_DAMPING, _corner_load)
	var omega := motion_tuning.sway_omega * sway_frequency_scale
	_sway_speed -= (_sway * omega + 2.0 * damping * _sway_speed) * omega * delta
	_sway += _sway_speed * delta
	if _sway.length_squared() < 0.000001:
		return
	var shear := (_sway / _rest_diameter).limit_length(0.08)
	_apply_sway(shear * (1.0 + motion_tuning.corner_shear_gain * _corner_load))


func _apply_sway(shear: Vector3) -> void:
	var inv_radius := 2.0 / _rest_diameter
	# Fade out above the contact patch so the belly remains free to grip.
	var center := Vector3.ZERO
	var weight := 0.0
	for point in _points:
		var r := (point - _center) * inv_radius
		var w := smoothstep(-0.6, 0.05, r.y)
		center += r * w
		weight += w
	if weight <= 0.0:
		return
	center /= weight
	# Symmetric shear about the weighted center. The two first moments
	# contribute opposite torques even when the shell is asymmetric.
	var vertical := Vector3.ZERO
	var lateral := Vector3.ZERO
	for point in _points:
		var r := (point - _center) * inv_radius
		var w := smoothstep(-0.6, 0.05, r.y)
		r -= center
		vertical += r * (r.y * w)
		lateral += r * (r.dot(shear) * w)
	var gain := SWAY_STIFFNESS * total_mass * _rest_diameter / (weight * weight)
	for i in _points.size():
		var r := (_points[i] - _center) * inv_radius
		var w := smoothstep(-0.6, 0.05, r.y)
		r -= center
		if w > 0.0:
			apply_force(i, (lateral * r.y + vertical * r.dot(shear)) * (gain * w))


func _turn_belly(dir: Vector3, delta: float, mid_stride: bool, response := 1.0) -> void:
	var side := Vector3.UP.cross(dir).normalized()
	if mid_stride:
		# Blend the stroke vector, including its length. Opposite inputs unload
		# through zero instead of sweeping a loaded belly sideways.
		var weight := 1.0 - exp(-delta * response / STRIDE_TURN_TIME)
		var stroke := (_side * _stride_load).lerp(side, weight)
		_stride_load = stroke.length()
		if not stroke.is_zero_approx():
			_side = stroke / _stride_load
		return
	_stride_load = 1.0
	# Reversing a loaded stroke in one tick can invert the belly tetrahedra.
	if absf(_shear) > 0.001:
		var turn := _side.signed_angle_to(side, Vector3.UP)
		var limit := FACE_TURN_RATE * delta
		side = _side.rotated(Vector3.UP, clampf(turn, -limit, limit))
	_side = side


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
	_swim_phase = fmod(_swim_phase + SWIM_HZ * motion_tuning.swim_speed * delta, 1.0)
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
