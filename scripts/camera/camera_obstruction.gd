extends RefCounted
## Resolve one requested eye position. No input ownership, camera writes or scene references.
## The follow camera keeps the aim and supplies the last visible transform.

const Settings := preload("res://scripts/camera/slime_camera.gd")
const Queries := preload("res://scripts/activity/physics_batch.gd")
const COLLISION_MARGIN := 0.18
const CLOSE_DISTANCE := 1.55
const BODY_CLEARANCE := 1.15
const FRAME_RADIUS := 0.46
const MAX_CRAWL_PITCH := PI * 0.38
const SIDE_VIEW_DOT := 0.6

var _settings: Settings
var focus_shift := Vector3.ZERO
var constrained_turn := false
var under_lintel: bool:
	get: return is_finite(_roof_pitch)
var _eye := Transform3D.IDENTITY
var _last_center := Vector3.INF
var _motion := Vector3.ZERO
var _opening_time := 0.0
var _roof_pitch := INF
var clearance := INF
var _previous_turn := 0.0
var _probe := PhysicsShapeQueryParameters3D.new()
var _buffer := PhysicsShapeQueryParameters3D.new()


func _init(settings: Settings) -> void:
	_settings = settings
	var sphere := SphereShape3D.new()
	sphere.radius = COLLISION_MARGIN
	_probe.shape = sphere
	var wide := SphereShape3D.new()
	wide.radius = COLLISION_MARGIN * 2.0
	_buffer.shape = wide


func reset() -> void:
	clearance = INF
	constrained_turn = false
	_roof_pitch = INF
	_opening_time = 0.0
	_previous_turn = 0.0
	_last_center = Vector3.INF


