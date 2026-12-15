extends RefCounted
## FloatingObject.cs. Unity probe coordinates use +Z forward and SI force units.
var fraction := 0.0
var flow_velocity := Vector3.ZERO


static func drag(axes: Basis, relative: Vector3, factors: Dictionary) -> Vector3:
	return -axes.x * relative.dot(axes.x) * float(factors.x) \
			- Vector3.UP * relative.y * float(factors.y) \
			- axes.z * relative.dot(axes.z) * float(factors.z)


static func slime_acceleration(state: Dictionary, surface: Dictionary, center: Vector3,
		radius: float, level: float, velocity: Vector3) -> Vector3:
	if (not surface.valid and not surface.get("estimate", false)) or state.is_empty() or radius <= 0:
		return Vector3.ZERO
	# The source FloatingBox has a one-metre half-height. Evaluate in its local units.
	var depth: float = (level + surface.get("support_height", surface.height) - center.y) / radius - state._CenterToBottomOffset
	if depth <= 0.0:
		return Vector3.ZERO
	var lift := minf(state._MaximumBuoyancyForce, state._BuoyancyForceStrength * depth * depth * depth)
	return Vector3.UP * lift + drag(Basis.IDENTITY, velocity - surface.get("support_velocity", surface.surface_velocity), state._Drag)


static func sphere_fraction(depth: float, radius: float) -> float:
	var h := clampf(1.0 + depth / radius, 0.0, 2.0)
	return 0.25 * h * h * (3.0 - h)


func step(body: RigidBody3D, collider: CollisionShape3D, size: Vector3, volume: float,
		density: float, field: Node, gravity: float, projected_area: float) -> bool:
	var preview = field.sea.crest_preview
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
	flow_velocity = main.surface_velocity if main.valid or main.get("estimate", false) else Vector3.ZERO
	var island: bool = preview.sample_name == "Island" and not preview.tuning.lift.model
	if island and collider.shape is SphereShape3D:
		fraction = 0.0
		if not main.valid and not main.get("estimate", false):
			return false
		var radius := dims.x * 0.5
		var depth: float = (main.surface_y - pose.origin.y) * main.normal.y
		fraction = sphere_fraction(depth, radius)
		if main.valid and absf(depth) < radius:
			field.submit_sphere(body, pose.origin, radius)
		if fraction > 0:
			var relative: Vector3 = body.linear_velocity - flow_velocity
			var resistance := drag(Basis.IDENTITY, relative, preview.floating_box._Drag)
			body.apply_central_force((Vector3.UP * gravity / density + resistance) * fraction * body.mass)
		return fraction > 0
	if main.valid:
		field.submit_body(body, Transform3D(axes, pose.origin), dims)
	if preview.tuning.lift.model:
		return _align(body, pose.origin, axes, dims, field, main, gravity)
	var immersion := 0.0
	var wet := false
	var maximum := INF if str(state._MaximumBuoyancyForce) == "Infinity" else float(state._MaximumBuoyancyForce)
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
		if island:
			difference = clampf(difference + 0.5 * dims.y, 0.0, dims.y)
		if difference <= 0.0:
			continue
		wet = true
		if weight <= 0:
			continue
		var share: float = probe._Weight / weight
		immersion += share * clampf(difference / dims.y, 0.0, 1.0)
		var force: float = state._BuoyancyForceStrength * share * 1000.0 * gravity * difference
		body.apply_force(Vector3.UP * minf(force, maximum) * mass_scale * area_scale, point - body.global_position)
	fraction = immersion
	if wet and (main.valid or main.get("estimate", false)):
		var acceleration := drag(axes, body.linear_velocity - flow_velocity, state._Drag)
		if island:
			acceleration *= immersion
			acceleration.y *= projected_area / (volume / dims.y)
		body.apply_force(acceleration * body.mass, Vector3.UP * state._ForceHeightOffset)
	return wet


# FloatingObject simple model. Convert acceleration torque to Godot torque
# using the body's world-space inertia, including its current orientation.
func _align(body: RigidBody3D, center: Vector3, axes: Basis, dims: Vector3,
		field: Node, main: Dictionary, gravity: float, imported := {}) -> bool:
	fraction = 0.0
	var preview = field.sea.crest_preview
	var state: Dictionary = preview.align if imported.is_empty() else imported
	var along: Dictionary = preview.sample_fields(body, Vector2(center.x, center.z), dims.z * 0.5, 900)
	if not main.valid and not main.get("estimate", false):
		return false
	var scale: float = dims.y / (-2.0 * state._CenterToBottomOffset)
	var depth: float = (field.level + main.height - center.y) / scale - state._CenterToBottomOffset
	if depth <= 0:
		return false
	fraction = clampf(depth * scale / dims.y, 0, 1)
	var maximum := INF if str(state._MaximumBuoyancyForce) == "Infinity" else float(state._MaximumBuoyancyForce)
	var lift := minf(maximum, state._BuoyancyForceStrength * pow(depth, 3))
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
