extends RefCounted
## Keeps one moving sphere inside the live soft-body triangle surface.

const GRAVITY := Vector3(0.0, -9.8, 0.0)
const GEL_DRAG := 2.4
const CONTACT_MARGIN := 0.001
const MIN_BOUNCE_SPEED := 0.55
const MAX_CONTACTS := 4

var position := Vector3.ZERO
var velocity := Vector3.ZERO
var visible_radius := 0.0
var impact_point := Vector3.ZERO
var reaction_velocity := Vector3.ZERO
var _triangles := PackedInt32Array()
var _winding := 1.0
var _face := 0
var _surface_point := Vector3.ZERO
var _inward := Vector3.ZERO
var _clearance := 0.0


func configure(mesh: Mesh) -> void:
	var arrays := mesh.surface_get_arrays(0)
	_triangles = arrays[Mesh.ARRAY_INDEX]
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var signed_volume := 0.0
	for i in range(0, _triangles.size(), 3):
		var a := vertices[_triangles[i]]
		var b := vertices[_triangles[i + 1]]
		var c := vertices[_triangles[i + 2]]
		signed_volume += a.dot(b.cross(c))
	_winding = -1.0 if signed_volume < 0.0 else 1.0
	_face = 0


func reset(center: Vector3, body_velocity: Vector3, radius: float) -> void:
	position = center
	velocity = body_velocity
	visible_radius = radius
	reaction_velocity = Vector3.ZERO


func step(
		points: PackedVector3Array, previous: PackedVector3Array, center: Vector3,
		body_velocity: Vector3, radius: float, restitution: float, delta: float
) -> void:
	reaction_velocity = Vector3.ZERO
	if points.is_empty() or _triangles.is_empty():
		reset(center, body_velocity, radius)
		return

	# In world space, the ball keeps its inertia as the shell moves around it.
	velocity += GRAVITY * delta
	velocity = velocity.lerp(body_velocity, 1.0 - exp(-GEL_DRAG * delta))
	position += velocity * delta
	visible_radius = radius
	for attempt in MAX_CONTACTS:
		_find_surface(points)
		if _clearance >= radius - CONTACT_MARGIN:
			return
		position += _inward * (radius - _clearance)
		var wall_velocity := _wall_velocity(points, previous, body_velocity, delta)
		var normal_speed := (velocity - wall_velocity).dot(_inward)
		if normal_speed < 0.0:
			var bounce := restitution if -normal_speed > MIN_BOUNCE_SPEED else 0.0
			var reaction := _inward * normal_speed * (1.0 + bounce)
			velocity -= reaction
			# Transfer the strongest impact once. Resting and corrective contacts should not shake the gel.
			if -normal_speed > MIN_BOUNCE_SPEED and reaction.length_squared() > reaction_velocity.length_squared():
				impact_point = _surface_point
				reaction_velocity = reaction

	_find_surface(points)
	if _clearance >= radius - CONTACT_MARGIN:
		return
	# If two sides squeeze the sphere, use the roomier point and keep it drawn inside.
	var last_position := position
	var last_clearance := _clearance
	position = center
	_find_surface(points)
	if last_clearance > _clearance:
		position = last_position
		_clearance = last_clearance
	else:
		velocity = body_velocity
	visible_radius = clampf(_clearance, 0.0, radius)


func _wall_velocity(
		points: PackedVector3Array, previous: PackedVector3Array, fallback: Vector3, delta: float
) -> Vector3:
	if previous.size() != points.size():
		return fallback
	var a := _triangles[_face]
	var b := _triangles[_face + 1]
	var c := _triangles[_face + 2]
	var weights := Geometry3D.get_triangle_barycentric_coords(_surface_point, points[a], points[b], points[c])
	var previous_point := previous[a] * weights.x + previous[b] * weights.y + previous[c] * weights.z
	return (_surface_point - previous_point) / delta


func _find_surface(points: PackedVector3Array) -> void:
	# The previous contact provides an upper bound on the new closest distance.
	var best_distance_squared := INF
	var search_radius := position.distance_to(points[_triangles[_face]]) + CONTACT_MARGIN
	var lower := position - Vector3.ONE * search_radius
	var upper := position + Vector3.ONE * search_radius
	var outward := Vector3.ZERO
	for i in range(0, _triangles.size(), 3):
		var a := points[_triangles[i]]
		var b := points[_triangles[i + 1]]
		var c := points[_triangles[i + 2]]
		if (maxf(a.x, maxf(b.x, c.x)) < lower.x or minf(a.x, minf(b.x, c.x)) > upper.x
				or maxf(a.y, maxf(b.y, c.y)) < lower.y or minf(a.y, minf(b.y, c.y)) > upper.y
				or maxf(a.z, maxf(b.z, c.z)) < lower.z or minf(a.z, minf(b.z, c.z)) > upper.z):
			continue
		var normal := (b - a).cross(c - a).normalized()
		if normal.is_zero_approx():
			continue
		var projected := position - normal * (position - a).dot(normal)
		var weights := Geometry3D.get_triangle_barycentric_coords(projected, a, b, c)
		var closest := projected
		if minf(weights.x, minf(weights.y, weights.z)) < 0.0:
			closest = _closest_edge(a, b, c)
		var distance_squared := position.distance_squared_to(closest)
		if distance_squared < best_distance_squared:
			best_distance_squared = distance_squared
			_surface_point = closest
			_face = i
			outward = normal * _winding
			search_radius = sqrt(distance_squared) + CONTACT_MARGIN
			lower = position - Vector3.ONE * search_radius
			upper = position + Vector3.ONE * search_radius

	if is_inf(best_distance_squared):
		_clearance = 0.0
		_inward = Vector3.ZERO
		return
	var separation := position - _surface_point
	var distance := sqrt(best_distance_squared)
	_clearance = distance if separation.dot(outward) <= 0.0 else -distance
	_inward = separation / _clearance if distance > CONTACT_MARGIN else -outward


func _closest_edge(a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := Geometry3D.get_closest_point_to_segment(position, a, b)
	var bc := Geometry3D.get_closest_point_to_segment(position, b, c)
	var ca := Geometry3D.get_closest_point_to_segment(position, c, a)
	var closest := ab if position.distance_squared_to(ab) < position.distance_squared_to(bc) else bc
	return closest if position.distance_squared_to(closest) < position.distance_squared_to(ca) else ca