func resolve(view: Camera3D, pivot: Vector3, desired: Vector3, rid: RID, delta: float,
		orbit: Basis, centered: bool, water_body: Node3D, crawl_pressed: bool,
		manual: Vector2, on_camera_ramp: bool) -> Vector3:
	_eye = view.global_transform
	focus_shift = Vector3.ZERO
	_motion = pivot - _last_center
	var continuous := _motion.length_squared() < 0.25
	if not continuous:
		reset()
	_last_center = pivot
	# Return from a low ceiling along the orbit, checking each new sightline.
	if is_finite(_roof_pitch):
		var wanted := desired - pivot
		var pitch := wanted.angle_to(wanted.slide(Vector3.UP))
		_roof_pitch += _settings.close_turn_rate * delta
		if not centered or water_body != null or wanted.y <= 0.0 or _roof_pitch >= pitch:
			_roof_pitch = INF
		else:
			var back := wanted.slide(Vector3.UP).normalized()
			desired = pivot + (back * cos(_roof_pitch) + Vector3.UP * sin(_roof_pitch)) * wanted.length()
	var query := PhysicsRayQueryParameters3D.create(pivot, desired, PhysicsLayers.CAMERA_BLOCKER, [rid])
	var space := view.get_world_3d().direct_space_state
	var hit := space.intersect_ray(query)
	if not hit.is_empty() and desired.y < pivot.y and hit.normal.y > 0.7:
		var floor_plane := Plane(hit.normal, hit.position)
		if PhysicsServer3D.body_get_collision_layer(hit.rid) == PhysicsLayers.CAMERA_BLOCKER:
			# A camera-only stair ramp sits above the walking grade. Clear
			# the turn buffer vertically without shifting the requested yaw.
			var flat := (desired - pivot).slide(Vector3.UP)
			desired = pivot + flat.normalized() * maxf(flat.length(), CLOSE_DISTANCE)
			desired.y += (2.0 * COLLISION_MARGIN - floor_plane.distance_to(desired)) / floor_plane.normal.y
		else:
			desired = floor_plane.project(desired) + hit.normal * COLLISION_MARGIN
		query.to = desired
		hit = space.intersect_ray(query)

	# Cast along the actual line of sight, including a margin at grazing corners.
	# A ray still covers initial overlaps ignored by shape motion in tight gaps.
	_probe.transform = Transform3D(Basis.IDENTITY, pivot)
	_probe.exclude = query.exclude
	_probe.collision_mask = PhysicsLayers.CAMERA_BLOCKER
	var arm := desired - pivot
	var limit := _reachable(space, arm, hit)
	# A low ceiling can leave the whole orbit available just below the lintel.
	if centered and water_body == null and arm.y > 0.0 and limit < arm.length():
		var lower := _under_lintel(space, query, arm, limit)
		if lower != arm:
			arm = lower
			desired = pivot + arm
			limit = arm.length()

	# The elevated buffer forecasts a turn. A grazing roof alone cannot
	# force the eye inward when its actual path is clear.
	_buffer.transform = Transform3D(Basis.IDENTITY, pivot + Vector3.UP * COLLISION_MARGIN * 2.0)
	_buffer.exclude = query.exclude
	_buffer.collision_mask = PhysicsLayers.CAMERA_BLOCKER
	# Mouse events can arrive every other physics tick. Average only the
	# forecast so a gap does not extend the arm back toward the same post.
	var forecast_turn := (manual.x + _previous_turn) * 0.5
	_previous_turn = manual.x
	var turning := continuous and not is_zero_approx(forecast_turn) and not crawl_pressed
	var steering := turning and centered and not constrained_turn
	if steering:
		query.to = pivot + Vector3.UP * arm.length()
		steering = space.intersect_ray(query).is_empty()
	if steering:
		var forecast := _turn_clearance(space, arm, forecast_turn, delta)
		var nearest := _eye.origin.distance_to(pivot) - _settings.retract_speed * delta
		limit = minf(limit, maxf(nearest, forecast))
	# When the orbit must retract, sweep from the last safe eye for the
	# rest of this turn. Keep direct input for an already short arm.
	var retracting := (limit < arm.length() or under_lintel) and _eye.origin.distance_to(pivot) >= CLOSE_DISTANCE
	constrained_turn = turning and water_body == null and not on_camera_ramp \
			and (not centered or constrained_turn or retracting)
	if constrained_turn:
		manual = Vector2.ZERO
		steering = false
	var returning := is_finite(clearance)
	_update_clearance(limit, delta, steering)
	var clear := clearance >= arm.length()
	var water := water_body != null and arm.y > 0.0
	var crawling := water and (crawl_pressed or returning)
	var low := false
	var slot := Vector3.ZERO
	if crawling:
		var axis := _crawl_axis()
		low = _low_opening(space, query, axis.cross(Vector3.UP))
		if low:
			# Lower the arm before swinging it through the aperture.
			slot = _eye.basis.x if _eye.basis.z.y > 0.06 else axis
		else:
			slot = _slot_normal(space, query, axis)
	if clear and not returning and slot == Vector3.ZERO:
		clearance = INF
		return desired
	# A clear ray may precede the eye by several frames. Keep sweeping
	# until the actual eye catches up, including after a slide along a jamb.
	var reach := arm if clear else arm.normalized() * clearance
	# Keep the requested pitch while the shorter arm still clears the body.
	if clearance < BODY_CLEARANCE and arm.y > 0.0:
		reach = _landing_view(space, query, arm, reach)
	if crawling:
		reach = _squeeze_view(space, query, limit, reach, low, delta, slot, water_body, orbit, view, crawl_pressed)
	# A manual orbit already has a safe radius. Keep its angular input
	# independent from the linear travel budget used for automatic corrections.
	if steering and not crawling and clearance >= CLOSE_DISTANCE \
			and _eye.origin.distance_to(pivot) >= CLOSE_DISTANCE:
		if clear:
			clearance = INF
		return pivot + reach
	var recovering := returning and water
	if continuous and manual != Vector2.ZERO:
		_apply_manual_turn(pivot - _motion, reach, manual)
	if continuous and (minf(reach.length(), _eye.origin.distance_to(pivot)) < 2.4 or recovering):
		reach = _turn_arm(space, query, reach, delta, manual.x != 0.0)
	return _resolve_travel(space, query, reach, arm, clear, continuous, delta, manual != Vector2.ZERO)


