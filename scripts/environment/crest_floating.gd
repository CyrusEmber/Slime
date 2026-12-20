extends RefCounted
## FloatingObject.cs. Unity probe coordinates use +Z forward and SI force units.
# A body uses zero-based buoyancy probes, one longitudinal sample and hull sockets.
const LENGTH_PROBE := 900
const HULL_PROBE_BASE := 1000

var fraction := 0.0
var surface_lift := 0.0
var flow_velocity := Vector3.ZERO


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
	return state


static func drag(axes: Basis, relative: Vector3, factors: Dictionary) -> Vector3:
	return -axes.x * relative.dot(axes.x) * float(factors.x) \
			- Vector3.UP * relative.y * float(factors.y) \
			- axes.z * relative.dot(axes.z) * float(factors.z)


static func slime_acceleration(state: Dictionary, surface: Dictionary, center: Vector3,
		level: float, velocity: Vector3, lift_limit := INF) -> Vector3:
	if not surface.valid or state.is_empty():
		return Vector3.ZERO
	# FloatingObject.cs simple model. Both depth and bottom offset are in metres.
	var depth: float = level + surface.get("support_height", surface.height) - center.y - state._CenterToBottomOffset
	if depth <= 0.0:
		return Vector3.ZERO
	var lift := minf(state._MaximumBuoyancyForce, state._BuoyancyForceStrength * depth * depth * depth)
	return Vector3.UP * minf(lift, lift_limit) + drag(Basis.IDENTITY, velocity - surface.get("support_velocity", surface.surface_velocity), state._Drag)


func step(body: RigidBody3D, collider: CollisionShape3D, size: Vector3, volume: float,
		density: float, field: Node, gravity: float) -> bool:
	var preview = field.sea.crest_preview
	surface_lift = 0.0
	if not preview.ready:
		return false
	var state: Dictionary = preview.floating
	var pose := collider.global_transform
	var center := Vector2(pose.origin.x, pose.origin.z)
	var probes: Array = state._Probes
	var weight := 0.0
	for probe in probes:
		weight += probe._Weight
	var axes := pose.basis.orthonormalized()
	# Cylinders are long along local Y. Boats are long along Z.
	var dims := size
	if collider.shape is CylinderShape3D:
		axes = Basis(axes.x, -axes.z, axes.y)
		dims = Vector3(size.x, size.z, size.y)
	var main: Dictionary = field.sea.sample(body, center, dims.x * 0.5)
	flow_velocity = main.surface_velocity if main.valid else Vector3.ZERO
	if main.valid:
		surface_lift = main.height
		field.submit_body(body, Transform3D(axes, pose.origin), dims)
	if preview.tuning.lift.model:
		return align_body(body, pose.origin, axes, dims, field, main, gravity, preview.align)
	var immersion := 0.0
	var wet := false
	var si_mass := 1000.0 * volume * density
	var mass_scale := body.mass / maxf(si_mass, 0.000001)
	# The prefab uses 6 square metres of effective probe area. Map to the collider
	# waterplane in metres, retaining the source strength and probe weights.
	var area_scale := volume / dims.y / 6.0
	for i in probes.size():
		var probe: Dictionary = probes[i]
		var p: Dictionary = probe._Position
		var local := Vector3(p.x / 5.0, p.y, -p.z / 12.0) * dims
		var point := pose.origin + axes * local
		var sample: Dictionary = preview.sample_fields(body, Vector2(point.x, point.z), dims.x * 0.5, i)
		if sample.is_empty() or sample.ClipLod.x >= 0.5 or sample.DepthLod.x + sample.AnimatedWavesLod.y <= 0.0:
			continue
		var difference: float = field.level + sample.AnimatedWavesLod.y - point.y
		if difference <= 0.0:
			continue
		wet = true
		if weight <= 0:
			continue
		var share: float = probe._Weight / weight
		immersion += share * clampf(difference / dims.y, 0.0, 1.0)
		var force: float = state._BuoyancyForceStrength * share * 1000.0 * gravity * difference
		var lift := minf(force, state._MaximumBuoyancyForce) * mass_scale * area_scale
		body.apply_force(Vector3.UP * lift, point - body.global_position)
	fraction = immersion
	if wet and main.valid:
		var acceleration := drag(axes, body.linear_velocity - flow_velocity, state._Drag)
		body.apply_force(acceleration * body.mass, Vector3.UP * state._ForceHeightOffset)
	return wet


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
