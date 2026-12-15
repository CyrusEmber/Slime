extends RefCounted

## Three-dimensional geometry for a rigid floating object.
## The collider supplies local dimensions, displacement samples and entry footprint.
const GRID := 6
const ENTRY_RESET_M := 0.025

var _crest: RefCounted
var _body: RigidBody3D
var _collider: CollisionShape3D
var _ripple_field: Node
var _shape: Shape3D
var _size: Vector3
var _volume: float
var _axis_index := 1
var _samples := PackedVector3Array()
var _point_fraction: float
var _level: float
var _lift := 0.0
var _slope := Vector2.ZERO
var flow_velocity := Vector3.ZERO
var _gravity: float
var _density: float
var _gain: float
var _drag: float
var _entry_armed := true


static func displaced_mass(body_mass: float, relative_density: float) -> float:
	return body_mass / maxf(relative_density, 0.001)


func configure(
		body: RigidBody3D, collider: CollisionShape3D, water: Dictionary,
		relative_density: float, drag: float, ripple_field: Node) -> void:
	_body = body
	_collider = collider
	_ripple_field = ripple_field
	_shape = collider.shape
	_level = float(water.get("level", 0.0))
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	_density = relative_density
	_drag = drag
	_gain = float(water.get("buoyancy_gain", 1.0))
	if _shape is CylinderShape3D:
		var r: float = _shape.radius
		var length: float = _shape.height
		_size = Vector3(2.0 * r, length, 2.0 * r)
		_volume = PI * r * r * length
	elif _shape is SphereShape3D:
		var r: float = _shape.radius
		_size = Vector3.ONE * (2.0 * r)
		_volume = 4.0 / 3.0 * PI * r * r * r
	elif _shape is BoxShape3D:
		_size = _shape.size
		_volume = _size.x * _size.y * _size.z
		_axis_index = _size.max_axis_index()
	else:
		push_error("Water buoyancy supports cylinder, box and sphere colliders.")
		return

	_crest = null
	_samples.clear()
	_resolve_crest()
	if _crest:
		return
	for z in GRID:
		for y in GRID:
			for x in GRID:
				var unit := (Vector3(x, y, z) + Vector3.ONE * 0.5) / GRID - Vector3.ONE * 0.5
				if _shape is SphereShape3D and unit.length_squared() > 0.25:
					continue
				if _shape is CylinderShape3D and Vector2(unit.x, unit.z).length_squared() > 0.25:
					continue
				_samples.append(unit * _size)
	_point_fraction = 1.0 / _samples.size()


func lowest_height() -> float:
	return _collider.global_position.y - _vertical_half_extent(_collider.global_basis)


func submerged_fraction() -> float:
	if _crest:
		return _crest.fraction
	var pose := _collider.global_transform
	var half_cell := _half_cell_height(pose.basis)
	var fraction := 0.0
	for local in _samples:
		fraction += _wet_fraction((pose * local).y, half_cell)
	return fraction * _point_fraction


func _resolve_crest() -> void:
	var field := _ripple_field
	var host := _body.get_parent()
	while host and not field:
		field = host.get_node_or_null("Ripples")
		host = host.get_parent()
	if field and field.has_method("submit_body"):
		_ripple_field = field
		_crest = preload("res://scripts/environment/crest_floating.gd").new()


