extends RefCounted

## Chamber coordinates use one undeformed radius as the unit. Only the rendered
## boundary is suspended. No chamber forces reach the player's collision body.
const TIP_RADIUS := 0.14
const REACH_TIME := 0.16
const TAP_TIME := 0.14
const PATCH := 0.46

var origin: Vector3
var radius: float
var points := PackedVector3Array()
var orientation := Basis.IDENTITY
var offset := Vector3.ZERO
var velocity := Vector3.ZERO
var normal := Vector3.ZERO
var reach := 0.0
var contact := 0.0
var _held := false
var _time := 0.0
var _rest := PackedVector3Array()
var _triangles: PackedInt32Array
var _speed := PackedFloat32Array()
var _length := PackedFloat32Array()
var _weights := PackedFloat32Array()
var _nearest := 0


func _init(surface: Array, center: Vector3, body_radius: float) -> void:
	origin = center
	radius = body_radius
	_triangles = surface[Mesh.ARRAY_INDEX]
	for p: Vector3 in surface[Mesh.ARRAY_VERTEX]:
		_rest.append(p.normalized())
	points.resize(_rest.size())
	_speed.resize(_rest.size())
	_length.resize(_rest.size())
	_weights.resize(_rest.size())
	reset()


func reset() -> void:
	orientation = Basis.IDENTITY
	velocity = Vector3.ZERO
	offset = Vector3.ZERO
	normal = Vector3.ZERO
	_held = false
	reach = 0.0
	contact = 0.0
	_speed.fill(0.0)
	_length.fill(1.0)
	_weights.fill(0.0)
	points = _rest.duplicate()


func press(ray: Vector3, direction: Vector3) -> bool:
	# Pick the nearest actual surface triangle, including a dent still recovering.
	var distance := INF
	for j in range(0, _triangles.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(ray, direction,
				points[_triangles[j]], points[_triangles[j + 1]], points[_triangles[j + 2]])
		if hit != null:
			distance = minf(distance, ray.distance_to(hit))
	if not is_finite(distance):
		return false
	normal = (ray + direction * distance - offset).normalized()
	var local := orientation.transposed() * normal
	_nearest = 0
	for i in _rest.size():
		var d := _rest[i].distance_squared_to(local) / (PATCH * PATCH)
		_weights[i] = pow(maxf(0.0, 1.0 - d), 2.0)
		if _weights[i] > _weights[_nearest]:
			_nearest = i
	_held = true
	_time = 0.0
	reach = 0.0
	return true


func release() -> void:
	_held = false


func tip() -> Vector3:
	return offset + normal * (_length[_nearest] + TIP_RADIUS)


func step(delta: float) -> void:
	_time += delta
	var pressing := _held or _time < REACH_TIME + TAP_TIME
	if normal != Vector3.ZERO:
		reach = move_toward(reach, 1.0 if pressing else 0.0, delta / REACH_TIME)
		if reach == 0.0:
			normal = Vector3.ZERO
	contact = smoothstep(0.92, 1.0, reach)
	# Buoyancy about the suspension point plus fluid drag. A held press
	# displaces the center as well as compressing the contact patch.
	velocity -= (offset * 32.0 + velocity * 5.4 + normal * (4.6 * contact)) * delta
	offset += velocity * delta
	# Damped radial springs coupled by a shared volume constraint. The cubic
	# mean is the volume of the sampled solid angles relative to the sphere.
	var volume := 0.0
	for i in _length.size():
		var target := 1.0 - 0.31 * contact * _weights[i]
		_speed[i] += ((target - _length[i]) * 360.0 - _speed[i] * 11.0) * delta
		_length[i] += _speed[i] * delta
		volume += _length[i] * _length[i] * _length[i]
	var pressure := pow(_length.size() / volume, 1.0 / 3.0)
	for i in points.size():
		_length[i] *= pressure
		points[i] = offset + orientation * (_rest[i] * _length[i])


func write_positions(image: Image) -> AABB:
	var bounds := AABB(origin + offset * radius, Vector3.ZERO)
	for i in points.size():
		var point := origin + points[i] * radius
		image.set_pixel(i, 0, Color(point.x, point.y, point.z))
		bounds = bounds.expand(point)
	return bounds
