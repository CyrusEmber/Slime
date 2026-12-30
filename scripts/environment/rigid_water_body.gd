extends RefCounted

## Three-dimensional geometry for a rigid floating object.
## The collider supplies Crest dimensions and flat-water displacement samples.
const GRID := 6

var _crest: RefCounted
var _body: RigidBody3D
var _collider: CollisionShape3D
var _ripple_field: Node
var _shape: Shape3D
var _size: Vector3
var _volume: float
var _box_resistance := Vector3.ONE
var _samples := PackedVector3Array()
var _point_fraction: float
var _level: float
var flow_velocity := Vector3.ZERO
var _gravity: float
var _density: float
var _gain: float
var _drag: float
var passive := false
var _resting := false
var dry_pickups: DryPickups
var _float_rest := FloatRest.new()
var _flat_afloat := false


## Applying even a balanced force resets Jolt's sleep timer. Only suspend
## repeated support at a stationary pose, leaving collisions enabled.
class FloatRest:
	var asleep := false
	var _elapsed := 0.0
	var _pose: Transform3D
	var _height: float
	var _flow: Vector3
	var _delay := float(ProjectSettings.get_setting("physics/jolt_physics_3d/simulation/sleep_time_threshold"))
	var _enabled := bool(ProjectSettings.get_setting("physics/jolt_physics_3d/simulation/allow_sleep"))

	func reset(body: RigidBody3D) -> void:
		if asleep and is_instance_valid(body) and body.sleeping:
			body.sleeping = false
		asleep = false
		_elapsed = 0.0

	func settled(body: RigidBody3D, pose: Transform3D, height: float, flow: Vector3, delta: float) -> bool:
		if not _enabled or not body.can_sleep or body.freeze or not body.linear_velocity.is_zero_approx() \
				or not body.angular_velocity.is_zero_approx() or (asleep and not body.sleeping):
			reset(body)
			return false
		if _elapsed == 0.0 or not (pose.origin - _pose.origin).is_zero_approx() \
				or not pose.basis.is_equal_approx(_pose.basis) or height != _height or flow != _flow:
			reset(body)
			_pose = pose
			_height = height
			_flow = flow
			_elapsed = delta
			return false
		if not asleep:
			_elapsed += delta
			if _elapsed >= _delay:
				body.sleeping = true
				asleep = true
		return asleep


## The resource owner creates one per ordered pass. A different water host, a
## standalone object or an older adapter always takes the individual path.
class PickupBatch:
	const NEAR_SQ := 24.0 * 24.0
	var player_distance_sq := NEAR_SQ
	var source: Node
	var available := false
	var distance_sq := INF
	var player := Vector3.INF
	var eye := Vector3.ZERO
	var hidden := false
	var upper := INF

	func accepts(sea: Node) -> bool:
		if source == null:
			source = sea
			available = sea.has_method(&"sample_floater_range")
			if available:
				sea.sample_floater_range(self)
		return source == sea and available

	func remote(point: Vector3) -> bool:
		return eye.distance_squared_to(point) >= distance_sq and player.distance_squared_to(point) >= player_distance_sq


## A rest decision is made by the original water path. This shortlist only
## omits subsequent visits while *all* the same geometric tests still hold.
class DryPickups:
	const Queries := preload("res://scripts/activity/physics_batch.gd")
	var samples: Dictionary[RigidBody3D, Vector4] = {}
	var field: Node
	var host: Node
	var view: PickupBatch
	var enabled := Queries.native != null and Queries.native.has_method(&"active_indices") \
			and OS.get_environment("SLIME_DRY_PICKUPS") != "0"

	func select(items: Array) -> PackedInt32Array:
		view = null
		if samples.size() >= 6 and enabled:
			if not is_instance_valid(field) or not is_instance_valid(host) or field.sea != host:
				samples.clear()
			else:
				view = PickupBatch.new()
				if view.accepts(host) and is_finite(view.distance_sq) and is_finite(view.upper):
					return Queries.native.active_indices(items, samples, view.eye, view.distance_sq,
							view.player, view.player_distance_sq, view.upper)
		var indices := Queries.mobile_indices(items)
		if indices.size() >= 6 and not view:
			view = PickupBatch.new()
		return indices

	func remember(ripples: Node, body: RigidBody3D, radius: float) -> void:
		if samples.is_empty():
			field = ripples
			host = field.sea
		if field == ripples and host == field.sea:
			var at := body.global_position
			samples[body] = Vector4(at.x, at.y, at.z, radius)


static func displaced_mass(body_mass: float, relative_density: float) -> float:
	return body_mass / maxf(relative_density, 0.001)


func configure(
		body: RigidBody3D, collider: CollisionShape3D, water: Dictionary,
		relative_density: float, drag: float, ripple_field: Node) -> void:
	clear_rest()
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
	else:
		push_error("Water buoyancy supports cylinder, box and sphere colliders.")
		return

	_crest = null
	_samples.clear()
	_resolve_crest()
	if _crest:
		return
	if _shape is BoxShape3D:
		var projected := Vector3(_size.y * _size.z, _size.x * _size.z, _size.x * _size.y)
		_box_resistance = projected / maxf(0.001, projected.y)
		_box_resistance.y = 1.0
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


