extends SceneTree

const Profile := preload("res://scripts/slime_forms/profile.gd")
const RockSurface := preload("res://scripts/slime_forms/rock_surface.gd")

const EYE_X := 0.274
const EYE_Y := 0.105
const EYE_RADII := Vector2(0.111, 0.157)

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var profile := Profile.load_form("rock")
	if not _check(not profile.is_empty(), "rock_profile_loads"):
		quit(1)
		return
	var rock := RockSurface.build(profile.visual.solid, profile.body.radius_m)
	root.add_child(rock)
	var arrays := rock.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]

	var flat := _plane_share(normals)
	_check(flat >= 0.90, "faceted_planes")
	var planes := _plane_count(normals)
	_check(planes >= 12 and planes <= 26, "plane_count")

	var front := _silhouette(vertices)
	var aspect: float = front.size.x / front.size.y
	_check(aspect >= 1.15 and aspect <= 1.40, "front_aspect")
	var sole := _sole_ratio(vertices)
	_check(sole >= 0.62 and sole <= 0.88, "sole_width")

	var recess := _eye_recess(vertices) * rock.scale.x
	_check(recess >= 0.006, "eye_recess")
	_check(_flower_count(rock) >= 3, "flowers_placed")

	print("rock_plane_share=%.3f planes=%d aspect=%.3f sole=%.3f eye_recess_mm=%.2f"
			% [flat, planes, aspect, sole, recess * 1000.0])
	quit(1 if _failed else 0)


func _plane_key(normal: Vector3) -> Vector3i:	return Vector3i((normal * 50.0).round())


func _plane_share(normals: PackedVector3Array) -> float:
	var counts := _plane_counts(normals)
	var shared := 0
	for normal in normals:
		if counts[_plane_key(normal)] >= 8:
			shared += 1
	return float(shared) / maxf(float(normals.size()), 1.0)


func _plane_count(normals: PackedVector3Array) -> int:
	var planes := 0
	for count: int in _plane_counts(normals).values():
		if count >= 8:
			planes += 1
	return planes


func _plane_counts(normals: PackedVector3Array) -> Dictionary:
	var counts := {}
	for normal in normals:
		var key := _plane_key(normal)
		counts[key] = int(counts.get(key, 0)) + 1
	return counts


func _silhouette(vertices: PackedVector3Array) -> Rect2:
	var bounds := Rect2(Vector2(vertices[0].x, vertices[0].y), Vector2.ZERO)
	for vertex in vertices:
		bounds = bounds.expand(Vector2(vertex.x, vertex.y))
	return bounds


func _sole_ratio(vertices: PackedVector3Array) -> float:
	var bounds := Rect2(Vector2(vertices[0].x, vertices[0].y), Vector2.ZERO)
	for vertex in vertices:
		bounds = bounds.expand(Vector2(vertex.x, vertex.y))
	var lowest := bounds.position.y + 0.05 * bounds.size.y;
	var lower := Rect2(Vector2(bounds.get_center().x, lowest), Vector2.ZERO)
	var wide := 0.0
	for vertex in vertices:
		if vertex.y <= lowest:
			lower = lower.expand(Vector2(vertex.x, vertex.y))
			wide = maxf(wide, absf(vertex.x))
	return wide * 2.0 / bounds.size.x


func _eye_recess(vertices: PackedVector3Array) -> float:
	var inside := INF
	var ring := 0.0
	var ring_count := 0
	for vertex in vertices:
		if vertex.z < 0.5:
			continue
		var planar := Vector2(absf(vertex.x), vertex.y) - Vector2(EYE_X, EYE_Y)
		var scaled := planar / EYE_RADII
		var distance := scaled.length()
		if distance < 0.8:
			inside = minf(inside, vertex.z)
		elif distance > 1.6 and distance < 2.1:
			ring += vertex.z
			ring_count += 1
	if inside == INF or ring_count == 0:
		return 0.0
	return ring / float(ring_count) - inside


func _flower_count(rock: MeshInstance3D) -> int:
	var count := 0
	for child in rock.get_children():
		if child is MultiMeshInstance3D:
			count += 1
	return count


func _check(passed: bool, label: String) -> bool:
	print("PASS_", label, "=", passed)
	_failed = _failed or not passed
	return passed
