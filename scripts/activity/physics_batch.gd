extends RefCounted

## Synchronous only. Callers own the phase and may mutate the world between
## calls. No direct-space object, hit, exclusion or result survives a call.
static var native: RefCounted = _backend()
static var simulation: RefCounted = _simulation()
static var actors: RefCounted = _step_backend(&"actor_step", "SLIME_NATIVE_ACTOR_LOD")
# Compare clearance math only. Terrain, slope and acceptance stay in the controller.
static var landing: SlimeActivityQuery = _step_backend(&"overlaps_clearance", "SLIME_NATIVE_ANIMAL_LANDING") \
		if OS.get_environment("SLIME_NATIVE_ANIMAL_LANDING") == "1" else null
static var pickups: RefCounted = _step_backend(&"pickup_step", "SLIME_NATIVE_PICKUP_STEP")
static var hulls: RefCounted = _step_backend(&"pickup_hulls", "SLIME_NATIVE_PICKUP_HULLS")
static var gait: RefCounted = _step_backend(&"gait_step", "SLIME_NATIVE_GAIT")


static func _step_backend(method: StringName, flag: String) -> RefCounted:
	if method == &"pickup_step" and simulation and (not simulation.has_method(&"ordered_pickup")
			or not simulation.has_method(&"ordered_food")):
		return null
	if simulation and simulation.has_method(method) and OS.get_environment(flag) != "0":
		return simulation
	return null


static func _simulation() -> RefCounted:
	if not native or OS.get_environment("SLIME_NATIVE_SIMULATION") == "0":
		return null
	for method in [&"weather_active", &"weather_deposit", &"animal_steer", &"animal_leg", &"pickup_probes"]:
		if not native.has_method(method):
			return null
	return native


static func _backend() -> RefCounted:
	if ClassDB.class_exists(&"SlimeActivityQuery"):
		var instance: RefCounted = ClassDB.instantiate(&"SlimeActivityQuery")
		if instance.has_method("arm_limits") and instance.has_method("first_hit"):
			return instance
	return null


## One ordered snapshot per owner call. Never keep indices past inventory edits.
static func mobile_indices(bodies: Array) -> PackedInt32Array:
	if native and native.has_method(&"mobile_indices"):
		return native.mobile_indices(bodies)
	var indices := PackedInt32Array()
	for i in bodies.size():
		var body: RigidBody3D = bodies[i]
		if is_instance_valid(body) and not body.freeze:
			indices.append(i)
	return indices


static func detached_indices(seated: Array[RigidBody3D], loose: Array) -> PackedInt32Array:
	if native and native.has_method(&"detached_indices"):
		return native.detached_indices(seated, loose)
	var indices := PackedInt32Array()
	for i in seated.size():
		var body := seated[i]
		if not is_instance_valid(body) or not body.freeze or body not in loose:
			indices.append(i)
	return indices


static func all_frozen(bodies: Array[RigidBody3D]) -> bool:
	if native and native.has_method(&"all_frozen"):
		return native.all_frozen(bodies)
	for body in bodies:
		if not is_instance_valid(body) or not body.freeze:
			return false
	return true


static func first_hit(space: PhysicsDirectSpaceState3D, segments: PackedVector3Array,
		mask: int, exclude: Array[RID] = []) -> Dictionary:
	if native:
		return native.first_hit(space, segments, mask, exclude)
	for i in range(0, segments.size(), 2):
		var ray := PhysicsRayQueryParameters3D.create(segments[i], segments[i + 1], mask, exclude)
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			return {"index": i >> 1, "normal": hit.normal, "position": hit.position,
					"rid": hit.rid, "shape": hit.shape}
	return {}


static func arm_limits(space: PhysicsDirectSpaceState3D, ray: PhysicsRayQueryParameters3D,
		probe: PhysicsShapeQueryParameters3D, arms: PackedVector3Array, margin: float) -> PackedFloat64Array:
	if native:
		var limits: PackedFloat64Array = native.arm_limits(space, ray, probe, arms, margin)
		if limits.size() == arms.size():
			return limits
	var result := PackedFloat64Array()
	var old_end := ray.to
	var old_motion := probe.motion
	for arm in arms:
		ray.to = ray.from + arm
		var hit := space.intersect_ray(ray)
		probe.motion = arm
		var limit := space.cast_motion(probe)[0] * arm.length()
		if not hit.is_empty():
			limit = minf(limit, maxf(0.0, probe.transform.origin.distance_to(hit.position) - margin))
		result.append(limit)
	ray.to = old_end
	probe.motion = old_motion
	return result