# A shorter arm must be honoured immediately. Allow a brief opening to
# pass without chasing it, then ease back under the existing speed cap.
func _update_clearance(limit: float, delta: float, steering: bool) -> void:
	if limit <= clearance:
		clearance = limit
		_opening_time = 0.0
		return
	_opening_time += delta
	if not steering and _opening_time < _settings.recovery_delay:
		return
	var speed := _settings.return_speed
	if not steering:
		# Bound acceleration at both ends while still reaching the requested radius.
		var acceleration := _settings.return_speed / _settings.recovery_ramp
		var braking_speed := sqrt(2.0 * acceleration * (limit - clearance))
		speed = minf(speed, minf(acceleration * (_opening_time - _settings.recovery_delay), braking_speed))
	clearance = move_toward(clearance, limit, speed * delta)


func _under_lintel(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		arm: Vector3, limit: float) -> Vector3:
	var flat := Vector3(arm.x, 0, arm.z)
	if flat.is_zero_approx():
		return arm
	# Check for a roof at the obstruction rather than ducking under a railing.
	var pivot := query.from
	query.from = pivot + flat * (limit / arm.length())
	query.to = query.from + Vector3.UP * (arm.y + COLLISION_MARGIN * 2.0)
	var roof := space.intersect_ray(query)
	query.from = pivot
	if roof.is_empty() or roof.normal.y > -0.7:
		return arm
	var lower := flat.normalized() * arm.length()
	query.to = pivot + lower
	if _reachable(space, lower, space.intersect_ray(query)) < lower.length():
		return arm
	# Retain as much of the original pitch as the real lens can fit.
	var upper := arm
	for i in 5:
		var candidate := lower.slerp(upper, 0.5)
		query.to = pivot + candidate
		if _reachable(space, candidate, space.intersect_ray(query)) >= candidate.length():
			lower = candidate
		else:
			upper = candidate
	_roof_pitch = flat.angle_to(lower)
	return lower


func _early_limit(space: PhysicsDirectSpaceState3D, arm: Vector3) -> float:
	_buffer.motion = arm
	var early := space.cast_motion(_buffer)[0] * arm.length()
	return maxf(1.05, early + COLLISION_MARGIN)


# Budget radial travel before the orbit reaches a post. Sample the wider
# sweep along the requested arc. The current sightline still sets the hard limit.
func _turn_clearance(space: PhysicsDirectSpaceState3D, arm: Vector3, turn: float,
		delta: float) -> float:
	var limit := arm.length()
	var step := _settings.retract_speed * delta
	for ticks in [3, 6, 9, 12]:
		var travel: float = (ticks - 3) * step
		if travel + BODY_CLEARANCE >= limit or absf(turn) * ticks > PI * 0.5:
			break
		var future := arm.rotated(Vector3.UP, turn * ticks)
		limit = minf(limit, _early_limit(space, future) + travel)
	return limit


func _resolve_travel(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		reach: Vector3, arm: Vector3, clear: bool, continuous: bool, delta: float, manual_turn: bool) -> Vector3:
	var pivot := query.from
	var result := pivot + reach
	# When the orbit brushes an edge, retract along the last clear sightline.
	# Discard this easing immediately on a warp or if the body moves behind cover.
	var step := _settings.retract_speed * delta
	if continuous and _eye.origin.distance_to(result) > step:
		var previous := _eye.origin - pivot
		var arc := previous.angle_to(reach) * maxf(previous.length(), reach.length())
		var travel := Vector2(arc, previous.length() - reach.length()).length()
		var next := previous.slerp(reach, minf(1.0, step / travel))
		# A jamb can cut off the old sightline before the new orbit is clear.
		# Spend the step retracting while there is still room to turn.
		_buffer.transform = _probe.transform
		_buffer.motion = previous
		if previous.length() > CLOSE_DISTANCE and space.cast_motion(_buffer)[0] < 1.0:
			next = previous.limit_length(maxf(BODY_CLEARANCE, previous.length() - step))
		query.to = pivot + next
		var available := _reachable(space, next, space.intersect_ray(query))
		if available >= next.length():
			return query.to
		# After a manual turn the old radius can already be behind a wall.
		# Retract on the new sightline instead of sliding back against input.
		if manual_turn:
			return pivot + next.limit_length(available) if available >= BODY_CLEARANCE else result
		return pivot + _slide_view(space, query, previous, reach, step)
	if clear and reach.is_equal_approx(arm):
		clearance = INF
	return result