func step(delta: float) -> bool:
	# Inventory items can be configured before they enter the island tree.
	if not _ripple_field and _body.is_inside_tree():
		_resolve_crest()
	if _crest:
		if not is_instance_valid(_ripple_field):
			return false
		var afloat: bool = _crest.step(_body, _collider, _size, _volume, _density, _ripple_field, _gravity,
				_surface_area(_collider.global_basis))
		flow_velocity = _crest.flow_velocity
		return afloat
	if _samples.is_empty():
		return false
	var pose := _collider.global_transform
	if is_instance_valid(_ripple_field) and "sea" in _ripple_field and is_instance_valid(_ripple_field.sea):
		var sample: Dictionary = _ripple_field.sea.sample(_body, Vector2(pose.origin.x, pose.origin.z), _size[_axis_index] * 0.34)
		var blend := 1.0 - exp(-delta * 18.0)
		_lift = lerpf(_lift, sample.height, blend)
		_slope = _slope.lerp(sample.slope, blend)
		flow_velocity = flow_velocity.lerp(Vector3(sample.velocity.x, 0, sample.velocity.y), blend)
	var clearance := pose.origin.y - _vertical_half_extent(pose.basis) - _level - _lift - _slope.length() * _size.length() * 0.5
	if clearance > ENTRY_RESET_M:
		_entry_armed = true
	if clearance > 0.0:
		return false

	var full_water_mass := displaced_mass(_body.mass, _density)
	var lift_per_sample := full_water_mass * _gravity * _gain * _point_fraction
	var drag_per_sample := _drag * _body.mass * _point_fraction
	var half_cell := _half_cell_height(pose.basis)
	var center := _body.global_position
	var wet_fraction := 0.0
	var weighted_offset := Vector3.ZERO
	for local in _samples:
		var point := pose * local
		var arm := point - pose.origin
		var wet := _wet_fraction(point.y - _lift - _slope.dot(Vector2(arm.x, arm.z)), half_cell)
		if wet <= 0.0:
			continue
		var offset := point - center
		var velocity := _body.linear_velocity + _body.angular_velocity.cross(offset) - flow_velocity
		if _shape is BoxShape3D:
			var projected := Vector3(_size.y * _size.z, _size.x * _size.z, _size.x * _size.y)
			var resistance := projected / maxf(0.001, projected.y)
			resistance.y = 1.0
			velocity = pose.basis * ((velocity * pose.basis) * resistance)
		_body.apply_force(-velocity * drag_per_sample * wet, offset)
		weighted_offset += (point - pose.origin) * wet
		wet_fraction += wet

	if wet_fraction > 0.0:
		var buoyancy_offset := _buoyancy_offset(pose, weighted_offset / wet_fraction)
		_body.apply_force(
				Vector3.UP * lift_per_sample * wet_fraction,
				pose.origin - center + buoyancy_offset)
	wet_fraction *= _point_fraction
	if wet_fraction > 0.0 and is_instance_valid(_ripple_field) and _ripple_field.has_method("submit_hull"):
		_ripple_field.submit_hull(_body, pose, _size, smoothstep(0.0, 0.4, wet_fraction))

	var area := _surface_area(pose.basis)
	var downward_speed := -_body.linear_velocity.y
	if downward_speed > 0.0:
		# The exposed projected area governs the initial resistance. The
		# cap keeps quadratic drag from reversing falling velocity on its own.
		var immersion := clampf(sqrt(wet_fraction) * 1.4, 0.0, 1.0)
		var force := 0.75 * full_water_mass / _volume * area * immersion
		force *= downward_speed * downward_speed
		var stop_force := downward_speed * _body.mass * 0.70 / delta
		_body.apply_central_force(Vector3.UP * minf(force, stop_force))
	if _entry_armed and wet_fraction > 0.0:
		_entry_armed = false
		if _ripple_field != null and downward_speed > 0.8:
			_emit_ripple(pose, area, downward_speed)
	return wet_fraction > 0.005


func _wet_fraction(y: float, half_cell: float) -> float:
	return clampf((_level - y + half_cell) / (2.0 * half_cell), 0.0, 1.0)


func _buoyancy_offset(pose: Transform3D, offset: Vector3) -> Vector3:
	if _shape is SphereShape3D:
		return Vector3.ZERO
	if _shape is CylinderShape3D:
		# Buoyancy for an axisymmetric cross section lies in the plane
		# spanned by its axis and the vertical. Suppress sample-grid torque
		# around the cylinder's axis while keeping real pitch and drag.
		var transverse := pose.basis.y.cross(Vector3.UP).normalized()
		return offset - transverse * offset.dot(transverse)
	return offset


func _half_cell_height(axes: Basis) -> float:
	return _vertical_half_extent(axes) / GRID


func _local_up(axes: Basis) -> Vector3:
	return Vector3(absf(axes.x.y), absf(axes.y.y), absf(axes.z.y))


func _vertical_half_extent(axes: Basis) -> float:
	var n := _local_up(axes)
	if _shape is CylinderShape3D:
		return 0.5 * (_size.y * n.y + _size.x * Vector2(n.x, n.z).length())
	if _shape is SphereShape3D:
		return _size.x * 0.5
	return 0.5 * n.dot(_size)


func _surface_area(axes: Basis) -> float:
	var n := _local_up(axes)
	if _shape is CylinderShape3D:
		var radius := _size.x * 0.5
		return PI * radius * radius * n.y + _size.x * _size.y * Vector2(n.x, n.z).length()
	if _shape is SphereShape3D:
		return PI * _size.x * _size.x * 0.25
	var faces := Vector3(_size.y * _size.z, _size.x * _size.z, _size.x * _size.y)
	return faces.dot(n)


func _emit_ripple(pose: Transform3D, area: float, speed: float) -> void:
	var axis := pose.basis[_axis_index]
	var radius := minf(_size.x, minf(_size.y, _size.z)) * 0.5
	var body_span := maxf(0.0, _size[_axis_index] * 0.5 - radius)
	var foreshortened_span := Vector2(axis.x, axis.z) * body_span
	# The submerged tip is the entry centre at steep angles. For a broad
	# side, centre the footprint along the surface projection of the body.
	var entry := pose.origin - axis * body_span * axis.y
	var area_ratio := area / (PI * radius * radius)
	var strength := clampf(pow(area_ratio, 0.48), 1.0, 2.5)
	_ripple_field.add_impact(
			Vector2(entry.x, entry.z), radius, _body.mass, speed,
			foreshortened_span, strength)