## Read the existing centre probe without allocating another wave query.
func surface_level() -> float:
	return _level + (_crest.surface_lift if _crest else 0.0)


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


func clear_rest() -> void:
	_float_rest.reset(_body)
	_flat_afloat = false
	if _resting and dry_pickups:
		dry_pickups.samples.erase(_body)
	_resting = false


func _remote_rest(bottom := -INF, batch: PickupBatch = null) -> bool:
	if not passive or not _crest or not is_instance_valid(_ripple_field) or _float_rest.asleep:
		return false
	var sea: Node = _ripple_field.sea
	# Only passive pickups supply a bottom. Never suppress a shoreline probe
	# because its mesh is offscreen. Recheck clearance and distance every tick.
	var rest := false
	if _body.sleeping:
		if batch and batch.accepts(sea):
			rest = (batch.hidden or (bottom > batch.upper and _crest.fraction == 0.0)) and batch.remote(_body.global_position)
		else:
			rest = (sea.presentation_interval == sea.crest_preview.Visibility.HIDDEN_INTERVAL \
					or (bottom != -INF and sea.crest_preview.ready and _crest.fraction == 0.0 \
					and bottom > sea.surface_upper_bound())) \
					and sea.remote_floater(_body)
	if rest != _resting:
		if rest:
			sea.crest_preview.forget_body(_body)
			_resting = true
			if dry_pickups and dry_pickups.enabled and _crest.fraction == 0.0 and bottom != -INF \
					and _collider.position == Vector3.ZERO and _collider.get_parent() == _body:
				dry_pickups.remember(_ripple_field, _body, _size.y * 0.5)
		else:
			clear_rest()
	return rest


## Nearby pickups keep one surface query alive so a rising wave can reach them.
func pickup_touches_water(batch: PickupBatch = null) -> bool:
	var at := _collider.global_position
	var bottom := at.y - _size.y * 0.5
	if not _crest:
		if bottom >= _level:
			if _flat_afloat:
				clear_rest()
			return false
		return true
	if _remote_rest(bottom, batch):
		return false
	var preview = _ripple_field.sea.crest_preview
	if preview.ready:
		var sample: Dictionary = preview.sample_fields(_body, Vector2(at.x, at.z), _size.x * 0.5)
		if not sample.is_empty() and sample.ClipLod.x < 0.5:
			var lift: float = sample.AnimatedWavesLod.y
			if sample.DepthLod.x + lift > 0.0 and bottom < _ripple_field.level + lift:
				return true
	_float_rest.reset(_body)
	_crest.fraction = 0.0
	_crest.flow_velocity = Vector3.ZERO
	flow_velocity = Vector3.ZERO
	return false


func step(delta: float, pickup := false) -> bool:
	# Inventory items can be configured before they enter the island tree.
	if not _ripple_field and _body.is_inside_tree():
		_resolve_crest()
	if _crest:
		if not is_instance_valid(_ripple_field):
			_float_rest.reset(_body)
			return false
		if _remote_rest():
			return _crest.fraction > 0.0
		var afloat: bool = _crest.step(_body, _collider, _size, _volume, _density, _ripple_field,
				_gravity, passive, _float_rest, delta, pickup)
		flow_velocity = _crest.flow_velocity
		return afloat
	if _samples.is_empty():
		return false
	var pose := _collider.global_transform
	var clearance := pose.origin.y - _vertical_half_extent(pose.basis) - _level
	if clearance > 0.0:
		if _flat_afloat:
			clear_rest()
		return false
	if passive and _flat_afloat and _float_rest.settled(_body, pose, _level, Vector3.ZERO, delta):
		return true

	var full_water_mass := displaced_mass(_body.mass, _density)
	var lift_per_sample := full_water_mass * _gravity * _gain * _point_fraction
	var drag_per_sample := _drag * _body.mass * _point_fraction
	var half_cell := _half_cell_height(pose.basis)
	var center := _body.global_position
	var wet_fraction := 0.0
	var weighted_offset := Vector3.ZERO
	for local in _samples:
		var point := pose * local
		var wet := _wet_fraction(point.y, half_cell)
		if wet <= 0.0:
			continue
		var offset := point - center
		var velocity := _body.linear_velocity + _body.angular_velocity.cross(offset)
		if _shape is BoxShape3D:
			velocity = pose.basis * ((velocity * pose.basis) * _box_resistance)
		_body.apply_force(-velocity * drag_per_sample * wet, offset)
		weighted_offset += (point - pose.origin) * wet
		wet_fraction += wet

	if wet_fraction > 0.0:
		var buoyancy_offset := _buoyancy_offset(pose, weighted_offset / wet_fraction)
		_body.apply_force(
				Vector3.UP * lift_per_sample * wet_fraction,
				pose.origin - center + buoyancy_offset)
	wet_fraction *= _point_fraction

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
	_flat_afloat = wet_fraction > 0.005
	if not _flat_afloat:
		_float_rest.reset(_body)
	return _flat_afloat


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
