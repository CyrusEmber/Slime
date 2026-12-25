extends RefCounted

## Local time is shared. A day on duty is divided into staggered meal and rest
## periods so that at least one member of a patrol stays on watch.
static func period(hour: float) -> StringName:
	if hour < 6.0 or hour >= 21.0:
		return &"rest"
	if (hour >= 12.0 and hour < 13.0) or hour >= 19.0:
		return &"meal"
	return &"work"


static func duty(hour: float, index: int, count: int) -> StringName:
	var activity := period(hour)
	if activity == &"work":
		return &"patrol"
	var shift := fposmod(hour - 21.0, 24.0) / 9.0
	if activity == &"meal":
		shift = hour - 12.0 if hour < 13.0 else (hour - 19.0) / 2.0
	# A lone sentry takes short breaks at the post and can still respond.
	if count == 1:
		return activity if fmod(shift * 4.0, 1.0) < 0.25 else &"patrol"
	var slot := (index + count - 1) % count
	return activity if slot == floori(shift * count) else &"patrol"


static func audible(listener: Node3D, source: Vector3, reach: float) -> bool:
	var ear := listener.global_position + Vector3.UP * 1.25
	if ear.distance_squared_to(source) > reach * reach:
		return false
	var ray := PhysicsRayQueryParameters3D.create(ear, source, PhysicsLayers.WORLD)
	return listener.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


static func walkable(host: Node3D, start: Vector3, target: Vector3) -> Vector3:
	var space := host.get_world_3d().direct_space_state
	var a := host.to_global(start)
	var b := host.to_global(target)
	var ahead := a.direction_to(b) * 0.28
	for height in [0.42, 1.24]:
		var lift: Vector3 = Vector3.UP * height
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(a + lift, b + ahead + lift, PhysicsLayers.WORLD)).is_empty():
			return Vector3.INF
	var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			b + Vector3.UP * 0.26, b - Vector3.UP * 0.32, PhysicsLayers.WORLD))
	if floor_hit.is_empty() or floor_hit.normal.y < 0.72:
		return Vector3.INF
	return host.to_local(floor_hit.position)
