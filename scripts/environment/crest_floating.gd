extends RefCounted
## FloatingObject.cs. Unity probe coordinates use +Z forward and SI force units.
# A body uses zero-based buoyancy probes, one longitudinal sample and hull sockets.
const LENGTH_PROBE := 900
const HULL_PROBE_BASE := 1000
const Queries := preload("res://scripts/activity/physics_batch.gd")

var fraction := 0.0
var surface_lift := 0.0
var flow_velocity := Vector3.ZERO
var using_local_samples := false
var _local_height := 0.0
var _previous_velocity := Vector3.ZERO
var _last_position := Vector3.INF
var _return_tick := -1


## The prefab defines probe geometry and weights. Runtime tuning changes
## lift and drag only. Keep the original division order and double precision.
class ProbeLayout:
	var offsets := PackedVector3Array()
	var shares := PackedFloat64Array()
	var weight := 0.0

	func _init(probes: Array) -> void:
		for probe in probes:
			weight += probe._Weight
		for probe in probes:
			var p = probe._Position
			offsets.append(Vector3(p.x / 5.0, p.y, -p.z / 12.0))
			shares.append(probe._Weight / weight if weight > 0.0 else 0.0)


static func settings(source: Dictionary) -> Dictionary:
	var cap: Variant = source.get("_MaximumBuoyancyForce")
	if cap is String and cap == "Infinity":
		cap = INF
	elif not (cap is int or cap is float) or not is_finite(float(cap)) or float(cap) < 0.0:
		push_error("Invalid Crest FloatingObject buoyancy limit")
		return {}
	var probes: Variant = source.get("_Probes", [])
	if not probes is Array:
		push_error("Invalid Crest FloatingObject probe list")
		return {}
	if probes.size() > LENGTH_PROBE:
		push_error("Crest FloatingObject probes overlap the longitudinal sample")
		return {}
	var state := source.duplicate(true)
	state._MaximumBuoyancyForce = float(cap)
	if not probes.is_empty():
		state.probe_layout = ProbeLayout.new(probes)
	return state


static func drag(axes: Basis, relative: Vector3, factors: Dictionary) -> Vector3:
	return -axes.x * relative.dot(axes.x) * float(factors.x) \
			- Vector3.UP * relative.y * float(factors.y) \
			- axes.z * relative.dot(axes.z) * float(factors.z)


static func slime_acceleration(state: Dictionary, surface: Dictionary, center: Vector3,
		level: float, velocity: Vector3, lift_limit := INF,
		buoyancy_scale := 1.0, drag_scale := 1.0) -> Vector3:
	if not surface.valid or state.is_empty():
		return Vector3.ZERO
	# FloatingObject.cs simple model. Both depth and bottom offset are in metres.
	var depth: float = level + surface.get("support_height", surface.height) - center.y - state._CenterToBottomOffset
	if depth <= 0.0:
		return Vector3.ZERO
	var lift := minf(state._MaximumBuoyancyForce, state._BuoyancyForceStrength * depth * depth * depth)
	return Vector3.UP * minf(lift * buoyancy_scale, lift_limit) \
			+ drag(Basis.IDENTITY, velocity - surface.get("support_velocity", surface.surface_velocity), state._Drag) * drag_scale


