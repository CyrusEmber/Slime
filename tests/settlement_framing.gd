extends RefCounted

## The centre and a fixed radius cannot describe a flattened or stretched
## soft body. Project the live Jolt surface independently of the camera solver.
var samples := 0
var clipped := 0
var obscured := 0
var peak := 0.0


func sample(eye: Camera3D, body: Node3D, center: Vector3, check_edges: bool) -> void:
	var skin: PackedVector3Array = body.body_surface_points()
	if skin.is_empty():
		clipped += 1
		return
	samples += 1
	var view := eye.get_camera_transform().affine_inverse()
	var projection := eye.get_camera_projection()
	var bounds := Rect2()
	var edges: Array[Vector3] = [center, center, center, center]
	var outside := false
	for point in skin:
		var p := view * point
		if not p.is_finite() or -p.z < eye.near or -p.z > eye.far:
			outside = true
			continue
		var screen := Vector2(projection.x.x * p.x, projection.y.y * p.y) / -p.z
		if check_edges:
			if screen.x < bounds.position.x:
				edges[0] = point
			if screen.x > bounds.end.x:
				edges[1] = point
			if screen.y < bounds.position.y:
				edges[2] = point
			if screen.y > bounds.end.y:
				edges[3] = point
		bounds = bounds.expand(screen)
	var furthest := bounds.position.abs().max(bounds.end.abs())
	var radius := maxf(furthest.x, furthest.y)
	peak = maxf(peak, radius)
	if outside or radius >= 1.0:
		if not clipped:
			print("skin cropped at sample ", samples, " center=", center, " bounds=", bounds)
		clipped += 1
	if check_edges:
		_check_edges(eye, body.body_rid(), center, edges)


func _check_edges(eye: Camera3D, rid: RID, center: Vector3, edges: Array[Vector3]) -> void:
	# Stop just inside the surface to exclude a vertex touching the ground.
	var space := eye.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(eye.global_position, center, PhysicsLayers.WORLD, [rid])
	for edge in edges:
		ray.to = center.lerp(edge, 0.995)
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			if not obscured:
				print("skin obscured at sample ", samples, " center=", center, " hit=", hit.position)
			obscured += 1
			return