# Use actual travel to find the opening even when the player is looking
# sideways. Only the camera arm changes direction, never the movement basis.
func _crawl_axis() -> Vector3:
	var motion := _motion
	motion.y = 0.0
	# Ignore small deformations at rest and discontinuities on arrival.
	if motion.length_squared() <= 0.00001 or motion.length_squared() >= 0.25:
		return _eye.basis.x
	var axis := motion.normalized().cross(Vector3.UP)
	return -axis if axis.dot(_eye.basis.x) < -SIDE_VIEW_DOT else axis


# The leading edge can pass under a wall before the centre-to-eye ray sees it.
func _low_opening(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		back: Vector3) -> bool:
	var pivot := query.from
	var above := pivot + Vector3.UP * BODY_CLEARANCE * 0.5
	query.to = above
	if not space.intersect_ray(query).is_empty():
		return true
	# Test both the leading edge of the body and the path back to the eye.
	# A lintel can remain between them well after the centre has crossed it.
	var span := back * (CLOSE_DISTANCE + COLLISION_MARGIN)
	for offset: Vector3 in [-span, span]:
		query.to = pivot + offset
		if not space.intersect_ray(query).is_empty():
			continue
		query.from = above
		query.to = above + offset
		var low := not space.intersect_ray(query).is_empty()
		query.from = pivot
		if low:
			return true
	return false


# A side slit has two opposing faces within the body diameter. Look for
# them at the centre and at either end of the arm. Keep the current side
# unless a grazing view would send the eye through a jamb.
func _slot_normal(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		across: Vector3) -> Vector3:
	var pivot := query.from
	var along := across.cross(Vector3.UP) * (CLOSE_DISTANCE - COLLISION_MARGIN)
	for offset: Vector3 in [Vector3.ZERO, along, -along]:
		query.from = pivot + offset
		query.to = query.from + across * FRAME_RADIUS
		var right := space.intersect_ray(query)
		if right.is_empty():
			continue
		query.to = query.from - across * FRAME_RADIUS
		var left := space.intersect_ray(query)
		if left.is_empty() or left.normal.dot(right.normal) > -0.99 or absf(left.normal.y) > 0.01:
			continue
		var axis: Vector3 = left.normal
		query.from = pivot
		if absf(axis.dot(_eye.basis.x)) < SIDE_VIEW_DOT and offset != Vector3.ZERO:
			return axis if axis.cross(Vector3.UP).dot(offset) < 0 else -axis
		return axis if axis.dot(_eye.basis.x) >= 0.0 else -axis
	query.from = pivot
	return Vector3.ZERO