func step(body: RigidBody3D, collider: CollisionShape3D, size: Vector3, volume: float,
		density: float, field: Node, gravity: float, passive := false,
		rest: RefCounted = null, delta := 0.0, pickup := false) -> bool:
	var preview = field.sea.crest_preview
	surface_lift = 0.0
	if not preview.ready:
		if rest:
			rest.reset(body)
		return false
	var state: Dictionary = preview.floating
	var pose := collider.global_transform
	var center := Vector2(pose.origin.x, pose.origin.z)
	var probes: Array = state._Probes
	var axes := pose.basis.orthonormalized()
	# Cylinders are long along local Y. Boats are long along Z.
	var dims := size
	if collider.shape is CylinderShape3D:
		axes = Basis(axes.x, -axes.z, axes.y)
		dims = Vector3(size.x, size.z, size.y)
	var main: Dictionary = field.sea.sample(body, center, dims.x * 0.5)
	var period := 0.0
	if passive and main.valid and not preview.tuning.lift.model and not probes.is_empty() \
			and _last_position.distance_to(pose.origin) < 0.25 \
			and _previous_velocity.distance_to(body.linear_velocity) < 0.5:
		period = field.sea.buoyancy_period(body, main, dims)
	_previous_velocity = body.linear_velocity
	_last_position = pose.origin
	var was_local := using_local_samples
	using_local_samples = period > 0.0
	var blend := 1.0
	if using_local_samples:
		preview.mark_local(body, period)
		if was_local and period >= preview.FAR_SECONDS:
			blend = 1.0 - exp(-1.0 / (0.32 * period * Engine.physics_ticks_per_second))
		_local_height = lerpf(_local_height, main.height, blend)
	elif was_local:
		_return_tick = Engine.get_physics_frames()
	flow_velocity = flow_velocity.lerp(main.surface_velocity, blend) if main.valid else Vector3.ZERO
	# Keep requesting the centre probe while asleep. A new wave or a return
	# to detailed probes must restore full forces on this very update.
	if rest:
		if using_local_samples and field.level + _local_height > pose.origin.y \
				and is_equal_approx(_local_height, main.height) and flow_velocity.is_equal_approx(main.surface_velocity):
			if rest.settled(body, pose, field.level + main.height, main.surface_velocity, delta):
				surface_lift = main.height
				return true
		else:
			rest.reset(body)
	if main.valid:
		surface_lift = main.height
		if not using_local_samples:
			field.submit_body(body, Transform3D(axes, pose.origin), dims, pickup)
	if preview.tuning.lift.model:
		return align_body(body, pose.origin, axes, dims, field, main, gravity, preview.align)
	var immersion := 0.0
	var wet := false
	var si_mass := 1000.0 * volume * density
	var mass_scale := body.mass / maxf(si_mass, 0.000001)
	# The prefab uses 6 square metres of effective probe area. Map to the collider
	# waterplane in metres, retaining the source strength and probe weights.
	var area_scale := volume / dims.y / 6.0
	var waiting: bool = main.valid and main.tick < _return_tick
	if not using_local_samples and not waiting:
		_return_tick = -1
	if using_local_samples:
		return _support_center(body, axes, field.level + _local_height - pose.origin.y,
				dims.y, state, gravity, mass_scale * area_scale)
	var layout: ProbeLayout = state.get("probe_layout")
	if not layout:
		layout = ProbeLayout.new(probes)
	var offsets := layout.offsets
	var shares := layout.shares
	var result: Array
	if pickup and Queries.simulation and not waiting and layout.weight > 0.0:
		result = Queries.simulation.pickup_probes(body, Transform3D(axes, pose.origin), dims,
				offsets, shares, preview._requests, preview._samples, state, field.level,
				gravity, mass_scale, area_scale)
	if not result.is_empty():
		wet = result[0]
		immersion = result[1]
	else:
		for i in probes.size():
			var local := offsets[i] * dims
			var point := pose.origin + axes * local
			var at := Vector2(point.x, point.z)
			var sample: Dictionary = preview.sample_fields(body, at, dims.x * 0.5, i)
			if waiting or sample.is_empty() or sample.ClipLod.x >= 0.5 or sample.DepthLod.x + sample.AnimatedWavesLod.y <= 0.0:
				continue
			var height: float = sample.AnimatedWavesLod.y
			var difference: float = field.level + height - point.y
			if difference <= 0.0:
				continue
			wet = true
			if layout.weight <= 0:
				continue
			var share := shares[i]
			immersion += share * clampf(difference / dims.y, 0.0, 1.0)
			var force: float = state._BuoyancyForceStrength * share * 1000.0 * gravity * difference
			var lift := minf(force, state._MaximumBuoyancyForce) * mass_scale * area_scale
			body.apply_force(Vector3.UP * lift, point - body.global_position)
	# Register the detailed probes first. Support the body only once while
	# their first readback is in flight.
	if waiting:
		return _support_center(body, axes, field.level + main.height - pose.origin.y,
				dims.y, state, gravity, mass_scale * area_scale)
	fraction = immersion
	if wet and main.valid:
		var acceleration := drag(axes, body.linear_velocity - flow_velocity, state._Drag)
		body.apply_force(acceleration * body.mass, Vector3.UP * state._ForceHeightOffset)
	return wet


func _support_center(body: RigidBody3D, axes: Basis, depth: float, height: float,
		state: Dictionary, gravity: float, scale: float) -> bool:
	fraction = clampf(depth / height, 0.0, 1.0)
	if depth <= 0.0:
		return false
	var lift := minf(state._BuoyancyForceStrength * 1000.0 * gravity * depth, state._MaximumBuoyancyForce)
	var resistance := drag(axes, body.linear_velocity - flow_velocity, state._Drag)
	body.apply_central_force(Vector3.UP * lift * scale + resistance * body.mass)
	# A centre force has no restoring couple. Damp residual spin so the
	# detailed probes do not have to right a tumbling log on approach.
	var inverse := body.get_inverse_inertia_tensor()
	if inverse.determinant() != 0.0:
		body.apply_torque(inverse.inverse() * -body.angular_velocity * float(state._Drag.x))
	return true


# FloatingObject simple model. Convert acceleration torque to Godot torque
# using the body's world-space inertia, including its current orientation.
func align_body(body: RigidBody3D, center: Vector3, axes: Basis, dims: Vector3,
		field: Node, main: Dictionary, gravity: float, state: Dictionary) -> bool:
	fraction = 0.0
	var preview = field.sea.crest_preview
	var along: Dictionary = preview.sample_fields(body, Vector2(center.x, center.z), dims.z * 0.5, LENGTH_PROBE)
	if not main.valid:
		return false
	var scale: float = dims.y / (-2.0 * state._CenterToBottomOffset)
	var depth: float = (field.level + main.height - center.y) / scale - state._CenterToBottomOffset
	if depth <= 0:
		return false
	fraction = clampf(depth * scale / dims.y, 0, 1)
	var lift := minf(state._MaximumBuoyancyForce, state._BuoyancyForceStrength * pow(depth, 3))
	var lateral: Vector3 = main.normal
	var downhill := Vector3(lateral.x, 0, lateral.z) * gravity * float(state._AccelerateDownhill)
	body.apply_central_force((Vector3.UP * lift + downhill) * body.mass)
	var longitudinal := Vector3.UP
	if state._UseObjectLength and not along.is_empty():
		lateral = lateral.slide(Vector3(axes.z.x, 0, axes.z.z).normalized())
		longitudinal = along.normal.slide(Vector3(axes.x.x, 0, axes.x.z).normalized())
	var angular := axes.y.cross(lateral)
	if state._UseObjectLength:
		angular += axes.y.cross(longitudinal)
	var inverse := body.get_inverse_inertia_tensor()
	if inverse.determinant() != 0.0:
		body.apply_torque(inverse.inverse() * angular * float(state._BuoyancyTorqueStrength))
	body.apply_torque(-body.angular_velocity * float(state._AngularDrag))
	var resistance := drag(axes, body.linear_velocity - flow_velocity, state._Drag)
	body.apply_force(resistance * body.mass, Vector3.UP * state._ForceHeightOffset * scale)
	return true
