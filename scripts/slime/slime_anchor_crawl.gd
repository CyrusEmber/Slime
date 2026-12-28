extends RefCounted

const STRIDE := 0.44
const SHORT_STRIDE := 0.19
const HALF_STEP_TIME := 0.20
const FRONT_SWING_TIME := HALF_STEP_TIME * 0.58
const REAR_SWING_TIME := HALF_STEP_TIME * 0.65
const LIFT := 0.045
const PATCH_OFFSET := 0.30
const PATCH_LANES := [-0.08, 0.0, 0.08]
const CONTACT_HEIGHT := 0.065
const LANDING_REACH := 0.10

var _rear := PackedInt32Array()
var _front := PackedInt32Array()
var _planted_positions := PackedVector3Array()
var _swing_start := PackedVector3Array()
var _swing_end := PackedVector3Array()
var _submitted_positions: Dictionary[int, Vector3] = {}
var _direction := Vector3.ZERO
var _normal := Vector3.UP
var _step_distance := STRIDE
var _elapsed := 0.0
var _reaching := true

func is_stepping() -> bool:
	return not _rear.is_empty()

func advance(body: SoftBody3D, points: PackedVector3Array, previous_points: PackedVector3Array,
		center: Vector3, support: Plane, direction: Vector3, delta: float) -> void:
	if not is_stepping() and not _begin_step(body, points, center, support, direction):
		return
	var swing := _front if _reaching else _rear
	var planted := _rear if _reaching else _front
	_elapsed = minf(_elapsed + delta, HALF_STEP_TIME)
	# Land before handing off so the soft body can stretch and then gather around the anchors.
	var swing_time := FRONT_SWING_TIME if _reaching else REAR_SWING_TIME
	var progress := smoothstep(0.0, swing_time, _elapsed)
	var lift := _normal * (LIFT * sin(PI * progress))
	var rid := body.get_physics_rid()
	for i in planted.size():
		_submit_position(rid, planted[i], _planted_positions[i], points, previous_points)
	for i in swing.size():
		var target := _swing_start[i].lerp(_swing_end[i], progress) + lift
		_submit_position(rid, swing[i], target, points, previous_points)
	if _elapsed < HALF_STEP_TIME:
		return
	if not _reaching:
		stop(body)
		return
	# The front patch has landed. It stays fixed while the rear catches up.
	_reaching = false
	_elapsed = 0.0
	_planted_positions = _swing_end.duplicate()
	if not _plan_swing(body, points, _rear, support):
		stop(body)

func _submit_position(rid: RID, index: int, target: Vector3,
		points: PackedVector3Array, previous_points: PackedVector3Array) -> void:
	# Jolt keeps integrating each pinned vertex's velocity. Subtract the drift
	# observed since the last submission so the contact stays in world space.
	var last_submitted: Vector3 = _submitted_positions.get(index, previous_points[index])
	var drift := points[index] - last_submitted
	var submitted := target - drift
	_submitted_positions[index] = submitted
	PhysicsServer3D.soft_body_move_point(rid, index, submitted)

func stop(body: SoftBody3D) -> void:
	for patch in [_rear, _front]:
		for index: int in patch:
			body.set_point_pinned(index, false)
	_rear.clear()
	_front.clear()
	_submitted_positions.clear()

func _begin_step(body: SoftBody3D, points: PackedVector3Array, center: Vector3,
		support: Plane, direction: Vector3) -> bool:
	# Input is camera-relative, but the selected contacts live in world space.
	_direction = direction.slide(support.normal).normalized()
	_normal = support.normal
	var projected_center := support.project(center)
	var rear := _select_patch(points, projected_center, support, -_direction)
	var front := _select_patch(points, projected_center, support, _direction)
	if rear.is_empty() or front.is_empty():
		return false
	var space := body.get_world_3d().direct_space_state
	var query := _make_query(body)
	for index in rear:
		if _floor_at(space, query, points[index], CONTACT_HEIGHT).is_empty():
			return false
	_step_distance = STRIDE
	if not _plan_swing(body, points, front, support):
		# Keep the same reach for both halves when an obstructed landing shortens the step.
		_step_distance = SHORT_STRIDE
		if not _plan_swing(body, points, front, support):
			return false
	_rear = rear
	_front = front
	_planted_positions.clear()
	for index in _rear:
		_planted_positions.append(points[index])
	_reaching = true
	_elapsed = 0.0
	for patch in [_rear, _front]:
		for index: int in patch:
			body.set_point_pinned(index, true)
	return true

func _select_patch(points: PackedVector3Array, center: Vector3,
		support: Plane, outward: Vector3) -> PackedInt32Array:
	var side := support.normal.cross(outward)
	var patch := PackedInt32Array()
	for lane: float in PATCH_LANES:
		var target := center + outward * PATCH_OFFSET + side * lane
		var nearest := -1
		var best_score := INF
		for i in points.size():
			var point := points[i]
			var height := support.distance_to(point)
			if absf(height) > CONTACT_HEIGHT or (point - center).dot(outward) < 0.05:
				continue
			var score := point.distance_squared_to(target) + 12.0 * height * height
			if score >= best_score:
				continue
			# Welded render vertices share a single simulated point.
			var distinct := true
			for selected in patch:
				if point.distance_squared_to(points[selected]) < 0.000001:
					distinct = false
					break
			if distinct:
				nearest = i
				best_score = score
		if nearest >= 0:
			patch.append(nearest)
	return patch

func _plan_swing(body: SoftBody3D, points: PackedVector3Array, patch: PackedInt32Array,
		support: Plane) -> bool:
	_swing_start.clear()
	_swing_end.clear()
	var space := body.get_world_3d().direct_space_state
	var query := _make_query(body)
	for index in patch:
		var start := points[index]
		var ahead := start + _direction * _step_distance
		var hit := _floor_at(space, query, ahead, LANDING_REACH)
		if hit.is_empty():
			return false
		var clearance := clampf(support.distance_to(start), 0.005, CONTACT_HEIGHT)
		var landing: Vector3 = hit.position + hit.normal * clearance
		# Check both halves of the lifted path so a pinned vertex cannot cross a wall.
		var margin := _normal * 0.008
		var midpoint := start.lerp(landing, 0.5) + _normal * LIFT
		query.from = start + margin
		query.to = midpoint + margin
		if not space.intersect_ray(query).is_empty():
			return false
		query.from = midpoint + margin
		query.to = landing + margin
		if not space.intersect_ray(query).is_empty():
			return false
		_swing_start.append(start)
		_swing_end.append(landing)
	return true

func _make_query(body: SoftBody3D) -> PhysicsRayQueryParameters3D:
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = body.collision_mask
	query.exclude = [body.get_physics_rid()]
	return query

func _floor_at(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		position: Vector3, reach: float) -> Dictionary:
	query.from = position + Vector3.UP * reach
	query.to = position - Vector3.UP * reach
	var hit := space.intersect_ray(query)
	if hit.is_empty() or not hit.collider is StaticBody3D or hit.normal.y < 0.65:
		return {}
	return hit