# Water stretches vertically in a slit and spreads sideways on leaving it.
# A fixed sphere around its centre misses both extremes.
func _squeeze_view(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		limit: float, reach: Vector3, low: bool, delta: float, slot: Vector3,
		water_body: Node3D, orbit: Basis, view: Camera3D, crawl_pressed: bool) -> Vector3:
	var skin: PackedVector3Array = water_body.body_surface_points()
	if skin.is_empty():
		return reach
	if slot != Vector3.ZERO:
		orbit = Basis(slot, Vector3.UP, slot.cross(Vector3.UP))
	var height := 0.0
	var foot := 0.0
	var width := 0.0
	for point in skin:
		var v := point - query.from
		height = maxf(height, absf(v.y))
		foot = minf(foot, v.y)
		width = maxf(width, absf(v.dot(orbit.x)))
	# Keep tracking the flattened body for the first ticks after release.
	if not crawl_pressed and height >= FRAME_RADIUS * 0.8 \
			and (not low or limit >= CLOSE_DISTANCE):
		return reach
	if slot == Vector3.ZERO and limit >= CLOSE_DISTANCE and height <= BODY_CLEARANCE * 0.5:
		return reach
	var previous: PackedVector3Array = water_body.body_surface_points(true)
	var projection := view.get_camera_projection()
	var spread := clampf((width - height) / FRAME_RADIUS, 0.0, 1.0)
	var target_pitch := spread * MAX_CRAWL_PITCH
	var current_pitch := asin(clampf(_eye.basis.z.y, -1.0, 1.0))
	var pitch := 0.0 if low else move_toward(current_pitch, target_pitch, _settings.close_turn_rate * delta)
	var turning := slot != Vector3.ZERO and _eye.basis.x.dot(slot) < cos(_settings.close_turn_rate * delta)
	var minimum := CLOSE_DISTANCE + COLLISION_MARGIN if low or turning else BODY_CLEARANCE
	# At a low opening the widest diagonal sweeps past the lens mid-turn.
	if low and turning:
		minimum += COLLISION_MARGIN
	var attempts := 2 if pitch > 0.0 else 1
	for attempt in attempts:
		var back := orbit.z.rotated(orbit.x, -pitch) if attempt == 0 else orbit.z
		var up := back.cross(orbit.x)
		# The upper and lower frustum planes each require a minimum
		# distance along the arm. Shift the focus to balance the two.
		var top := 0.0
		var bottom := 0.0
		var fit := 0.0
		for i in skin.size():
			var v := skin[i] - query.from
			# Include one physics tick of deformation in the fit.
			if previous.size() == skin.size():
				v += (skin[i] - previous[i]).limit_length(COLLISION_MARGIN)
			var z := v.dot(back)
			var y := v.dot(up) * projection.y.y
			top = maxf(top, z + y)
			bottom = maxf(bottom, z - y)
			fit = maxf(fit, z + maxf(view.near, absf(v.dot(orbit.x)) * projection.x.x))
		fit = maxf(fit, (top + bottom) * 0.5)
		var correction := up * (top - bottom) * 0.5 / projection.y.y
		if low:
			# The centre bobs as the body flattens. Keep the probe above
			# the floor instead of following the centroid into the ground.
			correction.y = foot + 2.0 * COLLISION_MARGIN
		var distance := maxf(minimum, fit + COLLISION_MARGIN * 0.75)
		var candidate := back * distance + correction
		var probe := candidate + candidate.normalized() * COLLISION_MARGIN
		query.to = query.from + probe
		var available := _reachable(space, probe, space.intersect_ray(query))
		if available >= BODY_CLEARANCE and (low or available >= candidate.length() - COLLISION_MARGIN * 0.5):
			focus_shift = correction * maxf(0.0, _eye.basis.x.dot(orbit.x))
			return candidate.limit_length(available)
	return reach


# Both turn and travel limits work from the previous arm in the new input
# frame. This is a reference only. The actual arm must still clear the world.
func _apply_manual_turn(center: Vector3, reach: Vector3, manual: Vector2) -> void:
	var rotation := Basis(Vector3.UP, manual.x)
	var old := _eye.origin - center
	if manual.y != 0.0:
		var right := Vector3.UP.cross(rotation * old).normalized()
		if not right.is_zero_approx():
			var pitch := asin(clampf(old.normalized().y, -1.0, 1.0))
			var change := asin(clampf(reach.normalized().y, -1.0, 1.0)) - pitch
			var applied := clampf(manual.y, minf(0.0, change), maxf(0.0, change))
			rotation = rotation.rotated(right, -applied)
	_eye.origin = center + rotation * old
	_eye.basis = rotation * _eye.basis


