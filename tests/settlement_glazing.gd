extends RefCounted

## Use real Jolt shapes, including any neighbours already installed in the world.
const House := preload("res://scripts/pcg/ember/house.gd")
var world: World3D


func _init(space: World3D) -> void:
	world = space


func cast(a: Vector3, b: Vector3) -> Dictionary:
	return world.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, PhysicsLayers.WORLD))


# Require at least one lower-storey window with room to look through it.
# Neighbouring alleys and planters may legitimately shorten other views.
func outlooks(home: House, layer: Transform3D) -> Array[Transform3D]:
	var clear: Array[Transform3D] = []
	for window in home.windows:
		if window.origin.y > 1.95 or window.origin.y < 0.85:
			continue
		var pose := layer * home.pose * window
		var center := pose * Vector3(0.079, -0.135, -0.11)
		var axis := pose.basis.z.normalized()
		if cast(center - axis * 0.58, center - axis * 0.02).is_empty() \
				and cast(center + axis * 0.02, center + axis * 1.0).is_empty():
			clear.append(pose)
	return clear


func clear_pane(pose: Transform3D) -> bool:
	# The first hit from either side must be the actual 12 mm glass, never
	# a solid wall masquerading as a window or a gap in the envelope.
	for side: int in [-1, 1]:
		var a := pose * Vector3(0.079, -0.135, -0.11 + 0.3 * side)
		var b := pose * Vector3(0.079, -0.135, -0.11 - 0.3 * side)
		var hit := cast(a, b)
		if hit.is_empty() or absf(a.distance_to(hit.position) - 0.294 * pose.basis.z.length()) > 0.002:
			if not hit.is_empty():
				var collider: CollisionObject3D = hit.collider
				var owner := collider.shape_owner_get_owner(collider.shape_find_owner(hit.shape))
				if owner is CollisionShape3D:
					print("pane blocked at ", hit.position, " local=", pose.affine_inverse() * hit.position,
							" by ", owner.global_transform * owner.shape.get_debug_mesh().get_aabb())
			return false
	return true