# Ease the direction around the moving body, leaving radial retraction free.
# Keep the original collision solution if the intermediate arm hits a post.
func _turn_arm(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		reach: Vector3, delta: float, turning: bool) -> Vector3:
	var old := _eye.origin - query.from + _motion
	var yaw := atan2(old.x, old.z)
	var pitch := asin(clampf(old.normalized().y, -1.0, 1.0))
	var turn := Vector2(angle_difference(yaw, atan2(reach.x, reach.z)),
			asin(clampf(reach.normalized().y, -1.0, 1.0)) - pitch)
	var step := _settings.close_turn_rate * delta
	if turn.length() <= step:
		return reach
	turn = turn.limit_length(step)
	var direction := Basis(Vector3.UP, yaw + turn.x) * Vector3.BACK.rotated(Vector3.RIGHT, -pitch - turn.y)
	# The early obstacle probe can shorten the target below body clearance.
	# Test the turning direction past that radius before rejecting it. A
	# shorter target alone says nothing about the space along this arc.
	var radius := maxf(BODY_CLEARANCE, reach.length())
	var probe_length := maxf(BODY_CLEARANCE + COLLISION_MARGIN, radius)
	var bounded := direction * probe_length
	query.to = query.from + bounded
	var available := _reachable(space, bounded, space.intersect_ray(query))
	if available >= BODY_CLEARANCE:
		return bounded.limit_length(minf(radius, available))
	# A blocked intermediate pitch must not push a manual orbit sideways.
	# Keep the tested destination and let the view ease the pitch correction.
	if turning and (reach.length() >= BODY_CLEARANCE or is_equal_approx(reach.length(), BODY_CLEARANCE)):
		return reach
	# A low lintel can block a simultaneous pitch and yaw correction while
	# leaving space to move sideways. Stay inside the same angular budget.
	var best := reach
	var score := INF
	var arms := PackedVector3Array()
	for i in 8:
		var offset_angle := turn.rotated((i + 1) * PI / 4)
		var back := Basis(Vector3.UP, yaw + offset_angle.x) * Vector3.BACK.rotated(
				Vector3.RIGHT, -pitch - offset_angle.y)
		arms.append(back * probe_length)
	var limits := Queries.arm_limits(space, query, _probe, arms, COLLISION_MARGIN)
	for i in arms.size():
		var candidate := arms[i]
		var distance := limits[i]
		if distance < BODY_CLEARANCE:
			continue
		candidate = candidate.limit_length(minf(radius, distance))
		var cost := candidate.distance_squared_to(reach)
		if cost < score:
			best = candidate
			score = cost
	return best


# When the arc clips a post, try a single step along the edge. Prefer progress
# toward the new view with room to turn. If trapped, visibility takes priority.
func _slide_view(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		previous: Vector3, reach: Vector3, step: float) -> Vector3:
	var best := reach
	var score := INF
	# A full step can overshoot a narrow gap and reverse on the next tick.
	var right := _eye.basis.x * 0.25
	var up := _eye.basis.y * 0.25
	var arms := PackedVector3Array()
	for direction: Vector3 in [-previous.normalized(), Vector3.ZERO,
			right, -right, up, -up, _eye.basis.x, -_eye.basis.x,
			_eye.basis.y, -_eye.basis.y, Vector3.UP, Vector3.DOWN]:
		arms.append(previous + direction * step)
	var limits := Queries.arm_limits(space, query, _probe, arms, COLLISION_MARGIN)
	for i in arms.size():
		var candidate := arms[i].limit_length(limits[i])
		var travel := candidate.distance_to(previous)
		if travel > step + 0.001 or candidate.length() < BODY_CLEARANCE:
			continue
		var cost := candidate.distance_to(reach) + candidate.length() * 0.5
		cost += maxf(0.0, travel - step * 0.25) * 1.5
		if cost < score:
			score = cost
			best = candidate
	return best


# Lift only enough to clear the body. Under a lintel, try the
# horizontal gap and finally a view along the wall, without rotating controls.
func _landing_view(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		arm: Vector3, reach: Vector3) -> Vector3:
	var raised := reach
	raised.y = sqrt(maxf(0.0, BODY_CLEARANCE ** 2 - reach.x ** 2 - reach.z ** 2))
	var heading := Vector3(arm.x, 0, arm.z).normalized()
	var high := heading * 0.21 + Vector3.UP * 1.34
	var level := heading * CLOSE_DISTANCE
	var side := heading.cross(Vector3.UP)
	if side.dot(_eye.origin - query.from) < 0.0:
		side = -side
	var low := heading * 0.35 + Vector3.UP * 0.36
	for candidate: Vector3 in [raised, high, level, low + side * 1.28, low - side * 1.28]:
		query.to = query.from + candidate
		var available := _reachable(space, candidate, space.intersect_ray(query))
		if available > reach.length():
			reach = candidate.normalized() * available
		if reach.length() >= BODY_CLEARANCE or is_equal_approx(reach.length(), BODY_CLEARANCE):
			break
	return reach


func _reachable(space: PhysicsDirectSpaceState3D, arm: Vector3, hit: Dictionary) -> float:
	_probe.motion = arm
	var limit := space.cast_motion(_probe)[0] * arm.length()
	if not hit.is_empty():
		limit = minf(limit, maxf(0.0, _probe.transform.origin.distance_to(hit.position) - COLLISION_MARGIN))
	return limit
